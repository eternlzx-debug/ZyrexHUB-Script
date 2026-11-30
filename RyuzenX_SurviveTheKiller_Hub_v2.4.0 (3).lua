--[[
    ============================================================================
    RYUZENX — SURVIVE THE KILLER FULL HUB (v2.4.0 MASTER EDITION)
    ============================================================================
    Project     : RyuzenX Survive the Killer Hub
    Developer   : RyuzenX
    Target Game : Survive the Killer
    Environment : Roblox Luau (Delta Executor Android/PC & Roblox Studio)
    Version     : v2.4.0 (Full v2.4.0 Feature Suite + Original RyuzenX GUI Architecture)
    ============================================================================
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

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    task.wait()
    LocalPlayer = Players.LocalPlayer
end

if shared.RyuzenXHub and type(shared.RyuzenXHub.Destroy) == "function" then
    pcall(shared.RyuzenXHub.Destroy, shared.RyuzenXHub)
end

--------------------------------------------------------------------------------
-- 1. CONFIG
--------------------------------------------------------------------------------
local CONFIG = {
    GuiName = "RyuzenXSurviveHub",
    Brand = "RYUZENX",
    Title = "SURVIVE THE KILLER HUB",
    Version = "v2.4.0 | Survive the Killer",
    ToggleKey = Enum.KeyCode.RightShift,

    TitleBarHeight = 40,
    Desktop = { Width = 580, Height = 380, Sidebar = 140 },
    Mobile = { Width = 470, Height = 290, Sidebar = 100 },
    CompactBelowWidth = 520,
    MinSize = Vector2.new(300, 220),
    ScreenFill = Vector2.new(0.94, 0.86),
    ScaleRange = { Min = 0.6, Max = 1.6 },
    FloatButtonSize = 46,

    Tabs = {
        { Id = "ESP", Title = "ESP", Phase = "FITUR" },
        { Id = "Movement", Title = "Movement", Phase = "FITUR" },
        { Id = "Auto", Title = "Auto", Phase = "FITUR" },
        { Id = "Survival", Title = "Survival", Phase = "FITUR" },
        { Id = "Settings", Title = "Settings", Phase = "FITUR" },
    },
}

--------------------------------------------------------------------------------
-- 2. THEME
--------------------------------------------------------------------------------
local Theme = {
    Background = Color3.fromRGB(10, 8, 16),
    Surface = Color3.fromRGB(19, 15, 30),
    SurfaceLight = Color3.fromRGB(32, 25, 52),
    Accent = Color3.fromRGB(140, 82, 255),
    AccentDark = Color3.fromRGB(88, 44, 185),
    AccentLight = Color3.fromRGB(184, 128, 255),
    Stroke = Color3.fromRGB(78, 48, 140),
    Text = Color3.fromRGB(242, 236, 255),
    TextDim = Color3.fromRGB(154, 142, 182),
    Danger = Color3.fromRGB(235, 70, 105),

    FontRegular = Enum.Font.Gotham,
    FontMedium = Enum.Font.GothamMedium,
    FontBold = Enum.Font.GothamBold,
}

--------------------------------------------------------------------------------
-- 3. JANITOR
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
            pcall(function()
                item:Destroy()
            end)
        elseif kind == "function" then
            pcall(item)
        end
    end
    table.clear(self._items)
end

--------------------------------------------------------------------------------
-- 4. UTIL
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
-- 5. UI COMPONENTS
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
    Util.Padding(card, 10, 12, 10, 12)
    Create("UIListLayout", {
        Padding = UDim.new(0, 6),
        SortOrder = Enum.SortOrder.LayoutOrder,
        Parent = card,
    })
    if title then
        Create("TextLabel", {
            Name = "Title",
            LayoutOrder = -1,
            Size = UDim2.new(1, 0, 0, 18),
            BackgroundTransparency = 1,
            Font = Theme.FontBold,
            Text = string.upper(title),
            TextColor3 = Theme.AccentLight,
            TextSize = 11,
            TextXAlignment = Enum.TextXAlignment.Left,
            Parent = card,
        })
    end
    return card
end

function UI.Toggle(parent, title, desc, default, callback)
    local state = default == true
    local row = Create("Frame", {
        Size = UDim2.new(1, 0, 0, desc and 38 or 30),
        BackgroundTransparency = 1,
        Parent = parent,
    })

    Create("TextLabel", {
        Size = UDim2.new(1, -50, 0, 16),
        Position = UDim2.new(0, 0, 0, desc and 2 or 7),
        BackgroundTransparency = 1,
        Font = Theme.FontMedium,
        Text = title,
        TextColor3 = Theme.Text,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left,
        Parent = row,
    })

    if desc then
        Create("TextLabel", {
            Size = UDim2.new(1, -50, 0, 14),
            Position = UDim2.new(0, 0, 0, 20),
            BackgroundTransparency = 1,
            Font = Theme.FontRegular,
            Text = desc,
            TextColor3 = Theme.TextDim,
            TextSize = 10,
            TextXAlignment = Enum.TextXAlignment.Left,
            Parent = row,
        })
    end

    local btn = Create("TextButton", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, 0, 0.5, 0),
        Size = UDim2.new(0, 38, 0, 20),
        BackgroundColor3 = state and Theme.Accent or Theme.SurfaceLight,
        AutoButtonColor = false,
        Text = "",
        Parent = row,
    })
    Util.Corner(btn, 10)
    Util.Stroke(btn, Theme.Stroke, 1, 0.4)

    local knob = Create("Frame", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = state and UDim2.new(1, -18, 0.5, 0) or UDim2.new(0, 2, 0.5, 0),
        Size = UDim2.new(0, 16, 0, 16),
        BackgroundColor3 = Theme.Text,
        BorderSizePixel = 0,
        Parent = btn,
    })
    Util.Corner(knob, 8)

    local function update(val, silent)
        state = val
        Tween(btn, 0.2, { BackgroundColor3 = state and Theme.Accent or Theme.SurfaceLight })
        Tween(knob, 0.2, { Position = state and UDim2.new(1, -18, 0.5, 0) or UDim2.new(0, 2, 0.5, 0) })
        if not silent and callback then
            pcall(callback, state)
        end
    end

    btn.Activated:Connect(function()
        update(not state, false)
    end)

    return {
        Set = function(v) update(v, true) end,
        Get = function() return state end,
    }
