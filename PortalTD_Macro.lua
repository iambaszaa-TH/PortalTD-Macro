--[[
    PortalTD Macro Studio v2 - บันทึกและเล่นมาโคร Portal Tower Defense
    ข้อมูลเกม (จากผลสแกน 11/12/2026):
      PlaceTower / UpgradeTower / SellTower (InvokeServer)  | SkipVote, DifficultyVote (FireServer)
      ReplicatedStorage.GameSpeed (FireServer)               | เงินในแมตช์ = leaderstats.Cash
      ยูนิตของเรา = Workspace.Towers.<ชื่อผู้เล่น>_<ชื่อยูนิต>
    ปุ่มลัด: RightControl ซ่อน/แสดง (เปลี่ยนได้ในแท็บตั้งค่า)
]]

----------------------------------------------------------------------
-- บริการ / ตัวแปรหลัก
----------------------------------------------------------------------
local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService       = game:GetService("HttpService")
local UserInputService  = game:GetService("UserInputService")
local TweenService      = game:GetService("TweenService")
local VirtualUser       = game:GetService("VirtualUser")

local player  = Players.LocalPlayer
local Remotes = ReplicatedStorage:WaitForChild("Remotes", 10)
if not Remotes then
    warn("[Macro] ไม่พบ ReplicatedStorage.Remotes - รันในเกม Portal TD หรือยัง?")
    return
end

local R = {
    Place      = Remotes:FindFirstChild("PlaceTower"),
    Upgrade    = Remotes:FindFirstChild("UpgradeTower"),
    Sell       = Remotes:FindFirstChild("SellTower"),
    Skip       = Remotes:FindFirstChild("SkipVote"),
    Difficulty = Remotes:FindFirstChild("DifficultyVote"),
    Speed      = ReplicatedStorage:FindFirstChild("GameSpeed"),
}

local FOLDER        = "PortalTD_Macros"
local SETTINGS_FILE = FOLDER .. "/_settings.json"
local canFile = typeof(writefile) == "function" and typeof(readfile) == "function"
if canFile and typeof(isfolder) == "function" and not isfolder(FOLDER) then
    pcall(makefolder, FOLDER)
end

local httpRequest = (typeof(request) == "function" and request)
    or (typeof(http_request) == "function" and http_request)
    or (syn and syn.request)

----------------------------------------------------------------------
-- การตั้งค่า (เซฟเป็นไฟล์)
----------------------------------------------------------------------
local Settings = {
    AntiAfk     = true,
    Webhook     = "",
    NotifyDone  = true,
    FpsCap      = false,
    Mode        = "Hybrid",
    LastMacro   = "",
    NearbyFallback = false, -- เปิดเมื่อเปลี่ยนตัวละคร: วางจุดเดิมไม่ได้ → วางจุดรอบๆ ทันที
    NearbyRadius   = 5,     -- ห่างจากจุดเดิมได้ไม่เกินกี่หน่วย (3-10)
    Difficulty  = "",      -- "" = ใช้ตามมาโคร / Easy / Medium / Hard / Nightmare
    AutoPlay    = false,   -- เข้าแมตช์แล้วเล่นมาโครล่าสุดเอง
    AutoDelay   = 5,       -- รอกี่วินาทีก่อนเริ่มเล่นอัตโนมัติ
}

local function saveSettings()
    if canFile then pcall(writefile, SETTINGS_FILE, HttpService:JSONEncode(Settings)) end
end

local function loadSettings()
    if not canFile then return end
    if typeof(isfile) == "function" and not isfile(SETTINGS_FILE) then return end
    local ok, data = pcall(function() return HttpService:JSONDecode(readfile(SETTINGS_FILE)) end)
    if ok and type(data) == "table" then
        for k, v in pairs(data) do
            if Settings[k] ~= nil and type(v) == type(Settings[k]) then Settings[k] = v end
        end
    end
end
loadSettings()

----------------------------------------------------------------------
-- สถานะมาโคร
----------------------------------------------------------------------
local State = {
    Recording   = false,
    Playing     = false,
    Macro       = {},
    Name        = "",
    RecordStart = 0,
    PlayStart   = 0,
    StepIndex   = 0,
}

local ACTION_TH = {
    Place = "วาง", Upgrade = "อัปเกรด", Sell = "ขาย",
    Skip = "ข้ามเวฟ", Speed = "ความเร็ว", Difficulty = "โหวตด่าน",
}
local MODE_TH = { Hybrid = "เวลา+เงิน", Time = "ตามเวลา", Money = "ตามเงิน" }

----------------------------------------------------------------------
-- ตัวช่วยเกม
----------------------------------------------------------------------
local function getCash()
    local ls = player:FindFirstChild("leaderstats")
    local c = ls and ls:FindFirstChild("Cash")
    return c and c.Value or 0
end

local function v3ToTable(v) return { v.X, v.Y, v.Z } end
local function tableToV3(t) return Vector3.new(t[1], t[2], t[3]) end
local function myPrefix() return player.Name .. "_" end

local function unitNameOf(model)
    local p = myPrefix()
    if model.Name:sub(1, #p) == p then return model.Name:sub(#p + 1) end
    return model.Name
end

local function findTower(unitName, pos, maxDist, exclude)
    local folder = workspace:FindFirstChild("Towers")
    if not folder then return nil end
    local best, bestDist = nil, maxDist or 3
    local p = myPrefix()
    for _, m in ipairs(folder:GetChildren()) do
        if m:IsA("Model") and m.Name:sub(1, #p) == p
            and (not unitName or unitNameOf(m) == unitName)
            and not (exclude and exclude[m]) then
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
    local s = tostring(math.floor(n))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""))
end

local function stepText(i, s)
    local t = string.format("%d.  %s  %s", i, fmtTime(s.Time or 0), ACTION_TH[s.Action] or s.Action)
    if s.Unit then t = t .. " " .. s.Unit end
    if s.Value ~= nil then t = t .. " " .. tostring(s.Value) end
    if (s.Cost or 0) > 0 then t = t .. "  ($" .. fmtMoney(s.Cost) .. ")" end
    return t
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
    if not canFile then return false end
    local path = FOLDER .. "/" .. name .. ".json"
    if typeof(isfile) == "function" and not isfile(path) then return false end
    local ok, data = pcall(function() return HttpService:JSONDecode(readfile(path)) end)
    if not ok or type(data) ~= "table" then return false end
    State.Macro, State.Name = data, name
    Settings.LastMacro = name
    saveSettings()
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
            Url = Settings.Webhook,
            Method = "POST",
            Headers = { ["Content-Type"] = "application/json" },
            Body = HttpService:JSONEncode({
                embeds = { {
                    title = title, description = desc, color = color or 5814783,
                    footer = { text = "PortalTD Macro Studio • " .. os.date("%H:%M:%S") },
                } },
            }),
        })
    end)
end

