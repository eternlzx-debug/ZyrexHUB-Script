--[[
    ZYREXHUB - SURVIVE THE KILLER HUB  |  v2.8.1 (Ultimate Modular Enhanced)
    CHANGELOG v2.8.1:
      - Fitur Bring All & Freeze: Menarik semua survivor tepat di depan Killer (jarak -3 stud) dan mengaktifkan PlatformStand (Freeze) sehingga mereka tidak bisa kabur saat dislash.
      - Fast Slash 2x Lipat: Melipatgandakan kecepatan serangan pisau dengan memanggil KnifeSlashEvent dua kali berturut-turut secara agresif saat aktif.
      - Fitur Kabur dari Killer (Proximity 1-30 stud): Opsi Teleport Random atau Teleport ke Pemain Lain, minimal jarak 100+ stud dari killer.
      - Fitur Auto Revive & Carry Companion: Karakter mendekati pemain downed / drowned, otomatis melakukan "PickUpPlayer", mengikuti pergerakan crawl, dan menurunkan di area aman min 100 stud.
      - Perbaikan Postur Auto Loot & Anti-Stuck: Karakter ditegakkan dan diberi dorongan mikro saat auto loot untuk mencegah tersangkut di balok/peta.
]]

if not game:IsLoaded() then
    game.Loaded:Wait()
end

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local Lighting = game:GetService("Lighting")
local MarketplaceService = game:GetService("MarketplaceService")
local RunService = game:GetService("RunService")

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    task.wait()
    LocalPlayer = Players.LocalPlayer
end

if shared.ZyrexHub and type(shared.ZyrexHub.Destroy) == "function" then
    pcall(shared.ZyrexHub.Destroy, shared.ZyrexHub)
end

local gameTitle = "Survive the Killer"
pcall(function()
    local info = MarketplaceService:GetProductInfo(game.PlaceId)
    if info and info.Name then
        gameTitle = info.Name
    end
end)

--------------------------------------------------------------------------------
-- 1. CONFIG & STATE MANAGER
--------------------------------------------------------------------------------
local CONFIG = {
    GuiName = "ZyrexHubSurvive",
    Brand = "ZyrexHub",
    Title = gameTitle,
    Version = "v2.8.1 | Ultimate Modular",
    ToggleKey = Enum.KeyCode.RightShift,

    TitleBarHeight = 42,
    Desktop = { Width = 620, Height = 410, Sidebar = 160 },
    Mobile = { Width = 470, Height = 290, Sidebar = 110 },
    CompactBelowWidth = 540,
    MinSize = Vector2.new(320, 240),
    ScreenFill = Vector2.new(0.94, 0.86),
    ScaleRange = { Min = 0.6, Max = 1.6 },
    FloatButtonSize = 46,

    Tabs = {
        { Id = "Home", Title = "Home", Icon = "🏠" },
        { Id = "ESP", Title = "ESP", Icon = "👁️" },
        { Id = "Movement", Title = "Movement", Icon = "⚡" },
        { Id = "Killer", Title = "Killer", Icon = "🗡️" },
        { Id = "Auto", Title = "Auto", Icon = "⚙️" },
        { Id = "Survival", Title = "Survival", Icon = "🛡️" },
        { Id = "Settings", Title = "Settings", Icon = "🔧" },
    },
}

local Theme = {
    Background = Color3.fromRGB(13, 13, 15),
    Surface = Color3.fromRGB(20, 20, 24),
    SurfaceLight = Color3.fromRGB(32, 32, 38),
    Accent = Color3.fromRGB(90, 110, 255),
    AccentDark = Color3.fromRGB(50, 70, 200),
    AccentLight = Color3.fromRGB(130, 150, 255),
    Stroke = Color3.fromRGB(45, 45, 55),
    Text = Color3.fromRGB(245, 245, 250),
    TextDim = Color3.fromRGB(160, 160, 175),
    Danger = Color3.fromRGB(240, 75, 85),

    FontRegular = Enum.Font.Gotham,
    FontMedium = Enum.Font.GothamMedium,
    FontBold = Enum.Font.GothamBold,
}

--------------------------------------------------------------------------------
-- 2. JANITOR / CLEANUP
--------------------------------------------------------------------------------
local Janitor = {}
Janitor.__index = Janitor

function Janitor.new()
    return setmetatable({ _items = {} }, Janitor)
end

function Janitor:Add(item)
    table.insert(self._items, item)
    return item
end

function Janitor:Cleanup()
    for _, item in ipairs(self._items) do
        local kind = typeof(item)
        if kind == "RBXScriptConnection" then
            item:Disconnect()
        elseif kind == "Instance" then
            pcall(function() item:Destroy() end)
        elseif kind == "function" then
            pcall(item)
        end
    end
    table.clear(self._items)
end

--------------------------------------------------------------------------------
-- 3. UTILITIES
--------------------------------------------------------------------------------
local Util = {}

function Util.Create(className, props, children)
    local instance = Instance.new(className)
    local parent
    for key, value in pairs(props or {}) do
        if key == "Parent" then
            parent = value
        else
            instance[key] = value
        end
    end
    for _, child in ipairs(children or {}) do
        child.Parent = instance
    end
    instance.Parent = parent
    return instance
end

function Util.Tween(instance, duration, goals, style, direction)
    local tween = TweenService:Create(
        instance,
        TweenInfo.new(duration, style or Enum.EasingStyle.Quint, direction or Enum.EasingDirection.Out),
        goals
    )
    tween:Play()
    return tween
end

function Util.Corner(parent, radius)
    return Util.Create("UICorner", { CornerRadius = UDim.new(0, radius), Parent = parent })
end

function Util.Stroke(parent, color, thickness, transparency)
    return Util.Create("UIStroke", {
        Color = color,
        Thickness = thickness or 1,
        Transparency = transparency or 0,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        Parent = parent,
    })
end

function Util.Padding(parent, top, right, bottom, left)
    return Util.Create("UIPadding", {
        PaddingTop = UDim.new(0, top),
        PaddingRight = UDim.new(0, right or top),
        PaddingBottom = UDim.new(0, bottom or top),
        PaddingLeft = UDim.new(0, left or right or top),
        Parent = parent,
    })
end

local Create, Tween = Util.Create, Util.Tween

--------------------------------------------------------------------------------
-- 4. UI COMPONENTS
--------------------------------------------------------------------------------
local UI = {}

function UI.Section(parent, title, layoutOrder)
    local card = Create("Frame", {
        Name = "Section",
        LayoutOrder = layoutOrder or 0,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundColor3 = Theme.Surface,
        BorderSizePixel = 0,
        Parent = parent,
    })
    Util.Corner(card, 10)
    Util.Stroke(card, Theme.Stroke, 1, 0.6)
    Util.Padding(card, 12, 14, 12, 14)
    Create("UIListLayout", {
        Padding = UDim.new(0, 8),
        SortOrder = Enum.SortOrder.LayoutOrder,
        Parent = card,
    })
    if title then
        Create("TextLabel", {
            Name = "Title",
            LayoutOrder = -1,
            Size = UDim2.new(1, 0, 0, 20),
            BackgroundTransparency = 1,
            Font = Theme.FontBold,
            Text = title,
            TextSize = 14,
            TextColor3 = Theme.AccentLight,
            TextXAlignment = Enum.TextXAlignment.Left,
            Parent = card,
        })
    end
    return card
end

function UI.Label(parent, text, options)
    options = options or {}
    return Create("TextLabel", {
        Name = "Label",
        LayoutOrder = options.Order or 0,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        Font = options.Bold and Theme.FontBold or Theme.FontRegular,
        Text = text,
        TextSize = options.Size or 13,
        TextColor3 = options.Color or Theme.Text,
        TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
        Parent = parent,
    })
end

function UI.Button(parent, text, onClick, janitor)
    local button = Create("TextButton", {
        Name = "Button",
        Size = UDim2.new(1, 0, 0, 36),
        BackgroundColor3 = Theme.AccentDark,
        AutoButtonColor = false,
        Font = Theme.FontMedium,
        Text = text,
        TextSize = 14,
        TextColor3 = Theme.Text,
        Parent = parent,
    })
    Util.Corner(button, 8)

    local function bind(connection)
        if janitor then janitor:Add(connection) end
    end
    bind(button.MouseEnter:Connect(function() Tween(button, 0.15, { BackgroundColor3 = Theme.Accent }) end))
    bind(button.MouseLeave:Connect(function() Tween(button, 0.15, { BackgroundColor3 = Theme.AccentDark }) end))
    bind(button.Activated:Connect(function()
        if onClick then
            local ok, err = pcall(onClick)
            if not ok then warn("[ZyrexHub] Button error: " .. tostring(err)) end
        end
    end))
    return button
end

--------------------------------------------------------------------------------
-- 5. HUB CONTAINER & SAFE MOUNT
--------------------------------------------------------------------------------
local janitor = Janitor.new()

local Hub = {
    Config = CONFIG,
    Theme = Theme,
    UI = UI,
    Util = Util,
    Janitor = janitor,
    Tabs = {},
    TabOrder = {},
}

