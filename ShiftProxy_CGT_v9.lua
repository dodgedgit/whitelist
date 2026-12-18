local SHIFT = {
    name         = "Shift Proxy",
    edition      = "discord.gg/shiftpr",
    version      = "1.8.0",
    api          = "CGT Lua API (Lua 5.4)",
    whitelistUrl = "https://raw.githubusercontent.com/dodgedgit/whitelist/refs/heads/main/whitelist_cgt.txt",
    crimson      = { r = 220, g = 20,  b = 60  },
    darkRed      = { r = 120, g = 10,  b = 30  },
    charcoal     = { r = 28,  g = 28,  b = 32  },
    grey         = { r = 165, g = 165, b = 170 },
}

local function trim(s) return (tostring(s or ""):match("^%s*(.-)%s*$")) end
local function stripColor(s) return (tostring(s or ""):gsub("`.", "")) end

local function fmtNum(n)
    n = tonumber(n) or 0
    local neg = n < 0
    local s = string.format("%.0f", math.abs(n))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
    return (neg and "-" or "") .. out
end

local function clockUTC()
    local t = os.time() % 86400
    return string.format("%02d:%02d:%02d", t // 3600, (t % 3600) // 60, t % 60)
end

local function fmtDuration(ms)
    local s = math.floor((ms or 0) / 1000)
    return string.format("%02d:%02d:%02d", s // 3600, (s % 3600) // 60, s % 60)
end

local function cleanName(s)
    s = stripColor(s):gsub("%[.-%]", ""):gsub("%(.-%)", "")
    return trim(s:gsub("%s+", " "))
end

local SAY = { console = true }
local function say(msg)
    local line = "`4[Shift] `d" .. tostring(msg)
    if SAY.console then pcall(LogToConsole, line)
    else pcall(SendVariantList, { [0] = "OnConsoleMessage", [1] = line }) end
end

local function overlay(msg)
    pcall(SendVariantList, { [0] = "OnTextOverlay", [1] = tostring(msg) })
end

local function missingApi()
    local missing = {}
    local function need(path, value)
        if value == nil then missing[#missing + 1] = path end
    end
    need("AddHook/Script.On", Script and Script.On)
    need("Script.Off", Script and Script.Off)
    need("Script.GetTime", Script and Script.GetTime)
    need("UI.Create", UI and UI.Create)
    need("UI.Set", UI and UI.Set)
    need("UI.Get", UI and UI.Get)
    need("Render.Begin", Render and Render.Begin)
    need("Client.GetPlayers", Client and Client.GetPlayers)
    need("Client.GetObjects", Client and Client.GetObjects)
    need("Client.GetTiles", Client and Client.GetTiles)
    need("Client.ShowDialog", Client and Client.ShowDialog)
    need("GetLocal", GetLocal)
    need("GetWorld", GetWorld)
    need("GetInventory", GetInventory)
    need("GetItemInfo", GetItemInfo)
    need("GetItemInfoList", GetItemInfoList)
    need("SendPacket", SendPacket)
    need("SendPacketRaw", SendPacketRaw)
    need("SendVariantList", SendVariantList)
    need("MakeRequest", MakeRequest)
    need("Sleep", Sleep)
    return missing
end

do
    local missing = missingApi()
    if #missing > 0 then
        say("`4Cannot start: this is not a compatible CGT environment. Missing: " .. table.concat(missing, ", "))
        return
    end
end

local S = {
    authorized = false,
    authStatus = "Verifying whitelist...",
    retryAuth  = false,
    unloaded   = false,
    section    = "Welcome",
    startedAt  = Script.GetTime(),
    hooks      = {},
    lastRefresh = 0,
    lastRender  = 0,
    logDirty    = true,
    pullCooldown = {},
    donateX = 0, donateY = 0,
    tradeTarget = "None",
    calcResult = "Waiting for input...",
    calcHistory = {},
    itemResults = "Type a name or ID and press Search.",
    fish = { enabled = false, state = "idle", bite = false, until_ = 0, x = 0, y = 0, cast = 0, caught = 0 },
    mag  = { running = false, queue = {}, idx = 0, waitUntil = 0, data = {}, report = "No scan yet.", progress = "" },
    afkSince = 0,
    showXY = false,
}

local SCHEMA = {
    ShowWindow     = { false },
    AntiDC = { false }, AfkAntiDC = { true }, AntiDCInterval = { 30, 10, 120 }, AntiDCMode = { 1, 1, 2 },
    BTKMode = { 1, 1, 2 }, BTKChandTiles = { 3, 1, 3 },
    BTKPhone = { 53785, 0, 999999999 }, BTKAutoTimeout = { 90, 30, 1800 }, BTKStopWait = { 15, 3, 60 },
    BTKJoinWord = { "?gas" }, BTKTaxPct = { 5, 0, 50 }, BTKTaxShare = { 50, 0, 100 },
    BTKBet1List = { "" }, BTKBet2List = { "" }, BTKBreak1List = { "" }, BTKBreak2List = { "" }, BTKTaxList = { "" },
    BTKCenterX = { 0, 0, 5000 }, BTKCenterY = { 0, 0, 5000 },
    BTKSpot1X = { 0, 0, 5000 }, BTKSpot1Y = { 0, 0, 5000 }, BTKSpot2X = { 0, 0, 5000 }, BTKSpot2Y = { 0, 0, 5000 },
    BTKBet1X = { 0, 0, 5000 }, BTKBet1Y = { 0, 0, 5000 }, BTKBet2X = { 0, 0, 5000 }, BTKBet2Y = { 0, 0, 5000 },
    BTKTaxX = { 0, 0, 5000 }, BTKTaxY = { 0, 0, 5000 },
    GemTileOverlay = { true }, GemPop = { true }, FastDisp = { true },
    FastDrop = { false }, FastTrash = { false },
    ZoomEntity = { "" }, PullMinWL = { 0, 0, 2000000000 }, PullUnknown = { false }, PullBlacklistNames = { "" }, PullBlacklist = { "" },
    GhostFly       = { false }, TilePrediction = { false }, IndexedSprites = { false }, FrameCounter = { false },
    AntiPickup     = { false },
    MessageFilter  = { false }, FilterKeywords = { "" },
    WrenchMode     = { 0, 0, 4 },
    WrenchPullText = { "" }, WrenchKickText = { "" }, WrenchBanText = { "" },
    AutoPull       = { false },
    DonateMode     = { false },
    TeleMode       = { 0, 0, 6 }, AutoCVLocks = { true }, BodyWrench = { false },
    Watermark      = { false }, ColorIdx = { 1, 1, 11 }, EmojiIdx = { 1, 1, 8 },
    FishDir        = { 1, 1, 2 }, FishBait = { 5528, 1, 999999 },
    AfkMessage     = { "AFK - I'll be back soon." }, AfkBackMessage = { "I'm back!" },
    DonateAmount   = { 1, 1, 200 }, TradeAmount = { 1, 1, 200 },
}
for i = 1, 5 do SCHEMA["Pull" .. i .. "X"] = { 0, 0, 9999 }; SCHEMA["Pull" .. i .. "Y"] = { 0, 0, 9999 } end
SCHEMA.CasinoMode = { 0, 0, 7 }; SCHEMA.CasinoFormat = { 1, 1, 2 }; SCHEMA.CasinoLewaMulti = { 5, 5, 7 }
SCHEMA.SpamEnabled = { false }; SCHEMA.SpamTexts = { "" }; SCHEMA.SpamInterval = { 5000, 2000, 600000 }
SCHEMA.SBCopyText = { false }; SCHEMA.SBText = { "" }; SCHEMA.SBTag = { "`c#Shift" }; SCHEMA.SBMax = { 1, 1, 999 }; SCHEMA.SBDelay = { 3, 1, 60 }
SCHEMA.SDBLine1 = { "" }; SCHEMA.SDBLine2 = { "" }; SCHEMA.SDBLine3 = { "" }
SCHEMA.SDBMax = { 1, 1, 999 }; SCHEMA.SDBExtraTimer = { 0, 0, 60 }

local cfg = {}
local Config = {}

function Config.reset()
    for key, spec in pairs(SCHEMA) do cfg[key] = spec[1] end
end

function Config.set(key, value)
    local spec = SCHEMA[key]
    if not spec then return nil end
    local want = type(spec[1])
    if want == "boolean" then
        cfg[key] = (value == true or value == 1 or value == "1" or value == "true")
    elseif want == "number" then
        local n = tonumber(value)
        if not n then n = spec[1] end
        n = math.floor(n)
        if spec[2] and n < spec[2] then n = spec[2] end
        if spec[3] and n > spec[3] then n = spec[3] end
        if key == "BTKChandTiles" then n = (n <= 1) and 1 or 3 end
        cfg[key] = n
    else
        cfg[key] = tostring(value or ""):gsub("[\r\n]", " "):sub(1, 200)
    end
    return cfg[key]
end

Config.reset()
local LOG_ORDER = { "General", "Commands", "Inventory", "Casino", "Errors" }
local LOGS = {}
for _, c in ipairs(LOG_ORDER) do LOGS[c] = {} end
local MAX_LOGS = 150

local function addLog(category, msg)
    local list = LOGS[category] or LOGS.General
    msg = stripColor(msg)
    if list[1] and list[1].msg == msg then
        list[1].count = list[1].count + 1
    else
        table.insert(list, 1, { msg = msg, count = 1, at = clockUTC() })
        if #list > MAX_LOGS then table.remove(list) end
    end
    S.logDirty = true
    if category == "Errors" then pcall(Log, "[Shift] " .. msg) end
end

local OUT = { q = {}, count = 0, lastAt = 0, lastText = nil, gap = 1100, recent = {}, now = function() return Script.GetTime() end }
OUT.on = function() return true end
OUT.PREFIX = "`4[`cS`6H`eI`2F`3T`4] `d"
OUT.PALETTE = { "`d", "`3", "`a", "`5", "`2", "`c" }
function OUT.tint(s)
    local i = 0
    s = s:gsub("`w", function() i = i + 1; return OUT.PALETTE[(i - 1) % #OUT.PALETTE + 1] end)
    return (s:gsub("``", function() i = i + 1; return OUT.PALETTE[(i - 1) % #OUT.PALETTE + 1] end))
end
OUT.WORDS = {
    { "Enabled", "`2" }, { "Disabled", "`4" }, { "started", "`2" }, { "stopped", "`4" }, { "Collected", "`a" }, { "Injected", "`2" },
    { "Dropped", "`6" }, { "Prize", "`6" }, { "wins", "`2" }, { "WIN", "`2" }, { "DRAW", "`9" }, { "Draw", "`9" },
    { "Left", "`3" }, { "Right", "`c" }, { "Tax", "`c" }, { "tax", "`c" }, { "Bets", "`5" }, { "bets", "`5" },
    { "Round", "`5" }, { "Chandelier", "`d" }, { "Remote", "`a" }, { "Auto", "`3" }, { "Waiting", "`3" },
}
function OUT.fmt(msg)
    local s = stripColor(msg)
    local name = s:match("^(.-)%s+is now ON%s*$")
    if name then s = "Enabled " .. name else
        name = s:match("^(.-)%s+is now OFF%s*$")
        if name then s = "Disabled " .. name end
    end
    for _, w in ipairs(OUT.WORDS) do s = s:gsub("%f[%a]" .. w[1] .. "%f[%A]", w[2] .. "%0`w") end
    s = s:gsub("(%d[%d,]*) (Black GL)", "\1`b%1 %2`w"):gsub("(%d[%d,]*) (BGL)", "\1`e%1 %2`w")
    s = s:gsub("(%d[%d,]*) (DL)", "\1`1%1 %2`w"):gsub("(%d[%d,]*) (WL)", "\1`9%1 %2`w")
    local src = s
    s = src:gsub("()(%d[%d,%.]*)", function(pos, n)
        if src:sub(pos - 1, pos - 1) == "`" or src:sub(pos - 2, pos - 2) == "`" or src:sub(pos - 1, pos - 1) == "\1" then return nil end
        return "`6" .. n .. "`w"
    end)
    s = s:gsub("\1", "")
    local k = 0
    s = s:gsub("%S+", function(tok)
        if tok:find("`", 1, true) then return nil end
        k = k + 1
        return OUT.PALETTE[(k * 3) % #OUT.PALETTE + 1] .. tok
    end)
    return OUT.tint(OUT.PREFIX .. s)
end
function OUT.name(raw)
    raw = tostring(raw or "nil")
    local code = raw:match("^`(.)")
    if code and code ~= "w" and code ~= "0" and code ~= "o" then return raw end
    local plain = stripColor(raw)
    local sum = 0
    for i = 1, #plain do sum = sum + plain:byte(i) end
    return OUT.PALETTE[sum % #OUT.PALETTE + 1] .. plain
end
function OUT.push(text)
    if #text > 120 then text = text:sub(1, 120) end
    local t = OUT.now()
    if OUT.recent[text] and t - OUT.recent[text] < 6000 then return end
    OUT.recent[text] = t
    if OUT.q[#OUT.q] == text then return end
    OUT.q[#OUT.q + 1] = text
    while #OUT.q > 8 do table.remove(OUT.q, 1) end
end
function OUT.send(msg, force)
    msg = tostring(msg or "")
    OUT.count = OUT.count + 1
    if msg == "" or (not force and msg:sub(1, 2) == "`4") then return end
    if not OUT.on() then return end
    OUT.push(OUT.fmt(msg))
end
function OUT.sendRaw(text)
    OUT.count = OUT.count + 1
    if OUT.on() then OUT.push(OUT.tint(OUT.PREFIX .. tostring(text or ""))) end
end
function OUT.pump()
    if #OUT.q == 0 then return end
    local t = OUT.now()
    if t - OUT.lastAt < OUT.gap then return end
    OUT.lastAt = t
    local text = table.remove(OUT.q, 1)
    OUT.lastText = text
    pcall(SendPacket, 2, "action|input\n|text|" .. text)
end

local function notify(msg)
    if tostring(msg):sub(1, 2) == "`4" or not OUT.on() then say(OUT.fmt(msg)) end
    addLog("General", msg)
    OUT.send(msg)
end

local LOCKS = {
    { key = "wl",  name = "Creativeps World Lock",     fallback = 242,   label = "World Lock" },
    { key = "dl",  name = "Creativeps Diamond Lock",   fallback = 1796,  label = "Diamond Lock" },
    { key = "bgl", name = "Creativeps Blue Gem Lock",  fallback = 7188,  label = "Blue Gem Lock" },
    { key = "blk", name = "Creativeps Black Gem Lock", fallback = 11550, label = "Black Gem Lock" },
}

local function lockId(lock)
    if lock.id then return lock.id end
    local ok, info = pcall(GetItemInfo, lock.name)
    if ok and type(info) == "table" and (info.id or 0) > 0 then lock.id = info.id else lock.id = lock.fallback end
    return lock.id
end

local function lockByKey(key) for _, l in ipairs(LOCKS) do if l.key == key then return l end end end

local function itemCount(id)
    local total = 0
    local ok, inv = pcall(GetInventory)
    if ok and type(inv) == "table" then
        for _, it in ipairs(inv) do if it.id == id then total = total + (it.amount or 0) end end
    end
    return total
end

local function localPlayer()
    local ok, me = pcall(GetLocal)
    if not ok or type(me) ~= "table" then return nil end
    local id = tonumber(me.netid or me.netID) or -1
    local px = tonumber(me.pos and me.pos.x or me.posX) or 0
    local py = tonumber(me.pos and me.pos.y or me.posY) or 0
    if id ~= -1 or px ~= 0 or py ~= 0 then return me end
end

local function tilePos()
    local me = localPlayer()
    if not me then return nil end
    local px = tonumber(me.pos and me.pos.x or me.posX)
    local py = tonumber(me.pos and me.pos.y or me.posY)
    if px and py then
        local tx, ty = math.floor(px / 32), math.floor(py / 32)
        S.lastPos = { x = tx, y = ty }
        return tx, ty
    end
end
local function tilePosAny()
    local x, y = tilePos()
    if x then return x, y end
    if S.lastPos then return S.lastPos.x, S.lastPos.y end
end

local function playerName(netid)
    netid = tonumber(netid)
    local ok, p = pcall(GetPlayer, netid)
    if ok and type(p) == "table" and p.name then
        local n = cleanName(p.name)
        return n ~= "" and n or "Player"
    end
    return "Player"
end

local function sendChat(text) SendPacket(2, "action|input\n|text|" .. text) end

local function sendDialogReturn(body) SendPacket(2, "action|dialog_return\n" .. body) end

local function expand(template, who)
    return (tostring(template):gsub("{GrowID}", function() return who end))
end

local function verifyWhitelist()
    local uid
    for _ = 1, 240 do
        local ok, me = pcall(GetLocal)
        uid = ok and type(me) == "table" and tonumber(me.userid or me.userID) or nil
        if uid and uid > 0 then break end
        Sleep(250)
        if S.unloaded then return false, "Stopped." end
    end
    if not uid or uid <= 0 then return false, "Not logged in: could not read your account ID." end

    local ok, resp = pcall(MakeRequest, SHIFT.whitelistUrl, "GET", {}, "", 10000)
    if not ok or type(resp) ~= "table" then return false, "Whitelist service unreachable." end
    if resp.status ~= 200 then
        return false, "Whitelist service returned HTTP " .. tostring(resp.status) .. "."
    end
    local body = resp.content
    if type(body) ~= "string" or body == "" then return false, "Whitelist response was empty." end

    local entries = 0
    for line in body:gmatch("[^\r\n]+") do
        local id = line:match("^%s*(%d+)")
        if id then
            entries = entries + 1
            if tonumber(id) == uid then return true, "Authorized" end
        end
    end
    if entries == 0 then return false, "Whitelist response was malformed (no valid entries)." end
    return false, "Access denied: this account is not on the CGT whitelist."
end

local commands, commandList = {}, {}
local function registerCommand(name, usage, desc, fn)
    if commands[name] then addLog("Errors", "Duplicate command ignored: /" .. name); return end
    commands[name] = fn
    commandList[#commandList + 1] = { name = name, usage = usage, desc = desc }
end

local GENERAL = {
    { key = "GhostFly",       label = "Ghost Fly (Modfly equivalent)", apply = function(v) return EditToggle("Ghost Fly", v) end },
    { key = "TilePrediction", label = "Tile Prediction",               apply = function(v) return EditToggle("Tile Prediction", v) end },
    { key = "IndexedSprites", label = "Indexed sprite rendering",      apply = function(v) return EditToggle("Indexed sprite rendering", v) end },
    { key = "FrameCounter",   label = "Frame counter",                 apply = function(v) return Client.SetSetting("frameCounter", v) end },
    { key = "AntiPickup",     label = "Anti-Pickup (cancel pickup packets)" },
    { key = "MessageFilter",  label = "Console message filter (Hide Spammer / Block SB)" },
}

local function setToggle(key, value)
    value = Config.set(key, value)
    for _, t in ipairs(GENERAL) do
        if t.key == key and t.apply then
            local ok, queued = pcall(t.apply, value)
            if not ok or queued == false then
                addLog("Errors", t.label .. ": the client refused or could not queue this change.")
            end
        end
    end
end

local function filterMatches(message)
    if not cfg.MessageFilter or cfg.FilterKeywords == "" then return false end
    local clean = stripColor(message):lower()
    for word in cfg.FilterKeywords:gmatch("[^,]+") do
        word = trim(word):lower()
        if word ~= "" and clean:find(word, 1, true) then return true end
    end
    return false
end

local WRENCH_LABELS  = { "Off", "Pull", "Kick", "Ban", "Trade" }
local WRENCH_BUTTONS = { nil, "pull", "kick", "world_ban", "trade" }
local WRENCH_TEXT    = { nil, "WrenchPullText", "WrenchKickText", "WrenchBanText" }

local function runWrench(netid)
    local mode = cfg.WrenchMode
    local button = WRENCH_BUTTONS[mode + 1]
    if not button then return false end
    sendDialogReturn("dialog_name|popup\nnetID|" .. netid .. "|\nbuttonClicked|" .. button)
    local who = playerName(netid)
    if mode == 4 then S.tradeTarget = who end
    local key = WRENCH_TEXT[mode + 1]
    if key and cfg[key] ~= "" then sendChat(expand(cfg[key], who))
    else
        local okp, pl = pcall(GetPlayer, netid)
        OUT.sendRaw("`w" .. WRENCH_LABELS[mode + 1] .. " `w" .. OUT.name((okp and type(pl) == "table" and pl.name) or who) .. "`w")
    end
    addLog("General", "Wrench " .. WRENCH_LABELS[mode + 1] .. " -> " .. who)
    return true
end

local function donateReady()
    if not cfg.DonateMode or S.donateX == 0 then
        notify("`4Enable Donate Mode and wrench a Donation Box first.")
        return false
    end
    return true
end

local function donateBody(id, amount)
    return string.format("dialog_name|donate_item|\nx|%d|\ny|%d|\nitem|%d|\ndoncount|%d|\noptNote|",
        S.donateX, S.donateY, id, amount)
end

local jobs = {}
local function queueJob(delayMs, fn) jobs[#jobs + 1] = { at = Script.GetTime() + delayMs, fn = fn } end

local function donate(lock, amount)
    if not donateReady() then return end
    amount = math.floor(tonumber(amount) or 0)
    if amount < 1 then notify("`4Enter an amount of 1 or more."); return end
    local id = lockId(lock)
    if itemCount(id) < amount then notify("`4Not enough " .. lock.label .. "."); return end
    sendDialogReturn(donateBody(id, amount))
    notify("Donating " .. amount .. " " .. lock.label)
end

local function forEachOwnedLock(fn)
    local step = 0
    for i = #LOCKS, 1, -1 do
        local id = lockId(LOCKS[i]); local n = itemCount(id)
        if n > 0 then step = step + 1; queueJob(step * 750, function() fn(id, n) end) end
    end
    return step
end

local function donateAll()
    if not donateReady() then return end
    local n = forEachOwnedLock(function(id, count) sendDialogReturn(donateBody(id, count)) end)
    notify(n > 0 and "Donating all locks..." or "`4No locks to donate.")
end

local function takeAllDonations()
    if not donateReady() then return end
    sendDialogReturn(string.format("dialog_name|donate_edit|\nx|%d|\ny|%d|\nbuttonClicked|withdrawall", S.donateX, S.donateY))
end

local function tradeAdd(lock, amount)
    amount = math.floor(tonumber(amount) or 0)
    if amount < 1 then notify("`4Enter an amount of 1 or more."); return end
    local id = lockId(lock)
    if itemCount(id) < amount then notify("`4Not enough " .. lock.label .. "."); return end
    sendDialogReturn("dialog_name|trade\nitem_trade|" .. id .. "|\nitem_count|" .. amount)
end

local function tradeAll()
    local n = forEachOwnedLock(function(id, count)
        sendDialogReturn("dialog_name|trade\nitem_trade|" .. id .. "|\nitem_count|" .. count)
    end)
    if n == 0 then notify("`4No locks to trade.") end
end

local function tradeClear()
    for i = 1, #LOCKS do
        queueJob(i * 750, function() SendPacket(2, "action|rem_trade\nitemID|" .. lockId(LOCKS[i]) .. "\n") end)
    end
end

local MENU = {}
local BK = {}
local function dropLock(lock, amount)
    amount = math.floor(tonumber(amount) or 0)
    if not lock or amount < 1 then notify("`4Usage: enter an amount of 1 or more."); return end
    BK.dropCmd(lockId(lock), amount)
end

local function balanceSummary()
    local parts = {}
    for _, l in ipairs(LOCKS) do
        local n = itemCount(lockId(l))
        if n > 0 then parts[#parts + 1] = n .. " " .. l.label end
    end
    local gems
    local ok, info = pcall(GetPlayerInfo)
    if ok and type(info) == "table" then gems = info.gems end
    return "Locks: " .. (#parts > 0 and table.concat(parts, ", ") or "none")
        .. (gems and ("  |  Gems: " .. fmtNum(gems)) or "")
end

local TELE_LABELS  = { "Off", "Buy Diamond Lock", "Buy Blue Gem Lock", "Convert DL to BGL",
                       "Buy Champagne", "Buy Champagne (Black Gems)", "Buy Champagne (Bulk)" }
local TELE_ACTIONS = { nil, "dlconvert", "bglconvert2", "bglconvert", "getchamp", "getchamp2", "getchamp3" }
local TEL = { NUM = 53785,
              ID  = 3898,
              autoUntil = 0 }
TEL.RESULT_DIALOGS = { "Wow, that's fast delivery", "One Champagne Bottle", "exchange for 100 Diamond Lock" }

function TEL.action() return TELE_ACTIONS[(tonumber(cfg.TeleMode) or 0) + 1] end

function TEL.set(mode)
    mode = math.floor(tonumber(mode) or 0)
    if mode < 0 or mode >= #TELE_LABELS then mode = 0 end
    Config.set("TeleMode", mode)
    notify(mode == 0 and "Disabled Telephone Auto-Buy" or ("Enabled Telephone: " .. TELE_LABELS[mode + 1]))
end

function TEL.ret(x, y, button)
    sendDialogReturn(string.format("dialog_name|telephone\nnum|%d|\nx|%s|\ny|%s|\nbuttonClicked|%s", TEL.NUM, tostring(x), tostring(y), button))
end

function TEL.find()
    local px, py = tilePos()
    if not px then return nil end
    local x0, y0 = math.max(px - 3, 0), math.max(py - 3, 0)
    local ok, tiles = pcall(Client.GetTiles, x0, y0, px + 3 - x0 + 1, py + 3 - y0 + 1)
    if not ok or type(tiles) ~= "table" then return nil end
    local bx, by, best
    for _, t in ipairs(tiles) do
        if type(t) == "table" and t.fg == TEL.ID and tonumber(t.x) and tonumber(t.y) then
            local d = math.max(math.abs(t.x - px), math.abs(t.y - py))
            if d <= 3 and (not best or d < best) then best, bx, by = d, t.x, t.y end
        end
    end
    return bx, by
end

function TEL.autoRunning() return Script.GetTime() < TEL.autoUntil end


local COLLECT = { active = false, lastAt = 0, totals = {}, order = {}, graceUntil = 0, QUIET = 1500, WORLD_GRACE = 3000 }
COLLECT.LABELS = { "Black Gem Lock", "Blue Gem Lock", "Diamond Lock", "World Lock" }

function COLLECT.reset() COLLECT.active = false; COLLECT.totals = {}; COLLECT.order = {}; COLLECT.lastAt = 0 end
function COLLECT.enterWorld() COLLECT.reset(); COLLECT.graceUntil = Script.GetTime() + COLLECT.WORLD_GRACE end

function COLLECT.isSystemLine(raw)
    local low = stripColor(raw):lower()
    if low:find("cp:_pl:", 1, true) or low:find("_oid:_ct:", 1, true) then return false end
    if low:match("^%s*<") then return false end
    if low:find("[shift]", 1, true) then return false end
    return true
end

function COLLECT.parse(raw)
    local count, rest = stripColor(raw):match("Collected%s+(%d+)%s+(.+)")
    if not count then return nil end
    rest = rest:gsub("%.?%s*Rarity:.*$", ""):gsub("%.%s*$", "")
    return tonumber(count), rest
end

function COLLECT.lockLabel(item)
    for _, l in ipairs(COLLECT.LABELS) do if item:find(l, 1, true) then return l end end
end

function COLLECT.onConsole(raw)
    if not COLLECT.isSystemLine(raw) then return end
    local count, item = COLLECT.parse(raw)
    if not count then return end
    if S.btk.busy or Script.GetTime() < (S.btk.quietUntil or 0) then return end
    addLog("Inventory", "Collected " .. count .. " " .. item)
    local label = COLLECT.lockLabel(item)
    if not label then return end
    local now = Script.GetTime()
    if now < COLLECT.graceUntil then return end
    if not COLLECT.active then COLLECT.active = true; COLLECT.totals = {}; COLLECT.order = {} end
    if not COLLECT.totals[label] then COLLECT.totals[label] = 0; COLLECT.order[#COLLECT.order + 1] = label end
    COLLECT.totals[label] = COLLECT.totals[label] + count
    COLLECT.lastAt = now
    TEL.autoConvert(label, count)
end

function COLLECT.pump()
    if not COLLECT.active or Script.GetTime() - COLLECT.lastAt < COLLECT.QUIET then return end
    local parts = {}
    for _, label in ipairs(COLLECT.order) do parts[#parts + 1] = COLLECT.totals[label] .. " " .. label end
    COLLECT.reset()
    if #parts > 0 then OUT.send("Collected " .. table.concat(parts, ", ")) end
end

local COLOR_NAMES  = { "Default", "White", "Light Grey", "Cyan", "Blue", "Green", "Yellow", "Orange", "Pink", "Red", "Purple" }
local COLOR_CODES  = { "`0", "`w", "`7", "`c", "`3", "`2", "`9", "`6", "`p", "`4", "`#" }
local EMOJI_NAMES  = { "None", "Smile", "Cool", "Heart", "Grin", "Wink", "Party", "Wow" }
local EMOJI_CODES  = { "", "(smile)", "(cool)", "(heart)", "(grin)", "(wink)", "(party)", "(wow)" }
local SKIN_PRESETS = {
    { "Black", 0, 0, 0 }, { "White", 255, 255, 255 }, { "Red", 255, 0, 0 }, { "Yellow", 255, 255, 0 },
    { "Green", 0, 255, 0 }, { "Blue", 0, 102, 255 }, { "Purple", 153, 25, 230 }, { "Pink", 255, 102, 204 },
}

local function setSkin(r, g, b)
    sendDialogReturn(string.format("dialog_name|skinpicker\nred|%d\ngreen|%d\nblue|%d\ntransparency|0", r, g, b))
end

local function decorateChat(text)
    local prefix = ""
    if cfg.Watermark then prefix = "`4[Shift]`0 " end
    if cfg.EmojiIdx > 1 then prefix = prefix .. EMOJI_CODES[cfg.EmojiIdx] .. " " end
    if cfg.Watermark or cfg.EmojiIdx > 1 then prefix = prefix:gsub(" $", "") .. " : " end
    if cfg.ColorIdx > 1 then prefix = prefix .. COLOR_CODES[cfg.ColorIdx] end
    if prefix == "" then return nil end
    return prefix .. text
end

local function calculate(expr)
    local s = tostring(expr or ""):gsub("%s+", "")
    if s == "" then return nil, "Empty expression" end
    if s:find("[^%d%+%-%*/%%%.%(%)]") then return nil, "Unsupported character" end
    local pos = 1
    local expression
    local function peek() return s:sub(pos, pos) end
    local function number()
        local n = s:match("^%d*%.?%d+", pos) or s:match("^%d+%.?", pos)
        if not n then error("Number expected at position " .. pos, 0) end
        pos = pos + #n
        return tonumber(n)
    end
    local function factor()
        local c = peek()
        if c == "-" then pos = pos + 1; return -factor() end
        if c == "+" then pos = pos + 1; return factor() end
        if c == "(" then
            pos = pos + 1
            local v = expression()
            if peek() ~= ")" then error("Missing )", 0) end
            pos = pos + 1
            return v
        end
        return number()
    end
    local function term()
        local v = factor()
        while true do
            local c = peek()
            if c == "*" then pos = pos + 1; v = v * factor()
            elseif c == "/" then
                pos = pos + 1
                local d = factor()
                if d == 0 then error("Division by zero", 0) end
                v = v / d
            elseif c == "%" then
                pos = pos + 1
                local d = factor()
                if d == 0 then error("Modulo by zero", 0) end
                v = math.fmod(v, d)
            else return v end
        end
    end
    expression = function()
        local v = term()
        while true do
            local c = peek()
            if c == "+" then pos = pos + 1; v = v + term()
            elseif c == "-" then pos = pos + 1; v = v - term()
            else return v end
        end
    end
    local ok, result = pcall(function()
        local v = expression()
        if pos <= #s then error("Unexpected '" .. peek() .. "'", 0) end
        return v
    end)
    if not ok then return nil, tostring(result) end
    return result, s
end

local function runCalc(expr)
    local value, info = calculate(expr)
    if value == nil then
        S.calcResult = "Error: " .. tostring(info)
        return false, S.calcResult
    end
    local shown = (value % 1 == 0 and math.abs(value) < 1e15) and string.format("%.0f", value) or string.format("%.8g", value)
    S.calcResult = info .. " = " .. shown
    table.insert(S.calcHistory, 1, S.calcResult)
    if #S.calcHistory > 6 then table.remove(S.calcHistory) end
    return true, S.calcResult
end

local itemCache
local function loadItemCache()
    if itemCache then return itemCache end
    local ok, list = pcall(GetItemInfoList)
    if not ok or type(list) ~= "table" then return nil end
    itemCache = {}
    for _, it in ipairs(list) do
        itemCache[#itemCache + 1] = { id = it.id, name = it.name or "", lower = (it.name or ""):lower(),
            rarity = it.rarity, breakhit = it.breakhit, growtime = it.growtime }
    end
    return itemCache
end

local function searchItems(query)
    query = trim(query)
    if query == "" then S.itemResults = "Type a name or ID and press Search."; return end
    local cache = loadItemCache()
    if not cache then S.itemResults = "Item definitions are not loaded yet."; return end
    local lines, id = {}, tonumber(query)
    local q = query:lower()
    for _, it in ipairs(cache) do
        if (id and it.id == id) or (not id and it.lower:find(q, 1, true)) then
            lines[#lines + 1] = string.format("%d  %s  (rarity %s, %s hits)", it.id, it.name,
                tostring(it.rarity), tostring(it.breakhit))
            if #lines >= 12 then break end
        end
    end
    S.itemResults = #lines > 0 and table.concat(lines, "\n") or ("No items matched \"" .. query .. "\".")
end

local function fishTick(now)
    local f = S.fish
    if not f.enabled then return end
    local me = localPlayer()
    if not me or not me.pos then return end
    if f.state == "idle" then
        if itemCount(cfg.FishBait) <= 0 then
            notify("`4Out of bait (ID " .. cfg.FishBait .. "). Auto Fish stopped.")
            f.enabled = false; return
        end
        f.x = math.floor(me.pos.x / 32) + (cfg.FishDir == 1 and 1 or -1)
        f.y = math.floor(me.pos.y / 32) + 1
        f.bite = false; f.cast = f.cast + 1
        SendPacketRaw(false, { type = 3, value = cfg.FishBait, px = f.x, py = f.y, x = me.pos.x, y = me.pos.y })
        f.state, f.until_ = "waiting", now + 45000
    elseif f.state == "waiting" then
        if f.bite then
            SendPacketRaw(false, { type = 3, value = cfg.FishBait, px = f.x, py = f.y, x = me.pos.x, y = me.pos.y })
            f.caught = f.caught + 1
            f.state, f.until_ = "cooldown", now + 600
        elseif now >= f.until_ then
            f.state = "idle"
        end
    elseif f.state == "cooldown" and now >= f.until_ then
        f.state = "idle"
    end
end


local AP = { pending = {}, names = {}, uidStore = {}, UNITS = { wl = 1, dl = 100, bgl = 10000, black = 1000000, bl = 1000000 } }
function AP.key(s) return (trim(stripColor(s)):lower()) end
function AP.now() return Script.GetTime() end
function AP.later(ms, fn) queueJob(ms, fn) end
function AP.popup(netid, button) sendDialogReturn("dialog_name|popup\nnetID|" .. netid .. "|\nbuttonClicked|" .. button) end
function AP.uidSet() return AP.uidStore end
function AP.setCfg(k, v) Config.set(k, v) end
function AP.loadUids() AP.uidStore = {}; for id in tostring(cfg.PullBlacklist or ""):gmatch("%d+") do AP.uidStore[tonumber(id)] = true end end
function AP.saveUids() local l = {}; for id in pairs(AP.uidStore) do l[#l + 1] = id end table.sort(l); Config.set("PullBlacklist", table.concat(l, ",")) end
function AP.pull(netid, uid, name)
    if AP.isBlocked(uid, name) then return end
    local t = Script.GetTime()
    if S.pullCooldown[netid] and t - S.pullCooldown[netid] <= 500 then return end
    S.pullCooldown[netid] = t
    AP.popup(netid, "pull")
    local who = cleanName(name or "Player")
    addLog("General", "Auto Pull -> " .. who)
    if cfg.WrenchPullText ~= "" then sendChat(expand(cfg.WrenchPullText, who)) end
end

function AP.parseAmount(text)
    local t = tostring(text or ""):lower():gsub("%s+", "")
    if t == "" or t == "off" or t == "0" then return 0 end
    local num, unit = t:match("^(%d+%.?%d*)(%a*)$")
    if not num then return nil end
    local per = (unit == "") and 100 or AP.UNITS[unit]
    if not per then return nil end
    local wl = math.floor(tonumber(num) * per + 0.5)
    if wl <= 0 or wl > 2000000000 then return nil end
    return wl
end
function AP.fmtMin() return (cfg.PullMinWL or 0) > 0 and BK.fmtValue(cfg.PullMinWL) or "off" end
function AP.isBlocked(uid, name) return (uid and AP.uidSet()[uid]) or AP.names[AP.key(name)] or false end
function AP.count() local n = 0; for _ in pairs(AP.names) do n = n + 1 end for _ in pairs(AP.uidSet()) do n = n + 1 end return n end
function AP.listText()
    local l = {}
    for nm in pairs(AP.names) do l[#l + 1] = nm end
    for id in pairs(AP.uidSet()) do l[#l + 1] = "#" .. id end
    table.sort(l)
    return "Auto Pull blacklist: " .. (#l > 0 and table.concat(l, ", ") or "empty")
end
function AP.loadNames()
    AP.names = {}
    for nm in tostring(cfg.PullBlacklistNames or ""):gmatch("[^;]+") do AP.names[nm] = true end
    if AP.loadUids then AP.loadUids() end
end
function AP.persist()
    local l = {}
    for nm in pairs(AP.names) do l[#l + 1] = nm end
    table.sort(l)
    AP.setCfg("PullBlacklistNames", table.concat(l, ";"))
    AP.saveUids()
end
function AP.edit(action, arg)
    arg = trim(arg)
    if arg == "" or arg:find(";", 1, true) then return false, "Give a player name or a user ID." end
    local uid = arg:match("^%d+$") and tonumber(arg)
    local set, k = AP.names, AP.key(arg)
    if uid then set, k = AP.uidSet(), uid end
    if action == "add" then set[k] = true else set[k] = nil end
    AP.persist()
    return true, (action == "add" and "Auto Pull will skip " or "Auto Pull will pull again: ") .. arg
end
function AP.inventoryWL(d)
    local function num(v) return tonumber((tostring(v or "0"):gsub(",", ""))) or 0 end
    local function amt(id) return num(d:match("|" .. id .. "|([%d,]+)|")) end
    local owner = trim(stripColor(d:match("add_label_with_icon|big|(.-)``'s Inventory") or ""))
    local bank = num(d:match("Blue Gem Locks in the Bank:%s*`?%$?([%d,]+)"))
    return owner, amt(11550) * 1000000 + (amt(7188) + bank) * 10000 + amt(1796) * 100 + amt(242)
end
function AP.consider(netid, uid, name)
    if AP.isBlocked(uid, name) then return end
    if (cfg.PullMinWL or 0) <= 0 then return AP.pull(netid, uid, name) end
    local key = AP.key(name)
    if AP.pending[key] then return end
    local p = { netid = netid, uid = uid, name = name }
    AP.pending[key] = p
    AP.popup(netid, "viewinv")
    AP.later(2500, function()
        if AP.pending[key] ~= p then return end
        AP.pending[key] = nil
        if cfg.PullUnknown then AP.pull(p.netid, p.uid, p.name)
        else addLog("General", "Auto Pull skipped " .. cleanName(p.name or "Player") .. " (balance could not be read)") end
    end)
end
function AP.onInventory(d)
    if next(AP.pending) == nil then return false end
    local owner, total = AP.inventoryWL(d)
    local k, p = AP.key(owner), nil
    if AP.pending[k] then p = AP.pending[k]; AP.pending[k] = nil
    elseif not S.smodal then
        local only, n = nil, 0
        for key in pairs(AP.pending) do only = key; n = n + 1 end
        if n == 1 then p = AP.pending[only]; AP.pending[only] = nil end
    end
    if not p then return false end
    if total >= (cfg.PullMinWL or 0) then AP.pull(p.netid, p.uid, p.name)
    else addLog("General", ("Auto Pull skipped %s (%s is below %s)"):format(cleanName(p.name or "Player"), BK.fmtValue(total), BK.fmtValue(cfg.PullMinWL))) end
    return true
end

local function handleSpawn(d)
    if d:find("type|local", 1, true) then S.pullSuppressUntil = Script.GetTime() + 3000; COLLECT.enterWorld(); return end
    if not cfg.AutoPull or Script.GetTime() < (S.pullSuppressUntil or 0) then return end
    local netid = tonumber(d:match("netID|(%d+)"))
    local name  = d:match("name|([^\n|]+)")
    local uid   = tonumber(d:match("userID|(%d+)"))
    local tx, ty = d:match("posXY|(%d+)|(%d+)")
    if not netid or not tx then return end
    tx, ty = math.floor(tonumber(tx) / 32), math.floor(tonumber(ty) / 32)
    for i = 1, 5 do
        local sx, sy = cfg["Pull" .. i .. "X"], cfg["Pull" .. i .. "Y"]
        if sx > 0 and sy > 0 and tx == sx and math.abs(ty - sy) <= 1 then
            AP.consider(netid, uid, name)
            return
        end
    end
end

local MAGPLANT_FG = 5638
local function startMagScan()
    local m = S.mag
    if m.running then notify("`4A Magplant scan is already running."); return end
    local okw, w = pcall(GetWorld)
    if not okw or type(w) ~= "table" or not w.width or w.width <= 0 then notify("`4Not in a world."); return end
    local rows = math.max(1, math.floor(16384 / w.width))
    local found = {}
    for y = 0, w.height - 1, rows do
        local ok, tiles = pcall(Client.GetTiles, 0, y, w.width, rows)
        if ok and type(tiles) == "table" then
            for _, t in ipairs(tiles) do if t.fg == MAGPLANT_FG then found[#found + 1] = { x = t.x, y = t.y } end end
        end
    end
    if #found == 0 then notify("`4No Magplants found in this world."); return end
    m.running, m.queue, m.idx, m.data, m.waitUntil = true, found, 0, {}, 0
    m.progress = "0 / " .. #found
    notify("Scanning " .. #found .. " Magplants...")
end

local function magTick(now)
    local m = S.mag
    if not m.running or now < m.waitUntil then return end
    m.idx = m.idx + 1
    if m.idx > #m.queue then
        local list = {}
        for id, e in pairs(m.data) do list[#list + 1] = { id = id, name = e.name, stock = e.stock } end
        table.sort(list, function(a, b) return a.stock > b.stock end)
        local lines = { "Scanned " .. #m.queue .. " Magplants." }
        for _, e in ipairs(list) do
            if #lines >= 14 then lines[#lines + 1] = "..."; break end
            lines[#lines + 1] = string.format("[%s] %s (ID %s)", fmtNum(e.stock), e.name, e.id)
        end
        m.report, m.running = table.concat(lines, "\n"), false
        notify("Magplant scan complete.")
        return
    end
    local t = m.queue[m.idx]
    SendPacketRaw(false, { type = 3, value = 32, px = t.x, py = t.y, x = t.x * 32, y = t.y * 32 })
    m.progress = m.idx .. " / " .. #m.queue
    m.waitUntil = now + (#m.queue > 10 and 450 or 700)
end

local function handleMagDialog(d)
    local clean = d:gsub("`.", "")
    local name, id = clean:match("add_label_with_icon|small|([^|]+)|left|(%d+)|")
    local stock = clean:match("Stock: (%d+) items%.")
    if name and id and stock then
        local e = S.mag.data[id] or { name = name, stock = 0 }
        e.stock = e.stock + tonumber(stock)
        S.mag.data[id] = e
    end
    S.mag.waitUntil = 0
end

local function setAfk(on)
    if on and S.afkSince == 0 then
        S.afkSince = Script.GetTime()
        if cfg.AfkMessage ~= "" then sendChat(cfg.AfkMessage) end
    elseif not on and S.afkSince ~= 0 then
        S.afkSince = 0
        if cfg.AfkBackMessage ~= "" then sendChat(cfg.AfkBackMessage) end
    end
end

S.adc = { last = 0, flip = false }
local function antiDcActive() return cfg.AntiDC or (cfg.AfkAntiDC and S.afkSince ~= 0) end
local function antiDcTick(now)
    if not antiDcActive() or now - S.adc.last < cfg.AntiDCInterval * 1000 then return end
    S.adc.last = now
    local me = localPlayer()
    if not (me and me.pos) then return end
    S.adc.flip = not S.adc.flip
    if cfg.AntiDCMode == 2 then
        local px, py = tilePos()
        if not px or not py then return end
        local tx = px + (S.adc.flip and 1 or -1)
        pcall(FindPath, tx, py)
        queueJob(900, function() pcall(FindPath, px, py) end)
    else
        SendPacketRaw(false, { type = 0, x = me.pos.x, y = me.pos.y, state = S.adc.flip and 16 or 0 })
    end
end

local function remeValue(p) if p == 19 or p == 28 or p == 0 then return 0 end return tonumber(string.sub(tostring(math.floor(p / 10) + (p % 10)), -1)) end
local function qemeValue(p) if p >= 10 then return tonumber(string.sub(tostring(p), -1)) elseif p == 0 then return 1 else return p end end
local function lemeValue(p)
    if p == 1 or p == 10 or p == 29 then return 1 elseif p == 0 or p == 19 or p == 28 then return 0 end
    return tonumber(string.sub(tostring(math.floor(p / 10) + (p % 10)), -1))
end
local function cemeValue(p)
    if p == 0 or p == 19 or p == 28 then return 0 elseif p == 1 or p == 10 or p == 29 then return 1
    elseif p == 2 or p == 11 or p == 20 then return 2 elseif p == 3 or p == 12 or p == 21 or p == 30 then return 3 end
    return tonumber(string.sub(tostring(math.floor(p / 10) + (p % 10)), -1))
end
local function lewaValue(p)
    local j = p
    if p >= 10 then j = tonumber(string.sub(tostring(p), -1)) end
    if p == 10 or p == 20 or p == 30 then j = 0
    elseif p == 19 or p == 29 or p == 9 then j = 9
    elseif p == 1 or p == 11 or p == 21 or p == 31 or p == 0 then j = 1 end
    return j
end

local CASINO_MODES = { "Off", "Reme", "Qeme", "Leme", "Leme S", "Ceme", "Lewa", "All" }

local function casinoText(p, real)
    local tag = real and "`2[REAL] " or "`4[FAKE] "
    local mode, name, x, verdict = cfg.CasinoMode, "", 0, ""
    if mode == 7 then
        local body = "`b[`cReme : `b" .. remeValue(p) .. "`b] [`cLeme : `b" .. lemeValue(p) .. "`b] [`cQeme : `b" .. qemeValue(p) .. "`b]"
        if cfg.CasinoFormat == 2 then return tag .. "`9(" .. p .. ") " .. body end
        return tag .. body .. " `9(" .. p .. ")"
    end
    if mode == 1 then
        name, x = "Reme", remeValue(p)
        if x == 0 then verdict = "`2[WIN x3]" elseif x == 1 then verdict = "`4[Lose]" end
    elseif mode == 2 then
        name, x = "Qeme", qemeValue(p)
        if x == 0 then verdict = "`2[WIN x3]" elseif x == 1 or p == 0 then verdict = "`4[Lose]" end
    elseif mode == 3 then
        name, x = "Leme", lemeValue(p)
        if x == 1 then verdict = "`2[WIN x3]" elseif x == 0 then verdict = "`2[WIN x4]" elseif x == 2 or x == 9 then verdict = "`4[Lose]" end
    elseif mode == 4 then
        name, x = "Leme S", lemeValue(p)
        if p == 0 then verdict = "`4[Lose]" elseif x == 0 then verdict = "`2[WIN x5]" elseif x == 1 then verdict = "`2[WIN x3]"
        elseif x == 2 or x == 9 then verdict = "`4[Lose]" end
    elseif mode == 5 then
        name, x = "Ceme", cemeValue(p)
        if x == 0 then verdict = "`2[WIN x4]" elseif x == 1 then verdict = "`4[Lose]" elseif x == 2 then verdict = "`2[WIN x3]"
        elseif x == 3 then verdict = "`b[HOSTER WIN]" end
    elseif mode == 6 then
        name, x = "Lewa", lewaValue(p)
        local m = cfg.CasinoLewaMulti
        if x == 9 then verdict = "`2[WIN x3]" elseif x == 0 then verdict = "`2[WIN x" .. m .. "]" end
        if m == 5 and x == 1 then verdict = "`4[Lose]"
        elseif m == 6 and (x == 1 or x == 2) then verdict = "`4[Lose]"
        elseif m == 7 and (x == 1 or x == 2 or x == 3) then verdict = "`4[Lose]" end
    end
    local body = "`b[`c" .. name .. " `0: `b" .. x .. "`b]"
    if verdict ~= "" then body = body .. " " .. verdict end
    if cfg.CasinoFormat == 2 then return tag .. "`9(" .. p .. ") " .. body end
    return tag .. body .. " `9(" .. p .. ")"
end

local function annotateSpin(text)
    if cfg.CasinoMode == 0 or not text:find("spun the wheel", 1, true) then return nil end
    local real = not (text:find("<", 1, true) or text:find("[FAKE]", 1, true))
    local n = stripColor(text):match("and got (%d+)")
    if not n then return nil end
    local shown = real and text or ("`4[FAKE TYPER] `w" .. text)
    addLog("Casino", (real and "" or "[FAKE] ") .. stripColor(text))
    if real then return casinoText(tonumber(n), true) end
    return shown
end

S.spamIdx, S.spamNextAt = 1, 0
local function spamList()
    local list = {}
    for part in (cfg.SpamTexts .. "|"):gmatch("(.-)|") do
        part = trim(part)
        if part ~= "" then list[#list + 1] = part end
    end
    return list
end
local function setSpamList(list) Config.set("SpamTexts", table.concat(list, "|")) end
local function setSpam(on)
    Config.set("SpamEnabled", on)
    if on and #spamList() == 0 then
        Config.set("SpamEnabled", false)
        notify("`4Add at least one spam message first.")
        return
    end
    S.spamNextAt = 0
    notify("Auto-Spam is now " .. (cfg.SpamEnabled and "`2ON" or "`4OFF"))
end
local function spamTick(now)
    if not cfg.SpamEnabled or now < S.spamNextAt then return end
    local list = spamList()
    if #list == 0 then cfg.SpamEnabled = false; return end
    if S.spamIdx > #list then S.spamIdx = 1 end
    sendChat(list[S.spamIdx])
    S.spamIdx = S.spamIdx + 1
    S.spamNextAt = now + cfg.SpamInterval
end

S.sb  = { running = false, count = 0, nextAt = 0, startedAt = 0 }
S.sdb = { running = false, count = 0, nextAt = 0 }
local MEGAPHONE_ID = 2480

SHIFTSB = (function()



local TAG        = "#ShiftSB"
local DELAY      = 180
local MAX_LEN    = 100
local WEBHOOK    = ""
local MAX_TRIES  = 30
local RETRY_SEC  = 8
local MAX_QUEUE  = 20

local queue = {}
local running, copySign = false, false
local total, sent, nextAt, lastSentAt = 0, 0, 0, 0
local world, lastMsg = "", ""
local home = nil
local totGems, totBgems, lastWasB = 0, 0, false
local reconnects = 0
local nickPending = false
local baseName = nil

local function say(text, delay)
  local line = "`c[ShiftSB]: `o" .. text
  LogToConsole(line)
  local ok, me = pcall(GetLocal)
  if ok and me and me.netid and me.netid ~= -1 then
    SendVariantList({[0] = "OnTalkBubble", [1] = me.netid, [2] = line}, -1, delay or 0)
  end
end

local function value(id)
  local c = UI.Get(id)
  return c and tostring(c.value or "") or ""
end

local function flag(id)
  local c = UI.Get(id)
  return c ~= nil and (c.value == true or c.value == 1)
end

local function strip(s) return (tostring(s):gsub("`.", "")) end

local function jesc(s)
  s = tostring(s):gsub("\\", "\\\\"):gsub('"', '\\"'):gsub("%c", " ")
  return s
end

local function fmtGems(g)
  if g >= 1000000 then return string.format("%.1fM", g / 1000000)
  elseif g >= 1000 then return string.format("%.1fk", g / 1000) end
  return tostring(g)
end

local function status(t) UI.Set("xsb_status", {text = t}) end

local function firstWord(name)
  local n = strip(name):gsub("Dr%.", ""):gsub("@", ""):gsub(" of Legend", "")
                       :gsub("%[BOOST%]", ""):gsub("%[ELITE%]", "")
  return n:match("%S+") or n
end

local function hookUrl()
  local url = value("xsb_hook"):match("^%s*(.-)%s*$")
  if url:find("^https://discord%.com/api/webhooks/")
     or url:find("^https://discordapp%.com/api/webhooks/") then
    return url
  end
  return nil
end

local function enqueue(item)
  if value("xsb_hook") == "" then return end
  if #queue >= MAX_QUEUE then table.remove(queue, 1) end
  queue[#queue + 1] = item
end

local function post(text) enqueue({text = text}) end

local function postSB()
  local me = GetLocal()
  local gems = lastWasB and totBgems or totGems
  enqueue({
    sb = true,
    player = firstWord(me and me.name or "?"),
    gems = fmtGems(gems) .. (lastWasB and " Bgems" or " Gems"),
    world = world, sent = sent, total = total, msg = lastMsg,
    eta = math.max(0, (total - sent) * DELAY),
  })
end

local function field(name, val, inline)
  return string.format('{"name":"%s","value":"%s","inline":%s}',
    jesc(name), jesc(val), inline and "true" or "false")
end

local function flush()
  if #queue == 0 then return end
  local url = hookUrl()
  local item = table.remove(queue, 1)
  if not url then say("`4That is not a Discord webhook link") return end

  local id = value("xsb_discord"):match("%d+")
  local mention = id and ("<@" .. id .. ">") or ""
  local allowed = id and ('{"users":["' .. id .. '"]}') or '{"parse":[]}'
  local body
  if item.sb then
    local fields = table.concat({
      field("Player", item.player .. (id and ("\n" .. mention) or ""), false),
      field("Total gems", item.gems, true),
      field("World", item.world, true),
      field("Broadcast", item.sent .. " / " .. item.total, true),
      field("Text", strip(item.msg), false),
      field("ETA", (item.eta // 60) .. " min " .. (item.eta % 60) .. " sec", false),
    }, ",")
    body = '{"username":"ShiftProxy SB","allowed_mentions":' .. allowed ..
      ',"embeds":[{"title":"Super Broadcast","color":14177041,"fields":[' .. fields .. ']}]}'
  else
    body = '{"username":"ShiftProxy SB","content":"' .. jesc(strip(item.text)) ..
      '","allowed_mentions":{"parse":[]}}'
  end
  local r = MakeRequest(url, "POST", {["Content-Type"] = "application/json"}, body, 5000)
  if r.error then say("`4Webhook failed (" .. tostring(r.status) .. ")") end
end

local function curWorld()
  local ok, w = pcall(GetWorld)
  if ok and type(w) == "table" and w.name and w.name ~= "" then return w.name end
  return nil
end

local function inTarget()
  local n = curWorld()
  if not n or world == "" or n:upper() ~= world:upper() then return false end
  local ok, me = pcall(GetLocal)
  return ok and me ~= nil and me.netid ~= nil and me.netid ~= -1
end

local function myTile()
  local ok, me = pcall(GetLocal)
  if not ok or not me or not me.pos then return nil end
  return math.floor(me.pos.x / 32), math.floor(me.pos.y / 32)
end

local function atHome()
  local x, y = myTile()
  return x and home and math.abs(x - home.x) <= 1 and math.abs(y - home.y) <= 1
end

local function goBack()
  if not home then return end
  for _ = 1, 6 do
    if not running or atHome() then return end
    FindPath(home.x, home.y)
    for _ = 1, 12 do
      Sleep(250)
      if not running or atHome() then return end
    end
  end
end

local function applyNick()
  if not baseName then return end
  local cmd
  if flag("xsb_nickmod") then cmd = "/nick `#@" .. baseName .. "`9[" .. world .. "]"
  elseif flag("xsb_nickmvp") then cmd = "/nick " .. baseName .. "x" .. world end
  if cmd then
    SendPacket(2, "action|input\n|text|" .. cmd)
    Sleep(1600)
  end
end

local function finish(text, warp)
  if not running then return end
  running = false
  local msg = text .. " (" .. sent .. "/" .. total .. ")"
  status(msg)
  say("`2" .. msg)
  post(msg .. " in " .. world .. " | gems " .. fmtGems(totGems) .. ", bgems " .. fmtGems(totBgems))
  local dest = value("xsb_wdone"):match("^%s*(.-)%s*$")
  if warp and dest ~= "" then
    SendPacket(2, "action|input\n|text|/warp " .. dest)
  end
end

local function stop(why) finish(why or "SB stopped", false) end

local function build()
  local m = value("xsb_msg"):gsub("[\r\n|]", " ")
  m = m:gsub("#[Ss][Hh][Ii][Ff][Tt][Pp][Rr][Oo][Xx][Yy]", "")
  m = m:match("^%s*(.-)%s*$")
  if m == "" then return nil end
  local room = MAX_LEN - #TAG - 1
  if #m > room then
    m = m:sub(1, room)
    m = m:match("^(.*)%s%S*$") or m
    m = m:gsub("%(%w*$", "")
    m = m:match("^%s*(.-)%s*$")
  end
  return m .. " " .. TAG
end

local function start()
  if running then return end
  local n = math.floor(tonumber(value("xsb_amount")) or 0)
  if n <= 0 then status("Amount must be above 0") return end
  if not build() then status("Message is empty") return end
  local name = curWorld()
  if not name then status("Join a world first") return end
  world = name
  local x, y = myTile()
  home = x and {x = x, y = y} or nil
  if not baseName then baseName = firstWord(GetLocal().name) end
  total, sent, nextAt, lastSentAt = n, 0, 0, 0
  totGems, totBgems, reconnects = 0, 0, 0
  running = true
  say("`2Super Broadcast started `oin `w" .. world)
  post("SB started in " .. world .. ". Amount: " .. n)
  say("`9Amount: `w" .. n .. " `9Duration: `w" .. ((n - 1) * DELAY // 60) .. " min", 1500)
end

local function reconnect()
  if inTarget() then return true end
  if not flag("xsb_autorec") then stop("Disconnected, SB stopped") return false end
  post("Lost connection to " .. world .. ", reconnecting...")
  for i = 1, MAX_TRIES do
    if not running then return false end
    status(string.format("Reconnecting %d/%d to %s", i, MAX_TRIES, world))
    if not inTarget() then
      SendPacket(3, "action|join_request\nname|" .. world .. "|\ninvitedWorld|0")
      for _ = 1, 32 do
        Sleep(250)
        if inTarget() then break end
      end
    end
    if inTarget() then
      Sleep(1500)
      goBack()
      reconnects = reconnects + 1
      say("`2Reconnected to `w" .. world)
      post("Reconnected to " .. world .. " (#" .. reconnects .. ")")
      nextAt = math.max(nextAt, os.time() + 2)
      nickPending = true
      return true
    end
    for _ = 1, RETRY_SEC * 4 do
      if not running then return false end
      Sleep(250)
      if inTarget() then break end
    end
  end
  stop("Reconnect failed, SB stopped")
  return false
end

local function sendSB()
  if not reconnect() then return end
  lastMsg = build()
  if not lastMsg then stop("Message is empty") return end
  sent = sent + 1
  nextAt = os.time() + DELAY
  lastSentAt = os.time()
  say("`eSending SB `w" .. sent .. "/" .. total)
  LogToConsole("[ShiftSB] sending: /sb " .. lastMsg)
  SendPacket(2, "action|input\n|text|/sb " .. lastMsg)
  say("`9Remaining: `w" .. (total - sent), 1500)
  postSB()
end

local function tick()
  if nickPending then nickPending = false applyNick() end
  if not running then return end

  if not inTarget() then
    if not reconnect() then return end
  end

  if sent >= total then
    if os.time() >= lastSentAt + 10 then finish("All SBs sent", true) end
    return
  end

  local left = math.max(0, nextAt - os.time())
  if left == 0 then
    sendSB()
  else
    local rem = (total - sent) * DELAY
    status(string.format("Sent %d/%d | next %d:%02d | ETA %dm | Gems %s%s",
      sent, total, left // 60, left % 60, rem // 60,
      fmtGems(totGems), totBgems > 0 and (" + " .. fmtGems(totBgems) .. " Bgems") or ""))
  end
end

local function setCopy(on)
  copySign = on
  UI.Set("xsb_copy", {text = on and "Copy Sign: waiting, wrench a sign" or "Copy Sign"})
end

local function build_ui()
UI.Window("xsb_win", {title = "ShiftProxy | Auto SB v2", width = 400, height = 560})
UI.Text("xsb_l1", {parent = "xsb_win", text = "SB message"})
UI.Input("xsb_msg", {parent = "xsb_win", value = ""})
UI.Button("xsb_copy", {parent = "xsb_win", text = "Copy Sign"})
UI.Text("xsb_l2", {parent = "xsb_win", text = "Amount of SBs (1 every 3 min)"})
UI.Input("xsb_amount", {parent = "xsb_win", value = "20"})
UI.Text("xsb_l4", {parent = "xsb_win", text = "World to warp to when done (optional)"})
UI.Input("xsb_wdone", {parent = "xsb_win", value = ""})
UI.Checkbox("xsb_autorec", {parent = "xsb_win", text = "Auto reconnect + walk back", value = true})
UI.Checkbox("xsb_nickmod", {parent = "xsb_win", text = "Auto nick (Mod style)", value = false})
UI.Checkbox("xsb_nickmvp", {parent = "xsb_win", text = "Auto nick (MVP style)", value = false})
UI.Text("xsb_l3", {parent = "xsb_win", text = "Discord webhook (optional)"})
UI.Input("xsb_hook", {parent = "xsb_win", value = WEBHOOK})
UI.Text("xsb_l5", {parent = "xsb_win", text = "Discord ID to ping (optional)"})
UI.Input("xsb_discord", {parent = "xsb_win", value = ""})
UI.Button("xsb_test", {parent = "xsb_win", text = "TEST WEBHOOK"})
UI.Button("xsb_start", {parent = "xsb_win", text = "START"})
UI.Button("xsb_stop", {parent = "xsb_win", text = "STOP"})
UI.Button("xsb_hide", {parent = "xsb_win", text = "HIDE (/sbui to show)"})
UI.Text("xsb_status", {parent = "xsb_win", text = "Idle | " .. TAG .. " is added automatically"})

end
Script.On("OnUI", "shiftsb_ui", function(id, event, val)
  if event == "click" then
    if id == "xsb_start" then start()
    elseif id == "xsb_stop" then stop()
    elseif id == "xsb_test" then post("ShiftProxy webhook works")
    elseif id == "xsb_copy" then setCopy(not copySign)
    elseif id == "xsb_hide" then UI.Set("xsb_win", {visible = false}) end
  elseif event == "change" then
    local on = (val == 1 or val == true)
    if id == "xsb_nickmod" and on then UI.Set("xsb_nickmvp", {value = false}) end
    if id == "xsb_nickmvp" and on then UI.Set("xsb_nickmod", {value = false}) end
    if (id == "xsb_nickmod" or id == "xsb_nickmvp") and on and curWorld() then
      if not baseName then baseName = firstWord(GetLocal().name) end
      if world == "" then world = curWorld() end
      nickPending = true
    end
  end
end)

AddHook("OnVariant", "shiftsb_watch", function(v)
  if copySign and v[0] == "OnDialogRequest" then
    local sign = tostring(v[1]):match("add_text_input|display_text||([^|]*)|")
    if sign then
      UI.Set("xsb_msg", {value = sign})
      setCopy(false)
      say("`2Sign text copied: `w" .. sign)
      return true
    end
  elseif running and v[0] == "OnConsoleMessage" then
    local m = tostring(v[1])
    if m:find("have a pending one", 1, true) and sent > 0 then
      sent = sent - 1
      nextAt = os.time() + 30
      say("`4SB pending, retrying in 30s")
    elseif m:find("annoy with broadcasts again", 1, true) then

      if sent < total and nextAt > os.time() then nextAt = os.time() end
    elseif m:find("sent", 1, true) and m:find("Gems", 1, true) then
      local b = m:match("([%d,]+) Black Gems")
      if b then
        totBgems = totBgems + (tonumber((b:gsub(",", ""))) or 0)
        lastWasB = true
      else
        local g = m:match("([%d,]+) Gems")
        totGems = totGems + (tonumber(((g or "0"):gsub(",", ""))) or 0)
        lastWasB = false
      end
    end
  end
  return false
end)

local function open()
  if not UI.Get("xsb_win") then build_ui() end
  UI.Set("xsb_win", {visible = true})
end
return {
  open = open,
  start = function() open() start() end,
  stop = function() stop() end,
  copy = function() open() setCopy(not copySign) end,
  reset = function() sent = 0 end,
  loop = function() tick() flush() end,
}
end)()

local function startSDB(reset)
    local sdb = S.sdb
    if trim(cfg.SDBLine1 .. cfg.SDBLine2 .. cfg.SDBLine3) == "" then notify("`4Enter at least one SDB line first."); return end
    if reset or sdb.count >= cfg.SDBMax then sdb.count = 0 end
    sdb.running, sdb.nextAt = true, 0
    notify(string.format("Super Duper Broadcast `2started`w: %d to send.", cfg.SDBMax - sdb.count))
end
local function stopSDB() if S.sdb.running then S.sdb.running = false; notify("Super Duper Broadcast `4stopped") end end
local function resetSDB() S.sdb.count = 0 end

local function broadcastTick(now)
    local sdb = S.sdb
    if sdb.running and now >= sdb.nextAt then
        if itemCount(MEGAPHONE_ID) <= 0 then
            sdb.running = false
            notify("`4You have no Megaphone. SDB stopped.")
            return
        end
        sendDialogReturn("dialog_name|megaphone\nline|" .. cfg.SDBLine1 .. "\nline2|" .. cfg.SDBLine2 .. "\nline3|" .. cfg.SDBLine3)
        sdb.count = sdb.count + 1
        notify(string.format("SDB sent `2%d`w/`4%d", sdb.count, cfg.SDBMax))
        if sdb.count >= cfg.SDBMax then sdb.running = false; notify("`2Super Duper Broadcast finished."); return end
        local minutes = (cfg.SDBExtraTimer == 0) and 3 or (5 + cfg.SDBExtraTimer)
        sdb.nextAt = now + minutes * 60000 - 6000
    end
end


S.btk = { p1 = 0, p2 = 0, prize = 0, winner = nil, busy = false, seq = nil, seats = {} }
local BTK_POS = {
    { "Host Center", "BTKCenter" },
}
local BTK_BLACK, BTK_BLUE, BTK_DL, BTK_WL = 11550, 7188, 1796, 242
local CHAND_ID = 340

local function runSeq(steps, onDone)
    local i = 0
    local epoch = BK.epoch or 0
    local function nextStep()
        if (BK.epoch or 0) ~= epoch then if onDone then onDone(true) end return end
        i = i + 1
        if i > #steps then if onDone then onDone(false) end return end
        local ok, wait = pcall(steps[i])
        if not ok then addLog("Errors", "BTK step failed: " .. tostring(wait)); notify("`cA BTK step failed, check the log."); wait = "stop" end
        if wait == "stop" then if onDone then onDone(true) end return end
        if type(wait) == "table" and wait.insert then
            for k, st in ipairs(wait.insert) do table.insert(steps, i + k, st) end
            wait = wait.after or 0
        end
        if type(wait) == "table" and wait.untilFn then
            local deadline = Script.GetTime() + (wait.timeout or 6000)
            local function poll()
                local okp, done = pcall(wait.untilFn)
                if (BK.epoch or 0) ~= epoch then if onDone then onDone(true) end return end
                if (okp and done) or Script.GetTime() >= deadline then
                    if wait.finish then pcall(wait.finish) end
                    queueJob(wait.after or 150, nextStep)
                else queueJob(wait.poll or 150, poll) end
            end
            queueJob(wait.poll or 150, poll)
        else
            queueJob(tonumber(wait) or 600, nextStep)
        end
    end
    nextStep()
end

local function snapTo(x, y, state)
    local me = localPlayer()
    pcall(SetLocalPos, x * 32, y * 32)
    SendPacketRaw(false, { type = 0, netid = me and me.netid or 0, x = x * 32, y = y * 32, px = -1, py = -1, state = state or 0, extrasize = 0 })
end

local function goTo(x, y)
    local px, py = tilePos()
    if px == x and py == y then return 0 end
    snapTo(x, y)
    return { untilFn = function() local qx, qy = tilePos(); return qx == x and qy == y end,
        timeout = 1200, after = 250,
        finish = function() local qx, qy = tilePos(); if qx ~= x or qy ~= y then snapTo(x, y) end end }
end

local function btkP(prefix) return { x = cfg[prefix .. "X"], y = cfg[prefix .. "Y"] } end
local function btkList(key)
    local t = {}
    for x, y in tostring(cfg[key] or ""):gmatch("(%d+),(%d+)") do t[#t + 1] = { x = tonumber(x), y = tonumber(y) } end
    return t
end

function BK.listAdd(key, max, label, x, y)
    local list = btkList(key)
    if #list >= max then notify("`c" .. label .. " already has " .. max .. " tile(s). Clear it first."); return end
    for _, t in ipairs(list) do if t.x == x and t.y == y then notify("`cThat tile is already in " .. label .. "."); return end end
    list[#list + 1] = { x = x, y = y }
    local parts = {}
    for _, t in ipairs(list) do parts[#parts + 1] = t.x .. "," .. t.y end
    Config.set(key, table.concat(parts, ";"))
    BK.saveWorld()
    notify(label .. " tile " .. #list .. "/" .. max .. " set to (" .. x .. ", " .. y .. ")")
end

function BK.listClear(key, label) Config.set(key, ""); BK.saveWorld(); notify(label .. " tiles cleared.") end

local function btkAddBreak(side)
    local x, y = tilePosAny()
    if not x then notify("`cYou are not in a world."); return end
    local max = (cfg.BTKChandTiles == 1) and 1 or 3
    BK.listAdd("BTKBreak" .. side .. "List", max, "Break P" .. side, x, y)
end
local function btkClearBreak(side) BK.listClear("BTKBreak" .. side .. "List", "Break P" .. side) end
local function btkListText(key)
    local parts = {}
    for _, t in ipairs(btkList(key)) do parts[#parts + 1] = "(" .. t.x .. "," .. t.y .. ")" end
    return #parts == 0 and "none" or table.concat(parts, " ")
end

local function btkPositions()
    local function tiles(key, legacy)
        local l = btkList(key)
        if #l == 0 and (cfg[legacy .. "X"] or 0) > 0 then l = { { x = cfg[legacy .. "X"], y = cfg[legacy .. "Y"] } } end
        return l
    end
    return {
        b1 = tiles("BTKBet1List", "BTKBet1"),
        b2 = tiles("BTKBet2List", "BTKBet2"),
        p1 = btkList("BTKBreak1List"),
        p2 = btkList("BTKBreak2List"),
        tax = tiles("BTKTaxList", "BTKTax"),
        center = btkP("BTKCenter"),
    }
end

local function btkSetHere(label)
    local x, y = tilePosAny()
    if not x then notify("`cYou are not in a world."); return end
    local bs = label:match("^Bet P(%d)$")
    if bs then BK.listAdd("BTKBet" .. bs .. "List", 2, label, x, y); return end
    if label == "Tax Tile" then BK.listAdd("BTKTaxList", 5, label, x, y); return end
    for _, e in ipairs(BTK_POS) do
        if e[1] == label then Config.set(e[2] .. "X", x); Config.set(e[2] .. "Y", y) end
    end
    BK.saveWorld()
    notify(label .. " set to (" .. x .. ", " .. y .. ")")
end

local function objectsList() local ok, o = pcall(Client.GetObjects); return ok and type(o) == "table" and o or {} end
local function objTile(o) return math.floor(o.pos.x / 32), math.floor(o.pos.y / 32) end

function BK.worldLog(text) addLog("Casino", "[" .. (cfg.BTKMode == 2 and "BJ" or "BTK") .. "] " .. tostring(text)) end
function BK.logEvent(text) addLog("General", "[" .. (cfg.BTKMode == 2 and "BJ" or "BTK") .. "] " .. tostring(text)) end

-- Active break tiles for side i (1 or 2):
-- BJ always uses 1 tile; BTK uses either 1 tile (places 3 times total) or 3 tiles (places 1 time each).
local function breakTiles(i)
    local p = btkPositions()
    local list = (i == 1) and p.p1 or p.p2
    if cfg.BTKMode == 2 or cfg.BTKChandTiles == 1 then
        return list[1] and { list[1] } or {}
    end
    local out = {}
    for k = 1, math.min(#list, 3) do out[k] = list[k] end
    return out
end

function BK.chandMaxPerTile()
    if cfg.BTKMode == 2 then return 3 end
    return (cfg.BTKChandTiles == 1) and 3 or 1
end

S.btk.ch = { active = false, busy = false, tiles = {}, status = "Idle", gen = 0 }
local function chandTileEmpty(t)
    local ok, tile = pcall(GetTile, t.x, t.y)
    return ok and type(tile) == "table" and (tile.fg or 0) == 0
end
local function chandBroken(t)
    local ok, tile = pcall(GetTile, t.x, t.y)
    return ok and type(tile) == "table" and (tile.fg or 0) ~= CHAND_ID
end
local function chandStop(msg)
    local ch = S.btk.ch
    ch.active, ch.busy = false, false
    ch.status = msg or "Stopped"
    if msg then notify("Chandeliers: " .. msg) end
end
local function chandTick(gen)
    local ch = S.btk.ch
    if not ch.active or gen ~= ch.gen then return end
    local now = Script.GetTime()
    local max = BK.chandMaxPerTile()
    local nextTile, finished = nil, true
    for _, t in ipairs(ch.tiles) do
        if t.placed then
            if not chandTileEmpty(t) then
                t.seen, t.fails = true, 0
            elseif now - t.at > 1500 then
                t.placed = false
                if t.seen then
                    BK.worldLog(string.format("Chandelier broken at (%d,%d) %d/%d", t.x, t.y, t.n, max))
                else
                    t.n = math.max(0, t.n - 1)
                    t.fails = (t.fails or 0) + 1
                    if t.fails >= 3 then
                        chandStop(string.format("could not place at (%d,%d). Check range and backpack chandeliers.", t.x, t.y))
                        return
                    end
                end
            end
        end
        if not t.placed and t.n < max and not nextTile then nextTile = t end
        if t.placed or t.n < max then finished = false end
    end
    if finished then ch.done = true; chandStop("all " .. max .. " placements used on every tile"); return end
    if nextTile and not ch.busy and not S.btk.busy and chandTileEmpty(nextTile) then
        if itemCount(CHAND_ID) <= 0 then chandStop("no chandeliers left in your inventory."); return end
        ch.busy = true
        local t = nextTile
        ch.status = string.format("Placing (%d,%d) %d/%d", t.x, t.y, t.n + 1, max)
        runSeq({
            BK.centerStep(),
            function()
                SendPacketRaw(false, { type = 3, value = CHAND_ID, px = t.x, py = t.y, x = t.x * 32, y = t.y * 32 })
                t.n, t.placed, t.at, t.seen = t.n + 1, true, Script.GetTime(), false
                notify("Chandelier placed " .. t.n .. "/" .. max)
                BK.worldLog(string.format("Chandelier placed at (%d,%d) %d/%d", t.x, t.y, t.n, max))
                return 400
            end,
        }, function() ch.busy = false end)
    end
    queueJob(400, function() chandTick(gen) end)
end
local function chandStart()
    local ch = S.btk.ch
    if ch.active then notify("`cChandelier manager is already running."); return end
    ch.tiles = {}
    for side = 1, 2 do
        for _, t in ipairs(breakTiles(side)) do
            local entry = { x = t.x, y = t.y, n = 0, placed = false, at = 0, seen = false, fails = 0 }
            if not chandTileEmpty(entry) then entry.n, entry.placed, entry.at, entry.seen = 1, true, Script.GetTime(), true end
            ch.tiles[#ch.tiles + 1] = entry
        end
    end
    if #ch.tiles == 0 then notify("`cSelect at least one break tile first."); return end
    ch.gen = ch.gen + 1
    local gen = ch.gen
    ch.active, ch.busy, ch.done, ch.status = true, false, false, "Watching " .. #ch.tiles .. " tile(s)"
    notify("Chandelier manager started on " .. #ch.tiles .. " tile(s) (" .. BK.chandMaxPerTile() .. "x each)")
    queueJob(400, function() chandTick(gen) end)
end
local function chandText()
    local ch = S.btk.ch
    local max = BK.chandMaxPerTile()
    local parts = {}
    for _, t in ipairs(ch.tiles) do parts[#parts + 1] = string.format("(%d,%d) %d/%d%s", t.x, t.y, t.n, max, t.placed and "" or " broken") end
    return ch.status .. (#parts > 0 and ("\n" .. table.concat(parts, "  ")) or "")
end

BK.PRESETS = {}
BK.KEYS = {
    "BTKCenterX", "BTKCenterY", "BTKSpot1X", "BTKSpot1Y", "BTKSpot2X", "BTKSpot2Y",
    "BTKBet1List", "BTKBet2List", "BTKBreak1List", "BTKBreak2List", "BTKTaxList",
}
S.btkWorlds = {}
S.btk.setup = { active = false, step = 0 }

function BK.worldKey(name)
    name = trim(tostring(name or "")):upper()
    return name ~= "" and name or nil
end
function BK.rawWorld()
    local ok, w = pcall(GetWorld)
    return ok and type(w) == "table" and BK.worldKey(w.name) or nil
end
function BK.currentWorld() return BK.rawWorld() end
function BK.ptsToText(pts)
    local parts = {}
    for _, t in ipairs(pts or {}) do parts[#parts + 1] = tostring(t[1]) .. "," .. tostring(t[2]) end
    return table.concat(parts, ";")
end
function BK.snapshot()
    local snap = {}
    for _, k in ipairs(BK.KEYS) do snap[k] = cfg[k] end
    return snap
end
function BK.restore(snap)
    for _, k in ipairs(BK.KEYS) do Config.set(k, snap and snap[k] or SCHEMA[k][1]) end
end
function BK.saveWorld()
    local key = S.btk.world
    if key then S.btkWorlds[key] = BK.snapshot() end
end
function BK.loadWorld(key)
    S.btk.world = key
    BK.restore(nil)
    if not key then return nil end
    if S.btkWorlds[key] then BK.restore(S.btkWorlds[key]); return "saved" end
    local pre = BK.PRESETS[key]
    if pre then
        if pre.center then Config.set("BTKCenterX", pre.center[1]); Config.set("BTKCenterY", pre.center[2]) end
        Config.set("BTKBet1List", BK.ptsToText(pre.b1)); Config.set("BTKBet2List", BK.ptsToText(pre.b2))
        Config.set("BTKBreak1List", BK.ptsToText(pre.p1)); Config.set("BTKBreak2List", BK.ptsToText(pre.p2))
        Config.set("BTKTaxList", BK.ptsToText(pre.tax))
        for i = 1, 2 do
            local sp = pre["spot" .. i]
            if sp then Config.set("BTKSpot" .. i .. "X", sp[1]); Config.set("BTKSpot" .. i .. "Y", sp[2]) end
        end
        BK.saveWorld()
        return "preset"
    end
    return nil
end
function BK.layoutReady()
    local p = btkPositions()
    return p.center.x > 0 and #p.b1 > 0 and #p.b2 > 0 and #p.p1 > 0 and #p.p2 > 0
end
function BK.onWorld(name)
    local b = S.btk
    BK.epoch = (BK.epoch or 0) + 1
    if b.auto.on then BK.autoStop("`cWorld changed, auto host stopped.") end
    if b.ch.active then chandStop() end
    b.ch.busy = false
    if b.setup.active then b.setup.active = false end
    BK.fly(false)
    b.p1, b.p2, b.total, b.tax, b.prize, b.winner, b.n1, b.n2 = 0, 0, 0, 0, 0, nil, nil, nil
    b.m, b.seats = nil, {}
    if GP then GP.last, GP.announced, GP.changedAt = {}, {}, {} end
    local key = BK.worldKey(name) or BK.currentWorld()
    local how = BK.loadWorld(key)
    if key and S.authorized then
        if how then notify("BTK/BJ layout loaded for " .. key .. (how == "preset" and " (preset)" or ""))
        else addLog("General", "No BTK/BJ layout saved for " .. key .. " yet. Use /btksetup.") end
    end
end

BK.STEPS = {
    { id = "center", text = "stand on your HOST CENTER tile, then punch ANY block" },
    { id = "b1",     text = "punch the P1 BET tiles (max 2)",   key = "BTKBet1List",   max = 2, label = "Bet P1" },
    { id = "b2",     text = "punch the P2 BET tiles (max 2)",   key = "BTKBet2List",   max = 2, label = "Bet P2" },
    { id = "p1",     text = "punch the P1 BREAK tile(s)",       key = "BTKBreak1List", dynamicMax = true, label = "Break P1" },
    { id = "p2",     text = "punch the P2 BREAK tile(s)",       key = "BTKBreak2List", dynamicMax = true, label = "Break P2" },
    { id = "tax",    text = "punch the TAX tiles (max 5)",      key = "BTKTaxList",    max = 5, label = "Tax Tile", optional = true },
    { id = "spot1",  text = "punch P1 PULL SPOT (for Full Auto)", optional = true },
    { id = "spot2",  text = "punch P2 PULL SPOT (for Full Auto)", optional = true },
}
function BK.stepMax(s)
    if s.dynamicMax then return (cfg.BTKChandTiles == 1) and 1 or 3 end
    return s.max or 1
end
function BK.setupText()
    local st = S.btk.setup
    local head = "World: " .. tostring(S.btk.world or "none") .. (BK.layoutReady() and "   layout ready" or "   layout incomplete")
    if not st.active then return head end
    local s = BK.STEPS[st.step]
    local mtxt = s.dynamicMax and (" (max " .. BK.stepMax(s) .. ")") or ""
    return head .. string.format("\nSETUP %d/%d: %s%s%s", st.step, #BK.STEPS, s.text, mtxt, s.optional and " (/btknext to skip)" or "")
end
function BK.setupPrompt()
    local st = S.btk.setup
    local s = BK.STEPS[st.step]
    local mtxt = s.dynamicMax and (" (max " .. BK.stepMax(s) .. ")") or ""
    notify(string.format("Setup %d/%d: %s%s", st.step, #BK.STEPS, s.text, mtxt))
    if s.key then say("`wDone with this step? Type `b/btknext `w(or press Next). Cancel with `b/btkcancel`w.")
    elseif s.optional then say("`wNot needed? Type `b/btknext `wto skip.") end
end
function BK.setupStart()
    local st, b = S.btk.setup, S.btk
    if st.active then notify("`cSetup is already running. Use /btknext or /btkcancel."); return end
    if b.busy or b.auto.on then notify("`cStop the auto host / wait for the running action first."); return end
    local key = BK.currentWorld()
    if not key then notify("`cJoin a world first."); return end
    if b.world ~= key then BK.loadWorld(key) end
    st.active, st.step, st.backup, st.lastX, st.lastY, st.lastAt = true, 1, BK.snapshot(), nil, nil, 0
    BK.restore(nil)
    notify("Guided setup for " .. key .. ". Punches only select tiles, nothing breaks.")
    BK.setupPrompt()
end
function BK.setupFinish()
    local st = S.btk.setup
    st.active = false
    BK.saveWorld()
    notify("Setup done for " .. tostring(S.btk.world) .. (BK.layoutReady() and ". Ready to host." or ". Still incomplete."))
    say("`wCenter: `2(" .. cfg.BTKCenterX .. "," .. cfg.BTKCenterY .. ")  `wPull: `2(" .. cfg.BTKSpot1X .. "," .. cfg.BTKSpot1Y .. ") / (" .. cfg.BTKSpot2X .. "," .. cfg.BTKSpot2Y .. ")")
    say("`wBet P1: `2" .. btkListText("BTKBet1List") .. "  `wBet P2: `2" .. btkListText("BTKBet2List"))
    say("`wBreak P1: `2" .. btkListText("BTKBreak1List") .. "  `wBreak P2: `2" .. btkListText("BTKBreak2List") .. "  `wTax: `2" .. btkListText("BTKTaxList"))
end
function BK.setupAdvance()
    local st = S.btk.setup
    st.step = st.step + 1
    if st.step > #BK.STEPS then BK.setupFinish(); return end
    BK.setupPrompt()
end
function BK.setupNext()
    local st = S.btk.setup
    if not st.active then notify("`cNo setup running. Press Guided setup first."); return end
    local s = BK.STEPS[st.step]
    local have
    if s.id == "center" then have = cfg.BTKCenterX > 0
    elseif s.id == "spot1" then have = cfg.BTKSpot1X > 0
    elseif s.id == "spot2" then have = cfg.BTKSpot2X > 0
    else have = #btkList(s.key) > 0 end
    if not have and not s.optional then notify("`cThis step needs at least one tile: " .. s.text); return end
    BK.setupAdvance()
end
function BK.setupCancel()
    local st = S.btk.setup
    if not st.active then notify("`cNo setup is running."); return end
    st.active = false
    BK.restore(st.backup)
    BK.saveWorld()
    notify("Setup cancelled, old layout restored")
end
function BK.setupPunch(x, y)
    local st = S.btk.setup
    if not st.active then return end
    local s = BK.STEPS[st.step]
    if s.id == "center" then
        local cx, cy = tilePosAny()
        if not cx then notify("`cYou are not in a world."); return end
        Config.set("BTKCenterX", cx); Config.set("BTKCenterY", cy)
        BK.saveWorld()
        notify(string.format("Host center set to (%d, %d)", cx, cy))
        BK.setupAdvance()
    elseif s.id == "spot1" or s.id == "spot2" then
        local idx = s.id == "spot1" and "1" or "2"
        Config.set("BTKSpot" .. idx .. "X", x); Config.set("BTKSpot" .. idx .. "Y", y)
        BK.saveWorld()
        notify(string.format("Pull spot P%s set to (%d, %d)", idx, x, y))
        BK.setupAdvance()
    else
        local max = BK.stepMax(s)
        BK.listAdd(s.key, max, s.label, x, y)
        if #btkList(s.key) >= max then BK.setupAdvance() end
    end
end
function BK.exportWorld()
    local key = S.btk.world
    if not key then notify("`cJoin a world first."); return end
    local function pts(l) local o = {}; for _, t in ipairs(l) do o[#o + 1] = "{" .. t.x .. ", " .. t.y .. "}" end return "{" .. table.concat(o, ", ") .. "}" end
    local line = string.format('["%s"] = { center = {%d, %d}, spot1 = {%d, %d}, spot2 = {%d, %d}, b1 = %s, b2 = %s, p1 = %s, p2 = %s, tax = %s },',
        key, cfg.BTKCenterX, cfg.BTKCenterY, cfg.BTKSpot1X, cfg.BTKSpot1Y, cfg.BTKSpot2X, cfg.BTKSpot2Y,
        pts(btkList("BTKBet1List")), pts(btkList("BTKBet2List")),
        pts(btkList("BTKBreak1List")), pts(btkList("BTKBreak2List")), pts(btkList("BTKTaxList")))
    Log(line)
    say("`wPaste this line into `bBK.PRESETS`w (also in the Logs tab):")
    say("`2" .. line)
end

BK.VAL   = { [242] = 1, [1796] = 100, [7188] = 10000, [11550] = 1000000 }
BK.LOCKS = { 11550, 7188, 1796, 242 }
BK.NAMES = { [11550] = "Black GL", [7188] = "BGL", [1796] = "DL", [242] = "WL" }
BK.UP    = { [7188] = { 11550 }, [1796] = { 7188, 11550 }, [242] = { 1796, 7188, 11550 } }
BK.DOWN  = { [1796] = { 242 }, [7188] = { 1796, 242 }, [11550] = { 7188, 1796, 242 } }
BK.STACK, BK.MAXSTACKS = 250, 20

function BK.fmt(wl)
    local parts = {}
    for _, id in ipairs(BK.LOCKS) do
        local n = math.floor(wl / BK.VAL[id]); wl = wl % BK.VAL[id]
        if n > 0 then parts[#parts + 1] = n .. " " .. BK.NAMES[id] end
    end
    return #parts == 0 and "0 WL" or table.concat(parts, " ")
end
function BK.onTiles(tiles, fn)
    for _, o in ipairs(objectsList()) do
        if o and o.pos then
            local x, y = objTile(o)
            for _, t in ipairs(tiles) do if x == t.x and y == t.y then fn(o); break end end
        end
    end
end
function BK.valueAt(tiles)
    local total = 0
    BK.onTiles(tiles, function(o) if BK.VAL[o.id] then total = total + (tonumber(o.amount) or 0) * BK.VAL[o.id] end end)
    return total
end
function BK.onGemArea(tiles, fn, id)
    for _, o in ipairs(objectsList()) do
        if o and o.id == (id or 112) and o.pos then
            local px, py = o.pos.x, o.pos.y
            for _, t in ipairs(tiles) do
                if px >= t.x * 32 - 32 and px < t.x * 32 + 64 and py >= t.y * 32 - 16 and py < t.y * 32 + 48 then fn(o); break end
            end
        end
    end
end
function BK.gemsAt(tiles)
    local total = 0
    BK.onGemArea(tiles, function(o) total = total + (tonumber(o.amount) or 0) end)
    return total
end
function BK.pickupAt(tiles)
    BK.onTiles(tiles, function(o)
        if BK.VAL[o.id] then SendPacketRaw(false, { type = 11, value = o.oid, x = o.pos.x, y = o.pos.y }) end
    end)
end
function BK.breakdown(wl)
    local out = {}
    for _, id in ipairs(BK.LOCKS) do
        local n = math.floor(wl / BK.VAL[id]); wl = wl % BK.VAL[id]
        if n > 0 then out[#out + 1] = { id = id, n = n } end
    end
    return out
end
function BK.tileHasSpace(t, wl)
    local stacks, free = 0, {}
    BK.onTiles({ t }, function(o)
        stacks = stacks + 1
        free[o.id] = (free[o.id] or 0) + math.max(0, BK.STACK - (tonumber(o.amount) or 0))
    end)
    for _, e in ipairs(BK.breakdown(wl)) do
        stacks = stacks + math.ceil(math.max(0, e.n - (free[e.id] or 0)) / BK.STACK)
        if stacks > BK.MAXSTACKS then return false end
    end
    return stacks <= BK.MAXSTACKS
end
function BK.pickupGems(tiles)
    BK.onGemArea(tiles, function(o)
        SendPacketRaw(false, { type = 11, value = o.oid, x = o.pos.x, y = o.pos.y })
    end)
end
function BK.clearGemsSteps(steps, p)
    for _ = 1, 3 do
        steps[#steps + 1] = function()
            local gl, gr = BK.gemsAt(p.p1), BK.gemsAt(p.p2)
            local chands = {}
            local function add(o) chands[o.oid] = o end
            BK.onGemArea(p.p1, add, CHAND_ID); BK.onGemArea(p.p2, add, CHAND_ID)
            if gl + gr <= 0 and not next(chands) then return 0 end
            for _, o in pairs(chands) do SendPacketRaw(false, { type = 11, value = o.oid, x = o.pos.x, y = o.pos.y }) end
            BK.worldLog(string.format("Gems collected off break tiles: left %d, right %d", gl, gr))
            BK.pickupGems(p.p1); BK.pickupGems(p.p2)
            return 450
        end
    end
end
function BK.hostPhone()
    local phone, noPhone = BK.phoneInfo()
    if phone then return phone, false end
    if btkPositions().center.x > 0 then return nil, false end
    return nil, noPhone
end
function BK.compressStep(ctx)
    return function()
        for _, id in ipairs({ 242, 1796, 7188 }) do
            local have = itemCount(id)
            if have >= 100 and not ctx.skip[id] then
                local phone, noPhone = BK.hostPhone()
                if not (id == 1796 and noPhone) then
                    BK.compressSend(id, phone)
                    return { untilFn = function() return itemCount(id) < have end, timeout = 1500, poll = 50, after = 100,
                             finish = function() if itemCount(id) >= have then ctx.skip[id] = true end end }
                end
            end
        end
        return 0
    end
end
function BK.fly(on)
    pcall(EditToggle, "Ghost Fly", on and true or (cfg.GhostFly and true or false))
end
function BK.plainName(raw)
    local s = cleanName(raw)
    s = s:gsub("^@+%s*", ""):gsub("%s+[oO][fF]%s+[lL][eE][gG][eE][nN][dD]%s*$", "")
    return trim(s)
end
function BK.sideNames(refs1, refs2)
    local me = localPlayer()
    local best = { { d = 49 }, { d = 49 } }
    local ok, list = pcall(Client.GetPlayers)
    if ok and type(list) == "table" then
        for _, pl in ipairs(list) do
            if type(pl) == "table" and pl.pos and not (me and pl.netid == me.netid) then
                local px, py = math.floor(pl.pos.x / 32), math.floor(pl.pos.y / 32)
                local d = { math.huge, math.huge }
                for s, refs in ipairs({ refs1, refs2 }) do
                    for _, t in ipairs(refs) do
                        local dd = (px - t.x) ^ 2 + (py - t.y) ^ 2
                        if dd < d[s] then d[s] = dd end
                    end
                end
                local s = d[1] <= d[2] and 1 or 2
                if d[s] < best[s].d then best[s] = { d = d[s], p = pl } end
            end
        end
    end
    local function nm(e)
        if not e.p then return "nil" end
        local n = BK.plainName(e.p.name)
        return n ~= "" and n or "nil"
    end
    return nm(best[1]), nm(best[2]), best[1].p and best[1].p.netid, best[2].p and best[2].p.netid
end

function BK.convertSend(src)
    if src == 11550 then sendDialogReturn("dialog_name|info_box\nbuttonClicked|make_bluegl")
    else SendPacketRaw(false, { type = 10, value = src }) end
end
function BK.compressSend(src, phone)
    if src == 242 then SendPacketRaw(false, { type = 10, value = 242 })
    elseif src == 1796 then
        local c = btkPositions().center
        local x, y = c.x, c.y
        if phone then x, y = phone.x, phone.y elseif x <= 0 then x, y = tilePos() end
        sendDialogReturn("dialog_name|telephone\nnum|" .. cfg.BTKPhone .. "|\nx|" .. tostring(x) .. "|\ny|" .. tostring(y) .. "|\nbuttonClicked|bglconvert")
    else sendDialogReturn("dialog_name|info_box\nbuttonClicked|make_bgl") end
end
function BK.convStep(id, n, fast, phone, noPhone, st)
    return function()
        if itemCount(id) >= n or (st and st.failed) then return 0 end
        for _, src in ipairs(BK.UP[id] or {}) do
            local have = itemCount(src)
            if have > 0 then
                BK.convertSend(src)
                return { untilFn = function() return itemCount(src) < have end, timeout = 2500, after = fast and 120 or 350, poll = fast and 50 or nil,
                         finish = function() if st and itemCount(src) >= have then st.failed = true end end }
            end
        end
        for _, src in ipairs(BK.DOWN[id] or {}) do
            local have = itemCount(src)
            if have >= 100 and not (noPhone and src == 1796) then
                BK.compressSend(src, phone)
                return { untilFn = function() return itemCount(src) < have end, timeout = 2500, after = fast and 120 or 350, poll = fast and 50 or nil,
                         finish = function() if st and itemCount(src) >= have then st.failed = true end end }
            end
        end
        return 0
    end
end
function BK.dropSteps(steps, id, n, fast)
    if n <= 0 then return end
    if not fast or itemCount(id) < n then
        for _ = 1, fast and 4 or 8 do steps[#steps + 1] = BK.convStep(id, n, fast) end
    end
    local before
    steps[#steps + 1] = function()
        if itemCount(id) < n then notify("`cNot enough " .. BK.NAMES[id] .. " to drop " .. n .. ", even after converting."); return "stop" end
        before = itemCount(id)
        sendDialogReturn("dialog_name|drop\nitem_drop|" .. id .. "|\nitem_count|" .. n)
        return { untilFn = function() return itemCount(id) < before end, timeout = 2500, after = fast and 40 or 300, poll = fast and 50 or nil }
    end
    steps[#steps + 1] = function()
        if itemCount(id) >= before then notify("`cThe " .. BK.NAMES[id] .. " drop did not go through."); return "stop" end
        return 0
    end
end
function BK.valueSteps(steps, wl) for _, e in ipairs(BK.breakdown(wl)) do BK.dropSteps(steps, e.id, e.n) end end
function BK.fmtValue(wl)
    for _, id in ipairs(BK.LOCKS) do
        local v = BK.VAL[id]
        if wl >= v then
            if v == 1 then return wl .. " " .. BK.NAMES[id] end
            if wl % (v // 100) == 0 then
                local s = string.format("%.2f", wl / v):gsub("0+$", ""):gsub("%.$", "")
                return s .. " " .. BK.NAMES[id]
            end
            break
        end
    end
    local parts = {}
    for _, e in ipairs(BK.breakdown(wl)) do parts[#parts + 1] = e.n .. " " .. BK.NAMES[e.id] end
    return #parts > 0 and table.concat(parts, " ") or "0 WL"
end
BK.LOWER = { [11550] = 7188, [7188] = 1796, [1796] = 242 }
function BK.invValue() local v = 0; for _, id in ipairs(BK.LOCKS) do v = v + itemCount(id) * BK.VAL[id] end return v end
function BK.phoneInfo()
    local px, py = TEL.find()
    local phone = px and { x = px, y = py } or nil
    return phone, (not phone) and (btkPositions().center.x <= 0)
end
function BK.smartDropSteps(steps, id, n, tally, phone, noPhone)
    if n <= 0 then return end
    local function dropNow(take)
        local before = itemCount(id)
        sendDialogReturn("dialog_name|drop\nitem_drop|" .. id .. "|\nitem_count|" .. take)
        return { untilFn = function() return itemCount(id) < before end, timeout = 2500, after = 40, poll = 50,
                 finish = function()
                     local gone = before - itemCount(id)
                     if gone <= 0 then notify("`cThe " .. BK.NAMES[id] .. " drop did not go through."); tally.failed = true; return end
                     tally.dropped = tally.dropped + gone * BK.VAL[id]
                     if gone < take then tally.failed = true end
                 end }
    end
    steps[#steps + 1] = function()
        if tally.failed then return "stop" end
        if itemCount(id) >= n then return dropNow(n) end
        local conv, st = {}, {}
        for _ = 1, 4 do conv[#conv + 1] = BK.convStep(id, n, true, phone, noPhone, st) end
        conv[#conv + 1] = function()
            if tally.failed then return "stop" end
            local take, extra = math.min(itemCount(id), n), {}
            if n - take > 0 then
                if BK.LOWER[id] then BK.smartDropSteps(extra, BK.LOWER[id], (n - take) * 100, tally, phone, noPhone)
                else tally.failed = true end
            end
            if take > 0 then table.insert(extra, 1, function() if tally.failed then return "stop" end return dropNow(take) end) end
            return { insert = extra, after = 0 }
        end
        return { insert = conv, after = 0 }
    end
end
function BK.isPlain(n) return n == 100 or n == 200 end
function BK.plan(id, n, total) if BK.isPlain(n) then return { { id = id, n = n } } end return BK.breakdown(total) end
function BK.fmtAsked(id, n, total) return BK.isPlain(n) and (n .. " " .. BK.NAMES[id]) or BK.fmtValue(total) end
function BK.dropCmd(id, n)
    if S.cmdBusy then notify("`cA drop is already running."); return end
    local total = n * BK.VAL[id]
    local have = BK.invValue()
    if have < total then notify("`cNot enough locks: you need " .. BK.fmtAsked(id, n, total) .. " but have " .. BK.fmtValue(have) .. "."); return end
    S.cmdBusy = true
    local tally, steps = { dropped = 0, failed = false }, {}
    local phone, noPhone = BK.phoneInfo()
    for _, e in ipairs(BK.plan(id, n, total)) do BK.smartDropSteps(steps, e.id, e.n, tally, phone, noPhone) end
    runSeq(steps, function()
        S.cmdBusy = false
        if tally.dropped > 0 then notify("Dropped " .. ((BK.isPlain(n) and tally.dropped == total) and (n .. " " .. BK.NAMES[id]) or BK.fmtValue(tally.dropped))) end
        if tally.failed or tally.dropped < total then notify("`cOnly dropped " .. BK.fmtValue(tally.dropped) .. " of " .. BK.fmtAsked(id, n, total) .. ".") end
    end)
end

function BK.run(name, steps, finally)
    local b = S.btk
    if b.busy then notify("`c" .. name .. ": another round action is still running."); return end
    b.busy = true
    local epoch = BK.epoch or 0
    local function go()
        runSeq(steps, function(stopped)
            if finally and (BK.epoch or 0) == epoch then pcall(finally, stopped) end
            b.quietUntil = Script.GetTime() + 2500
            b.busy = false
        end)
    end
    local function wait()
        if b.ch.busy or S.cvBusy or TEL.autoRunning() then queueJob(300, wait) else go() end
    end
    wait()
end
function BK.centerStep() return function() local c = btkPositions().center; if c.x > 0 then return goTo(c.x, c.y) end return 0 end end

function BK.take()
    local b, p = S.btk, btkPositions()
    if (b.prize or 0) > 0 then notify("`cA round is already running. Drop the prize first (or /btkreset)."); return end
    if #p.b1 == 0 or #p.b2 == 0 then notify("`cSet the bet tiles for both players first."); return end
    b.m = nil
    local ctx = { skip = {} }
    local function refs(bets, breaks)
        local r = {}
        for _, t in ipairs(bets) do r[#r + 1] = t end
        for _, t in ipairs(breaks) do r[#r + 1] = t end
        return r
    end
    local function readBets()
        ctx.v1, ctx.v2 = BK.valueAt(p.b1), BK.valueAt(p.b2)
        if ctx.v1 <= 0 or ctx.v2 <= 0 then notify("`cWaiting for both bets. P1 " .. BK.fmt(ctx.v1) .. ", P2 " .. BK.fmt(ctx.v2)); return false end
        if ctx.v1 ~= ctx.v2 then notify("`cBets are not equal. P1 " .. BK.fmt(ctx.v1) .. " vs P2 " .. BK.fmt(ctx.v2)); return false end
        return true
    end
    local steps = {
        function()
            if not readBets() then return "stop" end
            b.n1, b.n2, b.id1, b.id2 = BK.sideNames(refs(p.b1, p.p1), refs(p.b2, p.p2))
            return 0
        end,
        BK.centerStep(),
        function()
            if not readBets() then return "stop" end
            ctx.before = BK.invValue()
            return 0
        end,
    }
    local pickLoop
    pickLoop = function(n)
        return function()
            if BK.valueAt(p.b1) + BK.valueAt(p.b2) == 0 or n > 12 then return 0 end
            BK.pickupAt(p.b1); BK.pickupAt(p.b2)
            return { insert = { BK.compressStep(ctx), pickLoop(n + 1) }, after = 450 }
        end
    end
    steps[#steps + 1] = pickLoop(1)
    steps[#steps + 1] = function() return 400 end
    steps[#steps + 1] = function()
        local left = BK.valueAt(p.b1) + BK.valueAt(p.b2)
        if left > 0 then notify("`cCould not pick up everything (" .. BK.fmt(left) .. " left). Move closer and take again."); return "stop" end
        local total = ctx.v1 + ctx.v2
        local got = BK.invValue() - ctx.before
        if got < total then notify("`cOnly " .. BK.fmt(got) .. " of " .. BK.fmt(total) .. " reached your backpack. Check it before dropping.") end
        local tax = math.ceil(total * cfg.BTKTaxPct / 100)
        b.p1, b.p2, b.total, b.tax, b.prize, b.winner = ctx.v1, ctx.v2, total, tax, total - tax, nil
        OUT.sendRaw("`wBET: `2" .. BK.fmt(ctx.v1) .. " `5each  " .. OUT.name(b.n1) .. "`w VS " .. OUT.name(b.n2) .. "`w")
        notify("Prize " .. BK.fmt(b.prize) .. " (" .. cfg.BTKTaxPct .. "% tax " .. BK.fmt(tax) .. ")")
        BK.worldLog(string.format("Bets collected: %s %s, %s %s | pot %s, tax %s, prize %s", tostring(b.n1), BK.fmt(ctx.v1), tostring(b.n2), BK.fmt(ctx.v2), BK.fmt(total), BK.fmt(tax), BK.fmt(b.prize)))
        return 0
    end
    BK.clearGemsSteps(steps, p)
    steps[#steps + 1] = function()
        if cfg.BTKMode == 1 and (#breakTiles(1) + #breakTiles(2)) > 0 and not S.btk.ch.active and not S.btk.auto.on then
            chandStart()
        end
        return 0
    end
    BK.run("Take bets", steps)
end

function BK.outerTile(list, side)
    local best
    for _, t in ipairs(list) do
        if not best or (side < 0 and t.x < best.x) or (side > 0 and t.x > best.x) then best = t end
    end
    return best
end
function BK.faceDrop(tile, z)
    SendPacketRaw(false, { type = 0, x = (tile.x + z) * 32, y = tile.y * 32, px = -1, py = -1, state = (z == 1 and 48 or 32) })
end
function BK.resetRound()
    local b = S.btk
    if b.busy then notify("`cWait for the running action to finish first."); return end
    if b.ch.active then chandStop() end
    b.p1, b.p2, b.total, b.tax, b.prize, b.winner, b.n1, b.n2 = 0, 0, 0, 0, 0, nil, nil, nil
    b.m = nil
    notify("Round reset")
end

function BK.drop()
    local b, p = S.btk, btkPositions()
    if not b.winner then notify("`cCheck the gems first."); return end
    if (b.prize or 0) <= 0 then notify("`cTake the bets first."); return end
    if #p.b1 == 0 or #p.b2 == 0 then notify("`cSet the bet tiles first."); return end
    local phone, noPhone = BK.hostPhone()
    local winner, prize, tax, p1v, p2v = b.winner, b.prize, b.tax, b.p1, b.p2
    local snap = { p1 = p1v, p2 = p2v, n1 = b.n1, n2 = b.n2, winner = winner }
    local function reset() b.p1, b.p2, b.total, b.tax, b.prize, b.winner, b.n1, b.n2, b.m = 0, 0, 0, 0, 0, nil, nil, nil, nil end
    local steps = { function() BK.fly(true); return 150 end, BK.centerStep() }

    if winner == "Draw" then
        local t1, t2 = { dropped = 0, failed = false }, { dropped = 0, failed = false }
        local l1, l2 = BK.outerTile(p.b1, -1), BK.outerTile(p.b2, 1)
        steps[#steps + 1] = function() notify("Draw. Returning the bets"); BK.faceDrop(l1, -1); return 700 end
        for _, e in ipairs(BK.breakdown(p1v)) do BK.smartDropSteps(steps, e.id, e.n, t1, phone, noPhone) end
        steps[#steps + 1] = function() BK.faceDrop(l2, 1); return 700 end
        for _, e in ipairs(BK.breakdown(p2v)) do BK.smartDropSteps(steps, e.id, e.n, t2, phone, noPhone) end
        BK.clearGemsSteps(steps, p)
        steps[#steps + 1] = BK.centerStep()
        BK.run("Drop", steps, function()
            BK.fly(false)
            local r1, r2 = math.max(0, p1v - t1.dropped), math.max(0, p2v - t2.dropped)
            BK.worldLog(string.format("Bets returned (draw): P1 %s, P2 %s", BK.fmt(t1.dropped), BK.fmt(t2.dropped)))
            if r1 + r2 <= 0 then reset(); notify("Round reset")
            else
                b.p1, b.p2 = r1, r2
                notify("`cNot every bet went back (P1 owed " .. BK.fmt(r1) .. ", P2 owed " .. BK.fmt(r2) .. "). Press drop again.")
            end
        end)
        return
    end

    local side = winner == "Left" and -1 or 1
    local lt = BK.outerTile(winner == "Left" and p.b1 or p.b2, side)
    local tally, paid = { dropped = 0, failed = false }, false
    steps[#steps + 1] = function() BK.faceDrop(lt, side); return 800 end
    for _, e in ipairs(BK.breakdown(prize)) do BK.smartDropSteps(steps, e.id, e.n, tally, phone, noPhone) end
    steps[#steps + 1] = function()
        if tally.dropped < prize then return "stop" end
        paid = true
        notify(winner .. " wins. Dropped " .. BK.fmt(prize))
        BK.worldLog(string.format("Prize dropped: %s to %s (%s)", BK.fmt(prize), winner, tostring(winner == "Left" and snap.n1 or snap.n2)))
        reset()
        return 0
    end
    BK.clearGemsSteps(steps, p)
    steps[#steps + 1] = BK.centerStep()

    local taxT = { dropped = 0, failed = false }
    local taxTarget = math.floor(tax * cfg.BTKTaxShare / 100)
    local tiles = {}
    for _, t in ipairs(p.tax) do tiles[#tiles + 1] = t end
    table.sort(tiles, function(a, c) return a.x < c.x end)
    for _ = 1, 2 do
        for _, t in ipairs(tiles) do
            steps[#steps + 1] = function()
                local rem = taxTarget - taxT.dropped
                if rem <= 0 or not BK.tileHasSpace(t, rem) then return 0 end
                return { insert = {
                    function() return goTo(t.x + 1, t.y) end,
                    function()
                        local px, py = tilePos()
                        if px ~= t.x + 1 or py ~= t.y then return 0 end
                        snapTo(t.x + 1, t.y, 48)
                        local drops = {}
                        for _, e in ipairs(BK.breakdown(taxTarget - taxT.dropped)) do
                            BK.smartDropSteps(drops, e.id, e.n, taxT, phone, noPhone)
                        end
                        return { insert = drops, after = 700 }
                    end,
                }, after = 0 }
            end
        end
    end
    steps[#steps + 1] = BK.centerStep()

    BK.run("Drop", steps, function()
        BK.fly(false)
        if not paid then
            local rest = prize - tally.dropped
            if rest > 0 then
                b.prize = rest
                notify("`cOnly " .. BK.fmt(tally.dropped) .. " of " .. BK.fmt(prize) .. " went out. Press drop again for the rest.")
                return
            end
            paid = true; reset()
        end
        if taxT.dropped > 0 then notify("Tax dropped: " .. BK.fmt(taxT.dropped)) end
        BK.worldLog(string.format("Tax dropped: %s of %s", BK.fmt(taxT.dropped), BK.fmt(tax)))
        if tax > 0 and taxTarget > 0 and #tiles == 0 then notify("`cNo tax tiles set, kept tax.") end
        if taxTarget - taxT.dropped > 0 and #tiles > 0 then notify("`cTax tiles had no room for " .. BK.fmt(taxTarget - taxT.dropped) .. ", kept it.") end
        addLog("General", string.format("%s round: %s won %s (tax %s)", cfg.BTKMode == 2 and "BJ" or "BTK", winner, BK.fmt(prize), BK.fmt(tax)))
        notify("Round reset")
    end)
end

-- Auto Host + Full Auto Host + BJ Stop & Go + BTK 1-tile (3 placements) / 3-tile
S.btk.auto = { on = false, phase = "Idle", nextAt = 0, stable = 0, unequal = 0 }
local function seatName(i)
    local seat = S.btk.seats[i]
    return seat and seat.name or ("P" .. i)
end
local function playerHere(netid)
    local ok, list = pcall(Client.GetPlayers)
    if not ok or type(list) ~= "table" then return true end
    for _, pl in ipairs(list) do if pl.netid == netid then return true end end
    return false
end
local function pullTo(i, seat)
    local x, y = cfg["BTKSpot" .. i .. "X"], cfg["BTKSpot" .. i .. "Y"]
    BK.run("Pull", {
        function() return goTo(x, y) end,
        function()
            sendDialogReturn("dialog_name|popup\nnetID|" .. seat.netid .. "|\nbuttonClicked|pull")
            return 900
        end,
        BK.centerStep(),
        function()
            notify(seat.name .. " is P" .. i .. ". Drop your bet")
            return 0
        end,
    })
end

function BK.parseBjChoice(text)
    local t = trim(stripColor(text)):lower():gsub("[!%?%.%,]+$", "")
    t = trim(t)
    if t == "go" or t == "g" or t == "hit" or t == "h" or t == "more" or t == "break" then return "go" end
    if t == "stop" or t == "s" or t == "stand" or t == "stay" or t == "st" or t == "hold" or t == "pass" then return "stop" end
    return nil
end

function BK.seatForSpeaker(netid, asking)
    local b = S.btk
    if b.seats[asking] and b.seats[asking].netid == netid then return true end
    -- Fallback if seat netid wasn't captured when bets were taken (e.g. non-pull host or player walked up late)
    local ok, pl = pcall(GetPlayer, netid)
    if not ok or type(pl) ~= "table" or not pl.pos then return false end
    local p = btkPositions()
    local px, py = math.floor(pl.pos.x / 32), math.floor(pl.pos.y / 32)
    local function minDist(bets, breaks)
        local d = math.huge
        for _, list in ipairs({ bets, breaks }) do
            for _, t in ipairs(list) do
                local dd = (px - t.x) ^ 2 + (py - t.y) ^ 2
                if dd < d then d = dd end
            end
        end
        return d
    end
    local d1, d2 = minDist(p.b1, p.p1), minDist(p.b2, p.p2)
    local side = (d1 <= d2) and 1 or 2
    if side == asking and math.min(d1, d2) <= 100 then
        b.seats[asking] = { netid = netid, name = BK.plainName(pl.name) }
        return true
    end
    return false
end

function BK.onChat(netid, message)
    local a, b = S.btk.auto, S.btk
    netid = tonumber(netid)
    local me = localPlayer()
    if not netid or (me and netid == me.netid) then return end
    local text = trim(stripColor(message)):lower()

    -- Manual BJ mode: players can also type stop/go directly in chat!
    if not a.on then
        if cfg.BTKMode == 2 and b.m and b.m.ask and not b.busy and (b.prize or 0) > 0 and not b.winner then
            local choice = BK.parseBjChoice(text)
            if choice and BK.seatForSpeaker(netid, b.m.ask) then
                if choice == "go" then BK.bjGo() else BK.bjStop() end
            end
        end
        return
    end

    if text == cfg.BTKJoinWord:lower() then
        if not a.pull or a.phase ~= "bets" or b.busy then return end
        if (b.seats[1] and b.seats[1].netid == netid) or (b.seats[2] and b.seats[2].netid == netid) then return end
        local i = (not b.seats[1] and 1) or (not b.seats[2] and 2)
        if not i then return end
        local ok, pl = pcall(GetPlayer, netid)
        local name = ok and type(pl) == "table" and BK.plainName(pl.name) or ("P" .. i)
        b.seats[i] = { netid = netid, name = name }
        a.seatAt = Script.GetTime()
        BK.logEvent("Seated P" .. i .. ": " .. name .. " (netid " .. netid .. ")")
        pullTo(i, b.seats[i])
        return
    end
    if text == "back" and a.phase == "bets" and not b.busy then
        for i = 1, 2 do
            if b.seats[i] and b.seats[i].netid == netid then BK.refund(i); return end
        end
    end
    if a.phase == "bj" and a.asking then
        local choice = BK.parseBjChoice(text)
        if choice and BK.seatForSpeaker(netid, a.asking) then
            a.answer = choice
            a.nextAt = 0
        end
    end
end

function BK.refund(i)
    local b, p = S.btk, btkPositions()
    local mine, theirs = i == 1 and p.b1 or p.b2, i == 1 and p.b2 or p.b1
    local ctx, tally, owed = { skip = {} }, { dropped = 0, failed = false }, 0
    local function pick(n)
        return function()
            if BK.valueAt(mine) == 0 or n > 12 then return 0 end
            BK.pickupAt(mine)
            return { insert = { BK.compressStep(ctx), pick(n + 1) }, after = 450 }
        end
    end
    BK.run("Refund", {
        function() BK.fly(true); return 150 end,
        BK.centerStep(),
        function()
            owed = BK.valueAt(mine)
            if owed <= 0 or BK.valueAt(theirs) > 0 then return "stop" end
            ctx.before = BK.invValue()
            return 0
        end,
        pick(1),
        function() return 400 end,
        function()
            local got = BK.invValue() - ctx.before
            if BK.valueAt(mine) > 0 or got < owed then
                BK.autoStop("`cRefund could not pick up the whole bet (" .. BK.fmt(owed) .. "). Auto host paused, return it by hand.")
                return "stop"
            end
            local side = i == 1 and -1 or 1
            BK.faceDrop(BK.outerTile(mine, side), side)
            local phone, noPhone = BK.hostPhone()
            local drops = {}
            for _, e in ipairs(BK.breakdown(owed)) do BK.smartDropSteps(drops, e.id, e.n, tally, phone, noPhone) end
            drops[#drops + 1] = function()
                if tally.dropped < owed then return "stop" end
                notify("Returned " .. BK.fmt(owed) .. " to " .. seatName(i))
                b.seats[i] = nil
                return 0
            end
            return { insert = drops, after = 800 }
        end,
        BK.centerStep(),
    }, function()
        BK.fly(false)
        if owed > 0 and tally.dropped > 0 and tally.dropped < owed then
            BK.autoStop("`cOnly " .. BK.fmt(tally.dropped) .. " of " .. BK.fmt(owed) .. " was returned. Pay the rest by hand.")
        elseif tally.failed and tally.dropped == 0 then
            BK.autoStop("`cThe refund drop failed. Return " .. BK.fmt(owed) .. " by hand.")
        end
    end)
end

function BK.autoStart(pull)
    local a, b, p = S.btk.auto, S.btk, btkPositions()
    if not BK.currentWorld() then notify("`cJoin a world first."); return end
    if a.on then notify("`cAuto host is already running."); return end
    if (b.prize or 0) > 0 then notify("`cA round is still open. Finish it with Drop prize or Reset round."); return end
    if p.center.x <= 0 then notify("`cSet the host center tile first."); return end
    if #p.b1 == 0 or #p.b2 == 0 then notify("`cSet the bet tiles for both players first."); return end
    if #p.p1 == 0 or #p.p2 == 0 then notify("`cSet break tiles for both players first."); return end
    if pull and (cfg.BTKSpot1X <= 0 or cfg.BTKSpot2X <= 0) then notify("`cSet the P1/P2 pull spots first (/btkspot1, /btkspot2)."); return end
    a.on, a.phase, a.nextAt, a.stable, a.unequal = true, "start", 0, 0, 0
    a.pull = pull and true or false
    a.hit21At = {}
    b.seats, b.winner = {}, nil
    BK.logEvent(a.pull and "Full Auto Host started (pulls players)" or "Auto Host started (no pulling)")
    notify(a.pull and "Full Auto Host started" or "Auto Host started: get players onto the bet tiles yourself")
end

function BK.autoStop(msg)
    local a = S.btk.auto
    if not a.on then return end
    a.on, a.phase, a.waiting, a.btk1, a.asking = false, "Idle", false, nil, nil
    BK.logEvent("Auto host stopped: " .. (msg or "manual stop"))
    notify(msg or "Auto host stopped")
end

function BK.autoLabel(i)
    local a = S.btk.auto
    if a.extra then return seatName(i) .. " (TIE BREAKER)" end
    if cfg.BTKMode ~= 2 then return seatName(i) end
    local r = a.breaks[i] + 1
    return "P" .. i .. " R" .. r .. (r == 3 and " (LAST ROUND)" or "")
end

function BK.later(who)
    local a = S.btk.auto
    a.pending, a.ready, a.nextAt = who, false, Script.GetTime() + 3000
end

local function startBreak(who)
    local a = S.btk.auto
    a.targets, a.who, a.btk1, a.hit21At = {}, who, nil, {}
    -- BTK with 1 tile (non-tiebreak): place 1 initially + 2 extra times (3 total per player) as each player breaks
    if cfg.BTKMode == 1 and cfg.BTKChandTiles == 1 and not a.extra then
        local list = {}
        for _, i in ipairs(who) do
            local t = breakTiles(i)[1]
            if not t then BK.autoStop("`cMissing break tile for P" .. i .. "."); return end
            list[#list + 1] = { side = i, x = t.x, y = t.y, n = 0, placed = false, at = 0, seen = false, fails = 0 }
        end
        a.btk1 = { tiles = list, max = 3, startedAt = Script.GetTime(), brokeAt = nil, lastGems = -1, gemsStable = 0, announced = false }
        a.ready = false
        local steps = { BK.centerStep() }
        for _, entry in ipairs(list) do
            steps[#steps + 1] = function()
                if not chandTileEmpty(entry) then
                    entry.n, entry.placed, entry.at, entry.seen = 1, true, Script.GetTime(), true
                    return 100
                end
                if itemCount(CHAND_ID) <= 0 then BK.autoStop("`cNo chandeliers left in your inventory. Auto host paused."); return "stop" end
                SendPacketRaw(false, { type = 3, value = CHAND_ID, px = entry.x, py = entry.y, x = entry.x * 32, y = entry.y * 32 })
                entry.n, entry.placed, entry.at, entry.seen = 1, true, Script.GetTime(), false
                BK.worldLog(string.format("Chandelier placed at (%d,%d) 1/3 for %s", entry.x, entry.y, seatName(entry.side)))
                return 450
            end
        end
        steps[#steps + 1] = function()
            for _, entry in ipairs(list) do
                if chandTileEmpty(entry) then BK.autoStop("`cA chandelier was not seen on its tile. Auto host paused."); return "stop" end
                entry.seen = true
            end
            notify(seatName(1) .. " and " .. seatName(2) .. ": break now (3 chandeliers each)")
            a.btk1.startedAt = Script.GetTime()
            a.ready = true
            return 0
        end
        BK.run("Chandeliers", steps)
        return
    end

    local steps = { BK.centerStep() }
    for _, i in ipairs(who) do
        local tiles = a.extra and (breakTiles(i)[1] and { breakTiles(i)[1] } or {}) or breakTiles(i)
        for _, t in ipairs(tiles) do
            a.targets[#a.targets + 1] = { x = t.x, y = t.y, side = i }
            steps[#steps + 1] = function()
                if not chandTileEmpty(t) then return 100 end
                if itemCount(CHAND_ID) <= 0 then BK.autoStop("`cNo chandeliers left in your inventory. Auto host paused."); return "stop" end
                SendPacketRaw(false, { type = 3, value = CHAND_ID, px = t.x, py = t.y, x = t.x * 32, y = t.y * 32 })
                BK.worldLog(string.format("Chandelier placed at (%d,%d) for %s", t.x, t.y, seatName(i)))
                return 450
            end
        end
    end
    steps[#steps + 1] = function()
        for _, t in ipairs(a.targets) do
            if chandTileEmpty(t) then BK.autoStop("`cA chandelier was not seen on its tile. Auto host paused, check it."); return "stop" end
        end
        local names = {}
        for _, i in ipairs(who) do names[#names + 1] = BK.autoLabel(i) end
        notify(table.concat(names, " and ") .. ": break now")
        a.placedAt, a.gemsStable, a.lastGems, a.ready, a.brokeAt = Script.GetTime(), 0, -1, true, nil
        return 0
    end
    a.ready = false
    BK.run("Chandeliers", steps)
end

local function btk1Step(now)
    local a = S.btk.auto
    local st = a.btk1
    if not st or not a.ready then return false end
    if now - st.startedAt > cfg.BTKAutoTimeout * 1000 then
        BK.autoStop("`cBreak timed out. Auto host paused, finish the round by hand.")
        return false
    end
    local toPlace, allDone = nil, true
    for _, t in ipairs(st.tiles) do
        if t.placed then
            if not chandTileEmpty(t) then
                t.seen, t.fails = true, 0
            elseif now - t.at > 1300 then
                t.placed = false
                if t.seen then
                    BK.worldLog(string.format("Chandelier broken at (%d,%d) %d/%d", t.x, t.y, t.n, st.max))
                else
                    t.n = math.max(0, t.n - 1)
                    t.fails = (t.fails or 0) + 1
                    if t.fails >= 3 then
                        BK.autoStop(string.format("`cCould not place chandelier at (%d,%d). Auto host paused.", t.x, t.y))
                        return false
                    end
                end
            end
        end
        if not t.placed and t.n < st.max and not toPlace then toPlace = t end
        if t.placed or t.n < st.max then allDone = false end
    end
    if toPlace and not S.btk.busy and chandTileEmpty(toPlace) then
        if itemCount(CHAND_ID) <= 0 then
            BK.autoStop("`cNo chandeliers left in your inventory. Auto host paused.")
            return false
        end
        local t = toPlace
        BK.run("Chandeliers", {
            BK.centerStep(),
            function()
                SendPacketRaw(false, { type = 3, value = CHAND_ID, px = t.x, py = t.y, x = t.x * 32, y = t.y * 32 })
                t.n, t.placed, t.at, t.seen = t.n + 1, true, Script.GetTime(), false
                BK.worldLog(string.format("Chandelier placed at (%d,%d) %d/%d for %s", t.x, t.y, t.n, st.max, seatName(t.side)))
                return 350
            end,
        })
        return false
    end
    if not allDone then st.brokeAt = nil; return false end
    st.brokeAt = st.brokeAt or now
    local gems = BK.gemsAt(breakTiles(1)) + BK.gemsAt(breakTiles(2))
    if gems == st.lastGems then st.gemsStable = st.gemsStable + 1 else st.gemsStable, st.lastGems = 0, gems end
    if st.gemsStable < 2 then return false end
    if gems <= 0 and now - st.brokeAt < 4500 then return false end
    return true
end

-- Check if any active BJ player settled at exact 21 gems -> instant auto win!
function BK.checkInstant21(now, who)
    if cfg.BTKMode ~= 2 then return nil end
    local a = S.btk.auto
    a.hit21At = a.hit21At or {}
    local ready21 = {}
    for _, i in ipairs(who) do
        local tiles = breakTiles(i)
        local broken = (#tiles > 0)
        for _, t in ipairs(tiles) do if not chandBroken(t) then broken = false; break end end
        local g = broken and BK.gemsAt(tiles) or 0
        if broken and g == 21 then
            a.hit21At[i] = a.hit21At[i] or now
            if now - a.hit21At[i] >= 750 then ready21[#ready21 + 1] = i end
        else
            a.hit21At[i] = nil
        end
    end
    if #ready21 == 1 then
        -- Make sure the other player isn't ALSO currently sitting at 21 on a simultaneous break
        local other = 3 - ready21[1]
        if BK.gemsAt(breakTiles(other)) == 21 then return nil end
        return ready21[1]
    end
    return nil
end

local function breakDone(now)
    local a = S.btk.auto
    if a.btk1 then return btk1Step(now) end
    if not a.ready then return false end
    local allGone = true
    for _, t in ipairs(a.targets) do if not chandBroken(t) then allGone = false end end
    if allGone then a.brokeAt = a.brokeAt or now else a.brokeAt = nil end
    for _, t in ipairs(a.targets) do
        if not chandBroken(t) then
            if now - a.placedAt > cfg.BTKAutoTimeout * 1000 then BK.autoStop("`cBreak timed out. Auto host paused, finish the round by hand.") end
            return false
        end
    end
    local gems = BK.gemsAt(breakTiles(1)) + BK.gemsAt(breakTiles(2))
    if gems == a.lastGems then a.gemsStable = a.gemsStable + 1 else a.gemsStable, a.lastGems = 0, gems end
    if a.gemsStable < 2 then return false end
    for _, i in ipairs(a.who) do
        if BK.gemsAt(breakTiles(i)) - (a.score[i] or 0) <= 0 and now - a.brokeAt < 6000 then return false end
    end
    return true
end

local function finish(side, reason, tag)
    local a, b = S.btk.auto, S.btk
    b.winner = side
    a.asking, a.extra, a.btk1, a.ready = nil, false, nil, false
    local wi = side == "Left" and 1 or 2
    if reason then
        notify(reason)
    else
        notify(string.format("%s: P1 %d - P2 %d => %s wins", cfg.BTKMode == 2 and "BJ" or "BTK",
            a.score[1], a.score[2], seatName(wi)))
    end
    OUT.sendRaw("`2WINNER: " .. OUT.name(seatName(wi)) .. (tag and (" `6" .. tag) or "") .. "`w")
    a.phase = "dropping"
    BK.drop()
end
local function win(i, reason, tag) finish(i == 1 and "Left" or "Right", reason, tag) end
local function tiebreak()
    local a = S.btk.auto
    a.extra, a.asking, a.btk1 = true, nil, nil
    if cfg.BTKMode == 2 then
        notify("TIE " .. a.score[1] .. " - " .. a.score[2] .. "! Both get 1 extra chandelier (closest to 21 wins)")
    else
        notify("TIE " .. a.score[1] .. " - " .. a.score[2] .. "! Placing 1 extra chandelier each (higher wins)")
    end
    BK.later({ 1, 2 })
end
local function closest(s1, s2)
    local over1, over2 = s1 > 21, s2 > 21
    if over1 ~= over2 then return over1 and 2 or 1 end
    local d1, d2 = math.abs(21 - s1), math.abs(21 - s2)
    if d1 == d2 then return nil end
    return d1 < d2 and 1 or 2
end
local function afterBreak(now)
    local a = S.btk.auto
    local s1, s2 = a.score[1], a.score[2]
    if cfg.BTKMode == 1 then
        if s1 == s2 then tiebreak() else win(s1 > s2 and 1 or 2) end
        return
    end
    -- BJ: Instant 21 auto-win!
    if s1 == 21 and s2 ~= 21 then win(1, "BJ 21! " .. seatName(1) .. " AUTO WINS!", "(21 AUTO WIN!)"); return end
    if s2 == 21 and s1 ~= 21 then win(2, "BJ 21! " .. seatName(2) .. " AUTO WINS!", "(21 AUTO WIN!)"); return end
    if s1 == 21 and s2 == 21 then tiebreak(); return end

    local both = #a.who == 2
    if a.extra or both then
        if a.extra or s1 > 21 or s2 > 21 then
            local w = closest(s1, s2)
            if w then
                if s1 > 21 and s2 > 21 then
                    win(w, string.format("BJ (Both 21+): P1 %d - P2 %d => %s wins (closest to 21)", s1, s2, seatName(w)), "(CLOSEST TO 21)")
                else
                    win(w)
                end
            else
                tiebreak()
            end
            return
        end
    else
        local i = a.who[1]
        if a.score[i] > 21 then win(3 - i); return end
    end
    if s1 == s2 then
        if both then
            if a.breaks[1] < 3 and a.breaks[2] < 3 then BK.later({ 1, 2 })
            elseif a.breaks[1] < 3 then BK.later({ 1 })
            elseif a.breaks[2] < 3 then BK.later({ 2 })
            else tiebreak() end
        else
            local i = a.who[1]
            if a.breaks[i] < 3 then BK.later({ i })
            elseif a.breaks[3 - i] < 3 then BK.later({ 3 - i })
            else tiebreak() end
        end
        return
    end
    -- Stop & Go with comeback: if someone stopped and the other player passes them,
    -- the player who stopped can still come back as long as they have rounds (< 3) left!
    local lead = s1 > s2 and 1 or 2
    local trail = 3 - lead
    if a.breaks[trail] >= 3 then win(lead); return end
    if (both or a.who[1] == lead) and a.breaks[lead] < 3 then
        a.asking, a.answer = lead, nil
        notify("P" .. lead .. " " .. seatName(lead) .. " (" .. a.score[lead] .. "): say STOP or GO (" .. cfg.BTKStopWait .. "s)")
        a.nextAt = now + cfg.BTKStopWait * 1000
    else
        notify(BK.autoLabel(trail) .. " has to break")
        BK.later({ trail })
    end
end

function BK.autoTick(now)
    local a, b = S.btk.auto, S.btk
    if not a.on or b.busy or S.cvBusy or TEL.autoRunning() then return end

    -- Fast instant-21 check in BJ mode (runs even between 1000ms ticks so 21 ends the game immediately!)
    if a.phase == "bj" and a.ready and cfg.BTKMode == 2 and not a.asking and not a.pending then
        local w21 = BK.checkInstant21(now, a.who or { 1, 2 })
        if w21 then
            a.ready = false
            a.score = { BK.gemsAt(breakTiles(1)), BK.gemsAt(breakTiles(2)) }
            a.score[w21] = 21
            win(w21, "BJ 21! " .. seatName(w21) .. " AUTO WINS!", "(21 AUTO WIN!)")
            return
        end
    end

    if now < a.nextAt then return end
    a.nextAt = now + ((a.btk1 or (a.phase == "bj" and a.ready)) and 400 or 1000)
    local p = btkPositions()
    if a.phase == "start" then
        a.phase, b.seats = "bets", {}
        BK.run("Center", { BK.centerStep() })
        notify(a.pull and ("Type " .. cfg.BTKJoinWord .. " to play " .. (cfg.BTKMode == 2 and "BJ" or "BTK"))
            or ("Get on the bet tiles to play " .. (cfg.BTKMode == 2 and "BJ" or "BTK")))
    elseif a.phase == "bets" then
        local v1, v2 = BK.valueAt(p.b1), BK.valueAt(p.b2)
        if a.pull then
            for i = 1, 2 do
                local seat, v = b.seats[i], i == 1 and v1 or v2
                if seat and v == 0 and (not playerHere(seat.netid) or now - (a.seatAt or now) > 90000) then
                    BK.logEvent("P" .. i .. " seat freed (" .. seat.name .. ") - left or never bet")
                    b.seats[i] = nil
                    notify("P" .. i .. " is free again. Type " .. cfg.BTKJoinWord)
                end
            end
            if not (b.seats[1] and b.seats[2]) then a.stable = 0; return end
        end
        if v1 > 0 and v1 == v2 then a.stable = a.stable + 1 else a.stable = 0 end
        if v1 > 0 and v2 > 0 and v1 ~= v2 then
            a.unequal = a.unequal + 1
            if a.unequal == 8 then notify("`cBets are not equal. P1 " .. BK.fmt(v1) .. " vs P2 " .. BK.fmt(v2)) end
        else a.unequal = 0 end
        if a.stable >= 3 then
            a.stable = 0
            BK.take(); a.phase = "taken"
        end
    elseif a.phase == "taken" then
        if b.prize <= 0 then a.phase, a.nextAt = "bets", now + 4000; return end
        if not a.pull then
            b.seats = { { netid = b.id1, name = b.n1 ~= "nil" and b.n1 or "P1" }, { netid = b.id2, name = b.n2 ~= "nil" and b.n2 or "P2" } }
        end
        b.n1, b.n2 = seatName(1), seatName(2)
        a.score, a.breaks = { 0, 0 }, { 0, 0 }
        a.asking, a.answer, a.extra, a.pending, a.btk1, a.hit21At = nil, nil, false, nil, nil, {}
        a.phase = "bj"
        startBreak({ 1, 2 })
    elseif a.phase == "bj" then
        if a.pending then
            local who = a.pending
            a.pending = nil
            startBreak(who)
            return
        end
        if a.asking then
            local lead = a.asking
            a.asking = nil
            if a.answer == "go" then
                notify("P" .. lead .. " says GO! Placing next chandelier...")
                BK.later({ lead })
            else
                notify("P" .. lead .. " STOPS on " .. a.score[lead] .. ". " .. BK.autoLabel(3 - lead) .. " has to break")
                BK.later({ 3 - lead })
            end
            return
        end
        if not breakDone(now) then return end
        a.ready = false
        local wasBtk1 = (a.btk1 ~= nil)
        a.btk1 = nil
        for _, i in ipairs(a.who) do
            local old = a.score[i]
            a.score[i] = BK.gemsAt(breakTiles(i))
            if a.score[i] - old <= 0 then notify("P" .. i .. ": the chandelier broke but no gems came out") end
            a.breaks[i] = a.breaks[i] + (wasBtk1 and 3 or 1)
        end
        if cfg.BTKMode == 2 and not a.extra then
            notify(string.format("P1 R%d: %d - P2 R%d: %d", a.breaks[1], a.score[1], a.breaks[2], a.score[2]))
        else
            notify(seatName(1) .. " " .. a.score[1] .. " - " .. seatName(2) .. " " .. a.score[2])
        end
        BK.worldLog(string.format("Gems out: %s %d (break %d) - %s %d (break %d)", seatName(1), a.score[1], a.breaks[1], seatName(2), a.score[2], a.breaks[2]))
        afterBreak(now)
    elseif a.phase == "dropping" then
        if b.prize == 0 and (b.p1 or 0) == 0 then
            a.phase = "start"
        else BK.autoStop("`cThe drop did not finish. Auto host paused, check your backpack.") end
    end
end

-- Manual BTK / BJ match control (Stop & Go for BJ + instant 21 auto-win + tiebreakers)
function BK.match()
    local b = S.btk
    b.m = b.m or { score = { 0, 0 }, rounds = { 0, 0 }, next = { 1, 2 }, hit21At = {} }
    return b.m
end
function BK.roundLabel(m, i)
    if m.tie then return "P" .. i .. " TIE BREAKER" end
    local r = m.rounds[i] + 1
    return "P" .. i .. " R" .. r .. (r == 3 and " (LAST ROUND)" or "")
end
function BK.place(who)
    local b, m = S.btk, BK.match()
    if b.busy or m.pending then return end
    if b.ch.active then chandStop() end
    if itemCount(CHAND_ID) < #who then notify("`cNot enough chandeliers in your inventory."); return end
    local steps = { BK.centerStep() }
    for _, i in ipairs(who) do
        local t = breakTiles(i)[1]
        if not t then notify("`cSet the break tile for P" .. i .. " first."); return end
        steps[#steps + 1] = function()
            if chandTileEmpty(t) then
                SendPacketRaw(false, { type = 3, value = CHAND_ID, px = t.x, py = t.y, x = t.x * 32, y = t.y * 32 })
            end
            return 600
        end
    end
    steps[#steps + 1] = function()
        local names = {}
        for _, i in ipairs(who) do
            if chandTileEmpty(breakTiles(i)[1]) then
                notify("`cP" .. i .. " chandelier did not place. Press Chandeliers again."); return "stop"
            end
            names[#names + 1] = BK.roundLabel(m, i)
        end
        m.pending, m.next, m.hit21At = who, nil, {}
        notify(table.concat(names, " and ") .. ": break now")
        return 0
    end
    BK.run("Chandeliers", steps)
end
function BK.manualNext()
    local b = S.btk
    if b.auto.on then notify("`cAuto host is running."); return end
    if (b.prize or 0) <= 0 then notify("`cTake the bets first."); return end
    if b.winner then notify("`cWe have a winner, drop the prize."); return end
    local m = BK.match()
    if m.pending then notify("`cCheck the gems for this round first."); return end
    if m.ask then BK.bjGo(); return end
    BK.place(m.next or { 1, 2 })
end
function BK.bjGo()
    local b, a = S.btk, S.btk.auto
    if cfg.BTKMode ~= 2 then notify("`cSwitch to BJ mode first (/btk)."); return end
    if a.on then
        if a.asking then a.answer = "go"; a.nextAt = 0; return end
        notify("`cAuto Host is not currently asking anyone to stop or go."); return
    end
    local m = b.m
    if b.busy then notify("`cWait for the running action to finish."); return end
    if not m or not m.ask then
        if (b.prize or 0) > 0 and not b.winner and m and not m.pending and m.next then
            BK.place(m.next); return
        end
        notify("`cNobody is being asked to stop or go."); return
    end
    local i = m.ask
    m.ask = nil
    notify("P" .. i .. " says GO! Placing next chandelier...")
    BK.place({ i })
end
function BK.bjStop()
    local b, a = S.btk, S.btk.auto
    if cfg.BTKMode ~= 2 then notify("`cSwitch to BJ mode first (/btk)."); return end
    if a.on then
        if a.asking then a.answer = "stop"; a.nextAt = 0; return end
        notify("`cAuto Host is not currently asking anyone to stop or go."); return
    end
    local m = b.m
    if b.busy or not m or not m.ask then notify("`cNobody is being asked to stop or go."); return end
    local i = m.ask
    m.ask, m.next = nil, { 3 - i }
    notify("P" .. i .. " STOPS on " .. m.score[i] .. ". " .. BK.roundLabel(m, 3 - i) .. " has to break")
    -- Auto-place the trailing player's chandelier right away for smooth Stop & Go!
    queueJob(1200, function()
        if S.btk.m == m and not S.btk.auto.on and (b.prize or 0) > 0 and not m.pending and not b.winner and not b.busy then
            BK.place({ 3 - i })
        end
    end)
end
function BK.stand() BK.bjStop() end

function BK.winRound(i, reason, tag)
    local b, m = S.btk, BK.match()
    if b.ch.active then chandStop() end
    b.winner = i == 1 and "Left" or "Right"
    m.next, m.ask, m.pending = nil, nil, nil
    if reason then
        notify(reason .. " Drop the prize")
    else
        notify("P" .. i .. " wins " .. m.score[i] .. " vs " .. m.score[3 - i] .. ". Drop the prize")
    end
    local nm = i == 1 and b.n1 or b.n2
    OUT.sendRaw("`2WINNER: " .. ((nm and nm ~= "nil") and OUT.name(nm) or ("P" .. i)) .. (tag and (" `6" .. tag) or "") .. "`w")
    BK.worldLog(string.format("Gems counted: P1 %d - P2 %d => P%d wins", m.score[1], m.score[2], i))
end
function BK.tieRound()
    local b, m = S.btk, BK.match()
    m.tie, m.next, m.ask = true, { 1, 2 }, nil
    if cfg.BTKMode == 2 then
        notify("TIE " .. m.score[1] .. " - " .. m.score[2] .. "! Both get 1 extra chandelier (closest to 21 wins)")
    else
        notify("TIE " .. m.score[1] .. " - " .. m.score[2] .. "! Placing 1 extra chandelier each (higher wins)")
    end
    queueJob(2500, function()
        if S.btk.m == m and (b.prize or 0) > 0 and not m.pending and not b.winner then BK.place({ 1, 2 }) end
    end)
end
function BK.judge(who)
    local m = S.btk.m
    local s1, s2 = m.score[1], m.score[2]
    if cfg.BTKMode == 1 then
        if s1 == s2 then BK.tieRound() else BK.winRound(s1 > s2 and 1 or 2) end
        return
    end
    -- BJ: Instant 21 auto-win!
    if s1 == 21 and s2 ~= 21 then BK.winRound(1, "BJ 21! P1 AUTO WINS!", "(21 AUTO WIN!)"); return end
    if s2 == 21 and s1 ~= 21 then BK.winRound(2, "BJ 21! P2 AUTO WINS!", "(21 AUTO WIN!)"); return end
    if s1 == 21 and s2 == 21 then BK.tieRound(); return end

    if m.tie or s1 > 21 or s2 > 21 then
        local w = closest(s1, s2)
        if w then
            if s1 > 21 and s2 > 21 then
                BK.winRound(w, string.format("BJ (Both 21+): P1 %d - P2 %d => P%d wins (closest to 21).", s1, s2, w), "(CLOSEST TO 21)")
            else
                BK.winRound(w)
            end
        else
            BK.tieRound()
        end
        return
    end
    -- Stop & Go with comeback: if the other player passes a player who stopped,
    -- that player can still come back as long as they have rounds (< 3) left!
    local nextWho
    if s1 == s2 then
        if #who == 2 then
            if m.rounds[1] < 3 and m.rounds[2] < 3 then nextWho = { 1, 2 }
            elseif m.rounds[1] < 3 then nextWho = { 1 }
            elseif m.rounds[2] < 3 then nextWho = { 2 } end
        else
            local i = who[1]
            if m.rounds[i] < 3 then nextWho = { i } elseif m.rounds[3 - i] < 3 then nextWho = { 3 - i } end
        end
        if not nextWho then BK.tieRound(); return end
    else
        local lead = s1 > s2 and 1 or 2
        local trail = 3 - lead
        if m.rounds[trail] >= 3 then BK.winRound(lead); return end
        if (#who == 2 or who[1] == lead) and m.rounds[lead] < 3 then
            m.ask, m.next = lead, nil
            notify("P" .. lead .. " (" .. m.score[lead] .. "): STOP or GO? (Player can type stop/go, or use /bjstop /bjgo)")
            return
        end
        nextWho = { trail }
    end
    m.next = nextWho
    local names = {}
    for _, i in ipairs(nextWho) do names[#names + 1] = BK.roundLabel(m, i) end
    if s1 == s2 and #nextWho == 2 then
        notify("Draw " .. s1 .. " - " .. s2 .. ". 1 more chandelier each")
        local b = S.btk
        queueJob(2500, function()
            if b.m == m and (b.prize or 0) > 0 and not m.pending and not b.winner then BK.place({ 1, 2 }) end
        end)
        return
    end
    notify(table.concat(names, " and ") .. " next")
end

-- Live instant-21 auto-win watcher for Manual BJ rounds
function BK.bj21Tick(now)
    local b = S.btk
    if cfg.BTKMode ~= 2 or b.auto.on or b.busy or (b.prize or 0) <= 0 or b.winner then return end
    if now < (BK.next21Check or 0) then return end
    BK.next21Check = now + 200
    local m = BK.match()
    m.hit21At = m.hit21At or {}
    local who = m.pending or { 1, 2 }
    local ready21 = {}
    for _, i in ipairs(who) do
        local tiles = breakTiles(i)
        local broken = (#tiles > 0)
        for _, t in ipairs(tiles) do if not chandBroken(t) then broken = false; break end end
        local g = broken and BK.gemsAt(tiles) or 0
        if broken and g == 21 then
            m.hit21At[i] = m.hit21At[i] or now
            if now - m.hit21At[i] >= 750 then ready21[#ready21 + 1] = i end
        else
            m.hit21At[i] = nil
        end
    end
    if #ready21 == 1 then
        local w = ready21[1]
        local other = 3 - w
        if BK.gemsAt(breakTiles(other)) == 21 then return end
        m.score = { BK.gemsAt(breakTiles(1)), BK.gemsAt(breakTiles(2)) }
        m.score[w] = 21
        BK.winRound(w, "BJ 21! P" .. w .. " AUTO WINS!", "(21 AUTO WIN!)")
    end
end

function BK.bjStatusText()
    if cfg.BTKMode ~= 2 then return "Mode: BTK (" .. cfg.BTKChandTiles .. " tile" .. (cfg.BTKChandTiles == 1 and " x3" or "s") .. ")" end
    local a, m = S.btk.auto, S.btk.m
    if a.on and a.asking then
        return "BJ ASKING P" .. a.asking .. " (" .. tostring(a.score and a.score[a.asking] or 0) .. "): STOP or GO?"
    elseif m and m.ask then
        return "BJ ASKING P" .. m.ask .. " (" .. tostring(m.score and m.score[m.ask] or 0) .. "): STOP or GO?"
    end
    return "Mode: BJ (Stop & Go, 21 = instant win)"
end

function BK.check()
    local b = S.btk
    if b.auto.on then notify("`cAuto host is running."); return end
    if b.busy then notify("`cWait for the running action to finish first."); return end
    if (b.prize or 0) <= 0 then notify("`cTake the bets first, no round is running."); return end
    if b.winner then notify("`cAlready checked, drop the prize."); return end
    local m = BK.match()
    local bj = cfg.BTKMode == 2
    if not bj and not m.tie and cfg.BTKChandTiles == 1 and b.ch.active and not b.ch.done then
        notify("`cWait, not all 3 chandeliers per player have been placed and broken yet."); return
    end
    local who = m.pending
    if (bj or m.tie) and not who then notify("`cPress Chandeliers first."); return end
    who = who or { 1, 2 }

    local s1 = BK.gemsAt(breakTiles(1))
    local s2 = BK.gemsAt(breakTiles(2))
    -- In BJ, if one player already broke and hit 21, end immediately even if the other hasn't broken!
    if bj then
        local b1, b2 = (#breakTiles(1) > 0), (#breakTiles(2) > 0)
        for _, t in ipairs(breakTiles(1)) do if not chandBroken(t) then b1 = false end end
        for _, t in ipairs(breakTiles(2)) do if not chandBroken(t) then b2 = false end end
        if b1 and s1 == 21 and s2 ~= 21 then m.score = { s1, s2 }; BK.winRound(1, "BJ 21! P1 AUTO WINS!", "(21 AUTO WIN!)"); return end
        if b2 and s2 == 21 and s1 ~= 21 then m.score = { s1, s2 }; BK.winRound(2, "BJ 21! P2 AUTO WINS!", "(21 AUTO WIN!)"); return end
    end

    for _, i in ipairs(who) do
        for _, t in ipairs(breakTiles(i)) do
            if not chandBroken(t) then notify("`cWait, P" .. i .. " has not broken yet."); return end
        end
    end
    local now, zero = Script.GetTime(), false
    for _, i in ipairs(who) do if (i == 1 and s1 or s2) - m.score[i] <= 0 then zero = true end end
    if zero then
        m.zeroAt = m.zeroAt or now
        if now - m.zeroAt < 4000 then
            if not m.zeroQueued then
                m.zeroQueued = true
                notify("Broken. Waiting a moment for gems, will count automatically...")
                queueJob(4200, function() m.zeroQueued = nil; if S.btk.m == m and not S.btk.winner then BK.check() end end)
            end
            return
        end
    end
    m.zeroAt, m.zeroQueued = nil, nil
    if b.ch.active then chandStop() end
    m.score = { s1, s2 }
    if not m.tie then for _, i in ipairs(who) do m.rounds[i] = m.rounds[i] + 1 end end
    m.pending = nil
    if bj and not m.tie then
        notify(string.format("P1 R%d: %d - P2 R%d: %d", m.rounds[1], s1, m.rounds[2], s2))
    else
        notify(string.format("P1 %d - P2 %d", s1, s2))
    end
    BK.judge(who)
end

-- Manual lock upward conversion (/cv)
function BK.cvStep(st)
    return function()
        if st.stop then return 0 end
        local src
        for _, id in ipairs({ BTK_WL, BTK_DL, BTK_BLUE }) do
            if itemCount(id) >= 100 then src = id; break end
        end
        if not src then st.stop = true; return 0 end
        local phone
        if src == BTK_DL then
            local phoneAt, noPhone = BK.phoneInfo()
            if noPhone then say("`4No telephone nearby to convert DL."); st.stop = true; return 0 end
            phone = phoneAt
        end
        local have = itemCount(src)
        BK.compressSend(src, phone)
        st.did = true
        say("`2Converted 100 " .. BK.NAMES[src] .. " up one step")
        return { untilFn = function() return itemCount(src) < have end, timeout = 2500, after = 400,
                 finish = function() if itemCount(src) >= have then st.stop = true end end }
    end
end
function BK.runCV(silent)
    if S.cvBusy then return end
    local b = S.btk
    if b.busy or S.cmdBusy then
        if not silent then say("`4Wait for the running host action to finish first.") end
        return
    end
    S.cvBusy = true
    local st, steps = { stop = false, did = false }, {}
    for _ = 1, 10 do steps[#steps + 1] = BK.cvStep(st) end
    runSeq(steps, function()
        S.cvBusy = false
        TEL.autoUntil = Script.GetTime() + 1500
        if not silent and not st.did then say("Nothing to convert.") end
    end)
end

-- Gem Pop (only announces on configured break tiles so non-BTK worlds stay quiet)
GP = { last = {}, changedAt = {}, announced = {}, nextAt = 0, SETTLE = 600 }
function GP.groups()
    local g = {}
    local p1, p2 = breakTiles(1), breakTiles(2)
    if #p1 > 0 then g[#g + 1] = { name = "Left",  tiles = p1 } end
    if #p2 > 0 then g[#g + 1] = { name = "Right", tiles = p2 } end
    return g
end
function GP.pop(name, total)
    local me = localPlayer()
    if me and me.netid then
        pcall(SendVariantList, { [0] = "OnTalkBubble", [1] = me.netid,
            [2] = "`5" .. name .. ": `6" .. total .. " `5gems", [3] = 0, [4] = 1 })
    end
    local extra = ""
    if cfg.BTKMode == 2 then
        if total == 21 then extra = " - 21!" elseif total > 21 then extra = " - over 21" end
    end
    notify(name .. ": " .. total .. " gems" .. extra)
end
function GP.tick(now)
    if not cfg.GemPop or not S.authorized or now < GP.nextAt then return end
    GP.nextAt = now + 150
    local groups = GP.groups()
    if #groups == 0 then return end
    for _, g in ipairs(groups) do
        local key = g.name
        local total = BK.gemsAt(g.tiles)
        local prev = GP.last[key] or 0
        if total ~= prev then GP.last[key], GP.changedAt[key] = total, now end
        local shown = GP.announced[key] or 0
        if total == 0 then
            GP.announced[key] = 0
        elseif total < shown then
            GP.announced[key] = total
        elseif total > shown and now - (GP.changedAt[key] or now) >= GP.SETTLE then
            GP.announced[key] = total
            GP.pop(key, total)
        end
    end
end

-- Auto Buy 250 Chandeliers from SHOPY DigiVend
BUY = { world = "SHOPY", x = 113, y = 145, count = 250, item = CHAND_ID, active = false, gen = 0 }
function BUY.stop(msg)
    BUY.active, BUY.waiting, BUY.gen = false, false, BUY.gen + 1
    if msg then notify(msg) end
end
function BUY.onDialog(d)
    if not BUY.active or not BUY.waiting or type(d) ~= "string" then return false end
    if not (d:find("vending", 1, true) or d:find("DigiVend", 1, true)) then return false end
    BUY.waiting = false
    local lines, seen = { "dialog_name|vending" }, {}
    for k, v in d:gmatch("embed_data|([^|\n]*)|([^\n]*)") do
        lines[#lines + 1] = k .. "|" .. v .. "|"; seen[k] = true
    end
    if not seen.tilex then lines[#lines + 1] = "tilex|" .. BUY.x .. "|" end
    if not seen.tiley then lines[#lines + 1] = "tiley|" .. BUY.y .. "|" end
    if not seen.expectitem then lines[#lines + 1] = "expectitem|" .. BUY.item end
    lines[#lines + 1] = (d:match("add_text_input|([^|\n]*)|") or "buycount") .. "|" .. BUY.count
    for name in d:gmatch("add_button|([^|\n]*)|") do
        local n = name:lower()
        if n:find("buy", 1, true) or n:find("purchase", 1, true) then lines[#lines + 1] = "buttonClicked|" .. name; break end
    end
    local body = table.concat(lines, "\n")
    BUY.state, BUY.at = "verify", Script.GetTime() + 2500
    queueJob(150, function() sendDialogReturn(body) end)
    return true
end
function BUY.tick(gen)
    if gen ~= BUY.gen or not BUY.active then return end
    local now = Script.GetTime()
    local st = BUY.state
    if st == "join" then
        if BK.rawWorld() ~= BUY.world then
            pcall(SendPacket, 3, "action|join_request\nname|" .. BUY.world .. "\ninvitedWorld|0")
        end
        BUY.state, BUY.at, BUY.timeout = "wait_world", now + 1000, now + 25000
    elseif st == "wait_world" then
        if BK.rawWorld() == BUY.world and localPlayer() then BUY.state, BUY.at = "walk", now + 1500
        elseif now > BUY.timeout then return BUY.stop("`4Buy Chandeliers: could not enter " .. BUY.world .. ".") end
    elseif st == "walk" then
        local spots = { { BUY.x, BUY.y + 1 }, { BUY.x - 1, BUY.y }, { BUY.x + 1, BUY.y }, { BUY.x, BUY.y - 1 }, { BUY.x, BUY.y } }
        for _, t in ipairs(spots) do
            local okc, can = pcall(CheckPath, t[1], t[2])
            if okc and can then pcall(FindPath, t[1], t[2]); break end
        end
        BUY.state, BUY.at, BUY.timeout = "wait_walk", now + 500, now + 12000
    elseif st == "wait_walk" then
        local x, y = tilePosAny()
        if (x and math.abs(x - BUY.x) <= 3 and math.abs(y - BUY.y) <= 3) or now > BUY.timeout then
            BUY.state, BUY.at, BUY.tries = "punch", now + 300, 0
        end
    elseif st == "punch" then
        BUY.tries = BUY.tries + 1
        if BUY.tries > 3 then return BUY.stop("`4Buy Chandeliers: DigiVend did not open. Check range/coords.") end
        BUY.waiting = true
        local me = localPlayer()
        local px = me and tonumber(me.pos and me.pos.x) or BUY.x * 32
        local py = me and tonumber(me.pos and me.pos.y) or BUY.y * 32
        pcall(SendPacketRaw, false, { type = 3, value = 18, px = BUY.x, py = BUY.y, x = px, y = py })
        BUY.state, BUY.at = "punch", now + 2500
    elseif st == "verify" then
        local got = itemCount(BUY.item) - BUY.before
        if got > 0 then return BUY.stop("`2Bought `w" .. got .. " `2Chandeliers. Total: `w" .. itemCount(BUY.item) .. "`2.") end
        return BUY.stop("`4Buy Chandeliers: nothing was bought. Check locks/stock.")
    end
    queueJob(math.max(50, (BUY.at or now) - now), function() BUY.tick(gen) end)
end
function BUY.start()
    if BUY.active then return BUY.stop("Buy Chandeliers cancelled.") end
    if S.btk.auto.on or S.btk.busy or S.btk.ch.active then notify("`4Stop the auto host and chandelier manager first."); return end
    BUY.active, BUY.waiting, BUY.state, BUY.at = true, false, "join", 0
    BUY.gen, BUY.before = BUY.gen + 1, itemCount(BUY.item)
    notify("Buying " .. BUY.count .. " Chandeliers in " .. BUY.world .. "...")
    local gen = BUY.gen
    queueJob(0, function() BUY.tick(gen) end)
end

local function showXYTick()
    if not S.showXY then return end
    local x, y = tilePosAny()
    if not x then return end
    overlay("XY: (" .. x .. ", " .. y .. ")")
end

local function signDialogText(d)
    if not (d:find("end_dialog|sign_edit", 1, true) or d:lower():find("write on this sign", 1, true)) then return nil end
    return d:match("add_text_input|[^|\n]*|[^|\n]*|([^|\n]*)|")
end

local function inventoryBalance(d)
    local function num(v) return tonumber((tostring(v or "0"):gsub(",", ""))) or 0 end
    local function amt(id) return num(d:match("|" .. id .. "|([%d,]+)|")) end
    local owner = trim(stripColor(d:match("add_label_with_icon|big|(.-)``'s Inventory") or "Unknown"))
    local bank = num(d:match("Blue Gem Locks in the Bank:%s*`?%$?([%d,]+)"))
    local black, blue, dl, wl = amt(11550), amt(7188) + bank, amt(1796), amt(242)
    local bl = black + math.floor(blue / 100) + math.floor(dl / 10000) + math.floor(wl / 1000000)
    local bg = (blue % 100) + math.floor(dl / 100) + math.floor(wl / 10000)
    local dd = (dl % 100) + math.floor(wl / 100)
    local ww = wl % 100
    return string.format("`w%s's Balance: `s%d BlackGL `e%d BGL `c%d DL `9%d WL", owner, bl, bg, dd, ww)
end

function BK.bankSync(d)
    local n = d:match("You have ([%d,]+) BGLs in the Bank") or d:match("Blue Gem Locks in the Bank:%s*`?%$?([%d,]+)")
    if not n then return end
    if d:find("'s Inventory", 1, true) then
        local owner = AP.key(d:match("add_label_with_icon|big|(.-)``'s Inventory") or "")
        local me = localPlayer()
        if not me or owner ~= AP.key(me.name) then return end
    end
    S.bank = tonumber((n:gsub(",", ""))) or S.bank
end
local function bglEquiv() return itemCount(7188) + itemCount(11550) * 100 end

TEL.AUTO_RADIUS = 8
function TEL.findAll(radius, limit)
    local px, py = tilePos()
    if not px then return {} end
    local x0, y0 = math.max(px - radius, 0), math.max(py - radius, 0)
    local ok, tiles = pcall(Client.GetTiles, x0, y0, px + radius - x0 + 1, py + radius - y0 + 1)
    if not ok or type(tiles) ~= "table" then return {} end
    local list = {}
    for _, t in ipairs(tiles) do
        if type(t) == "table" and t.fg == TEL.ID and tonumber(t.x) and tonumber(t.y) then
            local d = math.max(math.abs(t.x - px), math.abs(t.y - py))
            if d <= radius then list[#list + 1] = { x = t.x, y = t.y, d = d } end
        end
    end
    table.sort(list, function(a, b) if a.d ~= b.d then return a.d < b.d end if a.x ~= b.x then return a.x < b.x end return a.y < b.y end)
    for i = #list, limit + 1, -1 do list[i] = nil end
    return list
end

function TEL.autoConvert(label, picked)
    if not cfg.AutoCVLocks or TEL.autoRunning() then return end
    local spec
    if label == "World Lock" then spec = { id = lockId(lockByKey("wl")), from = "WL", to = "DL", kind = "raw" }
    elseif label == "Diamond Lock" then spec = { id = lockId(lockByKey("dl")), from = "DL", to = "BGL", kind = "phone" }
    elseif label == "Blue Gem Lock" then spec = { id = lockId(lockByKey("bgl")), from = "BGL", to = "Black GL", kind = "bgl" }
    else return end
    TEL.autoUntil = Script.GetTime() + 15000
    local done = 0
    local cycleSteps
    local function attempt(cands, i)
        return function()
            local before = itemCount(spec.id)
            if before < 100 then return "stop" end
            if spec.kind == "raw" then SendPacketRaw(false, { type = 10, value = 242 })
            elseif spec.kind == "bgl" then sendDialogReturn("dialog_name|info_box\nbuttonClicked|make_bgl")
            else TEL.ret(cands[i].x, cands[i].y, "bglconvert") end
            return { untilFn = function() return itemCount(spec.id) < before end, timeout = 1500, poll = 50, after = 0,
                     finish = function() spec.ok = itemCount(spec.id) < before end }
        end
    end
    local function decide(cands, i, n)
        return function()
            if spec.ok then
                done = done + 1
                if done < 5 and itemCount(spec.id) >= 100 then return { insert = cycleSteps(n + 1), after = 0 } end
                return 0
            end
            if spec.kind == "phone" and i < #cands then return { insert = { attempt(cands, i + 1), decide(cands, i + 1, n) }, after = 0 } end
            notify("`4Auto CV failed: " .. (spec.kind == "phone" and "no Telephone accepted the conversion." or "the server did not convert."))
            return "stop"
        end
    end
    cycleSteps = function(n)
        local cands = spec.kind == "phone" and TEL.findAll(TEL.AUTO_RADIUS, 3) or nil
        if cands and #cands == 0 then
            return { function() notify("`4Auto CV failed: no Telephone within " .. TEL.AUTO_RADIUS .. " tiles to convert DL."); return "stop" end }
        end
        return { attempt(cands, 1), decide(cands, 1, n) }
    end
    local steps = {
        function()
            if itemCount(spec.id) < 100 and itemCount(spec.id) + (picked or 0) >= 100 then
                return { untilFn = function() return itemCount(spec.id) >= 100 end, timeout = 1000, poll = 50, after = 0 }
            end
            return 0
        end,
        function() if itemCount(spec.id) >= 100 then return { insert = cycleSteps(1), after = 0 } end return "stop" end,
    }
    queueJob(250, function()
        runSeq(steps, function()
            TEL.autoUntil = Script.GetTime() + 1000
            if done > 0 then notify(("Auto CV: converted %d %s to %d %s"):format(done * 100, spec.from, done, spec.to)) end
        end)
    end)
end

S.bank = nil
local function bankDeposit(a)
    a = trim(tostring(a or "")):lower()
    local have = bglEquiv()
    local all = (a == "" or a == "all")
    local n = all and have or tonumber(a)
    if not n or n ~= math.floor(n) or n <= 0 then
        if all then notify("`4You have no Blue Gem Locks to deposit.") else say("`4Usage: /depo [all|amount]") end
        return
    end
    if n > have then notify("`4You only have " .. have .. " BGL to deposit."); return end
    local before, moved = bglEquiv(), 0
    runSeq({ function()
        sendDialogReturn("dialog_name|bank_deposit\nbgl_count|" .. n)
        return { untilFn = function() return bglEquiv() < before end, timeout = 1500, poll = 50, after = 60,
                 finish = function() moved = before - bglEquiv() end }
    end }, function()
        if moved <= 0 then notify("`cThe bank did not respond."); return end
        if S.bank then S.bank = S.bank + moved end
        notify("Deposited " .. moved .. " BGL")
    end)
end
local function bankWithdraw(a)
    a = trim(tostring(a or "")):lower()
    local n
    if a == "" or a == "all" then
        if S.bank == nil then notify("`4Bank balance unknown. Open your bank once so it can sync, or use /with <amount>."); return end
        if S.bank <= 0 then notify("`4Your bank is empty."); return end
        n = S.bank
    else n = tonumber(a) end
    if not n or n ~= math.floor(n) or n <= 0 then say("`4Usage: /with [all|amount]"); return end
    local before, moved = bglEquiv(), 0
    runSeq({ function()
        sendDialogReturn("dialog_name|bank_withdraw\nbgl_count|" .. n)
        return { untilFn = function() return bglEquiv() > before end, timeout = 1500, poll = 50, after = 60,
                 finish = function() moved = bglEquiv() - before end }
    end }, function()
        if moved <= 0 then notify("`cThe bank did not respond. Is that more than the bank holds?"); return end
        if S.bank then S.bank = math.max(0, S.bank - moved) end
        notify("Withdrew " .. moved .. " BGL")
    end)
end
local function dropAllLocks()
    local steps, any, dropped = {}, false, 0
    for _, it in ipairs(GetInventory() or {}) do
        if (it.id == 242 or it.id == 1796 or it.id == 7188 or it.id == 11550) and (it.amount or 0) > 0 then
            any = true
            local id, n, before = it.id, it.amount, 0
            steps[#steps + 1] = function()
                before = itemCount(id)
                if before <= 0 then return 0 end
                sendDialogReturn("dialog_name|drop\nitem_drop|" .. id .. "|\nitem_count|" .. math.min(n, before))
                return { untilFn = function() return itemCount(id) < before end, timeout = 1200, after = 40, poll = 50,
                         finish = function() dropped = dropped + math.max(0, before - itemCount(id)) * BK.VAL[id] end }
            end
        end
    end
    if not any then notify("`4No locks in your backpack."); return end
    runSeq(steps, function() if dropped > 0 then notify("Dropped " .. BK.fmtValue(dropped)) end end)
end
local function fastDialog(d)
    local low = d:lower()
    local kind = (cfg.FastDrop and low:find("drop", 1, true) and "drop")
        or (cfg.FastTrash and low:find("destroy", 1, true) and "trash")
    if not kind or not low:find("you have", 1, true) then return false end
    local id = d:match("add_label_with_icon|big|.-|left|(%d+)") or d:match("embed_data|itemID|(%d+)")
    local n = low:match("you have (%d+)")
    if not (id and n) then return false end
    if kind == "drop" then sendDialogReturn("dialog_name|drop\nitem_drop|" .. id .. "|\nitem_count|" .. n .. "|\ncount|" .. n)
    else sendDialogReturn("dialog_name|trash\nitem_trash|" .. id .. "|\nitem_count|" .. n .. "|\ncount|" .. n) end
    return true
end

local function toggleCommand(key, label)
    return function()
        setToggle(key, not cfg[key])
        notify(label .. " is now " .. (cfg[key] and "`2ON" or "`4OFF"))
    end
end

local showWindow

local function btkCmds(fn, name, desc)
    registerCommand("btk" .. name, "/btk" .. name, desc, fn)
    registerCommand("bj" .. name,  "/bj" .. name,  desc .. " (BJ alias)", fn)
end
btkCmds(function()
    if S.btk.auto.on or S.btk.busy then notify("`cStop the auto host first."); return end
    Config.set("BTKMode", cfg.BTKMode == 1 and 2 or 1)
    S.btk.m = nil
    notify("Enabled " .. (cfg.BTKMode == 2 and "BJ" or "BTK") .. " Mode")
end, "", "Switch game mode (BTK / BJ).")
btkCmds(BK.take,  "bet",   "Take bets and calculate tax.")
btkCmds(BK.check, "gems",  "Check gems and announce the winner.")
btkCmds(BK.drop,  "drop",  "Drop prize and tax, reset the round.")
btkCmds(function() btkAddBreak(1) end, "posbreak1", "Add your tile to Break P1 (1 or 3 tiles).")
btkCmds(function() btkAddBreak(2) end, "posbreak2", "Add your tile to Break P2 (1 or 3 tiles).")
btkCmds(function() btkClearBreak(1) end, "clearbreak1", "Clear the Break P1 tiles.")
btkCmds(function() btkClearBreak(2) end, "clearbreak2", "Clear the Break P2 tiles.")
btkCmds(function() BK.listClear("BTKBet1List", "Bet P1") end, "clearbet1", "Clear the Bet P1 tiles.")
btkCmds(function() BK.listClear("BTKBet2List", "Bet P2") end, "clearbet2", "Clear the Bet P2 tiles.")
btkCmds(function() BK.listClear("BTKTaxList", "Tax") end, "cleartax", "Clear the tax tiles.")
btkCmds(function()
    if cfg.BTKMode == 2 or (S.btk.m and S.btk.m.tie) then BK.manualNext()
    elseif S.btk.ch.active then chandStop("stopped by you.")
    else chandStart() end
end, "chand", "BJ: place for next player. BTK: start/stop backpack chandeliers.")
btkCmds(function() BK.bjGo() end, "go", "BJ: the asked player says GO (breaks again).")
btkCmds(function() BK.bjStop() end, "stop", "BJ: the asked player says STOP (stands).")
btkCmds(function() BK.stand() end, "stand", "BJ: alias for /bjstop (player stops).")
btkCmds(function() BK.setupStart() end, "setup", "Guided setup: punch tiles (saved per world).")
btkCmds(function() BK.setupNext() end, "next", "Next / skip step of guided setup.")
btkCmds(function() BK.setupCancel() end, "cancel", "Cancel guided setup and keep old layout.")
btkCmds(function() BK.exportWorld() end, "export", "Print this world's layout as a BK.PRESETS line.")
btkCmds(function() BK.restore(nil); BK.saveWorld(); notify("Layout of " .. tostring(S.btk.world) .. " cleared") end, "clearworld", "Forget this world's BTK layout.")
btkCmds(function() BK.resetRound() end, "reset", "Forget the current round (nothing is dropped).")
for cmd, label in pairs({ center = "Host Center", posbet1 = "Bet P1", posbet2 = "Bet P2", postax = "Tax Tile" }) do
    btkCmds(function() btkSetHere(label) end, cmd, "Add/set '" .. label .. "' to YOUR current tile.")
end
for i = 1, 2 do
    btkCmds(function()
        local x, y = tilePosAny()
        if not x then notify("`cYou are not in a world."); return end
        Config.set("BTKSpot" .. i .. "X", x); Config.set("BTKSpot" .. i .. "Y", y)
        BK.saveWorld()
        notify("Pull spot P" .. i .. " set to (" .. x .. ", " .. y .. ")")
    end, "spot" .. i, "Set P" .. i .. " pull spot to YOUR tile (Full Auto Host).")
end
btkCmds(function() if S.btk.auto.on then BK.autoStop() else BK.autoStart(false) end end, "auto", "Auto Host (no pulling): takes bets, places chands, drops prize.")
btkCmds(function() if S.btk.auto.on then BK.autoStop() else BK.autoStart(true) end end, "autofull", "Full Auto Host: pulls players who type join word, runs rounds automatically.")
btkCmds(function(a)
    local n = tonumber(a)
    if n == 1 or n == 3 then
        if S.btk.auto.on or S.btk.busy then notify("`cStop auto host before changing tile mode."); return end
        Config.set("BTKChandTiles", n)
        notify("Chandelier tiles set to " .. cfg.BTKChandTiles .. (cfg.BTKChandTiles == 1 and " (BTK places 3x on 1 tile)" or " (BTK places 1x on 3 tiles)"))
    else
        notify("`4Usage: /btktiles 1 or /btktiles 3 (only 1 or 3 allowed). Current: " .. cfg.BTKChandTiles)
    end
end, "tiles", "Set chandelier tile count: 1 (places 3x in BTK) or 3 (places 1x each).")
btkCmds(function(a) local n = tonumber(a); if n and n >= 0 and n <= 50 then Config.set("BTKTaxPct", math.floor(n)); notify("BTK tax set to " .. cfg.BTKTaxPct .. "%") else notify("`4Usage: /btktaxpct 0-50") end end, "taxpct", "Set tax percent taken from the pot (/btktaxpct 5).")
btkCmds(function(a) local n = tonumber(a); if n and n >= 0 and n <= 100 then Config.set("BTKTaxShare", math.floor(n)); notify("BTK tax drop share set to " .. cfg.BTKTaxShare .. "%") else notify("`4Usage: /btktaxshare 0-100") end end, "taxshare", "Set share of tax dropped on tax tiles (/btktaxshare 50).")
btkCmds(function(a) if trim(a) ~= "" then Config.set("BTKJoinWord", trim(a)) end say("Join word: `2" .. cfg.BTKJoinWord) end, "joinword", "Set the word players type to join Full Auto Host.")
btkCmds(function(a) if tonumber(a) then Config.set("BTKStopWait", a) end say("BJ stop/go wait: `2" .. cfg.BTKStopWait .. "s") end, "stopwait", "Set seconds to answer stop/go in BJ.")
btkCmds(function(a) if tonumber(a) then Config.set("BTKAutoTimeout", a) end say("Break timeout: `2" .. cfg.BTKAutoTimeout .. "s") end, "timeout", "Set break timeout in seconds (30-1800).")
btkCmds(function(a) if tonumber(a) then Config.set("BTKPhone", a) end say("Telephone number: `2" .. cfg.BTKPhone) end, "phone", "Set telephone number for DL to BGL conversion.")
btkCmds(function()
    if S.btk.auto.on and S.btk.auto.phase == "bets" then S.btk.seats = {}; notify("Seats cleared")
    else notify("`cSeats can only be cleared while Auto Host is waiting for bets.") end
end, "kick", "Free both seats while waiting for bets.")
registerCommand("btkhelp", "/btkhelp", "Show all BTK / BJ commands.", function()
    local lines = { "add_label_with_icon|big|`4BTK / BJ `wCommands|left|340|", "add_spacer|small|" }
    for _, c in ipairs(commandList) do
        if c.name:find("^btk") then
            lines[#lines + 1] = "add_smalltext|`b" .. c.usage:gsub("|", "/") .. " `w- " .. c.desc:gsub("|", "/") .. "|"
        end
    end
    lines[#lines + 1] = "end_dialog|btkhelp|Close||"
    pcall(Client.ShowDialog, table.concat(lines, "\n"))
end)
registerCommand("buychand", "/buychand", "Go to SHOPY and buy 250 Chandeliers from (113,145).", function() BUY.start() end)
registerCommand("cv", "/cv", "Convert locks upward now.", function() BK.runCV(false) end)
registerCommand("xy", "/xy", "Toggle live on-screen tile (x, y) readout.", function()
    S.showXY = not S.showXY
    if not S.showXY then overlay("") end
    notify((S.showXY and "Showing" or "Hiding") .. " live XY")
end)
registerCommand("gempop", "/gempop", "Toggle chat/bubble gem pop on BTK break tiles.", function()
    Config.set("GemPop", not cfg.GemPop)
    GP.last, GP.announced, GP.changedAt = {}, {}, {}
    notify((cfg.GemPop and "Enabled" or "Disabled") .. " Gem Pop")
end)
registerCommand("gemtile", "/gemtile", "Toggle on-tile gem count overlay (item ID 112).", function()
    Config.set("GemTileOverlay", not cfg.GemTileOverlay)
    notify((cfg.GemTileOverlay and "Enabled" or "Disabled") .. " On-Tile Gem Numbers")
end)
registerCommand("fastdisp", "/fastdisp", "Toggle click Display Box to take item (no teleport).", function()
    Config.set("FastDisp", not cfg.FastDisp)
    notify((cfg.FastDisp and "Enabled" or "Disabled") .. " Fast Display Box")
end)
registerCommand("autofish", "/autofish", "Toggle Auto Fish.", function()
    S.fish.enabled = not S.fish.enabled; S.fish.state = "idle"
    notify("Auto Fish " .. (S.fish.enabled and "`2started" or "`4stopped"))
end)
registerCommand("blue",  "/blue",  "Convert a Black Gem Lock into Blue Gem Locks.", function() sendDialogReturn("dialog_name|info_box\nbuttonClicked|make_bluegl") end)
registerCommand("black", "/black", "Convert 100 Blue Gem Locks into a Black Gem Lock.", function() sendDialogReturn("dialog_name|info_box\nbuttonClicked|make_bgl") end)
registerCommand("depo",  "/depo [all|amount]", "Deposit Blue Gem Locks into the bank (all = everything).", function(a) bankDeposit(a) end)
registerCommand("with",  "/with [all|amount]", "Withdraw Blue Gem Locks from the bank (all = everything).", function(a) bankWithdraw(a) end)
registerCommand("daw",   "/daw", "Drop all locks in your backpack.", dropAllLocks)
registerCommand("fastdrop",  "/fastdrop",  "Toggle fast drop (no confirmation).",  toggleCommand("FastDrop", "Fast drop"))
registerCommand("fasttrash", "/fasttrash", "Toggle fast trash (no confirmation).", toggleCommand("FastTrash", "Fast trash"))
registerCommand("shift",     "/shift",       "Open the Shift Proxy menu.", function() MENU.page("main") end)
registerCommand("proxy",     "/proxy",       "Open the Shift Proxy menu.", function() MENU.page("main") end)
registerCommand("menu",      "/menu",        "Open the Shift Proxy menu.", function() MENU.page("main") end)
registerCommand("shifthelp", "/shifthelp",   "Show the command list in a menu.", function()
    local lines = { "add_label_with_icon|big|`4Shift Proxy `wCommands|left|32|", "add_spacer|small|" }
    for _, c in ipairs(commandList) do
        if not (c.name:find("^btk") or c.name:find("^bj")) then
            lines[#lines + 1] = "add_smalltext|`b" .. c.usage:gsub("|", "/") .. " `w- " .. c.desc:gsub("|", "/") .. "|"
        end
    end
    lines[#lines + 1] = "end_dialog|shifthelp|Close||"
    pcall(Client.ShowDialog, table.concat(lines, "\n"))
end)
registerCommand("imgui",     "/imgui",       "Open or close the full panel window.", function() showWindow(not cfg.ShowWindow); notify((cfg.ShowWindow and "Enabled" or "Disabled") .. " Panel Window") end)
registerCommand("modfly",    "/modfly",      "Toggle Ghost Fly (Modfly equivalent).", toggleCommand("GhostFly", "Ghost Fly"))
registerCommand("antipickup","/antipickup",  "Toggle Anti-Pickup.", toggleCommand("AntiPickup", "Anti-Pickup"))
registerCommand("hidespammer","/hidespammer","Toggle the console message filter.", toggleCommand("MessageFilter", "Message filter"))
registerCommand("autopull", "/autopull [on|off]", "Open the Auto Pull menu (or switch Auto Pull on/off).", function(a)
    a = trim(a):lower()
    if a == "on" or a == "off" then AP.setCfg("AutoPull", a == "on"); notify((a == "on" and "Enabled" or "Disabled") .. " Auto Pull")
    else MENU.page("autopull") end
end)
registerCommand("pullmin", "/pullmin <50dl|2bgl|1500wl|off>", "Only auto-pull players holding at least this much.", function(a)
    if trim(a) == "" then say("Auto Pull minimum balance: " .. AP.fmtMin() .. ". Use /pullmin 50dl, 2bgl, 1500wl or off."); return end
    local wl = AP.parseAmount(a)
    if not wl then say("`4Use /pullmin 50dl, /pullmin 2bgl, /pullmin 1500wl or /pullmin off."); return end
    AP.setCfg("PullMinWL", wl)
    notify(wl == 0 and "Auto Pull minimum balance: off" or ("Auto Pull minimum balance: " .. BK.fmtValue(wl)))
end)
registerCommand("pullunknown", "/pullunknown", "Toggle: pull players whose balance cannot be read.", function()
    AP.setCfg("PullUnknown", not cfg.PullUnknown); notify((cfg.PullUnknown and "Enabled" or "Disabled") .. " pulling players whose balance can't be read")
end)
registerCommand("apbladd", "/apbladd <name|uid>", "Never auto-pull this player.", function(a)
    local ok, m = AP.edit("add", a); if ok then notify(m) else say("`4" .. m) end end)
registerCommand("apblremove", "/apblremove <name|uid>", "Auto-pull this player again.", function(a)
    local ok, m = AP.edit("remove", a); if ok then notify(m) else say("`4" .. m) end end)
registerCommand("apbllist", "/apbllist", "Show the Auto Pull blacklist.", function() say(AP.listText()) end)
registerCommand("apblacklist", "/apblacklist add|remove|list <name|uid>", "Manage the Auto Pull blacklist.", function(args)
    local action, rest = trim(args):match("^(%a+)%s*(.*)$")
    if action == "list" then say(AP.listText()); return end
    if action == "add" or action == "remove" then local ok, m = AP.edit(action, rest); if ok then notify(m) else say("`4" .. m) end; return end
    say("`4Usage: /apblacklist add|remove|list <name|uid>") end)
registerCommand("smodal",    "/smodal",      "Wrench a player to see their balance (toggle).", function()
    S.smodal = not S.smodal; notify("Wrench balance viewer: " .. (S.smodal and "`2ON" or "`4OFF")) end)
registerCommand("modal",     "/modal",       "Show your lock and gem totals.", function() overlay(balanceSummary()) end)
registerCommand("showbal",   "/showbal",     "Alias of /modal.", function() overlay(balanceSummary()) end)
registerCommand("calc",      "/calc <expr>", "Calculate: + - * / % and parentheses.", function(args)
    local ok, res = runCalc(args)
    say(ok and ("`0Calc: `2" .. res) or ("`4" .. res)) end)
registerCommand("item",      "/item <name|id>", "Look up an item in the database.", function(args)
    searchItems(args); say(S.itemResults) end)
registerCommand("dw",  "/dw <qty>",  "Drop World Locks.",     function(a) dropLock(lockByKey("wl"), a) end)
registerCommand("dd",  "/dd <qty>",  "Drop Diamond Locks.",   function(a) dropLock(lockByKey("dl"), a) end)
registerCommand("db",  "/db <qty>",  "Drop Blue Gem Locks.",  function(a) dropLock(lockByKey("bgl"), a) end)
registerCommand("dbl", "/dbl <qty>", "Drop Black Gem Locks.", function(a) dropLock(lockByKey("blk"), a) end)
registerCommand("dmode","/dmode",    "Toggle Donate Mode (wrench a Donation Box to set it).", function()
    Config.set("DonateMode", not cfg.DonateMode)
    if not cfg.DonateMode then S.donateX, S.donateY = 0, 0 end
    notify("Donate Mode " .. (cfg.DonateMode and "`2ON" or "`4OFF")) end)
registerCommand("pw",  "/pw <qty>",  "Donate World Locks.",     function(a) donate(lockByKey("wl"), a) end)
registerCommand("pd",  "/pd <qty>",  "Donate Diamond Locks.",   function(a) donate(lockByKey("dl"), a) end)
registerCommand("pb",  "/pb <qty>",  "Donate Blue Gem Locks.",  function(a) donate(lockByKey("bgl"), a) end)
registerCommand("pbl", "/pbl <qty>", "Donate Black Gem Locks.", function(a) donate(lockByKey("blk"), a) end)
registerCommand("pall","/pall",      "Donate all locks.",       donateAll)
registerCommand("takeall","/takeall","Withdraw everything from the Donation Box.", takeAllDonations)
registerCommand("tw",  "/tw <qty>",  "Add World Locks to trade.",     function(a) tradeAdd(lockByKey("wl"), a) end)
registerCommand("td",  "/td <qty>",  "Add Diamond Locks to trade.",   function(a) tradeAdd(lockByKey("dl"), a) end)
registerCommand("tb",  "/tb <qty>",  "Add Blue Gem Locks to trade.",  function(a) tradeAdd(lockByKey("bgl"), a) end)
registerCommand("tbl", "/tbl <qty>", "Add Black Gem Locks to trade.", function(a) tradeAdd(lockByKey("blk"), a) end)
registerCommand("tall","/tall",      "Add all locks to trade.",       tradeAll)
registerCommand("tclear","/tclear",  "Clear locks from the trade window.", tradeClear)
registerCommand("wrp", "/wrp", "Wrench mode: Pull.",  function() Config.set("WrenchMode", cfg.WrenchMode == 1 and 0 or 1); notify((cfg.WrenchMode == 1 and "Enabled " or "Disabled ") .. "Pull Mode") end)
registerCommand("wrk", "/wrk", "Wrench mode: Kick.",  function() Config.set("WrenchMode", cfg.WrenchMode == 2 and 0 or 2); notify((cfg.WrenchMode == 2 and "Enabled " or "Disabled ") .. "Kick Mode") end)
registerCommand("wrb", "/wrb", "Wrench mode: Ban.",   function() Config.set("WrenchMode", cfg.WrenchMode == 3 and 0 or 3); notify((cfg.WrenchMode == 3 and "Enabled " or "Disabled ") .. "Ban Mode") end)
registerCommand("wrt", "/wrt", "Wrench mode: Trade.", function() Config.set("WrenchMode", cfg.WrenchMode == 4 and 0 or 4); notify((cfg.WrenchMode == 4 and "Enabled " or "Disabled ") .. "Trade Mode") end)
registerCommand("bodywrench", "/bodywrench", "Toggle Body Wrench (touch a player's body with the Wrench selected).", function()
    Config.set("BodyWrench", not cfg.BodyWrench); notify((cfg.BodyWrench and "Enabled " or "Disabled ") .. "Body Wrench") end)
registerCommand("autocv", "/autocv", "Toggle Auto CV (convert 100 WL/DL/BGL right after collecting them).", function()
    Config.set("AutoCVLocks", not cfg.AutoCVLocks); notify((cfg.AutoCVLocks and "Enabled " or "Disabled ") .. "Auto CV") end)
for _, t in ipairs({ { "buydl", 1 }, { "buybgl", 2 }, { "cvdl", 3 }, { "buychamp", 4 }, { "buychampbg", 5 }, { "buychampbulk", 6 } }) do
    registerCommand(t[1], "/" .. t[1], "Telephone: " .. TELE_LABELS[t[2] + 1] .. " (toggle).", function()
        TEL.set(cfg.TeleMode == t[2] and 0 or t[2]) end)
end
registerCommand("telemenu", "/telemenu", "Open the Telephone menu.", function() MENU.page("telephone") end)
registerCommand("telefind", "/telefind", "Show the nearest Telephone within 3 tiles.", function()
    local x, y = TEL.find()
    if x then notify(string.format("Telephone found at (%d, %d)", x, y)) else notify("`4No Telephone within 3 tiles.") end end)
local ZM = { orig = {}, MIN = 0.01, MAX = 10 }
function ZM.cam() local ok, c = pcall(Client.GetCamera); if ok and type(c) == "table" then return tonumber(c.scaleX), tonumber(c.scaleY) end end
function ZM.scaleOf(name)
    local ok, e = pcall(Entities.Get, name)
    if ok and type(e) == "table" and type(e.scale2d) == "table" then return tonumber(e.scale2d.x), tonumber(e.scale2d.y) end
end
function ZM.fmt(v) return v and string.format("%.2f", v) or "?" end
function ZM.restoreAll() for name, o in pairs(ZM.orig) do pcall(Entities.Set, name, "scale2d", o[1], o[2]) end ZM.orig = {} end
registerCommand("zoomprobe", "/zoomprobe [text]", "List GUI entity names (filtered by text) and show the camera scale. Experimental.", function(a)
    if type(Entities) ~= "table" then say("Entities API is not available here."); return end
    local ok, names = pcall(Entities.List)
    if not ok or type(names) ~= "table" then say("Entities.List failed."); return end
    local words = trim(a) ~= "" and { trim(a):lower() } or { "world", "game", "camera", "zoom", "view", "scene", "map", "stage", "layer", "root" }
    local hits = {}
    for _, nm in ipairs(names) do
        local low = tostring(nm):lower()
        for _, w in ipairs(words) do if low:find(w, 1, true) then hits[#hits + 1] = nm; break end end
    end
    local sx, sy = ZM.cam()
    say(("%d entities, %d match. Camera scale now %s x %s."):format(#names, #hits, ZM.fmt(sx), ZM.fmt(sy)))
    for i = 1, math.min(#hits, 25) do say("  " .. tostring(hits[i])) end
    if #hits > 25 then say("  ... " .. (#hits - 25) .. " more: narrow it with /zoomprobe <text>") end
    addLog("Commands", "zoomprobe listed " .. #names .. " entities")
end)
registerCommand("zoomentity", "/zoomentity <name>", "Choose the GUI entity /zoom scales. Experimental.", function(a)
    a = trim(a)
    if a == "" then say("Zoom entity: " .. (cfg.ZoomEntity ~= "" and cfg.ZoomEntity or "(none, run /zoomprobe first)")); return end
    if type(Entities) ~= "table" or not ZM.scaleOf(a) then say("No scalable entity named '" .. a .. "'. Use /zoomprobe to find names."); return end
    Config.set("ZoomEntity", a); say("Zoom entity set to " .. a .. ".")
end)
registerCommand("zoom", "/zoom <0.01-10 | reset>", "Scale the chosen entity and report whether the camera really changed. Experimental.", function(a)
    a = trim(a):lower()
    local name = cfg.ZoomEntity
    if type(Entities) ~= "table" then say("Entities API is not available here."); return end
    if name == "" then say("Pick an entity first: /zoomprobe, then /zoomentity <name>."); return end
    local ox, oy = ZM.scaleOf(name)
    if not ox then say("Entity '" .. name .. "' was not found (the screen may have changed)."); return end
    local sx, sy
    if a == "reset" then
        local o = ZM.orig[name]
        if not o then say("Nothing to reset: " .. name .. " is unchanged."); return end
        sx, sy = o[1], o[2]; ZM.orig[name] = nil
    else
        local s = tonumber(a)
        if not s or s ~= s or s < ZM.MIN or s > ZM.MAX then say(("Use a number from %s to %s, or 'reset'."):format(ZM.MIN, ZM.MAX)); return end
        ZM.orig[name] = ZM.orig[name] or { ox, oy }
        sx, sy = s, s
    end
    local cb = ZM.cam()
    if not Entities.Set(name, "scale2d", sx, sy) then say("The game refused the change."); return end
    queueJob(500, function()
        local ca = ZM.cam()
        local ex = ZM.scaleOf(name)
        say(("%s scale %s -> %s. Camera scale %s -> %s."):format(name, ZM.fmt(ox), ZM.fmt(ex), ZM.fmt(cb), ZM.fmt(ca)))
        if cb and ca and math.abs(ca - cb) < 1e-6 and a ~= "reset" then
            say("The camera scale did NOT change, so this entity does not control zoom. Try another from /zoomprobe.")
        end
    end)
end)
local SPD = { mult = 1, orig = nil, base = nil, target = nil, lastTick = 0, MAX = 10000 }
function SPD.state()
    local ok, st = pcall(Client.GetLocalState)
    if ok and type(st) == "table" and tonumber(st.acceleration) then return st end
end
function SPD.apply()
    local st = SPD.state()
    if not st then return false end
    local cur = tonumber(st.acceleration)
    if SPD.target and math.abs(cur - SPD.target) < 1e-6 then cur = SPD.base end
    if not SPD.orig then SPD.orig = cur end
    SPD.base = cur
    SPD.target = (SPD.mult == 1) and cur or math.min(SPD.MAX, cur * SPD.mult)
    local ok, queued = pcall(Client.SetLocalState, { acceleration = SPD.target })
    return ok and queued == true
end
function SPD.tick()
    if SPD.mult == 1 or Script.GetTime() - SPD.lastTick < 1000 then return end
    SPD.lastTick = Script.GetTime()
    local st = SPD.state()
    if st and SPD.target and math.abs(tonumber(st.acceleration) - SPD.target) > 1e-6 then SPD.apply() end
end
function SPD.restore()
    if SPD.orig then pcall(Client.SetLocalState, { acceleration = SPD.orig }) end
    SPD.mult, SPD.target = 1, nil
end
registerCommand("speed", "/speed [1-10|off]", "Move faster (multiplies your acceleration). /speed alone toggles x2.", function(a)
    a = trim(a):lower()
    local m
    if a == "" then m = (SPD.mult > 1) and 1 or 2
    elseif a == "off" or a == "reset" then m = 1
    else m = tonumber(a) end
    if not m or m ~= m or m < 1 or m > 10 then say("`4Use /speed 1 to 10, or /speed off."); return end
    local before = SPD.state()
    if not before then say("`4Cannot read your movement state (no avatar yet)."); return end
    SPD.mult = m
    if not SPD.apply() then say("`4The game did not accept the speed change."); SPD.mult = 1; return end
    queueJob(600, function()
        local st = SPD.state()
        local was, now = tonumber(before.acceleration), st and tonumber(st.acceleration)
        if m == 1 then notify("Speed back to normal")
        elseif now and math.abs(now - SPD.target) < 1e-6 then notify(("Speed x%s (acceleration %s -> %s)"):format(m, was, now))
        else SPD.mult, SPD.target = 1, nil; say("`4The game ignored the speed change (acceleration is still " .. tostring(now) .. "). Speed left at normal.") end
    end)
end)
registerCommand("posautopull", "/posautopull", "Set the first free Auto Pull slot to your tile.", function()
    local x, y = tilePosAny()
    if not x then notify("`4You are not in a world."); return end
    for i = 1, 5 do
        if cfg["Pull" .. i .. "X"] == 0 then
            Config.set("Pull" .. i .. "X", x); Config.set("Pull" .. i .. "Y", y)
            notify(string.format("Auto Pull slot %d set to (%d, %d)", i, x, y)); return
        end
    end
    notify("`4All 5 Auto Pull slots are in use.") end)
registerCommand("clearposautopull", "/clearposautopull", "Clear all Auto Pull slots.", function()
    for i = 1, 5 do Config.set("Pull" .. i .. "X", 0); Config.set("Pull" .. i .. "Y", 0) end
    notify("Auto Pull slots cleared.") end)
registerCommand("skin", "/skin <preset|r g b>", "Change skin color.", function(args)
    local name = trim(args):lower()
    for _, p in ipairs(SKIN_PRESETS) do
        if p[1]:lower() == name then setSkin(p[2], p[3], p[4]); return end
    end
    local r, g, b = args:match("(%d+)%s+(%d+)%s+(%d+)")
    if r then setSkin(math.min(255, tonumber(r)), math.min(255, tonumber(g)), math.min(255, tonumber(b)))
    else say("`4Usage: /skin black|white|red|... or /skin <r> <g> <b>") end end)
registerCommand("casino", "/casino <reme|qeme|leme|lemes|ceme|lewa|all|off>", "Select the casino spin reader mode.", function(a)
    local map = { off = 0, reme = 1, qeme = 2, leme = 3, lemes = 4, ceme = 5, lewa = 6, all = 7 }
    local m = map[trim(a):lower()]
    if m == nil then say("`4Usage: /casino reme|qeme|leme|lemes|ceme|lewa|all|off"); return end
    Config.set("CasinoMode", m); notify(m == 0 and "Disabled Casino Mode" or ("Enabled " .. CASINO_MODES[m + 1] .. " Mode")) end)
for key, mode in pairs({ reme = 1, qeme = 2, leme = 3, lemes = 4, ceme = 5, lewa = 6 }) do
    registerCommand(key, "/" .. key, "Toggle the " .. CASINO_MODES[mode + 1] .. " spin reader.", function()
        Config.set("CasinoMode", cfg.CasinoMode == mode and 0 or mode)
        notify(cfg.CasinoMode == 0 and "Disabled Casino Mode" or ("Enabled " .. CASINO_MODES[cfg.CasinoMode + 1] .. " Mode")) end)
end
registerCommand("slogs", "/slogs", "Show the casino/spin log in the console.", function()
    for i, e in ipairs(LOGS.Casino) do if i > 10 then break end say(e.msg) end end)
registerCommand("spam", "/spam", "Toggle Auto-Spam.", function() setSpam(not cfg.SpamEnabled) end)
registerCommand("addspam", "/addspam <text>", "Add an Auto-Spam message.", function(a)
    a = trim((a:gsub("|", " ")))
    if a == "" then say("`4Usage: /addspam <text>"); return end
    local l = spamList(); l[#l + 1] = a; setSpamList(l); notify("Spam message #" .. #l .. " added.") end)
registerCommand("removespam", "/removespam", "Remove the last Auto-Spam message.", function()
    local l = spamList(); table.remove(l); setSpamList(l); notify("Last spam message removed.") end)
registerCommand("spamtext", "/spamtext <#> <text>", "Edit an Auto-Spam message.", function(a)
    local n, t = a:match("^(%d+)%s+(.+)$")
    local l = spamList(); n = tonumber(n)
    if not n or not l[n] then say("`4Usage: /spamtext <#> <text>"); return end
    l[n] = trim((t:gsub("|", " "))); setSpamList(l); notify("Spam message #" .. n .. " updated.") end)
registerCommand("sbui", "/sbui", "Open Auto SB.", function() SHIFTSB.open() end)
registerCommand("sbstart", "/sbstart", "Start Super Broadcast.", function() SHIFTSB.start() end)
registerCommand("sbcopy", "/sbcopy", "Toggle copying a wrenched sign into the SB message.", function() SHIFTSB.copy() end)
registerCommand("sbstop", "/sbstop", "Stop Super Broadcast.", function() SHIFTSB.stop() end)
registerCommand("sbreset", "/sbreset", "Reset the SB counter.", function() SHIFTSB.reset() end)
registerCommand("sdbstart", "/sdbstart [reset]", "Start Super Duper Broadcast.", function(a) startSDB(trim(a) == "reset") end)
registerCommand("sdbstop", "/sdbstop", "Stop Super Duper Broadcast.", stopSDB)
registerCommand("sdbreset", "/sdbreset", "Reset the SDB counter.", resetSDB)
registerCommand("antidc", "/antidc", "Toggle anti-disconnect (keeps you from idling out).", function()
    Config.set("AntiDC", not cfg.AntiDC); notify("Anti-DC: " .. (cfg.AntiDC and "`2ON" or "`4OFF")) end)
registerCommand("afk", "/afk", "Toggle AFK status.", function() setAfk(S.afkSince == 0) end)
registerCommand("shiftunload", "/shiftunload", "Stop all Shift Proxy features and remove its hooks.", function()
    S.unloaded = true end)

MENU.cur = nil
MENU.BANNER = "interface/large/ShiftProxyBanner.rttex"
local function nz(v) if v == nil then return nil end return v and true or false end
local function T(label, cmd, get, cfgKey) return { kind = "toggle", label = label, cmd = cmd, get = get, cfgKey = cfgKey } end
local function Bt(label, cmd, amt, icon) return { kind = "button", label = label, cmd = cmd, amt = amt, icon = icon } end
local ICON = { autopull = 32, telephone = 3898, general = 4758, wrench = 32, casino = 758, spam = 2480, afk = 1436, btk = 340, locks = 7188, auto = 7068, settings = 5770, main = 5770 }
local function Pg(label, id) return { kind = "page", label = label, id = id, icon = ICON[id] } end
local function safeGet(f) return function() local ok, v = pcall(f); if ok then return nz(v) end return nil end end
MENU.defs = {
    main = { title = "Proxy Menu", items = function() return {
        Pg("General", "general"), Pg("Wrench", "wrench"), Pg("Telephone", "telephone"), Pg("Auto Pull", "autopull"), Pg("Casino", "casino"), Pg("Spam & Broadcast", "spam"),
        Pg("AFK & Anti-DC", "afk"), Pg("BTK / BJ Host", "btk"), Pg("Locks & Drop", "locks"), Pg("Automation", "auto"),
        Pg("Settings", "settings"), Bt("Open ImGui panel", "imgui", nil, 1164), Bt("Command list", "shifthelp", nil, 6128),
    } end },
    general = { title = "General", items = function() return {
        T("Faster movement (/speed)", "speed", safeGet(function() return SPD.mult > 1 end)),
        T("Mod Zoom (/modzoom)", "modzoom", safeGet(function() return SHIFTX.zoom end)),
        T("On-Tile Gem Numbers (/gemtile)", "gemtile", safeGet(function() return cfg.GemTileOverlay end)),
        T("Fast Display Box (/fastdisp)", "fastdisp", safeGet(function() return cfg.FastDisp end)),
        T("Tap Teleport (/pf)", "pf", safeGet(function() return PF end)),
        T("Live XY Readout (/xy)", "xy", safeGet(function() return S.showXY end)),
        T("Anti-Pickup", "antipickup", safeGet(function() return cfg.AntiPickup end)),
        T("Modfly / Ghost Fly", "modfly", safeGet(function() return cfg.GhostFly end)),
        T("Hide spam messages", "hidespammer", safeGet(function() return cfg.MessageFilter end)),
        T("Fast drop", "fastdrop", safeGet(function() return cfg.FastDrop end)),
        T("Fast trash", "fasttrash", safeGet(function() return cfg.FastTrash end)),
        T("Auto Pull", "autopull", safeGet(function() return cfg.AutoPull end)),
        T("Balance viewer (/smodal)", "smodal", safeGet(function() return S.smodal end)),
        T("Donate mode", "dmode", safeGet(function() return cfg.DonateMode end)),
        Bt("Show my balance", "modal", nil, 242),
    } end },
    wrench = { title = "Wrench", items = function() return {
        T("Wrench = Pull", "wrp", safeGet(function() return cfg.WrenchMode == 1 end)),
        T("Wrench = Kick", "wrk", safeGet(function() return cfg.WrenchMode == 2 end)),
        T("Wrench = World Ban", "wrb", safeGet(function() return cfg.WrenchMode == 3 end)),
        T("Wrench = Trade", "wrt", safeGet(function() return cfg.WrenchMode == 4 end)),
        T("Body Wrench (touch a player)", "bodywrench", safeGet(function() return cfg.BodyWrench end)),
        T("Balance viewer (/smodal)", "smodal", safeGet(function() return S.smodal end)),
    } end },
    telephone = { title = "Telephone", items = function() return {
        T("Buy Diamond Lock", "buydl", safeGet(function() return cfg.TeleMode == 1 end)),
        T("Buy Blue Gem Lock", "buybgl", safeGet(function() return cfg.TeleMode == 2 end)),
        T("Convert DL to BGL", "cvdl", safeGet(function() return cfg.TeleMode == 3 end)),
        T("Buy Champagne", "buychamp", safeGet(function() return cfg.TeleMode == 4 end)),
        T("Buy Champagne (Black Gems)", "buychampbg", safeGet(function() return cfg.TeleMode == 5 end)),
        T("Buy Champagne (Bulk)", "buychampbulk", safeGet(function() return cfg.TeleMode == 6 end)),
        T("Auto CV all locks", "autocv", safeGet(function() return cfg.AutoCVLocks end)),
        Bt("Convert locks now (/cv)", "cv", nil, 7188),
        Bt("Find nearby Telephone", "telefind", nil, 3898),
    } end },
    casino = { title = "Casino", items = function() return {
        T("Reme", "reme", safeGet(function() return cfg.CasinoMode == 1 end)),
        T("Qeme", "qeme", safeGet(function() return cfg.CasinoMode == 2 end)),
        T("Leme", "leme", safeGet(function() return cfg.CasinoMode == 3 end)),
        T("Leme S", "lemes", safeGet(function() return cfg.CasinoMode == 4 end)),
        T("Ceme", "ceme", safeGet(function() return cfg.CasinoMode == 5 end)),
        T("Lewa", "lewa", safeGet(function() return cfg.CasinoMode == 6 end)),
        Bt("Show spin log", "slogs", nil, 758),
    } end },
    spam = { title = "Spam & Broadcast", items = function() return {
        T("Auto-Spam", "spam", safeGet(function() return cfg.SpamEnabled end)),
        Bt("Open Auto SB", "sbui", nil, 2480), Bt("Start Super Broadcast", "sbstart", nil, 2480), Bt("Stop Super Broadcast", "sbstop", nil, 2480),
        Bt("Start Super Duper Broadcast", "sdbstart", nil, 2480), Bt("Stop Super Duper Broadcast", "sdbstop", nil, 2480), Bt("Reset SDB count", "sdbreset", nil, 2480),
    } end },
    afk = { title = "AFK & Anti-DC", items = function() return {
        T("AFK", "afk", safeGet(MENU.afk)),
        T("Anti-disconnect", "antidc", safeGet(function() return cfg.AntiDC end)),
    } end },
    btk = { title = "BTK / BJ Host", items = function() return {
        { kind = "text", text = function()
            return "`9" .. BK.bjStatusText() .. "   `9Auto`0: " .. (S.btk.auto.on and ("`2" .. S.btk.auto.phase) or "`4OFF")
        end },
        T("AUTO HOST (no pulling)", "btkauto", safeGet(function() return S.btk.auto.on and not S.btk.auto.pull end)),
        T("FULL AUTO HOST (pulls players)", "btkautofull", safeGet(function() return S.btk.auto.on and S.btk.auto.pull end)),
        T("On-Tile Gem Numbers", "gemtile", safeGet(function() return cfg.GemTileOverlay end)),
        T("Gem Pop (chat/bubble)", "gempop", safeGet(function() return cfg.GemPop end)),
        Bt("Switch BTK / BJ", "btk", nil, 340), Bt("Take bets", "btkbet", nil, 242),
        Bt("Chandeliers / Next", "btkchand", nil, 340), Bt("BJ: GO (break)", "bjgo", nil, 340), Bt("BJ: STOP (stand)", "bjstop", nil, 340),
        Bt("Check gems", "btkgems", nil, 112), Bt("Drop prize & reset", "btkdrop", nil, 11550),
        Bt("Reset round", "btkreset", nil, 32), Bt("Buy 250 Chands (SHOPY)", "buychand", nil, 340),
        Bt("GUIDED SETUP (punch tiles)", "btksetup", nil, 340), Bt("Setup: next / skip", "btknext", nil, 340), Bt("Setup: cancel", "btkcancel", nil, 340),
        Bt("Set host center", "btkcenter", nil, 340), Bt("Set P1 pull spot", "btkspot1", nil, 32), Bt("Set P2 pull spot", "btkspot2", nil, 32),
        Bt("Add bet tile P1", "btkposbet1", nil, 242), Bt("Add bet tile P2", "btkposbet2", nil, 242),
        Bt("Add break tile P1", "btkposbreak1", nil, 340), Bt("Add break tile P2", "btkposbreak2", nil, 340),
        Bt("Add tax tile", "btkpostax", nil, 1452), Bt("BTK Commands", "btkhelp", nil, 6128),
    } end },
    locks = { title = "Locks & Drop", items = function() return {
        T("Auto CV all locks", "autocv", safeGet(function() return cfg.AutoCVLocks end)),
        { kind = "input" },
        Bt("Drop World Locks", "dw", true, 242), Bt("Drop Diamond Locks", "dd", true, 1796), Bt("Drop Blue Gem Locks", "db", true, 7188),
        Bt("Drop Black Gem Locks", "dbl", true, 11550), Bt("Drop ALL locks", "daw", nil, 7188),
        Bt("Deposit BGL (amount)", "depo", true, 7188), Bt("Withdraw BGL (amount)", "with", true, 7188),
        Bt("Convert locks now (/cv)", "cv", nil, 7188),
        Bt("Black GL -> Blue GL", "blue", nil, 7188), Bt("Blue GL -> Black GL", "black", nil, 11550),
    } end },
    autopull = { title = "Auto Pull", items = function() return {
        { kind = "text", text = function() return "`9Minimum balance`0: " .. AP.fmtMin() .. "   `9Blacklisted`0: " .. AP.count() end },
        T("Auto Pull", nil, safeGet(function() return cfg.AutoPull end), "AutoPull"),
        T("Pull if the balance can't be read", nil, safeGet(function() return cfg.PullUnknown end), "PullUnknown"),
        { kind = "input" },
        Bt("Set minimum balance (50dl, 2bgl, off)", "pullmin", true, 1796),
        Bt("Blacklist: add a name or user ID", "apbladd", true, 32),
        Bt("Blacklist: remove a name or user ID", "apblremove", true, 32),
        Bt("Show the blacklist", "apbllist", nil, 32),
        Bt("Pull tile = where I stand", "posautopull", nil, 32),
        Bt("Clear all pull tiles", "clearposautopull", nil, 32),
    } end },
    auto = { title = "Automation", items = function() return MENU.autoItems() end },
    settings = { title = "Settings", items = function() return {} end },
}
function MENU.run(cmd, arg) local fn = commands[cmd]; if fn then local ok, e = pcall(fn, arg or ""); if not ok then addLog("Errors", "Menu /" .. cmd .. ": " .. tostring(e)) end end end
function MENU.page(id)
    local def = MENU.defs[id] or MENU.defs.main
    id = MENU.defs[id] and id or "main"
    local items = def.items()
    local lines = { "set_default_color|`o", "add_label_with_icon|big|`4Shift `w" .. def.title .. "|left|" .. (ICON[id] or 32) .. "|", "add_spacer|small|" }
    if id == "main" then
        lines[#lines + 1] = "add_image_button|banner_img|" .. MENU.BANNER .. "|banner_img|400|160|"
        local me = localPlayer()
        lines[#lines + 1] = "add_textbox|`9Player `0: " .. cleanName(me and me.name or "Unknown") .. "|left|"
        lines[#lines + 1] = "add_spacer|small|"
    end
    local shown, n, inIcons = {}, 0, false
    local function endIcons() if inIcons then lines[#lines + 1] = "add_button_with_icon||END_LIST|noflags|0||"; inIcons = false end end
    for _, it in ipairs(items) do
        if it.kind ~= "button" and it.kind ~= "page" then endIcons() end
        if (it.kind == "button" or it.kind == "page") and not it.icon then endIcons() end
        if it.kind == "toggle" then
            local v = it.get()
            if v ~= nil and (it.cmd == nil or commands[it.cmd]) then
                n = n + 1; it.key = "cb" .. n; shown[#shown + 1] = it
                lines[#lines + 1] = "add_checkbox|" .. it.key .. "|`w" .. it.label .. "|" .. (v and "1" or "0") .. "|"
            end
        elseif it.kind == "button" then
            if commands[it.cmd] then
                n = n + 1; it.key = "bt" .. n; shown[#shown + 1] = it
                if it.icon then lines[#lines + 1] = "add_button_with_icon|" .. it.key .. "|`c" .. it.label .. "|staticYellowFrame|" .. it.icon .. "||"; inIcons = true
                else lines[#lines + 1] = "add_button|" .. it.key .. "|`c" .. it.label .. "|noflags|0|0|" end
            end
        elseif it.kind == "page" then
            n = n + 1; it.key = "pg_" .. it.id; shown[#shown + 1] = it
            if it.icon then lines[#lines + 1] = "add_button_with_icon|" .. it.key .. "|`w" .. it.label .. "|staticYellowFrame|" .. it.icon .. "||"; inIcons = true
            else lines[#lines + 1] = "add_button|" .. it.key .. "|`w" .. it.label .. "|noflags|0|0|" end
        elseif it.kind == "text" then
            lines[#lines + 1] = "add_textbox|" .. it.text() .. "|left|"
        elseif it.kind == "input" then
            lines[#lines + 1] = "add_text_input|amt|`wAmount||8|"
            shown[#shown + 1] = it
        end
    end
    endIcons()
    if #shown == 0 then lines[#lines + 1] = "add_textbox|`wNothing available here in this edition.|left|" end
    if id ~= "main" then lines[#lines + 1] = "add_button|pg_main|`wBack|noflags|0|0|" end
    lines[#lines + 1] = "add_quick_exit|"
    lines[#lines + 1] = "end_dialog|shift_" .. id .. "|Close|Apply|"
    MENU.cur = { id = id, items = shown }
    MENU.display(table.concat(lines, "\n"))
end
function MENU.handle(text)
    local id = tostring(text):match("dialog_name|shift_(%w+)")
    if not id then return false end
    local f = {}
    for k, v in tostring(text):gmatch("([%w_]+)|([^\n|]*)") do f[k] = v end
    local cur = MENU.cur
    if not cur or cur.id ~= id then return true end
    local btn = f.buttonClicked or ""
    for _, it in ipairs(cur.items) do
        if it.kind == "toggle" and f[it.key] ~= nil then
            local want, have = f[it.key] == "1", it.get() == true
            if want ~= have then
                if it.cmd then MENU.run(it.cmd)
                elseif it.cfgKey then Config.set(it.cfgKey, want); notify((want and "Enabled " or "Disabled ") .. it.label) end
            end
        end
    end
    if btn:sub(1, 3) == "pg_" then MENU.later(150, function() MENU.page(btn:sub(4)) end); return true end
    for _, it in ipairs(cur.items) do
        if it.kind == "button" and it.key == btn then MENU.run(it.cmd, it.amt and (f.amt or "") or ""); break end
    end
    return true
end
MENU.afk = function() return false end
MENU.autoItems = function() return {} end

MENU.display = function(text) pcall(Client.ShowDialog, text) end
MENU.later = queueJob
MENU.afk = function() return S.afkSince ~= 0 end
MENU.autoItems = function() return {
    T("Auto Fish", "autofish", safeGet(function() return S.fish.enabled end)),
} end

local WR = {
    DEDUPE   = 600,
    ITEM     = 32,
    REACH_SQ = 1280,
    seen     = { packet = {}, body = {} },
}

function WR.seenRecently(source, netid)
    local t = WR.seen[source][netid]
    return t ~= nil and (Script.GetTime() - t) < WR.DEDUPE
end

function WR.handle(netid, source)
    netid = tonumber(netid)
    if not netid then return false end
    local me = localPlayer()
    local myId = me and tonumber(me.netid)
    if myId and netid == myId then return false end
    if S.smodal then
        local function viewInv() sendDialogReturn("dialog_name|popup\nnetID|" .. netid .. "|\nbuttonClicked|viewinv") end
        if cfg.WrenchMode == 0 then viewInv(); WR.seen[source][netid] = Script.GetTime(); return true end
        queueJob(250, viewInv)
    end
    if cfg.WrenchMode ~= 0 and runWrench(netid) then
        WR.seen[source][netid] = Script.GetTime()
        return true
    end
    return false
end

function WR.wanted() return cfg.WrenchMode ~= 0 or S.smodal end

function WR.selected()
    local ok, info = pcall(GetPlayerInfo)
    return ok and type(info) == "table" and type(info.backpack) == "table" and tonumber(info.backpack.selected) == WR.ITEM
end

function WR.target(x, y)
    if not x or not y then return nil end
    local me = localPlayer()
    local myId = me and tonumber(me.netid)
    if not myId then return nil end
    local ok, list = pcall(Client.GetPlayers)
    if not ok or type(list) ~= "table" then return nil end
    local best, bestD
    for _, p in ipairs(list) do
        local id = type(p) == "table" and tonumber(p.netid) or nil
        local pp = type(p) == "table" and p.pos or nil
        local px, py = type(pp) == "table" and tonumber(pp.x), type(pp) == "table" and tonumber(pp.y)
        if id and px and py and id ~= myId then
            local d = (px - x) ^ 2 + (py - y) ^ 2
            if d <= WR.REACH_SQ and (not bestD or d < bestD) then best, bestD = id, d end
        end
    end
    return best
end

function WR.body(x, y)
    if not cfg.BodyWrench or not WR.wanted() or not WR.selected() then return false end
    local netid = WR.target(x, y)
    if not netid then return false end
    if WR.seenRecently("body", netid) or WR.seenRecently("packet", netid) then return true end
    return WR.handle(netid, "body")
end

WR.types = nil
local okT, tTypes = pcall(function() return Input.GetTypes() end)
if okT and type(tTypes) == "table" then WR.types = tTypes end
function WR.onInput(kind, sx, sy)
    if not cfg.BodyWrench or not WR.types or kind ~= WR.types.PointerDown then return end
    sx, sy = tonumber(sx), tonumber(sy)
    if not sx or not sy or sx ~= sx or sy ~= sy or sx == math.huge or sy == math.huge then return end
    local ok, wx, wy = pcall(Client.ScreenToWorld, sx, sy)
    if not ok or not tonumber(wx) or not tonumber(wy) then return end
    WR.body(tonumber(wx), tonumber(wy))
end

local function runCommandLine(text)
    local name, args = tostring(text or ""):match("^/?(%w+)%s*(.*)$")
    if name and commands[name:lower()] then
        local ok, err = pcall(commands[name:lower()], trim(args))
        addLog("Commands", "/" .. name:lower() .. (ok and "" or (" failed: " .. tostring(err))))
        if not ok then addLog("Errors", tostring(err)) end
        return true
    end
    return false
end

local function onSendPacket(kind, packet)
    SHIFTX.wrench(packet)
    if type(packet) ~= "string" then return false end

    local text = packet:match("^action|input\n|text|(.*)$")
    if text then
        S.chatSeen = (S.chatSeen or 0) + 1
        if text:sub(1, 1) == "/" and runCommandLine(text) then return true end
        if text:sub(1, 1) ~= "/" then
            local decorated = decorateChat(text)
            if decorated then sendChat(decorated); return true end
        end
        return false
    end

    local netid = packet:match("^action|wrench\n|netid|(%d+)")
    if netid then
        if WR.seenRecently("body", tonumber(netid)) then return true end
        if WR.handle(netid, "packet") then return true end
    end

    if packet:find("dialog_name|drop", 1, true) then
        local id, count = packet:match("item_drop|(%d+)"), packet:match("item_count|(%d+)")
        if id and count then
            local ok, info = pcall(GetItemInfo, tonumber(id))
            addLog("Inventory", "Dropped " .. count .. " " .. ((ok and info and info.name) or ("Item " .. id)))
        end
    end
    return false
end

SHIFTX = {
    zoom = false, zoomKey = "mstate", spawnSkip = 0, spawnSkipUntil = 0,
    surgLog = false, disp = nil, gemCount = true,
    DISPLAY = { [1422] = true, [2488] = true, [3794] = true },
    dispCache = {},
}

function SHIFTX.isDisplay(fg)
    fg = tonumber(fg) or 0
    if fg <= 0 then return false end
    if SHIFTX.DISPLAY[fg] then return true end
    local cached = SHIFTX.dispCache[fg]
    if cached ~= nil then return cached end
    local ok, info = pcall(GetItemInfo, fg)
    local isD = (ok and type(info) == "table" and type(info.name) == "string" and info.name:lower():find("display", 1, true) ~= nil)
    SHIFTX.dispCache[fg] = isD
    return isD
end

function SHIFTX.gems(x, y)
    if not SHIFTX.gemCount then return end
    local total = 0
    for _, o in ipairs(objectsList()) do
        if o and o.pos then
            local ox, oy = objTile(o)
            if o.id == 112 and ox == x and oy == y then total = total + (tonumber(o.amount) or 0) end
        end
    end
    if total == 0 then return end
    local key, now = x .. ":" .. y .. ":" .. total, Script.GetTime()
    if SHIFTX.gemKey == key and now - (SHIFTX.gemAt or 0) < 3000 then return end
    SHIFTX.gemKey, SHIFTX.gemAt = key, now
    queueJob(0, function() sendChat("`2" .. total .. " Gems") end)
end

DSP = { hop = true, gen = 0 }

function DSP.moveTo(px, py)
    pcall(SetLocalPos, px, py)
    local me = localPlayer()
    SendPacketRaw(false, { type = 0, netid = me and me.netid or 0, x = px, y = py, px = -1, py = -1, state = 32, extrasize = 0 })
end

function DSP.back(b)
    if b and b.x and b.y then DSP.moveTo(b.x, b.y) end
end

function DSP.wrench(x, y, mode)
    local me = localPlayer()
    if not me or not me.pos then return end
    local ax, ay = me.pos.x, me.pos.y
    if mode == 2 then ax, ay = x * 32, y * 32 end
    SendPacketRaw(false, { type = 3, value = 32, px = x, py = y, x = ax, y = ay, netid = me.netid or 0 })
end

function DSP.neighbour(x, y)
    local okw, w = pcall(GetWorld)
    if not okw or type(w) ~= "table" or not w.width then return nil end
    for _, off in ipairs({ { 0, -1 }, { -1, 0 }, { 1, 0 }, { 0, 1 } }) do
        local nx, ny = x + off[1], y + off[2]
        if nx >= 0 and ny >= 0 and nx < w.width and ny < w.height then
            local ok, t = pcall(GetTile, nx, ny)
            if ok and type(t) == "table" and ((tonumber(t.fg) or 0) == 0 or not t.collidable) then return nx, ny end
        end
    end
end

-- Take from a Display Box: real position, then tile position, then a short hop next to it (and back).
function SHIFTX.openDisplay(x, y)
    if not cfg.FastDisp then return false end
    if not x or not y or x < 0 or y < 0 then return false end
    local me = localPlayer()
    if not me or not me.pos then return false end
    local ok, t = pcall(GetTile, x, y)
    if not ok or type(t) ~= "table" or not SHIFTX.isDisplay(t.fg) then return false end
    local now = Script.GetTime()
    local d = SHIFTX.disp
    if d and d.x == x and d.y == y and now - d.at < 600 then return true end
    DSP.gen = DSP.gen + 1
    local gen = DSP.gen
    local origin = { x = me.pos.x, y = me.pos.y }
    SHIFTX.disp = { x = x, y = y, at = now, gen = gen }
    local function alive()
        local c = SHIFTX.disp
        return c ~= nil and c.gen == gen
    end
    local function stage(n)
        if not alive() then return end
        SHIFTX.disp.at = Script.GetTime()
        if n == 1 then
            DSP.wrench(x, y, 1)
            queueJob(400, function() stage(2) end)
        elseif n == 2 then
            DSP.wrench(x, y, 2)
            queueJob(400, function() stage(3) end)
        elseif n == 3 then
            local hx, hy = nil, nil
            if DSP.hop then hx, hy = DSP.neighbour(x, y) end
            if not hx then SHIFTX.disp = nil; return end
            SHIFTX.disp.back = origin
            DSP.moveTo(hx * 32, hy * 32)
            queueJob(180, function() if alive() then DSP.wrench(x, y, 1) end end)
            queueJob(700, function() stage(4) end)
        else
            local c = SHIFTX.disp
            if c and c.back then DSP.back(c.back) end
            SHIFTX.disp = nil
            addLog("General", "Display box did not answer at " .. x .. "," .. y)
        end
    end
    queueJob(0, function() stage(1) end)
    return true
end

function SHIFTX.punch(x, y)
    if not x or not y or x < 0 or y < 0 then return false end
    SHIFTX.gems(x, y)
    return SHIFTX.openDisplay(x, y)
end

-- Pick up any item dropped onto a display tile right after taking from it
function SHIFTX.collectDisplayDrop(tx, ty)
    for _, delay in ipairs({ 250, 600 }) do
        queueJob(delay, function()
            for _, o in ipairs(objectsList()) do
                if o and o.pos then
                    local ox, oy = objTile(o)
                    if ox == tx and oy == ty then
                        SendPacketRaw(false, { type = 11, value = o.oid, x = o.pos.x, y = o.pos.y })
                    end
                end
            end
        end)
    end
end

-- Auto-take ANY item from a Display Box / Block / Shelf dialog (leaves empty displays open so you can still put items in)
function SHIFTX.dialog(d)
    if SHIFTX.surgLog then
        for line in d:gmatch("[^\n]+") do LogToConsole((line:gsub("`", "'"))) end
    end
    local at = SHIFTX.disp
    if not at or Script.GetTime() - at.at > 3000 then return false end
    local lowAll = stripColor(d):lower()
    local name, cancelBtn, acceptBtn = d:match("end_dialog|([^|\n]+)|([^|\n]*)|([^|\n]*)")
    if not name then name = d:match("end_dialog|([^|\n]+)") end
    if not name then return false end

    local ex = tonumber(d:match("embed_data|tilex|(%d+)") or d:match("embed_data|x|(%d+)"))
    local ey = tonumber(d:match("embed_data|tiley|(%d+)") or d:match("embed_data|y|(%d+)"))
    local sameTile = (ex == at.x and ey == at.y)
    local looksDisp = sameTile
        or name:lower():find("display", 1, true)
        or lowAll:find("display", 1, true)
        or d:find("|1422|", 1, true) or d:find("|2488|", 1, true) or d:find("|3794|", 1, true)
    if not looksDisp then return false end
    SHIFTX.disp = nil
    if at.back then
        local back = at.back
        queueJob(500, function() DSP.back(back) end)
    end

    -- Empty display box: let normal dialog open so user can place an item inside
    if d:find("add_item_picker", 1, true)
        or lowAll:find("currently empty", 1, true)
        or lowAll:find("is empty", 1, true)
        or lowAll:find("nothing on display", 1, true)
        or lowAll:find("put something", 1, true)
        or lowAll:find("select an item", 1, true)
        or lowAll:find("what would you like to display", 1, true) then
        return false
    end

    local body = "dialog_name|" .. name .. "\n"
    local hasEmbed = false
    for k, v in d:gmatch("embed_data|([^|\n]+)|([^|\n]*)") do
        body = body .. k .. "|" .. v .. "|\n"
        hasEmbed = true
    end
    if not hasEmbed then
        body = body .. "tilex|" .. at.x .. "|\ntiley|" .. at.y .. "|\n"
    end

    local function isTakeLabel(s)
        s = stripColor(s or ""):lower()
        if s == "" then return false end
        if s:find("cancel") or s:find("close") or s:find("leave") or s:find("back") or s:find("put") or s:find("place") then
            return false
        end
        for _, w in ipairs({ "take", "remove", "retrieve", "pick", "collect", "withdraw", "grab", "get", "drop", "yes", "ok", "confirm" }) do
            if s:find(w, 1, true) then return true end
        end
        return false
    end

    -- Check both add_button and add_button_with_icon
    local button
    for id, text in d:gmatch("add_button|([^|\n]+)|([^|\n]*)|") do
        if isTakeLabel(id .. " " .. text) then button = id; break end
    end
    if not button then
        for id, text in d:gmatch("add_button_with_icon|([^|\n]+)|([^|\n]*)|") do
            if isTakeLabel(id .. " " .. text) then button = id; break end
        end
    end

    if button then
        sendDialogReturn(body .. "buttonClicked|" .. button .. "\n")
        SHIFTX.collectDisplayDrop(at.x, at.y)
        return true
    end

    -- Classic Growtopia Display Box: end_dialog|displayblock|Leave it|Remove it| (or no trailing pipe)
    if isTakeLabel(acceptBtn) then
        sendDialogReturn(body)
        SHIFTX.collectDisplayDrop(at.x, at.y)
        return true
    end

    addLog("General", "Display box dialog not auto-collected (" .. name .. "); toggle /surglog to inspect.")
    return false
end

-- Safe Mod Zoom: line-anchored replacement + re-entrancy guard prevents double OnSpawn crash
function SHIFTX.spawn(d)
    local now = Script.GetTime()
    if SHIFTX.spawnSkip > 0 and now < SHIFTX.spawnSkipUntil then
        SHIFTX.spawnSkip = SHIFTX.spawnSkip - 1
        return false
    end
    SHIFTX.spawnSkip = 0
    if not SHIFTX.zoom or not d:find("type|local", 1, true) then return false end
    local key = SHIFTX.zoomKey or "mstate"
    local padded = "\n" .. d .. "\n"
    local modPadded, replaced = padded:gsub("\n" .. key .. "|0([|\n])", "\n" .. key .. "|1%1", 1)
    if replaced == 0 then return false end
    local mod = modPadded:sub(2, -2)
    handleSpawn(d)
    SHIFTX.spawnSkip = 1
    SHIFTX.spawnSkipUntil = now + 4000
    queueJob(80, function()
        local ok = pcall(SendVariantList, { [0] = "OnSpawn", [1] = mod }, -1, 0)
        if not ok then
            SHIFTX.spawnSkip = 0
            addLog("Errors", "Mod zoom: could not re-send the spawn")
        end
    end)
    return true
end

registerCommand("gemcount", "/gemcount", "Announce the gems on a tile when you punch it.", function()
    SHIFTX.gemCount = not SHIFTX.gemCount
    notify("Gem count " .. (SHIFTX.gemCount and "`2on" or "`4off"))
end)
registerCommand("modzoom", "/modzoom [mstate|smstate]", "Unlimited unzoom (re-enter world after toggling).", function(a)
    a = trim(a):lower()
    if a == "mstate" or a == "smstate" then
        SHIFTX.zoomKey = a
        SHIFTX.zoom = true
        notify("Mod zoom `2on`o (flag: " .. a .. "), re-enter the world")
        return
    end
    SHIFTX.zoom = not SHIFTX.zoom
    notify("Mod zoom " .. (SHIFTX.zoom and "`2on" or "`4off") .. "`o (flag: " .. SHIFTX.zoomKey .. "), re-enter the world")
end)

-- Full-World A* Pathfinder (works across the entire world, not limited to 2 blocks!)
PF = false
PFX = {
    mode = "smart",
    stepDelay = 75,       -- ms per step in astar mode
    stepStride = 2,       -- max straight tiles per step in astar mode (auto-adapts to 1 if rubberbanded)
    flySpeed = 280,       -- safe speed for native FlyPath
    active = false,
    path = nil,
    idx = 1,
    nextAt = 0,
    goalX = 0, goalY = 0,
    lastSentX = nil, lastSentY = nil,
    lastSentAt = 0,
    replanCount = 0,
    epoch = 0,
}

function PFX.stop(quiet)
    local was = PFX.active
    PFX.active, PFX.path, PFX.idx = false, nil, 1
    PFX.lastSentX, PFX.lastSentY = nil, nil
    if was and not quiet then notify("Pathfind stopped") end
end

function PFX.isPassable(x, y, W, H, cache)
    if x < 0 or y < 0 or x >= W or y >= H then return false end
    local key = y * W + x
    local v = cache[key]
    if v ~= nil then return v end
    local ok, t = pcall(GetTile, x, y)
    if not ok or type(t) ~= "table" then cache[key] = false; return false end
    local fg = tonumber(t.fg) or 0
    if fg == 0 then cache[key] = true; return true end
    local col = tonumber(t.coltype)
    -- Passable if non-collidable, or platform (coltype 2), or passable (coltype 0), or one-way (coltype 6)
    local pass = (not t.collidable) or col == 0 or col == 2 or col == 6
    cache[key] = pass
    return pass
end

function PFX.computeAStar(sx, sy, gx, gy)
    local okw, w = pcall(GetWorld)
    if not okw or type(w) ~= "table" or not w.width or w.width <= 0 then return nil, "Not in a world" end
    local W, H = w.width, w.height
    gx = math.max(0, math.min(W - 1, math.floor(gx)))
    gy = math.max(0, math.min(H - 1, math.floor(gy)))
    sx = math.max(0, math.min(W - 1, math.floor(sx)))
    sy = math.max(0, math.min(H - 1, math.floor(sy)))
    if sx == gx and sy == gy then return {}, nil end

    local cache = {}
    -- If user tapped a solid block (like a floor), aim for the open tile right above/beside it
    if not PFX.isPassable(gx, gy, W, H, cache) then
        local found = false
        for _, off in ipairs({ { 0, -1 }, { -1, 0 }, { 1, 0 }, { 0, 1 }, { -1, -1 }, { 1, -1 } }) do
            if PFX.isPassable(gx + off[1], gy + off[2], W, H, cache) then
                gx, gy = gx + off[1], gy + off[2]
                found = true
                break
            end
        end
        if not found then return nil, "Target tile is blocked" end
    end
    if sx == gx and sy == gy then return {}, nil end

    -- Binary min-heap for fast A*
    local heapK, heapF, hSize = {}, {}, 0
    local function hPush(k, f)
        hSize = hSize + 1
        local i = hSize
        heapK[i], heapF[i] = k, f
        while i > 1 do
            local p = i // 2
            if heapF[p] <= heapF[i] then break end
            heapK[p], heapK[i] = heapK[i], heapK[p]
            heapF[p], heapF[i] = heapF[i], heapF[p]
            i = p
        end
    end
    local function hPop()
        local top = heapK[1]
        heapK[1], heapF[1] = heapK[hSize], heapF[hSize]
        heapK[hSize], heapF[hSize] = nil, nil
        hSize = hSize - 1
        local i = 1
        while true do
            local l, r, s = i * 2, i * 2 + 1, i
            if l <= hSize and heapF[l] < heapF[s] then s = l end
            if r <= hSize and heapF[r] < heapF[s] then s = r end
            if s == i then break end
            heapK[i], heapK[s] = heapK[s], heapK[i]
            heapF[i], heapF[s] = heapF[s], heapF[i]
            i = s
        end
        return top
    end

    local startKey = sy * W + sx
    local goalKey = gy * W + gx
    local gScore = { [startKey] = 0 }
    local cameFrom = {}
    local closed = {}
    hPush(startKey, math.abs(gx - sx) + math.abs(gy - sy))

    local dirs = {
        { 1, 0, 10 }, { -1, 0, 10 }, { 0, 1, 10 }, { 0, -1, 10 },
        { 1, 1, 14 }, { -1, 1, 14 }, { 1, -1, 14 }, { -1, -1, 14 },
    }

    local expanded = 0
    while hSize > 0 and expanded < 6500 do
        local cur = hPop()
        if cur == goalKey then
            local rev = {}
            local k = cur
            while k ~= startKey do
                rev[#rev + 1] = { x = k % W, y = k // W }
                k = cameFrom[k]
                if not k then break end
            end
            local path = {}
            for i = #rev, 1, -1 do path[#path + 1] = rev[i] end
            return path, nil
        end
        if not closed[cur] then
            closed[cur] = true
            expanded = expanded + 1
            local cx, cy = cur % W, cur // W
            local cg = gScore[cur]
            for _, d in ipairs(dirs) do
                local nx, ny = cx + d[1], cy + d[2]
                if PFX.isPassable(nx, ny, W, H, cache) then
                    -- For diagonals, require both cardinal neighbors to be open (no wall corner clipping)
                    local diagOk = true
                    if d[1] ~= 0 and d[2] ~= 0 then
                        diagOk = PFX.isPassable(cx + d[1], cy, W, H, cache) and PFX.isPassable(cx, cy + d[2], W, H, cache)
                    end
                    if diagOk then
                        local nk = ny * W + nx
                        if not closed[nk] then
                            local tg = cg + d[3]
                            if not gScore[nk] or tg < gScore[nk] then
                                gScore[nk] = tg
                                cameFrom[nk] = cur
                                local h = (math.abs(gx - nx) + math.abs(gy - ny)) * 10
                                hPush(nk, tg + h)
                            end
                        end
                    end
                end
            end
        end
    end
    return nil, "No open path found"
end

function PFX.go(x, y, announce)
    x, y = math.floor(tonumber(x) or -1), math.floor(tonumber(y) or -1)
    if x < 0 or y < 0 then return end
    local sx, sy = tilePos()
    if not sx then if announce then notify("`4Not in a world.") end return end

    if PFX.mode == "walk" then
        PFX.stop(true)
        pcall(FindPath, x, y)
        if announce then notify("Walking to (" .. x .. ", " .. y .. ")") end
        return
    elseif PFX.mode == "fly" then
        PFX.stop(true)
        pcall(FlyPath, x, y, PFX.flySpeed)
        if announce then notify("Flying to (" .. x .. ", " .. y .. ") speed " .. PFX.flySpeed) end
        return
    end

    -- Default: full-world A* pathfinding
    local path, err = PFX.computeAStar(sx, sy, x, y)
    if not path then
        if announce then notify("`4Pathfind: " .. tostring(err)) end
        return
    end
    if #path == 0 then return end
    PFX.active = true
    PFX.path = path
    PFX.idx = 1
    PFX.goalX, PFX.goalY = path[#path].x, path[#path].y
    PFX.nextAt = 0
    PFX.lastSentX, PFX.lastSentY, PFX.lastSentAt = nil, nil, 0
    PFX.replanCount = 0
    PFX.epoch = BK.epoch or 0
    if announce then notify("Pathfinding to (" .. PFX.goalX .. ", " .. PFX.goalY .. ") [" .. #path .. " tiles]") end
end

function PFX.tick(now)
    if not PFX.active then return end
    if (BK.epoch or 0) ~= PFX.epoch then PFX.stop(true); return end
    if now < PFX.nextAt then return end
    local me = localPlayer()
    if not me or not me.pos then PFX.stop(true); return end

    -- Anti-rubberband check: if server pulled us back significantly, slow down & replan cleanly
    if PFX.lastSentX and now - PFX.lastSentAt >= 200 then
        local cx, cy = math.floor(me.pos.x / 32), math.floor(me.pos.y / 32)
        local dist = math.max(math.abs(cx - PFX.lastSentX), math.abs(cy - PFX.lastSentY))
        if dist >= 4 then
            PFX.replanCount = PFX.replanCount + 1
            if PFX.replanCount > 4 then
                PFX.stop(true)
                -- Fallback to safe native FlyPath if server strictly blocks packet stepping
                pcall(FlyPath, PFX.goalX, PFX.goalY, 220)
                return
            end
            PFX.stepDelay = math.min(220, PFX.stepDelay + 35)
            PFX.stepStride = 1
            local newPath = PFX.computeAStar(cx, cy, PFX.goalX, PFX.goalY)
            if not newPath or #newPath == 0 then PFX.stop(true); return end
            PFX.path, PFX.idx = newPath, 1
            PFX.lastSentX, PFX.lastSentY = nil, nil
            PFX.nextAt = now + 150
            return
        end
    end

    local path = PFX.path
    if not path or PFX.idx > #path then
        PFX.stop(true)
        return
    end

    -- Step 1..stepStride tiles along the path (1 tile on corners, up to stepStride on straight runs)
    local cur = path[PFX.idx]
    local advance = 1
    if PFX.stepStride >= 2 and PFX.idx + 1 <= #path then
        local nxt = path[PFX.idx + 1]
        local cx, cy = math.floor(me.pos.x / 32), math.floor(me.pos.y / 32)
        local dx1, dy1 = cur.x - cx, cur.y - cy
        local dx2, dy2 = nxt.x - cur.x, nxt.y - cur.y
        if dx1 == dx2 and dy1 == dy2 then
            cur = nxt
            advance = 2
        end
    end

    local facingLeft = (cur.x * 32 < me.pos.x)
    local state = facingLeft and 48 or 32
    pcall(SetLocalPos, cur.x * 32, cur.y * 32)
    SendPacketRaw(false, { type = 0, netid = me.netid or 0, x = cur.x * 32, y = cur.y * 32, px = -1, py = -1, state = state, extrasize = 0 })

    PFX.lastSentX, PFX.lastSentY, PFX.lastSentAt = cur.x, cur.y, now
    PFX.idx = PFX.idx + advance
    PFX.nextAt = now + PFX.stepDelay
end

PFX.mode = "smart"
PFX.hopLen = 28
PFX.job = nil

function PFX.stop(quiet)
    local was = PFX.active or PFX.job ~= nil
    PFX.active, PFX.path, PFX.idx, PFX.job = false, nil, 1, nil
    PFX.lastSentX, PFX.lastSentY = nil, nil
    if was and not quiet then notify("Pathfind stopped") end
end

function PFX.standable(x, y, W, H, cache)
    if not PFX.isPassable(x, y, W, H, cache) then return false end
    if y + 1 >= H then return false end
    local ok, t = pcall(GetTile, x, y + 1)
    if not ok or type(t) ~= "table" then return false end
    return (tonumber(t.fg) or 0) ~= 0 and (t.collidable or tonumber(t.coltype) == 2) and true or false
end

function PFX.hopTarget(sx, sy, gx, gy)
    local dx, dy = gx - sx, gy - sy
    local dist = math.max(math.abs(dx), math.abs(dy))
    if dist <= PFX.hopLen then return gx, gy end
    local okw, w = pcall(GetWorld)
    if not okw or type(w) ~= "table" or not w.width then return gx, gy end
    local f = PFX.hopLen / dist
    local tx, ty = math.floor(sx + dx * f), math.floor(sy + dy * f)
    local cache = {}
    for r = 0, 8 do
        for oy = -r, r do
            for ox = -r, r do
                if math.max(math.abs(ox), math.abs(oy)) == r and PFX.standable(tx + ox, ty + oy, w.width, w.height, cache) then
                    return tx + ox, ty + oy
                end
            end
        end
    end
    return tx, ty
end

function PFX.issue()
    local j = PFX.job
    if not j then return end
    local sx, sy = tilePos()
    if not sx then return end
    local now = Script.GetTime()
    local hx, hy = PFX.hopTarget(sx, sy, j.gx, j.gy)
    j.hx, j.hy, j.lastX, j.lastY, j.lastMoveAt = hx, hy, sx, sy, now
    if j.stage == "walk" then
        local ok, can = pcall(CheckPath, hx, hy)
        if ok and can then
            pcall(FindPath, hx, hy)
            return
        end
        j.stage, j.tries = "fly", 0
    end
    if j.stage == "fly" then pcall(FlyPath, hx, hy, PFX.flySpeed) end
end

PFX.goStep = PFX.go

function PFX.go(x, y, announce)
    if PFX.mode ~= "smart" then return PFX.goStep(x, y, announce) end
    x, y = math.floor(tonumber(x) or -1), math.floor(tonumber(y) or -1)
    if x < 0 or y < 0 then return end
    local sx, sy = tilePos()
    if not sx then if announce then notify("`4Not in a world.") end return end
    PFX.stop(true)
    local now = Script.GetTime()
    PFX.job = { gx = x, gy = y, stage = "walk", tries = 0, startedAt = now, lastX = sx, lastY = sy, lastMoveAt = now, announce = announce, epoch = BK.epoch or 0 }
    PFX.smartAt = 0
    PFX.issue()
    if announce then notify("Pathfinding to (" .. x .. ", " .. y .. ")") end
end

PFX.stepTick = PFX.tick

function PFX.tick(now)
    local j = PFX.job
    if not j then return PFX.stepTick(now) end
    if now < (PFX.smartAt or 0) then return end
    PFX.smartAt = now + 250
    if (BK.epoch or 0) ~= j.epoch then PFX.stop(true); return end
    local cx, cy = tilePos()
    if not cx then PFX.stop(true); return end
    local dg = math.max(math.abs(cx - j.gx), math.abs(cy - j.gy))
    if dg <= 1 then
        PFX.stop(true)
        if j.announce then notify("`2Arrived.") end
        return
    end
    if cx ~= j.lastX or cy ~= j.lastY then j.lastX, j.lastY, j.lastMoveAt = cx, cy, now end
    if j.hx and (j.hx ~= j.gx or j.hy ~= j.gy) and math.max(math.abs(cx - j.hx), math.abs(cy - j.hy)) <= 1 then
        PFX.issue()
        return
    end
    if now - j.startedAt > 90000 then PFX.stop(true); notify("`4Pathfind timed out."); return end
    if now - j.lastMoveAt > 2500 then
        if dg <= 2 then PFX.stop(true); return end
        j.tries = j.tries + 1
        if j.stage == "walk" then
            if j.tries <= 2 then
                PFX.issue()
            else
                j.stage, j.tries = "fly", 0
                PFX.issue()
            end
        elseif j.stage == "fly" then
            if j.tries <= 1 then
                PFX.issue()
            else
                local path, err = PFX.computeAStar(cx, cy, j.gx, j.gy)
                PFX.job = nil
                if path and #path > 0 then
                    PFX.stepDelay, PFX.stepStride = math.max(PFX.stepDelay, 200), 1
                    PFX.active, PFX.path, PFX.idx = true, path, 1
                    PFX.goalX, PFX.goalY = path[#path].x, path[#path].y
                    PFX.nextAt, PFX.lastSentX, PFX.replanCount = 0, nil, 0
                    PFX.epoch = BK.epoch or 0
                else
                    notify("`4Pathfind: no route (" .. tostring(err) .. ")")
                end
            end
        end
        j.lastMoveAt = now
    end
end

registerCommand("path", "/path <x> <y>", "Pathfind to a tile anywhere in the world.", function(a)
    local x, y = tostring(a):match("(%d+)%D+(%d+)")
    x, y = tonumber(x), tonumber(y)
    if not x then notify("Use /path x y") return end
    queueJob(0, function() PFX.go(x, y, true) end)
end)
registerCommand("pf", "/pf", "Toggle tap-to-pathfind (works across the whole world; ignores Display Boxes).", function()
    PF = not PF
    if not PF then PFX.stop(true) end
    notify("Tap pathfind " .. (PF and "`2on" or "`4off") .. "`o (mode: " .. PFX.mode .. ")")
end)
registerCommand("pfstop", "/pfstop", "Stop active pathfinding.", function() PFX.stop(false) end)
registerCommand("pfmode", "/pfmode <astar|fly|walk>", "Set pathfind mode (astar = full-world A*, fly = FlyPath, walk = FindPath).", function(a)
    a = trim(a):lower()
    if a == "smart" or a == "astar" or a == "fly" or a == "walk" then
        PFX.mode = a
        notify("Pathfind mode set to `2" .. a)
    else
        say("Pathfind mode: `2" .. PFX.mode .. " `w(use /pfmode smart, walk, fly, or astar)")
    end
end)
registerCommand("pfspeed", "/pfspeed <ms|speed>", "Set A* step delay in ms (30-400, default 75) or FlyPath speed.", function(a)
    local n = tonumber(a)
    if not n then
        say(("Pathfind speed: A* delay `2%dms`w (stride %d), Fly speed `2%d"):format(PFX.stepDelay, PFX.stepStride, PFX.flySpeed))
        return
    end
    if PFX.mode == "fly" then
        PFX.flySpeed = math.max(80, math.min(1200, math.floor(n)))
        notify("FlyPath speed set to " .. PFX.flySpeed)
    else
        PFX.stepDelay = math.max(30, math.min(400, math.floor(n)))
        PFX.stepStride = PFX.stepDelay <= 90 and 2 or 1
        notify("A* step delay set to " .. PFX.stepDelay .. "ms")
    end
end)
registerCommand("surglog", "/surglog", "Print dialogs to the console (for building auto surg / display debug).", function()
    SHIFTX.surgLog = not SHIFTX.surgLog
    notify("Dialog log " .. (SHIFTX.surgLog and "`2on" or "`4off"))
end)
registerCommand("discord", "/discord", "Shift Proxy Discord.", function()
    notify("Join SHIFT PROXY: discord.gg/shiftpr")
end)

function pfTap(kind, sx, sy)
    local types = WR.types
    if not types or kind ~= types.PointerDown then return end
    sx, sy = tonumber(sx), tonumber(sy)
    if not sx or not sy then return end
    if HUB and HUB.inside(sx, sy) then return end
    local okw, wx, wy = pcall(Client.ScreenToWorld, sx, sy)
    if not okw or not tonumber(wx) or not tonumber(wy) then return end
    local x, y = math.floor(wx / 32), math.floor(wy / 32)
    if PT and PT.pick then PT.pickAt(x, y); return end
    -- If user clicked a Display Box (and not in BTK Guided Setup), auto-take item
    if cfg.FastDisp and not (S.btk and S.btk.setup and S.btk.setup.active) then
        local okt, t = pcall(GetTile, x, y)
        if okt and type(t) == "table" and SHIFTX.isDisplay(t.fg) then
            SHIFTX.openDisplay(x, y)
            return
        end
    end
    if not PF then return end
    -- Queue A* off the OnInput hook so we never hit hook execution budget!
    queueJob(0, function() PFX.go(x, y, false) end)
end

SHIFTX.surg = { on = false, done = 0, target = 100, netid = nil, last = 0 }
SHIFTX.RULES = {
    { "fever is `3slowly rising", 4 }, { "fever is `6climbing", 4 }, { "command_7", 7 },
    { "Operation site: `6Unclean", 3 }, { "Operation site: `4Unsanitary", 3 }, { "Status: `4Awake", 2 },
    { "You can't see what you are doing", 0 }, { "becoming hard to see your work", 0 },
    { "losing blood `4very quickly", 6 }, { "losing blood `3slowly", 6 }, { "`6losing blood", 6 },
    { "command_1", 1 },
}
function SHIFTX.operate()
    local u = SHIFTX.surg
    if not u.on or not u.netid then return end
    for _, id in ipairs({ 1258, 1260, 1262, 1264, 1266, 1268, 1270 }) do
        if itemCount(id) < 20 then
            SendPacket(2, "action|buy\nitem|buy_surgkit")
            queueJob(700, SHIFTX.operate)
            u.buys = (u.buys or 0) + 1
            if u.buys > 15 then u.on = false notify("`4Surgery stopped: cannot stock tools") end
            return
        end
    end
    u.buys = 0
    sendDialogReturn("dialog_name|popup\nnetID|" .. u.netid .. "|\nbuttonClicked|surgery\n")
end
function SHIFTX.wrench(text)
    local netid = tostring(text):match("action|wrench\n|netid|(%d+)")
    if SHIFTX.surg.on and netid then
        SHIFTX.surg.netid = tonumber(netid)
        queueJob(500, SHIFTX.operate)
    end
end
function SHIFTX.surgDialog(d)
    local u = SHIFTX.surg
    if not u.on or not d:find("end_dialog|surgery|", 1, true) then return false end
    for _, r in ipairs(SHIFTX.RULES) do
        local n = r[2]
        if d:find(r[1], 1, true) and d:find("command_" .. n, 1, true) then
            queueJob(200, function() sendDialogReturn("dialog_name|surgery\nbuttonClicked|command_" .. n .. "\n") end)
            return true
        end
    end
    return false
end
function SHIFTX.surgBubble(text)
    local u = SHIFTX.surg
    if not u.on or Script.GetTime() - u.last < 2000 then return end
    for _, mark in ipairs({ "Hey,", "The Growtopian Hippocratic", "After a", "The patient" }) do
        if text:find(mark, 1, true) then
            u.last = Script.GetTime()
            u.done = u.done + 1
            notify("`2Surgery " .. u.done .. "/" .. u.target)
            if u.done >= u.target then u.on = false else queueJob(500, SHIFTX.operate) end
            return
        end
    end
end
registerCommand("surg", "/surg [amount]", "Auto surgery: run it, then wrench the patient. Buys surgery kits with gems.", function(a)
    local u = SHIFTX.surg
    local n = tonumber(a)
    u.on = n ~= nil or not u.on
    u.target, u.done, u.netid, u.buys = n or 100, 0, nil, 0
    notify(u.on and ("Auto surg `2on`o (" .. u.target .. "). Wrench the patient. Buys kits with gems.") or "Auto surg `4off")
end)

local function onSendPacketRaw(packet)
    if type(packet) == "table" and packet.type == 0 and tonumber(packet.x) and tonumber(packet.y) and (tonumber(packet.x) > 0 or tonumber(packet.y) > 0) then
        S.lastPos = { x = math.floor(packet.x / 32), y = math.floor(packet.y / 32) }
    end
    if type(packet) == "table" and packet.type == 3 and S.btk and S.btk.setup and S.btk.setup.active then
        local x, y = tonumber(packet.px), tonumber(packet.py)
        if x and y and x >= 0 and y >= 0 then
            local st, now = S.btk.setup, Script.GetTime()
            if not (st.lastX == x and st.lastY == y and now - (st.lastAt or 0) < 800) then
                st.lastX, st.lastY, st.lastAt = x, y, now
                queueJob(0, function() BK.setupPunch(x, y) end)
            end
            return true
        end
    end
    if type(packet) == "table" and packet.type == 3 and packet.value == 18 then
        if SHIFTX.punch(tonumber(packet.px), tonumber(packet.py)) then return true end
    end
    if type(packet) == "table" and packet.type == 3 and packet.value == 32 and cfg.FastDisp then
        local px, py = tonumber(packet.px), tonumber(packet.py)
        if px and py and px >= 0 and py >= 0 then
            local okt, t = pcall(GetTile, px, py)
            if okt and type(t) == "table" and SHIFTX.isDisplay(t.fg) then
                local now = Script.GetTime()
                if SHIFTX.disp and SHIFTX.disp.x == px and SHIFTX.disp.y == py and now - SHIFTX.disp.at < 600 then
                    return true -- OnInput already sent the wrench packet for this tap
                end
                SHIFTX.disp = { x = px, y = py, at = now }
            end
        end
    end
    if type(packet) == "table" and cfg.AntiPickup and packet.type == 11 then return true end
    return false
end

local function onVariant(v)
    if type(v) ~= "table" then return false end
    local event, d = v[0], v[1]

    if event == "OnDialogRequest" and type(d) == "string" then
        if BUY.onDialog(d) then return true end
        if PT and PT.onDialog(d) then return true end
        if SHIFTX.surgDialog(d) or SHIFTX.dialog(d) then return true end
    end
    if event == "OnTalkBubble" and type(v[2]) == "string" then
        SHIFTX.surgBubble(v[2])
        local netid, msg = v[1], v[2]
        queueJob(0, function() BK.onChat(netid, msg) end)
    end
    if event == "OnSpawn" and type(d) == "string" and SHIFTX.spawn(d) then return true end

    if event == "OnConsoleMessage" and type(d) == "string" then
        if filterMatches(d) then return true end
        COLLECT.onConsole(d)
        return false
    end

    if event == "OnTalkBubble" and type(v[2]) == "string" then
        local annotated = annotateSpin(v[2])
        if annotated then
            SendVariantList({ [0] = "OnTalkBubble", [1] = v[1], [2] = annotated, [3] = v[3] or 0 })
            return true
        end
        return false
    end

    if event == "OnSpawn" and type(d) == "string" then handleSpawn(d); return false end
    if event ~= "OnDialogRequest" or type(d) ~= "string" then return false end

    if (cfg.FastDrop or cfg.FastTrash) and fastDialog(d) then return true end

    if d:find("in the Bank", 1, true) then BK.bankSync(d) end
    if d:find("'s Inventory", 1, true) and AP.onInventory(d) then return true end
    if S.smodal and d:find("'s Inventory", 1, true) then
        overlay(inventoryBalance(d))
        return true
    end

    if S.mag.running and (d:find("MAGPLANT", 1, true) or d:find("Item Finder", 1, true)) then
        if d:find("MAGPLANT", 1, true) then handleMagDialog(d) end
        return true
    end

    if TEL.autoRunning() or cfg.TeleMode > 0 or S.btk.busy or S.cvBusy then
        for _, frag in ipairs(TEL.RESULT_DIALOGS) do if d:find(frag, 1, true) then return true end end
    end
    if cfg.TeleMode > 0 and TEL.action() and (d:find("Phone #", 1, true) or d:find("end_dialog|telephone", 1, true)
        or d:find("dialog_name|telephone", 1, true)) then
        local x, y = d:match("embed_data|x|(%d+)"), d:match("embed_data|y|(%d+)")
        if x and y then TEL.ret(x, y, TEL.action()) end
        return true
    end

    if cfg.DonateMode and (d:find("gifts waiting", 1, true) or d:find("How many to put in the box", 1, true)
        or d:find("The box is currently empty", 1, true)) then
        local x, y = d:match("embed_data|x|(%d+)"), d:match("embed_data|y|(%d+)")
        if x and y then
            S.donateX, S.donateY = tonumber(x), tonumber(y)
            notify(string.format("Donation Box set to (%s, %s)", x, y))
        end
        return true
    end
    return false
end

local function onTankUpdate(packet)
    if S.fish.enabled and type(packet) == "table" and packet.type == 17 then S.fish.bite = true end
    return false
end

PT = {
    on = false, phase = "idle", status = "Idle", seed = 0, tool = 5640, reach = 10,
    plantMs = 80, harvestMs = 200, uws = true, uwsMs = 10000, target = 0, count = 0, missTol = 20,
    bottomY = nil, nextAt = 0, i = 1, pass = 0, pick = false, cells = {}, cellset = {}, list = {},
    epoch = 0, startedAt = 0, lastEmpty = nil, refills = 0, magX = nil, magY = nil, plantedAt = 0, W = 0,
}

function PT.tile(x, y)
    local ok, t = pcall(GetTile, x, y)
    if ok and type(t) == "table" then return t end
end

function PT.grid()
    local okw, w = pcall(GetWorld)
    if not okw or type(w) ~= "table" or not w.width or w.width <= 0 then return nil end
    local g = {}
    local h = math.max(1, math.floor(16384 / w.width))
    local last = math.min(w.height - 1, (PT.bottomY or w.height) + 1)
    for y0 = 0, last, h do
        local okt, arr = pcall(Client.GetTiles, 0, y0, w.width, math.min(h, last - y0 + 1))
        if okt and type(arr) == "table" then
            for _, c in ipairs(arr) do g[c.y * w.width + c.x] = tonumber(c.fg) or 0 end
        end
    end
    return g, w.width
end

function PT.scan()
    if PT.seed <= 0 then return false, "set the seed first (Pick seed, then tap a planted tree)" end
    local g, W = PT.grid()
    if not g then return false, "not in a world" end
    local _, ty = tilePos()
    local by = PT.bottomY or ty
    if not by then return false, "no position" end
    PT.bottomY, PT.W = by, W
    local cells, set, list = {}, {}, {}
    for y = by, 0, -2 do
        for x = 0, W - 1 do
            local fg, below = g[y * W + x], g[(y + 1) * W + x]
            if fg and below and below ~= 0 and (fg == 0 or fg == PT.seed) then
                cells[#cells + 1] = { x = x, y = y }
                set[y * W + x] = true
                if x % PT.reach == 0 then list[#list + 1] = { x = x, y = y } end
            end
        end
    end
    if #cells == 0 then return false, "no farmable rows found (stand on the bottom row)" end
    PT.cells, PT.cellset, PT.list = cells, set, list
    return true
end

function PT.counts()
    local g, W = PT.grid()
    if not g then return 0, 0 end
    local e, s = 0, 0
    for _, c in ipairs(PT.cells) do
        local fg = g[c.y * W + c.x]
        if fg == 0 then e = e + 1 elseif fg == PT.seed then s = s + 1 end
    end
    return e, s
end

function PT.needs(e, want)
    for dx = 0, PT.reach - 1 do
        local x = e.x + dx
        if PT.cellset[e.y * PT.W + x] then
            local t = PT.tile(x, e.y)
            if t then
                if want == "empty" and t.fg == 0 then return true end
                if want == "seed" and t.fg == PT.seed then return true end
            end
        end
    end
    return false
end

function PT.send(x, y, value)
    local me = localPlayer()
    if not me then return end
    SendPacketRaw(false, { type = 0, state = 32, x = x * 32, y = y * 32, netid = me.netid or 0 })
    SendPacketRaw(false, { type = 3, value = value, state = 32, x = x * 32, y = y * 32, px = x, py = y, netid = me.netid or 0 })
end

function PT.stop(why)
    if PT.on and why then notify("`9PTHT stopped: " .. why) end
    PT.on, PT.phase, PT.status = false, "idle", "Idle"
end

function PT.start()
    if PT.on then return end
    local ok, err = PT.scan()
    if not ok then notify("`4PTHT: " .. err); return end
    PT.on, PT.count, PT.pass, PT.i, PT.refills, PT.lastEmpty = true, 0, 0, 1, 0, nil
    PT.epoch, PT.startedAt, PT.nextAt = BK.epoch or 0, Script.GetTime(), 0
    local _, s = PT.counts()
    PT.phase = s > 0 and "harvest" or "plant"
    notify("`2PTHT started: " .. #PT.cells .. " tiles, row " .. PT.bottomY .. ", reach " .. PT.reach)
end

function PT.refill()
    if not PT.magX then
        local g, W = PT.grid()
        if g then
            for key, fg in pairs(g) do
                if fg == 5638 then PT.magX, PT.magY = key % W, key // W; break end
            end
        end
    end
    PT.refills = PT.refills + 1
    if not PT.magX or PT.refills > 4 then PT.stop("remote is empty and no Magplant could refill it"); return end
    local mx, my = PT.magX, PT.magY
    PT.phase, PT.nextAt = "refill", Script.GetTime() + 600000
    notify("`9PTHT: refilling the remote")
    queueJob(0, function() DSP.moveTo(mx * 32, my * 32) end)
    queueJob(500, function() DSP.wrench(mx, my, 2) end)
    queueJob(1100, function()
        sendDialogReturn("dialog_name|magplant_edit\nx|" .. mx .. "\n|\ny|" .. my .. "\n|\nbuttonClicked|getRemote\n")
    end)
    queueJob(6000, function()
        if PT.on then PT.phase, PT.i, PT.lastEmpty, PT.nextAt = "plant", 1, nil, 0 end
    end)
end

function PT.onDialog(d)
    return PT.on and PT.phase == "refill" and (d:find("agplant", 1, true) ~= nil)
end

function PT.step(now)
    if (BK.epoch or 0) ~= PT.epoch or not localPlayer() then PT.stop("left the world"); return end
    local ph = PT.phase
    if ph == "plant" then
        local checks = 0
        while PT.list[PT.i] and checks < 300 do
            local e = PT.list[PT.i]
            PT.i, checks = PT.i + 1, checks + 1
            if PT.needs(e, "empty") then
                PT.send(e.x, e.y, PT.tool > 0 and PT.tool or PT.seed)
                PT.nextAt = now + PT.plantMs
                PT.status = "Planting row " .. e.y
                return
            end
        end
        if PT.list[PT.i] then return end
        local empt = PT.counts()
        PT.pass = PT.pass + 1
        if empt <= PT.missTol then
            PT.phase, PT.pass, PT.i, PT.plantedAt, PT.nextAt = PT.uws and "uws" or "grow", 0, 1, now, now + 800
            PT.refills = 0
            return
        end
        if PT.lastEmpty and empt >= PT.lastEmpty then
            PT.lastEmpty = nil
            PT.refill()
            return
        end
        PT.lastEmpty = empt
        if PT.pass > 10 then PT.stop("could not finish planting"); return end
        PT.i, PT.nextAt = 1, now + 300
    elseif ph == "uws" then
        PT.status = "Using Ultra World Spray"
        sendDialogReturn("dialog_name|ultraworldspray\n")
        PT.phase, PT.i, PT.pass, PT.nextAt = "harvest", 1, 0, now + PT.uwsMs
    elseif ph == "grow" then
        local gt = 60
        local okg, info = pcall(GetItemInfo, PT.seed)
        if okg and type(info) == "table" and (tonumber(info.growtime) or 0) > 0 then gt = tonumber(info.growtime) end
        local left = math.max(0, math.ceil((PT.plantedAt + gt * 1000 + 2000 - now) / 1000))
        PT.status = "Growing: " .. left .. "s"
        if left <= 0 then PT.phase, PT.i, PT.pass = "harvest", 1, 0 end
        PT.nextAt = now + 1000
    elseif ph == "harvest" then
        local checks = 0
        while PT.list[PT.i] and checks < 300 do
            local e = PT.list[PT.i]
            PT.i, checks = PT.i + 1, checks + 1
            if PT.needs(e, "seed") then
                PT.send(e.x, e.y, 18)
                PT.nextAt = now + PT.harvestMs
                PT.status = "Harvesting row " .. e.y
                return
            end
        end
        if PT.list[PT.i] then return end
        local _, s = PT.counts()
        PT.pass = PT.pass + 1
        if s <= PT.missTol or PT.pass >= 6 then
            PT.count = PT.count + 1
            notify("`2" .. PT.count .. " `wPTHT done")
            if PT.target > 0 and PT.count >= PT.target then PT.stop("target reached"); return end
            PT.phase, PT.i, PT.pass, PT.nextAt = "plant", 1, 0, now + 500
        else
            PT.i, PT.nextAt = 1, now + 400
        end
    end
end

function PT.tick(now)
    if not PT.on or now < PT.nextAt then return end
    local ok, err = pcall(PT.step, now)
    if not ok then
        addLog("Errors", "PTHT: " .. tostring(err))
        PT.stop("error, see Logs")
    end
end

function PT.pickAt(x, y)
    PT.pick = false
    local t = PT.tile(x, y)
    if t and (tonumber(t.fg) or 0) > 0 then
        PT.seed = tonumber(t.fg)
        notify("`2PTHT seed set to " .. PT.seed)
    else
        notify("`4PTHT: tap a planted tree.")
    end
end

function PT.seedName()
    if PT.seed <= 0 then return "not set" end
    local ok, info = pcall(GetItemInfo, PT.seed)
    if ok and type(info) == "table" and info.name and info.name ~= "" then return info.name .. " (" .. PT.seed .. ")" end
    return tostring(PT.seed)
end

registerCommand("ptht", "/ptht [start|stop|seed <id>|pick|row|reach <n>|uws on|off|target <n>|tool <id>|mag <x> <y>|status]", "Auto PTHT: plant, Ultra World Spray, harvest.", function(a)
    local cmd, rest = trim(a):match("^(%S*)%s*(.*)$")
    cmd = (cmd or ""):lower()
    if cmd == "" or cmd == "start" then
        if PT.on then PT.stop("stopped"); return end
        PT.start()
    elseif cmd == "stop" then PT.stop("stopped")
    elseif cmd == "pick" then PT.pick = true; notify("`9PTHT: tap a planted tree to set the seed")
    elseif cmd == "seed" then
        local n = tonumber(rest)
        if n and n > 0 then PT.seed = math.floor(n); notify("PTHT seed " .. PT.seed) else notify("Use /ptht seed <item id>") end
    elseif cmd == "row" then
        local _, ty = tilePos()
        if ty then PT.bottomY = ty; notify("PTHT bottom row set to " .. ty) end
    elseif cmd == "reach" then PT.reach = math.max(1, math.min(30, math.floor(tonumber(rest) or PT.reach))); notify("PTHT reach " .. PT.reach)
    elseif cmd == "uws" then PT.uws = (rest:lower() ~= "off"); notify("PTHT UWS " .. (PT.uws and "on" or "off"))
    elseif cmd == "target" then PT.target = math.max(0, math.floor(tonumber(rest) or 0)); notify("PTHT target " .. PT.target)
    elseif cmd == "tool" then PT.tool = math.max(0, math.floor(tonumber(rest) or PT.tool)); notify("PTHT plant tool " .. PT.tool)
    elseif cmd == "mag" then
        local x, y = rest:match("(%d+)%D+(%d+)")
        if x then PT.magX, PT.magY = tonumber(x), tonumber(y); notify("PTHT Magplant at " .. x .. "," .. y) end
    else
        say("PTHT " .. (PT.on and "running" or "idle") .. " | seed " .. PT.seedName() .. " | row " .. tostring(PT.bottomY) .. " | " .. PT.count .. " done | " .. PT.status)
    end
end)


local WIN = "shift_win"
local SECTIONS = { "Welcome", "Commands", "General", "Wrench", "Donate", "Trade", "Telephone", "Text & Skin",
    "Calculator", "Item DB", "Auto Fish", "Auto Pull", "AFK", "Magplant", "BTK/BJ", "Casino", "Auto Spam", "Broadcast", "World", "Logs", "Settings", "Info" }

local ui = { bySection = {}, handlers = {}, seq = 0 }

local function ctl(section, kind, props, onEvent)
    ui.seq = ui.seq + 1
    local id = "c" .. ui.seq
    props.parent = WIN
    props.visible = (section == S.section)
    UI.Create(kind, id, props)
    ui.bySection[section] = ui.bySection[section] or {}
    table.insert(ui.bySection[section], id)
    if onEvent then ui.handlers[id] = onEvent end
    return id
end

local function label(section, text)  return ctl(section, "text", { text = text }) end
local function rule(section)         return ctl(section, "separator", {}) end
local function button(section, text, fn, width)
    return ctl(section, "button", { text = text, width = width or 220 }, function(event) if event == "click" then fn() end end)
end
local function checkbox(section, text, getter, setter)
    return ctl(section, "checkbox", { text = text, value = getter() }, function(event, value)
        if event == "change" then setter(tonumber(value) == 1 or value == true) end
    end)
end
local function combo(section, text, items, getter, setter)
    return ctl(section, "combo", { text = text, items = table.concat(items, "|"), value = getter() },
        function(event, value) if event == "change" then setter(math.floor(tonumber(value) or 1)) end end)
end
local function input(section, text, value, setter)
    return ctl(section, "input", { text = text, value = tostring(value) },
        function(event, value2) if event == "change" then setter(tostring(value2 or "")) end end)
end

local dynamic = {}
local function live(section, fn)
    local id = ctl(section, "text", { text = fn() })
    dynamic[id] = { section = section, fn = fn }
    return id
end

local function setSection(name)
    S.section = name
    for sec, ids in pairs(ui.bySection) do
        for _, id in ipairs(ids) do UI.Set(id, { visible = (sec == name) }) end
    end
end

showWindow = function(visible)
    Config.set("ShowWindow", visible)
    UI.Set(WIN, { visible = visible })
end

local function logText(category, count)
    local lines = {}
    for i, e in ipairs(LOGS[category]) do
        if i > count then break end
        lines[#lines + 1] = "[" .. e.at .. "] " .. e.msg .. (e.count > 1 and (" (x" .. e.count .. ")") or "")
    end
    return #lines > 0 and table.concat(lines, "\n") or "(empty)"
end

local logCategory = "General"

local function buildUI()
    UI.Window(WIN, { title = "SHIFT PROXY  |  " .. SHIFT.edition, x = 20, y = 70, width = 520, height = 470 })
    UI.Create("combo", "shift_nav", { parent = WIN, text = "Section", items = table.concat(SECTIONS, "|"), value = 1 })
    UI.Create("separator", "shift_nav_rule", { parent = WIN })

    label("Welcome", "SHIFT PROXY - " .. SHIFT.edition .. "  v" .. SHIFT.version)
    label("Welcome", "A clean, local-only toolkit for Creative Growtopia.")
    rule("Welcome")
    live("Welcome", function() return "Authorization: " .. S.authStatus end)
    label("Welcome", "API: " .. SHIFT.api)
    live("Welcome", function() return "Uptime: " .. fmtDuration(Script.GetTime() - S.startedAt) end)
    rule("Welcome")
    label("Welcome", "Use the Section list above to open General, Wrench, Donate, Trade, Telephone, Text & Skin, Calculator, Item DB, Auto Fish, Auto Pull, AFK, Magplant, World, Logs, Settings and Info.")
    label("Welcome", "Chat: /shift shows or hides this panel, /shifthelp lists commands.")

    label("Commands", "Run a command here (works even if chat commands are not reaching the script):")
    input("Commands", "Command (e.g. /shifthelp)", "", function(v) S.cmdText = v end)
    button("Commands", "Run", function()
        local t = trim(S.cmdText or "")
        if t == "" then notify("`4Type a command first."); return end
        if not runCommandLine(t) then notify("`4Unknown command: " .. t) end
    end, 120)
    live("Commands", function() return "Chat messages seen by the hook: " .. tostring(S.chatSeen or 0)
        .. ((S.chatSeen or 0) == 0 and "  (0 = the game is not passing chat to scripts; use the box above)" or "") end)
    label("Commands", "Chat commands (type in the chat box):")
    local lines = {}
    for _, c in ipairs(commandList) do
        if not (c.name:find("^btk") or c.name:find("^bj")) then lines[#lines + 1] = c.usage .. "  -  " .. c.desc end
    end
    for i = 1, #lines, 18 do label("Commands", table.concat(lines, "\n", i, math.min(i + 17, #lines))) end

    label("General", "General toggles (documented client features only)")
    rule("General")
    for _, t in ipairs(GENERAL) do
        checkbox("General", t.label, function() return cfg[t.key] end, function(v) setToggle(t.key, v) end)
    end
    input("General", "Filter keywords (comma separated)", cfg.FilterKeywords, function(v) Config.set("FilterKeywords", v) end)
    label("General", "The filter hides console messages containing any keyword (for example: sb, spam).")
    rule("General")
    live("General", balanceSummary)
    checkbox("General", "On-Tile Gem Numbers (ID 112)", function() return cfg.GemTileOverlay end, function(v) Config.set("GemTileOverlay", v) end)
    checkbox("General", "Fast Display Box (click to take)", function() return cfg.FastDisp end, function(v) Config.set("FastDisp", v) end)
    checkbox("General", "Mod Zoom (re-enter world)", function() return SHIFTX.zoom end, function(v) SHIFTX.zoom = v end)

    label("Wrench", "Wrench mode: click a player with the wrench to run the action.")
    combo("Wrench", "Mode", WRENCH_LABELS, function() return cfg.WrenchMode + 1 end, function(i) Config.set("WrenchMode", i - 1) end)
    input("Wrench", "Pull text ({GrowID})", cfg.WrenchPullText, function(v) Config.set("WrenchPullText", v) end)
    input("Wrench", "Kick text ({GrowID})", cfg.WrenchKickText, function(v) Config.set("WrenchKickText", v) end)
    input("Wrench", "Ban text ({GrowID})", cfg.WrenchBanText, function(v) Config.set("WrenchBanText", v) end)
    live("Wrench", function() return "Trade target: " .. S.tradeTarget end)
    checkbox("Wrench", "Body Wrench (touch a player's body)", function() return cfg.BodyWrench end, function(v) Config.set("BodyWrench", v) end)
    label("Wrench", "With the Wrench selected, touching a player counts as a wrench click. Never targets you.")

    label("Donate", "Wrench a Donation Box with Donate Mode on to select it.")
    checkbox("Donate", "Donate Mode", function() return cfg.DonateMode end, function(v)
        Config.set("DonateMode", v); if not v then S.donateX, S.donateY = 0, 0 end end)
    input("Donate", "Amount", cfg.DonateAmount, function(v) Config.set("DonateAmount", v) end)
    for _, l in ipairs(LOCKS) do button("Donate", "Donate " .. l.label, function() donate(l, cfg.DonateAmount) end) end
    button("Donate", "Donate all locks", donateAll)
    button("Donate", "Take everything from box", takeAllDonations)
    live("Donate", function()
        return S.donateX == 0 and "Donation Box: not selected" or string.format("Donation Box: (%d, %d)", S.donateX, S.donateY) end)

    label("Trade", "Add locks to the open trade window.")
    input("Trade", "Amount", cfg.TradeAmount, function(v) Config.set("TradeAmount", v) end)
    for _, l in ipairs(LOCKS) do button("Trade", "Add " .. l.label, function() tradeAdd(l, cfg.TradeAmount) end) end
    button("Trade", "Add all locks", tradeAll)
    button("Trade", "Clear trade locks", tradeClear)

    label("Telephone", "Automatically answer a Telephone dialog.")
    combo("Telephone", "Action", TELE_LABELS, function() return cfg.TeleMode + 1 end, function(i) TEL.set(i - 1) end)
    checkbox("Telephone", "Auto CV all locks (/autocv)", function() return cfg.AutoCVLocks end, function(v) Config.set("AutoCVLocks", v) end)
    label("Telephone", "Converts 100 WL / DL / BGL right after you collect them (DL needs a Telephone within 3 tiles).")
    button("Telephone", "Find nearby Telephone", function() commands.telefind() end)

    label("Text & Skin", "Chat decoration")
    checkbox("Text & Skin", "Shift watermark", function() return cfg.Watermark end, function(v) Config.set("Watermark", v) end)
    combo("Text & Skin", "Text color", COLOR_NAMES, function() return cfg.ColorIdx end, function(i) Config.set("ColorIdx", i) end)
    combo("Text & Skin", "Emoji", EMOJI_NAMES, function() return cfg.EmojiIdx end, function(i) Config.set("EmojiIdx", i) end)
    rule("Text & Skin")
    label("Text & Skin", "Skin color presets")
    for _, p in ipairs(SKIN_PRESETS) do button("Text & Skin", p[1], function() setSkin(p[2], p[3], p[4]) end, 140) end

    label("Calculator", "Supports + - * / % and parentheses.")
    local calcBox = input("Calculator", "Expression", "", function() end)
    button("Calculator", "Calculate", function()
        local c = UI.Get(calcBox); runCalc(c and c.value or "") end)
    button("Calculator", "Clear history", function() S.calcResult = "Waiting for input..."; S.calcHistory = {} end)
    live("Calculator", function() return "Result: " .. S.calcResult end)
    live("Calculator", function() return #S.calcHistory > 0 and ("History:\n" .. table.concat(S.calcHistory, "\n")) or "History: (empty)" end)

    label("Item DB", "Search by item name or ID.")
    local itemBox = input("Item DB", "Search", "", function() end)
    button("Item DB", "Search", function() local c = UI.Get(itemBox); searchItems(c and c.value or "") end)
    live("Item DB", function() return S.itemResults end)

    label("Auto Fish", "Experimental. Stand beside water with a rod equipped.")
    combo("Auto Fish", "Cast direction", { "Right", "Left" }, function() return cfg.FishDir end, function(i) Config.set("FishDir", i) end)
    input("Auto Fish", "Bait item ID", cfg.FishBait, function(v) Config.set("FishBait", v) end)
    button("Auto Fish", "Start / Stop", function()
        S.fish.enabled = not S.fish.enabled; S.fish.state = "idle"
        notify("Auto Fish " .. (S.fish.enabled and "`2started" or "`4stopped")) end)
    button("Auto Fish", "Reset stats", function() S.fish.cast, S.fish.caught = 0, 0 end)
    live("Auto Fish", function()
        return string.format("Status: %s   Casts: %d   Catches: %d", S.fish.enabled and S.fish.state or "stopped", S.fish.cast, S.fish.caught) end)

    label("Auto Pull", "Pull players who spawn on a saved tile (up to 5 slots).")
    checkbox("Auto Pull", "Auto Pull", function() return cfg.AutoPull end, function(v) Config.set("AutoPull", v) end)
    button("Auto Pull", "Save my tile in the next free slot", function() commands.posautopull("") end)
    button("Auto Pull", "Clear all slots", function() commands.clearposautopull("") end)
    input("Auto Pull", "Minimum balance (50dl, 2bgl, off)", AP.fmtMin(), function(v) AP.ui = AP.ui or {}; AP.ui.min = v end)
    button("Auto Pull", "Set minimum balance", function() commands.pullmin((AP.ui and AP.ui.min) or "") end)
    checkbox("Auto Pull", "Pull if the balance can't be read", function() return cfg.PullUnknown end, function(v) Config.set("PullUnknown", v) end)
    input("Auto Pull", "Blacklist: player name or user ID", "", function(v) AP.ui = AP.ui or {}; AP.ui.name = v end)
    button("Auto Pull", "Add to blacklist", function() commands.apbladd((AP.ui and AP.ui.name) or "") end)
    button("Auto Pull", "Remove from blacklist", function() commands.apblremove((AP.ui and AP.ui.name) or "") end)
    live("Auto Pull", function()
        local rows = {}
        for i = 1, 5 do
            local x, y = cfg["Pull" .. i .. "X"], cfg["Pull" .. i .. "Y"]
            rows[#rows + 1] = string.format("Slot %d: %s", i, x > 0 and string.format("(%d, %d)", x, y) or "empty")
        end
        return table.concat(rows, "\n") end)

    label("AFK", "Sends your own message when you go AFK / come back.")
    input("AFK", "AFK message", cfg.AfkMessage, function(v) Config.set("AfkMessage", v) end)
    input("AFK", "Back message", cfg.AfkBackMessage, function(v) Config.set("AfkBackMessage", v) end)
    button("AFK", "Toggle AFK", function() setAfk(S.afkSince == 0) end)
    checkbox("AFK", "Anti-disconnect while AFK", function() return cfg.AfkAntiDC end, function(v) Config.set("AfkAntiDC", v) end)
    checkbox("AFK", "Anti-disconnect always on (/antidc)", function() return cfg.AntiDC end, function(v) Config.set("AntiDC", v) end)
    combo("AFK", "Anti-DC method", { "Turn in place", "Step side to side" }, function() return cfg.AntiDCMode end, function(i) Config.set("AntiDCMode", i) end)
    combo("AFK", "Anti-DC every", { "10 s", "20 s", "30 s", "45 s", "60 s", "90 s", "120 s" },
        function() local v = { 10, 20, 30, 45, 60, 90, 120 }; for i, n in ipairs(v) do if n >= cfg.AntiDCInterval then return i end end return 3 end,
        function(i) Config.set("AntiDCInterval", ({ 10, 20, 30, 45, 60, 90, 120 })[i]) end)
    live("AFK", function() return (antiDcActive() and "Anti-DC: ON   " or "Anti-DC: off   ") .. (S.afkSince == 0 and "Status: active" or ("Status: AFK for " .. fmtDuration(Script.GetTime() - S.afkSince))) end)

    label("BTK/BJ", "All-World BTK / BJ (Backpack Chandeliers, NO Magplant). Guided Setup saves per world.")
    button("BTK/BJ", "GUIDED SETUP (punch tiles)", function() BK.setupStart() end, 240)
    button("BTK/BJ", "Next / skip", function() BK.setupNext() end, 115)
    button("BTK/BJ", "Cancel setup", function() BK.setupCancel() end, 115)
    button("BTK/BJ", "Export world layout", function() BK.exportWorld() end, 180)
    live("BTK/BJ", function()
        return BK.setupText()
            .. "\nCenter: (" .. cfg.BTKCenterX .. "," .. cfg.BTKCenterY .. ")  Pull P1: (" .. cfg.BTKSpot1X .. "," .. cfg.BTKSpot1Y .. ")  P2: (" .. cfg.BTKSpot2X .. "," .. cfg.BTKSpot2Y .. ")"
            .. "\nBet P1: " .. btkListText("BTKBet1List") .. "   Bet P2: " .. btkListText("BTKBet2List")
            .. "\nBreak P1: " .. btkListText("BTKBreak1List") .. "   Break P2: " .. btkListText("BTKBreak2List")
            .. "\nTax: " .. btkListText("BTKTaxList")
    end)
    rule("BTK/BJ")
    combo("BTK/BJ", "Mode", { "BTK", "BJ (Stop & Go)" }, function() return cfg.BTKMode end, function(i)
        if S.btk.auto.on or S.btk.busy then notify("`cStop auto host before switching mode.")
        else Config.set("BTKMode", i); S.btk.m = nil; notify("Enabled " .. (i == 2 and "BJ" or "BTK") .. " Mode") end
    end)
    combo("BTK/BJ", "Chandelier tiles (1 or 3)", { "1 tile (BTK places 3x)", "3 tiles (BTK places 1x each)" },
        function() return cfg.BTKChandTiles == 1 and 1 or 2 end,
        function(i)
            if S.btk.auto.on or S.btk.busy then notify("`cStop auto host before changing tile count.")
            else Config.set("BTKChandTiles", i == 1 and 1 or 3); notify("Chandelier tiles set to " .. cfg.BTKChandTiles) end
        end)
    combo("BTK/BJ", "Tax percent", { "0%", "1%", "2%", "3%", "4%", "5%", "6%", "7%", "8%", "9%", "10%" },
        function() return math.min(cfg.BTKTaxPct, 10) + 1 end, function(i) Config.set("BTKTaxPct", i - 1) end)
    combo("BTK/BJ", "Tax drop share", { "0%", "25%", "50%", "75%", "100%" },
        function() return math.floor(cfg.BTKTaxShare / 25) + 1 end, function(i) Config.set("BTKTaxShare", (i - 1) * 25) end)
    combo("BTK/BJ", "Break timeout", { "60s", "90s", "120s", "180s", "300s", "600s" },
        function() local v = { 60, 90, 120, 180, 300, 600 }; for i, n in ipairs(v) do if n >= cfg.BTKAutoTimeout then return i end end return 2 end,
        function(i) Config.set("BTKAutoTimeout", ({ 60, 90, 120, 180, 300, 600 })[i]) end)
    input("BTK/BJ", "Join word (Full Auto)", cfg.BTKJoinWord, function(v) if trim(v) ~= "" then Config.set("BTKJoinWord", trim(v)) end end)
    input("BTK/BJ", "BJ stop/go wait (s)", cfg.BTKStopWait, function(v) if tonumber(v) then Config.set("BTKStopWait", v) end end)
    input("BTK/BJ", "Telephone # (DL->BGL)", cfg.BTKPhone, function(v) if tonumber(v) then Config.set("BTKPhone", v) end end)
    checkbox("BTK/BJ", "Gem Pop (chat/bubble)", function() return cfg.GemPop end, function(v) Config.set("GemPop", v); GP.last, GP.announced, GP.changedAt = {}, {}, {} end)
    rule("BTK/BJ")
    button("BTK/BJ", "Start / stop AUTO HOST (no pull)", function() if S.btk.auto.on then BK.autoStop() else BK.autoStart(false) end end, 260)
    button("BTK/BJ", "Start / stop FULL AUTO (pulls)", function() if S.btk.auto.on then BK.autoStop() else BK.autoStart(true) end end, 260)
    button("BTK/BJ", "Free both seats", function() commands.btkkick("") end, 160)
    button("BTK/BJ", "Take bets", function() BK.take() end, 150)
    button("BTK/BJ", "Chandeliers / Next", function() commands.btkchand("") end, 160)
    button("BTK/BJ", "BJ: GO (break)", function() BK.bjGo() end, 150)
    button("BTK/BJ", "BJ: STOP (stand)", function() BK.bjStop() end, 150)
    button("BTK/BJ", "Check gems", function() BK.check() end, 150)
    button("BTK/BJ", "Drop prize & reset", function() BK.drop() end, 160)
    button("BTK/BJ", "Reset round", function() BK.resetRound() end, 150)
    button("BTK/BJ", "Buy 250 Chands (SHOPY)", function() BUY.start() end, 200)
    live("BTK/BJ", function()
        local a, b = S.btk.auto, S.btk
        return string.format("%s\nAuto: %s | Prize: %s | Winner: %s%s\nChands: %s",
            BK.bjStatusText(),
            a.on and ("RUNNING (" .. a.phase .. ")") or "off",
            BK.fmt(b.prize or 0), tostring(b.winner or "-"), b.busy and " (working...)" or "",
            chandText())
    end)

    label("Magplant", "Counts the stock of every Magplant in the current world.")
    button("Magplant", "Scan world", startMagScan)
    button("Magplant", "Stop scan", function() S.mag.running = false end)
    live("Magplant", function() return "Progress: " .. S.mag.progress end)
    live("Magplant", function() return S.mag.report end)

    label("Casino", "Spin reader: labels 'spun the wheel' results and flags typed (fake) spins. Display only.")
    combo("Casino", "Mode", CASINO_MODES, function() return cfg.CasinoMode + 1 end, function(i) Config.set("CasinoMode", i - 1) end)
    combo("Casino", "Format", { "Result (spin)", "(spin) Result" }, function() return cfg.CasinoFormat end, function(i) Config.set("CasinoFormat", i) end)
    combo("Casino", "Lewa multiplier", { "x5", "x6", "x7" }, function() return cfg.CasinoLewaMulti - 4 end, function(i) Config.set("CasinoLewaMulti", i + 4) end)
    live("Casino", function() return "Recent spins:\n" .. logText("Casino", 8) end)
    label("Casino", "Host tools are in the BTK/BJ section.")

    label("Auto Spam", "Sends your own messages in turn. Minimum interval 2 seconds.")
    checkbox("Auto Spam", "Auto-Spam", function() return cfg.SpamEnabled end, function(v) setSpam(v) end)
    input("Auto Spam", "Interval (ms)", cfg.SpamInterval, function(v) Config.set("SpamInterval", v) end)
    local spamBox = input("Auto Spam", "New message", "", function() end)
    button("Auto Spam", "Add message", function()
        local c = UI.Get(spamBox); local t = trim(tostring(c and c.value or ""):gsub("|", " "))
        if t ~= "" then local l = spamList(); l[#l + 1] = t; setSpamList(l) end end)
    button("Auto Spam", "Remove last message", function() local l = spamList(); table.remove(l); setSpamList(l) end)
    button("Auto Spam", "Clear all messages", function() setSpamList({}) end)
    live("Auto Spam", function()
        local l = spamList(); local rows = {}
        for i, t in ipairs(l) do rows[#rows + 1] = i .. ". " .. t end
        return #rows > 0 and table.concat(rows, "\n") or "No messages yet." end)

    label("Broadcast", "Super Broadcast (SB)")
    button("Broadcast", "Open Auto SB", function() SHIFTSB.open() end, 105)
    rule("Broadcast")
    label("Broadcast", "Super Duper Broadcast (SDB, needs a Megaphone)")
    input("Broadcast", "SDB line 1", cfg.SDBLine1, function(v) Config.set("SDBLine1", v) end)
    input("Broadcast", "SDB line 2", cfg.SDBLine2, function(v) Config.set("SDBLine2", v) end)
    input("Broadcast", "SDB line 3", cfg.SDBLine3, function(v) Config.set("SDBLine3", v) end)
    input("Broadcast", "SDB amount", cfg.SDBMax, function(v) Config.set("SDBMax", v) end)
    input("Broadcast", "Extra timer (minutes)", cfg.SDBExtraTimer, function(v) Config.set("SDBExtraTimer", v) end)
    button("Broadcast", "Start SDB", function() startSDB(false) end, 105)
    button("Broadcast", "Stop SDB", stopSDB, 105)
    button("Broadcast", "Reset SDB", resetSDB, 105)
    live("Broadcast", function() return string.format("SDB: %s  %d / %d", S.sdb.running and "running" or "idle", S.sdb.count, cfg.SDBMax) end)

    live("World", function()
        local ok, w = pcall(GetWorld)
        if not ok or type(w) ~= "table" or (w.name or "") == "" then return "Not in a world." end
        local out = { "World: " .. tostring(w.name),
            string.format("Size: %s x %s  (%s tiles, %s objects)", tostring(w.width), tostring(w.height),
                tostring(w.tilecount), tostring(w.objectcount)) }
        local okp, players = pcall(Client.GetPlayers)
        if okp and type(players) == "table" then
            out[#out + 1] = "Players (" .. #players .. "):"
            for i, p in ipairs(players) do
                if i > 12 then out[#out + 1] = "..."; break end
                out[#out + 1] = string.format("  %s  (net %s)", cleanName(p.name), tostring(p.netid))
            end
        end
        local oko, objs = pcall(Client.GetObjects)
        if oko and type(objs) == "table" then out[#out + 1] = "Dropped objects: " .. #objs end
        return table.concat(out, "\n") end)

    combo("Logs", "Category", LOG_ORDER, function() return 1 end, function(i) logCategory = LOG_ORDER[i] or "General"; S.logDirty = true end)
    button("Logs", "Clear all logs", function() for k in pairs(LOGS) do LOGS[k] = {} end; S.logDirty = true end, 160)
    live("Logs", function() return logText(logCategory, 14) end)

    label("Settings", "Persistence: not available. The CGT API documents no file functions, so settings last for this run only.")
    checkbox("Settings", "Show panel on start", function() return cfg.ShowWindow end, function(v) Config.set("ShowWindow", v) end)
    button("Settings", "Reset all settings to defaults", function()
        Config.reset()
        for _, t in ipairs(GENERAL) do if t.apply then pcall(t.apply, false) end end
        notify("Settings reset. Reopen the panel to refresh the controls.") end)
    rule("Settings")
    live("Settings", function() return "Authorization: " .. S.authStatus end)
    live("Settings", function() return "Last error: " .. (LOGS.Errors[1] and LOGS.Errors[1].msg or "none") end)

    label("Info", SHIFT.name .. " - " .. SHIFT.edition)
    label("Info", "Version " .. SHIFT.version .. "   |   " .. SHIFT.api)
    live("Info", function() return "Authorization: " .. S.authStatus end)
    rule("Info")
    label("Info", "Feature status:")
    label("Info", table.concat({
        "Supported: commands, general toggles, wrench, donate, trade, telephone, text & skin,",
        "calculator, item database, auto fish (experimental), auto pull, AFK, magplant scan,",
        "world info, logs.",
        "Auto PTHT: available in SHIFT HUB (/hub) and /ptht.  Placeholders: PNB / Cook / Geiger / Provider / Combine.",
        "Not ported yet: Auto Surg, Auto Crime, Vending, Buy Pack, Title.",
        "Also supported: casino spin reader (Reme/Qeme/Leme/Leme S/Ceme/Lewa), Auto Spam, SB and SDB.",
        "BTK / BJ host tools: available (tiles are set from your current tile).",
        "No CGT equivalent: Anti-Lag particles, Night Vision, Anti-Portal, config file persistence.",
    }, "\n"))
    label("Info", "Privacy: the only network request is the whitelist check. Logs and settings stay local.")
end

local function updateLiveText()
    for id, d in pairs(dynamic) do
        if d.section == S.section then
            local ok, text = pcall(d.fn)
            if ok then UI.Set(id, { text = tostring(text) }) end
        end
    end
end

local function drawOverlay()
    local okS, screen = pcall(Client.GetScreen)
    if not okS or type(screen) ~= "table" then return end
    local c, d = SHIFT.crimson, SHIFT.darkRed
    Render.Begin()
    Render.Rect({ x = 0, y = 0, x2 = screen.width, y2 = 4, filled = true, r = c.r, g = c.g, b = c.b, a = 255 })
    Render.Rect({ x = 12, y = 12, x2 = 246, y2 = 44, filled = true, r = SHIFT.charcoal.r, g = SHIFT.charcoal.g, b = SHIFT.charcoal.b, a = 215 })
    Render.Rect({ x = 12, y = 12, x2 = 18, y2 = 44, filled = true, r = c.r, g = c.g, b = c.b, a = 255 })
    Render.Text({ x = 28, y = 16, text = "SHIFT", r = c.r, g = c.g, b = c.b, a = 255 })
    local status = S.authorized and "CGT  |  AUTHORIZED" or "CGT  |  LOCKED"
    Render.Text({ x = 28, y = 29, text = status, r = SHIFT.grey.r, g = SHIFT.grey.g, b = SHIFT.grey.b, a = 255 })
    if S.afkSince ~= 0 then
        Render.Rect({ x = 252, y = 12, x2 = 312, y2 = 44, filled = true, r = d.r, g = d.g, b = d.b, a = 230 })
        Render.Text({ x = 262, y = 22, text = "AFK", r = 255, g = 255, b = 255, a = 255 })
    end

    -- On-tile gem numbers for every tile containing dropped gems (Item ID 112)
    if S.authorized and cfg.GemTileOverlay and Client.WorldToScreen then
        local totals = {}
        for _, o in ipairs(objectsList()) do
            if o and o.id == 112 and o.pos then
                local tx = math.floor(o.pos.x / 32)
                local ty = math.floor(o.pos.y / 32)
                local key = tx * 65536 + ty
                local entry = totals[key]
                if entry then
                    entry.n = entry.n + (tonumber(o.amount) or 0)
                else
                    totals[key] = { x = tx, y = ty, n = tonumber(o.amount) or 0 }
                end
            end
        end
        local drawn = 0
        for _, e in pairs(totals) do
            if e.n > 0 then
                local okW, sx, sy = pcall(Client.WorldToScreen, e.x * 32 + 16, e.y * 32 + 16)
                if okW and sx and sy and sx >= -40 and sx <= screen.width + 40 and sy >= -40 and sy <= screen.height + 40 then
                    local txt = e.n >= 1000 and fmtNum(e.n) or tostring(e.n)
                    local hw = math.max(12, math.floor(#txt * 3.8 + 5))
                    Render.Rect({ x = sx - hw, y = sy - 9, x2 = sx + hw, y2 = sy + 9, filled = true, r = 18, g = 20, b = 26, a = 220 })
                    Render.Rect({ x = sx - hw, y = sy - 9, x2 = sx + hw, y2 = sy + 9, filled = false, thickness = 1, r = 255, g = 215, b = 60, a = 245 })
                    Render.Text({ x = sx - math.floor(#txt * 3.4), y = sy - 6, text = txt, r = 255, g = 238, b = 95, a = 255 })
                    drawn = drawn + 1
                    if drawn >= 150 then break end
                end
            end
        end
    end

    Render.Present()
end

local function registerHook(event, name, fn)
    Script.Off(event, name)
    Script.On(event, name, fn)
    S.hooks[#S.hooks + 1] = { event = event, name = name }
end

local function onUI(id, event, value)
    if id == "shift_nav" and event == "change" then
        local idx = math.floor(tonumber(value) or 1)
        if SECTIONS[idx] then setSection(SECTIONS[idx]); S.lastRefresh = 0 end
        return
    end
    if id == WIN and event == "close" then Config.set("ShowWindow", false); return end
    if id == "shift_retry" and event == "click" then S.retryAuth = true; return end
    local handler = ui.handlers[id]
    if handler then
        local ok, err = pcall(handler, event, value)
        if not ok then addLog("Errors", "UI " .. id .. ": " .. tostring(err)) end
    end
end

HUB = { open = true, page = 1, offset = 0, built = false, rows = 6, sig = {}, items = {}, pos = 1, lastStat = "" }

HUB.setup = function()
    local function col(r, g, b, a) return (b * 16777216) + (g * 65536) + (r * 256) + (a or 255) end
    local BG, SIDE, CARD = col(12, 9, 28, 248), col(22, 15, 50, 250), col(32, 22, 70, 240)
    local PINK, CYAN, VIOLET = col(255, 60, 190), col(0, 225, 255), col(90, 60, 190)
    local CARDON, NAVON = col(0, 150, 190, 245), col(120, 30, 150, 250)
    local function set(id, p) Proton.Set(id, p) end
    local function on(v) return v and true or false end

    local function worldInfo()
        local ok, w = pcall(GetWorld)
        if ok and type(w) == "table" and w.name and w.name ~= "" then return tostring(w.name), (w.width or 0) .. "x" .. (w.height or 0) end
        return "none", "-"
    end

    local function T(label, get, setter) return { k = "t", t = label, get = get, set = setter } end
    local function B(label, fn) return { k = "b", t = label, fn = fn } end
    local function C(label, get, fn) return { k = "c", t = label, get = get, fn = fn } end
    local function N(label, get, step) return { k = "n", t = label, get = get, step = step } end
    local function H(text) return { k = "h", t = text } end
    local function Sx(fn) return { k = "s", t = fn } end
    local function cmd(c) return function() queueJob(0, function() runCommandLine(c) end) end end
    local function cfgT(label, key) return T(label, function() return cfg[key] end, function(v) Config.set(key, v) end) end

    HUB.pages = {
        { name = "Home", icon = 242, items = function()
            local wn, ws = worldInfo()
            local x, y = tilePosAny()
            return {
                H("STATUS"),
                Sx(function() local a, b = worldInfo(); return "`wWorld `c" .. a .. " `8(" .. b .. ")" end),
                Sx(function() local px, py = tilePosAny(); return "`wTile `c" .. tostring(px or "-") .. ", " .. tostring(py or "-") end),
                Sx(function() return "`wAccess `2" .. tostring(S.authStatus) end),
                Sx(function() return "`wUptime `c" .. fmtDuration(Script.GetTime() - S.startedAt) end),
                B("Open classic panel", function() showWindow(not cfg.ShowWindow) end),
                B("Command list", cmd("/shifthelp")),
                B("Discord: discord.gg/shiftpr", function() notify("Join SHIFT PROXY: discord.gg/shiftpr") end),
            }
        end },
        { name = "Cheats", icon = 18, items = function()
            local list = { H("CLIENT") }
            for _, t in ipairs(GENERAL) do
                list[#list + 1] = T(t.label:gsub("%s*%b()", ""), function() return cfg[t.key] end, function(v) setToggle(t.key, v) end)
            end
            list[#list + 1] = H("ZOOM AND DISPLAY")
            list[#list + 1] = T("Mod Zoom (re-enter world)", function() return SHIFTX.zoom end, function(v) SHIFTX.zoom = v; notify("Mod zoom " .. (v and "`2on" or "`4off") .. "`o, re-enter the world") end)
            list[#list + 1] = C("Zoom flag", function() return SHIFTX.zoomKey end, function() SHIFTX.zoomKey = (SHIFTX.zoomKey == "mstate") and "smstate" or "mstate" end)
            list[#list + 1] = cfgT("Click display to take", "FastDisp")
            list[#list + 1] = T("Hop to reach far displays", function() return DSP.hop end, function(v) DSP.hop = v end)
            list[#list + 1] = T("Announce gems on punch", function() return SHIFTX.gemCount end, function(v) SHIFTX.gemCount = v end)
            list[#list + 1] = cfgT("Gem numbers on tiles", "GemTileOverlay")
            list[#list + 1] = H("DROPS")
            list[#list + 1] = cfgT("Fast drop", "FastDrop")
            list[#list + 1] = cfgT("Fast trash", "FastTrash")
            list[#list + 1] = cfgT("Anti disconnect", "AntiDC")
            return list
        end },
        { name = "Move", icon = 32, items = function()
            return {
                H("PATHFINDER"),
                T("Tap to pathfind", function() return PF end, function(v) PF = v; if not v then PFX.stop(true) end end),
                C("Mode", function() return PFX.mode end, function()
                    local order = { "smart", "walk", "fly", "astar" }
                    for i, m in ipairs(order) do if m == PFX.mode then PFX.mode = order[i % #order + 1]; return end end
                    PFX.mode = "smart"
                end),
                N("Fly speed", function() return PFX.flySpeed end, function(d) PFX.flySpeed = math.max(80, math.min(1200, PFX.flySpeed + d * 40)) end),
                N("Hop length", function() return PFX.hopLen end, function(d) PFX.hopLen = math.max(8, math.min(60, PFX.hopLen + d * 4)) end),
                Sx(function() return "`wState `c" .. ((PFX.job and ("hop to " .. tostring(PFX.job.hx) .. "," .. tostring(PFX.job.hy) .. " (" .. PFX.job.stage .. ")")) or (PFX.active and "stepping" or "idle")) end),
                B("Stop moving", function() PFX.stop(false) end),
            }
        end },
        { name = "PTHT", icon = 5638, items = function()
            return {
                H("AUTO PTHT"),
                Sx(function() return "`w" .. (PT.on and "`2RUNNING " or "`4STOPPED ") .. "`8| `c" .. PT.status .. " `8| `w" .. PT.count .. " done" end),
                B(PT.on and "Stop PTHT" or "Start PTHT", function() queueJob(0, function() if PT.on then PT.stop("stopped") else PT.start() end end) end),
                B("Pick seed (tap a tree)", function() PT.pick = true; notify("`9PTHT: tap a planted tree to set the seed") end),
                Sx(function() return "`wSeed `c" .. PT.seedName() end),
                B("Row = my current row", function() local _, ty = tilePos(); if ty then PT.bottomY = ty; notify("PTHT bottom row " .. ty) end end),
                Sx(function() return "`wBottom row `c" .. tostring(PT.bottomY or "my row") end),
                N("Reach (tiles)", function() return PT.reach end, function(d) PT.reach = math.max(1, math.min(30, PT.reach + d)) end),
                N("Plant delay ms", function() return PT.plantMs end, function(d) PT.plantMs = math.max(30, math.min(1000, PT.plantMs + d * 10)) end),
                N("Harvest delay ms", function() return PT.harvestMs end, function(d) PT.harvestMs = math.max(30, math.min(2000, PT.harvestMs + d * 10)) end),
                T("Use Ultra World Spray", function() return PT.uws end, function(v) PT.uws = v end),
                N("UWS wait s", function() return math.floor(PT.uwsMs / 1000) end, function(d) PT.uwsMs = math.max(1000, math.min(60000, PT.uwsMs + d * 1000)) end),
                N("Target (0 = endless)", function() return PT.target end, function(d) PT.target = math.max(0, PT.target + d * 5) end),
                N("Missed tile tolerance", function() return PT.missTol end, function(d) PT.missTol = math.max(0, math.min(500, PT.missTol + d * 5)) end),
                C("Plant tool", function() return PT.tool > 0 and tostring(PT.tool) or "seed" end, function() PT.tool = (PT.tool == 5640) and 0 or 5640 end),
            }
        end },
        { name = "Auto", icon = 1796, items = function()
            return {
                H("AUTOMATION"),
                T("Auto Fish", function() return S.fish.enabled end, function(v) if v ~= S.fish.enabled then runCommandLine("/autofish") end end),
                cfgT("Auto Pull", "AutoPull"),
                T("AFK mode", function() return S.afkSince ~= 0 end, function(v) setAfk(v) end),
                T("Auto Spam", function() return cfg.SpamEnabled end, function(v) setSpam(v) end),
                B("Auto SB panel", cmd("/sbui")),
                Sx(function() return "`wSB `c" .. (S.sb.running and "running" or "stopped") .. " `8| `wSDB `c" .. (S.sdb.running and "running" or "stopped") end),
                B("Start SDB", cmd("/sdbstart")),
                B("Stop SDB", cmd("/sdbstop")),
                H("HOSTING"),
                B("BTK / BJ help", cmd("/btkhelp")),
                B("Host BTK", cmd("/btk")),
                B("Host BJ", cmd("/bj")),
            }
        end },
        { name = "Casino", icon = 7188, items = function()
            return {
                H("CASINO"),
                C("Spin reader", function() return CASINO_MODES[cfg.CasinoMode + 1] end, function() Config.set("CasinoMode", (cfg.CasinoMode + 1) % #CASINO_MODES) end),
                C("Format", function() return tostring(cfg.CasinoFormat) end, function() Config.set("CasinoFormat", cfg.CasinoFormat % 2 + 1) end),
                H("WRENCH"),
                C("Wrench mode", function() return WRENCH_LABELS[cfg.WrenchMode + 1] end, function() Config.set("WrenchMode", (cfg.WrenchMode + 1) % #WRENCH_LABELS) end),
                cfgT("Body wrench", "BodyWrench"),
                cfgT("Donate mode", "DonateMode"),
            }
        end },
        { name = "Logs", icon = 11550, items = function()
            local list = { H("LATEST") }
            for i = 1, 5 do
                local e = LOGS.General[i]
                if e then list[#list + 1] = Sx(function() local g = LOGS.General[i]; return g and ("`8" .. g.at .. " `w" .. stripColor(g.msg):sub(1, 48)) or "" end) end
            end
            list[#list + 1] = H("ERRORS")
            for i = 1, 3 do
                if LOGS.Errors[i] then list[#list + 1] = Sx(function() local g = LOGS.Errors[i]; return g and ("`4" .. stripColor(g.msg):sub(1, 52)) or "" end) end
            end
            return list
        end },
    }

    local function geometry()
        local sc = Client.GetScreen()
        local sw, sh = sc.width, sc.height
        local W = math.floor(math.min(sw - 8, math.max(400, math.min(sw * 0.82, 600))))
        local Hh = math.floor(math.min(sh - 8, math.max(280, math.min(sh * 0.88, 420))))
        HUB.sw, HUB.sh, HUB.W, HUB.H = sw, sh, W, Hh
        HUB.side, HUB.head, HUB.foot = 108, 58, 40
        HUB.rows = math.max(3, math.min(8, math.floor((Hh - HUB.head - HUB.foot - 12) / 34)))
    end

    local function origin()
        if HUB.pos == 1 then return 8, 8 end
        if HUB.pos == 2 then return HUB.sw - HUB.W - 8, 8 end
        return math.floor((HUB.sw - HUB.W) / 2), math.floor((HUB.sh - HUB.H) / 2)
    end

    function HUB.build()
        geometry()
        local W, Hh, side, head, foot = HUB.W, HUB.H, HUB.side, HUB.head, HUB.foot
        local ox, oy = origin()
        Proton.Panel("hub", { x = ox, y = oy, width = W, height = Hh, color = BG, borderColor = PINK })
        Proton.Panel("hub_g1", { parent = "hub", x = 0, y = 0, width = W, height = 4, color = PINK })
        Proton.Panel("hub_g2", { parent = "hub", x = 0, y = Hh - 4, width = W, height = 4, color = CYAN })
        Proton.Animate("hub_g1", { property = "alpha", alpha = 0.25, duration = 1600, loop = "pingpong" })
        Proton.Animate("hub_g2", { property = "alpha", alpha = 0.25, duration = 1900, loop = "pingpong" })
        Proton.Text("hub_title", { parent = "hub", x = 14, y = 9, text = "`pSHIFT `cPROXY", fontScale = 0.95 })
        Proton.Text("hub_sub", { parent = "hub", x = 16, y = 38, text = "`wdiscord.gg/shiftpr  `8v" .. SHIFT.version, fontScale = 0.42 })
        Proton.Text("hub_stat", { parent = "hub", x = W - 250, y = 18, text = "", fontScale = 0.45 })
        Proton.Button("hub_close", { parent = "hub", x = W - 40, y = 10, width = 30, height = 30, text = "X", fontScale = 0.6, color = CARD, borderColor = PINK })
        Proton.Button("hub_launch", { x = 6, y = math.floor(HUB.sh * 0.4), width = 46, height = 46, text = "S", fontScale = 0.9, color = NAVON, borderColor = CYAN, visible = false })
        Proton.Panel("hub_side", { parent = "hub", x = 8, y = head, width = side, height = Hh - head - foot, color = SIDE, borderColor = VIOLET })
        for i, pg in ipairs(HUB.pages) do
            local y = head + 8 + (i - 1) * 34
            Proton.Button("nav" .. i, { parent = "hub", x = 14, y = y, width = side - 12, height = 30, text = "      " .. pg.name, fontScale = 0.5, color = CARD, borderColor = VIOLET })
            Proton.Item("navi" .. i, { parent = "hub", x = 20, y = y + 5, itemID = pg.icon, frameType = -1, scaleX = 0.6, scaleY = 0.6 })
        end
        local x0, cw = side + 20, W - side - 32
        HUB.x0, HUB.cw = x0, cw
        for r = 1, HUB.rows do
            local y = head + 4 + (r - 1) * 34
            Proton.Panel("r" .. r .. "c", { parent = "hub", x = x0, y = y, width = cw, height = 30, color = CARD, borderColor = VIOLET, visible = false })
            Proton.Text("r" .. r .. "t", { parent = "hub", x = x0 + 10, y = y + 9, text = "", fontScale = 0.52, visible = false })
            Proton.Text("r" .. r .. "v", { parent = "hub", x = x0 + cw - 78, y = y + 9, text = "", fontScale = 0.52, visible = false })
            Proton.Checkbox("r" .. r .. "k", { parent = "hub", x = x0 + cw - 38, y = y + 3, text = "", checked = false, visible = false })
            Proton.Button("r" .. r .. "b", { parent = "hub", x = x0, y = y, width = cw, height = 30, text = "", fontScale = 0.52, color = CARDON, borderColor = CYAN, visible = false })
            Proton.Button("r" .. r .. "m", { parent = "hub", x = x0 + cw - 112, y = y + 2, width = 28, height = 26, text = "-", fontScale = 0.6, color = NAVON, borderColor = PINK, visible = false })
            Proton.Button("r" .. r .. "p", { parent = "hub", x = x0 + cw - 34, y = y + 2, width = 28, height = 26, text = "+", fontScale = 0.6, color = NAVON, borderColor = PINK, visible = false })
        end
        local fy = Hh - foot + 6
        Proton.Button("hub_prev", { parent = "hub", x = x0, y = fy, width = 60, height = 28, text = "< Prev", fontScale = 0.45, color = CARD, borderColor = VIOLET })
        Proton.Button("hub_next", { parent = "hub", x = x0 + 68, y = fy, width = 60, height = 28, text = "Next >", fontScale = 0.45, color = CARD, borderColor = VIOLET })
        Proton.Text("hub_page", { parent = "hub", x = x0 + 138, y = fy + 8, text = "", fontScale = 0.45 })
        Proton.Button("hub_move", { parent = "hub", x = x0 + cw - 150, y = fy, width = 70, height = 28, text = "Move", fontScale = 0.45, color = CARD, borderColor = CYAN })
        Proton.Button("hub_classic", { parent = "hub", x = x0 + cw - 74, y = fy, width = 74, height = 28, text = "Classic", fontScale = 0.45, color = CARD, borderColor = PINK })
        Script.Off("OnProtonEvent", "shift_hub")
        Script.On("OnProtonEvent", "shift_hub", HUB.onEvent)
        S.hooks[#S.hooks + 1] = { event = "OnProtonEvent", name = "shift_hub" }
        HUB.built, HUB.sig = true, {}
        HUB.render()
        HUB.show(HUB.open)
    end

    function HUB.destroy()
        HUB.built = false
        Script.Off("OnProtonEvent", "shift_hub")
        Proton.Clear()
    end

    function HUB.show(v)
        HUB.open = v
        set("hub", { visible = v, recursive = true })
        set("hub_launch", { visible = not v })
        if v then HUB.sig = {}; HUB.render() end
    end

    function HUB.paint(r, it)
        local base = "r" .. r
        local sig
        if not it then sig = "nil"
        elseif it.k == "h" then sig = "h" .. it.t
        elseif it.k == "s" then local ok, s = pcall(it.t); sig = "s" .. (ok and tostring(s) or "?")
        elseif it.k == "t" then local ok, v = pcall(it.get); sig = "t" .. it.t .. tostring(ok and on(v))
        elseif it.k == "c" then local ok, v = pcall(it.get); sig = "c" .. it.t .. tostring(ok and v)
        elseif it.k == "n" then local ok, v = pcall(it.get); sig = "n" .. it.t .. tostring(ok and v)
        else sig = "b" .. it.t end
        if HUB.sig[r] == sig then return end
        HUB.sig[r] = sig
        local function vis(suffix, v) set(base .. suffix, { visible = v }) end
        if not it then
            for _, s in ipairs({ "c", "t", "v", "k", "b", "m", "p" }) do vis(s, false) end
            return
        end
        local k = it.k
        vis("c", k ~= "b" and k ~= "c")
        vis("t", k == "h" or k == "s" or k == "t" or k == "n")
        vis("v", k == "n")
        vis("k", k == "t")
        vis("b", k == "b" or k == "c")
        vis("m", k == "n")
        vis("p", k == "n")
        if k == "h" then
            set(base .. "t", { text = "`p" .. it.t })
            set(base .. "c", { color = col(60, 20, 100, 240) })
        elseif k == "s" then
            local ok, s = pcall(it.t)
            set(base .. "t", { text = ok and tostring(s) or "" })
            set(base .. "c", { color = CARD })
        elseif k == "t" then
            local ok, v = pcall(it.get)
            set(base .. "t", { text = "`w" .. it.t })
            set(base .. "k", { checked = ok and on(v) })
            set(base .. "c", { color = (ok and v) and col(10, 70, 90, 240) or CARD })
        elseif k == "b" then
            set(base .. "b", { text = it.t })
        elseif k == "c" then
            local ok, v = pcall(it.get)
            set(base .. "b", { text = it.t .. ":  " .. tostring(ok and v or "?") })
        elseif k == "n" then
            local ok, v = pcall(it.get)
            set(base .. "t", { text = "`w" .. it.t })
            set(base .. "v", { text = "`c" .. tostring(ok and v or "?") })
            set(base .. "c", { color = CARD })
        end
    end

    function HUB.render()
        if not HUB.built then return end
        local pg = HUB.pages[HUB.page]
        local ok, items = pcall(pg.items)
        HUB.items = ok and items or {}
        local per = HUB.rows
        local n = #HUB.items
        if HUB.offset >= n then HUB.offset = math.max(0, n - per) end
        for r = 1, per do HUB.paint(r, HUB.items[HUB.offset + r]) end
        for i = 1, #HUB.pages do set("nav" .. i, { color = (i == HUB.page) and NAVON or CARD }) end
        local pages = math.max(1, math.ceil(n / per))
        set("hub_page", { text = "`8" .. pg.name .. "  " .. (math.floor(HUB.offset / per) + 1) .. "/" .. pages })
    end

    function HUB.refresh()
        if not HUB.built or not HUB.open then return end
        local wn = worldInfo()
        local x, y = tilePosAny()
        local stat = "`8" .. wn .. "  `w" .. tostring(x or "-") .. "," .. tostring(y or "-")
        if stat ~= HUB.lastStat then HUB.lastStat = stat; set("hub_stat", { text = stat }) end
        HUB.render()
    end

    function HUB.onEvent(id, event, value)
        if not HUB.built then return end
        if event ~= "click" and event ~= "change" then return end
        if id == "hub_close" then HUB.show(false); return end
        if id == "hub_launch" then HUB.show(true); return end
        local nav = tonumber(id:match("^nav(%d+)$"))
        if nav and HUB.pages[nav] and event == "click" then HUB.page, HUB.offset, HUB.sig = nav, 0, {}; HUB.render(); return end
        if id == "hub_prev" then HUB.offset = math.max(0, HUB.offset - HUB.rows); HUB.sig = {}; HUB.render(); return end
        if id == "hub_next" then
            if HUB.offset + HUB.rows < #HUB.items then HUB.offset = HUB.offset + HUB.rows end
            HUB.sig = {}; HUB.render(); return
        end
        if id == "hub_move" then
            HUB.pos = HUB.pos % 3 + 1
            local ox, oy = origin()
            set("hub", { x = ox, y = oy })
            return
        end
        if id == "hub_classic" then showWindow(not cfg.ShowWindow); return end
        local r, kind = id:match("^r(%d+)([kbmp])$")
        r = tonumber(r)
        local it = r and HUB.items[HUB.offset + r]
        if not it then return end
        local ok, err
        if kind == "k" and it.k == "t" and event == "change" then ok, err = pcall(it.set, tonumber(value) == 1 or value == true)
        elseif kind == "b" and event == "click" then ok, err = pcall(it.fn)
        elseif (kind == "m" or kind == "p") and event == "click" and it.k == "n" then ok, err = pcall(it.step, kind == "p" and 1 or -1)
        else return end
        if not ok then addLog("Errors", "Hub " .. tostring(it.t) .. ": " .. tostring(err)) end
        HUB.sig = {}
        HUB.render()
    end

    function HUB.inside(sx, sy)
        if not HUB.built then return false end
        if HUB.open then
            local ox, oy = origin()
            return sx >= ox and sx <= ox + HUB.W and sy >= oy and sy <= oy + HUB.H
        end
        local ly = math.floor(HUB.sh * 0.4)
        return sx >= 6 and sx <= 52 and sy >= ly and sy <= ly + 46
    end

    registerCommand("hub", "/hub", "Show or hide the SHIFT HUB menu.", function()
        if not HUB.built then notify("`4Hub is not ready yet."); return end
        HUB.show(not HUB.open)
    end)
end
HUB.setup()

function HUB.safeBuild()
    local ok, err = pcall(HUB.build)
    if not ok then
        addLog("Errors", "Hub: " .. tostring(err))
        say("`4Hub failed to build: " .. tostring(err))
    end
end


local function cleanup()
    if S.btk and S.btk.ch then S.btk.ch.active = false end
    if S.btk and S.btk.auto then S.btk.auto.on = false end
    if BUY then BUY.active = false end
    if PFX then PFX.stop(true) end
    COLLECT.reset(); TEL.autoUntil = 0; ZM.restoreAll(); SPD.restore()
    S.fish.enabled, S.mag.running = false, false
    cfg.SpamEnabled, S.sb.running, S.sdb.running = false, false, false
    pcall(SHIFTSB.stop)
    setAfk(false)
    for _, t in ipairs(GENERAL) do if t.apply and cfg[t.key] then pcall(t.apply, false) end end
    for _, h in ipairs(S.hooks) do pcall(Script.Off, h.event, h.name) end
    pcall(Script.Off, "OnUI", "shiftsb_ui")
    pcall(Script.Off, "OnVariant", "shiftsb_watch")
    S.hooks = {}
    pcall(UI.Clear)
    pcall(Render.Clear)
    if PT then PT.on = false end
    pcall(HUB.destroy)
    say("`4Shift Proxy unloaded.")
end

say("Starting " .. SHIFT.name .. " " .. SHIFT.edition .. " v" .. SHIFT.version .. "...")
registerHook("OnUI", "shift_ui", onUI)

UI.Window("shift_lock", { title = "SHIFT PROXY  |  " .. SHIFT.edition, x = 20, y = 70, width = 380, height = 150 })
UI.Create("text", "shift_lock_status", { parent = "shift_lock", text = "Authorization: " .. S.authStatus })
UI.Create("button", "shift_retry", { parent = "shift_lock", text = "Retry verification", width = 200 })
drawOverlay()

while not S.authorized and not S.unloaded do
    local ok, status = verifyWhitelist()
    S.authStatus = status
    UI.Set("shift_lock_status", { text = "Authorization: " .. status })
    drawOverlay()
    if ok then
        S.authorized = true; SAY.console = false
        COLLECT.enterWorld()
        AP.loadNames()
    else
        say("`4Access not granted: " .. status)
        S.retryAuth = false
        while not S.retryAuth and not S.unloaded do Sleep(250) end
    end
end

if S.unloaded then cleanup(); KillMe(); return end

UI.Remove("shift_lock")
buildUI()
showWindow(cfg.ShowWindow)
HUB.safeBuild()
setSection("Welcome")

registerHook("OnSendPacket",            "shift_send", onSendPacket)
registerHook("OnSendPacketRaw",         "shift_raw",  onSendPacketRaw)
registerHook("OnVariant",               "shift_var",  onVariant)
registerHook("OnInput",                 "shift_input", function(kind, sx, sy)
    WR.onInput(kind, sx, sy)
    pfTap(kind, sx, sy)
end)
registerHook("OnWorldChanged",          "shift_world", function(current)
    COLLECT.enterWorld()
    queueJob(0, function() BK.onWorld(current) end)
end)
pcall(BK.onWorld)
registerHook("OnDialogResult",          "shift_dlg",  function(text) pcall(MENU.handle, text) end)
registerHook("ProcessTankUpdatePacket", "shift_tank", onTankUpdate)

say("`2Authorized. `wType `b/hub `wfor the SHIFT HUB, `b/shift `wfor the dialog menu, `b/imgui `wfor the classic panel, `b/btkhelp `wfor BTK/BJ.")
OUT.send("Injected Shift Proxy")
addLog("General", "Shift Proxy " .. SHIFT.edition .. " started.")

while not S.unloaded do
    Sleep(50)
    local now = Script.GetTime()
    pcall(tilePos)

    do
        local due, kept, n = {}, 0, #jobs
        for i = 1, n do
            local j = jobs[i]
            if now >= j.at then due[#due + 1] = j else kept = kept + 1; jobs[kept] = j end
        end
        for i = kept + 1, n do jobs[i] = nil end
        for _, job in ipairs(due) do
            local ok, err = pcall(job.fn)
            if not ok then addLog("Errors", "Queued action failed: " .. tostring(err)) end
        end
    end

    local okB, errB = pcall(function() spamTick(now); broadcastTick(now) end)
    if not okB then addLog("Errors", "Spam/Broadcast: " .. tostring(errB)); cfg.SpamEnabled = false; S.sb.running = false; S.sdb.running = false end
    local okS, errS = pcall(SHIFTSB.loop)
    if not okS then addLog("Errors", "Auto SB: " .. tostring(errS)); SHIFTSB.stop() end
    local okF, errF = pcall(fishTick, now)
    if not okF then addLog("Errors", "Auto Fish: " .. tostring(errF)); S.fish.enabled = false end
    pcall(antiDcTick, now)
    pcall(OUT.pump)
    pcall(COLLECT.pump)
    pcall(SPD.tick)
    pcall(BK.autoTick, now)
    pcall(BK.bj21Tick, now)
    pcall(PFX.tick, now)
    pcall(PT.tick, now)
    pcall(GP.tick, now)
    pcall(showXYTick)
    local okM, errM = pcall(magTick, now)
    if not okM then addLog("Errors", "Magplant: " .. tostring(errM)); S.mag.running = false end

    if now - S.lastRefresh > 500 then
        S.lastRefresh = now
        updateLiveText()
        pcall(HUB.refresh)
        S.logDirty = false
    end
    if now - S.lastRender > 120 then
        S.lastRender = now
        drawOverlay()
    end
end

cleanup()
KillMe()
