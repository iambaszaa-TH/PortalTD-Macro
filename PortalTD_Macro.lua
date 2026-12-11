--[[
    PortalTD_Scanner - สคริปต์ตรวจข้อมูลเกม (ใช้ครั้งเดียวเพื่อหาข้อมูล)
    วิธีใช้:
      1) เข้าแมตช์ Portal TD แล้วรันสคริปต์นี้
      2) เล่นตามปกติ: วางยูนิต / อัปเกรด / ขาย / ข้ามเวฟ / เปลี่ยนโหมดเป้า อย่างละ 1-2 ครั้ง
      3) เล่นจนจบแมตช์ (ชนะหรือแพ้ก็ได้)
      4) เปิดไฟล์ PortalTD_Scan.txt ในโฟลเดอร์ workspace ของ executor แล้วส่งมา
         (ถ้า executor ไม่มีระบบไฟล์ ให้ก๊อปข้อความจาก console แทน กด F9)
         หรือใส่ WEBHOOK_URL ด้านล่าง ผลจะเด้งเข้าช่อง Discord ของคุณเองทุก 30 วินาที
]]

-- ===== ส่งผลเข้า Discord (ไม่บังคับ) =====
-- ใส่ลิงก์ Webhook ของช่อง Discord ของคุณเองตรงนี้ ผลสแกนจะถูกส่งเข้าช่องนั้นอัตโนมัติ
-- ปล่อยว่างไว้ ("") = ไม่ส่ง เก็บเป็นไฟล์อย่างเดียว
local WEBHOOK_URL = "https://discord.com/api/webhooks/1580863138260328499/XNZ-UMRR1gB3eaiR5R-H1LnvOlg94pG3xumdgOZ_QKwGSZbexRkmOTY0vd2hWvSgClfk"

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService       = game:GetService("HttpService")
local player            = Players.LocalPlayer

local LOG_FILE  = "PortalTD_Scan.txt"
local logLines  = {}
local canWrite  = typeof(writefile) == "function"

local sentUpTo = 0 -- ส่งเข้า Discord ไปถึงบรรทัดไหนแล้ว

local function log(line)
    line = os.date("[%H:%M:%S] ") .. line
    print("[Scan] " .. line)
    table.insert(logLines, line)
    if canWrite then
        pcall(writefile, LOG_FILE, table.concat(logLines, "\n"))
    end
end

-- ส่งบรรทัดใหม่เข้า Discord ทุก 30 วินาที (แบ่งข้อความละไม่เกิน 1900 ตัวอักษร)
local httpRequest = (typeof(request) == "function" and request)
    or (typeof(http_request) == "function" and http_request)
    or (syn and syn.request)

local function postToDiscord(text)
    if WEBHOOK_URL == "" or not httpRequest then return false end
    local ok = pcall(httpRequest, {
        Url = WEBHOOK_URL,
        Method = "POST",
        Headers = { ["Content-Type"] = "application/json" },
        Body = HttpService:JSONEncode({ content = "```\n" .. text .. "\n```" }),
    })
    return ok
end

local function flushToDiscord()
    if WEBHOOK_URL == "" or not httpRequest then return end
    local chunk = ""
    local i = sentUpTo + 1
    while i <= #logLines do
        local line = logLines[i]
        if #line > 1800 then line = line:sub(1, 1800) .. " ...(ตัด)" end
        if #chunk + #line + 1 > 1900 then
            postToDiscord(chunk)
            task.wait(1.5) -- กัน Discord จำกัดความถี่
            chunk = ""
        end
        chunk = (chunk == "" and line) or (chunk .. "\n" .. line)
        sentUpTo = i
        i += 1
    end
    if chunk ~= "" then postToDiscord(chunk) end
end

task.spawn(function()
    if WEBHOOK_URL == "" then return end
    if not httpRequest then
        warn("[Scan] executor นี้ส่งเข้า Discord ไม่ได้ (ไม่มีคำสั่ง request)")
        return
    end
    while task.wait(30) do
        pcall(flushToDiscord)
    end
end)

-- ===== แปลงข้อมูลให้อ่านง่าย =====
local function fmtNum(n) return string.format("%.2f", n) end

