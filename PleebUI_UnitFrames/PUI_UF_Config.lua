
-- File: PUI_UF_Config.lua
-- Purpose: UnitFrames options, AceConfig builders, and grouped config mutation helpers.

local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local LibStub  = _G.LibStub
local Addon    = ns.Addon
local OptionsUtil = ns.OptionsUtil
local UF       = ns.UnitFrames
local CastBar  = ns.Modules.CastBar
local FrameUtil = ns.FrameUtil
local _, PLAYER_CLASS = UnitClass("player")
local P = ns.Pleebug:DropIn({}, { name = "UnitFrames.Config" })

local CopyValue = ns.Util.CopyValue

local lastCombatWarnTime = 0

local function WarnCombatLocked()
  local now = GetTime()
  if now > 0 and (now - lastCombatWarnTime) < 1.5 then
    -- A warning was shown very recently; skip to avoid chat spam.
    return
  end

  lastCombatWarnTime = now
  local msg = "Unit frame and cast bar settings cannot be changed while in combat."
  Addon:Print(msg)
end

local TEXT_MODE_VALUES = {
  CUR         = "Show current value",
  CUR_MAX     = "Show current / max",
  PERCENT     = "Show percent",
  CUR_PERCENT = "Show current + percent",
  HIDE        = "Hide",
}

local TEXT_ANCHOR_VALUES = {
  LEFT         = "Left",
  RIGHT        = "Right",
  CENTER       = "Center",
  TOP          = "Top",
  BOTTOM       = "Bottom",
  TOPLEFT      = "Top left",
  TOPRIGHT     = "Top right",
  BOTTOMLEFT   = "Bottom left",
  BOTTOMRIGHT  = "Bottom right",
}

local PORTRAIT_STYLE_VALUES = {
  ["2D"] = "2D",
  ["3D"] = "3D",
}

local PORTRAIT_SIDE_VALUES = {
  LEFT = "Left",
  RIGHT = "Right",
}

local PORTRAIT_UNIT_KEYS = {
  "player",
  "target",
  "focus",
  "boss",
}

local MOUSEOVER_HIGHLIGHT_MODE_VALUES = {
  FRAME = "Frame glow",
  BORDER = "Health overlay",
  BOTH = "Both",
}

local THREAT_INDICATOR_STYLE_VALUES = {
  FRAME_GLOW = "Frame glow",
  BORDER_GLOW = "Border glow",
  BOTH = "Both",
}

local function UFCB_BlockCombat()
  if InCombatLockdown() then
    WarnCombatLocked()
    return true
  end
  return false
end

local function UFCB_GetGroupedModule(kind)
  return ns.Modules[kind == "raid" and "RaidFrames" or "PartyFrames"]
end

local function UFCB_GetGroupedDB(kind)
  return UFCB_GetGroupedModule(kind).db.profile
end

local groupedFramesConfirmation

local function UFCB_GetGroupedFramesEnabled(kind)
  local db = UFCB_GetGroupedDB(kind)
  local dialog = Addon._PUIConfirmDialog
  if groupedFramesConfirmation and groupedFramesConfirmation.db == db
    and dialog and dialog:IsShown() and dialog._onYes == groupedFramesConfirmation.apply
  then
    return groupedFramesConfirmation.enabled
  end

  return db.enabled ~= false
end

local function UFCB_SetGroupedModuleEnabled(kind, enabled)
  if UFCB_BlockCombat() then
    ns.OptionsLifecycle.RefreshModel({ "unitframes" })
    return
  end

  local db = UFCB_GetGroupedDB(kind)

  enabled = enabled == true

  if (db.enabled ~= false) == enabled then
    return
  end

  local function ApplyEnabled()
    groupedFramesConfirmation = nil
    db.enabled = enabled
  end

  groupedFramesConfirmation = { db = db, enabled = enabled, apply = ApplyEnabled }
  Addon:PUI_ConfirmAction({
    title = "Reload required",
    text = "Changing PleebUI " .. kind .. " frames requires reloading the UI.",
    yesText = "Apply + Reload",
    reloadUI = true,
    onYes = ApplyEnabled,
    onNo = function()
      groupedFramesConfirmation = nil
      ns.OptionsLifecycle.RefreshModel({ "unitframes" })
    end,
  })
end

local function UFCB_RefreshGroupedTestPreview(kind)
  local testMode = ns.TestMode
  local controlKey = "uf." .. kind
  if not testMode:IsActive() or testMode:GetValue(controlKey) ~= true then
    return
  end

  testMode:Refresh("unitframes", "unit-frame-options", controlKey)
end

local function UFCB_RunGroupedRefreshNow(kind, flags)
  local m = UFCB_GetGroupedModule(kind)
  if not m:IsEnabled() then
    return
  end

  if flags.layout then
    m:SafeRefresh("layout")
    return
  end

  if flags.visibility then
    m:SafeRefresh("visibility")
    return
  end

  if flags.appearance then
    m:SafeRefresh("appearance")
    return
  end

  if flags.resize then
    m:SafeRefresh("resize")
    return
  end

  if flags.data then
    m:SafeRefresh("data")
    return
  end

  local handled = false

  if flags.textures then
    m:RefreshTextures()
    handled = true
  end

  if flags.mouseover then
    m:RefreshMouseoverSettings()
    handled = true
  end

  if flags.targetHighlight then
    m:RefreshTargetHighlight()
    handled = true
  end

  if flags.healthPrediction then
    m:RefreshFrames("healthPrediction")
    handled = true
  end

  if flags.auras then
    m:RefreshAuraDisplay(flags)
    handled = true
  end

  if flags.roleIcons or flags.indicators then
    m:RefreshRoleIcons(flags)
    handled = true
  end

  if flags.threat then
    m:RefreshThreat()
    handled = true
  end

  if flags.colors or flags.healthColor or flags.healthMissingColor or flags.powerMissingColor then
    m:RefreshColors(flags)
    handled = true
  end

  if flags.power then
    m:RefreshPowerLayout()
    handled = true
  end

  if flags.text then
    m:SafeRefresh("text")
    handled = true
  end

  if flags.range then
    m:SafeRefresh("range")
    handled = true
  end

  if not handled then
    m:SafeRefresh()
  end
end

local GroupedRefreshQueue = {}
local GroupedRefreshFrame = CreateFrame("Frame")
GroupedRefreshFrame:Hide()
GroupedRefreshFrame:SetScript("OnUpdate", function(frame)
  frame:Hide()
  for kind, flags in pairs(GroupedRefreshQueue) do
    GroupedRefreshQueue[kind] = nil
    UFCB_RunGroupedRefreshNow(kind, flags)
    UFCB_RefreshGroupedTestPreview(kind)
  end
end)

local function MergeGroupedRefreshFlags(target, source)
  if not source then
    return target
  end

  target = target or {}

  for key, value in pairs(source) do
    if value == true or target[key] == nil then
      target[key] = value
    end
  end

  return target
end

local function UFCB_RequestGroupedRefresh(kind, flags)
  ns.UFPreview.RefreshAuraManagerPreview()

  GroupedRefreshQueue[kind] = MergeGroupedRefreshFlags(GroupedRefreshQueue[kind], flags)
  GroupedRefreshFrame:Show()
end

local function UFCB_MutateGrouped(kind, flags, mutator)
  if UFCB_BlockCombat() then
    return
  end

  mutator(UFCB_GetGroupedDB(kind))
  UFCB_RequestGroupedRefresh(kind, flags)
end

local function UFCB_RefreshPartyAndRaid(flags)
  UFCB_RequestGroupedRefresh("party", flags)
  UFCB_RequestGroupedRefresh("raid", flags)
end

local function UFCB_RefreshUFTextures()
  Addon:ApplyOptionsChange("UnitFrames", { textures = true })
  UFCB_RefreshPartyAndRaid({ textures = true })
end

local function UFCB_RefreshUFMouseover()
  Addon:ApplyOptionsChange("UnitFrames", { mouseover = true })
  UFCB_RefreshPartyAndRaid({ mouseover = true })
end

local function UFCB_RefreshUFHealthPrediction()
  Addon:ApplyOptionsChange("UnitFrames", { mode = "healthPrediction" })
  UFCB_RefreshPartyAndRaid({ healthPrediction = true })
end

local function UFCB_RefreshUFTargetHighlight()
  UFCB_RefreshPartyAndRaid({ targetHighlight = true })
end

local function UFCB_RefreshUFAuras(flags)
  flags = flags or {}
  flags.auras = true
  Addon:ApplyOptionsChange("UnitFrames", flags)
end

local function UFCB_RefreshUFText()
  Addon:ApplyOptionsChange("UnitFrames", { mode = "text" })
  UFCB_RefreshPartyAndRaid({ text = true })
end

local function CB_RefreshUnit(unit)
  Addon:ApplyOptionsChange("CastBar", { unit = unit })
  ns.UFPreview.RefreshAuraManagerPreview()
end

local function UFCB_AreAllPortraitsEnabled()
  for index = 1, #PORTRAIT_UNIT_KEYS do
    if UF:GetConfigUnit(PORTRAIT_UNIT_KEYS[index]).portrait.enabled ~= true then
      return false
    end
  end

  return ns.Modules.PartyFrames.db.profile.portrait.enabled == true
end

local function UFCB_SetAllPortraitsEnabled(_, enabled)
  for index = 1, #PORTRAIT_UNIT_KEYS do
    UF:GetConfigUnit(PORTRAIT_UNIT_KEYS[index]).portrait.enabled = enabled
  end

  ns.Modules.PartyFrames.db.profile.portrait.enabled = enabled
end

local function UFCB_RefreshAllPortraits()
  Addon:ApplyOptionsChange("UnitFrames", { mode = "resize" })
  UFCB_RequestGroupedRefresh("party", { resize = true })
end

function UF:GetQuickSetupValue(key)
  if key == "enabled" then
    return UF.db.profile.enabled ~= false
  end
end

function UF:SetQuickSetupValue(key, value)
  if UFCB_BlockCombat() then
    return
  end

  if key == "enabled" then
    UF.db.profile.enabled = value and true or false
  end
end

local InlineGroup = OptionsUtil.InlineGroup

-- A group that keeps the names and order given here. width is the share of a row each option takes.
local function UFCB_BuildFixedGroup(name, order, args, width)
  local group = InlineGroup(name, order, args)
  group.arg = { puiExplicit = true }
  if width then
    for _, option in pairs(args) do
      if option.type ~= "group" then
        option.width, option.relWidth = "relative", width
      end
    end
  end
  return group
end

local function UFCB_NewBuilder(Get, Changed)
  return OptionsUtil.NewBuilder({ Get = Get, Changed = Changed, IsBlocked = UFCB_BlockCombat })
end

-- An option's refresh is a unit frame refresh mode, or a function for any other refresh.
local function UFCB_NewUnitBuilder(settings, unitKey, defaultRefresh)
  return UFCB_NewBuilder(function() return settings end, function(refresh)
    refresh = refresh or defaultRefresh
    if type(refresh) == "function" then
      refresh()
    else
      Addon:ApplyOptionsChange("UnitFrames", { mode = refresh, unit = unitKey })
    end
  end)
end

local function UFCB_IsUsingGlobalFont(fontKey, useGlobalFont)
  if useGlobalFont ~= nil then
    return useGlobalFont == true
  end

  return not fontKey or fontKey == "" or fontKey == ns.FontDropdown.STANDARD_FONT_KEY
end

local function UFCB_BuildFontValues()
  return OptionsUtil.BuildFontValues(false)
end

local function UFCB_BuildGlobalFontToggle(options, fontKey, globalKey, option)
  option.read = function(text)
    return UFCB_IsUsingGlobalFont(text[fontKey] or text.font, text[globalKey])
  end
  return options:Toggle(globalKey, option)
end

-- Choosing a font turns the global font off.
local function UFCB_BuildFontSelect(options, fontKey, globalKey, option)
  option.dialogControl = "LSM30_Font"
  option.values = UFCB_BuildFontValues
  option.disabled = function(text)
    return UFCB_IsUsingGlobalFont(text[fontKey] or text.font, text[globalKey])
  end
  option.read = function(text)
    return OptionsUtil.ResolveFontKey(text[fontKey] or text.font, text[globalKey])
  end
  option.write = function(text, value)
    text[fontKey] = value
    text[globalKey] = false
  end
  return options:Select(fontKey, option)
end

-- readOutline(text) is only needed when the outline shown is not the one saved under key.
local function UFCB_BuildOutlineSelect(options, key, option, readOutline)
  local standardOutline = ns.Theme.STANDARD_OUTLINE_KEY
  option.values = OptionsUtil.BuildOutlineValues(true, "Use global outline", standardOutline)
  option.default = standardOutline
  option.read = function(text)
    local outline = text[key]
    if readOutline then outline = readOutline(text) end
    return ns.Theme.NormalizeOutlineFlags(outline)
  end
  option.write = function(text, value)
    if value == standardOutline then
      text[key] = nil
    else
      text[key] = ns.Theme.NormalizeOutlineFlags(value)
    end
  end
  return options:Select(key, option)
end

local function UFCB_BuildTextureSelect(options, key, option)
  option.dialogControl = "LSM30_Statusbar"
  return options:Texture(key, option)
end

local TEXT_KEYS = {
  name = {
    size = "sizeName", font = "nameFont", globalFont = "nameUseGlobalFont", outline = "nameOutline",
    typography = "nameUseCustomTypography", position = "nameUseCustomPosition",
    anchor = "anchorName", offsetX = "offsetNameX", offsetY = "offsetNameY",
  },
  health = {
    size = "sizeHealth", font = "healthFont", globalFont = "healthUseGlobalFont", outline = "healthOutline",
    typography = "healthUseCustomTypography", position = "healthUseCustomPosition",
    anchor = "anchorHealth", offsetX = "offsetHealthX", offsetY = "offsetHealthY",
    mode = "healthMode",
  },
  power = {
    size = "sizePower", font = "powerFont", globalFont = "powerUseGlobalFont", outline = "powerOutline",
    typography = "powerUseCustomTypography", position = "powerUseCustomPosition",
    anchor = "anchorPower", offsetX = "offsetPowerX", offsetY = "offsetPowerY",
    mode = "powerMode",
  },
}

