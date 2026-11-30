--[[
    RYUZENX HUB  |  v3.0.0 (rebuild)  |  Survive the Killer
    Tab: Home, ESP, Movement, Auto, Survive, Visual, Settings
    Semua fitur OFF saat load. RightShift = sembunyikan/tampilkan window.
    Hanya mengubah sisi client kamu. Tidak ada fitur aim / serang pemain lain.
]]
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local VirtualUser = game:GetService("VirtualUser")
local Lighting = game:GetService("Lighting")
local LP = Players.LocalPlayer

local env = (getgenv and getgenv()) or _G
if env.RyuzenV3Unload then pcall(env.RyuzenV3Unload) end

local VERSION = "v3.0.0"
local hasFP = fireproximityprompt ~= nil
local hasFT = firetouchinterest ~= nil
local alive = true
local conns = {}
local function track(c) conns[#conns + 1] = c return c end

-- ===================== STATE =====================
local CFG = {
    espPlayer = false, espPrompt = false, espLoot = false, espGate = false,
    speed = false, walk = 30, fly = false, flySpeed = 60, noclip = false, antiAfk = false, tapTp = false,
    autoSteal = false, stealPat = "Steal", autoLoot = false, autoEscape = false,
    autoRevive = false, reviveFlee = true, fleeMode = "ally",
    fullbright = false, fovOn = false, fov = 70,
    alpha = 0.05,
}
local statuses = {}
local function setStatus(key, text)
    local l = statuses[key]
    if l then l.Text = text end
end

-- ===================== HELPERS =====================
local function char() return LP.Character end
local function root() local c = char() return c and c:FindFirstChild("HumanoidRootPart") end
local function hum() local c = char() return c and c:FindFirstChildOfClass("Humanoid") end
local function voidY() return workspace.FallenPartsDestroyHeight + 60 end

local function posOf(x)
    if not x then return nil end
    if x:IsA("BasePart") then return x.Position end
    if x:IsA("Model") then return x:GetPivot().Position end
    return nil
end
local function partOf(x)
    if not x then return nil end
    if x:IsA("BasePart") then return x end
    if x:IsA("Model") then return x.PrimaryPart or x:FindFirstChildWhichIsA("BasePart", true) end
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
local function nearestTo(pos, list)
    local best = math.huge
    for _, p in ipairs(list) do best = math.min(best, (p - pos).Magnitude) end
    return best
end
local function killerPositions()
    local out = {}
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LP and plr:GetAttribute("TeamID") == "Killer" then
            local r = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
            if r then out[#out + 1] = r.Position end
        end
    end
    return out
end

-- batas map dari bounding box folder yang memuat ExitGateway / LootSpawns
local MB = { t = -10 }
local function mapBounds()
    if MB.minX and os.clock() - MB.t < 5 then return MB end
    MB.t = os.clock()
    local top
    for _, d in ipairs(workspace:GetDescendants()) do
        if d.Name == "ExitGateway" or d.Name == "LootSpawns" then
            local cur = d
            while cur.Parent and cur.Parent ~= workspace do cur = cur.Parent end
            if cur ~= workspace then top = cur break end
        end
    end
    if top then
        local a, b, c2, d2, e = math.huge, -math.huge, math.huge, -math.huge, -math.huge
        for _, part in ipairs(top:GetDescendants()) do
            if part:IsA("BasePart") and part.CanCollide and part.Anchored then
                local p, sz = part.Position, part.Size
                a = math.min(a, p.X - sz.X / 2); b = math.max(b, p.X + sz.X / 2)
                c2 = math.min(c2, p.Z - sz.Z / 2); d2 = math.max(d2, p.Z + sz.Z / 2)
                e = math.max(e, p.Y + sz.Y / 2)
            end
        end
        if a < b and c2 < d2 then
            MB.minX, MB.maxX, MB.minZ, MB.maxZ, MB.maxY = a, b, c2, d2, e
        end
    end
    return MB
end
local function inMap(p)
    local m = mapBounds()
    if not m.minX then return true end
    return p.X >= m.minX + 8 and p.X <= m.maxX - 8
        and p.Z >= m.minZ + 8 and p.Z <= m.maxZ - 8
        and p.Y <= m.maxY + 20
end

local function rayIgnore(extra)
    local rp = RaycastParams.new()
    rp.FilterType = Enum.RaycastFilterType.Exclude
    local list = { char() }
    if extra then list[#list + 1] = extra end
    rp.FilterDescendantsInstances = list
    return rp
end
-- lantai dekat ketinggian y (ray pendek dari 4 stud di atas y, turun 10). atap di atas tidak kena
local function surfaceNear(x, z, y, ignore)
    local hit = workspace:Raycast(Vector3.new(x, y + 4, z), Vector3.new(0, -10, 0), rayIgnore(ignore))
    if not hit then return nil end
    if not hit.Instance.CanCollide or hit.Instance.Transparency >= 0.9 then return nil end
    if hit.Normal.Y < 0.85 or hit.Position.Y <= voidY() or not inMap(hit.Position) then return nil end
    return hit.Position
end
local function notEdgeNear(p, ignore)
    local d, dy = 3, 2
    for _, o in ipairs({ Vector3.new(d, 0, 0), Vector3.new(-d, 0, 0), Vector3.new(0, 0, d), Vector3.new(0, 0, -d) }) do
        local g = surfaceNear(p.X + o.X, p.Z + o.Z, p.Y, ignore)
        if not g or math.abs(g.Y - p.Y) > dy then return false end
    end
    return true
end
local function clearPath(from, to)
    local a = from + Vector3.new(0, 2, 0)
    local b = to + Vector3.new(0, 2, 0)
    return workspace:Raycast(a, b - a, rayIgnore()) == nil
end
local function safeTP(pos, maxD)
    local r = root()
    if not r then return false end
    if pos.Y <= voidY() or not inMap(pos) then return false end
    if (pos - r.Position).Magnitude > maxD then return false end
    r.CFrame = CFrame.new(pos)
    r.AssemblyLinearVelocity = Vector3.zero
    return true
end
local function touchParts(inst)
    local r = root()
    if not (r and hasFT and inst) then return end
    local parts = {}
    if inst:IsA("BasePart") then parts[1] = inst end
    for _, p in ipairs(inst:GetDescendants()) do
        if p:IsA("BasePart") then parts[#parts + 1] = p end
    end
    for i, p in ipairs(parts) do
        if i > 4 then break end
        if p.CanTouch then
            pcall(firetouchinterest, r, p, 0)
            task.wait(0.2)
            pcall(firetouchinterest, r, p, 1)
        end
    end
end
-- jalan bertahap ke goal. berhenti kalau cond false, waktu habis (25 dtk), atau macet
local function walkTo(goal, cond)
    local t0 = os.clock()
    local bestD, stuckN = math.huge, 0
    while os.clock() - t0 < 25 do
        if not alive or not cond() then return false end
        local r = root()
        if not r then return false end
        local d = goal - r.Position
        if d.Magnitude <= 60 then break end
        if d.Magnitude < bestD - 1 then bestD, stuckN = d.Magnitude, 0 else stuckN += 1 end
        if stuckN >= 3 then return false end
        r.CFrame = CFrame.new(r.Position + d.Unit * 60)
        r.AssemblyLinearVelocity = Vector3.zero
        task.wait(0.2)
    end
    local r = root()
    if not r then return false end
    r.CFrame = CFrame.new(goal)
    r.AssemblyLinearVelocity = Vector3.zero
    return true
end

-- ===================== DATA LOOT =====================
local GENERIC = {
    Handle = true, Part = true, Border = true, Frame = true, Light = true, Model = true,
    Mesh = true, MeshPart = true, Union = true, Attachment = true, Glass = true, Trim = true,
    Base = true, Root = true, Sink = true, Stand = true, StandBase = true, Mic = true,
    Collider = true, Spawn = true,
}
-- SellPrice dasar dari ItemDatabase.Loot (sebelum COIN_MULTIPLIER; urutan relatif tetap benar)
local SELL = {
    lighter = 1, rusty_lantern = 1, gas_can = 1, green_bottle = 1, shattered_bottle = 1,
    broken_bottle = 1, shattered_shades = 1, broken_bulb = 1,
    pickaxe = 3, rusty_pipe = 3, rusty_cleaver = 3, busted_boombox = 3, car_engine = 3, tire = 3,
    trophy = 5, binoculars = 5, welding_goggles = 5, smartphone = 5, smartwatch = 5, laptop = 5,
    apocalypse_helmet = 15, golden_pocket_watch = 15, golden_compass = 15,
    gold_bars = 40, pendant = 40, treasure_chest = 200,
    direwick_ticket_2026 = 7,
    halloween_candy_orange = 1, halloween_candy_purple = 1, halloween_candy_red = 1,
    halloween_candy_green = 3, halloween_candy_yellow = 3,
    halloween_candy_blue = 5, halloween_candy_teal = 5,
    halloween_candy_hot_pink = 15, halloween_candy_gold = 40, halloween_candy_ghost_white = 200,
}
local function isNumeric(s) return s:match("^%d+$") ~= nil end
local function visualOf(c)
    for _, d in ipairs(c:GetDescendants()) do
        if d:IsA("MeshPart") and not GENERIC[d.Name] and not isNumeric(d.Name) then return d end
    end
    if c:IsA("BasePart") then return c end
    return c:FindFirstChildWhichIsA("BasePart", true)
end
local function lootName(c)
    local id = c:GetAttribute("Loot")
    if type(id) == "string" and SELL[id] then
        return id
    end
    for _, d in ipairs(c:GetDescendants()) do
        if d:IsA("MeshPart") and not GENERIC[d.Name] and not isNumeric(d.Name) then return d.Name end
    end
    if type(id) == "string" and id ~= "" then return id end
    return "?"
end
local function lootValue(c)
    local id = c:GetAttribute("Loot")
    if type(id) == "string" and SELL[id] then return SELL[id] end
    for _, d in ipairs(c:GetDescendants()) do
        if d:IsA("BillboardGui") and d.Name:lower():find("coin") then
            for _, t in ipairs(d:GetDescendants()) do
                if t:IsA("TextLabel") or t:IsA("TextButton") then
                    local n = t.Text:match("^%s*%+?%s*%$?%s*([%d,%.]+)%s*$")
                    if n then
                        local v = tonumber((n:gsub(",", "")))
                        if v then return v end
                    end
                end
            end
        end
    end
    return nil
end
local lootTakenAt, lootTried = {}, {}
local function lootAvailable(it)
    local c, v = it.loot, it.visual
    if not (c and c.Parent and v and v.Parent) then return false end
    if c:GetAttribute("Disabled") == true or c:GetAttribute("Taken") == true then return false end
    if v.Transparency >= 0.9 then return false end
    local t = lootTakenAt[it.key]
    if t and os.clock() < t then return false end
    return true
end

-- ===================== WORLD SCAN =====================
local worldItems, lastScan = {}, -10
local function scanWorld()
    local items = {}
    for _, d in ipairs(workspace:GetDescendants()) do
        if d:IsA("ProximityPrompt") then
            if d.Enabled and not inCharacter(d) and not d:FindFirstAncestor("LootSpawns") and #items < 400 then
                local host = d.Parent
                if partOf(host) then
                    local label = d.ActionText ~= "" and d.ActionText or "?"
                    if d.ObjectText ~= "" then label = label .. " / " .. d.ObjectText end
                    items[#items + 1] = { key = d, hlTarget = host, adornee = partOf(host), kind = "prompt",
                        color = Color3.new(1, 1, 1), label = label, prompt = d }
                end
            end
        elseif d:IsA("Folder") or d:IsA("Model") then
            if d.Name == "LootSpawns" then
                for _, c in ipairs(d:GetChildren()) do
                    local visual = visualOf(c)
                    if visual then
                        local v = lootValue(c)
                        local name = lootName(c)
                        local valTxt = v and string.format('<font color="#FFD700">%s koin</font>', tostring(v))
                            or '<font color="#AAAAAA">nilai ?</font>'
                        items[#items + 1] = { key = c, hlTarget = c, adornee = visual, kind = "loot",
                            color = Color3.new(1, 1, 1),
                            label = string.format('<font color="#FFFFFF">%s</font> | %s', name, valTxt),
                            name = name, value = v, loot = c, visual = visual }
                    end
                end
            elseif d.Name == "ExitGateway" and d:IsA("Model") and partOf(d) then
                items[#items + 1] = { key = d, hlTarget = d, adornee = partOf(d), kind = "gate",
                    color = Color3.new(1, 1, 1), label = "GATE", gate = d }
            end
        end
    end
    return items
end

-- ===================== ESP =====================
local ESP_FLAG = { player = "espPlayer", prompt = "espPrompt", loot = "espLoot", gate = "espGate" }
local esp = {}
local GREEN = Color3.fromRGB(60, 255, 90)
local RED = Color3.fromRGB(255, 60, 60)
local function clearEsp(key)
    local e = esp[key]
    if not e then return end
    esp[key] = nil
    pcall(function() e.hl:Destroy() end)
    pcall(function() e.bb:Destroy() end)
end
local function playerItems()
    local out = {}
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LP then
            local c = plr.Character
            local part = c and (c:FindFirstChild("HumanoidRootPart") or partOf(c))
            if c and part and plr:GetAttribute("Dead") ~= true then
                local team = plr:GetAttribute("TeamID")
                local col = Color3.new(1, 1, 1)
                if team == "Killer" then col = RED elseif team == "Survivor" then col = GREEN end
                local down = plr:GetAttribute("Downed") == true
                out[#out + 1] = { key = plr, hlTarget = c, adornee = part, kind = "player", color = col,
                    label = plr.Name .. (team and (" " .. tostring(team)) or "") .. (down and " DOWN" or "") }
            end
        end
    end
    return out
end
local function applyEsp(list, me)
    local seen = {}
    for _, t in ipairs(list) do
        local flag = ESP_FLAG[t.kind]
        local target = t.hlTarget
        if flag and CFG["esp" .. t.kind:sub(1, 1):upper() .. t.kind:sub(2)] and target and target.Parent
            and t.adornee and t.adornee.Parent and (t.kind ~= "loot" or lootAvailable(t)) then
            local pos = posOf(target)
            local d = (me and pos) and (pos - me).Magnitude or 0
            if d <= 600 then
                if t.kind == "gate" then
                    local open = t.gate:GetAttribute("Open") == true
                    t.color = open and GREEN or RED
                    t.label = "GATE " .. (open and "BUKA" or "TUTUP")
                end
                seen[t.key] = true
                local e = esp[t.key]
                if not e or e.target ~= target or not e.hl.Parent then
                    clearEsp(t.key)
                    local hl = Instance.new("Highlight")
                    hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                    hl.FillTransparency = 0.6
                    hl.Adornee = target
                    hl.Parent = target
                    local bb = Instance.new("BillboardGui")
                    bb.Size = UDim2.fromOffset(260, 26)
                    bb.StudsOffset = Vector3.new(0, 3, 0)
                    bb.AlwaysOnTop = true
                    bb.Adornee = t.adornee
                    bb.Parent = t.adornee
                    local lbl = Instance.new("TextLabel")
                    lbl.Size = UDim2.fromScale(1, 1)
                    lbl.BackgroundTransparency = 1
                    lbl.Font = Enum.Font.GothamBold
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

-- ===================== MOVEMENT =====================
local flyBV, flyBG
local holdUp, holdDown = false, false
local ncOrig = {}
local tapStart = {}
local savedCF = nil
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
track(RunService.Heartbeat:Connect(function(dt)
    if not alive then return end
    local c = char()
    local h, r = hum(), root()
    if not (c and h and r) or h.Health <= 0 then return end
    local cam = workspace.CurrentCamera
    if CFG.speed and not CFG.fly then
        local md = h.MoveDirection
        if md.Magnitude > 0.01 then r.CFrame = r.CFrame + md.Unit * CFG.walk * dt end
    end
    if CFG.fly and cam then
        if not (flyBV and flyBV.Parent) then startFly(r, h) end
        if flyBV and flyBG then
            h.PlatformStand = true
            local dir, md = Vector3.zero, h.MoveDirection
            if md.Magnitude > 0 then
                local lv = cam.CFrame:VectorToObjectSpace(md)
                dir = cam.CFrame.RightVector * lv.X + cam.CFrame.LookVector * -lv.Z
            end
            dir = dir + Vector3.new(0, (holdUp and 1 or 0) - (holdDown and 1 or 0), 0)
            flyBV.Velocity = dir.Magnitude > 0.01 and dir.Unit * CFG.flySpeed or Vector3.zero
            local look = cam.CFrame.LookVector
            local flat = Vector3.new(look.X, 0, look.Z)
            if flat.Magnitude > 0.01 then flyBG.CFrame = CFrame.lookAt(r.Position, r.Position + flat) end
        end
    elseif flyBV then
        stopFly()
    end
end))
-- noclip: simpan CanCollide asli, kembalikan saat OFF
track(RunService.Stepped:Connect(function()
    if not alive then return end
    local c = char()
    if CFG.noclip and c then
        for _, p in ipairs(c:GetDescendants()) do
            if p:IsA("BasePart") and p.CanCollide then
                ncOrig[p] = true
                p.CanCollide = false
            end
        end
    elseif next(ncOrig) then
        for p in pairs(ncOrig) do
            if p.Parent then p.CanCollide = true end
        end
        ncOrig = {}
    end
end))
track(LP.Idled:Connect(function()
    if CFG.antiAfk then
        VirtualUser:CaptureController()
        VirtualUser:ClickButton2(Vector2.zero)
    end
end))
local function tapTeleport(sp)
    local c = char()
    local r, h = root(), hum()
    local cam = workspace.CurrentCamera
    if not (c and r and h and cam) then return end
    local ray = cam:ScreenPointToRay(sp.X, sp.Y)
    local rp = RaycastParams.new()
    rp.FilterType = Enum.RaycastFilterType.Exclude
    rp.FilterDescendantsInstances = { c }
    local hit = workspace:Raycast(ray.Origin, ray.Direction * 3000, rp)
    if not hit then return end
    local rot = r.CFrame - r.CFrame.Position
    r.CFrame = CFrame.new(hit.Position + Vector3.new(0, h.HipHeight + r.Size.Y / 2 + 0.5, 0)) * rot
    r.AssemblyLinearVelocity = Vector3.zero
end
local function isPointer(i)
    return i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch
end
track(UIS.InputBegan:Connect(function(i, gp)
    if gp or not CFG.tapTp or not isPointer(i) then return end
    tapStart[i] = { pos = i.Position, t = os.clock() }
end))
track(UIS.InputEnded:Connect(function(i)
    local st = tapStart[i]
    if not st then return end
    tapStart[i] = nil
    if CFG.tapTp and (i.Position - st.pos).Magnitude < 12 and os.clock() - st.t < 0.35 then
        tapTeleport(i.Position)
    end
end))
track(UIS.InputBegan:Connect(function(i, gp)
    if gp then return end
    if i.KeyCode == Enum.KeyCode.Space then holdUp = true
    elseif i.KeyCode == Enum.KeyCode.LeftShift then holdDown = true end
end))
track(UIS.InputEnded:Connect(function(i)
    if i.KeyCode == Enum.KeyCode.Space then holdUp = false
    elseif i.KeyCode == Enum.KeyCode.LeftShift then holdDown = false end
end))

-- ===================== AUTO =====================
local lastFire = {}
local escaped = false
track(LP.CharacterAdded:Connect(function() escaped = false end))

task.spawn(function()
    while alive do
        task.wait(0.25)
        if CFG.autoSteal and hasFP and root() then
            local r = root()
            local now = os.clock()
            for _, it in ipairs(worldItems) do
                if it.kind == "prompt" then
                    local p = it.prompt
                    if p.Parent and p.Enabled and p.ActionText == CFG.stealPat then
                        local pos = posOf(it.hlTarget)
                        if pos and (pos - r.Position).Magnitude <= p.MaxActivationDistance
                            and now - (lastFire[p] or 0) > 0.6 then
                            lastFire[p] = now
                            pcall(fireproximityprompt, p)
                        end
                    end
                end
            end
            setStatus("auto", "steal: " .. CFG.stealPat)
        end
    end
end)

task.spawn(function()
    while alive do
        task.wait(0.8)
        if CFG.autoLoot and root() and hasFT then
            local r = root()
            local now = os.clock()
            local best, bestScore
            for _, it in ipairs(worldItems) do
                if it.kind == "loot" and lootAvailable(it) and (lootTried[it.key] or 0) < now then
                    local pos = posOf(it.visual)
                    if pos then
                        -- nilai tertinggi dulu, jarak sebagai pembanding
                        local score = (it.value or 0) * 100000 - (pos - r.Position).Magnitude
                        if not bestScore or score > bestScore then bestScore, best = score, it end
                    end
                end
            end
            if best then
                lootTried[best.key] = now + 3
                setStatus("auto", "menuju " .. best.name .. " (" .. tostring(best.value or "?") .. ")")
                if walkTo(posOf(best.visual) + Vector3.new(0, 3, 0), function() return CFG.autoLoot and alive end) then
                    touchParts(best.key)
                    lootTakenAt[best.key] = os.clock() + 30
                    setStatus("auto", "diambil: " .. best.name)
                else
                    setStatus("auto", "gagal sampai " .. best.name)
                end
            else
                setStatus("auto", "tidak ada loot tersedia")
            end
        end
    end
end)

task.spawn(function()
    while alive do
        task.wait(0.5)
        if CFG.autoEscape and root() then
            local gate
            for _, it in ipairs(worldItems) do
                if it.kind == "gate" then gate = it.gate break end
            end
            if gate and gate.Parent then
                if gate:GetAttribute("Open") == true and not escaped then
                    local trig = gate:FindFirstChild("Trigger", true)
                    local trigPart = (trig and trig:IsA("BasePart")) and trig or nil
                    local goal = trigPart and trigPart.Position or gate:GetPivot().Position
                    setStatus("escape", "gerbang terbuka, menuju")
                    if walkTo(goal, function() return CFG.autoEscape and alive end) then
                        touchParts(trigPart or gate)
                        escaped = true
                        setStatus("escape", "sudah menyentuh gerbang")
                    end
                elseif gate:GetAttribute("Open") ~= true then
                    escaped = false
                    setStatus("escape", "gerbang tertutup")
                end
            else
                setStatus("escape", "gerbang tidak ketemu")
            end
        end
    end
end)

-- ===================== SURVIVE =====================
local lockTarget, rescueHold = nil, false
local lastSafe, startPos = nil, nil
local roundActive = false
local lastFlee, lastPress = 0, 0

local function resetSurvival()
    lockTarget, rescueHold, lastSafe = nil, false, nil
    local r = root()
    startPos = r and r.Position or nil
end
track(LP.CharacterAdded:Connect(function()
    task.wait(0.5)
    resetSurvival()
end))
local function rescuePromptOf(plr)
    local cr = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
    if not cr then return nil end
    for _, p in ipairs(cr:GetChildren()) do
        if p:IsA("ProximityPrompt") and p.ActionText == "Rescue" then return p end
    end
    return nil
end
local function isDownedP(plr)
    return plr:GetAttribute("Downed") == true or rescuePromptOf(plr) ~= nil
end
local function isRescuable(plr)
    return plr ~= LP and plr:GetAttribute("TeamID") == "Survivor"
        and plr:GetAttribute("HeldByPlayer") ~= true and isDownedP(plr)
end
local function nearestRescuable()
    local me = root()
    if not me then return nil end
    local best, bestD
    for _, plr in ipairs(Players:GetPlayers()) do
        if isRescuable(plr) then
            local r = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
            if r then
                local d = (r.Position - me.Position).Magnitude
                if not bestD or d < bestD then best, bestD = plr, d end
            end
        end
    end
    return best
end
local function rescueSpot(plr, tr)
    local g = surfaceNear(tr.Position.X, tr.Position.Z, tr.Position.Y, plr.Character)
    if not g or g.Y > tr.Position.Y + 3 then return nil end
    if not notEdgeNear(g, plr.Character) then return nil end
    return g + Vector3.new(0, 3, 0)
end
local function allyList(K)
    local list = {}
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LP and plr:GetAttribute("TeamID") == "Survivor"
            and plr:GetAttribute("Dead") ~= true and not isDownedP(plr) then
            local r = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
            if r then list[#list + 1] = { plr = plr, pos = r.Position, score = nearestTo(r.Position, K) } end
        end
    end
    table.sort(list, function(a, b) return a.score > b.score end)
    return list
end
-- mode KE SURVIVOR: pindah ke survivor yang >= 50 stud dari killer
local function teleportToAlly(K)
    local list = allyList(K)
    for i = 1, math.min(#list, 6) do
        local c = list[i]
        if c.score < 50 then break end
        local away = Vector3.new(c.pos.X, 0, c.pos.Z)
        local spot = surfaceNear(c.pos.X, c.pos.Z, c.pos.Y, c.plr.Character)
        if spot and notEdgeNear(spot, c.plr.Character) and safeTP(spot + Vector3.new(0, 3, 0), 2000) then
            setStatus("revive", string.format("kabur ke %s (%.0f stud)", c.plr.Name, c.score))
            return true
        end
    end
    return false
end
-- mode BIASA / cadangan: titik lantai acak yang jauh dari killer
local function fleeRandom(K)
    local me = root()
    if not me then return false end
    local ideal, idealScore = nil, -math.huge
    for _ = 1, 60 do
        local ang = math.random() * math.pi * 2
        local dist = 60 + math.random() * 90
        local g = surfaceNear(me.Position.X + math.cos(ang) * dist, me.Position.Z + math.sin(ang) * dist, me.Position.Y)
        if g and notEdgeNear(g, nil) and clearPath(me.Position, g) then
            local score = nearestTo(g, K)
            if score >= 50 and score > idealScore then ideal, idealScore = g, score end
        end
    end
    if ideal and safeTP(ideal + Vector3.new(0, 3, 0), 170) then
        setStatus("revive", string.format("kabur acak (%.0f stud)", idealScore))
        return true
    end
    return false
end

local function survivalTick()
    local r, h = root(), hum()
    if not r then return end
    local K = killerPositions()
    local dK = nearestTo(r.Position, K)
    local inRound = #K > 0
    if inRound and not roundActive then
        resetSurvival()
        setStatus("revive", "ronde mulai, posisi direset")
    end
    roundActive = inRound
    if h and h.FloorMaterial ~= Enum.Material.Air and r.Position.Y > voidY() then
        lastSafe = r.Position
    end
    if lockTarget and not isRescuable(lockTarget) then
        setStatus("revive", "berhasil angkat " .. lockTarget.Name)
        lockTarget, rescueHold = nil, false
    end
    -- pemulihan jatuh
    if r.Position.Y < voidY() + 20 and lastSafe and (lastSafe - r.Position).Magnitude < 300 then
        r.CFrame = CFrame.new(lastSafe + Vector3.new(0, 4, 0))
        r.AssemblyLinearVelocity = Vector3.zero
        setStatus("revive", "pulihkan posisi dari jatuh")
        return
    end
    -- 1) kabur: killer <= 20 stud dari kita
    if CFG.reviveFlee and (dK <= 20 or LP:GetAttribute("InKillerProximity") == true) then
        if os.clock() - lastFlee >= 1 then
            lastFlee = os.clock()
            local ok = false
            if CFG.fleeMode == "ally" then ok = teleportToAlly(K) end
            if not ok then ok = fleeRandom(K) end
            if not ok then setStatus("revive", "tidak ada tempat aman") end
        end
        return
    end
    -- 2) kita downed: diam
    if LP:GetAttribute("Downed") == true or rescuePromptOf(LP) ~= nil then
        setStatus("revive", "kamu downed, menunggu")
        lockTarget, rescueHold = nil, false
        return
    end
    if not CFG.autoRevive then
        setStatus("revive", "auto revive OFF")
        return
    end
    -- 3) rescue: tahan jika killer <= 15 stud dari korban, lanjut saat >= 30
    if not lockTarget then
        lockTarget = nearestRescuable()
        rescueHold = false
    end
    if not lockTarget then
        setStatus("revive", "tidak ada pemain downed")
        return
    end
    local tr = lockTarget.Character and lockTarget.Character:FindFirstChild("HumanoidRootPart")
    if not tr then
        setStatus("revive", "menunggu karakter " .. lockTarget.Name)
        return
    end
    local dKT = nearestTo(tr.Position, K)
    if rescueHold then
        if dKT >= 30 then
            rescueHold = false
            setStatus("revive", "killer sudah jauh, lanjut ke " .. lockTarget.Name)
        else
            setStatus("revive", string.format("tahan: killer %.0f stud dari %s", dKT, lockTarget.Name))
            return
        end
    elseif dKT <= 15 then
        rescueHold = true
        setStatus("revive", string.format("tahan: killer %.0f stud dari %s", dKT, lockTarget.Name))
        return
    end
    local dest = rescueSpot(lockTarget, tr)
    if not dest then
        setStatus("revive", "lantai di bawah " .. lockTarget.Name .. " tidak aman")
    elseif (r.Position - dest).Magnitude > 2 then
        if not safeTP(dest, 2000) then setStatus("revive", "teleport ke " .. lockTarget.Name .. " ditolak") end
    else
        local p = rescuePromptOf(lockTarget)
        if p and hasFP and os.clock() - lastPress >= 0.4 then
            pcall(fireproximityprompt, p)
            lastPress = os.clock()
        end
        setStatus("revive", p and ("mengangkat " .. lockTarget.Name) or ("menunggu prompt Rescue " .. lockTarget.Name))
    end
end

task.spawn(function()
    while alive do
        task.wait(0.15)
        pcall(survivalTick)
    end
end)

-- ===================== VISUAL =====================
local origLight = nil
local function applyVisual()
    if CFG.fullbright then
        if not origLight then origLight = { fogEnd = Lighting.FogEnd, shadows = Lighting.GlobalShadows } end
        Lighting.FogEnd = 100000
        Lighting.GlobalShadows = false
    elseif origLight then
        Lighting.FogEnd = origLight.fogEnd
        Lighting.GlobalShadows = origLight.shadows
        origLight = nil
    end
    local cam = workspace.CurrentCamera
    if cam then cam.FieldOfView = CFG.fovOn and CFG.fov or 70 end
end

-- ===================== WORLD / ESP LOOP =====================
task.spawn(function()
    while alive do
        task.wait(0.3)
        pcall(function()
            if os.clock() - lastScan >= 1.5 then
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

-- ===================== GUI =====================
local C = {
    bg = Color3.fromRGB(14, 14, 18), side = Color3.fromRGB(20, 20, 26), card = Color3.fromRGB(28, 28, 36),
    stroke = Color3.fromRGB(48, 48, 62), text = Color3.fromRGB(235, 235, 240), dim = Color3.fromRGB(150, 150, 165),
    accent = Color3.fromRGB(88, 150, 255), on = Color3.fromRGB(60, 200, 120), off = Color3.fromRGB(70, 70, 85),
}
local function new(class, props, parent)
    local i = Instance.new(class)
    for k, v in pairs(props) do i[k] = v end
    if parent then i.Parent = parent end
    return i
end
local function corner(o, r) new("UICorner", { CornerRadius = UDim.new(0, r or 8) }, o) end

local okG, gg = pcall(function() return gethui and gethui() end)
local gp = (okG and gg) or game:GetService("CoreGui")
if not pcall(function() return gp.Name end) then gp = LP:WaitForChild("PlayerGui") end
local gui = new("ScreenGui", { Name = "RyuzenHubV3", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, gp)
local win = new("Frame", { Size = UDim2.fromOffset(500, 330), Position = UDim2.fromOffset(20, 80),
    BackgroundColor3 = C.bg, BorderSizePixel = 0, Active = true }, gui)
corner(win, 12)
new("UIStroke", { Color = C.stroke, Thickness = 1 }, win)

-- header + drag
local header = new("Frame", { Size = UDim2.new(1, 0, 0, 38), BackgroundColor3 = C.side, BorderSizePixel = 0 }, win)
corner(header, 12)
new("TextLabel", { Size = UDim2.new(0, 220, 1, 0), Position = UDim2.fromOffset(14, 0), BackgroundTransparency = 1,
    Text = "RYUZENX HUB", TextColor3 = C.text, Font = Enum.Font.GothamBold, TextSize = 14,
    TextXAlignment = Enum.TextXAlignment.Left }, header)
new("TextLabel", { Size = UDim2.new(0, 200, 1, 0), Position = UDim2.new(1, -210, 0, 0), BackgroundTransparency = 1,
    Text = VERSION .. "  |  Survive the Killer", TextColor3 = C.dim, Font = Enum.Font.Gotham, TextSize = 11,
    TextXAlignment = Enum.TextXAlignment.Right }, header)
do
    local dragging, dragStart, startPos = false, nil, nil
    header.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging, dragStart, startPos = true, i.Position, win.Position
        end
    end)
    track(UIS.InputChanged:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
            local d = i.Position - dragStart
            win.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end))
    track(UIS.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end))
end

local side = new("Frame", { Size = UDim2.new(0, 112, 1, -44), Position = UDim2.fromOffset(6, 40),
    BackgroundColor3 = C.side, BorderSizePixel = 0 }, win)
corner(side, 10)
new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, side)
new("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }, side)

local content = new("Frame", { Size = UDim2.new(1, -128, 1, -48), Position = UDim2.fromOffset(122, 44),
    BackgroundTransparency = 1 }, win)

local pages, tabBtns, pageOrder = {}, {}, {}
local function nextOrd(page)
    pageOrder[page] = (pageOrder[page] or 0) + 1
    return pageOrder[page]
end
local function selectPage(id)
    for pid, pg in pairs(pages) do pg.Visible = (pid == id) end
    for pid, b in pairs(tabBtns) do
        b.BackgroundColor3 = (pid == id) and C.accent or C.card
        b.TextColor3 = (pid == id) and Color3.new(1, 1, 1) or C.dim
    end
end
local function addPage(id, title)
    local btn = new("TextButton", { Size = UDim2.new(1, 0, 0, 30), BackgroundColor3 = C.card, AutoButtonColor = false,
        Text = title, Font = Enum.Font.GothamMedium, TextSize = 12, TextColor3 = C.dim, LayoutOrder = #tabBtns + 1 }, side)
    corner(btn, 8)
    local pg = new("ScrollingFrame", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0,
        ScrollBarThickness = 3, CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y,
        Visible = false }, content)
    new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, pg)
    new("UIPadding", { PaddingRight = UDim.new(0, 8) }, pg)
    pages[id] = pg
    tabBtns[id] = btn
    btn.Activated:Connect(function() selectPage(id) end)
    return pg
end

local function sectionLabel(page, text)
    new("TextLabel", { Size = UDim2.new(1, 0, 0, 18), BackgroundTransparency = 1, Text = string.upper(text),
        TextColor3 = C.accent, Font = Enum.Font.GothamBold, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left,
        LayoutOrder = nextOrd(page) }, page)
end
local function label(page, text, key)
    local l = new("TextLabel", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1, Text = text, TextColor3 = C.dim, Font = Enum.Font.Gotham, TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true, LayoutOrder = nextOrd(page) }, page)
    if key then statuses[key] = l end
    return l
end
local function toggle(page, text, key, cb)
    local row = new("TextButton", { Size = UDim2.new(1, 0, 0, 36), BackgroundColor3 = C.card, AutoButtonColor = false,
        Text = "", LayoutOrder = nextOrd(page) }, page)
    corner(row, 8)
    new("TextLabel", { Size = UDim2.new(1, -70, 1, 0), Position = UDim2.fromOffset(12, 0), BackgroundTransparency = 1,
        Text = text, TextColor3 = C.text, Font = Enum.Font.GothamMedium, TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left }, row)
    local pill = new("Frame", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0),
        Size = UDim2.fromOffset(40, 20), BackgroundColor3 = CFG[key] and C.on or C.off, BorderSizePixel = 0 }, row)
    corner(pill, 10)
    local knob = new("Frame", { Size = UDim2.fromOffset(16, 16),
        Position = CFG[key] and UDim2.fromOffset(22, 2) or UDim2.fromOffset(2, 2),
        BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0 }, pill)
    corner(knob, 8)
    local function refresh()
        TweenService:Create(pill, TweenInfo.new(0.15), { BackgroundColor3 = CFG[key] and C.on or C.off }):Play()
        TweenService:Create(knob, TweenInfo.new(0.15),
            { Position = CFG[key] and UDim2.fromOffset(22, 2) or UDim2.fromOffset(2, 2) }):Play()
    end
    row.Activated:Connect(function()
        CFG[key] = not CFG[key]
        refresh()
        if cb then pcall(cb, CFG[key]) end
    end)
    return refresh
