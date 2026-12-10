-- StinkyFart: the fart leaderboard.
--   * scores, lifetime total, weekly history and kill logs live in StinkyFartDB
--   * guild sync over the addon prefix STNKFART
--   * same rules: a fart for any enemy player dying nearby, a point only when you
--     get honor for it, 5 points in a minute pauses points for 5 minutes, one score
--     per account, weekly reset Tuesday 15:00 UTC with the finished week in History.
local _, S = ...
local UI = S.UI

local PREFIX      = "STNKFART"
local GUILD_NAME  = "STINKY"
local MODULE_VERSION = (S.version and S.version ~= "?") and S.version or "2.0"   -- told to the guild: older versions see an update is out
local MAX_HISTORY = 12
local MAX_OLD_LOGS    = 6
local MAX_LOG_ENTRIES = 5000
local BURST_COUNT     = 5
local BURST_WINDOW    = 60
local PAUSE_SECONDS   = 300
local HONOR_WINDOW    = 20
local TAG         = "|cff40a640[StinkyFart]|r "
local SOUND_DIR   = "Interface\\AddOns\\StinkyFart\\Media\\Farts\\"
local SOUND_COUNT = 7
local WEEK_ANCHOR  = 1793718000          -- Tue 2026-11-03 15:00 UTC (same as StinkyFart)
local WEEK_SECONDS = 604800

local RegisterPrefix = (C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) or RegisterAddonMessagePrefix
local RawSendMsg     = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
local SendMsg        = RawSendMsg and function(p, t, c, tg) pcall(RawSendMsg, p, t, c, tg) end
local function GetMeta(...) local f = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata; if f then return f(...) end end

local DEFAULTS = {
  locked = true, clickThrough = false, sound = true, soundRandom = true, soundChoice = 1,
  alpha = 0.95, accent = 3, bg = 6, font = 1, fontSize = 12, width = 340, height = 450,
  minimapHide = false, minimapAngle = 215,
}

local db, opt
local debugHonor = false

---------------------------------------------------------------------------
-- Helpers (same as StinkyFart)
---------------------------------------------------------------------------
local function IsSecret(v) return issecretvalue ~= nil and issecretvalue(v) end
-- (S.testTimeOffset: the testing panel can jump ahead to the next reset inside its sandbox)
local function Now() return ((GetServerTime and GetServerTime()) or time()) + (S.testTimeOffset or 0) end
local function InStinky()
  local guild = GetGuildInfo and GetGuildInfo("player")
  if guild == nil or IsSecret(guild) then return false end
  return guild:upper() == GUILD_NAME
end
S.FartInStinky = InStinky
local function CharFullName()
  local full = GetUnitName and GetUnitName("player", true)
  if full and not IsSecret(full) then return Ambiguate and Ambiguate(full, "short") or full end
  return UnitName("player") or "Unknown"
end
local function CleanName(n)
  n = tostring(n or ""):gsub("[:|]", ""):gsub("^%s+", ""):gsub("%s+$", "")
  if n == "" then n = "Unknown" end
  return n
end
local function FormatMMSS(s) s = math.max(0, math.floor(s)); return string.format("%d:%02d", math.floor(s / 60), s % 60) end
local function FormatDuration(s)
  if s < 0 then s = 0 end
  return string.format("%dd %dh %dm", math.floor(s / 86400), math.floor((s % 86400) / 3600), math.floor((s % 3600) / 60))
end

local lastSound
function S:PlayFart(force, idx)
  if not opt or not (force or opt.sound) then return end
  if not idx then
    if opt.soundRandom then
      idx = math.random(SOUND_COUNT)
      if SOUND_COUNT > 1 and idx == lastSound then idx = (idx % SOUND_COUNT) + 1 end
    else idx = opt.soundChoice or 1 end
  end
  lastSound = idx
  local ok, willPlay = pcall(PlaySoundFile, SOUND_DIR .. "Fart" .. idx .. ".ogg", "Master")
  if not ok or willPlay == false then pcall(PlaySoundFile, SOUND_DIR .. "fart.ogg", "Master") end
end

---------------------------------------------------------------------------
-- Versions + sync
---------------------------------------------------------------------------
local function VersionNum(v)
  local a, b, c = tostring(v):match("^(%d+)%.?(%d*)%.?(%d*)")
  return (tonumber(a) or 0) * 1000000 + (tonumber(b) or 0) * 1000 + (tonumber(c) or 0)
end

local function Broadcast(kind)
  if not db or not db.displayName or not db.accountId or S.testMode then return end
  if not InStinky() or not SendMsg then return end
  if kind == "S" then
    SendMsg(PREFIX, "S:" .. db.count .. ":" .. db.accountId .. ":" .. db.weekId .. ":" .. db.displayName, "GUILD")
  elseif kind == "V" then
    SendMsg(PREFIX, "V:" .. MODULE_VERSION, "GUILD")
  else
    SendMsg(PREFIX, kind, "GUILD")
  end
end

---------------------------------------------------------------------------
-- Weeks, history, kill logs
---------------------------------------------------------------------------
local function CurrentWeek() return math.floor((Now() - WEEK_ANCHOR) / WEEK_SECONDS) end
local function WeekLabel(weekId)
  local startT = WEEK_ANCHOR + weekId * WEEK_SECONDS
  return date("%b %d", startT) .. " - " .. date("%b %d", startT + WEEK_SECONDS)
end
S.FartWeekLabel = WeekLabel
S.FartCurrentWeek = function() return CurrentWeek() end
S.FartWeekStart = function(w) return WEEK_ANCHOR + w * WEEK_SECONDS end
S.FartHistory = function() return db and db.history or {} end
local function SecondsToReset() return WEEK_ANCHOR + (CurrentWeek() + 1) * WEEK_SECONDS - Now() end

local function EnsureKillLog()
  db.killLog = db.killLog or {}
  local cur = db.killLog[1]
  if not cur or cur.week ~= db.weekId then
    table.insert(db.killLog, 1, { week = db.weekId, startedAt = Now(), entries = {} })
    while #db.killLog > MAX_OLD_LOGS + 1 do table.remove(db.killLog) end
  end
  return db.killLog[1]
end

