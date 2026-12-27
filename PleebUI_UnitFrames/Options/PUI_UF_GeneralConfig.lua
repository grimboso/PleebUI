-- Purpose: UnitFrames options, AceConfig builders, and grouped config mutation helpers.
local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local Addon    = ns.Addon
local OptionsUtil = ns.OptionsUtil
local UF       = ns.UnitFrames
local CastBar  = ns.Modules.CastBar
local P = ns.Pleebug:DropIn({})
local InlineGroup = OptionsUtil.InlineGroup
local Config = ns.UFConfig
local MOUSEOVER_HIGHLIGHT_MODE_VALUES = Config.MOUSEOVER_HIGHLIGHT_MODE_VALUES
local UFCB_BlockCombat = Config.BlockCombat
local UFCB_RefreshUFTextures = Config.RefreshUFTextures
local UFCB_RefreshUFMouseover = Config.RefreshUFMouseover
local UFCB_RefreshUFHealthPrediction = Config.RefreshUFHealthPrediction
local UFCB_RefreshUFTargetHighlight = Config.RefreshUFTargetHighlight
local UFCB_RefreshUFAuras = Config.RefreshUFAuras
local UFCB_RefreshUFText = Config.RefreshUFText
local CB_RefreshUnit = Config.CB_RefreshUnit
local UFCB_AreAllPortraitsEnabled = Config.AreAllPortraitsEnabled
local UFCB_SetAllPortraitsEnabled = Config.SetAllPortraitsEnabled
local UFCB_RefreshAllPortraits = Config.RefreshAllPortraits
local UFCB_BuildFixedGroup = Config.BuildFixedGroup
local UFCB_NewUnitBuilder = Config.NewUnitBuilder
local UFCB_BuildGlobalFontToggle = Config.BuildGlobalFontToggle
local UFCB_BuildFontSelect = Config.BuildFontSelect
local UFCB_BuildOutlineSelect = Config.BuildOutlineSelect
local UFCB_BuildTextureSelect = Config.BuildTextureSelect
local TEXT_KEYS = Config.TEXT_KEYS
local UFCB_BuildTextPlacementArgs = Config.BuildTextPlacementArgs
local UFCB_BuildTextModeSelect = Config.BuildTextModeSelect
local UFCB_BuildArenaPartyToggle = Config.BuildArenaPartyToggle

local function UFCB_BuildMouseoverHighlightArgs()
  local options = UFCB_NewUnitBuilder(UF.db.profile, nil, UFCB_RefreshUFMouseover)

  local function IsHighlightOff(ufDB)
    return ufDB.enableMouseoverHighlight == false
  end

  return {
    enabled = options:Toggle("enableMouseoverHighlight", {
      name = "Show highlight",
      desc = "Adds a visual highlight to the full unit frame while your mouse is over it. This does not control aura icon tooltips.",
      order = 12, default = true,
    }),
    style = options:Select("mouseoverHighlightMode", {
      name = "Style",
      desc = "Choose how the frame highlight looks while the mouse is over a unit frame.",
      order = 13, values = MOUSEOVER_HIGHLIGHT_MODE_VALUES, disabled = IsHighlightOff,
    }),
    opacity = options:Range("mouseoverHighlightStrength", {
      name = "Opacity",
      desc = "Controls the opacity of the mouseover frame highlight.",
      order = 14, min = 0, max = 1, step = 0.01, disabled = IsHighlightOff,
    }),
    thickness = options:Range("mouseoverHighlightBorderSize", {
      name = "Border thickness",
      desc = "Controls the border thickness of the unit mouseover frame highlight.",
      order = 15, min = 0, max = 12, disabled = IsHighlightOff,
    }),
  }
end

local function UFCB_BuildRangeGroup(options, name, order)
  return UFCB_BuildFixedGroup(name, order, {
    outOfRangeAlpha = options:Range("outOfRangeAlpha", {
      name = "Out-of-range opacity", order = 1, min = 0, max = 1, step = 0.05, isPercent = true, refresh = "range",
    }),
  })
