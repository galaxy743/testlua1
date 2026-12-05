--[[
=====================================================================
  ZAKA HUB  |  BLOX FRUITS  -  FULL FEATURES
  Version : 1.0.0
  UI      : RightShift de an/hien   |   Keo thanh tieu de de di chuyen
  Executor: Delta / Fluxus / Solara / Codex / AWP / Synapse...
  Luu y   : Script chay CLIENT-SIDE. Mot so tinh nang (speed/fly) co the
            bi server keo lai hoac bi kich neu dung qua tay.
=====================================================================
]]

--===================== 0. GENV / UNLOAD =============================
local GENV
do
    local f = rawget(_G, "getgenv")
    if type(f) == "function" then
        local ok, r = pcall(f)
        if ok and type(r) == "table" then GENV = r end
    end
    if not GENV then GENV = _G end
end

if GENV.ZakaHub and type(GENV.ZakaHub.Unload) == "function" then
    pcall(GENV.ZakaHub.Unload)
end

--===================== 1. SERVICES ==================================
local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService  = game:GetService("UserInputService")
local RunService        = game:GetService("RunService")
local Lighting          = game:GetService("Lighting")
local VirtualUser       = game:GetService("VirtualUser")
local StarterGui        = game:GetService("StarterGui")
local TweenService      = game:GetService("TweenService")
local TeleportService   = game:GetService("TeleportService")

local LP = Players.LocalPlayer
local PlayerGui = LP:WaitForChild("PlayerGui")

--===================== 2. UTILS =====================================
local Conn, Obj = {}, {}

local function addConn(c)
    table.insert(Conn, c)
    return c
end

local function notify(text, dur)
    pcall(function()
        StarterGui:SetCore("SendNotification", {
            Title = "Zaka Hub",
            Text = tostring(text),
            Duration = dur or 3,
        })
    end)
end

local function mk(class, props, parent)
    local o = Instance.new(class)
    if props then
        for k, v in pairs(props) do
            if k ~= "Parent" then
                pcall(function() o[k] = v end)
            end
        end
    end
    if parent then o.Parent = parent end
    table.insert(Obj, o)
    return o
end

local function getChar() return LP.Character end

local function getHRP()
    local c = LP.Character
    if not c then return nil end
    return c:FindFirstChild("HumanoidRootPart")
end

local function getHum()
    local c = LP.Character
    if not c then return nil end
    return c:FindFirstChildOfClass("Humanoid")
end

local function alive()
    local h = getHum()
    return h ~= nil and h.Health > 0 and getHRP() ~= nil
end

local function tpTo(cf)
    local hrp = getHRP()
    if hrp and cf then
        hrp.CFrame = cf
    end
end

local function dist(a, b)
    return (a - b).Magnitude
end

--===================== 3. FLAGS =====================================
local F = {
    -- Farm
    AutoFarm        = false,
    AutoQuest       = true,
    FarmEnemy       = "",      -- rong = danh moi quai gan nhat
    BringMob        = true,
    MobRange        = 90,
    AttackRange     = 22,
    AttackDelay     = 0.12,
    AutoChest       = false,
    ChestDelay      = 0.25,
    FruitSniper     = false,
    FruitNotify     = true,
    AutoBoss        = false,
    BossName        = "",
    AutoHaki        = false,

    -- Combat
    KillAura        = false,
    KARange         = 30,
    AutoSkill       = false,

    -- ESP
    ESPEnemy        = false,
    ESPChest        = false,
    ESPFruit        = false,
    ESPPlayer       = false,

    -- Player
    SpeedOn         = false,
    SpeedValue      = 60,
    JumpOn          = false,
    JumpValue       = 90,
    FlyOn           = false,
    FlySpeed        = 70,
    Noclip          = false,
    Fullbright      = false,

    -- Misc
    AntiAfk         = true,
    AutoStats       = false,
    StatName        = "Melee",
}

local lastAttack = 0
local lastQuestTry = 0

--===================== 4. GAME HELPERS ==============================
local Remotes = ReplicatedStorage:FindFirstChild("Remotes")
local CommF, CommE
if Remotes then
    CommF = Remotes:FindFirstChild("CommF_")
    CommE = Remotes:FindFirstChild("CommE")
end

local function invoke(...)
    if not CommF then return nil end
    local ok, res = pcall(function(...) return CommF:InvokeServer(...) end, ...)
    if ok then return res end
    return nil
end

local function fire(...)
    if not CommE then return end
    pcall(function(...) CommE:FireServer(...) end, ...)
end

-- danh sach quai
local function getEnemies()
    local out = {}
    local folder = workspace:FindFirstChild("Enemies")
    if not folder then return out end
    for _, m in ipairs(folder:GetChildren()) do
        local hum = m:FindFirstChildOfClass("Humanoid")
        local hrp = m:FindFirstChild("HumanoidRootPart")
        if hum and hrp and hum.Health > 0 then
            table.insert(out, { model = m, hum = hum, hrp = hrp })
        end
    end
    return out
end

local function nearestEnemy(nameFilter, maxDist)
    local hrp = getHRP()
    if not hrp then return nil end
    local best, bestD = nil, math.huge
    for _, e in ipairs(getEnemies()) do
        local okName = true
        if nameFilter and nameFilter ~= "" then
            okName = string.find(string.lower(e.model.Name), string.lower(nameFilter), 1, true) ~= nil
        end
        if okName then
            local d = dist(e.hrp.Position, hrp.Position)
            if d < bestD and (not maxDist or d <= maxDist) then
                bestD = d
                best = e
            end
        end
    end
    return best, bestD
