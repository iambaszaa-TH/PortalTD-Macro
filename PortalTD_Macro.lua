--[[
    PortalTD Macro Studio v3 - Portal Tower Defense
    แท็บ: Main (Lobby) • Macro • Config • Play (คิวด่าน) • Misc • Webhook

    ข้อมูลเกม (จากผลสแกน 11/12/2026):
      ในแมตช์ : PlaceTower / UpgradeTower / SellTower (InvokeServer) | SkipVote, DifficultyVote (FireServer)
                ReplicatedStorage.GameSpeed (FireServer) | เงิน = leaderstats.Cash
                ยูนิตของเรา = Workspace.Towers.<ชื่อผู้เล่น>_<ชื่อยูนิต>
      Lobby   : Remotes.Match ("Choose", ด่าน, จำนวนคน, ค่าที่4, "Normal"/"Endless") | ("Leave") | ("Cancel")
                Remotes.PlaytimeAction ("Claim", 1-8) | Remotes.Trade ("Respond", id, false)
      Lobby PlaceId = 104878134776671
    ปุ่มลัด: RightControl ซ่อน/แสดง
]]

----------------------------------------------------------------------
-- บริการ
----------------------------------------------------------------------
local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService       = game:GetService("HttpService")
local UserInputService  = game:GetService("UserInputService")
local TweenService      = game:GetService("TweenService")
local TeleportService   = game:GetService("TeleportService")
local PathfindingService = game:GetService("PathfindingService")
local VirtualUser       = game:GetService("VirtualUser")

local player  = Players.LocalPlayer
local Remotes = ReplicatedStorage:WaitForChild("Remotes", 10)
if not Remotes then
    -- ไม่มี Remotes = ไม่ใช่ Lobby/แมตช์ (เช่น หน้า AFK) → พากลับ Lobby ถ้าระบบอัตโนมัติเปิดอยู่
    local ok, raw = pcall(function() return readfile("PortalTD_Macros/_settings.json") end)
    local cfg = ok and select(2, pcall(function() return HttpService:JSONDecode(raw) end)) or {}
    if type(cfg) == "table" and (cfg.AutoJoin or cfg.PlayEnabled or cfg.ReplayActive or cfg.ReplayPending) then
        warn("[Macro] อยู่นอก Lobby/แมตช์ (หน้า AFK?) • กำลังพากลับ Lobby")
        task.wait(3)
        pcall(function() game:GetService("TeleportService"):Teleport(104878134776671, player) end)
    else
        warn("[Macro] ไม่พบ ReplicatedStorage.Remotes - รันในเกม Portal TD หรือยัง?")
    end
    return
end

local LOBBY_PLACE = 104878134776671
-- ลิงก์สคริปต์นี้บน GitHub (ใช้เปิดตัวเองต่อหลังย้ายเซิร์ฟ)
local SCRIPT_URL = "https://raw.githubusercontent.com/iambaszaa-TH/PortalTD-Macro/refs/heads/main/PortalTD_Macro.lua"

local R = {
    Place      = Remotes:FindFirstChild("PlaceTower"),
    Upgrade    = Remotes:FindFirstChild("UpgradeTower"),
    Sell       = Remotes:FindFirstChild("SellTower"),
    Skip       = Remotes:FindFirstChild("SkipVote"),
    Difficulty = Remotes:FindFirstChild("DifficultyVote"),
    Speed      = ReplicatedStorage:FindFirstChild("GameSpeed"),
}
local MatchRemote    = Remotes:FindFirstChild("Match")
local PlaytimeRemote = Remotes:FindFirstChild("PlaytimeAction")
local TradeRemote    = Remotes:FindFirstChild("Trade")

local FOLDER        = "PortalTD_Macros"
local SETTINGS_FILE = FOLDER .. "/_settings.json"
local canFile = typeof(writefile) == "function" and typeof(readfile) == "function"
if canFile and typeof(isfolder) == "function" and not isfolder(FOLDER) then pcall(makefolder, FOLDER) end

local httpRequest = (typeof(request) == "function" and request)
    or (typeof(http_request) == "function" and http_request)
    or (syn and syn.request)

----------------------------------------------------------------------
-- การตั้งค่า (เซฟเป็นไฟล์ จำข้ามเซิร์ฟ)
----------------------------------------------------------------------
local Settings = {
    -- มาโคร
    Mode = "Hybrid", LastMacro = "", Difficulty = "", AutoPlay = false,
    NearbyFallback = false, NearbyRadius = 5,
    PlaceFirst = false, PlaceOrder = "Record", -- วางให้ครบก่อน: วางทุกตัวทันทีที่เงินพอ ไม่รอเวลาที่อัดไว้ แล้วค่อยทำขั้นอื่น
    NearbyOrder = "Mix", -- วางจุดใกล้เคียง: Mix = กระจายสลับ ไกล/ใกล้/ทุกทิศ • Far = วงนอกก่อน • Near = วงในก่อน
    AutoUpgrade = false, AutoUpOrder = "Focus", -- อัปทุกตัวเองเมื่อเงินพอ ไม่รอลำดับในมาโคร
    FastUpgrade = false, EarlySec = 3, UpDelay = 1, -- อัปเร็วขึ้น: ทำขั้นอัปก่อนเวลาที่บันทึก X วิ และอัปทันทีที่เงินพอ (ไม่ใช้ราคาที่บันทึกไว้)
    -- Lobby
    LobbyMap = "IsolatedDesert", LobbyMode = "Normal", LobbySize = 1, LobbyFlag = true, AutoJoin = false,
    MapNames = { IsolatedDesert = "D-716" },
    ConsolePos = {}, ConsoleSpots = {}, WarpToConsole = false, -- จุดเครื่องเลือกด่าน (จำเองอัตโนมัติ สูงสุด 5 จุด) -- วาร์ปไปเครื่องเลือกด่านแทนการเดิน -- จุดยืนหน้าเครื่องเลือกด่าน (กดจำในหน้า Main)
    -- Config รายด่าน: MapConfig[id] = { Macro = "" } (โหมดใช้ค่าจากหน้า Main)
    MapConfig = {},
    -- Play (คิวด่าน)
    Playlist = {}, PlayIndex = 1, PlayLoop = true, PlayEnabled = false,
    PendingMap = "", PendingDone = false, ReturnDelay = 5, Rounds = 0,
    EndAction = "Lobby", ReplayPending = false, ReplayActive = false, -- จบแมตช์: Lobby / Replay / None
    -- Misc
    GameSpeed = 0, -- 0 = เลือกเอง / 1 / 1.5 / 2
    DiffDelay = 2, SpeedDelay = 2, -- หน้าโหวตความยากขึ้น → รอกี่วิแล้วเลือก • โหวตเสร็จ → รอกี่วิแล้วตั้งความเร็ว
    UiScale = 0,
    ReopenOnTeleport = true, -- ย้ายเซิร์ฟแล้วเปิดสคริปต์ต่อเอง (ไม่ต้องตั้ง Autoexecute) -- ขนาดหน้าต่าง (0 = อัตโนมัติ)
    AntiAfk = true, AfkMove = false, FpsCap = false, AutoClaimPlaytime = false, AutoClaimPass = false, AutoDeclineTrade = false,
    -- Webhook
    Webhook = "", NotifyMatch = true, NotifyQueue = true,
    ConfigAutoStart = true, MapAlias = {}, PendingAt = 0, -- MapAlias: ชื่อแผนที่ในแมตช์ → ด่านในหน้า Config -- เข้าด่านแล้วเริ่มมาโคร Config เอง
    ResumeUntil = 0, ReplayMap = "", ReplayMacro = "", -- ทำงานต่อหลังย้ายเซิร์ฟเท่านั้น (เปิดสคริปต์เองใหม่ = คิว/เล่นซ้ำปิด)
}

SaveInfo = { ok = nil, at = "-", err = nil, loaded = "ยังไม่ได้โหลด" } -- (global: ไม่กินช่อง local) สถานะการเซฟ/โหลด ไว้โชว์ในหน้า Misc
-- เซฟการตั้งค่า: แปลงเป็น JSON ใน pcall (ถ้าแปลงพังจะไม่ทำให้สคริปต์หยุด) + เซฟสำรองอีกไฟล์ กันไฟล์หลักเสียตอนย้ายเซิร์ฟ
local function saveSettings()
    if not canFile then SaveInfo.ok, SaveInfo.err = false, "executor นี้เขียนไฟล์ไม่ได้"; return end
    local ok, json = pcall(function() return HttpService:JSONEncode(Settings) end)
    if not ok then warn("[Macro] เซฟการตั้งค่าไม่ได้:", json); SaveInfo.ok, SaveInfo.err = false, "แปลงค่าไม่ได้: " .. tostring(json); return end
    local w1, e1 = pcall(writefile, SETTINGS_FILE, json)
    pcall(writefile, (SETTINGS_FILE:gsub("%.json$", "_backup.json")), json)
    -- ตรวจว่าเซฟติดจริง: อ่านไฟล์กลับมาเทียบ
    local r1, back = pcall(readfile, SETTINGS_FILE)
    SaveInfo.ok = w1 and r1 and back == json
    SaveInfo.at = os.date("%H:%M:%S")
    SaveInfo.err = (not w1 and tostring(e1)) or ((not r1 or back ~= json) and "เขียนแล้วอ่านกลับไม่ตรง") or nil
end

-- ทำให้ค่าที่เกี่ยวกับคิวอยู่ในรูปแบบที่โหลดกลับได้แน่นอน
local function normalizeQueueSettings()
    if type(Settings.Playlist) ~= "table" then Settings.Playlist = {} end
    if type(Settings.PlayIndex) ~= "number" or Settings.PlayIndex < 1 then Settings.PlayIndex = 1 end
    if #Settings.Playlist == 0 then
        Settings.PlayIndex = 1
        Settings.PendingDone = false
    elseif Settings.PlayIndex > #Settings.Playlist then
        Settings.PlayIndex = 1
    end
    if type(Settings.PendingMap) ~= "string" then Settings.PendingMap = "" end
    if type(Settings.MapConfig) ~= "table" then Settings.MapConfig = {} end
end
do
    if canFile then
        local data
        for _, f in ipairs({ SETTINGS_FILE, (SETTINGS_FILE:gsub("%.json$", "_backup.json")) }) do
            if typeof(isfile) ~= "function" or isfile(f) then
                local ok, d = pcall(function() return HttpService:JSONDecode(readfile(f)) end)
                if ok and type(d) == "table" then data = d; break end -- ไฟล์หลักเสีย → ใช้ไฟล์สำรอง
            end
        end
        if data then
            local n = 0
            for k, v in pairs(data) do
                if Settings[k] ~= nil and type(v) == type(Settings[k]) then Settings[k] = v; n += 1 end
            end
            SaveInfo.loaded = "โหลดแล้ว " .. n .. " ค่า"
        else
            SaveInfo.loaded = "ไม่มีไฟล์ตั้งค่า / อ่านไม่ได้ (เริ่มใหม่)"
        end
    end
    -- เปิดสคริปต์เอง (ไม่ได้มาจากการย้ายเซิร์ฟของสคริปต์ภายใน 5 นาที) → ปิดคิว/เล่นซ้ำค้างไว้ ผู้เล่นเปิดเองเมื่อพร้อม
    if os.time() > (Settings.ResumeUntil or 0) then
        Settings.PlayEnabled, Settings.ReplayPending, Settings.ReplayActive = false, false, false
    end
    normalizeQueueSettings()
    -- (ไม่ล้าง ResumeUntil: ถ้าสคริปต์ถูกเปิดซ้ำ 2 รอบในเซิร์ฟใหม่ เช่น Autoexecute + เปิดต่อหลังย้ายเซิร์ฟ รอบที่ 2 จะได้ไม่ปิดคิว)
    saveSettings()
    -- ด่านทั้งหมดในเกม (จากจอเลือกด่าน) ใส่ไว้ตั้งแต่แรก หน้า Config จะได้ตั้งมาโครได้ครบทุกด่านเลย
    -- รู้ชื่อในระบบแล้ว: D-716 = IsolatedDesert • ด่านอื่นใช้ชื่อชั่วคราว จะเปลี่ยนเป็นชื่อจริงเองตอนเปิดห้องครั้งแรก
    if not Settings.MapNames.IsolatedDesert then Settings.MapNames.IsolatedDesert = "D-716" end
    local have = {}
    for _, lbl in pairs(Settings.MapNames) do have[lbl] = true end
    for _, lbl in ipairs({ "D-716", "A-212", "C-137", "T-1126", "S-707", "P-616" }) do
        if not have[lbl] then Settings.MapNames["label:" .. lbl] = lbl end
    end
end

----------------------------------------------------------------------
-- สถานะ / ตัวช่วยเกม
----------------------------------------------------------------------
local State = { Recording = false, Playing = false, Macro = {}, Name = "", RecordStart = 0, PlayStart = 0, StepIndex = 0 }

local ACTION_TH = { Place = "วาง", Upgrade = "อัป", Sell = "ขาย", Skip = "ข้ามเวฟ", Speed = "ความเร็ว", Difficulty = "โหวตด่าน" }
local MODE_TH = { Hybrid = "เวลา+เงิน", Time = "ตามเวลา", Money = "ตามเงิน" }
-- ยืนยันจากผลสแกนครบ 5 ระดับ: Easy (20 เวฟ), Medium (25), Hard (30), Insane (35), Nightmare (40)
local DIFFS = { "", "Easy", "Medium", "Hard", "Insane", "Nightmare" }
local DIFF_TH = { [""] = "เลือกเอง", Easy = "Easy", Medium = "Med", Hard = "Hard", Insane = "Insane", Nightmare = "Night" }

local function leaderstat(name)
    local ls = player:FindFirstChild("leaderstats")
    return ls and ls:FindFirstChild(name)
end
local function getCash() local c = leaderstat("Cash"); return c and c.Value or 0 end
local function inMatch() return leaderstat("Cash") ~= nil end
local function inLobby() return game.PlaceId == 104878134776671 and leaderstat("Coins") ~= nil and leaderstat("Cash") == nil end
-- หน้า AFK ของเกม = โลกแยก PlaceId 71704178462267 (จากผลสแกน: Lobby มีป๊อปอัป Frames.AfkPrompt → กด GO → Remotes.AfkTravel "Entered")
local function inAfkWorld() return game.PlaceId == 71704178462267 or (game.PlaceId ~= 104878134776671 and leaderstat("Cash") == nil) end

local function v3ToTable(v) return { v.X, v.Y, v.Z } end
local function tableToV3(t) return Vector3.new(t[1], t[2], t[3]) end
local function myPrefix() return player.Name .. "_" end
local function unitNameOf(m)
    local p = myPrefix()
    return m.Name:sub(1, #p) == p and m.Name:sub(#p + 1) or m.Name
end

local function findTower(unitName, pos, maxDist, exclude)
    local folder = workspace:FindFirstChild("Towers")
    if not folder then return nil end
    local best, bestDist, p = nil, maxDist or 3, myPrefix()
    for _, m in ipairs(folder:GetChildren()) do
        if m:IsA("Model") and m.Name:sub(1, #p) == p and (not unitName or unitNameOf(m) == unitName) and not (exclude and exclude[m]) then
            local ok, piv = pcall(function() return m:GetPivot().Position end)
            if ok then
                local d = Vector2.new(piv.X - pos.X, piv.Z - pos.Z).Magnitude
                if d < bestDist then best, bestDist = m, d end
            end
        end
    end
    return best
end

local function fmtTime(sec)
    sec = math.max(0, math.floor(sec))
    return string.format("%d:%02d", sec // 60, sec % 60)
end
local function fmtMoney(n)
    local s = tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (s:gsub("^,", ""))
end
local function stepText(i, s)
    local t = string.format("%d.  %s  %s", i, fmtTime(s.Time or 0), ACTION_TH[s.Action] or s.Action)
    if s.Unit then t = t .. " " .. s.Unit end
    if s.Value ~= nil then t = t .. " " .. tostring(s.Value) end
    if (s.Cost or 0) > 0 then t = t .. "  ($" .. fmtMoney(s.Cost) .. ")" end
    return t
end
local function mapLabel(id) return Settings.MapNames[id] or id end
local function mapIds()
    local ids = {}
    for id in pairs(Settings.MapNames) do table.insert(ids, id) end
    -- เรียงตามลำดับในจอเลือกด่านของเกม (เลข 1-6 ในหน้า Config ตรงกับในเกม)
    local rank = { ["D-716"] = 1, ["A-212"] = 2, ["C-137"] = 3, ["T-1126"] = 4, ["S-707"] = 5, ["P-616"] = 6 }
    table.sort(ids, function(a, b)
        local ra, rb = rank[mapLabel(a)] or 99, rank[mapLabel(b)] or 99
        if ra ~= rb then return ra < rb end
        return mapLabel(a) < mapLabel(b)
    end)
    return ids
end
local function mapCfg(id)
    -- เก็บตามชื่อด่านที่โชว์ (เช่น "D-716") ไม่ใช่ชื่อในระบบ → ชื่อในระบบเปลี่ยนตอนผูกด่าน มาโครที่ตั้งไว้ก็ไม่หาย
    local key = "@" .. mapLabel(id)
    local cfg = Settings.MapConfig[key]
    if not cfg then
        -- ย้ายค่าที่เคยเก็บด้วยชื่อในระบบ (เวอร์ชันเก่า) มาไว้ที่ชื่อด่าน
        local old = Settings.MapConfig[id]
        cfg = (type(old) == "table" and old) or { Macro = "", Mode = "Normal" }
        Settings.MapConfig[key] = cfg
        if old then Settings.MapConfig[id] = nil end
    end
    if type(cfg.Macro) ~= "string" then cfg.Macro = "" end
    return cfg
end

-- กดปุ่ม GUI ของเกมแทนผู้เล่น (ใช้กับปุ่มที่ไม่รู้ชื่อคำขอ)
local function clickButton(b)
    if not b then return false end
    -- ปุ่มจริงอาจเป็นลูกข้างใน (เช่น Buttons.Again เป็น Frame แล้วมี ImageButton/TextButton ข้างใน)
    if not b:IsA("GuiButton") then
        local inner
        for _, d in ipairs(b:GetDescendants()) do if d:IsA("GuiButton") then inner = d; break end end
        if not inner then return false end
        b = inner
    end
    local done = false
    -- จิ้มที่กลางปุ่มจริงๆ ด้วย (บางเกมไม่ฟังสัญญาณที่ยิงตรง)
    pcall(function()
        local vim = game:GetService("VirtualInputManager")
        local inset = game:GetService("GuiService"):GetGuiInset()
        local c = b.AbsolutePosition + b.AbsoluteSize / 2 + inset
        vim:SendMouseButtonEvent(c.X, c.Y, 0, true, game, 0)
        task.wait(0.05)
        vim:SendMouseButtonEvent(c.X, c.Y, 0, false, game, 0)
        done = true
    end)
    if typeof(firesignal) == "function" then
        pcall(firesignal, b.Activated); pcall(firesignal, b.MouseButton1Click); done = true
    elseif typeof(getconnections) == "function" then
        for _, sig in ipairs({ b.Activated, b.MouseButton1Click }) do
            for _, c in ipairs(getconnections(sig)) do pcall(function() c:Fire() end) end
        end
        done = true
    end
    return done
end
local function guiPath(...)
    local cur = player:FindFirstChild("PlayerGui")
    for _, n in ipairs({ ... }) do
        if not cur then return nil end
        cur = cur:FindFirstChild(n)
    end
    return cur
end

----------------------------------------------------------------------
-- ไฟล์มาโคร
----------------------------------------------------------------------
local function listMacros()
    local names = {}
    if not (canFile and typeof(listfiles) == "function") then return names end
    local ok, files = pcall(listfiles, FOLDER)
    if not ok then return names end
    for _, path in ipairs(files) do
        local n = path:match("([^/\\]+)%.json$")
        if n and n:sub(1, 1) ~= "_" then table.insert(names, n) end
    end
    table.sort(names)
    return names
end
local function saveMacro()
    if not canFile or State.Name == "" then return false end
    return pcall(writefile, FOLDER .. "/" .. State.Name .. ".json", HttpService:JSONEncode(State.Macro))
end
local function loadMacro(name)
    if not canFile or name == "" then return false end
    local path = FOLDER .. "/" .. name .. ".json"
    if typeof(isfile) == "function" and not isfile(path) then return false end
    local ok, data = pcall(function() return HttpService:JSONDecode(readfile(path)) end)
    if not ok or type(data) ~= "table" then return false end
    State.Macro, State.Name = data, name
    Settings.LastMacro = name; saveSettings()
    return true
end
local function deleteMacro(name)
    if not canFile or typeof(delfile) ~= "function" then return false end
    return pcall(delfile, FOLDER .. "/" .. name .. ".json")
end

----------------------------------------------------------------------
-- Webhook
----------------------------------------------------------------------
local function sendWebhook(title, desc, color)
    if Settings.Webhook == "" or not httpRequest then return end
    task.spawn(function()
        pcall(httpRequest, {
            Url = Settings.Webhook, Method = "POST",
            Headers = { ["Content-Type"] = "application/json" },
            Body = HttpService:JSONEncode({ embeds = { {
                title = title, description = desc, color = color or 7239935,
                footer = { text = "Macro Studio • " .. player.Name .. " • " .. os.date("%H:%M:%S") },
            } } }),
        })
    end)
end

----------------------------------------------------------------------
-- ธีม + ชิ้นส่วน UI
----------------------------------------------------------------------
local Theme = {
    Bg = Color3.fromRGB(16, 16, 22), Side = Color3.fromRGB(22, 22, 30), Card = Color3.fromRGB(28, 28, 38),
    CardHi = Color3.fromRGB(38, 38, 52), Field = Color3.fromRGB(20, 20, 28), Stroke = Color3.fromRGB(52, 52, 70),
    Text = Color3.fromRGB(236, 236, 246), Sub = Color3.fromRGB(148, 148, 170),
    Accent = Color3.fromRGB(112, 122, 255), Accent2 = Color3.fromRGB(176, 104, 255),
    Green = Color3.fromRGB(64, 196, 128), Red = Color3.fromRGB(234, 82, 94), Yellow = Color3.fromRGB(244, 188, 72),
}

local function new(class, props, children)
    local o = Instance.new(class)
    for k, v in pairs(props or {}) do o[k] = v end
    for _, c in ipairs(children or {}) do c.Parent = o end
    return o
end
local function corner(r) return new("UICorner", { CornerRadius = UDim.new(0, r or 8) }) end
local function stroke(c) return new("UIStroke", { Color = c or Theme.Stroke, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }) end
local function pad(p) return new("UIPadding", { PaddingTop = UDim.new(0, p), PaddingBottom = UDim.new(0, p), PaddingLeft = UDim.new(0, p), PaddingRight = UDim.new(0, p) }) end
local function vlist(g) return new("UIListLayout", { Padding = UDim.new(0, g or 8), SortOrder = Enum.SortOrder.LayoutOrder }) end
local function tween(o, t, props) TweenService:Create(o, TweenInfo.new(t, Enum.EasingStyle.Quint), props):Play() end
local function grad(o, rot) new("UIGradient", { Color = ColorSequence.new(Theme.Accent, Theme.Accent2), Rotation = rot or 0, Parent = o }) end

local parentGui = (typeof(gethui) == "function" and gethui()) or game:GetService("CoreGui")
local oldGui = parentGui:FindFirstChild("PortalTD_MacroStudio")
if oldGui then oldGui:Destroy() end
local gui = new("ScreenGui", { Name = "PortalTD_MacroStudio", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = parentGui })

local isMobile = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local WIN_W, WIN_H = (isMobile and 470 or 540), (isMobile and 310 or 370)

local main = new("Frame", { Size = UDim2.new(0, WIN_W, 0, WIN_H), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.5, -WIN_H / 2),
    BackgroundColor3 = Theme.Bg, ClipsDescendants = true, Parent = gui }, { corner(12), stroke() })

-- หัวหน้าต่าง
local header = new("Frame", { Size = UDim2.new(1, 0, 0, 46), BackgroundColor3 = Theme.Side, BorderSizePixel = 0, Parent = main })
do -- (จำกัดตัวแปร local ไม่ให้เกิน 200 ตามข้อจำกัดของ Luau)
local bar = new("Frame", { Size = UDim2.new(1, 0, 0, 2), Position = UDim2.new(0, 0, 1, -2), BorderSizePixel = 0, BackgroundColor3 = Color3.new(1, 1, 1), Parent = header })
grad(bar)
local logo = new("Frame", { Size = UDim2.new(0, 30, 0, 30), Position = UDim2.new(0, 10, 0.5, -16), BackgroundColor3 = Color3.new(1, 1, 1), Parent = header }, { corner(9) })
grad(logo, 45)
new("TextLabel", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Text = "P", Font = Enum.Font.GothamBlack, TextSize = 17, TextColor3 = Color3.new(1, 1, 1), Parent = logo })
new("TextLabel", { Size = UDim2.new(0, 200, 0, 18), Position = UDim2.new(0, 48, 0, 6), BackgroundTransparency = 1, Text = "Macro Studio",
    Font = Enum.Font.GothamBold, TextSize = 15, TextColor3 = Theme.Text, TextXAlignment = Enum.TextXAlignment.Left, Parent = header })
local subTitle = new("TextLabel", { Size = UDim2.new(0, 220, 0, 14), Position = UDim2.new(0, 48, 0, 24), BackgroundTransparency = 1, Text = "Portal Tower Defense • v3.9 (12 ธ.ค. 04:20)",
    Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = Theme.Sub, TextXAlignment = Enum.TextXAlignment.Left, Parent = header })
end
local pill = new("TextLabel", { Size = UDim2.new(0, 96, 0, 22), Position = UDim2.new(1, -172, 0.5, -12), BackgroundColor3 = Theme.CardHi,
    Text = "● ว่าง", Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = Theme.Sub, Parent = header }, { corner(11) })
local function headerBtn(t, x, c)
    return new("TextButton", { Size = UDim2.new(0, 28, 0, 28), Position = UDim2.new(1, x, 0.5, -15), BackgroundColor3 = Theme.CardHi, Text = t,
        Font = Enum.Font.GothamBold, TextSize = 15, TextColor3 = c or Theme.Text, Parent = header }, { corner(8) })
end
local minBtn, closeBtn = headerBtn("–", -70), headerBtn("×", -38, Theme.Red)

local sidebar = new("Frame", { Size = UDim2.new(0, 112, 1, -46), Position = UDim2.new(0, 0, 0, 46), BackgroundColor3 = Theme.Side, BorderSizePixel = 0, Parent = main },
    { pad(8), vlist(5) })
local content = new("Frame", { Size = UDim2.new(1, -124, 1, -56), Position = UDim2.new(0, 118, 0, 52), BackgroundTransparency = 1, Parent = main })

local pages, tabs = {}, {}
local function selectTab(name)
    for n, p in pairs(pages) do p.Visible = (n == name) end
    for n, b in pairs(tabs) do
        local on = n == name
        tween(b, 0.2, { BackgroundColor3 = on and Theme.CardHi or Theme.Side })
        b.TextColor3 = on and Theme.Text or Theme.Sub
        b.Ind.Visible = on
    end
end
local function makeTab(name, icon, order)
    local b = new("TextButton", { Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = Theme.Side, AutoButtonColor = false, Text = "   " .. icon .. "   " .. name,
        Font = Enum.Font.GothamMedium, TextSize = 12, TextColor3 = Theme.Sub, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = order, Parent = sidebar }, { corner(8) })
    new("Frame", { Name = "Ind", Size = UDim2.new(0, 3, 0, 18), Position = UDim2.new(0, 2, 0.5, -9), BackgroundColor3 = Theme.Accent, Visible = false, Parent = b }, { corner(2) })
    local page = new("ScrollingFrame", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3,
        ScrollBarImageColor3 = Theme.Stroke, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Visible = false, Parent = content },
        { vlist(8), new("UIPadding", { PaddingRight = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6) }) })
    pages[name], tabs[name] = page, b
    b.MouseButton1Click:Connect(function() selectTab(name) end)
    return page