end

function UI.Slider(parent, title, min, max, default, step, callback)
    local current = math.clamp(default or min, min, max)
    step = step or 1

    local row = Create("Frame", {
        Size = UDim2.new(1, 0, 0, 42),
        BackgroundTransparency = 1,
        Parent = parent,
    })

    Create("TextLabel", {
        Size = UDim2.new(0.7, 0, 0, 16),
        BackgroundTransparency = 1,
        Font = Theme.FontMedium,
        Text = title,
        TextColor3 = Theme.Text,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left,
        Parent = row,
    })

    local valLbl = Create("TextLabel", {
        Size = UDim2.new(0.3, 0, 0, 16),
        Position = UDim2.new(0.7, 0, 0, 0),
        BackgroundTransparency = 1,
        Font = Theme.FontBold,
        Text = tostring(current),
        TextColor3 = Theme.AccentLight,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Right,
        Parent = row,
    })

    local sliderBg = Create("Frame", {
        Size = UDim2.new(1, 0, 0, 6),
        Position = UDim2.new(0, 0, 0, 26),
        BackgroundColor3 = Theme.SurfaceLight,
        BorderSizePixel = 0,
        Parent = row,
    })
    Util.Corner(sliderBg, 3)

    local fill = Create("Frame", {
        Size = UDim2.new((current - min) / (max - min), 0, 1, 0),
        BackgroundColor3 = Theme.Accent,
        BorderSizePixel = 0,
        Parent = sliderBg,
    })
    Util.Corner(fill, 3)

    local hit = Create("TextButton", {
        Size = UDim2.new(1, 0, 0, 18),
        Position = UDim2.new(0, 0, 0, -6),
        BackgroundTransparency = 1,
        Text = "",
        Parent = sliderBg,
    })

    local function update(val, silent)
        local snapped = math.floor(((val - min) / step) + 0.5) * step + min
        current = math.clamp(snapped, min, max)
        local ratio = (current - min) / (max - min)
        fill.Size = UDim2.new(ratio, 0, 1, 0)
        valLbl.Text = tostring(current)
        if not silent and callback then
            pcall(callback, current)
        end
    end

    local dragging = false
    hit.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
        end
    end)

    UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)

    UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local pos = input.Position.X
            local absPos = sliderBg.AbsolutePosition.X
            local absSize = sliderBg.AbsoluteSize.X
            local ratio = math.clamp((pos - absPos) / absSize, 0, 1)
            update(min + ratio * (max - min), false)
        end
    end)

    return {
        Set = function(v) update(v, true) end,
        Get = function() return current end,
    }