local NAME_FORMAT_VALUES = {
  full = "First and last name",
  first = "First name only",
  last = "Last name only",
}

local function UFCB_BuildNameFormatOption(options, refresh)
  return options:Select("nameFormat", {
    name = "Name format", order = 20, default = "full", refresh = refresh,
    values = NAME_FORMAT_VALUES, sorting = { "full", "first", "last" },
  })
end

-- Size and position of one text. OptionsSchema.BuildTextGroup sets the names and the order.
-- With shared settings, those are shown and used until the text overrides them.
local function UFCB_BuildTextPlacementArgs(options, keys, shared)
  local function IsTypographyShared(text)
    return shared and text[keys.typography] ~= true
  end

  local function IsPositionShared(text)
    return shared and text[keys.position] ~= true
  end

  local function Read(key, IsShared)
    return function(text)
      return not IsShared(text) and text[key] or shared and shared[key]
    end
  end

  local function Offset(key)
    return options:Range(key, {
      min = -40, max = 40, disabled = IsPositionShared, read = Read(key, IsPositionShared),
    })
  end

  return {
    fontSize = options:Range(keys.size, {
      min = 8, max = 32, disabled = IsTypographyShared, read = Read(keys.size, IsTypographyShared),
    }),
    anchor = options:Select(keys.anchor, {
      values = TEXT_ANCHOR_VALUES, disabled = IsPositionShared, read = Read(keys.anchor, IsPositionShared),
    }),
    offsetX = Offset(keys.offsetX),
    offsetY = Offset(keys.offsetY),
  }
end

local function UFCB_GetTextModeChoice(value)
  return value == "CUR_PCT" and "CUR_PERCENT" or value
end

local function UFCB_BuildTextModeSelect(options, key)
  return options:Select(key, {
    values = TEXT_MODE_VALUES,
    read = function(text) return UFCB_GetTextModeChoice(text[key]) end,
  })
end

-- An option's refresh holds the party or raid refresh flags. field is a table inside the profile.
local function UFCB_NewGroupedBuilder(kind, defaultRefresh, field)
  return UFCB_NewBuilder(function()
    local db = UFCB_GetGroupedDB(kind)
    if field then return db[field] end
    return db
  end, function(refresh)
    UFCB_RequestGroupedRefresh(kind, refresh or defaultRefresh)
  end)
end

local function UFCB_BuildArenaPartyToggle(order)
  if ns.Client.IsForever then return end

  local options = UFCB_NewBuilder(function() return UFCB_GetGroupedDB("party") end, function()
    local party = UFCB_GetGroupedModule("party")
    if party:IsEnabled() then
      party:RefreshRoster()
    end
  end)

  return options:Toggle("usePartyFramesInArena", {
    name = "Use party frames in arenas",
    desc = "Show friendly arena teammates using your Party layout. Requires Party frames to be enabled.",
    order = order,
  })
end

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

local function UFCB_BuildUnitLayoutArgs(unitKey)
  local cfg = UF:GetConfigUnit(unitKey)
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

  if unitKey == "player" then
    args.health = UFCB_BuildFixedGroup("Health bar", 20, {
      useClassColor = options:Toggle("useClassColor", { name = "Use class color", order = 0.7, default = true, refresh = "appearance" }),
      color = options:Color("colors", {
        name = "Color", order = 0.8, hasAlpha = false, refresh = "appearance",
        hidden = function() return cfg.useClassColor ~= false end,
        read = function()
          return cfg.colors and cfg.colors.healthBar or ns.UFStyle.GetUFThemeColors().healthBar
        end,
        write = function(_, color)
          cfg.colors = cfg.colors or {}
          cfg.colors.healthBar = color
        end,
      }),
    })
  elseif unitKey == "boss" then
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
  local cfg = UF:GetConfigUnit(unitKey)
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

local UFCB_AURA_GROWTH_X_VALUES = {
  LEFT = "Left",
  RIGHT = "Right",
}

local UFCB_AURA_GROWTH_Y_VALUES = {
  UP = "Up",
  DOWN = "Down",
}

local UFCB_AURA_SORT_DIRECTION_VALUES = {
  ASCENDING = "Ascending",
  DESCENDING = "Descending",
}

local UFCB_AURA_SORT_METHOD_VALUES = {
  TIME_REMAINING = "Time Remaining",
  DURATION = "Duration",
  NAME = "Name",
  INDEX = "Index",
  PLAYER = "Player",
}

local UFCB_CUSTOM_AURA_DISPLAY_TYPE_VALUES = {
  group = "Aura group",
  slot = "Aura slot",
}

local UFCB_CUSTOM_AURA_TYPE_VALUES = {
  HELPFUL = "Helpful",
  HARMFUL = "Harmful",
}

local UFCB_CUSTOM_AURA_FILTER_MODE_VALUES = {
  NONE = "Disabled",
  WHITELIST = "Whitelist",
  BLACKLIST = "Blacklist",
  BOTH = "Whitelist and blacklist",
}

local UFCB_CUSTOM_AURA_HELPFUL_FILTER_VALUES = {
  DEFAULT = "All helpful auras",
  RAID = "Raid",
  RAID_IN_COMBAT = "Raid in combat",
  CROWD_CONTROL = "Crowd control",
  BIG_DEFENSIVE = "Big defensive",
  EXTERNAL_DEFENSIVE = "External defensive",
  RAID_PLAYER_DISPELLABLE = "Player-dispellable raid auras",
  DISPELLABLE = "Dispellable",
  IMPORTANT = "Important",
  CANCELABLE = "Cancelable",
}

local UFCB_CUSTOM_AURA_HARMFUL_FILTER_VALUES = {
  DEFAULT = "All harmful auras",
  RAID = "Raid",
  RAID_IN_COMBAT = "Raid in combat",
  CROWD_CONTROL = "Crowd control",
  RAID_PLAYER_DISPELLABLE = "Player-dispellable raid auras",
  DISPELLABLE = "Dispellable",
}

local UFCB_CUSTOM_AURA_FILTER_DESCRIPTIONS = {
  HELPFUL = {
    DEFAULT = "All helpful auras.",
    RAID = "Helpful auras Blizzard considers applicable by you.",
    RAID_IN_COMBAT = "Auras Blizzard flags for raid frames during combat. Enable Cast by me to show the self-cast HoTs described by Blizzard's raid-frame filter.",
    CROWD_CONTROL = "Auras Blizzard classifies as crowd control, such as stuns, fears, silences, and slows.",
    BIG_DEFENSIVE = "Auras Blizzard classifies as major defensive cooldowns.",
    EXTERNAL_DEFENSIVE = "Auras Blizzard classifies as defensive cooldowns applied to another unit.",
    RAID_PLAYER_DISPELLABLE = "Helpful auras that someone in your raid can purge or steal.",
    DISPELLABLE = "Helpful auras that can be dispelled, purged, or stolen, regardless of whether you or your group can currently remove them.",
    IMPORTANT = "Helpful auras Blizzard flags as important, including buffs intended to remain visible on enemy nameplates.",
    CANCELABLE = "Helpful auras the player can cancel.",
  },
  HARMFUL = {
    DEFAULT = "All harmful auras.",
    RAID = "Harmful auras Blizzard considers dispellable by you.",
    RAID_IN_COMBAT = "Auras Blizzard flags for raid frames during combat.",
    CROWD_CONTROL = "Auras Blizzard classifies as crowd control, such as stuns, fears, silences, and slows.",
    RAID_PLAYER_DISPELLABLE = "Harmful auras that someone in your raid can dispel.",
    DISPELLABLE = "Harmful auras that can be dispelled, regardless of whether you or your group can currently remove them.",
  },
}

local function UFCB_BuildAuraGeneralArgs(options)
  local function TooltipToggle(key, name)
    return options:Toggle(key, { name = name, default = true })
  end

  return {
    tooltips = options:Toggle("tooltips", {
      name = "Enable aura mouseover tooltips",
      desc = "Master toggle for PleebUI aura icon tooltips. The global unit mouseover tooltip setting also hard-disables these.",
      order = 2, default = true,
    }),
    tooltipKinds = {
      type = "group",
      name = "Tooltip categories",
      inline = true,
      order = 3,
      disabled = options:Condition(function(auras) return auras.tooltips == false end),
      args = {
        buffTooltips = TooltipToggle("buffTooltips", "Buffs"),
        debuffTooltips = TooltipToggle("debuffTooltips", "Debuffs"),
      },
    },
    clickThrough = options:Toggle("clickThrough", {
      name = "Click Through",
      desc = "Prevents the aura icons from taking mouse clicks. Use this when you want the unit frame underneath to handle your mouse instead of the icons.",
      order = 4,
    }),
    spacing = options:Range("spacing", { name = "Spacing", order = 5, min = 0, max = 20, default = 2 }),
    showAuraSpellIDs = {
      type = "toggle",
      name = "Show aura spell IDs outside /pui",
      desc = "PleebUI always shows aura spell IDs while /pui is open. Enable this to keep showing them after the window closes. The non-persistent CVar is reapplied on PLAYER_ENTERING_WORLD.",
      order = 6,
      get = function()
        local quality = Addon.db.profile.quality
        return quality and quality.showAuraSpellIDs == true or false
      end,
      set = function(_, value)
        local profile = Addon.db.profile
        profile.quality = profile.quality or {}
        profile.quality.showAuraSpellIDs = value and true or false
        ns.AuraTooltipSettings.ApplyPreference(value == true)
      end,
    },
  }
end

local function UFCB_FocusAuraSlotSpellID(displayID)
  local AceGUI = LibStub("AceGUI-3.0")

  for index = 1, AceGUI:GetWidgetCount("EditBox") do
    local editBox = _G["AceGUI-3.0EditBox" .. index]
    local widget = editBox and editBox.obj
    local user = widget and widget:GetUserDataTable()
    local option = user and user.option

    if editBox and editBox:IsShown()
      and option
      and option.arg and option.arg.puiAuraSlotSpellID == displayID
    then
      widget:SetFocus()
      widget:HighlightText()
      return
    end
  end
end

local AURA_EDITOR_PARENT_UNITS = {
  pet = "player",
  targettarget = "target",
  focustarget = "focus",
}

