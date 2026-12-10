-- StinkyFart: Player Cards - everyone's lifetime stats, rank, badges and rewards on one card.
-- Open one by right-clicking a name on the leaderboard (full or pop-out), from the right-click
-- menu ("Player card" = yours) or /sf card [name].
--
-- Card themes are separate from the addon's look and are only earned through special events
-- and tasks. Equip one in the Loadout - everyone with StinkyFart sees it on your card.
--   * Standard           - everyone
--   * Season 1 Warfart   - reach rank 14 (High Warfart) in Season 1: aggressive red, glowing
local _, S = ...
local UI = S.UI

local M = "Interface\\AddOns\\StinkyFart\\Media\\"
local WHITE = "Interface\\Buttons\\WHITE8x8"

S.CARD_THEMES = {
  { id = "standard", wire = "S", name = "Standard", how = "Everyone has this one.",
    bg1 = { 0.10, 0.07, 0.05 }, bg2 = { 0.04, 0.03, 0.02 }, edge = { 0.42, 0.32, 0.20 }, accent = { 0.88, 0.69, 0.29 },
    head = { 0.88, 0.69, 0.29 }, text = { 0.95, 0.89, 0.76 }, muted = { 0.70, 0.60, 0.48 }, line = { 0.25, 0.18, 0.12 } },
  { id = "warfart1", wire = "W1", name = "Season 1 Warfart", season = 1, how = "Reach rank 14 (High Warfart) in Season 1.",
    bg1 = { 0.36, 0.02, 0.01 }, bg2 = { 0.07, 0.00, 0.00 }, edge = { 1.00, 0.16, 0.08 }, accent = { 1.00, 0.30, 0.18 },
    head = { 1.00, 0.36, 0.22 }, text = { 1.00, 0.90, 0.85 }, muted = { 0.95, 0.58, 0.52 }, line = { 0.55, 0.06, 0.04 },
    glow = { 1.00, 0.10, 0.04 } },
}
S.CARD_THEME_BY, S.CARD_THEME_WIRE = {}, {}
for _, t in ipairs(S.CARD_THEMES) do S.CARD_THEME_BY[t.id] = t; S.CARD_THEME_WIRE[t.wire] = t end

local function ss() return S.FartEnsure and S.FartEnsure() end
function S:FartCardThemeEarned(id)
  local t = S.CARD_THEME_BY[id or ""]
  if not t then return false end
  if not t.season then return true end
  local s = ss()
  return s and s.effects and s.effects[t.season] and true or false
end
function S:FartCardThemesEarned()
  local out = {}
  for _, t in ipairs(S.CARD_THEMES) do if S:FartCardThemeEarned(t.id) then out[#out + 1] = t end end
  return out
end
-- your equipped card theme's short code for the guild sync ("" = standard)
function S:FartCardThemeWire()
  local s = ss()
  local id = s and s.cardTheme
  if id and S:FartCardThemeEarned(id) then local t = S.CARD_THEME_BY[id]; return t.wire ~= "S" and t.wire or nil end
end

local function commas(n) return S.Commas and S.Commas(n or 0) or tostring(n or 0) end
local function hex(c) return string.format("%02x%02x%02x", math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5)) end

