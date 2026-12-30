local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local Config = {}
ns.UFConfig = Config
local Addon    = ns.Addon
local OptionsUtil = ns.OptionsUtil
local UF       = ns.UnitFrames
local _, PLAYER_CLASS = UnitClass("player")
local P = ns.Pleebug:DropIn({}, { name = "UnitFrames.Config" })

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
    if UF:ResolveUnitConfig(PORTRAIT_UNIT_KEYS[index]).portrait.enabled ~= true then
      return false
    end
  end

  return ns.Modules.PartyFrames.db.profile.portrait.enabled == true
end

local function UFCB_SetAllPortraitsEnabled(_, enabled)
  for index = 1, #PORTRAIT_UNIT_KEYS do
    UF:ResolveUnitConfig(PORTRAIT_UNIT_KEYS[index]).portrait.enabled = enabled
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

-- refresh is the builder's own refresh value for the heal and absorb bars.
local function UFCB_BuildHealthOverlayToggles(options, refresh)
  local function OverlayToggle(key, sharedKey, name, order)
    return options:Toggle(key, {
      name = name,
      desc = "Only for these frames. If it is turned off in General settings, it is off on every frame.",
      order = order,
      default = true,
      refresh = refresh,
      disabled = function() return UF.db.profile.healthPrediction[sharedKey] == false end,
    })
  end

  return {
    showIncomingHeals = OverlayToggle("showIncomingHeals", "incomingHeals", "Show incoming heals", 10),
    showDamageAbsorbs = OverlayToggle("showDamageAbsorbs", "damageAbsorbs", "Show shields and absorbs", 11),
    showHealAbsorbs = OverlayToggle("showHealAbsorbs", "healAbsorbs", "Show heal absorbs", 12),
  }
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
UFCB_GetGroupedModule = P:Def("UFCB_GetGroupedModule", UFCB_GetGroupedModule)
UFCB_GetGroupedDB = P:Def("UFCB_GetGroupedDB", UFCB_GetGroupedDB)
UFCB_SetGroupedModuleEnabled = P:Def("UFCB_SetGroupedModuleEnabled", UFCB_SetGroupedModuleEnabled)
UFCB_RefreshGroupedTestPreview = P:Def("UFCB_RefreshGroupedTestPreview", UFCB_RefreshGroupedTestPreview)
UFCB_MutateGrouped = P:Def("UFCB_MutateGrouped", UFCB_MutateGrouped)
UFCB_IsUsingGlobalFont = P:Def("UFCB_IsUsingGlobalFont", UFCB_IsUsingGlobalFont)
UF.GetQuickSetupValue = P:Def("UF.GetQuickSetupValue", UF.GetQuickSetupValue)
UF.SetQuickSetupValue = P:Def("UF.SetQuickSetupValue", UF.SetQuickSetupValue)
UFCB_RunGroupedRefreshNow = P:Def("UFCB_RunGroupedRefreshNow", UFCB_RunGroupedRefreshNow)
MergeGroupedRefreshFlags = P:Def("MergeGroupedRefreshFlags", MergeGroupedRefreshFlags)
UFCB_RequestGroupedRefresh = P:Def("UFCB_RequestGroupedRefresh", UFCB_RequestGroupedRefresh)
UFCB_AreAllPortraitsEnabled = P:Def("UFCB_AreAllPortraitsEnabled", UFCB_AreAllPortraitsEnabled)
UFCB_BuildArenaPartyToggle = P:Def("UFCB_BuildArenaPartyToggle", UFCB_BuildArenaPartyToggle)
UFCB_BuildFixedGroup = P:Def("UFCB_BuildFixedGroup", UFCB_BuildFixedGroup)
UFCB_BuildFontSelect = P:Def("UFCB_BuildFontSelect", UFCB_BuildFontSelect)
UFCB_BuildFontValues = P:Def("UFCB_BuildFontValues", UFCB_BuildFontValues)
UFCB_BuildGlobalFontToggle = P:Def("UFCB_BuildGlobalFontToggle", UFCB_BuildGlobalFontToggle)
UFCB_BuildNameFormatOption = P:Def("UFCB_BuildNameFormatOption", UFCB_BuildNameFormatOption)
UFCB_BuildOutlineSelect = P:Def("UFCB_BuildOutlineSelect", UFCB_BuildOutlineSelect)
UFCB_BuildTextModeSelect = P:Def("UFCB_BuildTextModeSelect", UFCB_BuildTextModeSelect)
UFCB_BuildTextPlacementArgs = P:Def("UFCB_BuildTextPlacementArgs", UFCB_BuildTextPlacementArgs)
UFCB_BuildHealthOverlayToggles = P:Def("UFCB_BuildHealthOverlayToggles", UFCB_BuildHealthOverlayToggles)
UFCB_BuildTextureSelect = P:Def("UFCB_BuildTextureSelect", UFCB_BuildTextureSelect)
UFCB_GetGroupedFramesEnabled = P:Def("UFCB_GetGroupedFramesEnabled", UFCB_GetGroupedFramesEnabled)
UFCB_NewBuilder = P:Def("UFCB_NewBuilder", UFCB_NewBuilder)
UFCB_NewGroupedBuilder = P:Def("UFCB_NewGroupedBuilder", UFCB_NewGroupedBuilder)
UFCB_NewUnitBuilder = P:Def("UFCB_NewUnitBuilder", UFCB_NewUnitBuilder)
UFCB_RefreshAllPortraits = P:Def("UFCB_RefreshAllPortraits", UFCB_RefreshAllPortraits)
UFCB_RefreshPartyAndRaid = P:Def("UFCB_RefreshPartyAndRaid", UFCB_RefreshPartyAndRaid)
UFCB_SetAllPortraitsEnabled = P:Def("UFCB_SetAllPortraitsEnabled", UFCB_SetAllPortraitsEnabled)