end

-- chest
local function getChests()
    local out = {}
    local roots = { workspace }
    local f = workspace:FindFirstChild("Chests")
    if f then table.insert(roots, f) end
    for _, root in ipairs(roots) do
        for _, v in ipairs(root:GetChildren()) do
            local lname = string.lower(v.Name)
            if (v:IsA("BasePart") or v:IsA("Model")) and string.find(lname, "chest", 1, true) then
                local part
                if v:IsA("BasePart") then part = v
                else part = v:FindFirstChildWhichIsA("BasePart") end
                if part then table.insert(out, { obj = v, part = part }) end
            end
        end
    end
    return out
end

-- fruit roi tren dat = Tool trong Workspace
local NOPE = {
    ["Sword"] = true, ["Gun"] = true, ["Fists"] = true,
}
local function getFruits()
    local out = {}
    local roots = { workspace }
    local ff = workspace:FindFirstChild("Fruits")
    if ff then table.insert(roots, ff) end
    for _, root in ipairs(roots) do
        for _, v in ipairs(root:GetChildren()) do
            if v:IsA("Tool") and v:FindFirstChild("Handle") and not NOPE[v.Name] then
                table.insert(out, { tool = v, part = v.Handle })
            end
        end
    end
    return out
end

-- tim vat the theo ten (dao / boss / npc)
local function findThing(name)
    if not name or name == "" then return nil end
    local target = string.lower(name)
    for _, v in ipairs(workspace:GetDescendants()) do
        if (v:IsA("Model") or v:IsA("BasePart")) and string.lower(v.Name) == target then
            if v:IsA("BasePart") then return v end
            local p = v:FindFirstChildWhichIsA("BasePart")
            if p then return p end
        end
    end
    return nil
end

--===================== 5. ATTACK ====================================
local function doAttack()
    if os.clock() - lastAttack < F.AttackDelay then return end
    lastAttack = os.clock()
    local char = LP.Character
    if not char then return end
    local tool = char:FindFirstChildOfClass("Tool")
    if tool then
        pcall(function() tool:Activate() end)
    end
    pcall(function()
        VirtualUser:CaptureController()
        VirtualUser:ClickButton1(Vector2.new(0, 0))
    end)
end

local function bringModel(model, offsetZ)
    local hrp = getHRP()
    local mhrp = model and model:FindFirstChild("HumanoidRootPart")
    if hrp and mhrp then
        pcall(function()
            mhrp.CFrame = hrp.CFrame * CFrame.new(0, 0, offsetZ or -3)
        end)
    end
end

--===================== 6. QUEST =====================================
local function readQuestText()
    local main = PlayerGui:FindFirstChild("Main")
    local quest = main and main:FindFirstChild("Quest")
    local title = quest and quest:FindFirstChild("QuestTitle")
    if title and title:IsA("TextLabel") and title.Text ~= "" then
        return title.Text
    end
    return nil
end

local function parseQuest(text)
    if not text then return nil, nil end
    local count, rest = string.match(text, "Defeat%s+%[?(%d+)%]?%s+(.+)$")
    if not count or not rest then return nil, nil end
    rest = string.gsub(rest, "%s+in%s+.*$", "")
    rest = string.gsub(rest, "%s+from%s+.*$", "")
    return tonumber(count), rest
end

local function getPlayerLevel()
    -- thu nhieu nguon khac nhau, cai nao co thi dung
    local ok, v = pcall(function() return LP:GetAttribute("Level") end)
    if ok and type(v) == "number" then return v end
    local data = LP:FindFirstChild("Data")
    if data then
        local lvl = data:FindFirstChild("Level")
        if lvl and lvl:IsA("NumberValue") then return lvl.Value end
    end
    local main = PlayerGui:FindFirstChild("Main")
    if main then
        local info = main:FindFirstChild("Info")
        local lv = info and info:FindFirstChild("Level")
        if lv and lv:IsA("TextLabel") then
            local n = tonumber(string.match(lv.Text, "%d+"))
            if n then return n end
        end
    end
    return nil
end

local function startQuest(enemyName)
    if not enemyName or enemyName == "" then return false end
    if os.clock() - lastQuestTry < 3 then return false end
    lastQuestTry = os.clock()
    local lvl = getPlayerLevel() or 1
    local ok = pcall(function()
        CommF:InvokeServer("StartQuest", enemyName, lvl)
    end)
    if ok then
        return true
    end
    -- fallback: mot so ban game nhan tham so khac
    pcall(function() CommF:InvokeServer("StartQuest", enemyName) end)
    return false
end

--===================== 7. ESP =======================================
local espCache = {}

local function setESP(inst, color)
    if not inst or not inst.Parent then return end
    local hl = espCache[inst]
    if not hl or not hl.Parent then
        hl = Instance.new("Highlight")
        hl.Name = "ZakaESP"
        hl.FillTransparency = 0.65
        hl.OutlineTransparency = 0
        pcall(function() hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop end)
        hl.Parent = inst
        espCache[inst] = hl
    end
    hl.FillColor = color
    hl.OutlineColor = color
end

local function clearESP()
    for inst, hl in pairs(espCache) do
        if hl then pcall(function() hl:Destroy() end) end
    end
    espCache = {}
