--====================================================================
-- ArcXHub | Steal with Spider Arms - Auto Steal (Rarity & Biome Filter)
-- UI Theme : Dark Purple & Black (Mobile / Delta Ready)
--====================================================================

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Stats = game:GetService("Stats")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

-- Hapus UI lama jika re-execute
pcall(function()
    local old = PlayerGui:FindFirstChild("ArcXHub_EggSteal")
    if old then old:Destroy() end
    local coreOld = game:GetService("CoreGui"):FindFirstChild("ArcXHub_EggSteal")
    if coreOld then coreOld:Destroy() end
end)

--====================================================================
-- 1. DATA BIOME & RARITY (Sesuai Struktur Game)
--====================================================================
local BIOME_LIST = {
    { id = 1,  name = "Meadow",  aliases = { "zone_1", "zone1", "stage1", "chicken", "meadow" } },
    { id = 2,  name = "Jungle",  aliases = { "zone_2", "zone2", "frog", "jungle" } },
    { id = 3,  name = "Desert",  aliases = { "zone_3", "zone3", "scorpion", "desert" } },
    { id = 4,  name = "Swamp",   aliases = { "zone_4", "zone4", "crocodile", "swamp" } },
    { id = 5,  name = "Cave",    aliases = { "zone_5", "zone5", "spider", "cave" } },
    { id = 6,  name = "Tundra",  aliases = { "zone_6", "zone6", "mammoth", "tundra" } },
    { id = 7,  name = "Canyon",  aliases = { "zone_7", "zone7", "rex", "canyon" } },
    { id = 8,  name = "Beach",   aliases = { "zone_8", "zone8", "whale", "beach" } },
    { id = 9,  name = "Ocean",   aliases = { "zone_9", "zone9", "kraken", "ocean" } },
    { id = 10, name = "Void",    aliases = { "zone_10", "zone10", "dragon", "void" } },
    { id = 11, name = "Volcano", aliases = { "zone_11", "zone11", "ogre", "volcano" } },
    { id = 12, name = "Sky",     aliases = { "zone_12", "zone12", "guardian", "sky" } },
    { id = 13, name = "Cosmos",  aliases = { "zone_13", "zone13", "titan", "cosmos" } },
    { id = 14, name = "Candy",   aliases = { "zone_14", "zone14", "santa", "candy" } },
}

local RARITY_LIST = {
    { id = 1, name = "Common",    aliases = { "common", "biasa" } },
    { id = 2, name = "Uncommon",  aliases = { "uncommon", "tidak biasa" } },
    { id = 3, name = "Rare",      aliases = { "rare", "langka" } },
    { id = 4, name = "Epic",      aliases = { "epic", "epik" } },
    { id = 5, name = "Legendary", aliases = { "legendary", "legendaris" } },
    { id = 6, name = "Mythic",    aliases = { "mythic", "mitos" } },
    { id = 7, name = "Divine",    aliases = { "divine", "ilahi" } },
    { id = 8, name = "Secret",    aliases = { "secret", "rahasia" } },
    { id = 9, name = "Exotic",    aliases = { "exotic", "eksotis", "kosmik", "cosmic" } },
}

local State = {
    AutoSteal = false,
    AutoReturnBase = true,
    MaxCarryBatch = 1, -- 1 = langsung setor tiap ambil, bisa diubah 1..6
    StealDelay = 0.25,
    SelectedRarities = {}, -- kosong = ambil semua rarity
    SelectedBiomes = {},   -- kosong = ambil semua biome
    BaseCFrame = nil,
    StatusText = "Idle - Siap dijalankan",
    LastEggText = "-",
    TotalStolen = 0,
}

-- Simpan posisi awal sebagai default BaseCFrame
task.spawn(function()
    local char = LocalPlayer.Character or LocalPlayer.CharacterAdded:Wait()
    local hrp = char:WaitForChild("HumanoidRootPart", 10)
    if hrp then
        State.BaseCFrame = hrp.CFrame
    end
end)

--====================================================================
-- 2. AUTO-SCAN MODULE & ZONE CACHE (Tanpa Perlu Setting Manual)
--====================================================================
local EggMetaCache = {} -- [lowerEggName] = { rarity = "Rare", biome = "Sky" }
local ZoneBounds = {}   -- { id, name, minX, maxX, minZ, maxZ, center }

