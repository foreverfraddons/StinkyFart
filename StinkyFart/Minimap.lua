-- StinkyFart: minimap button.
--   Left-click: open / close the board (rank + leaderboard)   Shift-click: all 14 ranks   Right-click: menu
--   Drag: move it around the minimap. Hide/show in Settings, the menu or /sf minimap.
local _, S = ...

local btn
local ICON = "Interface\\AddOns\\StinkyFart\\Media\\fart_icon"
local atan2 = math.atan2 or math.atan
local function opt() local d = S.FartDB and S:FartDB(); return d and d.opt end

local function place()
  if not btn then return end
  local o = opt()
  local a = math.rad(o and o.minimapAngle or 215)
  local r = (Minimap:GetWidth() or 140) / 2 + 5
  btn:ClearAllPoints()
  btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

local function dragUpdate()
  local o = opt()
  if not o then return end
  local mx, my = Minimap:GetCenter()
  local cx, cy = GetCursorPosition()
  local s = Minimap:GetEffectiveScale() or 1
  if not mx or not cx then return end
  o.minimapAngle = math.floor(math.deg(atan2(cy / s - my, cx / s - mx)) + 0.5) % 360
  place()
end

local function build()
  btn = CreateFrame("Button", "StinkyFart_MinimapButton", Minimap)
  btn:SetSize(31, 31)
  btn:SetFrameStrata("MEDIUM")
  btn:SetFrameLevel(8)
  btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  btn:RegisterForDrag("LeftButton")
  btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  local bg = btn:CreateTexture(nil, "BACKGROUND")
  bg:SetSize(20, 20); bg:SetPoint("TOPLEFT", 7, -5)
  bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
  btn.icon = btn:CreateTexture(nil, "ARTWORK")
  btn.icon:SetSize(19, 19); btn.icon:SetPoint("TOPLEFT", 6, -6)
  btn.icon:SetTexture(ICON); btn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  local border = btn:CreateTexture(nil, "OVERLAY")
  border:SetSize(53, 53); border:SetPoint("TOPLEFT")
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  btn:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", dragUpdate) end)
  btn:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil); place() end)
  btn:SetScript("OnClick", function(self, b)
    GameTooltip:Hide()
    if b == "RightButton" then if S.FartPanelMenu then S.FartPanelMenu(self) end
    elseif IsShiftKeyDown and IsShiftKeyDown() then S:ShowFartRanks()
    else S:ToggleFartPopout() end
  end)
  btn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("|cff40a640StinkyFart|r")
    if S.FartRankTooltip and S.me then S:FartRankTooltip(GameTooltip, S.me) end
    local d = S.FartDB and S:FartDB()
    if d then GameTooltip:AddDoubleLine("Farts this week", d.count or 0, 1, 0.82, 0, 1, 1, 1) end
    GameTooltip:AddLine("Click: open / close the board   Shift-click: Ranks tab", 0.5, 1, 0.5, true)
    GameTooltip:AddLine("Right-click: menu   Drag: move", 0.5, 1, 0.5, true)
    GameTooltip:Show()
  end)
  btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
  place()
end

function S:ShowFartMinimap(show, quiet)
  local o = opt()
  if not o then return end
  if show == nil then show = o.minimapHide and true or false end
  o.minimapHide = not show
  if show and not btn then build() end
  if btn then btn:SetShown(show and true or false) end
  if not show and not quiet then S:Print("Minimap button hidden - |cffffff00/sf minimap|r brings it back.") end
  S:RefreshCurrent()
end

S:Listen("LOGIN", function()
  C_Timer.After(1, function()
    local o = opt()
    if o and not o.minimapHide then build(); btn:Show() end
  end)
end)

S:AddCommand("minimap", "", "Show / hide the minimap button", function() S:ShowFartMinimap() end)
