-- StinkyFart: the base the fart system runs on - events, names, the guild roster, a tiny
-- synced "fart" store, slash commands and the main window that holds the leaderboard.
local ADDON, S = ...

local function Meta(a, k) local f = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata; return f and f(a, k) end
local function IsSecret(v) return issecretvalue ~= nil and issecretvalue(v) end

S.version = Meta(ADDON, "Version") or "?"
S.active = false               -- true once the player has logged in
S.db = { global = {} }         -- look settings (theme, font) - StinkyFartDB.ui once loaded
S.ACCENT_HEX = "40a640"
S.notifyActions = {}
S.roster = { byName = {}, list = {} }
S.users = {}

---------------------------------------------------------------------------
-- Events and messages
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
local handlers, bus = {}, {}
local ALWAYS = { ADDON_LOADED = true }
function S.report(err) local h = geterrorhandler and geterrorhandler(); if h then h(err) else print(err) end end
function S:On(event, fn)
  if not handlers[event] then handlers[event] = {}; pcall(ev.RegisterEvent, ev, event) end
  table.insert(handlers[event], fn)
end
ev:SetScript("OnEvent", function(_, event, ...)
  local list = handlers[event]
  if not list then return end
  for i = 1, #list do
    if S.active or ALWAYS[event] or (event == "PLAYER_LOGIN" and i == 1) then
      local ok, err = pcall(list[i], event, ...)
      if not ok then S.report(err) end
    end
  end
end)
function S:Listen(msg, fn) bus[msg] = bus[msg] or {}; table.insert(bus[msg], fn) end
function S:Fire(msg, ...)
  if not S.active then return end
  for _, fn in ipairs(bus[msg] or {}) do local ok, err = pcall(fn, ...); if not ok then S.report(err) end end
end

---------------------------------------------------------------------------
-- Small helpers
---------------------------------------------------------------------------
function S:Print(msg) local f = DEFAULT_CHAT_FRAME or ChatFrame1; if f then f:AddMessage("|cff40a640[StinkyFart]|r " .. tostring(msg)) end end
function S:Debug(...) if S.db.global.debug then S:Print("|cff888888[debug]|r " .. strjoin(" ", tostringall(...))) end end
function S.Trim(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end
function S.Now() return (GetServerTime and GetServerTime()) or time() end
function S.Count(t) local n = 0; for _ in pairs(t or {}) do n = n + 1 end return n end

-- Names: just the character name, never the realm. (On WoW Forever every client adds
-- its OWN realm to names, so the realm part differs from player to player.)
function S.Full(name)
  if not name or IsSecret(name) then return nil end
  name = S.Trim(name)
  if name == "" then return nil end
  return name:match("^(.-)%-[^%-]+$") or name
end
S.Short = S.Full
S.Canon = S.Full
function S.SameName(a, b) return a ~= nil and b ~= nil and S.Full(a) == S.Full(b) end

function S.ClassHex(cf)
  local c = cf and (CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS or {})[cf]
  if not c then return "bbbbbb" end
  return string.format("%02x%02x%02x", math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5), math.floor(c.b * 255 + 0.5))
end
function S:Member(name) return name and self.roster.byName[S.Full(name)] end
function S:IsMember(name) return S:Member(name) ~= nil end
function S:MainOf(name) return S.Full(name) end
function S:ColorName(name)
  if not name then return "?" end
  local m = S:Member(name)
  return "|cff" .. S.ClassHex(m and m.classFile) .. S.Full(name) .. "|r"
end