local function NormalizeRarity(val)
    if val == nil then return nil end
    if typeof(val) == "number" then
        for _, r in ipairs(RARITY_LIST) do
            if r.id == val then return r.name end
        end
    end
    local s = string.lower(tostring(val))
    for _, r in ipairs(RARITY_LIST) do
        if s == string.lower(r.name) then return r.name end
        for _, alias in ipairs(r.aliases) do
            if string.find(s, alias, 1, true) then
                return r.name
            end
        end
    end
    return nil
end

local function NormalizeBiome(val)
    if val == nil then return nil end
    if typeof(val) == "number" then
        for _, b in ipairs(BIOME_LIST) do
            if b.id == val then return b.name end
        end
    end
    local s = string.lower(tostring(val))
    for _, b in ipairs(BIOME_LIST) do
        if s == string.lower(b.name) then return b.name end
        for _, alias in ipairs(b.aliases) do
            if string.find(s, alias, 1, true) then
                return b.name
            end
        end
    end
    return nil
end

-- Bangun peta koordinat dari Workspace.Limits (Zone_1_Stage1 .. Zone_14_Santa)
local function BuildZoneBounds()
    table.clear(ZoneBounds)
    local limitsFolder = Workspace:FindFirstChild("Limits")
    if not limitsFolder then return end

    for _, zoneFolder in ipairs(limitsFolder:GetChildren()) do
        local biomeName = NormalizeBiome(zoneFolder.Name)
        if biomeName then
            local minX, maxX = math.huge, -math.huge
            local minZ, maxZ = math.huge, -math.huge
            local sumPos = Vector3.zero
            local count = 0

            for _, desc in ipairs(zoneFolder:GetDescendants()) do
                if desc:IsA("BasePart") then
                    local p = desc.Position
                    local half = desc.Size * 0.5
                    minX = math.min(minX, p.X - half.X)
                    maxX = math.max(maxX, p.X + half.X)
                    minZ = math.min(minZ, p.Z - half.Z)
                    maxZ = math.max(maxZ, p.Z + half.Z)
                    sumPos += p
                    count += 1
                end
            end

            if count > 0 then
                table.insert(ZoneBounds, {
                    name = biomeName,
                    minX = minX - 15,
                    maxX = maxX + 15,
                    minZ = minZ - 15,
                    maxZ = maxZ + 15,
                    center = sumPos / count,
                })
            end
        end
    end
end

-- Scan ModuleScript di ReplicatedStorage untuk membaca data Egg/Rarity/Biome game
local function ScanGameModules()
    for _, obj in ipairs(ReplicatedStorage:GetDescendants()) do
        if obj:IsA("ModuleScript") then
            local ok, data = pcall(require, obj)
            if ok and typeof(data) == "table" then
                for k, v in pairs(data) do
                    if typeof(v) == "table" then
                        local rawName = v.Name or v.Title or (typeof(k) == "string" and k or nil)
                        local rawRarity = v.Rarity or v.RarityId or v.Tier or v.Grade
                        local rawBiome = v.Biome or v.BiomeId or v.Zone or v.ZoneId
                        if rawName and (rawRarity or rawBiome) then
                            local key = string.lower(tostring(rawName))
                            EggMetaCache[key] = EggMetaCache[key] or {}
                            if rawRarity then
                                EggMetaCache[key].rarity = NormalizeRarity(rawRarity) or tostring(rawRarity)
                            end
                            if rawBiome then
                                EggMetaCache[key].biome = NormalizeBiome(rawBiome) or tostring(rawBiome)
                            end
                        end
                    end
                end
            end
        end
    end
end

BuildZoneBounds()
ScanGameModules()

--====================================================================
-- 3. DETEKSI TELUR, RARITY, BIOME & INTERAKSI PROXIMITYPROMPT
--====================================================================
local function GetEggRoot(eggModel)
    if not eggModel then return nil end
    if eggModel:IsA("BasePart") then return eggModel end
    local root = eggModel:FindFirstChild("Root")
    if root and root:IsA("BasePart") then return root end
    if eggModel.PrimaryPart then return eggModel.PrimaryPart end
    local brick = eggModel:FindFirstChild("Brick")
    if brick and brick:IsA("BasePart") then return brick end
    return eggModel:FindFirstChildWhichIsA("BasePart", true)
end

local function GetEggPrompt(eggModel)
    local root = eggModel:FindFirstChild("Root")
    if root then
        local p = root:FindFirstChildWhichIsA("ProximityPrompt")
        if p then return p end
    end
    return eggModel:FindFirstChildWhichIsA("ProximityPrompt", true)
end