end

local function UFCB_ConfirmUnitFramesEnabled(_, enabled)
  if UFCB_BlockCombat() then
    ns.OptionsLifecycle.RefreshModel({ "unitframes" })
    return
  end

  enabled = enabled == true

  if UF:GetQuickSetupValue("enabled") == enabled then
    return
  end

  Addon:PUI_ConfirmAction({
    title = "Reload required",
    text = "Changing PleebUI unit frames requires reloading the UI.",
    yesText = "Apply + Reload",
    reloadUI = true,
    onYes = function()
      UF:SetQuickSetupValue("enabled", enabled)
    end,
    onNo = function()
      ns.OptionsLifecycle.RefreshModel({ "unitframes" })
    end,
  })
end

local function UFCB_BuildGeneralLayoutArgs()
  local ufDB = UF.db.profile
  local options = UFCB_NewUnitBuilder(ufDB)
  local colors = UFCB_NewUnitBuilder(ufDB.colors)
  local prediction = UFCB_NewUnitBuilder(ufDB.healthPrediction, nil, UFCB_RefreshUFHealthPrediction)
  local media = UFCB_NewUnitBuilder(ufDB.media, nil, UFCB_RefreshUFTextures)

  local function PredictionToggle(key, name)
    return prediction:Toggle(key, { name = name, order = 1, default = true })
  end

  local function PredictionColor(key, name, order, enabledKey)
    return colors:Color(key, {
      name = name, order = order, refresh = UFCB_RefreshUFHealthPrediction,
      disabled = function() return ufDB.healthPrediction[enabledKey] == false end,
    })
  end

  return {
    addon = Addon:GetChildAddonControl("PleebUI_UnitFrames"),
    enableAuras = UFCB_NewUnitBuilder(ufDB.auras):Toggle("enabled", {
      name = "Enable auras (buffs/debuffs)", order = 1, default = true, refresh = UFCB_RefreshUFAuras,
    }),
    enableAllUF = {
      type = "toggle",
      name = "Enable all unit frames",
      order = 3,
      get = function() return UF:GetQuickSetupValue("enabled") end,
      set = UFCB_ConfirmUnitFramesEnabled,
    },
    usePartyFramesInArena = UFCB_BuildArenaPartyToggle(4),
    enableAllCastBars = UFCB_NewUnitBuilder(CastBar.db.profile):Toggle("enabled", {
      name = "Enable all cast bars", order = 4, default = true,
      refresh = function()
        CastBar:RefreshPlayerSpellcastEvents()
        CB_RefreshUnit()
      end,
    }),
    enableNumericPowerText = UFCB_NewUnitBuilder(ufDB.powerText):Toggle("enabled", {
      name = "Enable numeric power text (where used)", order = 5, default = true, refresh = UFCB_RefreshUFText,
    }),
    smoothBars = options:Toggle("smoothBars", {
      name = "Smooth bars",
      desc = "Health and power bars slide to their new value instead of jumping.",
      order = 12, refresh = ns.UFStyle.RefreshBarSmoothing,
    }),
    portraitsEnabled = options:Toggle("portrait", {
      name = "Show portraits on supported frames",
      desc = "Show portraits on Player, Target, Focus, Boss, and Party frames. Each frame can still be changed individually in its Portrait settings.",
      order = 10,
      read = UFCB_AreAllPortraitsEnabled,
      write = UFCB_SetAllPortraitsEnabled,
      refresh = UFCB_RefreshAllPortraits,
    }),
    enableUnitMouseoverTooltips = options:Toggle("enableMouseoverTooltips", {
      name = "Enable unit mouseover tooltips",
      desc = "Shows the regular Blizzard unit tooltip when your mouse is over a PleebUI frame. This is the frame tooltip, not the aura icon tooltip.",
      order = 11, default = true, refresh = UFCB_RefreshUFMouseover,
    }),

    borderThickness = options:Range("borderEdgeSize", {
      name = "Border thickness", order = 1, min = 0, max = 6, refresh = "appearance",
    }),
    borderPlacement = options:Select("borderPlacement", {
      name = "Border placement", order = 2, refresh = "appearance",
      values = {
        inside = "Inside frame (shrinks bars)",
        outside = "Outside frame (does not cover bars)",
      },
    }),
    useReactionForNPC = colors:Toggle("useReactionForNPC", {
      name = "Use reaction color for NPCs", order = 4, default = true, refresh = "appearance",
    }),
    classColoredNames = colors:Toggle("useClassForNames", { name = "Class colored names", order = 4.5, refresh = "text" }),
    nameTextColor = colors:Color("nameText", { name = "Name text", order = 5, hasAlpha = false, refresh = "appearance" }),
    deadTextColor = colors:Color("deadText", { name = "Dead / ghost text", order = 6, hasAlpha = false, refresh = "appearance" }),
    healthMissingColor = colors:Color("healthMissing", { name = "Missing Health", order = 7, refresh = "appearance" }),
    incomingHeals = InlineGroup("Incoming heals", 7.5, {
      enabled = PredictionToggle("incomingHeals", "Show incoming heals"),
      playerColor = PredictionColor("healthIncomingPlayer", "My incoming heals", 2, "incomingHeals"),
      otherColor = PredictionColor("healthIncomingOther", "Other incoming heals", 3, "incomingHeals"),
    }),
    damageAbsorbs = InlineGroup("Shields and absorbs", 8, {
      enabled = PredictionToggle("damageAbsorbs", "Show shields and absorbs"),
      color = PredictionColor("healthAbsorb", "Shield absorb", 2, "damageAbsorbs"),
    }),
    healAbsorbs = InlineGroup("Heal absorbs", 9, {
      enabled = PredictionToggle("healAbsorbs", "Show heal absorbs"),
      color = PredictionColor("healthHealAbsorb", "Heal absorb", 2, "healAbsorbs"),
    }),

    textures = InlineGroup("Textures", 1, {
      healthTexture = UFCB_BuildTextureSelect(media, "healthTexture", {
        name = "Health bar texture", order = 1,
      }),
      powerTexture = UFCB_BuildTextureSelect(media, "powerTexture", {
        name = "Power bar texture", order = 2,
      }),
      absorbTexture = UFCB_BuildTextureSelect(media, "absorbTexture", {
        name = "Absorb texture", order = 3,
        read = function(textures) return textures.absorbTexture or textures.healthTexture end,
      }),
    }),
    range = UFCB_BuildRangeGroup(UFCB_NewUnitBuilder(ufDB.range), "Range", 2),
  }
