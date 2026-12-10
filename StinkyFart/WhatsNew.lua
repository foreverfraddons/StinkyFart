-- StinkyFart: "What's new" - shows once on the first load after an update (after the
-- weekly recap if one is waiting). Again any time with /sf whatsnew or Settings > What's new.
-- When releasing an update: change WHATS_NEW.id and the items below.
local _, S = ...
local UI = S.UI
local M = "Interface\\AddOns\\StinkyFart\\Media\\"

local WHATS_NEW = {
  id = "2.0",
  items = {
    { M .. "fart_icon", "One fart board", "Your rank and this week's leaderboard are one window now. The new minimap button opens and closes it." },
    { M .. "season", "Seasons", "Ranks reset every season (about 4 months). Season 1 counts everything you've already earned. Seasonal rewards: to be announced." },
    { M .. "Ranks\\rank7", "Everyone ranks up on reset day", "Assisted farts are worth 42 Fart Honor, killing-blow farts 69. It counts toward your rank at the Tuesday reset, so the whole guild ranks up together. Your bar shows what's pending." },
    { M .. "Ranks\\rank14", "Weekly recap", "After each reset: your bar fills with the week's Fart Honor, rank-ups flash, then your stats and rewards." },
    { M .. "Emoji\\nerd", "Ranked rewards", "Rank emblems as chat badges, chat emojis, and at rank 14 a chat effect and a flair emoji. Send them with the cloud button on the chat box, or type *toot* in any chat." },
    { M .. "Badges\\stinkiest", "Badges", "Fart Leader, Stinkiest, Podium Regular, Unbroken Wind, Dishonor on Your Cow and Gas Giant - with streak tiers and progress bars." },
    { M .. "Ranks\\rank14", "Player cards", "Right-click anyone on the leaderboard for their player card: lifetime stats, rank, badges and rewards. Card themes are earned through special events - the first: reach rank 14 in Season 1." },
    { M .. "Badges\\leader", "Loadout", "Equip 3 badges, a title, a chat effect and your player card theme. Other StinkyFart users see them in chat and on your tooltip." },
    { M .. "UI\\i_settings", "Settings", "Theme, font and text size, board size and lock. Escape no longer closes StinkyFart windows." },
  },
}
S.WHATS_NEW = WHATS_NEW

local win
local function build()
  win = UI:Window("StinkyFart_WhatsNew", "What's new in StinkyFart 2.0", 520, 200)
  win:SetFrameStrata("DIALOG")
  win.logo = win:CreateTexture(nil, "ARTWORK"); win.logo:SetSize(26, 26); win.logo:SetPoint("TOPRIGHT", -36, -2); win.logo:SetTexture(M .. "fart_icon")
  win.rows = {}
  local y = -42
  for i, it in ipairs(WHATS_NEW.items) do
    local ic = win:CreateTexture(nil, "ARTWORK"); ic:SetSize(34, 34); ic:SetPoint("TOPLEFT", 18, y); ic:SetTexture(it[1])
    local t = UI:Text(win, "|cffffd100" .. it[2] .. "|r", "normal"); t:SetPoint("TOPLEFT", ic, "TOPRIGHT", 10, 0); t:SetWidth(440)
    local d = UI:Text(win, it[3], "small"); d:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -3); d:SetWidth(440); d:SetWordWrap(true)
    local h = math.max(38, 18 + (d:GetStringHeight() or 14))
    win.rows[i] = { ic = ic, t = t, d = d }
    y = y - h - 8
  end
  local ok = UI:PrimaryButton(win, "Got it!", 120, 26, function() win:Hide() end)
  ok:SetPoint("BOTTOM", 0, 14)
  win:SetHeight(-y + 56)
end

function S:ShowWhatsNew()
  if not win then build() end
  win:Show(); win:Raise()
  S.db.global.whatsNew = WHATS_NEW.id
end

-- first load after an update: wait for the weekly recap to be closed first
S:Listen("LOGIN", function()
  if S.db.global.whatsNew == WHATS_NEW.id then return end
  local tries = 0
  local function try()
    tries = tries + 1
    local busy = (_G.StinkyFart_Recap and _G.StinkyFart_Recap:IsShown()) or (InCombatLockdown and InCombatLockdown())
    local recapWaiting = S.FartEnsure and S.FartEnsure() and S.FartEnsure().recap
    if (busy or recapWaiting) and tries < 90 then C_Timer.After(2, try) return end
    S:ShowWhatsNew()
  end
  C_Timer.After(8, try)
end)

S:AddCommand("whatsnew", "", "What's new in this update", function() S:ShowWhatsNew() end)
