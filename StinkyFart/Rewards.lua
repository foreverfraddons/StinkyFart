-- StinkyFart: seasons, ranked rewards, achievement badges, chat flair and the weekly recap.
--
--   * Seasons: every 17 weekly resets (about 4 months) a new season starts and Fart Honor
--     (your rank) resets. Season 1 counts everything earned before seasons existed.
--     Seasonal rewards: to be announced.
--   * Ranked rewards: every rank you reach unlocks its emblem as a chat badge. Ranks 3, 6,
--     9 and 12 unlock a chat emoji (*toot* *nerd* *pew* *gasmask*). Rank 14 unlocks the
--     season's chat effect (Season 1: Horde red text) and a flair emoji of your choice.
--     Unlocks are kept for good (highest rank ever); the chat effect needs rank 14 in the
--     current season.
--   * Badges: Fart Leader, Stinkiest, Podium, Unbroken Wind, Gas Giant. Streak badges climb
--     tiers on consecutive weeks; a broken streak starts over, earned tiers are kept.
--   * Weekly recap: first login after the Tuesday reset shows last week's breakdown, with
--     the rank bar filling up and rank-up animations.
-- Chat badges / emojis / effects are only visible to people running StinkyFart -
-- everyone else sees the plain text.
local _, S = ...
local UI = S.UI

local MEDIA = "Interface\\AddOns\\StinkyFart\\Media\\"
local SEASON_WEEKS = 17
S.SEASON_WEEKS = SEASON_WEEKS

S.FART_EMOJI = {
  { id = "toot",    rank = 3,  name = "Toot" },
  { id = "nerd",    rank = 6,  name = "Nerd" },
  { id = "pew",     rank = 9,  name = "Pee-yew" },
  { id = "gasmask", rank = 12, name = "Gas Mask" },
}
S.FART_FLAIR = {
  { id = "warcloud", name = "War Cloud" },
  { id = "orcgrin",  name = "Orc Grin" },
  { id = "kingtoot", name = "King Toot" },
}
for _, e in ipairs(S.FART_EMOJI) do e.icon = MEDIA .. "Emoji\\" .. e.id end
for i, e in ipairs(S.FART_FLAIR) do e.icon = MEDIA .. "Emoji\\" .. e.id; e.flair = i end
-- rank 14 chat effect, a new one each season (later seasons: to be announced)
S.SEASON_EFFECTS = {
  [1] = { name = "Horde red text", hex = "e8231a" },
}

-- achievement badges. tiers = streak (or count) needed for tier I..V; honor = Fart Honor per new tier
S.FART_BADGES = {
  { id = "leader",    name = "Fart Leader",   tiers = { 1, 2, 3, 4, 5 },  honor = 0,
    desc = "Win the weekly leaderboard. Consecutive wins climb the tiers.", unit = "weeks won in a row" },
  { id = "stinkiest", name = "Stinkiest",     tiers = { 4, 8, 12, 16, 20 }, honor = 1000,
    desc = "Win every week for a whole month (4 weeks in a row). Keep it going for higher tiers.", unit = "weeks won in a row" },
  { id = "podium",    name = "Podium Regular", tiers = { 1, 2, 3, 5, 8 }, honor = 0,
    desc = "Finish the week in the top 3. Consecutive weeks climb the tiers.", unit = "top-3 weeks in a row" },
  { id = "unbroken",  name = "Unbroken Wind", tiers = { 1, 2, 4, 8, 12 }, honor = 250,
    desc = "Score 15+ farts in a week. Consecutive weeks climb the tiers.", unit = "15-fart weeks in a row" },
  { id = "dishonor",  name = "Dishonor on Your Cow", tiers = { 1, 2, 3, 4, 5 }, honor = 0,
    desc = "Most dishonorable farts in the guild that week (15 at least). Consecutive weeks climb the tiers.", unit = "weeks in a row" },
  { id = "gasgiant",  name = "Gas Giant",     tiers = { 100, 250, 500, 1000, 2500 }, honor = 250, lifetime = true,
    desc = "Lifetime farts. Never resets.", unit = "lifetime farts" },
}
S.FART_BADGE_BY = {}
local WIRE = { leader = "L", stinkiest = "S", podium = "P", unbroken = "U", gasgiant = "G", dishonor = "D" }   -- short codes for the F: message
local UNWIRE = {}
for id, c in pairs(WIRE) do UNWIRE[c] = id end
for _, b in ipairs(S.FART_BADGES) do b.icon = MEDIA .. "Badges\\" .. b.id; S.FART_BADGE_BY[b.id] = b end
local ROMAN = { "I", "II", "III", "IV", "V" }
-- how an emoji is written in chat: *toot* (StinkyFart users see the picture)
function S.EmojiCode(id, dim) return (dim and "|cff777777*" or "|cffffff00*") .. id .. "*|r" end
S.UNBROKEN_FARTS, S.DISHONOR_MIN = 15, 15
-- badge emojis: hold Stinkiest for 3 months (12 wins in a row = Stinkiest III), reach Fart Leader V
S.FART_BADGE_EMOJI = {
  { id = "stinkiest",  badge = "stinkiest", tier = 3, name = "Stinkiest",   how = "Hold Stinkiest for 3 months (Stinkiest III)" },
  { id = "fartleader", badge = "leader",    tier = 5, name = "Fart Leader", how = "Reach Fart Leader V (5 wins in a row)" },
}
for _, e in ipairs(S.FART_BADGE_EMOJI) do e.icon = MEDIA .. "Badges\\" .. (e.badge == "leader" and "leader" or "stinkiest") end
S.Roman = ROMAN

-- titles: every rank you've reached, every badge you hold, and rank 14 in a season
local BADGE_TITLE = { leader = "Fart Leader", stinkiest = "the Stinkiest", podium = "Podium Regular", unbroken = "the Unbroken",
  dishonor = "the Dishonored", gasgiant = "Gas Giant" }
S.FART_BADGE_TITLE = BADGE_TITLE
S.LOADOUT_SLOTS = 3

local function db() return S.FartDB and S:FartDB() end
local function ss() local d = db(); return d and d.ss end
local function curWeek() return S.FartCurrentWeek and S.FartCurrentWeek() or 0 end
local function seasonOf(week) return math.max(1, math.floor((week or 0) / SEASON_WEEKS) + 1) end
function S:FartSeason() return seasonOf(curWeek()) end
function S:FartSeasonEnds(season) return S.FartWeekStart((season or S:FartSeason()) * SEASON_WEEKS) end
local function rankFor(honor)
  local cur = S.FART_RANKS[1]
  for _, r in ipairs(S.FART_RANKS) do if honor >= r.min then cur = r end end
  return cur
end
S.FartRankFor = rankFor
local function commas(n) return S.Commas and S.Commas(n) or tostring(n) end

---------------------------------------------------------------------------
-- Saved data (StinkyFartDB.ss)
---------------------------------------------------------------------------
local function ensure()
  local d = db()
  if not d then return end
  if type(d.ss) ~= "table" then
    local season = S:FartSeason()
    local farts = d.count or 0
    if season == 1 then
      farts = d.total or 0                -- Season 1 counts everything earned so far
    else
      for _, h in ipairs(d.history or {}) do
        if seasonOf(h.week) == season then
          for _, e in ipairs(h.entries or {}) do if e.key == d.accountId then farts = farts + (e.count or 0) end end
        end
      end
    end
    d.ss = { season = season, farts = farts, peak = 1, chatBadge = 0, chat = { badges = true, emoji = true, effects = true },
      badges = {}, log = {}, archive = {} }
  end
  local s = d.ss
  s.badges = s.badges or {}; s.log = s.log or {}; s.archive = s.archive or {}
  s.chat = s.chat or { badges = true, emoji = true, effects = true }
  for _, b in ipairs(S.FART_BADGES) do s.badges[b.id] = s.badges[b.id] or { tier = 0, streak = 0, best = 0, times = 0 } end
  s.equip = s.equip or {}            -- up to 3 badge ids
  s.effects = s.effects or {}        -- [season] = true: chat effects you've earned (rank 14 that season)
  s.chat.titles = (s.chat.titles ~= false)
  return s
end
S.FartEnsure = function() return ensure() end

---------------------------------------------------------------------------
-- Fart Honor (seasonal). Yours is worked out here; guildmates send theirs (F: message).
---------------------------------------------------------------------------
local lifetimeHonor = S.FartHonor            -- the old (lifetime) formula, for records without seasons
-- Fart Honor counts toward your rank only at the weekly reset, so everyone ranks up at
-- the same time. myHonor() = banked (what your rank uses); myHonor(season, true) also
-- counts this week's pending honor (used at the reset itself).
local function myHonor(forSeason, withPending)
  local d, s = db(), ensure()
  local H = S.FART_HONOR
  local b = { farts = 0, weekly = 0, badges = 0, stinkiest = 0, firsts = 0, seconds = 0, thirds = 0, nBadges = 0, nStinkiest = 0, seasonal = true }
  if not d or not s then return 0, b end
  local season = forSeason or S:FartSeason()
  b.lifetime = withPending and (s.farts or 0) or math.max(0, (s.farts or 0) - (d.count or 0))
  b.kb = withPending and (s.kb or 0) or math.max(0, (s.kb or 0) - (d.kbCount or 0))
  b.kb = math.min(b.kb, b.lifetime)
  b.farts = (b.lifetime - b.kb) * H.perFart + b.kb * H.killingBlow
  for _, h in ipairs(d.history or {}) do
    if seasonOf(h.week) == season then
      for place = 1, 3 do
        local e = h.entries and h.entries[place]
        if e and e.key == d.accountId and (e.count or 0) > 0 then
          b.weekly = b.weekly + H.place[place]
          if place == 1 then b.firsts = b.firsts + 1 elseif place == 2 then b.seconds = b.seconds + 1 else b.thirds = b.thirds + 1 end
        end
      end
    end
  end
  for _, l in ipairs(s.log) do
    if l.season == season and (l.honor or 0) > 0 and (withPending or l.week ~= d.weekId) then
      if l.id == "stinkiest" then b.stinkiest = b.stinkiest + l.honor; b.nStinkiest = b.nStinkiest + 1
      else b.badges = b.badges + l.honor; b.nBadges = b.nBadges + 1 end
    end
  end
  return b.farts + b.weekly + b.badges + b.stinkiest, b
end
S.FartMyHonor = myHonor
-- honor you've earned this week that lands at the reset
function S:FartPendingHonor()
  local d = db()
  if not d or not ensure() then return 0, 0 end
  local banked = myHonor()
  local all = myHonor(nil, true)
  local kb = math.min(d.kbCount or 0, d.count or 0)
  return math.max(0, all - banked), ((d.count or 0) - kb) * S.FART_HONOR.perFart + kb * S.FART_HONOR.killingBlow
end

local function recordOf(name)
  local r = S:Get("fart", name)
  if not r and S.MainOf then
    local main = S:MainOf(name)
    r = S:Get("fart", main)
    if not r then for _, x in S:Each("fart") do if S:MainOf(x.who) == main then r = x break end end end
  end
  -- chat and addon messages can spell a name differently (surnames): try their board name
  if not r then for _, x in S:Each("fart") do if x.name and S.Full(x.name) == name then r = x break end end end
  return r
end