---------------------------------------------------------------------------
-- Card data: yours from your own numbers, guildmates' from what their addon shares
---------------------------------------------------------------------------
function S:FartCardData(who, key, name)
  local d = S:FartDB()
  local me = (who and who == S.me) or (key and d and key == d.accountId)
  if me then who = S.me end
  local c = { who = who, name = name or (who and S.Short(who)) or "?", me = me }
  if me then
    local ks = S:FartKillStats()
    c.total, c.kb, c.dis, c.kills = d.total or 0, d.kbTotal or 0, d.dishonor or 0, d.killsTotal or 0
    c.won = S:FartWeeksWon(d.accountId)
    c.topClass, c.topClassN = ks.topClass, ks.topClassN
    c.nem, c.nemN = ks.nemesis and ks.nemesis.name, ks.nemesis and ks.nemesis.kills
    c.wk, c.wkb, c.wdis = d.count or 0, d.kbCount or 0, S:FartWeekDishonor()
    c.name = d.displayName or c.name
    c.hasWeek = true
  else
    local r = who and S:Get("fart", who)
    if not r and key then for _, x in S:Each("fart") do if x.acct == key and (not r or (x._t or 0) > (r._t or 0)) then r = x end end end
    if not r and who then for _, x in S:Each("fart") do if x.name and S.Full(x.name) == S.Full(who) then r = x break end end end
    if r then
      who = r.who; c.who = who
      c.name = r.name or c.name
      c.total, c.kb, c.dis, c.kills = r.total or 0, r.kbT, r.dis, r.kills
      c.won = math.max(r.won or 0, r.acct and S:FartWeeksWon(r.acct) or 0)
      c.topClass, c.topClassN, c.nem, c.nemN = r.topClass, r.topClassN, r.nem, r.nemN
      if r.week == S.FartCurrentWeek() then c.wk, c.wkb, c.wdis, c.hasWeek = r.count or 0, r.wkb, r.wdis, true end
      c.record = true
    end
  end
  if who then
    local rank, honor, nxt = S:FartRank(who)
    c.rank, c.honor, c.nextRank = rank, honor, nxt
    c.info = S:FartRewardsOf(who)
  end
  local info = c.info
  c.theme = S.CARD_THEME_BY.standard
  if info then
    local t = me and S.CARD_THEME_BY[(ss() or {}).cardTheme or ""] or S.CARD_THEME_WIRE[info.ct or ""]
    if t and (not me or S:FartCardThemeEarned(t.id)) then c.theme = t end
  end
  -- board position this week
  for _, e in ipairs(S:FartStandings()) do
    if (me and e.key == d.accountId) or (key and e.key == key) or (c.record and who and S:FartWhoForAcct(e.key) == who) then c.pos = e.rank break end
  end
  return c
end

---------------------------------------------------------------------------
-- The card
---------------------------------------------------------------------------
local card
local function txt(parent, size, justify) local t = UI:Text(parent, "", size or "small", justify); t:SetWordWrap(false); return t end