end

local ESP_COLOR = {
    enemy  = Color3.fromRGB(255, 70, 70),
    chest  = Color3.fromRGB(255, 200, 0),
    fruit  = Color3.fromRGB(0, 220, 130),
    player = Color3.fromRGB(90, 160, 255),
}

local function espTick()
    if F.ESPEnemy then
        for _, e in ipairs(getEnemies()) do
            setESP(e.model, ESP_COLOR.enemy)
        end
    end
    if F.ESPChest then
        for _, c in ipairs(getChests()) do
            setESP(c.obj, ESP_COLOR.chest)
        end
    end
    if F.ESPFruit then
        for _, fr in ipairs(getFruits()) do
            setESP(fr.tool, ESP_COLOR.fruit)
        end
    end
    if F.ESPPlayer then
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LP and p.Character then
                setESP(p.Character, ESP_COLOR.player)
            end
        end
    end
end

--===================== 8. MAIN LOOPS ================================
-- 8.1 farm Loop
task.spawn(function()
    while true do
        task.wait(0.15)
        if F.AutoFarm and alive() then
            local questText = readQuestText()
            local _, questEnemy = parseQuest(questText)
            local nameFilter = F.FarmEnemy
            if nameFilter == "" then nameFilter = questEnemy or "" end

            if F.AutoQuest and (not questText or questText == "") and questEnemy == nil then
                if nameFilter ~= "" then startQuest(nameFilter) end
            end

            local target = nearestEnemy(nameFilter)
            if target then
                local hrp = getHRP()
                if hrp then
                    local d = dist(target.hrp.Position, hrp.Position)
                    if d > F.AttackRange * 0.8 then
                        hrp.CFrame = target.hrp.CFrame * CFrame.new(0, 3, 3)
                    end
                end
                if F.BringMob then
                    local i = 0
                    for _, e in ipairs(getEnemies()) do
                        if e.model ~= target.model then
                            local hrp2 = getHRP()
                            if hrp2 and dist(e.hrp.Position, hrp2.Position) <= F.MobRange then
                                i = i + 1
                                if i <= 12 then
                                    bringModel(e.model, -3 - (i % 4))
                                end
                            end
                        end
                    end
                end
                doAttack()
            end
        end
    end
end)

-- 8.2 kill aura
task.spawn(function()
    while true do
        task.wait(0.06)
        if F.KillAura and alive() then
            local hrp = getHRP()
            if hrp then
                local hit = false
                for _, e in ipairs(getEnemies()) do
                    local d = dist(e.hrp.Position, hrp.Position)
                    if d <= F.KARange then
                        hit = true
                        if F.BringMob and d > 4 then
                            bringModel(e.model, -3)
                        end
                    end
                end
                if hit then doAttack() end
            end
        end
    end
end)

-- 8.3 boss
task.spawn(function()
    while true do
        task.wait(0.4)
        if F.AutoBoss and alive() and F.BossName ~= "" then
            local boss = nearestEnemy(F.BossName)
            local hrp = getHRP()
            if boss and hrp then
                hrp.CFrame = boss.hrp.CFrame * CFrame.new(0, 3, 3)
                doAttack()
            end
        end
    end
end)

-- 8.4 chest
task.spawn(function()
    while true do
        task.wait(F.ChestDelay > 0 and F.ChestDelay or 0.25)
        if F.AutoChest and alive() then
            local hrp = getHRP()
            if hrp then
                local best, bestD
                for _, c in ipairs(getChests()) do
                    local d = dist(c.part.Position, hrp.Position)
                    if d < 400 and (not bestD or d < bestD) then
                        bestD = d
                        best = c
                    end
                end
                if best then
                    hrp.CFrame = CFrame.new(best.part.Position + Vector3.new(0, 2.5, 0))
                end
            end
        end
    end
end)

-- 8.5 fruit sniper
local notifiedFruit = {}
task.spawn(function()
    while true do
        task.wait(0.35)
        if F.FruitSniper and alive() then
            local hrp = getHRP()
            if hrp then
                local fruits = getFruits()
                if #fruits > 0 then
                    local best, bestD
                    for _, fr in ipairs(fruits) do
                        local d = dist(fr.part.Position, hrp.Position)
                        if d < 800 and (not bestD or d < bestD) then
                            bestD = d
                            best = fr
                        end
                    end
                    if best then
                        hrp.CFrame = CFrame.new(best.part.Position + Vector3.new(0, 2, 0))
                        if F.FruitNotify and not notifiedFruit[best.tool.Name] then
                            notifiedFruit[best.tool.Name] = true
                            notify("Fruit: " .. best.tool.Name)
                        end
                    end
                end
            end
        end
    end
end)

-- 8.6 auto haki (buso)
task.spawn(function()
    while true do
        task.wait(2)
        if F.AutoHaki and alive() then
            local char = LP.Character
            local bp = LP:FindFirstChild("Backpack")
            local tool
            local conts = {}
            if char then table.insert(conts, char) end
            if bp then table.insert(conts, bp) end
            for _, cont in ipairs(conts) do
                if cont then
                    for _, t in ipairs(cont:GetChildren()) do
                        if t:IsA("Tool") then
                            local n = string.lower(t.Name)
                            if string.find(n, "buso", 1, true) or string.find(n, "haki", 1, true) then
                                tool = t
                                break
                            end
                        end
                    end
                end
                if tool then break end
            end
            if tool and char then
                pcall(function() tool.Parent = char end)
                task.wait(0.15)
                pcall(function() tool:Activate() end)
            end
        end
    end
end)

