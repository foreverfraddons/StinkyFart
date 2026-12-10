-- Fart ranks: earn Fart Honor and climb 14 ranks (fart spoofs of the Horde PvP ranks).
-- Fart Honor is worked out from data every guildmate already shares, so everyone
-- sees the same rank for the same person.
local _, S = ...
local UI = S.UI

local PATH = "Interface\\AddOns\\StinkyFart\\Media\\Ranks\\rank"
S.FART_RANKS = {
  { name = "Toot Scout",              spoof = "Scout",              min = 0 },
  { name = "Gas Grunt",               spoof = "Grunt",              min = 100 },
  { name = "Sergeant Stink",          spoof = "Sergeant",           min = 300 },
  { name = "Senior Sergeant Stink",   spoof = "Senior Sergeant",    min = 600 },
  { name = "First Sergeant Stink",    spoof = "First Sergeant",     min = 1000 },
  { name = "Stench Guard",            spoof = "Stone Guard",        min = 1600 },
  { name = "Bloat Guard",             spoof = "Blood Guard",        min = 2400 },
  { name = "Gasionnaire",             spoof = "Legionnaire",        min = 3500 },
  { name = "Scenturion",              spoof = "Centurion",          min = 5000 },
  { name = "Trumpion",                spoof = "Champion",           min = 7000 },
  { name = "Lieutenant Gasseral",     spoof = "Lieutenant General", min = 9500 },
  { name = "Gasseral",                spoof = "General",            min = 12500 },
  { name = "Warfart",                 spoof = "Warlord",            min = 16000 },
  { name = "High Warfart",            spoof = "High Warlord",       min = 20000 },
}
for i, r in ipairs(S.FART_RANKS) do r.index = i; r.icon = PATH .. i end

-- how Fart Honor is earned
S.FART_HONOR = {
  perFart = 42,                         -- every fart that counts on the leaderboard
  killingBlow = 69,                     -- ...or this much when it was your killing blow
  place = { 500, 300, 150 },            -- finishing 1st / 2nd / 3rd in a week
  badge = 250,                          -- every award badge won
  stinkiest = 1000,                     -- Stinkiest of the month (instead of the 250)
}

local function commas(n)
  local s = tostring(math.floor(n or 0))
  while true do local k; s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2"); if k == 0 then break end end
  return s
end
S.Commas = commas

