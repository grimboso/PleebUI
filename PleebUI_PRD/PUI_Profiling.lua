local addonName = ...
local pleebug = LibStub("LibPleebug-1")
pleebug:RegisterAddon(addonName, "Resource Display", {
  PUI_PRD = "Resource Display Core",
  PUI_PRD_Primary = "Primary Bars",
  PUI_PRD_Secondary_Registry = "Resource Definitions",
  PUI_PRD_Secondary_Drawing = "Resource Drawing",
  PUI_PRD_Secondary = "Secondary Resource Frames",
  PUI_PRD_Secondary_Power = "Class Power",
  PUI_PRD_Secondary_AuraStacks = "Aura Stacks",
  PUI_PRD_Secondary_SpellCount = "Spell Counts",
  PUI_PRD_Secondary_Stagger = "Stagger",
  PUI_PRD_Secondary_Runes = "Runes",
  PUI_PRD_Secondary_Essence = "Essence",
  PUI_PRD_Secondary_Core = "Resource Events and Updates",
  PUI_PRD_DB = "Settings Data",
  PUI_PRD_Preview = "Previews",
  PUI_PRD_ConfigShared = "Shared Settings",
  PUI_PRD_PrimaryConfig = "Health and Primary Settings",
  PUI_PRD_SecondaryConfig = "Class Resource Settings",
  PUI_PRD_Config = "Settings",
}, 4)