-- 8.7 auto skill (Z / X / C / V)
task.spawn(function()
    local keys = { 0x5A, 0x58, 0x43, 0x56 }
    local i = 1
    while true do
        task.wait(0.4)
        if F.AutoSkill and alive() then
            local k = keys[i]
            i = (i % #keys) + 1
            pcall(function()
                if keypress and keyrelease then
                    keypress(k)
                    task.wait(0.05)
                    keyrelease(k)
                end
            end)
        end
    end
end)

-- 8.8 auto stats
task.spawn(function()
    while true do
        task.wait(0.6)
        if F.AutoStats then
            pcall(function() CommF:InvokeServer("AddPoint", F.StatName, 1) end)
        end
    end
end)

-- 8.8 ESP refresh
task.spawn(function()
    while true do
        task.wait(0.6)
        local any = F.ESPEnemy or F.ESPChest or F.ESPFruit or F.ESPPlayer
        if any then
            espTick()
        else
            clearESP()
        end
    end
end)

-- 8.9 speed / jump / noclip
addConn(RunService.Stepped:Connect(function()
    local char = LP.Character
    if not char then return end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if hum then
        if F.SpeedOn then
            hum.WalkSpeed = F.SpeedValue
        end
        if F.JumpOn then
            pcall(function() hum.UseJumpPower = true end)
            hum.JumpPower = F.JumpValue
        end
    end
    if F.Noclip then
        for _, v in ipairs(char:GetDescendants()) do
            if v:IsA("BasePart") and v.CanCollide then v.CanCollide = false end
        end
    end
end))

-- 8.10 fullbright
local function applyFullbright()
    pcall(function()
        Lighting.Brightness = 3
        Lighting.ClockTime = 14
        Lighting.FogEnd = 100000
        Lighting.GlobalShadows = false
        Lighting.OutdoorAmbient = Color3.fromRGB(180, 180, 180)
        Lighting.Ambient = Color3.fromRGB(120, 120, 120)
    end)
end

local function resetLighting()
    pcall(function()
        Lighting.Brightness = 2
        Lighting.ClockTime = 14.5
        Lighting.FogEnd = 100000
        Lighting.GlobalShadows = true
        Lighting.OutdoorAmbient = Color3.fromRGB(70, 70, 70)
        Lighting.Ambient = Color3.fromRGB(70, 70, 70)
    end)
end

-- 8.11 fly
local flyBV, flyBG
local function stopFly()
    if flyBV then pcall(function() flyBV:Destroy() end); flyBV = nil end
    if flyBG then pcall(function() flyBG:Destroy() end); flyBG = nil end
end

addConn(RunService.RenderStepped:Connect(function(dt)
    if not F.FlyOn then
        if flyBV then stopFly() end
        return
    end
    local hrp = getHRP()
    if not hrp then stopFly() return end
    if not flyBV then
        flyBV = Instance.new("BodyVelocity")
        flyBV.MaxForce = Vector3.new(1e9, 1e9, 1e9)
        flyBV.Velocity = Vector3.zero
        flyBV.Parent = hrp
    end
    if not flyBG then
        flyBG = Instance.new("BodyGyro")
        flyBG.MaxTorque = Vector3.new(1e9, 1e9, 1e9)
        flyBG.P = 1000
        flyBG.Parent = hrp
    end
    flyBG.CFrame = workspace.CurrentCamera.CFrame

    local cam = workspace.CurrentCamera
    local dir = Vector3.zero
    if UserInputService:IsKeyDown(Enum.KeyCode.W) then dir = dir + cam.CFrame.LookVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.S) then dir = dir - cam.CFrame.LookVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.A) then dir = dir - cam.CFrame.RightVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.D) then dir = dir + cam.CFrame.RightVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.Space) then dir = dir + Vector3.new(0, 1, 0) end
    if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then dir = dir - Vector3.new(0, 1, 0) end

    if dir.Magnitude > 0 then
        flyBV.Velocity = dir.Unit * F.FlySpeed
    else
        flyBV.Velocity = Vector3.zero
    end
end))

-- 8.12 anti afk
addConn(LP.Idled:Connect(function()
    if F.AntiAfk then
        pcall(function()
            VirtualUser:CaptureController()
            VirtualUser:ClickButton2(Vector2.new())
        end)
    end
end))

--===================== 9. ACTIONS ===================================
local Actions = {}

function Actions.serverHop()
    notify("Dang chuyen server...")
    task.spawn(function()
        local ok = pcall(function()
            TeleportService:Teleport(game.PlaceId, LP)
        end)
        if not ok then
            pcall(function()
                TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LP)
            end)
        end
    end)
end

function Actions.rejoin()
    notify("Dang rejoin...")
    task.spawn(function()
        pcall(function() game:Shutdown() end)
        task.wait(0.5)
        pcall(function()
            TeleportService:Teleport(game.PlaceId, LP)
        end)
    end)
end

function Actions.tpThing(name)
    local part = findThing(name)
    if part then
        tpTo(CFrame.new(part.Position + Vector3.new(0, 4, 0)))
        notify("TP: " .. name)
    else
        notify("Khong tim thay: " .. tostring(name))
    end
end

