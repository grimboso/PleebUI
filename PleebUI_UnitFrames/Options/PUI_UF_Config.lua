-- Purpose: UnitFrames options, AceConfig builders, and grouped config mutation helpers.
local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local Addon    = ns.Addon
local OptionsUtil = ns.OptionsUtil
local UF       = ns.UnitFrames
local P = ns.Pleebug:DropIn({})
local InlineGroup = OptionsUtil.InlineGroup
local Config = ns.UFConfig
local TEXT_ANCHOR_VALUES = Config.TEXT_ANCHOR_VALUES
local PORTRAIT_STYLE_VALUES = Config.PORTRAIT_STYLE_VALUES
local PORTRAIT_SIDE_VALUES = Config.PORTRAIT_SIDE_VALUES
local PORTRAIT_UNIT_KEYS = Config.PORTRAIT_UNIT_KEYS
local UFCB_GetGroupedModule = Config.GetGroupedModule
local UFCB_BuildFixedGroup = Config.BuildFixedGroup
local UFCB_NewUnitBuilder = Config.NewUnitBuilder
local UFCB_NewGroupedBuilder = Config.NewGroupedBuilder
local UFCB_BuildMouseoverHighlightArgs = Config.BuildMouseoverHighlightArgs
local UFCB_BuildGeneralLayoutArgs = Config.BuildGeneralLayoutArgs
local UFCB_BuildGeneralTextArgs = Config.BuildGeneralTextArgs
local UFCB_BuildGeneralIndicatorArgs = Config.BuildGeneralIndicatorArgs
local UFCB_BuildUnitLayoutArgs = Config.BuildUnitLayoutArgs
local UFCB_BuildUnitTextArgs = Config.BuildUnitTextArgs
local UFCB_BuildUnitAurasArgs = Config.BuildUnitAurasArgs
local RESIZE_REFRESH = Config.RESIZE_REFRESH
local UFCB_BuildGroupedLayoutArgs = Config.BuildGroupedLayoutArgs
local UFCB_BuildGroupedIndicatorArgs = Config.BuildGroupedIndicatorArgs
local UFCB_BuildGroupedTextArgs = Config.BuildGroupedTextArgs
local UFCB_BuildGroupedDispelArgs = Config.BuildGroupedDispelArgs
local UFCB_BuildGroupedAuraArgs = Config.BuildGroupedAuraArgs
local UFCB_BuildCastbarArgs = Config.BuildCastbarArgs

local function UFCB_BuildTreeGroupLeaf(name, order, args, childGroups)
  local function LockControls(controls, inheritedDisabled)
    for _, option in pairs(controls) do
      local disabled = option.disabled
      if disabled == nil then disabled = inheritedDisabled end
      if option.type == "group" then
        LockControls(option.args, disabled)
      elseif option.type ~= "description" and option.type ~= "header" then
        option.disabled = function(info)
          if InCombatLockdown() then return true end
          if type(disabled) == "function" then return disabled(info) end
          return disabled == true
        end
      end
    end
  end
  LockControls(args)
  args.combatNotice = {
    type = "description",
    name = "Unit frame and cast-bar settings cannot be changed in combat.",
    order = -10,
    hidden = function()
      return not InCombatLockdown()
    end,
  }

  local leaf = {
    type = "group",
    name = name,
    order = order,
    args = args,
  }

  if childGroups then
    leaf.childGroups = childGroups
  end

  return leaf
end

local function UFCB_BuildTreeArgsFromSpecs(specs)
  local args = {}

  for _, spec in ipairs(specs) do
    args[spec.key] = UFCB_BuildTreeGroupLeaf(spec.name, spec.order, spec.args, spec.childGroups)
  end

  return args
end