---------------------------------------------------------------------------
-- Guild roster
---------------------------------------------------------------------------
local guildReady = false
local function readRoster()
  if not IsInGuild or not IsInGuild() then return end
  local by, list = {}, {}
  for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
    local nm, rank, rankIndex, level, class, zone, _, _, online, _, classFile = GetGuildRosterInfo(i)
    nm = S.Full(nm)
    if nm then
      local m = { name = nm, rank = rank, rankIndex = rankIndex, level = level, class = class, classFile = classFile, online = online, zone = zone }
      by[nm] = m; list[#list + 1] = m
    end
  end
  if #list == 0 then return end
  S.roster.byName, S.roster.list = by, list
  S:Fire("ROSTER")
  if not guildReady then guildReady = true; S:Fire("GUILD_READY") end
end
local lastAsk = 0
local function askRoster()
  if GetTime() - lastAsk < 10 then return end
  lastAsk = GetTime()
  if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster() elseif GuildRoster then GuildRoster() end
end
S:On("GUILD_ROSTER_UPDATE", readRoster)
S:On("PLAYER_GUILD_UPDATE", function() askRoster() end)

---------------------------------------------------------------------------
-- The synced "fart" store: one record per character with their lifetime numbers,
-- so everyone can see everyone's Fart Honor and rank. Shared over the same addon
-- channel as the leaderboard.
---------------------------------------------------------------------------
local PREFIX = "STNKFART"
function S:Data(store)
  if not S.G then return {} end
  S.G.stores[store] = S.G.stores[store] or {}
  return S.G.stores[store]
end
function S:Get(store, key) local r = key and S:Data(store)[S.Full(key) or key]; if r and not r._d then return r end end
function S:Each(store)
  local data, k = S:Data(store), nil
  return function()
    local r
    repeat k, r = next(data, k) until k == nil or not r._d
    return k, r
  end
end

-- wire format (tab separated, fits one message): F:acct total count week kills dis won topClass topClassN nem nemN name
--   + (optional - older readers ignore them) season sFarts sPlace sBadge peak cbadge flair badges wdis eq title fx sKB wkb kbT ct
local SEND = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
local function sendFart(rec)
  if not SEND or not IsInGuild() or S.testMode then return end      -- (testing sandbox: nothing goes to the guild)
  local function s(v) return tostring(v or ""):gsub("\t", " ") end
  local msg = "F:" .. table.concat({ s(rec.acct), s(rec.total), s(rec.count), s(rec.week), s(rec.kills), s(rec.dis), s(rec.won),
    s(rec.topClass), s(rec.topClassN), s(rec.nem):sub(1, 40), s(rec.nemN), s(rec.name):sub(1, 40),
    s(rec.season), s(rec.sFarts), s(rec.sPlace), s(rec.sBadge), s(rec.peak), s(rec.cbadge), s(rec.flair), s(rec.badges):sub(1, 40), s(rec.wdis), s(rec.eq):sub(1, 3), s(rec.title):sub(1, 4), s(rec.fx), s(rec.sKB), s(rec.wkb), s(rec.kbT), s(rec.ct):sub(1, 3) }, "\t")
  if #msg > 250 then msg = msg:sub(1, 250) end
  pcall(SEND, PREFIX, msg, "GUILD")
end
function S:Put(store, key, rec)
  if not S.G then return end
  rec._t = S.Now(); rec._b = S.me
  S:Data(store)[S.Full(key)] = rec
  if store == "fart" then sendFart(rec) end
  S:Fire("STORE", store, key, rec)
end
local function num(v) return tonumber(v) end
local function readFart(text, sender)
  local p = {}
  for piece in (text .. "\t"):gmatch("([^\t]*)\t") do p[#p + 1] = piece end
  if #p < 12 then return end
  local who = S.Full(sender)
  if not who or who == S.me then return end
  local function str(v) return (v ~= nil and v ~= "") and v or nil end
  local rec = { who = who, acct = str(p[1]), total = num(p[2]) or 0, count = num(p[3]) or 0, week = num(p[4]), kills = num(p[5]), dis = num(p[6]),
    won = num(p[7]), topClass = str(p[8]), topClassN = num(p[9]), nem = str(p[10]), nemN = num(p[11]), name = str(p[12]), _t = S.Now(), _b = who,
    season = num(p[13]), sFarts = num(p[14]), sPlace = num(p[15]), sBadge = num(p[16]), peak = num(p[17]), cbadge = num(p[18]), flair = num(p[19]), badges = str(p[20]), wdis = num(p[21]), eq = str(p[22]), title = str(p[23]), fx = num(p[24]), sKB = num(p[25]), wkb = num(p[26]), kbT = num(p[27]), ct = str(p[28]) }
  S:Data("fart")[who] = rec
  S.users[who] = { seen = GetTime() }
  S:Fire("STORE", "fart", who, rec)
  S:Fire("FART")
end
S:On("CHAT_MSG_ADDON", function(_, prefix, text, chan, sender)
  if IsSecret(prefix) or IsSecret(text) or IsSecret(sender) then return end
  if prefix ~= PREFIX or chan ~= "GUILD" or type(text) ~= "string" then return end
  if text:sub(1, 2) == "F:" then readFart(text:sub(3), sender)
  elseif text == "R" then
    -- someone asked for scores: send our lifetime record too (for their Fart Honor list)
    C_Timer.After(1 + math.random() * 5, function() local r = S.me and S:Get("fart", S.me); if r then sendFart(r) end end)
  end
end)

---------------------------------------------------------------------------
-- Notifications (rank promotions): a message in chat and across the screen
---------------------------------------------------------------------------
function S:Notify(key, n)
  if not n then return end
  S:Print("|cff9dff5e" .. (n.title or "") .. "|r " .. (n.text or ""))
end

---------------------------------------------------------------------------
-- Slash commands: /sf, /stinkyfart, and /fartboard (Leaderboard.lua)
---------------------------------------------------------------------------
local commands = {}
function S:AddCommand(cmd, args, desc, fn) commands[cmd] = { args = args, desc = desc, fn = fn } end
local function slash(msg)
  if not S.active then return end
  local cmd, rest = S.Trim(msg):match("^(%S*)%s*(.-)$")
  cmd = (cmd or ""):lower()
  if cmd == "" then if S.ShowMain then S:ShowMain("leaderboard") end return end
  local c = commands[cmd]
  if c then c.fn(rest) return end
  if commands.fart then commands.fart.fn(msg) return end
end
SLASH_STINKYFARTSA1, SLASH_STINKYFARTSA2 = "/sf", "/stinkyfart"
SlashCmdList.STINKYFARTSA = slash
S:AddCommand("help", "", "List commands", function()
  S:Print("Commands:")
  for k, c in pairs(commands) do if not c.hidden then print("  |cffffff00/sf " .. k .. (c.args ~= "" and (" " .. c.args) or "") .. "|r - " .. (c.desc or "")) end end
end)
function S:HideCommand(cmd) if commands[cmd] then commands[cmd].hidden = true end end

---------------------------------------------------------------------------
-- Main window: holds the leaderboard tab (This week, History, Kill log, Kill stats,
-- Ranks, Rewards, Badges, Settings)
---------------------------------------------------------------------------
S.tabs, S.tabsById = {}, {}
S.CW, S.CH = 760, 500
function S:AddTab(id, label, build, refresh) local t = { id = id, label = label, build = build, refresh = refresh }; S.tabs[#S.tabs + 1] = t; S.tabsById[id] = t end
local main
local function buildMain()
  local UI = S.UI
  main = UI:Window("StinkyFart_Main", "StinkyFart - Fart Leaderboard", S.CW + 40, S.CH + 64)
  main:SetFrameStrata("HIGH")
  main.content = CreateFrame("Frame", nil, main)
  main.content:SetPoint("TOPLEFT", 20, -44); main.content:SetSize(S.CW, S.CH)
  main.ver = UI:Text(main, "|cff666666StinkyFart " .. S.version .. "|r", "small", "RIGHT")
  main.ver:SetPoint("TOPRIGHT", -40, -10)
  if S.db.global.mainAt then
    main:ClearAllPoints(); main:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", S.db.global.mainAt[1], S.db.global.mainAt[2])
  end
  main:HookScript("OnDragStop", function(self) local l, t = self:GetLeft(), self:GetTop(); if l then S.db.global.mainAt = { l, t } end end)
  main:HookScript("OnShow", function() S:RefreshCurrent() end)
end
function S:ShowMain(id)
  if not S.active then return end
  if not main then buildMain() end
  local t = S.tabsById[id or "leaderboard"] or S.tabs[1]
  if not t then return end
  if not t.panel then
    t.panel = CreateFrame("Frame", nil, main.content); t.panel:SetAllPoints()
    local ok, err = pcall(t.build, t.panel); if not ok then S.report(err) end
  end
  for _, o in ipairs(S.tabs) do if o.panel then o.panel:SetShown(o == t) end end
  main.current = t
  main:Show(); main:Raise()
  S:RefreshCurrent()
end
function S:ToggleMain() if main and main:IsShown() then main:Hide() else S:ShowMain("leaderboard") end end
function S:RefreshCurrent()
  if not main or not main:IsShown() then return end
  local t = main.current
  if t and t.refresh and t.panel then local ok, err = pcall(t.refresh, t.panel); if not ok then S.report(err) end end
end

---------------------------------------------------------------------------
-- Start up
---------------------------------------------------------------------------
local function restoreSandbox(d)
  local b = d.testBackup
  if type(b) ~= "table" then d.testBackup = nil return end
  local skip = { ui = true, opt = true, testBackup = true }
  local function copy(v) if type(v) ~= "table" then return v end local t = {}; for k, x in pairs(v) do t[k] = copy(x) end return t end
  for k in pairs(d) do if not skip[k] and b[k] == nil then d[k] = nil end end
  for k, v in pairs(b) do d[k] = copy(v) end
  d.testBackup = nil
end
S:On("ADDON_LOADED", function(_, name)
  if name ~= ADDON then return end
  StinkyFartDB = type(StinkyFartDB) == "table" and StinkyFartDB or {}
  if StinkyFartDB.testBackup then restoreSandbox(StinkyFartDB) end       -- (leftover from testing: real data back)
  StinkyFartDB.ui = type(StinkyFartDB.ui) == "table" and StinkyFartDB.ui or {}
  StinkyFartDB.sa = type(StinkyFartDB.sa) == "table" and StinkyFartDB.sa or {}
  local sa = StinkyFartDB.sa
  sa.stores = type(sa.stores) == "table" and sa.stores or {}
  sa.loc = type(sa.loc) == "table" and sa.loc or {}
  S.db = { global = StinkyFartDB.ui }
  S.db.global.theme = S.db.global.theme or "horde"
end)

-- this is handler #1 for PLAYER_LOGIN: everything else starts after it
S:On("PLAYER_LOGIN", function()
  S.active = true
  S.G = StinkyFartDB.sa
  S.me = S.Full(UnitName("player"))
  if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
  elseif RegisterAddonMessagePrefix then RegisterAddonMessagePrefix(PREFIX) end
  if S.UI and S.UI.ApplyTheme then pcall(S.UI.ApplyTheme, S.UI) end
  askRoster()
  C_Timer.After(3, askRoster)
  C_Timer.NewTicker(60, function() lastAsk = 0; askRoster() end)
  S:Fire("LOGIN")
end)
