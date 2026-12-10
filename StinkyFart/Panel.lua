-- StinkyFart: your fart rank (emblem, rank name, Fart Honor and a bar to the next
-- rank) built into the top of the pop-out board, so rank + this week's board are one
-- window. The minimap button opens and closes it.
--   Click the rank strip: all 14 ranks   Right-click anywhere on it: menu
--   Drag the board: move it (unless locked)   Corner grip: resize
local _, S = ...
local UI = S.UI

local SIZES = { { "Small", 0.8 }, { "Normal", 1 }, { "Large", 1.25 } }
local strip
local function cfg() return S.db.global end
local function opt() local d = S.FartDB and S:FartDB(); return d and d.opt end
local function commas(n) return S.Commas and S.Commas(n) or tostring(n) end

local function update()
  if not strip or not S.FartRank or not S.me then return end
  local r, honor, nxt = S:FartRank(S.me)
  strip.icon:SetTexture(r.icon)
  strip.name:SetText("|cff9dff5e" .. r.name .. "|r")
  local pend = S.FartPendingHonor and S:FartPendingHonor() or 0
  strip.honor:SetText(commas(honor) .. " Fart Honor" .. (pend > 0 and ("  |cffb8ff8a+" .. commas(pend) .. " at reset|r") or
    (nxt and ("  |cff888888- " .. commas(nxt.min - honor) .. " to go|r") or "  |cff88ff88- top rank!|r")))
  local span = nxt and math.max(1, nxt.min - r.min) or 1
  local pct = nxt and math.max(0, math.min(1, (honor - r.min) / span)) or 1
  local ppct = nxt and math.max(0, math.min(1 - pct, pend / span)) or 0
  strip.pct, strip.ppct = pct, ppct
  local w = math.max(10, (strip.track:GetWidth() or 100) - 2)
  strip.fill:SetWidth(math.max(1, w * pct))
  -- this week's honor: a lighter segment after the bar, added at the weekly reset
  strip.pend:SetWidth(math.max(1, w * ppct)); strip.pend:SetShown(ppct > 0)
  if nxt then strip.fill:SetVertexColor(0.45, 0.85, 0.25) else strip.fill:SetVertexColor(1, 0.82, 0) end
end
S.UpdateRankPlate = function() update() end

local function openSettings()
  S:ShowMain("leaderboard")
  local t = S.tabsById.leaderboard
  if t and t.panel and t.panel.tabs then t.panel.tabs:Select(9) end
end

-- the right-click menu (board, rank strip and minimap button)
local function menu(self)
  local o = opt()
  local items = {
    { text = "StinkyFart", title = true },
    { text = "Fart Leaderboard (full)", func = function() S:ShowMain("leaderboard") end },
    { text = "Player card", func = function() if S.ShowPlayerCard then S:ShowPlayerCard(S.me) end end },
    { text = "Ranked rewards", func = function() S:ShowFartPage(6) end },
    { text = "Badges", func = function() S:ShowFartPage(7) end },
    { text = "Loadout", func = function() S:ShowFartPage(8) end },
    { text = "Last week's recap", func = function() S:FartShowRecap() end },
    { text = "Show the board", checked = o and o.popout or false, func = function() S:ToggleFartPopout() end },
    { text = "Settings", func = openSettings },
    { text = "What's new", func = function() if S.ShowWhatsNew then S:ShowWhatsNew() end end },
  }
  items[#items + 1] = { text = "Lock in place", checked = o and o.popLocked or false, keep = true,
    func = function() if o then o.popLocked = not o.popLocked end end }
  if S.ShowFartMinimap then
    items[#items + 1] = { text = "Minimap button", checked = not (o and o.minimapHide), keep = true,
      func = function() S:ShowFartMinimap(o and o.minimapHide and true or false) end }
  end
  UI:Menu(self, items)
end
S.FartPanelMenu = menu
S.FartPanelSizes = SIZES