local function DetectEggBiome(eggModel, rootPart)
    -- 1. Cek Attribute di Model / Root
    for _, target in ipairs({ eggModel, rootPart }) do
        if target then
            for attrName, attrVal in pairs(target:GetAttributes()) do
                local lowAttr = string.lower(attrName)
                if string.find(lowAttr, "biome") or string.find(lowAttr, "zone") then
                    local b = NormalizeBiome(attrVal)
                    if b then return b end
                end
            end
        end
    end

    -- 2. Cek Parent Hierarchy (misal di dalam folder Zone_12_Guardian)
    local parent = eggModel.Parent
    while parent and parent ~= Workspace do
        local b = NormalizeBiome(parent.Name)
        if b then return b end
        parent = parent.Parent
    end

    -- 3. Cek Cache ModuleScript
    local cached = EggMetaCache[string.lower(eggModel.Name)]
    if cached and cached.biome then
        return cached.biome
    end

    -- 4. Cek Posisi terhadap Workspace.Limits (Zone_1 .. Zone_14)
    if rootPart and #ZoneBounds > 0 then
        local pos = rootPart.Position
        for _, zb in ipairs(ZoneBounds) do
            if pos.X >= zb.minX and pos.X <= zb.maxX and pos.Z >= zb.minZ and pos.Z <= zb.maxZ then
                return zb.name
            end
        end
        -- Fallback: zona terdekat secara horizontal
        local bestName, bestDist = nil, math.huge
        for _, zb in ipairs(ZoneBounds) do
            local dist = (Vector2.new(pos.X, pos.Z) - Vector2.new(zb.center.X, zb.center.Z)).Magnitude
            if dist < bestDist then
                bestDist = dist
                bestName = zb.name
            end
        end
        if bestName and bestDist < 600 then
            return bestName
        end
    end

    return "Unknown"
end

local function DetectEggRarity(eggModel, rootPart)
    -- 1. Cek Attribute di Model / Root
    for _, target in ipairs({ eggModel, rootPart }) do
        if target then
            for attrName, attrVal in pairs(target:GetAttributes()) do
                local lowAttr = string.lower(attrName)
                if string.find(lowAttr, "rarity") or string.find(lowAttr, "tier") or string.find(lowAttr, "grade") then
                    local r = NormalizeRarity(attrVal)
                    if r then return r end
                end
            end
        end
    end

    -- 2. Cek Value Objects (StringValue / IntValue) di dalam Egg
    for _, desc in ipairs(eggModel:GetDescendants()) do
        if desc:IsA("StringValue") or desc:IsA("IntValue") or desc:IsA("NumberValue") then
            local lowName = string.lower(desc.Name)
            if string.find(lowName, "rarity") or string.find(lowName, "tier") then
                local r = NormalizeRarity(desc.Value)
                if r then return r end
            end
        end
    end

    -- 3. Cek BillboardGui / TextLabel di atas telur
    for _, desc in ipairs(eggModel:GetDescendants()) do
        if desc:IsA("TextLabel") and desc.Text ~= "" then
            local r = NormalizeRarity(desc.Text)
            if r then return r end
        end
    end

    -- 4. Cek Cache ModuleScript
    local cached = EggMetaCache[string.lower(eggModel.Name)]
    if cached and cached.rarity then
        return cached.rarity
    end

    -- 5. Cek jika berada di folder EggsRare
    if eggModel.Parent and string.find(string.lower(eggModel.Parent.Name), "rare") then
        return "Rare"
    end

    return "Common"
end

local function IsTableEmpty(t)
    return next(t) == nil
end

local function MatchFilters(rarityName, biomeName)
    local rarityOk = IsTableEmpty(State.SelectedRarities) or (State.SelectedRarities[rarityName] == true)
    local biomeOk = IsTableEmpty(State.SelectedBiomes) or (State.SelectedBiomes[biomeName] == true)
    return rarityOk and biomeOk
end