local state = {
    destroyed = false,
    closing = false,
    minimized = false,
    activeTab = nil,
    userScale = 1,
    windowTransparency = 0,
    mobileOverride = nil,
    compact = false,
    sidebarWidth = CONFIG.Desktop.Sidebar,
    base = Vector2.new(CONFIG.Desktop.Width, CONFIG.Desktop.Height),
    animToken = 0,
}
Hub.State = state

local screenGui = Create("ScreenGui", {
    Name = CONFIG.GuiName,
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    DisplayOrder = 999,
})
janitor:Add(screenGui)

local function mountScreenGui(gui)
    local success, parent = pcall(function()
        if gethui and type(gethui) == "function" then
            local hui = gethui()
            if hui then return hui end
        end
        return game:GetService("CoreGui")
    end)
    if success and parent then
        pcall(function()
            local old = parent:FindFirstChild(CONFIG.GuiName)
            if old then old:Destroy() end
            gui.Parent = parent
        end)
        if gui.Parent == parent then return parent end
    end
    
    local okPlayerGui = pcall(function()
        local pg = LocalPlayer:WaitForChild("PlayerGui", 3)
        if pg then
            local old = pg:FindFirstChild(CONFIG.GuiName)
            if old then old:Destroy() end
            gui.Parent = pg
            return pg
        end
    end)
    if okPlayerGui and gui.Parent then return gui.Parent end
    return nil
end

local mountedIn = mountScreenGui(screenGui)
if not mountedIn then return end
Hub.MountedIn = mountedIn

local function getViewport()
    local size = screenGui.AbsoluteSize
    if size.X > 0 and size.Y > 0 then return size end
    local camera = workspace.CurrentCamera
    return camera and camera.ViewportSize or Vector2.new(1280, 720)
end

local function clampCenter(center, size)
    local viewport = getViewport()
    local half = size / 2
    local x = (size.X >= viewport.X) and (viewport.X / 2) or math.clamp(center.X, half.X, viewport.X - half.X)
    local y = (size.Y >= viewport.Y) and (viewport.Y / 2) or math.clamp(center.Y, half.Y, viewport.Y - half.Y)
    return Vector2.new(x, y)
end

local function makeDraggable(handle, target, options)
    options = options or {}
    local dragging = false
    local moved = false
    local activeInput = nil
    local startPointer = Vector2.zero
    local startPosition = target.Position
    local tapThreshold = options.TapThreshold or 6

    janitor:Add(handle.InputBegan:Connect(function(input)
        local inputType = input.UserInputType
        if inputType ~= Enum.UserInputType.MouseButton1 and inputType ~= Enum.UserInputType.Touch then return end
        dragging = true
        moved = false
        activeInput = input
        startPointer = Vector2.new(input.Position.X, input.Position.Y)
        startPosition = target.Position
    end))

    janitor:Add(UserInputService.InputChanged:Connect(function(input)
        if not dragging then return end
        local isMouseMove = input.UserInputType == Enum.UserInputType.MouseMovement
        local isTouchMove = input.UserInputType == Enum.UserInputType.Touch and input == activeInput
        if not (isMouseMove or isTouchMove) then return end
        local delta = Vector2.new(input.Position.X, input.Position.Y) - startPointer
        if not moved and delta.Magnitude < tapThreshold then return end
        moved = true
        local center = Vector2.new(startPosition.X.Offset + delta.X, startPosition.Y.Offset + delta.Y)
        center = clampCenter(center, target.AbsoluteSize)
        target.Position = UDim2.fromOffset(center.X, center.Y)
    end))

    janitor:Add(UserInputService.InputEnded:Connect(function(input)
        if not dragging or not activeInput then return end
        local isEnd = input == activeInput or (input.UserInputType == Enum.UserInputType.MouseButton1 and activeInput.UserInputType == Enum.UserInputType.MouseButton1)
        if not isEnd then return end
        dragging = false
        activeInput = nil
        if not moved and options.OnTap then options.OnTap() end
    end))
end

local startViewport = getViewport()

local root = Create("Frame", {
    Name = "Root",
    AnchorPoint = Vector2.new(0.5, 0.5),
    BackgroundTransparency = 1,
    Position = UDim2.fromOffset(startViewport.X / 2, startViewport.Y / 2),
    Size = UDim2.fromOffset(CONFIG.Desktop.Width, CONFIG.Desktop.Height),
    Visible = false,
    Parent = screenGui,
})

local window = Create("CanvasGroup", {
    Name = "Window",
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromOffset(CONFIG.Desktop.Width, CONFIG.Desktop.Height),
    BackgroundColor3 = Theme.Background,
    BorderSizePixel = 0,
    GroupTransparency = 1,
    Parent = root,
})
Util.Corner(window, 12)
Util.Stroke(window, Theme.Stroke, 1.5, 0.15)
local windowScale = Create("UIScale", { Scale = 1, Parent = window })

local titleBar = Create("Frame", {
    Name = "TitleBar",
    Size = UDim2.new(1, 0, 0, CONFIG.TitleBarHeight),
    BackgroundColor3 = Theme.Surface,
    BorderSizePixel = 0,
    Active = true,
    Parent = window,
})

local brandIconBg = Create("Frame", {
    Name = "BrandIconBg",
    Position = UDim2.fromOffset(12, 7),
    Size = UDim2.fromOffset(28, 28),
    BackgroundColor3 = Theme.SurfaceLight,
    Parent = titleBar,
})
Util.Corner(brandIconBg, 14)
Create("TextLabel", {
    Size = UDim2.fromScale(1, 1),
    BackgroundTransparency = 1,
    Font = Theme.FontBold,
    Text = "🛡️",
    TextSize = 14,
    TextColor3 = Theme.AccentLight,
    Parent = brandIconBg,
})

Create("TextLabel", {
    Name = "Title",
    Position = UDim2.fromOffset(48, 0),
    Size = UDim2.new(1, -120, 1, 0),
    BackgroundTransparency = 1,
    Font = Theme.FontBold,
    RichText = true,
    Text = string.format('<font color="#FFFFFF">%s</font>  —  <font color="#9AA0B5">%s</font>', CONFIG.Brand, CONFIG.Title),
    TextSize = 13,
    TextColor3 = Theme.Text,
    TextTruncate = Enum.TextTruncate.AtEnd,
    TextXAlignment = Enum.TextXAlignment.Left,
    Parent = titleBar,
})

local function createTitleButton(name, text, offsetX, hoverColor)
    local button = Create("TextButton", {
        Name = name,
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, offsetX, 0.5, 0),
        Size = UDim2.fromOffset(28, 24),
        BackgroundColor3 = Theme.SurfaceLight,
        AutoButtonColor = false,
        Font = Theme.FontBold,
        Text = text,
        TextSize = 14,
        TextColor3 = Theme.Text,
        Parent = titleBar,
    })
    Util.Corner(button, 6)
    janitor:Add(button.MouseEnter:Connect(function() Tween(button, 0.15, { BackgroundColor3 = hoverColor }) end))
    janitor:Add(button.MouseLeave:Connect(function() Tween(button, 0.15, { BackgroundColor3 = Theme.SurfaceLight }) end))
    return button
end

local minimizeButton = createTitleButton("Minimize", "–", -64, Theme.Accent)
local maximizeButton = createTitleButton("Maximize", "□", -36, Theme.Accent)
local closeButton = createTitleButton("Close", "×", -8, Theme.Danger)

local body = Create("Frame", {
    Name = "Body",
    Position = UDim2.fromOffset(0, CONFIG.TitleBarHeight),
    Size = UDim2.new(1, 0, 1, -CONFIG.TitleBarHeight),
    BackgroundTransparency = 1,
    Parent = window,
})

local sidebar = Create("ScrollingFrame", {
    Name = "Sidebar",
    Size = UDim2.new(0, CONFIG.Desktop.Sidebar, 1, 0),
    BackgroundColor3 = Theme.Surface,
    BorderSizePixel = 0,
    ScrollBarThickness = 0,
    CanvasSize = UDim2.new(),
    AutomaticCanvasSize = Enum.AutomaticSize.Y,
    ScrollingDirection = Enum.ScrollingDirection.Y,
    Parent = body,
})
Util.Padding(sidebar, 10, 8, 10, 8)
Create("UIListLayout", {
    Padding = UDim.new(0, 4),
    SortOrder = Enum.SortOrder.LayoutOrder,
    Parent = sidebar,
})

local contentFrame = Create("Frame", {
    Name = "Content",
    Position = UDim2.fromOffset(CONFIG.Desktop.Sidebar, 0),
    Size = UDim2.new(1, -CONFIG.Desktop.Sidebar, 1, 0),
    BackgroundTransparency = 1,
    ClipsDescendants = true,
    Parent = body,
})

local floatButton = Create("TextButton", {
    Name = "ReopenButton",
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromOffset(44, 120),
    Size = UDim2.fromOffset(CONFIG.FloatButtonSize, CONFIG.FloatButtonSize),
    BackgroundColor3 = Theme.AccentDark,
    AutoButtonColor = false,
    Font = Theme.FontBold,
    Text = "ZX",
    TextSize = 16,
    TextColor3 = Theme.Text,
    Visible = false,
    Parent = screenGui,
})
Util.Corner(floatButton, CONFIG.FloatButtonSize)
Util.Stroke(floatButton, Theme.AccentLight, 1.5, 0.2)
local floatScale = Create("UIScale", { Scale = 0, Parent = floatButton })