----------------------------------------------------------------------
-- ธีม UI
----------------------------------------------------------------------
local Theme = {
    Bg       = Color3.fromRGB(18, 18, 24),
    Side     = Color3.fromRGB(24, 24, 32),
    Card     = Color3.fromRGB(30, 30, 40),
    CardHi   = Color3.fromRGB(38, 38, 50),
    Stroke   = Color3.fromRGB(55, 55, 72),
    Text     = Color3.fromRGB(235, 235, 245),
    Sub      = Color3.fromRGB(150, 150, 170),
    Accent   = Color3.fromRGB(110, 120, 255),
    Accent2  = Color3.fromRGB(170, 100, 255),
    Green    = Color3.fromRGB(70, 200, 130),
    Red      = Color3.fromRGB(235, 80, 90),
    Yellow   = Color3.fromRGB(245, 190, 70),
}

local function new(class, props, children)
    local o = Instance.new(class)
    for k, v in pairs(props or {}) do o[k] = v end
    for _, c in ipairs(children or {}) do c.Parent = o end
    return o
end
local function corner(r) return new("UICorner", { CornerRadius = UDim.new(0, r or 8) }) end
local function stroke(c, t) return new("UIStroke", { Color = c or Theme.Stroke, Thickness = t or 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }) end
local function padding(p) return new("UIPadding", { PaddingTop = UDim.new(0, p), PaddingBottom = UDim.new(0, p), PaddingLeft = UDim.new(0, p), PaddingRight = UDim.new(0, p) }) end
local function vlist(gap) return new("UIListLayout", { Padding = UDim.new(0, gap or 8), SortOrder = Enum.SortOrder.LayoutOrder }) end
local function tween(o, t, props) TweenService:Create(o, TweenInfo.new(t, Enum.EasingStyle.Quint), props):Play() end

----------------------------------------------------------------------
-- หน้าต่างหลัก
----------------------------------------------------------------------
local parentGui = (typeof(gethui) == "function" and gethui()) or game:GetService("CoreGui")
local oldGui = parentGui:FindFirstChild("PortalTD_MacroStudio")
if oldGui then oldGui:Destroy() end

local gui = new("ScreenGui", { Name = "PortalTD_MacroStudio", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = parentGui })

local isMobile = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local WIN_W, WIN_H = (isMobile and 420 or 460), (isMobile and 300 or 340)

local main = new("Frame", {
    Size = UDim2.new(0, WIN_W, 0, WIN_H),
    Position = UDim2.new(0.5, -WIN_W / 2, 0.5, -WIN_H / 2),
    BackgroundColor3 = Theme.Bg, ClipsDescendants = true, Parent = gui,
}, { corner(12), stroke(Theme.Stroke) })

-- แถบหัว
local header = new("Frame", { Size = UDim2.new(1, 0, 0, 44), BackgroundColor3 = Theme.Side, Parent = main }, { corner(12) })
new("Frame", { Size = UDim2.new(1, 0, 0, 12), Position = UDim2.new(0, 0, 1, -12), BackgroundColor3 = Theme.Side, BorderSizePixel = 0, Parent = header })
local accentBar = new("Frame", { Size = UDim2.new(1, 0, 0, 2), Position = UDim2.new(0, 0, 1, 0), BorderSizePixel = 0, BackgroundColor3 = Color3.new(1, 1, 1), Parent = header })
new("UIGradient", { Color = ColorSequence.new(Theme.Accent, Theme.Accent2), Parent = accentBar })

local logo = new("Frame", { Size = UDim2.new(0, 28, 0, 28), Position = UDim2.new(0, 10, 0.5, -14), BackgroundColor3 = Color3.new(1, 1, 1), Parent = header }, { corner(8) })
new("UIGradient", { Color = ColorSequence.new(Theme.Accent, Theme.Accent2), Rotation = 45, Parent = logo })
new("TextLabel", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Text = "P", Font = Enum.Font.GothamBlack, TextSize = 16, TextColor3 = Color3.new(1, 1, 1), Parent = logo })

new("TextLabel", { Size = UDim2.new(0, 200, 0, 18), Position = UDim2.new(0, 46, 0, 6), BackgroundTransparency = 1,
    Text = "Macro Studio", Font = Enum.Font.GothamBold, TextSize = 15, TextColor3 = Theme.Text, TextXAlignment = Enum.TextXAlignment.Left, Parent = header })
new("TextLabel", { Size = UDim2.new(0, 200, 0, 14), Position = UDim2.new(0, 46, 0, 24), BackgroundTransparency = 1,
    Text = "Portal Tower Defense", Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = Theme.Sub, TextXAlignment = Enum.TextXAlignment.Left, Parent = header })

local statePill = new("TextLabel", { Size = UDim2.new(0, 86, 0, 22), Position = UDim2.new(1, -160, 0.5, -11), BackgroundColor3 = Theme.CardHi,
    Text = "● ว่าง", Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = Theme.Sub, Parent = header }, { corner(11) })

local function headerBtn(text, x, color)
    return new("TextButton", { Size = UDim2.new(0, 26, 0, 26), Position = UDim2.new(1, x, 0.5, -13), BackgroundColor3 = Theme.CardHi,
        Text = text, Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = color or Theme.Text, AutoButtonColor = true, Parent = header }, { corner(7) })
end
local minBtn   = headerBtn("–", -66)
local closeBtn = headerBtn("×", -36, Theme.Red)

-- แถบซ้าย (แท็บ)
local sidebar = new("Frame", { Size = UDim2.new(0, 108, 1, -46), Position = UDim2.new(0, 0, 0, 46), BackgroundColor3 = Theme.Side, BorderSizePixel = 0, Parent = main },
    { padding(8), vlist(6) })
local content = new("Frame", { Size = UDim2.new(1, -116, 1, -54), Position = UDim2.new(0, 112, 0, 50), BackgroundTransparency = 1, Parent = main })

local pages, tabButtons = {}, {}
local function selectTab(name)
    for n, p in pairs(pages) do p.Visible = (n == name) end
    for n, b in pairs(tabButtons) do
        local on = (n == name)
        tween(b, 0.2, { BackgroundColor3 = on and Theme.CardHi or Theme.Side })
        b.TextColor3 = on and Theme.Text or Theme.Sub
        b:FindFirstChild("Ind").Visible = on
    end
end

local function makeTab(name, icon, orderNum)
    local b = new("TextButton", { Size = UDim2.new(1, 0, 0, 32), BackgroundColor3 = Theme.Side, AutoButtonColor = false,
        Text = "   " .. icon .. "  " .. name, Font = Enum.Font.GothamMedium, TextSize = 12, TextColor3 = Theme.Sub,
        TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = orderNum, Parent = sidebar }, { corner(7) })
    local ind = new("Frame", { Name = "Ind", Size = UDim2.new(0, 3, 0, 16), Position = UDim2.new(0, 2, 0.5, -8), BackgroundColor3 = Theme.Accent, Visible = false, Parent = b }, { corner(2) })
    local page = new("ScrollingFrame", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3,
        ScrollBarImageColor3 = Theme.Stroke, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Visible = false, Parent = content },
        { vlist(8), new("UIPadding", { PaddingRight = UDim.new(0, 6), PaddingBottom = UDim.new(0, 4) }) })
    pages[name], tabButtons[name] = page, b
    b.MouseButton1Click:Connect(function() selectTab(name) end)
    return page