-- called by the pop-out board once it's built: add the rank strip at its top
function S:BuildRankStrip(popf)
  local BD = BackdropTemplateMixin and "BackdropTemplate" or nil
  strip = CreateFrame("Button", nil, popf, BD)
  strip:SetPoint("TOPLEFT", 8, -30); strip:SetPoint("TOPRIGHT", -8, -30); strip:SetHeight(48)
  strip:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  UI:Skin(strip, function(self, th) UI.Flat(self, th.panel2, 0.55, th.line, 1, 1) end)
  strip.icon = strip:CreateTexture(nil, "ARTWORK"); strip.icon:SetSize(40, 40); strip.icon:SetPoint("LEFT", 4, 0)
  strip.glow = strip:CreateTexture(nil, "BACKGROUND", nil, 2); strip.glow:SetTexture(UI.ART.glow); strip.glow:SetBlendMode("ADD")
  strip.glow:SetPoint("TOPLEFT", strip.icon, -8, 8); strip.glow:SetPoint("BOTTOMRIGHT", strip.icon, 8, -8)
  strip.glow:SetVertexColor(0.6, 1, 0.3, 0.25)
  strip.name = UI:Text(strip, "", "normal"); strip.name:SetPoint("TOPLEFT", strip.icon, "TOPRIGHT", 8, -2)
  strip.name:SetPoint("RIGHT", -6, 0); strip.name:SetWordWrap(false)
  strip.honor = UI:Text(strip, "", "small"); strip.honor:SetPoint("TOPLEFT", strip.name, "BOTTOMLEFT", 0, -3)
  strip.honor:SetPoint("RIGHT", -6, 0); strip.honor:SetWordWrap(false)
  -- progress bar to the next rank (stretches with the board)
  strip.track = CreateFrame("Frame", nil, strip, BD)
  strip.track:SetPoint("TOPLEFT", strip.honor, "BOTTOMLEFT", 0, -5); strip.track:SetPoint("RIGHT", -8, 0); strip.track:SetHeight(6)
  UI:Skin(strip.track, function(self, th) UI.Flat(self, th.field, 1, th.line, 1, 1) end)
  strip.fill = strip.track:CreateTexture(nil, "ARTWORK"); strip.fill:SetTexture("Interface\\Buttons\\WHITE8x8")
  strip.fill:SetPoint("TOPLEFT", 1, -1); strip.fill:SetPoint("BOTTOMLEFT", 1, 1); strip.fill:SetWidth(1)
  strip.pend = strip.track:CreateTexture(nil, "ARTWORK", nil, 1); strip.pend:SetTexture("Interface\\Buttons\\WHITE8x8")
  strip.pend:SetPoint("TOPLEFT", strip.fill, "TOPRIGHT"); strip.pend:SetPoint("BOTTOMLEFT", strip.fill, "BOTTOMRIGHT")
  strip.pend:SetVertexColor(0.75, 1, 0.55, 0.35); strip.pend:Hide()
  strip.track:SetScript("OnSizeChanged", function() update() end)
  strip:SetScript("OnClick", function(self, btn)
    if btn == "RightButton" then menu(self) else S:ShowFartRanks() end
  end)
  -- drag the board by its rank strip too
  strip:RegisterForDrag("LeftButton")
  strip:SetScript("OnDragStart", function() local f = popf:GetScript("OnDragStart"); if f then f(popf) end end)
  strip:SetScript("OnDragStop", function() local f = popf:GetScript("OnDragStop"); if f then f(popf) end end)
  strip:SetScript("OnEnter", function(self)
    if not S.FartRankTooltip or not S.me then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    S:FartRankTooltip(GameTooltip, S.me)
    local db = S.FartDB and S:FartDB()
    if db then
      GameTooltip:AddLine(" ")
      local pend = S.FartPendingHonor and S:FartPendingHonor() or 0
      GameTooltip:AddDoubleLine("Pending Fart Honor", "+" .. commas(pend), 1, 0.82, 0, 0.7, 1, 0.5)
      GameTooltip:AddLine("Honor counts toward your rank at the Tuesday reset - everyone ranks up together.", 0.7, 0.7, 0.7, true)
      GameTooltip:AddDoubleLine("Farts this week", db.count or 0, 1, 0.82, 0, 1, 1, 1)
      for _, e in ipairs(S:FartStandings()) do
        if e.key == db.accountId then GameTooltip:AddDoubleLine("This week's board", "#" .. e.rank, 1, 0.82, 0, 1, 1, 1) break end
      end
    end
    GameTooltip:AddLine("Click: Ranks tab   Right-click: menu", 0.5, 1, 0.5, true)
    GameTooltip:Show()
  end)
  strip:SetScript("OnLeave", function() GameTooltip:Hide() end)
  update()
  return strip
end

-- old name kept for commands and Settings: the "panel" is the board now
function S:ShowFartPanel(show) S:ToggleFartPopout(show) end
function S:SetFartPanelScale(sc) S:SetFartPopScale(sc) end

S:Listen("LOGIN", function()
  C_Timer.After(1, function()
    local g, o = cfg(), opt()
    -- one time: the rank panel and the pop-out board became one window. If you had
    -- the rank panel showing (the default), show the combined board.
    if o and not g.combinedBoard then
      g.combinedBoard = 1
      if o.popH then o.popH = o.popH + 54 end      -- room for the rank strip, same number of rows as before
      if not g.panelHidden then S:ToggleFartPopout(true) end
      g.panelHidden, g.panelAt, g.panelScale, g.panelLocked = nil, nil, nil, nil
    end
    if not g.welcomed2 then
      g.welcomed2 = true
      S:Print("Your fart rank and this week's board are one window now - the minimap button opens and closes it. |cffffff00/sf help|r lists commands.")
    end
  end)
  C_Timer.NewTicker(5, update)
end)
S:Listen("FART", function() update() end)
S:Listen("STORE", function(store) if store == "fart" then update() end end)

S:AddCommand("panel", "", "Show / hide the board (rank + leaderboard)", function() S:ToggleFartPopout() end)