local function SnapshotWeek(weekId)
  local list = {}
  for key, d in pairs(db.board) do
    if d.week == weekId then list[#list + 1] = { key = key, name = d.name or key, count = d.count } end
  end
  if #list == 0 then return nil end
  table.sort(list, function(a, b) if a.count == b.count then return a.name < b.name end return a.count > b.count end)
  table.insert(db.history, 1, { week = weekId, entries = list })
  while #db.history > MAX_HISTORY do table.remove(db.history) end
  return list[1], list
end

local function changed() S:Fire("FART") end

local function CheckWeek()
  if not db then return end
  local cur = CurrentWeek()
  if cur <= db.weekId then return end
  db.board[db.accountId] = { name = db.displayName, count = db.count, week = db.weekId, seen = Now() }
  local winner, list = SnapshotWeek(db.weekId)
  -- badges, season rollover and the weekly recap work from this
  S:Fire("FART_WEEK_END", { week = db.weekId, newWeek = cur, count = db.count, kb = db.kbCount or 0, list = list or {} })
  db.weekId = cur
  db.count = 0
  db.kbCount = 0
  db.board = {}
  EnsureKillLog()
  if winner then
    print(TAG .. "Weekly reset! Last week's smelliest: |cffffd100" .. winner.name .. "|r with |cffffd100" .. winner.count .. "|r farts. See Leaderboard > History.")
  else
    print(TAG .. "Weekly reset! A new week of farting begins.")
  end
  Broadcast("S")
  changed()
end

---------------------------------------------------------------------------
-- Scoring
---------------------------------------------------------------------------
local hostileAlive, counted = {}, {}
local lastEmote, lastPrune = 0, 0

local function PauseRemaining()
  if not db or not db.pauseUntil then return 0 end
  local r = db.pauseUntil - Now()
  return r > 0 and r or 0
end
S.FartPauseRemaining = PauseRemaining

local function CheckPauseEnd()
  if db and db.pauseUntil and Now() >= db.pauseUntil then
    db.pauseUntil = nil
    db.recentAwards = {}
    print(TAG .. "Point collection has |cff40a640resumed|r. Go forth and fart!")
    changed()
  end
end
local function SchedulePauseEnd()
  local r = PauseRemaining()
  if r > 0 then C_Timer.After(r + 0.5, CheckPauseEnd) end
end

local function Award(name, kb)
  CheckWeek()
  db.count = db.count + 1
  db.total = (db.total or 0) + 1
  if kb then db.kbCount = (db.kbCount or 0) + 1; db.kbTotal = (db.kbTotal or 0) + 1 end
  print(TAG .. (kb and "|cffff9933Killing-blow fart|r on " or "Assisted fart on ") .. "|cffffd100" .. tostring(name) .. "|r! This week: |cffffd100" .. db.count .. "|r")
  Broadcast("S")
  changed()
end

local function TryScore(name, kb)
  CheckPauseEnd()
  if PauseRemaining() > 0 then return false end
  Award(name, kb)
  S:Fire("FART_SCORED", name, kb)
  local t = Now()
  local list = db.recentAwards
  list[#list + 1] = t
  while list[1] and t - list[1] > BURST_WINDOW do table.remove(list, 1) end
  if #list >= BURST_COUNT then
    db.pauseUntil = t + PAUSE_SECONDS
    db.recentAwards = {}
    print(TAG .. "|cffff6060" .. BURST_COUNT .. " farts in under a minute!|r Point collection is paused for " ..
      math.floor(PAUSE_SECONDS / 60) .. " minutes. You can still fart, but it won't count until it resumes.")
    SchedulePauseEnd()
    changed()
  end
  return true
end

local function GetLocation()
  local zone = GetRealZoneText and GetRealZoneText() or ""
  local sub = GetSubZoneText and GetSubZoneText() or ""
  if type(zone) ~= "string" or IsSecret(zone) then zone = "" end
  if type(sub) ~= "string" or IsSecret(sub) then sub = "" end
  local x, y
  if C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition then
    local ok, mapID = pcall(C_Map.GetBestMapForUnit, "player")
    if ok and mapID and not IsSecret(mapID) then
      local ok2, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
      if ok2 and pos and pos.GetXY then
        local px, py = pos:GetXY()
        if px and py and not IsSecret(px) and not IsSecret(py) then
          x = math.floor(px * 1000 + 0.5) / 10; y = math.floor(py * 1000 + 0.5) / 10
        end
      end
    end
  end
  return zone, sub, x, y
end

local function LogKill(name, info)
  local log = EnsureKillLog()
  local zone, sub, x, y = GetLocation()
  local entries = log.entries
  local entry = { t = Now(), who = name, zone = zone, sub = sub, x = x, y = y, by = CharFullName(), scored = false, reason = "no honor" }
  if info then entry.level, entry.class, entry.gid = info.level, info.class, info.gid end
  db.killsTotal = (db.killsTotal or 0) + 1
  entries[#entries + 1] = entry
  if #entries > MAX_LOG_ENTRIES then table.remove(entries, 1) end
  changed()
  return entry
end

-- honor matching: a death + honor for it = a point
S.__sfRecentNames = {}
S.__sfQuietUntil = 0
S.__sfSeenDeaths = {}
local pendingDeaths, pendingHonor = {}, {}
local honorTier, lastHonorT, lastHK, loginT = 0, 0, nil, 0
local function Prune(list)
  local now = GetTime()
  for i = #list, 1, -1 do if now - list[i].t > HONOR_WINDOW then table.remove(list, i) end end
end
local function Matches(death, honor)
  if not death.name or not honor.text then return true end
  return honor.text:find(death.name, 1, true) ~= nil
end
-- killing blows you landed (from the game's kill event), by victim GUID
local kbSeen = {}
local function wasKillingBlow(guid) return guid and kbSeen[guid] and GetTime() - kbSeen[guid] < 60 or false end
local function ResolvePair(death)
  local kb = wasKillingBlow(death.guid)
  local ok = TryScore(death.display, kb)
  if death.entry then
    death.entry.scored = ok and true or false
    death.entry.reason = (not ok) and "paused" or nil
    death.entry.kb = kb or nil
  end
  changed()
end
-- a death that never got honor within the window = a dishonorable fart
local function markDishonor(d)
  db.dishonor = (db.dishonor or 0) + 1
  S:Fire("FART_DISHONOR", d.name)
  if d.entry then d.entry.reason = "dishonorable fart"; d.entry.dishonor = true; d.entry.scored = false end
  changed()
end
local function expireDeaths(all)
  local now = GetTime()
  for i = #pendingDeaths, 1, -1 do
    local d = pendingDeaths[i]
    if all or now - d.t > HONOR_WINDOW then
      table.remove(pendingDeaths, i)
      markDishonor(d)
    end
  end
end
-- the game says the kill was dishonorable (or worth 0 honor): that death is a dishonorable fart now
local function OnDishonorText(text)
  local low = text:lower()
  for i, d in ipairs(pendingDeaths) do
    if not d.name or low:find(d.name, 1, true) then table.remove(pendingDeaths, i); markDishonor(d); return end
  end
  -- no death seen for it (an NPC got the kill, nameplate gone): log it from the message
  if UnitIsDeadOrGhost("player") then return end
  local who = text:match("^(.-) dies")
  local k = who and who ~= "" and who:lower()
  local now = GetTime()
  if k and S.__sfRecentNames[k] and now - S.__sfRecentNames[k] < 30 then return end
  if k then S.__sfRecentNames[k] = now end
  markDishonor({ name = k or nil, entry = LogKill(k and who or "an enemy player", nil) })
end
local function OnHonor(text)
  local honor = { t = GetTime(), text = text }
  expireDeaths()
  for i, d in ipairs(pendingDeaths) do
    if Matches(d, honor) then table.remove(pendingDeaths, i); ResolvePair(d); return end
  end
  pendingHonor[#pendingHonor + 1] = honor
end
local function HonorSignal(tier, text)
  local now = GetTime()
  if debugHonor then print(TAG .. "honor signal tier " .. tier .. ": " .. tostring(text or "(no text)")) end
  if tier < honorTier then return end
  if tier > honorTier then
    local sameKill = (now - lastHonorT) < 3
    honorTier = tier
    lastHonorT = now
    if sameKill then return end
  end
  lastHonorT = now
  OnHonor(tier == 1 and text and text:lower() or nil)
end
local function GetHK()
  if GetPVPLifetimeStats then
    local ok, hk = pcall(GetPVPLifetimeStats)
    if ok and type(hk) == "number" and not IsSecret(hk) then return hk end
  end
end
local function CheckHK()
  local hk = GetHK()
  if not hk then return end
  -- after any loading screen (hearth, portal, instance) the counter can read low and then jump
  -- back: don't take that jump for new kills
  if lastHK and hk < lastHK then return end      -- a low read (loading): keep the real baseline
  if lastHK and hk > lastHK and GetTime() - loginT > 15 then
    for _ = 1, math.min(hk - lastHK, 5) do HonorSignal(2, nil) end
  end
  lastHK = hk
end

-- level / class of enemy players we've seen (filled from nameplates, target, mouseover)
local seenInfo = {}
local function readUnit(unit, guid)
  if not unit or not UnitExists(unit) then return end
  local info = seenInfo[guid] or {}
  local lv = UnitLevel and UnitLevel(unit)
  if type(lv) == "number" and not IsSecret(lv) then info.level = lv end
  local _, cf = UnitClass(unit)
  if type(cf) == "string" and not IsSecret(cf) then info.class = cf end
  info.t = GetTime()
  seenInfo[guid] = info
end
local function victimInfo(guid, unit)
  local info = { gid = (type(guid) == "string" and not IsSecret(guid)) and guid or nil }
  if unit then readUnit(unit, guid) end
  for _, u in ipairs({ "target", "mouseover", "focus" }) do
    local g = UnitGUID(u)
    if g and not IsSecret(g) and g == guid then readUnit(u, guid) end
  end
  local c = seenInfo[guid]
  if c then info.level, info.class = c.level, c.class end
  if not info.class and GetPlayerInfoByGUID and info.gid then
    local ok, _, cf = pcall(GetPlayerInfoByGUID, guid)
    if ok and type(cf) == "string" and not IsSecret(cf) then info.class = cf end
  end
  return info
end

local recentNames = S.__sfRecentNames   -- victims already farted on, by name (deaths seen and honor-only kills)
local function OnPlayerDeath(guid, name, unit)
  if UnitIsDeadOrGhost("player") then return end
  if GetTime() < S.__sfQuietUntil then return end
  local now = GetTime()
  if counted[guid] and now - counted[guid] < 30 then return end
  counted[guid] = now
  local known = type(name) == "string" and not IsSecret(name) and name ~= ""
  if known then
    local k = name:lower()
    if recentNames[k] and now - recentNames[k] < 30 then return end   -- already counted from its honor
    recentNames[k] = now
  end
  if not known then name = "an enemy player" end
  if now - lastEmote > 1.5 then
    lastEmote = now
    local tg = UnitGUID("target")
    if tg and not IsSecret(tg) and tg == guid then DoEmote("FART", "target") else DoEmote("FART") end
    S:PlayFart()
  end
  local entry = LogKill(name, victimInfo(guid, unit))
  local death = { t = GetTime(), display = name, entry = entry, guid = guid }
  S.__sfSeenDeaths[#S.__sfSeenDeaths + 1] = { t = now, name = known and name:lower() or nil }
  if known then death.name = name:lower() end
  if debugHonor then print(TAG .. "enemy player died: " .. name) end
  Prune(pendingHonor)
  for i, h in ipairs(pendingHonor) do
    if Matches(death, h) then table.remove(pendingHonor, i); ResolvePair(death); return end
  end
  pendingDeaths[#pendingDeaths + 1] = death
end

-- Honor for a player kill, but the death itself was never seen: a guard / NPC landed the kill
-- and the nameplate vanished, or enemy nameplates are off. Only the game's own kill message
-- naming the victim ("Name dies, honorable kill ...") counts here - never the honor-kill
-- counter, which jumps around loading screens.
local HONOR_ONLY_DELAY = 3
local killTexts = {}
local seenDeaths = S.__sfSeenDeaths
local function NoteKillText(raw)
  local who = raw:match("^(.-) dies")
  if not who or who == "" then return end
  killTexts[#killTexts + 1] = { t = GetTime(), who = who, deadMe = UnitIsDeadOrGhost("player") and true or false }
end
S.FartNoteKillText = NoteKillText
local function HonorOnlyKills()
  local now = GetTime()
  for i = #seenDeaths, 1, -1 do if now - seenDeaths[i].t > 40 then table.remove(seenDeaths, i) end end
  for i = #killTexts, 1, -1 do
    local h = killTexts[i]
    if now - h.t > 30 then table.remove(killTexts, i)
    elseif now - h.t >= HONOR_ONLY_DELAY then
      table.remove(killTexts, i)
      local k = h.who:lower()
      local seen = recentNames[k] and now - recentNames[k] < 40
      if not seen then
        -- a death we saw without a readable name, close in time: that was this one
        for j, d in ipairs(seenDeaths) do
          if not d.name and math.abs(d.t - h.t) < 6 and not d.used then d.used = true; seen = true; break end
        end
      end
      if not seen and not h.deadMe then
        recentNames[k] = now
        -- its honor signal is spent on this fart, not on some later death
        local best, bi = 2, nil
        for j, ph in ipairs(pendingHonor) do local dt = math.abs(ph.t - h.t); if dt < best then best, bi = dt, j end end
        if bi then table.remove(pendingHonor, bi) end
        if debugHonor then print(TAG .. "honor without a seen death, counting it: " .. h.who) end
        if now - lastEmote > 1.5 then lastEmote = now; DoEmote("FART"); S:PlayFart() end
        local entry = LogKill(h.who, nil)
        entry.honorOnly = true
        ResolvePair({ t = now, display = h.who, entry = entry })
      end
    end
  end
end

-- an enemy PLAYER: attackable, hostile, and (when the game says) the other faction
local function IsEnemyPlayer(unit)
  if not UnitCanAttack("player", unit) then return false end
  if UnitIsEnemy and not UnitIsEnemy("player", unit) then return false end
  local mine = UnitFactionGroup and UnitFactionGroup("player")
  local theirs = UnitFactionGroup and UnitFactionGroup(unit)
  if type(mine) == "string" and type(theirs) == "string" and not IsSecret(mine) and not IsSecret(theirs)
    and mine ~= "Neutral" and theirs == mine then return false end
  return true
end
local function CheckUnit(unit)
  if not UnitExists(unit) or not UnitIsPlayer(unit) then return end
  local guid = UnitGUID(unit)
  if not guid or IsSecret(guid) then return end
  -- right after a loading screen the game can report players as dead / hostile before their
  -- real data arrives: watch nothing until it settles
  if GetTime() < S.__sfQuietUntil then hostileAlive[guid] = nil return end
  if UnitIsDeadOrGhost(unit) then
    if not hostileAlive[guid] then return end
    local hp = UnitHealth and UnitHealth(unit)
    if type(hp) == "number" and not IsSecret(hp) and hp > 0 then return end   -- not really dead
    if not IsEnemyPlayer(unit) then hostileAlive[guid] = nil return end
    hostileAlive[guid] = nil; OnPlayerDeath(guid, UnitName(unit), unit)
  elseif IsEnemyPlayer(unit) then
    hostileAlive[guid] = GetTime()
    if not seenInfo[guid] or GetTime() - (seenInfo[guid].t or 0) > 10 then readUnit(unit, guid) end
  end
end
local function ScanNameplates()
  for i = 1, 40 do local unit = "nameplate" .. i; if UnitExists(unit) then CheckUnit(unit) end end
  for _, u in ipairs({ "target", "focus", "mouseover" }) do if UnitExists(u) then CheckUnit(u) end end
  local now = GetTime()
  if now - lastPrune > 30 then
    lastPrune = now
    for g, t in pairs(hostileAlive) do if now - t > 60 then hostileAlive[g] = nil end end
    for g, t in pairs(counted) do if now - t > 60 then counted[g] = nil end end
    for g, t in pairs(recentNames) do if now - t > 60 then recentNames[g] = nil end end
    for g, i in pairs(seenInfo) do if now - (i.t or 0) > 300 then seenInfo[g] = nil end end
  end
end

local function OnPartyKill(attackerGUID, targetGUID)
  if IsSecret(attackerGUID) or IsSecret(targetGUID) then return end
  if type(targetGUID) ~= "string" or not targetGUID:find("^Player%-") then return end
  if targetGUID == UnitGUID("player") then return end
  local me = UnitGUID("player")
  if attackerGUID and attackerGUID == me then kbSeen[targetGUID] = GetTime() end    -- your killing blow
  local tg = UnitGUID("target")
  if tg and not IsSecret(tg) and tg == targetGUID and not UnitIsEnemy("player", "target") then return end
  local name = select(6, GetPlayerInfoByGUID(targetGUID))
  hostileAlive[targetGUID] = nil
  OnPlayerDeath(targetGUID, name)
end

local function OnAddonMessage(prefix, text, channel, sender)
  if IsSecret(prefix) or IsSecret(text) or IsSecret(channel) or IsSecret(sender) then return end
  if prefix ~= PREFIX or channel ~= "GUILD" or not db then return end
  if not InStinky() then return end
  if text == "R" then
    C_Timer.After(math.random() * 5, function() Broadcast("S"); Broadcast("V") end)
    return
  end
  local ver = text:match("^V:(.+)$")
  if ver then
    if VersionNum(ver) > VersionNum(db.latestSeen or "0") then db.latestSeen = ver end
    if VersionNum(ver) > VersionNum(MODULE_VERSION) and not S.__updateNoted then
      S.__updateNoted = true
      print(TAG .. "A newer StinkyFart (|cffffd100" .. ver .. "|r) is out - you have " .. MODULE_VERSION .. ". Grab it from the guild!")
    end
    return
  end
  local count, acct, week, name = text:match("^S:(%d+):([^:]+):(%-?%d+):(.+)$")
  if not count then return end
  week = tonumber(week)
  if acct == db.accountId then return end
  if week > db.weekId then CheckWeek() end
  if week ~= db.weekId then return end
  db.board[acct] = { name = CleanName(name), count = tonumber(count), week = week, seen = Now() }
  changed()
end

---------------------------------------------------------------------------
-- Data (StinkyFartDB) + startup
---------------------------------------------------------------------------
local function loadData()
  StinkyFartDB = type(StinkyFartDB) == "table" and StinkyFartDB or {}
  return StinkyFartDB
end

local function initDB()
  db = loadData()
  db.count = db.count or 0
  db.board = db.board or {}
  db.opt = db.opt or {}
  opt = db.opt
  for k, v in pairs(DEFAULTS) do if opt[k] == nil then opt[k] = v end end
  -- the same one-time migrations StinkyFart ran (no-ops for anyone already on 1.6+)
  if (db.optVer or 0) < 4 then opt.fartButton, opt.buttonSize, opt.requireHonor = nil, nil, nil; db.btnPos = nil; db.optVer = 4 end
  if (db.histVer or 0) < 1 then
    if db.total == nil and db.history == nil then
      -- saves from before weekly scores: "count" was the all-time total
      db.total = db.count or 0; db.count = 0; db.board = {}; db.history = {}; db.weekId = CurrentWeek()
    end
    db.histVer = 1                  -- (anything newer keeps every fart and every saved week)
  end
  db.total = math.max(db.total or 0, db.count or 0)
  db.history = db.history or {}
  db.weekId = db.weekId or CurrentWeek()
  if (db.histVer or 0) < 2 then db.board = {}; db.histVer = 2 end
  db.recentAwards = db.recentAwards or {}
  db.killLog = db.killLog or {}
  -- lifetime kills / dishonorable farts started counting in 1.17; begin from the saved kill logs
  if db.killsTotal == nil or db.dishonor == nil then
    local k, dis = 0, 0
    for _, log in ipairs(db.killLog) do
      for _, e in ipairs(log.entries or {}) do
        k = k + 1
        if not e.scored and (e.reason == nil or e.reason == "no honor") then dis = dis + 1 end
      end
    end
    db.killsTotal = db.killsTotal or k
    db.dishonor = db.dishonor or dis
  end
  db.accountId = db.accountId or (UnitGUID and UnitGUID("player")) or ("acct-" .. Now() .. "-" .. math.random(100000, 999999))
  db.setupDone = true            -- the old StinkyFart tutorial never needs to show again
end

function S:FartDB() return db end

-- 2.0.1 could turn a jump in the honor-kill counter after a loading screen (hearth, portal)
-- into up to 5 farts on "an enemy player". Those log entries have no victim GUID (every real
-- one does): take them back out of the week, history, lifetime and season counts.
local function UndoLoadingScreenFarts()
  if db.fix202 then return end
  db.fix202 = true
  local n, nkb = 0, 0
  for _, log in ipairs(db.killLog or {}) do
    local keep, removed = {}, 0
    for _, e in ipairs(log.entries or {}) do
      if e.scored and not e.gid and not e.honorOnly and e.who == "an enemy player" and not e.level and not e.class then
        removed = removed + 1
        if e.kb then nkb = nkb + 1 end
      else keep[#keep + 1] = e end
    end
    if removed > 0 then
      log.entries = keep
      n = n + removed
      db.killsTotal = math.max(0, (db.killsTotal or 0) - removed)
      if log.week == db.weekId then
        db.count = math.max(0, (db.count or 0) - removed)
      else
        for _, h in ipairs(db.history or {}) do
          if h.week == log.week then
            for _, he in ipairs(h.entries or {}) do
              if he.key == db.accountId then he.count = math.max(0, (he.count or 0) - removed) end
            end
            table.sort(h.entries, function(a, b) if a.count == b.count then return a.name < b.name end return a.count > b.count end)
          end
        end
      end
    end
  end
  if n > 0 then
    db.total = math.max(0, (db.total or 0) - n)
    db.kbTotal = math.max(0, (db.kbTotal or 0) - nkb)
    S:Fire("FART_UNSCORED", n, nkb)
    print(TAG .. "Removed |cffffd100" .. n .. "|r fart" .. (n == 1 and "" or "s") .. " that 2.0.1 wrongly gave you after a loading screen (no enemy had died). Sorry!")
    changed()
  end
end

-- 2.0.1/2.0.2 could fart on a same-faction player right after a loading screen. Take those
-- kill-log entries back out where the game still knows the victim's race.
local HORDE_RACES = { Orc = 1, Troll = 1, Tauren = 1, Scourge = 1, Undead = 1, BloodElf = 1, Goblin = 1, Nightborne = 1,
  HighmountainTauren = 1, MagharOrc = 1, ZandalariTroll = 1, Vulpera = 1 }
local ALLIANCE_RACES = { Human = 1, Dwarf = 1, NightElf = 1, Gnome = 1, Draenei = 1, Worgen = 1, VoidElf = 1,
  LightforgedDraenei = 1, DarkIronDwarf = 1, KulTiran = 1, Mechagnome = 1 }
local function UndoSameFactionFarts()
  if not db then return end
  local mine = UnitFactionGroup and UnitFactionGroup("player")
  if mine ~= "Horde" and mine ~= "Alliance" then return end
  local same = mine == "Horde" and HORDE_RACES or ALLIANCE_RACES
  local n, nkb, nd = 0, 0, 0
  for _, log in ipairs(db.killLog or {}) do
    if log.week == db.weekId then             -- only this week (the bug is days old)
      local keep = {}
      for _, e in ipairs(log.entries or {}) do
        -- each entry is checked once its race is known (the game may only know it later)
        local race
        if e.gid and not e.fc and GetPlayerInfoByGUID then
          local ok, _, _, _, r = pcall(GetPlayerInfoByGUID, e.gid)
          if ok and type(r) == "string" and not IsSecret(r) then race = r end
        end
        if race then e.fc = true end
        if race and same[race] then
          db.killsTotal = math.max(0, (db.killsTotal or 0) - 1)
          if e.scored then n = n + 1; if e.kb then nkb = nkb + 1 end end
          if e.dishonor then nd = nd + 1 end
        else keep[#keep + 1] = e end
      end
      log.entries = keep
    end
  end
  if n + nd > 0 then
    db.count = math.max(0, (db.count or 0) - n)
    db.kbCount = math.max(0, (db.kbCount or 0) - nkb)
    db.total = math.max(0, (db.total or 0) - n)
    db.kbTotal = math.max(0, (db.kbTotal or 0) - nkb)
    db.dishonor = math.max(0, (db.dishonor or 0) - nd)
    if n > 0 then S:Fire("FART_UNSCORED", n, nkb) end
    print(TAG .. "Removed |cffffd100" .. (n + nd) .. "|r fart" .. ((n + nd) == 1 and "" or "s") .. " on players of your own faction (a loading-screen bug). Sorry!")
    Broadcast("S")
    changed()
  end
end

local function start()
  initDB()
  db.displayName = CleanName(db.displayName or db.selfName or CharFullName())
  db.selfName = nil
  loginT = GetTime()
  lastHK = GetHK()
  if RegisterPrefix then RegisterPrefix(PREFIX) end
  CheckWeek()
  EnsureKillLog()
  pcall(UndoLoadingScreenFarts)
  C_Timer.After(12, function() pcall(UndoSameFactionFarts) end)
  C_Timer.NewTicker(120, function() pcall(UndoSameFactionFarts) end)
  CheckPauseEnd()
  SchedulePauseEnd()
  C_Timer.NewTicker(60, CheckWeek)
  C_Timer.NewTicker(0.3, ScanNameplates)
  C_Timer.NewTicker(1, function()
    CheckHK()
    expireDeaths()
    HonorOnlyKills()
    if PauseRemaining() > 0 then S:Fire("FART_TICK") end
  end)
  C_Timer.After(8, function() Broadcast("S"); Broadcast("V"); Broadcast("R") end)
end

S:On("PLAYER_LOGIN", function() local ok, err = pcall(start); if not ok then S.report(err) end end)
S:On("CHAT_MSG_ADDON", function(_, ...) OnAddonMessage(...) end)
S:On("PARTY_KILL", function(_, ...) if db then OnPartyKill(...) end end)
S:On("NAME_PLATE_UNIT_ADDED", function(_, unit) if db then CheckUnit(unit) end end)
-- a nameplate disappearing as its player dies: catch the death before it's gone
S:On("UNIT_HEALTH", function(_, unit)
  if db and type(unit) == "string" and not IsSecret(unit) and unit:sub(1, 9) == "nameplate" then CheckUnit(unit) end
end)
local function LoadingScreen()
  S.__sfQuietUntil = GetTime() + 8          -- no death checks for 8 s after a loading screen
  for g in pairs(hostileAlive) do hostileAlive[g] = nil end
  if not db then return end
  loginT = GetTime()          -- ignore the kill counter for 15 s after a loading screen
  lastHK = GetHK()
end
S:On("PLAYER_ENTERING_WORLD", LoadingScreen)
S:On("LOADING_SCREEN_ENABLED", LoadingScreen)
S:On("LOADING_SCREEN_DISABLED", LoadingScreen)
S:On("PLAYER_PVP_KILLS_CHANGED", function() if db then CheckHK() end end)
S:On("CHAT_MSG_COMBAT_HONOR_GAIN", function(_, text)
  if not db then return end
  local tier, t = 3, nil
  if type(text) == "string" and not IsSecret(text) then
    t = text
    local low = text:lower()
    -- "dishonorable kill" also contains "honorable kill" - check it first. A kill worth 0 honor
    -- (grey-level players) counts as dishonorable too.
    if low:find("dishonorable", 1, true) or low:find("points:%s*0%)") or low:find("[^%d]0 honor") then
      if debugHonor then print(TAG .. "dishonorable fart: " .. text) end
      OnDishonorText(text)
      return
    end
    if low:find("honorable kill", 1, true) or low:find(" dies", 1, true) then
      tier = 1
      S.FartNoteKillText(text)
    else
      -- readable honor that isn't for a kill (quest, objective...): not a fart, and it must not
      -- outrank the kill messages (it used to, and kills then stopped counting until /reload)
      if debugHonor then print(TAG .. "honor not from a kill, ignored: " .. text) end
      return
    end
  end
  HonorSignal(tier, t)
end)
S:On("PLAYER_GUILD_UPDATE", changed)
-- logging out with kills still waiting for honor: they never got any - dishonorable
S:On("PLAYER_LOGOUT", function() if db then pcall(expireDeaths, true) end end)

---------------------------------------------------------------------------
-- Data for the UI
---------------------------------------------------------------------------
function S:FartStandings()
  if not db then return {} end
  db.board[db.accountId] = { name = db.displayName, count = db.count, week = db.weekId, seen = Now() }
  local list = {}
  for key, d in pairs(db.board) do
    if d.week == db.weekId then list[#list + 1] = { key = key, name = d.name or key, count = d.count or 0 } end
  end
  table.sort(list, function(a, b) if a.count == b.count then return a.name < b.name end return a.count > b.count end)
  for i, e in ipairs(list) do e.rank = i end
  return list
end

function S:SetFartName()
  if not db then return end
  db.displayName = CleanName(CharFullName())
  Broadcast("S")
  changed()
  print(TAG .. "Your leaderboard name is now |cffffd100" .. db.displayName .. "|r (shared by all your characters).")
end

function S:FartRequestScores() Broadcast("R") end

-- Kill stats over one weekly log (idx) or all saved logs (idx = nil)
local function className(cf) return cf and ((LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[cf]) or (cf:sub(1, 1) .. cf:sub(2):lower())) or "Unknown" end
local function classHex(cf) return (cf and S.ClassHex and S.ClassHex(cf)) or "bbbbbb" end
S.FartClassName, S.FartClassHex = className, classHex
function S:FartKillStats(idx)
  local st = { kills = 0, classes = {}, victims = {} }
  if not db then return st end
  local logs = idx and { db.killLog[idx] } or db.killLog
  for _, log in ipairs(logs or {}) do
    for _, e in ipairs(log.entries or {}) do
      st.kills = st.kills + 1
      if e.class then st.classes[e.class] = (st.classes[e.class] or 0) + 1 end
      if e.who and e.who ~= "an enemy player" then
        local k = e.gid or e.who
        local v = st.victims[k] or { name = e.who, kills = 0 }
        v.kills = v.kills + 1
        if (e.t or 0) >= (v.last or 0) then v.last = e.t; v.level = e.level or v.level; v.class = e.class or v.class; v.where = e.zone end
        st.victims[k] = v
      end
    end
  end
  for cf, n in pairs(st.classes) do if not st.topClass or n > st.topClassN then st.topClass, st.topClassN = cf, n end end
  st.nemeses = {}
  for _, v in pairs(st.victims) do if v.kills > 1 then st.nemeses[#st.nemeses + 1] = v end end
  table.sort(st.nemeses, function(a, b) if a.kills ~= b.kills then return a.kills > b.kills end return (a.last or 0) > (b.last or 0) end)
  st.nemesis = st.nemeses[1]
  return st
end

---------------------------------------------------------------------------
-- Lifetime farts and stats, shared with the guild (F: message)
-- fart[character] = { who, acct, total, count, week, name }
---------------------------------------------------------------------------
local pubPending = false
local function publish()
  if not db or not S.G or not S.me then return end
  local r = S:Get("fart", S.me)
  local total, count = db.total or 0, db.count or 0
  local ks = S:FartKillStats()
  local tc, tn = ks.topClass, ks.topClassN
  local nem, nemN = ks.nemesis and ks.nemesis.name, ks.nemesis and ks.nemesis.kills
  local kills, dis, won = db.killsTotal or 0, db.dishonor or 0, S:FartWeeksWon(db.accountId)
  local rec = { who = S.me, acct = db.accountId, total = total, count = count, wkb = db.kbCount or 0, week = db.weekId, name = db.displayName,
    topClass = tc, topClassN = tn, nem = nem, nemN = nemN, kills = kills, dis = dis, won = won }
  -- season, seasonal Fart Honor parts and rewards (chat badge, flair, badges)
  if S.FartRewardFields then for k, v in pairs(S:FartRewardFields()) do rec[k] = v end end
  if r then
    local same = true
    for k, v in pairs(rec) do if r[k] ~= v then same = false break end end
    for _, k in ipairs({ "flair", "topClass", "nem" }) do if r[k] ~= rec[k] then same = false end end
    if same then return end
  end
  S:Put("fart", S.me, rec)
end
local function publishSoon()
  if pubPending then return end
  pubPending = true
  C_Timer.After(5, function() pubPending = false; publish() end)
end
S:Listen("FART", publishSoon)
S:Listen("GUILD_READY", function() C_Timer.After(12, publish) end)

-- weeks someone finished first, from the saved weekly history (key = account id)
function S:FartWeeksWon(key)
  local n = 0
  for _, h in ipairs(db and db.history or {}) do
    local top = h.entries and h.entries[1]
    if top and top.key == key and (top.count or 0) > 0 then n = n + 1 end
  end
  return n
end

-- fart record for an account id (from the guild sync)
local function recForAcct(key)
  local best
  for _, r in S:Each("fart") do if r.acct == key and (not best or (r._t or 0) > (best._t or 0)) then best = r end end
  return best
end
-- which guild character owns a leaderboard account id
function S:FartWhoForAcct(key)
  if db and key == db.accountId then return S.me end
  local r = recForAcct(key)
  return r and r.who
end

-- one person's fart numbers (alts share their main's account score)
function S:FartOf(name)
  if not name then return nil end
  local r = S:Get("fart", name)
  if not r and S.MainOf then
    local main = S:MainOf(name)
    r = S:Get("fart", main)
    if not r then for _, x in S:Each("fart") do if S:MainOf(x.who) == main then r = x break end end end
  end
  if not r then return nil end
  local thisWeek = (r.week == CurrentWeek()) and (r.count or 0) or 0
  return { total = r.total or 0, week = thisWeek, acct = r.acct, topClass = r.topClass, topClassN = r.topClassN, nem = r.nem, nemN = r.nemN,
    kills = r.kills, dis = r.dis, won = math.max(r.won or 0, r.acct and S:FartWeeksWon(r.acct) or 0) }
end

-- guild-wide: one entry per account (an account's characters share one score)
function S:FartTotals()
  local byAcct = {}
  for _, r in S:Each("fart") do
    if S:IsMember(r.who) then
      local k = r.acct or r.who
      local cur = byAcct[k]
      if not cur or (r._t or 0) > (cur._t or 0) then byAcct[k] = r end
    end
  end
  local out = { total = 0, week = 0, players = 0, list = {} }
  local wk = CurrentWeek()
  for _, r in pairs(byAcct) do
    out.players = out.players + 1
    out.total = out.total + (r.total or 0)
    local c = (r.week == wk) and (r.count or 0) or 0
    out.week = out.week + c
    out.list[#out.list + 1] = { who = r.who, name = r.name or S.Short(r.who), total = r.total or 0, week = c }
    if not out.top or (r.total or 0) > out.top.total then out.top = out.list[#out.list] end
    if not out.topWeek or c > out.topWeek.week then out.topWeek = out.list[#out.list] end
    if db and r.acct == db.accountId then out.mine = out.list[#out.list] end
  end
  return out
end

-- hover card for a leaderboard name (key = account id)
function S:FartTooltip(owner, key, name, weekCount)
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:AddLine("|cff40a640" .. (name or "?") .. "|r")
  local mine = db and key == db.accountId
  local r
  if mine then
    local ks = S:FartKillStats()
    r = { total = db.total or 0, kills = db.killsTotal or 0, dis = db.dishonor or 0, topClass = ks.topClass, topClassN = ks.topClassN,
      nem = ks.nemesis and ks.nemesis.name, nemN = ks.nemesis and ks.nemesis.kills }
  else
    r = recForAcct(key)
  end
  local function line(l, v) GameTooltip:AddDoubleLine(l, v, 1, 0.82, 0, 1, 1, 1) end
  if weekCount then
    line("Farts this week", weekCount)
    -- this week's breakdown (the board itself just counts farts)
    local wk, wa, wd
    if mine then
      wk = db.kbCount or 0; wa = (db.count or 0) - wk; wd = S.FartWeekDishonor and S:FartWeekDishonor() or 0
    elseif r and r.week == CurrentWeek() and r.wkb then
      wk = r.wkb; wa = (r.count or 0) - wk; wd = r.wdis or 0
    end
    if wk then
      GameTooltip:AddDoubleLine("   Assisted farts", math.max(0, wa), 0.8, 0.8, 0.8, 1, 1, 1)
      GameTooltip:AddDoubleLine("   Killing blows", wk, 1, 0.6, 0.2, 1, 1, 1)
      GameTooltip:AddDoubleLine("   Dishonorable farts", wd, 1, 0.38, 0.38, 1, 1, 1)
    end
  end
  line("Weeks won", math.max(S:FartWeeksWon(key), r and r.won or 0))
  if r then
    line("Lifetime farts", r.total or 0)
    if r.kills then line("Lifetime kills", r.kills) end
    if r.dis then line("Dishonorable farts", r.dis) end
    if r.topClass then line("Most killed class", "|cff" .. S.FartClassHex(r.topClass) .. S.FartClassName(r.topClass) .. "|r (" .. (r.topClassN or 0) .. ")") end
    line("Nemesis", r.nem and (r.nem .. " (" .. (r.nemN or 0) .. " kills)") or "|cff888888none yet|r")
  else
    GameTooltip:AddLine("More stats show once they update StinkyFart.", 0.6, 0.6, 0.6, true)
  end
  GameTooltip:Show()
end

local function rankColor(e)
  if db and e.key == db.accountId then return "66ff66" end
  return ({ "ffd100", "c0c0c0", "cd7f32" })[e.rank or 0] or "ffffff"
end
local function formatWhere(e)
  local where = e.zone or ""
  if e.sub and e.sub ~= "" then where = (where ~= "" and (where .. " - ") or "") .. e.sub end
  if where == "" then where = "Unknown" end
  if e.x and e.y then where = where .. string.format(" (%.1f, %.1f)", e.x, e.y) end
  return where
end

---------------------------------------------------------------------------
-- Tab
---------------------------------------------------------------------------
local panes, tbls, w = {}, {}, {}
local histIdx, logIdx = 1, 1

local function build(p)
  local names = { "This week", "History", "Kill log", "Kill stats", "Ranks", "Rewards", "Badges", "Loadout", "Settings" }
  for i = 1, #names do
    panes[i] = CreateFrame("Frame", nil, p)
    panes[i]:SetPoint("TOPLEFT", 0, -30); panes[i]:SetSize(S.CW, S.CH - 30)
  end
  p.tabs = UI:SubTabs(p, names, function(i) for j, pane in ipairs(panes) do pane:SetShown(i == j) end S:RefreshCurrent() end)
  p.tabs:SetPoint("TOPLEFT"); p.tabs:SetSize(S.CW, 24)
  p.locked = UI:Text(p, "", "large", "CENTER"); p.locked:SetPoint("CENTER", 0, 20); p.locked:SetWidth(S.CW - 80)

  -- This week ---------------------------------------------------------------
  local wk = panes[1]
  local icon = wk:CreateTexture(nil, "ARTWORK"); icon:SetSize(44, 44); icon:SetPoint("TOPLEFT", 0, -2)
  icon:SetTexture("Interface\\AddOns\\StinkyFart\\Media\\logo")
  w.title = UI:Text(wk, "|cff40a640Fart Leaderboard|r", "title"); w.title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -2)
  w.sub = UI:Text(wk, "|cffaaaaaaWho is the smelliest of them all|r", "normal"); w.sub:SetPoint("TOPLEFT", w.title, "BOTTOMLEFT", 0, -4)
  w.mine = UI:Text(wk, "", "normal", "RIGHT"); w.mine:SetPoint("TOPRIGHT", -4, -6)
  w.reset = UI:Text(wk, "", "small", "RIGHT"); w.reset:SetPoint("TOPRIGHT", w.mine, "BOTTOMRIGHT", 0, -6)
  tbls.week = UI:Table(wk, 470, S.CH - 92, {
    { title = "#", w = 40, get = function(e) return "|cff" .. rankColor(e) .. e.rank .. "|r" end, sort = function(e) return e.rank end },
    { title = "Guild Member", w = 300, get = function(e) return "|cff" .. rankColor(e) .. e.name .. "|r" end, sort = function(e) return e.name end },
    { title = "Farts", w = 110, get = function(e) return "|cff" .. rankColor(e) .. e.count .. "|r" end, sort = function(e) return e.count end },
  }, { sortCol = 1, emptyText = "Nobody has farted this week yet. Go find some Alliance!",
    onEnter = function(e, f) S:FartTooltip(f, e.key, e.name, e.count) end,
    onClick = function(e, btn, f) if btn == "RightButton" and S.FartNameMenu then S:FartNameMenu(f, e.key, e.name) end end })
  tbls.week:SetPoint("TOPLEFT", 0, -56)
  local side = CreateFrame("Frame", nil, wk); side:SetPoint("TOPLEFT", tbls.week, "TOPRIGHT", 16, 0); side:SetSize(270, 300)
  w.rules = UI:Text(side, "", "small"); w.rules:SetPoint("TOPLEFT"); w.rules:SetWidth(264); w.rules:SetSpacing(3)
  w.rules:SetText("|cffffd100How it works|r\n" ..
    "- An enemy player dies near you: |cff40a640you fart|r.\n" ..
    "- You get honor for it: |cff40a640+1 point|r (no killing blow needed).\n" ..
    "- Assisted fart: |cff9dff5e+" .. S.FART_HONOR.perFart .. " Fart Honor|r, killing-blow fart: |cffff9933+" .. S.FART_HONOR.killingBlow .. "|r.\n" ..
    "- " .. BURST_COUNT .. " points in under a minute pauses points for " .. math.floor(PAUSE_SECONDS / 60) .. " minutes.\n" ..
    "- One score per person - all your characters share it.\n" ..
    "- Resets every |cffffd100Tuesday|r; last week goes to History.\n" ..
    "- Only members of <" .. GUILD_NAME .. "> can see the board.")
  -- (the pop-out board lives in the Tools window now; the test sound is under Settings)

  -- History -------------------------------------------------------------------
  local hi = panes[2]
  local function histOpts()
    local o = {}
    for i, h in ipairs(db and db.history or {}) do o[#o + 1] = { text = WeekLabel(h.week) .. (i == 1 and "  (last week)" or ""), value = i } end
    if #o == 0 then o[1] = { text = "No finished weeks yet", value = 1 } end
    return o
  end
  local hl = UI:Text(hi, "Week:", "normal"); hl:SetPoint("TOPLEFT", 0, -4)
  w.histDD = UI:Dropdown(hi, 240, histOpts, 1, function(v) histIdx = v; S:RefreshCurrent() end)
  w.histDD:SetPoint("LEFT", hl, "RIGHT", 14, 0)
  w.histWin = UI:Text(hi, "", "normal"); w.histWin:SetPoint("LEFT", w.histDD, "RIGHT", 16, 0)
  tbls.hist = UI:Table(hi, 470, S.CH - 70, {
    { title = "#", w = 40, get = function(e) return "|cff" .. rankColor(e) .. e.rank .. "|r" end, sort = function(e) return e.rank end },
    { title = "Guild Member", w = 300, get = function(e) return "|cff" .. rankColor(e) .. e.name .. "|r" end, sort = function(e) return e.name end },
    { title = "Farts", w = 110, get = function(e) return "|cff" .. rankColor(e) .. e.count .. "|r" end, sort = function(e) return e.count end },
  }, { sortCol = 1, emptyText = "No history yet - the first week is saved here on Tuesday's reset.",
    onEnter = function(e, f) S:FartTooltip(f, e.key, e.name) end,
    onClick = function(e, btn, f) if btn == "RightButton" and S.FartNameMenu then S:FartNameMenu(f, e.key, e.name) end end })
  tbls.hist:SetPoint("TOPLEFT", 0, -34)

  -- Kill log ------------------------------------------------------------------
  local kl = panes[3]
  local function logOpts()
    local o = {}
    for i, l in ipairs(db and db.killLog or {}) do o[#o + 1] = { text = WeekLabel(l.week) .. (i == 1 and "  (this week)" or ""), value = i } end
    if #o == 0 then o[1] = { text = "No logs yet", value = 1 } end
    return o
  end
  local ll = UI:Text(kl, "Week:", "normal"); ll:SetPoint("TOPLEFT", 0, -4)
  w.logDD = UI:Dropdown(kl, 240, logOpts, 1, function(v) logIdx = v; S:RefreshCurrent() end)
  w.logDD:SetPoint("LEFT", ll, "RIGHT", 14, 0)
  w.logInfo = UI:Text(kl, "", "normal"); w.logInfo:SetPoint("LEFT", w.logDD, "RIGHT", 16, 0)
  tbls.log = UI:Table(kl, S.CW, S.CH - 70, {
    { title = "When", w = 104, get = function(e) return date("%b %d %H:%M", e.t or 0) end, sort = function(e) return e.t or 0 end },
    { title = "Who", w = 150, get = function(e) return e.class and ("|cff" .. classHex(e.class) .. (e.who or "?") .. "|r") or (e.who or "?") end, sort = function(e) return e.who or "" end },
    { title = "Lvl", w = 36, get = function(e) return e.level and (e.level < 0 and "??" or e.level) or "|cff666666-|r" end, sort = function(e) return e.level or 0 end },
    { title = "Class", w = 84, get = function(e) return e.class and ("|cff" .. classHex(e.class) .. className(e.class) .. "|r") or "|cff666666-|r" end, sort = function(e) return e.class or "" end },
    { title = "Where", w = 226, get = formatWhere },
    { title = "Point", w = 136, get = function(e) return e.scored and ("|cff40a640+1|r  " .. (e.kb and "|cffff9933killing blow|r" or "|cff9dff5eassist|r")) or ("|cffff6060" .. (e.reason or "no points") .. "|r") end,
      sort = function(e) return e.scored and 1 or 0 end },
  }, { sortCol = 1, sortAsc = false, emptyText = "No kills logged this week." })
  tbls.log:SetPoint("TOPLEFT", 0, -34)

  -- Kill stats ----------------------------------------------------------------
  local ks = panes[4]
  local function scopeOpts()
    local o = { { text = "All saved weeks", value = 0 } }
    for i, l in ipairs(db and db.killLog or {}) do o[#o + 1] = { text = WeekLabel(l.week) .. (i == 1 and "  (this week)" or ""), value = i } end
    return o
  end
  local sl2 = UI:Text(ks, "Show:", "normal"); sl2:SetPoint("TOPLEFT", 0, -4)
  w.statDD = UI:Dropdown(ks, 220, scopeOpts, 0, function(v) w.statScope = v; S:RefreshCurrent() end)
  w.statDD:SetPoint("LEFT", sl2, "RIGHT", 14, 0)
  w.statSum = UI:Text(ks, "", "normal"); w.statSum:SetPoint("TOPLEFT", 0, -34); w.statSum:SetWidth(S.CW); w.statSum:SetSpacing(3)
  local cp = UI:Panel(ks, 300, S.CH - 112); cp:SetPoint("TOPLEFT", 0, -78)
  local ch = UI:Header(cp, "Most killed classes"); ch:SetPoint("TOPLEFT", 12, -10)
  w.classBars = {}
  for i = 1, 12 do
    local lbl = UI:Text(cp, "", "small"); lbl:SetPoint("TOPLEFT", 12, -36 - (i - 1) * 24); lbl:SetWidth(80)
    local bar = UI:Bar(cp, 180, 16); bar:SetPoint("LEFT", lbl, "RIGHT", 6, 0)
    w.classBars[i] = { lbl = lbl, bar = bar }
  end
  w.classEmpty = UI:Text(cp, "|cff888888No classes recorded yet - they're noted from now on for kills near you.|r", "small")
  w.classEmpty:SetPoint("TOPLEFT", 12, -36); w.classEmpty:SetWidth(276)
  local nh = UI:Text(ks, "|cffffd100Nemeses|r |cff888888- players you've killed more than once|r", "normal"); nh:SetPoint("TOPLEFT", cp, "TOPRIGHT", 10, -4)
  tbls.nem = UI:Table(ks, S.CW - 312, S.CH - 132, {
    { title = "Player", w = 150, get = function(v) return "|cff" .. classHex(v.class) .. v.name .. "|r" end, sort = function(v) return v.name end },
    { title = "Lvl", w = 36, get = function(v) return v.level and (v.level < 0 and "??" or v.level) or "-" end, sort = function(v) return v.level or 0 end },
    { title = "Class", w = 84, get = function(v) return v.class and ("|cff" .. classHex(v.class) .. className(v.class) .. "|r") or "-" end, sort = function(v) return v.class or "" end },
    { title = "Kills", w = 50, get = function(v) return "|cffff6060" .. v.kills .. "|r" end, sort = function(v) return v.kills end },
    { title = "Last", w = 120, get = function(v) return v.last and date("%b %d %H:%M", v.last) or "" end, sort = function(v) return v.last or 0 end },
  }, { sortCol = 4, sortAsc = false, emptyText = "Nobody killed twice yet.",
    onEnter = function(v, f)
      GameTooltip:SetOwner(f, "ANCHOR_RIGHT")
      GameTooltip:AddLine(v.name, 1, 0.82, 0)
      GameTooltip:AddLine("Killed " .. v.kills .. " times" .. (v.where and v.where ~= "" and (", last in " .. v.where) or ""), 1, 1, 1)
      GameTooltip:Show()
    end })
  tbls.nem:SetPoint("TOPLEFT", cp, "TOPRIGHT", 10, -24)

  -- Settings ------------------------------------------------------------------
  -- Ranks: all 14 ranks with what they need and your progress bars, plus every guildmate's rank
  local rk = panes[5]
  w.rankSum = UI:Text(rk, "", "normal"); w.rankSum:SetPoint("TOPLEFT", 0, -2); w.rankSum:SetWidth(S.CW); w.rankSum:SetWordWrap(false)
  w.rankHow = UI:Text(rk, "", "small"); w.rankHow:SetPoint("TOPLEFT", 0, -22); w.rankHow:SetWidth(S.CW); w.rankHow:SetWordWrap(false)
  local lp = UI:Panel(rk, 404, S.CH - 76); lp:SetPoint("TOPLEFT", 0, -42)
  local h1 = UI:Text(lp, "|cff888888Rank|r", "small"); h1:SetPoint("TOPLEFT", 36, -6)
  local h2 = UI:Text(lp, "|cff888888Needs|r", "small", "RIGHT"); h2:SetPoint("TOPLEFT", 166, -6); h2:SetWidth(50)
  local h3 = UI:Text(lp, "|cff888888Your progress|r", "small"); h3:SetPoint("TOPLEFT", 224, -6)
  w.rankRows = {}
  for i = 1, 14 do
    local rkk = S.FART_RANKS[15 - i]         -- top rank first
    local row = CreateFrame("Frame", nil, lp, BackdropTemplateMixin and "BackdropTemplate" or nil)
    row:SetSize(392, 26); row:SetPoint("TOPLEFT", 6, -22 - (i - 1) * 26)
    row.hl = row:CreateTexture(nil, "BACKGROUND"); row.hl:SetAllPoints(); row.hl:SetColorTexture(0.6, 1, 0.3, 0.12); row.hl:Hide()
    row.icon = row:CreateTexture(nil, "ARTWORK"); row.icon:SetSize(22, 22); row.icon:SetPoint("LEFT", 2, 0); row.icon:SetTexture(rkk.icon)
    row.name = UI:Text(row, "", "small"); row.name:SetPoint("LEFT", 28, 0); row.name:SetWidth(132); row.name:SetWordWrap(false)
    row.need = UI:Text(row, "", "small", "RIGHT"); row.need:SetPoint("LEFT", 160, 0); row.need:SetWidth(50)
    row.bar = UI:Bar(row, 118, 10); row.bar:SetPoint("LEFT", 218, 0); row.bar.text:SetText("")
    row.pct = UI:Text(row, "", "small"); row.pct:SetPoint("LEFT", row.bar, "RIGHT", 6, 0); row.pct:SetWidth(52); row.pct:SetWordWrap(false)
    row.rk = rkk
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
      local r, honor = S:FartRank(S.me)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine("|T" .. rkk.icon .. ":28:28|t  |cff9dff5e" .. rkk.name .. "|r  |cff888888(rank " .. rkk.index .. " - " .. rkk.spoof .. ")|r")
      GameTooltip:AddDoubleLine("Needs", S.Commas(rkk.min) .. " Fart Honor", 1, 0.82, 0, 1, 1, 1)
      if honor >= rkk.min then GameTooltip:AddLine("Reached!", 0.6, 1, 0.4)
      else GameTooltip:AddDoubleLine("You still need", S.Commas(rkk.min - honor), 1, 0.82, 0, 1, 1, 1) end
      if S.FartRewardsForRank then
        GameTooltip:AddLine(" ")
        for _, x in ipairs(S.FartRewardsForRank(rkk.index)) do GameTooltip:AddLine("|T" .. x.icon .. ":14:14|t " .. x.text, 1, 1, 1) end
      end
      local who = self.members or {}
      if #who > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Guildmates at this rank: " .. table.concat(who, ", "), 0.8, 0.8, 0.8, true)
      end
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    w.rankRows[i] = row
  end
  tbls.ranks = UI:Table(rk, S.CW - 414, S.CH - 76, {
    { title = "#", w = 26, get = function(e) return e.pos end, sort = function(e) return e.pos end },
    { title = "Guild Member", w = 132, get = function(e) return "|T" .. e.r.icon .. ":16:16|t " .. S:ColorName(e.who) end, sort = function(e) return e.who end },
    { title = "Rank", w = 112, get = function(e) return "|cff9dff5e" .. e.r.name .. "|r" end, sort = function(e) return e.r.index end },
    { title = "Honor", w = 62, get = function(e) return S.Commas and S.Commas(e.honor) or e.honor end, sort = function(e) return e.honor end },
  }, { sortCol = 4, sortAsc = false, emptyText = "No fart ranks yet - go fart on some Alliance!",
       onEnter = function(e, f) if S.FartRankTooltip then GameTooltip:SetOwner(f, "ANCHOR_RIGHT"); S:FartRankTooltip(GameTooltip, e.who); GameTooltip:AddLine(" "); GameTooltip:AddLine("Right-click for more", 0.5, 1, 0.5); GameTooltip:Show() end end,
       onClick = function(e, btn, f) if btn == "RightButton" and S.FartNameMenu then S:FartNameMenu(f, nil, nil, e.who) end end })
  tbls.ranks:SetPoint("TOPLEFT", lp, "TOPRIGHT", 10, 0)

  if S.BuildRewardsPane then S.BuildRewardsPane(panes[6]) end
  if S.BuildBadgesPane then S.BuildBadgesPane(panes[7]) end
  if S.BuildLoadoutPane then S.BuildLoadoutPane(panes[8]) end

  local st = panes[9]
  local y = 0
  local function check(label, key, tip)
    local cb = UI:Check(st, label, opt and opt[key], function(v)
      if not opt then return end
      opt[key] = v
      if key == "popout" then S:ToggleFartPopout(v) end
      S:RefreshCurrent(); S:Fire("FART")
    end, tip)
    cb:SetPoint("TOPLEFT", 0, y); y = y - 26
    w["cb_" .. key] = cb
    return cb
  end
  UI:Header(st, "Sounds"):SetPoint("TOPLEFT", 0, y); y = y - 26
  check("Play a fart sound", "sound")
  check("Random fart sound each time (never the same twice in a row)", "soundRandom")
  local sl = UI:Text(st, "Sound when not random:", "small"); sl:SetPoint("TOPLEFT", 0, y - 4)
  local so = {}
  for i = 1, SOUND_COUNT do so[#so + 1] = { text = "Fart " .. i, value = i } end
  w.soundDD = UI:Dropdown(st, 120, so, opt and opt.soundChoice or 1, function(v) if opt then opt.soundChoice = v end; S:PlayFart(true, v) end)
  w.soundDD:SetPoint("TOPLEFT", 160, y)
  local tb = UI:Button(st, "Test", 60, 22, function() S:PlayFart(true) end); tb:SetPoint("TOPLEFT", 290, y)
  y = y - 40
  UI:Header(st, "Your name on the board"):SetPoint("TOPLEFT", 0, y); y = y - 26
  w.nameText = UI:Text(st, "", "normal"); w.nameText:SetPoint("TOPLEFT", 0, y - 4); w.nameText:SetWidth(300); w.nameText:SetWordWrap(false)
  local nameSub = UI:Text(st, "|cff888888One name for all your characters.|r", "small"); nameSub:SetPoint("TOPLEFT", 0, y - 22)
  local nb = UI:Button(st, "Use this character's name", 180, 22, function() S:SetFartName() end)
  nb:SetPoint("TOPLEFT", 316, y)
  y = y - 40
  UI:Header(st, "Fart board (your rank + this week)"):SetPoint("TOPLEFT", 0, y); y = y - 26
  check("Show the board (the minimap button opens and closes it too)", "popout")
  check("Click-through (hold Shift to move or resize it)", "popThrough", "Mouse clicks go straight through the board to the game. Hold Shift to grab it.")
  local pn = UI:Text(st, "|cff888888Drag the board to move it; drag its bottom-right corner to resize - it shows as many places as fit.|r", "small")
  pn:SetPoint("TOPLEFT", 0, y - 2); pn:SetWidth(500); pn:SetWordWrap(true); y = y - 30
  y = y - 6
  UI:Header(st, "Help"):SetPoint("TOPLEFT", 0, y); y = y - 26
  w.help = UI:Text(st, "", "small"); w.help:SetPoint("TOPLEFT", 0, y); w.help:SetWidth(S.CW - 20); w.help:SetSpacing(2)
  w.help:SetText("|cffffff00/sf|r this window   |cffffff00/sf ranks|r the Ranks tab   |cffffff00/sf pop|r the board   |cffffff00/sf minimap|r minimap button   " ..
    "|cffffff00/sf rewards|r / |cffffff00badges|r / |cffffff00recap|r / |cffffff00emojis|r / |cffffff00loadout|r / |cffffff00whatsnew|r   |cffffff00/sf count|r your score\n|cffffff00/fartboard|r |cffffff00log|r / |cffffff00history|r / |cffffff00stats|r / |cffffff00ranks|r / |cffffff00settings|r open that page   " ..
    "|cffffff00/fartboard name|r use this character's name   |cffffff00/fartboard debug|r honor debug   |cffffff00/fartboard reset|r clear the board cache (your score stays)")

  -- right column: look, rank panel, minimap button (saved in StinkyFartDB.ui / opt)
  local x, y2 = 520, 0
  local g = function() return S.db.global end
  w.gchecks = {}
  local function gcheck(label, get, set, tip)
    local cb = UI:Check(st, label, get(), function(v) set(v); S:RefreshCurrent() end, tip)
    cb:SetPoint("TOPLEFT", x, y2); y2 = y2 - 26
    w.gchecks[#w.gchecks + 1] = { cb = cb, get = get }
  end
  local function ddRow(label, width, opts, cur, onPick)
    local l = UI:Text(st, label, "small"); l:SetPoint("TOPLEFT", x, y2 - 4)
    local dd = UI:Dropdown(st, width, opts, cur, onPick); dd:SetPoint("TOPLEFT", x + 74, y2)
    y2 = y2 - 30
    return dd
  end
  UI:Header(st, "Look"):SetPoint("TOPLEFT", x, y2); y2 = y2 - 26
  local thOpts = {}
  for _, key in ipairs({ "horde", "classic", "fel" }) do thOpts[#thOpts + 1] = { text = UI.THEMES[key].name, value = key } end
  w.themeDD = ddRow("Theme:", 160, thOpts, g().theme or "horde", function(v) g().theme = v; UI:ApplyTheme(); S:RefreshCurrent() end)
  local function fontOpts() local o = {}; for _, n in ipairs(UI:FontList()) do o[#o + 1] = { text = n, value = n } end return o end
  w.fontDD = ddRow("Font:", 160, fontOpts, g().font or "Friz Quadrata", function(v) g().font = v; UI:ApplyTheme(); S:RefreshCurrent() end)
  w.sizeDD = ddRow("Text size:", 160, { { text = "Small", value = 11 }, { text = "Normal", value = 12 }, { text = "Large", value = 14 } },
    tonumber(g().fontSize) or 12, function(v) g().fontSize = v; UI:ApplyTheme(); S:RefreshCurrent() end)
  y2 = y2 - 4
  UI:Header(st, "Board"):SetPoint("TOPLEFT", x, y2); y2 = y2 - 26
  gcheck("Lock it in place", function() return opt and opt.popLocked and true or false end,
    function(v) if opt then opt.popLocked = v and true or nil end end, "Stops the board moving or resizing by accident.")
  local psz = {}
  for _, sz in ipairs(S.FartPanelSizes or {}) do psz[#psz + 1] = { text = sz[1], value = sz[2] } end
  w.panelDD = ddRow("Board size:", 160, psz, opt and opt.popScale or 1, function(v) S:SetFartPopScale(v) end)
  y2 = y2 - 4
  UI:Header(st, "Minimap"):SetPoint("TOPLEFT", x, y2); y2 = y2 - 26
  gcheck("Show the minimap button", function() return not (opt and opt.minimapHide) end, function(v) if S.ShowFartMinimap then S:ShowFartMinimap(v, true) end end,
    "Left-click: open / close the board. Shift-click: the Ranks tab. Right-click: menu. Drag it around the minimap.")
  y2 = y2 - 4
  UI:Header(st, "More"):SetPoint("TOPLEFT", x, y2); y2 = y2 - 28
  local wn = UI:Button(st, "What's new", 112, 22, function() if S.ShowWhatsNew then S:ShowWhatsNew() end end, "What changed in this update.")
  wn:SetPoint("TOPLEFT", x, y2)

end

local function refresh(p)
  if not p.tabs then return end
  if not p.tabs.current then p.tabs:Select(1) return end
  local ok = db and InStinky()
  for _, pane in ipairs(panes) do pane:SetShown(ok and pane == panes[p.tabs.current]) end
  p.tabs:SetShown(ok and true or false)
  p.locked:SetShown(not ok)
  if not ok then
    p.locked:SetText("|cff40a640The Fart Leaderboard|r\n\n|cffaaaaaaOnly members of the guild <" .. GUILD_NAME .. "> can see it.|r")
    return
  end
  local i = p.tabs.current
  if i == 1 then
    local pr = PauseRemaining()
    w.mine:SetText("This week: |cffffd100" .. db.count .. "|r farts   |cff888888lifetime " .. (db.total or 0) ..
      "  -  kills " .. (db.killsTotal or 0) .. "  -  dishonorable farts " .. (db.dishonor or 0) .. "|r" ..
      (pr > 0 and ("   |cffff6060Paused " .. FormatMMSS(pr) .. "|r") or ""))
    w.reset:SetText("|cff888888Weekly reset in " .. FormatDuration(SecondsToReset()) .. "  (" .. WeekLabel(db.weekId) .. ")|r")
    tbls.week:SetData(S:FartStandings())
  elseif i == 2 then
    local snap = db.history[histIdx]
    w.histDD:SetValue(histIdx)
    local list = {}
    for r, e in ipairs(snap and snap.entries or {}) do list[#list + 1] = { key = e.key, name = e.name, count = e.count, rank = r } end
    w.histWin:SetText(list[1] and ("Smelliest: |cffffd100" .. list[1].name .. "|r with |cffffd100" .. list[1].count .. "|r") or "")
    tbls.hist:SetData(list)
  elseif i == 3 then
    local log = db.killLog[logIdx]
    w.logDD:SetValue(logIdx)
    local entries, scored = {}, 0
    for _, e in ipairs(log and log.entries or {}) do entries[#entries + 1] = e; if e.scored then scored = scored + 1 end end
    w.logInfo:SetText(#entries .. " kills, |cff40a640" .. scored .. " scored|r")
    tbls.log:SetData(entries)
  elseif i == 4 then
    local scope = w.statScope or 0
    w.statDD:SetValue(scope)
    local stt = S:FartKillStats(scope > 0 and scope or nil)
    local nem = stt.nemesis
    w.statSum:SetText("|cffffd100Kills logged:|r " .. stt.kills ..
      "     |cffffd100Most killed class:|r " .. (stt.topClass and ("|cff" .. classHex(stt.topClass) .. className(stt.topClass) .. "|r (" .. stt.topClassN .. ")") or "-") ..
      "\n|cffffd100Nemesis:|r " .. (nem and ("|cff" .. classHex(nem.class) .. nem.name .. "|r" ..
        (nem.level and (" - level " .. (nem.level < 0 and "??" or nem.level)) or "") .. (nem.class and (" " .. className(nem.class)) or "") ..
        " - killed |cffff6060" .. nem.kills .. "|r times") or "|cff888888nobody killed more than once yet|r"))
    local cl = {}
    for cf, n in pairs(stt.classes) do cl[#cl + 1] = { cf = cf, n = n } end
    table.sort(cl, function(a, b) return a.n > b.n end)
    local maxN = cl[1] and cl[1].n or 1
    for j, row in ipairs(w.classBars) do
      local c = cl[j]
      if c then
        local col = (RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.cf]) or { r = 0.7, g = 0.7, b = 0.7 }
        row.lbl:SetText("|cff" .. classHex(c.cf) .. className(c.cf) .. "|r")
        row.bar:SetValue(c.n, maxN, col.r, col.g, col.b)
        row.bar.text:SetText(c.n .. "  (" .. math.floor(c.n / math.max(1, stt.kills) * 100 + 0.5) .. "%)")
        row.lbl:Show(); row.bar:Show()
      else row.lbl:Hide(); row.bar:Hide() end
    end
    w.classEmpty:SetShown(#cl == 0)
    tbls.nem:SetData(stt.nemeses)
  elseif i == 5 then
    -- one row per person (characters of one player share a score)
    local rows, seen, counts = {}, {}, {}
    if S.FartRank then
      -- add yourself even before your own record exists
      if S.me and not S:Get("fart", S.me) then
        local r0, h0, _, b0 = S:FartRank(S.me)
        rows[#rows + 1] = { who = S.me, r = r0, honor = h0, b = b0 }
        counts[r0.index] = (counts[r0.index] or 0) + 1
        seen[S.me] = true
        if db and db.accountId then seen[db.accountId] = true end
      end
      for _, rec in S:Each("fart") do
        local main = S:MainOf(rec.who or "")
        local key = rec.acct or main            -- one row per player (their characters share a score)
        if rec.who and not seen[main] and not seen[key] then
          seen[main] = true; seen[key] = true
          local r, honor, _, b = S:FartRank(main)
          rows[#rows + 1] = { who = main, r = r, honor = honor, b = b }
          counts[r.index] = (counts[r.index] or 0) + 1
        end
      end
      table.sort(rows, function(a, c) return a.honor > c.honor end)
      for n, e in ipairs(rows) do e.pos = n end
    end
    local mr, mh, nxt
    if S.FartRank and S.me then mr, mh, nxt = S:FartRank(S.me) end
    local pend = S.FartPendingHonor and S:FartPendingHonor() or 0
    if mr then
      w.rankSum:SetText("|T" .. mr.icon .. ":18:18|t |cff9dff5e" .. mr.name .. "|r  |cff888888rank " .. mr.index .. " of 14|r   " .. S.Commas(mh) .. " Fart Honor" ..
        (pend > 0 and ("  |cffb8ff8a(+" .. S.Commas(pend) .. " at reset)|r") or "") ..
        (nxt and ("   |cff888888" .. S.Commas(nxt.min - mh) .. " to " .. nxt.name .. "|r") or "   |cff88ff88top rank!|r") .. "   |cff888888" .. #rows .. " farters ranked|r")
    end
    w.rankHow:SetText("|cff888888Fart Honor: |r+" .. S.FART_HONOR.perFart .. "|cff888888 assisted fart,|r +" .. S.FART_HONOR.killingBlow .. "|cff888888 killing-blow fart,|r +" ..
      S.FART_HONOR.place[1] .. "/" .. S.FART_HONOR.place[2] .. "/" .. S.FART_HONOR.place[3] .. "|cff888888 for 1st/2nd/3rd of the week, badges. Counts at the Tuesday reset; resets each season.|r")
    local members = {}
    for _, e in ipairs(rows) do members[e.r.index] = members[e.r.index] or {}; table.insert(members[e.r.index], S.Short(e.who) or e.who) end
    for _, row in ipairs(w.rankRows) do
      local rkk = row.rk
      local prev = S.FART_RANKS[rkk.index - 1]
      local lo = prev and prev.min or 0
      local reached = mh and mh >= rkk.min
      local frac = reached and 1 or ((mh and rkk.min > lo) and math.max(0, math.min(1, (mh - lo) / (rkk.min - lo))) or 0)
      local cur = mr and mr.index == rkk.index
      row.hl:SetShown(cur and true or false)
      row.icon:SetDesaturated(not reached); row.icon:SetAlpha(reached and 1 or 0.5)
      local n = counts[rkk.index] or 0
      row.name:SetText((reached and "|cff9dff5e" or "|cff999999") .. rkk.name .. "|r" .. (n > 0 and ("  |cffffd100" .. n .. "|r") or ""))
      row.need:SetText((reached and "|cffcccccc" or "|cff888888") .. S.Commas(rkk.min) .. "|r")
      if reached then row.bar:SetValue(1, 1, 1, 0.82, 0.2) else row.bar:SetValue(frac, 1, 0.45, 0.85, 0.25) end
      row.pct:SetText(reached and "|cff9dff5edone|r" or (frac > 0 and (math.floor(frac * 100) .. "%") or "|cff666666-|r"))
      row.members = members[rkk.index]
    end
    tbls.ranks:SetData(rows)
  elseif i == 6 then
    if S.RefreshRewardsPane then S.RefreshRewardsPane() end
  elseif i == 7 then
    if S.RefreshBadgesPane then S.RefreshBadgesPane() end
  elseif i == 8 then
    if S.RefreshLoadoutPane then S.RefreshLoadoutPane() end
  else
    for k, cb in pairs(w) do if type(k) == "string" and k:sub(1, 3) == "cb_" then cb:SetChecked(opt[k:sub(4)] and true or false) end end
    w.soundDD:SetValue(opt.soundChoice or 1)
    for _, gc in ipairs(w.gchecks or {}) do gc.cb:SetChecked(gc.get() and true or false) end
    local g = S.db.global
    if w.themeDD then w.themeDD:SetValue(g.theme or "horde"); w.fontDD:SetValue(g.font or "Friz Quadrata"); w.sizeDD:SetValue(tonumber(g.fontSize) or 12) end
    if w.panelDD then w.panelDD:SetValue(opt.popScale or 1) end
    w.nameText:SetText("Shown as: |cffffd100" .. (db.displayName or "?") .. "|r")
  end
end

S:AddTab("leaderboard", "Fart Leaderboard", build, refresh)
function S:FartBoardShown()
  local t = S.tabsById and S.tabsById.leaderboard
  return t and t.panel and t.panel:IsVisible() and true or false
end
S:Listen("FART", function() if S:FartBoardShown() then S:RefreshCurrent() end end)
S:Listen("FART_TICK", function() if S:FartBoardShown() then S:RefreshCurrent() end end)

---------------------------------------------------------------------------
-- Pop-out board: a small floating board. Drag it anywhere, resize it from the
-- bottom-right corner; it shows as many places as fit. Right-click opens the tab.
---------------------------------------------------------------------------
local popf
local POP_ROW = 15
local function drawPopout()
  if not popf or not popf:IsShown() or not db then return end
  local list = S:FartStandings()
  -- one row per member inside a scroll frame (mouse wheel / scroll bar)
  local child = popf.child
  local cw = math.max(80, (popf:GetWidth() or 230) - 40)
  child:SetWidth(cw)
  for i, e in ipairs(list) do
    local row = popf.rows[i]
    if not row then
      row = CreateFrame("Frame", nil, child)
      row:SetHeight(POP_ROW)
      -- theme look: soft stripes, highlight on hover
      row.bg = row:CreateTexture(nil, "BACKGROUND"); row.bg:SetAllPoints()
      row.hl = row:CreateTexture(nil, "BORDER"); row.hl:SetAllPoints(); row.hl:Hide()
      UI:Skin(row.bg, function(self, th) self:SetColorTexture(th.field[1], th.field[2], th.field[3], 0.55) end)
      UI:Skin(row.hl, function(self, th) self:SetColorTexture(th.gold[1], th.gold[2], th.gold[3], 0.10) end)
      row.name = row:CreateFontString(nil, "OVERLAY"); row.name:SetFontObject(UI.fSmall)
      row.name:SetPoint("LEFT", 4, 0); row.name:SetJustifyH("LEFT"); row.name:SetWordWrap(false)
      row.count = row:CreateFontString(nil, "OVERLAY"); row.count:SetFontObject(UI.fSmall)
      row.count:SetPoint("RIGHT", -4, 0); row.count:SetJustifyH("RIGHT")
      -- each name row handles its own right-click (menu with "View player card"); left-drag still moves the board
      row:EnableMouse(true)
      row:RegisterForDrag("LeftButton")
      row:SetScript("OnDragStart", function() local f = popf:GetScript("OnDragStart"); if f then f(popf) end end)
      row:SetScript("OnDragStop", function() local f = popf:GetScript("OnDragStop"); if f then f(popf) end end)
      row:SetScript("OnMouseUp", function(self, btn)
        if btn == "RightButton" and self.e and S.FartNameMenu then GameTooltip:Hide(); S:FartNameMenu(self, self.e.key, self.e.name) end
      end)
      row:SetScript("OnEnter", function(self) self.hl:Show(); popf.hover = self; if self.e then S:FartTooltip(self, self.e.key, self.e.name, self.e.count) end end)
      row:SetScript("OnLeave", function(self) self.hl:Hide(); if popf.hover == self then popf.hover = nil end; GameTooltip:Hide() end)
      popf.rows[i] = row
    end
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -(i - 1) * POP_ROW)
    row:SetWidth(cw)
    local col = rankColor(e)
    row.name:SetText("|cff" .. col .. i .. ".  " .. e.name .. "|r")
    row.name:SetWidth(cw - 48)
    row.bg:SetShown(i % 2 == 1)
    row.count:SetText("|cff" .. col .. e.count .. "|r")
    row.e = e
    row:Show()
  end
  for i = #list + 1, #popf.rows do popf.rows[i]:Hide() end
  child:SetHeight(math.max(POP_ROW, #list * POP_ROW))
  popf.empty:SetShown(#list == 0)
  local pr = PauseRemaining()
  local th = UI:Theme()
  local muted = string.format("|cff%02x%02x%02x", th.muted[1] * 255, th.muted[2] * 255, th.muted[3] * 255)
  local gold = string.format("|cff%02x%02x%02x", th.gold[1] * 255, th.gold[2] * 255, th.gold[3] * 255)
  popf.foot:SetText(muted .. "You:|r " .. gold .. db.count .. "|r   " .. muted .. "lifetime " .. (db.total or 0) .. "|r" .. (pr > 0 and ("  |cffff6060Paused " .. FormatMMSS(pr) .. "|r") or ""))
end
local function applyPopMouse()
  if not popf then return end
  local through = opt.popThrough and not (IsShiftKeyDown and IsShiftKeyDown())
  popf:EnableMouse(not through)
  popf.grip:SetShown(not through and not opt.popLocked)
  for _, r in ipairs(popf.rows or {}) do r:EnableMouse(not through) end
  if popf.scroll then popf.scroll:EnableMouse(not through) end
  if popf.scroll then
    popf.scroll:EnableMouseWheel(not through)
    local bar = popf.scroll.ScrollBar or _G["StinkyFart_FartBoardScrollScrollBar"]
    if bar then bar:SetShown(not through) end
  end
end
local function savePop()
  -- top-left corner in screen units (whatever anchor dragging / resizing left behind)
  local l, t = popf:GetLeft(), popf:GetTop()
  if l and t then
    local fs, us = popf:GetEffectiveScale() or 1, UIParent:GetEffectiveScale() or 1
    opt.popAt = { math.floor(l * fs / us + 0.5), math.floor(t * fs / us + 0.5) }
  end
  opt.popW, opt.popH = math.floor(popf:GetWidth() + 0.5), math.floor(popf:GetHeight() + 0.5)
end
local function placePop()
  popf:ClearAllPoints()
  local at, p = opt.popAt, opt.popPoint
  local k = 1 / (opt.popScale or 1)           -- saved in screen units; offsets are in the board's own scale
  if at then popf:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", at[1] * k, at[2] * k)
  elseif p then popf:SetPoint(p[1], UIParent, p[2], p[3], p[4])
  else popf:SetPoint("RIGHT", UIParent, "RIGHT", -60, 80) end
end
function S:SetFartPopScale(sc)
  if not opt then return end
  if popf then savePop() end
  opt.popScale = sc
  if popf then popf:SetScale(sc); placePop(); savePop() end
  S:RefreshCurrent()
end
function S:ToggleFartPopout(show)
  if not opt then return end
  if show == nil then show = not opt.popout end
  opt.popout = show and true or false
  if show and not popf then
    -- the rank strip sits at the top, so the board needs a bit more height
    if opt.popH and opt.popH < 190 then opt.popH = 190 end
    popf = UI:Window("StinkyFart_FartBoard", "Fart Leaderboard", opt.popW or 240, opt.popH or 300, { header = 24 })
    popf:SetScale(opt.popScale or 1)
    popf:SetFrameStrata("MEDIUM")
    -- it's a HUD board: Escape doesn't close it, and no window sound every login
    popf:SetScript("OnShow", function(self) if UI.Animate then UI:Animate(self, "window") end end)
    popf.close:HookScript("OnClick", function() opt.popout = false; S:Fire("FART") end)
    popf:SetResizable(true)
    if popf.SetResizeBounds then popf:SetResizeBounds(190, 190, 600, 800)
    elseif popf.SetMinResize then popf:SetMinResize(190, 190); popf:SetMaxResize(600, 800) end
    popf:SetScript("OnDragStart", function(self) if not opt.popLocked then self:StartMoving() end end)
    popf:HookScript("OnDragStop", function() savePop() end)
    local s = UI:Text(popf, "Who is the smelliest of them all", "small"); s:SetPoint("TOP", 0, -84)
    popf.sub = s
    UI:Skin(s, function(self, th) self:SetTextColor(th.muted[1], th.muted[2], th.muted[3]) end)
    local sf = CreateFrame("ScrollFrame", "StinkyFart_FartBoardScroll", popf, "UIPanelScrollFrameTemplate"); UI:SkinScrollFrame(sf)
    sf:SetPoint("TOPLEFT", 10, -102); sf:SetPoint("BOTTOMRIGHT", -28, 26)
    popf.child = CreateFrame("Frame", nil, sf)
    popf.child:SetSize(180, POP_ROW)
    sf:SetScrollChild(popf.child)
    sf:EnableMouseWheel(true)
    -- the empty part of the list: right-click = menu, left-drag = move the board
    sf:EnableMouse(true)
    sf:RegisterForDrag("LeftButton")
    sf:SetScript("OnDragStart", function() local f = popf:GetScript("OnDragStart"); if f then f(popf) end end)
    sf:SetScript("OnDragStop", function() local f = popf:GetScript("OnDragStop"); if f then f(popf) end end)
    sf:SetScript("OnMouseUp", function(_, btn) if btn == "RightButton" and S.FartPanelMenu then S.FartPanelMenu(popf) end end)
    popf.scroll = sf
    popf.rows = {}
    popf.empty = UI:Text(popf, "No farts yet this week", "small"); popf.empty:SetPoint("TOPLEFT", 12, -106)
    UI:Skin(popf.empty, function(self, th) self:SetTextColor(th.muted[1], th.muted[2], th.muted[3]) end)
    popf.foot = UI:Text(popf, "", "small"); popf.foot:SetPoint("BOTTOMLEFT", 10, 9)
    -- resize grip (bottom-right corner)
    local grip = CreateFrame("Button", nil, popf)
    grip:SetSize(16, 16); grip:SetPoint("BOTTOMRIGHT", -3, 3)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function() popf:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function() popf:StopMovingOrSizing(); savePop(); drawPopout() end)
    popf.grip = grip
    popf:SetScript("OnSizeChanged", function() drawPopout() end)
    popf:SetScript("OnMouseUp", function(self, btn)
      if btn == "RightButton" and S.FartPanelMenu then S.FartPanelMenu(self) end   -- (names handle their own right-click)
    end)
    UI:Tip(popf, "Fart Leaderboard", function() return (opt.popLocked and "Locked in place (unlock from the right-click menu on your rank)." or "Drag to move, drag the corner to resize.") ..
      "\nRight-click a name: View player card.\nRight-click anywhere else: menu.\nThe minimap button opens and closes this board." end)
    local acc = 0
    popf:SetScript("OnUpdate", function(_, el) acc = acc + el; if acc > 0.3 then acc = 0; applyPopMouse() end end)
    placePop()
    if S.BuildRankStrip then S:BuildRankStrip(popf) end
  end
  if popf then
    popf:SetShown(opt.popout)
    popf:SetAlpha(opt.popAlpha or 1)
    applyPopMouse()
    drawPopout()
  end
  S:Fire("FART")
end
S:Listen("FART", function()
  if opt and opt.popout and not popf then S:ToggleFartPopout(true) return end
  drawPopout()
end)
S:Listen("FART_TICK", drawPopout)
S:Listen("LOGIN", function() C_Timer.After(2, function() if opt and opt.popout then S:ToggleFartPopout(true) end end) end)

---------------------------------------------------------------------------
-- Commands (/fartboard, /sf)
---------------------------------------------------------------------------
local function fartCmd(msg)
  msg = (msg or ""):lower():match("^%s*(.-)%s*$")
  if not db then return end
  local function open(sub) S:ShowMain("leaderboard"); local t = S.tabsById.leaderboard; if t and t.panel and t.panel.tabs then t.panel.tabs:Select(sub) end end
  if msg == "count" then
    local pr = PauseRemaining()
    print(TAG .. "This week: |cffffd100" .. db.count .. "|r farts (lifetime: " .. (db.total or 0) .. "). Weekly reset in " ..
      FormatDuration(SecondsToReset()) .. "." .. (pr > 0 and (" |cffff6060Points paused for " .. FormatMMSS(pr) .. ".|r") or ""))
  elseif msg == "name" then S:SetFartName()
  elseif msg == "history" then open(2)
  elseif msg == "log" or msg == "killlog" then open(3)
  elseif msg == "stats" then open(4)
  elseif msg == "ranks" then open(5)
  elseif msg == "rewards" then open(6)
  elseif msg == "badges" then open(7)
  elseif msg == "recap" then S:FartShowRecap()
  elseif msg == "loadout" then open(8)
  elseif msg == "config" or msg == "settings" or msg == "options" then open(9)
  elseif msg == "pop" or msg == "popout" then S:ToggleFartPopout()
  elseif msg == "debug" then
    debugHonor = not debugHonor
    print(TAG .. "Honor debug " .. (debugHonor and "|cff40a640ON|r: deaths and honor signals are printed here." or "OFF."))
  elseif msg == "reset" then
    db.board = {}
    print(TAG .. "Leaderboard cache cleared. Your own count is untouched.")
    changed()
  elseif msg == "version" then
    print(TAG .. "StinkyFart " .. S.version .. ".")
  else open(1) end
end
-- hooks for the testing panel (Testing.lua) - only used inside its sandbox
S.FartTest = {
  score = function(n, kb)
    for _ = 1, n do
      db.count = db.count + 1; db.total = (db.total or 0) + 1
      if kb then db.kbCount = (db.kbCount or 0) + 1; db.kbTotal = (db.kbTotal or 0) + 1 end
      S:Fire("FART_SCORED", "Test Dummy", kb)
    end
    changed()
  end,
  kills = function(n, dis)
    local log = EnsureKillLog()
    local classes = { "MAGE", "PALADIN", "PRIEST", "WARRIOR", "ROGUE", "HUNTER", "WARLOCK", "DRUID" }
    for i = 1, n do
      log.entries[#log.entries + 1] = { t = Now(), who = "Test Dummy " .. ((i - 1) % 4 + 1), zone = "Testing Grounds", sub = "", scored = false,
        reason = "no honor", dishonor = (i <= (dis or 0)) or nil, class = classes[(i - 1) % #classes + 1], level = 60 }
    end
    db.killsTotal = (db.killsTotal or 0) + n; db.dishonor = (db.dishonor or 0) + (dis or 0)
    changed()
  end,
  lead = function() for k, d in pairs(db.board) do if k ~= db.accountId then d.count = 0 end end changed() end,
  rival = function(name, n) db.board["test-" .. name] = { name = name, count = n, week = db.weekId, seen = Now() }; changed() end,
  checkWeek = function() CheckWeek() end,
  secondsToReset = function() return SecondsToReset() end,
}

S:AddCommand("fart", "[count|name|log|history|pop]", "Fart leaderboard (same as /fartboard)", fartCmd)
S:AddCommand("count", "", "Your score this week", function() fartCmd("count") end)
S:AddCommand("pop", "", "Show / hide the pop-out board", function() fartCmd("pop") end)
S:Listen("LOGIN", function() SLASH_STINKYFARTSABOARD1 = "/fartboard"; SlashCmdList.STINKYFARTSABOARD = fartCmd end)