end

local function UFCB_BuildGeneralTextArgs()
  local shared = UF.db.profile.text
  local options = UFCB_NewUnitBuilder(shared, nil, UFCB_RefreshUFText)

  local groups = {
    shared = ns.OptionsSchema.BuildTextGroup("Shared typography", 5, {
      useGlobalFont = UFCB_BuildGlobalFontToggle(options, "font", "useGlobalFont", {}),
      defaultFont = UFCB_BuildFontSelect(options, "font", "useGlobalFont", { name = "Font", order = 2 }),
      outline = UFCB_BuildOutlineSelect(options, "outline", {}),
      fontSlug = options:Toggle("fontSlug", {
        name = "SLUG rendering",
        desc = "Use SLUG rendering for name, health, and power text on all unit frames, including party and raid. Applies to the Outline style; thick and shadow outlines keep their existing rendering.",
        order = 2.5,
      }),
      shortenValues = options:Toggle("shortenValues", {
        name = "Shorten values",
        order = 4,
        desc = "Shortens health and resource numbers with Blizzard-style abbreviations. Example: 12345 becomes 12.3k, and 1234567 becomes 1.2m. Percent-only modes are unchanged.",
      }),
    }),
  }

  local name = UFCB_BuildTextPlacementArgs(options, TEXT_KEYS.name)
  name.useNSRTNicknames = options:Toggle("useNSRTNicknames", {
    name = "Enable nicknames",
    order = 3,
    desc = "Uses NorthernSky nicknames for PleebUI unit frame, party frame, and raid frame names when available.",
    refresh = ns.UFTags.RefreshNicknames,
  })
  groups.name = ns.OptionsSchema.BuildTextGroup("Name", 10, name)

  groups.health = ns.OptionsSchema.BuildTextGroup("Health", 20, UFCB_BuildTextPlacementArgs(options, TEXT_KEYS.health))

  local power = UFCB_BuildTextPlacementArgs(options, TEXT_KEYS.power)
  power.mode = UFCB_BuildTextModeSelect(options, "powerMode")
  groups.power = ns.OptionsSchema.BuildTextGroup("Power", 30, power)

  return groups