end

function UI.Button(parent, title, callback)
    local btn = Create("TextButton", {
        Size = UDim2.new(1, 0, 0, 32),
        BackgroundColor3 = Theme.AccentDark,
        AutoButtonColor = false,
        Font = Theme.FontBold,
        Text = title,
        TextColor3 = Theme.Text,
        TextSize = 12,
        Parent = parent,
    })
    Util.Corner(btn, 8)
    Util.Stroke(btn, Theme.Stroke, 1, 0.4)

    btn.MouseEnter:Connect(function() Tween(btn, 0.15, { BackgroundColor3 = Theme.Accent }) end)
    btn.MouseLeave:Connect(function() Tween(btn, 0.15, { BackgroundColor3 = Theme.AccentDark }) end)
    btn.Activated:Connect(function() if callback then pcall(callback) end end)
    return btn
end

--------------------------------------------------------------------------------
-- 6. MAIN HUB ASSEMBLY
--------------------------------------------------------------------------------
local Hub = {}
local janitor = Janitor.new()

local State = {
    autoBreakTrap = false,
    trapEsp = false,
    instantInteract = false,
    fastCrawl = false,
    crawlSpeed = 35,
    fullbright = false,
    customFov = false,
    fovValue = 90,
    claimDaily = false,
    autoRoulette = true,
}

local screenGui = Create("ScreenGui", {
    Name = CONFIG.GuiName,
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    DisplayOrder = 999999,
})
janitor:Add(screenGui)

local mountedContainer = (function()
    local okHui, hui = pcall(function() return gethui and gethui() end)
    if okHui and typeof(hui) == "Instance" then return hui end
    local okCore, core = pcall(function() return game:GetService("CoreGui") end)
    if okCore and typeof(core) == "Instance" then return core end
    return LocalPlayer:WaitForChild("PlayerGui")
end)()

screenGui.Parent = mountedContainer

local mainFrame = Create("Frame", {
    Name = "MainFrame",
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.new(0.5, 0, 0.5, 0),
    Size = UDim2.new(0, CONFIG.Desktop.Width, 0, CONFIG.Desktop.Height),
    BackgroundColor3 = Theme.Background,
    BorderSizePixel = 0,
    ClipsDescendants = true,
    Parent = screenGui,
})
Util.Corner(mainFrame, 12)
Util.Stroke(mainFrame, Theme.Accent, 1.5, 0.2)

-- TitleBar
local titleBar = Create("Frame", {
    Size = UDim2.new(1, 0, 0, CONFIG.TitleBarHeight),
    BackgroundColor3 = Theme.Surface,
    BorderSizePixel = 0,
    Parent = mainFrame,
})
Util.Corner(titleBar, 12)

Create("TextLabel", {
    Size = UDim2.new(1, -100, 1, 0),
    Position = UDim2.new(0, 14, 0, 0),
    BackgroundTransparency = 1,
    Font = Theme.FontBold,
    Text = CONFIG.Title,
    TextColor3 = Theme.Text,
    TextSize = 13,
    TextXAlignment = Enum.TextXAlignment.Left,
    Parent = titleBar,
})