janitor:Add(floatButton.MouseEnter:Connect(function() Tween(floatButton, 0.15, { BackgroundColor3 = Theme.Accent }) end))
janitor:Add(floatButton.MouseLeave:Connect(function() Tween(floatButton, 0.15, { BackgroundColor3 = Theme.AccentDark }) end))

local function isMobileDevice()
    if state.mobileOverride ~= nil then return state.mobileOverride end
    return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

local function applyLayout()
    if state.destroyed then return end
    local viewport = getViewport()
    local profile = isMobileDevice() and CONFIG.Mobile or CONFIG.Desktop
    local available = viewport / state.userScale

    local width = math.max(math.min(profile.Width, available.X * CONFIG.ScreenFill.X), CONFIG.MinSize.X)
    local height = math.max(math.min(profile.Height, available.Y * CONFIG.ScreenFill.Y), CONFIG.MinSize.Y)
    state.base = Vector2.new(math.floor(width), math.floor(height))
    state.compact = width < CONFIG.CompactBelowWidth
    state.sidebarWidth = state.compact and CONFIG.Mobile.Sidebar or CONFIG.Desktop.Sidebar

    local scaledSize = state.base * state.userScale
    root.Size = UDim2.fromOffset(scaledSize.X, scaledSize.Y)
    window.Size = UDim2.fromOffset(state.base.X, state.base.Y)

    sidebar.Size = UDim2.new(0, state.sidebarWidth, 1, 0)
    contentFrame.Position = UDim2.fromOffset(state.sidebarWidth, 0)
    contentFrame.Size = UDim2.new(1, -state.sidebarWidth, 1, 0)

    for _, id in ipairs(Hub.TabOrder) do
        local tab = Hub.Tabs[id]
        tab.Button.Size = UDim2.new(1, 0, 0, state.compact and 34 or 36)
        tab.Button.TextSize = state.compact and 13 or 14
    end

    local rootCenter = Vector2.new(root.Position.X.Offset, root.Position.Y.Offset)
    rootCenter = clampCenter(rootCenter, scaledSize)
    root.Position = UDim2.fromOffset(rootCenter.X, rootCenter.Y)

    local floatSize = Vector2.new(CONFIG.FloatButtonSize, CONFIG.FloatButtonSize)
    local floatCenter = Vector2.new(floatButton.Position.X.Offset, floatButton.Position.Y.Offset)
    floatCenter = clampCenter(floatCenter, floatSize)
    floatButton.Position = UDim2.fromOffset(floatCenter.X, floatCenter.Y)

    if not state.minimized and not state.closing then
        windowScale.Scale = state.userScale
    end
end

janitor:Add(screenGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(applyLayout))

local HIDDEN_SCALE_FACTOR = 0.88

local function playShow()
    state.animToken += 1
    root.Visible = true
    window.GroupTransparency = 1
    windowScale.Scale = state.userScale * HIDDEN_SCALE_FACTOR
    Tween(window, 0.3, { GroupTransparency = state.windowTransparency }, Enum.EasingStyle.Quad)
    Tween(windowScale, 0.4, { Scale = state.userScale }, Enum.EasingStyle.Back)
end