function Actions.tpPlayer(name)
    local target
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LP and string.find(string.lower(p.Name), string.lower(name), 1, true) then
            target = p
            break
        end
    end
    if target and target.Character and target.Character:FindFirstChild("HumanoidRootPart") then
        tpTo(target.Character.HumanoidRootPart.CFrame * CFrame.new(0, 2, 3))
        notify("TP player: " .. target.Name)
    else
        notify("Khong thay player: " .. tostring(name))
    end
end

--===================== 10. UI =======================================
local C = {
    bg      = Color3.fromRGB(18, 18, 24),
    panel   = Color3.fromRGB(26, 26, 34),
    row     = Color3.fromRGB(34, 34, 44),
    row2    = Color3.fromRGB(44, 44, 58),
    accent  = Color3.fromRGB(118, 92, 255),
    accent2 = Color3.fromRGB(0, 200, 140),
    text    = Color3.fromRGB(235, 235, 245),
    dim     = Color3.fromRGB(150, 150, 165),
    off     = Color3.fromRGB(60, 60, 74),
}

local gui = mk("ScreenGui", {
    Name = "ZakaHub",
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, PlayerGui)

local win = mk("Frame", {
    Name = "Main",
    Size = UDim2.new(0, 540, 0, 420),
    Position = UDim2.new(0.5, -270, 0.5, -210),
    BackgroundColor3 = C.bg,
    BorderSizePixel = 0,
    Active = true,
}, gui)

mk("UICorner", { CornerRadius = UDim.new(0, 10) }, win)
mk("UIStroke", { Color = C.accent, Thickness = 1.4, Transparency = 0.2 }, win)

-- thanh tieu de
local bar = mk("Frame", {
    Size = UDim2.new(1, 0, 0, 38),
    BackgroundColor3 = C.panel,
    BorderSizePixel = 0,
}, win)
mk("UICorner", { CornerRadius = UDim.new(0, 10) }, bar)

local title = mk("TextLabel", {
    Size = UDim2.new(1, -120, 1, 0),
    Position = UDim2.new(0, 14, 0, 0),
    BackgroundTransparency = 1,
    Font = Enum.Font.GothamBold,
    TextSize = 15,
    TextColor3 = C.text,
    TextXAlignment = Enum.TextXAlignment.Left,
    Text = "ZAKA HUB  |  BLOX FRUITS",
}, bar)

local closeBtn = mk("TextButton", {
    Size = UDim2.new(0, 26, 0, 26),
    Position = UDim2.new(1, -36, 0, 6),
    BackgroundColor3 = Color3.fromRGB(220, 70, 70),
    Text = "X",
    Font = Enum.Font.GothamBold,
    TextSize = 13,
    TextColor3 = Color3.fromRGB(255, 255, 255),
    AutoButtonColor = false,
    BorderSizePixel = 0,
}, bar)
mk("UICorner", { CornerRadius = UDim.new(0, 6) }, closeBtn)
closeBtn.MouseButton1Click:Connect(function() gui.Enabled = false end)

local minBtn = mk("TextButton", {
    Size = UDim2.new(0, 26, 0, 26),
    Position = UDim2.new(1, -66, 0, 6),
    BackgroundColor3 = C.row2,
    Text = "_",
    Font = Enum.Font.GothamBold,
    TextSize = 14,
    TextColor3 = C.text,
    AutoButtonColor = false,
    BorderSizePixel = 0,
}, bar)
mk("UICorner", { CornerRadius = UDim.new(0, 6) }, minBtn)

do
    local collapsed = false
    minBtn.MouseButton1Click:Connect(function()
        collapsed = not collapsed
        tabBar.Visible = not collapsed
        content.Visible = not collapsed
        win.Size = collapsed and UDim2.new(0, 540, 0, 38) or UDim2.new(0, 540, 0, 420)
        minBtn.Text = collapsed and "+" or "_"
    end)
end

-- keo cua so
do
    local dragging, dragStart, startPos
    bar.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = win.Position
        end
    end)
    addConn(UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - dragStart
            win.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
        end
    end))
    addConn(UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end))
end

