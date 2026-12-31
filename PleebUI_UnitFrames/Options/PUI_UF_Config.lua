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
local UFCB_BuildFixedGroup = OptionsUtil.FixedGroup
local UFCB_NewUnitBuilder = Config.NewUnitBuilder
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
      order = 12,
    }),
    style = options:Select("mouseoverHighlightMode", {
      name = "Style",
      desc = "Choose how the frame highlight looks while the mouse is over a unit frame.",
      order = 13, values = MOUSEOVER_HIGHLIGHT_MODE_VALUES, disabled = IsHighlightOff,
    }),
    opacity = options:Opacity("mouseoverHighlightStrength", {
      name = "Opacity",
      desc = "Controls the opacity of the mouseover frame highlight.",
      order = 14, step = 0.01, disabled = IsHighlightOff,
    }),
    thickness = options:BorderSize("mouseoverHighlightBorderSize", {
      desc = "Controls the border thickness of the unit mouseover frame highlight.",
      order = 15, disabled = IsHighlightOff,
    }),
  }
end

local function UFCB_BuildRangeGroup(options, name, order)
  return UFCB_BuildFixedGroup(name, order, {
    outOfRangeAlpha = options:Opacity("outOfRangeAlpha", {
      name = "Out-of-range opacity", order = 1, refresh = "range",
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
    return prediction:Toggle(key, {
      name = name, order = 1,
      desc = "For all unit frames. Each frame also has its own toggle under Layout and appearance.",
    })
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
      name = "Enable auras", order = 1, refresh = UFCB_RefreshUFAuras,
    }),
    enableAllUF = OptionsUtil.CustomRows:Toggle("enableAllUF", {
      name = "Enable all unit frames",
      order = 3,
      read = function() return UF:GetQuickSetupValue("enabled") end,
      write = UFCB_ConfirmUnitFramesEnabled,
    }),
    usePartyFramesInArena = UFCB_BuildArenaPartyToggle(4),
    enableAllCastBars = UFCB_NewUnitBuilder(CastBar.db.profile):Toggle("enabled", {
      name = "Enable all cast bars", order = 4,
      refresh = function()
        CastBar:RefreshPlayerSpellcastEvents()
        CB_RefreshUnit()
      end,
    }),
    enableNumericPowerText = UFCB_NewUnitBuilder(ufDB.powerText):Toggle("enabled", {
      name = "Enable numeric power text (where used)", order = 5, refresh = UFCB_RefreshUFText,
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
      name = "Show unit tooltips",
      desc = "Shows the regular Blizzard unit tooltip when your mouse is over a PleebUI frame. This is the frame tooltip, not the aura icon tooltip.",
      order = 11, refresh = UFCB_RefreshUFMouseover,
    }),

    borderThickness = options:BorderSize("borderEdgeSize", {
      order = 1, max = 6, refresh = "appearance",
    }),
    borderPlacement = options:Select("borderPlacement", {
      name = "Border placement", order = 2, refresh = "appearance",
      values = {
        inside = "Inside frame (shrinks bars)",
        outside = "Outside frame (does not cover bars)",
      },
    }),
    useReactionForNPC = colors:Toggle("useReactionForNPC", {
      name = "Use reaction color for NPCs", order = 4, refresh = "appearance",
    }),
    classColoredNames = colors:Toggle("useClassForNames", { name = "Class colored names", order = 4.5, refresh = "text" }),
    nameTextColor = colors:Color("nameText", { name = "Name text", order = 5, hasAlpha = false, refresh = "appearance" }),
    deadTextColor = colors:Color("deadText", { name = "Dead / ghost text", order = 6, hasAlpha = false, refresh = "appearance" }),
    healthMissingColor = colors:Color("healthMissing", { name = "Missing Health", order = 7, refresh = "appearance" }),
    incomingHeals = InlineGroup("Incoming heals", 7.5, {
      enabled = PredictionToggle("incomingHeals", "Show incoming heals"),
      color = PredictionColor("healthIncomingPlayer", "Incoming heals", 2, "incomingHeals"),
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

  local font = options:FontRows({ font = "font", global = "useGlobalFont", outline = "outline" }, {})

  local groups = {
    shared = ns.OptionsSchema.BuildTextGroup("Shared typography", 5, {
      useGlobalFont = font.useGlobalFont,
      defaultFont = font.font,
      outline = font.outline,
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
      targetThickness = UFCB_NewUnitBuilder(UF.db.profile):BorderSize("targetHighlightBorderSize", {
        name = "Target border thickness",
        desc = "Controls the border thickness of the party and raid target highlight.",
        order = 16, refresh = UFCB_RefreshUFTargetHighlight,
      }),
    }),
  }
end

local function UFCB_BuildTestModeToggle(controlKey, name, order)
  return OptionsUtil.CustomRows:Toggle(controlKey, {
    name = name,
    order = order,
    read = function()
      return ns.TestMode:IsActive() and ns.TestMode:GetValue(controlKey) == true
    end,
    write = function(_, value)
      if UFCB_BlockCombat() then return end

      ns.TestMode:SetParticipantEnabled("unitframes", true)
      ns.TestMode:SetValue(controlKey, value, "unit-frame-options")
      if value and not ns.TestMode:IsActive() then
        Addon:SetEditMode(true)
      end
    end,
  })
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

P = ns.Pleebug:DropIn({})
local TEXT_MODE_VALUES = Config.TEXT_MODE_VALUES
local TEXT_ANCHOR_VALUES = Config.TEXT_ANCHOR_VALUES
local UFCB_BuildHealthOverlayToggles = Config.BuildHealthOverlayToggles
local UFCB_BuildNameFormatOption = Config.BuildNameFormatOption
local UFCB_GetTextModeChoice = Config.GetTextModeChoice

local function UFCB_BuildUnitLayoutArgs(unitKey)
  local cfg = UF:ResolveUnitConfig(unitKey)
  local ufDB = UF.db.profile

  cfg.media = cfg.media or {}

  local media = cfg.media
  local globalMedia = ufDB.media
  local unitDefaults = UF:GetDefaultUnitConfig(unitKey)
  local options = UFCB_NewUnitBuilder(cfg, unitKey, "resize")
  local textures = UFCB_NewUnitBuilder(media, nil, UFCB_RefreshUFTextures)
  local resetScope = "Restore frame size and texture settings to defaults."
  if unitKey == "player" then
    resetScope = "Restore frame size, texture settings, and resting, PvP and combat indicators to defaults."
  elseif unitKey == "boss" then
    resetScope = "Restore frame size, texture settings, growth direction and spacing to defaults."
  end

  local function Reset()
    if UFCB_BlockCombat() then return end

    cfg.width = unitDefaults.width
    cfg.height = unitDefaults.height
    cfg.powerHeight = unitDefaults.powerHeight

    if unitKey == "player" then
      cfg.showRestingIndicator = unitDefaults.showRestingIndicator ~= false
      cfg.showPvPIndicator = unitDefaults.showPvPIndicator ~= false
      cfg.showCombatIndicator = unitDefaults.showCombatIndicator ~= false
    end

    wipe(media)

    if unitKey == "boss" then
      cfg.growthDirection = unitDefaults.growthDirection
      cfg.spacing = unitDefaults.spacing
    end

    Addon:ApplyOptionsChange("UnitFrames", { mode = "resize", unit = unitKey })
    ns.OptionsLifecycle.RefreshModel({ "unitframes" })
  end

  local function CustomTexture(key, name, order, read)
    return UFCB_BuildTextureSelect(textures, key, {
      name = name, order = order, read = read,
      disabled = function() return media.useCustomTexture ~= true end,
    })
  end

  local range = UFCB_BuildRangeGroup(UFCB_NewUnitBuilder(ufDB.range), "Shared range opacity", 70)
  range.args.note = { type = "description", name = "This range opacity is shared by individual unit frames.", order = 0 }

  local args = {
    core = InlineGroup(" ", 0.5, {
      reset = {
        type = "execute",
        name = "Reset layout and core settings",
        confirm = true,
        confirmText = resetScope .. "\n\nText, colors, auras, cast bar and portrait settings stay unchanged.",
        desc = resetScope .. " Text, colors, auras, cast bar and portrait settings stay unchanged.",
        order = 900,
        width = 0.8,
        func = Reset,
      },
    }),
    shared = { type = "description", name = "Feature activation and shared settings are configured in General settings.", order = 1 },
    size = UFCB_BuildFixedGroup("Size", 10, {
      width = options:Range("width", { field = UF.SIZE_FIELDS[unitKey == "player" and "playerWidth" or "width"], order = 1 }),
      height = options:Range("height", { field = UF.SIZE_FIELDS.height, order = 2 }),
    }),
    power = UFCB_BuildFixedGroup("Power bar", 30, {
      hidePower = options:Toggle("showPower", {
        name = "Hide power", desc = "Hide the power bar and its text.", order = 0.5,
        read = function() return cfg.showPower == false end,
        write = function(_, hide) cfg.showPower = not hide end,
      }),
      height = options:Range("powerHeight", { field = UF.SIZE_FIELDS.powerHeight, order = 3 }),
    }),
    textures = UFCB_BuildFixedGroup("Textures", 40, {
      useCustomTexture = textures:Toggle("useCustomTexture", {
        name = "Use custom textures for this frame",
        desc = "If disabled, this frame uses the global textures from the Overview tab.",
        order = 5,
      }),
      healthTexture = CustomTexture("healthTexture", "Health texture", 10, function()
        return media.healthTexture or globalMedia.healthTexture
      end),
      powerTexture = CustomTexture("powerTexture", "Power texture", 20, function()
        return media.powerTexture or globalMedia.powerTexture
      end),
      absorbTexture = CustomTexture("absorbTexture", "Absorb texture", 30, function()
        return media.absorbTexture or media.healthTexture or globalMedia.absorbTexture or globalMedia.healthTexture
      end),
    }),
    range = range,
  }

  local health = UFCB_BuildHealthOverlayToggles(options, "healthPrediction")
  if unitKey == "player" then
    health.useClassColor = options:Toggle("useClassColor", { name = "Use class color", order = 0.7, default = true, refresh = "appearance" })
    health.color = options:Color("colors", {
      name = "Color", order = 0.8, hasAlpha = false, refresh = "appearance",
      hidden = function() return cfg.useClassColor ~= false end,
      read = function()
        return cfg.colors and cfg.colors.healthBar or ns.UFStyle.GetUFThemeColors().healthBar
      end,
      write = function(_, color)
        cfg.colors = cfg.colors or {}
        cfg.colors.healthBar = color
      end,
    })
  end
  args.health = UFCB_BuildFixedGroup("Health bar", 20, health)

  if unitKey == "boss" then
    args.note = {
      type = "description",
      name = "Boss 1-5 share the same size, power, text and aura settings. Boss 1 anchors to the Boss Frames mover. Boss 2-5 follow the shared growth direction and spacing.",
      order = 100,
      fontSize = "medium",
    }
    args.arrangement = UFCB_BuildFixedGroup("Arrangement", 50, {
      growthDirection = options:Select("growthDirection", {
        name = "Growth direction", order = 8,
        values = { UP = "Up", DOWN = "Down", LEFT = "Left", RIGHT = "Right" },
      }),
      spacing = options:Range("spacing", { name = "Spacing", order = 9, min = 0, max = 80 }),
    })
  end

  return args
end

local function UFCB_BuildUnitTextArgs(unitKey, kind)
  local cfg = UF:ResolveUnitConfig(unitKey)
  local keys = TEXT_KEYS[kind]
  local text = cfg.text
  local shared = UF.db.profile.text
  local defaultText = UF:GetDefaultUnitConfig(unitKey).text
  local hasTargetDetails = unitKey == "target" or unitKey == "boss"
  local hideKey = kind == "name" and "hideNameText" or kind == "health" and "hideHealthText"

  local options = UFCB_NewUnitBuilder(text, unitKey, UFCB_RefreshUFText)

  local function IsTypographyShared()
    return text[keys.typography] ~= true
  end

  local function Reset()
    if UFCB_BlockCombat() then return end

    for _, key in ipairs({
      keys.typography, keys.font, keys.outline, keys.outline .. "UseGlobal", keys.size, keys.position, keys.anchor,
      keys.offsetX, keys.offsetY,
    }) do
      text[key] = defaultText[key]
    end

    if keys.mode then text[keys.mode] = defaultText[keys.mode] end
    if hideKey then text[hideKey] = defaultText[hideKey] end

    if kind == "name" then
      text.showLevel = defaultText.showLevel
      text.nameFormat = defaultText.nameFormat
      if ns.Client.IsForever and hasTargetDetails then
        text.showCreatureType = defaultText.showCreatureType
        text.creatureFontSize = defaultText.creatureFontSize
      end
    elseif kind == "health" then
      text.colorHealthByDifficulty = defaultText.colorHealthByDifficulty
    end

    Addon:ApplyOptionsChange("UnitFrames", { mode = "text", unit = unitKey })
    ns.OptionsLifecycle.RefreshModel({ "unitframes" })
  end

  local args = UFCB_BuildTextPlacementArgs(options, keys, shared)

  args.font = options:Font(keys.font, {
    disabled = IsTypographyShared,
    read = function()
      if IsTypographyShared() then
        return OptionsUtil.ResolveFontKey(shared.font, shared.useGlobalFont)
      end
      return OptionsUtil.ResolveFontKey(text[keys.font], false)
    end,
  })
  args.outline = options:GlobalOutline(keys.outline, {
    disabled = IsTypographyShared,
    read = function()
      return not IsTypographyShared() and ns.Theme.ReadOutline(text, keys.outline)
        or ns.Theme.ReadOutline(shared, "outline")
    end,
  })
  args.useCustomFont = options:Toggle(keys.typography, {
    desc = function()
      return "Shared settings: "
        .. OptionsUtil.ResolveFontKey(shared.font, shared.useGlobalFont)
        .. ", size " .. shared[keys.size]
        .. ", " .. OptionsUtil.BuildOutlineValues(true)[ns.Theme.ReadOutline(shared, "outline")
          or ns.Theme.STANDARD_OUTLINE_KEY]:lower()
        .. ". Enable this override to customize the font, size, and outline."
    end,
  })
  args.useCustomPosition = options:Toggle(keys.position, {
    desc = function()
      return "Shared position: "
        .. TEXT_ANCHOR_VALUES[shared[keys.anchor]]
        .. ", X " .. shared[keys.offsetX]
        .. ", Y " .. shared[keys.offsetY]
        .. ". Enable this override to set a separate position."
    end,
  })
  args.resetSection = {
    type = "execute",
    confirm = true,
    confirmText = "Restore this frame's " .. kind .. " settings to defaults?",
    desc = "Restore this frame's " .. kind .. " settings without resetting other sections.",
    width = "full",
    func = Reset,
  }

  if hideKey then
    args[hideKey] = options:Toggle(hideKey, { refresh = "text" })
  end

  if keys.mode then
    args.mode = options:Select(keys.mode, {
      values = TEXT_MODE_VALUES,
      read = function()
        return UFCB_GetTextModeChoice(text[keys.mode] or kind == "power" and shared.powerMode or nil)
      end,
    })
  end

  if hasTargetDetails then
    if kind == "name" then
      args.showLevel = options:Toggle("showLevel", { name = "Show level", order = 25, refresh = "text" })
      if ns.Client.IsForever then
        args.showCreatureType = options:Toggle("showCreatureType", {
          name = "Show creature type", order = 26, desc = "Include family or race when available.", refresh = "text",
        })
        args.creatureFontSize = options:FontSize("creatureFontSize", {
          name = "Creature font size", order = 27, refresh = "text",
          disabled = function() return not text.showCreatureType end,
        })
      end
    elseif kind == "health" then
      args.colorHealthByDifficulty = options:Toggle("colorHealthByDifficulty", {
        name = "Color health numbers by difficulty", order = 25, refresh = "text",
      })
    end
  end

  if kind == "name" and ns.Client.IsForever then
    args.nameFormat = UFCB_BuildNameFormatOption(options, "text")
  end

  return args
end
UFCB_BuildUnitTextArgs = P:Def("UFCB_BuildUnitTextArgs", UFCB_BuildUnitTextArgs)
UFCB_BuildUnitLayoutArgs = P:Def("UFCB_BuildUnitLayoutArgs", UFCB_BuildUnitLayoutArgs)

Config.BuildUnitLayoutArgs = UFCB_BuildUnitLayoutArgs
Config.BuildUnitTextArgs = UFCB_BuildUnitTextArgs

P = ns.Pleebug:DropIn({})
local PORTRAIT_STYLE_VALUES = Config.PORTRAIT_STYLE_VALUES
local PORTRAIT_SIDE_VALUES = Config.PORTRAIT_SIDE_VALUES
local PORTRAIT_UNIT_KEYS = Config.PORTRAIT_UNIT_KEYS
local UFCB_GetGroupedModule = Config.GetGroupedModule
local UFCB_NewGroupedBuilder = Config.NewGroupedBuilder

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
  local options = UFCB_NewUnitBuilder(UF:ResolveUnitConfig(unitKey), unitKey, "indicators")
  local highlight = UFCB_BuildMouseoverHighlightArgs()
  highlight.description = { type = "description", name = "These settings apply to all unit frames, including party and raid.", order = 0 }

  local args = { sharedMouseover = UFCB_BuildFixedGroup("Shared mouseover highlight", 20, highlight) }

  if unitKey == "player" then
    args.status = InlineGroup("Status", 10, {
      showRestingIndicator = options:Toggle("showRestingIndicator", { name = "Show rested indicator", order = 8 }),
      showPvPIndicator = options:Toggle("showPvPIndicator", { name = "Show faction / PvP indicator", order = 9 }),
      showCombatIndicator = options:Toggle("showCombatIndicator", { name = "Show combat indicator", order = 10 }),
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
  specs[#specs + 1] = { key = "auras", name = "Auras", order = 6, childGroups = "tab", args = Config.BuildUnitAurasArgs(unitKey) }
  if tContains(PORTRAIT_UNIT_KEYS, unitKey) then
    local portrait = UFCB_NewUnitBuilder(UF:ResolveUnitConfig(unitKey).portrait, unitKey, "resize")
    specs[#specs + 1] = { key = "portrait", name = "Portrait", order = 7, args = UFCB_BuildPortraitArgs(portrait) }
  end
  if hasCastbar then
    local castbar, instantCast, empower = Config.BuildCastbarArgs(unitKey)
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
      width = options:Range("width", { field = UF.SIZE_FIELDS.width, order = 1, refresh = Config.RESIZE_REFRESH }),
      height = options:Range("height", { field = UF.SIZE_FIELDS.height, order = 2, refresh = Config.RESIZE_REFRESH }),
    }),
  }
end

local function UFCB_BuildGroupedLeafSpecs(kind)
  local specs = UFCB_BuildLeafSpecs(Config.BuildGroupedLayoutArgs(kind),
    Config.BuildGroupedTextArgs(kind, "name"), Config.BuildGroupedTextArgs(kind, "health"),
    Config.BuildGroupedTextArgs(kind, "power"), Config.BuildGroupedIndicatorArgs(kind))
  specs[#specs + 1] = { key = "auras", name = "Auras", order = 6, childGroups = "tab", args = Config.BuildGroupedAuraArgs(kind) }
  specs[#specs + 1] = { key = "dispels", name = "Dispels", order = 7, args = Config.BuildGroupedDispelArgs(kind) }

  if kind == "party" then
    specs[#specs + 1] = {
      key = "portrait",
      name = "Portrait",
      order = 8,
      args = UFCB_BuildPortraitArgs(UFCB_NewGroupedBuilder("party", Config.RESIZE_REFRESH, "portrait")),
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
    previewHeight = 320,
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