end

----------------------------------------------------------------------
-- ชิ้นส่วน UI
----------------------------------------------------------------------
local function card(parent, orderNum, h)
    return new("Frame", { Size = UDim2.new(1, 0, 0, h or 0), AutomaticSize = h and Enum.AutomaticSize.None or Enum.AutomaticSize.Y,
        BackgroundColor3 = Theme.Card, LayoutOrder = orderNum, Parent = parent }, { corner(10), stroke(), padding(10), vlist(6) })
end

local function text(parent, str, size, color, bold, orderNum)
    return new("TextLabel", { Size = UDim2.new(1, 0, 0, (size or 12) + 4), BackgroundTransparency = 1, Text = str,
        Font = bold and Enum.Font.GothamBold or Enum.Font.Gotham, TextSize = size or 12, TextColor3 = color or Theme.Text,
        TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, LayoutOrder = orderNum or 0, Parent = parent })
end

local function btn(parent, str, color, orderNum, cb)
    local b = new("TextButton", { Size = UDim2.new(1, 0, 0, 32), BackgroundColor3 = color or Theme.CardHi, AutoButtonColor = false,
        Text = str, Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Color3.new(1, 1, 1), LayoutOrder = orderNum or 0, Parent = parent }, { corner(8) })
    b.MouseEnter:Connect(function() tween(b, 0.15, { BackgroundTransparency = 0.15 }) end)
    b.MouseLeave:Connect(function() tween(b, 0.15, { BackgroundTransparency = 0 }) end)
    b.MouseButton1Click:Connect(function() if cb then cb(b) end end)
    return b
end

local function row(parent, orderNum, h)
    local f = new("Frame", { Size = UDim2.new(1, 0, 0, h or 32), BackgroundTransparency = 1, LayoutOrder = orderNum or 0, Parent = parent })
    new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = f })
    return f
end

local function textbox(parent, placeholder, orderNum, default)
    local box = new("TextBox", { Size = UDim2.new(1, 0, 0, 32), BackgroundColor3 = Theme.Bg, Text = default or "", PlaceholderText = placeholder,
        PlaceholderColor3 = Theme.Sub, TextColor3 = Theme.Text, Font = Enum.Font.Gotham, TextSize = 12, ClearTextOnFocus = false,
        TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = orderNum or 0, Parent = parent }, { corner(8), stroke(), new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }) })
    return box
end

local function toggle(parent, label, desc, value, orderNum, cb)
    local f = new("Frame", { Size = UDim2.new(1, 0, 0, desc and 38 or 26), BackgroundTransparency = 1, LayoutOrder = orderNum or 0, Parent = parent })
    new("TextLabel", { Size = UDim2.new(1, -56, 0, 16), BackgroundTransparency = 1, Text = label, Font = Enum.Font.GothamMedium, TextSize = 12,
        TextColor3 = Theme.Text, TextXAlignment = Enum.TextXAlignment.Left, Parent = f })
    if desc then
        new("TextLabel", { Size = UDim2.new(1, -56, 0, 14), Position = UDim2.new(0, 0, 0, 18), BackgroundTransparency = 1, Text = desc,
            Font = Enum.Font.Gotham, TextSize = 10, TextColor3 = Theme.Sub, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Parent = f })
    end
    local track = new("TextButton", { Size = UDim2.new(0, 40, 0, 22), Position = UDim2.new(1, -40, 0, 0), BackgroundColor3 = Theme.Bg, Text = "", AutoButtonColor = false, Parent = f }, { corner(11), stroke() })
    local knob = new("Frame", { Size = UDim2.new(0, 16, 0, 16), Position = UDim2.new(0, 3, 0.5, -8), BackgroundColor3 = Theme.Sub, Parent = track }, { corner(8) })
    local state = value
    local function render()
        tween(knob, 0.2, { Position = state and UDim2.new(1, -19, 0.5, -8) or UDim2.new(0, 3, 0.5, -8), BackgroundColor3 = state and Color3.new(1, 1, 1) or Theme.Sub })
        tween(track, 0.2, { BackgroundColor3 = state and Theme.Accent or Theme.Bg })
    end
    track.MouseButton1Click:Connect(function() state = not state; render(); cb(state) end)
    render()
    return f
end

-- แจ้งเตือนมุมขวาล่าง
local toastHolder = new("Frame", { Size = UDim2.new(0, 240, 1, -20), Position = UDim2.new(1, -250, 0, 10), BackgroundTransparency = 1, Parent = gui },
    { new("UIListLayout", { Padding = UDim.new(0, 6), VerticalAlignment = Enum.VerticalAlignment.Bottom, SortOrder = Enum.SortOrder.LayoutOrder }) })
local function toast(msg, color)
    local t = new("Frame", { Size = UDim2.new(1, 0, 0, 38), BackgroundColor3 = Theme.Card, BackgroundTransparency = 1, Parent = toastHolder }, { corner(8), stroke() })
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
-- แท็บ 1: มาโคร
----------------------------------------------------------------------
local pMacro = makeTab("มาโคร", "▶", 1)

-- การ์ดสถานะสด
local liveCard = card(pMacro, 1)
local statusText = text(liveCard, "พร้อมใช้งาน", 13, Theme.Text, true, 1)
local detailText = text(liveCard, "เลือกมาโครหรือเริ่มบันทึกใหม่", 11, Theme.Sub, false, 2)

local stats = row(liveCard, 3, 40)
local function statBox(label, orderNum)
    local f = new("Frame", { Size = UDim2.new(1 / 3, -4, 1, 0), BackgroundColor3 = Theme.Bg, LayoutOrder = orderNum, Parent = stats }, { corner(8) })
    new("TextLabel", { Size = UDim2.new(1, 0, 0, 14), Position = UDim2.new(0, 0, 0, 4), BackgroundTransparency = 1, Text = label, Font = Enum.Font.Gotham,
        TextSize = 10, TextColor3 = Theme.Sub, Parent = f })
    return new("TextLabel", { Size = UDim2.new(1, 0, 0, 18), Position = UDim2.new(0, 0, 0, 18), BackgroundTransparency = 1, Text = "-",
        Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = Theme.Text, Parent = f })
end
local cashVal = statBox("เงิน", 1)
local timeVal = statBox("เวลา", 2)
local stepVal = statBox("ขั้น", 3)