-- tab list
local tabBar = mk("Frame", {
    Size = UDim2.new(0, 128, 1, -46),
    Position = UDim2.new(0, 8, 0, 44),
    BackgroundColor3 = C.panel,
    BorderSizePixel = 0,
}, win)
mk("UICorner", { CornerRadius = UDim.new(0, 8) }, tabBar)
mk("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, tabBar)
mk("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, tabBar)

local content = mk("Frame", {
    Size = UDim2.new(1, -148, 1, -54),
    Position = UDim2.new(0, 140, 0, 44),
    BackgroundColor3 = C.panel,
    BorderSizePixel = 0,
}, win)
mk("UICorner", { CornerRadius = UDim.new(0, 8) }, content)

local pages, tabBtns = {}, {}

local function newTab(name)
    local btn = mk("TextButton", {
        Size = UDim2.new(1, 0, 0, 30),
        BackgroundColor3 = C.row,
        Text = name,
        Font = Enum.Font.GothamMedium,
        TextSize = 13,
        TextColor3 = C.dim,
        AutoButtonColor = false,
        BorderSizePixel = 0,
    }, tabBar)
    mk("UICorner", { CornerRadius = UDim.new(0, 6) }, btn)

    local page = mk("ScrollingFrame", {
        Size = UDim2.new(1, -16, 1, -16),
        Position = UDim2.new(0, 8, 0, 8),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 4,
        ScrollBarImageColor3 = C.accent,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        Visible = false,
    }, content)
    mk("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, page)

    pages[name] = page
    table.insert(tabBtns, { btn = btn, name = name })

    btn.MouseButton1Click:Connect(function()
        for n, p in pairs(pages) do
            p.Visible = (n == name)
        end
        for _, t in ipairs(tabBtns) do
            t.btn.BackgroundColor3 = (t.name == name) and C.accent or C.row
            t.btn.TextColor3 = (t.name == name) and Color3.fromRGB(255, 255, 255) or C.dim
        end
    end)

    return page
end

-- widget helpers
local function header(page, text)
    local l = mk("TextLabel", {
        Size = UDim2.new(1, 0, 0, 24),
        BackgroundTransparency = 1,
        Font = Enum.Font.GothamBold,
        TextSize = 12,
        TextColor3 = C.accent,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = text,
    }, page)
    return l
end

local function toggle(page, label, initial, cb)
    local row = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 28),
        BackgroundColor3 = C.row,
        BorderSizePixel = 0,
    }, page)
    mk("UICorner", { CornerRadius = UDim.new(0, 6) }, row)

    mk("TextLabel", {
        Size = UDim2.new(1, -80, 1, 0),
        Position = UDim2.new(0, 10, 0, 0),
        BackgroundTransparency = 1,
        Font = Enum.Font.Gotham,
        TextSize = 12,
        TextColor3 = C.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = label,
    }, row)

    local btn = mk("TextButton", {
        Size = UDim2.new(0, 46, 0, 20),
        Position = UDim2.new(1, -54, 0, 4),
        BackgroundColor3 = C.off,
        Text = "OFF",
        Font = Enum.Font.GothamBold,
        TextSize = 10,
        TextColor3 = C.text,
        AutoButtonColor = false,
        BorderSizePixel = 0,
    }, row)
    mk("UICorner", { CornerRadius = UDim.new(0, 5) }, btn)

    local state = initial and true or false
    local function render()
        btn.BackgroundColor3 = state and C.accent2 or C.off
        btn.Text = state and "ON" or "OFF"
    end
    render()

    btn.MouseButton1Click:Connect(function()
        state = not state
        render()
        pcall(cb, state)
    end)
    return row
end

local function slider(page, label, minV, maxV, def, cb)
    local row = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 44),
        BackgroundColor3 = C.row,
        BorderSizePixel = 0,
    }, page)
    mk("UICorner", { CornerRadius = UDim.new(0, 6) }, row)

    mk("TextLabel", {
        Size = UDim2.new(1, -74, 0, 18),
        Position = UDim2.new(0, 10, 0, 4),
        BackgroundTransparency = 1,
        Font = Enum.Font.Gotham,
        TextSize = 12,
        TextColor3 = C.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = label,
    }, row)

    local valLbl = mk("TextLabel", {
        Size = UDim2.new(0, 60, 0, 18),
        Position = UDim2.new(1, -70, 0, 4),
        BackgroundTransparency = 1,
        Font = Enum.Font.GothamBold,
        TextSize = 12,
        TextColor3 = C.accent2,
        TextXAlignment = Enum.TextXAlignment.Right,
        Text = tostring(def),
    }, row)

    local track = mk("TextButton", {
        Size = UDim2.new(1, -20, 0, 10),
        Position = UDim2.new(0, 10, 0, 28),
        BackgroundColor3 = C.off,
        Text = "",
        AutoButtonColor = false,
        BorderSizePixel = 0,
    }, row)
    mk("UICorner", { CornerRadius = UDim.new(0, 5) }, track)

    local fill = mk("Frame", {
        Size = UDim2.new(0, 0, 1, 0),
        BackgroundColor3 = C.accent,
        BorderSizePixel = 0,
    }, track)
    mk("UICorner", { CornerRadius = UDim.new(0, 5) }, fill)

    local value = def
    local dragging = false

    local function setFromX(x)
        local rel = (x - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1)
        rel = math.clamp(rel, 0, 1)
        value = math.floor(minV + (maxV - minV) * rel + 0.5)
        valLbl.Text = tostring(value)
        fill.Size = UDim2.new(rel, 0, 1, 0)
        pcall(cb, value)
    end

    track.MouseButton1Down:Connect(function()
        dragging = true
        setFromX(UserInputService:GetMouseLocation().X)
    end)
    addConn(UserInputService.InputChanged:Connect(function(input)
        if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
            setFromX(input.Position.X)
        end
    end))
    addConn(UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging = false
        end
    end))

    -- khoi tao
    task.defer(function()
        local rel = (def - minV) / math.max(maxV - minV, 1)
        valLbl.Text = tostring(def)
        fill.Size = UDim2.new(rel, 0, 1, 0)
    end)

    return row
end