Config.PLAYER_CLASS = PLAYER_CLASS
Config.TEXT_MODE_VALUES = TEXT_MODE_VALUES
Config.TEXT_ANCHOR_VALUES = TEXT_ANCHOR_VALUES
Config.PORTRAIT_STYLE_VALUES = PORTRAIT_STYLE_VALUES
Config.PORTRAIT_SIDE_VALUES = PORTRAIT_SIDE_VALUES
Config.PORTRAIT_UNIT_KEYS = PORTRAIT_UNIT_KEYS
Config.MOUSEOVER_HIGHLIGHT_MODE_VALUES = MOUSEOVER_HIGHLIGHT_MODE_VALUES
Config.THREAT_INDICATOR_STYLE_VALUES = THREAT_INDICATOR_STYLE_VALUES
Config.BlockCombat = UFCB_BlockCombat
Config.GetGroupedModule = UFCB_GetGroupedModule
Config.GetGroupedDB = UFCB_GetGroupedDB
Config.GetGroupedFramesEnabled = UFCB_GetGroupedFramesEnabled
Config.SetGroupedModuleEnabled = UFCB_SetGroupedModuleEnabled
Config.RefreshGroupedTestPreview = UFCB_RefreshGroupedTestPreview
Config.MergeGroupedRefreshFlags = MergeGroupedRefreshFlags
Config.RequestGroupedRefresh = UFCB_RequestGroupedRefresh
Config.MutateGrouped = UFCB_MutateGrouped
Config.RefreshUFTextures = UFCB_RefreshUFTextures
Config.RefreshUFMouseover = UFCB_RefreshUFMouseover
Config.RefreshUFHealthPrediction = UFCB_RefreshUFHealthPrediction
Config.RefreshUFTargetHighlight = UFCB_RefreshUFTargetHighlight
Config.RefreshUFAuras = UFCB_RefreshUFAuras
Config.RefreshUFText = UFCB_RefreshUFText
Config.CB_RefreshUnit = CB_RefreshUnit
Config.AreAllPortraitsEnabled = UFCB_AreAllPortraitsEnabled
Config.SetAllPortraitsEnabled = UFCB_SetAllPortraitsEnabled
Config.RefreshAllPortraits = UFCB_RefreshAllPortraits
Config.BuildFixedGroup = UFCB_BuildFixedGroup
Config.NewBuilder = UFCB_NewBuilder
Config.NewUnitBuilder = UFCB_NewUnitBuilder
Config.BuildFontValues = UFCB_BuildFontValues
Config.BuildGlobalFontToggle = UFCB_BuildGlobalFontToggle
Config.BuildFontSelect = UFCB_BuildFontSelect
Config.BuildOutlineSelect = UFCB_BuildOutlineSelect
Config.BuildHealthOverlayToggles = UFCB_BuildHealthOverlayToggles
Config.BuildTextureSelect = UFCB_BuildTextureSelect
Config.TEXT_KEYS = TEXT_KEYS
Config.BuildNameFormatOption = UFCB_BuildNameFormatOption
Config.BuildTextPlacementArgs = UFCB_BuildTextPlacementArgs
Config.GetTextModeChoice = UFCB_GetTextModeChoice
Config.BuildTextModeSelect = UFCB_BuildTextModeSelect
Config.NewGroupedBuilder = UFCB_NewGroupedBuilder
Config.BuildArenaPartyToggle = UFCB_BuildArenaPartyToggle