local closeBtn = Create("TextButton", {
    AnchorPoint = Vector2.new(1, 0.5),
    Position = UDim2.new(1, -10, 0.5, 0),
    Size = UDim2.new(0, 26, 0, 26),
    BackgroundColor3 = Theme.SurfaceLight,
    AutoButtonColor = false,
    Font = Theme.FontBold,
    Text = "×",
    TextColor3 = Theme.Danger,
    TextSize = 16,
    Parent = titleBar,
})
Util.Corner(closeBtn, 6)
closeBtn.Activated:Connect(function() screenGui:Destroy() end)

-- Sidebar & Content
local sidebar = Create("Frame", {
    Size = UDim2.new(0, CONFIG.Desktop.Sidebar, 1, -CONFIG.TitleBarHeight),
    Position = UDim2.new(0, 0, 0, CONFIG.TitleBarHeight),
    BackgroundColor3 = Theme.Surface,
    BorderSizePixel = 0,
    Parent = mainFrame,
})

local contentArea = Create("Frame", {
    Size = UDim2.new(1, -CONFIG.Desktop.Sidebar, 1, -CONFIG.TitleBarHeight),
    Position = UDim2.new(0, CONFIG.Desktop.Sidebar, 0, CONFIG.TitleBarHeight),
    BackgroundTransparency = 1,
    Parent = mainFrame,
})

local tabsLayout = Create("UIListLayout", {
    Padding = UDim.new(0, 4),
    SortOrder = Enum.SortOrder.LayoutOrder,
    Parent = sidebar,
})
Util.Padding(sidebar, 8, 8, 8, 8)

local pages = {}
local tabButtons = {}

for idx, tabDef in ipairs(CONFIG.Tabs) do
    local tBtn = Create("TextButton", {
        LayoutOrder = idx,
        Size = UDim2.new(1, 0, 0, 32),
        BackgroundColor3 = (idx == 1) and Theme.Accent or Theme.SurfaceLight,
        AutoButtonColor = false,
        Font = Theme.FontMedium,
        Text = "  " .. tabDef.Title,
        TextColor3 = Theme.Text,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left,
        Parent = sidebar,
    })
    Util.Corner(tBtn, 6)
    tabButtons[tabDef.Id] = tBtn

    local page = Create("ScrollingFrame", {
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollBarThickness = 3,
        Visible = (idx == 1),
        Parent = contentArea,
    })
    Util.Padding(page, 10, 12, 12, 10)
    Create("UIListLayout", {
        Padding = UDim.new(0, 8),
        SortOrder = Enum.SortOrder.LayoutOrder,
        Parent = page,
    })
    pages[tabDef.Id] = page

    tBtn.Activated:Connect(function()
        for id, p in pairs(pages) do p.Visible = (id == tabDef.Id) end
        for id, b in pairs(tabButtons) do
            Tween(b, 0.15, { BackgroundColor3 = (id == tabDef.Id) and Theme.Accent or Theme.SurfaceLight })
        end
    end)
end

--------------------------------------------------------------------------------
-- 7. POPULATE TAB FEATURES (v2.4.0)
--------------------------------------------------------------------------------

-- TAB: ESP
do
    local p = pages["ESP"]
    local sec = UI.Section(p, "Trap & Map ESP", 1)
    UI.Toggle(sec, "Trap ESP", "Highlight permanen pada semua jebakan", false, function(v) State.trapEsp = v end)
end

-- TAB: Movement
do
    local p = pages["Movement"]
    local sec = UI.Section(p, "Movement & Camera", 1)
    UI.Toggle(sec, "Fast Crawl / Downed Move", "Gerakan cepat saat crawl/downed", false, function(v) State.fastCrawl = v end)
    UI.Slider(sec, "Crawl Speed", 12, 120, 35, 1, function(v) State.crawlSpeed = v end)
    UI.Toggle(sec, "Fullbright", "Hapus bayangan dan kabut gelap", false, function(v) State.fullbright = v end)
    UI.Toggle(sec, "Custom FOV", "Kustomisasi Field of View kamera", false, function(v) State.customFov = v end)
    UI.Slider(sec, "FOV Value", 70, 120, 90, 5, function(v) State.fovValue = v end)