local function textbox(page, placeholder, def, cb)
    local row = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 30),
        BackgroundColor3 = C.row,
        BorderSizePixel = 0,
    }, page)
    mk("UICorner", { CornerRadius = UDim.new(0, 6) }, row)

    local box = mk("TextBox", {
        Size = UDim2.new(1, -20, 1, 0),
        Position = UDim2.new(0, 10, 0, 0),
        BackgroundTransparency = 1,
        Font = Enum.Font.Gotham,
        TextSize = 12,
        TextColor3 = C.text,
        PlaceholderText = placeholder,
        PlaceholderColor3 = C.dim,
        Text = def or "",
        ClearTextOnFocus = false,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, row)

    box.FocusLost:Connect(function()
        pcall(cb, box.Text)
    end)
    return row
end

local function button(page, label, cb, color)
    local btn = mk("TextButton", {
        Size = UDim2.new(1, 0, 0, 30),
        BackgroundColor3 = color or C.row2,
        Text = label,
        Font = Enum.Font.GothamMedium,
        TextSize = 12,
        TextColor3 = C.text,
        AutoButtonColor = true,
        BorderSizePixel = 0,
    }, page)
    mk("UICorner", { CornerRadius = UDim.new(0, 6) }, btn)
    btn.MouseButton1Click:Connect(function() pcall(cb) end)
    return btn
end

local function note(page, text)
    mk("TextLabel", {
        Size = UDim2.new(1, 0, 0, 18),
        BackgroundTransparency = 1,
        Font = Enum.Font.Gotham,
        TextSize = 10,
        TextColor3 = C.dim,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextWrapped = true,
        Text = text,
    }, page)
end

--===================== 11. PAGES ====================================
--------------------------------------------------------------------------------
local pFarm = newTab("FARM")

header(pFarm, "AUTO FARM")
toggle(pFarm, "Auto Farm (danh quai)", F.AutoFarm, function(v) F.AutoFarm = v end)
toggle(pFarm, "Tu nhan Quest", F.AutoQuest, function(v) F.AutoQuest = v end)
textbox(pFarm, "Ten quai (rong = quai gan nhat)", F.FarmEnemy, function(t) F.FarmEnemy = t end)
toggle(pFarm, "Keo quai lai gan (Bring Mob)", F.BringMob, function(v) F.BringMob = v end)
slider(pFarm, "Ban kinh keo quai", 30, 200, F.MobRange, function(v) F.MobRange = v end)
slider(pFarm, "Tam danh", 8, 60, F.AttackRange, function(v) F.AttackRange = v end)
slider(pFarm, "Toc do danh (giay/lan)", 1, 30, 12, function(v) F.AttackDelay = v / 100 end)

header(pFarm, "KHAC")
toggle(pFarm, "Auto Chest", F.AutoChest, function(v) F.AutoChest = v end)
slider(pFarm, "Toc do chest (x100ms)", 1, 20, 25, function(v) F.ChestDelay = v / 100 end)
toggle(pFarm, "Fruit Sniper (nhat trai)", F.FruitSniper, function(v) F.FruitSniper = v end)
toggle(pFarm, "Thong bao khi co trai", F.FruitNotify, function(v) F.FruitNotify = v end)
toggle(pFarm, "Auto Boss", F.AutoBoss, function(v) F.AutoBoss = v end)
textbox(pFarm, "Ten boss", F.BossName, function(t) F.BossName = t end)
toggle(pFarm, "Auto Buso Haki", F.AutoHaki, function(v) F.AutoHaki = v end)

--------------------------------------------------------------------------------
local pCombat = newTab("COMBAT")

header(pCombat, "CHIEN DAU")
toggle(pCombat, "Kill Aura (danh moi quai quanh minh)", F.KillAura, function(v) F.KillAura = v end)
toggle(pCombat, "Auto Skill (Z / X / C / V)", F.AutoSkill, function(v) F.AutoSkill = v end)
slider(pCombat, "Ban kinh Kill Aura", 10, 120, F.KARange, function(v) F.KARange = v end)
slider(pCombat, "Toc do danh (giay/lan)", 1, 30, 12, function(v) F.AttackDelay = v / 100 end)
toggle(pCombat, "Keo quai khi Aura", F.BringMob, function(v) F.BringMob = v end)
note(pCombat, "Muon Aura manh: bat Bring Mob + tam danh 25-30.")

header(pCombat, "AUTO STATS")
toggle(pCombat, "Auto tang diem", F.AutoStats, function(v) F.AutoStats = v end)
button(pCombat, "Melee", function() F.StatName = "Melee" notify("Stat: Melee") end)
button(pCombat, "Defense", function() F.StatName = "Defense" notify("Stat: Defense") end)
button(pCombat, "Sword", function() F.StatName = "Sword" notify("Stat: Sword") end)
button(pCombat, "Gun", function() F.StatName = "Gun" notify("Stat: Gun") end)
button(pCombat, "Blox Fruit", function() F.StatName = "Demon Fruit" notify("Stat: Blox Fruit") end)

--------------------------------------------------------------------------------
local pESP = newTab("ESP")

header(pESP, "ESP (nhin xuyen)")
toggle(pESP, "ESP Quai", F.ESPEnemy, function(v) F.ESPEnemy = v end)
toggle(pESP, "ESP Chest", F.ESPChest, function(v) F.ESPChest = v end)
toggle(pESP, "ESP Trai (Fruit)", F.ESPFruit, function(v) F.ESPFruit = v end)
toggle(pESP, "ESP Player", F.ESPPlayer, function(v) F.ESPPlayer = v end)
button(pESP, "Tat toan bo ESP", function()
    F.ESPEnemy, F.ESPChest, F.ESPFruit, F.ESPPlayer = false, false, false, false
    clearESP()
end)
note(pESP, "ESP dung Highlight - nhe, khong tut FPS.")

--------------------------------------------------------------------------------
local pTP = newTab("TELEPORT")

header(pTP, "DAO - FIRST SEA")
local firstSea = { "Windmill", "Fuschia", "Marine Fortress", "Middle Town", "Pirate Village", "Desert", "Jungle", "Snow Island", "Sky Island", "Prison", "Colosseum", "Magma Village", "Underwater City", "Fishman Island" }
for _, n in ipairs(firstSea) do
    button(pTP, n, function() Actions.tpThing(n) end)
end

header(pTP, "DAO - SECOND SEA")
local secondSea = { "Kingdom of Rose", "Cursed Ship", "Ice Castle", "Forgotten Island", "Green Zone", "Graveyard", "Snow Mountain", "Hot and Cold", "Dark Arena", "Sea of Treats" }
for _, n in ipairs(secondSea) do
    button(pTP, n, function() Actions.tpThing(n) end)
end

header(pTP, "DAO - THIRD SEA")
local thirdSea = { "Port Town", "Hydra Island", "Great Tree", "Floating Turtle", "Haunted Castle", "Castle on the Sea", "Tiki Outpost", "Mansion", "Dough King" }
for _, n in ipairs(thirdSea) do
    button(pTP, n, function() Actions.tpThing(n) end)
end

header(pTP, "KHAC")
textbox(pTP, "Ten player (go roi Enter)", "", function(t) F._tpPlayer = t end)
button(pTP, "TP den player", function()
    if F._tpPlayer and F._tpPlayer ~= "" then Actions.tpPlayer(F._tpPlayer) end
end)
note(pTP, "Nhap ten player / boss o o tren, bam Enter, roi bam nut TP.")
textbox(pTP, "Ten boss / NPC bat ky", "", function(t) F._tpName = t end)
button(pTP, "TP den boss / NPC", function()
    if F._tpName and F._tpName ~= "" then Actions.tpThing(F._tpName) end
end)

--------------------------------------------------------------------------------
local pPlayer = newTab("PLAYER")

header(pPlayer, "DI CHUYEN")
toggle(pPlayer, "Speed Hack", F.SpeedOn, function(v)
    F.SpeedOn = v
    if not v then
        local h = getHum()
        if h then h.WalkSpeed = 16 end
    end
end)
slider(pPlayer, "Toc do chay", 16, 300, F.SpeedValue, function(v) F.SpeedValue = v end)
toggle(pPlayer, "Jump Power", F.JumpOn, function(v)
    F.JumpOn = v
    if not v then
        local h = getHum()
        if h then pcall(function() h.JumpPower = 50 end) end
    end
end)
slider(pPlayer, "Luc nhay", 50, 500, F.JumpValue, function(v) F.JumpValue = v end)
toggle(pPlayer, "Fly (WASD + Space/Ctrl)", F.FlyOn, function(v) F.FlyOn = v end)
slider(pPlayer, "Toc do bay", 20, 300, F.FlySpeed, function(v) F.FlySpeed = v end)
toggle(pPlayer, "Noclip (xuyen vat)", F.Noclip, function(v) F.Noclip = v end)
toggle(pPlayer, "Fullbright (sang)", F.Fullbright, function(v)
    F.Fullbright = v
    if v then applyFullbright() else resetLighting() end
end)
button(pPlayer, "Reset nhan vat", function()
    local hum = getHum()
    if hum then pcall(function() hum.Health = 0 end) end
end)

--------------------------------------------------------------------------------
local pMisc = newTab("MISC")

header(pMisc, "HE THONG")
toggle(pMisc, "Anti AFK", F.AntiAfk, function(v) F.AntiAfk = v end)
button(pMisc, "Server Hop (doi server)", function() Actions.serverHop() end)
button(pMisc, "Rejoin", function() Actions.rejoin() end)
button(pMisc, "Tat ESP", function() clearESP() end)

header(pMisc, "THONG TIN")
note(pMisc, "RightShift: an / hien menu")
note(pMisc, "Script client-side. Speed/Fly co the bi server keo lai.")
note(pMisc, "Neu 1 tinh nang khong chay: game update doi ten remote -> bao minh sua.")

header(pMisc, "UNLOAD")
button(pMisc, "Unload script", function()
    if GENV.ZakaHub and GENV.ZakaHub.Unload then GENV.ZakaHub.Unload() end
end, Color3.fromRGB(190, 60, 60))

--------------------------------------------------------------------------------
-- mo tab dau tien
for _, t in ipairs(tabBtns) do
    if t.name == "FARM" then
        t.btn.BackgroundColor3 = C.accent
        t.btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    end
end
pages["FARM"].Visible = true

--===================== 12. TOGGLE UI ================================
addConn(UserInputService.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.KeyCode == Enum.KeyCode.RightShift then
        gui.Enabled = not gui.Enabled
    end
end))

--===================== 13. UNLOAD ===================================
local unloaded = false
local function unload()
    if unloaded then return end
    unloaded = true
    for _, c in ipairs(Conn) do pcall(function() c:Disconnect() end) end
    Conn = {}
    clearESP()
    stopFly()
    pcall(function() resetLighting() end)
    for _, o in ipairs(Obj) do pcall(function() if o and o.Parent then o:Destroy() end end) end
    Obj = {}
    GENV.ZakaHub = nil
end

GENV.ZakaHub = { Unload = unload, Version = "1.0.0" }

notify("Zaka Hub loaded | RightShift de an/hien")
