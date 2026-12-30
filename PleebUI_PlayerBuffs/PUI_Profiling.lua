local addonName = ...
local pleebug = LibStub("LibPleebug-1")
pleebug:RegisterAddon(addonName, "Player Buffs", {
  PUI_PlayerBuffsSettings = "Settings and Fonts",
  PUI_PlayerBuffs = "Buff and Debuff Frames",
  PUI_PlayerBuffsForever = "Buff and Debuff Frames",
}, 8)