-- Fart Honor for a person (alts share their main's): total, breakdown
function S:FartHonor(name)
  if not name then return 0, {} end
  local H = S.FART_HONOR
  local b = { farts = 0, weekly = 0, badges = 0, stinkiest = 0, firsts = 0, seconds = 0, thirds = 0, nBadges = 0, nStinkiest = 0 }
  local f = S.FartOf and S:FartOf(name)
  local acct = f and f.acct
  if name == S.me and S.FartDB and S:FartDB() then
    local d = S:FartDB()
    acct = acct or d.accountId
    b.lifetime = math.max(f and f.total or 0, (d.total or 0) + 0)
  end
  b.lifetime = b.lifetime or (f and f.total) or 0
  b.kb = b.kb or 0
  b.farts = (b.lifetime - b.kb) * H.perFart + b.kb * H.killingBlow
  if acct and S.FartHistory then
    for _, h in ipairs(S.FartHistory()) do
      for place = 1, 3 do
        local e = h.entries and h.entries[place]
        if e and e.key == acct and (e.count or 0) > 0 then
          b.weekly = b.weekly + H.place[place]
          if place == 1 then b.firsts = b.firsts + 1 elseif place == 2 then b.seconds = b.seconds + 1 else b.thirds = b.thirds + 1 end
        end
      end
    end
  end
  return b.farts + b.weekly + b.badges + b.stinkiest, b
end

-- rank entry, honor, next rank entry (nil at the top)
function S:FartRank(name)
  local honor, b = S:FartHonor(name)
  local cur = S.FART_RANKS[1]
  for _, r in ipairs(S.FART_RANKS) do if honor >= r.min then cur = r end end
  return cur, honor, S.FART_RANKS[cur.index + 1], b
end
function S:FartRankIcon(name, size)
  local r = S:FartRank(name)
  size = size or 14
  return "|T" .. r.icon .. ":" .. size .. ":" .. size .. "|t", r
end

-- tooltip block used by the header, roster and card
function S:FartRankTooltip(tt, name)
  local r, honor, nxt, b = S:FartRank(name)
  tt:AddLine("|T" .. r.icon .. ":32:32|t  |cff9dff5e" .. r.name .. "|r  |cff888888(rank " .. r.index .. ")|r")
  tt:AddLine(commas(honor) .. " Fart Honor", 1, 0.82, 0)
  if nxt then
    tt:AddLine(commas(nxt.min - honor) .. " more for |cff9dff5e" .. nxt.name .. "|r", 0.8, 0.8, 0.8)
  else
    tt:AddLine("Highest rank reached!", 0.6, 1, 0.6)
  end
  tt:AddLine(" ")
  local kb = b.kb or 0
  tt:AddDoubleLine("Assisted farts (" .. (b.lifetime - kb) .. " x " .. S.FART_HONOR.perFart .. ")", commas((b.lifetime - kb) * S.FART_HONOR.perFart), 0.8, 0.8, 0.8, 1, 1, 1)
  if kb > 0 then tt:AddDoubleLine("Killing blows (" .. kb .. " x " .. S.FART_HONOR.killingBlow .. ")", commas(kb * S.FART_HONOR.killingBlow), 1, 0.6, 0.2, 1, 1, 1) end
  if b.weekly > 0 then tt:AddDoubleLine("Weekly top 3 (" .. b.firsts .. " / " .. b.seconds .. " / " .. b.thirds .. ")", commas(b.weekly), 0.8, 0.8, 0.8, 1, 1, 1) end
  if b.badges > 0 then tt:AddDoubleLine("Badges (" .. b.nBadges .. ")", commas(b.badges), 0.8, 0.8, 0.8, 1, 1, 1) end
  if b.stinkiest > 0 then tt:AddDoubleLine("Stinkiest of the month (" .. b.nStinkiest .. ")", commas(b.stinkiest), 0.6, 1, 0.4, 1, 1, 1) end
end

---------------------------------------------------------------------------
-- Ranks window
---------------------------------------------------------------------------
local win
local function refreshWin()
  if not win or not win:IsShown() then return end
  local r, honor, nxt, b = S:FartRank(S.me)
  win.meIcon:SetTexture(r.icon)
  win.meName:SetText("|cff9dff5e" .. r.name .. "|r")
  local pend = S.FartPendingHonor and S:FartPendingHonor() or 0
  win.meHonor:SetText(commas(honor) .. " Fart Honor" .. (pend > 0 and ("  |cffb8ff8a(+" .. commas(pend) .. " at reset)|r") or "") ..
    (nxt and ("   |cff888888-  " .. commas(nxt.min - honor) .. " to " .. nxt.name .. "|r") or "   |cff88ff88-  top rank!|r"))
  local lo, hi = r.min, nxt and nxt.min or r.min
  win.bar:SetValue(nxt and (honor - lo) or 1, nxt and (hi - lo) or 1)
  for i, row in ipairs(win.rows) do
    local rk = S.FART_RANKS[i]
    local reached = honor >= rk.min
    row.icon:SetDesaturated(not reached); row.icon:SetAlpha(reached and 1 or 0.45)
    row.name:SetText((reached and "|cff9dff5e" or "|cff888888") .. rk.name .. "|r  |cff666666(" .. rk.spoof .. ")|r")
    row.need:SetText((reached and "|cffcccccc" or "|cff888888") .. commas(rk.min) .. "|r")
    row.cur:SetShown(rk == r)
  end
end

function S:ShowFartRanks()
  if not win then
    local ROW = 30
    win = UI:Window("StinkyFart_Ranks", "Fart Ranks", 460, 168 + 7 * ROW + 20)
    win:SetFrameStrata("HIGH")
    local top = UI:Panel(win, 428, 92); top:SetPoint("TOPLEFT", 16, -38)
    win.meIcon = top:CreateTexture(nil, "ARTWORK"); win.meIcon:SetSize(64, 64); win.meIcon:SetPoint("LEFT", 10, 0)
    win.meName = UI:Text(top, "", "large"); win.meName:SetPoint("TOPLEFT", win.meIcon, "TOPRIGHT", 12, -4)
    win.meHonor = UI:Text(top, "", "small"); win.meHonor:SetPoint("TOPLEFT", win.meName, "BOTTOMLEFT", 0, -6); win.meHonor:SetWidth(330)
    win.bar = UI:Bar(top, 330, 12); win.bar:SetPoint("TOPLEFT", win.meHonor, "BOTTOMLEFT", 0, -8)
    local howText = "Earn Fart Honor: |cffffffff+" .. S.FART_HONOR.perFart .. "|r per assisted fart, |cffff9933+" .. S.FART_HONOR.killingBlow .. "|r per killing-blow fart,  weekly |cffffd100+" .. S.FART_HONOR.place[1] ..
      "|r / |cffd8dee6+" .. S.FART_HONOR.place[2] .. "|r / |cffcd7f32+" .. S.FART_HONOR.place[3] .. "|r for 1st / 2nd / 3rd"
    howText = howText .. ",  |cffffffff+250|r per new Unbroken Wind / Gas Giant tier,  |cff9dff5e+1,000|r for Stinkiest.  |cff888888Counts at the weekly reset; resets every season (about 4 months).|r"
    local how = UI:Text(win, howText, "small")
    how:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 2, -8); how:SetWidth(426); how:SetWordWrap(true)
    win.rows = {}
    for i, rk in ipairs(S.FART_RANKS) do
      local col, line = math.floor((i - 1) / 7), (i - 1) % 7
      local row = CreateFrame("Frame", nil, win)
      row:SetSize(212, ROW - 2); row:SetPoint("TOPLEFT", 16 + col * 216, -168 - line * ROW)
      row.cur = row:CreateTexture(nil, "BACKGROUND"); row.cur:SetAllPoints(); row.cur:SetColorTexture(0.6, 1, 0.3, 0.12)
      row.icon = row:CreateTexture(nil, "ARTWORK"); row.icon:SetSize(26, 26); row.icon:SetPoint("LEFT", 2, 0); row.icon:SetTexture(rk.icon)
      row.name = UI:Text(row, "", "small"); row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 6, -1); row.name:SetWidth(150); row.name:SetWordWrap(false)
      row.need = UI:Text(row, "", "small"); row.need:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -1)
      win.rows[i] = row
    end
  end
  win:Show(); win:Raise()
  refreshWin()