local function UFCB_CreateCustomAuraEditor(getAuras, refresh, fixedDisplayID, unitKey, defaultAuras)
  local editor = {
    fixedDisplayID = fixedDisplayID,
    unitKey = unitKey,
    defaultAuras = defaultAuras,
  }

  function editor:GetDisplays()
    return ns.UFAuraFilters.NormalizeDisplays(getAuras())
  end

  function editor:GetSelectedID()
    local auras = getAuras()
    local displays = self:GetDisplays()
    if self.fixedDisplayID then
      return displays[self.fixedDisplayID] and self.fixedDisplayID or nil
    end

    local selectedID = auras.selectedCustomDisplayID
    if selectedID and displays[selectedID] then
      return selectedID
    end

    selectedID = ns.UFAuraFilters.BUILT_IN_DISPLAY_IDS.DEFAULT_BUFF

    auras.selectedCustomDisplayID = selectedID
    return selectedID
  end

  function editor:GetSelectedDisplay()
    local displays = self:GetDisplays()
    local selectedID = self:GetSelectedID()
    return selectedID and displays[selectedID]
  end

  function editor:SyncSelection()
    local display = self:GetSelectedDisplay()
    if display then
      getAuras().selectedCustomDisplayID = display.id
    end
  end

  function editor:GetDisplayPath(displayID)
    local parentKey = AURA_EDITOR_PARENT_UNITS[self.unitKey]
    local path = parentKey and { "unitframes", parentKey, self.unitKey, "auras", "customDisplays" }
      or { "unitframes", self.unitKey, "auras", "customDisplays" }
    local display = self:GetDisplays()[displayID]

    if display and display.builtInKey == "DEFAULT_BUFF" then
      path[#path + 1] = "buffs"
    elseif display and display.builtInKey == "DEFENSIVES_EXTERNALS" then
      path[#path + 1] = "defensives"
    elseif display and display.builtInKey == "IMPORTANT_BUFFS" then
      path[#path + 1] = "important"
    elseif display and display.builtInKey == "DEFAULT_DEBUFF" then
      path[#path + 1] = "debuffs"
    else
      path[#path + 1] = "display_" .. tostring(displayID)
    end

    return path
  end

  function editor:Refresh(rebuildOptions, targetPath, afterSelect, changeType, displayID)
    ns.UFPreview.RefreshAuraManagerPreview()

    if self.runtimeRefreshTimer then
      self.runtimeRefreshTimer:Cancel()
      self.runtimeRefreshTimer = nil
    end

    local request = {
      rebuildDB = true,
      auras = true,
      displayID = displayID,
      auraChange = changeType,
    }

    if rebuildOptions then
      refresh(request)
      Addon:NotifyOptionsTreeChanged("unitframes", targetPath or ns._PUIActiveOptionsPath, afterSelect)
      return
    end

    self.runtimeRefreshTimer = C_Timer.NewTimer(0.15, function()
      self.runtimeRefreshTimer = nil
      refresh(request)
    end)
  end

  function editor:GetOrderedDisplays(auraType, includeProtected)
    local output = {}

    for _, display in ipairs(ns.UFAuraFilters.GetSortedDisplays(self:GetDisplays())) do
      if display.auraType == auraType and (includeProtected or not display.protected) then
        output[#output + 1] = display
      end
    end

    return output
  end

  function editor:ReindexCategory(auraType)
    local baseOrder = auraType == "HARMFUL" and 1200 or 300

    for index, display in ipairs(self:GetOrderedDisplays(auraType, false)) do
      display.order = baseOrder + (index * 10)
    end
  end

  -- rebuildTab also rebuilds the options and opens that tab of the display.
  function editor:CommitDisplay(display, changeType, rebuildTab)
    ns.UFAuraFilters.NormalizeDisplay(display, display.id)
    self:SyncSelection()

    local targetPath
    if rebuildTab then
      targetPath = self:GetDisplayPath(display.id)
      targetPath[#targetPath + 1] = rebuildTab
    end

    self:Refresh(rebuildTab ~= nil, targetPath, nil, changeType, display.id)
  end

  function editor:CreateDisplay(displayType, auraType)
    if UFCB_BlockCombat() then
      return
    end

    local auras = getAuras()
    local ordered = self:GetOrderedDisplays(auraType, false)
    local displays = self:GetDisplays()
    local id = auras.nextCustomDisplayID or 1

    while displays[id] do
      id = id + 1
    end

    local baseOrder = auraType == "HARMFUL" and 1200 or 300
    local display = ns.UFAuraFilters.CreateDisplay(id)

    display.displayType = displayType
    display.auraType = auraType
    display.order = (ordered[#ordered] and ordered[#ordered].order or baseOrder) + 10

    display.name = (displayType == "slot" and "Aura Slot " or "Aura Group ") .. tostring(id)

    if displayType == "slot" then
      display.spellFilterMode = "WHITELIST"
      display.includeSpellIDs = {}
      display.excludeSpellIDs = {}
      display.maxIcons = 1
    end

    displays[id] = ns.UFAuraFilters.NormalizeDisplay(display, id)
    auras.nextCustomDisplayID = id + 1
    auras.selectedCustomDisplayID = id

    self:ReindexCategory(auraType)

    local afterSelect
    if displayType == "slot" then
      afterSelect = function()
        UFCB_FocusAuraSlotSpellID(id)
      end
    end

    local targetPath = self:GetDisplayPath(id)

    if displayType == "slot" then
      targetPath[#targetPath + 1] = "advanced"
    end

    self:Refresh(true, targetPath, afterSelect, "topology", id)
  end

  function editor:DeleteSelectedDisplay()
    if UFCB_BlockCombat() then
      return
    end

    local auras = getAuras()
    local displays = self:GetDisplays()
    local selectedID = self:GetSelectedID()
    local display = selectedID and displays[selectedID]
    if not display or display.protected then
      return
    end

    local auraType = display.auraType
    local remainingDisplays = {}

    for id, candidate in pairs(displays) do
      if id ~= selectedID then
        remainingDisplays[id] = candidate
      end
    end

    auras.customDisplays = remainingDisplays
    auras.selectedCustomDisplayID = nil
    self:ReindexCategory(auraType)

    local builtInIDs = ns.UFAuraFilters.BUILT_IN_DISPLAY_IDS
    local replacementID = auraType == "HARMFUL"
      and builtInIDs.DEFAULT_DEBUFF
      or builtInIDs.DEFAULT_BUFF

    auras.selectedCustomDisplayID = replacementID
    self:Refresh(true, self:GetDisplayPath(replacementID), nil, "topology", selectedID)
  end

  function editor:ResetSelectedDisplay()
    if UFCB_BlockCombat() then
      return
    end

    local auras = getAuras()
    local display = self:GetSelectedDisplay()

    if not display or not display.protected then
      return
    end

    local displayID = display.id

    if ns.UFAuraFilters.ResetBuiltInDisplay(auras, display.builtInKey, self.defaultAuras) then
      self:Refresh(true, self:GetDisplayPath(displayID), nil, "topology", displayID)
    end
  end

  return editor
end

-- What a change to an aura display affects. rebuildTab also rebuilds the options and opens that tab.
local AURA_STATE_CHANGE = { type = "state" }
local AURA_FILTER_CHANGE = { type = "filter" }
local AURA_FILTER_PAGE_CHANGE = { type = "filter", rebuildTab = "advanced" }
local AURA_LAYOUT_CHANGE = { type = "layout" }
local AURA_SORT_CHANGE = { type = "sort" }
local AURA_NAME_CHANGE = { type = "display", rebuildTab = "overview" }

-- Appearance settings that other aura displays share. One entry per group on the Advanced tab.
local AURA_APPEARANCE_GROUPS = {
  { group = "duration", title = "Duration text", key = "durationTextSize", name = "Font size", min = 6, max = 32 },
  { group = "stacks", title = "Stack text", key = "stackTextSize", name = "Font size", min = 6, max = 32 },
  { group = "border", title = "Border", key = "borderSize", name = "Thickness", min = 0, max = 8 },
  { group = "tooltips", title = "Tooltips", key = "tooltips", name = "Show tooltips" },
  { group = "swipe", title = "Cooldown swipe", key = "disableSwipe", name = "Hide swipe" },
  { group = "countdown", title = "Countdown", key = "disableCountdownText", name = "Hide countdown" },
}

local function UFCB_BuildAuraFilterArgs(options, display, builtInKey, isSlot)
  local isHarmful = display.auraType == "HARMFUL"
  local isDefaultDebuff = builtInKey == "DEFAULT_DEBUFF"
  local isCustomGroup = not isSlot and not isDefaultDebuff

  local function Toggle(key, option)
    option.refresh = AURA_FILTER_CHANGE
    return options:Toggle(key, option)
  end

  -- Boss auras and boss or role auras exclude each other.
  local function BossToggle(key, otherKey, name, order)
    return Toggle(key, {
      name = name, order = order,
      write = function(settings, value)
        settings[key] = value
        if value then settings[otherKey] = false end
      end,
    })
  end

  local args = {
    onlyPlayer = Toggle("onlyPlayer", {
      name = isHarmful and "Applied by me" or "Cast by me",
      desc = isHarmful and "Show only debuffs applied by you, your pet, or your vehicle."
        or "Show only buffs cast by you, your pet, or your vehicle.",
      order = 2,
    }),
    maxDuration = options:Range("maxDuration", {
      name = "Maximum duration", desc = "Set to 0 to disable the maximum-duration candidate filter.",
      order = 5, min = 0, max = 10800, refresh = AURA_FILTER_CHANGE,
    }),
  }

  if not isSlot then
    args.hidePermanent = Toggle("hidePermanent", { name = "Hide permanent auras", order = 6 })
    if isHarmful then
      args.hideSated = Toggle("hideSated", { name = "Hide Sated", desc = "Hides Bloodlust-style lockout debuffs.", order = 8 })
    else
      args.hideRaidBuff = Toggle("hideRaidBuff", {
        name = "Hide raid buff", desc = "Hides the core raid buff provided by your current class.", order = 7,
      })
    end
  end

  if isCustomGroup then
    local descriptions = UFCB_CUSTOM_AURA_FILTER_DESCRIPTIONS[display.auraType]

    args.filterPreset = options:Select("filterPreset", {
      name = "Base filter", order = 1, refresh = AURA_FILTER_CHANGE,
      desc = function(settings) return descriptions[settings.filterPreset] end,
      values = isHarmful and UFCB_CUSTOM_AURA_HARMFUL_FILTER_VALUES or UFCB_CUSTOM_AURA_HELPFUL_FILTER_VALUES,
    })
    args.filterGuide = {
      type = "description",
      name = function()
        return descriptions[options:GetValue("filterPreset")]
          .. "\n\nThe Base filter selects one Blizzard aura category. "
          .. args.onlyPlayer.name
          .. " and the other filters below narrow that result further. Use another Aura Group to show an additional category."
      end,
      order = 1.5,
      width = "full",
    }
    args.bossAura = BossToggle("bossAura", "bossOrRoleAura", "Only boss auras", 3)
    args.bossOrRoleAura = BossToggle("bossOrRoleAura", "bossAura", "Boss or role auras", 4)
  end

  return args
end

local function UFCB_BuildAuraSpellIDArgs(options, display, isSlot)
  local function SpellIDInput(key, option)
    option.width = "full"
    option.refresh = AURA_FILTER_CHANGE
    option.read = function(settings) return ns.UFAuraFilters.SpellIDsToText(settings[key]) end
    option.write = function(settings, value) settings[key] = ns.UFAuraFilters.NormalizeSpellIDs(value) end
    return options:Input(key, option)
  end

  local args = {}

  if display.auraType == "HARMFUL" then
    args.midnightWarning = {
      type = "description",
      name = "|TInterface\\DialogFrame\\UI-Dialog-Icon-AlertNew:16:16:0:0|t |cffffc107Midnight limitation:|r Harmful exact spell ID filters are evaluated by Blizzard's secure aura system. The editor can configure them, but cannot verify secret live aura identity in combat.",
      order = 1.5,
      width = "full",
    }
  end

  if isSlot then
    args.includeSpellIDs = SpellIDInput("includeSpellIDs", {
      arg = { puiAuraSlotSpellID = display.id },
      name = "Spell ID", desc = "Enter the single spell ID tracked by this Aura Slot.", order = 2,
    })
    return args
  end

  args.mode = options:Select("spellFilterMode", {
    name = "Spell ID filter mode", order = 1, values = UFCB_CUSTOM_AURA_FILTER_MODE_VALUES, refresh = AURA_FILTER_PAGE_CHANGE,
  })
  args.includeSpellIDs = SpellIDInput("includeSpellIDs", {
    name = "Whitelisted spell IDs", desc = "Enter spell IDs separated by commas, spaces or line breaks.", order = 2,
    disabled = function(settings)
      return settings.spellFilterMode ~= "WHITELIST" and settings.spellFilterMode ~= "BOTH"
    end,
  })
  args.excludeSpellIDs = SpellIDInput("excludeSpellIDs", {
    name = "Blacklisted spell IDs",
    desc = "Enter spell IDs separated by commas, spaces or line breaks. A spell ID present in both lists is excluded.",
    order = 3,
    disabled = function(settings)
      return settings.spellFilterMode ~= "BLACKLIST" and settings.spellFilterMode ~= "BOTH"
    end,
  })

  return args
end

local function UFCB_BuildAuraBlacklistArgs(options, unitKey)
  local unitLabel = unitKey == "boss" and "boss frames" or unitKey

  local function GetSpellValues(settings)
    local values = {}

    for spellID in pairs(settings.excludeSpellIDs) do
      local spellName = C_Spell.GetSpellName(spellID)
      values[spellID] = spellName and (spellName .. " (" .. spellID .. ")") or tostring(spellID)
    end

    return values
  end

  local function ReadNothing() end

  return {
    enabled = options:Toggle("spellFilterMode", {
      name = "Enable blacklist", desc = "Enable blacklisting debuffs on the " .. unitLabel .. ".", order = 1,
      refresh = AURA_FILTER_PAGE_CHANGE,
      read = function(settings) return settings.spellFilterMode == "BLACKLIST" end,
      write = function(settings, enabled) settings.spellFilterMode = enabled and "BLACKLIST" or "NONE" end,
    }),
    addSpellID = options:Input("excludeSpellIDs", {
      name = "Add Spell ID", desc = "Add a Spell ID to this frame's blacklist.", order = 2, width = "full",
      refresh = AURA_FILTER_PAGE_CHANGE,
      disabled = function(settings) return settings.spellFilterMode ~= "BLACKLIST" end,
      validate = function(_, value)
        local spellID = tonumber(value)
        if spellID and spellID > 0 and spellID == math.floor(spellID) then
          return true
        end

        return "Enter a whole Spell ID."
      end,
      read = ReadNothing,
      write = function(settings, value) settings.excludeSpellIDs[tonumber(value)] = true end,
    }),
    spellIDHelp = {
      type = "description",
      name = "While this window is open, mouse over a debuff on the " .. unitLabel .. " to see its spell ID.",
      order = 3,
      width = "full",
    },
    removeSpellID = options:Select("excludeSpellIDs", {
      name = "Remove blacklisted spell",
      desc = "View the spells blacklisted for this frame and select one to remove it.",
      order = 4, width = "full",
      refresh = AURA_FILTER_PAGE_CHANGE,
      values = GetSpellValues,
      disabled = function(settings) return next(settings.excludeSpellIDs) == nil end,
      confirm = function(_, spellID)
        return "Remove " .. GetSpellValues(options.owner.Get())[spellID] .. " from this frame's blacklist?"
      end,
      read = ReadNothing,
      write = function(settings, spellID) settings.excludeSpellIDs[spellID] = nil end,
    }),
  }
end

local function UFCB_BuildAuraDisplayTabs(getAuras, refresh, displayID, defaultAuras, unitKey)
  local editor = UFCB_CreateCustomAuraEditor(getAuras, refresh, displayID, unitKey, defaultAuras)
  local display = editor:GetSelectedDisplay()
  local builtInKey = display.builtInKey
  local isSlot = display.displayType == "slot"
  local isDefensives = builtInKey == "DEFENSIVES_EXTERNALS"
  local isDefaultDebuff = builtInKey == "DEFAULT_DEBUFF"
  -- The default groups hold the appearance that the other displays share.
  local isAppearanceOwner = isDefaultDebuff or builtInKey == "DEFAULT_BUFF"

  local function GetDisplay()
    local settings = editor:GetSelectedDisplay()
    if settings then
      editor:SyncSelection()
    end
    return settings
  end

  local options = UFCB_NewBuilder(GetDisplay, function(change, settings)
    editor:CommitDisplay(settings, change.type, change.rebuildTab)
  end)

  local appearance = UFCB_NewBuilder(GetDisplay, function(_, settings)
    editor:CommitDisplay(settings, isAppearanceOwner and "sharedAppearance" or "appearance")
  end)

  local function GetAppearanceStore(settings)
    if isAppearanceOwner then
      settings.appearance = settings.appearance or {}
      return settings.appearance
    end

    return settings.appearanceOverrides
  end

  local function ReadAppearance(key)
    return function(settings)
      local value = GetAppearanceStore(settings)[key]
      if value == nil then
        value = ns.UFAuraFilters.BuildEffectiveAppearance(getAuras(), settings)[key]
      end
      return value
    end
  end

  local function AppearanceOption(optionType, key, option)
    option.read = ReadAppearance(key)
    option.write = function(settings, value) GetAppearanceStore(settings)[key] = value end
    return appearance[optionType](appearance, key, option)
  end

  local function BuildAppearanceGroup(definition, order)
    local key = definition.key

    local function IsInherited(settings)
      return GetAppearanceStore(settings)[key] == nil
    end

    local option = {
      name = definition.name, order = 10, min = definition.min, max = definition.max,
      disabled = not isAppearanceOwner and IsInherited or nil,
    }
    local args = { value = AppearanceOption(definition.min and "Range" or "Toggle", key, option) }

    if not isAppearanceOwner then
      args.override = appearance:Toggle(key, {
        name = "Override shared setting", order = 20,
        read = function(settings) return not IsInherited(settings) end,
        write = function(settings, enabled)
          local value
          if enabled then
            value = ReadAppearance(key)(settings)
          end
          settings.appearanceOverrides[key] = value
        end,
      })
    end

    return UFCB_BuildFixedGroup(definition.title, 10 + order, args, 0.5)
  end

  local function LayoutRange(key, name, order, min, max)
    return options:Range(key, { name = name, order = order, min = min, max = max, refresh = AURA_LAYOUT_CHANGE })
  end

  local function LayoutSelect(key, name, order, values, desc)
    return options:Select(key, { name = name, desc = desc, order = order, values = values, refresh = AURA_LAYOUT_CHANGE })
  end

  local general = {
    enabled = options:Toggle("enabled", { name = "Enabled", order = 1, refresh = AURA_STATE_CHANGE }),
  }

  if isDefensives then
    general.showDefensives = options:Toggle("showDefensives", { name = "Show defensives", order = 1.1, refresh = AURA_STATE_CHANGE })
    general.showExternals = options:Toggle("showExternals", { name = "Show externals", order = 1.2, refresh = AURA_STATE_CHANGE })
  else
    general.auraType = {
      type = "select",
      name = "Aura type",
      desc = "Helpful and Harmful displays cannot be converted after creation.",
      order = 4,
      values = UFCB_CUSTOM_AURA_TYPE_VALUES,
      disabled = true,
      get = function() return display.auraType end,
    }
  end

  local description = builtInKey == "CROWD_CONTROL" and "Shows the crowd-control debuff with the longest time remaining."
    or builtInKey == "IMPORTANT_BUFFS" and "Shows major offensive cooldown buffs. Big defensives and external defensives stay in their separate tracker."
  if description then
    general.description = { type = "description", name = description, order = 1.3, width = "full" }
  end

  if display.protected then
    general.reset = {
      type = "execute",
      name = "Reset to default",
      confirm = true,
      confirmText = "Restore this section to its default settings?",
      desc = "Restore this built-in aura display to the current PleebUI defaults for this frame type.",
      order = 2,
      width = 0.8,
      func = function() editor:ResetSelectedDisplay() end,
    }
  else
    general.rename = options:Input("name", {
      name = "Display name", desc = "Give this Aura Group or Aura Slot a recognizable name.", order = 0.5, width = "full",
      refresh = AURA_NAME_CHANGE,
      write = function(settings, value) settings.name = strtrim(value) end,
    })
    general.delete = {
      type = "execute",
      name = isSlot and "Delete Aura Slot" or "Delete Aura Group",
      desc = "Permanently delete this custom aura display.",
      order = 2,
      width = 0.8,
      func = function() editor:DeleteSelectedDisplay() end,
    }
  end

  local overview = { display = InlineGroup("General", isSlot and 20 or 10, general) }
  local advanced = {}

  if isDefensives then
    overview.defensiveAppearance = InlineGroup("Appearance", 5, {
      iconSize = LayoutRange("iconSize", "Icon size", 1, 8, 64),
      tooltips = AppearanceOption("Toggle", "tooltips", {
        name = "Show tooltips", order = 2, disabled = function() return getAuras().tooltips == false end,
      }),
    })
    overview.defensiveLayout = InlineGroup("Position and layout", 30, {
      spacing = LayoutRange("spacing", "Spacing", 1, 0, 20),
      anchorPoint = options:Select("anchorPoint", {
        name = "Anchor", order = 2, values = TEXT_ANCHOR_VALUES, refresh = AURA_LAYOUT_CHANGE,
        write = function(settings, value) settings.anchorPoint, settings.relativePoint = value, value end,
      }),
      xOffset = LayoutRange("xOffset", "X offset", 3, -300, 300),
      yOffset = LayoutRange("yOffset", "Y offset", 4, -300, 300),
    })
  else
    overview.iconSize = InlineGroup("Size", 5, { iconSize = LayoutRange("iconSize", "Icon size", 0.5, 8, 64) })
    overview.layout = InlineGroup("Position and layout", 30, {
      anchorPoint = LayoutSelect("anchorPoint", "Aura group point", 2, TEXT_ANCHOR_VALUES,
        "The point on the aura group that is attached to the unit frame point below."),
      relativePoint = LayoutSelect("relativePoint", "Unit frame point", 2.1, TEXT_ANCHOR_VALUES,
        "The point on the unit frame that the aura group is attached to."),
      xOffset = LayoutRange("xOffset", "X offset", 3, -300, 300),
      yOffset = LayoutRange("yOffset", "Y offset", 4, -300, 300),
    })

    for order, definition in ipairs(AURA_APPEARANCE_GROUPS) do
      advanced[definition.group] = BuildAppearanceGroup(definition, order)
    end
  end

  if not isSlot then
    -- Boss auras get their own limit next to your own debuffs.
    local function HasTwoCategories(settings)
      return isDefaultDebuff and settings.includeBossAuras == true and settings.onlyPlayer == true
    end

    local layout = overview.layout.args
    layout.maxIcons = options:Range("maxIcons", {
      name = function(settings)
        return HasTwoCategories(settings) and "Maximum auras per category" or "Maximum auras"
      end,
      desc = function(settings)
        if HasTwoCategories(settings) then
          return "Sets the separate limits for player-applied debuffs and boss or encounter debuffs."
        end

        return "Party and Raid use Icon size × Maximum auras for maximumLineSize. Player, Target, Focus and Boss use the unit-frame width."
      end,
      order = 6, min = 1, max = 40, refresh = AURA_LAYOUT_CHANGE,
    })
    layout.spacing = LayoutRange("spacing", "Icon spacing", 7, 0, 20)
    layout.growthX = LayoutSelect("growthX", "Horizontal growth", 8, UFCB_AURA_GROWTH_X_VALUES)
    layout.growthY = LayoutSelect("growthY", "Vertical growth", 9, UFCB_AURA_GROWTH_Y_VALUES)

    advanced.sorting = InlineGroup("Sorting", 50, {
      sortMethod = options:Select("sortMethod", {
        name = "Sort method", order = 10, width = "relative", relWidth = 0.5,
        values = UFCB_AURA_SORT_METHOD_VALUES, refresh = AURA_SORT_CHANGE,
      }),
      sortDirection = options:Select("sortDirection", {
        name = "Sort direction", order = 11, width = "relative", relWidth = 0.5,
        values = UFCB_AURA_SORT_DIRECTION_VALUES, refresh = AURA_SORT_CHANGE,
      }),
    })
  end

  -- The other built-in slots have a fixed filter.
  if not isSlot or not builtInKey then
    general.displayType = {
      type = "select",
      name = "Type",
      desc = "The display type is fixed when the display is created.",
      order = 3,
      values = UFCB_CUSTOM_AURA_DISPLAY_TYPE_VALUES,
      disabled = true,
      get = function() return display.displayType end,
    }
    advanced.regularFilters = InlineGroup("Filtering", 25, UFCB_BuildAuraFilterArgs(options, display, builtInKey, isSlot))
    if not isDefaultDebuff then
      advanced.spellIDs = InlineGroup(isSlot and "Tracked aura" or "Spell ID filtering", isSlot and 10 or 20,
        UFCB_BuildAuraSpellIDArgs(options, display, isSlot))
    elseif unitKey == "target" or unitKey == "focus" or unitKey == "boss" then
      advanced.blacklist = InlineGroup("Blacklist", 27, UFCB_BuildAuraBlacklistArgs(options, unitKey))
      advanced.blacklist.desc = "Add Spell IDs to this frame's Default Debuffs blacklist."
    end
  end

  return {
    overview = { type = "group", name = "Overview", order = 1, args = overview },
    advanced = not isDefensives and { type = "group", name = "Advanced", order = 2, args = advanced } or nil,
  }
end

local function UFCB_GetAuraManagerTreeLabel(display)
  local amount = display.displayType == "slot" and "1 aura" or display.maxIcons .. " auras"

  return display.name .. " - " .. TEXT_ANCHOR_VALUES[display.anchorPoint] .. " / " .. amount
end

local function UFCB_BuildAuraManagerTreeArgs(getAuras, refresh, defaultAuras, unitKey)
  local editor = UFCB_CreateCustomAuraEditor(getAuras, refresh, nil, nil, defaultAuras)
  local displays = editor:GetDisplays()
  local builtInIDs = ns.UFAuraFilters.BUILT_IN_DISPLAY_IDS
  local tree = {}

  local function AddPage(key, displayID, name, order)
    if not displays[displayID] then return end

    tree[key] = {
      type = "group",
      name = name,
      order = order,
      childGroups = "tab",
      args = UFCB_BuildAuraDisplayTabs(getAuras, refresh, displayID, defaultAuras, unitKey),
    }
  end

  AddPage("buffs", builtInIDs.DEFAULT_BUFF, "Default Buffs", 1)
  AddPage("defensives", builtInIDs.DEFENSIVES_EXTERNALS, "Defensives and Externals", 2)
  AddPage("important", builtInIDs.IMPORTANT_BUFFS, "Offensive Cooldowns", 3)
  AddPage("debuffs", builtInIDs.DEFAULT_DEBUFF, "Default Debuffs", 1000)

  for index, displayID in ipairs({ builtInIDs.CROWD_CONTROL, builtInIDs.ARMOR_DEBUFF }) do
    local display = displays[displayID]
    if display then
      AddPage("display_" .. displayID, displayID, display.name, 1000 + index)
    end
  end

  for _, auraType in ipairs({ "HELPFUL", "HARMFUL" }) do
    for _, display in ipairs(editor:GetOrderedDisplays(auraType, false)) do
      local displayID = display.id

      AddPage("display_" .. displayID, displayID, function()
        local current = editor:GetDisplays()[displayID]
        return current and UFCB_GetAuraManagerTreeLabel(current) or "Aura display"
      end, display.order)
    end
  end

  return tree
end

-- opts.AddGeneralArgs(args, options) is optional and adds options to the General tab.
local function UFCB_BuildAuraTabs(opts)
  local options = UFCB_NewBuilder(opts.getAuras, function() opts.refresh() end)
  local general = UFCB_BuildAuraGeneralArgs(options)
  if opts.AddGeneralArgs then
    opts.AddGeneralArgs(general, options)
  end

  return {
    general = { type = "group", name = "General", order = 1, args = general },
    customDisplays = {
      type = "group",
      name = "Aura Manager",
      order = 2,
      childGroups = "tree",
      args = UFCB_BuildAuraManagerTreeArgs(opts.getAuras, opts.refresh, opts.defaults, opts.unitKey),
    },
  }
end

local function UFCB_BuildUnitAurasArgs(unitKey)
  return UFCB_BuildAuraTabs({
    getAuras = function()
      return UF:GetConfigUnit(unitKey).auras
    end,
    refresh = function(flags)
      flags = flags or {}
      flags.unit = unitKey
      UFCB_RefreshUFAuras(flags)
    end,
    defaults = UF:GetDefaultUnitConfig(unitKey).auras,
    unitKey = unitKey,
  })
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

local GROUPED_GENERAL_COMMON_RESET_KEYS = {
  enabled = true,
  width = true,
  height = true,
  powerHeight = true,
  borderSize = true,
  useClassColor = true,
  healthTexture = true,
  powerTexture = true,
  absorbTexture = true,
  threatIndicator = true,
}

local PARTY_GENERAL_RESET_KEYS = {
  showMissingBuffs = true,
  missingBuffsThornsOnTanks = true,
  hideInRaid = true,
  showPlayer = true,
  showSolo = true,
  orientation = true,
  growthY = true,
  spacing = true,
  groupBy = true,
  sortDir = true,
  roleSortOrder = true,
  showRaidRoleStrip = true,
  raidRoleStripPosition = true,
  raidRoleStripXOffset = true,
  raidRoleStripYOffset = true,
  raidRoleStripSize = true,
  showLeader = true,
  showRoleIcon = true,
  roleIconPosition = true,
  roleIconXOffset = true,
  roleIconYOffset = true,
  roleIconSize = true,
  showRaidTarget = true,
  raidTargetAnchorPoint = true,
  raidTargetXOffset = true,
  raidTargetYOffset = true,
  raidTargetSize = true,
  showReadyCheck = true,
  showSummon = true,
  showInCombat = true,
  showCombatRes = true,
  showPhase = true,
  statusIconSize = true,
}

local RAID_GENERAL_RESET_KEYS = {
  showMissingBuffs = true,
  missingBuffsThornsOnTanks = true,
  hideBlizzard = true,
  enableMainTankFrames = true,
  growthDirection = true,
  rowSpacing = true,
  columnSpacing = true,
  lockMembersToGroup = true,
  groupSortOrientation = true,
  showGroupNumbers = true,
  enabledGroups = true,
  sortOrder = true,
  sortDir = true,
  roleSortOrder = true,
  numGroups = true,
  unitsPerColumn = true,
}

local GROUPED_GENERAL_COLOR_RESET_KEYS = {
  healthBar = true,
  healthMissing = true,
}

local FRAME_ORIENTATION_VALUES = {
  VERTICAL = "Vertical",
  HORIZONTAL = "Horizontal",
}

local ROLE_SORT_ORDER_VALUES = {
  ["TANK,DAMAGER,HEALER,NONE"] = "Tank → DPS → Healer",
  ["TANK,HEALER,DAMAGER,NONE"] = "Tank → Healer → DPS",
  ["DAMAGER,TANK,HEALER,NONE"] = "DPS → Tank → Healer",
  ["DAMAGER,HEALER,TANK,NONE"] = "DPS → Healer → Tank",
  ["HEALER,TANK,DAMAGER,NONE"] = "Healer → Tank → DPS",
  ["HEALER,DAMAGER,TANK,NONE"] = "Healer → DPS → Tank",
}

local SORT_DIRECTION_VALUES = {
  ASC = "Ascending",
  DESC = "Descending",
}

local LAYOUT_REFRESH = { layout = true }
local VISIBILITY_REFRESH = { visibility = true }
local RESIZE_REFRESH = { resize = true }

local function UFCB_GetGroupedDefaults(kind)
  return (kind == "raid" and ns.UFDefaults.GetRaidDefaults() or ns.UFDefaults.GetPartyDefaults()).profile
end

local function UFCB_BuildGroupedResetOption(kind)
  local isRaid = kind == "raid"
  local defaults = UFCB_GetGroupedDefaults(kind)

  local function ApplyDefaults(reloadAfterReset)
    local db = UFCB_GetGroupedDB(kind)

    for _, keys in ipairs({ GROUPED_GENERAL_COMMON_RESET_KEYS, isRaid and RAID_GENERAL_RESET_KEYS or PARTY_GENERAL_RESET_KEYS }) do
      for key in pairs(keys) do
        db[key] = CopyValue(defaults[key])
      end
    end

    for key in pairs(GROUPED_GENERAL_COLOR_RESET_KEYS) do
      db.colors[key] = CopyValue(defaults.colors[key])
    end

    local party = UFCB_GetGroupedModule("party")
    local resetArenaLayout = not ns.Client.IsForever and party.db.profile.usePartyFramesInArena == true
    if resetArenaLayout then
      party.db.profile.usePartyFramesInArena = false
    end

    if reloadAfterReset then return end

    if resetArenaLayout and isRaid and party:IsEnabled() then
      party:RefreshRoster()
    end
    UFCB_GetGroupedModule(kind):SafeRefresh()
    UFCB_RefreshGroupedTestPreview(kind)
    ns.OptionsLifecycle.RefreshModel({ "unitframes" })
  end

  local resetScope = isRaid
    and "Restore raid frame activation, layout, textures, health colors, threat indicator and group settings to defaults."
    or "Restore party frame activation, layout, textures, health colors, visibility conditions and group indicators to defaults."
  local resetArenaDescription = ns.Client.IsForever and "" or " This also resets the shared arena layout setting."
  local resetDescription = resetScope .. resetArenaDescription
    .. " Text, auras, cast bar, portrait and range opacity settings stay unchanged."

  return {
    type = "execute",
    name = "Reset layout and core settings",
    confirm = false,
    desc = resetDescription,
    order = 900,
    width = 0.8,
    func = function()
      if UFCB_BlockCombat() then return end

      local db = UFCB_GetGroupedDB(kind)
      local requiresReload = db.enabled ~= defaults.enabled
        or (isRaid and db.hideBlizzard ~= defaults.hideBlizzard)
        or (not isRaid and db.showPlayer ~= defaults.showPlayer)

      Addon:PUI_ConfirmAction({
        title = "Reset " .. kind .. " layout and core settings",
        text = resetDescription .. (requiresReload and "\n\nThis will reload the UI." or ""),
        yesText = requiresReload and "Reset + Reload" or "Reset",
        reloadUI = requiresReload,
        onYes = function()
          if UFCB_BlockCombat() then return end
          ApplyDefaults(requiresReload)
        end,
      })
    end,
  }
end

local function UFCB_ConfirmBlizzardRaidFramesHidden(_, value)
  if UFCB_BlockCombat() then
    ns.OptionsLifecycle.RefreshModel({ "unitframes" })
    return
  end

  value = value == true

  if UFCB_GetGroupedDB("raid").hideBlizzard == value then
    return
  end

  Addon:PUI_ConfirmAction({
    title = "Reload required",
    text = "Changing Blizzard raid frames requires reloading the UI.",
    yesText = "Apply + Reload",
    reloadUI = true,
    onYes = function()
      UFCB_GetGroupedDB("raid").hideBlizzard = value
    end,
    onNo = function()
      ns.OptionsLifecycle.RefreshModel({ "unitframes" })
    end,
  })
end

local function UFCB_AddPartyLayoutArgs(args, options)
  local function IsSortedByRole(db)
    return db.groupBy == "ROLE"
  end

  args.core.args.showSelfInParty = options:Toggle("showPlayer", {
    name = "Show self in party", order = 5, refresh = VISIBILITY_REFRESH,
  })
  args.arrangement = UFCB_BuildFixedGroup("Arrangement", 50, {
    orientation = options:Select("orientation", { name = "Orientation", order = 4, values = FRAME_ORIENTATION_VALUES }),
    growthY = options:Select("growthY", {
      name = "Vertical growth", order = 5, values = { DOWN = "Down", UP = "Up" },
      disabled = function(db) return db.orientation == "HORIZONTAL" end,
    }),
    spacing = options:Range("spacing", { name = "Spacing", order = 6, min = 0, max = 40 }),
  })
  args.sorting = UFCB_BuildFixedGroup("Sorting", 51, {
    groupBy = options:Select("groupBy", {
      name = "Group by", order = 1, values = { INDEX = "Index", NAME = "Name", ROLE = "Role" }, refresh = LAYOUT_REFRESH,
    }),
    roleSortOrder = options:Select("roleSortOrder", {
      name = "Role order", order = 2, values = ROLE_SORT_ORDER_VALUES, refresh = LAYOUT_REFRESH,
      hidden = function(db) return not IsSortedByRole(db) end,
    }),
    sortDir = options:Select("sortDir", {
      name = "Sort direction", order = 3, values = SORT_DIRECTION_VALUES, refresh = LAYOUT_REFRESH, disabled = IsSortedByRole,
    }),
  })
  args.conditions = InlineGroup("Visibility", 60, {
    showSolo = options:Toggle("showSolo", {
      name = "Show party while solo", desc = "Show party frames while you are not in a group.", order = 5.5, refresh = VISIBILITY_REFRESH,
    }),
    hideInRaid = options:Toggle("hideInRaid", { name = "Hide in raid", order = 6, default = true, refresh = VISIBILITY_REFRESH }),
  })
end

local function UFCB_AddRaidLayoutArgs(args, options)
  local function IsFlatGrid(db)
    return db.lockMembersToGroup == false
  end

  local function IsSortedByRole(db)
    return db.sortOrder == "ROLE"
  end

  args.core.args.hideBlizzard = options:Toggle("hideBlizzard", {
    name = "Hide Blizzard raid frames (reload required)", order = 2,
    desc = "Fully disables Blizzard raid frames. Requires a UI reload.",
  })
  args.core.args.hideBlizzard.set = UFCB_ConfirmBlizzardRaidFramesHidden
  args.core.args.enableMainTankFrames = options:Toggle("enableMainTankFrames", {
    name = "Enable Main Tank Frames", order = 2.5, refresh = VISIBILITY_REFRESH,
  })
  args.arrangement = UFCB_BuildFixedGroup("Arrangement", 50, {
    growthDirection = options:Select("growthDirection", {
      name = "Growth direction", order = 4,
      values = {
        RIGHT_DOWN = "Right then down",
        LEFT_DOWN = "Left then down",
        RIGHT_UP = "Right then up",
        LEFT_UP = "Left then up",
      },
    }),
    rowSpacing = options:Range("rowSpacing", { name = "Row spacing", order = 5, min = 0, max = 20 }),
    columnSpacing = options:Range("columnSpacing", { name = "Column spacing", order = 6, min = 0, max = 20 }),
  })

  local displayGroups = {}
  for index = 1, 8 do
    displayGroups["group" .. index] = options:Toggle("enabledGroups", {
      name = tostring(index), order = index, width = "normal", default = true, refresh = LAYOUT_REFRESH,
      read = function(db)
        local enabledGroups = db.enabledGroups
        if not enabledGroups then return nil end
        local shown = enabledGroups[index]
        if shown == nil then
          shown = enabledGroups[tostring(index)]
        end
        return shown
      end,
      write = function(db, value)
        db.enabledGroups = db.enabledGroups or {}
        db.enabledGroups[index] = value
      end,
    })
  end

  args.groupLayout = UFCB_BuildFixedGroup("Raid groups", 52, {
    sortPerGroup = options:Toggle("lockMembersToGroup", {
      name = "Sort per Group", order = 1, default = true, refresh = LAYOUT_REFRESH,
      desc = "Keep raid members in their own raid groups instead of filling one flat grid.",
    }),
    groupSortOrientation = options:Select("groupSortOrientation", {
      name = "Group Orientation", order = 2, values = FRAME_ORIENTATION_VALUES, refresh = LAYOUT_REFRESH, disabled = IsFlatGrid,
    }),
    showGroupNumbers = options:Toggle("showGroupNumbers", {
      name = "Show group numbers", order = 3, default = true, refresh = LAYOUT_REFRESH, disabled = IsFlatGrid,
      desc = "Label each raid group when Sort per Group is enabled.",
    }),
    displayGroups = {
      type = "group",
      name = "Display groups",
      order = 4,
      inline = true,
      disabled = options:Condition(IsFlatGrid),
      args = displayGroups,
    },
  })
  args.layout = UFCB_BuildFixedGroup("Sorting", 53, {
    sortOrder = options:Select("sortOrder", {
      name = "Sort method", order = 1, values = { INDEX = "Group order", NAME = "Name", ROLE = "Role" },
    }),
    roleSortOrder = options:Select("roleSortOrder", {
      name = "Role order", order = 2, values = ROLE_SORT_ORDER_VALUES, refresh = LAYOUT_REFRESH,
      hidden = function(db) return not IsSortedByRole(db) end,
    }),
    sortDirection = options:Select("sortDir", {
      name = "Sort direction", order = 3, values = SORT_DIRECTION_VALUES, disabled = IsSortedByRole,
    }),
    numGroups = options:Range("numGroups", {
      name = "Groups", order = 4, min = 1, max = ns.UFLayout.GetRaidMaxAllowedGroups(), refresh = LAYOUT_REFRESH,
      read = ns.UFLayout.GetRaidEffectiveNumGroups,
    }),
    unitsPerColumn = options:Range("unitsPerColumn", {
      name = "Units per column", order = 5, min = 1, max = 5,
      disabled = function(db) return not IsFlatGrid(db) end,
    }),
  })
end

local function UFCB_BuildGroupedLayoutArgs(kind)
  local isRaid = kind == "raid"
  local options = UFCB_NewGroupedBuilder(kind, { appearance = true })
  local colors = UFCB_NewGroupedBuilder(kind, nil, "colors")

  local function Texture(key, name, order, read)
    return UFCB_BuildTextureSelect(options, key, { name = name, order = order, read = read, refresh = { textures = true } })
  end

  local args = {
    core = InlineGroup("Feature", 1, {
      reset = UFCB_BuildGroupedResetOption(kind),
      enabled = {
        type = "toggle",
        name = isRaid and "Enable raid frames (reload required)" or "Enable party frames (reload required)",
        desc = "Changing this setting requires a UI reload.",
        order = 1,
        get = function() return UFCB_GetGroupedFramesEnabled(kind) end,
        set = function(_, value) UFCB_SetGroupedModuleEnabled(kind, value) end,
      },
      usePartyFramesInArena = UFCB_BuildArenaPartyToggle(4),
    }),
    size = UFCB_BuildFixedGroup("Size", 10, {
      width = options:Range("width", { name = "Width", order = 1, min = isRaid and 40 or 80, max = 400, refresh = RESIZE_REFRESH }),
      height = options:Range("height", { name = "Height", order = 2, min = 12, max = 80, refresh = RESIZE_REFRESH }),
    }),
    health = UFCB_BuildFixedGroup("Health bar", 20, {
      useClassColor = options:Toggle("useClassColor", {
        name = "Use class color", order = 1, default = true, refresh = { healthColor = true },
      }),
      color = colors:Color("healthBar", {
        name = "Color", order = 2, hasAlpha = false, refresh = { healthColor = true },
        hidden = function() return UFCB_GetGroupedDB(kind).useClassColor ~= false end,
      }),
      backgroundColor = colors:Color("healthMissing", {
        name = "Background color", order = 3, refresh = { healthMissingColor = true },
      }),
    }),
    power = UFCB_BuildFixedGroup("Power bar", 30, {
      hidePower = options:Toggle("showPower", {
        name = "Hide power", desc = "Hide the power bar and its text.", order = 0.5, refresh = { power = true },
        read = function(db) return db.showPower == false end,
        write = function(db, hide) db.showPower = not hide end,
      }),
      height = options:Range("powerHeight", { name = "Height", order = 3, min = 0, max = 20, refresh = { power = true } }),
      backgroundColor = colors:Color("powerMissing", {
        name = "Background color", order = 2, refresh = { powerMissingColor = true },
      }),
    }),
    textures = UFCB_BuildFixedGroup("Textures", 40, {
      healthTexture = Texture("healthTexture", "Health texture", 10),
      powerTexture = Texture("powerTexture", "Power texture", 20),
      absorbTexture = Texture("absorbTexture", "Absorb texture", 30, function(db)
        return db.absorbTexture or db.healthTexture
      end),
    }),
    border = UFCB_BuildFixedGroup("Border", 45, {
      thickness = options:Range("borderSize", { name = "Thickness", order = 4, min = 0, max = 8, refresh = RESIZE_REFRESH }),
    }),
    range = InlineGroup("Range", 70, {
      opacity = UFCB_NewGroupedBuilder(kind, { range = true }, "range"):Range("outOfRangeAlpha", {
        name = "Out-of-range opacity", order = 10, min = 0, max = 1, step = 0.05, isPercent = true,
      }),
    }),
  }

  if isRaid then
    UFCB_AddRaidLayoutArgs(args, options)
  else
    UFCB_AddPartyLayoutArgs(args, options)
  end

  return args
end

-- A group with a toggle, position, offsets and size for one indicator icon.
-- keys holds the saved keys, which are also the option keys.
local function UFCB_BuildIndicatorIconGroup(options, name, order, keys, refresh, maxSize)
  local function IsOff(db)
    return db[keys.show] == false
  end

  local function Range(key, label, rangeOrder, min, max)
    return options:Range(key, { name = label, order = rangeOrder, min = min, max = max, refresh = refresh, disabled = IsOff })
  end

  return InlineGroup(name, order, {
    [keys.show] = options:Toggle(keys.show, { name = "Toggle", order = 1, default = true, refresh = refresh }),
    [keys.anchor] = options:Select(keys.anchor, {
      name = "Anchor Point", order = 2, values = TEXT_ANCHOR_VALUES, refresh = refresh, disabled = IsOff,
    }),
    [keys.offsetX] = Range(keys.offsetX, "X offset", 3, -64, 64),
    [keys.offsetY] = Range(keys.offsetY, "Y offset", 4, -64, 64),
    [keys.size] = Range(keys.size, "Size", 5, 8, maxSize),
  })
end

local function UFCB_BuildGroupedIndicatorArgs(kind)
  local options = UFCB_NewGroupedBuilder(kind, { indicators = true, indicatorStatus = true })
  local threat = UFCB_NewGroupedBuilder(kind, { threat = true }, "threatIndicator")
  local roleStripRefresh = { indicators = true, indicatorRaidRoleStrip = true }

  local function IsThreatOff(indicator)
    return indicator.enabled == false
  end

  local function StatusToggle(key, name, order)
    return options:Toggle(key, { name = name, order = order, default = true })
  end

  local function RoleStripToggle(key, name, order)
    return options:Toggle(key, {
      name = name, order = order, default = true, refresh = roleStripRefresh,
      disabled = function(db) return db.showRaidRoleStrip == false end,
    })
  end

  local raidRoleStrip = UFCB_BuildIndicatorIconGroup(options, "Raid role strip", 1, {
    show = "showRaidRoleStrip", anchor = "raidRoleStripPosition",
    offsetX = "raidRoleStripXOffset", offsetY = "raidRoleStripYOffset", size = "raidRoleStripSize",
  }, roleStripRefresh, 32)
  raidRoleStrip.args.showLeader = RoleStripToggle("showLeader", "Show leader", 6)
  if kind == "raid" then
    raidRoleStrip.args.showRaidAssistant = RoleStripToggle("showRaidAssistant", "Show raid assistant", 7)
    raidRoleStrip.args.showMainTank = RoleStripToggle("showMainTank", "Show main tank", 8)
    raidRoleStrip.args.showMainAssist = RoleStripToggle("showMainAssist", "Show main assist", 9)
  end

  local args = {
    helper = {
      type = "description",
      name = "Configure aggro, role, raid target, ready check, combat, resurrection, and phase indicators.",
      order = 0,
      fontSize = "medium",
    },
    aggro = UFCB_BuildFixedGroup("Aggro indicator", 0.5, {
      enabled = threat:Toggle("enabled", { name = "Enable", order = 0.1, default = true }),
      style = threat:Select("style", {
        name = "Style", order = 0.2, values = THREAT_INDICATOR_STYLE_VALUES, disabled = IsThreatOff,
      }),
      thickness = threat:Range("borderSize", { name = "Border thickness", order = 0.3, min = 0, max = 12, disabled = IsThreatOff }),
    }),
    raidRoleStrip = raidRoleStrip,
    roleIcon = UFCB_BuildIndicatorIconGroup(options, "Group role icon", 2, {
      show = "showRoleIcon", anchor = "roleIconPosition",
      offsetX = "roleIconXOffset", offsetY = "roleIconYOffset", size = "roleIconSize",
    }, { indicators = true, indicatorGroupRole = true }, 32),
    raidMarker = UFCB_BuildIndicatorIconGroup(options, "Raid marker", 3, {
      show = "showRaidTarget", anchor = "raidTargetAnchorPoint",
      offsetX = "raidTargetXOffset", offsetY = "raidTargetYOffset", size = "raidTargetSize",
    }, { indicators = true, indicatorRaidTarget = true }, 60),
    remainingIndicators = InlineGroup("Remaining indicators", 4, {
      showReadyCheck = StatusToggle("showReadyCheck", "Show ready check", 1),
      showSummon = StatusToggle("showSummon", "Show summon", 2),
      showInCombat = StatusToggle("showInCombat", "Show in combat", 3),
      showCombatRes = StatusToggle("showCombatRes", "Show battle resurrection", 4),
      showPhase = StatusToggle("showPhase", "Show phase", 5),
      statusIconSize = options:Range("statusIconSize", { name = "Size", order = 6, min = 8, max = 48 }),
    }),
  }

  if ns.Client.IsForever then
    args.missingBuffs = InlineGroup("Missing buffs", 5, {
      enabled = options:Toggle("showMissingBuffs", {
        name = "Show missing buffs", order = 1, refresh = { indicators = true },
        desc = "Shows buffs you know how to cast on group members who are missing them. Only active out of combat.",
      }),
      thornsOnTanks = PLAYER_CLASS == "DRUID" and options:Toggle("missingBuffsThornsOnTanks", {
        name = "Thorns only on tanks", order = 2, refresh = { indicators = true },
        disabled = function(db) return db.showMissingBuffs ~= true end,
      }) or nil,
    })
  end

  return args
end

local function UFCB_BuildGroupedTextArgs(groupedKind, kind)
  local keys = TEXT_KEYS[kind]
  local colorKey = kind .. "Text"
  local options = UFCB_NewGroupedBuilder(groupedKind, { text = true }, "text")
  local colors = UFCB_NewGroupedBuilder(groupedKind, { text = true }, "colors")

  local args = UFCB_BuildTextPlacementArgs(options, keys)
  args.useGlobalFont = UFCB_BuildGlobalFontToggle(options, keys.font, keys.globalFont, {})
  args.font = UFCB_BuildFontSelect(options, keys.font, keys.globalFont, {})
  args.outline = UFCB_BuildOutlineSelect(options, keys.outline, {}, function(text)
    return text[keys.outline] or text.outline
  end)
  args[kind .. "TextColor"] = colors:Color(colorKey, {})
  args.resetSection = {
    type = "execute",
    confirm = true,
    confirmText = "Restore this frame's " .. kind .. " settings to defaults?",
    desc = "Restore only this " .. kind .. " section.",
    width = "full",
    func = function()
      if UFCB_BlockCombat() then return end

      local defaults = UFCB_GetGroupedDefaults(groupedKind)

      UFCB_MutateGrouped(groupedKind, { text = true }, function(db)
        for _, key in ipairs({
          keys.size, keys.font, keys.globalFont, keys.outline, keys.anchor, keys.offsetX, keys.offsetY, keys.mode or "nameFormat",
        }) do
          db.text[key] = CopyValue(defaults.text[key])
        end

        db.colors[colorKey] = CopyValue(defaults.colors[colorKey])

        if kind == "name" then
          db.colors.useClassForNames = defaults.colors.useClassForNames
        end
      end)

      ns.OptionsLifecycle.RefreshModel({ "unitframes" })
    end,
  }

  if keys.mode then
    args.mode = UFCB_BuildTextModeSelect(options, keys.mode)
  end

  if kind == "name" then
    args.classColoredNames = colors:Toggle("useClassForNames", { name = "Use class color", order = 65 })
    if ns.Client.IsForever then
      args.nameFormat = UFCB_BuildNameFormatOption(options)
    end
  end

  return args
end

local function UFCB_BuildGroupedDispelArgs(kind)
  local options = UFCB_NewGroupedBuilder(kind)
  local highlight = UFCB_NewGroupedBuilder(kind, { auras = true, highlightPresentation = true }, "debuffHighlight")
  local stateRefresh = { auras = true, highlightState = true }

  -- One saved mode holds both toggles: NONE, FILL, GLOW or BOTH.
  local function HighlightToggle(mode, otherMode, name, order)
    local function Has(db, wanted)
      return db.debuffHighlighting == wanted or db.debuffHighlighting == "BOTH"
    end

    return options:Toggle("debuffHighlighting", {
      name = name, order = order, refresh = stateRefresh,
      read = function(db) return Has(db, mode) end,
      write = function(db, enabled)
        if Has(db, otherMode) then
          db.debuffHighlighting = enabled and "BOTH" or otherMode
        else
          db.debuffHighlighting = enabled and mode or "NONE"
        end
      end,
    })
  end

  local function IsIconOff(settings)
    return settings.blizzardIndicator ~= true
  end

  local function IconRange(key, name, order, min, max)
    return highlight:Range(key, { name = name, order = order, min = min, max = max, disabled = IsIconOff })
  end

  return {
    highlighting = UFCB_BuildFixedGroup("Dispel highlighting", 1, {
      healthColor = HighlightToggle("FILL", "GLOW", "Color health bar", 1),
      border = HighlightToggle("GLOW", "FILL", "Show border", 2),
      borderSize = highlight:Range("borderSize", {
        name = "Border thickness", order = 3, min = 0, max = 12,
        disabled = function()
          local mode = UFCB_GetGroupedDB(kind).debuffHighlighting
          return mode ~= "GLOW" and mode ~= "BOTH"
        end,
      }),
    }),
    blizzardIndicatorSettings = InlineGroup("Blizzard dispel icon", 4, {
      enabled = highlight:Toggle("blizzardIndicator", { name = "Blizzard dispel icon", order = 1, refresh = stateRefresh }),
      size = IconRange("blizzardIndicatorSize", "Size", 2, 8, 48),
      position = highlight:Select("blizzardIndicatorPosition", {
        name = "Anchor", order = 3, values = TEXT_ANCHOR_VALUES, disabled = IsIconOff,
      }),
      xOffset = IconRange("blizzardIndicatorXOffset", "X offset", 4, -50, 50),
      yOffset = IconRange("blizzardIndicatorYOffset", "Y offset", 5, -50, 50),
    }),
  }
end

local function UFCB_BuildGroupedAuraArgs(kind)
  local function GetAuras()
    local auras = UFCB_GetGroupedDB(kind).auras
    auras.kind = kind
    return auras
  end

  local defaults = UFCB_GetGroupedDefaults(kind).auras
  defaults.kind = kind

  return UFCB_BuildAuraTabs({
    getAuras = GetAuras,
    refresh = function(flags)
      UFCB_RequestGroupedRefresh(kind, MergeGroupedRefreshFlags({ auras = true }, flags))
    end,
    defaults = defaults,
    unitKey = kind,
    AddGeneralArgs = function(args, options)
      args.enabled = options:Toggle("enabled", {
        name = "Enable auras", desc = "Master toggle for all Aura Groups and Aura Slots on these unit frames.", order = 1,
      })
      args.disableSwipe = options:Toggle("disableSwipe", { name = "Disable swipe", order = 6.1 })
      args.disableCountdownText = options:Toggle("disableCountdownText", { name = "Disable countdown text", order = 6.2 })
      args.testModePreview = InlineGroup("Frame test mode", 10.5, {
        testMode = UFCB_BuildTestModeToggle("uf." .. kind, "Show test frames", 0.5),
        info = {
          type = "description",
          name = "Shows the configured party or raid layout with synthetic activity. Use the Test Mode toolbar to change frame count, activity, cast bars, and Movers.",
          order = 1,
          fontSize = "medium",
        },
      })
    end,
  })
end

local EMPOWER_FIFTH_STAGE_COLOR = { 0.36, 0.90, 0.80, 0.5 }

local function UFCB_GetEmpowerStageColor(cfg, stage)
  local colors = cfg.empowerSegmentColors
  return colors and colors[stage]
    or CastBar.db.profile.player.empowerSegmentColors[stage]
    or EMPOWER_FIFTH_STAGE_COLOR
end

local function UFCB_BuildEmpowerStageColorArgs(options)
  local args = {}

  for index = 1, 5 do
    args["stage" .. index] = options:Color("empowerSegmentColors", {
      name = "Stage " .. index,
      order = index,
      read = function(cfg) return UFCB_GetEmpowerStageColor(cfg, index) end,
      write = function(cfg, color)
        local colors = cfg.empowerSegmentColors or {}
        for stage = 1, 5 do
          colors[stage] = colors[stage] or CopyValue(UFCB_GetEmpowerStageColor(cfg, stage))
        end
        colors[index] = color
        cfg.empowerSegmentColors = colors
      end,
    })
  end

  return args
end

local CASTBAR_ANCHOR_VALUES = {
  LEFT = "LEFT",
  RIGHT = "RIGHT",
  CENTER = "CENTER",
  TOP = "TOP",
  BOTTOM = "BOTTOM",
}

-- Keeps the nested tables, because the cast bar options and frames hold on to them.
local function UFCB_RestoreDefaults(settings, defaults)
  for key, value in pairs(settings) do
    if type(value) == "table" and type(defaults[key]) == "table" then
      UFCB_RestoreDefaults(value, defaults[key])
    else
      settings[key] = CopyValue(defaults[key])
    end
  end

  for key, value in pairs(defaults) do
    if settings[key] == nil then
      settings[key] = CopyValue(value)
    end
  end
end

-- The options for the cast bar text and for its timer: font, size and position.
local function UFCB_BuildCastbarTextArgs(options, names)
  return {
    useGlobalFont = UFCB_BuildGlobalFontToggle(options, "fontKey", "useGlobalFont", { name = "Use shared font" }),
    font = UFCB_BuildFontSelect(options, "fontKey", "useGlobalFont", { name = names.font }),
    outline = UFCB_BuildOutlineSelect(options, "flags", { name = names.outline }),
    fontSize = options:Range("size", { name = names.size, min = 6, max = 30 }),
    anchor = options:Select("anchor", { name = names.anchor, values = CASTBAR_ANCHOR_VALUES }),
    offsetX = options:Range("offX", { name = names.offsetX, min = -80, max = 80 }),
    offsetY = options:Range("offY", { name = names.offsetY, min = -40, max = 40 }),
  }
end

local function UFCB_SetOptionOrder(args, keys)
  for order, key in ipairs(keys) do
    args[key].order = order
  end
end

local function UFCB_BuildInstantCastArgs(options, RefreshSpellcastEvents)
  local function IsOff(cfg)
    return cfg.showInstantCasts == false
  end

  local function IsOverlayOff(cfg)
    return cfg.showInstantCasts == false or cfg.instantCastUseOverlay == false
  end

  return {
    feature = UFCB_BuildFixedGroup("Enable", 10, {
      showInstantCasts = options:Toggle("showInstantCasts", {
        name = "Enable", desc = "Shows a short GCD bar when your player unit successfully fires an instant spell.",
        order = 1, default = true, refresh = RefreshSpellcastEvents,
      }),
    }, 0.5),
    overlay = UFCB_BuildFixedGroup("Overlay settings", 20, {
      showOverlay = options:Toggle("instantCastUseOverlay", {
        name = "Show overlay", desc = "Add a decorative texture over the timed bar.", order = 5, default = true, disabled = IsOff,
      }),
      texture = UFCB_BuildTextureSelect(options, "instantCastOverlayTexture", { name = "Texture", order = 6, disabled = IsOverlayOff }),
      opacity = options:Range("instantCastOverlayAlpha", {
        name = "Opacity", order = 7, min = 0, max = 1, step = 0.05, disabled = IsOverlayOff,
      }),
    }, 0.333),
    bar = UFCB_BuildFixedGroup("Bar settings", 30, {
      direction = options:Select("instantCastFillMode", {
        name = "GCD direction", order = 2, values = { DRAIN = "Drain", FILL = "Fill" }, disabled = IsOff,
      }),
      texture = UFCB_BuildTextureSelect(options, "instantCastTexture", { name = "Texture", order = 3, disabled = IsOff }),
      opacity = options:Range("instantCastAlpha", { name = "Opacity", order = 4, min = 0.10, max = 1, step = 0.05, disabled = IsOff }),
    }, 0.5),
  }
end

-- Returns the options for the cast bar page, the instant cast page and the empower page.
local function UFCB_BuildCastbarArgs(unitKey)
  local cfg = CastBar.db.profile[unitKey]
  local isPlayer = unitKey == "player"
  local castbarUnit = unitKey == "boss" and "boss1" or unitKey

  -- An option's refresh is an extra function to run.
  local function NewBuilder(settings)
    return UFCB_NewBuilder(function() return settings end, function(refresh)
      if refresh then refresh() end
      CB_RefreshUnit(castbarUnit)
    end)
  end

  local options = NewBuilder(cfg)
  local text = NewBuilder(cfg.text)
  local time = NewBuilder(cfg.timeText)
  local target = NewBuilder(cfg.targetText)

  local function RefreshSnap()
    FrameUtil.RefreshSmartSnapState("CastBar_" .. castbarUnit)
  end

  local function RefreshSpellcastEvents()
    if isPlayer then
      CastBar:RefreshPlayerSpellcastEvents()
    end
  end

  local function IsTimeHidden()
    return cfg.timeText.showCast == false
  end

  local function IsTargetHidden()
    return cfg.displayTarget ~= true
  end

  local function TargetRange(key, name, order, min, max)
    return target:Range(key, {
      name = name, desc = "Enable Show cast target to change its position and width.",
      order = order, min = min, max = max, disabled = IsTargetHidden,
    })
  end

  local spellName = UFCB_BuildCastbarTextArgs(text, {
    font = "Font type", outline = "Font outline", size = "Name Font Size",
    anchor = "Spell Name Anchor", offsetX = "Name X offset", offsetY = "Name Y offset",
  })
  spellName.showName = text:Toggle("showName", {
    name = "Show spell name", default = true,
    write = function(settings, value)
      settings.showName = value
      cfg.__puiShowSpellName = value
    end,
  })
  spellName.fontColor = text:Color("color", { name = "Font color", hasAlpha = false })
  spellName.maxWidth = options:Range("nameMaxWidth", { name = "Max spell name width", min = 40, max = 400 })
  UFCB_SetOptionOrder(spellName, {
    "showName", "useGlobalFont", "font", "outline", "fontColor", "fontSize", "anchor", "offsetX", "offsetY", "maxWidth",
  })

  local castTime = UFCB_BuildCastbarTextArgs(time, {
    font = "Font", outline = "Outline", size = "Time font size",
    anchor = "Cast Time anchor", offsetX = "Time X offset", offsetY = "Time Y offset",
  })
  castTime.showCast = time:Toggle("showCast", {
    name = "Show cast time", default = true,
    write = function(settings, value)
      settings.showCast = value
      cfg.showTimeText = value
      cfg.__puiShowCastTime = value
    end,
  })
  castTime.showRemainingTime = options:Toggle("showRemainingTime", {
    name = "Show remaining time", desc = "Enable Show cast time to display remaining time.", default = true, disabled = IsTimeHidden,
  })
  castTime.showTotal = options:Toggle("showTotal", {
    name = "Show total duration", desc = "Enable Show cast time to display total duration.", default = true, disabled = IsTimeHidden,
  })
  castTime.font.desc = function()
    if castTime.font.disabled() then
      return "Using the global font. Turn off Use shared font to select a font here."
    end
    return "Font used for the cast time."
  end
  castTime.color = time:Color("color", { name = "Text color", hasAlpha = false })
  UFCB_SetOptionOrder(castTime, {
    "showCast", "showRemainingTime", "showTotal", "useGlobalFont", "font", "outline", "color",
    "fontSize", "anchor", "offsetX", "offsetY",
  })

  local uninterruptible = {
    shield = options:Select("uninterruptShieldMode", {
      name = "Shield", order = 8, values = { NONE = "None", LEFT = "Left", RIGHT = "Right", BOTH = "Both" },
    }),
    texture = options:Select("uninterruptTextureMode", {
      name = "Shield style", order = 9, values = { GRAY = "Gray (default)", DIM = "Dim (darker)" },
    }),
  }

  local args = {
    feature = UFCB_BuildFixedGroup("Feature", 0, {
      enabled = options:Toggle("enabled", { name = "Enable cast bar", order = 1, default = true, refresh = RefreshSpellcastEvents }),
      testMode = isPlayer and UFCB_BuildTestModeToggle("uf.castbars", "Test bar (cast + channel)", 21) or nil,
      reset = {
        type = "execute",
        name = "Reset cast bar to defaults",
        confirm = true,
        confirmText = "Restore this cast bar to its default settings?",
        desc = "Restore this cast bar's appearance, text, behavior, and position.",
        order = 900,
        func = function()
          if UFCB_BlockCombat() then return end

          UFCB_RestoreDefaults(cfg, CastBar.defaults.profile[unitKey])
          CastBar:NormalizeConfigProfile()
          RefreshSpellcastEvents()
          CB_RefreshUnit(castbarUnit)
          RefreshSnap()
          ns.OptionsLifecycle.RefreshModel({ "unitframes" })
        end,
      },
    }, 0.5),
    size = UFCB_BuildFixedGroup("Size", 1, {
      width = options:Range("width", { name = "Width (bar + icon)", order = 2, min = 120, max = 400, refresh = RefreshSnap }),
      height = options:Range("height", { name = "Height", order = 3, min = 8, max = 40, refresh = RefreshSnap }),
    }, 0.5),
    bar = UFCB_BuildFixedGroup("Bar", 2, {
      useCustomColor = options:Toggle("useCustomColor", { name = "Use custom color", order = 1 }),
      texture = UFCB_BuildTextureSelect(options, "texture", { name = "Texture", order = 2 }),
      color = options:Color("customColor", {
        name = "Color", desc = "Enable Use custom color to choose a bar color.", order = 3, hasAlpha = false,
        disabled = function() return cfg.useCustomColor ~= true end,
        read = function() return cfg.customColor or cfg.color end,
      }),
      backgroundColor = options:Color("bgColor", { name = "Background color", order = 4 }),
    }, 0.333),
    appearance = UFCB_BuildFixedGroup("Appearance", 3, {
      showIcon = options:Toggle("showIcon", { name = "Show Spell Icon", order = 6, default = true }),
      showPingOverlay = options:Toggle("showPingOverlay", { name = "Show Latency (Ping) overlay", order = 7, default = true }),
    }, 0.5),
    border = UFCB_BuildFixedGroup("Border", 4, {
      thickness = options:Range("borderSize", { name = "Thickness", order = 1, min = 0, max = 8 }),
      color = options:Color("borderColor", { name = "Color", order = 2 }),
    }, 0.5),
    spellName = UFCB_BuildFixedGroup("Spell name", 5, spellName, 0.5),
    castTime = UFCB_BuildFixedGroup("Cast time", 6, castTime, 0.5),
    castTarget = UFCB_BuildFixedGroup("Cast target", 7, {
      displayTarget = options:Toggle("displayTarget", {
        name = "Show cast target",
        desc = "The cast target uses the spell name's font. Choose its position around the bar below.",
        order = 0,
      }),
      anchor = target:Select("anchor", {
        name = "Position", desc = "Enable Show cast target to change its position and width.", order = 1,
        values = { LEFT = "Left of bar", RIGHT = "Right of bar", TOP = "Above bar", BOTTOM = "Below bar" },
        disabled = IsTargetHidden,
      }),
      offX = TargetRange("offX", "X offset", 2, -200, 200),
      offY = TargetRange("offY", "Y offset", 3, -200, 200),
      maxWidth = TargetRange("maxWidth", "Max target width", 4, 40, 400),
    }, 0.5),
    uninterruptible = UFCB_BuildFixedGroup("Uninterruptible casts", 8, uninterruptible, 0.5),
  }
  args.bar.args.useCustomColor.relWidth = 1

  if unitKey == "target" or unitKey == "focus" or unitKey == "boss" then
    local defaults = CastBar.defaults.profile[unitKey]

    uninterruptible.gray = options:Toggle("grayUninterruptible", {
      name = "Gray bar", desc = "Turn the bar gray while the cast can't be interrupted.",
      order = 1, default = true, width = "relative", relWidth = 0.5,
    })

    local important = {
      showGlow = options:Toggle("showImportantGlow", {
        name = "Show glow",
        desc = "Add a glow to casts the game marks as important, such as deadly spells you should interrupt.",
        order = 1, default = true,
      }),
    }
    ns.Glow.AddOptions(important, "importantGlow", 2, {
      name = "Glow style",
      colorName = "Glow color",
      defaultStyle = defaults.importantGlowStyle,
      defaultColor = defaults.importantGlowColor,
      Get = function(key) return cfg[key] end,
      Set = function(key, value) cfg[key] = value end,
      Refresh = function() CB_RefreshUnit(castbarUnit) end,
      IsHidden = function() return cfg.showImportantGlow == false end,
    })
    args.important = UFCB_BuildFixedGroup("Important casts", 9, important, 0.5)
  end

  local instantArgs, empowerArgs

  if PLAYER_CLASS == "EVOKER" then
    empowerArgs = { bar = UFCB_BuildFixedGroup("Bar settings", 20, UFCB_BuildEmpowerStageColorArgs(options), 0.5) }
  end

  if isPlayer then
    if empowerArgs then
      empowerArgs.overlay = UFCB_BuildFixedGroup("Overlay settings", 10, {
        showPips = options:Toggle("showEmpowerPips", { name = "Show stage pips", order = 1, default = true }),
        showHold = options:Toggle("showEmpowerHold", { name = "Show hold area", order = 2, default = true }),
        holdColor = options:Color("empowerHoldColor", {
          name = "Hold area color", desc = "Enable Show empower hold area to choose its color.", order = 3,
          disabled = function() return cfg.showEmpowerHold == false end,
        }),
      }, 0.5)
    end

    args.channel = UFCB_BuildFixedGroup("Channels", 11, {
      showClipWarning = options:Toggle("showDisintegrateClipWarning", { name = "Enable Disintegrate clip warning", order = 1 }),
      showTicks = options:Toggle("showChannelTicks", { name = "Show channel tick markers", order = 2, default = true }),
      thickness = options:Range("channelTickThickness", {
        name = "Channel tick thickness", desc = "Enable Show channel tick markers to change their thickness.",
        order = 3, min = 1, max = 10,
        disabled = function() return cfg.showChannelTicks == false end,
      }),
      clipWarningText = options:Input("disintegrateClipWarningText", {
        name = "Disintegrate clip warning text", desc = "Enable Disintegrate clip warning to change its text.", order = 4,
        disabled = function() return cfg.showDisintegrateClipWarning ~= true end,
        write = function(_, value) cfg.disintegrateClipWarningText = value ~= "" and value or "DON'T CLIP" end,
      }),
    }, 0.5)

    instantArgs = UFCB_BuildInstantCastArgs(options, RefreshSpellcastEvents)
  end

  return args, instantArgs, empowerArgs
end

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

local function UFCB_CreateAuraManagerPreviewDisplay(unitKey, displayType, auraType)
  local getAuras
  local refresh

  if unitKey == "party" or unitKey == "raid" then
    getAuras = function()
      local auras = UFCB_GetGroupedDB(unitKey).auras
      auras.kind = unitKey
      return auras
    end

    refresh = function(flags)
      UFCB_GetGroupedModule(unitKey):RefreshAuraDisplay(flags)
      UFCB_RefreshGroupedTestPreview(unitKey)
    end
  else
    getAuras = function()
      return UF:GetConfigUnit(unitKey).auras
    end

    refresh = function(flags)
      flags.unit = unitKey
      UFCB_RefreshUFAuras(flags)
    end
  end

  UFCB_CreateCustomAuraEditor(getAuras, refresh, nil, unitKey):CreateDisplay(displayType, auraType)
end

local function UFCB_CommitAuraManagerPreviewVisibility(unitKey, displayID, enabled)
  if UFCB_BlockCombat() then
    return
  end

  local grouped = unitKey == "party" or unitKey == "raid"
  local auraDB = (grouped and UFCB_GetGroupedDB(unitKey) or UF:GetConfigUnit(unitKey)).auras

  local displays = ns.UFAuraFilters.NormalizeDisplays(auraDB)
  local display = displays[displayID]
  if not display then
    return
  end

  display.enabled = enabled == true
  ns.UFAuraFilters.NormalizeDisplay(display, displayID)
  auraDB.selectedCustomDisplayID = displayID

  ns.UFPreview.RefreshAuraManagerPreview()

  if grouped then
    UFCB_GetGroupedModule(unitKey):RefreshAuraDisplay({
      rebuildDB = true,
      auras = true,
      displayID = displayID,
      auraChange = "state",
    })
    UFCB_RefreshGroupedTestPreview(unitKey)
  else
    UFCB_RefreshUFAuras({
      unit = unitKey,
      rebuildDB = true,
      displayID = displayID,
      auraChange = "state",
    })
  end

  ns.OptionsLifecycle.RefreshModel({ "unitframes" })
end

local function UFCB_CommitAuraManagerPreviewPosition(
  unitKey,
  displayID,
  anchorPoint,
  relativePoint,
  xOffset,
  yOffset
)
  if UFCB_BlockCombat() then
    return
  end

  local grouped = unitKey == "party" or unitKey == "raid"
  local auraDB = (grouped and UFCB_GetGroupedDB(unitKey) or UF:GetConfigUnit(unitKey)).auras

  local displays = ns.UFAuraFilters.NormalizeDisplays(auraDB)
  local display = displays[displayID]
  if not display then
    return
  end

  display.anchorPoint = anchorPoint
  display.relativePoint = relativePoint
  display.xOffset = xOffset
  display.yOffset = yOffset
  ns.UFAuraFilters.NormalizeDisplay(display, displayID)
  auraDB.selectedCustomDisplayID = displayID

  ns.UFPreview.RefreshAuraManagerPreview()

  if grouped then
    UFCB_GetGroupedModule(unitKey):RefreshAuraDisplay({
      rebuildDB = true,
      auras = true,
      displayID = displayID,
      auraChange = "layout",
    })
    UFCB_RefreshGroupedTestPreview(unitKey)
  else
    UFCB_RefreshUFAuras({
      unit = unitKey,
      rebuildDB = true,
      displayID = displayID,
      auraChange = "layout",
    })
  end

  ns.OptionsLifecycle.RefreshModel({ "unitframes" })
end

UFCB_CreateAuraManagerPreviewDisplay = P:Def(
  "UFCB_CreateAuraManagerPreviewDisplay",
  UFCB_CreateAuraManagerPreviewDisplay
)
UFCB_CommitAuraManagerPreviewVisibility = P:Def(
  "UFCB_CommitAuraManagerPreviewVisibility",
  UFCB_CommitAuraManagerPreviewVisibility
)
UFCB_CommitAuraManagerPreviewPosition = P:Def(
  "UFCB_CommitAuraManagerPreviewPosition",
  UFCB_CommitAuraManagerPreviewPosition
)
ns.UFPreview.RegisterAuraManagerDisplayCreator(UFCB_CreateAuraManagerPreviewDisplay)
ns.UFPreview.RegisterAuraManagerVisibilityCommitter(UFCB_CommitAuraManagerPreviewVisibility)
ns.UFPreview.RegisterAuraManagerPositionCommitter(UFCB_CommitAuraManagerPreviewPosition)

  WarnCombatLocked = P:Def("WarnCombatLocked", WarnCombatLocked)
  UFCB_RefreshUFTextures = P:Def("UFCB_RefreshUFTextures", UFCB_RefreshUFTextures)
  UFCB_RefreshUFMouseover = P:Def("UFCB_RefreshUFMouseover", UFCB_RefreshUFMouseover)
  UFCB_RefreshUFHealthPrediction = P:Def("UFCB_RefreshUFHealthPrediction", UFCB_RefreshUFHealthPrediction)
  UFCB_RefreshUFTargetHighlight = P:Def("UFCB_RefreshUFTargetHighlight", UFCB_RefreshUFTargetHighlight)
  UFCB_RefreshUFAuras = P:Def("UFCB_RefreshUFAuras", UFCB_RefreshUFAuras)
  UFCB_RefreshUFText = P:Def("UFCB_RefreshUFText", UFCB_RefreshUFText)
  CB_RefreshUnit = P:Def("CB_RefreshUnit", CB_RefreshUnit)
  UFCB_BlockCombat = P:Def("UFCB_BlockCombat", UFCB_BlockCombat)
  UFCB_GetTextModeChoice = P:Def("UFCB_GetTextModeChoice", UFCB_GetTextModeChoice)
  UFCB_BuildUnitTextArgs = P:Def("UFCB_BuildUnitTextArgs", UFCB_BuildUnitTextArgs)
  UFCB_CreateCustomAuraEditor = P:Def("UFCB_CreateCustomAuraEditor", UFCB_CreateCustomAuraEditor)
  UFCB_GetAuraManagerTreeLabel = P:Def("UFCB_GetAuraManagerTreeLabel", UFCB_GetAuraManagerTreeLabel)
  UFCB_BuildAuraManagerTreeArgs = P:Def("UFCB_BuildAuraManagerTreeArgs", UFCB_BuildAuraManagerTreeArgs)
  UFCB_BuildUnitAurasArgs = P:Def("UFCB_BuildUnitAurasArgs", UFCB_BuildUnitAurasArgs)
  UFCB_GetGroupedModule = P:Def("UFCB_GetGroupedModule", UFCB_GetGroupedModule)
  UFCB_GetGroupedDB = P:Def("UFCB_GetGroupedDB", UFCB_GetGroupedDB)
  UFCB_SetGroupedModuleEnabled = P:Def("UFCB_SetGroupedModuleEnabled", UFCB_SetGroupedModuleEnabled)
  UFCB_RefreshGroupedTestPreview = P:Def("UFCB_RefreshGroupedTestPreview", UFCB_RefreshGroupedTestPreview)
  UFCB_MutateGrouped = P:Def("UFCB_MutateGrouped", UFCB_MutateGrouped)
  UFCB_BuildCastbarArgs = P:Def("UFCB_BuildCastbarArgs", UFCB_BuildCastbarArgs)
  UFCB_BuildTreeGroupLeaf = P:Def("UFCB_BuildTreeGroupLeaf", UFCB_BuildTreeGroupLeaf)
  UFCB_BuildTreeArgsFromSpecs = P:Def("UFCB_BuildTreeArgsFromSpecs", UFCB_BuildTreeArgsFromSpecs)
  UFCB_BuildPartyPetsArgs = P:Def("UFCB_BuildPartyPetsArgs", UFCB_BuildPartyPetsArgs)
  UFCB_IsUsingGlobalFont = P:Def("UFCB_IsUsingGlobalFont", UFCB_IsUsingGlobalFont)
  UF.GetQuickSetupValue = P:Def("UF.GetQuickSetupValue", UF.GetQuickSetupValue)
  UF.SetQuickSetupValue = P:Def("UF.SetQuickSetupValue", UF.SetQuickSetupValue)
  UFCB_FocusAuraSlotSpellID = P:Def("UFCB_FocusAuraSlotSpellID", UFCB_FocusAuraSlotSpellID)
  UFCB_RunGroupedRefreshNow = P:Def("UFCB_RunGroupedRefreshNow", UFCB_RunGroupedRefreshNow)
  MergeGroupedRefreshFlags = P:Def("MergeGroupedRefreshFlags", MergeGroupedRefreshFlags)
  UFCB_RequestGroupedRefresh = P:Def("UFCB_RequestGroupedRefresh", UFCB_RequestGroupedRefresh)
  UFCB_BuildGroupedIndicatorArgs = P:Def("UFCB_BuildGroupedIndicatorArgs", UFCB_BuildGroupedIndicatorArgs)
  UFCB_GetEmpowerStageColor = P:Def("UFCB_GetEmpowerStageColor", UFCB_GetEmpowerStageColor)
  UFCB_BuildEmpowerStageColorArgs = P:Def("UFCB_BuildEmpowerStageColorArgs", UFCB_BuildEmpowerStageColorArgs)
  UFCB_AddPartyLayoutArgs = P:Def("UFCB_AddPartyLayoutArgs", UFCB_AddPartyLayoutArgs)
  UFCB_AddRaidLayoutArgs = P:Def("UFCB_AddRaidLayoutArgs", UFCB_AddRaidLayoutArgs)
  UFCB_AreAllPortraitsEnabled = P:Def("UFCB_AreAllPortraitsEnabled", UFCB_AreAllPortraitsEnabled)
  UFCB_BuildArenaPartyToggle = P:Def("UFCB_BuildArenaPartyToggle", UFCB_BuildArenaPartyToggle)
  UFCB_BuildAuraBlacklistArgs = P:Def("UFCB_BuildAuraBlacklistArgs", UFCB_BuildAuraBlacklistArgs)
  UFCB_BuildAuraDisplayTabs = P:Def("UFCB_BuildAuraDisplayTabs", UFCB_BuildAuraDisplayTabs)
  UFCB_BuildAuraFilterArgs = P:Def("UFCB_BuildAuraFilterArgs", UFCB_BuildAuraFilterArgs)
  UFCB_BuildAuraGeneralArgs = P:Def("UFCB_BuildAuraGeneralArgs", UFCB_BuildAuraGeneralArgs)
  UFCB_BuildAuraSpellIDArgs = P:Def("UFCB_BuildAuraSpellIDArgs", UFCB_BuildAuraSpellIDArgs)
  UFCB_BuildAuraTabs = P:Def("UFCB_BuildAuraTabs", UFCB_BuildAuraTabs)
  UFCB_BuildCastbarTextArgs = P:Def("UFCB_BuildCastbarTextArgs", UFCB_BuildCastbarTextArgs)
  UFCB_BuildFixedGroup = P:Def("UFCB_BuildFixedGroup", UFCB_BuildFixedGroup)
  UFCB_BuildFontSelect = P:Def("UFCB_BuildFontSelect", UFCB_BuildFontSelect)
  UFCB_BuildFontValues = P:Def("UFCB_BuildFontValues", UFCB_BuildFontValues)
  UFCB_BuildGeneralIndicatorArgs = P:Def("UFCB_BuildGeneralIndicatorArgs", UFCB_BuildGeneralIndicatorArgs)
  UFCB_BuildGeneralLayoutArgs = P:Def("UFCB_BuildGeneralLayoutArgs", UFCB_BuildGeneralLayoutArgs)
  UFCB_BuildGeneralLeafSpecs = P:Def("UFCB_BuildGeneralLeafSpecs", UFCB_BuildGeneralLeafSpecs)
  UFCB_BuildGeneralTextArgs = P:Def("UFCB_BuildGeneralTextArgs", UFCB_BuildGeneralTextArgs)
  UFCB_BuildGlobalFontToggle = P:Def("UFCB_BuildGlobalFontToggle", UFCB_BuildGlobalFontToggle)
  UFCB_BuildGroupedAuraArgs = P:Def("UFCB_BuildGroupedAuraArgs", UFCB_BuildGroupedAuraArgs)
  UFCB_BuildGroupedDispelArgs = P:Def("UFCB_BuildGroupedDispelArgs", UFCB_BuildGroupedDispelArgs)
  UFCB_BuildGroupedLayoutArgs = P:Def("UFCB_BuildGroupedLayoutArgs", UFCB_BuildGroupedLayoutArgs)
  UFCB_BuildGroupedLeafSpecs = P:Def("UFCB_BuildGroupedLeafSpecs", UFCB_BuildGroupedLeafSpecs)
  UFCB_BuildGroupedResetOption = P:Def("UFCB_BuildGroupedResetOption", UFCB_BuildGroupedResetOption)
  UFCB_BuildGroupedTextArgs = P:Def("UFCB_BuildGroupedTextArgs", UFCB_BuildGroupedTextArgs)
  UFCB_BuildIndicatorIconGroup = P:Def("UFCB_BuildIndicatorIconGroup", UFCB_BuildIndicatorIconGroup)
  UFCB_BuildInstantCastArgs = P:Def("UFCB_BuildInstantCastArgs", UFCB_BuildInstantCastArgs)
  UFCB_BuildLeafSpecs = P:Def("UFCB_BuildLeafSpecs", UFCB_BuildLeafSpecs)
  UFCB_BuildMouseoverHighlightArgs = P:Def("UFCB_BuildMouseoverHighlightArgs", UFCB_BuildMouseoverHighlightArgs)
  UFCB_BuildNameFormatOption = P:Def("UFCB_BuildNameFormatOption", UFCB_BuildNameFormatOption)
  UFCB_BuildOutlineSelect = P:Def("UFCB_BuildOutlineSelect", UFCB_BuildOutlineSelect)
  UFCB_BuildPortraitArgs = P:Def("UFCB_BuildPortraitArgs", UFCB_BuildPortraitArgs)
  UFCB_BuildRangeGroup = P:Def("UFCB_BuildRangeGroup", UFCB_BuildRangeGroup)
  UFCB_BuildTestModeToggle = P:Def("UFCB_BuildTestModeToggle", UFCB_BuildTestModeToggle)
  UFCB_BuildTextModeSelect = P:Def("UFCB_BuildTextModeSelect", UFCB_BuildTextModeSelect)
  UFCB_BuildTextPlacementArgs = P:Def("UFCB_BuildTextPlacementArgs", UFCB_BuildTextPlacementArgs)
  UFCB_BuildTextureSelect = P:Def("UFCB_BuildTextureSelect", UFCB_BuildTextureSelect)
  UFCB_BuildUnitIndicatorArgs = P:Def("UFCB_BuildUnitIndicatorArgs", UFCB_BuildUnitIndicatorArgs)
  UFCB_BuildUnitLayoutArgs = P:Def("UFCB_BuildUnitLayoutArgs", UFCB_BuildUnitLayoutArgs)
  UFCB_BuildUnitLeafSpecs = P:Def("UFCB_BuildUnitLeafSpecs", UFCB_BuildUnitLeafSpecs)
  UFCB_BuildUnitTabArgs = P:Def("UFCB_BuildUnitTabArgs", UFCB_BuildUnitTabArgs)
  UFCB_ConfirmBlizzardRaidFramesHidden = P:Def("UFCB_ConfirmBlizzardRaidFramesHidden", UFCB_ConfirmBlizzardRaidFramesHidden)
  UFCB_ConfirmUnitFramesEnabled = P:Def("UFCB_ConfirmUnitFramesEnabled", UFCB_ConfirmUnitFramesEnabled)
  UFCB_GetGroupedDefaults = P:Def("UFCB_GetGroupedDefaults", UFCB_GetGroupedDefaults)
  UFCB_GetGroupedFramesEnabled = P:Def("UFCB_GetGroupedFramesEnabled", UFCB_GetGroupedFramesEnabled)
  UFCB_NewBuilder = P:Def("UFCB_NewBuilder", UFCB_NewBuilder)
  UFCB_NewGroupedBuilder = P:Def("UFCB_NewGroupedBuilder", UFCB_NewGroupedBuilder)
  UFCB_NewUnitBuilder = P:Def("UFCB_NewUnitBuilder", UFCB_NewUnitBuilder)
  UFCB_RefreshAllPortraits = P:Def("UFCB_RefreshAllPortraits", UFCB_RefreshAllPortraits)
  UFCB_RefreshPartyAndRaid = P:Def("UFCB_RefreshPartyAndRaid", UFCB_RefreshPartyAndRaid)
  UFCB_RestoreDefaults = P:Def("UFCB_RestoreDefaults", UFCB_RestoreDefaults)
  UFCB_SetAllPortraitsEnabled = P:Def("UFCB_SetAllPortraitsEnabled", UFCB_SetAllPortraitsEnabled)
  UFCB_SetOptionOrder = P:Def("UFCB_SetOptionOrder", UFCB_SetOptionOrder)
