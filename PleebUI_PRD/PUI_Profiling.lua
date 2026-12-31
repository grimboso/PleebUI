local addonName = ...
local pleebug = LibStub("LibPleebug-1")
pleebug:RegisterAddon(addonName, "Resource Display", {
  PUI_PRD = "Resource Display Core",
  PUI_PRD_Primary = "Primary Bars",
  PUI_PRD_Secondary_Registry = "Resource Definitions",
  PUI_PRD_Secondary_Drawing = "Resource Drawing",
  PUI_PRD_Secondary = "Secondary Resource Bars",
  PUI_PRD_Secondary_Resources = "Class Resources",
  PUI_PRD_Secondary_AuraStacks = "Aura Stacks",
  PUI_PRD_DB = "Settings Data",
  PUI_PRD_Preview = "Previews",
  PUI_PRD_Config = "Settings",
}, 4)