local progBg = new("Frame", { Size = UDim2.new(1, 0, 0, 6), BackgroundColor3 = Theme.Bg, LayoutOrder = 4, Parent = liveCard }, { corner(3) })
local progFill = new("Frame", { Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = Color3.new(1, 1, 1), Parent = progBg }, { corner(3) })
new("UIGradient", { Color = ColorSequence.new(Theme.Accent, Theme.Accent2), Parent = progFill })

-- การ์ดบันทึก
local recCard = card(pMacro, 2)
text(recCard, "บันทึกมาโครใหม่", 12, Theme.Text, true, 1)
local nameBox = textbox(recCard, "ตั้งชื่อ เช่น easy-farm", 2)
local recordBtn

-- การ์ดเล่น
local playCard = card(pMacro, 3)
text(playCard, "เล่นมาโคร", 12, Theme.Text, true, 1)

local selRow = row(playCard, 2, 32)
local selectBtn = new("TextButton", { Size = UDim2.new(1, -76, 1, 0), BackgroundColor3 = Theme.Bg, AutoButtonColor = false, Text = "  เลือกมาโคร ▾",
    Font = Enum.Font.GothamMedium, TextSize = 12, TextColor3 = Theme.Text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
    LayoutOrder = 1, Parent = selRow }, { corner(8), stroke() })
local refreshBtn = new("TextButton", { Size = UDim2.new(0, 32, 1, 0), BackgroundColor3 = Theme.CardHi, Text = "⟳", Font = Enum.Font.GothamBold,
    TextSize = 15, TextColor3 = Theme.Text, LayoutOrder = 2, Parent = selRow }, { corner(8) })
local delBtn = new("TextButton", { Size = UDim2.new(0, 32, 1, 0), BackgroundColor3 = Theme.CardHi, Text = "🗑", Font = Enum.Font.GothamBold,
    TextSize = 13, TextColor3 = Theme.Red, LayoutOrder = 3, Parent = selRow }, { corner(8) })

local dropdown = new("ScrollingFrame", { Size = UDim2.new(1, 0, 0, 0), BackgroundColor3 = Theme.Bg, BorderSizePixel = 0, ScrollBarThickness = 3,
    AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Visible = false, LayoutOrder = 3, Parent = playCard },
    { corner(8), stroke(), padding(4), vlist(3) })

-- ปุ่มเลือกโหมด
local modeRow = row(playCard, 4, 28)
local modeButtons = {}
local function renderModes()
    for m, b in pairs(modeButtons) do
        local on = Settings.Mode == m
        tween(b, 0.15, { BackgroundColor3 = on and Theme.Accent or Theme.Bg })
        b.TextColor3 = on and Color3.new(1, 1, 1) or Theme.Sub
    end
end
for i, m in ipairs({ "Hybrid", "Time", "Money" }) do
    local b = new("TextButton", { Size = UDim2.new(1 / 3, -4, 1, 0), BackgroundColor3 = Theme.Bg, AutoButtonColor = false, Text = MODE_TH[m],
        Font = Enum.Font.GothamMedium, TextSize = 11, LayoutOrder = i, Parent = modeRow }, { corner(7) })
    modeButtons[m] = b
    b.MouseButton1Click:Connect(function()
        if State.Playing then toast("หยุดเล่นก่อนเปลี่ยนโหมด", Theme.Yellow); return end
        Settings.Mode = m; saveSettings(); renderModes()
    end)
end
renderModes()

-- การ์ดเลือกความยาก
-- ยืนยันจากผลสแกนแล้ว: "Easy", "Nightmare" | "Medium", "Hard" ยังไม่ได้ยืนยัน (เดาจากชื่อเควส)
local DIFFS = { "", "Easy", "Medium", "Hard", "Nightmare" }
local DIFF_TH = { [""] = "ตามมาโคร", Easy = "Easy", Medium = "Medium", Hard = "Hard", Nightmare = "Night" }
local diffCard = card(pMacro, 4)
text(diffCard, "ระดับความยาก (โหวตให้เองตอนเข้าแมตช์)", 12, Theme.Text, true, 1)
local diffRow = row(diffCard, 2, 28)
local diffButtons = {}
local function renderDiffs()
    for d, b in pairs(diffButtons) do
        local on = Settings.Difficulty == d
        tween(b, 0.15, { BackgroundColor3 = on and Theme.Accent2 or Theme.Bg })
        b.TextColor3 = on and Color3.new(1, 1, 1) or Theme.Sub
    end
end
for i, d in ipairs(DIFFS) do
    local b = new("TextButton", { Size = UDim2.new(1 / #DIFFS, -5, 1, 0), BackgroundColor3 = Theme.Bg, AutoButtonColor = false, Text = DIFF_TH[d],
        Font = Enum.Font.GothamMedium, TextSize = 10, LayoutOrder = i, Parent = diffRow }, { corner(7) })
    diffButtons[d] = b
    b.MouseButton1Click:Connect(function()
        Settings.Difficulty = d; saveSettings(); renderDiffs()
        if d ~= "" and R.Difficulty then
            pcall(function() R.Difficulty:FireServer(d) end) -- โหวตทันทีถ้ายังอยู่ช่วงโหวต
            toast("โหวต " .. d .. " แล้ว", Theme.Accent2)
        end
    end)
end
renderDiffs()

-- การ์ดวางจุดใกล้เคียง (เปิด/ปิดแยก)
local nearCard = card(pMacro, 5)
toggle(nearCard, "📍 วางจุดใกล้เคียง", "ใช้ตอนเปลี่ยนตัวละคร: จุดเดิมวางไม่ได้ → วางรอบๆ ทันที", Settings.NearbyFallback, 1, function(v)
    Settings.NearbyFallback = v; saveSettings()
    toast(v and ("เปิดวางจุดใกล้เคียง (ระยะ " .. Settings.NearbyRadius .. ")") or "ปิดวางจุดใกล้เคียง", v and Theme.Green or Theme.Sub)
end)
local radRow = row(nearCard, 2, 30)
new("TextLabel", { Size = UDim2.new(1, -110, 1, 0), BackgroundTransparency = 1, Text = "ระยะห่างสูงสุด (3-10)", Font = Enum.Font.Gotham,
    TextSize = 11, TextColor3 = Theme.Sub, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 1, Parent = radRow })
local minusBtn = new("TextButton", { Size = UDim2.new(0, 30, 1, 0), BackgroundColor3 = Theme.Bg, Text = "−", Font = Enum.Font.GothamBold,
    TextSize = 16, TextColor3 = Theme.Text, LayoutOrder = 2, Parent = radRow }, { corner(7) })
local radLabel = new("TextLabel", { Size = UDim2.new(0, 38, 1, 0), BackgroundColor3 = Theme.Bg, Text = tostring(Settings.NearbyRadius),
    Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = Theme.Text, LayoutOrder = 3, Parent = radRow }, { corner(7) })
local plusBtn = new("TextButton", { Size = UDim2.new(0, 30, 1, 0), BackgroundColor3 = Theme.Bg, Text = "+", Font = Enum.Font.GothamBold,
    TextSize = 16, TextColor3 = Theme.Text, LayoutOrder = 4, Parent = radRow }, { corner(7) })
local function setRadius(v)
    Settings.NearbyRadius = math.clamp(v, 3, 10)
    radLabel.Text = tostring(Settings.NearbyRadius)
    saveSettings()
end
minusBtn.MouseButton1Click:Connect(function() setRadius(Settings.NearbyRadius - 1) end)
plusBtn.MouseButton1Click:Connect(function() setRadius(Settings.NearbyRadius + 1) end)
text(nearCard, "แนะนำ 5 • ยิ่งมากยิ่งหาจุดเจอง่าย แต่อาจห่างทางเดินมอน", 10, Theme.Sub, false, 3)

local function voteDifficulty()
    if Settings.Difficulty ~= "" and R.Difficulty then
        pcall(function() R.Difficulty:FireServer(Settings.Difficulty) end)
    end
end

local playBtn

----------------------------------------------------------------------
-- แท็บ 2: ขั้นตอน
----------------------------------------------------------------------
local pSteps = makeTab("ขั้นตอน", "☰", 2)
local stepsHeader = card(pSteps, 1)
local stepsTitle = text(stepsHeader, "ยังไม่มีมาโคร", 12, Theme.Text, true, 1)
text(stepsHeader, "กด × เพื่อลบขั้นที่ไม่ต้องการ แล้วกดเซฟ", 10, Theme.Sub, false, 2)
local saveEditBtn
local stepsList = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 3, Parent = pSteps }, { vlist(4) })

