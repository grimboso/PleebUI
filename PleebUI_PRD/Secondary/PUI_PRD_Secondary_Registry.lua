local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local M = ns.Modules.PRD
local AuraWidget = ns.AuraWidget
local Secondary = setmetatable({}, { __index = ns.ResourceSettings })
ns.PRDSecondary = Secondary

Secondary.Adapters = {}
M.secondaryResources = {}
M.secondaryResourceByKey = {}

local P = ns.Pleebug:DropIn({}, { name = "PRD_Secondary_Registry" })

-- An adapter draws one resource bar: Build, Update and Deactivate take the bar, OnEvent takes the bar
-- and the event. Reflow is optional and runs when the size changes without a new build.
function Secondary:RegisterAdapter(key, adapter)
  self.Adapters[key] = adapter
end

local PLAYER_CLASS = select(2, UnitClass("player"))
local GetResolvedDefinitionCandidates = ns.ResourceSettings.GetResolvedDefinitionCandidates

local function IsDefinitionEnabled(definition, profile, specID)
  if definition.isAlternatePower == true then
    return profile.primary.hideAlternateMana ~= true
  end

  local settings = Secondary:GetResourceSettings(profile, definition.resourceKey, PLAYER_CLASS, specID)
  return settings.enabled ~= false
end

-- Returns nil while the maximum is secret.
local function ResolveMaximum(definition, specID)
  local resolvedMax = definition.max or 0

  local behavior = definition.configurableMaximum
    and Secondary:GetResourceSettings(M.db.profile, definition.resourceKey, PLAYER_CLASS, specID).behavior
  if behavior and behavior.autoMaximum ~= true then
    resolvedMax = behavior.stackCeiling
  elseif definition.knownMaxSpellID then
    if C_SpellBook.IsSpellKnown(definition.knownMaxSpellID) then
      resolvedMax = definition.maxWhenKnown
    else
      resolvedMax = definition.maxWhenUnknown
    end
  elseif definition.maxAuraSpellID then
    local auraMaximum = C_Spell.GetSpellMaxCumulativeAuraApplications(definition.maxAuraSpellID)
    if issecretvalue(auraMaximum) then
      return nil
    elseif auraMaximum > 0 then
      resolvedMax = auraMaximum
    end
  elseif definition.maxFromPowerType ~= nil then
    local powerMaximum = UnitPowerMax("player", definition.maxFromPowerType)
    if ns.Client.IsForever and issecretvalue(powerMaximum) then
      -- Keep the standard combo point layout available while the maximum is restricted.
      resolvedMax = 5
    else
      resolvedMax = powerMaximum
    end
  end

  return resolvedMax
end

-- Text and cues have their own keys. The others only move or hide a bar.
local SEPARATE_FIELDS = {
  anchor = true,
  cues = true,
  detached = true,
  font = true,
  height = true,
  text = true,
  timerText = true,
  visibilityMode = true,
  width = true,
}