end

local function card(parent, order, title, desc)
    local c = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Theme.Card, LayoutOrder = order, Parent = parent },
        { corner(10), stroke(), pad(10), vlist(7) })
    if title then
        new("TextLabel", { Size = UDim2.new(1, 0, 0, 16), BackgroundTransparency = 1, Text = title, Font = Enum.Font.GothamBold, TextSize = 13,
            TextColor3 = Theme.Text, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = -2, Parent = c })
    end
    if desc then
        new("TextLabel", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Text = desc, TextWrapped = true,
            Font = Enum.Font.Gotham, TextSize = 10, TextColor3 = Theme.Sub, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = -1, Parent = c })
    end
    return c
end
local function label(parent, txt, size, color, bold, order)
    return new("TextLabel", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Text = txt, TextWrapped = true,
        Font = bold and Enum.Font.GothamBold or Enum.Font.Gotham, TextSize = size or 12, TextColor3 = color or Theme.Text,
        TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = order or 0, Parent = parent })
end
local function button(parent, txt, color, order, cb)
    local b = new("TextButton", { Size = UDim2.new(1, 0, 0, 32), BackgroundColor3 = color or Theme.CardHi, AutoButtonColor = false, Text = txt,
        Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Color3.new(1, 1, 1), LayoutOrder = order or 0, Parent = parent }, { corner(8) })
    b.MouseEnter:Connect(function() tween(b, 0.12, { BackgroundTransparency = 0.15 }) end)
    b.MouseLeave:Connect(function() tween(b, 0.12, { BackgroundTransparency = 0 }) end)
    b.MouseButton1Click:Connect(function() if cb then cb(b) end end)
    return b
end
local function hrow(parent, order, h)
    local f = new("Frame", { Size = UDim2.new(1, 0, 0, h or 32), BackgroundTransparency = 1, LayoutOrder = order or 0, Parent = parent })
    new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Center, Parent = f })
    return f
end
local function textbox(parent, ph, order, default)
    return new("TextBox", { Size = UDim2.new(1, 0, 0, 32), BackgroundColor3 = Theme.Field, Text = default or "", PlaceholderText = ph, PlaceholderColor3 = Theme.Sub,
        TextColor3 = Theme.Text, Font = Enum.Font.Gotham, TextSize = 12, ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd, LayoutOrder = order or 0, Parent = parent },
        { corner(8), stroke(), new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }) })
end
local function toggle(parent, txt, desc, value, order, cb)
    local f = new("Frame", { Size = UDim2.new(1, 0, 0, desc and 36 or 24), BackgroundTransparency = 1, LayoutOrder = order or 0, Parent = parent })
    new("TextLabel", { Size = UDim2.new(1, -54, 0, 16), BackgroundTransparency = 1, Text = txt, Font = Enum.Font.GothamMedium, TextSize = 12,
        TextColor3 = Theme.Text, TextXAlignment = Enum.TextXAlignment.Left, Parent = f })
    if desc then
        new("TextLabel", { Size = UDim2.new(1, -54, 0, 14), Position = UDim2.new(0, 0, 0, 18), BackgroundTransparency = 1, Text = desc, Font = Enum.Font.Gotham,
            TextSize = 10, TextColor3 = Theme.Sub, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Parent = f })
    end
    local track = new("TextButton", { Size = UDim2.new(0, 42, 0, 22), Position = UDim2.new(1, -42, 0, 0), BackgroundColor3 = Theme.Field, Text = "", AutoButtonColor = false, Parent = f }, { corner(11), stroke() })
    local knob = new("Frame", { Size = UDim2.new(0, 16, 0, 16), Position = UDim2.new(0, 3, 0.5, -8), BackgroundColor3 = Theme.Sub, Parent = track }, { corner(8) })
    local state = value
    local function render()
        tween(knob, 0.18, { Position = state and UDim2.new(1, -19, 0.5, -8) or UDim2.new(0, 3, 0.5, -8), BackgroundColor3 = state and Color3.new(1, 1, 1) or Theme.Sub })
        tween(track, 0.18, { BackgroundColor3 = state and Theme.Accent or Theme.Field })
    end
    track.MouseButton1Click:Connect(function() state = not state; render(); cb(state) end)
    render()
    return { Set = function(v) state = v; render() end }
