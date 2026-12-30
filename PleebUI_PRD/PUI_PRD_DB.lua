local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local Config = {}
ns.PRDConfig = Config
local tonumber = tonumber
local type = type
local ipairs = ipairs
local pairs = pairs
local Clamp = ns.Util.Clamp
local CopyValue = ns.Util.CopyValue

local Addon = ns.Addon

local P = ns.Pleebug:DropIn({}, { name = "PRD_Config" })
local PLAYER_CLASS_NAME, PLAYER_CLASS = UnitClass("player")

local function PRD_UseGlobalFont(text)
  if text.useGlobalFont ~= nil then
    return text.useGlobalFont == true
  end

  local standardKey = ns.FontDropdown.STANDARD_FONT_KEY
  return not (type(text.font) == "string" and text.font ~= "" and text.font ~= standardKey)
end

local function PRD_GetResourceColorMode(config)
  if config.useCustomColor == true then
    return "CUSTOM"
  elseif config.useClassColor == true then
    return "CLASS"
  elseif config.useBlizzardPowerColor ~= false then
    return "DEFAULT"
  end
  return "TEXTURE"
end

local function PRD_SetResourceColorMode(config, mode)
  config.useCustomColor = mode == "CUSTOM"
  config.useClassColor = mode == "CLASS"
  config.useBlizzardPowerColor = mode == "DEFAULT"
end

local function PRD_NormalizeBarColorConfig(cfg, role)
  if cfg.colorMode ~= "DEFAULT" and cfg.colorMode ~= "CLASS" and cfg.colorMode ~= "CUSTOM" and cfg.colorMode ~= "TEXTURE" then
    cfg.colorMode = "DEFAULT"
  end

  cfg.useCustomColor = cfg.colorMode == "CUSTOM"
  cfg.useClassColor = cfg.colorMode == "CLASS"

  if role == "health" then
    cfg.useBlizzardHealthColor = cfg.colorMode == "DEFAULT"
  elseif role == "primary" then
    cfg.useBlizzardPowerColor = cfg.colorMode == "DEFAULT"
  end
end

local function PRD_NormalizeNativeTextConfig(text, defaultMode)
  text.left = text.left or {}
  text.right = text.right or {}

  if text.leftVisibility == nil then
    if text.showLeft ~= nil then
      text.leftVisibility = text.showLeft and "ALWAYS" or "HIDE"
    elseif defaultMode == "PCT" then
      text.leftVisibility = "ALWAYS"
    elseif defaultMode == "BOTH" or defaultMode == "CURP" then
      text.leftVisibility = "ALWAYS"
    else
      text.leftVisibility = "HIDE"
    end
  end

  if text.rightVisibility == nil then
    if text.showRight ~= nil then
      text.rightVisibility = text.showRight and "ALWAYS" or "HIDE"
    elseif defaultMode == "PCT" then
      text.rightVisibility = "HIDE"
    else
      text.rightVisibility = "ALWAYS"
    end
  end

  if text.leftVisibility ~= "ALWAYS" and text.leftVisibility ~= "MOUSEOVER" and text.leftVisibility ~= "HIDE" then
    text.leftVisibility = defaultMode == "PCT" and "ALWAYS" or "HIDE"
  end

  if text.rightVisibility ~= "ALWAYS" and text.rightVisibility ~= "MOUSEOVER" and text.rightVisibility ~= "HIDE" then
    text.rightVisibility = defaultMode == "PCT" and "HIDE" or "ALWAYS"
  end

  text.showLeft = nil
  text.showRight = nil

  if text.centerText == nil then
    text.centerText = true
  end

  if text.left.size == nil then text.left.size = text.size or 14 end
  if text.right.size == nil then text.right.size = text.size or 14 end

  if text.left.flags == nil then text.left.flags = text.flags or "" end
  if text.right.flags == nil then text.right.flags = text.flags or "" end

  if text.left.font == nil then text.left.font = text.font end
  if text.right.font == nil then text.right.font = text.font end

  if text.left.useGlobalFont == nil then text.left.useGlobalFont = PRD_UseGlobalFont(text) end
  if text.right.useGlobalFont == nil then text.right.useGlobalFont = PRD_UseGlobalFont(text) end
end

local PRIMARY_RESOURCE_KEYS = {
  "MANA",
  "RAGE",
  "FOCUS",
  "ENERGY",
  "RUNIC_POWER",
  "LUNAR_POWER",
  "MAELSTROM",
  "INSANITY",
  "FURY",
  "PAIN",
}

