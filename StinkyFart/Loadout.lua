-- StinkyFart: Loadout (leaderboard sub tab 8) - pick what other StinkyFart users see:
-- your chat emblem (a rank you've reached), up to 3 badges, a title, a chat effect and
-- your player card theme.
-- They show in front of your chat messages and on your rank tooltip.
local _, S = ...
local UI = S.UI

local lo = {}
local BD = BackdropTemplateMixin and "BackdropTemplate" or nil
local function ss() return S.FartEnsure and S.FartEnsure() end
local function changed() S:Fire("FART"); S:RefreshCurrent() end

local function titleOpts()
  local o = { { text = "No title", value = "" } }
  for _, t in ipairs(S:FartTitles()) do o[#o + 1] = { text = t.text, value = t.id } end
  return o
end
local function effectOpts()
  local o = { { text = "No chat effect", value = 0 } }
  for _, e in ipairs(S:FartEffectsEarned()) do o[#o + 1] = { text = "|cff" .. e.hex .. e.name .. "|r  (Season " .. e.season .. ")", value = e.season } end
  return o
end

local function slotMenu(anchor, slot)
  local s = ss()
  local info = S:FartRewardsOf(S.me)
  local items = { { text = "Badge slot " .. slot, title = true } }
  for _, def in ipairs(S.FART_BADGES) do
    local tier = info and info.badges[def.id]
    if tier then
      items[#items + 1] = { text = "|T" .. def.icon .. ":16:16|t " .. def.name .. " " .. S.Roman[tier], checked = s.equip[slot] == def.id,
        func = function() S:FartEquipBadge(def.id, slot); changed() end }
    end
  end
  if #items == 1 then items[#items + 1] = { text = "|cff888888No badges earned yet|r", func = function() end } end
  items[#items + 1] = { text = "Empty slot", func = function() s.equip[slot] = nil; changed() end }
  UI:Menu(anchor, items)
end

function S.BuildLoadoutPane(p)
  -- preview
  local pv = UI:Panel(p, S.CW, 78); pv:SetPoint("TOPLEFT", 0, 0)
  UI:Text(pv, "|cffffd100How other StinkyFart users see you|r", "normal"):SetPoint("TOPLEFT", 12, -8)
  lo.chat = UI:Text(pv, "", "normal"); lo.chat:SetPoint("TOPLEFT", 12, -30); lo.chat:SetWidth(S.CW - 24); lo.chat:SetWordWrap(false)
  lo.card = UI:Text(pv, "", "small"); lo.card:SetPoint("TOPLEFT", 12, -54); lo.card:SetWidth(S.CW - 180); lo.card:SetWordWrap(false)
  local vc = UI:Button(pv, "View my player card", 150, 22, function() S:ShowPlayerCard(S.me) end, "Your player card, the way everyone sees it.")
  vc:SetPoint("BOTTOMRIGHT", -10, 8)

  -- emblem / title / effect
  local cols = {
    { "Chat emblem", function() return S.FartChatBadgeOptions and S.FartChatBadgeOptions() or { { text = "Current rank", value = 0 } } end,
      function(v) ss().chatBadge = v; changed() end, "A rank emblem you've reached, shown in front of your messages." },
    { "Title", titleOpts, function(v) ss().title = (v ~= "" and v) or nil; changed() end, "Earned from ranks, badges and finishing a season at rank 14." },
    { "Chat effect", effectOpts, function(v) ss().effect = v; changed() end, "Colours your chat messages. Earned by finishing a week at rank 14 - a new one every season." },
    { "Player card theme", function()
        local o = {}
        for _, t in ipairs(S.CARD_THEMES or {}) do
          if S:FartCardThemeEarned(t.id) then o[#o + 1] = { text = t.name, value = t.id } end
        end
        return o
      end, function(v) ss().cardTheme = v; changed() end, "How your player card looks to everyone. Earned only through special events and tasks." },
  }
  lo.dd = {}
  for i, c in ipairs(cols) do
    local x = (i - 1) * 192
    local l = UI:Text(p, "|cffffd100" .. c[1] .. "|r", "normal"); l:SetPoint("TOPLEFT", x, -92)
    local dd = UI:Dropdown(p, 180, c[2], nil, c[3]); dd:SetPoint("TOPLEFT", x, -112)
    UI:Tip(dd, c[1], c[4])
    lo.dd[i] = dd
  end

  -- 3 badge slots
  UI:Text(p, "|cffffd100Equipped badges|r  |cff888888(" .. S.LOADOUT_SLOTS .. " slots - click a slot to pick)|r", "normal"):SetPoint("TOPLEFT", 0, -152)
  lo.slots = {}
  for i = 1, S.LOADOUT_SLOTS do
    local b = CreateFrame("Button", nil, p, BD)
    b:SetSize(110, 118); b:SetPoint("TOPLEFT", (i - 1) * 118, -174)
    UI:Skin(b, function(self, th) UI.Flat(self, th.panel2, 0.8, self.id and th.gold or th.line, 1, self.id and 2 or 1) end)
    b.num = UI:Text(b, "|cff666666" .. i .. "|r", "small"); b.num:SetPoint("TOPLEFT", 6, -5)
    b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(56, 56); b.icon:SetPoint("TOP", 0, -12)
    b.tier = UI:Text(b, "", "normal", "CENTER"); b.tier:SetPoint("TOP", b.icon, "BOTTOM", 0, -2); b.tier:SetWidth(104)
    b.name = UI:Text(b, "", "small", "CENTER"); b.name:SetPoint("TOP", b.tier, "BOTTOM", 0, -2); b.name:SetWidth(104); b.name:SetWordWrap(false)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(self, btn)
      if btn == "RightButton" then ss().equip[i] = nil; changed() else slotMenu(self, i) end
    end)
    UI:Tip(b, "Badge slot " .. i, "Click: choose a badge.  Right-click: empty the slot.")
    lo.slots[i] = b
  end

  -- your badges: click to equip / unequip
  UI:Text(p, "|cffffd100Your badges|r  |cff888888(click to equip / unequip)|r", "normal"):SetPoint("TOPLEFT", 372, -152)
  lo.coll = {}
  for i, def in ipairs(S.FART_BADGES) do
    local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
    local b = CreateFrame("Button", nil, p, BD)
    b:SetSize(124, 56); b:SetPoint("TOPLEFT", 372 + col * 128, -174 - row * 62)
    UI:Skin(b, function(self, th) UI.Flat(self, th.panel, 0.85, self.on and th.gold or th.line, 1, self.on and 2 or 1) end)
    b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(44, 44); b.icon:SetPoint("LEFT", 6, 0); b.icon:SetTexture(def.icon)
    b.name = UI:Text(b, def.name, "small"); b.name:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 6, -4); b.name:SetWidth(66); b.name:SetWordWrap(true)
    b.tier = UI:Text(b, "", "small"); b.tier:SetPoint("BOTTOMLEFT", b.icon, "BOTTOMRIGHT", 6, 2)
    b:SetScript("OnClick", function() if S:FartEquipBadge(def.id) then changed() end end)
    b:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:AddLine(def.name, 1, 0.82, 0)
      GameTooltip:AddLine(def.desc, 1, 1, 1, true)
      GameTooltip:AddLine(self.earned and (self.on and "Equipped - click to unequip" or "Click to equip") or "Not earned yet", 0.5, 1, 0.5)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    lo.coll[i] = b
  end

  local note = UI:Text(p, "|cff888888Your emblem, equipped badges and title appear in front of your chat messages for other StinkyFart users, and on your rank tooltip. " ..
    "Turn parts off for yourself on the Rewards page (In chat).|r", "small")
  note:SetPoint("TOPLEFT", 0, -308); note:SetWidth(S.CW); note:SetWordWrap(true)
end

function S.RefreshLoadoutPane()
  local s = ss()
  local info = s and S:FartRewardsOf(S.me)
  if not info then return end
  -- slots
  for i, b in ipairs(lo.slots) do
    local id = s.equip[i]
    local def = id and info.badges[id] and S.FART_BADGE_BY[id]
    b.id = def and id or nil
    if def then
      b.icon:SetTexture(def.icon); b.icon:SetDesaturated(false); b.icon:SetAlpha(1)
      b.tier:SetText("|cffffd100" .. S.Roman[info.badges[id]] .. "|r"); b.name:SetText(def.name)
    else
      b.icon:SetTexture("Interface\\PaperDoll\\UI-Backpack-EmptySlot"); b.icon:SetAlpha(0.6)
      b.tier:SetText("|cff666666empty|r"); b.name:SetText("")
    end
    local th = UI:Theme(); pcall(function() UI.Flat(b, th.panel2, 0.8, b.id and th.gold or th.line, 1, b.id and 2 or 1) end)
  end
  -- collection
  local on = {}
  for i = 1, S.LOADOUT_SLOTS do if s.equip[i] then on[s.equip[i]] = true end end
  for i, def in ipairs(S.FART_BADGES) do
    local b, tier = lo.coll[i], info.badges[def.id]
    b.earned, b.on = tier ~= nil, on[def.id] and tier ~= nil
    b.icon:SetDesaturated(not b.earned); b.icon:SetAlpha(b.earned and 1 or 0.4)
    b.tier:SetText(b.earned and ("|cffffd100" .. S.Roman[tier] .. "|r" .. (b.on and "  |cff9dff5eequipped|r" or "")) or "|cff666666locked|r")
    local th = UI:Theme(); pcall(function() UI.Flat(b, th.panel, 0.85, b.on and th.gold or th.line, 1, b.on and 2 or 1) end)
  end
  -- dropdowns
  lo.dd[1]:SetValue(s.chatBadge or 0)
  lo.dd[2]:SetValue(s.title or "")
  local fx = s.effect
  if fx and fx ~= 0 and not s.effects[fx] then fx = 0 end
  lo.dd[3]:SetValue(fx or 0)
  local ct = s.cardTheme
  if not (ct and S:FartCardThemeEarned(ct)) then ct = "standard" end
  lo.dd[4]:SetValue(ct)
  -- preview
  lo.chat:SetText("|cff40ff40[Guild]|r |cffc79c6e[" .. (S.me or "You") .. "]|r: " .. S:FartDecorate("anyone up for some Alliance farting? *toot*", S.me))
  local r = S:FartRank(S.me)
  local parts = { "|T" .. r.icon .. ":18:18|t |cff9dff5e" .. r.name .. "|r" }
  local tt = S:FartTitleText(s.title)
  if tt then parts[#parts + 1] = "|cffd8c8a8<" .. tt .. ">|r" end
  for _, id in ipairs(info.equip) do local def = S.FART_BADGE_BY[id]; parts[#parts + 1] = "|T" .. def.icon .. ":18:18|t " .. def.name .. " " .. S.Roman[info.badges[id]] end
  lo.card:SetText("Tooltip:  " .. table.concat(parts, "    "))
end

S:AddCommand("loadout", "", "Equip badges, a title and a chat effect", function() S:ShowFartPage(8) end)