local function CollectValidEggs()
    local results = {}
    local seen = {}

    local function checkCandidate(obj)
        if seen[obj] then return end
        if not obj:IsA("Model") then return end
        if Players:GetPlayerFromCharacter(obj) then return end
        -- Abaikan telur yang sedang dibawa karakter (CarriedEgg)
        if string.find(string.lower(obj.Name), "carried") then return end

        local prompt = GetEggPrompt(obj)
        if not prompt or not prompt.Enabled then return end
        local actionLow = string.lower(prompt.ActionText or "")
        if actionLow ~= "" and not string.find(actionLow, "steal") and not string.find(actionLow, "take") and not string.find(actionLow, "ambil") then
            return
        end

        local root = GetEggRoot(obj)
        if not root then return end

        seen[obj] = true
        local rarity = DetectEggRarity(obj, root)
        local biome = DetectEggBiome(obj, root)

        if MatchFilters(rarity, biome) then
            table.insert(results, {
                model = obj,
                root = root,
                prompt = prompt,
                name = obj.Name,
                rarity = rarity,
                biome = biome,
            })
        end
    end

    -- Cek folder Eggs & EggsRare terlebih dahulu, lalu Workspace umum
    for _, folderName in ipairs({ "Eggs", "EggsRare", "SpawnedEggs" }) do
        local f = Workspace:FindFirstChild(folderName)
        if f then
            for _, child in ipairs(f:GetChildren()) do
                checkCandidate(child)
            end
        end
    end

    for _, child in ipairs(Workspace:GetChildren()) do
        checkCandidate(child)
    end

    return results
end

local function GetCarriedCount()
    local count = 0
    local char = LocalPlayer.Character
    if char then
        for _, child in ipairs(char:GetChildren()) do
            if string.find(string.lower(child.Name), "carriedegg") then
                count += 1
            end
        end
    end
    for _, child in ipairs(LocalPlayer:GetChildren()) do
        if string.find(string.lower(child.Name), "carriedegg") then
            count += 1
        end
    end
    return count
end

local function TriggerStealPrompt(prompt)
    if not prompt or not prompt.Parent then return false end
    -- Prioritaskan fireproximityprompt bawaan Delta Executor
    if typeof(fireproximityprompt) == "function" then
        pcall(function()
            fireproximityprompt(prompt)
        end)
        return true
    end
    -- Fallback standar jika fireproximityprompt tidak tersedia
    pcall(function()
        prompt:InputHoldBegin()
        task.wait((prompt.HoldDuration or 0.46) + 0.08)
        prompt:InputHoldEnd()
    end)
    return true
end

local function ReturnToBase()
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if hrp and State.BaseCFrame then
        State.StatusText = "Kembali ke Base untuk setor telur..."
        hrp.AssemblyLinearVelocity = Vector3.zero
        hrp.CFrame = State.BaseCFrame + Vector3.new(0, 3, 0)
        task.wait(0.35)
    end
end

--====================================================================
-- 4. MAIN AUTOMATION LOOP
--====================================================================
task.spawn(function()
    while task.wait(0.2) do
        if State.AutoSteal then
            local char = LocalPlayer.Character
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            if not hrp then
                State.StatusText = "Menunggu karakter respawn..."
                continue
            end

            if #ZoneBounds == 0 then
                BuildZoneBounds()
            end

            local carried = GetCarriedCount()
            if State.AutoReturnBase and carried >= State.MaxCarryBatch then
                ReturnToBase()
                continue
            end

            local eggs = CollectValidEggs()
            if #eggs == 0 then
                State.StatusText = "Mencari telur sesuai filter..."
                continue
            end

            -- Urutkan berdasarkan jarak terdekat agar cepat
            table.sort(eggs, function(a, b)
                return (a.root.Position - hrp.Position).Magnitude < (b.root.Position - hrp.Position).Magnitude
            end)

            local target = eggs[1]
            if target and target.model and target.model.Parent and target.root then
                State.StatusText = string.format("Mengambil: %s [%s | %s]", target.name, target.rarity, target.biome)
                State.LastEggText = string.format("%s (%s - %s)", target.name, target.rarity, target.biome)

                -- Teleport tepat di dekat Root (MaxActivationDistance = 18.44)
                hrp.AssemblyLinearVelocity = Vector3.zero
                hrp.CFrame = target.root.CFrame * CFrame.new(0, 2.5, 3)
                task.wait(0.12)

                TriggerStealPrompt(target.prompt)
                task.wait(State.StealDelay)

                State.TotalStolen += 1

                if State.AutoReturnBase and GetCarriedCount() >= State.MaxCarryBatch then
                    ReturnToBase()
                end
            end
        end
    end
end)

--====================================================================
-- 5. UI THEME: DARK PURPLE & BLACK (Mobile Friendly + Floating Button)
--====================================================================
local C_BG_MAIN     = Color3.fromRGB(14, 10, 22)
local C_BG_SIDEBAR  = Color3.fromRGB(20, 14, 32)
local C_BG_CARD     = Color3.fromRGB(26, 18, 42)
local C_BG_ITEM     = Color3.fromRGB(34, 24, 54)
local C_ACCENT      = Color3.fromRGB(157, 78, 221)
local C_ACCENT_SOFT = Color3.fromRGB(110, 50, 168)
local C_TEXT_MAIN   = Color3.fromRGB(245, 240, 255)
local C_TEXT_DIM    = Color3.fromRGB(175, 162, 200)
local C_GREEN       = Color3.fromRGB(80, 220, 130)
local C_BORDER      = Color3.fromRGB(75, 45, 115)

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "ArcXHub_EggSteal"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local parentOk = pcall(function()
    ScreenGui.Parent = game:GetService("CoreGui")
end)
if not parentOk then
    ScreenGui.Parent = PlayerGui
