-- StinkyFart: emoji button on the chat box. Pick an emoji, then press Enter as usual:
--   * guild / officer with text typed: the emoji is added to that message (text stays clean)
--   * empty box, or /say, party, whispers: *toot* goes into the box - StinkyFart users see
--     the picture, everyone else sees *toot*
--   * Shift-click an emoji: queue several
-- The button never sends chat itself (the game blocks that: "Interface action failed
-- because of an addon") and never calls Blizzard's chat box code.
-- No command text is ever sent: StinkyFart users see the picture, everyone else just
-- sees your words (or *toot* for an emoji on its own).
local _, S = ...
local UI = S.UI

local ICON = "Interface\\AddOns\\StinkyFart\\Media\\Emoji\\toot"
local picker, queue = nil, {}
local activeBox

local function allEmoji()
  local list = {}
  for _, e in ipairs(S.FART_EMOJI) do list[#list + 1] = e end
  for _, e in ipairs(S.FART_BADGE_EMOJI) do list[#list + 1] = e end
  for _, e in ipairs(S.FART_FLAIR) do list[#list + 1] = e end
  return list
end
local function lockText(e)
  if e.badge then return e.how end
  if e.flair then return "Rank 14 flair - pick it on the Rewards page" end
  return "Unlocks at rank " .. e.rank .. " (" .. S.FART_RANKS[e.rank].name .. ")"
end

local function useEmoji(box, ids)
  if not box then return end
  local text = box:GetText() or ""
  if S.Trim(text):sub(1, 1) == "/" then S:Print("Finish or clear the command in the chat box first.") return end
  local chatType = box:GetAttribute("chatType") or "SAY"
  -- The game only lets an addon send chat from a typed command, not a button, so the button
  -- never sends: you press Enter as usual.
  local ph = S.FartPlaceholder(ids)
  if S.FartProtected(chatType) and S.Trim(text) ~= "" then
    S.FartArmEmoji(ids, chatType)            -- guild / officer: added to this message, your text stays clean
  else
    -- empty box, or /say, party, whispers...: puts *toot* in the box (the picture for StinkyFart users)
    local pad = (text ~= "" and not text:match("%s$")) and " " or ""
    if box.Insert then pcall(box.Insert, box, pad .. ph) end
  end
end

local function refreshPicker()
  if not picker then return end
  local info = S:FartRewardsOf(S.me)
  for _, b in ipairs(picker.btns) do
    local ok = S.FartEmojiAllowed(info, b.e)
    b.ok = ok
    b.icon:SetDesaturated(not ok); b.icon:SetAlpha(ok and 1 or 0.35)
  end
  local q = {}
  for _, id in ipairs(queue) do for _, e in ipairs(allEmoji()) do if e.id == id then q[#q + 1] = "|T" .. e.icon .. ":16:16|t" end end end
  picker.queue:SetText(#q > 0 and ("Queued: " .. table.concat(q, " ") .. "  |cff888888click one more to finish|r") or "|cff888888Click: add, then press Enter   Shift-click: queue|r")
end

local function buildPicker()
  local list = allEmoji()
  local cols = 5
  local rows = math.ceil(#list / cols)
  picker = CreateFrame("Frame", "StinkyFart_EmojiPicker", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  picker:SetSize(cols * 40 + 16, rows * 40 + 52)
  picker:SetFrameStrata("DIALOG")
  picker:SetClampedToScreen(true)
  picker:EnableMouse(true)
  UI:Skin(picker, function(self, th) UI.Flat(self, th.bg, 0.97, th.edge, 1, 1) end)
  local title = UI:Text(picker, "|cffffd100Chat emojis|r", "normal"); title:SetPoint("TOPLEFT", 8, -6)
  picker.btns = {}
  for i, e in ipairs(list) do
    local b = CreateFrame("Button", nil, picker)
    b:SetSize(36, 36)
    b:SetPoint("TOPLEFT", 8 + ((i - 1) % cols) * 40, -26 - math.floor((i - 1) / cols) * 40)
    b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetAllPoints(); b.icon:SetTexture(e.icon)
    local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetTexture(UI.ART.glow); hl:SetBlendMode("ADD"); hl:SetVertexColor(0.6, 1, 0.3, 0.5)
    b.e = e
    b:SetScript("OnClick", function(self)
      if not self.ok then S:Print("|cffffff00" .. e.name .. "|r: " .. lockText(e) .. ".") return end
      if IsShiftKeyDown and IsShiftKeyDown() then
        if #queue < 6 then queue[#queue + 1] = e.id end
        refreshPicker()
        return
      end
      local ids = {}
      for _, id in ipairs(queue) do ids[#ids + 1] = id end
      ids[#ids + 1] = e.id
      queue = {}
      picker:Hide()
      useEmoji(activeBox, ids)
    end)
    b:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:AddLine("|T" .. e.icon .. ":24:24|t  " .. e.name, 1, 0.82, 0)
      GameTooltip:AddLine(self.ok and "Click: add it to your message, then press Enter   Shift-click: queue more" or lockText(e), 1, 1, 1, true)
      GameTooltip:AddLine("Or type " .. S.EmojiCode(e.id) .. " in any chat.", 0.6, 0.6, 0.6, true)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    picker.btns[i] = b
  end
  picker.queue = UI:Text(picker, "", "small"); picker.queue:SetPoint("BOTTOMLEFT", 8, 8); picker.queue:SetWidth(cols * 40)
  picker:SetScript("OnHide", function() queue = {} end)
  picker:Hide()
end

function S:ToggleEmojiPicker(box, anchor)
  if not picker then buildPicker() end
  if picker:IsShown() and activeBox == box then picker:Hide() return end
  activeBox = box
  picker:ClearAllPoints()
  picker:SetPoint("BOTTOMRIGHT", anchor or box, "TOPRIGHT", 0, 4)
  refreshPicker()
  picker:Show(); picker:Raise()
end

-- where the button sits: default = inside the right end of the chat box; Shift-drag moves it
-- (saved as an offset from the box's right edge, shared by every chat box)
local function savedPos()
  local d = S.FartDB and S:FartDB()
  return d and d.opt and d.opt.emojiBtnPos
end
local function placeButton(box, b)
  b:ClearAllPoints()
  local pos = savedPos()
  if pos then b:SetPoint("CENTER", box, "RIGHT", pos.x, pos.y)
  else b:SetPoint("RIGHT", box, "RIGHT", 2, 0) end
  -- keep typed text clear of the button only while it sits at the end of the box
  if box.GetTextInsets and box.SetTextInsets then
    local l, r, t, bt = box:GetTextInsets()
    box.__sfInsetBase = box.__sfInsetBase or { l or 0, r or 0, t or 0, bt or 0 }
    local base = box.__sfInsetBase
    local inBox = not pos or (pos.x <= 0 and pos.x >= -60 and math.abs(pos.y) < 16)
    pcall(box.SetTextInsets, box, base[1], base[2] + (inBox and 44 or 0), base[3], base[4])
  end
end
local function placeAll()
  for i = 1, (NUM_CHAT_WINDOWS or 10) do
    local box = _G["ChatFrame" .. i .. "EditBox"]
    if box and box.__sfEmoji then placeButton(box, box.__sfEmoji) end
  end
end
function S:ResetEmojiButton()
  local d = S.FartDB and S:FartDB()
  if d and d.opt then d.opt.emojiBtnPos = nil end
  placeAll()
end

-- a cloud button on each chat box
local function addButton(box)
  if not box or box.__sfEmoji then return end
  local b = CreateFrame("Button", nil, box)
  b:SetSize(40, 40)
  -- Shift-drag to move it, Shift-right-click to put it back
  b:SetMovable(true)
  b:SetClampedToScreen(true)
  b:RegisterForDrag("LeftButton")
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:SetScript("OnDragStart", function(self)
    if IsShiftKeyDown and IsShiftKeyDown() then self.moving = true; self:StartMoving() end
  end)
  b:SetScript("OnDragStop", function(self)
    if not self.moving then return end
    self.moving = nil
    self:StopMovingOrSizing()
    self.dragT = GetTime()
    local cx, cy = self:GetCenter()
    local right, top, bottom = box:GetRight(), box:GetTop(), box:GetBottom()
    if cx and cy and right and top and bottom then
      local d = S:FartDB()
      if d and d.opt then
        d.opt.emojiBtnPos = { x = math.floor(cx - right + 0.5), y = math.floor(cy - (top + bottom) / 2 + 0.5) }
      end
    end
    placeAll()
  end)
  b.glow = b:CreateTexture(nil, "BACKGROUND"); b.glow:SetTexture(UI.ART.glow); b.glow:SetBlendMode("ADD")
  b.glow:SetPoint("TOPLEFT", -10, 10); b.glow:SetPoint("BOTTOMRIGHT", 10, -10); b.glow:SetVertexColor(0.55, 1, 0.3, 0.5)
  local t = 0
  b:SetScript("OnUpdate", function(self, el)
    t = t + el
    self.glow:SetAlpha(0.35 + 0.3 * (0.5 + 0.5 * math.sin(t * 2.2)))
  end)
  b:SetFrameLevel((box:GetFrameLevel() or 1) + 5)
  b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetAllPoints(); b.icon:SetTexture(ICON)
  local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetTexture(ICON); hl:SetBlendMode("ADD")
  b:SetScript("OnClick", function(self, button)
    if self.dragT and GetTime() - self.dragT < 0.3 then return end      -- the end of a move, not a click
    if button == "RightButton" then
      if IsShiftKeyDown and IsShiftKeyDown() then S:ResetEmojiButton(); S:Print("Emoji button moved back to the end of the chat box.") end
      return
    end
    S:ToggleEmojiPicker(box, self)
  end)
  -- the emoji waiting for your next message, shown next to the button
  b.armed = box:CreateTexture(nil, "OVERLAY"); b.armed:SetSize(28, 28); b.armed:SetPoint("RIGHT", b, "LEFT", -2, 0); b.armed:Hide()
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("StinkyFart emojis", 1, 0.82, 0)
    GameTooltip:AddLine("Pick an emoji, then press Enter to send your message as usual.", 1, 1, 1, true)
    GameTooltip:AddLine("Shift-drag to move this button. Shift-right-click to put it back.", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  box.__sfEmoji = b
  placeButton(box, b)
  b:SetShown(not (S.FartDB and S:FartDB() and S:FartDB().opt and S:FartDB().opt.emojiButtonHide))
end
function S:ShowEmojiButtons(show)
  local d = S.FartDB and S:FartDB()
  if d and d.opt then d.opt.emojiButtonHide = not show end
  for i = 1, (NUM_CHAT_WINDOWS or 10) do
    local box = _G["ChatFrame" .. i .. "EditBox"]
    if box and box.__sfEmoji then box.__sfEmoji:SetShown(show and true or false) end
  end
end

local function showArmed()
  local a = S.armed
  if a and GetTime() - a.t > 90 then S.armed = nil; a = nil end
  local icon
  if a then for _, e in ipairs(allEmoji()) do if e.id == a.ids[#a.ids] then icon = e.icon end end end
  for i = 1, (NUM_CHAT_WINDOWS or 10) do
    local box = _G["ChatFrame" .. i .. "EditBox"]
    local b = box and box.__sfEmoji
    if b then
      if icon then b.armed:SetTexture(icon); b.armed:Show() else b.armed:Hide() end
    end
  end
end
S:Listen("EMOJI_ARMED", showArmed)

S:Listen("LOGIN", function()
  C_Timer.NewTicker(5, showArmed)
  C_Timer.After(2, function()
    for i = 1, (NUM_CHAT_WINDOWS or 10) do addButton(_G["ChatFrame" .. i .. "EditBox"]) end
  end)
end)
S:AddCommand("emoji", "", "Open the emoji picker", function() S:ToggleEmojiPicker(_G.ChatFrame1EditBox or UIParent) end)
S:AddCommand("emojireset", "", "Put the emoji button back at the end of the chat box", function() S:ResetEmojiButton(); S:Print("Emoji button moved back.") end)
