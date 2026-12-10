-- StinkyFart: marks this folder as STINKY's own StinkyFart (not the old 1.x addon),
-- and hands STINKY the saved scores exactly as they were loaded.
--   * STINKY (Guild Command Center) installed: STINKY shows the fart leaderboard and
--     ranks; the rest of this addon stays switched off. Same scores either way.
--   * No STINKY: this addon is the whole fart system on its own (Kit.lua onwards).
STINKYFART_STUB = true
local ADDON = ...
local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:SetScript("OnEvent", function(_, event, name)
  if event == "ADDON_LOADED" and name == ADDON then
    STINKYFART_SAVED = StinkyFartDB
    f:UnregisterEvent("ADDON_LOADED")
  end
end)