end

local function MakeCorner(parent, radius)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, radius or 8)
    c.Parent = parent
    return c
end

local function MakeStroke(parent, color, thickness)
    local s = Instance.new("UIStroke")
    s.Color = color or C_BORDER
    s.Thickness = thickness or 1
    s.Parent = parent
    return s
end

local function MakeDraggable(frame, dragHandle)
    dragHandle = dragHandle or frame
    local dragging, dragInput, dragStart, startPos
    dragHandle.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = frame.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then
                    dragging = false
                end
            end)
        end
    end)
    dragHandle.InputChanged:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
            dragInput = input
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if input == dragInput and dragging then
            local delta = input.Position - dragStart
            frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
        end
    end)
end

-- Floating Reopen Button (ArcX)
local FloatBtn = Instance.new("TextButton")
FloatBtn.Name = "FloatingToggle"
FloatBtn.Size = UDim2.new(0, 48, 0, 48)
FloatBtn.Position = UDim2.new(0, 16, 0.25, 0)
FloatBtn.BackgroundColor3 = C_BG_SIDEBAR
FloatBtn.Text = "ArcX"
FloatBtn.Font = Enum.Font.GothamBold
FloatBtn.TextSize = 13
FloatBtn.TextColor3 = C_TEXT_MAIN
FloatBtn.Parent = ScreenGui
MakeCorner(FloatBtn, 24)
MakeStroke(FloatBtn, C_ACCENT, 2)
MakeDraggable(FloatBtn)

-- Main Window
local MainFrame = Instance.new("Frame")
MainFrame.Name = "MainFrame"
MainFrame.Size = UDim2.new(0, 490, 0, 320)
MainFrame.Position = UDim2.new(0.5, -245, 0.5, -160)
MainFrame.BackgroundColor3 = C_BG_MAIN
MainFrame.Parent = ScreenGui
MakeCorner(MainFrame, 12)
MakeStroke(MainFrame, C_BORDER, 1.5)

FloatBtn.MouseButton1Click:Connect(function()
    MainFrame.Visible = not MainFrame.Visible
end)

-- Top Bar
local TopBar = Instance.new("Frame")
TopBar.Size = UDim2.new(1, 0, 0, 38)
TopBar.BackgroundColor3 = C_BG_SIDEBAR
TopBar.Parent = MainFrame
MakeCorner(TopBar, 12)
MakeDraggable(MainFrame, TopBar)

local TitleLbl = Instance.new("TextLabel")
TitleLbl.Size = UDim2.new(0.6, 0, 1, 0)
TitleLbl.Position = UDim2.new(0, 14, 0, 0)
TitleLbl.BackgroundTransparency = 1
TitleLbl.Text = "ArcXHub  |  Auto Steal Egg"
TitleLbl.Font = Enum.Font.GothamBold
TitleLbl.TextSize = 14
TitleLbl.TextColor3 = C_TEXT_MAIN
TitleLbl.TextXAlignment = Enum.TextXAlignment.Left
TitleLbl.Parent = TopBar

local PerfLbl = Instance.new("TextLabel")
PerfLbl.Size = UDim2.new(0.28, 0, 1, 0)
PerfLbl.Position = UDim2.new(0.6, 0, 0, 0)
PerfLbl.BackgroundTransparency = 1
PerfLbl.Text = "60 FPS | 0 ms"
PerfLbl.Font = Enum.Font.GothamSemibold
PerfLbl.TextSize = 11
PerfLbl.TextColor3 = C_TEXT_DIM
PerfLbl.TextXAlignment = Enum.TextXAlignment.Right
PerfLbl.Parent = TopBar

local MinBtn = Instance.new("TextButton")
MinBtn.Size = UDim2.new(0, 28, 0, 24)
MinBtn.Position = UDim2.new(1, -36, 0.5, -12)
MinBtn.BackgroundColor3 = C_BG_ITEM
MinBtn.Text = "-"
MinBtn.Font = Enum.Font.GothamBold
MinBtn.TextSize = 15
MinBtn.TextColor3 = C_TEXT_MAIN
MinBtn.Parent = TopBar
MakeCorner(MinBtn, 6)
MinBtn.MouseButton1Click:Connect(function()
    MainFrame.Visible = false
end)