function S:FartHonor(name)
  if not name then return 0, {} end
  if name == S.me and db() then return myHonor() end
  local r = recordOf(name)
  if r and r.season then
    local b = { farts = 0, weekly = 0, badges = 0, stinkiest = 0, firsts = 0, seconds = 0, thirds = 0, nBadges = 0, nStinkiest = 0, seasonal = true, lifetime = 0 }
    if r.season ~= S:FartSeason() then return 0, b end    -- hasn't played since the season reset
    b.lifetime = r.sFarts or 0
    if r.season == 1 then
      -- Season 1 counts every fart they ever made: never less than their lifetime total
      -- (minus this week's, which lands at the reset)
      local thisWeek = (r.week == curWeek()) and (r.count or 0) or 0
      b.lifetime = math.max(b.lifetime, (r.total or 0) - thisWeek)
    end
    b.kb = math.min(r.sKB or 0, b.lifetime)
    b.farts = (b.lifetime - b.kb) * S.FART_HONOR.perFart + b.kb * S.FART_HONOR.killingBlow
    b.weekly = r.sPlace or 0
    b.badges = r.sBadge or 0
    return b.farts + b.weekly + b.badges, b
  end
  return lifetimeHonor(S, name)                            -- older StinkyFart versions without seasons
end

-- what someone has unlocked (peak rank, chat badge, flair, badge tiers)
local function parseBadges(str)
  local t = {}
  for c, tier in tostring(str or ""):gmatch("(%u)(%d)") do if UNWIRE[c] then t[UNWIRE[c]] = tonumber(tier) end end
  return t
end
local function myInfo()
  local s = ensure()
  if not s then return nil end
  local r = S:FartRank(S.me)
  local cb = s.chatBadge or 0
  if cb == 0 then cb = r.index elseif cb > (s.peak or 1) then cb = r.index end
  local tiers = {}
  for id, bd in pairs(s.badges) do if (bd.tier or 0) > 0 then tiers[id] = bd.tier end end
  local eq = {}
  for i = 1, S.LOADOUT_SLOTS do local id = s.equip[i]; if id and tiers[id] then eq[#eq + 1] = id end end
  local fx = s.effect
  if fx and fx ~= 0 and not s.effects[fx] then fx = nil end
  return { peak = math.max(s.peak or 1, r.index), cbadge = cb, flair = s.flair, rank = r.index, season = S:FartSeason(), badges = tiers,
    equip = eq, title = s.title, fx = fx or 0, mine = true }
end
function S:FartRewardsOf(name)
  if not name then return nil end
  if name == S.me then return myInfo() end
  local r = recordOf(name)
  if not r or not r.season then return nil end
  local rank = S:FartRank(name)
  local tiers = parseBadges(r.badges)
  local eq = {}
  for c in tostring(r.eq or ""):gmatch("%u") do local id = UNWIRE[c]; if id and tiers[id] and #eq < S.LOADOUT_SLOTS then eq[#eq + 1] = id end end
  local fx = r.fx
  if fx == nil and rank.index == 14 and r.season == S:FartSeason() then fx = r.season end   -- older versions: rank 14 this season
  return { peak = math.max(r.peak or 1, rank.index), cbadge = r.cbadge or 0, flair = r.flair, rank = rank.index, season = r.season, badges = tiers,
    equip = eq, title = r.title, fx = fx or 0, ct = r.ct }
end

-- titles you've earned: { id, text, how }
function S:FartTitleText(id)
  if type(id) ~= "string" then return nil end
  local k, v = id:sub(1, 1), id:sub(2)
  if k == "r" then local r = S.FART_RANKS[tonumber(v) or 0]; return r and r.name end
  if k == "b" then local bid = UNWIRE[v]; return bid and BADGE_TITLE[bid] end
  if k == "s" and tonumber(v) then return "Season " .. v .. " " .. S.FART_RANKS[14].name end
end
function S:FartTitles()
  local s, info = ensure(), myInfo()
  local out = {}
  if not s or not info then return out end
  for i = 1, info.peak do out[#out + 1] = { id = "r" .. i, text = S.FART_RANKS[i].name, how = "Reached rank " .. i } end
  for _, def in ipairs(S.FART_BADGES) do
    if info.badges[def.id] then out[#out + 1] = { id = "b" .. WIRE[def.id], text = BADGE_TITLE[def.id], how = "Earned the " .. def.name .. " badge" } end
  end
  for season in pairs(s.effects) do out[#out + 1] = { id = "s" .. season, text = S:FartTitleText("s" .. season), how = "Reached rank 14 in Season " .. season } end
  return out
end
function S:FartEffectsEarned()
  local s, out = ensure(), {}
  for season in pairs(s and s.effects or {}) do
    local fx = S.SEASON_EFFECTS[season]
    if fx then out[#out + 1] = { season = season, name = fx.name, hex = fx.hex } end
  end
  table.sort(out, function(a, b) return a.season < b.season end)
  return out
end
-- equip / unequip a badge (3 slots). slot = nil: toggle into the first free slot
function S:FartEquipBadge(id, slot)
  local s, info = ensure(), myInfo()
  if not s or not info then return false end
  if id and not info.badges[id] then S:Print("You haven't earned that badge yet.") return false end
  if slot then
    for i = 1, S.LOADOUT_SLOTS do if s.equip[i] == id then s.equip[i] = nil end end
    s.equip[slot] = id
  else
    for i = 1, S.LOADOUT_SLOTS do if s.equip[i] == id then s.equip[i] = nil; S:Fire("FART"); return true end end
    local free
    for i = 1, S.LOADOUT_SLOTS do if not s.equip[i] then free = i break end end
    if not free then S:Print("All " .. S.LOADOUT_SLOTS .. " badge slots are full - unequip one first.") return false end
    s.equip[free] = id
  end
  S:Fire("FART")
  return true
end

-- extra fields for our F: record (Leaderboard publish)
function S:FartRewardFields()
  local s, info = ensure(), myInfo()
  if not s or not info then return {} end
  local _, b = myHonor()
  local parts = {}
  for _, bd in ipairs(S.FART_BADGES) do local t = info.badges[bd.id]; if t then parts[#parts + 1] = WIRE[bd.id] .. t end end
  return { season = info.season, sFarts = b.lifetime, sKB = b.kb, sPlace = b.weekly, sBadge = b.badges + b.stinkiest, peak = info.peak, wdis = S:FartWeekDishonor(),
    cbadge = (s.chatBadge == -1) and 0 or info.cbadge, flair = (info.peak >= 14) and s.flair or nil, badges = table.concat(parts),
    eq = (function() local t = {}; for _, id in ipairs(info.equip) do t[#t + 1] = WIRE[id] end; return table.concat(t) end)(),
    title = (info.title and S:FartTitleText(info.title)) and info.title or nil, fx = info.fx,
    kbT = (db() and db().kbTotal) or 0, ct = S.FartCardThemeWire and S:FartCardThemeWire() or nil }
end

---------------------------------------------------------------------------
-- Unlocks: peak rank, notifications
---------------------------------------------------------------------------
local function rewardsForRank(i)
  local out = { { kind = "badge", text = "Chat badge: " .. S.FART_RANKS[i].name .. " emblem", icon = S.FART_RANKS[i].icon } }
  for _, e in ipairs(S.FART_EMOJI) do
    if e.rank == i then out[#out + 1] = { kind = "emoji", text = "Chat emoji " .. S.EmojiCode(e.id), icon = e.icon } end
  end
  if i == 14 then
    local fx = S.SEASON_EFFECTS[S:FartSeason()]
    out[#out + 1] = { kind = "effect", text = "Chat effect: " .. (fx and fx.name or "to be announced"), icon = MEDIA .. "Emoji\\warcloud" }
    out[#out + 1] = { kind = "flair", text = "Pick a flair emoji (Rewards page)", icon = MEDIA .. "Emoji\\kingtoot" }
    -- the season's player card theme (Season 1: Season 1 Warfart - red and glowing)
    local ct
    for _, t in ipairs(S.CARD_THEMES or {}) do if t.season == S:FartSeason() then ct = t end end
    out[#out + 1] = { kind = "card", text = "Player card theme: " .. (ct and ("|cffff4a30" .. ct.name .. "|r") or "to be announced"), icon = MEDIA .. "Badges\\cardtheme" }
  end
  return out
end
S.FartRewardsForRank = rewardsForRank

local function checkPeak()
  local s = ensure()
  if not s or not S.me then return end
  local r = S:FartRank(S.me)
  local old = s.peak or 1
  if r.index > old then s.peak = r.index end     -- (rank only moves at the reset; the recap shows the rewards)
end
S.notifyActions.rewards = function() S:ShowFartPage(6) end

---------------------------------------------------------------------------
-- Badges
---------------------------------------------------------------------------
-- streak/count reached `value` for badge id: returns the new tier if one was earned
local function bumpBadge(id, value, week, newBadges)
  local s = ensure()
  local def, st = S.FART_BADGE_BY[id], s.badges[id]
  if not def.lifetime then st.streak = value; st.best = math.max(st.best or 0, value) end
  local tier = 0
  for i, need in ipairs(def.tiers) do if value >= need then tier = i end end
  local earned
  if id == "stinkiest" then
    -- every 4 weeks in a row earns Stinkiest again (tier = how far the streak got)
    if value > 0 and value % 4 == 0 then earned = math.min(5, value / 4) end
  elseif tier > (st.tier or 0) then
    earned = tier
  end
  if earned then
    st.tier = math.max(st.tier or 0, earned)
    st.times = (st.times or 0) + 1
    st.last = week
    s.log[#s.log + 1] = { id = id, tier = earned, season = seasonOf(week), week = week, honor = def.honor, t = S.Now() }
    while #s.log > 300 do table.remove(s.log, 1) end
    if newBadges then newBadges[#newBadges + 1] = { id = id, tier = earned, honor = def.honor } end
    return earned
  end
end
local function breakStreak(id) local s = ensure(); if s then s.badges[id].streak = 0 end end
function S:FartBadge(id) local s = ensure(); return s and s.badges[id] end

-- every point counts toward this season (it reaches your rank at the reset)
S:Listen("FART_SCORED", function(_, kb)
  local s = ensure()
  if s then
    s.farts = (s.farts or 0) + 1
    if kb then s.kb = (s.kb or 0) + 1 end
  end
end)

-- farts taken back (2.0.1 loading-screen bug)
S:Listen("FART_UNSCORED", function(n, nkb)
  local s = ensure()
  if s then
    s.farts = math.max(0, (s.farts or 0) - (n or 0))
    s.kb = math.max(0, (s.kb or 0) - (nkb or 0))
  end
end)

-- dishonorable kills this week (yours) and what guildmates report (for Dishonor on Your Cow)
function S:FartWeekDishonor()
  local d = db()
  local log = d and d.killLog and d.killLog[1]
  local n = 0
  if log and log.week == d.weekId then for _, e in ipairs(log.entries or {}) do if e.dishonor then n = n + 1 end end end
  return n
end
function S:FartWeekKills()
  local d = db()
  local log = d and d.killLog and d.killLog[1]
  return (log and log.week == d.weekId) and #(log.entries or {}) or 0
end
local function guildDisTop(week)
  local s, d = ensure(), db()
  local top, who = 0, nil
  for name, v in pairs(s and s.disSeen and s.disSeen[week] or {}) do
    if v.acct ~= d.accountId and (v.n or 0) > top then top, who = v.n, name end
  end
  return top, who
end
S.FartGuildDisTop = guildDisTop
S:Listen("STORE", function(store, key, rec)
  if store ~= "fart" or type(rec) ~= "table" or not rec.wdis or not rec.week then return end
  local s = ensure()
  if not s or key == S.me then return end
  s.disSeen = s.disSeen or {}
  s.disSeen[rec.week] = s.disSeen[rec.week] or {}
  s.disSeen[rec.week][key] = { n = rec.wdis, acct = rec.acct }
  for w in pairs(s.disSeen) do if w < curWeek() - 2 then s.disSeen[w] = nil end end
end)
S.notifyActions.badges = function() S:ShowFartPage(7) end

---------------------------------------------------------------------------
-- Weekly reset: badges, season rollover and the recap
---------------------------------------------------------------------------
local PLACE_NAME = { "1st", "2nd", "3rd" }
-- Season 1 counts every fart ever made. Make sure nothing from before seasons got lost:
-- your lifetime total is at least what your saved weekly history adds up to, and your
-- Season 1 farts are at least your lifetime total.
local function countHistory()
  local s, d = ensure(), db()
  if not s or not d then return 0 end
  local hist = d.count or 0
  for _, h in ipairs(d.history or {}) do
    for _, e in ipairs(h.entries or {}) do if e.key == d.accountId and h.week ~= d.weekId then hist = hist + (e.count or 0) end end
  end
  local added = 0
  if hist > (d.total or 0) then added = hist - (d.total or 0); d.total = hist end
  if S:FartSeason() == 1 and (s.season or 1) == 1 and (s.farts or 0) < (d.total or 0) then
    added = math.max(added, d.total - (s.farts or 0))
    s.farts = d.total
  end
  return added
end
S.FartCountHistory = countHistory

S:Listen("FART_WEEK_END", function(info)
  local s, d = ensure(), db()
  if not s then return end
  local histAdded = (seasonOf(info.week) == 1) and countHistory() or 0
  local week, list = info.week, info.list or {}
  local place
  for i, e in ipairs(list) do if e.key == d.accountId and (e.count or 0) > 0 then place = i break end end
  local count = info.count or 0
  local oldSeason, newSeason = seasonOf(week), seasonOf(info.newWeek or week + 1)
  local newBadges = {}
  local leaderTier0, stinkTier0 = s.badges.leader.tier or 0, s.badges.stinkiest.tier or 0
  local ks = S.FartKillStats and S:FartKillStats(1) or { kills = 0 }
  local dis = 0
  local log = d.killLog and d.killLog[1]
  if log and log.week == week then for _, e in ipairs(log.entries or {}) do if e.dishonor then dis = dis + 1 end end else ks = { kills = 0 } end
  -- streak badges
  local lb, pb, ub, db2 = s.badges.leader, s.badges.podium, s.badges.unbroken, s.badges.dishonor
  if place == 1 then
    local streak = (lb.streak or 0) + 1
    bumpBadge("leader", streak, week, newBadges)
    bumpBadge("stinkiest", streak, week, newBadges)
  else breakStreak("leader"); breakStreak("stinkiest") end
  if place then bumpBadge("podium", (pb.streak or 0) + 1, week, newBadges) else breakStreak("podium") end
  if count >= S.UNBROKEN_FARTS then bumpBadge("unbroken", (ub.streak or 0) + 1, week, newBadges) else breakStreak("unbroken") end
  local disTop = guildDisTop(week)
  if dis >= S.DISHONOR_MIN and dis >= disTop then bumpBadge("dishonor", (db2.streak or 0) + 1, week, newBadges) else breakStreak("dishonor") end
  -- offline for a week or more: those weeks broke every streak
  if (info.newWeek or week + 1) - week > 1 then for _, id in ipairs({ "leader", "stinkiest", "podium", "unbroken", "dishonor" }) do breakStreak(id) end end
  bumpBadge("gasgiant", d.total or 0, week, newBadges)

  -- the recap
  local after = myHonor(oldSeason, true)                 -- this week's pending honor lands now
  local placeHonor = place and S.FART_HONOR.place[place] or 0
  local badgeHonor = 0
  for _, nb in ipairs(newBadges) do badgeHonor = badgeHonor + (nb.honor or 0) end
  local kbN = math.min(info.kb or 0, count)
  local fartHonor = (count - kbN) * S.FART_HONOR.perFart + kbN * S.FART_HONOR.killingBlow
  local gained = fartHonor + placeHonor + badgeHonor
  local before = math.max(0, after - gained)
  local rB, rA = rankFor(before), rankFor(after)
  local rewards = {}
  local peak0 = s.peak or 1
  for i = math.max(rB.index, peak0) + 1, rA.index do for _, rw in ipairs(rewardsForRank(i)) do rewards[#rewards + 1] = rw end end
  if rA.index > peak0 then s.peak = rA.index end
  if rA.index == 14 and not s.effects[oldSeason] then
    s.effects[oldSeason] = true
    if s.effect == nil then s.effect = oldSeason end
    local fx = S.SEASON_EFFECTS[oldSeason]
    rewards[#rewards + 1] = { kind = "title", text = "Title: |cffd8c8a8<" .. S:FartTitleText("s" .. oldSeason) .. ">|r", icon = S.FART_RANKS[14].icon }
    if fx then rewards[#rewards + 1] = { kind = "effect", text = "Chat effect kept for good: |cff" .. fx.hex .. fx.name .. "|r", icon = MEDIA .. "Emoji\\warcloud" } end
    for _, t in ipairs(S.CARD_THEMES or {}) do
      if t.season == oldSeason then
        local listed = false
        for _, x in ipairs(rewards) do if x.kind == "card" then listed = true; x.text = x.text .. " (equipped - change it in your Loadout)" end end
        if not listed then rewards[#rewards + 1] = { kind = "card", text = "Player card theme: |cffff4a30" .. t.name .. "|r (equipped - change it in your Loadout)", icon = MEDIA .. "Badges\\cardtheme" } end
        if not s.cardTheme then s.cardTheme = t.id end
      end
    end
  end
  for _, e in ipairs(S.FART_BADGE_EMOJI) do
    local was = (e.badge == "leader") and leaderTier0 or stinkTier0
    if was < e.tier and (s.badges[e.badge].tier or 0) >= e.tier then
      rewards[#rewards + 1] = { kind = "emoji", text = "Badge emoji " .. S.EmojiCode(e.id), icon = e.icon }
    end
  end
  s.recap = { week = week, season = oldSeason, count = count, kb = kbN, place = place, placeName = place and PLACE_NAME[place], placeHonor = placeHonor,
    fartHonor = fartHonor, badgeHonor = badgeHonor, before = before, after = after, kills = ks.kills or 0, dis = dis,
    topClass = ks.topClass, topClassN = ks.topClassN, nem = ks.nemesis and ks.nemesis.name, nemN = ks.nemesis and ks.nemesis.kills,
    badges = newBadges, rewards = rewards, seasonEnd = newSeason > oldSeason and newSeason or nil, t = S.Now() }
  if oldSeason == 1 and not s.histNoted then
    s.histNoted = true
    s.recap.histNote = (s.farts or 0)
    s.recap.histAdded = histAdded
  end
  -- season rollover: archive the finished season, Fart Honor starts over
  if newSeason > (s.season or 1) then
    s.archive[s.season or oldSeason] = { honor = after, rank = rA.index, farts = s.farts }
    s.season = newSeason
    s.farts = 0; s.kb = 0
  end
  if S.UpdateRankPlate then S:UpdateRankPlate() end
  S:FartShowRecapSoon()
end)

---------------------------------------------------------------------------
-- Chat: emojis, rank badges, the rank 14 effect (only seen by addon users)
---------------------------------------------------------------------------
local EMO = {}
for _, e in ipairs(S.FART_EMOJI) do EMO[e.id] = e end
for _, e in ipairs(S.FART_FLAIR) do EMO[e.id] = e end
for _, e in ipairs(S.FART_BADGE_EMOJI) do EMO[e.id] = e end
local function allowed(info, e)
  if not info then return false end
  if e.badge then return ((info.badges or {})[e.badge] or 0) >= e.tier end
  if e.flair then return (info.peak or 0) >= 14 and info.flair == e.flair end
  return (info.peak or 0) >= e.rank
end
S.FartEmojiAllowed = allowed

local function IsSecret(v) return issecretvalue ~= nil and issecretvalue(v) end
local SLASHES = { "\239\188\143", "\226\136\149", "\226\129\132", "\226\167\184", "\226\149\177" }
local function slashAt(text, i)
  if text:sub(i, i) == "/" then return 1 end
  local three = text:sub(i, i + 2)
  for _, sl in ipairs(SLASHES) do if three == sl then return 3 end end
  return 0
end
local function hasSlash(text) return slashAt(text, 1) > 0 or text:find("/", 1, true) or text:find("\239\188\143", 1, true) or text:find("\226[\129\136\149\167]") end
-- swap /toot etc. for the picture. Tolerant of what some channels (guild / officer) slip
-- into the text: invisible characters, colour codes, a full-width slash.
function S.FartSwapEmoji(text, info)
  local out, i, n, changed = {}, 1, #text, false
  while i <= n do
    local done = false
    -- *toot* typed inline (what the emoji button puts in /say, party, whispers ...)
    if text:sub(i, i) == "*" and not (i > 1 and text:sub(i - 1, i - 1):match("%w")) then
      local w, close = text:match("^%*(%a+)%*()", i)
      local e = w and EMO[w:lower()]
      if e and allowed(info, e) and not text:sub(close, close):match("%w") then
        out[#out + 1] = "|T" .. e.icon .. ":18:18|t"; changed = true; i = close; done = true
      end
    end
    if not done then
      local slash = slashAt(text, i)
      -- part of a word / link (a/b, x.com/toot) - but a colour code right before is fine
      if slash > 0 and i > 1 and text:sub(i - 1, i - 1):match("[%w/:%.]") and not (i > 10 and text:sub(i - 10, i - 1):match("^|c%x%x%x%x%x%x%x%x$")) then slash = -slash end
      if slash < 0 then
        out[#out + 1] = text:sub(i, i - slash - 1); i = i - slash
      elseif slash > 0 then
        local j, letters, lastEnd = i + slash, {}, nil
        while j <= n do
          local ch = text:sub(j, j)
          local b = ch:byte()
          if ch:match("%a") then letters[#letters + 1] = ch; lastEnd = j; j = j + 1
          elseif b >= 128 then j = j + 1                                                   -- invisible / non-ASCII
          elseif ch == "|" and text:sub(j + 1, j + 1) == "c" and text:sub(j + 2, j + 9):match("^%x%x%x%x%x%x%x%x$") then j = j + 10
          elseif ch == "|" and text:sub(j + 1, j + 1) == "r" then j = j + 2
          else break end
        end
        local e = lastEnd and EMO[table.concat(letters):lower()]
        if e and allowed(info, e) then
          out[#out + 1] = "|T" .. e.icon .. ":18:18|t"; changed = true; i = lastEnd + 1
        else
          out[#out + 1] = text:sub(i, i + slash - 1); i = i + slash
        end
      else
        out[#out + 1] = text:sub(i, i); i = i + 1
      end
    end
  end
  return table.concat(out), changed
end

---------------------------------------------------------------------------
-- Guild / officer chat: the game hands addons a protected code (|K...|k) instead of the
-- text, so /toot can't be found in it. The sender's addon sends a small note on our addon
-- channel saying which emojis the message had; receivers add them to that line (at the
-- start if the message began with the emoji, otherwise at the end).
---------------------------------------------------------------------------
local PROTECTED = { GUILD = true, OFFICER = true }
local notices = {}                 -- [sender] = { { ct, pos, ids, t }, ... }
local function pushNotice(key, ct, pos, ids)
  if not key then return end
  local list = notices[key] or {}
  local now = GetTime()
  for i = #list, 1, -1 do if now - list[i].t > 90 then table.remove(list, i) end end
  list[#list + 1] = { ct = ct, pos = pos, ids = ids, t = now }
  notices[key] = list
end
local function takeNotice(key, ct)
  local list = key and notices[key]
  if not list then return nil end
  local now = GetTime()
  for i, n in ipairs(list) do
    if n.ct == ct and now - n.t <= ((n.pos == "e") and 90 or 30) then table.remove(list, i) return n end
  end
end
-- emoji ids in a message you're sending (only ones you've unlocked), and where they sit
local function scanTokens(text, info)
  local ids, pos = {}, "e"
  local first = true
  local found = {}
  for start, w in text:gmatch("()%*(%a+)%*") do found[#found + 1] = { start, w, "*" } end
  for start, w in text:gmatch("()/(%a+)") do found[#found + 1] = { start, w, "/" } end
  table.sort(found, function(a, b) return a[1] < b[1] end)
  for _, f in ipairs(found) do
    local start, w = f[1], f[2]
    local prev = start > 1 and text:sub(start - 1, start - 1) or ""
    local e = EMO[w:lower()]
    if e and allowed(info, e) and not prev:match(f[3] == "*" and "%w" or "[%w/:%.]") then
      if first and S.Trim(text:sub(1, start - 1)) == "" then pos = "s" end
      ids[#ids + 1] = e.id
      first = false
    end
  end
  return ids, pos
end
local lastNote, lastNoteT = nil, 0
function S.FartEmojiNote(text, chatType)
  if not S.active or type(text) ~= "string" or not PROTECTED[chatType or ""] or S.testMode then return end
  if text == lastNote and GetTime() - lastNoteT < 1.5 then return end    -- already sent for this message
  lastNote, lastNoteT = text, GetTime()
  local info = myInfo()
  local ids, pos = scanTokens(text, info)
  local ph = S.FartPlaceholderIds and S.FartPlaceholderIds(text)
  if ph then
    ids, pos = {}, "o"
    for _, id in ipairs(ph) do if allowed(info, EMO[id]) then ids[#ids + 1] = id end end
  elseif S.armed and S.armed.ct == chatType and GetTime() - S.armed.t < 300 then
    for _, id in ipairs(S.armed.ids) do ids[#ids + 1] = id end           -- picked with the emoji button
  end
  if #ids == 0 then return end
  pushNotice(S.me, chatType, pos, ids)                                      -- for your own copy of the line
  local send = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
  if send and IsInGuild() then pcall(send, "STNKFART", "E:" .. chatType .. ":" .. pos .. ":" .. table.concat(ids, ","), "GUILD") end
end
-- what people without StinkyFart see for an emoji-only message (addon users see the picture)
local function placeholder(ids)
  local t = {}
  for _, id in ipairs(ids) do t[#t + 1] = "*" .. id .. "*" end
  return table.concat(t, " ")
end
local function placeholderIds(msg)
  local m = S.Trim(msg)
  if not m:match("^%*%a+%*[%*%a ]*$") then return nil end
  local ids = {}
  for w in m:gmatch("%*(%a+)%*") do if not EMO[w:lower()] then return nil end ids[#ids + 1] = w:lower() end
  local rebuilt = placeholder(ids)
  return (#ids > 0 and rebuilt == m) and ids or nil
end
S.FartPlaceholderIds = placeholderIds
S.FartPlaceholder = placeholder
function S.FartProtected(ct) return PROTECTED[ct or ""] and true or false end

-- "add this emoji to the message I'm typing" (guild / officer): remembered until you press
-- Enter - the game sends your text, and the note goes out with it.
S.armed = nil
function S.FartArmEmoji(ids, chatType)
  if not S.active or #ids == 0 then return false end
  local info = myInfo()
  local ok = {}
  for _, id in ipairs(ids) do local e = EMO[id]; if e and allowed(info, e) then ok[#ok + 1] = id end end
  if #ok == 0 then return false end
  chatType = chatType or "SAY"
  S.armed = { ct = chatType, ids = ok, t = GetTime() }
  S:Fire("EMOJI_ARMED")
  return true
end

S:On("CHAT_MSG_ADDON", function(_, prefix, text, chan, sender)
  if IsSecret(prefix) or IsSecret(text) or IsSecret(sender) then return end
  if prefix ~= "STNKFART" or chan ~= "GUILD" or type(text) ~= "string" then return end
  local ct, pos, list = text:match("^E:(%u+):([seo]):([%a,]+)$")
  if not ct then return end
  local key = S.Full(sender)
  if key == S.me or (S.FartIsMe and S.FartIsMe(sender)) then return end      -- your own: already noted locally
  local ids = {}
  for id in list:gmatch("%a+") do if EMO[id] and #ids < 8 then ids[#ids + 1] = id end end
  pushNotice(key, ct, pos, ids)
end)
S.FartTakeNotice = takeNotice

function S:FartDecorate(msg, who, note)
  local s = ensure()
  if not s or type(msg) ~= "string" or IsSecret(msg) then return msg end
  local info = S:FartRewardsOf(who)
  if not info then return msg end
  local out, changed = msg, false
  if s.chat.emoji then
    local c2
    out, c2 = S.FartSwapEmoji(out, info)
    changed = changed or c2
    local ph = placeholderIds(msg)
    if ph and not note then note = { ids = ph, pos = "o" } end
    if note then
      local icons = {}
      for _, id in ipairs(note.ids) do local e = EMO[id]; if e and allowed(info, e) then icons[#icons + 1] = "|T" .. e.icon .. ":20:20|t" end end
      if #icons > 0 then
        local str = table.concat(icons, " ")
        if note.pos == "o" and (ph or not msg:find("^|K")) then out = str            -- emoji-only: just the picture(s)
        elseif note.pos == "o" then out = str                                    -- (protected: the line is re-printed)
        elseif note.pos == "s" then out = str .. " " .. out
        else out = out .. " " .. str end
        changed = true
      end
    end
  end
  if s.chat.effects and (info.fx or 0) > 0 then
    local fx = S.SEASON_EFFECTS[info.fx]
    if fx then out = "|cff" .. fx.hex .. out:gsub("|r", "|r|cff" .. fx.hex) .. "|r"; changed = true end
  end
  local pre = ""
  if s.chat.badges and (info.cbadge or 0) > 0 and S.FART_RANKS[info.cbadge] then pre = pre .. "|T" .. S.FART_RANKS[info.cbadge].icon .. ":16:16|t" end
  if s.chat.badges then
    for _, id in ipairs(info.equip or {}) do local def = S.FART_BADGE_BY[id]; if def then pre = pre .. "|T" .. def.icon .. ":14:14|t" end end
  end
  local tt = s.chat.titles and S:FartTitleText(info.title)
  if tt then pre = pre .. (pre ~= "" and " " or "") .. "|cffd8c8a8<" .. tt .. ">|r" end
  if pre ~= "" then out = pre .. " " .. out; changed = true end
  return changed and out or msg
end

local CHAT_EVENTS = { "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER", "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER",
  "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING", "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM",
  "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER", "CHAT_MSG_CHANNEL" }
-- is this chat line from you? Match on your character's GUID (arg 12) - names on Forever can
-- differ between the chat line and UnitName (surnames, realm suffixes)
local function isMe(author, guid)
  local pg = UnitGUID and UnitGUID("player")
  if guid and pg and not IsSecret(guid) and guid == pg then return true end
  local a = S.Full(author)
  if not a then return false end
  if a == S.me then return true end
  local full = GetUnitName and GetUnitName("player", true)
  if full and not IsSecret(full) and S.Full(full) == a then return true end
  if UnitFullName then
    local n, r = UnitFullName("player")
    if n and not IsSecret(n) and (n == a or (r and (n .. "-" .. r) == author)) then return true end
  end
  local d = db()
  return d and d.displayName and S.Full(d.displayName) == a or false
end
S.FartIsMe = isMe
S.emojiStats = { seen = 0, changed = 0 }
local function filter(frame, event, msg, author, ...)
  if not S.active or type(msg) ~= "string" or IsSecret(msg) or IsSecret(author) then return false end
  local st = S.emojiStats
  st.seen = st.seen + 1
  local guid = select(10, ...)
  local who
  if event == "CHAT_MSG_WHISPER_INFORM" or isMe(author, guid) then who = S.me else who = S.Full(author) end
  if msg:find("/", 1, true) then st.lastMsg, st.lastAuthor, st.lastWho, st.lastEvent = msg, author, who, event end
  local ct = event:match("^CHAT_MSG_(.+)$")
  local lineID = select(9, ...)
  st.lines = st.lines or {}
  local cached = lineID and not IsSecret(lineID) and st.lines[lineID]
  local note
  if cached then note = cached.note
  elseif not hasSlash(msg) then note = takeNotice(who, ct) or takeNotice(S.Full(author), ct) end
  if lineID and not IsSecret(lineID) and not cached then
    st.lines[lineID] = { note = note }
    st.lineOrder = st.lineOrder or {}
    table.insert(st.lineOrder, lineID)
    if #st.lineOrder > 200 then st.lines[table.remove(st.lineOrder, 1)] = nil end
  end
  st.lastNote = note and table.concat(note.ids, ",") or st.lastNote
  local ok, out = pcall(S.FartDecorate, S, msg, who, note)
  if not ok then st.lastError = out return false end
  -- protected guild / officer line from a StinkyFart user: hide it, wait a moment for their
  -- emoji note, then print it ourselves (with the picture if a note came)
  if PROTECTED[ct] and msg:find("^|K") and frame and frame.AddMessage and lineID and not IsSecret(lineID) and S:FartRewardsOf(who) then
    S.FartHold(frame, ct, msg, author, who, guid, lineID, note)
    return true
  end
  local swapped = out:find("Emoji\\", 1, true) ~= nil
  if hasSlash(msg) then st.lastSwapped = swapped end
  -- keep your own last line per channel (others' messages don't push it out)
  local a = S.Full(author)
  local named = a and (a == S.me or (S.me and a:find("^" .. S.me:gsub("%p", "%%%%%0"))))
  if who == S.me or named then
    st.mine = st.mine or {}
    local info = S:FartRewardsOf(who)
    st.mine[event] = { msg = msg, swapped = swapped, author = author, who = who, me = (who == S.me), guid = guid, note = note and table.concat(note.ids, ","),
      peak = info and info.peak, hasSlash = hasSlash(msg) and true or false, t = GetTime() }
  end
  if out ~= msg then st.changed = st.changed + 1; return false, out, author, ... end
  return false
end
S.FartChatFilter = filter

local holds = {}
local function reprint(frame, ct, author, guid, lineID, body)
  local info = ChatTypeInfo and ChatTypeInfo[ct] or { r = 1, g = 1, b = 1 }
  local fmt = _G["CHAT_" .. ct .. "_GET"] or ("[" .. ct:sub(1, 1) .. ct:sub(2):lower() .. "] %s: ")
  local shown = S.Full(author) or author
  local hex = "ffffff"
  if guid and not IsSecret(guid) and GetPlayerInfoByGUID then
    local okc, _, cf = pcall(GetPlayerInfoByGUID, guid)
    if okc and cf then hex = S.ClassHex(cf) end
  end
  local link = "|Hplayer:" .. author .. ":" .. tostring(lineID or 0) .. ":" .. ct .. "|h[|cff" .. hex .. shown .. "|r]|h"
  local line = fmt:format(link) .. body
  if CHAT_TIMESTAMP_FORMAT and BetterDate then local okt, ts = pcall(BetterDate, CHAT_TIMESTAMP_FORMAT, time()); if okt and ts then line = ts .. line end end
  pcall(frame.AddMessage, frame, line, info.r, info.g, info.b, info.id)
end
function S.FartHold(frame, ct, msg, author, who, guid, lineID, note)
  local h = holds[lineID]
  if not h then
    h = { frames = {}, ct = ct, msg = msg, author = author, who = who, guid = guid, lineID = lineID, note = note }
    holds[lineID] = h
    C_Timer.After(0.6, function()
      holds[lineID] = nil
      local n = h.note or takeNotice(h.who, h.ct) or takeNotice(S.Full(h.author), h.ct)
      local st = S.emojiStats
      if st.lines and st.lines[lineID] then st.lines[lineID].note = n end
      if h.who == S.me and st.mine and st.mine["CHAT_MSG_" .. h.ct] then st.mine["CHAT_MSG_" .. h.ct].note = n and table.concat(n.ids, ",") end
      local ok, out = pcall(S.FartDecorate, S, h.msg, h.who, n)
      if not ok then out = h.msg end
      for _, f in ipairs(h.frames) do reprint(f, h.ct, h.author, h.guid, lineID, out) end
    end)
  end
  for _, f in ipairs(h.frames) do if f == frame then return end end
  h.frames[#h.frames + 1] = frame
end

-- (emojis are written *toot* in chat - the old /toot commands are gone)

---------------------------------------------------------------------------
-- Weekly recap window: the rank bar fills with last week's Fart Honor, rank-ups
-- flash with a sound, then the breakdown and rewards
---------------------------------------------------------------------------
local rc
local function playRankUp()
  if PlaySound then
    if not pcall(PlaySound, 888) then pcall(PlaySound, SOUNDKIT and SOUNDKIT.UI_EPICLOOT_TOAST) end
  end
  if S.PlayFart then S:PlayFart(true) end
end
S.FartPlayRankUp = playRankUp
local function setBar(honor)
  local r = rankFor(honor)
  local nxt = S.FART_RANKS[r.index + 1]
  rc.icon:SetTexture(r.icon)
  rc.rname:SetText("|cff9dff5e" .. r.name .. "|r  |cff888888rank " .. r.index .. " of 14|r")
  local pct = nxt and (honor - r.min) / (nxt.min - r.min) or 1
  rc.fill:SetWidth(math.max(1, (rc.track:GetWidth() - 2) * math.max(0, math.min(1, pct))))
  rc.btext:SetText(commas(math.floor(honor)) .. (nxt and (" / " .. commas(nxt.min)) or "  -  top rank!") .. " Fart Honor")
  return r
end
local function lines(rec)
  local out = {}
  local function add(l, v) out[#out + 1] = "|cffd8c8a8" .. l .. "|r  " .. v end
  local kb = rec.kb or 0
  add("Assisted farts", (rec.count - kb) .. " x " .. S.FART_HONOR.perFart .. " = |cff9dff5e+" .. commas((rec.count - kb) * S.FART_HONOR.perFart) .. "|r")
  if kb > 0 then add("Killing blows", kb .. " x " .. S.FART_HONOR.killingBlow .. " = |cff9dff5e+" .. commas(kb * S.FART_HONOR.killingBlow) .. "|r") end
  add("Weekly placement", (rec.place and rec.placeName) and (rec.placeName .. " = |cff9dff5e+" .. commas(rec.placeHonor or 0) .. "|r") or "|cff888888outside the top 3|r")   -- (4th place and lower: a place with no name)
  if #rec.badges > 0 then
    local t = {}
    for _, b in ipairs(rec.badges) do local def = S.FART_BADGE_BY[b.id]; t[#t + 1] = "|T" .. def.icon .. ":14:14|t " .. def.name .. " " .. ROMAN[b.tier] end
    add("Badges", table.concat(t, ", ") .. (rec.badgeHonor > 0 and ("  = |cff9dff5e+" .. commas(rec.badgeHonor) .. "|r") or ""))
  end
  add("Total", "|cffffd100+" .. commas(rec.after - rec.before) .. " Fart Honor|r")
  out[#out + 1] = " "
  out[#out + 1] = "|cffd8c8a8Kills|r " .. rec.kills .. "   |cffd8c8a8Dishonorable farts|r " .. rec.dis ..
    "   |cffd8c8a8Most killed|r " .. (rec.topClass and ("|cff" .. S.FartClassHex(rec.topClass) .. S.FartClassName(rec.topClass) .. "|r (" .. (rec.topClassN or 0) .. ")") or "-")
  out[#out + 1] = "|cffd8c8a8Nemesis|r " .. (rec.nem and (rec.nem .. " (" .. (rec.nemN or 0) .. " kills)") or "|cff888888none|r")
  return table.concat(out, "\n")
end
local function buildRecap()
  rc = UI:Window("StinkyFart_Recap", "Week in Review", 460, 430)
  rc:SetFrameStrata("DIALOG")
  rc.season = rc:CreateTexture(nil, "ARTWORK"); rc.season:SetSize(28, 28); rc.season:SetPoint("TOPRIGHT", -36, -2); rc.season:SetTexture(MEDIA .. "season")
  rc.week = UI:Text(rc, "", "small", "CENTER"); rc.week:SetPoint("TOP", 0, -38)
  rc.glow = rc:CreateTexture(nil, "BACKGROUND", nil, 2); rc.glow:SetTexture(UI.ART.glow); rc.glow:SetBlendMode("ADD")
  rc.glow:SetSize(150, 150); rc.glow:SetPoint("TOP", 0, -38); rc.glow:SetVertexColor(0.6, 1, 0.3, 0.3)
  rc.icon = rc:CreateTexture(nil, "ARTWORK"); rc.icon:SetSize(72, 72); rc.icon:SetPoint("TOP", 0, -76)
  rc.rname = UI:Text(rc, "", "large", "CENTER"); rc.rname:SetPoint("TOP", rc.icon, "BOTTOM", 0, -6)
  rc.track = CreateFrame("Frame", nil, rc, BackdropTemplateMixin and "BackdropTemplate" or nil)
  rc.track:SetSize(380, 16); rc.track:SetPoint("TOP", rc.rname, "BOTTOM", 0, -10)
  UI:Skin(rc.track, function(self, th) UI.Flat(self, th.field, 1, th.edge, 1, 1) end)
  rc.fill = rc.track:CreateTexture(nil, "ARTWORK"); rc.fill:SetTexture("Interface\\Buttons\\WHITE8x8")
  rc.fill:SetPoint("TOPLEFT", 1, -1); rc.fill:SetPoint("BOTTOMLEFT", 1, 1); rc.fill:SetVertexColor(0.45, 0.85, 0.25)
  rc.btext = UI:Text(rc.track, "", "small", "CENTER"); rc.btext:SetPoint("CENTER")
  rc.up = UI:Text(rc, "", "title", "CENTER"); rc.up:SetPoint("CENTER", rc.icon, "CENTER", 0, 0); rc.up:SetAlpha(0)
  rc.gain = UI:Text(rc, "", "normal", "CENTER"); rc.gain:SetPoint("TOP", rc.track, "BOTTOM", 0, -6)
  rc.body = UI:Text(rc, "", "small"); rc.body:SetPoint("TOPLEFT", 24, -238); rc.body:SetWidth(412); rc.body:SetSpacing(3)
  rc.rew = UI:Text(rc, "", "small"); rc.rew:SetPoint("TOPLEFT", rc.body, "BOTTOMLEFT", 0, -10); rc.rew:SetWidth(412); rc.rew:SetSpacing(3)
  rc.skip = UI:PrimaryButton(rc, "Skip", 100, 24, function()
    if rc.anim then rc.anim.cur = rc.anim.to; rc.anim.fast = true else rc:Hide() end
  end)
  rc.skip:SetPoint("BOTTOM", 0, 12)
  rc:SetScript("OnUpdate", function(_, el)
    local a = rc.anim
    if not a then return end
    if a.pulse then
      a.pulse = a.pulse + el
      local k = a.pulse / 0.9
      local sc = 1 + 0.35 * math.sin(math.min(1, k) * math.pi)
      rc.icon:SetSize(72 * sc, 72 * sc); rc.glow:SetVertexColor(0.6, 1, 0.3, 0.3 + 0.6 * math.sin(math.min(1, k) * math.pi))
      rc.up:SetAlpha(math.sin(math.min(1, k) * math.pi))
      if k >= 1 then a.pulse = nil; rc.icon:SetSize(72, 72) end
      return
    end
    if a.wait then a.wait = a.wait - el; if a.wait > 0 then return end a.wait = nil end
    local r0 = rankFor(a.cur)
    local nxt = S.FART_RANKS[r0.index + 1]
    local span = nxt and (nxt.min - r0.min) or 1
    local step = a.fast and 1e9 or (span / 1.4) * el        -- one rank bar fills in ~1.4s
    local target = nxt and math.min(a.to, nxt.min) or a.to
    a.cur = math.min(target, a.cur + step)
    local r = setBar(a.cur)
    if r.index > r0.index then
      rc.up:SetText("|cffffd100RANK UP!|r"); a.pulse = 0; a.fast = false; playRankUp()
    end
    if a.cur >= a.to then
      rc.anim = nil
      rc.body:SetText(lines(a.rec)); rc.rew:SetText(a.rewText); rc.body:Show(); rc.rew:Show()
      local need = 238 + (rc.body:GetStringHeight() or 100) + 10 + (rc.rew:GetStringHeight() or 0) + 52
      rc:SetHeight(math.max(430, math.ceil(need)))
      UI:Animate(rc.body, "tile"); UI:Animate(rc.rew, "tile", 0.15)
      if rc.skip.SetText then rc.skip:SetText("Close") end
    end
  end)
end
function S:FartShowRecap(rec)
  local s = ensure()
  rec = rec or (s and (s.recap or s.lastRecap))
  if not rec then S:Print("No weekly recap yet - the first one shows after Tuesday's reset.") return end
  if not rc then buildRecap() end
  rc.week:SetText("|cffaaaaaa" .. S.FartWeekLabel(rec.week) .. "  -  Season " .. rec.season .. "|r")
  rc.body:SetText(""); rc.rew:SetText(""); rc.up:SetAlpha(0); rc:SetHeight(430)
  local rew = {}
  if #rec.rewards > 0 then
    rew[#rew + 1] = "|cffffd100Rewards unlocked|r"
    local badges = {}
    for _, x in ipairs(rec.rewards) do
      if x.kind == "badge" then badges[#badges + 1] = "|T" .. x.icon .. ":18:18|t" else rew[#rew + 1] = "|T" .. x.icon .. ":16:16|t " .. x.text end
    end
    if #badges > 0 then table.insert(rew, 2, "Chat badge" .. (#badges > 1 and "s" or "") .. ": " .. table.concat(badges, " ")) end
  end
  if rec.histNote then
    rew[#rew + 1] = (#rew > 0 and " \n" or "") .. "|cffffd100Every fart you've ever made counts in Season 1|r - " .. commas(rec.histNote) .. " farts in your Fart Honor."
  end
  if rec.seasonEnd then
    rew[#rew + 1] = (#rew > 0 and " \n" or "") .. "|cffffd100Season " .. rec.season .. " is over!|r Final rank: |cff9dff5e" .. rankFor(rec.after).name ..
      "|r. Season " .. rec.seasonEnd .. " starts now and Fart Honor resets.  |cff888888Seasonal rewards: to be announced.|r"
  end
  rc.gain:SetText("|cff9dff5e+" .. commas(rec.after - rec.before) .. " Fart Honor|r this week")
  setBar(rec.before)
  if rc.skip.SetText then rc.skip:SetText("Skip") end
  rc.anim = { cur = rec.before, to = rec.after, rec = rec, rewText = table.concat(rew, "\n"), wait = 0.8 }
  if rec.after <= rec.before then rc.anim.wait = 0.2 end
  rc:Show(); rc:Raise()
  if s and s.recap == rec then s.lastRecap = rec; s.recap = nil end
end
function S:FartShowRecapSoon()
  C_Timer.After(4, function()
    local s = ensure()
    if not s or not s.recap then return end
    if InCombatLockdown and InCombatLockdown() then S:FartShowRecapSoon() return end
    S:FartShowRecap()
  end)
end

---------------------------------------------------------------------------
-- Pages: Rewards (sub tab 6) and Badges (sub tab 7) of the leaderboard
---------------------------------------------------------------------------
function S:ShowFartPage(i)
  S:ShowMain("leaderboard")
  local t = S.tabsById.leaderboard
  if t and t.panel and t.panel.tabs then t.panel.tabs:Select(i) end
end

local rw = {}
function S.BuildRewardsPane(p)
  -- season banner
  local si = p:CreateTexture(nil, "ARTWORK"); si:SetSize(46, 46); si:SetPoint("TOPLEFT", 0, 0); si:SetTexture(MEDIA .. "season")
  rw.season = UI:Text(p, "", "title"); rw.season:SetPoint("TOPLEFT", si, "TOPRIGHT", 10, -2)
  rw.seasonSub = UI:Text(p, "", "small"); rw.seasonSub:SetPoint("TOPLEFT", rw.season, "BOTTOMLEFT", 0, -4); rw.seasonSub:SetWidth(380); rw.seasonSub:SetWordWrap(false)
  local tipF = CreateFrame("Frame", nil, p); tipF:SetPoint("TOPLEFT", si); tipF:SetSize(300, 46); tipF:EnableMouse(true)
  tipF:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
    GameTooltip:AddLine("Seasons", 1, 0.82, 0)
    GameTooltip:AddLine("A new season starts every " .. SEASON_WEEKS .. " weekly resets (about 4 months). Fart Honor - and so your rank - starts over each season.", 1, 1, 1, true)
    GameTooltip:AddLine("Unlocked chat badges, emojis and flair are yours to keep. The rank 14 chat effect changes every season and needs rank 14 that season.", 1, 1, 1, true)
    GameTooltip:AddLine("Season 1 counts everything you earned before seasons began.", 0.6, 1, 0.4, true)
    GameTooltip:AddLine("Seasonal rewards: to be announced.", 0.6, 0.6, 0.6)
    GameTooltip:Show()
  end)
  tipF:SetScript("OnLeave", function() GameTooltip:Hide() end)
  rw.me = UI:Text(p, "", "normal", "RIGHT"); rw.me:SetPoint("TOPRIGHT", 0, -4)
  rw.tba = UI:Text(p, "|cffffd100Seasonal rewards:|r |cff888888to be announced|r", "small", "RIGHT"); rw.tba:SetPoint("TOPRIGHT", rw.me, "BOTTOMRIGHT", 0, -6)
  -- rank track: 14 cells
  rw.cells = {}
  for i, rk in ipairs(S.FART_RANKS) do
    local col, row = (i - 1) % 7, math.floor((i - 1) / 7)
    local c = CreateFrame("Button", nil, p, BackdropTemplateMixin and "BackdropTemplate" or nil)
    c:SetSize(104, 66); c:SetPoint("TOPLEFT", col * 108, -60 - row * 70)
    c.icon = c:CreateTexture(nil, "ARTWORK"); c.icon:SetSize(34, 34); c.icon:SetPoint("TOPLEFT", 4, -4); c.icon:SetTexture(rk.icon)
    c.num = UI:Text(c, "|cff888888" .. i .. "|r", "small", "RIGHT"); c.num:SetPoint("TOPRIGHT", -5, -4)
    c.name = UI:Text(c, rk.name, "small"); c.name:SetPoint("BOTTOMLEFT", 5, 5); c.name:SetWidth(96); c.name:SetWordWrap(false)
    c.rew = {}
    local x = 42
    for _, r2 in ipairs(rewardsForRank(i)) do
      if r2.kind ~= "badge" then
        local t = c:CreateTexture(nil, "ARTWORK"); t:SetSize(18, 18); t:SetPoint("TOPLEFT", x, -10); t:SetTexture(r2.icon); x = x + 19
        c.rew[#c.rew + 1] = t
      end
    end
    UI:Skin(c, function(self, th)
      local sel = self.selected
      UI.Flat(self, th.panel, self.reached and 0.9 or 0.5, sel and th.gold or (self.current and th.live or th.line), 1, sel and 2 or 1)
    end)
    c:SetScript("OnClick", function(self)
      local s = ensure()
      if not s or not self.reached then return end
      s.chatBadge = i; S:Fire("FART"); S:RefreshCurrent()
    end)
    c:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:AddLine("|T" .. rk.icon .. ":24:24|t  |cff9dff5e" .. rk.name .. "|r  |cff888888(rank " .. i .. ")|r")
      GameTooltip:AddLine(commas(rk.min) .. " Fart Honor", 1, 0.82, 0)
      for _, r2 in ipairs(rewardsForRank(i)) do GameTooltip:AddLine("|T" .. r2.icon .. ":14:14|t " .. r2.text, 1, 1, 1) end
      GameTooltip:AddLine(self.reached and "Click: wear this emblem as your chat badge" or "Not reached yet", 0.5, 1, 0.5, true)
      GameTooltip:Show()
    end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    rw.cells[i] = c
  end
  -- bottom: emojis | rank 14 | chat options
  local y = -206
  local ep = UI:Panel(p, 246, 232); ep:SetPoint("TOPLEFT", 0, y)
  UI:Text(ep, "|cffffd100Chat emojis|r", "normal"):SetPoint("TOPLEFT", 10, -8)
  rw.emo = {}
  local all = {}
  for _, e in ipairs(S.FART_EMOJI) do all[#all + 1] = e end
  for _, e in ipairs(S.FART_BADGE_EMOJI) do all[#all + 1] = e end
  for i, e in ipairs(all) do
    local ic = ep:CreateTexture(nil, "ARTWORK"); ic:SetSize(24, 24); ic:SetPoint("TOPLEFT", 10, -32 - (i - 1) * 31); ic:SetTexture(e.icon)
    local tx = UI:Text(ep, "", "small"); tx:SetPoint("LEFT", ic, "RIGHT", 8, 0); tx:SetWidth(200); tx:SetWordWrap(false)
    rw.emo[i] = { ic = ic, tx = tx, e = e }
  end
  local howF = CreateFrame("Frame", nil, ep); howF:SetAllPoints(); howF:EnableMouse(true)
  UI:Tip(howF, "Chat emojis", { "Use the cloud button on the chat box, or type the emoji between asterisks in any chat: *toot*", "Only StinkyFart users see the picture - everyone else sees *toot*.",
    "Rank emojis unlock at ranks 3 / 6 / 9 / 12. Badge emojis come from Stinkiest III (hold it 3 months) and Fart Leader V." })

  local fp = UI:Panel(p, 256, 232); fp:SetPoint("TOPLEFT", ep, "TOPRIGHT", 8, 0)
  UI:Text(fp, "|cffffd100Rank 14: " .. S.FART_RANKS[14].name .. "|r", "normal"):SetPoint("TOPLEFT", 10, -8)
  rw.fx = UI:Text(fp, "", "small"); rw.fx:SetPoint("TOPLEFT", 10, -30); rw.fx:SetWidth(236); rw.fx:SetSpacing(2)
  UI:Text(fp, "Pick your flair emoji:", "small"):SetPoint("TOPLEFT", 10, -86)
  rw.flair = {}
  for i, e in ipairs(S.FART_FLAIR) do
    local b = CreateFrame("Button", nil, fp, BackdropTemplateMixin and "BackdropTemplate" or nil)
    b:SetSize(74, 92); b:SetPoint("TOPLEFT", 10 + (i - 1) * 80, -104)
    b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(48, 48); b.icon:SetPoint("TOP", 0, -8); b.icon:SetTexture(e.icon)
    b.name = UI:Text(b, e.name, "small", "CENTER"); b.name:SetPoint("TOP", b.icon, "BOTTOM", 0, -4); b.name:SetWidth(70)
    b.cmd = UI:Text(b, S.EmojiCode(e.id), "small", "CENTER"); b.cmd:SetPoint("TOP", b.name, "BOTTOM", 0, -2)
    UI:Skin(b, function(self, th) UI.Flat(self, th.panel2, 0.7, self.sel and th.gold or th.line, 1, self.sel and 2 or 1) end)
    b:SetScript("OnClick", function()
      local s, info = ensure(), myInfo()
      if not s or not info or info.peak < 14 then S:Print("Flair emojis unlock at rank 14 (" .. S.FART_RANKS[14].name .. ").") return end
      s.flair = i; S:Fire("FART"); S:RefreshCurrent()
      S:Print("Flair emoji set: |T" .. e.icon .. ":16:16|t " .. S.EmojiCode(e.id))
    end)
    rw.flair[i] = b
  end
  rw.flairNote = UI:Text(fp, "", "small"); rw.flairNote:SetPoint("TOPLEFT", 10, -202); rw.flairNote:SetWidth(236)

  local op = UI:Panel(p, 242, 232); op:SetPoint("TOPLEFT", fp, "TOPRIGHT", 8, 0)
  UI:Text(op, "|cffffd100In chat|r", "normal"):SetPoint("TOPLEFT", 10, -8)
  rw.checks = {}
  local function chk(label, key, yy)
    local cb = UI:Check(op, label, true, function(v) local s = ensure(); if s then s.chat[key] = v end end)
    cb:SetPoint("TOPLEFT", 10, yy); rw.checks[key] = cb
  end
  chk("Show badges", "badges", -32); chk("Show titles", "titles", -56); chk("Show chat emojis", "emoji", -80); chk("Show chat effects", "effects", -104)
  local eb = UI:Check(op, "Emoji button on the chat box", true, function(v) if S.ShowEmojiButtons then S:ShowEmojiButtons(v) end end,
    "A little cloud at the end of the chat box: pick an emoji, then press Enter.")
  eb:SetPoint("TOPLEFT", 10, -128); rw.emojiBtnCheck = eb
  local lb = UI:Button(op, "Open Loadout", 222, 24, function() S:ShowFartPage(8) end, "Equip your chat emblem, 3 badges, a title and a chat effect.")
  lb:SetPoint("TOPLEFT", 10, -154)
  local function cbOpts()
    local s, o = ensure(), { { text = "Current rank", value = 0 }, { text = "Hidden", value = -1 } }
    for i = 1, (s and s.peak or 1) do o[#o + 1] = { text = S.FART_RANKS[i].name, value = i } end
    return o
  end
  S.FartChatBadgeOptions = cbOpts
  UI:Text(op, "Preview:", "small"):SetPoint("TOPLEFT", 10, -184)
  rw.preview = UI:Text(op, "", "small"); rw.preview:SetPoint("TOPLEFT", 10, -200); rw.preview:SetWidth(222); rw.preview:SetWordWrap(true)
end

function S.RefreshRewardsPane()
  local s, info = ensure(), myInfo()
  if not s or not info then return end
  local season = S:FartSeason()
  local ends = S:FartSeasonEnds(season)
  local left = math.max(0, ends - S.Now())
  rw.season:SetText("|cff40a640Season " .. season .. "|r")
  rw.seasonSub:SetText("|cffaaaaaaEnds " .. date("%b %d, %Y", ends) .. " (in " .. math.floor(left / 86400) .. " days). Ranks reset each season.|r")
  local r, honor = S:FartRank(S.me)
  rw.me:SetText("|T" .. r.icon .. ":18:18|t |cff9dff5e" .. r.name .. "|r  " .. commas(honor) .. " Fart Honor")
  for i, c in ipairs(rw.cells) do
    c.reached = i <= info.peak
    c.current = i == r.index
    c.selected = s.chatBadge ~= -1 and info.cbadge == i
    c.icon:SetDesaturated(not c.reached); c.icon:SetAlpha(c.reached and 1 or 0.4)
    for _, t in ipairs(c.rew) do t:SetDesaturated(not c.reached); t:SetAlpha(c.reached and 1 or 0.4) end
    c.name:SetText((c.reached and "|cff9dff5e" or "|cff777777") .. S.FART_RANKS[i].name .. "|r")
    local fn = UI:Theme(); pcall(function() UI.Flat(c, fn.panel, c.reached and 0.9 or 0.5, c.selected and fn.gold or (c.current and fn.live or fn.line), 1, c.selected and 2 or 1) end)
  end
  for _, row in ipairs(rw.emo) do
    local ok = allowed(info, row.e)
    row.ic:SetDesaturated(not ok); row.ic:SetAlpha(ok and 1 or 0.45)
    local lock = row.e.badge and (S.FART_BADGE_BY[row.e.badge].name .. " " .. ROMAN[row.e.tier]) or ("rank " .. row.e.rank .. " - " .. S.FART_RANKS[row.e.rank].name)
    row.tx:SetText(S.EmojiCode(row.e.id, not ok) .. "  " .. (ok and "|cff9dff5eunlocked|r" or ("|cff888888" .. lock .. "|r")))
  end
  local fx = S.SEASON_EFFECTS[season]
  local fxLine = fx and ("Season " .. season .. " chat effect: |cff" .. fx.hex .. fx.name .. "|r") or ("Season " .. season .. " chat effect: |cff888888to be announced|r")
  local ctName
  for _, t in ipairs(S.CARD_THEMES or {}) do if t.season == season then ctName = t.name end end
  rw.fx:SetText(fxLine .. "\nPlayer card theme: " .. (ctName and ("|cffff4a30" .. ctName .. "|r") or "|cff888888to be announced|r") .. "\n" ..
    (s.effects[season] and "|cff9dff5eEarned - equip them in your Loadout.|r" or "|cff888888Earn both: finish a week at rank 14.|r"))
  for i, b in ipairs(rw.flair) do
    b.sel = (s.flair == i)
    local ok = info.peak >= 14
    b.icon:SetDesaturated(not ok); b.icon:SetAlpha(ok and 1 or 0.45)
    local th = UI:Theme(); pcall(function() UI.Flat(b, th.panel2, 0.7, b.sel and th.gold or th.line, 1, b.sel and 2 or 1) end)
  end
  rw.flairNote:SetText(info.peak >= 14 and (s.flair and "|cff9dff5eClick another to switch.|r" or "|cffffd100Choose one!|r") or "|cff888888Unlocks at rank 14.|r")
  for k, cb in pairs(rw.checks) do cb:SetChecked(s.chat[k] and true or false) end
  local o = db() and db().opt
  if rw.emojiBtnCheck then rw.emojiBtnCheck:SetChecked(not (o and o.emojiButtonHide)) end
  local sample = "lol that was rank *toot* *" .. (s.flair and S.FART_FLAIR[s.flair].id or "nerd") .. "*"
  rw.preview:SetText("|cff40ff40[Guild]|r |cffc79c6e[" .. (S.me or "You") .. "]|r: " .. S:FartDecorate(sample, S.me))
end

local bw = {}
local function mkBar(parent, w)
  local t = CreateFrame("Frame", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  t:SetSize(w, 10)
  UI:Skin(t, function(self, th) UI.Flat(self, th.field, 1, th.line, 1, 1) end)
  t.fill = t:CreateTexture(nil, "ARTWORK"); t.fill:SetTexture("Interface\\Buttons\\WHITE8x8")
  t.fill:SetPoint("TOPLEFT", 1, -1); t.fill:SetPoint("BOTTOMLEFT", 1, 1); t.fill:SetWidth(1)
  t.text = UI:Text(t, "", "small", "RIGHT"); t.text:SetPoint("BOTTOMRIGHT", t, "TOPRIGHT", 0, 2)
  t.label = UI:Text(t, "", "small"); t.label:SetPoint("BOTTOMLEFT", t, "TOPLEFT", 0, 2)
  function t:Set(v, max, r, g, b)
    local pct = (max and max > 0) and math.max(0, math.min(1, v / max)) or 0
    self.fill:SetWidth(math.max(1, (w - 2) * pct)); self.fill:SetVertexColor(r or 0.45, g or 0.85, b or 0.25)
    self.pct = pct
  end
  return t
end

-- this week's progress toward each badge: label, value, max, note
local function weekProgress(def, st)
  local d = db()
  local list = S:FartStandings()
  local myPos, mine, first, third
  for i, e in ipairs(list) do
    if e.key == d.accountId then myPos, mine = i, e.count end
    if i == 1 then first = e.count end
    if i == 3 then third = e.count end
  end
  mine = mine or d.count or 0
  if def.id == "leader" or def.id == "stinkiest" then
    local others = 0
    for _, e in ipairs(list) do if e.key ~= d.accountId and e.count > others then others = e.count end end
    local note = (myPos == 1 and mine > 0) and ("|cff9dff5eYou're 1st|r - " .. (mine - others) .. " ahead") or ("|cffff9966" .. math.max(0, others - mine + 1) .. " farts to take 1st|r")
    return "This week: 1st place", mine, math.max(1, others + 1), note
  elseif def.id == "podium" then
    local need = 1
    if #list >= 3 and not (myPos and myPos <= 3) then need = (third or 0) + 1 end
    local note = (myPos and myPos <= 3 and mine > 0) and ("|cff9dff5eYou're " .. ({ "1st", "2nd", "3rd" })[myPos] .. "|r") or ("|cffff9966" .. math.max(0, need - mine) .. " farts to make the top 3|r")
    return "This week: top 3", mine, math.max(need, mine, 1), note
  elseif def.id == "unbroken" then
    local f = d.count or 0
    return "This week: farts", f, S.UNBROKEN_FARTS, f >= S.UNBROKEN_FARTS and "|cff9dff5eDone for this week!|r" or ((S.UNBROKEN_FARTS - f) .. " farts to go")
  elseif def.id == "dishonor" then
    local n = S:FartWeekDishonor()
    local top, who = guildDisTop(d.weekId)
    local goal = math.max(S.DISHONOR_MIN, top)
    local note = n >= goal and "|cffff6060You're the guild's most dishonorable!|r" or
      ((n < S.DISHONOR_MIN) and ((S.DISHONOR_MIN - n) .. " to the minimum") or ("|cffff9966" .. (who or "someone") .. " has " .. top .. "|r"))
    return "This week: dishonorable farts", n, goal, note
  elseif def.id == "gasgiant" then
    local nxt = def.tiers[(st.tier or 0) + 1]
    local tot = d.total or 0
    return "Lifetime farts (awarded at reset)", tot, nxt or tot, nxt and ((nxt - tot > 0) and ((nxt - tot) .. " to go") or "|cff9dff5eReady - lands at the reset|r") or "|cff9dff5emaxed!|r"
  end
end

function S.BuildBadgesPane(p)
  bw.cards = {}
  for i, def in ipairs(S.FART_BADGES) do
    local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
    local c = CreateFrame("Frame", nil, p, BackdropTemplateMixin and "BackdropTemplate" or nil)
    c:SetSize(248, 196); c:SetPoint("TOPLEFT", col * 256, -row * 202)
    UI:Skin(c, function(self, th) UI.Flat(self, th.panel, 0.9, self.earned and th.gold or th.line, 1, 1) end)
    c.icon = c:CreateTexture(nil, "ARTWORK"); c.icon:SetSize(56, 56); c.icon:SetPoint("TOPLEFT", 10, -10); c.icon:SetTexture(def.icon)
    c.tier = UI:Text(c, "", "large", "CENTER"); c.tier:SetPoint("TOP", c.icon, "BOTTOM", 0, -2); c.tier:SetWidth(56)
    c.name = UI:Text(c, def.name, "normal"); c.name:SetPoint("TOPLEFT", c.icon, "TOPRIGHT", 10, -2); c.name:SetWidth(166); c.name:SetWordWrap(false)
    c.desc = UI:Text(c, def.desc, "small"); c.desc:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -4); c.desc:SetWidth(166); c.desc:SetWordWrap(true)
    c.tbar = mkBar(c, 226); c.tbar:SetPoint("TOPLEFT", 11, -112)
    c.wbar = mkBar(c, 226); c.wbar:SetPoint("TOPLEFT", 11, -150)
    c.wnote = UI:Text(c, "", "small"); c.wnote:SetPoint("TOPLEFT", c.wbar, "BOTTOMLEFT", 0, -3); c.wnote:SetWidth(226); c.wnote:SetWordWrap(false)
    c.stat = UI:Text(c, "", "small", "RIGHT"); c.stat:SetPoint("BOTTOMRIGHT", -10, 6)
    c:EnableMouse(true)
    c:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:AddLine(def.name, 1, 0.82, 0)
      GameTooltip:AddLine(def.desc, 1, 1, 1, true)
      for k, need in ipairs(def.tiers) do GameTooltip:AddDoubleLine("Tier " .. ROMAN[k], need .. " " .. def.unit, 0.8, 0.8, 0.8, 1, 1, 1) end
      if def.honor > 0 then GameTooltip:AddLine("+" .. commas(def.honor) .. " Fart Honor each time you earn it", 0.6, 1, 0.4) end
      for _, e in ipairs(S.FART_BADGE_EMOJI) do
        if e.badge == def.id then GameTooltip:AddLine("|T" .. e.icon .. ":16:16|t Unlocks the " .. S.EmojiCode(e.id) .. " chat emoji at tier " .. ROMAN[e.tier], 0.6, 1, 0.4, true) end
      end
      if not def.lifetime then GameTooltip:AddLine("Miss a week and the streak starts over - tiers you earned are kept.", 0.6, 0.6, 0.6, true) end
      GameTooltip:AddLine("Badges are handed out at the Tuesday reset.", 0.6, 0.6, 0.6, true)
      GameTooltip:Show()
    end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    bw.cards[i] = c
  end
  local rb = UI:Button(p, "Show last week's recap", 180, 24, function() S:FartShowRecap() end, "Replay the weekly breakdown.")
  rb:SetPoint("TOPLEFT", 0, -410)
  UI:Tip(rb, "Recently earned", function()
    local s2, t = ensure(), {}
    for i = #s2.log, math.max(1, #s2.log - 8), -1 do
      local l = s2.log[i]; local def = S.FART_BADGE_BY[l.id]
      if def then t[#t + 1] = "|T" .. def.icon .. ":14:14|t " .. def.name .. " " .. ROMAN[l.tier] .. "  |cff888888" .. S.FartWeekLabel(l.week or 0) .. "|r" end
    end
    if #t == 0 then t[1] = "Nothing yet." end
    return t
  end)
  bw.note = UI:Text(p, "|cff888888Badges are handed out at the Tuesday reset. Bars show your streak toward the next tier and how this week is going.|r", "small")
  bw.note:SetPoint("LEFT", rb, "RIGHT", 14, 0); bw.note:SetWidth(560)
end

function S.RefreshBadgesPane()
  local s, d = ensure(), db()
  if not s then return end
  for i, def in ipairs(S.FART_BADGES) do
    local c, st = bw.cards[i], s.badges[def.id]
    c.earned = (st.tier or 0) > 0
    c.icon:SetDesaturated(not c.earned); c.icon:SetAlpha(c.earned and 1 or 0.5)
    c.tier:SetText(c.earned and ("|cffffd100" .. ROMAN[st.tier] .. "|r") or "|cff666666-|r")
    -- tier progress: streak (or lifetime) toward the next tier
    local cur = def.lifetime and (d.total or 0) or (st.streak or 0)
    local nextTier = (st.tier or 0) + 1
    local need = def.tiers[nextTier]
    if def.id == "stinkiest" then need = (math.floor(cur / 4) + 1) * 4; nextTier = math.min(5, math.floor(cur / 4) + 1) end
    if need and nextTier <= 5 then
      local base = 0
      if def.id ~= "stinkiest" and not def.lifetime then base = 0 end
      c.tbar:Set(cur - base, need - base, 1, 0.82, 0.2)
      c.tbar.label:SetText((def.lifetime and "Lifetime " or "Streak ") .. "|cffffffff" .. cur .. "|r")
      c.tbar.text:SetText("|cff888888next: " .. ROMAN[nextTier] .. " at " .. need .. "|r")
    else
      c.tbar:Set(1, 1, 1, 0.82, 0.2); c.tbar.label:SetText((def.lifetime and "Lifetime " or "Streak ") .. "|cffffffff" .. cur .. "|r"); c.tbar.text:SetText("|cff9dff5eAll tiers earned!|r")
    end
    -- this week
    local label, v, max, note = weekProgress(def, st)
    c.wbar:Set(v, max, def.id == "dishonor" and 0.9 or 0.45, def.id == "dishonor" and 0.3 or 0.85, def.id == "dishonor" and 0.25 or 0.25)
    c.wbar.label:SetText(label); c.wbar.text:SetText("|cffffffff" .. v .. "|r / " .. max)
    c.wnote:SetText(note or "")
    c.stat:SetText("|cff888888best streak " .. (st.best or 0) .. "  -  earned " .. (st.times or 0) .. "x|r")
    if def.lifetime then c.stat:SetText("|cff888888earned " .. (st.times or 0) .. "x|r") end
    local th = UI:Theme(); pcall(function() UI.Flat(c, th.panel, 0.9, c.earned and th.gold or th.line, 1, 1) end)
  end
end

---------------------------------------------------------------------------
-- Tooltips: your badges next to your rank (for other StinkyFart users too)
---------------------------------------------------------------------------
S:Listen("LOGIN", function()
  if S.__rewardTip then return end
  S.__rewardTip = true
  local orig = S.FartRankTooltip
  S.FartRankTooltip = function(self, tt, name)
    orig(self, tt, name)
    local info = S:FartRewardsOf(name)
    if info then
      local title = S:FartTitleText(info.title)
      if title then tt:AddLine("|cffd8c8a8<" .. title .. ">|r") end
      local eq = {}
      for _, id in ipairs(info.equip or {}) do local def = S.FART_BADGE_BY[id]; eq[#eq + 1] = "|T" .. def.icon .. ":22:22|t " .. def.name .. " " .. ROMAN[info.badges[id] or 1] end
      if #eq > 0 then tt:AddLine(" "); tt:AddLine("Equipped", 1, 0.82, 0); for _, l in ipairs(eq) do tt:AddLine(l, 1, 1, 1) end end
      local parts = {}
      for _, def in ipairs(S.FART_BADGES) do
        local tier = info.badges[def.id]
        if tier then parts[#parts + 1] = "|T" .. def.icon .. ":16:16|t" .. ROMAN[tier] end
      end
      if #parts > 0 then tt:AddLine("All badges: " .. table.concat(parts, "  "), 0.8, 0.8, 0.8) end
      tt:AddLine("Season " .. (info.season or S:FartSeason()) .. "  |cff888888best rank ever: " .. info.peak .. "|r", 0.8, 0.8, 0.8)
    end
  end
end)

---------------------------------------------------------------------------
-- Start up
---------------------------------------------------------------------------
S:Listen("LOGIN", function()
  local add = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
  local okN = 0
  if add then for _, e in ipairs(CHAT_EVENTS) do if pcall(add, e, filter) then okN = okN + 1 end end end
  S.emojiStats.filters = okN
  if hooksecurefunc then
    local function hook(text, chatType)
      pcall(S.FartEmojiNote, text, chatType)
      if S.armed and S.armed.ct == chatType then S.armed = nil; S:Fire("EMOJI_ARMED") end   -- that message carried it
    end
    if SendChatMessage then pcall(hooksecurefunc, "SendChatMessage", hook) end
    if C_ChatInfo and C_ChatInfo.SendChatMessage then pcall(hooksecurefunc, C_ChatInfo, "SendChatMessage", hook) end
  end
  C_Timer.After(3, function()
    local s = ensure()
    if not s then return end
    -- a season can also end while you were away (no reset seen yet this login)
    local season = S:FartSeason()
    if season > (s.season or 1) and not s.recap then
      s.archive[s.season or 1] = { honor = myHonor(), farts = s.farts }
      s.season = season; s.farts = db().count or 0; s.kb = db().kbCount or 0
    end
    countHistory()
    checkPeak()
    if S:FartRank(S.me).index == 14 and not s.effects[season] then
      s.effects[season] = true
      if s.effect == nil then s.effect = season end
    end
    if s.recap then S:FartShowRecapSoon() end
  end)
end)
S:Listen("FART", function() C_Timer.After(1, checkPeak) end)
S:Listen("STORE", function(store) if store == "fart" then C_Timer.After(1, checkPeak) end end)

S:AddCommand("recap", "", "Show last week's recap again", function() S:FartShowRecap() end)
S:AddCommand("rewards", "", "Ranked rewards and season info", function() S:ShowFartPage(6) end)
S:AddCommand("badges", "", "Your badges", function() S:ShowFartPage(7) end)
S:AddCommand("emojitest", "", "Check why chat emojis do or don't show", function()
  local info, st = myInfo(), S.emojiStats
  local r = S:FartRank(S.me)
  S:Print("|cffffd100Emoji check|r")
  S:Print("  You: " .. tostring(S.me) .. "   chat name: " .. tostring(GetUnitName and GetUnitName("player", true)) .. "   rank " .. r.index .. " (" .. r.name .. "), best ever " .. (info and info.peak or "?"))
  S:Print("  Chat filters hooked: " .. tostring(st.filters or 0) .. " of " .. #CHAT_EVENTS .. "   lines checked: " .. st.seen .. "   lines changed: " .. st.changed)
  local s = ensure()
  S:Print("  Show chat emojis: " .. ((s and s.chat.emoji) and "|cff9dff5eon|r" or "|cffff6060off|r (Rewards page > In chat)"))
  for _, e in ipairs(S.FART_EMOJI) do
    S:Print("  |T" .. e.icon .. ":18:18|t " .. S.EmojiCode(e.id) .. ": " .. (allowed(info, e) and "|cff9dff5eunlocked|r" or ("|cff888888needs rank " .. e.rank .. "|r")))
  end
  if st.lastMsg then
    local raw = st.lastMsg:gsub("|", "||"):gsub("[%c\128-\255]", function(c) return "<" .. c:byte() .. ">" end)
    S:Print("  Last line with a / (" .. tostring(st.lastEvent) .. "): \"" .. raw .. "\" from " .. tostring(st.lastAuthor) ..
      " (read as " .. tostring(st.lastWho) .. (st.lastWho == S.me and ", you" or "") .. ")" .. (st.lastSwapped and "  |cff9dff5eemoji swapped|r" or "  |cffff6060no emoji swapped|r"))
  end
  local function raw(m) return (m:gsub("|", "||"):gsub("[%c\128-\255]", function(c) return "<" .. c:byte() .. ">" end)) end
  local any = false
  for ev, m in pairs(st.mine or {}) do
    any = true
    S:Print("  Your last line in |cffffd100" .. ev:gsub("CHAT_MSG_", ""):lower() .. "|r: \"" .. raw(m.msg) .. "\"" ..
      (m.swapped and "  |cff9dff5eemoji swapped|r" or "  |cffff6060no emoji swapped|r"))
    S:Print("      sender \"" .. raw(tostring(m.author)) .. "\" -> " .. (m.me and "|cff9dff5eyou|r" or ("|cffff6060not matched to you|r (" .. tostring(m.who) .. ")")) ..
      "   id " .. (m.guid and (IsSecret(m.guid) and "secret" or "yes") or "|cffff6060none|r") .. "   slash " .. (m.hasSlash and "found" or "|cffff6060not found|r") ..
      "   best rank " .. tostring(m.peak) .. (m.msg:find("^|K") and ("   |cffffd100protected text|r, note: " .. (m.note or "|cffff6060none|r")) or ""))
  end
  if not any then S:Print("  |cff888888No line from you yet - send *toot* in a channel, then run this again.|r") end
  if st.lastError then S:Print("  |cffff6060Error:|r " .. tostring(st.lastError)) end
  S:Print("  If the pictures above show, the art is fine. Your own line should look like: " .. S:FartDecorate("hi *toot*", S.me))
end)
S:HideCommand("emojitest")
S:AddCommand("emojis", "", "List your chat emojis", function()
  local info = myInfo()
  S:Print("Chat emojis - use the cloud button on the chat box, or type them between asterisks (*toot*):")
  for _, e in ipairs(S.FART_EMOJI) do
    S:Print("  |T" .. e.icon .. ":16:16|t " .. S.EmojiCode(e.id) .. "  " .. (allowed(info, e) and "|cff9dff5eunlocked|r" or ("|cff888888rank " .. e.rank .. "|r")))
  end
  for _, e in ipairs(S.FART_FLAIR) do
    if allowed(info, e) then S:Print("  |T" .. e.icon .. ":16:16|t " .. S.EmojiCode(e.id) .. "  |cffffd100your rank 14 flair|r") end
  end
  for _, e in ipairs(S.FART_BADGE_EMOJI) do
    S:Print("  |T" .. e.icon .. ":16:16|t " .. S.EmojiCode(e.id) .. "  " .. (allowed(info, e) and "|cff9dff5eunlocked|r" or ("|cff888888" .. e.how .. "|r")))
  end
end)

-- all 14 ranks live on the Ranks tab now (instead of a separate window)
function S:ShowFartRanks() S:ShowFartPage(5) end
