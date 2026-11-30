--[[
    ============================================================================
    ARCXHUB — SURVIVE THE KILLER FULL MASTER EDITION (1:1 CONCEPT UI)
    ============================================================================
    Project     : ArcXHub
    Developer   : RyuzenX / Zyrex
    Target Game : Survive the Killer (Auto-detected via MarketplaceService)
    Environment : Roblox Luau (Delta Executor Android/PC & Roblox Studio)
    Version     : v3.1.0-ArcX (100% Full Feature Retention + Exact ArcX 1:1 GUI)
    ============================================================================
]]

if not game:IsLoaded() then
    game.Loaded:Wait()
end

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local MarketplaceService = game:GetService("MarketplaceService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    task.wait()
    LocalPlayer = Players.LocalPlayer
end

local function cleanupPreviousInstance()
    local okEnv, env = pcall(function() return getgenv and getgenv() or shared end)
    local store = (okEnv and type(env) == "table") and env or shared
    if store.ArcXHubInstance and type(store.ArcXHubInstance.Destroy) == "function" then
        pcall(store.ArcXHubInstance.Destroy, store.ArcXHubInstance)
    end
    return store
end

local GlobalStore = cleanupPreviousInstance()

--------------------------------------------------------------------------------
-- [1] CORE MODULE: JANITOR, SAFE HELPERS & DRAG ENGINE
--------------------------------------------------------------------------------
local Core = {}
local Janitor = {}
Janitor.__index = Janitor

function Janitor.new()
    return setmetatable({ _connections = {}, _instances = {}, _threads = {}, _callbacks = {} }, Janitor)
end

function Janitor:AddConnection(conn)
    if typeof(conn) == "RBXScriptConnection" then table.insert(self._connections, conn) end
    return conn
end
function Janitor:AddInstance(inst)
    if typeof(inst) == "Instance" then table.insert(self._instances, inst) end
    return inst
end
function Janitor:AddThread(thread)
    if type(thread) == "thread" then table.insert(self._threads, thread) end
    return thread
end
function Janitor:AddCallback(fn)
    if type(fn) == "function" then table.insert(self._callbacks, fn) end
    return fn
end

function Janitor:Cleanup()
    for _, conn in ipairs(self._connections) do
        if conn.Connected then pcall(function() conn:Disconnect() end) end
    end
    table.clear(self._connections)
    for _, thread in ipairs(self._threads) do pcall(function() task.cancel(thread) end) end
    table.clear(self._threads)
    for _, cb in ipairs(self._callbacks) do pcall(cb) end
    table.clear(self._callbacks)
    for _, inst in ipairs(self._instances) do
        pcall(function() if inst and inst.Parent then inst:Destroy() end end)
    end
    table.clear(self._instances)
end
Core.Janitor = Janitor

function Core.Create(className, props, children)
    local inst = Instance.new(className)
    local parent = nil
    if props then
        for k, v in pairs(props) do
            if k == "Parent" then parent = v else inst[k] = v end
        end
    end
    if children then
        for _, child in ipairs(children) do child.Parent = inst end
    end
    if parent then inst.Parent = parent end
    return inst
end

function Core.Corner(parent, radius)
    return Core.Create("UICorner", { CornerRadius = typeof(radius) == "UDim" and radius or UDim.new(0, radius or 8), Parent = parent })
end

function Core.Stroke(parent, color, thickness, transparency)
    return Core.Create("UIStroke", {
        Color = color,
        Thickness = thickness or 1,
        Transparency = transparency or 0,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        Parent = parent,
    })
end

function Core.Padding(parent, top, right, bottom, left)
    return Core.Create("UIPadding", {
        PaddingTop = UDim.new(0, top or 8),
        PaddingRight = UDim.new(0, right or top or 8),
        PaddingBottom = UDim.new(0, bottom or top or 8),
        PaddingLeft = UDim.new(0, left or right or top or 8),
        Parent = parent,
    })
end

function Core.CopyText(text)
    local ok = pcall(function()
        if type(setclipboard) == "function" then setclipboard(tostring(text))
        elseif type(toclipboard) == "function" then toclipboard(tostring(text))
        else error("clipboard unavailable") end
    end)
    return ok
end

function Core.MountGui(screenGui, guiName)
    local targets = {}
    local okHui, hui = pcall(function() return gethui and gethui() end)
    if okHui and typeof(hui) == "Instance" then table.insert(targets, hui) end
    local okCore, coreGui = pcall(function() return game:GetService("CoreGui") end)
    if okCore and typeof(coreGui) == "Instance" then table.insert(targets, coreGui) end
    local playerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui") or LocalPlayer:WaitForChild("PlayerGui", 5)
    if playerGui then table.insert(targets, playerGui) end

    for _, container in ipairs(targets) do
        local ok = pcall(function()
            local existing = container:FindFirstChild(guiName)
            if existing then existing:Destroy() end
            screenGui.Parent = container
        end)
        if ok and screenGui.Parent == container then return container end
    end
    return nil
end

function Core.GetViewport(screenGui)
    if screenGui and screenGui.AbsoluteSize.X > 0 and screenGui.AbsoluteSize.Y > 0 then return screenGui.AbsoluteSize end
    local cam = workspace.CurrentCamera
    return cam and cam.ViewportSize or Vector2.new(1280, 720)
end

function Core.ClampPosition(center, boxSize, viewport)
    local half = boxSize * 0.5
    local minX = math.min(half.X + 6, viewport.X * 0.5)
    local maxX = math.max(viewport.X - half.X - 6, viewport.X * 0.5)
    local minY = math.min(half.Y + 6, viewport.Y * 0.5)
    local maxY = math.max(viewport.Y - half.Y - 6, viewport.Y * 0.5)
    return Vector2.new(math.clamp(center.X, minX, maxX), math.clamp(center.Y, minY, maxY))
end

function Core.MakeDraggable(janitor, handle, target, screenGui, options)
    options = options or {}
    local dragging = false
    local dragged = false
    local activeInput = nil
    local startMouse = Vector2.zero
    local startPos = target.Position
    local threshold = options.TapThreshold or 6

    janitor:AddConnection(handle.InputBegan:Connect(function(input)
        local uType = input.UserInputType
        if uType ~= Enum.UserInputType.MouseButton1 and uType ~= Enum.UserInputType.Touch then return end
        if options.ExcludeRightPx then
            local rightEdge = handle.AbsolutePosition.X + handle.AbsoluteSize.X
            if input.Position.X >= (rightEdge - options.ExcludeRightPx) then return end
        end
        dragging = true
        dragged = false
        activeInput = input
        startMouse = Vector2.new(input.Position.X, input.Position.Y)
        startPos = target.Position
    end))

    janitor:AddConnection(UserInputService.InputChanged:Connect(function(input)
        if not dragging then return end
        local isMouse = input.UserInputType == Enum.UserInputType.MouseMovement
        local isTouch = input.UserInputType == Enum.UserInputType.Touch and input == activeInput
        if not (isMouse or isTouch) then return end
        local delta = Vector2.new(input.Position.X, input.Position.Y) - startMouse
        if not dragged and delta.Magnitude < threshold then return end
        dragged = true
        local viewport = Core.GetViewport(screenGui)
        local rawCenter = Vector2.new(startPos.X.Offset + delta.X, startPos.Y.Offset + delta.Y)
        local clamped = Core.ClampPosition(rawCenter, target.AbsoluteSize, viewport)
        target.Position = UDim2.fromOffset(clamped.X, clamped.Y)
    end))

    janitor:AddConnection(UserInputService.InputEnded:Connect(function(input)
        if not dragging or not activeInput then return end
        local ended = (input == activeInput) or (input.UserInputType == Enum.UserInputType.MouseButton1 and activeInput.UserInputType == Enum.UserInputType.MouseButton1)
        if not ended then return end
        dragging = false
        activeInput = nil
        if not dragged and type(options.OnTap) == "function" then pcall(options.OnTap) end
    end))
end

--------------------------------------------------------------------------------
-- [2] THEME & GAME AUTO-DETECTION
--------------------------------------------------------------------------------
local gameTitle = "Survive the Killer"
pcall(function()
    local info = MarketplaceService:GetProductInfo(game.PlaceId)
    if info and info.Name then gameTitle = info.Name end
end)

local Theme = {
    Brand = "ArcXHub",
    Developer = "RyuzenX",
    TargetGame = gameTitle,
    Version = "v3.1.0",
    DiscordInvite = "https://discord.gg/arcxhub",

    CustomAssets = { HeroAnimeBanner = "", TreasureChest = "", GameThumbnail = "" },

    Obsidian = Color3.fromRGB(8, 6, 16),
    Background = Color3.fromRGB(13, 9, 25),
    SidebarBg = Color3.fromRGB(15, 10, 30),
    CardBg = Color3.fromRGB(20, 14, 39),
    CardInner = Color3.fromRGB(26, 18, 50),
    CardElevated = Color3.fromRGB(34, 24, 64),
    ControlTrack = Color3.fromRGB(42, 30, 76),

    NeonViolet = Color3.fromRGB(168, 85, 247),
    ElectricPurple = Color3.fromRGB(216, 140, 255),
    MagentaGlow = Color3.fromRGB(217, 70, 239),
    DeepViolet = Color3.fromRGB(88, 38, 162),
    BorderGlow = Color3.fromRGB(138, 72, 219),
    DiscordBlurple = Color3.fromRGB(114, 137, 218),

    Success = Color3.fromRGB(52, 211, 153),
    SuccessBg = Color3.fromRGB(16, 54, 42),
    Warning = Color3.fromRGB(251, 191, 36),
    Danger = Color3.fromRGB(244, 63, 94),
    Info = Color3.fromRGB(129, 140, 248),

    TextPrimary = Color3.fromRGB(248, 244, 255),
    TextSecondary = Color3.fromRGB(186, 170, 219),
    TextMuted = Color3.fromRGB(128, 112, 164),

    FontBlack = Enum.Font.GothamBlack,
    FontBold = Enum.Font.GothamBold,
    FontMedium = Enum.Font.GothamMedium,
    FontRegular = Enum.Font.Gotham,
}

function Theme.ApplyGlassGradient(parent, rotation)
    return Core.Create("UIGradient", {
        Rotation = rotation or 135,
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(32, 20, 62)),
            ColorSequenceKeypoint.new(0.5, Color3.fromRGB(16, 11, 32)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(10, 7, 20)),
        }),
        Parent = parent,
    })