local function UFCB_BuildPortraitArgs(options)
  local function IsOff(portrait)
    return portrait.enabled ~= true
  end

  return {
    enabled = options:Toggle("enabled", { name = "Show portrait", order = 1 }),
    style = options:Select("style", { name = "Portrait style", order = 2, values = PORTRAIT_STYLE_VALUES, disabled = IsOff }),
    side = options:Select("side", { name = "Portrait side", order = 3, values = PORTRAIT_SIDE_VALUES, disabled = IsOff }),
    zoom = options:Range("zoom", {
      name = "Portrait zoom", order = 4, min = 0, max = 100, disabled = IsOff,
      read = function(portrait) return portrait.zoom * 100 end,
      write = function(portrait, value) portrait.zoom = value / 100 end,
    }),
  }
end

local function UFCB_BuildLeafSpecs(layout, name, health, power, indicators)
  return {
    { key = "layout", name = "Layout and appearance", order = 1, args = layout },
    { key = "text", name = "Text", order = 4, args = {
      name = ns.OptionsSchema.BuildTextGroup("Name", 10, name),
      health = ns.OptionsSchema.BuildTextGroup("Health", 20, health),
      power = ns.OptionsSchema.BuildTextGroup("Power", 30, power),
    } },
    { key = "indicators", name = "Indicators", order = 5, args = indicators },
  }
end

local function UFCB_BuildUnitIndicatorArgs(unitKey)
  local options = UFCB_NewUnitBuilder(UF:GetConfigUnit(unitKey), unitKey, "indicators")
  local highlight = UFCB_BuildMouseoverHighlightArgs()
  highlight.description = { type = "description", name = "These settings apply to all unit frames, including party and raid.", order = 0 }

  local args = { sharedMouseover = UFCB_BuildFixedGroup("Shared mouseover highlight", 20, highlight) }

  if unitKey == "player" then
    args.status = InlineGroup("Status", 10, {
      showRestingIndicator = options:Toggle("showRestingIndicator", { name = "Show rested indicator", order = 8, default = true }),
      showPvPIndicator = options:Toggle("showPvPIndicator", { name = "Show faction / PvP indicator", order = 9, default = true }),
      showCombatIndicator = options:Toggle("showCombatIndicator", { name = "Show combat indicator", order = 10, default = true }),
    })
  elseif unitKey == "target" then
    args.classification = UFCB_BuildFixedGroup("Elite and rare", 10, {
      enabled = options:Toggle("showClassification", { name = "Elite/Rare indicator", order = 10, refresh = "text" }),
      inInstances = options:Toggle("classificationInInstances", {
        name = "Show in instances", order = 20, refresh = "text",
        disabled = function(cfg) return cfg.showClassification ~= true end,
      }),
    })
    if ns.Client.IsForever and ns.UFTargetComboPoints.supported then
      args.comboPoints = UFCB_BuildFixedGroup("Combo points", 20, {
        enabled = options:Toggle("showComboPoints", { name = "Show combo points", order = 10 }),
      })
    end
  end

  return args
end

