local addonName = ...
local pleebug = LibStub("LibPleebug-1")
pleebug:RegisterAddon(addonName, "Damage Meters", {
  PUI_DamageMeters = "Meter Runtime",
  PUI_DamageMeterThreat = "Threat",
}, 7)