local function describe(v, depth)
    depth = depth or 0
    local t = typeof(v)
    if t == "Instance" then
        return "Instance<" .. v.ClassName .. ">(" .. v:GetFullName() .. ")"
    elseif t == "CFrame" then
        local p = v.Position
        return "CFrame(" .. fmtNum(p.X) .. ", " .. fmtNum(p.Y) .. ", " .. fmtNum(p.Z) .. ")"
    elseif t == "Vector3" then
        return "Vector3(" .. fmtNum(v.X) .. ", " .. fmtNum(v.Y) .. ", " .. fmtNum(v.Z) .. ")"
    elseif t == "string" then
        return string.format("%q", v)
    elseif t == "table" then
        if depth >= 3 then return "{...}" end
        local parts, n = {}, 0
        for k, val in pairs(v) do
            n += 1
            if n > 15 then table.insert(parts, "..."); break end
            table.insert(parts, "[" .. describe(k, depth + 1) .. "]=" .. describe(val, depth + 1))
        end
        return "{" .. table.concat(parts, ", ") .. "}"
    else
        return t .. "(" .. tostring(v) .. ")"
    end
end

-- ===== 1) ข้อมูลเงิน / เวฟ ที่เห็นได้ตอนเริ่ม =====
log("===== เริ่มสแกน | PlaceId: " .. game.PlaceId .. " | GameId: " .. game.GameId .. " =====")

local ls = player:FindFirstChild("leaderstats")
if ls then
    for _, v in ipairs(ls:GetChildren()) do
        log("leaderstats." .. v.Name .. " = " .. tostring(v.Value))
    end
else
    log("ไม่พบ leaderstats")
end

-- หา Value ที่ชื่อคล้ายเงิน/เวฟ ใน workspace, ReplicatedStorage และตัวผู้เล่น
local keywords = { "cash", "money", "coin", "gold", "wave", "round", "yen", "gem" }
local function looksInteresting(name)
    name = name:lower()
    for _, k in ipairs(keywords) do
        if name:find(k) then return true end
    end
    return false
end

local watched = {}
local function scanValues(root, maxDepth)
    local function walk(obj, d)
        if d > maxDepth then return end
        for _, c in ipairs(obj:GetChildren()) do
            if c:IsA("ValueBase") and looksInteresting(c.Name) and not watched[c] then
                watched[c] = true
                log("พบค่า: " .. c:GetFullName() .. " = " .. tostring(c.Value))
                c.Changed:Connect(function(newVal)
                    log("ค่าเปลี่ยน: " .. c:GetFullName() .. " -> " .. tostring(newVal))
                end)
            end
            walk(c, d + 1)
        end
    end
    pcall(walk, root, 0)
end

scanValues(player, 4)
scanValues(workspace, 3)
scanValues(ReplicatedStorage, 3)

-- Attribute ของผู้เล่น (บางเกมเก็บเงินไว้ตรงนี้)
for name, val in pairs(player:GetAttributes()) do
    log("Player attribute: " .. name .. " = " .. tostring(val))
end
player.AttributeChanged:Connect(function(name)
    log("Player attribute เปลี่ยน: " .. name .. " -> " .. tostring(player:GetAttribute(name)))
end)

-- ===== 2) หน้าจอ / เมนู / ปุ่มกดค้าง (ใช้หาระบบเข้าห้องและจอจบแมตช์) =====
local pg = player:WaitForChild("PlayerGui")
for _, g in ipairs(pg:GetChildren()) do
    if g.Name ~= "SurfaceGui" then log("GUI ที่มีตอนเริ่ม: " .. g.Name) end
end
pg.ChildAdded:Connect(function(g)
    log("GUI ใหม่เด้งขึ้น: " .. g.Name)
end)

-- เมนูที่เปิด/ปิด (เช่น หน้าเลือกด่าน, เลือกจำนวนผู้เล่น, จอจบเกม)
local function watchVisibility(obj)
    if obj:IsA("GuiObject") and (obj:IsA("Frame") or obj:IsA("ScrollingFrame") or obj:IsA("ImageLabel")) then
        local depth, p = 0, obj.Parent
        while p and p ~= pg do depth += 1; p = p.Parent end
        if depth <= 3 then
            obj:GetPropertyChangedSignal("Visible"):Connect(function()
                if obj.Visible then log("เมนูเปิด: " .. obj:GetFullName()) end
            end)
        end
    end
end
for _, d in ipairs(pg:GetDescendants()) do watchVisibility(d) end

pg.DescendantAdded:Connect(function(d)
    watchVisibility(d)
    if d:IsA("TextLabel") or d:IsA("TextButton") then
        task.defer(function()
            local txt = (d.Text or ""):lower()
            if txt:find("victory") or txt:find("defeat") or txt:find("game over") or txt:find("replay")
                or txt:find("play again") or txt:find("lobby") or txt:find("return")
                or txt:find("ชนะ") or txt:find("แพ้") then
                log("ข้อความน่าสนใจ: \"" .. d.Text .. "\" ที่ " .. d:GetFullName())
            end
        end)
    end
end)