local refreshUnitsText = function() end -- กำหนดจริงด้านล่าง

local function refreshSteps()
    refreshUnitsText()
    for _, c in ipairs(stepsList:GetChildren()) do if c:IsA("Frame") then c:Destroy() end end
    stepsTitle.Text = State.Name ~= "" and (State.Name .. "  •  " .. #State.Macro .. " ขั้น") or "ยังไม่มีมาโคร"
    local colors = { Place = Theme.Green, Upgrade = Theme.Accent, Sell = Theme.Red, Skip = Theme.Yellow, Speed = Theme.Accent2, Difficulty = Theme.Sub }
    for i, s in ipairs(State.Macro) do
        local active = State.Playing and i == State.StepIndex
        local f = new("Frame", { Size = UDim2.new(1, 0, 0, 28), BackgroundColor3 = active and Theme.CardHi or Theme.Card, LayoutOrder = i, Parent = stepsList }, { corner(7) })
        new("Frame", { Size = UDim2.new(0, 3, 1, -10), Position = UDim2.new(0, 5, 0, 5), BackgroundColor3 = colors[s.Action] or Theme.Sub, Parent = f }, { corner(2) })
        new("TextLabel", { Size = UDim2.new(1, -46, 1, 0), Position = UDim2.new(0, 14, 0, 0), BackgroundTransparency = 1, Text = stepText(i, s),
            Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = Theme.Text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Parent = f })
        local x = new("TextButton", { Size = UDim2.new(0, 22, 0, 22), Position = UDim2.new(1, -26, 0.5, -11), BackgroundColor3 = Theme.Bg, Text = "×",
            Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = Theme.Red, Parent = f }, { corner(6) })
        x.MouseButton1Click:Connect(function()
            if State.Playing or State.Recording then toast("หยุดก่อนแก้ขั้นตอน", Theme.Yellow); return end
            table.remove(State.Macro, i)
            refreshSteps()
        end)
    end
end

saveEditBtn = btn(stepsHeader, "💾  เซฟการแก้ไข", Theme.Accent, 3, function()
    if State.Name == "" then toast("ยังไม่ได้เลือกมาโคร", Theme.Yellow); return end
    if saveMacro() then toast("เซฟ " .. State.Name .. " แล้ว", Theme.Green) else toast("เซฟไม่ได้", Theme.Red) end
end)

-- เปลี่ยนตัวละครในมาโคร (ทุกขั้น วาง/อัปเกรด/ขาย)
local swapCard = card(pSteps, 2)
text(swapCard, "เปลี่ยนตัวละครในมาโคร", 12, Theme.Text, true, 1)
local unitsText = text(swapCard, "ตัวในมาโคร: -", 10, Theme.Sub, false, 2)
unitsText.TextWrapped = true
unitsText.TextTruncate = Enum.TextTruncate.None
unitsText.AutomaticSize = Enum.AutomaticSize.Y
local fromBox = textbox(swapCard, "ชื่อตัวเดิม เช่น Summer Prime", 3)
local toBox   = textbox(swapCard, "ชื่อตัวใหม่ (พิมพ์ให้ตรงกับในเกม)", 4)

refreshUnitsText = function()
    local seen, names = {}, {}
    for _, s in ipairs(State.Macro) do
        if s.Unit and not seen[s.Unit] then seen[s.Unit] = true; table.insert(names, s.Unit) end
    end
    unitsText.Text = "ตัวในมาโคร: " .. (#names > 0 and table.concat(names, ", ") or "-")
end

btn(swapCard, "🔁  เปลี่ยนแล้วเซฟ", Theme.Accent2, 5, function()
    if State.Playing or State.Recording then toast("หยุดก่อนแก้มาโคร", Theme.Yellow); return end
    local from = fromBox.Text:gsub("^%s+", ""):gsub("%s+$", "")
    local to   = toBox.Text:gsub("^%s+", ""):gsub("%s+$", "")
    if from == "" or to == "" then toast("ใส่ชื่อให้ครบทั้งสองช่อง", Theme.Yellow); return end
    local n = 0
    for _, s in ipairs(State.Macro) do
        if s.Unit == from then s.Unit = to; n += 1 end
    end
    if n == 0 then toast("ไม่พบ " .. from .. " ในมาโคร", Theme.Red); return end
    saveMacro()
    toast("เปลี่ยน " .. n .. " ขั้น: " .. from .. " → " .. to, Theme.Green)
    refreshSteps(); refreshUnitsText()
end)

----------------------------------------------------------------------
-- แท็บ 3: ตั้งค่า
----------------------------------------------------------------------
local pSet = makeTab("ตั้งค่า", "⚙", 3)

local genCard = card(pSet, 1)
text(genCard, "ทั่วไป", 12, Theme.Text, true, 0)
local afkConn
local function applyAfk(on)
    if afkConn then afkConn:Disconnect(); afkConn = nil end
    if on then
        afkConn = player.Idled:Connect(function()
            VirtualUser:CaptureController()
            VirtualUser:ClickButton2(Vector2.new())
        end)
    end
end
toggle(genCard, "เล่นอัตโนมัติเมื่อเข้าแมตช์", "เปิดสคริปต์ในแมตช์แล้วเล่นมาโครล่าสุดเอง", Settings.AutoPlay, 1, function(v)
    Settings.AutoPlay = v; saveSettings()
    toast(v and "เปิดเล่นอัตโนมัติแล้ว" or "ปิดเล่นอัตโนมัติแล้ว", v and Theme.Green or Theme.Sub)
end)
toggle(genCard, "กัน AFK", "กันโดนเตะเมื่อไม่ขยับ 20 นาที", Settings.AntiAfk, 4, function(v) Settings.AntiAfk = v; applyAfk(v); saveSettings() end)
applyAfk(Settings.AntiAfk)

if typeof(setfpscap) == "function" then
    toggle(genCard, "จำกัด FPS 30", "ลดความร้อนและประหยัดแบต", Settings.FpsCap, 5, function(v) Settings.FpsCap = v; setfpscap(v and 30 or 0); saveSettings() end)
    if Settings.FpsCap then setfpscap(30) end
end

local whCard = card(pSet, 2)
text(whCard, "แจ้งเตือน Discord", 12, Theme.Text, true, 0)
local whBox = textbox(whCard, "วางลิงก์ Webhook ที่นี่", 1, Settings.Webhook)
whBox.FocusLost:Connect(function()
    Settings.Webhook = whBox.Text:gsub("%s", "")
    saveSettings()
    toast(Settings.Webhook ~= "" and "บันทึก Webhook แล้ว" or "ปิด Webhook แล้ว", Theme.Green)
end)
toggle(whCard, "แจ้งเมื่อมาโครเล่นจบ", nil, Settings.NotifyDone, 2, function(v) Settings.NotifyDone = v; saveSettings() end)
btn(whCard, "ส่งข้อความทดสอบ", Theme.CardHi, 3, function()
    if Settings.Webhook == "" then toast("ยังไม่ได้ใส่ Webhook", Theme.Yellow); return end
    if not httpRequest then toast("executor นี้ส่งเข้า Discord ไม่ได้", Theme.Red); return end
    sendWebhook("ทดสอบการเชื่อมต่อ ✅", "Macro Studio ส่งข้อความเข้า Discord ได้แล้ว", 4646020)
    toast("ส่งแล้ว ลองดูใน Discord", Theme.Green)
end)

local infoCard = card(pSet, 3)
text(infoCard, "ข้อมูล", 12, Theme.Text, true, 0)
text(infoCard, "ผู้เล่น: " .. player.Name, 11, Theme.Sub, false, 1)
text(infoCard, "ระบบไฟล์: " .. (canFile and "ใช้ได้ ✓" or "ใช้ไม่ได้ ✗"), 11, Theme.Sub, false, 2)
text(infoCard, "บันทึกคำสั่ง: " .. (typeof(hookmetamethod) == "function" and "ใช้ได้ ✓" or "ใช้ไม่ได้ ✗"), 11, Theme.Sub, false, 3)
text(infoCard, "ส่ง Discord: " .. (httpRequest and "ใช้ได้ ✓" or "ใช้ไม่ได้ ✗"), 11, Theme.Sub, false, 4)

----------------------------------------------------------------------
-- อัปเดตหน้าจอ
----------------------------------------------------------------------
local function setStatus(main_, detail)
    statusText.Text = main_
    if detail then detailText.Text = detail end
end

local function setPill()
    if State.Recording then
        statePill.Text = "● บันทึก"; statePill.TextColor3 = Theme.Red
    elseif State.Playing then
        statePill.Text = "● กำลังเล่น"; statePill.TextColor3 = Theme.Green
    else
        statePill.Text = "● ว่าง"; statePill.TextColor3 = Theme.Sub
    end
end

local function updateSelectText()
    selectBtn.Text = "  " .. (State.Name ~= "" and ("📁 " .. State.Name .. "  (" .. #State.Macro .. " ขั้น)") or "เลือกมาโคร") .. "  ▾"
end

local function closeDropdown()
    dropdown.Visible = false
    dropdown.Size = UDim2.new(1, 0, 0, 0)
end

local function openDropdown()
    for _, c in ipairs(dropdown:GetChildren()) do if c:IsA("TextButton") or c:IsA("TextLabel") then c:Destroy() end end
    local names = listMacros()
    if #names == 0 then
        new("TextLabel", { Size = UDim2.new(1, 0, 0, 24), BackgroundTransparency = 1, Text = "ยังไม่มีมาโครที่เซฟไว้", Font = Enum.Font.Gotham,
            TextSize = 11, TextColor3 = Theme.Sub, Parent = dropdown })
    end
    for i, n in ipairs(names) do
        local b = new("TextButton", { Size = UDim2.new(1, 0, 0, 26), BackgroundColor3 = n == State.Name and Theme.CardHi or Theme.Bg, AutoButtonColor = true,
            Text = "  " .. n, Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = Theme.Text, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = i, Parent = dropdown }, { corner(6) })
        b.MouseButton1Click:Connect(function()
            if loadMacro(n) then
                toast("โหลด " .. n .. " แล้ว", Theme.Green)
                setStatus("พร้อมเล่น", n .. " • " .. #State.Macro .. " ขั้น")
            else
                toast("เปิดไฟล์ไม่ได้", Theme.Red)
            end
            closeDropdown(); updateSelectText(); refreshSteps()
        end)
    end
    dropdown.Visible = true
    dropdown.Size = UDim2.new(1, 0, 0, math.min(120, math.max(1, #names) * 29 + 8))
end

selectBtn.MouseButton1Click:Connect(function()
    if State.Recording or State.Playing then return end
    if dropdown.Visible then closeDropdown() else openDropdown() end
end)
refreshBtn.MouseButton1Click:Connect(function()
    if dropdown.Visible then openDropdown() end
    toast("รีเฟรชรายชื่อแล้ว", Theme.Accent)
end)

local confirmDelete = false
delBtn.MouseButton1Click:Connect(function()
    if State.Name == "" or State.Playing or State.Recording then return end
    if typeof(delfile) ~= "function" then toast("executor นี้ลบไฟล์ไม่ได้", Theme.Red); return end
    if not confirmDelete then
        confirmDelete = true
        toast("กด 🗑 อีกครั้งเพื่อยืนยันลบ " .. State.Name, Theme.Yellow)
        task.delay(3, function() confirmDelete = false end)
        return
    end
    confirmDelete = false
    local n = State.Name
    if deleteMacro(n) then
        State.Macro, State.Name = {}, ""
        toast("ลบ " .. n .. " แล้ว", Theme.Red)
        updateSelectText(); refreshSteps(); closeDropdown()
    end
end)

----------------------------------------------------------------------
-- บันทึก
----------------------------------------------------------------------
local function addStep(step)
    step.Time = os.clock() - State.RecordStart
    table.insert(State.Macro, step)
end

recordBtn = btn(recCard, "●  เริ่มบันทึก", Theme.Red, 3, function()
    if State.Playing then toast("หยุดเล่นก่อน", Theme.Yellow); return end
    if not State.Recording then
        if typeof(hookmetamethod) ~= "function" then toast("executor นี้บันทึกไม่ได้", Theme.Red); return end
        local n = (nameBox.Text:gsub('[\\/:%*%?"<>|]', ""):gsub("^%s+", ""):gsub("%s+$", ""))
        if n == "" then toast("ตั้งชื่อมาโครก่อน", Theme.Yellow); return end
        State.Macro, State.Name = {}, n
        State.RecordStart = os.clock()
        State.Recording = true
        recordBtn.Text = "■  หยุดบันทึกและเซฟ"
        setStatus("กำลังบันทึก", "เล่นตามปกติได้เลย ทุกการวาง/อัป/ขายจะถูกจดไว้")
        toast("เริ่มบันทึก " .. n, Theme.Red)
    else
        State.Recording = false
        recordBtn.Text = "●  เริ่มบันทึก"
        if saveMacro() then
            Settings.LastMacro = State.Name; saveSettings()
            toast("เซฟ " .. State.Name .. " แล้ว (" .. #State.Macro .. " ขั้น)", Theme.Green)
            setStatus("บันทึกเสร็จ", State.Name .. " • " .. #State.Macro .. " ขั้น")
        else
            toast("บันทึกแล้วแต่เซฟไฟล์ไม่ได้", Theme.Yellow)
        end
        updateSelectText(); refreshSteps()
    end
    setPill()
end)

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
        local unit = unitNameOf(model)
        if remote == R.Upgrade then
            task.wait(0.4)
            addStep({ Action = "Upgrade", Unit = unit, Pos = v3ToTable(piv), Cost = math.max(0, cashBefore - getCash()) })
        else
            addStep({ Action = "Sell", Unit = unit, Pos = v3ToTable(piv), Cost = 0 })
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
    if last then detailText.Text = "ล่าสุด: " .. stepText(#State.Macro, last) end
    refreshSteps()
end

local watched = {}
for _, r in pairs(R) do watched[r] = true end
if typeof(hookmetamethod) == "function" then
    local oldNamecall
    oldNamecall = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
        if State.Recording and watched[self] and not checkcaller() then
            local m = getnamecallmethod()
            if m == "InvokeServer" or m == "FireServer" then
                local args = { ... }
                task.spawn(onCall, self, args)
            end
        end
        return oldNamecall(self, ...)
    end))
end

----------------------------------------------------------------------
-- เล่นซ้ำ
----------------------------------------------------------------------
local placedByMacro = {}
local placedAt = {}   -- { orig = Vector3 ตำแหน่งในมาโคร, unit = ชื่อ, model = ยูนิตที่วางจริง }

-- จุดสำรองรอบจุดเดิม เรียงจากใกล้ไปไกล (เหมือนกันทุกรอบ ไม่สุ่ม)
local function nearbyOffsets(radius)
    local list = {}
    local ring = 1
    while ring * 1.5 <= radius + 0.01 do
        local r = ring * 1.5
        local count = math.max(8, math.ceil(2 * math.pi * r / 2))
        for k = 0, count - 1 do
            local a = (k / count) * math.pi * 2
            table.insert(list, Vector3.new(math.cos(a) * r, 0, math.sin(a) * r))
        end
        ring += 1
    end
    return list
end

-- หายูนิตสำหรับขั้นอัปเกรด/ขาย: ดูจากที่มาโครวางไว้จริงก่อน (เผื่อย้ายไปจุดสำรอง)
local function towerForStep(step)
    local pos = tableToV3(step.Pos)
    for _, e in ipairs(placedAt) do
        if e.model and e.model.Parent and e.unit == step.Unit
            and Vector2.new(e.orig.X - pos.X, e.orig.Z - pos.Z).Magnitude < 3 then
            return e.model
        end
    end
    return findTower(step.Unit, pos, 3)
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

local function waitCash(cost)
    while State.Playing and getCash() < cost do
        setStatus("รอเงิน", "ต้องการ $" .. fmtMoney(cost) .. "  (มี $" .. fmtMoney(getCash()) .. ")")
        task.wait(0.2)
    end
    return State.Playing
end

local function doStep(step)
    local mode = Settings.Mode
    local cost = step.Cost or 0
    if mode ~= "Time" and cost > 0 and not waitCash(cost) then return end

    if step.Action == "Place" and R.Place then
        local pos = tableToV3(step.Pos)
        local placed
        if Settings.NearbyFallback then
            -- โหมดวางจุดใกล้เคียง: รอเงินให้พอก่อน แล้วลองจุดเดิม 1 ครั้ง ไม่ได้ก็ไล่จุดรอบๆ ทันที
            if cost > 0 and not waitCash(cost) then return end
            placed = tryPlaceAt(step, pos, cost, "Time", 1, 0.15)
            if not placed then
                for pass = 1, 2 do -- ไล่ 2 รอบ เผื่อรอบแรกมีอะไรขวาง
                    for _, off in ipairs(nearbyOffsets(Settings.NearbyRadius)) do
                        if not State.Playing then return end
                        setStatus("วางจุดใกล้เคียง", tostring(step.Unit) .. " ห่างจุดเดิม " .. string.format("%.1f", off.Magnitude))
                        placed = tryPlaceAt(step, pos + off, cost, "Time", 1, 0.12)
                        if placed then break end
                    end
                    if placed then break end
                end
            end
        else
            placed = tryPlaceAt(step, pos, cost, mode, 15, 0.4)
        end
        if placed then
            placedByMacro[placed] = true
            table.insert(placedAt, { orig = pos, unit = step.Unit, model = placed })
        else
            toast("วาง " .. tostring(step.Unit) .. " ไม่สำเร็จ ข้ามไป", Theme.Yellow)
        end
    elseif step.Action == "Upgrade" and R.Upgrade then
        local t = towerForStep(step)
        if t then pcall(function() R.Upgrade:InvokeServer(t) end) end
    elseif step.Action == "Sell" and R.Sell then
        local t = towerForStep(step)
        if t then placedByMacro[t] = nil; pcall(function() R.Sell:InvokeServer(t) end) end
    elseif step.Action == "Skip" and R.Skip then
        R.Skip:FireServer(true)
    elseif step.Action == "Speed" and R.Speed then
        R.Speed:FireServer(step.Value)
    elseif step.Action == "Difficulty" and R.Difficulty then
        -- ถ้าเลือกความยากไว้ในหน้าต่าง ใช้ค่านั้นแทนค่าที่บันทึกไว้ในมาโคร
        R.Difficulty:FireServer(Settings.Difficulty ~= "" and Settings.Difficulty or step.Value)
    end
end

local function stopPlaying(msg, finished)
    if not State.Playing then return end
    State.Playing = false
    playBtn.Text = "▶  เล่นมาโคร"
    tween(playBtn, 0.2, { BackgroundColor3 = Theme.Green })
    setPill()
    if msg then setStatus(msg, State.Name .. " • ใช้เวลา " .. fmtTime(os.clock() - State.PlayStart)) end
    if Settings.NotifyDone then
        sendWebhook(finished and "มาโครเล่นจบแล้ว ✅" or "มาโครหยุดแล้ว ⏹",
            string.format("**มาโคร:** %s\n**ขั้นที่ทำ:** %d/%d\n**เวลา:** %s\n**เงินตอนนี้:** $%s",
                State.Name, State.StepIndex, #State.Macro, fmtTime(os.clock() - State.PlayStart), fmtMoney(getCash())),
            finished and 4646020 or 15105570)
    end
    refreshSteps()
end

local autoCountdown = false

local function startPlaying()
    if State.Recording then toast("หยุดบันทึกก่อน", Theme.Yellow); return end
    if autoCountdown then
        autoCountdown = false
        playBtn.Text = "▶  เล่นมาโคร"
        setStatus("ยกเลิกเล่นอัตโนมัติ", "กดเล่นเองได้เมื่อพร้อม")
        toast("ยกเลิกแล้ว", Theme.Yellow)
        return
    end
    if State.Playing then stopPlaying("หยุดแล้ว", false); toast("หยุดเล่น", Theme.Yellow); return end
    if #State.Macro == 0 then toast("เลือกมาโครก่อน", Theme.Yellow); return end
    closeDropdown()
    State.Playing, State.StepIndex, State.PlayStart = true, 0, os.clock()
    placedByMacro, placedAt = {}, {}
    voteDifficulty()
    playBtn.Text = "■  หยุดเล่น"
    tween(playBtn, 0.2, { BackgroundColor3 = Theme.Red })
    setPill()
    toast("เริ่มเล่น " .. State.Name .. " (" .. MODE_TH[Settings.Mode] .. ")", Theme.Green)
    task.spawn(function()
        for i, step in ipairs(State.Macro) do
            if not State.Playing then return end
            State.StepIndex = i
            if Settings.Mode ~= "Money" then
                while State.Playing and os.clock() - State.PlayStart < (step.Time or 0) do
                    setStatus("รอเวลา", "ขั้นต่อไป: " .. stepText(i, step))
                    task.wait(0.1)
                end
            end
            if not State.Playing then return end
            setStatus("กำลังทำ", stepText(i, step))
            refreshSteps()
            doStep(step)
            task.wait(0.15)
        end
        stopPlaying("เล่นครบทุกขั้นแล้ว ✅", true)
        toast("มาโครเล่นจบแล้ว", Theme.Green)
    end)
end

playBtn = btn(playCard, "▶  เล่นมาโคร", Theme.Green, 5, startPlaying)

----------------------------------------------------------------------
-- ลูปอัปเดตตัวเลขสด
----------------------------------------------------------------------
task.spawn(function()
    while gui.Parent do
        cashVal.Text = "$" .. fmtMoney(getCash())
        if State.Recording then
            timeVal.Text = fmtTime(os.clock() - State.RecordStart)
            stepVal.Text = tostring(#State.Macro)
            progFill.Size = UDim2.new(0, 0, 1, 0)
        elseif State.Playing then
            timeVal.Text = fmtTime(os.clock() - State.PlayStart)
            stepVal.Text = State.StepIndex .. "/" .. #State.Macro
            tween(progFill, 0.3, { Size = UDim2.new(#State.Macro > 0 and State.StepIndex / #State.Macro or 0, 0, 1, 0) })
        else
            timeVal.Text = "0:00"
            stepVal.Text = tostring(#State.Macro)
        end
        task.wait(0.25)
    end
end)

----------------------------------------------------------------------
-- ย่อ / ปิด / ลาก / ปุ่มลัด
----------------------------------------------------------------------
local minimized = false
minBtn.MouseButton1Click:Connect(function()
    minimized = not minimized
    tween(main, 0.25, { Size = minimized and UDim2.new(0, WIN_W, 0, 44) or UDim2.new(0, WIN_W, 0, WIN_H) })
    minBtn.Text = minimized and "+" or "–"
end)

closeBtn.MouseButton1Click:Connect(function()
    State.Playing, State.Recording = false, false
    if afkConn then afkConn:Disconnect() end
    if typeof(setfpscap) == "function" and Settings.FpsCap then setfpscap(0) end
    tween(main, 0.2, { Size = UDim2.new(0, WIN_W, 0, 0) })
    task.wait(0.22)
    gui:Destroy()
end)

do
    local dragging, dragStart, startPos
    header.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging, dragStart, startPos = true, input.Position, main.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then dragging = false end
            end)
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
    if not gp and input.KeyCode == Enum.KeyCode.RightControl and gui.Parent then
        main.Visible = not main.Visible
    end
end)

----------------------------------------------------------------------
-- เริ่มต้น
----------------------------------------------------------------------
selectTab("มาโคร")
if Settings.LastMacro ~= "" and loadMacro(Settings.LastMacro) then
    setStatus("พร้อมเล่น", "โหลดมาโครล่าสุด: " .. State.Name .. " • " .. #State.Macro .. " ขั้น")
end
updateSelectText()
refreshSteps()
setPill()
main.Size = UDim2.new(0, WIN_W, 0, 0)
tween(main, 0.35, { Size = UDim2.new(0, WIN_W, 0, WIN_H) })
toast("Macro Studio พร้อมใช้งาน", Theme.Accent)

-- โหวตความยากให้เองเมื่อเปิดสคริปต์ในแมตช์
task.spawn(function()
    local ls = player:WaitForChild("leaderstats", 15)
    if ls and ls:WaitForChild("Cash", 5) then
        task.wait(1)
        voteDifficulty()
    end
end)

-- เล่นอัตโนมัติ: ทำงานเฉพาะในแมตช์ (มี leaderstats.Cash) ไม่ทำงานใน Lobby
if Settings.AutoPlay and #State.Macro > 0 then
    task.spawn(function()
        local ls = player:WaitForChild("leaderstats", 15)
        local inMatch = ls and ls:WaitForChild("Cash", 5)
        if not inMatch then
            setStatus("อยู่ใน Lobby", "เข้าแมตช์แล้วสคริปต์จะเล่นมาโครเอง")
            return
        end
        autoCountdown = true
        for s = Settings.AutoDelay, 1, -1 do
            if not autoCountdown or not gui.Parent then return end
            setStatus("จะเล่นอัตโนมัติใน " .. s .. " วิ", State.Name .. " • กดปุ่มเล่นเพื่อยกเลิก")
            playBtn.Text = "✕  ยกเลิก (" .. s .. ")"
            task.wait(1)
        end
        if not autoCountdown then playBtn.Text = "▶  เล่นมาโคร"; return end
        autoCountdown = false
        startPlaying()
    end)
end