end
-- ปุ่มเลือกแบบเรียงกัน
local function segmented(parent, order, options, labels, getValue, setValue, color)
    local r = hrow(parent, order, 28)
    local btns = {}
    local function render()
        for v, b in pairs(btns) do
            local on = getValue() == v
            tween(b, 0.15, { BackgroundColor3 = on and (color or Theme.Accent) or Theme.Field })
            b.TextColor3 = on and Color3.new(1, 1, 1) or Theme.Sub
        end
    end
    for i, v in ipairs(options) do
        local b = new("TextButton", { Size = UDim2.new(1 / #options, -6, 1, 0), BackgroundColor3 = Theme.Field, AutoButtonColor = false,
            Text = labels and labels[v] or tostring(v), Font = Enum.Font.GothamMedium, TextSize = 11, LayoutOrder = i, Parent = r }, { corner(7) })
        btns[v] = b
        b.MouseButton1Click:Connect(function() setValue(v); render() end)
    end
    render()
    return { Render = render }
end
-- ช่องเลือกแบบรายการ: กดแล้วรายการทั้งหมดกางลงมา เลือกอันไหนก็ได้ (ไม่วนเปลี่ยนเองตอนกด)
local function cycler(parent, order, prefix, getOptions, getValue, setValue, fmt)
    local box = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = order, Parent = parent })
    new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, Parent = box })
    local b = new("TextButton", { Size = UDim2.new(1, 0, 0, 32), BackgroundColor3 = Theme.Field, AutoButtonColor = false, Font = Enum.Font.GothamMedium, TextSize = 12,
        TextColor3 = Theme.Text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, LayoutOrder = 1, Parent = box }, { corner(8), stroke() })
    local list = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Theme.Card, Visible = false, LayoutOrder = 2, Parent = box },
        { corner(8), stroke(Theme.Accent), new("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4), PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4) }) })
    new("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder, Parent = list })
    local function show(v) return fmt and fmt(v) or tostring(v) end
    local function render() b.Text = "  " .. prefix .. "  " .. show(getValue()) .. (list.Visible and "   [ปิด]" or "   ▸") end
    local function build()
        for _, c in ipairs(list:GetChildren()) do if c:IsA("TextButton") or c:IsA("TextLabel") then c:Destroy() end end
        local opts = getOptions()
        if #opts == 0 then
            new("TextLabel", { Size = UDim2.new(1, 0, 0, 24), BackgroundTransparency = 1, Text = "ยังไม่มีตัวเลือก", Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = Theme.Sub, Parent = list })
        end
        for i, v in ipairs(opts) do
            local on = v == getValue()
            local o = new("TextButton", { Size = UDim2.new(1, 0, 0, 26), BackgroundColor3 = on and Theme.Accent or Theme.Field, AutoButtonColor = false,
                Text = "  " .. (on and "● " or "") .. show(v), Font = on and Enum.Font.GothamBold or Enum.Font.Gotham, TextSize = 11,
                TextColor3 = on and Color3.new(1, 1, 1) or Theme.Text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
                LayoutOrder = i, Parent = list }, { corner(6) })
            o.MouseButton1Click:Connect(function()
                setValue(v); list.Visible = false; render()
            end)
        end
    end
    b.MouseButton1Click:Connect(function()
        list.Visible = not list.Visible
        if list.Visible then build() end
        render()
    end)
    render()
    return { Button = b, Render = function() if list.Visible then build() end; render() end }
end
local function stepper(parent, order, txt, getValue, setValue, minV, maxV, step)
    local r = hrow(parent, order, 30)
    new("TextLabel", { Size = UDim2.new(1, -116, 1, 0), BackgroundTransparency = 1, Text = txt, Font = Enum.Font.Gotham, TextSize = 11,
        TextColor3 = Theme.Sub, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 1, Parent = r })
    local minus = new("TextButton", { Size = UDim2.new(0, 30, 1, 0), BackgroundColor3 = Theme.Field, Text = "−", Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = Theme.Text, LayoutOrder = 2, Parent = r }, { corner(7) })
    local val = new("TextLabel", { Size = UDim2.new(0, 40, 1, 0), BackgroundColor3 = Theme.Field, Text = tostring(getValue()), Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = Theme.Text, LayoutOrder = 3, Parent = r }, { corner(7) })
    local plus = new("TextButton", { Size = UDim2.new(0, 30, 1, 0), BackgroundColor3 = Theme.Field, Text = "+", Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = Theme.Text, LayoutOrder = 4, Parent = r }, { corner(7) })
    local function set(v) v = math.clamp(v, minV, maxV); setValue(v); val.Text = tostring(getValue()) end
    minus.MouseButton1Click:Connect(function() set(getValue() - (step or 1)) end)
    plus.MouseButton1Click:Connect(function() set(getValue() + (step or 1)) end)
end

-- แจ้งเตือนมุมขวาล่าง
-- ขยายหน้าต่าง: อัตโนมัติ = ใหญ่ที่สุดที่ยังพอดีจอ (มือถือ) / 1.0 (คอม)
local uiScale = new("UIScale", { Parent = main })
local function autoScale()
    local cam = workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
    local fit = math.min((vp.X - 20) / WIN_W, (vp.Y - 20) / WIN_H)
    return math.clamp(isMobile and math.min(fit, 1.6) or 1, 0.6, 2)
end
local function applyScale()
    uiScale.Scale = (Settings.UiScale and Settings.UiScale > 0) and Settings.UiScale or autoScale()
end
applyScale()
main.Position = UDim2.new(0.5, 0, 0.5, -WIN_H * uiScale.Scale / 2) -- จัดกลางจอตามขนาดที่ขยายแล้ว

local toastHolder = new("Frame", { Size = UDim2.new(0, 250, 1, -20), Position = UDim2.new(1, -260, 0, 10), BackgroundTransparency = 1, Parent = gui },
    { new("UIListLayout", { Padding = UDim.new(0, 6), VerticalAlignment = Enum.VerticalAlignment.Bottom, SortOrder = Enum.SortOrder.LayoutOrder }) })
local function toast(msg, color)
    local t = new("Frame", { Size = UDim2.new(1, 0, 0, 40), BackgroundColor3 = Theme.Card, BackgroundTransparency = 1, Parent = toastHolder }, { corner(8), stroke() })
    new("Frame", { Size = UDim2.new(0, 4, 1, -12), Position = UDim2.new(0, 6, 0, 6), BackgroundColor3 = color or Theme.Accent, Parent = t }, { corner(2) })
    local l = new("TextLabel", { Size = UDim2.new(1, -24, 1, 0), Position = UDim2.new(0, 18, 0, 0), BackgroundTransparency = 1, Text = msg, TextWrapped = true,
        Font = Enum.Font.GothamMedium, TextSize = 12, TextColor3 = Theme.Text, TextTransparency = 1, TextXAlignment = Enum.TextXAlignment.Left, Parent = t })
    tween(t, 0.25, { BackgroundTransparency = 0 }); tween(l, 0.25, { TextTransparency = 0 })
    task.delay(3, function()
        tween(t, 0.3, { BackgroundTransparency = 1 }); tween(l, 0.3, { TextTransparency = 1 })
        task.wait(0.35); t:Destroy()
    end)
end

----------------------------------------------------------------------
-- สร้างแท็บ
----------------------------------------------------------------------
local pMain    = makeTab("Main", "⌂", 1)
local pMacro   = makeTab("Macro", "●", 2)
local pConfig  = makeTab("Config", "☰", 3)
local pPlay    = makeTab("Play", "↻", 4)
local pMisc    = makeTab("Misc", "✦", 5)
local pWebhook = makeTab("Webhook", "✉", 6)

-- ฟังก์ชันที่ใช้ข้ามแท็บ (กำหนดจริงทีหลัง)
local refreshSteps, refreshConfig, refreshPlaylist, refreshMacroSelect = function() end, function() end, function() end, function() end

local function setPill()
    if State.Recording then pill.Text = "● บันทึก"; pill.TextColor3 = Theme.Red
    elseif State.Playing then pill.Text = "● กำลังเล่น"; pill.TextColor3 = Theme.Green
    elseif Settings.PlayEnabled then pill.Text = "● คิวทำงาน"; pill.TextColor3 = Theme.Accent2
    else pill.Text = "● ว่าง"; pill.TextColor3 = Theme.Sub end
end

----------------------------------------------------------------------
-- MAIN: สถานะ + Lobby
----------------------------------------------------------------------
local statusCard = card(pMain, 1)
local whereText = label(statusCard, "", 13, Theme.Text, true, 1)
local statusText = label(statusCard, "พร้อมใช้งาน", 11, Theme.Sub, false, 2)
local statRow = hrow(statusCard, 3, 42)
local function statBox(name, order)
    local f = new("Frame", { Size = UDim2.new(1 / 3, -4, 1, 0), BackgroundColor3 = Theme.Field, LayoutOrder = order, Parent = statRow }, { corner(8) })
    new("TextLabel", { Size = UDim2.new(1, 0, 0, 14), Position = UDim2.new(0, 0, 0, 4), BackgroundTransparency = 1, Text = name, Font = Enum.Font.Gotham, TextSize = 10, TextColor3 = Theme.Sub, Parent = f })
    return new("TextLabel", { Size = UDim2.new(1, 0, 0, 18), Position = UDim2.new(0, 0, 0, 19), BackgroundTransparency = 1, Text = "-", Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = Theme.Text, Parent = f })
end
local moneyVal, timeVal, stepVal = statBox("เงิน", 1), statBox("เวลา", 2), statBox("ขั้น", 3)
local progBg = new("Frame", { Size = UDim2.new(1, 0, 0, 6), BackgroundColor3 = Theme.Field, LayoutOrder = 4, Parent = statusCard }, { corner(3) })
local progFill = new("Frame", { Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = Color3.new(1, 1, 1), Parent = progBg }, { corner(3) })
grad(progFill)

local function setStatus(t) statusText.Text = t end

local lobbyCard = card(pMain, 2, "เปิดห้อง (Lobby)", "เลือกด่าน โหมด จำนวนคน แล้วกดเปิดห้อง • ด่านทุกด่านดึงมาจากจอเลือกด่านของเกมให้เอง")
local mapCycler = cycler(lobbyCard, 1, "📍 ด่าน:", mapIds, function() return Settings.LobbyMap end,
    function(v) Settings.LobbyMap = v; saveSettings() end, function(id) return mapLabel(id) .. (id:sub(1, 6) == "label:" and "" or ("  (" .. id .. ")")) end)
label(lobbyCard, "โหมด", 11, Theme.Sub, false, 2)
segmented(lobbyCard, 3, { "Normal", "Endless" }, nil, function() return Settings.LobbyMode end, function(v) Settings.LobbyMode = v; saveSettings() end)
label(lobbyCard, "จำนวนผู้เล่น", 11, Theme.Sub, false, 4)
segmented(lobbyCard, 5, { 1, 2, 3, 4 }, nil, function() return Settings.LobbySize end, function(v) Settings.LobbySize = v; saveSettings() end, Theme.Accent2)
toggle(lobbyCard, "ค่าที่ 4 ของคำขอเปิดห้อง", "ผลสแกนเป็นเปิด • ยังไม่ยืนยันว่าคืออะไร", Settings.LobbyFlag, 6, function(v) Settings.LobbyFlag = v; saveSettings() end)

-- เดินไปจุดที่กำหนด (เดินจริงด้วยระบบหาเส้นทางของ Roblox ไม่ใช่วาร์ป)
local function walkTo(target, timeout)
    local char = player.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not (hum and root) then return false end
    local deadline = os.clock() + (timeout or 30)
    local path = PathfindingService:CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = true })
    local ok = pcall(function() path:ComputeAsync(root.Position, target) end)
    local points = (ok and path.Status == Enum.PathStatus.Success) and path:GetWaypoints() or {}
    if #points == 0 then points = { { Position = target, Action = Enum.PathWaypointAction.Walk } } end
    for _, wp in ipairs(points) do
        if os.clock() > deadline then break end
        if wp.Action == Enum.PathWaypointAction.Jump then hum.Jump = true end
        hum:MoveTo(wp.Position)
        local t0 = os.clock()
        while (root.Position - wp.Position).Magnitude > 3 and os.clock() - t0 < 4 and os.clock() < deadline do task.wait(0.1) end
    end
    return (root.Position - target).Magnitude < 8
end
-- จุดเครื่องเลือกด่าน: จำเองทุกครั้งที่จอเลือกด่านของเกมเด้งขึ้น (เดินไปเองตามปกติ)
if Settings.ConsolePos[1] and #Settings.ConsoleSpots == 0 then table.insert(Settings.ConsoleSpots, Settings.ConsolePos) end
local function myRoot() return player.Character and player.Character:FindFirstChild("HumanoidRootPart") end
local function rememberSpot(pos)
    for _, sp in ipairs(Settings.ConsoleSpots) do
        if (tableToV3(sp) - pos).Magnitude < 12 then return false end
    end
    if #Settings.ConsoleSpots >= 5 then return false end
    table.insert(Settings.ConsoleSpots, v3ToTable(pos)); saveSettings()
    return true
end
local function spotTaken(pos)
    for _, pl in ipairs(Players:GetPlayers()) do
        if pl ~= player then
            local r = pl.Character and pl.Character:FindFirstChild("HumanoidRootPart")
            if r and Vector2.new(r.Position.X - pos.X, r.Position.Z - pos.Z).Magnitude < 5.5 then return true end
        end
    end
    return false
end
-- เครื่องเลือกด่าน 5 จุด = แท่นเหยียบ Workspace.Teleporters.Teleporter1-5.TeleportPart (จากผลสแกน)
-- หาตำแหน่งจากแผนที่จริงทุกครั้ง ถ้าหาไม่เจอใช้ตำแหน่งที่สแกนไว้
local KNOWN_PADS = {
    Vector3.new(1164.5, -263.7, 440.5), Vector3.new(1178.0, -263.7, 443.7), Vector3.new(1191.8, -263.7, 444.2),
    Vector3.new(1205.5, -263.7, 442.2), Vector3.new(1218.6, -263.7, 437.8),
}
local function consolePads()
    local list = {}
    local tps = workspace:FindFirstChild("Teleporters")
    if tps then
        for _, t in ipairs(tps:GetChildren()) do
            local pad = t:FindFirstChild("TeleportPart")
            if pad and pad:IsA("BasePart") then table.insert(list, pad.Position + Vector3.new(0, 3, 0)) end
        end
    end
    if #list == 0 then
        for _, v in ipairs(KNOWN_PADS) do table.insert(list, v + Vector3.new(0, 3, 0)) end
    end
    return list
end
local function nearConsole()
    local root = myRoot()
    if not root then return true end
    local mc = guiPath("Frames", "MatchConsole")
    if mc and mc.Visible then return true end
    for _, pos in ipairs(consolePads()) do
        if Vector2.new(root.Position.X - pos.X, root.Position.Z - pos.Z).Magnitude < 4.5 then return true end
    end
    return false
end
-- เลือกแท่นที่ว่าง (ไม่มีคนอื่นยืน) ที่ใกล้ที่สุด
local function pickSpot()
    local root = myRoot()
    if not root then return nil end
    local best, bestD
    for _, pos in ipairs(consolePads()) do
        if not spotTaken(pos) then
            local d = (root.Position - pos).Magnitude
            if not bestD or d < bestD then best, bestD = pos, d end
        end
    end
    return best
end

local lastMapLabel -- ปุ่มด่านที่กดล่าสุดในจอเลือกด่าน (ใช้จับคู่ชื่อบนปุ่มกับชื่อในระบบ)
local openRoomBusy = false

-- ปุ่มด่านในจอเลือกด่านของเกม: Frames.MatchConsole.Body.Main.Box.Maps.RowN (ข้อความ เช่น D-716, A-212)
local function consoleBox() return guiPath("Frames", "MatchConsole", "Body", "Main", "Box") end
local function rowLabel(b)
    local t = b:IsA("TextButton") and b.Text or ""
    if t == "" then local l = b:FindFirstChildWhichIsA("TextLabel", true); t = l and l.Text or "" end
    return t
end
local function mapRows()
    local list, box = {}, consoleBox()
    local maps = box and box:FindFirstChild("Maps")
    if maps then
        for _, b in ipairs(maps:GetDescendants()) do
            if b:IsA("GuiButton") then
                local t = rowLabel(b)
                if t ~= "" then table.insert(list, { label = t, button = b }) end
            end
        end
    end
    return list
end
local canClickUI = typeof(firesignal) == "function" or typeof(getconnections) == "function"

local function openRoom(mapId, mode)
    if not MatchRemote then toast("ไม่พบ Remotes.Match", Theme.Red); return false end
    if not inLobby() then toast("ต้องอยู่ใน Lobby ก่อน", Theme.Yellow); return false end
    if openRoomBusy then return false end
    openRoomBusy = true
    mapId, mode = mapId or Settings.LobbyMap, mode or Settings.LobbyMode
    -- ยังไม่ได้ยืนที่เครื่องเลือกด่าน → เดินไปก่อน
    local spot = (not nearConsole()) and pickSpot() or nil
    if not nearConsole() and not spot then
        setStatus("❌ เครื่องเลือกด่านทุกจุดมีคนยืนอยู่ • รอสักครู่แล้วกดใหม่")
        toast("เครื่องเลือกด่านไม่ว่าง", Theme.Yellow)
        openRoomBusy = false
        return false
    end
    if spot and Settings.WarpToConsole then
        local root = myRoot()
        if root then
            setStatus("วาร์ปไปเครื่องเลือกด่าน (จุดที่ว่าง)...")
            root.CFrame = CFrame.new(spot + Vector3.new(0, 1, 0))
            task.wait(0.25)
        end
    end
    if spot and not nearConsole() then
        setStatus("กำลังเดินไปเครื่องเลือกด่าน (จุดที่ว่าง)...")
        if not walkTo(spot, 30) then
            setStatus("❌ เดินไปเครื่องเลือกด่านไม่ถึง • ลองเดินไปเองแล้วกดเปิดห้องอีกครั้ง")
            toast("เดินไปไม่ถึงเครื่องเลือกด่าน", Theme.Red)
            openRoomBusy = false
            return false
        end
        task.wait(0.5) -- รอจอเลือกด่านของเกมเด้งขึ้น
    end
    -- วิธีที่ 1: กดปุ่มในจอเลือกด่านของเกมแทนผู้เล่น (ใช้ได้ทุกด่าน แม้ยังไม่รู้ชื่อในระบบ)
    local ok, viaUI = false, false
    if canClickUI then
        local mc = guiPath("Frames", "MatchConsole")
        for _ = 1, 10 do if mc and mc.Visible then break end; task.wait(0.5); mc = guiPath("Frames", "MatchConsole") end
        local box = consoleBox()
        if mc and mc.Visible and box then
            local want, matched = mapLabel(mapId), false
            for _ = 1, 6 do -- ปุ่มด่านอาจยังสร้างไม่เสร็จ: รอสักครู่
                for _, r in ipairs(mapRows()) do
                    if r.label == want then lastMapLabel = r.label; clickButton(r.button); matched = true; task.wait(0.3); break end
                end
                if matched then break end
                task.wait(0.5)
            end
            if not matched then
                -- ไม่เจอปุ่มด่านที่ต้องการ: ห้ามกด OPEN PORTAL (จะได้ด่านที่เลือกค้างไว้ ผิดด่าน)
                box = nil
                setStatus("❌ ไม่เจอปุ่มด่าน " .. want .. " ในจอเลือกด่าน")
            end
        end
        if mc and mc.Visible and box then
            local modeBtn = box:FindFirstChild("Mode") and box.Mode:FindFirstChild(mode)
            if modeBtn then clickButton(modeBtn); task.wait(0.3) end
            local sizeBtn = box:FindFirstChild("Sizes") and box.Sizes:FindFirstChild("Size" .. Settings.LobbySize)
            if sizeBtn then clickButton(sizeBtn); task.wait(0.3) end
            local fire = guiPath("Frames", "MatchConsole", "Body", "Main", "Fire")
            if fire and clickButton(fire) then ok, viaUI = true, true end
        end
    end
    -- วิธีที่ 2: ส่งคำสั่งเปิดห้องตรงๆ (ต้องรู้ชื่อด่านในระบบ)
    if not viaUI then
        if mapId:sub(1, 6) == "label:" then
            setStatus("❌ ด่าน " .. mapLabel(mapId) .. " ต้องเปิดผ่านจอเลือกด่าน • ยืนบนแท่นให้จอเด้งก่อน")
            toast("ยังเปิดด่านนี้ตรงๆ ไม่ได้ • ยืนบนแท่นเครื่องเลือกด่านก่อน", Theme.Yellow)
            openRoomBusy = false
            return false
        end
        ok = pcall(function() MatchRemote:FireServer("Choose", mapId, Settings.LobbySize, Settings.LobbyFlag, mode) end)
    end
    openRoomBusy = false
    if ok then
        Settings.PendingMap, Settings.PendingDone, Settings.PendingAt = mapId, false, os.time()
        saveSettings()
        setStatus("ส่งคำสั่งเปิดห้อง " .. mapLabel(mapId) .. " แล้ว กำลังตรวจว่าเกมรับไหม...")
        -- ตรวจว่าเกมรับคำสั่งจริงไหม: ถ้ารับ แถบปาร์ตี้ (ปุ่ม LEAVE) จะขึ้นบนจอ
        task.spawn(function()
            for _ = 1, 8 do
                task.wait(0.5)
                local party = guiPath("HUD", "Party")
                if party and party.Visible then
                    setStatus("✅ เปิดห้อง " .. mapLabel(mapId) .. " แล้ว • รอเข้าด่าน")
                    toast("เปิดห้องสำเร็จ • " .. Settings.LobbySize .. " คน", Theme.Green)
                    return
                end
            end
            setStatus("❌ เกมไม่รับคำสั่งเปิดห้อง • เดินไปยืนที่เครื่องเลือกด่าน (จอเลือกด่านเด้งขึ้น) แล้วกดอีกครั้ง")
            toast("เกมไม่รับคำสั่ง • ลองยืนที่เครื่องเลือกด่านก่อน", Theme.Red)
        end)
    end
    return ok
end
local function teleportLobby()
    toast("กำลังกลับ Lobby...", Theme.Accent)
    pcall(function() TeleportService:Teleport(LOBBY_PLACE, player) end)
end

local lbBtns = hrow(lobbyCard, 7, 32)
local function halfBtn(parent, txt, color, order, cb)
    local b = button(parent, txt, color, order, cb)
    b.Size = UDim2.new(0.5, -3, 1, 0)
    return b
end
halfBtn(lbBtns, "🚪 เปิดห้อง", Theme.Green, 1, function() task.spawn(openRoom) end)
halfBtn(lbBtns, "↩ ออกจากห้อง", Theme.CardHi, 2, function()
    if MatchRemote then pcall(function() MatchRemote:FireServer("Leave") end); toast("ออกจากห้องแล้ว", Theme.Yellow) end
end)
toggle(lobbyCard, "🚪 เข้าห้องอัตโนมัติ", "อยู่ใน Lobby เมื่อไร เปิดห้องตามที่ตั้งไว้ให้เองทันที ไม่ต้องกดปุ่ม (คิว Play ทำงาน = ใช้ด่านตามคิว)", Settings.AutoJoin, 0, function(v)
    Settings.AutoJoin = v; saveSettings()
    toast(v and "เปิดเข้าห้องอัตโนมัติแล้ว" or "ปิดเข้าห้องอัตโนมัติแล้ว", v and Theme.Green or Theme.Sub)
end)
local function renderSpots() end -- (ซ่อนแล้ว: จำจุดเงียบๆ เบื้องหลัง)
-- จำเอง: ทุกครั้งที่จอเลือกด่านของเกมเด้งขึ้น จำตำแหน่งที่ยืนอยู่
task.spawn(function()
    local mc
    for _ = 1, 40 do mc = guiPath("Frames", "MatchConsole"); if mc then break end; task.wait(0.5) end
    if not mc then return end
    mc:GetPropertyChangedSignal("Visible"):Connect(function()
        if mc.Visible and not openRoomBusy then
            local root = myRoot()
            if root and rememberSpot(root.Position) then
                renderSpots()
            end
        end
    end)
end)
toggle(lobbyCard, "⚡ วาร์ปไปแทนการเดิน", "เร็วกว่าเดิน แต่เสี่ยงโดนระบบกันโกงจับมากกว่า • ปิด = เดินไปเอง", Settings.WarpToConsole, 10, function(v)
    Settings.WarpToConsole = v; saveSettings()
end)
label(lobbyCard, "เปิดห้องแล้วจะพาไปเครื่องเลือกด่านที่ว่างใกล้สุดให้เอง จุดไหนมีคนยืนจะข้ามไป", 10, Theme.Sub, false, 11)

do -- (จำกัดตัวแปร local ไม่ให้เกิน 200 ตามข้อจำกัดของ Luau)
local diffCard = card(pMain, 3, "ระดับความยาก", "โหวตให้เองเมื่อเข้าแมตช์ ใช้กับทุกด่าน • \"เลือกเอง\" = สคริปต์ไม่โหวต ให้ผู้เล่นกดเลือกในเกมเอง")
segmented(diffCard, 1, DIFFS, DIFF_TH, function() return Settings.Difficulty end, function(v)
    Settings.Difficulty = v; saveSettings()
    if v ~= "" and inMatch() and R.Difficulty then pcall(function() R.Difficulty:FireServer(v) end); toast("โหวต " .. v .. " แล้ว", Theme.Accent2) end
end, Theme.Accent2)
label(diffCard, "เลือกให้เองทุกแมตช์ • หาด่าน/มาโคร Config เจอก่อน แล้วเลือกหลังจากนั้น 5 วิ (ให้มาโครพร้อมวาง) • กดซ้ำจนหน้าโหวตหายไป", 10, Theme.Sub, false, 2)

local endCard = card(pMain, 4, "เมื่อเล่นจบ", "หลังมาโครเล่นครบทุกขั้น • ถ้าคิว Play ทำงานอยู่ คิวจะเป็นคนเลือกด่านต่อไปแทน")
segmented(endCard, 1, { "Lobby", "Replay", "None" }, { Lobby = "⌂ กลับ Lobby", Replay = "↻ เล่นอีกครั้ง", None = "ไม่ทำอะไร" },
    function() return Settings.EndAction end, function(v)
        Settings.EndAction = v
        if v ~= "Replay" then Settings.ReplayActive, Settings.ReplayPending = false, false end
        saveSettings()
    end)
stepper(endCard, 2, "รอก่อนทำต่อ (วินาที)", function() return Settings.ReturnDelay end, function(v) Settings.ReturnDelay = v; saveSettings() end, 1, 15)
label(endCard, "เล่นอีกครั้ง = หาปุ่ม Replay / Play Again บนจอแล้วกดให้ ถ้าไม่เจอปุ่ม จะกลับ Lobby แล้วเปิดด่านเดิมแทน", 10, Theme.Sub, false, 3)

local speedCard = card(pMain, 5, "ความเร็วเกม", "ตั้งให้เองหลังมาโครวางตัวแล้ว (วางให้ครบก่อน = หลังวางครบ) • ไม่มีมาโคร = หลังเลือกความยาก • \"เลือกเอง\" = สคริปต์ไม่ปรับ")
segmented(speedCard, 1, { 0, 1, 1.5, 2 }, { [0] = "เลือกเอง", [1] = "1x", [1.5] = "1.5x", [2] = "2x" }, function() return Settings.GameSpeed end, function(v)
    Settings.GameSpeed = v; saveSettings()
    if v > 0 and inMatch() and R.Speed then pcall(function() R.Speed:FireServer(v) end); toast("ความเร็ว " .. v .. "x", Theme.Accent) end
end)

end
----------------------------------------------------------------------
-- MACRO: บันทึก / เลือก / ลบ / ทดสอบ / แก้ขั้นตอน
----------------------------------------------------------------------
local recCard = card(pMacro, 1, "บันทึกมาโครใหม่", "เข้าแมตช์ → ตั้งชื่อ → กดบันทึกตอนเริ่มเล่น → เล่นตามปกติ → กดหยุด")
local nameBox = textbox(recCard, "ตั้งชื่อ เช่น D716-easy", 1)
local recordBtn

local selCard = card(pMacro, 2, "มาโครของฉัน")
local selRow = hrow(selCard, 1, 32)
local selectBtn = new("TextButton", { Size = UDim2.new(1, -76, 1, 0), BackgroundColor3 = Theme.Field, AutoButtonColor = false, Text = "", Font = Enum.Font.GothamMedium,
    TextSize = 12, TextColor3 = Theme.Text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, LayoutOrder = 1, Parent = selRow }, { corner(8), stroke() })
local refreshBtn = new("TextButton", { Size = UDim2.new(0, 32, 1, 0), BackgroundColor3 = Theme.CardHi, Text = "⟳", Font = Enum.Font.GothamBold, TextSize = 15, TextColor3 = Theme.Text, LayoutOrder = 2, Parent = selRow }, { corner(8) })
local delBtn = new("TextButton", { Size = UDim2.new(0, 32, 1, 0), BackgroundColor3 = Theme.CardHi, Text = "🗑", Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = Theme.Red, LayoutOrder = 3, Parent = selRow }, { corner(8) })
local dropdown = new("ScrollingFrame", { Size = UDim2.new(1, 0, 0, 0), BackgroundColor3 = Theme.Field, BorderSizePixel = 0, ScrollBarThickness = 3,
    AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Visible = false, LayoutOrder = 2, Parent = selCard }, { corner(8), stroke(), pad(4), vlist(3) })

refreshMacroSelect = function()
    selectBtn.Text = "  " .. (State.Name ~= "" and ("📁 " .. State.Name .. "  (" .. #State.Macro .. " ขั้น)") or "เลือกมาโคร") .. "  ▸"
end
local function closeDropdown() dropdown.Visible = false; dropdown.Size = UDim2.new(1, 0, 0, 0) end
local function openDropdown()
    for _, c in ipairs(dropdown:GetChildren()) do if c:IsA("TextButton") or c:IsA("TextLabel") then c:Destroy() end end
    local names = listMacros()
    if #names == 0 then
        new("TextLabel", { Size = UDim2.new(1, 0, 0, 24), BackgroundTransparency = 1, Text = "ยังไม่มีมาโครที่เซฟไว้", Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = Theme.Sub, Parent = dropdown })
    end
    for i, n in ipairs(names) do
        local b = new("TextButton", { Size = UDim2.new(1, 0, 0, 26), BackgroundColor3 = n == State.Name and Theme.CardHi or Theme.Field, Text = "  " .. n,
            Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = Theme.Text, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = i, Parent = dropdown }, { corner(6) })
        b.MouseButton1Click:Connect(function()
            if loadMacro(n) then toast("โหลด " .. n .. " แล้ว", Theme.Green) else toast("เปิดไฟล์ไม่ได้", Theme.Red) end
            closeDropdown(); refreshMacroSelect(); refreshSteps()
        end)
    end
    dropdown.Visible = true
    dropdown.Size = UDim2.new(1, 0, 0, math.min(130, math.max(1, #names) * 29 + 8))
end
selectBtn.MouseButton1Click:Connect(function()
    if State.Recording or State.Playing then return end
    if dropdown.Visible then closeDropdown() else openDropdown() end
end)
refreshBtn.MouseButton1Click:Connect(function() if dropdown.Visible then openDropdown() end; refreshConfig(); toast("รีเฟรชแล้ว", Theme.Accent) end)
local confirmDel = false
delBtn.MouseButton1Click:Connect(function()
    if State.Name == "" or State.Playing or State.Recording then return end
    if typeof(delfile) ~= "function" then toast("executor นี้ลบไฟล์ไม่ได้", Theme.Red); return end
    if not confirmDel then
        confirmDel = true; toast("กด 🗑 อีกครั้งเพื่อยืนยันลบ " .. State.Name, Theme.Yellow)
        task.delay(3, function() confirmDel = false end); return
    end
    confirmDel = false
    local n = State.Name
    if deleteMacro(n) then
        State.Macro, State.Name = {}, ""
        toast("ลบ " .. n .. " แล้ว", Theme.Red)
        refreshMacroSelect(); refreshSteps(); closeDropdown(); refreshConfig()
    end
end)

local testCard = card(pMacro, 3, "เล่นทดสอบ", "เล่นมาโครที่เลือกในแมตช์นี้ทันที (ไม่เกี่ยวกับคิว Play)")
label(testCard, "วิธีเล่น", 11, Theme.Sub, false, 1)
segmented(testCard, 2, { "Hybrid", "Time", "Money" }, MODE_TH, function() return Settings.Mode end, function(v) Settings.Mode = v; saveSettings() end)
local playBtn
toggle(testCard, "เล่นมาโครที่เลือกไว้ ในด่านที่ยังไม่ตั้ง Config", "ด่านที่ตั้ง Config แล้ว ใช้มาโครของด่านนั้นเสมอ", Settings.AutoPlay, 6, function(v) Settings.AutoPlay = v; saveSettings() end)

do -- (จำกัดตัวแปร local ไม่ให้เกิน 200 ตามข้อจำกัดของ Luau)
local nearCard = card(pMacro, 4, "📍 วางจุดใกล้เคียง", "เปิดแล้วไม่ใช้จุดเดิม: ถึงเวลาวางจุดว่างรอบๆ จุดเดิมทันที ไล่จากใกล้ไปไกล (ใช้ได้ทุกตัวละคร)")
toggle(nearCard, "เปิดใช้งาน", nil, Settings.NearbyFallback, 1, function(v) Settings.NearbyFallback = v; saveSettings() end)
stepper(nearCard, 2, "ระยะห่างสูงสุด 3-15 (แนะนำ 5)", function() return Settings.NearbyRadius end, function(v) Settings.NearbyRadius = v; saveSettings() end, 3, 15)

local fastCard = card(pMacro, 5, "⚡ อัปเร็วขึ้น", "ใช้ตอนเปลี่ยนตัวละครแล้วราคาไม่เท่าเดิม: อัปก่อนเวลาที่บันทึกไว้ และอัปทันทีที่เงินพอ ไม่รอราคาเดิม")
toggle(fastCard, "เปิดใช้งาน", nil, Settings.FastUpgrade, 1, function(v) Settings.FastUpgrade = v; saveSettings() end)
stepper(fastCard, 2, "อัปก่อนเวลาเดิม (วินาที)", function() return Settings.EarlySec end, function(v) Settings.EarlySec = v; saveSettings() end, 0, 5)
stepper(fastCard, 3, "หน่วงหลังอัปสำเร็จ (วินาที)", function() return Settings.UpDelay end, function(v) Settings.UpDelay = v; saveSettings() end, 0, 5)
segmented(nearCard, 3, { "Mix", "Far", "Near" }, { Mix = "กระจายสลับ", Far = "ไกลก่อน", Near = "ใกล้ก่อน" }, function() return Settings.NearbyOrder end, function(v)
    Settings.NearbyOrder = v; saveSettings()
end)
toggle(fastCard, "🚀 วางให้ครบก่อน", "วางทุกตัวทันทีที่เงินพอ ไม่รอเวลาที่อัดไว้ แล้วค่อยอัป/ขั้นอื่นตามเวลา", Settings.PlaceFirst, 6, function(v) Settings.PlaceFirst = v; saveSettings() end)
segmented(fastCard, 7, { "Record", "Afford", "Random" }, { Record = "ตามลำดับที่อัด", Afford = "ตัวถูกก่อน", Random = "สุ่มลำดับ" }, function() return Settings.PlaceOrder end, function(v)
    Settings.PlaceOrder = v; saveSettings()
end)
toggle(fastCard, "🔁 อัปทุกตัวอัตโนมัติ", "ไม่รอลำดับในมาโคร: ตัวไหนเงินพออัปตัวนั้นเลย (หยุดชั่วคราวตอนมาโครรอวาง/อัปตามลำดับ)", Settings.AutoUpgrade, 4, function(v)
    Settings.AutoUpgrade = v; saveSettings()
end)
segmented(fastCard, 5, { "Focus", "Afford", "Cycle" }, { Focus = "สุ่มลำดับ ตัวละครั้ง", Afford = "ตัวถูกก่อน", Cycle = "วนทีละตัว" }, function() return Settings.AutoUpOrder end, function(v)
    Settings.AutoUpOrder = v; saveSettings()
end, Theme.Accent2)

end
local swapCard = card(pMacro, 6, "เปลี่ยนตัวละครในมาโคร", "เปลี่ยนชื่อยูนิตทุกขั้น วาง/อัป/ขาย แล้วเซฟ • พิมพ์ชื่อให้ตรงกับในเกม")
local unitsText = label(swapCard, "ตัวในมาโคร: -", 10, Theme.Sub, false, 1)
local fromBox = textbox(swapCard, "ชื่อตัวเดิม", 2)
local toBox = textbox(swapCard, "ชื่อตัวใหม่", 3)
button(swapCard, "🔁  เปลี่ยนแล้วเซฟ", Theme.Accent2, 4, function()
    if State.Playing or State.Recording then toast("หยุดก่อนแก้มาโคร", Theme.Yellow); return end
    local from = (fromBox.Text:gsub("^%s+", ""):gsub("%s+$", ""))
    local to = (toBox.Text:gsub("^%s+", ""):gsub("%s+$", ""))
    if from == "" or to == "" then toast("ใส่ชื่อให้ครบ", Theme.Yellow); return end
    local n = 0
    for _, s in ipairs(State.Macro) do if s.Unit == from then s.Unit = to; n += 1 end end
    if n == 0 then toast("ไม่พบ " .. from .. " ในมาโคร", Theme.Red); return end
    saveMacro(); toast("เปลี่ยน " .. n .. " ขั้น: " .. from .. " → " .. to, Theme.Green); refreshSteps()
end)

local stepsCard = card(pMacro, 7, "ขั้นตอนในมาโคร", "กด × ลบขั้นที่ไม่ต้องการ แล้วกดเซฟ")
button(stepsCard, "💾  เซฟการแก้ไข", Theme.Accent, 1, function()
    if State.Name == "" then toast("ยังไม่ได้เลือกมาโคร", Theme.Yellow); return end
    if saveMacro() then toast("เซฟ " .. State.Name .. " แล้ว", Theme.Green) else toast("เซฟไม่ได้", Theme.Red) end
end)
local stepsList = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 2, Parent = stepsCard }, { vlist(4) })

refreshSteps = function()
    local seen, names = {}, {}
    for _, s in ipairs(State.Macro) do if s.Unit and not seen[s.Unit] then seen[s.Unit] = true; table.insert(names, s.Unit) end end
    unitsText.Text = "ตัวในมาโคร: " .. (#names > 0 and table.concat(names, ", ") or "-")
    for _, c in ipairs(stepsList:GetChildren()) do if c:IsA("Frame") then c:Destroy() end end
    local colors = { Place = Theme.Green, Upgrade = Theme.Accent, Sell = Theme.Red, Skip = Theme.Yellow, Speed = Theme.Accent2, Difficulty = Theme.Sub }
    for i, s in ipairs(State.Macro) do
        local active = State.Playing and i == State.StepIndex
        local f = new("Frame", { Size = UDim2.new(1, 0, 0, 26), BackgroundColor3 = active and Theme.CardHi or Theme.Field, LayoutOrder = i, Parent = stepsList }, { corner(6) })
        new("Frame", { Size = UDim2.new(0, 3, 1, -10), Position = UDim2.new(0, 5, 0, 5), BackgroundColor3 = colors[s.Action] or Theme.Sub, Parent = f }, { corner(2) })
        new("TextLabel", { Size = UDim2.new(1, -44, 1, 0), Position = UDim2.new(0, 14, 0, 0), BackgroundTransparency = 1, Text = stepText(i, s), Font = Enum.Font.Gotham,
            TextSize = 11, TextColor3 = Theme.Text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Parent = f })
        local x = new("TextButton", { Size = UDim2.new(0, 22, 0, 20), Position = UDim2.new(1, -25, 0.5, -10), BackgroundColor3 = Theme.Card, Text = "×",
            Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = Theme.Red, Parent = f }, { corner(5) })
        x.MouseButton1Click:Connect(function()
            if State.Playing or State.Recording then toast("หยุดก่อนแก้ขั้นตอน", Theme.Yellow); return end
            table.remove(State.Macro, i); refreshSteps()
        end)
    end
end

----------------------------------------------------------------------
-- บันทึก (ดักคำสั่งของเกม)
----------------------------------------------------------------------
local function addStep(step)
    step.Time = os.clock() - State.RecordStart
    table.insert(State.Macro, step)
    if State.Name ~= "" then saveMacro() end -- เซฟทุกขั้น กันข้อมูลหายถ้าเกมเด้งออก
end

local function stopRecording(reason)
    if not State.Recording then return end
    State.Recording = false
    recordBtn.Text = "●  เริ่มบันทึก"
    if saveMacro() then
        Settings.LastMacro = State.Name; saveSettings()
        toast((reason and (reason .. " • ") or "") .. "เซฟ " .. State.Name .. " (" .. #State.Macro .. " ขั้น)", Theme.Green)
        setStatus("บันทึกเสร็จ: " .. State.Name .. (reason and (" (" .. reason .. ")") or ""))
        if reason and Settings.NotifyMatch then sendWebhook("บันทึกมาโครเสร็จ 💾", "**" .. State.Name .. "** • " .. #State.Macro .. " ขั้น • " .. reason, 4646020) end
    else
        toast("บันทึกแล้วแต่เซฟไฟล์ไม่ได้", Theme.Yellow)
    end
    refreshMacroSelect(); refreshSteps(); refreshConfig(); setPill()
end

recordBtn = button(recCard, "●  เริ่มบันทึก", Theme.Red, 2, function()
    if State.Playing then toast("หยุดเล่นก่อน", Theme.Yellow); return end
    if not State.Recording then
        if typeof(hookmetamethod) ~= "function" then toast("executor นี้บันทึกไม่ได้", Theme.Red); return end
        if not inMatch() then toast("บันทึกได้เฉพาะในแมตช์", Theme.Yellow); return end
        local n = (nameBox.Text:gsub('[\\/:%*%?"<>|]', ""):gsub("^%s+", ""):gsub("%s+$", ""))
        if n == "" then toast("ตั้งชื่อมาโครก่อน", Theme.Yellow); return end
        State.Macro, State.Name, State.RecordStart, State.Recording = {}, n, os.clock(), true
        recordBtn.Text = "■  หยุดบันทึกและเซฟ"
        setStatus("กำลังบันทึก " .. n .. " • เล่นตามปกติได้เลย")
        toast("เริ่มบันทึก " .. n, Theme.Red)
    else
        stopRecording(nil)
        return
    end
    setPill()
end)

-- จบบันทึกเองเมื่อแมตช์จบ (ชนะ/แพ้) : ดู 3 อย่าง
-- 1) ข้อความ Victory / Defeat / Game Over ขึ้นบนจอ (ไม่นับข้อความในหน้าเควส)
local END_WORDS = { "victory", "defeat", "game over", "you win", "you lose", "you won", "you lost", "mission complete" }
local function isEndText(lbl)
    if not (lbl:IsA("TextLabel") or lbl:IsA("TextButton")) then return false end
    local full = lbl:GetFullName()
    if full:find("Quest") or full:find("MacroStudio") then return false end
    local t = (lbl.Text or ""):lower()
    if #t > 40 then return false end
    for _, w in ipairs(END_WORDS) do if t:find(w, 1, true) then return true end end
    return false
end
local function visibleOnScreen(o)
    local cur = o
    while cur and cur:IsA("GuiObject") do
        if not cur.Visible then return false end
        cur = cur.Parent
    end
    return not (cur and cur:IsA("ScreenGui") and not cur.Enabled)
end
-- หน้าสรุปผลจบแมตช์ขึ้นจริงไหม (เช็กทั้งกรอบนอก กรอบ Panel และ ScreenGui ไม่ใช่แค่ Visible ของกรอบเดียว)
State.ResultsOpen = function()
    local r = guiPath("HUD", "Results")
    if not (r and visibleOnScreen(r)) then return false end
    local panel = r:FindFirstChild("Panel")
    if panel and panel:IsA("GuiObject") and not panel.Visible then return false end
    return true
end
task.spawn(function()
    local pg = player:WaitForChild("PlayerGui", 10)
    if not pg then return end
    pg.DescendantAdded:Connect(function(d)
        if State.Recording then
            task.wait(0.3)
            if State.Recording and isEndText(d) and visibleOnScreen(d) then stopRecording("แมตช์จบ (" .. d.Text .. ")") end
        end
    end)
    while gui.Parent do
        task.wait(1)
        if State.Recording then
            for _, d in ipairs(pg:GetDescendants()) do
                if isEndText(d) and visibleOnScreen(d) then stopRecording("แมตช์จบ (" .. d.Text .. ")"); break end
            end
        end
    end
end)
-- 1.5) หน้าจอสรุปผล HUD.Results ขึ้น (ยืนยันจากผลสแกนว่าขึ้นตอนจบเกม)
task.spawn(function()
    while gui.Parent do
        task.wait(0.5)
        local results = guiPath("HUD", "Results")
        if State.ResultsOpen() then
            if State.Recording then stopRecording("แมตช์จบ (หน้าสรุปผลขึ้น)") end
        end
    end
end)
-- 2) ยูนิตของเราหายหมด (เกมเคลียร์ด่าน) นานเกิน 3 วิ
task.spawn(function()
    local hadTowers, emptySince = false, nil
    while gui.Parent do
        task.wait(0.5)
        if State.Recording then
            local folder, p, n = workspace:FindFirstChild("Towers"), myPrefix(), 0
            if folder then for _, m in ipairs(folder:GetChildren()) do if m.Name:sub(1, #p) == p then n += 1 end end end
            if n > 0 then hadTowers, emptySince = true, nil
            elseif hadTowers then
                emptySince = emptySince or os.clock()
                if os.clock() - emptySince > 3 then stopRecording("ยูนิตถูกเคลียร์ (แมตช์จบ)"); hadTowers = false end
            end
        else
            hadTowers, emptySince = false, nil
        end
    end
end)
-- ย้ายเซิร์ฟ (Play Again / Lobby / คิว) → ฝากให้ Delta เปิดสคริปต์นี้ต่อในเซิร์ฟใหม่
do
    local qot = (typeof(queue_on_teleport) == "function" and queue_on_teleport)
        or (typeof(queueonteleport) == "function" and queueonteleport)
        or (syn and syn.queue_on_teleport)
    local queued = false
    player.OnTeleport:Connect(function(state)
        if (state == Enum.TeleportState.Started or state == Enum.TeleportState.InProgress) and (Settings.PlayEnabled or Settings.ReplayActive or Settings.ReplayPending or Settings.AutoJoin) then
            Settings.ResumeUntil = os.time() + 300; saveSettings() -- ย้ายเซิร์ฟเพราะระบบอัตโนมัติ → เซิร์ฟใหม่ทำงานต่อ
        end
        if queued or not Settings.ReopenOnTeleport or not qot then return end
        if state == Enum.TeleportState.Started or state == Enum.TeleportState.InProgress then
            queued = true
            pcall(qot, 'loadstring(game:HttpGet("' .. SCRIPT_URL .. '"))()')
        end
    end)
end
-- 3) กำลังย้ายเซิร์ฟ (กลับ Lobby)
player.OnTeleport:Connect(function() if State.Recording then stopRecording("ย้ายเซิร์ฟ") end end)

local function onCall(remote, args)
    local cashBefore = getCash()
    if remote == R.Place then
        task.wait(0.4)
        if typeof(args[2]) ~= "Vector3" then return end
        addStep({ Action = "Place", Unit = args[1], Pos = v3ToTable(args[2]), Rot = args[3] or 0, Cost = math.max(0, cashBefore - getCash()) })
    elseif remote == R.Upgrade or remote == R.Sell then
        local model = args[1]
        if typeof(model) ~= "Instance" then return end
        local ok, piv = pcall(function() return model:GetPivot().Position end)
        if not ok then return end
        if remote == R.Upgrade then
            task.wait(0.4)
            addStep({ Action = "Upgrade", Unit = unitNameOf(model), Pos = v3ToTable(piv), Cost = math.max(0, cashBefore - getCash()) })
        else
            addStep({ Action = "Sell", Unit = unitNameOf(model), Pos = v3ToTable(piv), Cost = 0 })
        end
    elseif remote == R.Skip then
        if args[1] == true then addStep({ Action = "Skip", Cost = 0 }) end
    elseif remote == R.Speed then
        addStep({ Action = "Speed", Value = args[1], Cost = 0 })
    elseif remote == R.Difficulty then
        addStep({ Action = "Difficulty", Value = args[1], Cost = 0 })
    else
        return
    end
    local last = State.Macro[#State.Macro]
    if last then setStatus("บันทึก: " .. stepText(#State.Macro, last)) end
    refreshSteps()
end

-- จำชื่อด่าน: ปุ่มด่านที่กดล่าสุด + คำขอ Choose ตอนกด OPEN PORTAL
local function onMatchCall(args)
    if args[1] ~= "Choose" or type(args[2]) ~= "string" then return end
    local id = args[2]
    Settings.PendingMap, Settings.PendingDone, Settings.PendingAt = id, false, os.time()
    if lastMapLabel and Settings.MapNames[id] ~= lastMapLabel then
        Settings.MapNames[id] = lastMapLabel
        -- ย้ายค่าที่ตั้งไว้กับชื่อชั่วคราว "label:<ชื่อบนปุ่ม>" มาไว้ที่ชื่อจริงในระบบ
        local tmp = "label:" .. lastMapLabel
        if Settings.MapNames[tmp] then
            Settings.MapNames[tmp] = nil
            if Settings.MapConfig[tmp] then Settings.MapConfig[id] = Settings.MapConfig[tmp]; Settings.MapConfig[tmp] = nil end
            for i, v in ipairs(Settings.Playlist) do if v == tmp then Settings.Playlist[i] = id end end
            if Settings.LobbyMap == tmp then Settings.LobbyMap = id end
        end
        toast("จำด่าน: " .. lastMapLabel .. " = " .. id, Theme.Accent2)
        task.defer(function() mapCycler.Render(); refreshConfig(); refreshPlaylist() end)
    elseif not Settings.MapNames[id] then
        Settings.MapNames[id] = id
    end
    saveSettings()
end
task.spawn(function()
    local maps
    for _ = 1, 20 do
        maps = guiPath("Frames", "MatchConsole", "Body", "Main", "Box", "Maps")
        if maps then break end
        task.wait(0.5)
    end
    if not maps then return end
    local function watch(b)
        if b:IsA("GuiButton") then
            b.Activated:Connect(function()
                local t = b:IsA("TextButton") and b.Text or ""
                if t == "" then local l = b:FindFirstChildWhichIsA("TextLabel", true); t = l and l.Text or "" end
                if t ~= "" then lastMapLabel = t end
            end)
        end
    end
    for _, d in ipairs(maps:GetDescendants()) do watch(d) end
    maps.DescendantAdded:Connect(watch)
end)

local watched = {}
for _, r in pairs(R) do watched[r] = true end
if typeof(hookmetamethod) == "function" then
    local oldNamecall
    oldNamecall = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
        if not checkcaller() then
            if self == MatchRemote then
                if getnamecallmethod() == "FireServer" then local a = { ... }; task.spawn(onMatchCall, a) end
            elseif State.Recording and watched[self] then
                local m = getnamecallmethod()
                if m == "InvokeServer" or m == "FireServer" then local a = { ... }; task.spawn(onCall, self, a) end
            end
        end
        return oldNamecall(self, ...)
    end))
end

----------------------------------------------------------------------
-- เล่นมาโคร
----------------------------------------------------------------------
local placedByMacro, placedAt = {}, {}

local nearbyRng = Random.new()
local function nearbyOffsets(radius)
    -- สุ่มเป็นจุด polar จริง ๆ: มุมสุ่มและระยะสุ่มทุกครั้ง ไม่ใช่วงแหวน/seed เดิม
    -- ใช้ sqrt เพื่อให้จุดกระจายทั่วพื้นที่วงกลม ไม่ไปรวมอยู่ตรงกลางมากเกินไป
    local list = {}
    radius = math.max(1.5, tonumber(radius) or 5)
    local count = math.max(24, math.ceil(radius * radius * 1.5))
    for _ = 1, count do
        local angle = nearbyRng:NextNumber(0, math.pi * 2)
        local distance = math.max(1.25, math.sqrt(nearbyRng:NextNumber()) * radius)
        table.insert(list, Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance))
    end
    if Settings.NearbyOrder == "Mix" then
        -- สุ่มลำดับซ้ำอีกชั้น เพื่อไม่ให้รูปแบบการลองจุดเหมือนเดิม
        for k = #list, 2, -1 do local j = nearbyRng:NextInteger(1, k); list[k], list[j] = list[j], list[k] end
    elseif Settings.NearbyOrder ~= "Near" then
        -- Far: เรียงจุดที่อยู่ไกลก่อน แต่ยังคงมุมแบบสุ่ม
        table.sort(list, function(a, b) return a.Magnitude > b.Magnitude end)
    elseif Settings.NearbyOrder == "Near" then
        table.sort(list, function(a, b) return a.Magnitude < b.Magnitude end)
    end
    return list
end
local function towerForStep(step)
    local pos = tableToV3(step.Pos)
    for _, e in ipairs(placedAt) do
        if e.model and e.model.Parent and e.unit == step.Unit and Vector2.new(e.orig.X - pos.X, e.orig.Z - pos.Z).Magnitude < 3 then return e.model end
    end
    return findTower(step.Unit, pos, 3)
end
local function waitCash(cost)
    while State.Playing and getCash() < cost do
        setStatus("รอเงิน $" .. fmtMoney(cost) .. "  (มี $" .. fmtMoney(getCash()) .. ")")
        task.wait(0.2)
    end
    return State.Playing
end
local function tryPlaceAt(step, target, cost, mode, tries, waitTime)
    for _ = 1, tries do
        if not State.Playing then return nil end
        local existing = findTower(step.Unit, target, 2, placedByMacro)
        if existing then return existing end
        if mode == "Time" or getCash() >= cost then
            pcall(function() R.Place:InvokeServer(step.Unit, target, step.Rot or 0) end)
        end
        task.wait(waitTime or 0.4)
    end
    return findTower(step.Unit, target, 2, placedByMacro)
end

local currentDifficulty = function() return Settings.Difficulty end
local function applySpeed()
    if Settings.GameSpeed > 0 and R.Speed then pcall(function() R.Speed:FireServer(Settings.GameSpeed) end) end
end
local function voteDifficulty()
    local d = currentDifficulty()
    if d ~= "" and R.Difficulty then pcall(function() R.Difficulty:FireServer(d) end) end
end

local function doStep(step)
    local mode, cost = Settings.Mode, step.Cost or 0
    local fastUp = Settings.FastUpgrade and step.Action == "Upgrade"
    if step.Action == "Place" then State.WaitingPlace = true end -- กันอัปอัตโนมัติแย่งเงินตอนรอวาง
    if Settings.PlaceFirst and step.Action == "Place" then mode = "Money" end -- วางให้ครบก่อน: รอแค่เงิน ไม่รอเวลา
    if not fastUp and mode ~= "Time" and cost > 0 and not waitCash(cost) then State.WaitingPlace = false; return end
    if step.Action == "Place" and R.Place then
        local pos, placed = tableToV3(step.Pos), nil
        if Settings.NearbyFallback then
            -- โหมดวางจุดใกล้เคียง: ไม่ลองจุดเดิม วางจุดรอบๆ ทันทีที่ถึงเวลา (ไล่จากใกล้ไปไกล)
            State.WaitingPlace = true
            if cost > 0 and mode ~= "Time" and not waitCash(cost) then State.WaitingPlace = false; return end
            do
                local deadline = os.clock() + 25 -- ตัวใหม่อาจแพงกว่า: วนหาจุดซ้ำจนเงินพอ (สูงสุด 25 วิ)
                while not placed and os.clock() < deadline do
                    for _, off in ipairs(nearbyOffsets(Settings.NearbyRadius)) do
                        if not State.Playing then State.WaitingPlace = false; return end
                        setStatus("วางจุดใกล้เคียง " .. tostring(step.Unit) .. " ห่าง " .. string.format("%.1f", off.Magnitude))
                        placed = tryPlaceAt(step, pos + off, cost, "Time", 1, 0.12)
                        if placed then break end
                    end
                    if placed then break end
                end
            end
        else
            placed = tryPlaceAt(step, pos, cost, mode, 15, 0.4)
            if not placed and State.Playing then
                -- ยังไม่ติด: ลองต่ออีก ~25 วิ (เงินเพิ่งพอพอดี / เกมหน่วง / มอนเดินทับจุด)
                setStatus("วาง " .. tostring(step.Unit) .. " ยังไม่ติด • ลองใหม่...")
                placed = tryPlaceAt(step, pos, cost, mode, 50, 0.5)
            end
        end
        State.WaitingPlace = false
        if placed then
            placedByMacro[placed] = true
            table.insert(placedAt, { orig = pos, unit = step.Unit, model = placed })
        else
            toast("วาง " .. tostring(step.Unit) .. " ไม่สำเร็จ • เช็กว่ามีตัวนี้ในทีม และมาโครตรงด่าน", Theme.Yellow)
        end
    elseif step.Action == "Upgrade" and R.Upgrade then
        if fastUp then
            -- อัปทันทีที่เงินพอ: กดซ้ำตัวนี้จนอัปสำเร็จ (เงินลด) ไม่สนราคาที่บันทึกไว้
            -- ระหว่างนี้ "อัปทุกตัวอัตโนมัติ" จะหยุดชั่วคราว ไม่ให้ไปอัปตัวอื่นแย่งเงิน
            State.WaitingUpgrade = true
            local deadline, ok = os.clock() + 40, false
            while State.Playing and os.clock() < deadline do
                local t = towerForStep(step)
                if not t then
                    setStatus("หา " .. tostring(step.Unit) .. " ไม่เจอ รอสักครู่...")
                    task.wait(0.5)
                else
                    local before = getCash()
                    pcall(function() R.Upgrade:InvokeServer(t) end)
                    task.wait(0.25)
                    if getCash() < before then ok = true; break end
                    setStatus("รอเงินอัป " .. tostring(step.Unit) .. " (มี $" .. fmtMoney(getCash()) .. ")")
                    task.wait(0.3)
                end
            end
            State.WaitingUpgrade = false
            if not ok then toast("อัป " .. tostring(step.Unit) .. " ไม่ทันใน 40 วิ ข้ามไป", Theme.Yellow) end
            if ok and Settings.UpDelay > 0 then task.wait(Settings.UpDelay) end
        else
            local t = towerForStep(step)
            if t then pcall(function() R.Upgrade:InvokeServer(t) end) end
        end
    elseif step.Action == "Sell" and R.Sell then
        local t = towerForStep(step)
        if t then placedByMacro[t] = nil; pcall(function() R.Sell:InvokeServer(t) end) end
    elseif step.Action == "Skip" and R.Skip then
        R.Skip:FireServer(true)
    elseif step.Action == "Speed" and R.Speed then
        if State.SpeedDone or Settings.GameSpeed == 0 then R.Speed:FireServer(Settings.GameSpeed > 0 and Settings.GameSpeed or step.Value) end
    elseif step.Action == "Difficulty" and R.Difficulty then
        local d = currentDifficulty()
        R.Difficulty:FireServer(d ~= "" and d or step.Value)
    end
end

local onMacroFinished = function() end -- กำหนดในส่วน Play

local function stopPlaying(msg, finished)
    if not State.Playing then return end
    State.Playing = false
    playBtn.Text = "▶  เล่นมาโคร"
    tween(playBtn, 0.2, { BackgroundColor3 = Theme.Green })
    setPill()
    setStatus((msg or "หยุดแล้ว") .. " • " .. State.Name .. " • " .. fmtTime(os.clock() - State.PlayStart))
    refreshSteps()
    onMacroFinished(finished)
end

local autoCountdown = false
local function startPlaying()
    if State.Recording then toast("หยุดบันทึกก่อน", Theme.Yellow); return end
    if autoCountdown then
        autoCountdown = false; playBtn.Text = "▶  เล่นมาโคร"; setStatus("ยกเลิกเล่นอัตโนมัติ"); toast("ยกเลิกแล้ว", Theme.Yellow); return
    end
    if State.Playing then stopPlaying("หยุดแล้ว", false); return end
    if #State.Macro == 0 then toast("เลือกมาโครก่อน", Theme.Yellow); return end
    if not inMatch() then toast("เล่นได้เฉพาะในแมตช์", Theme.Yellow); return end
    do local r = guiPath("HUD", "Results"); if State.ResultsOpen() then toast("แมตช์จบแล้ว รอเกมใหม่ก่อน", Theme.Yellow); return end end
    closeDropdown()
    State.Playing, State.StepIndex, State.PlayStart = true, 0, os.clock()
    placedByMacro, placedAt = {}, {}
    voteDifficulty() -- ความเร็วเกมตั้งทีหลัง: หลังวางตัวแล้ว
    State.SpeedDone = false
    playBtn.Text = "■  หยุดเล่น"
    tween(playBtn, 0.2, { BackgroundColor3 = Theme.Red })
    setPill()
    toast("เริ่มเล่น " .. State.Name .. " (" .. MODE_TH[Settings.Mode] .. ")", Theme.Green)
    task.spawn(function()
        -- ความเร็วเกม: ตั้งหลังวางตัวแล้ว (วางให้ครบก่อน = หลังวางครบ • ปกติ = หลังวางตัวแรก)
        local function speedLater()
            if State.SpeedDone or Settings.GameSpeed == 0 then return end
            State.SpeedDone = true
            task.delay(1, function()
                if not State.Playing then return end
                applySpeed(); task.wait(3); applySpeed() -- ส่งซ้ำเผื่อครั้งแรกเกมไม่รับ
                toast("ตั้งความเร็ว " .. Settings.GameSpeed .. "x (หลังวางตัว)", Theme.Accent)
            end)
        end
        -- ระหว่างหน้าโหวตความยากยังเปิดอยู่ เกมยังไม่รับการวาง → รอให้ปิดก่อน (สูงสุด 30 วิ) แล้ววางทันที ไม่รอเวฟ
        do
            local t0 = os.clock()
            while State.Playing and os.clock() - t0 < 30 do
                local dv = guiPath("HUD", "DifficultyVote")
                if not (dv and visibleOnScreen(dv)) then break end
                setStatus("รอหน้าโหวตความยากปิดก่อนวางตัว... " .. math.floor(os.clock() - t0) .. " วิ")
                task.wait(0.3)
            end
        end
        -- ช่วงที่ 1 (เปิด "วางให้ครบก่อน"): วางทุกตัวทันทีที่เงินพอ ไม่รอเวลาที่อัดไว้
        local skip = {}
        if Settings.PlaceFirst then
            local pending = {}
            for i, st in ipairs(State.Macro) do if st.Action == "Place" then table.insert(pending, i) end end
            if Settings.PlaceOrder == "Random" then
                for k = #pending, 2, -1 do local j = math.random(1, k); pending[k], pending[j] = pending[j], pending[k] end
            end
            while State.Playing and #pending > 0 do
                local pick = 1
                if Settings.PlaceOrder == "Afford" then
                    -- ตัวที่ราคาถูกสุด (จากที่อัดไว้) ก่อน เงินจะได้พอเร็ว
                    for k = 2, #pending do
                        if (State.Macro[pending[k]].Cost or 0) < (State.Macro[pending[pick]].Cost or 0) then pick = k end
                    end
                end
                local i = table.remove(pending, pick)
                local st = State.Macro[i]
                State.StepIndex = i
                setStatus("วางให้ครบก่อน (เหลือ " .. #pending .. ") → " .. stepText(i, st))
                refreshSteps()
                local okS, e = pcall(doStep, st)
                if not okS then warn("[Macro] ขั้น " .. i .. " error:", e); State.WaitingPlace, State.WaitingUpgrade = false, false end
                skip[i] = true
                task.wait(0.1)
            end
        end
        if Settings.PlaceFirst then speedLater() end
        -- ช่วงที่ 2: ขั้นที่เหลือตามเวลาที่อัดไว้
        for i, step in ipairs(State.Macro) do
            if not State.Playing then return end
            if skip[i] then continue end
            State.StepIndex = i
            if Settings.Mode ~= "Money" then
                local due = (step.Time or 0) - ((Settings.FastUpgrade and step.Action == "Upgrade") and Settings.EarlySec or 0)
                while State.Playing and os.clock() - State.PlayStart < due do
                    setStatus("รอเวลา → " .. stepText(i, step)); task.wait(0.1)
                end
            end
            if not State.Playing then return end
            setStatus("กำลังทำ " .. stepText(i, step))
            refreshSteps()
            local okS, e = pcall(doStep, step)
            if not okS then warn("[Macro] ขั้น " .. i .. " error:", e); State.WaitingPlace, State.WaitingUpgrade = false, false end
            if step.Action == "Place" then speedLater() end
            task.wait(0.15)
        end
        speedLater() -- มาโครไม่มีขั้นวางเลย: ตั้งความเร็วตอนนี้
        -- ขั้นในมาโครครบแล้วแต่แมตช์ยังไม่จบ: ยังไม่ถือว่าจบ (อัปอัตโนมัติทำต่อจนตันทุกตัว) รอหน้าสรุปผลขึ้นก่อน
        State.WaitingPlace, State.WaitingUpgrade = false, false
        while State.Playing and inMatch() do
            local r = guiPath("HUD", "Results")
            if State.ResultsOpen() then break end
            if not Settings.AutoUpgrade then setStatus("มาโครครบทุกขั้น • รอแมตช์จบ...") end
            task.wait(0.5)
        end
        stopPlaying("เล่นครบทุกขั้นแล้ว ✅", true)
    end)
end
playBtn = button(testCard, "▶  เล่นมาโคร", Theme.Green, 5, startPlaying)

----------------------------------------------------------------------
-- CONFIG: มาโครประจำแต่ละด่าน
----------------------------------------------------------------------
do
    local cfgHead = card(pConfig, 1, "มาโครประจำด่าน", "ครบทั้ง 6 ด่านแล้ว ตั้งมาโครรอไว้ได้เลย เข้าด่านนั้นเมื่อไร มาโครจะเล่นเอง • ด่านที่ยังขึ้น (ชื่อชั่วคราว) จะผูกชื่อจริงเองตอนเข้าด่านครั้งแรก มาโครที่ตั้งไว้ย้ายตามไปด้วย")
    toggle(cfgHead, "▶ เข้าด่านแล้วเริ่มมาโครเอง", "ไม่ต้องกดเล่นทดสอบ • นับถอยหลัง 5 วิ แล้วเล่นมาโครของด่านนั้น (กดปุ่มเล่นในหน้า Macro เพื่อยกเลิก)", Settings.ConfigAutoStart, 5, function(v)
        Settings.ConfigAutoStart = v; saveSettings()
        if v then State.AutoFor, State.NoCfgFor = nil, nil end
    end)
    -- ตรวจด่านตอนนี้: แผนที่ในแมตช์ → ด่านไหนในหน้านี้ + มาโครที่จะเล่น
    local nowLbl = label(cfgHead, "", 12, Theme.Text, true, 6)
    cycler(cfgHead, 7, "📍 ด่านนี้คือ:", mapIds, function() return inMatch() and Settings.PendingMap or nil end, function(v)
        if not inMatch() then toast("ใช้ได้ตอนอยู่ในด่าน", Theme.Yellow); return end
        if State.InGameMap and State.InGameMap ~= "(หาไม่เจอ)" then Settings.MapAlias[State.InGameMap] = v else State.ForceMap = v end
        Settings.PendingMap, Settings.PendingAt = v, os.time()
        State.AutoFor, State.NoCfgFor, State.MapSig = nil, nil, nil
        saveSettings(); refreshConfig()
        toast("จำแล้ว: ด่านนี้ = " .. mapLabel(v) .. " • ต่อไปเข้าแผนที่นี้จะใช้มาโครของ " .. mapLabel(v) .. " เอง", Theme.Green)
    end, function(id) return id and mapLabel(id) or "(เลือกตอนอยู่ในด่าน)" end)
    label(cfgHead, "ถ้าด่านที่ตรวจเจอไม่ตรง เลือกให้ถูกตรงนี้ครั้งเดียว สคริปต์จะจำไว้ตลอด", 10, Theme.Sub, false, 8)
    task.spawn(function()
        while gui.Parent do
            if not inMatch() then
                nowLbl.Text = "ตอนนี้: อยู่ Lobby • เข้าด่านแล้วจะตรวจให้"
                nowLbl.TextColor3 = Theme.Sub
            elseif not State.InGameMap and not State.ForceMap then
                nowLbl.Text = "ตอนนี้: กำลังตรวจด่าน... (ถ้านานเกิน 10 วิ เลือก \"ด่านนี้คือ\" ด้านล่าง)"
                nowLbl.TextColor3 = Theme.Yellow
            else
                local id = Settings.PendingMap
                local m = id ~= "" and mapCfg(id).Macro or ""
                nowLbl.Text = "ตอนนี้: แผนที่ " .. tostring(State.InGameMap or "?") .. "  →  " .. (id ~= "" and mapLabel(id) or "?")
                    .. "   •   " .. (m ~= "" and ("มาโคร " .. m .. (State.Playing and "  (กำลังเล่น)" or "")) or "ยังไม่ตั้งมาโคร")
                nowLbl.TextColor3 = m ~= "" and Theme.Green or Theme.Yellow
            end
            task.wait(1)
        end
    end)
end
local configList = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 2, Parent = pConfig }, { vlist(8) })

refreshConfig = function()
    for _, c in ipairs(configList:GetChildren()) do if c:IsA("Frame") then c:Destroy() end end
    local macros = listMacros()
    table.insert(macros, 1, "")
    for i, id in ipairs(mapIds()) do
        local cfg = mapCfg(id)
        local c = card(configList, i, i .. ".  " .. mapLabel(id), id:sub(1, 6) == "label:" and "(ชื่อชั่วคราว • ผูกเองตอนเข้าด่านครั้งแรก)" or id)
        cycler(c, 1, "🎬 มาโคร:", function() return macros end, function() return cfg.Macro end,
            function(v) cfg.Macro = v; saveSettings(); refreshPlaylist() end, function(v) return v ~= "" and v or "(ยังไม่ตั้ง)" end)
    end
end

----------------------------------------------------------------------
-- PLAY: คิวด่าน (เช่น 1-3-5-4-2) + วนลูป
----------------------------------------------------------------------
local queueCard = card(pPlay, 1, "คิวด่าน", "เลือกด่าน แล้วกดเพิ่มเข้าคิว ทำซ้ำไปเรื่อยๆ • เล่นตามลำดับจากบนลงล่าง • × ลบ  ↑ เลื่อนขึ้น")
local queuePick = { id = mapIds()[1] } -- ด่านที่เลือกไว้ในช่องเลือก (ยังไม่เข้าคิวจนกว่าจะกดเพิ่ม)
cycler(queueCard, 1, "📍 ด่าน:", mapIds, function() return queuePick.id end, function(v) queuePick.id = v end, function(id)
    if not id then return "(เลือกด่าน)" end
    local m = mapCfg(id).Macro
    return mapLabel(id) .. "   •   " .. (m ~= "" and ("🎬 " .. m) or "⚠ ยังไม่ตั้งมาโคร")
end)
do
    local addRow = hrow(queueCard, 2, 32)
    local function half(txt, color, order, cb)
        local b = button(addRow, txt, color, order, cb); b.Size = UDim2.new(order == 1 and 0.65 or 0.35, -3, 1, 0); return b
    end
    half("➕  เพิ่มด่านนี้เข้าคิว", Theme.Accent, 1, function()
        if not (queuePick.id and Settings.MapNames[queuePick.id]) then queuePick.id = mapIds()[1] end
        if not queuePick.id then toast("ยังไม่มีด่านให้เลือก", Theme.Yellow); return end
        table.insert(Settings.Playlist, queuePick.id)
        if Settings.PlayIndex < 1 or Settings.PlayIndex > #Settings.Playlist then Settings.PlayIndex = 1 end
        saveSettings(); refreshPlaylist()
        toast("เพิ่ม " .. mapLabel(queuePick.id) .. " เป็นลำดับที่ " .. #Settings.Playlist, Theme.Green)
        if mapCfg(queuePick.id).Macro == "" then toast("ด่านนี้ยังไม่ได้ตั้งมาโคร (หน้า Config)", Theme.Yellow) end
    end)
    half("🗑  ล้างคิว", Theme.CardHi, 2, function()
        if Settings.PlayEnabled then toast("ปิดคิวก่อนค่อยล้าง", Theme.Yellow); return end
        Settings.Playlist, Settings.PlayIndex = {}, 1; saveSettings(); refreshPlaylist(); toast("ล้างคิวแล้ว", Theme.Sub)
    end)
end
local playlistFrame = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 3, Parent = queueCard }, { vlist(4) })

local runCard = card(pPlay, 2, "ควบคุม")
local queueStatus = label(runCard, "", 12, Theme.Text, true, 1)
toggle(runCard, "วนลูป", "เล่นครบคิวแล้วเริ่มด่านแรกใหม่", Settings.PlayLoop, 2, function(v) Settings.PlayLoop = v; saveSettings() end)
local queueBtn
local queueTransitionBusy = false
local function renderQueueBtn()
    queueBtn.Text = Settings.PlayEnabled and "🟢  คิวด่าน: เปิดอยู่  (กดเพื่อปิด)" or "⚫  คิวด่าน: ปิดอยู่  (กดเพื่อเปิด)"
    queueBtn.BackgroundColor3 = Settings.PlayEnabled and Theme.Red or Theme.Green
end
local function startQueueHere() end -- กำหนดด้านล่าง
queueBtn = button(runCard, "", Theme.Green, 4, function()
    if Settings.PlayEnabled then
        Settings.PlayEnabled = false; saveSettings(); toast("หยุดคิวแล้ว", Theme.Yellow)
        sendWebhook("คิวหยุดแล้ว ⏹", "หยุดที่ด่าน " .. Settings.PlayIndex .. "/" .. #Settings.Playlist, 15105570)
    else
        if #Settings.Playlist == 0 then toast("ตั้งคิวก่อน", Theme.Yellow); return end
        for _, id in ipairs(Settings.Playlist) do
            if mapCfg(id).Macro == "" then toast("ด่าน " .. mapLabel(id) .. " ยังไม่ได้ตั้งมาโคร (หน้า Config)", Theme.Yellow); return end
        end
        Settings.PlayEnabled, Settings.PendingDone, Settings.Rounds = true, false, 0
        normalizeQueueSettings()
        saveSettings(); toast("เริ่มคิว " .. #Settings.Playlist .. " ด่าน", Theme.Green)
        startQueueHere()
    end
    renderQueueBtn(); refreshPlaylist(); setPill()
end)
local resetRow = hrow(runCard, 5, 32)
halfBtn(resetRow, "⏮ เริ่มด่านแรกใหม่", Theme.CardHi, 1, function() Settings.PlayIndex = 1; Settings.PendingDone = false; saveSettings(); refreshPlaylist() end)
halfBtn(resetRow, "⏭ ข้ามด่านนี้", Theme.CardHi, 2, function()
    Settings.PlayIndex = (Settings.PlayIndex % math.max(1, #Settings.Playlist)) + 1; saveSettings(); refreshPlaylist()
end)

refreshPlaylist = function()
    for _, c in ipairs(playlistFrame:GetChildren()) do if c:IsA("Frame") then c:Destroy() end end
    for i, id in ipairs(Settings.Playlist) do
        local cur = i == Settings.PlayIndex
        local f = new("Frame", { Size = UDim2.new(1, 0, 0, 28), BackgroundColor3 = cur and Theme.CardHi or Theme.Field, LayoutOrder = i, Parent = playlistFrame }, { corner(7) })
        if cur then stroke(Theme.Accent).Parent = f end
        local m = mapCfg(id).Macro
        if i > 1 then
            local up = new("TextButton", { Size = UDim2.new(0, 22, 0, 20), Position = UDim2.new(1, -52, 0.5, -10), BackgroundColor3 = Theme.Card, Text = "↑",
                Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Theme.Text, Parent = f }, { corner(5) })
            up.MouseButton1Click:Connect(function()
                Settings.Playlist[i], Settings.Playlist[i - 1] = Settings.Playlist[i - 1], Settings.Playlist[i]
                if Settings.PlayIndex == i then Settings.PlayIndex = i - 1 elseif Settings.PlayIndex == i - 1 then Settings.PlayIndex = i end
                saveSettings(); refreshPlaylist()
            end)
        end
        new("TextLabel", { Size = UDim2.new(1, -66, 1, 0), Position = UDim2.new(0, 10, 0, 0), BackgroundTransparency = 1,
            Text = (cur and "▶ " or "") .. i .. ". " .. mapLabel(id) .. "   •   " .. (m ~= "" and m or "⚠ ไม่มีมาโคร"),
            Font = cur and Enum.Font.GothamBold or Enum.Font.Gotham, TextSize = 11, TextColor3 = m ~= "" and Theme.Text or Theme.Yellow,
            TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Parent = f })
        local x = new("TextButton", { Size = UDim2.new(0, 22, 0, 20), Position = UDim2.new(1, -26, 0.5, -10), BackgroundColor3 = Theme.Card, Text = "×",
            Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = Theme.Red, Parent = f }, { corner(5) })
        x.MouseButton1Click:Connect(function()
            table.remove(Settings.Playlist, i)
            if i < Settings.PlayIndex then Settings.PlayIndex -= 1 end
            if Settings.PlayIndex > #Settings.Playlist or Settings.PlayIndex < 1 then Settings.PlayIndex = 1 end
            if #Settings.Playlist == 0 and Settings.PlayEnabled then Settings.PlayEnabled = false; saveSettings(); renderQueueBtn(); setPill() end
            saveSettings(); refreshPlaylist()
        end)
    end
    local total = #Settings.Playlist
    queueStatus.Text = total == 0 and "ยังไม่มีคิว"
        or ((Settings.PlayEnabled and "🟢 เปิดอยู่ • " or "⚫ ปิดอยู่ (ไม่เปลี่ยนด่านเอง) • ") .. "ด่าน " .. Settings.PlayIndex .. "/" .. total .. " • เล่นไปแล้ว " .. Settings.Rounds .. " รอบ")
end

-- ปุ่ม Replay ของเกม: หาปุ่มที่มองเห็นอยู่และมีคำว่า replay / play again / retry / restart
local REPLAY_WORDS = { "replay", "play again", "retry", "restart", "again", "เล่นอีก" }
local resultsReported = false
local function findReplayButton()
    local pg = player:FindFirstChild("PlayerGui")
    if not pg then return nil end
    -- หน้าจอจบเกมของ Portal TD = PlayerGui.HUD.Results (จากผลสแกน) ดูในนี้ก่อน
    local results = guiPath("HUD", "Results")
    if State.ResultsOpen() then
        local found, names = nil, {}
        for _, d in ipairs(results:GetDescendants()) do
            if d:IsA("GuiButton") then
                local t = d:IsA("TextButton") and d.Text or ""
                if t == "" then local l = d:FindFirstChildWhichIsA("TextLabel", true); t = l and l.Text or "" end
                table.insert(names, d.Name .. (t ~= "" and (" [" .. t .. "]") or ""))
                local key = (t .. " " .. d.Name):lower()
                for _, w in ipairs(REPLAY_WORDS) do
                    if not found and key:find(w, 1, true) then found = d end
                end
            end
        end
        if not resultsReported and #names > 0 then
            resultsReported = true
            sendWebhook("ปุ่มในหน้าจอจบเกม (HUD.Results)", table.concat(names, "\n"), 7239935)
        end
        if found then return found end
    end
    for _, d in ipairs(pg:GetDescendants()) do
        if d:IsA("GuiButton") and visibleOnScreen(d) and not d:GetFullName():find("Quest") then
            local t = d:IsA("TextButton") and d.Text or ""
            if t == "" then local l = d:FindFirstChildWhichIsA("TextLabel", true); t = l and l.Text or "" end
            local name = (t .. " " .. d.Name):lower()
            for _, w in ipairs(REPLAY_WORDS) do
                if name:find(w, 1, true) then return d end
            end
        end
    end
    return nil
end
-- ถ้ากด Replay แล้วเกมเริ่มใหม่ในเซิร์ฟเดิม (ไม่ย้ายเซิร์ฟ): รอยูนิตหาย แล้วเล่นมาโครใหม่
local function replayInPlace()
    task.spawn(function()
        local t0 = os.clock()
        while os.clock() - t0 < 60 and gui.Parent do
            task.wait(1)
            local folder, p, n = workspace:FindFirstChild("Towers"), myPrefix(), 0
            if folder then for _, m in ipairs(folder:GetChildren()) do if m.Name:sub(1, #p) == p then n += 1 end end end
            local r = guiPath("HUD", "Results")
            if n == 0 and inMatch() and os.clock() - t0 > 3 and not (State.ResultsOpen()) then
                task.wait(2)
                setStatus("เกมเริ่มใหม่แล้ว • เล่นมาโครอีกครั้ง")
                voteDifficulty()
                if not State.Playing and not autoCountdown then startPlaying() end
                return
            end
        end
    end)
end

-- เมื่อมาโครเล่นจบ (ใช้กับคิว)
-- หน้าสรุปผล (จากผลสแกน): HUD.Results.Panel.Header.Title = "Victory"/"Defeat"
-- ปุ่ม: HUD.Results.Panel.Buttons.Again ("Play Again") / .Lobby ("Lobby") • มีนับถอยหลังโหวตเล่นอีกครั้ง
local function resultsButton(name) return guiPath("HUD", "Results", "Panel", "Buttons", name) end
local function resultsSummary()
    local panel = guiPath("HUD", "Results", "Panel")
    if not panel then return nil end
    local title = panel:FindFirstChild("Header") and panel.Header:FindFirstChild("Title")
    local lines = { "**ผล:** " .. (title and title.Text or "?") }
    local rows = panel:FindFirstChild("Body") and panel.Body:FindFirstChild("Rows")
    if rows then
        for _, l in ipairs(rows:GetDescendants()) do
            if l:IsA("TextLabel") and l.Name == "Label" then
                local amt = l:FindFirstChild("Amount")
                if amt then table.insert(lines, "**" .. l.Text .. ":** " .. amt.Text) end
            end
        end
    end
    return table.concat(lines, "\n"), title and title.Text or ""
end

onMacroFinished = function(finished)
    local mapName = Settings.PendingMap ~= "" and mapLabel(Settings.PendingMap) or "-"
    if Settings.NotifyMatch then
        task.spawn(function()
            -- รอหน้าสรุปผลขึ้น (สูงสุด 15 วิ) จะได้แนบผลแพ้ชนะ เวฟ เหรียญ ไปด้วย
            local summary, titleText
            for _ = 1, 30 do
                local r = guiPath("HUD", "Results")
                if State.ResultsOpen() then task.wait(1); summary, titleText = resultsSummary(); break end
                task.wait(0.5)
            end
            local won = titleText and titleText:lower():find("victory")
            local lost = titleText and titleText:lower():find("defeat")
            -- หัวหน้าสรุปผลบางทีเป็นชื่อความยาก (เช่น NIGHTMARE): ดูจากเวฟแทน 40/40 = ชนะ
            local wa, wb = (summary or ""):match("[Ww][Aa][Vv][Ee][Ss]?:%*%*%s*(%d+)%s*/%s*(%d+)")
            if not won and not lost and wa then if wa == wb then won = true else lost = true end end
            sendWebhook((won and "ชนะ 🏆 " or (lost and "แพ้ 💀 " or "")) .. (finished and "มาโครเล่นจบ" or "มาโครหยุด"),
                string.format("**ด่าน:** %s\n**มาโคร:** %s\n**ขั้นที่ทำ:** %d/%d\n**เวลาเล่น:** %s",
                    mapName, State.Name, State.StepIndex, #State.Macro, fmtTime(os.clock() - State.PlayStart))
                    .. (summary and ("\n" .. summary) or ""),
                won and 4646020 or 15105570)
        end)
    end
    if not Settings.PlayEnabled and finished and Settings.EndAction ~= "None" then
        Settings.ReplayActive = Settings.EndAction == "Replay"
        Settings.ReplayMap, Settings.ReplayMacro = Settings.PendingMap, State.Name
        saveSettings()
        task.spawn(function()
            for s = Settings.ReturnDelay, 1, -1 do
                if Settings.EndAction == "None" or not gui.Parent then return end
                setStatus((Settings.ReplayActive and "เล่นอีกครั้ง" or "กลับ Lobby") .. " ใน " .. s .. " วิ")
                task.wait(1)
            end
            if Settings.EndAction == "Replay" then
                -- 1) หาปุ่ม Replay ของเกมแล้วกด (รอปุ่มขึ้นได้ถึง 20 วิ)
                local deadline, pressed = os.clock() + 30, false
                while os.clock() < deadline and gui.Parent do
                    local r = guiPath("HUD", "Results")
                    if pressed and not (State.ResultsOpen()) then replayInPlace(); return end -- หน้าสรุปผลหายไป = เกมรับโหวตแล้ว
                    local b = resultsButton("Again")
                    if not (b and visibleOnScreen(b)) then b = findReplayButton() end
                    if b and clickButton(b) then
                        if not pressed then toast("กด Play Again ให้แล้ว", Theme.Green) end
                        pressed = true
                        setStatus("เล่นอีกครั้ง: กด Play Again แล้ว • รอเกมเริ่มใหม่ / ย้ายเซิร์ฟ")
                        task.wait(2) -- ยังเห็นหน้าสรุปผลอยู่ → กดซ้ำ (เผื่อกดแรกไม่ติด)
                    else
                        setStatus("เล่นอีกครั้ง: กำลังหาปุ่ม Play Again...")
                        task.wait(1)
                    end
                end
                if pressed then replayInPlace(); return end
                -- 2) ไม่เจอปุ่ม: กลับ Lobby แล้วเปิดด่านเดิม
                Settings.ReplayPending = true; saveSettings()
                toast("ไม่เจอปุ่ม Replay • กลับ Lobby แล้วเปิดด่านเดิม", Theme.Yellow)
                teleportLobby()
            elseif Settings.EndAction == "Lobby" then
                -- กดปุ่ม Lobby ของเกมก่อน ไม่ได้ค่อยย้ายเซิร์ฟเอง
                local b = resultsButton("Lobby")
                if b and visibleOnScreen(b) and clickButton(b) then
                    toast("กดปุ่ม Lobby ให้แล้ว", Theme.Green)
                    task.wait(8)
                    if inMatch() then teleportLobby() end
                else
                    teleportLobby()
                end
            end
        end)
    end
    if Settings.PlayEnabled and finished then
        -- นับว่าเล่นด่านในคิวจบ เฉพาะตอนด่านที่เพิ่งเล่น = ด่านที่คิวชี้อยู่ • ไม่ตรง (เข้าผิดด่าน) → ไม่ขยับคิว กลับไปเปิดด่านเดิมในคิว
        local want = Settings.Playlist[Settings.PlayIndex]
        -- เทียบทั้งชื่อในระบบและชื่อด่านที่โชว์ (เช่น D-716) กันชื่อในระบบเปลี่ยนตอนผูกด่าน
        Settings.PendingDone = want ~= nil and (Settings.PendingMap == want or mapLabel(Settings.PendingMap) == mapLabel(want))
        Settings.ResumeUntil = os.time() + 300
        if not Settings.PendingDone then toast("ด่านที่เล่นไม่ตรงกับคิว • คิวไม่ขยับ จะเปิด " .. mapLabel(want or "") .. " ใหม่", Theme.Yellow) end
        saveSettings()
        task.spawn(function()
            for s = Settings.ReturnDelay, 1, -1 do
                if not Settings.PlayEnabled or not gui.Parent then return end
                setStatus("คิว: กลับ Lobby ใน " .. s .. " วิ")
                task.wait(1)
            end
            if Settings.PlayEnabled then
                local b = resultsButton("Lobby")
                if b and visibleOnScreen(b) and clickButton(b) then task.wait(8) end
                if inMatch() then teleportLobby() end
            end
        end)
    end
end

-- ทำงานของคิวตามที่อยู่ตอนนี้ (Lobby หรือแมตช์)
startQueueHere = function()
    if not Settings.PlayEnabled or #Settings.Playlist == 0 then return end
    if queueTransitionBusy then return end
    queueTransitionBusy = true
    if inLobby() then
        if Settings.PendingDone then
            Settings.PendingDone = false
            Settings.Rounds += 1
            Settings.PlayIndex += 1
            if Settings.PlayIndex > #Settings.Playlist then
                if Settings.PlayLoop then
                    Settings.PlayIndex = 1
                else
                    Settings.PlayEnabled = false; Settings.PlayIndex = 1; saveSettings()
                    if Settings.NotifyQueue then sendWebhook("เล่นครบคิวแล้ว 🎉", "เล่นครบ " .. #Settings.Playlist .. " ด่าน", 4646020) end
                    toast("เล่นครบคิวแล้ว", Theme.Green); renderQueueBtn(); refreshPlaylist(); setPill()
                    return
                end
                if Settings.NotifyQueue then sendWebhook("ครบ 1 รอบคิว 🔁", "เริ่มด่านแรกใหม่ • รวม " .. Settings.Rounds .. " ด่าน", 7239935) end
            end
            saveSettings()
        end
        refreshPlaylist()
        local id = Settings.Playlist[Settings.PlayIndex]
        task.spawn(function()
            for s = 5, 1, -1 do
                if not Settings.PlayEnabled or not gui.Parent then return end
                setStatus("คิว: เปิดห้อง " .. mapLabel(id) .. " ใน " .. s .. " วิ")
                task.wait(1)
            end
            if Settings.PlayEnabled then openRoom(id) end
            queueTransitionBusy = false
        end)
    elseif inMatch() and not Settings.PendingDone and Settings.PendingMap ~= "" then
        local macroName = mapCfg(Settings.PendingMap).Macro
        if macroName == "" or not loadMacro(macroName) then
            toast("ด่าน " .. mapLabel(Settings.PendingMap) .. ": " .. (macroName == "" and "ยังไม่ได้ตั้งมาโคร (หน้า Config)" or ("ไม่เจอไฟล์มาโคร " .. macroName)), Theme.Yellow); return
        end
        refreshMacroSelect(); refreshSteps()
        task.spawn(function()
            task.wait(1); voteDifficulty()
            autoCountdown = true
            for s = 5, 1, -1 do
                if not autoCountdown or not gui.Parent then return end
                setStatus("คิว: เล่น " .. macroName .. " ใน " .. s .. " วิ (กดปุ่มเล่นในหน้า Macro เพื่อยกเลิก)")
                playBtn.Text = "✕  ยกเลิก (" .. s .. ")"
                task.wait(1)
            end
            if not autoCountdown then queueTransitionBusy = false; return end
            autoCountdown = false
            startPlaying()
        end)
    else
        queueTransitionBusy = false
    end
end

----------------------------------------------------------------------
-- MISC
----------------------------------------------------------------------
local rewardCard = card(pMisc, 1, "รับของรางวัลอัตโนมัติ", "ทำงานเมื่ออยู่ใน Lobby • เปิดแล้วรับทันที และรับซ้ำทุก 5 นาที")
local function claimPlaytime(silent)
    if not PlaytimeRemote then if not silent then toast("ไม่พบ PlaytimeAction (อยู่ Lobby หรือยัง?)", Theme.Red) end; return end
    task.spawn(function()
        for i = 1, 8 do pcall(function() PlaytimeRemote:FireServer("Claim", i) end); task.wait(0.3) end
        if not silent then toast("กดรับรางวัลเวลาเล่นครบ 8 ช่องแล้ว", Theme.Green) end
    end)
end
local function claimPass(silent)
    local b = guiPath("Frames", "SeasonPass", "Body", "Main", "Progress", "ClaimAll")
    if not b then if not silent then toast("ไม่พบปุ่ม Claim All (อยู่ Lobby หรือยัง?)", Theme.Red) end; return end
    if clickButton(b) then if not silent then toast("กด Claim All Season Pass แล้ว", Theme.Green) end
    elseif not silent then toast("executor นี้กดปุ่มแทนไม่ได้", Theme.Red) end
end
toggle(rewardCard, "🎁 รางวัลเวลาเล่น (Playtime)", "รับครบ 8 ช่อง", Settings.AutoClaimPlaytime, 1, function(v)
    Settings.AutoClaimPlaytime = v; saveSettings()
    if v and inLobby() then claimPlaytime(false) end
end)
toggle(rewardCard, "🏆 รางวัล Season Pass", "กด Claim All ให้", Settings.AutoClaimPass, 2, function(v)
    Settings.AutoClaimPass = v; saveSettings()
    if v and inLobby() then claimPass(false) end
end)
label(rewardCard, "เกมพาส (Game Pass) ต้องซื้อด้วย Robux เท่านั้น สคริปต์รับให้ไม่ได้", 10, Theme.Sub, false, 4)

local utilCard = card(pMisc, 2, "ทั่วไป")
stepper(utilCard, 0, "ขนาดหน้าต่าง % (0 = อัตโนมัติ)", function() return math.floor((Settings.UiScale or 0) * 100 + 0.5) end, function(v)
    if v > 0 and v < 60 then v = 60 end
    Settings.UiScale = v / 100; saveSettings(); applyScale()
end, 0, 200, 10)
local afkConn
local function applyAfk(on)
    if afkConn then afkConn:Disconnect(); afkConn = nil end
    if on then afkConn = player.Idled:Connect(function() VirtualUser:CaptureController(); VirtualUser:ClickButton2(Vector2.new()) end) end
end
toggle(utilCard, "เปิดสคริปต์ต่อเองหลังย้ายเซิร์ฟ", "กด Play Again / Lobby แล้วหน้าโหลดขึ้น สคริปต์จะเปิดเองในเซิร์ฟใหม่ (ไม่ต้องตั้ง Autoexecute)", Settings.ReopenOnTeleport, 1, function(v)
    Settings.ReopenOnTeleport = v; saveSettings()
end)
toggle(utilCard, "กัน AFK", "กันโดนเตะเมื่อไม่ขยับ 20 นาที", Settings.AntiAfk, 1, function(v) Settings.AntiAfk = v; applyAfk(v); saveSettings() end)
applyAfk(Settings.AntiAfk)
toggle(utilCard, "🚶 เดิน + กระโดด กันหลุด", "สุ่มทุก 3-20 วิ: เดินไปไกล 8-16 ช่องทิศสุ่ม แล้วเดินกลับ หรือกระโดด • ไม่เดินตอนยืนแท่นเปิดห้อง", Settings.AfkMove, 1, function(v)
    Settings.AfkMove = v; saveSettings()
    toast(v and "เปิดเดินกันหลุดแล้ว" or "ปิดเดินกันหลุดแล้ว", v and Theme.Green or Theme.Sub)
end)
-- เดินกันหลุด: สุ่มรอ 1-20 วิ แล้วทำ 1 อย่าง (เดินหน้า/ถอย/ซ้าย/ขวา แล้วกลับที่เดิม หรือกระโดด) • เบาเครื่อง ไม่ทำต่อเนื่อง
task.spawn(function()
    local dirs = { Vector3.new(0, 0, -1), Vector3.new(0, 0, 1), Vector3.new(-1, 0, 0), Vector3.new(1, 0, 0) }
    while gui.Parent do
        task.wait(math.random(3, 20))
        if Settings.AfkMove and not State.Recording then
            pcall(function()
                local char = player.Character
                local hum = char and char:FindFirstChildOfClass("Humanoid")
                if not hum or hum.Health <= 0 then return end
                local party = guiPath("HUD", "Party")
                local busy = openRoomBusy or (party and party.Visible) or (inLobby() and nearConsole())
                local pick = math.random(1, 5)
                if busy or pick == 5 then hum.Jump = true; return end -- ยืนแท่นเปิดห้อง/อยู่ในปาร์ตี้: กระโดดอย่างเดียว
                -- เดินไปไกล 8-16 ช่อง ทิศสุ่ม (ใช้ MoveTo: ระบบควบคุมของเกมไม่ทับคำสั่ง) แล้วเดินกลับจุดเดิม
                local root = char:FindFirstChild("HumanoidRootPart")
                if not root then return end
                local home = root.Position
                local ang = math.random() * math.pi * 2
                local dist = math.random(8, 16)
                local target = home + Vector3.new(math.cos(ang) * dist, 0, math.sin(ang) * dist)
                hum:MoveTo(target)
                local t0 = os.clock()
                while os.clock() - t0 < 4 and (root.Position - target).Magnitude > 2 do task.wait(0.1) end
                if math.random(1, 2) == 1 then hum.Jump = true end
                task.wait(0.3)
                hum:MoveTo(home)
                t0 = os.clock()
                while os.clock() - t0 < 4 and (root.Position - home).Magnitude > 2 do task.wait(0.1) end
            end)
        end
    end
end)
toggle(utilCard, "ปฏิเสธคำขอเทรดอัตโนมัติ", "กด DECLINE ให้เองเมื่อมีคนขอเทรด", Settings.AutoDeclineTrade, 2, function(v) Settings.AutoDeclineTrade = v; saveSettings() end)
if typeof(setfpscap) == "function" then
    toggle(utilCard, "จำกัด FPS 30", "ลดความร้อน ประหยัดแบต", Settings.FpsCap, 3, function(v) Settings.FpsCap = v; setfpscap(v and 30 or 0); saveSettings() end)
    if Settings.FpsCap then setfpscap(30) end
end
do -- (จำกัดตัวแปร local ไม่ให้เกิน 200 ตามข้อจำกัดของ Luau)
local tpRow = hrow(utilCard, 4, 32)
halfBtn(tpRow, "⌂ กลับ Lobby", Theme.CardHi, 1, teleportLobby)
halfBtn(tpRow, "⟳ เข้าเซิร์ฟใหม่", Theme.CardHi, 2, function()
    toast("กำลังเข้าใหม่...", Theme.Accent)
    pcall(function() TeleportService:Teleport(game.PlaceId, player) end)
end)

local infoCard = card(pMisc, 3, "ข้อมูลระบบ")
label(infoCard, "ผู้เล่น: " .. player.Name, 11, Theme.Sub, false, 1)
label(infoCard, "ระบบไฟล์: " .. (canFile and "✓" or "✗") .. "    บันทึกคำสั่ง: " .. (typeof(hookmetamethod) == "function" and "✓" or "✗")
    .. "    ส่ง Discord: " .. (httpRequest and "✓" or "✗") .. "    กดปุ่มแทน: " .. ((typeof(firesignal) == "function" or typeof(getconnections) == "function") and "✓" or "✗"), 11, Theme.Sub, false, 2)
local saveLbl = label(infoCard, "", 11, Theme.Text, true, 3)
button(infoCard, "💾  ทดสอบเซฟการตั้งค่า", Theme.CardHi, 4, function()
    saveSettings()
    toast(SaveInfo.ok and "เซฟติด ✓ ไฟล์ " .. SETTINGS_FILE or ("เซฟไม่ติด: " .. tostring(SaveInfo.err)), SaveInfo.ok and Theme.Green or Theme.Red)
end)
task.spawn(function()
    while gui.Parent do
        saveLbl.Text = "การตั้งค่า: " .. SaveInfo.loaded .. " • เซฟล่าสุด " .. SaveInfo.at .. " " .. (SaveInfo.ok == nil and "" or (SaveInfo.ok and "✓ ติด" or ("✗ ไม่ติด: " .. tostring(SaveInfo.err))))
        saveLbl.TextColor3 = SaveInfo.ok == false and Theme.Red or Theme.Green
        task.wait(1)
    end
end)

end
----------------------------------------------------------------------
-- WEBHOOK
----------------------------------------------------------------------
do -- (จำกัดตัวแปร local ไม่ให้เกิน 200 ตามข้อจำกัดของ Luau)
local whCard = card(pWebhook, 1, "Discord Webhook", "วางลิงก์ WEBHOOK_URL ของช่อง Discord (เก็บในเครื่องเท่านั้น ไม่อยู่ในไฟล์สคริปต์)")
local whBox = textbox(whCard, "https://discord.com/api/webhooks/...", 1, Settings.Webhook)
whBox.FocusLost:Connect(function()
    Settings.Webhook = (whBox.Text:gsub("%s", ""))
    saveSettings()
    toast(Settings.Webhook ~= "" and "บันทึก Webhook แล้ว" or "ปิด Webhook แล้ว", Theme.Green)
end)
button(whCard, "📨  ส่งข้อความทดสอบ", Theme.Accent, 2, function()
    if Settings.Webhook == "" then toast("ยังไม่ได้ใส่ Webhook", Theme.Yellow); return end
    if not httpRequest then toast("executor นี้ส่ง Discord ไม่ได้", Theme.Red); return end
    sendWebhook("ทดสอบการเชื่อมต่อ ✅", "Macro Studio ส่งข้อความเข้า Discord ได้แล้ว", 4646020)
    toast("ส่งแล้ว ลองดูใน Discord", Theme.Green)
end)
local notiCard = card(pWebhook, 2, "แจ้งเตือนเมื่อ")
toggle(notiCard, "มาโครเล่นจบ / หยุด", "สรุปด่าน มาโคร เวลา เงิน", Settings.NotifyMatch, 1, function(v) Settings.NotifyMatch = v; saveSettings() end)
toggle(notiCard, "คิวครบรอบ / เล่นครบคิว", nil, Settings.NotifyQueue, 2, function(v) Settings.NotifyQueue = v; saveSettings() end)

end
----------------------------------------------------------------------
-- งานเบื้องหลัง
----------------------------------------------------------------------
-- ตัวเลขสด
task.spawn(function()
    while gui.Parent do
        local waveLbl = inMatch() and guiPath("HUD", "WaveCounter", "Label")
        whereText.Text = inMatch() and ("🎮 ในแมตช์" .. (Settings.PendingMap ~= "" and (" • " .. mapLabel(Settings.PendingMap)) or "")
                .. ((waveLbl and waveLbl.Text ~= "") and (" • " .. waveLbl.Text) or ""))
            or (inLobby() and "⌂ อยู่ใน Lobby" or "⏳ กำลังโหลด...")
        local c = inMatch() and getCash() or (leaderstat("Coins") and leaderstat("Coins").Value or 0)
        moneyVal.Text = (inMatch() and "$" or "🪙 ") .. fmtMoney(c)
        if State.Recording then
            timeVal.Text = fmtTime(os.clock() - State.RecordStart); stepVal.Text = tostring(#State.Macro)
            progFill.Size = UDim2.new(0, 0, 1, 0)
        elseif State.Playing then
            timeVal.Text = fmtTime(os.clock() - State.PlayStart); stepVal.Text = State.StepIndex .. "/" .. #State.Macro
            tween(progFill, 0.3, { Size = UDim2.new(#State.Macro > 0 and State.StepIndex / #State.Macro or 0, 0, 1, 0) })
        else
            timeVal.Text = "0:00"; stepVal.Text = tostring(#State.Macro)
        end
        task.wait(0.25)
    end
end)

-- แมตช์จบระหว่างมาโครยังเล่นไม่ครบ (หน้าสรุปผล HUD.Results ขึ้น) → ถือว่าจบ แล้วทำต่อตาม "เมื่อเล่นจบ"
task.spawn(function()
    while gui.Parent do
        task.wait(0.5)
        local results = guiPath("HUD", "Results")
        if State.ResultsOpen() and State.Playing then
            stopPlaying("แมตช์จบ (หน้าสรุปผลขึ้น) ✅", true)
        end
    end
end)

-- อัปทุกตัวอัตโนมัติ (ทำงานตลอดแมตช์ระหว่างมาโครเล่น รวมถึงหลังขั้นในมาโครครบแล้ว)
-- ทุกรอบ: สลับลำดับตัวที่ยังไม่เต็ม แล้วกดอัปตัวละ 1 ครั้ง (เงินพอตัวไหนก็ขึ้นตัวนั้น ไม่รอตัวแพงตัวเดียว)
-- ตัวที่อัปเต็มแล้วจดไว้ ไม่กดซ้ำ • เงินเหลือเป็นแสนก็จะไล่อัปจนตันครบทุกตัว
task.spawn(function()
    local maxed, lastCost, fails, idx, allMaxedSaid = {}, {}, {}, 0, false
    local upgradeRng = Random.new()
    local function textSaysMax(v)
        if type(v) == "string" then return v:lower():find("max") ~= nil end
        if type(v) == "table" then for _, x in pairs(v) do if type(x) == "string" and x:lower():find("max") then return true end end end
        return false
    end
    local function nm(x) return tostring(x):lower():gsub("[^%w]", "") end
    -- เลเวลของตัว จากข้อมูลในโมเดล (attribute / ค่า ที่ชื่อเกี่ยวกับ level/upgrade/tier)
    local function towerLevel(m)
        local lv, mx
        local function take(n, v)
            n = n:lower()
            if type(v) == "string" then
                local a, b = v:match("(%d+)%s*/%s*(%d+)")
                if a and (n:find("level") or n:find("upgrade") or n:find("tier")) then lv, mx = tonumber(a), tonumber(b) end
                return
            end
            if type(v) ~= "number" then return end
            if n:find("max") and (n:find("level") or n:find("upgrade") or n:find("tier") or n:find("lvl")) then mx = v
            elseif n == "level" or n == "lvl" or n == "upgrade" or n == "upgrades" or n == "tier" or n == "upgradelevel" or n == "currentlevel" or n == "currentupgrade" then lv = v end
        end
        pcall(function()
            for n, v in pairs(m:GetAttributes()) do take(n, v) end
            for _, o in ipairs(m:GetChildren()) do
                if o:IsA("ValueBase") then take(o.Name, o.Value)
                elseif o:IsA("Folder") or o:IsA("Configuration") then
                    for n, v in pairs(o:GetAttributes()) do take(n, v) end
                    for _, o2 in ipairs(o:GetChildren()) do if o2:IsA("ValueBase") then take(o2.Name, o2.Value) end end
                end
            end
        end)
        return lv, mx
    end
    -- หน้าต่าง UNITS ของเกม: การ์ดมีชื่อตัว + "LVL 4/5" / "MAX" → นับว่าตัวชื่อนี้ยังไม่เต็มกี่ใบ
    local function guiLevels()
        local res = {}
        local pg = player:FindFirstChild("PlayerGui")
        if not pg then return res end
        for _, l in ipairs(pg:GetDescendants()) do
            if l:IsA("TextLabel") and not l:IsDescendantOf(gui) then
                local a, b = l.Text:upper():match("LVL%s*(%d+)%s*/%s*(%d+)")
                if a then
                    local card_ = l.Parent
                    for _ = 1, 3 do
                        if not card_ then break end
                        local nameTxt
                        for _, d in ipairs(card_:GetDescendants()) do
                            if d:IsA("TextLabel") and d ~= l and #d.Text > 2 and not d.Text:upper():find("LVL") and not d.Text:find("%d") then nameTxt = d.Text; break end
                        end
                        if nameTxt then
                            local k = nm(nameTxt)
                            res[k] = res[k] or { notMax = 0, total = 0 }
                            res[k].total += 1
                            if tonumber(a) < tonumber(b) then res[k].notMax += 1 end
                            break
                        end
                        card_ = card_.Parent
                    end
                end
            end
        end
        return res
    end
    local function tryUp(m, gl)
        local before = getCash()
        local lv0 = towerLevel(m)
        local ok, a, b = pcall(function() return R.Upgrade:InvokeServer(m) end)
        if ok and (textSaysMax(a) or textSaysMax(b)) then
            maxed[m] = os.clock(); toast(unitNameOf(m) .. " อัปเต็มแล้ว (เกมแจ้ง) • ไปตัวอื่น", Theme.Accent2); return false
        end
        -- รอดูผลนานขึ้น (เงินในเกมอัปเดตช้า): สำเร็จ = เงินลด หรือ เลเวลขึ้น หรือ เกมตอบ true
        local success = ok and a == true
        if not success and not (ok and a == false) then
            for _ = 1, 10 do
                task.wait(0.1)
                local lv1 = towerLevel(m)
                if getCash() < before or (lv0 and lv1 and lv1 > lv0) then success = true; break end
            end
        end
        if success then
            local spent = before - getCash()
            if spent > 0 then lastCost[m] = spent end
            fails[m], maxed[m] = 0, nil
            return true
        end
        fails[m] = (fails[m] or 0) + 1
        local lv, mx = towerLevel(m)
        local g = gl[nm(unitNameOf(m))]
        local cash = getCash()
        if lv and mx then
            if lv >= mx then maxed[m] = os.clock(); toast(unitNameOf(m) .. " อัปเต็มแล้ว (" .. lv .. "/" .. mx .. ") • ไปตัวอื่น", Theme.Accent2) end
        elseif g and g.notMax == 0 and g.total > 0 then
            maxed[m] = os.clock(); toast(unitNameOf(m) .. " อัปเต็มแล้ว (MAX ในหน้า UNITS) • ไปตัวอื่น", Theme.Accent2)
        elseif not (g and g.notMax > 0) and fails[m] >= 8 and ((lastCost[m] and cash >= lastCost[m] * 4) or (not lastCost[m] and cash >= 80000)) then
            -- ไม่มีข้อมูลเลเวลเลย: เดาจากกดไม่ขึ้นหลายครั้งทั้งที่เงินเหลือมาก (ตรวจซ้ำทุก 30 วิ)
            maxed[m] = os.clock(); toast(unitNameOf(m) .. " น่าจะเต็มแล้ว • จะลองใหม่ใน 30 วิ", Theme.Accent2)
        end
        return false
    end
    while gui.Parent do
        -- ทำงานตลอดแมตช์ (ไม่ต้องรอมาโคร): มาโครจบ/หยุดแล้วก็ยังอัปต่อจนเต็มทุกตัว
        local active = Settings.AutoUpgrade and inMatch() and R.Upgrade and not State.Recording and not State.ResultsOpen()
        if active and not State.WaitingPlace and not State.WaitingUpgrade then
            local okLoop, err = pcall(function()
                local folder, p, mine, todo = workspace:FindFirstChild("Towers"), myPrefix(), {}, {}
                if folder then
                    for _, m in ipairs(folder:GetChildren()) do
                        if m:IsA("Model") and m.Name:sub(1, #p) == p then
                            table.insert(mine, m)
                            -- ตัวที่จดว่าเต็ม: ลองซ้ำทุก 2 นาที เผื่อเดาผิด
                            if not maxed[m] or os.clock() - maxed[m] > 30 then table.insert(todo, m) end
                        end
                    end
                end
                if #mine == 0 then return end
                if #todo == 0 then
                    if not allMaxedSaid then allMaxedSaid = true; toast("อัปเต็มครบทุกตัวแล้ว (" .. #mine .. " ตัว) ✅", Theme.Green) end
                    setStatus("อัปเต็มครบทุกตัวแล้ว " .. #mine .. " ตัว • รอแมตช์จบ")
                    return
                end
                allMaxedSaid = false
                if Settings.AutoUpOrder == "Cycle" then
                    idx = (idx % #todo) + 1
                    todo = { todo[idx] }
                elseif Settings.AutoUpOrder == "Afford" then
                    table.sort(todo, function(x, y) return (lastCost[x] or 0) < (lastCost[y] or 0) end) -- ตัวที่ราคาอัปถูกกว่าก่อน
                else
                    -- Focus: สุ่มลำดับใหม่ทุกหนึ่งรอบสแกน ด้วย RNG ของ Luau
                    -- ใช้ Fisher-Yates เพื่อให้ทุกตัวมีโอกาสขึ้นต้น/ถูกเลือกใกล้เคียงกัน
                    for i = #todo, 2, -1 do
                        local j = upgradeRng:NextInteger(1, i)
                        todo[i], todo[j] = todo[j], todo[i]
                    end
                end
                if not State.GlAt or os.clock() - State.GlAt > 2 then State.Gl, State.GlAt = guiLevels(), os.clock() end -- สแกนหน้า UNITS ทุก 2 วิ
                local ups, gl = 0, State.Gl
                for _, m in ipairs(todo) do
                    if not Settings.AutoUpgrade or State.WaitingPlace or State.WaitingUpgrade then break end
                    if m.Parent and tryUp(m, gl) then ups += 1 end
                end
                local left = 0
                for _, m in ipairs(mine) do if not maxed[m] then left += 1 end end
                if ups > 0 or not State.WaitingPlace then
                    setStatus("อัปอัตโนมัติ: ยังไม่เต็ม " .. left .. "/" .. #mine .. " ตัว" .. (ups > 0 and (" • รอบนี้อัป " .. ups) or " • รอเงิน"))
                end
            end)
            if not okLoop then warn("[Macro] อัปอัตโนมัติ error:", err) end
            task.wait(0.3)
        else
            if not inMatch() or State.ResultsOpen() then maxed, lastCost, fails, allMaxedSaid = {}, {}, {}, false end -- จบแมตช์: เริ่มนับใหม่รอบหน้า
            task.wait(0.5)
        end
    end
end)

-- หน้าโหวตความยาก (HUD.DifficultyVote.Panel.Cards): ขึ้นเมื่อไร รอตามที่ตั้ง แล้วเลือกให้เอง (ไม่ต้องมีมาโคร)
-- กดการ์ด + ส่งโหวตตรง ซ้ำทุก 2 วิจนหน้าโหวตหาย → แล้วตั้งความเร็วเกม
task.spawn(function()
    local seenAt, lastTry, tries, voted = nil, 0, 0, false
    while gui.Parent do
        task.wait(0.4)
        local ok, e = pcall(function()
            local dv = guiPath("HUD", "DifficultyVote")
            local open = dv and visibleOnScreen(dv)
            local want = Settings.Difficulty
            if open and inMatch() and want ~= "" then
                seenAt = seenAt or os.clock()
                -- ตรวจด่าน + โหลดมาโคร Config ให้เสร็จก่อน แล้วค่อยเลือกความยาก (รอสูงสุด 15 วิ)
                if not State.MapReady and os.clock() - seenAt < 15 then
                    setStatus("หน้าโหวตความยาก: รอตรวจด่าน/โหลดมาโครก่อน...")
                    return
                end
                local from = math.max(seenAt, State.MapReadyAt or seenAt)
                local left = 5 - (os.clock() - from) -- หาด่านเจอแล้ว 5 วิค่อยเลือก (มาโครโหลดและพร้อมวาง)
                if left > 0 then setStatus("หน้าโหวตความยาก: จะเลือก " .. want .. " ใน " .. math.ceil(left) .. " วิ"); return end
                if os.clock() - lastTry < 2 or tries >= 15 then return end
                lastTry, tries = os.clock(), tries + 1
                -- 1) กดการ์ดความยากในหน้าโหวต (หาจากชื่อการ์ด หรือข้อความบนการ์ด)
                local cards = dv:FindFirstChild("Panel") and dv.Panel:FindFirstChild("Cards")
                local target
                if cards then
                    local w = want:lower()
                    for _, c in ipairs(cards:GetChildren()) do
                        if c:IsA("GuiObject") then
                            local hit = c.Name:lower():find(w, 1, true)
                            if not hit then
                                for _, d in ipairs(c:GetDescendants()) do
                                    if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Text:lower():find(w, 1, true) then hit = true; break end
                                end
                            end
                            if hit then target = c; break end
                        end
                    end
                end
                if target then clickButton(target) end
                -- 2) ส่งโหวตตรง (สำรอง)
                if R.Difficulty then pcall(function() R.Difficulty:FireServer(want) end) end
                -- 3) ปุ่มยืนยัน/โหวต ถ้ามี
                for _, d in ipairs(dv:GetDescendants()) do
                    if d:IsA("GuiButton") and visibleOnScreen(d) then
                        local t = ((d:IsA("TextButton") and d.Text or "") .. " " .. d.Name):lower()
                        if t:find("confirm", 1, true) or t:find("vote", 1, true) or t:find("ready", 1, true) or t:find("start", 1, true) then clickButton(d); break end
                    end
                end
                voted = true
                setStatus("เลือกความยาก " .. want .. " แล้ว (ครั้งที่ " .. tries .. ") • รอหน้าโหวตปิด")
            elseif not open then
                if voted then
                    voted = false
                    toast("เลือกความยาก " .. want .. " แล้ว", Theme.Accent2)
                    if Settings.GameSpeed > 0 and not State.Playing and not autoCountdown then -- มีมาโครเล่นอยู่ = มาโครตั้งเองหลังวางตัว
                        task.delay(1, function()
                            applySpeed(); task.wait(3); applySpeed() -- ส่งซ้ำอีกครั้งเผื่อครั้งแรกเกมยังไม่รับ
                            toast("ตั้งความเร็ว " .. Settings.GameSpeed .. "x", Theme.Accent)
                        end)
                    end
                end
                seenAt, tries = nil, 0
            end
        end)
        if not ok then warn("[Macro] โหวตความยาก error:", e) end
    end
end)

-- คิว/เล่นซ้ำทำงานอยู่: ต่อเวลา "ทำงานต่อหลังย้ายเซิร์ฟ" เรื่อยๆ (บางครั้งเกมย้ายเซิร์ฟโดยไม่แจ้งสคริปต์ คิวจะได้ไม่ปิดเองในเซิร์ฟใหม่)
task.spawn(function()
    while gui.Parent do
        if Settings.PlayEnabled or Settings.ReplayActive or Settings.ReplayPending then
            Settings.ResumeUntil = os.time() + 300; saveSettings()
        end
        task.wait(30)
    end
end)

-- ปฏิเสธเทรด
task.spawn(function()
    while gui.Parent do
        if Settings.AutoDeclineTrade then
            local card_ = guiPath("TradePrompt", "Card")
            if card_ and card_.Visible then
                local dec = card_:FindFirstChild("Decline")
                if dec and clickButton(dec) then toast("ปฏิเสธเทรดให้แล้ว", Theme.Sub) end
                task.wait(1)
            end
        end
        task.wait(0.5)
    end
end)

-- รับรางวัลเวลาเล่นอัตโนมัติ
task.spawn(function()
    while gui.Parent do
        task.wait(8)
        if inLobby() then
            if Settings.AutoClaimPlaytime then claimPlaytime(true) end
            if Settings.AutoClaimPass then claimPass(true) end
        end
        task.wait(292)
    end
end)

----------------------------------------------------------------------
-- ย่อ / ปิด / ลาก / ปุ่มลัด
----------------------------------------------------------------------
local minimized = false
minBtn.MouseButton1Click:Connect(function()
    minimized = not minimized
    tween(main, 0.25, { Size = minimized and UDim2.new(0, WIN_W, 0, 46) or UDim2.new(0, WIN_W, 0, WIN_H) })
    minBtn.Text = minimized and "+" or "–"
end)
closeBtn.MouseButton1Click:Connect(function()
    State.Playing, State.Recording, autoCountdown = false, false, false
    if afkConn then afkConn:Disconnect() end
    if typeof(setfpscap) == "function" and Settings.FpsCap then setfpscap(0) end
    tween(main, 0.2, { Size = UDim2.new(0, WIN_W, 0, 0) })
    task.wait(0.22); gui:Destroy()
end)
do
    local dragging, dragStart, startPos
    header.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging, dragStart, startPos = true, input.Position, main.Position
            input.Changed:Connect(function() if input.UserInputState == Enum.UserInputState.End then dragging = false end end)
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local d = input.Position - dragStart
            main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end)
end
UserInputService.InputBegan:Connect(function(input, gp)
    if not gp and input.KeyCode == Enum.KeyCode.RightControl and gui.Parent then main.Visible = not main.Visible end
end)

----------------------------------------------------------------------
-- เริ่มต้น
----------------------------------------------------------------------
selectTab("Main")
if Settings.LastMacro ~= "" then loadMacro(Settings.LastMacro) end
refreshMacroSelect(); refreshSteps(); refreshConfig(); refreshPlaylist(); renderQueueBtn(); setPill()
main.Size = UDim2.new(0, WIN_W, 0, 0)
tween(main, 0.35, { Size = UDim2.new(0, WIN_W, 0, WIN_H) })
toast("Macro Studio v3.9 (12 ธ.ค. 04:20) พร้อมใช้งาน • " .. SaveInfo.loaded, Theme.Accent)
if SaveInfo.ok == false then toast("⚠ เซฟการตั้งค่าไม่ติด: " .. tostring(SaveInfo.err), Theme.Red) end
if Settings.PlayEnabled and #Settings.Playlist > 0 then
    toast("คิวทำต่อจากเซิร์ฟก่อน • ด่าน " .. Settings.PlayIndex .. "/" .. #Settings.Playlist, Theme.Accent2)
end

-- เข้าแมตช์แล้วเริ่มมาโครเอง: ตรวจด่านจากแผนที่จริง → ใช้มาโครที่ตั้งในหน้า Config ของด่านนั้น
-- เรียกตอนเปิดสคริปต์ และเช็กซ้ำทุก 3 วิ (เปิดสคริปต์กลางแมตช์ / ตั้ง Config ทีหลัง / เกมเริ่มใหม่ในเซิร์ฟเดิม ก็เริ่มเอง)
State.AutoStart = function(waitLong)
        -- รู้ด่านจากแผนที่จริง: ในแมตช์มีโมเดลชื่อด่านใน Workspace (เช่น Workspace.IsolatedDesert ที่มี PortalGun อยู่ข้างใน)
        -- แผนที่อาจโหลดช้า: รอได้ถึง 30 วิ ไม่งั้นจะใช้ชื่อด่านเก่าจากแมตช์ก่อน แล้วโหลดมาโครผิดด่าน
        local mapModel
        for tryN = 1, (waitLong and 20 or 1) do
            for _, c in ipairs(workspace:GetChildren()) do
                if c:IsA("Model") and c.Name ~= "CraftingStation" and (c:FindFirstChild("PortalGun") or c:FindFirstChild("PortalGun", true)) then mapModel = c; break end
            end
            if mapModel then break end
            if not waitLong then break end
            if tryN >= 4 and Settings.PendingMap ~= "" and Settings.MapNames[Settings.PendingMap] then break end -- รู้ด่านอยู่แล้ว ไม่ต้องรอนาน (2 วิ)
            setStatus("กำลังหาว่าอยู่ด่านไหน...")
            task.wait(0.5)
        end
        -- หาแผนที่ไม่เจอ: ใช้ด่านที่สคริปต์รู้อยู่แล้ว (ด่านที่เปิดห้องไว้ = ที่โชว์บนการ์ดสถานะ) แทน
        if not mapModel and not State.ForceMap and Settings.PendingMap ~= "" and Settings.MapNames[Settings.PendingMap] then
            State.ForceMap = Settings.PendingMap
        end
        if not mapModel and State.ForceMap then mapModel = workspace end -- หาแผนที่ไม่เจอ แต่ผู้เล่นเลือกเองในหน้า Config ว่าด่านนี้คือด่านไหน
        if not mapModel then
            State.InGameMap = nil
            if waitLong and not State.MapReady then State.MapReady, State.MapReadyAt = true, os.clock() end
            if waitLong then toast("หาแผนที่ด่านไม่เจอ • ไปหน้า Config แล้วเลือก \"ด่านนี้คือ\" เอง", Theme.Yellow) end
            return
        end
        if State.AutoFor == mapModel then return end -- แมตช์นี้จัดการไปแล้ว (เล่นแล้ว/ยกเลิกแล้ว)
        do
            -- จับคู่ชื่อแผนที่ในแมตช์ → ด่านในหน้า Config (ไม่ต้องตรงตัวอักษรเป๊ะ)
            local cName = mapModel.Name
            local function norm(x) return tostring(x):lower():gsub("[^%w]", "") end
            local id
            if mapModel == workspace then id = State.ForceMap; cName = "(หาไม่เจอ)" else id = Settings.MapAlias[cName] end
            if id and not Settings.MapNames[id] then id = nil end
            if not id and Settings.MapNames[cName] then id = cName end
            if not id then
                for k, lbl in pairs(Settings.MapNames) do
                    if norm(k) == norm(cName) or norm(lbl) == norm(cName) then id = k; break end
                end
            end
            if not id then
                -- ดูจากตัวหนังสือบนจอเกม: มีชื่อด่าน (เช่น D-716) โชว์อยู่ที่ไหนไหม
                local pg = player:FindFirstChild("PlayerGui")
                if pg then
                    for _, d in ipairs(pg:GetDescendants()) do
                        if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Text ~= "" and #d.Text < 60 and visibleOnScreen(d) then
                            local full = d:GetFullName()
                            if not (full:find("MatchConsole") or full:find("Quest") or d:IsDescendantOf(gui)) then
                                local t = norm(d.Text)
                                for k, lbl in pairs(Settings.MapNames) do
                                    local nl = norm(lbl)
                                    if #nl >= 4 and t:find(nl, 1, true) then id = k; break end
                                end
                            end
                        end
                        if id then break end
                    end
                    if id then Settings.MapAlias[cName] = id; toast("จำด่าน: แผนที่ " .. cName .. " = " .. mapLabel(id) .. " (จากชื่อบนจอ)", Theme.Accent2) end
                end
            end
            local prev, recent = Settings.PendingMap, os.time() - (Settings.PendingAt or 0) < 900
            if not id and prev:sub(1, 6) == "label:" and Settings.MapNames[prev] then
                -- เปิดห้องจากด่านที่ยังใช้ชื่อชั่วคราว (เช่น label:A-212) → ผูกกับชื่อจริงในแมตช์ ย้ายมาโครที่ตั้งไว้มาด้วย
                local lbl = Settings.MapNames[prev]
                Settings.MapNames[prev] = nil
                Settings.MapNames[cName] = lbl
                if Settings.MapConfig[prev] then Settings.MapConfig[cName] = Settings.MapConfig[prev]; Settings.MapConfig[prev] = nil end
                for k, v in ipairs(Settings.Playlist) do if v == prev then Settings.Playlist[k] = cName end end
                if Settings.LobbyMap == prev then Settings.LobbyMap = cName end
                toast("จำด่าน: " .. lbl .. " = " .. cName, Theme.Accent2)
                id = cName
            elseif not id and recent and prev ~= "" and Settings.MapNames[prev] then
                -- ชื่อแผนที่ในแมตช์ไม่ตรงกับชื่อที่จำไว้ แต่เพิ่งเปิดห้องด่านนี้ → จำว่าเป็นด่านเดียวกัน
                Settings.MapAlias[cName] = prev
                toast("จำด่าน: แผนที่ " .. cName .. " = " .. mapLabel(prev), Theme.Accent2)
                id = prev
            elseif not id then
                Settings.MapNames[cName] = cName
                id = cName
            end
            State.InGameMap = cName
            if not State.MapReady then State.MapReady, State.MapReadyAt = true, os.clock() end -- ตรวจด่านเสร็จ → หน้าโหวตความยากเลือกต่อได้
            -- รีเฟรชหน้าจอเฉพาะตอนข้อมูลเปลี่ยน (ไม่งั้นช่องเลือกที่กางอยู่จะหุบเองทุก 3 วิ)
            local sig = id .. "|" .. tostring(Settings.MapNames[id]) .. "|" .. tostring(Settings.MapAlias[cName])
            if Settings.PendingMap ~= id or State.MapSig ~= sig then
                Settings.PendingMap, State.MapSig = id, sig
                saveSettings(); refreshConfig(); pcall(function() mapCycler.Render(); refreshPlaylist() end)
            end
        end
        -- คิวเปิดอยู่ → คิวเป็นคนเลือกมาโคร (ตามด่านที่ตรวจเจอจริงด้านบน)
        if Settings.PlayEnabled then State.AutoFor = mapModel; startQueueHere(); return end
        voteDifficulty()
        -- เลือกมาโครที่จะเล่นเอง (ตรงด่านเท่านั้น):
        -- 1) ด่านนี้ตั้งมาโครในหน้า Config ไว้  2) เล่นอีกครั้งของด่านเดียวกัน  3) เปิด "เล่นมาโครล่าสุดเอง" ไว้
        local cfgMacro = Settings.PendingMap ~= "" and mapCfg(Settings.PendingMap).Macro or ""
        local which
        if cfgMacro ~= "" and Settings.ConfigAutoStart then
            which = cfgMacro
        elseif Settings.ReplayActive and Settings.EndAction == "Replay" and Settings.ReplayMacro ~= "" and Settings.ReplayMap ~= "" and Settings.ReplayMap == Settings.PendingMap then
            which = Settings.ReplayMacro
        elseif Settings.AutoPlay and Settings.LastMacro ~= "" then
            which = Settings.LastMacro
        end
        if not which then
            -- ยังไม่ตั้งมาโคร: บอกครั้งเดียว • ไปตั้งในหน้า Config ตอนนี้ก็ได้ จะเริ่มเองภายในไม่กี่วิ
            if State.NoCfgFor ~= mapModel and Settings.PendingMap ~= "" then
                State.NoCfgFor = mapModel
                setStatus("ด่าน " .. mapLabel(Settings.PendingMap) .. " (แผนที่ " .. tostring(State.InGameMap) .. ")" .. (cfgMacro ~= "" and " มีมาโคร Config แต่ปิดเริ่มเองไว้" or " ยังไม่ได้ตั้งมาโคร (หน้า Config) • ตั้งตอนนี้ได้ จะเริ่มเอง"))
            end
            return
        end
        State.AutoFor = mapModel
        if not loadMacro(which) then
            toast("ไม่เจอไฟล์มาโคร \"" .. which .. "\" ในโฟลเดอร์ PortalTD_Macros • ลองกด ⟳ แล้วเลือกใน Config ใหม่", Theme.Red); return
        end
        if #State.Macro == 0 then toast("มาโคร " .. which .. " ว่าง (0 ขั้น) • อัดใหม่ก่อน", Theme.Red); return end
        refreshMacroSelect(); refreshSteps()
        autoCountdown = true
        for s = 5, 1, -1 do
            if not autoCountdown or not gui.Parent then return end
            setStatus("จะเล่น " .. State.Name .. " (" .. mapLabel(Settings.PendingMap) .. ") ใน " .. s .. " วิ")
            playBtn.Text = "✕  ยกเลิก (" .. s .. ")"
            task.wait(1)
        end
        if autoCountdown then autoCountdown = false; startPlaying() end
end

task.spawn(function()
    -- รอให้รู้ว่าอยู่ Lobby หรือแมตช์
    local ls = player:WaitForChild("leaderstats", 20)
    if not ls then return end
    task.wait(2)
    if inMatch() then
        State.AutoBusy = true
        local ok, e = pcall(State.AutoStart, true)
        State.AutoBusy = false
        if not ok then warn("[Macro] เริ่มมาโครเอง error:", e) end
    elseif Settings.PlayEnabled then
        startQueueHere()
    elseif inLobby() and Settings.ReplayPending and Settings.PendingMap ~= "" then
        local id = Settings.PendingMap
        Settings.ReplayPending = false; saveSettings()
        for s = 5, 1, -1 do
            if Settings.EndAction ~= "Replay" or not gui.Parent then return end
            setStatus("เล่นอีกครั้ง: เปิดห้อง " .. mapLabel(id) .. " ใน " .. s .. " วิ")
            task.wait(1)
        end
        if Settings.EndAction == "Replay" then openRoom(id) end
    end
end)

-- เช็กซ้ำทุก 3 วิ: อยู่ในแมตช์ ยังไม่ได้เล่น → เริ่มมาโคร Config ของด่านนี้เอง
task.spawn(function()
    task.wait(8)
    while gui.Parent do
        task.wait(3)
        local r = guiPath("HUD", "Results")
        if State.ResultsOpen() then
            State.AutoFor, State.NoCfgFor, State.ForceMap, State.MapReady = nil, nil, nil, false -- แมตช์จบ: เกมใหม่ (Play Again ในเซิร์ฟเดิม) จะเริ่มเองได้อีก
        elseif inMatch() and not State.Playing and not State.Recording and not autoCountdown and not State.AutoBusy then
            State.AutoBusy = true
            local ok, e = pcall(State.AutoStart, false)
            State.AutoBusy = false
            if not ok then warn("[Macro] เริ่มมาโครเอง error:", e) end
        end
    end
end)

-- ด่านทั้งหมดในจอเลือกด่าน: เพิ่มเข้ารายการเลือกให้เลย (ด่านที่ยังไม่รู้ชื่อในระบบใช้ชื่อชั่วคราว "label:<ชื่อบนปุ่ม>")
task.spawn(function()
    while gui.Parent do -- ปุ่มด่านอาจถูกสร้างตอนจอเลือกด่านเปิดครั้งแรก: เช็กเรื่อยๆ จนเจอ
        local rows = mapRows()
        if #rows > 0 then
            local known, added = {}, 0
            for _, lbl in pairs(Settings.MapNames) do known[lbl] = true end
            for _, r in ipairs(rows) do
                if not known[r.label] then Settings.MapNames["label:" .. r.label] = r.label; known[r.label] = true; added += 1 end
            end
            if added > 0 then
                saveSettings(); mapCycler.Render(); refreshConfig()
                toast("เพิ่มด่านจากจอเลือกด่าน " .. added .. " ด่าน", Theme.Accent2)
            end
            return
        end
        task.wait(3)
    end
end)

-- ออกจากหน้า AFK อัตโนมัติ: เกมส่งผู้เล่นที่ยืนนิ่งนานๆ ไปโลก AFK → กดปุ่ม LOBBY ให้ (ไม่ได้ค่อยย้ายเซิร์ฟเอง)
task.spawn(function()
    task.wait(5)
    while gui.Parent do
        if inAfkWorld() and (Settings.AutoJoin or Settings.PlayEnabled or Settings.ReplayActive or Settings.ReplayPending) then
            setStatus("อยู่หน้า AFK • กำลังกลับ Lobby...")
            local pg, clicked = player:FindFirstChild("PlayerGui"), false
            if pg then
                for _, b in ipairs(pg:GetDescendants()) do
                    if b:IsA("GuiButton") and visibleOnScreen(b) then
                        local t = b:IsA("TextButton") and b.Text or ""
                        if t == "" then local l = b:FindFirstChildWhichIsA("TextLabel", true); t = l and l.Text or "" end
                        if t:lower():find("lobby") or b.Name:lower():find("lobby") then
                            clicked = clickButton(b); break
                        end
                    end
                end
            end
            task.wait(clicked and 10 or 1)
            if inAfkWorld() then teleportLobby() end
            task.wait(20)
        else
            task.wait(3)
        end
    end
end)

-- กันโดนส่งไปหน้า AFK (1): ป๊อปอัปชวนไป AFK (Frames.AfkPrompt) เด้งใน Lobby → ปิดให้ ไม่กด GO
task.spawn(function()
    while gui.Parent do
        task.wait(1)
        local prompt = guiPath("Frames", "AfkPrompt")
        if prompt and prompt.Visible and inLobby() and (Settings.AutoJoin or Settings.PlayEnabled or Settings.ReplayActive or Settings.ReplayPending) then
            local closeBtn
            for _, b in ipairs(prompt:GetDescendants()) do
                if b:IsA("GuiButton") and b.Name ~= "Go" then
                    local n = (b.Name .. " " .. (b:IsA("TextButton") and b.Text or "")):lower()
                    local t = (b:IsA("TextButton") and b.Text or ""):lower()
                    if n:find("close") or n:find("cancel") or n:find("no thanks") or b.Name:lower() == "no" or t == "no" or t == "x" or b.Name:lower() == "x" or n:find("back") then closeBtn = b; break end
                end
            end
            closeBtn = closeBtn or guiPath("Frames", "Backdrop")
            if closeBtn and clickButton(closeBtn) then
                setStatus("ปิดป๊อปอัปชวนไปหน้า AFK ให้แล้ว")
            else
                prompt.Visible = false -- กดไม่ได้: ซ่อนป๊อปอัปไว้ก่อน
            end
            task.wait(2)
        end
    end
end)

-- กันโดนส่งไปหน้า AFK (2): ตอนรอใน Lobby (ระบบอัตโนมัติเปิดอยู่) ให้ตัวละครกระโดดเบาๆ ทุก 90 วิ
task.spawn(function()
    while gui.Parent do
        task.wait(90)
        if Settings.AntiAfk and inLobby() and (Settings.AutoJoin or Settings.PlayEnabled) then
            local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
            if hum then hum.Jump = true end
        end
    end
end)

-- เข้าห้องอัตโนมัติ: อยู่ Lobby + ยังไม่มีห้อง → เปิดห้องให้เอง (ไม่สำเร็จจะลองใหม่ทุก 15 วิ)
task.spawn(function()
    task.wait(6)
    while gui.Parent do
        local party = guiPath("HUD", "Party")
        local inParty = party and party.Visible
        if Settings.AutoJoin and not Settings.PlayEnabled and not Settings.ReplayPending and inLobby() and not inParty and not openRoomBusy then
            for s = 3, 1, -1 do
                if not Settings.AutoJoin or not gui.Parent then break end
                setStatus("เข้าห้องอัตโนมัติ: เปิดห้อง " .. mapLabel(Settings.LobbyMap) .. " ใน " .. s .. " วิ")
                task.wait(1)
            end
            if Settings.AutoJoin and inLobby() then openRoom() end
            task.wait(15)
        else
            task.wait(1)
        end
    end
end)