end
local function slider(page, text, key, lo, hi, step, cb)
    local row = new("Frame", { Size = UDim2.new(1, 0, 0, 46), BackgroundColor3 = C.card, LayoutOrder = nextOrd(page) }, page)
    corner(row, 8)
    local lbl = new("TextLabel", { Size = UDim2.new(1, -24, 0, 20), Position = UDim2.fromOffset(12, 4),
        BackgroundTransparency = 1, Text = text .. ": " .. tostring(CFG[key]), TextColor3 = C.text,
        Font = Enum.Font.GothamMedium, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left }, row)
    local bar = new("Frame", { Size = UDim2.new(1, -24, 0, 6), Position = UDim2.new(0, 12, 1, -14),
        BackgroundColor3 = C.off, BorderSizePixel = 0 }, row)
    corner(bar, 3)
    local fill = new("Frame", { Size = UDim2.new((CFG[key] - lo) / (hi - lo), 0, 1, 0),
        BackgroundColor3 = C.accent, BorderSizePixel = 0 }, bar)
    corner(fill, 3)
    local hit = new("TextButton", { Size = UDim2.new(1, 0, 0, 22), Position = UDim2.new(0, 0, 1, -22),
        BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, row)
    local dragging = false
    local function setFromX(x)
        local rel = math.clamp((x - bar.AbsolutePosition.X) / math.max(bar.AbsoluteSize.X, 1), 0, 1)
        local v = lo + math.floor((hi - lo) * rel / step + 0.5) * step
        v = math.clamp(v, lo, hi)
        CFG[key] = v
        fill.Size = UDim2.new((v - lo) / (hi - lo), 0, 1, 0)
        lbl.Text = text .. ": " .. tostring(v)
        if cb then pcall(cb, v) end
    end
    hit.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            setFromX(i.Position.X)
        end
    end)
    track(UIS.InputChanged:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
            setFromX(i.Position.X)
        end
    end))
    track(UIS.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end))