-- ปุ่มที่ผู้เล่นกดในเมนู (บอกชื่อปุ่มและข้อความบนปุ่ม)
local function watchButton(b)
    if b:IsA("GuiButton") then
        b.Activated:Connect(function()
            local label = b:IsA("TextButton") and b.Text or ""
            if label == "" then
                local t = b:FindFirstChildWhichIsA("TextLabel", true)
                label = t and t.Text or ""
            end
            log("กดปุ่ม: " .. b:GetFullName() .. (label ~= "" and (" [" .. label .. "]") or ""))
        end)
    end
end
for _, d in ipairs(pg:GetDescendants()) do watchButton(d) end
pg.DescendantAdded:Connect(watchButton)

-- ปุ่มกดค้าง E (ProximityPrompt) เช่น ประตูหรือพอร์ทัลเข้าด่าน
local PPS = game:GetService("ProximityPromptService")
PPS.PromptTriggered:Connect(function(prompt)
    log("กดปุ่มค้าง (Prompt): " .. prompt:GetFullName() .. " [" .. prompt.ActionText .. " / " .. prompt.ObjectText .. "]")
end)

-- ตำแหน่งตัวละครตอนเดินเข้าโซน/พอร์ทัล
local function watchCharacter(char)
    local hrp = char:WaitForChild("HumanoidRootPart", 10)
    if not hrp then return end
    hrp.Touched:Connect(function(part)
        local n = part.Name:lower()
        if n:find("portal") or n:find("zone") or n:find("queue") or n:find("pad") or n:find("elevator") or n:find("join") then
            log("เดินชน: " .. part:GetFullName() .. " ที่ตำแหน่ง " .. describe(hrp.Position))
        end
    end)
end
if player.Character then task.spawn(watchCharacter, player.Character) end
player.CharacterAdded:Connect(watchCharacter)

-- กำลังจะย้ายเซิร์ฟ (เข้าด่าน / กลับ Lobby)
player.OnTeleport:Connect(function(state, placeId)
    log("กำลังย้ายเซิร์ฟ: " .. tostring(state) .. " ไป PlaceId " .. tostring(placeId))
end)

-- ===== 3) ดักชื่อคำขอที่ส่งไปเซิร์ฟเวอร์ =====
-- คำขอที่ส่งถี่มาก (เช่นอัปเดตตำแหน่งเมาส์) จะพิมพ์แค่ 3 ครั้งแรก แล้วสรุปจำนวนทีหลัง
local counts = {}
local MAX_PRINT = 6

local function onRemoteCall(remote, method, args)
    local name = remote:GetFullName()
    counts[name] = (counts[name] or 0) + 1
    if counts[name] <= MAX_PRINT then
        local parts = {}
        for i = 1, (args.n or #args) do
            table.insert(parts, "  arg" .. i .. " = " .. describe(args[i]))
        end
        log("คำขอ " .. method .. " -> " .. name .. "\n" .. (#parts > 0 and table.concat(parts, "\n") or "  (ไม่มีข้อมูล)"))
    elseif counts[name] == MAX_PRINT + 1 then
        log("(" .. name .. " ส่งถี่ จะไม่พิมพ์ซ้ำแล้ว ดูจำนวนรวมตอนสรุป)")
    end
end

local hooked = false
if typeof(hookmetamethod) == "function" and typeof(getnamecallmethod) == "function" then
    local old
    old = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
        local method = getnamecallmethod()
        if (method == "FireServer" or method == "InvokeServer") and not checkcaller() then
            local args = table.pack(...)
            task.spawn(onRemoteCall, self, method, args)
        end
        return old(self, ...)
    end))
    hooked = true
elseif typeof(getrawmetatable) == "function" then
    local mt = getrawmetatable(game)
    local old = mt.__namecall
    setreadonly(mt, false)
    mt.__namecall = newcclosure(function(self, ...)
        local method = getnamecallmethod()
        if (method == "FireServer" or method == "InvokeServer") and not checkcaller() then
            local args = table.pack(...)
            task.spawn(onRemoteCall, self, method, args)
        end
        return old(self, ...)
    end)
    setreadonly(mt, true)
    hooked = true
end

log(hooked and "ดักคำขอพร้อมแล้ว เล่นได้เลย" or "executor นี้ดักคำขอไม่ได้ (ไม่มี hookmetamethod/getrawmetatable)")

-- ===== 4) สรุปทุก 60 วินาที =====
task.spawn(function()
    while task.wait(60) do
        local list = {}
        for name, n in pairs(counts) do
            table.insert(list, { name = name, n = n })
        end
        table.sort(list, function(a, b) return a.n > b.n end)
        local lines = { "----- สรุปจำนวนคำขอ -----" }
        for _, e in ipairs(list) do
            table.insert(lines, "  " .. e.n .. "x  " .. e.name)
        end
        log(table.concat(lines, "\n"))
    end
end)