end

-- TAB: Auto
do
    local p = pages["Auto"]
    local sec = UI.Section(p, "Automation", 1)
    UI.Toggle(sec, "Instant Interact (Hold = 0)", "ProximityPrompt instant", false, function(v) State.instantInteract = v end)
    UI.Toggle(sec, "Claim Daily Reward", "Otomatis klaim login harian", false, function(v) State.claimDaily = v end)
    UI.Toggle(sec, "Auto Killer Roulette", "Pilih LocalPlayer sebagai winner roulette", true, function(v) State.autoRoulette = v end)
end

-- TAB: Survival
do
    local p = pages["Survival"]
    local sec = UI.Section(p, "Survival Safeguards", 1)
    UI.Toggle(sec, "Auto Break Trap", "Otomatis keluar saat IsTrapped aktif", false, function(v) State.autoBreakTrap = v end)
end

-- TAB: Settings
do
    local p = pages["Settings"]
    local sec = UI.Section(p, "Hub Control", 1)
    UI.Button(sec, "Destroy Hub", function() screenGui:Destroy() end)
end

--------------------------------------------------------------------------------
-- 8. GAMEPLAY LOGIC (v2.4.0)
--------------------------------------------------------------------------------
janitor:Add(LocalPlayer:GetAttributeChangedSignal("IsTrapped"):Connect(function()
    if State.autoBreakTrap and LocalPlayer:GetAttribute("IsTrapped") then
        pcall(function() ReplicatedStorage.BreakFree:FireServer() end)
    end
end))

janitor:Add(ProximityPromptService.PromptShown:Connect(function(prompt)
    if State.instantInteract and prompt then
        pcall(function() prompt.HoldDuration = 0 end)
    end
end))

pcall(function()
    local cutsceneRemotes = ReplicatedStorage:FindFirstChild("CutsceneRemotes", true)
    if cutsceneRemotes and cutsceneRemotes:FindFirstChild("StartRoulette") then
        janitor:Add(cutsceneRemotes.StartRoulette.OnClientEvent:Connect(function(playerList, winnerIndex)
            if State.autoRoulette and type(playerList) == "table" then
                for idx, name in ipairs(playerList) do
                    if name == LocalPlayer.Name then winnerIndex = idx break end
                end
            end
        end))
    end
end)

task.spawn(function()
    while not State.destroyed do
        task.wait(5)
        if State.claimDaily then
            pcall(function() ReplicatedStorage.Network:FireServer("ClaimDailyReward") end)
        end
    end
end)

task.spawn(function()
    while not State.destroyed do
        task.wait(0.5)
        if State.fullbright then
            Lighting.FogEnd = 100000 Lighting.GlobalShadows = false Lighting.Brightness = 2
        end
        if State.customFov then
            local cam = workspace.CurrentCamera if cam then cam.FieldOfView = State.fovValue end
        end
    end
end)

janitor:Add(RunService.RenderStepped:Connect(function()
    if State.fastCrawl then
        local char = LocalPlayer.Character
        local r = char and char:FindFirstChild("HumanoidRootPart")
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if r and hum and (LocalPlayer:GetAttribute("Crawling") == true or LocalPlayer:GetAttribute("Downed") == true) and hum.MoveDirection.Magnitude > 0 then
            r.CFrame = r.CFrame + (hum.MoveDirection * (State.crawlSpeed * 0.016))
        end
    end
end))

-- Draggable TitleBar
Util.Create("UIDragDetector", { Parent = titleBar })

shared.RyuzenXHub = {
    Destroy = function()
        janitor:Cleanup()
    end,
}

return Hub