-- Sidebar Navigation
local Sidebar = Instance.new("Frame")
Sidebar.Size = UDim2.new(0, 122, 1, -46)
Sidebar.Position = UDim2.new(0, 8, 0, 42)
Sidebar.BackgroundColor3 = C_BG_SIDEBAR
Sidebar.Parent = MainFrame
MakeCorner(Sidebar, 10)
MakeStroke(Sidebar, C_BORDER, 1)

local SideLayout = Instance.new("UIListLayout")
SideLayout.Padding = UDim.new(0, 6)
SideLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
SideLayout.Parent = Sidebar

local SidePad = Instance.new("UIPadding")
SidePad.PaddingTop = UDim.new(0, 10)
SidePad.Parent = Sidebar

-- Content Container
local ContentArea = Instance.new("Frame")
ContentArea.Size = UDim2.new(1, -144, 1, -46)
ContentArea.Position = UDim2.new(0, 136, 0, 42)
ContentArea.BackgroundColor3 = C_BG_CARD
ContentArea.Parent = MainFrame
MakeCorner(ContentArea, 10)
MakeStroke(ContentArea, C_BORDER, 1)

local Pages = {}
local TabButtons = {}

local function CreatePage(name)
    local scroll = Instance.new("ScrollingFrame")
    scroll.Name = name .. "_Page"
    scroll.Size = UDim2.new(1, -12, 1, -12)
    scroll.Position = UDim2.new(0, 6, 0, 6)
    scroll.BackgroundTransparency = 1
    scroll.BorderSizePixel = 0
    scroll.ScrollBarThickness = 4
    scroll.ScrollBarImageColor3 = C_ACCENT
    scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    scroll.Visible = false
    scroll.Parent = ContentArea

    local layout = Instance.new("UIListLayout")
    layout.Padding = UDim.new(0, 7)
    layout.Parent = scroll

    Pages[name] = scroll
    return scroll
end

local function SwitchTab(name)
    for tabName, page in pairs(Pages) do
        page.Visible = (tabName == name)
    end
    for tabName, btn in pairs(TabButtons) do
        if tabName == name then
            btn.BackgroundColor3 = C_ACCENT
            btn.TextColor3 = C_TEXT_MAIN
        else
            btn.BackgroundColor3 = C_BG_ITEM
            btn.TextColor3 = C_TEXT_DIM
        end
    end
end

local function CreateTabButton(name, label)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 106, 0, 32)
    btn.BackgroundColor3 = C_BG_ITEM
    btn.Text = label
    btn.Font = Enum.Font.GothamSemibold
    btn.TextSize = 12
    btn.TextColor3 = C_TEXT_DIM
    btn.Parent = Sidebar
    MakeCorner(btn, 7)
    btn.MouseButton1Click:Connect(function()
        SwitchTab(name)
    end)
    TabButtons[name] = btn
    return btn
end

-- Helper UI Elements
local function CreateToggleRow(parent, title, desc, defaultVal, callback)
    local card = Instance.new("Frame")
    card.Size = UDim2.new(1, -6, 0, 48)
    card.BackgroundColor3 = C_BG_ITEM
    card.Parent = parent
    MakeCorner(card, 8)
    MakeStroke(card, C_BORDER, 1)

    local lblTitle = Instance.new("TextLabel")
    lblTitle.Size = UDim2.new(0.72, 0, 0, 20)
    lblTitle.Position = UDim2.new(0, 10, 0, 5)
    lblTitle.BackgroundTransparency = 1
    lblTitle.Text = title
    lblTitle.Font = Enum.Font.GothamBold
    lblTitle.TextSize = 12
    lblTitle.TextColor3 = C_TEXT_MAIN
    lblTitle.TextXAlignment = Enum.TextXAlignment.Left
    lblTitle.Parent = card

    local lblDesc = Instance.new("TextLabel")
    lblDesc.Size = UDim2.new(0.72, 0, 0, 16)
    lblDesc.Position = UDim2.new(0, 10, 0, 25)
    lblDesc.BackgroundTransparency = 1
    lblDesc.Text = desc
    lblDesc.Font = Enum.Font.Gotham
    lblDesc.TextSize = 10
    lblDesc.TextColor3 = C_TEXT_DIM
    lblDesc.TextXAlignment = Enum.TextXAlignment.Left
    lblDesc.Parent = card

    local stateVal = defaultVal
    local toggleBtn = Instance.new("TextButton")
    toggleBtn.Size = UDim2.new(0, 58, 0, 26)
    toggleBtn.Position = UDim2.new(1, -68, 0.5, -13)
    toggleBtn.BackgroundColor3 = stateVal and C_ACCENT or C_BG_MAIN
    toggleBtn.Text = stateVal and "ON" or "OFF"
    toggleBtn.Font = Enum.Font.GothamBold
    toggleBtn.TextSize = 11
    toggleBtn.TextColor3 = stateVal and C_TEXT_MAIN or C_TEXT_DIM
    toggleBtn.Parent = card
    MakeCorner(toggleBtn, 6)
    MakeStroke(toggleBtn, stateVal and C_ACCENT or C_BORDER, 1)

    toggleBtn.MouseButton1Click:Connect(function()
        stateVal = not stateVal
        toggleBtn.BackgroundColor3 = stateVal and C_ACCENT or C_BG_MAIN
        toggleBtn.Text = stateVal and "ON" or "OFF"
        toggleBtn.TextColor3 = stateVal and C_TEXT_MAIN or C_TEXT_DIM
        callback(stateVal)
    end)

    return card