local function UFCB_BuildUnitLeafSpecs(unitKey, hasCastbar)
  local specs = UFCB_BuildLeafSpecs(UFCB_BuildUnitLayoutArgs(unitKey),
    UFCB_BuildUnitTextArgs(unitKey, "name"), UFCB_BuildUnitTextArgs(unitKey, "health"),
    UFCB_BuildUnitTextArgs(unitKey, "power"), UFCB_BuildUnitIndicatorArgs(unitKey))
  specs[#specs + 1] = { key = "auras", name = "Auras", order = 6, childGroups = "tab", args = UFCB_BuildUnitAurasArgs(unitKey) }
  if tContains(PORTRAIT_UNIT_KEYS, unitKey) then
    local portrait = UFCB_NewUnitBuilder(UF:GetConfigUnit(unitKey).portrait, unitKey, "resize")
    specs[#specs + 1] = { key = "portrait", name = "Portrait", order = 7, args = UFCB_BuildPortraitArgs(portrait) }
  end
  if hasCastbar then
    local castbar, instantCast, empower = UFCB_BuildCastbarArgs(unitKey)
    specs[#specs + 1] = { key = "castbar", name = "Cast bar", order = 8, args = castbar }
    if instantCast then
      specs[#specs + 1] = { key = "instantCast", name = "Instant cast bar", order = 8.1, args = instantCast }
    end
    if empower then
      specs[#specs + 1] = { key = "empower", name = "Empower cast bar", order = 8.2, args = empower }
    end
  end
  return specs
end

local function UFCB_BuildPartyPetsArgs()
  local options = UFCB_NewGroupedBuilder("party", { layout = true }, "partyPets")

  return {
    behavior = InlineGroup("Behaviour", 1, {
      enabled = options:Toggle("enabled", {
        name = "Enable party pets", desc = "Show or hide the party pet frames.", order = 1,
        refresh = { visibility = true, resize = true },
      }),
      trackAuras = options:Toggle("trackAuras", {
        name = "Track auras on party pets",
        desc = "Disabled by default. When off, party pet auras and party pet aura event listeners stay off.",
        order = 2, refresh = { auras = true },
        write = function(pets, value)
          pets.trackAuras = value
          UFCB_GetGroupedModule("party"):RegisterAuraUnitEvents()
        end,
      }),
    }),
    anchor = InlineGroup("Anchoring", 2, {
      anchorPoint = options:Select("anchorPoint", { name = "Anchor point", order = 1, values = TEXT_ANCHOR_VALUES }),
      relativePoint = options:Select("relativePoint", { name = "Attach to point", order = 2, values = TEXT_ANCHOR_VALUES }),
    }),
    size = InlineGroup("Size", 3, {
      width = options:Range("width", { name = "Width", order = 1, min = 40, max = 240, refresh = RESIZE_REFRESH }),
      height = options:Range("height", { name = "Height", order = 2, min = 8, max = 40, refresh = RESIZE_REFRESH }),
    }),
  }
end

local function UFCB_BuildGroupedLeafSpecs(kind)
  local specs = UFCB_BuildLeafSpecs(UFCB_BuildGroupedLayoutArgs(kind),
    UFCB_BuildGroupedTextArgs(kind, "name"), UFCB_BuildGroupedTextArgs(kind, "health"),
    UFCB_BuildGroupedTextArgs(kind, "power"), UFCB_BuildGroupedIndicatorArgs(kind))
  specs[#specs + 1] = { key = "auras", name = "Auras", order = 6, childGroups = "tab", args = UFCB_BuildGroupedAuraArgs(kind) }
  specs[#specs + 1] = { key = "dispels", name = "Dispels", order = 7, args = UFCB_BuildGroupedDispelArgs(kind) }

  if kind == "party" then
    specs[#specs + 1] = {
      key = "portrait",
      name = "Portrait",
      order = 8,
      args = UFCB_BuildPortraitArgs(UFCB_NewGroupedBuilder("party", RESIZE_REFRESH, "portrait")),
    }
    specs[#specs + 1] = {
      key = "partypets",
      name = "Party Pets",
      order = 9,
      args = UFCB_BuildPartyPetsArgs(),
    }
  end

  return specs
end

local function UFCB_BuildGeneralLeafSpecs()
  return {
    { key = "appearance", name = "Layout and appearance", order = 1, args = UFCB_BuildGeneralLayoutArgs() },
    { key = "textfonts", name = "Text", order = 4, args = UFCB_BuildGeneralTextArgs() },
    { key = "indicators", name = "Indicators", order = 5, args = UFCB_BuildGeneralIndicatorArgs() },
  }
end

-- One tab for each frame. child is a second frame shown inside the tab.
local UNIT_TABS = {
  { key = "player", name = "Player", order = 2, child = { key = "pet", name = "Pet", order = 8, hasCastbar = true } },
  { key = "target", name = "Target", order = 3, child = { key = "targettarget", name = "Target of Target", order = 9 } },
  { key = "focus", name = "Focus", order = 6, child = { key = "focustarget", name = "Focus Target", order = 9 } },
  { key = "boss", name = "Boss Frames", order = 7 },
}

local function UFCB_BuildUnitTabArgs(tab)
  local args = UFCB_BuildTreeArgsFromSpecs(UFCB_BuildUnitLeafSpecs(tab.key, true))
  local child = tab.child
  if child then
    local childArgs = UFCB_BuildTreeArgsFromSpecs(UFCB_BuildUnitLeafSpecs(child.key, child.hasCastbar))
    args[child.key] = UFCB_BuildTreeGroupLeaf(child.name, child.order, childArgs, "tree")
  end
  return args
end

Addon:RegisterOptionsSection("unitframes", function()
  local provider = {}

  function provider:GetOptions()
    local activePath = ns._PUIActiveOptionsPath
    local activeTab = activePath and activePath[1] == "unitframes" and activePath[2] or nil
    local tabs = {}

    -- Only the open tab gets its options. Without an open tab, every tab gets them.
    local function AddTab(key, name, order, BuildArgs)
      tabs[key] = {
        type = "group",
        name = name,
        order = order,
        childGroups = "tree",
        args = (activeTab == nil or activeTab == key) and BuildArgs() or {},
      }
    end

    AddTab("general", "General settings", 1, function()
      return UFCB_BuildTreeArgsFromSpecs(UFCB_BuildGeneralLeafSpecs())
    end)
    for _, tab in ipairs(UNIT_TABS) do
      AddTab(tab.key, tab.name, tab.order, function()
        return UFCB_BuildUnitTabArgs(tab)
      end)
    end
    AddTab("party", "Party", 4, function()
      return UFCB_BuildTreeArgsFromSpecs(UFCB_BuildGroupedLeafSpecs("party"))
    end)
    AddTab("raid", "Raid", 5, function()
      return UFCB_BuildTreeArgsFromSpecs(UFCB_BuildGroupedLeafSpecs("raid"))
    end)

    return {
      type = "group",
      name = "Unit Frames",
      childGroups = "tab",
      args = tabs,
    }
  end

  return provider
end, 20, "Unit Frames", nil, {
  navDescription = "Frames, auras, text, and layout.",
  pageTitle = "Unit Frames",
  pageDescription = "Configure frame families, shared visuals, aura behavior, text, and previews.",
  pageHelp = "Set the global frame language first, then tune each family.",
  page = {
    previewWidth = 360,
    previewHeight = 248,
    previewAlwaysShown = true,
    previewPathMatches = ns.UFPreview.IsUnitFramesOptionsPath,
    onOptionsPathChanged = ns.UFPreview.HandleUnitFrameOptionsPathChanged,
    buildPreview = ns.UFPreview.BuildUnitFramePreview,
  },

})

ns.Registry.Options.unitframes.dynamicOptions = true
UFCB_BuildTreeGroupLeaf = P:Def("UFCB_BuildTreeGroupLeaf", UFCB_BuildTreeGroupLeaf)
UFCB_BuildTreeArgsFromSpecs = P:Def("UFCB_BuildTreeArgsFromSpecs", UFCB_BuildTreeArgsFromSpecs)
UFCB_BuildPartyPetsArgs = P:Def("UFCB_BuildPartyPetsArgs", UFCB_BuildPartyPetsArgs)
UFCB_BuildGeneralLeafSpecs = P:Def("UFCB_BuildGeneralLeafSpecs", UFCB_BuildGeneralLeafSpecs)
UFCB_BuildGroupedLeafSpecs = P:Def("UFCB_BuildGroupedLeafSpecs", UFCB_BuildGroupedLeafSpecs)
UFCB_BuildLeafSpecs = P:Def("UFCB_BuildLeafSpecs", UFCB_BuildLeafSpecs)
UFCB_BuildPortraitArgs = P:Def("UFCB_BuildPortraitArgs", UFCB_BuildPortraitArgs)
UFCB_BuildUnitIndicatorArgs = P:Def("UFCB_BuildUnitIndicatorArgs", UFCB_BuildUnitIndicatorArgs)
UFCB_BuildUnitLeafSpecs = P:Def("UFCB_BuildUnitLeafSpecs", UFCB_BuildUnitLeafSpecs)
UFCB_BuildUnitTabArgs = P:Def("UFCB_BuildUnitTabArgs", UFCB_BuildUnitTabArgs)