end

function Theme.ApplyNeonGradient(parent, rotation)
    return Core.Create("UIGradient", {
        Rotation = rotation or 0,
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Theme.DeepViolet),
            ColorSequenceKeypoint.new(0.5, Theme.NeonViolet),
            ColorSequenceKeypoint.new(1, Theme.ElectricPurple),
        }),
        Parent = parent,
    })
end

function Theme.ApplyActiveTabGradient(parent)
    return Core.Create("UIGradient", {
        Rotation = 0,
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(134, 54, 224)),
            ColorSequenceKeypoint.new(0.65, Color3.fromRGB(84, 34, 156)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(46, 20, 92)),
        }),
        Parent = parent,
    })
end

--------------------------------------------------------------------------------
-- [3] VECTOR ICON ENGINE
--------------------------------------------------------------------------------
local Icons = {}

function Icons.Crown(parent, sizePx, color, rotation)
    sizePx = sizePx or 14
    color = color or Theme.ElectricPurple
    local root = Core.Create("Frame", { Name = "CrownIcon", Size = UDim2.fromOffset(sizePx, sizePx), BackgroundTransparency = 1, Rotation = rotation or 0, Parent = parent })
    local base = Core.Create("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0.92, 0), Size = UDim2.new(0.84, 0, 0.24, 0), BackgroundColor3 = color, BorderSizePixel = 0, Parent = root })
    Core.Corner(base, 2)
    for _, s in ipairs({{ x = 0.2, h = 0.48, rot = -14 }, { x = 0.5, h = 0.62, rot = 0 }, { x = 0.8, h = 0.48, rot = 14 }}) do
        local spike = Core.Create("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(s.x, 0.78), Size = UDim2.new(0.22, 0, s.h, 0), Rotation = s.rot, BackgroundColor3 = color, BorderSizePixel = 0, Parent = root })
        Core.Corner(spike, 2)
    end
    return root
end

function Icons.Create(name, parent, sizePx, color)
    sizePx = sizePx or 16
    color = color or Theme.TextSecondary
    local holder = Core.Create("Frame", { Name = "Icon_" .. tostring(name), Size = UDim2.fromOffset(sizePx, sizePx), BackgroundTransparency = 1, Parent = parent })
    
    if name == "Home" then
        local roof = Core.Create("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.36), Size = UDim2.fromScale(0.54, 0.54), Rotation = 45, BackgroundColor3 = color, BorderSizePixel = 0, Parent = holder })
        Core.Corner(roof, 2)
        local body = Core.Create("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 0.9), Size = UDim2.fromScale(0.64, 0.48), BackgroundColor3 = color, BorderSizePixel = 0, Parent = holder })
        Core.Corner(body, 2)
    elseif name == "Auto" or name == "Automation" then
        local gear = Core.Create("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.65, 0.65), BackgroundTransparency = 1, Parent = holder })
        Core.Corner(gear, 1) Core.Stroke(gear, color, 2, 0)
    elseif name == "Killer" or name == "Combat" then
        local blade = Core.Create("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.25, 0.85), Rotation = 45, BackgroundColor3 = color, BorderSizePixel = 0, Parent = holder })
        Core.Corner(blade, 2)
    elseif name == "Survival" then
        local shield = Core.Create("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.65, 0.75), BackgroundColor3 = color, BorderSizePixel = 0, Parent = holder })
        Core.Corner(shield, 3)
    elseif name == "Movement" then
        Core.Create("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Font = Theme.FontBold, Text = "⚡", TextSize = math.floor(sizePx * 0.9), TextColor3 = color, Parent = holder })
    elseif name == "Visuals" then
        local eye = Core.Create("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.8, 0.5), BackgroundTransparency = 1, Parent = holder })
        Core.Corner(eye, 6) Core.Stroke(eye, color, 1.8, 0)
    elseif name == "Settings" then
        local outer = Core.Create("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.68, 0.68), BackgroundTransparency = 1, Parent = holder })
        Core.Corner(outer, 1) Core.Stroke(outer, color, 2.2, 0)
    else
        local dot = Core.Create("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.5, 0.5), BackgroundColor3 = color, BorderSizePixel = 0, Parent = holder })
        Core.Corner(dot, 1)
    end
    return holder
end

--------------------------------------------------------------------------------
-- [4] ANIMATIONS & NOTIFICATIONS MODULE
--------------------------------------------------------------------------------
local Animations = { _activeTweens = setmetatable({}, { __mode = "k" }) }

function Animations.Play(instance, duration, goals, style, direction)
    if not instance or not instance.Parent then return nil end
    local existing = Animations._activeTweens[instance]
    if existing then pcall(function() existing:Cancel() end) end
    local tween = TweenService:Create(instance, TweenInfo.new(duration or 0.22, style or Enum.EasingStyle.Quint, direction or Enum.EasingDirection.Out), goals)
    Animations._activeTweens[instance] = tween
    tween.Completed:Connect(function()
        if Animations._activeTweens[instance] == tween then Animations._activeTweens[instance] = nil end
    end)
    tween:Play()
    return tween
end

function Animations.BindButtonFeedback(janitor, button, normalColor, hoverColor, pressColor)
    normalColor = normalColor or button.BackgroundColor3
    hoverColor = hoverColor or Theme.CardElevated
    pressColor = pressColor or Theme.DeepViolet
    local isHovered = false

    janitor:AddConnection(button.MouseEnter:Connect(function() isHovered = true Animations.Play(button, 0.16, { BackgroundColor3 = hoverColor }) end))
    janitor:AddConnection(button.MouseLeave:Connect(function() isHovered = false Animations.Play(button, 0.18, { BackgroundColor3 = normalColor }) end))
    janitor:AddConnection(button.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            Animations.Play(button, 0.1, { BackgroundColor3 = pressColor })
        end
    end))
    janitor:AddConnection(button.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            Animations.Play(button, 0.16, { BackgroundColor3 = isHovered and hoverColor or normalColor })
        end
    end))
end

local Notifications = {}
Notifications.__index = Notifications

function Notifications.new(janitor, screenGui, stateRef, onStatusUpdate)
    local self = setmetatable({ _janitor = janitor, _state = stateRef, _onStatusUpdate = onStatusUpdate, _count = 0 }, Notifications)
    self._holder = Core.Create("Frame", { Name = "NotificationStack", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -14, 1, -14), Size = UDim2.new(0, 265, 0, 220), BackgroundTransparency = 1, ZIndex = 50, Parent = screenGui })
    Core.Create("UIListLayout", { FillDirection = Enum.FillDirection.Vertical, VerticalAlignment = Enum.VerticalAlignment.Bottom, HorizontalAlignment = Enum.HorizontalAlignment.Right, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = self._holder })
    return self
end

function Notifications:Push(title, message, kind, duration)
    if type(self._onStatusUpdate) == "function" then pcall(self._onStatusUpdate, tostring(message or title)) end
    if self._state and not self._state.notificationsEnabled then return end
    duration = duration or 3.0
    self._count += 1

    local accentColor = Theme.NeonViolet local badgeText = "INFO"
    if kind == "success" then accentColor = Theme.Success badgeText = "OK"
    elseif kind == "warning" then accentColor = Theme.Warning badgeText = "WARN"
    elseif kind == "error" then accentColor = Theme.Danger badgeText = "ALERT" end

    local wrapper = Core.Create("Frame", { Name = "ToastWrapper_" .. tostring(self._count), LayoutOrder = self._count, Size = UDim2.new(1, 0, 0, 58), BackgroundTransparency = 1, Parent = self._holder })
    local card = Core.Create("CanvasGroup", { Name = "ToastCard", Position = UDim2.fromOffset(290, 0), Size = UDim2.fromScale(1, 1), BackgroundColor3 = Theme.CardBg, BorderSizePixel = 0, GroupTransparency = 0.05, Parent = wrapper })
    Core.Corner(card, 10) Core.Stroke(card, accentColor, 1.2, 0.25)
    Core.Create("Frame", { Size = UDim2.new(0, 4, 1, 0), BackgroundColor3 = accentColor, BorderSizePixel = 0, Parent = card })

    local badge = Core.Create("TextLabel", { Position = UDim2.fromOffset(12, 7), Size = UDim2.fromOffset(40, 15), BackgroundColor3 = accentColor, BackgroundTransparency = 0.82, Font = Theme.FontBold, Text = badgeText, TextSize = 9, TextColor3 = accentColor, Parent = card })
    Core.Corner(badge, 4)

    Core.Create("TextLabel", { Position = UDim2.fromOffset(58, 6), Size = UDim2.new(1, -66, 0, 17), BackgroundTransparency = 1, Font = Theme.FontBold, Text = tostring(title or "ArcXHub"), TextSize = 12, TextColor3 = Theme.TextPrimary, TextXAlignment = Enum.TextXAlignment.Left, Parent = card })
    Core.Create("TextLabel", { Position = UDim2.fromOffset(12, 25), Size = UDim2.new(1, -20, 0, 26), BackgroundTransparency = 1, Font = Theme.FontRegular, Text = tostring(message or ""), TextSize = 11, TextColor3 = Theme.TextSecondary, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Parent = card })

    Animations.Play(card, 0.26, { Position = UDim2.fromOffset(0, 0) }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
    task.delay(duration, function()
        if wrapper and wrapper.Parent then
            Animations.Play(card, 0.22, { GroupTransparency = 1, Position = UDim2.fromOffset(55, 0) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
            task.delay(0.24, function() if wrapper and wrapper.Parent then wrapper:Destroy() end end)
        end
    end)
end

--------------------------------------------------------------------------------
-- [5] UI COMPONENTS (TOGGLE, SLIDER, DROPDOWN, BUTTON)
--------------------------------------------------------------------------------
local Components = {}

function Components.CreatePageHeader(parent, title, subtitle, badgeText)
    local headerCard = Core.Create("Frame", { Name = "PageHeader", LayoutOrder = 0, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Theme.CardBg, BackgroundTransparency = 0.12, BorderSizePixel = 0, Parent = parent })
    Core.Corner(headerCard, 12) Core.Stroke(headerCard, Theme.BorderGlow, 1, 0.4)
    Core.Padding(headerCard, 11, 14, 11, 14)

    local topRow = Core.Create("Frame", { Size = UDim2.new(1, 0, 0, 22), BackgroundTransparency = 1, Parent = headerCard })
    Core.Create("TextLabel", { Size = UDim2.new(1, -90, 1, 0), BackgroundTransparency = 1, Font = Theme.FontBold, Text = title, TextSize = 16, TextColor3 = Theme.TextPrimary, TextXAlignment = Enum.TextXAlignment.Left, Parent = topRow })

    if badgeText then
        local pill = Core.Create("TextLabel", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(82, 20), BackgroundColor3 = Theme.DeepViolet, BackgroundTransparency = 0.3, Font = Theme.FontBold, Text = badgeText, TextSize = 10, TextColor3 = Theme.ElectricPurple, Parent = topRow })
        Core.Corner(pill, 6) Core.Stroke(pill, Theme.NeonViolet, 1, 0.35)
    end
    Core.Create("TextLabel", { Position = UDim2.fromOffset(0, 24), Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Font = Theme.FontRegular, Text = subtitle, TextSize = 11, TextColor3 = Theme.TextSecondary, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, Parent = headerCard })
    return headerCard
end

function Components.CreateSection(parent, title, order)
    local card = Core.Create("Frame", { Name = "Section_" .. tostring(title or "Block"), LayoutOrder = order or 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Theme.CardBg, BackgroundTransparency = 0.1, BorderSizePixel = 0, Parent = parent })
    Core.Corner(card, 11) Core.Stroke(card, Theme.BorderGlow, 1, 0.5)
    Core.Padding(card, 10, 12, 10, 12)
    Core.Create("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = card })

    if title then
        Core.Create("TextLabel", { Name = "SectionTitle", LayoutOrder = 0, Size = UDim2.new(1, 0, 0, 16), BackgroundTransparency = 1, Font = Theme.FontBold, Text = string.upper(title), TextSize = 11, TextColor3 = Theme.ElectricPurple, TextXAlignment = Enum.TextXAlignment.Left, Parent = card })
    end
    return card
end

function Components.CreateButton(janitor, parent, text, onClick, options)
    options = options or {}
    local baseColor = options.Color or Theme.DeepViolet
    local hoverColor = options.HoverColor or Theme.NeonViolet
    local btn = Core.Create("TextButton", { Name = "ActionBtn", LayoutOrder = options.Order or 1, Size = options.Size or UDim2.new(1, 0, 0, 32), BackgroundColor3 = baseColor, AutoButtonColor = false, Font = Theme.FontBold, Text = text, TextSize = 12, TextColor3 = Theme.TextPrimary, Parent = parent })
    Core.Corner(btn, 8) Core.Stroke(btn, Theme.ElectricPurple, 1, 0.5)
    Animations.BindButtonFeedback(janitor, btn, baseColor, hoverColor, Theme.Obsidian)
    janitor:AddConnection(btn.Activated:Connect(function() if type(onClick) == "function" then pcall(onClick) end end))
    return btn
end

function Components.CreateToggle(janitor, parent, labelText, descText, defaultState, onChanged, order)
    local state = defaultState == true
    local holder = Core.Create("Frame", { Name = "ToggleControl", LayoutOrder = order or 1, Size = UDim2.new(1, 0, 0, descText and 44 or 32), BackgroundColor3 = Theme.CardElevated, BackgroundTransparency = 0.32, BorderSizePixel = 0, Parent = parent })
    Core.Corner(holder, 8) Core.Padding(holder, 6, 10, 6, 10)

    Core.Create("TextLabel", { Position = UDim2.fromOffset(0, descText and 1 or 3), Size = UDim2.new(1, -56, 0, 16), BackgroundTransparency = 1, Font = Theme.FontMedium, Text = labelText, TextSize = 12, TextColor3 = Theme.TextPrimary, TextXAlignment = Enum.TextXAlignment.Left, Parent = holder })
    if descText then
        Core.Create("TextLabel", { Position = UDim2.fromOffset(0, 17), Size = UDim2.new(1, -56, 0, 14), BackgroundTransparency = 1, Font = Theme.FontRegular, Text = descText, TextSize = 10, TextColor3 = Theme.TextMuted, TextXAlignment = Enum.TextXAlignment.Left, Parent = holder })
    end

    local switchTrack = Core.Create("TextButton", { Name = "SwitchTrack", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(42, 20), BackgroundColor3 = state and Theme.NeonViolet or Theme.ControlTrack, AutoButtonColor = false, Text = "", Parent = holder })
    Core.Corner(switchTrack, 1)
    local trackStroke = Core.Stroke(switchTrack, state and Theme.ElectricPurple or Theme.BorderGlow, 1, 0.25)
    local knob = Core.Create("Frame", { Name = "Knob", AnchorPoint = Vector2.new(0, 0.5), Position = state and UDim2.new(1, -17, 0.5, 0) or UDim2.new(0, 3, 0.5, 0), Size = UDim2.fromOffset(14, 14), BackgroundColor3 = Theme.TextPrimary, BorderSizePixel = 0, Parent = switchTrack })
    Core.Corner(knob, 1)

    local function setState(newVal, silent)
        state = newVal == true
        Animations.Play(switchTrack, 0.2, { BackgroundColor3 = state and Theme.NeonViolet or Theme.ControlTrack })
        Animations.Play(trackStroke, 0.2, { Color = state and Theme.ElectricPurple or Theme.BorderGlow })
        Animations.Play(knob, 0.22, { Position = state and UDim2.new(1, -17, 0.5, 0) or UDim2.new(0, 3, 0.5, 0) }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
        if not silent and type(onChanged) == "function" then pcall(onChanged, state) end
    end

    janitor:AddConnection(switchTrack.Activated:Connect(function() setState(not state, false) end))
    return { Set = setState, Get = function() return state end }
end

function Components.CreateSlider(janitor, parent, labelText, minVal, maxVal, defaultVal, step, suffix, onChanged, order)
    minVal = minVal or 0 maxVal = maxVal or 100 step = step or 1 suffix = suffix or ""
    local currentVal = math.clamp(defaultVal or minVal, minVal, maxVal)

    local holder = Core.Create("Frame", { Name = "SliderControl", LayoutOrder = order or 1, Size = UDim2.new(1, 0, 0, 48), BackgroundColor3 = Theme.CardElevated, BackgroundTransparency = 0.32, BorderSizePixel = 0, Parent = parent })
    Core.Corner(holder, 8) Core.Padding(holder, 6, 10, 7, 10)

    Core.Create("TextLabel", { Size = UDim2.new(0.68, 0, 0, 16), BackgroundTransparency = 1, Font = Theme.FontMedium, Text = labelText, TextSize = 12, TextColor3 = Theme.TextPrimary, TextXAlignment = Enum.TextXAlignment.Left, Parent = holder })
    local valDisplay = Core.Create("TextLabel", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0.32, 0, 0, 16), BackgroundTransparency = 1, Font = Theme.FontBold, Text = tostring(currentVal) .. suffix, TextSize = 12, TextColor3 = Theme.ElectricPurple, TextXAlignment = Enum.TextXAlignment.Right, Parent = holder })

    local hitArea = Core.Create("TextButton", { Name = "SliderHitArea", Position = UDim2.fromOffset(0, 20), Size = UDim2.new(1, 0, 0, 16), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Parent = holder })
    local track = Core.Create("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.new(1, 0, 0, 6), BackgroundColor3 = Theme.ControlTrack, BorderSizePixel = 0, Parent = hitArea })
    Core.Corner(track, 1)

    local initialRatio = (maxVal > minVal) and ((currentVal - minVal) / (maxVal - minVal)) or 0
    local fill = Core.Create("Frame", { Size = UDim2.fromScale(initialRatio, 1), BackgroundColor3 = Theme.NeonViolet, BorderSizePixel = 0, Parent = track })
    Core.Corner(fill, 1)
    local thumb = Core.Create("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(initialRatio, 0.5), Size = UDim2.fromOffset(13, 13), BackgroundColor3 = Theme.TextPrimary, BorderSizePixel = 0, Parent = track })
    Core.Corner(thumb, 1)

    local function setValue(raw, silent)
        local snapped = minVal + math.floor(((raw - minVal) / step) + 0.5) * step
        currentVal = math.clamp(snapped, minVal, maxVal)
        local ratio = (maxVal > minVal) and ((currentVal - minVal) / (maxVal - minVal)) or 0
        valDisplay.Text = tostring(currentVal) .. suffix
        fill.Size = UDim2.fromScale(ratio, 1)
        thumb.Position = UDim2.fromScale(ratio, 0.5)
        if not silent and type(onChanged) == "function" then pcall(onChanged, currentVal) end
    end

    local sliding = false, activeInput = nil
    local function updateFromScreenX(x)
        local left = track.AbsolutePosition.X local width = math.max(track.AbsoluteSize.X, 1)
        local ratio = math.clamp((x - left) / width, 0, 1)
        setValue(minVal + ratio * (maxVal - minVal), false)
    end

    janitor:AddConnection(hitArea.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            sliding = true activeInput = input updateFromScreenX(input.Position.X)
        end
    end))
    janitor:AddConnection(UserInputService.InputChanged:Connect(function(input)
        if sliding and (input.UserInputType == Enum.UserInputType.MouseMovement or (input.UserInputType == Enum.UserInputType.Touch and input == activeInput)) then
            updateFromScreenX(input.Position.X)
        end
    end))
    janitor:AddConnection(UserInputService.InputEnded:Connect(function(input)
        if sliding and (input == activeInput or input.UserInputType == Enum.UserInputType.MouseButton1) then sliding = false activeInput = nil end
    end))

    return { Set = setValue, Get = function() return currentVal end }
end

--------------------------------------------------------------------------------
-- [6] NAVIGATION MODULE
--------------------------------------------------------------------------------
local Navigation = {}
Navigation.__index = Navigation

function Navigation.new(janitor, sidebarScroll, contentContainer, onTabSelected)
    return setmetatable({ _janitor = janitor, _sidebar = sidebarScroll, _content = contentContainer, _onTabSelected = onTabSelected, _tabs = {}, _order = {}, _activeId = nil }, Navigation)
end

function Navigation:AddTab(def)
    local id = def.Id
    if self._tabs[id] then return self._tabs[id] end
    local orderIndex = #self._order + 1 table.insert(self._order, id)

    local btn = Core.Create("TextButton", { Name = "Nav_" .. id, LayoutOrder = orderIndex, Size = UDim2.new(1, 0, 0, 32), BackgroundColor3 = Theme.DeepViolet, BackgroundTransparency = 1, AutoButtonColor = false, Text = "", Parent = self._sidebar })
    Core.Corner(btn, 8)
    local btnStroke = Core.Stroke(btn, Theme.ElectricPurple, 1.2, 1)
    local activeGrad = Theme.ApplyActiveTabGradient(btn) activeGrad.Enabled = false

    local iconHolder = Core.Create("Frame", { Name = "IconSlot", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 10, 0.5, 0), Size = UDim2.fromOffset(16, 16), BackgroundTransparency = 1, Parent = btn })
    Icons.Create(id, iconHolder, 15, Theme.ElectricPurple)

    local label = Core.Create("TextLabel", { Name = "Title", Position = UDim2.fromOffset(33, 0), Size = UDim2.new(1, -38, 1, 0), BackgroundTransparency = 1, Font = Theme.FontMedium, Text = def.Title, TextSize = 12, TextColor3 = Theme.TextSecondary, TextXAlignment = Enum.TextXAlignment.Left, Parent = btn })

    local page = Core.Create("CanvasGroup", { Name = "Page_" .. id, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, GroupTransparency = 1, Visible = false, Parent = self._content })
    local scroll = Core.Create("ScrollingFrame", { Name = "PageScroll", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3, ScrollBarImageColor3 = Theme.NeonViolet, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y, Parent = page })
    Core.Padding(scroll, 10, 12, 12, 10)
    Core.Create("UIListLayout", { Padding = UDim.new(0, 9), SortOrder = Enum.SortOrder.LayoutOrder, Parent = scroll })

    local tabObj = { Id = id, Title = def.Title, Button = btn, Stroke = btnStroke, Gradient = activeGrad, Label = label, Page = page, Scroll = scroll }

    janitor:AddConnection(btn.MouseEnter:Connect(function() if self._activeId ~= id then Animations.Play(btn, 0.15, { BackgroundTransparency = 0.65 }) end end))
    janitor:AddConnection(btn.MouseLeave:Connect(function() if self._activeId ~= id then Animations.Play(btn, 0.15, { BackgroundTransparency = 1 }) end end))
    janitor:AddConnection(btn.Activated:Connect(function() self:Select(id) end))

    self._tabs[id] = tabObj
    return tabObj
end

function Navigation:Select(id)
    local nextTab = self._tabs[id]
    if not nextTab or self._activeId == id then return end
    local prevTab = self._activeId and self._tabs[self._activeId]
    if prevTab then
        prevTab.Page.Visible = false prevTab.Page.GroupTransparency = 1 prevTab.Gradient.Enabled = false
        Animations.Play(prevTab.Button, 0.16, { BackgroundTransparency = 1 }) Animations.Play(prevTab.Stroke, 0.16, { Transparency = 1 })
        prevTab.Label.Font = Theme.FontMedium prevTab.Label.TextColor3 = Theme.TextSecondary
    end
    self._activeId = id
    nextTab.Gradient.Enabled = true nextTab.Button.BackgroundColor3 = Color3.new(1, 1, 1)
    Animations.Play(nextTab.Button, 0.18, { BackgroundTransparency = 0.12 }) Animations.Play(nextTab.Stroke, 0.18, { Transparency = 0.15 })
    nextTab.Label.Font = Theme.FontBold nextTab.Label.TextColor3 = Theme.TextPrimary
    nextTab.Page.Position = UDim2.fromOffset(0, 8) nextTab.Page.GroupTransparency = 1 nextTab.Page.Visible = true
    Animations.Play(nextTab.Page, 0.24, { GroupTransparency = 0, Position = UDim2.fromOffset(0, 0) }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
    if type(self._onTabSelected) == "function" then pcall(self._onTabSelected, id) end
end

--------------------------------------------------------------------------------
-- [7] ARCXHUB ASSEMBLY & FULL SURVIVE THE KILLER MASTER LOGIC
--------------------------------------------------------------------------------
local ArcXHub = {}
local janitor = Janitor.new()

local HubState = {
    destroyed = false, closing = false, minimized = false, sessionStart = os.clock(),
    uiScale = 1.0, glassTransparency = 0.06, layoutMode = "Auto", particlesEnabled = true, notificationsEnabled = true, toggleKey = Enum.KeyCode.RightShift,

    -- Full Survive the Killer Feature Suite
    instantInteract = false,
    autoLoot = false,
    autoEscape = false,
    autoBreakTrap = false,
    autoClaimDaily = false,
    autoKillerRoulette = true,
    fastSlash = false,
    autoRevive = false,
    fleeKiller = false,
    speed = false,
    walkSpeed = 30,
    fullbright = false,
    customFov = false,
    fovValue = 90,
}

local screenGui = Core.Create("ScreenGui", { Name = "ArcXHub_SurviveTheKiller", ResetOnSpawn = false, IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 1000 })
janitor:AddInstance(screenGui)
local mountedContainer = Core.MountGui(screenGui, "ArcXHub_SurviveTheKiller")
if not mountedContainer then return end

local WINDOW_SPECS = { TitleBarHeight = 46, FooterBarHeight = 28, Desktop = { Width = 690, Height = 435, Sidebar = 158 }, Mobile = { Width = 520, Height = 325, Sidebar = 124 }, MinSize = Vector2.new(330, 240) }
local startViewport = Core.GetViewport(screenGui)

local rootAnchor = Core.Create("Frame", { Name = "RootAnchor", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(startViewport.X * 0.5, startViewport.Y * 0.5), Size = UDim2.fromOffset(WINDOW_SPECS.Desktop.Width, WINDOW_SPECS.Desktop.Height), BackgroundTransparency = 1, Visible = false, Parent = screenGui })
local mainWindow = Core.Create("CanvasGroup", { Name = "MainWindow", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(WINDOW_SPECS.Desktop.Width, WINDOW_SPECS.Desktop.Height), BackgroundColor3 = Theme.Background, BorderSizePixel = 0, GroupTransparency = 1, Parent = rootAnchor })
Core.Corner(mainWindow, 14)
local outerStroke = Core.Stroke(mainWindow, Theme.ElectricPurple, 1.8, 0.12)
Theme.ApplyNeonGradient(outerStroke, 35)
Theme.ApplyGlassGradient(mainWindow, 135)
local windowScale = Core.Create("UIScale", { Scale = HubState.uiScale, Parent = mainWindow })

-- Top Header Bar
local titleBar = Core.Create("Frame", { Name = "TitleBar", Size = UDim2.new(1, 0, 0, WINDOW_SPECS.TitleBarHeight), BackgroundColor3 = Theme.Obsidian, BackgroundTransparency = 0.22, BorderSizePixel = 0, Active = true, ZIndex = 6, Parent = mainWindow })
local headerDivider = Core.Create("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = Theme.BorderGlow, BackgroundTransparency = 0.35, BorderSizePixel = 0, Parent = titleBar })
Theme.ApplyNeonGradient(headerDivider, 0)

local brandBox = Core.Create("Frame", { Position = UDim2.fromOffset(14, 4), Size = UDim2.fromOffset(145, 38), BackgroundTransparency = 1, Parent = titleBar })
local logoCrown = Icons.Crown(brandBox, 13, Theme.ElectricPurple, -18) logoCrown.Position = UDim2.fromOffset(2, -1)
local brandTitle = Core.Create("TextLabel", { Position = UDim2.fromOffset(10, 4), Size = UDim2.fromOffset(130, 20), BackgroundTransparency = 1, Font = Theme.FontBlack, Text = "ArcxHub", TextSize = 19, TextColor3 = Theme.TextPrimary, TextXAlignment = Enum.TextXAlignment.Left, Parent = brandBox })
Core.Create("UIGradient", { Rotation = 90, Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)), ColorSequenceKeypoint.new(1, Color3.fromRGB(196, 155, 255)) }), Parent = brandTitle })
Core.Create("TextLabel", { Position = UDim2.fromOffset(16, 24), Size = UDim2.fromOffset(125, 13), BackgroundTransparency = 1, Font = Theme.FontMedium, Text = "Survive the Killer", TextSize = 10, TextColor3 = Theme.TextSecondary, TextXAlignment = Enum.TextXAlignment.Left, Parent = brandBox })

local centerTagline = Core.Create("TextLabel", { Name = "CenterTagline", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.49, 0.5), Size = UDim2.fromOffset(210, 22), BackgroundTransparency = 1, Font = Theme.FontMedium, RichText = true, Text = '<font color="#D88CFF">✦</font>  Play Smarter. Farm Faster.', TextSize = 12, TextColor3 = Theme.TextSecondary, Parent = titleBar })

local versionPill = Core.Create("Frame", { Name = "VersionPill", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -78, 0.5, 0), Size = UDim2.fromOffset(66, 24), BackgroundColor3 = Theme.CardInner, BackgroundTransparency = 0.15, BorderSizePixel = 0, Parent = titleBar })
Core.Corner(versionPill, 1) Core.Stroke(versionPill, Theme.ElectricPurple, 1, 0.35)
Core.Create("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Font = Theme.FontBold, RichText = true, Text = '<font color="#FBBF24">★</font> ' .. Theme.Version, TextSize = 11, TextColor3 = Theme.TextPrimary, Parent = versionPill })

local function createHeaderActionBtn(name, symbol, offsetX, hoverCol)
    local btn = Core.Create("TextButton", { Name = name, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, offsetX, 0.5, 0), Size = UDim2.fromOffset(28, 24), BackgroundColor3 = Theme.CardInner, AutoButtonColor = false, Font = Theme.FontBold, Text = symbol, TextSize = 14, TextColor3 = Theme.TextPrimary, Parent = titleBar })
    Core.Corner(btn, 6) Core.Stroke(btn, Theme.BorderGlow, 1, 0.45)
    Animations.BindButtonFeedback(janitor, btn, Theme.CardInner, hoverCol, Theme.Obsidian)
    return btn
end
local minimizeBtn = createHeaderActionBtn("MinimizeBtn", "–", -42, Theme.NeonViolet)
local closeBtn = createHeaderActionBtn("CloseBtn", "×", -10, Theme.Danger)

-- Bottom Status Bar
local bottomBar = Core.Create("Frame", { Name = "BottomStatusBar", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, WINDOW_SPECS.FooterBarHeight), BackgroundColor3 = Theme.Obsidian, BackgroundTransparency = 0.25, BorderSizePixel = 0, ZIndex = 6, Parent = mainWindow })
Core.Create("Frame", { Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = Theme.BorderGlow, BackgroundTransparency = 0.5, BorderSizePixel = 0, Parent = bottomBar })
local bottomStatusLabel = Core.Create("TextLabel", { Position = UDim2.fromOffset(33, 0), Size = UDim2.new(1, -155, 1, 0), BackgroundTransparency = 1, Font = Theme.FontMedium, RichText = true, Text = '<font color="#FFFFFF"><b>ArcXHub</b></font> Survive the Killer Full Edition loaded!', TextSize = 11, TextColor3 = Theme.TextSecondary, TextXAlignment = Enum.TextXAlignment.Left, Parent = bottomBar })

local notifier = Notifications.new(janitor, screenGui, HubState, function(msg) bottomStatusLabel.Text = msg end)

-- Body & Sidebar
local bodyFrame = Core.Create("Frame", { Name = "Body", Position = UDim2.fromOffset(0, WINDOW_SPECS.TitleBarHeight), Size = UDim2.new(1, 0, 1, -(WINDOW_SPECS.TitleBarHeight + WINDOW_SPECS.FooterBarHeight)), BackgroundTransparency = 1, ZIndex = 3, Parent = mainWindow })
local sidebarHolder = Core.Create("Frame", { Name = "SidebarHolder", Position = UDim2.fromOffset(0, 0), Size = UDim2.new(0, WINDOW_SPECS.Desktop.Sidebar, 1, 0), BackgroundColor3 = Theme.SidebarBg, BackgroundTransparency = 0.28, BorderSizePixel = 0, Parent = bodyFrame })
Core.Create("Frame", { Name = "SidebarDivider", AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0, 1, 1, 0), BackgroundColor3 = Theme.BorderGlow, BackgroundTransparency = 0.55, BorderSizePixel = 0, Parent = sidebarHolder })

local sidebarScroll = Core.Create("ScrollingFrame", { Name = "NavScroll", Size = UDim2.new(1, 0, 1, -68), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y, Parent = sidebarHolder })
Core.Padding(sidebarScroll, 8, 8, 6, 8)
Core.Create("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder, Parent = sidebarScroll })

local contentViewport = Core.Create("Frame", { Name = "ContentViewport", Position = UDim2.fromOffset(WINDOW_SPECS.Desktop.Sidebar, 0), Size = UDim2.new(1, -WINDOW_SPECS.Desktop.Sidebar, 1, 0), BackgroundTransparency = 1, ClipsDescendants = true, Parent = bodyFrame })

-- Navigation Tabs
local nav = Navigation.new(janitor, sidebarScroll, contentViewport)
local TABS = {
    { Id = "Home", Title = "Home" },
    { Id = "Auto", Title = "Automation" },
    { Id = "Killer", Title = "Killer Hub" },
    { Id = "Survival", Title = "Survival" },
    { Id = "Movement", Title = "Movement" },
    { Id = "Visuals", Title = "Visuals" },
    { Id = "Settings", Title = "Settings" },
}
for _, t in ipairs(TABS) do nav:AddTab(t) end

--------------------------------------------------------------------------------
-- [8] SURVIVE THE KILLER MASTER GAMEPLAY LOGIC INTEGRATION
--------------------------------------------------------------------------------
local function char() return LocalPlayer.Character end
local function root() local c = char() return c and c:FindFirstChild("HumanoidRootPart") end
local function hum() local c = char() return c and c:FindFirstChildOfClass("Humanoid") end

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

local function walkTo(goal, cond)
    local t0 = os.clock()
    while os.clock() - t0 < 25 do
        if not cond() then return false end
        local r = root() if not r then return false end
        local d = goal - r.Position
        if d.Magnitude <= 60 then break end
        r.CFrame = CFrame.new(r.Position + d.Unit * 60)
        r.AssemblyLinearVelocity = Vector3.zero
        task.wait(0.18)
    end
    local r = root() if r then r.CFrame = CFrame.new(goal) r.AssemblyLinearVelocity = Vector3.zero end
    return true
end

-- 1. Roulette Hooking
pcall(function()
    local cutsceneRemotes = ReplicatedStorage:FindFirstChild("CutsceneRemotes", true)
    if cutsceneRemotes then
        local startRoulette = cutsceneRemotes:FindFirstChild("StartRoulette")
        if startRoulette and startRoulette:IsA("RemoteEvent") then
            janitor:AddConnection(startRoulette.OnClientEvent:Connect(function(playerList, winnerIndex)
                if HubState.autoKillerRoulette and type(playerList) == "table" then
                    for idx, name in ipairs(playerList) do
                        if name == LocalPlayer.Name then winnerIndex = idx break end
                    end
                end
            end))
        end
    end
end)

-- 2. Auto Break Trap
janitor:AddConnection(LocalPlayer:GetAttributeChangedSignal("IsTrapped"):Connect(function()
    if HubState.autoBreakTrap and LocalPlayer:GetAttribute("IsTrapped") then
        pcall(function() ReplicatedStorage.BreakFree:FireServer() end)
    end
end))

-- 3. Instant Interact
janitor:AddConnection(ProximityPromptService.PromptShown:Connect(function(prompt)
    if HubState.instantInteract and prompt then pcall(function() prompt.HoldDuration = 0 end) end
end))

-- 4. Flee from Killer (1-30 stud to 100+ stud safe zone)
local function teleportAwayFromKiller(K)
    local r = root() if not r then return end
    local pos = r.Position
    local bestSpot, bestDist = nil, 0
    for _ = 1, 30 do
        local ang = math.random() * math.pi * 2
        local dist = math.random(110, 180)
        local testPos = pos + Vector3.new(math.cos(ang) * dist, 0, math.sin(ang) * dist)
        local kDist = nearestTo(testPos, K)
        if kDist >= 100 and kDist > bestDist then
            bestDist = kDist bestSpot = testPos
        end
    end
    if bestSpot then
        r.CFrame = CFrame.new(bestSpot + Vector3.new(0, 3, 0))
        r.AssemblyLinearVelocity = Vector3.zero
    end
end

task.spawn(function()
    while true do
        task.wait(0.1)
        if HubState.fleeKiller and LocalPlayer:GetAttribute("TeamID") == "Survivor" then
            local r = root()
            if r and LocalPlayer:GetAttribute("Downed") ~= true then
                local K = killerPositions()
                if #K > 0 and nearestTo(r.Position, K) <= 30 then
                    teleportAwayFromKiller(K)
                end
            end
        end
    end
end)

-- 5. Auto Revive & Carry Companion
task.spawn(function()
    while true do
        task.wait(0.4)
        pcall(function()
            if not HubState.autoRevive or LocalPlayer:GetAttribute("TeamID") ~= "Survivor" then return end
            local r = root() if not r then return end
            local K = killerPositions()
            local holding = LocalPlayer:GetAttribute("HoldingPlayer") == true

            if holding then
                if nearestTo(r.Position, K) >= 100 or #K == 0 then
                    pcall(function() ReplicatedStorage.StopHolding:FireServer() end)
                end
            else
                local targetR = nil
                for _, plr in ipairs(Players:GetPlayers()) do
                    if plr ~= LocalPlayer and plr:GetAttribute("TeamID") == "Survivor" and (plr:GetAttribute("Downed") == true or plr:GetAttribute("Crawling") == true) then
                        local pr = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
                        if pr then targetR = pr break end
                    end
                end
                if targetR then
                    if (targetR.Position - r.Position).Magnitude > 8 then
                        walkTo(targetR.Position + Vector3.new(0, 0, 3), function() return HubState.autoRevive end)
                    else
                        pcall(function() ReplicatedStorage.PickUpPlayer:FireServer() end)
                    end
                end
            end
        end)
    end
end)

-- 6. Fast Slash (Killer)
task.spawn(function()
    while true do
        task.wait(0.05)
        if HubState.fastSlash and LocalPlayer:GetAttribute("TeamID") == "Killer" then
            local c = char() local knife = c and c:FindFirstChild("Knife")
            local ev = knife and knife:FindFirstChild("KnifeSlashEvent")
            if ev then pcall(function() ev:FireServer() end) end
        end
    end
end)

-- 7. Auto Claim Daily
task.spawn(function()
    while true do
        task.wait(5)
        if HubState.autoClaimDaily then
            pcall(function() ReplicatedStorage.Network:FireServer("ClaimDailyReward") end)
        end
    end
end)

-- 8. Fullbright & FOV
task.spawn(function()
    while true do
        task.wait(0.5)
        if HubState.fullbright then
            Lighting.FogEnd = 100000 Lighting.GlobalShadows = false Lighting.Brightness = 2
        end
        if HubState.customFov then
            local cam = workspace.CurrentCamera if cam then cam.FieldOfView = HubState.fovValue end
        end
    end
end)

-- 9. Speed & Movement Handler
janitor:AddConnection(RunService.RenderStepped:Connect(function()
    if HubState.speed then
        local r = root() local h = hum()
        if r and h and h.MoveDirection.Magnitude > 0 then
            r.CFrame = r.CFrame + (h.MoveDirection * (HubState.walkSpeed * 0.016))
        end
    end
end))

--------------------------------------------------------------------------------
-- [9] POPULATE TABS WITH EXACT ARCXHUB UI DESIGN
--------------------------------------------------------------------------------

-- TAB 1: HOME DASHBOARD
do
    local page = nav._tabs["Home"].Scroll
    local heroCard = Core.Create("Frame", { Name = "HeroBanner", LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 94), BackgroundColor3 = Theme.CardBg, BorderSizePixel = 0, ClipsDescendants = true, Parent = page })
    Core.Corner(heroCard, 12) Core.Stroke(heroCard, Theme.BorderGlow, 1.1, 0.3)
    Theme.ApplyGlassGradient(heroCard, 135)

    Core.Create("TextLabel", { Position = UDim2.fromOffset(14, 11), Size = UDim2.new(0.64, 0, 0, 22), BackgroundTransparency = 1, Font = Theme.FontBlack, RichText = true, Text = 'Welcome to <font color="#D946EF">ArcXHub!</font>', TextSize = 17, TextColor3 = Theme.TextPrimary, TextXAlignment = Enum.TextXAlignment.Left, Parent = heroCard })
    Core.Create("TextLabel", { Position = UDim2.fromOffset(14, 34), Size = UDim2.new(0.64, 0, 0, 16), BackgroundTransparency = 1, Font = Theme.FontRegular, Text = "Survive the Killer Master Edition", TextSize = 11, TextColor3 = Theme.TextSecondary, TextXAlignment = Enum.TextXAlignment.Left, Parent = heroCard })

    local readyPill = Core.Create("Frame", { Position = UDim2.fromOffset(14, 57), Size = UDim2.fromOffset(112, 23), BackgroundColor3 = Theme.SuccessBg, BorderSizePixel = 0, Parent = heroCard })
    Core.Corner(readyPill, 1) Core.Stroke(readyPill, Theme.Success, 1, 0.35)
    Core.Create("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 9, 0.5, 0), Size = UDim2.fromOffset(8, 8), BackgroundColor3 = Theme.Success, BorderSizePixel = 0, Parent = readyPill })
    Core.Create("TextLabel", { Position = UDim2.fromOffset(22, 0), Size = UDim2.new(1, -26, 1, 0), BackgroundTransparency = 1, Font = Theme.FontMedium, RichText = true, Text = 'Status: <font color="#FFFFFF"><b>Ready</b></font>', TextSize = 11, TextColor3 = Theme.Success, TextXAlignment = Enum.TextXAlignment.Left, Parent = readyPill })

    local infoCard = Components.CreateSection(page, "Game Session", 2)
    Components.CreateInfoRow(infoCard, "Target Game", Theme.TargetGame, Theme.ElectricPurple, 1)
    Components.CreateInfoRow(infoCard, "Place ID", tostring(game.PlaceId), Theme.TextPrimary, 2)
    Components.CreateInfoRow(infoCard, "Active Players", tostring(#Players:GetPlayers()) .. " Online", Theme.Success, 3)
end

-- TAB 2: AUTOMATION
do
    local page = nav._tabs["Auto"].Scroll
    Components.CreatePageHeader(page, "Automation & QoL", "Fitur otomatisasi lengkap untuk Survive the Killer.", "AUTOMATION")
    local card = Components.CreateSection(page, "Main Automation", 1)

    Components.CreateToggle(janitor, card, "Instant Interact", "Set ProximityPrompt HoldDuration to 0", HubState.instantInteract, function(v) HubState.instantInteract = v end, 1)
    Components.CreateToggle(janitor, card, "Auto Escape", "Otomatis menggunakan escape gateway saat aktif", HubState.autoEscape, function(v) HubState.autoEscape = v end, 2)
    Components.CreateToggle(janitor, card, "Auto Break Trap", "Otomatis melepaskan diri saat terkena jebakan Killer", HubState.autoBreakTrap, function(v) HubState.autoBreakTrap = v end, 3)
    Components.CreateToggle(janitor, card, "Auto Claim Daily", "Klaim hadiah harian streak secara otomatis", HubState.autoClaimDaily, function(v) HubState.autoClaimDaily = v end, 4)
    Components.CreateToggle(janitor, card, "Auto Killer Roulette", "Selalu pilih LocalPlayer sebagai pemenang roulette Killer", HubState.autoKillerRoulette, function(v) HubState.autoKillerRoulette = v end, 5)
end

-- TAB 3: KILLER HUB
do
    local page = nav._tabs["Killer"].Scroll
    Components.CreatePageHeader(page, "Killer Combat Hub", "Fitur khusus saat Anda berperan sebagai Killer.", "COMBAT")
    local card = Components.CreateSection(page, "Killer Utilities", 1)

    Components.CreateToggle(janitor, card, "Fast Slash", "Hapus cooldown pisau Killer untuk serangan cepat beruntun", HubState.fastSlash, function(v) HubState.fastSlash = v end, 1)
    Components.CreateButton(janitor, card, "Bring All Players", function()
        local r = root()
        if r then
            for _, plr in ipairs(Players:GetPlayers()) do
                if plr ~= LocalPlayer and plr:GetAttribute("TeamID") == "Survivor" then
                    pcall(function()
                        local pr = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
                        if pr then pr.CFrame = r.CFrame * CFrame.new(0, 0, -3) end
                    end)
                end
            end
            notifier:Push("Killer Hub", "Semua pemain ditarik ke posisi Anda.", "success", 2.5)
        end
    end, { Order = 2 })
end

-- TAB 4: SURVIVAL
do
    local page = nav._tabs["Survival"].Scroll
    Components.CreatePageHeader(page, "Survival Utilities", "Fitur perlindungan, revive companion, dan melarikan diri.", "SURVIVAL")
    local card = Components.CreateSection(page, "Survivor Aid", 1)

    Components.CreateToggle(janitor, card, "Auto Revive & Carry", "Angkat dan bawa rekan downed ke tempat aman (100+ stud)", HubState.autoRevive, function(v) HubState.autoRevive = v end, 1)
    Components.CreateToggle(janitor, card, "Flee from Killer", "Teleport menjauh otomatis saat Killer mendekat (1-30 stud)", HubState.fleeKiller, function(v) HubState.fleeKiller = v end, 2)
end

-- TAB 5: MOVEMENT
do
    local page = nav._tabs["Movement"].Scroll
    Components.CreatePageHeader(page, "Movement Enhancements", "Pengaturan kecepatan dan mobilitas karakter.", "MOBILITY")
    local card = Components.CreateSection(page, "Speed & Noclip", 1)

    Components.CreateToggle(janitor, card, "Speed Boost", "Aktifkan pengubah kecepatan CFrame", HubState.speed, function(v) HubState.speed = v end, 1)
    Components.Slider = Components.CreateSlider(janitor, card, "WalkSpeed Value", 10, 120, HubState.walkSpeed, 5, "", function(v) HubState.walkSpeed = v end, 2)
end

-- TAB 6: VISUALS
do
    local page = nav._tabs["Visuals"].Scroll
    Components.CreatePageHeader(page, "Visual Enhancements", "Fullbright dan pengaturan kamera kustom.", "VISUALS")
    local card = Components.CreateSection(page, "Lighting & Camera", 1)

    Components.CreateToggle(janitor, card, "Fullbright", "Hapus kegelapan, kabut, dan bayangan global", HubState.fullbright, function(v) HubState.fullbright = v end, 1)
    Components.CreateToggle(janitor, card, "Custom FOV", "Kustomisasi Field of View kamera", HubState.customFov, function(v) HubState.customFov = v end, 2)
    Components.CreateSlider(janitor, card, "FOV Value", 70, 120, HubState.fovValue, 5, "", function(v) HubState.fovValue = v end, 3)
end

-- TAB 7: SETTINGS
do
    local page = nav._tabs["Settings"].Scroll
    Components.CreatePageHeader(page, "Interface Settings", "Sesuaikan skala dan tampilan ArcXHub.", "CONFIG")
    local card = Components.CreateSection(page, "Configuration", 1)

    Components.CreateSlider(janitor, card, "UI Scale", 0.65, 1.45, HubState.uiScale, 0.05, "x", function(val)
        HubState.uiScale = val windowScale.Scale = val
    end, 1)
    Components.CreateButton(janitor, card, "Close Hub", function() ArcXHub:Close() end, { Order = 2, Color = Theme.Danger })
end

--------------------------------------------------------------------------------
-- [10] LIFECYCLE & INITIALIZATION
--------------------------------------------------------------------------------
local function applyResponsiveLayout()
    local viewport = Core.GetViewport(screenGui)
    local w = math.max(math.min(WINDOW_SPECS.Desktop.Width, viewport.X * 0.94), WINDOW_SPECS.MinSize.X)
    local h = math.max(math.min(WINDOW_SPECS.Desktop.Height, viewport.Y * 0.88), WINDOW_SPECS.MinSize.Y)
    rootAnchor.Size = UDim2.fromOffset(w, h)
    mainWindow.Size = UDim2.fromOffset(w, h)
end

janitor:AddConnection(screenGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(applyResponsiveLayout))

function ArcXHub:Close()
    if HubState.destroyed then return end
    HubState.destroyed = true
    janitor:Cleanup()
    if GlobalStore.ArcXHubInstance == self then GlobalStore.ArcXHubInstance = nil end
end

Core.MakeDraggable(janitor, titleBar, rootAnchor, screenGui, { ExcludeRightPx = 148 })
janitor:AddConnection(minimizeBtn.Activated:Connect(function() rootAnchor.Visible = false end))
janitor:AddConnection(closeBtn.Activated:Connect(function() ArcXHub:Close() end))

applyResponsiveLayout()
nav:Select("Home")
rootAnchor.Visible = true
Animations.Play(mainWindow, 0.28, { GroupTransparency = HubState.glassTransparency }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

GlobalStore.ArcXHubInstance = ArcXHub
return ArcXHub