local function build()
  card = CreateFrame("Frame", "StinkyFart_PlayerCard", UIParent)
  card:SetSize(440, 520)
  card:SetPoint("CENTER", 0, 30)
  card:SetFrameStrata("DIALOG")
  card:SetToplevel(true)
  card:SetClampedToScreen(true)
  card:EnableMouse(true); card:SetMovable(true); card:RegisterForDrag("LeftButton")
  card:SetScript("OnDragStart", card.StartMoving)
  card:SetScript("OnDragStop", card.StopMovingOrSizing)
  -- outer glow (themes with a glow pulse it)
  card.glow = card:CreateTexture(nil, "BACKGROUND", nil, -8); card.glow:SetTexture(UI.ART.glow); card.glow:SetBlendMode("ADD")
  card.glow:SetPoint("TOPLEFT", -34, 34); card.glow:SetPoint("BOTTOMRIGHT", 34, -34)
  card.shadow = card:CreateTexture(nil, "BACKGROUND", nil, -7); card.shadow:SetTexture(UI.ART.glow)
  card.shadow:SetPoint("TOPLEFT", -18, 18); card.shadow:SetPoint("BOTTOMRIGHT", 18, -22); card.shadow:SetVertexColor(0, 0, 0, 0.85)
  card.bg = card:CreateTexture(nil, "BACKGROUND", nil, -6); card.bg:SetAllPoints(); card.bg:SetTexture(WHITE)
  card.noise = card:CreateTexture(nil, "BACKGROUND", nil, -5); card.noise:SetAllPoints(); card.noise:SetTexture(UI.ART.noise); card.noise:SetAlpha(0.08)
  -- border (2 px) + inner hairline
  card.edges = {}
  for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 2 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 2 }, { "TOPLEFT", "BOTTOMLEFT", 2, nil }, { "TOPRIGHT", "BOTTOMRIGHT", 2, nil } }) do
    local t = card:CreateTexture(nil, "BORDER"); t:SetTexture(WHITE)
    t:SetPoint(e[1]); t:SetPoint(e[2])
    if e[3] then t:SetWidth(e[3]) else t:SetHeight(e[4]) end
    card.edges[#card.edges + 1] = t
  end
  card.headBand = card:CreateTexture(nil, "BACKGROUND", nil, -4); card.headBand:SetTexture(WHITE)
  card.headBand:SetPoint("TOPLEFT", 2, -2); card.headBand:SetPoint("TOPRIGHT", -2, -2); card.headBand:SetHeight(100)
  local close = UI:CloseIcon(card, 24); close:SetPoint("TOPRIGHT", -6, -6); close:SetScript("OnClick", function() card:Hide() end)

  card.emblemGlow = card:CreateTexture(nil, "ARTWORK", nil, 1); card.emblemGlow:SetTexture(UI.ART.glow); card.emblemGlow:SetBlendMode("ADD")
  card.emblem = card:CreateTexture(nil, "ARTWORK", nil, 2); card.emblem:SetSize(70, 70); card.emblem:SetPoint("TOPLEFT", 16, -16)
  card.emblemGlow:SetPoint("TOPLEFT", card.emblem, -14, 14); card.emblemGlow:SetPoint("BOTTOMRIGHT", card.emblem, 14, -14)
  card.name = txt(card, "title"); card.name:SetPoint("TOPLEFT", card.emblem, "TOPRIGHT", 12, -2); card.name:SetWidth(250)
  card.title = txt(card, "normal"); card.title:SetPoint("TOPLEFT", card.name, "BOTTOMLEFT", 0, -3); card.title:SetWidth(250)
  card.rank = txt(card, "normal"); card.rank:SetPoint("TOPLEFT", card.title, "BOTTOMLEFT", 0, -4); card.rank:SetWidth(250)
  card.honor = txt(card, "small"); card.honor:SetPoint("TOPLEFT", card.rank, "BOTTOMLEFT", 0, -3); card.honor:SetWidth(330)
  card.eq = {}
  for i = 1, 3 do
    local t = card:CreateTexture(nil, "ARTWORK"); t:SetSize(30, 30); t:SetPoint("TOPRIGHT", -12 - (i - 1) * 33, -34)
    card.eq[i] = t
  end

  local y = -112
  local function header(label)
    local h = txt(card, "normal"); h:SetPoint("TOPLEFT", 16, y); h:SetText(label)
    local l = card:CreateTexture(nil, "ARTWORK"); l:SetTexture(WHITE); l:SetHeight(1); l:SetPoint("LEFT", h, "RIGHT", 8, 0); l:SetPoint("RIGHT", card, "RIGHT", -16, 0)
    card.headers = card.headers or {}; card.headers[#card.headers + 1] = { h = h, l = l }
    y = y - 22
  end
  header("LIFETIME")
  card.stats = {}
  for i = 1, 10 do
    local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
    local l = txt(card, "small"); l:SetPoint("TOPLEFT", 18 + col * 206, y - row * 19); l:SetWidth(110)
    local v = txt(card, "small", "RIGHT"); v:SetPoint("TOPLEFT", 18 + col * 206 + 100, y - row * 19); v:SetWidth(98)
    card.stats[i] = { l = l, v = v }
  end
  y = y - 5 * 19 - 8
  header("THIS WEEK")
  card.week = txt(card, "small"); card.week:SetPoint("TOPLEFT", 18, y); card.week:SetWidth(404)
  y = y - 26
  header("BADGES")
  card.badges = {}
  for i, def in ipairs(S.FART_BADGES) do
    local b = CreateFrame("Frame", nil, card); b:SetSize(64, 62); b:SetPoint("TOPLEFT", 14 + (i - 1) * 69, y)
    b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(44, 44); b.icon:SetPoint("TOP"); b.icon:SetTexture(def.icon)
    b.ring = b:CreateTexture(nil, "OVERLAY"); b.ring:SetTexture(UI.ART.glow); b.ring:SetBlendMode("ADD"); b.ring:SetPoint("TOPLEFT", b.icon, -8, 8); b.ring:SetPoint("BOTTOMRIGHT", b.icon, 8, -8)
    b.tier = txt(b, "small", "CENTER"); b.tier:SetPoint("TOP", b.icon, "BOTTOM", 0, -2); b.tier:SetWidth(64)
    b:EnableMouse(true)
    b:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:AddLine(def.name .. (self.t and (" " .. S.Roman[self.t]) or ""), 1, 0.82, 0)
      GameTooltip:AddLine(def.desc, 1, 1, 1, true)
      if self.on then GameTooltip:AddLine("Equipped", 0.6, 1, 0.4) end
      if not self.t then GameTooltip:AddLine("Not earned yet", 0.6, 0.6, 0.6) end
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    card.badges[i] = { f = b, def = def }
  end
  y = y - 70
  header("REWARDS")
  card.emo = {}
  local all = {}
  for _, e in ipairs(S.FART_EMOJI) do all[#all + 1] = e end
  for _, e in ipairs(S.FART_BADGE_EMOJI) do all[#all + 1] = e end
  for _, e in ipairs(S.FART_FLAIR) do all[#all + 1] = e end
  for i, e in ipairs(all) do
    local f = CreateFrame("Frame", nil, card); f:SetSize(30, 30); f:SetPoint("TOPLEFT", 16 + (i - 1) * 34, y)
    f.icon = f:CreateTexture(nil, "ARTWORK"); f.icon:SetAllPoints(); f.icon:SetTexture(e.icon)
    f:EnableMouse(true)
    f:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:AddLine("|T" .. e.icon .. ":20:20|t  " .. e.name .. "  " .. S.EmojiCode(e.id), 1, 0.82, 0)
      GameTooltip:AddLine(self.ok and "Unlocked" or "Locked", self.ok and 0.6 or 0.6, self.ok and 1 or 0.6, self.ok and 0.4 or 0.6)
      GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    card.emo[i] = { f = f, e = e }
  end
  y = y - 38
  card.rewards = UI:Text(card, "", "small"); card.rewards:SetPoint("TOPLEFT", 18, y); card.rewards:SetWidth(404); card.rewards:SetSpacing(3)
  card.foot = txt(card, "small", "RIGHT"); card.foot:SetPoint("BOTTOMRIGHT", -14, 10); card.foot:SetWidth(400)

  -- glow pulse
  local acc = 0
  card:SetScript("OnUpdate", function(self, el)
    local g = self.th and self.th.glow
    if not g then return end
    acc = acc + el
    local k = 0.5 + 0.5 * math.sin(acc * 2.6)
    self.glow:SetVertexColor(g[1], g[2], g[3], 0.45 + 0.45 * k)
    self.emblemGlow:SetVertexColor(g[1], g[2], g[3], 0.35 + 0.5 * k)
    local e = self.th.edge
    for _, t in ipairs(self.edges) do t:SetVertexColor(math.min(1, e[1] * (0.75 + 0.35 * k)), e[2] * (0.75 + 0.5 * k), e[3] * (0.75 + 0.5 * k), 1) end
  end)
  card:Hide()
end

local function applyTheme(th)
  card.th = th
  UI:Gradient(card.bg, "VERTICAL", th.bg2[1], th.bg2[2], th.bg2[3], 1, th.bg1[1], th.bg1[2], th.bg1[3], 1)
  UI:Gradient(card.headBand, "VERTICAL", th.bg1[1], th.bg1[2], th.bg1[3], 0, th.accent[1], th.accent[2], th.accent[3], th.glow and 0.30 or 0.14)
  for _, t in ipairs(card.edges) do t:SetVertexColor(th.edge[1], th.edge[2], th.edge[3], 1) end
  for _, h in ipairs(card.headers) do h.h:SetTextColor(th.head[1], th.head[2], th.head[3]); h.l:SetVertexColor(th.line[1], th.line[2], th.line[3], 1) end
  if th.glow then
    card.glow:Show(); card.emblemGlow:Show()
  else
    card.glow:Hide(); card.emblemGlow:SetVertexColor(th.accent[1], th.accent[2], th.accent[3], 0.25); card.emblemGlow:Show()
  end
end

function S:ShowPlayerCard(who, key, name, forceTheme)
  if not card then build() end
  local c = S:FartCardData(who, key, name)
  if forceTheme and S.CARD_THEME_BY[forceTheme] then c.theme = S.CARD_THEME_BY[forceTheme] end
  local th = c.theme
  applyTheme(th)
  local tx, mu, ac = hex(th.text), hex(th.muted), hex(th.accent)
  local info = c.info
  card.name:SetText("|cff" .. tx .. c.name .. "|r")
  local title = info and S:FartTitleText(info.title)
  card.title:SetText(title and ("|cff" .. mu .. "<" .. title .. ">|r") or "")
  if c.rank then
    card.emblem:SetTexture(c.rank.icon); card.emblem:SetDesaturated(false)
    card.rank:SetText("|cff" .. ac .. c.rank.name .. "|r  |cff" .. mu .. "rank " .. c.rank.index .. " of 14|r")
    card.honor:SetText("|cff" .. mu .. "Season " .. (info and info.season or S:FartSeason()) .. "   " .. commas(c.honor) .. " Fart Honor" ..
      (info and ("   best rank ever: " .. info.peak) or "") .. "|r")
  else
    card.emblem:SetTexture(S.FART_RANKS[1].icon); card.emblem:SetDesaturated(true)
    card.rank:SetText("|cff" .. mu .. "Not on StinkyFart (or hasn't shared stats yet)|r"); card.honor:SetText("")
  end
  for i = 1, 3 do
    local id = info and info.equip and info.equip[i]
    local def = id and S.FART_BADGE_BY[id]
    card.eq[i]:SetShown(def and true or false)
    if def then card.eq[i]:SetTexture(def.icon) end
  end
  -- lifetime
  local function v(x) return x ~= nil and ("|cff" .. tx .. commas(x) .. "|r") or ("|cff" .. mu .. "-|r") end
  local assisted = (c.total and c.kb) and math.max(0, c.total - c.kb) or nil
  local rows = {
    { "Farts", v(c.total) }, { "Weeks won", v(c.won) },
    { "Assisted farts", v(assisted) }, { "Kills seen", v(c.kills) },
    { "Killing-blow farts", v(c.kb) }, { "Most killed class", c.topClass and ("|cff" .. S.FartClassHex(c.topClass) .. S.FartClassName(c.topClass) .. "|r |cff" .. mu .. "(" .. (c.topClassN or 0) .. ")|r") or v(nil) },
    { "Dishonorable farts", v(c.dis) }, { "Nemesis", c.nem and ("|cff" .. tx .. c.nem .. "|r |cff" .. mu .. "(" .. (c.nemN or 0) .. ")|r") or v(nil) },
    { "Badges earned", v(info and (function() local n = 0; for _ in pairs(info.badges) do n = n + 1 end return n end)() or nil) },
    { "Best rank ever", info and ("|T" .. S.FART_RANKS[info.peak].icon .. ":14:14|t |cff" .. tx .. S.FART_RANKS[info.peak].name .. "|r") or v(nil) },
  }
  for i, st in ipairs(card.stats) do
    st.l:SetText("|cff" .. mu .. rows[i][1] .. "|r"); st.v:SetText(rows[i][2])
  end
  -- this week
  if c.hasWeek then
    local kb = c.wkb
    card.week:SetText("|cff" .. tx .. (c.wk or 0) .. "|r |cff" .. mu .. "farts|r" ..
      (kb and ("   |cff" .. tx .. math.max(0, (c.wk or 0) - kb) .. "|r |cff" .. mu .. "assisted|r   |cff" .. tx .. kb .. "|r |cff" .. mu .. "killing blows|r") or "") ..
      (c.wdis and ("   |cff" .. tx .. c.wdis .. "|r |cff" .. mu .. "dishonorable|r") or "") ..
      (c.pos and ("   |cff" .. mu .. "board:|r |cff" .. ac .. "#" .. c.pos .. "|r") or ""))
  else
    card.week:SetText("|cff" .. mu .. "No farts this week yet.|r")
  end
  -- badges
  local on = {}
  for _, id in ipairs(info and info.equip or {}) do on[id] = true end
  for _, b in ipairs(card.badges) do
    local t = info and info.badges[b.def.id]
    b.f.t, b.f.on = t, on[b.def.id]
    b.f.icon:SetDesaturated(not t); b.f.icon:SetAlpha(t and 1 or 0.35)
    b.f.tier:SetText(t and ("|cff" .. ac .. S.Roman[t] .. "|r") or ("|cff" .. mu .. "-|r"))
    b.f.ring:SetShown(on[b.def.id] and true or false)
    b.f.ring:SetVertexColor(th.accent[1], th.accent[2], th.accent[3], 0.7)
  end
  -- rewards
  for _, x in ipairs(card.emo) do
    local ok = info and S.FartEmojiAllowed(info, x.e) or false
    if x.e.flair then ok = info and (info.peak or 0) >= 14 and info.flair == x.e.flair or false end
    x.f.ok = ok
    x.f.icon:SetDesaturated(not ok); x.f.icon:SetAlpha(ok and 1 or 0.3)
  end
  local fx = info and info.fx and info.fx > 0 and S.SEASON_EFFECTS[info.fx]
  local lines = {}
  lines[#lines + 1] = "|cff" .. mu .. "Chat effect:|r " .. (fx and ("|cff" .. fx.hex .. fx.name .. "|r") or ("|cff" .. mu .. "none|r"))
  lines[#lines + 1] = "|cff" .. mu .. "Chat emblem:|r " .. ((info and (info.cbadge or 0) > 0) and ("|T" .. S.FART_RANKS[info.cbadge].icon .. ":14:14|t |cff" .. tx .. S.FART_RANKS[info.cbadge].name .. "|r") or ("|cff" .. mu .. "hidden|r"))
  lines[#lines + 1] = "|cff" .. mu .. "Card theme:|r |cff" .. ac .. th.name .. "|r"
  card.rewards:SetText(table.concat(lines, "\n"))
  card.foot:SetText("|cff" .. mu .. "StinkyFart player card|r")
  card:Show(); card:Raise()
  return c
end
-- from a leaderboard row (account id + board name)
function S:ShowPlayerCardFor(key, name)
  local who = S:FartWhoForAcct(key)
  S:ShowPlayerCard(who, key, name)
end
-- right-clicking a name opens a small menu (never the card straight away)
function S:FartNameMenu(anchor, key, name, who)
  local shown = name or (who and S.Short(who)) or "?"
  UI:Menu(anchor, {
    { text = shown, title = true },
    { text = "View player card", func = function()
        if who and not key then S:ShowPlayerCard(who) else S:ShowPlayerCardFor(key, name) end
      end },
  })
end

S:AddCommand("card", "[name]", "Show a player card (yours if no name)", function(rest)
  rest = S.Trim(rest or "")
  if rest == "" then S:ShowPlayerCard(S.me) return end
  local want = rest:lower()
  for _, r in S:Each("fart") do
    if (r.who and r.who:lower() == want) or (r.name and r.name:lower() == want) or (r.name and r.name:lower():find("^" .. want)) then S:ShowPlayerCard(r.who) return end
  end
  S:Print("No player card for '" .. rest .. "' yet - they need StinkyFart and to have farted once.")
end)
