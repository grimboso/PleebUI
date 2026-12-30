local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local Addon    = ns.Addon
local OptionsUtil = ns.OptionsUtil
local UF       = ns.UnitFrames
local P = ns.Pleebug:DropIn({})
local InlineGroup = OptionsUtil.InlineGroup
local Config = ns.UFConfig
local TEXT_MODE_VALUES = Config.TEXT_MODE_VALUES
local TEXT_ANCHOR_VALUES = Config.TEXT_ANCHOR_VALUES
local UFCB_BlockCombat = Config.BlockCombat
local UFCB_RefreshUFTextures = Config.RefreshUFTextures
local UFCB_RefreshUFText = Config.RefreshUFText
local UFCB_BuildFixedGroup = Config.BuildFixedGroup
local UFCB_NewUnitBuilder = Config.NewUnitBuilder
local UFCB_BuildFontValues = Config.BuildFontValues
local UFCB_BuildOutlineSelect = Config.BuildOutlineSelect
local UFCB_BuildTextureSelect = Config.BuildTextureSelect
local UFCB_BuildHealthOverlayToggles = Config.BuildHealthOverlayToggles
local TEXT_KEYS = Config.TEXT_KEYS
local UFCB_BuildNameFormatOption = Config.BuildNameFormatOption
local UFCB_BuildTextPlacementArgs = Config.BuildTextPlacementArgs
local UFCB_GetTextModeChoice = Config.GetTextModeChoice
local UFCB_BuildRangeGroup = Config.BuildRangeGroup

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
      width = options:Range("width", { name = "Width", order = 1, min = 120, max = unitKey == "player" and 600 or 400 }),
      height = options:Range("height", { name = "Height", order = 2, min = 12, max = 60 }),
    }),
    power = UFCB_BuildFixedGroup("Power bar", 30, {
      hidePower = options:Toggle("showPower", {
        name = "Hide power", desc = "Hide the power bar and its text.", order = 0.5,
        read = function() return cfg.showPower == false end,
        write = function(_, hide) cfg.showPower = not hide end,
      }),
      height = options:Range("powerHeight", { name = "Height", order = 3, min = 0, max = 20 }),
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
      keys.typography, keys.font, keys.outline, keys.size, keys.position, keys.anchor, keys.offsetX, keys.offsetY,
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

  args.font = options:Select(keys.font, {
    dialogControl = "LSM30_Font", values = UFCB_BuildFontValues, disabled = IsTypographyShared,
    read = function()
      if IsTypographyShared() then
        return OptionsUtil.ResolveFontKey(shared.font, shared.useGlobalFont)
      end
      return OptionsUtil.ResolveFontKey(text[keys.font], false)
    end,
  })
  args.outline = UFCB_BuildOutlineSelect(options, keys.outline, { disabled = IsTypographyShared }, function()
    return not IsTypographyShared() and text[keys.outline] or shared.outline
  end)
  args.useCustomFont = options:Toggle(keys.typography, {
    desc = function()
      return "Shared settings: "
        .. OptionsUtil.ResolveFontKey(shared.font, shared.useGlobalFont)
        .. ", size " .. shared[keys.size]
        .. ", " .. (ns.Theme.NormalizeOutlineFlags(shared.outline) or ns.Theme.STANDARD_OUTLINE_KEY)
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
        args.creatureFontSize = options:Range("creatureFontSize", {
          name = "Creature font size", order = 27, min = 8, max = 20, refresh = "text",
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