end

local function CreateActionButton(parent, title, callback)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, -6, 0, 34)
    btn.BackgroundColor3 = C_ACCENT_SOFT
    btn.Text = title
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 12
    btn.TextColor3 = C_TEXT_MAIN
    btn.Parent = parent
    MakeCorner(btn, 8)
    MakeStroke(btn, C_ACCENT, 1)
    btn.MouseButton1Click:Connect(callback)
    return btn
end

--====================================================================
-- 6. ISI TAB 1: AUTO STEAL
--====================================================================
local PageSteal = CreatePage("Steal")
CreateTabButton("Steal", "Auto Steal")

local StatusBox = Instance.new("Frame")
StatusBox.Size = UDim2.new(1, -6, 0, 56)
StatusBox.BackgroundColor3 = C_BG_MAIN
StatusBox.Parent = PageSteal
MakeCorner(StatusBox, 8)
MakeStroke(StatusBox, C_ACCENT, 1)

local StatusLbl = Instance.new("TextLabel")
StatusLbl.Size = UDim2.new(1, -16, 0, 22)
StatusLbl.Position = UDim2.new(0, 8, 0, 5)
StatusLbl.BackgroundTransparency = 1
StatusLbl.Text = "Status: Idle"
StatusLbl.Font = Enum.Font.GothamBold
StatusLbl.TextSize = 11
StatusLbl.TextColor3 = C_GREEN
StatusLbl.TextXAlignment = Enum.TextXAlignment.Left
StatusLbl.Parent = StatusBox

local InfoLbl = Instance.new("TextLabel")
InfoLbl.Size = UDim2.new(1, -16, 0, 20)
InfoLbl.Position = UDim2.new(0, 8, 0, 28)
InfoLbl.BackgroundTransparency = 1
InfoLbl.Text = "Filter: Semua Rarity | Semua Biome"
InfoLbl.Font = Enum.Font.Gotham
InfoLbl.TextSize = 10
InfoLbl.TextColor3 = C_TEXT_DIM
InfoLbl.TextXAlignment = Enum.TextXAlignment.Left
InfoLbl.Parent = StatusBox

CreateToggleRow(PageSteal, "Auto Steal Egg", "Ambil telur sesuai Rarity & Biome", false, function(val)
    State.AutoSteal = val
    if not val then
        State.StatusText = "Dimatikan oleh user"
    end
end)

CreateToggleRow(PageSteal, "Auto Return Base", "Otomatis pulang ke Base untuk setor telur", true, function(val)
    State.AutoReturnBase = val
end)

CreateActionButton(PageSteal, "Set Base Spot (Posisi Berdiri Sekarang)", function()
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if hrp then
        State.BaseCFrame = hrp.CFrame
        State.StatusText = string.format("Base Spot disimpan (%.0f, %.0f, %.0f)", hrp.Position.X, hrp.Position.Y, hrp.Position.Z)
    end
end)