local function AppendConfigKey(parts, value, skippedFields)
  if type(value) ~= "table" then
    parts[#parts + 1] = tostring(value)
    return
  end

  local fields = {}
  for field in pairs(value) do
    if not skippedFields or not skippedFields[field] then
      fields[#fields + 1] = field
    end
  end
  table.sort(fields)
  for index = 1, #fields do
    local field = fields[index]
    parts[#parts + 1] = field
    AppendConfigKey(parts, value[field])
  end
end

local function BuildConfigKey(config, skippedFields)
  local parts = {}
  AppendConfigKey(parts, config, skippedFields)
  return table.concat(parts, "|")
end

local CopyColor = ns.Util.CopyColor

local function ResolveResourceConfig(profile, definition, specID)
  local revision = M._puiRuntimeConfigRevision or 0
  local cacheKey = definition.resourceKey
  local cached = M._puiResourceConfigCache[cacheKey]
  if cached
    and cached.profile == profile
    and cached.definition == definition
    and cached.specID == specID
    and cached.revision == revision
  then
    return cached.config
  end

  local settings = Secondary:GetResourceSettings(profile, definition.resourceKey, PLAYER_CLASS, specID)
  local text = settings.text
  local sourceStyle = settings.style
  local sourceBehavior = settings.behavior
  local sourceCues = settings.cues
  local sourceAnchor = settings.anchor
  local stackColorThresholds
  if definition.adapter == "AURA_STACKS"
    and Secondary:ResourceSupportsStackColorShifts(definition.resourceKey)
  then
    local thresholds = AuraWidget.EnsureStackColorThresholds(settings)
    if thresholds and #thresholds > 0 then
      stackColorThresholds = {}
      for index = 1, #thresholds do
        local threshold = thresholds[index]
        stackColorThresholds[index] = {
          enabled = threshold.enabled == true,
          value = threshold.value,
          colorMode = threshold.colorMode,
          color = CopyColor(threshold.color, { 1, 0.82, 0, 1 }),
        }
      end
    end
  end

  local textMode = text.mode
  if definition.percentText and textMode == "CURP" then
    textMode = "PCT"
  elseif definition.adapter == "AURA_STACKS" and not definition.percentText and (textMode == "PCT" or textMode == "CURP") then
    textMode = "CUR"
  end

  local config = {
    resourceKey = definition.resourceKey,
    specID = specID,
    visibilityMode = settings.visibilityMode,
    resourceName = definition.name,
    segmentGap = definition.segmentGap or 0,
    segmentBackground = definition.segmentBackground,
    timedSegments = definition.timedSegments,
    fadeGlowDuration = definition.fadeGlowDuration,
    detached = settings.detached == true,
    height = settings.height,
    timerHeight = definition.timerSpellIDs and sourceBehavior.showTimer and ns.Pixel.Round(sourceBehavior.timerHeight) or 0,
    width = settings.width,
    anchor = {
      point = sourceAnchor.point,
      x = sourceAnchor.x,
      y = sourceAnchor.y,
    },
    perSegment = settings.perSegment == true,
    showApplicationsRemaining = settings.showApplicationsRemaining == true
      and definition.applicationCountdownMax ~= nil,
    applicationCountdownMax = definition.applicationCountdownMax,
    texture = settings.texture,
    useCustomColor = settings.useCustomColor == true,
    useBlizzardPowerColor = settings.useBlizzardPowerColor ~= false,
    useClassColor = settings.useClassColor == true,
    customColor = CopyColor(settings.customColor),
    stackColorThresholds = stackColorThresholds,
    style = {
      borderSize = sourceStyle.borderSize,
      borderColor = CopyColor(sourceStyle.borderColor),
      bgColor = CopyColor(sourceStyle.bgColor),
    },
    text = {
      mode = textMode,
      showNumber = text.showNumber ~= false,
    },
    font = {
      font = text.font,
      size = text.size,
      flags = text.flags,
      flagsUseGlobal = text.flagsUseGlobal,
      useGlobalFont = text.useGlobalFont == true,
    },
    timerText = {
      font = {
        font = text.font,
        size = sourceBehavior.timerTextSize or 10,
        flags = text.flags,
        flagsUseGlobal = text.flagsUseGlobal,
        useGlobalFont = text.useGlobalFont == true,
      },
    },
    inactiveAlpha = ns.Util.Clamp(settings.inactiveAlpha, 0, 1),
    showDividers = settings.showDividers ~= false,
    stackTickValues = settings.stackTickValues,
    dividerSize = settings.dividerSize,
    dividerColor = CopyColor(settings.dividerColor),
    showSpellIcon = settings.showSpellIcon == true and definition.auraSpellIDs ~= nil,
    iconGap = settings.iconGap,
    iconSpellID = definition.auraSpellIDs and definition.auraSpellIDs[1] or nil,
    behavior = {
      showRechargeTime = sourceBehavior.showRechargeTime ~= false,
      showQueuedRuneTime = sourceBehavior.showQueuedRuneTime == true,
      showReadyGlow = sourceBehavior.showReadyGlow ~= false,
      completionAnimation = sourceBehavior.completionAnimation or "FADE",
      rechargeDirection = sourceBehavior.rechargeDirection or "LTR",
      useSeverityColors = sourceBehavior.useSeverityColors ~= false,
      showSeverityLabel = sourceBehavior.showSeverityLabel == true,
      showPurifyPreview = sourceBehavior.showPurifyPreview == true,
      purifyColor = CopyColor(sourceBehavior.purifyColor, { 1, 1, 1, 0.45 }),
      yellowThreshold = sourceBehavior.yellowThreshold or 30,
      redThreshold = sourceBehavior.redThreshold or 60,
      fillCeiling = sourceBehavior.fillCeiling or 100,
      fillMode = sourceBehavior.fillMode or "STACKS",
      simpleRunes = sourceBehavior.simpleRunes == true,
      customRechargeColor = sourceBehavior.customRechargeColor == true,
      rechargeColor = CopyColor(sourceBehavior.rechargeColor, { 0.5, 0.5, 0.5, 1 }),
      darkenPartial = sourceBehavior.darkenPartial == true,
      colorChargedPoints = PLAYER_CLASS == "ROGUE" and sourceBehavior.colorChargedPoints == true,
      chargedColor = CopyColor(sourceBehavior.chargedColor, { 0.44, 0.77, 1, 1 }),
      fiveBarStyle = definition.resourceKey == "MAELSTROM_WEAPON" and sourceBehavior.fiveBarStyle == true,
      overflowColor = CopyColor(sourceBehavior.overflowColor, { 1, 0.6, 0.2, 1 }),
      timerPosition = sourceBehavior.timerPosition or "BELOW",
      timerBorderSize = sourceBehavior.timerBorderSize or 1,
      timerBorderColor = CopyColor(sourceBehavior.timerBorderColor, { 0.20, 0.20, 0.24, 1 }),
      timerColor = CopyColor(sourceBehavior.timerColor, { 0.90, 0.75, 1, 1 }),
      showTimerText = sourceBehavior.showTimerText == true,
      timerTextPosition = sourceBehavior.timerTextPosition or "RIGHT",
    },
    cues = {
      desaturateMode = sourceCues.desaturateMode,
      desaturateThreshold = sourceCues.desaturateThreshold,
      glowMode = sourceCues.glowMode,
      glowThreshold = sourceCues.glowThreshold,
      glowType = sourceCues.glowType,
      glowDesign = sourceCues.glowDesign,
      glowColor = CopyColor(sourceCues.glowColor),
      buffGlowSpellID = sourceCues.buffGlowEnabled == true and sourceCues.buffGlowSpellID or 0,
      buffGlowStyle = sourceCues.buffGlowStyle,
      buffGlowDesign = sourceCues.buffGlowDesign,
      buffGlowColor = CopyColor(sourceCues.buffGlowColor),
    },
    refreshGlow = {
      style = sourceCues.refreshGlowStyle or "NONE",
      design = sourceCues.refreshGlowDesign,
      color = CopyColor(sourceCues.refreshGlowColor, ns.Glow.REFRESH_COLOR),
    },
    supportsNumericCues = definition.numericCues == true,
    defaultColor = CopyColor(
      definition.defaultColorBySpec and definition.defaultColorBySpec[specID] or definition.defaultColor
    ),
  }

  config.stateKey = BuildConfigKey(config, SEPARATE_FIELDS)
  config.placementKey = BuildConfigKey({ config.anchor, config.detached, config.height, config.timerHeight, config.width })
  config.textKey = BuildConfigKey({ config.text, config.font, config.timerText })
  config.cueKey = BuildConfigKey(config.cues)
  M._puiResourceConfigCache[cacheKey] = {
    profile = profile,
    definition = definition,
    specID = specID,
    revision = revision,
    config = config,
  }
  return config
end

-- Keeps the maximum the bar already has in this specialization.
local function GetLastMaximum(definition, specID)
  local bar = Secondary.bars[definition.resourceKey]
  if bar and bar.config.specID == specID then
    return bar.maximum
  end
  return definition.max
end

local function ResolveDefinitions()
  local candidates, specID = GetResolvedDefinitionCandidates()
  local resources = {}
  if not candidates then
    return resources, specID
  end

  local profile = M.db.profile

  for index = 1, #candidates do
    local definition = candidates[index]
    local appliesToSpec = not definition.specIDs
      or definition.specIDs[specID] == true

    if appliesToSpec and IsDefinitionEnabled(definition, profile, specID) then
      local resolvedMax = ResolveMaximum(definition, specID)
      local maximumPending = resolvedMax == nil
      resolvedMax = resolvedMax or GetLastMaximum(definition, specID)
      local minimum = definition.minRealMax or 0

      if resolvedMax > 0 and resolvedMax >= minimum then
        resources[#resources + 1] = {
          key = definition.resourceKey,
          index = #resources + 1,
          definition = definition,
          adapter = Secondary.Adapters[definition.adapter],
          maximum = resolvedMax,
          maximumPending = maximumPending,
          -- Set for resources that Blizzard counts in fractions of a point.
          powerDivisor = definition.powerDivisorBySpec and definition.powerDivisorBySpec[specID],
          config = ResolveResourceConfig(profile, definition, specID),
        }
      end
    end
  end

  return resources, specID
end

function Secondary.IsResourceVisible(resource)
  if resource.definition.isAlternatePower then
    return true
  end

  local mode = resource.config.visibilityMode
  if mode == "COMBAT" then
    return UnitAffectingCombat("player")
  elseif mode == "TARGET" then
    return UnitExists("target")
  elseif mode == "COMBAT_OR_TARGET" then
    return UnitAffectingCombat("player") or UnitExists("target")
  end
  return true
end

local function IsSpellOverridden(override)
  return C_Spell.GetOverrideSpell(override.spellID) == override.overrideSpellID
end

function Secondary.IsResourceActive(resource)
  if resource.config.visibilityMode ~= "ACTIVE" then
    return true
  end

  local definition = resource.definition
  return IsSpellOverridden(definition.activeOverride)
    or resource.config.timerHeight > 0 and IsSpellOverridden(definition.timerOverride)
end

function M:ResolveSecondaryResources()
  local profile = self.db.profile
  local revision = self._puiRuntimeConfigRevision or 0
  if self._puiSecondaryDefinitionDirty == false
    and self._puiSecondaryDefinitionProfile == profile
    and self._puiSecondaryDefinitionRevision == revision
  then
    return
  end

  -- Spec events can reach the new profile before its deferred settings refresh.
  if profile.secondary.__puiSpecResourcesMigrated ~= true then
    Secondary:NormalizeProfile(profile)
  end

  local resources, specID = ResolveDefinitions()
  local resourceByKey = {}
  for index = 1, #resources do
    local resource = resources[index]
    resourceByKey[resource.key] = resource
  end

  self.secondaryResources = resources
  self.secondaryResourceByKey = resourceByKey
  self.secondarySpecID = specID
  self._puiSecondaryDefinitionProfile = profile
  self._puiSecondaryDefinitionRevision = revision
  self._puiSecondaryDefinitionDirty = false
end

IsDefinitionEnabled = P:Def("IsDefinitionEnabled", IsDefinitionEnabled)
ResolveMaximum = P:Def("ResolveMaximum", ResolveMaximum)
Secondary.ResolveMaximum = ResolveMaximum
BuildConfigKey = P:Def("BuildConfigKey", BuildConfigKey)
ResolveResourceConfig = P:Def("ResolveResourceConfig", ResolveResourceConfig)
ResolveDefinitions = P:Def("ResolveDefinitions", ResolveDefinitions)
Secondary.IsResourceVisible = P:Def("IsResourceVisible", Secondary.IsResourceVisible)
Secondary.IsResourceActive = P:Def("IsResourceActive", Secondary.IsResourceActive)
M.ResolveSecondaryResources = P:Def("ResolveSecondaryResources", M.ResolveSecondaryResources)