local function playHide()
    state.animToken += 1
    Tween(window, 0.2, { GroupTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
    Tween(windowScale, 0.2, { Scale = state.userScale * HIDDEN_SCALE_FACTOR }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
    return 0.2
end

function Hub:Minimize()
    if state.destroyed or state.closing or state.minimized then return end
    state.minimized = true
    local duration = playHide()
    local token = state.animToken
    task.delay(duration, function()
        if state.destroyed or token ~= state.animToken or not state.minimized then return end
        root.Visible = false
        floatButton.Visible = true
        Tween(floatScale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
    end)
end

function Hub:Restore()
    if state.destroyed or state.closing or not state.minimized then return end
    state.minimized = false
    state.animToken += 1
    local token = state.animToken
    Tween(floatScale, 0.15, { Scale = 0 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
    task.delay(0.15, function()
        if state.destroyed or token ~= state.animToken then return end
        floatButton.Visible = false
    end)
    applyLayout()
    playShow()
end

function Hub:Toggle()
    if state.minimized then self:Restore() else self:Minimize() end
end

function Hub:Close()
    if state.destroyed or state.closing then return end
    state.closing = true
    if state.minimized then self:Destroy() return end
    local duration = playHide()
    task.delay(duration + 0.02, function() self:Destroy() end)
end

function Hub:Destroy()
    if state.destroyed then return end
    state.destroyed = true
    janitor:Cleanup()
    if shared.ZyrexHub == self then shared.ZyrexHub = nil end
end

function Hub:SetScale(value)
    state.userScale = math.clamp(tonumber(value) or 1, CONFIG.ScaleRange.Min, CONFIG.ScaleRange.Max)
    applyLayout()
end

function Hub:SetTransparency(value)
    state.windowTransparency = math.clamp(tonumber(value) or 0, 0, 0.6)
    if not state.minimized and not state.closing then
        Tween(window, 0.2, { GroupTransparency = state.windowTransparency })
    end
end

function Hub:SetMobileMode(value)
    state.mobileOverride = value
    applyLayout()
end

local function styleTab(tab, active)
    Tween(tab.Button, 0.2, {
        BackgroundColor3 = active and Theme.AccentDark or Theme.SurfaceLight,
        BackgroundTransparency = active and 0 or 1,
        TextColor3 = active and Theme.Text or Theme.TextDim,
    })
    Tween(tab.Indicator, 0.2, { BackgroundTransparency = active and 0 or 1 })
end

local function buildPage(tab)
    local page = Create("CanvasGroup", {
        Name = "Page_" .. tab.Id,
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Visible = false,
        Parent = contentFrame,
    })

    local scroll = Create("ScrollingFrame", {
        Name = "Scroll",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = Theme.Accent,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        Parent = page,
    })
    Util.Padding(scroll, 12, 14, 12, 14)
    Create("UIListLayout", {
        Padding = UDim.new(0, 10),
        SortOrder = Enum.SortOrder.LayoutOrder,
        Parent = scroll,
    })

    local placeholder = Create("Frame", {
        Name = "Placeholder",
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        Parent = scroll,
    })
    Create("UIListLayout", {
        Padding = UDim.new(0, 8),
        SortOrder = Enum.SortOrder.LayoutOrder,
        Parent = placeholder,
    })
    UI.Label(placeholder, tab.Title, { Bold = true, Size = 20, Order = 0 })

    return page, scroll, placeholder
end

function Hub:AddTab(definition)
    if self.Tabs[definition.Id] then return self.Tabs[definition.Id] end

    local tab = {
        Id = definition.Id,
        Title = definition.Title,
        Icon = definition.Icon or "•",
    }

    tab.Button = Create("TextButton", {
        Name = "Tab_" .. tab.Id,
        LayoutOrder = #self.TabOrder + 1,
        Size = UDim2.new(1, 0, 0, 36),
        BackgroundColor3 = Theme.SurfaceLight,
        BackgroundTransparency = 1,
        AutoButtonColor = false,
        Font = Theme.FontMedium,
        Text = string.format("  %s    %s", tab.Icon, tab.Title),
        TextSize = 13,
        TextColor3 = Theme.TextDim,
        TextXAlignment = Enum.TextXAlignment.Left,
        Parent = sidebar,
    })
    Util.Corner(tab.Button, 8)

    tab.Indicator = Create("Frame", {
        Name = "Indicator",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.fromScale(0, 0.5),
        Size = UDim2.new(0, 3, 0.5, 0),
        BackgroundColor3 = Theme.AccentLight,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Parent = tab.Button,
    })
    Util.Corner(tab.Indicator, 2)

    tab.Page, tab.Content, tab.Placeholder = buildPage(tab)

    janitor:Add(tab.Button.MouseEnter:Connect(function()
        if state.activeTab ~= tab.Id then Tween(tab.Button, 0.15, { BackgroundTransparency = 0.6 }) end
    end))
    janitor:Add(tab.Button.MouseLeave:Connect(function()
        if state.activeTab ~= tab.Id then Tween(tab.Button, 0.15, { BackgroundTransparency = 1 }) end
    end))
    janitor:Add(tab.Button.Activated:Connect(function() self:SelectTab(tab.Id) end))

    self.Tabs[tab.Id] = tab
    table.insert(self.TabOrder, tab.Id)
    return tab
end

function Hub:SelectTab(id)
    local tab = self.Tabs[id]
    if not tab or state.activeTab == id then return end

    local previous = state.activeTab and self.Tabs[state.activeTab]
    if previous then
        previous.Page.Visible = false
        styleTab(previous, false)
    end

    state.activeTab = id
    styleTab(tab, true)

    tab.Page.Position = UDim2.fromOffset(0, 12)
    tab.Page.GroupTransparency = 1
    tab.Page.Visible = true
    Tween(tab.Page, 0.28, { GroupTransparency = 0, Position = UDim2.fromOffset(0, 0) })
end

function Hub:ClearPlaceholder(id)
    local tab = self.Tabs[id]
    if tab and tab.Placeholder then
        tab.Placeholder:Destroy()
        tab.Placeholder = nil
    end
end

makeDraggable(titleBar, root)
makeDraggable(floatButton, floatButton, { OnTap = function() Hub:Restore() end })

janitor:Add(minimizeButton.Activated:Connect(function() Hub:Minimize() end))
janitor:Add(maximizeButton.Activated:Connect(function()
    if windowScale.Scale ~= 1 then Hub:SetScale(1) else Hub:SetScale(1.2) end
end))
janitor:Add(closeButton.Activated:Connect(function() Hub:Close() end))

janitor:Add(UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if gameProcessed or state.destroyed then return end
    if input.KeyCode == CONFIG.ToggleKey then Hub:Toggle() end
end))

applyLayout()
for _, def in ipairs(CONFIG.Tabs) do Hub:AddTab(def) end
applyLayout()
Hub:SelectTab(CONFIG.Tabs[1].Id)
playShow()

shared.ZyrexHub = Hub

--------------------------------------------------------------------------------
-- 6. GAME LOGIC & ADVANCED MANAGERS (v2.8.1 ENHANCED)
--------------------------------------------------------------------------------
do
    local ON_COL = Color3.fromRGB(46, 160, 90)
    local WHITE = Color3.new(1, 1, 1)
    local GREEN = Color3.fromRGB(60, 255, 90)
    local RED = Color3.fromRGB(255, 60, 60)
    local ORANGE = Color3.fromRGB(255, 140, 0)
    local GOLD = "#FFD700"
    local RANGE = 600
    local hasFP = fireproximityprompt ~= nil
    local hasFT = firetouchinterest ~= nil

    local ReplicatedLoad, GuiHandler, SoundFX, NetworkModule
    pcall(function()
        ReplicatedLoad = require(ReplicatedStorage:WaitForChild("Load", 3))
        if type(ReplicatedLoad) == "function" then
            GuiHandler = ReplicatedLoad("GuiHandler")
            SoundFX = ReplicatedLoad("SoundFX")
            NetworkModule = ReplicatedLoad("Network")
        end
    end)

    local GameLootDB
    pcall(function()
        if type(ReplicatedLoad) == "function" then
            local DB = ReplicatedLoad("Databases")
            if DB and type(DB.Get) == "function" then
                GameLootDB = DB.Get("Loot")
            end
        end
    end)

    local FALLBACK_SELL = {
        lighter = 1, rusty_lantern = 1, gas_can = 1, green_bottle = 1, shattered_bottle = 1,
        broken_bottle = 1, shattered_shades = 1, broken_bulb = 1,
        pickaxe = 3, rusty_pipe = 3, rusty_cleaver = 3, busted_boombox = 3, car_engine = 3, tire = 3,
        trophy = 5, binoculars = 5, welding_goggles = 5, smartphone = 5, smartwatch = 5, laptop = 5,
        apocalypse_helmet = 15, golden_pocket_watch = 15, golden_compass = 15,
        gold_bars = 40, pendant = 40, treasure_chest = 200,
        direwick_ticket_2026 = 7,
    }

    local FS = {
        espPlayer = false, espPrompt = false, espLoot = false, espGate = false, espTrap = false,
        speed = false, walk = 30, fly = false, flySpeed = 60, noclip = false,
        antiAfk = false, tapTp = false,
        autoLoot = false,
        autoEscape = false, autoRevive = false,
        fleeKiller = false, fleeMode = "random", -- "random" atau "player" (min 100 stud dari killer)
        autoBreakTrap = false, instantInteract = false,
        fastCrawl = false, crawlSpeed = 40,
        fullbright = false, customFov = false, fovValue = 90,
        autoClaimDaily = false, autoKillerRoulette = false,
        fastSlash = false,
    }

    local holdUp, holdDown = false, false
    local savedCF = nil
    local statusLbls = {}
    local worldItems, lastScan = {}, -10
    local esp = {}
    local lootTried, lootTakenAt = {}, {}
    local escaped = false
    local flyBV, flyBG

    janitor:Add(LocalPlayer.CharacterAdded:Connect(function() escaped = false end))
    janitor:Add(LocalPlayer:GetAttributeChangedSignal("Escaped"):Connect(function()
        if LocalPlayer:GetAttribute("Escaped") ~= true then escaped = false end
    end))

    local function alive() return not Hub.State.destroyed end
    local function char() return LocalPlayer.Character end
    local function root() local c = char() return c and c:FindFirstChild("HumanoidRootPart") end
    local function hum() local c = char() return c and c:FindFirstChildOfClass("Humanoid") end
    local function voidY() return workspace.FallenPartsDestroyHeight + 60 end
    local function setStatus(key, text)
        local l = statusLbls[key]
        if l then l.Text = text end
    end

    local function getActiveMap()
        local mapName = workspace:GetAttribute("Map")
        if type(mapName) == "string" and mapName ~= "" then
            return workspace:FindFirstChild(mapName)
        end
        return nil
    end

    local function partOf(x)
        if not x then return nil end
        if x:IsA("BasePart") then return x end
        if x:IsA("Model") then return x.PrimaryPart or x:FindFirstChildWhichIsA("BasePart", true) end
        return nil
    end

    local function posOf(x)
        if not x then return nil end
        if x:IsA("BasePart") then return x.Position end
        if x:IsA("Model") then return x:GetPivot().Position end
        return nil
    end

    local function inCharacter(inst)
        local cur = inst
        while cur and cur ~= workspace do
            if cur:IsA("Model") and cur:FindFirstChildOfClass("Humanoid") then return true end
            cur = cur.Parent
        end
        return false
    end

    local function calcCoinValue(basePrice)
        if not basePrice then return nil end
        local mult = workspace:GetAttribute("CoinMultiplier") or 1
        return math.floor(basePrice * mult)
    end

    local function getLootInfo(lootId)
        if type(lootId) ~= "string" or lootId == "" then return "?", nil end
        if GameLootDB and GameLootDB[lootId] then
            local entry = GameLootDB[lootId]
            return entry.Name or lootId, calcCoinValue(entry.SellPrice)
        end
        return lootId, calcCoinValue(FALLBACK_SELL[lootId])
    end

    local function lootVisualPart(lootObj, border)
        for _, d in ipairs(lootObj:GetDescendants()) do
            if d:IsA("BasePart") and d.Name ~= "Border" and d.Transparency < 0.95 then return d end
        end
        return border or partOf(lootObj)
    end

    local function lootAvailable(it)
        local obj = it.loot
        local border = it.border
        if not (obj and obj.Parent and border and border.Parent) then return false end
        if obj:GetAttribute("CollectedLocally") == true or obj:GetAttribute("Disabled") == true or obj:GetAttribute("Taken") == true then return false end
        local spawnPt = obj.Parent
        if spawnPt and spawnPt:GetAttribute("Disabled") == true then return false end
        local t = lootTakenAt[it.key]
        if t and os.clock() < t then return false end
        return true
    end

    local function touchPartDirect(part)
        local r = root()
        if not (r and part and part:IsA("BasePart")) then return end
        if hasFT and part.CanTouch then
            pcall(firetouchinterest, r, part, 0)
            task.wait(0.08)
            pcall(firetouchinterest, r, part, 1)
        end
    end

    local function walkTo(goal, cond)
        local t0 = os.clock()
        local bestD, stuckN = math.huge, 0
        while os.clock() - t0 < 25 do
            if not alive() or not cond() then return false end
            local r = root()
            if not r then return false end
            local d = goal - r.Position
            if d.Magnitude <= 60 then break end
            if d.Magnitude < bestD - 1 then bestD, stuckN = d.Magnitude, 0 else stuckN += 1 end
            if stuckN >= 3 then return false end
            r.CFrame = CFrame.new(r.Position + d.Unit * 60)
            r.AssemblyLinearVelocity = Vector3.zero
            task.wait(0.18)
        end
        local r = root()
        if not r then return false end
        r.CFrame = CFrame.new(goal)
        r.AssemblyLinearVelocity = Vector3.zero
        return true
    end

    local mapB = { t = -10, name = nil, minX = nil, maxX = nil, minZ = nil, maxZ = nil, maxY = nil }
    local function mapBounds()
        local mapObj = getActiveMap()
        if not mapObj then return mapB end
        if os.clock() - mapB.t < 5 and mapB.name == mapObj.Name and mapB.minX then return mapB end
        mapB.t = os.clock()
        mapB.name = mapObj.Name
        local minX, maxX, minZ, maxZ, maxY = math.huge, -math.huge, math.huge, -math.huge, -math.huge
        for _, part in ipairs(mapObj:GetDescendants()) do
            if part:IsA("BasePart") and part.CanCollide and part.Anchored then
                local pos, sz = part.Position, part.Size
                minX = math.min(minX, pos.X - sz.X / 2)
                maxX = math.max(maxX, pos.X + sz.X / 2)
                minZ = math.min(minZ, pos.Z - sz.Z / 2)
                maxZ = math.max(maxZ, pos.Z + sz.Z / 2)
                maxY = math.max(maxY, pos.Y + sz.Y / 2)
            end
        end
        if minX < maxX and minZ < maxZ then
            mapB.minX, mapB.maxX, mapB.minZ, mapB.maxZ, mapB.maxY = minX, maxX, minZ, maxZ, maxY
        end
        return mapB
    end

    local function inMap(p)
        local m = mapBounds()
        if not m.minX then return true end
        return p.X >= m.minX + 8 and p.X <= m.maxX - 8
            and p.Z >= m.minZ + 8 and p.Z <= m.maxZ - 8
            and p.Y <= m.maxY + 20
    end

    local function killerPositions()
        local out = {}
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer and plr:GetAttribute("TeamID") == "Killer" then
                local r = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
                if r then out[#out + 1] = r.Position end
            end
        end
        return out
    end

    local function nearestTo(pos, list)
        local best = math.huge
        for _, p in ipairs(list) do best = math.min(best, (p - pos).Magnitude) end
        return best
    end

    --------------------------------------------------------------------------
    -- 7. REMOTE MONITOR & KILLER HOOKS (ENHANCED FOR 2X FAST SLASH & FREEZE BRING)
    --------------------------------------------------------------------------
    local cutsceneRemotes = ReplicatedStorage:FindFirstChild("CutsceneRemotes", true)
    pcall(function()
        if cutsceneRemotes then
            local startRoulette = cutsceneRemotes:FindFirstChild("StartRoulette")
            if startRoulette and startRoulette:IsA("RemoteEvent") then
                janitor:Add(startRoulette.OnClientEvent:Connect(function(playerList, winnerIndex)
                    if FS.autoKillerRoulette and type(playerList) == "table" then
                        for idx, name in ipairs(playerList) do
                            if name == LocalPlayer.Name then
                                winnerIndex = idx
                                break
                            end
                        end
                    end
                end))
            end
        end
    end)

    -- Fungsi Fast Slash: 2x lebih cepat dengan memanggil FireServer dua kali berturut-turut
    local function triggerFastSlash()
        local c = char()
        if not c then return end
        local knife = c:FindFirstChild("Knife")
        if knife then
            local slashEvent = knife:FindFirstChild("KnifeSlashEvent")
            if slashEvent and slashEvent:IsA("RemoteEvent") then
                pcall(function()
                    slashEvent:FireServer()
                    task.wait(0.015)
                    slashEvent:FireServer()
                end)
            end
        end
    end

    janitor:Add(RunService.Heartbeat:Connect(function()
        if FS.fastSlash and LocalPlayer:GetAttribute("TeamID") == "Killer" then
            triggerFastSlash()
        end
    end))

    -- Fitur Bring All & Freeze: Menarik semua survivor tepat di depan killer dan menghentikan pergerakan mereka (freeze)
    local function bringAllPlayers()
        local r = root()
        if not r then return end
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer and plr:GetAttribute("TeamID") == "Survivor" then
                pcall(function()
                    local pr = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
                    local ph = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
                    if pr and ph and plr:GetAttribute("Dead") ~= true and plr:GetAttribute("Escaped") ~= true then
                        pr.CFrame = r.CFrame * CFrame.new(0, 0, -3)
                        pr.AssemblyLinearVelocity = Vector3.zero
                        ph.PlatformStand = true
                        task.delay(2.0, function()
                            if ph and ph.Parent then
                                ph.PlatformStand = false
                            end
                        end)
                    end
                end)
            end
        end
    end

    -- Fitur Instant Win / Slash All: Teleport ke tiap survivor, freeze, lalu habisi dengan fast slash
    local function instantWinSlashAll()
        local r = root()
        if not r then return end
        local originalCF = r.CFrame
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer and plr:GetAttribute("TeamID") == "Survivor" then
                pcall(function()
                    local pr = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
                    local ph = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
                    if pr and ph and plr:GetAttribute("Dead") ~= true and plr:GetAttribute("Escaped") ~= true then
                        r.CFrame = pr.CFrame * CFrame.new(0, 0, 2)
                        r.AssemblyLinearVelocity = Vector3.zero
                        ph.PlatformStand = true
                        task.wait(0.03)
                        triggerFastSlash()
                        task.wait(0.03)
                        ph.PlatformStand = false
                    end
                end)
            end
        end
        pcall(function()
            r.CFrame = originalCF
            r.AssemblyLinearVelocity = Vector3.zero
        end)
    end

    --------------------------------------------------------------------------
    -- 8. SURVIVAL: KABUR DARI KILLER (1-30 STUD) & AUTO REVIVE / CARRY REASON
    --------------------------------------------------------------------------
    local function teleportAwayFromKiller(K)
        local r = root()
        if not r then return end
        local pos = r.Position
        local bestSpot = nil
        local bestDist = 0

        if FS.fleeMode == "random" then
            for _ = 1, 30 do
                local ang = math.random() * math.pi * 2
                local dist = math.random(110, 200)
                local testPos = pos + Vector3.new(math.cos(ang) * dist, 0, math.sin(ang) * dist)
                if inMap(testPos) then
                    local kDist = nearestTo(testPos, K)
                    if kDist >= 100 and kDist > bestDist then
                        bestDist = kDist
                        bestSpot = testPos
                    end
                end
            end
        elseif FS.fleeMode == "player" then
            for _, plr in ipairs(Players:GetPlayers()) do
                if plr ~= LocalPlayer and plr:GetAttribute("TeamID") == "Survivor" and plr:GetAttribute("Dead") ~= true then
                    local pr = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
                    if pr then
                        local kDist = nearestTo(pr.Position, K)
                        if kDist >= 100 and kDist > bestDist then
                            bestDist = kDist
                            bestSpot = pr.Position + Vector3.new(0, 3, 0)
                        end
                    end
                end
            end
        end

        if bestSpot then
            r.CFrame = CFrame.new(bestSpot + Vector3.new(0, 3, 0))
            r.AssemblyLinearVelocity = Vector3.zero
            setStatus("escape", string.format("Kabur dari Killer! Jarak aman: %.0f stud", bestDist))
        end
    end

    task.spawn(function()
        while alive() do
            task.wait(0.1)
            if FS.fleeKiller and LocalPlayer:GetAttribute("TeamID") == "Survivor" then
                local r = root()
                if r and LocalPlayer:GetAttribute("Downed") ~= true then
                    local K = killerPositions()
                    if #K > 0 then
                        local d = nearestTo(r.Position, K)
                        if d >= 1 and d <= 30 then
                            teleportAwayFromKiller(K)
                        end
                    end
                end
            end
        end
    end)

    task.spawn(function()
        local carryingPlayer = nil
        while alive() do
            task.wait(0.3)
            pcall(function()
                if not FS.autoRevive or LocalPlayer:GetAttribute("TeamID") ~= "Survivor" then return end
                local r = root()
                if not r then return end
                local K = killerPositions()

                local holding = LocalPlayer:GetAttribute("HoldingPlayer") == true

                if holding then
                    setStatus("revive", "Membawa rekan ke area aman (min 100 stud)...")
                    local kDist = nearestTo(r.Position, K)
                    if kDist >= 100 or #K == 0 then
                        pcall(function() ReplicatedStorage.StopHolding:FireServer() end)
                        carryingPlayer = nil
                        setStatus("revive", "Rekan diturunkan di tempat aman, membiarkan pulih.")
                    end
                else
                    local targetP, targetR, targetDist = nil, nil, math.huge
                    for _, plr in ipairs(Players:GetPlayers()) do
                        if plr ~= LocalPlayer and plr:GetAttribute("TeamID") == "Survivor" and (plr:GetAttribute("Downed") == true or plr:GetAttribute("Crawling") == true) then
                            local pr = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
                            if pr then
                                local d = (pr.Position - r.Position).Magnitude
                                if d < targetDist then
                                    targetDist, targetP, targetR = d, plr, pr
                                end
                            end
                        end
                    end

                    if targetP and targetR then
                        if targetDist > 8 then
                            walkTo(targetR.Position + Vector3.new(0, 0, 3), function() return FS.autoRevive end)
                        else
                            pcall(function() ReplicatedStorage.PickUpPlayer:FireServer() end)
                            carryingPlayer = targetP
                            setStatus("revive", "Mengangkat rekan: " .. targetP.Name)
                        end
                    else
                        setStatus("revive", "Mencari rekan yang membutuhkan carry...")
                    end
                end
            end)
        end
    end)

    --------------------------------------------------------------------------
    -- 9. TRAPS, INTERACT, FULLBRIGHT, FOV, ANTI-STUCK & POSTURE LIFT
    --------------------------------------------------------------------------
    janitor:Add(LocalPlayer:GetAttributeChangedSignal("IsTrapped"):Connect(function()
        if FS.autoBreakTrap and LocalPlayer:GetAttribute("IsTrapped") then
            pcall(function()
                if SoundFX and type(SoundFX.PlaySound) == "function" then SoundFX.PlaySound("BreakTrap") end
                ReplicatedStorage.BreakFree:FireServer()
                if GuiHandler and type(GuiHandler.GetFrame) == "function" then
                    local bf = GuiHandler.GetFrame("BreakFree")
                    if bf then bf.Visible = false end
                end
            end)
        end
    end))

    pcall(function()
        if NetworkModule and type(NetworkModule.BindEvents) == "function" then
            NetworkModule.BindEvents({
                ["HighlightTrap"] = function(trapPart)
                    if trapPart and trapPart:IsA("BasePart") then
                        local hl = Instance.new("Highlight")
                        hl.FillColor = Color3.fromRGB(255, 140, 0)
                        hl.FillTransparency = 0.3
                        hl.OutlineTransparency = 0
                        hl.Parent = trapPart
                        task.delay(1.5, function() if hl and hl.Parent then hl:Destroy() end end)
                    end
                end
            })
        end
    end)

    janitor:Add(ProximityPromptService.PromptShown:Connect(function(prompt)
        if FS.instantInteract and prompt then
            pcall(function() prompt.HoldDuration = 0 end)
        end
    end))

    local origLighting = { FogEnd = Lighting.FogEnd, GlobalShadows = Lighting.GlobalShadows, Brightness = Lighting.Brightness }
    local origFov = workspace.CurrentCamera and workspace.CurrentCamera.FieldOfView or 70

    janitor:Add(function()
        Lighting.FogEnd = origLighting.FogEnd
        Lighting.GlobalShadows = origLighting.GlobalShadows
        Lighting.Brightness = origLighting.Brightness
        local cam = workspace.CurrentCamera
        if cam then cam.FieldOfView = origFov end
    end)

    janitor:Add(RunService.RenderStepped:Connect(function(dt)
        if not alive() then return end
        if FS.fullbright then
            Lighting.FogEnd = 100000
            Lighting.GlobalShadows = false
            Lighting.Brightness = 2
        else
            Lighting.FogEnd = origLighting.FogEnd
            Lighting.GlobalShadows = origLighting.GlobalShadows
            Lighting.Brightness = origLighting.Brightness
        end

        if FS.customFov then
            local cam = workspace.CurrentCamera
            if cam then cam.FieldOfView = FS.fovValue end
        end

        if FS.fastCrawl then
            local c = char()
            local h = hum()
            local r = root()
            if c and h and r and (LocalPlayer:GetAttribute("Crawling") or LocalPlayer:GetAttribute("Downed")) then
                local md = h.MoveDirection
                if md.Magnitude > 0 then
                    r.CFrame = r.CFrame + md.Unit * FS.crawlSpeed * dt
                end
            end
        end

        if FS.autoLoot then
            local h = hum()
            local r = root()
            if h and r then
                h:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
                h:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
                if r.AssemblyLinearVelocity.Magnitude < 1 and h.MoveDirection.Magnitude > 0 then
                    r.CFrame = r.CFrame + Vector3.new(0, 0.05, 0)
                end
            end
        end
    end))

    task.spawn(function()
        while alive() do
            task.wait(3)
            if FS.autoClaimDaily then
                pcall(function()
                    if NetworkModule and type(NetworkModule.InvokeServer) == "function" then
                        local info = NetworkModule.InvokeServer("GetDailyRewardInfo")
                        if info then NetworkModule.FireServer("ClaimDailyReward") end
                    end
                end)
            end
        end
    end)

    --------------------------------------------------------------------------
    -- 10. ESP MANAGER
    --------------------------------------------------------------------------
    local function scanWorld()
        local items = {}
        local mapObj = getActiveMap()

        local seenLoot = {}
        for _, lootObj in ipairs(CollectionService:GetTagged("Loot")) do
            if lootObj:IsDescendantOf(workspace) and not seenLoot[lootObj] then
                seenLoot[lootObj] = true
                local border = lootObj:FindFirstChild("Border")
                local spawnPt = lootObj.Parent
                local lootId = (spawnPt and spawnPt:GetAttribute("Loot")) or lootObj:GetAttribute("Loot") or ""
                if border and lootId ~= "" then
                    local vis = lootVisualPart(lootObj, border)
                    local name, coins = getLootInfo(lootId)
                    local valTxt = coins and string.format('<font color="%s">%s koin</font>', GOLD, tostring(coins)) or '<font color="#AAAAAA">?</font>'
                    items[#items + 1] = {
                        key = lootObj, hlTarget = lootObj, adornee = vis, kind = "loot", color = WHITE,
                        label = string.format('<font color="#FFFFFF">%s</font> | %s', name, valTxt),
                        name = name, value = coins or 0, loot = lootObj, border = border,
                    }
                end
            end
        end

        for _, obj in ipairs(workspace:GetDescendants()) do
            if obj:IsA("BasePart") and (obj.Name:lower():find("trap") or obj:GetAttribute("IsTrap")) then
                items[#items + 1] = { key = obj, hlTarget = obj, adornee = obj, kind = "trap", color = ORANGE, label = "TRAP" }
            end
        end

        local exitsParent = (mapObj and mapObj:FindFirstChild("Exits")) or mapObj or workspace
        for _, d in ipairs(exitsParent:GetDescendants()) do
            if d.Name == "ExitGateway" and d:IsA("Model") then
                local trig = d:FindFirstChild("Trigger") or partOf(d)
                if trig then
                    items[#items + 1] = { key = d, hlTarget = d, adornee = trig, kind = "gate", color = WHITE, label = "GATE", gate = d, trigger = trig }
                end
            end
        end

        local promptRoot = mapObj or workspace
        for _, d in ipairs(promptRoot:GetDescendants()) do
            if d:IsA("ProximityPrompt") and d.Enabled and not inCharacter(d) and not d:FindFirstAncestor("LootSpawns") then
                if #items < 450 then
                    local host = d.Parent
                    local ad = partOf(host)
                    if ad then
                        local label = d.ActionText ~= "" and d.ActionText or d.Name
                        if d.ObjectText ~= "" then label = label .. " / " .. d.ObjectText end
                        items[#items + 1] = { key = d, hlTarget = host, adornee = ad, kind = "prompt", color = WHITE, label = label, prompt = d }
                    end
                end
            end
        end

        return items
    end

    local function playerItems()
        local out = {}
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer then
                local c = plr.Character
                local part = c and (c:FindFirstChild("HumanoidRootPart") or partOf(c))
                if c and part and plr:GetAttribute("Dead") ~= true and plr:GetAttribute("Escaped") ~= true then
                    local team = plr:GetAttribute("TeamID")
                    local col = WHITE
                    if team == "Killer" then col = RED elseif team == "Survivor" then col = GREEN end
                    local down = plr:GetAttribute("Downed") == true
                    out[#out + 1] = {
                        key = plr, hlTarget = c, adornee = part, kind = "player", color = col,
                        label = plr.Name .. (team and (" " .. tostring(team)) or "") .. (down and " [DOWN]" or ""),
                    }
                end
            end
        end
        return out
    end

    local ESP_FLAG = { player = "espPlayer", prompt = "espPrompt", loot = "espLoot", gate = "espGate", trap = "espTrap" }

    local function clearEsp(key)
        local e = esp[key]
        if not e then return end
        esp[key] = nil
        pcall(function() e.hl:Destroy() end)
        pcall(function() e.bb:Destroy() end)
    end

    local function applyEsp(list, me)
        local seen = {}
        local exitsOpenGlobal = workspace:GetAttribute("ExitsOpen") == true
        for _, t in ipairs(list) do
            local flag = ESP_FLAG[t.kind]
            local target = t.hlTarget
            if flag and FS[flag] and target and target.Parent and t.adornee and t.adornee.Parent
                and (t.kind ~= "loot" or lootAvailable(t)) then
                local pos = posOf(t.adornee) or posOf(target)
                local d = (me and pos) and (pos - me).Magnitude or 0
                if d <= RANGE then
                    if t.kind == "gate" then
                        local open = t.gate:GetAttribute("Open") == true or exitsOpenGlobal
                        t.color = open and GREEN or RED
                        t.label = "GATE " .. (open and "BUKA" or "TUTUP")
                    end
                    seen[t.key] = true
                    local e = esp[t.key]
                    if not e or e.target ~= target or not e.hl.Parent then
                        clearEsp(t.key)
                        local hl = Instance.new("Highlight")
                        hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                        hl.FillTransparency = 0.65
                        hl.Adornee = target
                        hl.Parent = target
                        local bb = Instance.new("BillboardGui")
                        bb.Size = UDim2.fromOffset(220, 22)
                        bb.StudsOffset = Vector3.new(0, 2.5, 0)
                        bb.AlwaysOnTop = true
                        bb.Adornee = t.adornee
                        bb.Parent = t.adornee
                        local lbl = Instance.new("TextLabel")
                        lbl.Size = UDim2.fromScale(1, 1)
                        lbl.BackgroundTransparency = 1
                        lbl.Font = Theme.FontBold
                        lbl.TextSize = 11
                        lbl.TextStrokeTransparency = 0
                        lbl.RichText = true
                        lbl.Parent = bb
                        e = { hl = hl, bb = bb, lbl = lbl, target = target }
                        esp[t.key] = e
                    end
                    e.hl.FillColor = t.color
                    e.hl.OutlineColor = t.color
                    e.lbl.TextColor3 = t.color
                    e.lbl.Text = string.format("%s  %.0fm", t.label, d)
                end
            end
        end
        for key in pairs(esp) do
            if not seen[key] then clearEsp(key) end
        end
    end

    janitor:Add(function() for key in pairs(esp) do clearEsp(key) end end)

    task.spawn(function()
        while alive() do
            task.wait(0.3)
            pcall(function()
                if os.clock() - lastScan >= 1.2 then
                    lastScan = os.clock()
                    worldItems = scanWorld()
                end
                local list = playerItems()
                for _, it in ipairs(worldItems) do list[#list + 1] = it end
                local r = root()
                applyEsp(list, r and r.Position or nil)
            end)
        end
    end)

    --------------------------------------------------------------------------
    -- 11. MOVEMENT MANAGER (SAFE NOCLIP & COLLISION RESTORE)
    --------------------------------------------------------------------------
    local function stopFly()
        if flyBV then pcall(function() flyBV:Destroy() end) flyBV = nil end
        if flyBG then pcall(function() flyBG:Destroy() end) flyBG = nil end
        local h = hum()
        if h then h.PlatformStand = false end
    end

    local function startFly(r, h)
        stopFly()
        flyBV = Instance.new("BodyVelocity")
        flyBV.MaxForce = Vector3.new(1, 1, 1) * 1e9
        flyBV.Velocity = Vector3.zero
        flyBV.Parent = r
        flyBG = Instance.new("BodyGyro")
        flyBG.MaxTorque = Vector3.new(1, 1, 1) * 1e9
        flyBG.P = 9e4
        flyBG.CFrame = r.CFrame
        flyBG.Parent = r
        h.PlatformStand = true
    end

    janitor:Add(RunService.Heartbeat:Connect(function(dt)
        if not alive() then return end
        local c = char()
        local h, r = hum(), root()
        if not (c and h and r) or h.Health <= 0 then return end
        local cam = workspace.CurrentCamera
        if FS.speed and not FS.fly then
            local md = h.MoveDirection
            if md.Magnitude > 0.01 then
                r.CFrame = r.CFrame + md.Unit * FS.walk * dt
            end
        end
        if FS.fly and cam then
            if not (flyBV and flyBV.Parent) then startFly(r, h) end
            if flyBV and flyBG then
                h.PlatformStand = true
                local dir, md = Vector3.zero, h.MoveDirection
                if md.Magnitude > 0 then
                    local lv = cam.CFrame:VectorToObjectSpace(md)
                    dir = cam.CFrame.RightVector * lv.X + cam.CFrame.LookVector * -lv.Z
                end
                dir = dir + Vector3.new(0, (holdUp and 1 or 0) - (holdDown and 1 or 0), 0)
                flyBV.Velocity = dir.Magnitude > 0.01 and dir.Unit * FS.flySpeed or Vector3.zero
                local look = cam.CFrame.LookVector
                local flat = Vector3.new(look.X, 0, look.Z)
                if flat.Magnitude > 0.01 then
                    flyBG.CFrame = CFrame.lookAt(r.Position, r.Position + flat)
                end
            end
        elseif flyBV then
            stopFly()
        end
    end))

    local ncOrig = {}
    janitor:Add(RunService.Stepped:Connect(function()
        if not alive() then return end
        local c = char()
        if FS.noclip and c then
            for _, p in ipairs(c:GetDescendants()) do
                if p:IsA("BasePart") then
                    if ncOrig[p] == nil then ncOrig[p] = p.CanCollide end
                    p.CanCollide = false
                end
            end
        elseif next(ncOrig) then
            for p, originalCanCollide in pairs(ncOrig) do
                if p.Parent then p.CanCollide = originalCanCollide end
            end
            table.clear(ncOrig)
        end
    end))

    --------------------------------------------------------------------------
    -- 12. AUTOMATION MANAGER (AUTO LOOT & ESCAPE)
    --------------------------------------------------------------------------
    task.spawn(function()
        while alive() do
            task.wait(0.5)
            if FS.autoLoot and root() then
                if LocalPlayer:GetAttribute("TeamID") == "Killer" then
                    setStatus("auto", "loot nonaktif saat jadi Killer")
                else
                    local now = os.clock()
                    local r = root()
                    local best, bestScore
                    for _, it in ipairs(worldItems) do
                        if it.kind == "loot" and lootAvailable(it) and (lootTried[it.key] or 0) < now then
                            local pos = posOf(it.border)
                            if pos then
                                local score = (it.value or 0) * 1000 - (pos - r.Position).Magnitude
                                if not bestScore or score > bestScore then
                                    bestScore, best = score, it
                                end
                            end
                        end
                    end
                    if best and best.border and best.border.Parent then
                        lootTried[best.key] = now + 2.5
                        setStatus("auto", string.format("menuju %s (%d koin)", best.name, best.value or 0))
                        local targetPos = best.border.Position + Vector3.new(0, 1.5, 0)
                        if walkTo(targetPos, function() return FS.autoLoot and lootAvailable(best) end) then
                            local curR = root()
                            if curR and best.border and best.border.Parent then
                                curR.CFrame = best.border.CFrame
                                curR.AssemblyLinearVelocity = Vector3.zero
                                touchPartDirect(best.border)
                            end
                            lootTakenAt[best.key] = os.clock() + 30
                            setStatus("auto", "diambil: " .. best.name)
                        end
                    else
                        setStatus("auto", "loot habis / menunggu respawn")
                    end
                end
            end
        end
    end)

    task.spawn(function()
        while alive() do
            task.wait(0.4)
            if FS.autoEscape and root() then
                local isEscapedAttr = LocalPlayer:GetAttribute("Escaped") == true
                local exitsOpenGlobal = workspace:GetAttribute("ExitsOpen") == true
                local K = killerPositions()
                local inRound = #K > 0 or exitsOpenGlobal

                if not inRound and escaped then escaped = false end
                if not isEscapedAttr and escaped then escaped = false end

                if isEscapedAttr or escaped then
                    escaped = true
                    setStatus("escape", "sudah escape, menunggu ronde berikutnya...")
                else
                    local r = root()
                    local bestGate, bestTrig, bestDist = nil, nil, math.huge
                    local anyGateFound = false

                    for _, it in ipairs(worldItems) do
                        if it.kind == "gate" and it.gate and it.gate.Parent then
                            anyGateFound = true
                            local isOpen = it.gate:GetAttribute("Open") == true or exitsOpenGlobal
                            local trig = it.gate:FindFirstChild("Trigger") or it.trigger
                            if isOpen and trig and trig.Parent then
                                local d = (trig.Position - r.Position).Magnitude
                                if d < bestDist then
                                    bestDist, bestGate, bestTrig = d, it.gate, trig
                                end
                            end
                        end
                    end

                    if bestGate and bestTrig then
                        setStatus("escape", string.format("gerbang buka (%.0fm), menuju...", bestDist))
                        if walkTo(bestTrig.Position, function() return FS.autoEscape and LocalPlayer:GetAttribute("Escaped") ~= true and not escaped end) then
                            local curR = root()
                            if curR and bestTrig.Parent then
                                curR.CFrame = bestTrig.CFrame
                                curR.AssemblyLinearVelocity = Vector3.zero
                                touchPartDirect(bestTrig)
                            end
                            if LocalPlayer:GetAttribute("Escaped") == true then
                                escaped = true
                                setStatus("escape", "berhasil escape!")
                            end
                        end
                    elseif anyGateFound then
                        setStatus("escape", "gerbang masih tertutup")
                    else
                        setStatus("escape", "menunggu ronde / gerbang")
                    end
                end
            end
        end
    end)

    --------------------------------------------------------------------------
    -- 13. UI BUILDER (TABS & COMPONENTS)
    --------------------------------------------------------------------------
    local function row(parent, order, label, key, onChange)
        local b = Create("TextButton", {
            LayoutOrder = order,
            Size = UDim2.new(1, 0, 0, 36),
            BackgroundColor3 = FS[key] and ON_COL or Theme.SurfaceLight,
            AutoButtonColor = false,
            Font = Theme.FontMedium,
            TextSize = 13,
            TextColor3 = Theme.Text,
            Text = label .. ": " .. (FS[key] and "ON" or "OFF"),
            Parent = parent,
        })
        Util.Corner(b, 8)
        janitor:Add(b.Activated:Connect(function()
            FS[key] = not FS[key]
            b.Text = label .. ": " .. (FS[key] and "ON" or "OFF")
            b.BackgroundColor3 = FS[key] and ON_COL or Theme.SurfaceLight
            local sk = ({ autoLoot = "auto", autoEscape = "escape", autoRevive = "revive" })[key]
            if sk and not FS[key] then setStatus(sk, "nonaktif") end
            if onChange then pcall(onChange, FS[key]) end
        end))
        return b
    end

    local function stepRow(parent, order, label, key, step, lo, hi)
        local f = Create("Frame", {
            LayoutOrder = order,
            Size = UDim2.new(1, 0, 0, 32),
            BackgroundTransparency = 1,
            Parent = parent,
        })
        local txt = Create("TextLabel", {
            Size = UDim2.new(1, -70, 1, 0),
            BackgroundTransparency = 1,
            Font = Theme.FontRegular,
            TextSize = 13,
            TextColor3 = Theme.TextDim,
            TextXAlignment = Enum.TextXAlignment.Left,
            Parent = f,
        })
        local function refresh() txt.Text = label .. ": " .. tostring(FS[key]) end
        local function mkStep(text, x)
            local b = Create("TextButton", {
                Position = UDim2.new(1, x, 0, 2),
                Size = UDim2.fromOffset(30, 28),
                BackgroundColor3 = Theme.SurfaceLight,
                AutoButtonColor = false,
                Font = Theme.FontBold,
                TextSize = 14,
                TextColor3 = Theme.Text,
                Text = text,
                Parent = f,
            })
            Util.Corner(b, 6)
            return b
        end
        local minus, plus = mkStep("-", -64), mkStep("+", -30)
        janitor:Add(minus.Activated:Connect(function()
            FS[key] = math.max(lo, FS[key] - step)
            refresh()
        end))
        janitor:Add(plus.Activated:Connect(function()
            FS[key] = math.min(hi, FS[key] + step)
            refresh()
        end))
        refresh()
        return f
    end

    local function btn(parent, order, text, fn)
        local b = UI.Button(parent, text, fn, janitor)
        b.LayoutOrder = order
        return b
    end

    local function holdBtn(parent, text, x, which)
        local b = Create("TextButton", {
            Position = UDim2.new(x, x == 0 and 0 or 3, 0, 0),
            Size = UDim2.new(0.5, -3, 0, 34),
            BackgroundColor3 = Theme.SurfaceLight,
            AutoButtonColor = false,
            Font = Theme.FontMedium,
            TextSize = 13,
            TextColor3 = Theme.Text,
            Text = text,
            Parent = parent,
        })
        Util.Corner(b, 6)
        local function down(i)
            return i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch
        end
        janitor:Add(b.InputBegan:Connect(function(i)
            if down(i) then
                if which == "up" then holdUp = true else holdDown = true end
            end
        end))
        janitor:Add(b.InputEnded:Connect(function(i)
            if down(i) then
                if which == "up" then holdUp = false else holdDown = false end
            end
        end))
    end

    local function noteLabel(parent, text, order)
        return UI.Label(parent, text, { Color = Theme.TextDim, Size = 12, Order = order })
    end

    local function openTab(id, title)
        local tab = Hub:AddTab({ Id = id, Title = title })
        Hub:ClearPlaceholder(id)
        return tab.Content
    end

    -- Tab 1: Home
    local homeContent = openTab("Home", "Home")
    local profileCard = UI.Section(homeContent, "Profile", 1)
    UI.Label(profileCard, string.format("Hello, %s", LocalPlayer.Name), { Bold = true, Size = 16, Color = Theme.Text })
    UI.Label(profileCard, string.format("%s — %s", LocalPlayer.Name, CONFIG.Title), { Size = 12, Color = Theme.TextDim })

    local serverCard = UI.Section(homeContent, "Server Information", 2)
    UI.Label(serverCard, string.format("Game: %s", CONFIG.Title), { Size = 13, Color = Theme.Text })
    UI.Label(serverCard, string.format("Players: %d / %d", #Players:GetPlayers(), Players.MaxPlayers), { Size = 13, Color = Theme.Text })
    UI.Label(serverCard, string.format("PlaceId: %s", tostring(game.PlaceId)), { Size = 13, Color = Theme.TextDim })

    -- Tab 2: ESP
    local espContent = openTab("ESP", "ESP")
    local espCard = UI.Section(espContent, "Tampilkan (ESP)", 1)
    row(espCard, 1, "PLAYER ESP", "espPlayer")
    row(espCard, 2, "PROMPT ESP", "espPrompt")
    row(espCard, 3, "LOOT ESP (Database + Koin)", "espLoot")
    row(espCard, 4, "GATE ESP (ExitGateway)", "espGate")
    row(espCard, 5, "TRAP ESP (Oranye Permanent)", "espTrap")
    noteLabel(espCard, "Merah = Killer / Gate Tutup, Hijau = Survivor / Gate Buka, Oranye = Trap.", 6)

    -- Tab 3: Movement
    local mvContent = openTab("Movement", "Movement")
    local mvCard = UI.Section(mvContent, "Gerak & Kecepatan", 1)
    row(mvCard, 1, "SPEED (CFrame)", "speed")
    stepRow(mvCard, 2, "Kecepatan Walk", "walk", 5, 10, 150)
    row(mvCard, 3, "FAST CRAWL / DOWNED (CFrame)", "fastCrawl")
    stepRow(mvCard, 4, "Kecepatan Crawl", "crawlSpeed", 5, 12, 120)
    row(mvCard, 5, "FLY", "fly", function(on) if not on then stopFly() end end)
    stepRow(mvCard, 6, "Kecepatan Fly", "flySpeed", 10, 20, 300)
    local holdRow = Create("Frame", {
        LayoutOrder = 7,
        Size = UDim2.new(1, 0, 0, 34),
        BackgroundTransparency = 1,
        Parent = mvCard,
    })
    holdBtn(holdRow, "UP (tahan)", 0, "up")
    holdBtn(holdRow, "DOWN (tahan)", 0.5, "down")

    local visCard = UI.Section(mvContent, "Visual & Kamera", 2)
    row(visCard, 1, "FULLBRIGHT (Hapus Gelap/Kabut)", "fullbright")
    row(visCard, 2, "CUSTOM FOV", "customFov")
    stepRow(visCard, 3, "Field of View", "fovValue", 5, 70, 120)

    local miscCard = UI.Section(mvContent, "Lainnya", 3)
    row(miscCard, 1, "NOCLIP (Collision asli dipulihkan)", "noclip")
    row(miscCard, 2, "ANTI AFK", "antiAfk")
    row(miscCard, 3, "TAP TP (tap di dunia)", "tapTp")

    -- Tab 4: Killer
    local killerContent = openTab("Killer", "Killer")
    local killerCard = UI.Section(killerContent, "Killer Power & Cutscene", 1)
    row(killerCard, 1, "FAST SLASH 2X (Double Hit Frekuensi)", "fastSlash")
    btn(killerCard, 2, "BRING ALL PLAYERS & FREEZE (Tarik ke Killer)", function() bringAllPlayers() end)
    btn(killerCard, 3, "INSTANT WIN / SLASH ALL (Slash Semua)", function() instantWinSlashAll() end)
    noteLabel(killerCard, "Fitur Killer v2.8.1: Bring All otomatis membekukan survivor (PlatformStand) agar mudah di-slash.", 4)

    -- Tab 5: Auto
    local auContent = openTab("Auto", "Auto")
    local auCard = UI.Section(auContent, "Fitur Otomatis", 1)
    row(auCard, 1, "INSTANT INTERACT (Hold = 0)", "instantInteract")
    row(auCard, 2, "AUTO LOOT (Border, Anti-Stuck Posture)", "autoLoot")
    row(auCard, 3, "AUTO ESCAPE (Reset per ronde)", "autoEscape")
    row(auCard, 4, "AUTO CLAIM DAILY REWARD", "autoClaimDaily")
    row(auCard, 5, "AUTO KILLER ROULETTE (Selalu jadi Killer)", "autoKillerRoulette")
    statusLbls.auto = noteLabel(auCard, "status: siap", 6)
    statusLbls.escape = noteLabel(auCard, "escape: siap", 7)

    -- Tab 6: Survival
    local svContent = openTab("Survival", "Survival")
    local svCard = UI.Section(svContent, "Survival & Melarikan Diri", 1)
    row(svCard, 1, "AUTO BREAK TRAP (Tanpa spam spasi)", "autoBreakTrap")
    row(svCard, 2, "AUTO CARRY & REVIVE (Angkat rekan downed & drop di area aman 100+ stud)", "autoRevive")
    row(svCard, 3, "KABUR DARI KILLER (1-30 stud ke jarak 100+ stud)", "fleeKiller")
    local modeBtn
    modeBtn = btn(svCard, 4, "Mode Kabur: " .. (FS.fleeMode == "random" and "RANDOM (100+ stud)" or "KE PEMAIN LAIN (100+ stud)"), function()
        FS.fleeMode = FS.fleeMode == "random" and "player" or "random"
        modeBtn.Text = "Mode Kabur: " .. (FS.fleeMode == "random" and "RANDOM (100+ stud)" or "KE PEMAIN LAIN (100+ stud)")
    end)
    statusLbls.revive = noteLabel(svCard, "survival: siap", 5)
end

do
    local Theme, UI = Hub.Theme, Hub.UI
    local content = Hub:AddTab({ Id = "Settings", Title = "Settings", Icon = "⚙️" }).Content
    Hub:ClearPlaceholder("Settings")
    local card = UI.Section(content, "Tampilan & Konfigurasi", 1)
    local function btn(order, text, fn)
        local b = UI.Button(card, text, fn, Hub.Janitor)
        b.LayoutOrder = order
    end
    btn(1, "Skala -", function() Hub:SetScale(Hub.State.userScale - 0.1) end)
    btn(2, "Skala +", function() Hub:SetScale(Hub.State.userScale + 0.1) end)
    btn(3, "Transparansi -", function() Hub:SetTransparency(Hub.State.windowTransparency - 0.1) end)
    btn(4, "Transparansi +", function() Hub:SetTransparency(Hub.State.windowTransparency + 0.1) end)
    UI.Label(card, "PC: tekan RightShift untuk sembunyikan/tampilkan.", { Color = Theme.TextDim, Size = 12, Order = 5 })
end

return Hub