CreateActionButton(PageSteal, "Scan & Print Telur Terdeteksi (Console)", function()
    BuildZoneBounds()
    ScanGameModules()
    local eggs = CollectValidEggs()
    print("=== [ArcXHub] SCAN TELUR (" .. tostring(#eggs) .. " cocok filter) ===")
    for i, e in ipairs(eggs) do
        print(string.format("[%d] %s | Rarity=%s | Biome=%s", i, e.name, e.rarity, e.biome))
    end
    State.StatusText = "Scan selesai: " .. tostring(#eggs) .. " telur cocok filter"
end)

--====================================================================
-- 7. ISI TAB 2: FILTER RARITY
--====================================================================
local PageRarity = CreatePage("Rarity")
CreateTabButton("Rarity", "Steal Rarity")

local RarityChipButtons = {}

CreateActionButton(PageRarity, "Reset Filter Rarity (Kosong = Ambil Semua)", function()
    table.clear(State.SelectedRarities)
    for _, btn in pairs(RarityChipButtons) do
        btn.BackgroundColor3 = C_BG_ITEM
        btn.TextColor3 = C_TEXT_DIM
    end
end)

for _, r in ipairs(RARITY_LIST) do
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, -6, 0, 32)
    btn.BackgroundColor3 = C_BG_ITEM
    btn.Text = string.format("[%d]  %s", r.id, r.name)
    btn.Font = Enum.Font.GothamSemibold
    btn.TextSize = 12
    btn.TextColor3 = C_TEXT_DIM
    btn.Parent = PageRarity
    MakeCorner(btn, 7)
    MakeStroke(btn, C_BORDER, 1)

    btn.MouseButton1Click:Connect(function()
        if State.SelectedRarities[r.name] then
            State.SelectedRarities[r.name] = nil
            btn.BackgroundColor3 = C_BG_ITEM
            btn.TextColor3 = C_TEXT_DIM
        else
            State.SelectedRarities[r.name] = true
            btn.BackgroundColor3 = C_ACCENT
            btn.TextColor3 = C_TEXT_MAIN
        end
    end)

    RarityChipButtons[r.name] = btn
end

--====================================================================
-- 8. ISI TAB 3: FILTER BIOME
--====================================================================
local PageBiome = CreatePage("Biome")
CreateTabButton("Biome", "Steal Biome")

local BiomeChipButtons = {}

CreateActionButton(PageBiome, "Reset Filter Biome (Kosong = Ambil Semua)", function()
    table.clear(State.SelectedBiomes)
    for _, btn in pairs(BiomeChipButtons) do
        btn.BackgroundColor3 = C_BG_ITEM
        btn.TextColor3 = C_TEXT_DIM
    end
end)

for _, b in ipairs(BIOME_LIST) do
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, -6, 0, 32)
    btn.BackgroundColor3 = C_BG_ITEM
    btn.Text = string.format("Biome %d  -  %s", b.id, b.name)
    btn.Font = Enum.Font.GothamSemibold
    btn.TextSize = 12
    btn.TextColor3 = C_TEXT_DIM
    btn.Parent = PageBiome
    MakeCorner(btn, 7)
    MakeStroke(btn, C_BORDER, 1)

    btn.MouseButton1Click:Connect(function()
        if State.SelectedBiomes[b.name] then
            State.SelectedBiomes[b.name] = nil
            btn.BackgroundColor3 = C_BG_ITEM
            btn.TextColor3 = C_TEXT_DIM
        else
            State.SelectedBiomes[b.name] = true
            btn.BackgroundColor3 = C_ACCENT
            btn.TextColor3 = C_TEXT_MAIN
        end
    end)

    BiomeChipButtons[b.name] = btn
end

SwitchTab("Steal")

--====================================================================
-- 9. LIVE UI & FPS/PING UPDATER
--====================================================================
local frameCounter = 0
local lastTick = tick()

RunService.RenderStepped:Connect(function()
    frameCounter += 1
    local now = tick()
    if now - lastTick >= 0.5 then
        local fps = math.floor(frameCounter / (now - lastTick))
        frameCounter = 0
        lastTick = now

        local ping = 0
        pcall(function()
            ping = math.floor(Stats.Network.ServerStatsItem["Data Ping"]:GetValue())
        end)
        PerfLbl.Text = string.format("%d FPS | %d ms", fps, ping)

        StatusLbl.Text = "Status: " .. State.StatusText

        local rCount, bCount = 0, 0
        for _ in pairs(State.SelectedRarities) do rCount += 1 end
        for _ in pairs(State.SelectedBiomes) do bCount += 1 end

        local rText = (rCount == 0) and "Semua Rarity" or (rCount .. " Rarity")
        local bText = (bCount == 0) and "Semua Biome" or (bCount .. " Biome")
        InfoLbl.Text = string.format("Filter: %s | %s | Terambil: %d", rText, bText, State.TotalStolen)
    end
end)
