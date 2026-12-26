local _, ns = ...

local AuraWidget = {}
ns.AuraWidget = AuraWidget
local AuraSlotDriver = ns.AuraSlotDriver

local CreateFrame = CreateFrame
local table_sort = table.sort

local applicationThresholdPending = {}
local applicationThresholdParents = setmetatable({}, { __mode = "k" })
local applicationThresholdWork = CreateFrame("Frame")
applicationThresholdWork:Hide()
local RefreshApplicationThresholdSource
local QueueApplicationThresholdRefresh

AuraWidget.MAX_STACK_COLOR_THRESHOLD = 100
local STACK_COLOR_THRESHOLD_DEFAULT_COLOR = { 1, 0.82, 0, 1 }

local function NormalizeStackColorThreshold(threshold, index)
  if type(threshold) ~= "table" then
    threshold = {}
  end

  if threshold.enabled == nil then
    threshold.enabled = true
  else
    threshold.enabled = threshold.enabled == true
  end

  local defaultValue = math.min(AuraWidget.MAX_STACK_COLOR_THRESHOLD, (index or 1) + 1)
  threshold.value = math.floor((tonumber(threshold.value) or defaultValue) + 0.5)
  threshold.value = math.max(1, math.min(AuraWidget.MAX_STACK_COLOR_THRESHOLD, threshold.value))
  threshold.colorMode = threshold.colorMode == "CLASS" and "CLASS" or "CUSTOM"

  local color = type(threshold.color) == "table" and threshold.color or {}
  color[1] = tonumber(color[1] or color.r) or STACK_COLOR_THRESHOLD_DEFAULT_COLOR[1]
  color[2] = tonumber(color[2] or color.g) or STACK_COLOR_THRESHOLD_DEFAULT_COLOR[2]
  color[3] = tonumber(color[3] or color.b) or STACK_COLOR_THRESHOLD_DEFAULT_COLOR[3]
  color[4] = tonumber(color[4] or color.a) or STACK_COLOR_THRESHOLD_DEFAULT_COLOR[4]
  threshold.color = color

  return threshold
end

function AuraWidget.EnsureStackColorThresholds(config)
  if type(config) ~= "table" then
    return nil
  end

  local thresholds = type(config.stackColorThresholds) == "table"
    and config.stackColorThresholds
    or {}

  for index = 1, #thresholds do
    thresholds[index] = NormalizeStackColorThreshold(thresholds[index], index)
  end

  table_sort(thresholds, function(left, right)
    return left.value < right.value
  end)

  config.stackColorThresholds = thresholds
  return thresholds
end