local function PRD_NormalizePrimaryResourceSettings(
  settings,
  legacyText,
  legacyAppearanceText
)
  settings.text = settings.text or CopyValue(legacyText) or {}

  if legacyAppearanceText then
    if settings.text.size == nil then settings.text.size = legacyAppearanceText.size end
    if settings.text.font == nil then settings.text.font = legacyAppearanceText.font end
    if settings.text.flags == nil then settings.text.flags = legacyAppearanceText.flags end
    if settings.text.useGlobalFont == nil then
      settings.text.useGlobalFont = legacyAppearanceText.useGlobalFont
    end
  end

  if settings.text.size == nil then settings.text.size = 14 end
  if settings.text.flags == nil then settings.text.flags = "" end
  if settings.text.useGlobalFont == nil then settings.text.useGlobalFont = true end
  PRD_NormalizeNativeTextConfig(settings.text, "CUR")

  settings.ticks = settings.ticks or {}
  if settings.ticks.enabled == nil then settings.ticks.enabled = false end
  if settings.ticks.maxValue == nil then settings.ticks.maxValue = 0 end
  if settings.ticks.automaticMax == nil then
    settings.ticks.automaticMax = (tonumber(settings.ticks.maxValue) or 0) <= 0
  end
  if type(settings.ticks.entries) ~= "table" then settings.ticks.entries = {} end

  return settings
end

local function PRD_ResourceSettingsEqual(first, second)
  if type(first) ~= type(second) then return false end
  if type(first) ~= "table" then return first == second end

  for key, value in pairs(first) do
    if not PRD_ResourceSettingsEqual(value, second[key]) then return false end
  end
  for key in pairs(second) do
    if first[key] == nil then return false end
  end
  return true
end

local function PRD_MigratePrimaryTickBindings(primary)
  if primary.__puiTicksResourceBound == true then return end

  -- The previous migration copied profile-wide ticks to all ten resources,
  -- losing their original owner. Keep the values, but require an explicit enable.
  local first = primary.resourceSettings[PRIMARY_RESOURCE_KEYS[1]]
  local ticks = first and first.ticks
  local copiedToEveryResource = type(ticks) == "table"
    and ticks.enabled == true
    and type(ticks.entries) == "table"
    and #ticks.entries > 0

  if copiedToEveryResource then
    for index = 2, #PRIMARY_RESOURCE_KEYS do
      local settings = primary.resourceSettings[PRIMARY_RESOURCE_KEYS[index]]
      if not settings or not PRD_ResourceSettingsEqual(ticks, settings.ticks) then
        copiedToEveryResource = false
        break
      end
    end
  end

  if copiedToEveryResource then
    for index = 1, #PRIMARY_RESOURCE_KEYS do
      primary.resourceSettings[PRIMARY_RESOURCE_KEYS[index]].ticks.enabled = false
    end
  end

  primary.__puiTicksResourceBound = true
end

local function PRD_ValidateDB(db)
  db.appearance.style.borderSize = Clamp(db.appearance.style.borderSize, 0, 12)
  db.health.style.borderSize = Clamp(db.health.style.borderSize, 0, 12)
  db.primary.style.borderSize = Clamp(db.primary.style.borderSize, 0, 12)
  db.secondary.style.borderSize = Clamp(db.secondary.style.borderSize, 0, 12)
  db.outerBorder.size = Clamp(db.outerBorder.size, 0, 12)
end

local function PRD_EnsureDefaults(db)
  db.health.anchor = db.health.anchor or { point = "CENTER", x = 0, y = -180 }
  PRD_NormalizeNativeTextConfig(db.text.health, "PCT")

  if db.primary.__puiResourceSettingsMigrated ~= true then
    local legacyText = db.text.primary
    local legacyAppearanceText = db.primary.text
    db.primary.unassignedTicks = db.primary.unassignedTicks or db.primary.ticks

    for index = 1, #PRIMARY_RESOURCE_KEYS do
      local resourceKey = PRIMARY_RESOURCE_KEYS[index]
      local settings = db.primary.resourceSettings[resourceKey]
      if not settings then
        settings = {}
        db.primary.resourceSettings[resourceKey] = settings
      end

      PRD_NormalizePrimaryResourceSettings(
        settings,
        legacyText,
        legacyAppearanceText
      )
    end

    db.primary.__puiResourceSettingsMigrated = true
    db.text.primary = nil
    db.primary.text = nil
    db.primary.ticks = nil
  end

  PRD_MigratePrimaryTickBindings(db.primary)

  for _, settings in pairs(db.primary.resourceSettings) do
    PRD_NormalizePrimaryResourceSettings(settings)
  end

  db.appearance.unified = nil

  local sharedFont = db.appearance.text.font
  db.health.text.font = db.health.text.font or sharedFont
  db.text.secondary.font = db.text.secondary.font or sharedFont
end

local function PRD_PrepareProfileDB(db)
  PRD_EnsureDefaults(db)
  if db.secondary.__puiSpecResourcesMigrated ~= true then
    ns.PRDSecondary:NormalizeProfile(db)
  end
  db.syncCVar = nil
  PRD_NormalizeBarColorConfig(db.health, "health")
  PRD_NormalizeBarColorConfig(db.primary, "primary")
  PRD_ValidateDB(db)
end