end
local function button(page, text, cb)
    local b = new("TextButton", { Size = UDim2.new(1, 0, 0, 32), BackgroundColor3 = C.card, AutoButtonColor = false,
        Text = text, TextColor3 = C.text, Font = Enum.Font.GothamMedium, TextSize = 12, LayoutOrder = nextOrd(page) }, page)
    corner(b, 8)
    b.Activated:Connect(function() if cb then pcall(cb, b) end end)
    return b
end
local function cycle(page, text, key, options, cb)
    button(page, text .. ": " .. tostring(CFG[key]), function(btn)
        local idx = 1
        for i, o in ipairs(options) do if o == CFG[key] then idx = i end end
        CFG[key] = options[idx % #options + 1]
        btn.Text = text .. ": " .. tostring(CFG[key])
        if cb then pcall(cb, CFG[key]) end
    end)
end
local function holdButton(page, text, which)
    local b = new("TextButton", { Size = UDim2.new(1, 0, 0, 30), BackgroundColor3 = C.card, AutoButtonColor = false,
        Text = text, TextColor3 = C.text, Font = Enum.Font.GothamMedium, TextSize = 12, LayoutOrder = nextOrd(page) }, page)
    corner(b, 8)
    local function isP(i)
        return i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch
    end
    b.InputBegan:Connect(function(i) if isP(i) then if which == "up" then holdUp = true else holdDown = true end end end)
    b.InputEnded:Connect(function(i) if isP(i) then if which == "up" then holdUp = false else holdDown = false end end end)
end

-- ----- pages -----
local pHome = addPage("Home", "Home")
local pESP = addPage("ESP", "ESP")
local pMove = addPage("Move", "Movement")
local pAuto = addPage("Auto", "Auto")
local pSurv = addPage("Survive", "Survive")
local pVis = addPage("Visual", "Visual")
local pSet = addPage("Settings", "Settings")

-- ----- Home -----
sectionLabel(pHome, "Status")
label(pHome, "Memuat...", "home")
label(pHome, "Pemain: - | Killer: - | Loot tersedia: - | Gerbang: -", "info")
sectionLabel(pHome, "Modul")
label(pHome, "ESP: -", "esp")
label(pHome, "Auto: -", "auto")
label(pHome, "Escape: -", "escape")
label(pHome, "Survive: -", "revive")

-- ----- ESP -----
sectionLabel(pESP, "Tampilkan")
toggle(pESP, "Player (merah killer, hijau survivor)", "espPlayer")
toggle(pESP, "Prompt", "espPrompt")
toggle(pESP, "Loot (nama + nilai)", "espLoot")
toggle(pESP, "Gerbang (buka / tutup)", "espGate")
label(pESP, "Jarak tampil 600 stud. Nilai loot diambil dari tabel ItemDatabase.")

-- ----- Movement -----
sectionLabel(pMove, "Gerak")
toggle(pMove, "Speed (CFrame)", "speed")
slider(pMove, "Kecepatan", "walk", 10, 150, 5)
toggle(pMove, "Fly", "fly", function(on) if not on then stopFly() end end)
slider(pMove, "Kecepatan fly", "flySpeed", 20, 300, 10)
holdButton(pMove, "UP (tahan)", "up")
holdButton(pMove, "DOWN (tahan)", "down")
sectionLabel(pMove, "Lainnya")
toggle(pMove, "Noclip", "noclip")
toggle(pMove, "Anti AFK", "antiAfk")
toggle(pMove, "Tap TP (tap dunia)", "tapTp")
button(pMove, "SET POS (simpan posisi)", function()
    local r = root()
    if r then savedCF = r.CFrame end
end)
button(pMove, "TP SAVED", function()
    local r = root()
    if r and savedCF then
        r.CFrame = savedCF
        r.AssemblyLinearVelocity = Vector3.zero
    end
end)

-- ----- Auto -----
sectionLabel(pAuto, "Otomatis")
toggle(pAuto, "Auto steal (prompt)", "autoSteal")
cycle(pAuto, "Nama aksi steal", "stealPat", { "Steal", "Take", "Collect" })
toggle(pAuto, "Auto loot (termahal dulu)", "autoLoot")
toggle(pAuto, "Auto escape (gerbang buka)", "autoEscape")
label(pAuto, "Auto steal memakai fireproximityprompt, dibatasi 1x per 0.6 dtk. Auto loot dan escape memakai firetouchinterest.")

-- ----- Survive -----
sectionLabel(pSurv, "Survival")
toggle(pSurv, "Auto revive (downed)", "autoRevive")
toggle(pSurv, "Kabur dari killer (<= 20 stud)", "reviveFlee")
cycle(pSurv, "Mode kabur", "fleeMode", { "ally", "biasa" })
label(pSurv, "ally = pindah ke survivor >= 50 stud dari killer. biasa = titik acak. Tahan rescue saat killer <= 15 stud dari korban (lanjut >= 30).")

-- ----- Visual -----
sectionLabel(pVis, "Visual")
toggle(pVis, "Fullbright", "fullbright", applyVisual)
toggle(pVis, "FOV kamera", "fovOn", applyVisual)
slider(pVis, "FOV", "fov", 70, 120, 5, applyVisual)

-- ----- Settings -----
sectionLabel(pSet, "Tampilan")
slider(pSet, "Transparansi window", "alpha", 0, 0.6, 0.05, function(v)
    win.BackgroundTransparency = v
end)
label(pSet, "RightShift = sembunyikan / tampilkan window.")
sectionLabel(pSet, "Keluar")
button(pSet, "UNLOAD (matikan semua)", function() env.RyuzenV3Unload() end)

selectPage("Home")

-- ===================== HOME STATUS LOOP =====================
task.spawn(function()
    while alive do
        task.wait(0.5)
        pcall(function()
            local r = root()
            local K = killerPositions()
            local players = #Players:GetPlayers() - 1
            local avail = 0
            for _, it in ipairs(worldItems) do
                if it.kind == "loot" and lootAvailable(it) then avail = avail + 1 end
            end
            local gateOpen = "-"
            for _, it in ipairs(worldItems) do
                if it.kind == "gate" then gateOpen = it.gate:GetAttribute("Open") == true and "BUKA" or "TUTUP" break end
            end
            setStatus("home", "Versi " .. VERSION .. " | " .. (r and "karakter siap" or "menunggu karakter"))
            setStatus("info", string.format("Pemain: %d | Killer: %d | Loot tersedia: %d | Gerbang: %s",
                players, #K, avail, gateOpen))
            local on = {}
            for _, k in ipairs({ "espPlayer", "espPrompt", "espLoot", "espGate" }) do
                if CFG[k] then on[#on + 1] = k end
            end
            setStatus("esp", "ESP aktif: " .. (#on > 0 and table.concat(on, ", ") or "tidak ada"))
            setStatus("auto", "steal " .. (CFG.autoSteal and "ON" or "OFF") .. " | loot " .. (CFG.autoLoot and "ON" or "OFF"))
        end)
    end
end)

-- ===================== TOGGLE GUI =====================
track(UIS.InputBegan:Connect(function(i, gp2)
    if not gp2 and i.KeyCode == Enum.KeyCode.RightShift then
        win.Visible = not win.Visible
    end
end))

-- ===================== UNLOAD =====================
local function unload()
    alive = false
    CFG.speed, CFG.fly, CFG.noclip, CFG.autoLoot, CFG.autoSteal, CFG.autoEscape, CFG.autoRevive = false, false, false, false, false, false, false
    CFG.fullbright, CFG.fovOn, CFG.espPlayer, CFG.espPrompt, CFG.espLoot, CFG.espGate = false, false, false, false, false, false
    stopFly()
    for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
    for key in pairs(esp) do clearEsp(key) end
    for p in pairs(ncOrig) do if p.Parent then p.CanCollide = true end end
    ncOrig = {}
    CFG.fullbright, CFG.fovOn = false, false
    applyVisual()
    if gui then gui:Destroy() end
    env.RyuzenV3Unload = nil
end
env.RyuzenV3Unload = unload