end

---------------------------------------------------------------------------
-- Promotions
---------------------------------------------------------------------------
local function checkPromotion()
  if not S.G or not S.me then return end
  local r = S:FartRank(S.me)
  S.G.loc.fartRank = r.index        -- (ranks only move at the weekly reset; the weekly recap shows the rank-up)
  refreshWin()
  if S.UpdateRankPlate then S:UpdateRankPlate() end
end
S.notifyActions.fartrank = function() S:ShowFartRanks() end
local pending
local function soon() if pending then return end pending = true; C_Timer.After(2, function() pending = false; checkPromotion() end) end
S:Listen("FART", soon)
S:Listen("STORE", function(store) if store == "award" or store == "fart" then soon() end end)
S:Listen("GUILD_READY", function() C_Timer.After(8, checkPromotion) end)

-- add the rank to the Fart Board name tooltips
S:Listen("LOGIN", function()
  if S.FartTooltip and not S.__rankTip then
    S.__rankTip = true
    local orig = S.FartTooltip
    S.FartTooltip = function(self, owner, key, name, weekCount)
      orig(self, owner, key, name, weekCount)
      local who = S.FartWhoForAcct and S:FartWhoForAcct(key)
      if who then
        local r, honor = S:FartRank(who)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("|T" .. r.icon .. ":20:20|t  |cff9dff5e" .. r.name .. "|r  |cff888888" .. commas(honor) .. " Fart Honor|r")
      end
      GameTooltip:AddLine(" ")
      GameTooltip:AddLine("Right-click for more", 0.5, 1, 0.5)
      GameTooltip:Show()
    end
  end
end)

S:AddCommand("ranks", "", "Show the fart ranks and your Fart Honor", function() S:ShowFartRanks() end)