function AuraWidget.AddStackColorThreshold(config, maximum)
  local thresholds = AuraWidget.EnsureStackColorThresholds(config)
  if not thresholds then
    return nil
  end

  maximum = math.floor((tonumber(maximum) or AuraWidget.MAX_STACK_COLOR_THRESHOLD) + 0.5)
  maximum = math.max(1, math.min(AuraWidget.MAX_STACK_COLOR_THRESHOLD, maximum))
  if #thresholds >= maximum then
    return nil
  end

  local used = {}
  for index = 1, #thresholds do
    used[thresholds[index].value] = true
  end

  local last = thresholds[#thresholds]
  local startValue = last and math.min(maximum, last.value + 1) or math.min(2, maximum)
  local value

  for candidate = startValue, maximum do
    if not used[candidate] then
      value = candidate
      break
    end
  end

  if not value then
    for candidate = 1, startValue - 1 do
      if not used[candidate] then
        value = candidate
        break
      end
    end
  end

  if not value then
    return nil
  end

  local threshold = NormalizeStackColorThreshold({
    enabled = true,
    value = value,
    colorMode = "CUSTOM",
    color = {
      STACK_COLOR_THRESHOLD_DEFAULT_COLOR[1],
      STACK_COLOR_THRESHOLD_DEFAULT_COLOR[2],
      STACK_COLOR_THRESHOLD_DEFAULT_COLOR[3],
      STACK_COLOR_THRESHOLD_DEFAULT_COLOR[4],
    },
  }, #thresholds + 1)

  thresholds[#thresholds + 1] = threshold
  table_sort(thresholds, function(left, right)
    return left.value < right.value
  end)

  return threshold
end

function AuraWidget.RemoveStackColorThreshold(config, index)
  local thresholds = AuraWidget.EnsureStackColorThresholds(config)
  if not thresholds or not thresholds[index] then
    return false
  end

  table.remove(thresholds, index)
  return true
end

local function ResolveStackColorThresholdColor(threshold, classColor)
  if threshold.colorMode == "CLASS" then
    classColor = classColor or {}
    return classColor.r or classColor[1] or 1,
      classColor.g or classColor[2] or 1,
      classColor.b or classColor[3] or 1,
      classColor.a or classColor[4] or 1
  end

  local color = threshold.color or {}
  return color[1] or color.r or 1,
    color[2] or color.g or 1,
    color[3] or color.b or 1,
    color[4] or color.a or 1
end

local function FeedApplicationThresholds(parts, value)
  local overlays = parts.applicationThresholds
  local count = math.min(parts.applicationThresholdCount or 0, #overlays)

  for index = 1, count do
    local overlay = overlays[index]
    if overlay.applicationThresholdValue ~= 1 then
      overlay:SetValue(value)
    end
  end
end

local function EnableApplicationThresholdFeed(parts)
  if parts.applicationThresholdFeedEnabled == true then
    return
  end

  local feed = parts.applicationThresholdFeed
  if not feed then
    feed = function(_, value)
      FeedApplicationThresholds(parts, value)
    end
    parts.applicationThresholdFeed = feed
  end

  parts.applicationBar:SetScript("OnValueChanged", feed)
  parts.applicationThresholdFeedEnabled = true
end

local function DisableApplicationThresholdFeed(parts)
  if parts.applicationThresholdFeedEnabled ~= true then
    return
  end

  parts.applicationBar:SetScript("OnValueChanged", nil)
  parts.applicationThresholdFeedEnabled = nil
end

local function EnsureApplicationThresholdOverlay(parts, index)
  local overlays = parts.applicationThresholds
  local overlay = overlays[index]
  if overlay then
    return overlay
  end

  local applicationBar = parts.applicationBar
  local parent = parts.applicationThresholdParent or applicationBar
  overlay = CreateFrame(
    "StatusBar",
    nil,
    parent,
    "DisableUntrustedLayoutScriptsTemplate"
  )
  overlay:SetAllPoints(applicationBar:GetStatusBarTexture())
  overlay:SetFrameLevel(applicationBar:GetFrameLevel() + index)
  overlay:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
  overlay:SetMinMaxValues(0, 1)
  overlay:SetValue(0)
  overlay:Hide()

  overlays[index] = overlay
  return overlay
end

local function ConfigureApplicationThresholdOverlay(
  parts,
  overlay,
  threshold,
  thresholdIndex,
  texturePath,
  orientation,
  reverseFill,
  classColor
)
  local applicationBar = parts.applicationBar
  local thresholdValue = tonumber(threshold.value) or 1
  local r, g, b, a = ResolveStackColorThresholdColor(threshold, classColor)

  overlay:SetOrientation(orientation or "HORIZONTAL")
  overlay:SetReverseFill(reverseFill == true)

  overlay:SetStatusBarTexture(texturePath or "Interface\\Buttons\\WHITE8X8")
  local texture = overlay:GetStatusBarTexture()
  texture:SetVertexColor(r, g, b, a)
  texture:SetDrawLayer("ARTWORK", 0)

  overlay:SetAlpha(1)
  overlay:SetFrameLevel(applicationBar:GetFrameLevel() + thresholdIndex)
  overlay:ClearAllPoints()
  overlay:SetAllPoints(applicationBar:GetStatusBarTexture())
  overlay:SetMinMaxValues(thresholdValue - 1, thresholdValue)
  overlay.applicationThresholdValue = thresholdValue
  overlay:SetValue(thresholdValue == 1 and 1 or 0)
  overlay:Show()
end

function AuraWidget.StopRuntime(owner)
  for parts in pairs(applicationThresholdPending) do
    if parts.applicationThresholdSource.owner == owner then
      applicationThresholdPending[parts] = nil
    end
  end
  if not next(applicationThresholdPending) then
    applicationThresholdWork:UnregisterAllEvents()
    applicationThresholdWork:Hide()
  end
end

function AuraWidget.ClearApplicationThresholdBar(parts)
  parts.applicationThresholdConfiguration = nil
  applicationThresholdPending[parts] = nil
  if not next(applicationThresholdPending) then
    applicationThresholdWork:UnregisterAllEvents()
    applicationThresholdWork:Hide()
  end
  if parts.applicationThresholdSource then
    AuraWidget.SetApplicationThresholdActive(parts, false)
  end
  local overlays = parts.applicationThresholds
  for index = 1, #overlays do
    overlays[index]:Hide()
  end

  parts.applicationThresholdCount = 0
  parts.applicationThresholdLayerCount = 0
  parts.applicationThresholdMaximum = nil
end

function AuraWidget.ConfigureApplicationThresholds(
  parts,
  thresholds,
  texturePath,
  orientation,
  reverseFill,
  classColor,
  maximum
)
  maximum = math.floor((tonumber(maximum) or 1) + 0.5)
  maximum = math.max(1, maximum)

  local config = parts.applicationThresholdConfiguration
  local anchor = parts.button and parts.applicationBar:GetStatusBarTexture()
  local frameLevel = parts.button and parts.applicationBar:GetFrameLevel()
  local alpha = parts.applicationThresholdAlpha or 1
  local inputCount = type(thresholds) == "table" and #thresholds or 0
  if parts.button and config
    and config.texturePath == texturePath
    and config.orientation == orientation
    and config.reverseFill == reverseFill
    and config.maximum == maximum
    and config.anchor == anchor
    and config.frameLevel == frameLevel
    and config.alpha == alpha
    and #config.inputs == inputCount
  then
    local matches = true
    for index = 1, inputCount do
      local threshold = thresholds[index]
      local input = config.inputs[index]
      local r, g, b, a = ResolveStackColorThresholdColor(threshold, classColor)
      if input.enabled ~= threshold.enabled
        or input.value ~= tonumber(threshold.value)
        or input.r ~= r or input.g ~= g or input.b ~= b or input.a ~= a
      then
        matches = false
        break
      end
    end
    if matches then
      return
    end
  end

  local active = {}
  local inputs = parts.button and {}
  if type(thresholds) == "table" then
    for index = 1, #thresholds do
      local threshold = thresholds[index]
      local value = threshold and tonumber(threshold.value)
      if inputs then
        local r, g, b, a = ResolveStackColorThresholdColor(threshold, classColor)
        inputs[index] = {
          enabled = threshold.enabled, value = value,
          r = r, g = g, b = b, a = a,
        }
      end

      if threshold
        and threshold.enabled == true
        and value
        and value >= 1
        and value <= maximum
      then
        if inputs then
          local input = inputs[index]
          active[#active + 1] = {
            value = value,
            color = { input.r, input.g, input.b, input.a },
          }
        else
          active[#active + 1] = threshold
        end
      end
    end
  end

  table_sort(active, function(left, right)
    return left.value < right.value
  end)

  if parts.button then
    parts.applicationThresholdConfiguration = {
      thresholds = active,
      inputs = inputs,
      texturePath = texturePath,
      orientation = orientation,
      reverseFill = reverseFill,
      classColor = classColor,
      maximum = maximum,
      anchor = anchor,
      frameLevel = frameLevel,
      alpha = alpha,
    }
    parts.applicationThresholdCount = #active
    parts.applicationThresholdLayerCount = #active
    parts.applicationThresholdMaximum = maximum
    if parts.applicationThresholdSource then
      RefreshApplicationThresholdSource(parts)
    end
    return
  end

  local overlays = parts.applicationThresholds
  local overlayCount = 0

  for thresholdIndex = 1, #active do
    local overlay = EnsureApplicationThresholdOverlay(parts, thresholdIndex)
    if overlay then
      overlayCount = thresholdIndex
      ConfigureApplicationThresholdOverlay(
        parts,
        overlay,
        active[thresholdIndex],
        thresholdIndex,
        texturePath,
        orientation,
        reverseFill,
        classColor
      )
    end
  end

  for index = overlayCount + 1, #overlays do
    overlays[index]:Hide()
  end

  parts.applicationThresholdCount = overlayCount
  parts.applicationThresholdLayerCount = overlayCount
  parts.applicationThresholdMaximum = maximum

  if overlayCount > 0 then
    EnableApplicationThresholdFeed(parts)
    parts.applicationThresholdsDirty = true
  else
    DisableApplicationThresholdFeed(parts)
    parts.applicationThresholdsDirty = nil
  end
end

local function ApplicationThresholdDataRestricted()
  return InCombatLockdown()
    or C_Secrets.ShouldAurasBeSecret()
    or C_Secrets.ShouldCooldownsBeSecret()
end

local function ConfigureNativeApplicationThreshold(parts, source, index)
  local config = parts.applicationThresholdConfiguration
  local threshold = config.thresholds[index]
  local gates = source.gates
  local gate = gates[index]
  if not gate then
    gate = {}
    gates[index] = gate
    gate.slot = AuraSlotDriver:CreateSlot(source.slot.unit, source.slot.filter, {
      candidateFilters = { includeSpellIDs = source.spellIDs },
      initializeFrame = function(button)
        gate.button = button
        button:SetAllPoints(parts.applicationThresholdParent)
        button:EnableMouse(false)
        gate.bar = CreateFrame("StatusBar", nil, button, "DisableUntrustedLayoutScriptsTemplate")
        gate.bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
        gate.bar:SetStatusBarColor(1, 1, 1, 0)
        gate.texture = gate.bar:CreateTexture(nil, "ARTWORK")
      end,
    })
  end

  AuraSlotDriver:SetSlotFilter(gate.slot, source.slot.filter)
  AuraSlotDriver:SetSlotCandidates(gate.slot, { includeSpellIDs = source.spellIDs })
  gate.button:SetFrameStrata(parts.applicationThresholdParent:GetFrameStrata())
  gate.bar:SetFrameLevel(config.frameLevel + index)
  gate.bar:ClearAllPoints()
  gate.bar:SetAllPoints(config.anchor)
  gate.button:SetAlpha(config.alpha)
  gate.texture:SetTexture(config.texturePath or "Interface\\Buttons\\WHITE8X8")
  gate.texture:ClearAllPoints()
  gate.texture:SetAllPoints(config.anchor)
  gate.texture:SetVertexColor(ResolveStackColorThresholdColor(threshold, config.classColor))

  if gate.minimum ~= threshold.value or gate.maximum ~= config.maximum then
    gate.minimum = threshold.value
    gate.maximum = config.maximum
    -- Only visibility is used; the colored texture follows the original fill.
    gate.button:SetApplicationBar(gate.bar, {
      minApplications = threshold.value,
      maxApplications = math.max(config.maximum, threshold.value + 1),
      interpolation = Enum.StatusBarInterpolation.Immediate,
    })
  end
end

function AuraWidget.SetApplicationThresholdActive(parts, active, presentationChanged)
  local source = parts.applicationThresholdSource
  local config = parts.applicationThresholdConfiguration
  active = active == true
    and config ~= nil
    and #config.thresholds > 0
    and parts.applicationThresholdParent:IsShown()

  if source.active == active and not presentationChanged then
    return
  end

  for index = 1, #source.gates do
    AuraSlotDriver:SetSlotActive(source.gates[index].slot, active and index <= (parts.applicationThresholdCount or 0))
  end

  source.active = active
end

RefreshApplicationThresholdSource = function(parts)
  local source = parts.applicationThresholdSource
  local config = parts.applicationThresholdConfiguration
  if not config then
    AuraWidget.SetApplicationThresholdActive(parts, false)
    return
  end

  if source.appliedConfiguration == config and not source.presentationDirty then
    AuraWidget.SetApplicationThresholdActive(parts, source.slot.active)
    return
  end

  if ApplicationThresholdDataRestricted() then
    applicationThresholdPending[parts] = true
    AuraWidget.SetApplicationThresholdActive(parts, source.slot.active, true)
    QueueApplicationThresholdRefresh()
    return
  end
  applicationThresholdPending[parts] = nil

  for index = 1, #config.thresholds do
    ConfigureNativeApplicationThreshold(parts, source, index)
  end
  source.appliedConfiguration = config
  source.presentationDirty = nil
  AuraWidget.SetApplicationThresholdActive(parts, source.slot.active, true)
end

function AuraWidget.ConfigureApplicationThresholdSource(owner, parts, slot, spellIDs)
  local source = parts.applicationThresholdSource
  if not source then
    source = { owner = owner, slot = slot, gates = {}, active = false }
    parts.applicationThresholdSource = source
    slot.applicationThresholdParts = parts
    local parent = parts.applicationThresholdParent
    local sources = applicationThresholdParents[parent]
    if not sources then
      sources = {}
      applicationThresholdParents[parent] = sources
      parent:HookScript("OnShow", function()
        for ownedParts in pairs(sources) do
          AuraWidget.SetApplicationThresholdActive(ownedParts, ownedParts.applicationThresholdSource.slot.active)
        end
      end)
      parent:HookScript("OnHide", function()
        for ownedParts in pairs(sources) do
          AuraWidget.SetApplicationThresholdActive(ownedParts, false)
        end
      end)
    end
    sources[parts] = true
  end
  if source.spellIDs ~= spellIDs or source.filter ~= slot.filter then
    source.spellIDs = spellIDs
    source.filter = slot.filter
    source.presentationDirty = true
  end
  RefreshApplicationThresholdSource(parts)
end

QueueApplicationThresholdRefresh = function()
  applicationThresholdWork:RegisterEvent("PLAYER_REGEN_ENABLED")
  applicationThresholdWork:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
  applicationThresholdWork:Show()
end

applicationThresholdWork:SetScript("OnEvent", function()
  applicationThresholdWork:Show()
end)

applicationThresholdWork:SetScript("OnUpdate", function(frame)
  frame:Hide()
  if ApplicationThresholdDataRestricted() then
    return
  end

  for parts in pairs(applicationThresholdPending) do
    RefreshApplicationThresholdSource(parts)
  end
  frame:Hide()

  if not next(applicationThresholdPending) then
    frame:UnregisterAllEvents()
  end
end)

function AuraWidget.BindApplicationDurationButton(button, parts)
  parts = parts or button.__puiAuraApplicationDurationParts or {}
  if parts.__puiBoundButton == button then
    return parts
  end

  button.__puiAuraApplicationDurationParts = parts
  parts.__puiBoundButton = button
  parts.button = button
  parts.applicationBase = button.PUIApplicationBase
  parts.applicationBar = button.PUIApplicationBar
  parts.applicationThresholds = parts.applicationThresholds or {}
  parts.applicationHolder = button.PUIApplicationHolder
  parts.applicationText = parts.applicationHolder.PUIApplicationCount
  parts.durationBar = button.PUIDurationBar
  parts.durationTextHolder = button.PUIDurationTextHolder
  parts.durationText = parts.durationTextHolder.PUIDurationText
  parts.durationCooldown = button.PUIDurationCooldown
  parts.icon = button.PUIIcon

  parts.applicationText:SetDrawLayer("OVERLAY", 7)
  parts.durationText:SetDrawLayer("OVERLAY", 7)
  parts.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  parts.icon:SetDrawLayer("ARTWORK", -1)
  parts.durationCooldown:SetDrawEdge(false)
  parts.durationCooldown:SetDrawBling(false)
  parts.durationCooldown:SetUseCircularEdge(false)
  parts.durationCooldown:SetDrawSwipe(true)

  return parts
end

function AuraWidget.BindIconButton(button)
  local parts = button.__puiAuraIconParts
  if parts then
    return parts
  end

  local textHolder = button.PUITextHolder
  parts = {
    button = button,
    icon = button.PUIIcon,
    cooldown = button.PUIDurationCooldown,
    textHolder = textHolder,
    count = textHolder.PUIApplicationCount,
    duration = textHolder.PUIDurationText,
  }
  button.__puiAuraIconParts = parts

  parts.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  parts.cooldown:SetDrawEdge(false)
  parts.cooldown:SetDrawBling(false)
  parts.cooldown:SetHideCountdownNumbers(true)
  parts.cooldown:SetReverse(true)
  parts.cooldown:SetSwipeColor(0, 0, 0, 0.65)
  parts.textHolder:SetFrameLevel(parts.cooldown:GetFrameLevel() + 1)

  button.Icon = parts.icon
  button.Cooldown = parts.cooldown
  button.Count = parts.count
  button.Duration = parts.duration

  button:SetIcon(parts.icon)
  button:SetDurationCooldown(parts.cooldown)
  button:SetApplicationCount(parts.count, {})

  return parts
end

function AuraWidget.ConfigureApplicationBar(parts, maxApplications, interpolation)
  if parts.applicationBarEnabled
    and parts.maxApplications == maxApplications
    and parts.applicationInterpolation == interpolation
    and parts.applicationThresholdsDirty ~= true
  then
    parts.applicationBar:Show()
    return
  end

  if parts.applicationBarEnabled then
    parts.button:ClearApplicationBar()
  end

  parts.applicationBarEnabled = true
  parts.maxApplications = maxApplications
  parts.applicationInterpolation = interpolation
  parts.applicationThresholdsDirty = nil
  parts.button:SetApplicationBar(parts.applicationBar, {
    maxApplications = maxApplications,
    interpolation = interpolation,
  })
  parts.applicationBar:Show()
end

function AuraWidget.DisableApplicationBar(parts)
  if parts.applicationBarEnabled then
    parts.button:ClearApplicationBar()
    parts.applicationBarEnabled = false
    parts.maxApplications = nil
    parts.applicationInterpolation = nil
  end

  parts.applicationThresholdsDirty = nil
  DisableApplicationThresholdFeed(parts)
  parts.applicationBase:Hide()
  parts.applicationBar:Hide()
  AuraWidget.ClearApplicationThresholdBar(parts)
end

function AuraWidget.ConfigureApplicationCount(parts, formatter)
  if not parts.applicationCountEnabled
    or parts.applicationFormatterBinding ~= formatter
  then
    if parts.applicationCountEnabled then
      parts.button:ClearApplicationCount()
    end

    parts.applicationCountEnabled = true
    parts.applicationFormatterBinding = formatter
    parts.button:SetApplicationCount(parts.applicationText, {
      formatter = formatter,
    })
  end

  parts.applicationHolder:Show()
  parts.applicationText:Show()
end

function AuraWidget.DisableApplicationCount(parts)
  if parts.applicationCountEnabled then
    parts.button:ClearApplicationCount()
    parts.applicationCountEnabled = false
    parts.applicationFormatterBinding = nil
  end

  parts.applicationText:Hide()
  parts.applicationHolder:Hide()
end

function AuraWidget.ConfigureDurationBar(parts, interpolation, direction)
  if not parts.durationBarEnabled
    or parts.durationInterpolation ~= interpolation
    or parts.durationDirection ~= direction
  then
    if parts.durationBarEnabled then
      parts.button:ClearDurationBar()
    end

    parts.durationBarEnabled = true
    parts.durationInterpolation = interpolation
    parts.durationDirection = direction
    parts.button:SetDurationBar(parts.durationBar, {
      interpolation = interpolation,
      direction = direction,
    })
  end

  parts.durationBar:Show()
end

function AuraWidget.DisableDurationBar(parts)
  if parts.durationBarEnabled then
    parts.button:ClearDurationBar()
    parts.durationBarEnabled = false
    parts.durationInterpolation = nil
    parts.durationDirection = nil
  end

  parts.durationBar:Hide()
end

function AuraWidget.ConfigureDurationText(parts, formatter)
  if not parts.durationTextEnabled
    or parts.durationFormatterBinding ~= formatter
  then
    if parts.durationTextEnabled then
      parts.button:ClearDurationText()
    end

    parts.durationTextEnabled = true
    parts.durationFormatterBinding = formatter
    parts.button:SetDurationText(parts.durationText, {
      textFormatter = formatter,
    })
  end

  parts.durationTextHolder:Show()
  parts.durationText:Show()
end

function AuraWidget.DisableDurationText(parts)
  if parts.durationTextEnabled then
    parts.button:ClearDurationText()
    parts.durationTextEnabled = false
    parts.durationFormatterBinding = nil
  end

  parts.durationText:Hide()
  parts.durationTextHolder:Hide()
end

function AuraWidget.ConfigureIcon(parts)
  if not parts.iconEnabled then
    parts.iconEnabled = true
    parts.button:SetIcon(parts.icon)
  end

  parts.icon:Show()
end

function AuraWidget.DisableIcon(parts)
  if parts.iconEnabled then
    parts.button:ClearIcon()
    parts.iconEnabled = false
  end

  parts.icon:Hide()
end

function AuraWidget.ConfigureDurationCooldown(parts)
  if not parts.durationCooldownEnabled then
    parts.durationCooldownEnabled = true
    parts.button:SetDurationCooldown(parts.durationCooldown)
  end

  parts.durationCooldown:Show()
end

function AuraWidget.DisableDurationCooldown(parts)
  if parts.durationCooldownEnabled then
    parts.button:ClearDurationCooldown()
    parts.durationCooldownEnabled = false
  end

  parts.durationCooldown:Hide()
end

local P = select(1, ns.Pleebug:DropIn(AuraWidget, { name = "Core.AuraWidget" }))
AuraWidget.BindApplicationDurationButton = P:Def(
  "AuraWidget.BindApplicationDurationButton",
  AuraWidget.BindApplicationDurationButton
)
AuraWidget.BindIconButton = P:Def("AuraWidget.BindIconButton", AuraWidget.BindIconButton)
NormalizeStackColorThreshold = P:Def(
  "AuraWidget.NormalizeStackColorThreshold",
  NormalizeStackColorThreshold
)
AuraWidget.EnsureStackColorThresholds = P:Def(
  "AuraWidget.EnsureStackColorThresholds",
  AuraWidget.EnsureStackColorThresholds
)
AuraWidget.AddStackColorThreshold = P:Def(
  "AuraWidget.AddStackColorThreshold",
  AuraWidget.AddStackColorThreshold
)
AuraWidget.RemoveStackColorThreshold = P:Def(
  "AuraWidget.RemoveStackColorThreshold",
  AuraWidget.RemoveStackColorThreshold
)
ResolveStackColorThresholdColor = P:Def(
  "AuraWidget.ResolveStackColorThresholdColor",
  ResolveStackColorThresholdColor
)
AuraWidget.ResolveStackColorThresholdColor = ResolveStackColorThresholdColor
FeedApplicationThresholds = P:Def(
  "AuraWidget.FeedApplicationThresholds",
  FeedApplicationThresholds
)
EnableApplicationThresholdFeed = P:Def(
  "AuraWidget.EnableApplicationThresholdFeed",
  EnableApplicationThresholdFeed
)
DisableApplicationThresholdFeed = P:Def(
  "AuraWidget.DisableApplicationThresholdFeed",
  DisableApplicationThresholdFeed
)
EnsureApplicationThresholdOverlay = P:Def(
  "AuraWidget.EnsureApplicationThresholdOverlay",
  EnsureApplicationThresholdOverlay
)
ConfigureApplicationThresholdOverlay = P:Def(
  "AuraWidget.ConfigureApplicationThresholdOverlay",
  ConfigureApplicationThresholdOverlay
)
AuraWidget.ConfigureApplicationThresholds = P:Def(
  "AuraWidget.ConfigureApplicationThresholds",
  AuraWidget.ConfigureApplicationThresholds
)
AuraWidget.ConfigureApplicationThresholdSource = P:Def(
  "AuraWidget.ConfigureApplicationThresholdSource", AuraWidget.ConfigureApplicationThresholdSource
)
AuraWidget.SetApplicationThresholdActive = P:Def(
  "AuraWidget.SetApplicationThresholdActive", AuraWidget.SetApplicationThresholdActive
)
AuraWidget.ClearApplicationThresholdBar = P:Def(
  "AuraWidget.ClearApplicationThresholdBar",
  AuraWidget.ClearApplicationThresholdBar
)
AuraWidget.ConfigureApplicationBar = P:Def(
  "AuraWidget.ConfigureApplicationBar",
  AuraWidget.ConfigureApplicationBar
)
AuraWidget.DisableApplicationBar = P:Def(
  "AuraWidget.DisableApplicationBar",
  AuraWidget.DisableApplicationBar
)
AuraWidget.ConfigureApplicationCount = P:Def(
  "AuraWidget.ConfigureApplicationCount",
  AuraWidget.ConfigureApplicationCount
)
AuraWidget.DisableApplicationCount = P:Def(
  "AuraWidget.DisableApplicationCount",
  AuraWidget.DisableApplicationCount
)
AuraWidget.ConfigureDurationBar = P:Def(
  "AuraWidget.ConfigureDurationBar",
  AuraWidget.ConfigureDurationBar
)
AuraWidget.DisableDurationBar = P:Def("AuraWidget.DisableDurationBar", AuraWidget.DisableDurationBar)
AuraWidget.ConfigureDurationText = P:Def(
  "AuraWidget.ConfigureDurationText",
  AuraWidget.ConfigureDurationText
)
AuraWidget.DisableDurationText = P:Def(
  "AuraWidget.DisableDurationText",
  AuraWidget.DisableDurationText
)
AuraWidget.ConfigureIcon = P:Def("AuraWidget.ConfigureIcon", AuraWidget.ConfigureIcon)
AuraWidget.DisableIcon = P:Def("AuraWidget.DisableIcon", AuraWidget.DisableIcon)
AuraWidget.ConfigureDurationCooldown = P:Def(
  "AuraWidget.ConfigureDurationCooldown",
  AuraWidget.ConfigureDurationCooldown
)
AuraWidget.DisableDurationCooldown = P:Def(
  "AuraWidget.DisableDurationCooldown",
  AuraWidget.DisableDurationCooldown
)