end

local function UFCB_BuildGeneralIndicatorArgs()
  local highlight = UFCB_BuildMouseoverHighlightArgs()
  highlight.enabled.name = "Show mouseover highlight"
  highlight.style.name = "Mouseover style"
  highlight.opacity.name = "Mouseover opacity"
  highlight.thickness.name = "Mouseover border thickness"

  return {
    highlights = UFCB_BuildFixedGroup("Frame highlights", 10, {
      enabled = highlight.enabled,
      style = highlight.style,
      opacity = highlight.opacity,
      mouseoverThickness = highlight.thickness,
      targetThickness = UFCB_NewUnitBuilder(UF.db.profile):Range("targetHighlightBorderSize", {
        name = "Target border thickness",
        desc = "Controls the border thickness of the party and raid target highlight.",
        order = 16, min = 0, max = 12, refresh = UFCB_RefreshUFTargetHighlight,
      }),
    }),
  }
end

local function UFCB_BuildTestModeToggle(controlKey, name, order)
  return {
    type = "toggle",
    name = name,
    order = order,
    get = function()
      return ns.TestMode:IsActive() and ns.TestMode:GetValue(controlKey) == true
    end,
    set = function(_, value)
      if UFCB_BlockCombat() then return end

      ns.TestMode:SetParticipantEnabled("unitframes", true)
      ns.TestMode:SetValue(controlKey, value == true, "unit-frame-options")
      if value == true and not ns.TestMode:IsActive() then
        Addon:SetEditMode(true)
      end
    end,
  }
end
UFCB_BuildGeneralIndicatorArgs = P:Def("UFCB_BuildGeneralIndicatorArgs", UFCB_BuildGeneralIndicatorArgs)
UFCB_BuildGeneralLayoutArgs = P:Def("UFCB_BuildGeneralLayoutArgs", UFCB_BuildGeneralLayoutArgs)
UFCB_BuildGeneralTextArgs = P:Def("UFCB_BuildGeneralTextArgs", UFCB_BuildGeneralTextArgs)
UFCB_BuildMouseoverHighlightArgs = P:Def("UFCB_BuildMouseoverHighlightArgs", UFCB_BuildMouseoverHighlightArgs)
UFCB_BuildRangeGroup = P:Def("UFCB_BuildRangeGroup", UFCB_BuildRangeGroup)
UFCB_BuildTestModeToggle = P:Def("UFCB_BuildTestModeToggle", UFCB_BuildTestModeToggle)
UFCB_ConfirmUnitFramesEnabled = P:Def("UFCB_ConfirmUnitFramesEnabled", UFCB_ConfirmUnitFramesEnabled)

Config.BuildMouseoverHighlightArgs = UFCB_BuildMouseoverHighlightArgs
Config.BuildRangeGroup = UFCB_BuildRangeGroup
Config.BuildGeneralLayoutArgs = UFCB_BuildGeneralLayoutArgs
Config.BuildGeneralTextArgs = UFCB_BuildGeneralTextArgs
Config.BuildGeneralIndicatorArgs = UFCB_BuildGeneralIndicatorArgs
Config.BuildTestModeToggle = UFCB_BuildTestModeToggle