local function GetPRDState()
  local M = ns.Modules.PRD
  local db = M.db.profile
  PRD_PrepareProfileDB(db)
  local primaryResourceCfg = M:GetPrimaryResourceSettings()

  return {
    M = M,
    db = db,
    size = db.size,
    outerBorder = db.outerBorder,
    healthCfg = db.health,
    primaryCfg = db.primary,
    primaryResourceCfg = primaryResourceCfg,
    healthTextCfg = db.text.health,
  }
end

local PRD = ns.Modules.PRD

function PRD:EnsurePrimaryResourceSettings(resourceKey)
  local db = self.db.profile
  local settings = db.primary.resourceSettings[resourceKey]
  if not settings then
    settings = {}
    db.primary.resourceSettings[resourceKey] = settings
  end

  return PRD_NormalizePrimaryResourceSettings(settings)
end

function PRD:NormalizeProfile()
  local db = self.db.profile
  PRD_EnsureDefaults(db)
  PRD_NormalizeBarColorConfig(db.health, "health")
  PRD_NormalizeBarColorConfig(db.primary, "primary")
  PRD_ValidateDB(db)
  self:NormalizeDruidFormSettings()
  ns.PRDSecondary:NormalizeProfile(db)
  self:NormalizeStackOrder()
  self:InvalidateRuntimeConfig()
end

local function PRD_GetMainStackAppearanceTargets(s)
  local targets = {}
  local db = s.db

  if db.detachHealth ~= true then
    targets[#targets + 1] = s.healthCfg
  end

  if s.primaryCfg.detached ~= true then
    targets[#targets + 1] = s.primaryCfg
  end

  local resourceOptions = ns.PRDSecondary:GetResourceOptionsForClass(PLAYER_CLASS)
  for i = 1, #resourceOptions do
    local settings = ns.PRDSecondary:GetResourceSettings(db, resourceOptions[i].key)
    if settings and settings.detached ~= true then
      targets[#targets + 1] = settings
    end
  end

  if #targets == 0 then
    targets[1] = s.healthCfg
  end

  return targets
end

local function PRD_GetAppearanceText(s, target)
  if target == s.primaryCfg then
    return s.primaryResourceCfg and s.primaryResourceCfg.text or s.db.appearance.text
  end
  return target.text
end

function PRD:GetStackAppearances()
  return PRD_GetMainStackAppearanceTargets(GetPRDState())
end

function PRD:GetStackHeight()
  return self:GetStackAppearances()[1].height
end

function PRD:SetStackHeight(value)
  local height = Clamp(value, 6, 40)
  for _, target in ipairs(self:GetStackAppearances()) do
    target.height = height
  end
  Addon:ApplyOptionsChange("PRD", { layout = true, secondaryLayout = true })
end

function PRD:GetStackTexture()
  return self:GetStackAppearances()[1].texture
end

function PRD:SetStackTexture(texture)
  for _, target in ipairs(self:GetStackAppearances()) do
    target.texture = texture
  end
  Addon:ApplyOptionsChange("PRD", { health = true, primary = true, secondaryAppearance = true })
end

function PRD:GetStackFontSize()
  local s = GetPRDState()
  return PRD_GetAppearanceText(s, PRD_GetMainStackAppearanceTargets(s)[1]).size
end

function PRD:SetStackFontSize(value)
  local size = Clamp(value, 8, 32)
  local s = GetPRDState()
  for _, target in ipairs(PRD_GetMainStackAppearanceTargets(s)) do
    PRD_GetAppearanceText(s, target).size = size
  end
  Addon:ApplyOptionsChange("PRD", { text = true, secondaryText = true })
end

function PRD:GetStackBorderSize()
  return self:GetStackAppearances()[1].style.borderSize
end

function PRD:SetStackBorderSize(value)
  local borderSize = Clamp(value, 0, 12)
  for _, target in ipairs(self:GetStackAppearances()) do
    target.style.borderSize = borderSize
  end
  Addon:ApplyOptionsChange("PRD", { health = true, primary = true, secondaryAppearance = true, layout = true })
end

PRD.EnsurePrimaryResourceSettings = P:Def(
  "EnsurePrimaryResourceSettings",
  PRD.EnsurePrimaryResourceSettings
)
PRD.NormalizeProfile = P:Def(
  "NormalizeProfile",
  PRD.NormalizeProfile
)

Config.PLAYER_CLASS = PLAYER_CLASS
Config.PLAYER_CLASS_NAME = PLAYER_CLASS_NAME
Config.UseGlobalFont = PRD_UseGlobalFont
Config.GetResourceColorMode = PRD_GetResourceColorMode
Config.SetResourceColorMode = PRD_SetResourceColorMode
Config.NormalizeBarColorConfig = PRD_NormalizeBarColorConfig
Config.NormalizePrimaryResourceSettings = PRD_NormalizePrimaryResourceSettings
Config.GetPRDState = GetPRDState
