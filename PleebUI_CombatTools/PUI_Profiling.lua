local addonName = ...
local pleebug = LibStub("LibPleebug-1")
pleebug:RegisterAddon(addonName, "Combat Tools", {
  PUI_CombatQuality = "Combat Quality",
  PUI_HunterTools = "Hunter Tools",
  PUI_MovementWarning = "Movement Warnings",
  PUI_RaidUtility = "Group Utility",
  PUI_WeaponWarnings = "Weapon Buff Warnings",
  PUI_ConsumableReminder = "Consumable Reminders",
}, 6)
