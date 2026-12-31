local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local _G = _G
local CreateFrame = _G.CreateFrame
local GetTime = _G.GetTime
local UnitClass = _G.UnitClass
local RAID_CLASS_COLORS = _G.RAID_CLASS_COLORS
local ipairs = _G.ipairs
local tostring = _G.tostring
local math_floor = _G.math.floor
local math_max = _G.math.max
local Presentation = ns.Presentation
local PCMPresentation = ns.PCMPresentation
local AuraWidget = ns.AuraWidget
local Cooldowns = ns.Modules.CooldownManager
local BuffBars = ns.Modules.PCM_BB
local _, PLAYER_CLASS = UnitClass("player")
local PLAYER_CLASS_COLOR = RAID_CLASS_COLORS[PLAYER_CLASS]
local Shared = ns.PCMPreviewShared
local WHITE_TEXTURE = Shared.WHITE_TEXTURE
local PCMPreview_ConfigureGlow = Shared.ConfigureGlow
local PCMPreview_HideGlow = Shared.HideGlow
local PCMPreview_GetSafeSpellTexture = Shared.GetSafeSpellTexture
local PCMPreview_CreateBar = Shared.CreateBar
local PCMPreview_GetClassBarColor = Shared.GetClassBarColor
local PCMPreview_GetLiveMaxCharges = Shared.GetLiveMaxCharges
local PCMPreview_ConfigureCustomBar = Shared.ConfigureCustomBar
local PCMPreview = ns.PCMPreview

local function PCMPreview_BuildInstallerEntry(draft)
  local kind = draft.kind
  local config

  if kind == "cooldown" then
    config = Cooldowns.NormalizeSpellBarEntry({}, nil)
  elseif kind == "charge" then
    config = Cooldowns.NormalizeCooldownStackBarEntry({}, nil)
  else
    config = BuffBars.EnsureStackBarDefaults({ kind = kind }, nil)
  end

  local previewDraft = CopyTable(draft)
  ns.PCM_ApplyInstallerDraft(config, previewDraft)

  if kind == "cooldown" then
    config = Cooldowns.NormalizeSpellBarEntry(config, nil)
  elseif kind == "charge" then
    config = Cooldowns.NormalizeCooldownStackBarEntry(config, nil)
  else
    config.kind = kind
    config = BuffBars.EnsureStackBarDefaults(config, nil)
  end

  local spellID = draft.spellID
  local texture = spellID and PCMPreview_GetSafeSpellTexture(spellID) or nil

  return {
    kind = kind,
    title = "Preview",
    spellID = spellID,
    texture = texture or 134400,
    config = config,
  }
end

local function PCMPreview_EnsureInstallerIcon(host)
  local icon = host.__puiPCMInstallerIcon
  if icon then
    return icon
  end

  icon = Presentation.Create("PCMIcon", host)
  icon.frame:SetFrameLevel(host:GetFrameLevel() + 4)
  icon.pips = {}
  host.__puiPCMInstallerIcon = icon
  return icon
end

local function PCMPreview_EnsureInstallerBar(host)
  local bar = host.__puiPCMInstallerBar
  if bar then
    return bar
  end

  bar = PCMPreview_CreateBar(host)
  host.__puiPCMInstallerBar = bar
  return bar
end

local function PCMPreview_HideInstallerPips(icon)
  for index = 1, #icon.pips do
    icon.pips[index]:Hide()
  end
end

local function PCMPreview_ConfigureInstallerPips(icon, count, current)
  PCMPreview_HideInstallerPips(icon)
  local width = math_max(1, icon.frame:GetWidth())
  local gap = 1
  local pipWidth = math_max(1, (width - ((count - 1) * gap)) / count)

  for index = 1, count do
    local pip = icon.pips[index]
    if not pip then
      pip = CreateFrame("StatusBar", nil, icon.frame)
      pip:SetStatusBarTexture(WHITE_TEXTURE)
      pip:SetStatusBarColor(0.25, 0.75, 1, 1)
      icon.pips[index] = pip
    end

    pip:ClearAllPoints()
    pip:SetPoint("BOTTOMLEFT", icon.frame, "BOTTOMLEFT", (index - 1) * (pipWidth + gap), 0)
    pip:SetSize(pipWidth, 3)
    pip:SetMinMaxValues(index - 1, index)
    pip:SetValue(current)
    pip:Show()
  end
end

local function PCMPreview_ConfigureInstallerStackStrip(icon, config, count)
  local strip = icon.stackStrip
  if not strip then
    strip = CreateFrame("StatusBar", nil, icon.frame)
    strip:SetStatusBarTexture(WHITE_TEXTURE)
    icon.stackStrip = strip
  end

  local maximum = config.maxStacks
  local baseR, baseG, baseB, baseA = PCMPreview_GetClassBarColor(
    config,
    { 0.74, 0.48, 0.92, 1 }
  )

  strip:ClearAllPoints()
  strip:SetPoint("BOTTOMLEFT", icon.frame, "BOTTOMLEFT", 1, 1)
  strip:SetPoint("BOTTOMRIGHT", icon.frame, "BOTTOMRIGHT", -1, 1)
  strip:SetHeight(3)
  strip:SetMinMaxValues(0, maximum)
  strip:SetStatusBarColor(baseR, baseG, baseB, baseA)

  local thresholdParts = icon.stackStripThresholdParts
  if not thresholdParts then
    thresholdParts = {
      applicationBar = strip,
      applicationThresholds = {},
    }
    icon.stackStripThresholdParts = thresholdParts
  end

  AuraWidget.ConfigureApplicationThresholds(
    thresholdParts,
    config.stackColorThresholds,
    WHITE_TEXTURE,
    "HORIZONTAL",
    false,
    PLAYER_CLASS_COLOR,
    maximum
  )

  strip:SetValue(count)
  strip:Show()
end

local function PCMPreview_GetInstallerState(draft, state)
  local active = state == "ACTIVE"
  local ready = state == "READY" or state == "INACTIVE"
  local shown

  if active then
    shown = draft.showActive == true
      and not (draft.showOnlyWhenMissing and (draft.kind == "duration" or draft.kind == "stack"))
  elseif state == "INACTIVE" and (draft.kind == "duration" or draft.kind == "stack") then
    shown = draft.showOnlyWhenActive ~= true
  elseif ready then
    shown = draft.showReady == true
  else
    shown = draft.showCooldown == true
  end

  local alpha = active and draft.activeAlpha
    or ready and draft.readyAlpha
    or draft.cooldownAlpha
  local desaturated = active and draft.desaturateActive == true
    or ready and draft.desaturateReady == true
    or not active and not ready and draft.desaturateCooldown == true
  local glowStyle = active and draft.activeGlowStyle
    or ready and draft.readyGlowStyle
    or draft.cooldownGlowStyle
  local glowColor = active and draft.icon.activeAuraGlowColor
    or ready and draft.icon.readyGlowColor
    or draft.icon.cooldownGlowColor

  if active and draft.customGlowEnabled ~= true then
    glowStyle = "NONE"
  end

  return shown, alpha / 100, desaturated, glowStyle, glowColor, active
end

local function PCMPreview_RenderInstallerIcon(host, entry, draft, state, still)
  local icon = PCMPreview_EnsureInstallerIcon(host)
  local config = entry.config
  local iconConfig = config.icon
  local shown, alpha, desaturated, glowStyle, glowColor, active = PCMPreview_GetInstallerState(draft, state)
  local maximum = entry.kind == "charge"
      and PCMPreview_GetLiveMaxCharges(entry.spellID)
    or entry.kind == "stack"
      and config.maxStacks
    or 1
  local count = entry.kind == "charge"
      and (state == "READY" and maximum or state == "EMPTY" and 0 or math_max(0, maximum - 1))
    or entry.kind == "stack" and state == "ACTIVE"
      and math_max(1, math_floor(maximum * 0.6 + 0.5))
    or 0
  local cooldownActive = state == "COOLDOWN" or state == "RECHARGING" or state == "EMPTY" or state == "ACTIVE"
  local size = iconConfig.size

  Presentation.Apply("PCMIcon", icon, {
    size = size,
    inset = 0,
    backgroundColor = iconConfig.backgroundColor,
    borderColor = iconConfig.borderColor,
    borderSize = iconConfig.chromeStyle == "BLIZZARD" and 0
      or iconConfig.chromeStyle == "SQUARE" and 1
      or iconConfig.borderSize,
    cooldownFont = {
      font = iconConfig.font,
      size = iconConfig.fontSize * iconConfig.durationTextScale / 100,
      flags = iconConfig.outline,
      color = iconConfig.durationTextColor,
    },
    chargeFont = {
      font = iconConfig.font,
      size = iconConfig.countFontSize * iconConfig.countTextScale / 100,
      flags = iconConfig.outline,
      color = iconConfig.countTextColor,
    },
    visible = true,
  }, {
    icon = entry.texture,
    cooldownText = cooldownActive and iconConfig.showDuration == true and "3" or "",
    chargeText = iconConfig.showCount == true and (entry.kind == "charge" or count > 0) and tostring(count) or "",
    glow = false,
  })

  icon.frame:ClearAllPoints()
  icon.frame:SetPoint("CENTER", host, "CENTER", 0, 12)
  icon.frame:SetAlpha(shown and alpha or 0)
  icon.icon:SetDesaturated(desaturated)
  icon.cooldown:SetDrawSwipe(cooldownActive and iconConfig.showSwipe == true)
  icon.cooldown:SetDrawEdge(cooldownActive and iconConfig.showSwipe == true)
  icon.cooldown:SetShown(cooldownActive and iconConfig.showSwipe == true)
  icon.cooldownText:SetShown(cooldownActive and iconConfig.showDuration == true)
  icon.chargeText:SetShown(iconConfig.showCount == true and (entry.kind == "charge" or count > 0))

  if cooldownActive and iconConfig.showSwipe == true then
    icon.cooldown:SetCooldown(still and GetTime() - 1 or GetTime(), 3)
  else
    icon.cooldown:Clear()
  end
  icon.cooldown:SetPaused(still)

  PCMPreview_HideInstallerPips(icon)
  if icon.stackStrip then
    icon.stackStrip:Hide()
  end

  if entry.kind == "charge" and iconConfig.showPips == true then
    PCMPreview_ConfigureInstallerPips(icon, maximum, count)
  elseif entry.kind == "stack" and iconConfig.showStackStrip == true then
    PCMPreview_ConfigureInstallerStackStrip(icon, config, count)
  end

  PCMPreview_ConfigureGlow(
    icon,
    icon.frame,
    math_max(1, icon.frame:GetWidth()),
    math_max(1, icon.frame:GetHeight()),
    shown and glowStyle or "NONE",
    glowColor,
    active and config.buffGlowDesign or nil,
    active and config.buffGlowThickness or nil
  )

  icon.frame:Show()
  return icon
end

local function PCMPreview_SetInstallerBarDesaturated(bar, desaturated)
  bar.status:GetStatusBarTexture():SetDesaturated(desaturated)
  bar.icon:SetDesaturated(desaturated)
  bar.durationStatus:GetStatusBarTexture():SetDesaturated(desaturated)
  bar.durationIcon:SetDesaturated(desaturated)
  for _, slot in ipairs(bar.chargeSlots) do
    slot.fullBar:GetStatusBarTexture():SetDesaturated(desaturated)
  end
end

local function PCMPreview_SetInstallerDuration(bar, active, still)
  local status = bar.__puiPCMPreviewDurationStatus
  local text = bar.__puiPCMPreviewDurationText
  local value = active and 0.6 or 0

  if status then
    status:SetMinMaxValues(0, 1)
    status:SetValue(
      bar.__puiPCMPreviewDurationDrain and (1 - value) or value
    )
  end

  if text and text:IsShown() then
    text:SetText(active and "3" or "")
  end

  if bar.__puiPCMPreviewDurationIcon then
    bar.durationCooldown:SetShown(active)
    if active then
      bar.durationCooldown:SetCooldown(still and GetTime() - 2 or GetTime(), 5)
    else
      bar.durationCooldown:Clear()
    end
    bar.durationCooldown:SetPaused(still)
    if bar.durationIconText:IsShown() then
      bar.durationIconText:SetText(active and "3" or "")
    end
  end
end

local function PCMPreview_RenderInstallerBar(host, entry, draft, state, still)
  local bar = PCMPreview_EnsureInstallerBar(host)
  local config = entry.config
  local shown, alpha, desaturated, glowStyle, glowColor, active = PCMPreview_GetInstallerState(draft, state)

  PCMPreview_ConfigureCustomBar(bar, entry, 1, host, 0, 1)
  bar.frame:ClearAllPoints()
  bar.frame:SetPoint("CENTER", host, "CENTER", 0, 12)
  bar.frame:SetAlpha(shown and alpha or 0)
  bar.label:Hide()
  PCMPreview_SetInstallerBarDesaturated(bar, desaturated)

  if entry.kind == "charge" then
    local maximum = bar.__puiPCMPreviewMaxCharges
    local count = state == "READY" and maximum or state == "EMPTY" and 0 or math_max(0, maximum - 1)
    PCMPresentation.ApplyChargeCount(bar.chargePresentation, count)
    for index = 1, maximum do
      local slot = bar.chargeSlots[index]
      local recharging = (state == "RECHARGING" or state == "EMPTY") and index == count + 1
      slot.rechargeBar:SetShown(recharging)
      if recharging then
        slot.rechargeBar:SetMinMaxValues(0, 1)
        slot.rechargeBar:SetValue(config.durationBarFillMode == "drain" and 0.35 or 0.65)
      end
    end
    local rechargingSlot = state ~= "READY" and bar.chargeSlots[count + 1]
    PCMPresentation.AnchorChargeTimerText(
      bar.chargePresentation,
      config,
      state ~= "READY",
      rechargingSlot and rechargingSlot.rechargeBar
    )
    bar.chargePresentation.timerText:SetText(state == "READY" and "" or "3")
    bar.chargePresentation.timerText:SetShown(config.showText ~= false and state ~= "READY")
  elseif entry.kind == "stack" then
    local maximum = bar.__puiPCMPreviewMaxStacks
    local count = state == "ACTIVE" and math_max(1, math_floor(maximum * 0.6 + 0.5)) or 0
    for index = 1, maximum do
      local fillIndex = bar.__puiPCMPreviewStackReverse and (maximum - index + 1) or index
      bar.stackSegments[index]:SetValue(fillIndex <= count and 1 or 0)
    end
    if bar.valueText:IsShown() then
      bar.valueText:SetText(tostring(count))
    end
    PCMPreview_SetInstallerDuration(bar, state == "ACTIVE", still)
  elseif entry.kind == "duration" then
    PCMPreview_SetInstallerDuration(bar, state == "ACTIVE", still)
  else
    local ready = state == "READY"
    bar.status:SetMinMaxValues(0, 1)
    bar.status:SetValue(
      ready and (config.direction == "drain" and 0 or 1)
        or config.direction == "drain" and 0.35 or 0.65
    )
    if bar.valueText:IsShown() then
      bar.valueText:SetText(ready and "Ready" or state == "ACTIVE" and "Active" or "3")
    end
  end

  PCMPreview_ConfigureGlow(
    bar,
    bar.frame,
    math_max(1, bar.frame:GetWidth()),
    math_max(1, bar.frame:GetHeight()),
    shown and glowStyle or "NONE",
    glowColor,
    active and config.buffGlowDesign or nil,
    active and config.buffGlowThickness or nil
  )

  bar.frame:Show()
  return bar
end

function PCMPreview.RenderInstallerDraft(host, draft, state)
  local entry = PCMPreview_BuildInstallerEntry(draft)
  PCMPreview.HideInstallerDraft(host)
  local still = not ns.OptionsMotion.IsEnabled()

  if draft.presentation == "BUTTON" then
    PCMPreview_RenderInstallerIcon(host, entry, draft, state, still)
  else
    PCMPreview_RenderInstallerBar(host, entry, draft, state, still)
  end
end

function PCMPreview.HideInstallerDraft(host)
  local icon = host.__puiPCMInstallerIcon
  if icon then
    PCMPreview_HideGlow(icon)
    icon.cooldown:Clear()
    icon.frame:Hide()
  end

  local bar = host.__puiPCMInstallerBar
  if bar then
    PCMPreview_HideGlow(bar)
    bar.durationCooldown:Clear()
    bar.durationFrame:Hide()
    bar.durationIconFrame:Hide()
    bar.frame:Hide()
  end
end

local IsMouseButtonDown = _G.IsMouseButtonDown
local pairs = _G.pairs
local string_format = _G.string.format
local type = _G.type
local math_ceil = _G.math.ceil
local math_min = _G.math.min
local PreviewBox = ns.PreviewBox
local Glow = ns.Glow
local IconSettings = ns.PCMIconSettings
local Round = ns.Pixel.Round
local DB = ns.PCM_DBExports
local P = ns.Pleebug:DropIn({})
local Clamp = ns.Util.Clamp
local UnpackColor = ns.Util.UnpackColor
local PCMPreviewBoxes = Shared.PCMPreviewBoxes
local VIEWERS = Shared.VIEWERS
local PREVIEW_PANEL_BY_TAB = Shared.PREVIEW_PANEL_BY_TAB
local PCMPreview_ConfigureRefreshGlow = Shared.ConfigureRefreshGlow
local PCMPreview_UpdateCueGlow = Shared.UpdateCueGlow
local PCMPreview_CancelOrderDrag = Shared.CancelOrderDrag
local PCMPreview_UpdateOrderDrag = Shared.UpdateOrderDrag
local PCMPreview_FinishOrderDrag = Shared.FinishOrderDrag
local PCMPreview_CreatePanel = Shared.CreatePanel
local PCMPreview_ConfigureViewerPanel = Shared.ConfigureViewerPanel
local PCMPreview_ConfigureBuffIconPanel = Shared.ConfigureBuffIconPanel
local PCMPreview_ConfigureBuffBarPanel = Shared.ConfigureBuffBarPanel
local PCMPreview_ConfigureCustomPanel = Shared.ConfigureCustomPanel
local PCMPreview_ConfigureConsumablesPanel = Shared.ConfigureConsumablesPanel

local function PCMPreview_EnsureContents(box)
  local canvas = box:GetCanvas()
  local panels = {
    essential = PCMPreview_CreatePanel(
      box,
      canvas,
      "essential",
      "Essential cooldowns"
    ),
    utility = PCMPreview_CreatePanel(
      box,
      canvas,
      "utility",
      "Utility cooldowns"
    ),
    buffs = PCMPreview_CreatePanel(
      box,
      canvas,
      "buffs",
      "Buff icons"
    ),
    buffBars = PCMPreview_CreatePanel(
      box,
      canvas,
      "buffBars",
      "Buff bars"
    ),
    consumables = PCMPreview_CreatePanel(
      box,
      canvas,
      "consumables",
      "Consumable Tracker"
    ),
    custom = PCMPreview_CreatePanel(
      box,
      canvas,
      "custom",
      "Custom trackers"
    ),
  }

  panels.essential.__puiPCMPreviewIcons = {}
  panels.utility.__puiPCMPreviewIcons = {}
  panels.buffs.__puiPCMPreviewIcons = {}
  panels.buffBars.__puiPCMPreviewBars = {}
  panels.consumables.__puiPCMPreviewIcons = {}
  panels.custom.__puiPCMPreviewBars = {}
  panels.custom.__puiPCMPreviewIcons = {}

  box.__puiPCMPreviewPanels = panels
  box.__puiPCMPreviewPanelKey = "essential"
end

local function PCMPreview_Layout(box)
  local canvas = box:GetCanvas()
  local panels = box.__puiPCMPreviewPanels
  local width = math_max(1, canvas:GetWidth())
  local activePanel = panels[box.__puiPCMPreviewPanelKey]

  for _, panel in pairs(panels) do
    panel:ClearAllPoints()
    panel:SetShown(panel == activePanel)
  end

  activePanel:SetAllPoints(canvas)

  box.__puiPCMPreviewCanvasWidth = Round(width)
end

local function PCMPreview_Configure(box)
  local canvas = box:GetCanvas()

  if canvas:GetWidth() < 10 or canvas:GetHeight() < 10 then
    return
  end

  PCMPreview_Layout(box)

  local panels = box.__puiPCMPreviewPanels
  local panelKey = box.__puiPCMPreviewPanelKey

  if panelKey == "essential" then
    PCMPreview_ConfigureViewerPanel(box, panels.essential, VIEWERS[1], DB.GetPCMRoot())
  elseif panelKey == "utility" then
    PCMPreview_ConfigureViewerPanel(box, panels.utility, VIEWERS[2], DB.GetPCMRoot())
  elseif panelKey == "buffs" then
    PCMPreview_ConfigureBuffIconPanel(box, panels.buffs, DB.GetProfileBuffsDB(), DB.GetPCMRoot())
  elseif panelKey == "buffBars" then
    PCMPreview_ConfigureBuffBarPanel(box, panels.buffBars, DB.GetStyleDB())
  elseif panelKey == "consumables" then
    PCMPreview_ConfigureConsumablesPanel(box, panels.consumables)
  elseif panelKey == "custom" then
    PCMPreview_ConfigureCustomPanel(box, panels.custom)
  end
end

local function PCMPreview_UpdateIcon(icon, phase)
  local previewState = icon.__puiPCMPreviewState
  if icon.__puiPCMPreviewStateViewerKey then
    previewState = IconSettings:GetPreviewState(icon.__puiPCMPreviewStateViewerKey)
  end
  local gcdActive = previewState == "GCD"
  local duration = gcdActive and 1.5 or icon.__puiPCMPreviewDuration
  local elapsed = (phase + icon.__puiPCMPreviewPhaseOffset) % duration
  local remaining = math_max(0, duration - elapsed)
  local autoCooldownActive = elapsed < duration * 0.8
  local auraElapsed = (phase + icon.__puiPCMPreviewPhaseOffset) % 12
  local autoAuraActive = previewState == nil
    and icon.__puiPCMPreviewAutoAura == true
    and auraElapsed >= 8
  local auraActive = previewState == "AURA"
    or (previewState == nil
      and (icon.__puiPCMPreviewAuraMode == true or autoAuraActive))
  if icon.__puiPCMPreviewResolvedSwipe and icon.__puiPCMPreviewAuraMode ~= true then
    auraActive = false
  end
  local cooldownActive = previewState == "COOLDOWN"
    or (previewState == nil and autoCooldownActive and not auraActive)

  local swipe = icon.__puiPCMPreviewResolvedSwipe
  if swipe then
    local color = auraActive and swipe.durationColor or swipe.cooldownColor
    local edge = swipe.cooldownEdge
    local edgeColor = swipe.cooldownEdgeColor
    local reverse = swipe.reverse
    if auraActive then
      edge = swipe.durationEdge
      edgeColor = swipe.durationEdgeColor
      reverse = swipe.durationReverse
    elseif gcdActive then
      color = swipe.gcdColor
      edge = swipe.gcdEdge
      edgeColor = swipe.gcdEdgeColor
    elseif icon.__puiPCMPreviewAbilityCapability == "CHARGE" then
      edge = swipe.rechargeEdge
    end
    local r, g, b, a = UnpackColor(color, { 0, 0, 0, 0.8 })
    icon.cooldown:SetSwipeColor(r, g, b, a)
    icon.cooldown:SetDrawEdge(edge)
    local er, eg, eb, ea = UnpackColor(edgeColor, { 1, 1, 1, 1 })
    icon.cooldown:SetEdgeColor(er, eg, eb, ea)
    icon.cooldown:SetReverse(reverse)
  end

  if icon.__puiPCMPreviewCooldownSwipeEnabled ~= nil then
    local showSwipe = false
    if auraActive then
      showSwipe = icon.__puiPCMPreviewDurationSwipeEnabled
    elseif gcdActive then
      showSwipe = swipe.showGCD
    elseif cooldownActive then
      showSwipe = icon.__puiPCMPreviewCooldownSwipeEnabled
    end
    icon.cooldown:SetShown(showSwipe)
    icon.__puiPCMPreviewCooldownEnabled = showSwipe
  end

  if icon.__puiPCMPreviewCooldownTextEnabled ~= nil then
    icon.cooldownText:SetShown(
      auraActive and icon.__puiPCMPreviewDurationTextEnabled
        or (cooldownActive or gcdActive) and icon.__puiPCMPreviewCooldownTextEnabled
        or false
    )
  end

  local alpha
  local saturation
  if auraActive then
    alpha = icon.__puiPCMPreviewAuraAlpha or 1
    saturation = icon.__puiPCMPreviewAuraSaturation
  elseif cooldownActive then
    alpha = icon.__puiPCMPreviewCooldownAlpha or 1
    saturation = icon.__puiPCMPreviewCooldownSaturation
  else
    alpha = icon.__puiPCMPreviewReadyAlpha or 1
    saturation = icon.__puiPCMPreviewReadySaturation
  end
  icon.frame:SetAlpha(alpha)
  icon.icon:SetDesaturation(
    saturation == nil and 0 or 1 - Clamp(saturation, 0, 1)
  )

  if icon.__puiPCMPreviewCooldownEnabled then
    local cycle = math_floor(
      (phase + icon.__puiPCMPreviewPhaseOffset) / duration
    )

    if cycle ~= icon.__puiPCMPreviewCooldownCycle then
      icon.__puiPCMPreviewCooldownCycle = cycle
      icon.cooldown:SetCooldown(GetTime() - elapsed, duration)
    end
  end

  if icon.cooldownText:IsShown() then
    icon.cooldownText:SetText(tostring(math_ceil(remaining)))
  end

  if icon.chargeText:IsShown() then
    local charge = math_floor(elapsed / math_max(1, duration / 3)) + 1
    icon.chargeText:SetText(tostring(math_min(3, charge)))
  end

  local glowState = auraActive and "AURA" or cooldownActive and "COOLDOWN" or "READY"
  if glowState ~= icon.__puiPCMPreviewGlowState then
    icon.__puiPCMPreviewGlowState = glowState
    local style
    local color
    local design
    local thickness
    if glowState == "AURA" then
      style = icon.__puiPCMPreviewAuraGlowStyle
      color = icon.__puiPCMPreviewAuraGlowColor
      design = icon.__puiPCMPreviewAuraGlowDesign
      thickness = icon.__puiPCMPreviewAuraGlowThickness
    elseif glowState == "COOLDOWN" then
      style = icon.__puiPCMPreviewCooldownGlowStyle
      color = icon.__puiPCMPreviewCooldownGlowColor
      design = icon.__puiPCMPreviewCooldownGlowDesign
    else
      style = icon.__puiPCMPreviewReadyGlowStyle
      color = icon.__puiPCMPreviewReadyGlowColor
      design = icon.__puiPCMPreviewReadyGlowDesign
    end

    PCMPreview_ConfigureGlow(
      icon,
      icon.frame,
      math_max(1, icon.frame:GetWidth()),
      math_max(1, icon.frame:GetHeight()),
      style or "NONE",
      color,
      design,
      thickness
    )
    if icon.__puiPCMPreviewGlow then
      Glow.PlayBurst(icon.__puiPCMPreviewGlow)
    end

    local refresh = glowState == "AURA" and icon.__puiPCMPreviewRefreshSource or nil
    PCMPreview_ConfigureRefreshGlow(
      icon,
      icon.frame,
      refresh and refresh.refreshGlowStyle or "NONE",
      refresh and refresh.refreshGlowColor,
      refresh and refresh.refreshGlowDesign
    )
  end
  PCMPreview_UpdateCueGlow(icon, phase)
end

local function PCMPreview_UpdateDurationVisuals(bar, phase, duration, elapsed)
  local progress = elapsed / duration
  local remaining = math_max(0, duration - elapsed)
  local status = bar.__puiPCMPreviewDurationStatus
  local text = bar.__puiPCMPreviewDurationText

  if status then
    status:SetMinMaxValues(0, 1)
    status:SetValue(
      bar.__puiPCMPreviewDurationDrain and (1 - progress) or progress
    )
  end

  if text and text:IsShown() then
    text:SetText(string_format("%.0f", remaining))
  end

  if bar.__puiPCMPreviewDurationIcon then
    local cycle = math_floor(
      (phase + bar.__puiPCMPreviewPhaseOffset) / duration
    )

    if cycle ~= bar.__puiPCMPreviewDurationCycle then
      bar.__puiPCMPreviewDurationCycle = cycle
      bar.durationCooldown:SetCooldown(GetTime() - elapsed, duration)
    end

    if bar.durationIconText:IsShown() then
      bar.durationIconText:SetText(string_format("%.0f", remaining))
    end
  end
end

local function PCMPreview_UpdateBar(bar, phase)
  if not bar.frame:IsShown() then
    return
  end

  local mode = bar.__puiPCMPreviewMode

  PCMPreview_UpdateCueGlow(bar, phase)
  if bar.__puiPCMPreviewCustomGlowEnabled or bar.__puiPCMPreviewRefreshGlowEnabled then
    local glowElapsed = (
      phase + bar.__puiPCMPreviewPhaseOffset
    ) % 8
    if bar.__puiPCMPreviewCustomGlowEnabled then
      bar.__puiPCMPreviewGlow.root:SetShown(glowElapsed < 3)
    end
    if bar.__puiPCMPreviewRefreshGlowEnabled then
      bar.__puiPCMPreviewRefresh.__puiPCMPreviewGlow.root:SetShown(glowElapsed < 3)
    end
  elseif not bar.__puiPCMPreviewCueEnabled then
    PCMPreview_HideGlow(bar)
  end

  if mode == "charge" then
    local maxCharges = bar.__puiPCMPreviewMaxCharges
    local rechargeDuration = bar.__puiPCMPreviewChargeDuration
    local spendDuration = bar.__puiPCMPreviewChargeSpendDuration
    local spendPhase = (maxCharges + 1) * spendDuration
    local cycleDuration = spendPhase + maxCharges * rechargeDuration
    local cycleElapsed = (
      phase + bar.__puiPCMPreviewPhaseOffset
    ) % cycleDuration
    local currentCharges
    local activeSlot
    local rechargeProgress = 0

    if cycleElapsed < spendPhase then
      local spendStep = math_floor(cycleElapsed / spendDuration)
      currentCharges = math_max(0, maxCharges - spendStep)
    else
      local rechargeElapsed = cycleElapsed - spendPhase
      local completedCharges = math_min(
        maxCharges,
        math_floor(rechargeElapsed / rechargeDuration)
      )

      currentCharges = completedCharges

      if completedCharges < maxCharges then
        activeSlot = completedCharges + 1
        rechargeProgress = (
          rechargeElapsed - completedCharges * rechargeDuration
        ) / rechargeDuration
      end
    end

    PCMPresentation.ApplyChargeCount(
      bar.chargePresentation,
      currentCharges
    )

    for index = 1, maxCharges do
      local slot = bar.chargeSlots[index]
      local isRecharging = index == activeSlot
      slot.rechargeBar:SetShown(isRecharging)

      if isRecharging then
        slot.rechargeBar:SetMinMaxValues(0, 1)
        slot.rechargeBar:SetValue(
          bar.__puiPCMPreviewChargeDrain
            and (1 - rechargeProgress)
            or rechargeProgress
        )
      end
    end

    local rechargingSlot = activeSlot and bar.chargeSlots[activeSlot]
    PCMPresentation.AnchorChargeTimerText(
      bar.chargePresentation,
      bar.__puiPCMPreviewChargeConfig,
      activeSlot ~= nil,
      rechargingSlot and rechargingSlot.rechargeBar
    )

    local chargeText = bar.chargePresentation.timerText
    if bar.__puiPCMPreviewChargeConfig.showText ~= false and activeSlot then
      local remaining = rechargeDuration * (1 - rechargeProgress)
      chargeText:SetText(string_format("%.0f", remaining))
      chargeText:Show()
    else
      chargeText:SetText("")
      chargeText:Hide()
    end

    return
  end

  local duration = bar.__puiPCMPreviewDuration
  local elapsed = (phase + bar.__puiPCMPreviewPhaseOffset) % duration
  local progress = elapsed / duration
  local remaining = math_max(0, duration - elapsed)

  if mode == "duration" then
    PCMPreview_UpdateDurationVisuals(bar, phase, duration, elapsed)
  elseif mode == "cooldown" then
    bar.status:SetMinMaxValues(0, 1)
    bar.status:SetValue(
      bar.__puiPCMPreviewDrain and (1 - progress) or progress
    )
    bar.valueText:SetText(string_format("%.0f", remaining))
  elseif mode == "stack" then
    local maxStacks = bar.__puiPCMPreviewMaxStacks
    local stepDuration = 0.6
    local step = math_floor(
      (phase + bar.__puiPCMPreviewPhaseOffset) / stepDuration
    )
    local cycleLength = math_max(1, maxStacks * 2)
    local cycleStep = step % cycleLength
    local stacks = cycleStep <= maxStacks
      and cycleStep
      or cycleLength - cycleStep

    for index = 1, maxStacks do
      local fillIndex = bar.__puiPCMPreviewStackReverse and (maxStacks - index + 1) or index
      bar.stackSegments[index]:SetValue(fillIndex <= stacks and 1 or 0)
    end

    if bar.valueText:IsShown() then
      bar.valueText:SetText(tostring(stacks))
    end

    PCMPreview_UpdateDurationVisuals(bar, phase, duration, elapsed)
  end
end

local function PCMPreview_UpdateAnimation(box)
  local phase = box.__puiPCMPreviewPhase or 0
  local panels = box.__puiPCMPreviewPanels
  local panelKey = box.__puiPCMPreviewPanelKey

  if panelKey == "essential"
    or panelKey == "utility"
    or panelKey == "buffs"
    or panelKey == "consumables"
  then
    local panel = panels[panelKey]
    local icons = panel.__puiPCMPreviewIcons
    local count = panel.__puiPCMPreviewVisibleIconCount or 0

    for index = 1, count do
      PCMPreview_UpdateIcon(icons[index], phase)
    end
    return
  end

  if panelKey == "buffBars" then
    local bars = panels.buffBars.__puiPCMPreviewBars
    for index = 1, #bars do
      PCMPreview_UpdateBar(bars[index], phase)
    end
    return
  end

  if panelKey == "custom" then
    local panel = panels.custom
    local barCount = panel.__puiPCMPreviewVisibleBarCount or 0
    local iconCount = panel.__puiPCMPreviewVisibleIconCount or 0

    for index = 1, barCount do
      PCMPreview_UpdateBar(panel.__puiPCMPreviewBars[index], phase)
    end

    for index = 1, iconCount do
      PCMPreview_UpdateIcon(panel.__puiPCMPreviewIcons[index], phase)
    end
  end
end

local function PCMPreview_OnUpdate(box, elapsed)
  if box.__puiPCMOrderDrag then
    -- The preview frame owns release detection because the dragged button moves.
    if IsMouseButtonDown("LeftButton") then
      PCMPreview_UpdateOrderDrag(box)
    else
      PCMPreview_FinishOrderDrag(box)
    end
  end
  box.__puiPCMPreviewPhase = (box.__puiPCMPreviewPhase or 0) + elapsed
  box.__puiPCMPreviewAnimationElapsed =
    (box.__puiPCMPreviewAnimationElapsed or 0) + elapsed

  if box.__puiPCMPreviewAnimationElapsed >= 0.05 then
    box.__puiPCMPreviewAnimationElapsed = 0
    PCMPreview_UpdateAnimation(box)
  end
end

function PCMPreview.RefreshBox(box)
  if not box:IsVisible() then
    return
  end

  PCMPreview_CancelOrderDrag(box)
  PCMPreview_Configure(box)
  PCMPreview_UpdateAnimation(box)
end

function PCMPreview.Refresh()
  for box in pairs(PCMPreviewBoxes) do
    PCMPreview.RefreshBox(box)
  end
end

function PCMPreview.Build(addon, frame, shell, path)
  local previewHost = shell.previewHost
  local box = frame.__puiPCMPreviewBox

  if not box then
    box = PreviewBox.Create(previewHost)
    frame.__puiPCMPreviewBox = box

    box:SetTitle("Cooldown Manager preview")
    box:SetDescription(
      "100% zoom matches the in-game widget size. Click an icon to open its settings."
    )

    PCMPreview_EnsureContents(box)
    box:SetScript("OnUpdate", PCMPreview_OnUpdate)
    box:HookScript("OnHide", PCMPreview_CancelOrderDrag)

    local canvas = box:GetCanvas()
    canvas:HookScript("OnSizeChanged", function()
      local panelKey = box.__puiPCMPreviewPanelKey
      if (panelKey == "essential" or panelKey == "utility")
        and box.__puiPCMPreviewCanvasWidth
      then
        return
      end

      PCMPreview.RefreshBox(box)
    end)

    PCMPreviewBoxes[box] = true
  end

  local activeTab = type(path) == "table"
    and path[1] == "CooldownManager"
    and (path[2] == "groups" and path[3] or path[2])
    or "overview"
  local previewState = shell:GetPreviewState()
  if type(previewState.pcmZooms) ~= "table" then
    previewState.pcmZooms = {}
  end

  local panelKey = PREVIEW_PANEL_BY_TAB[activeTab]
  if not panelKey then
    local groups = ns.PCMGroupManager:GetGroups()
    local group = groups.byID[activeTab]
    if group then
      if group.defaultViewerKey == "UtilityCooldownViewer" then
        panelKey = "utility"
      elseif group.defaultViewerKey == "BuffIconCooldownViewer" then
        panelKey = "buffs"
      elseif group.kind == "BAR" then
        panelKey = "buffBars"
      else
        panelKey = "essential"
      end
    end
  end
  box.__puiPCMPreviewPanelKey = panelKey or "essential"
  box.__puiPCMPreviewGroupID = activeTab
  box.__puiPCMPreviewState = previewState

  for key, panel in pairs(box.__puiPCMPreviewPanels) do
    local zoom = Clamp(previewState.pcmZooms[key] or 1, 0.25, 2)

    panel.__puiPCMPreviewZoom = zoom
    panel.__puiPCMPreviewZoomControl:SetZoom(zoom)
  end

  box:SetParent(previewHost)

  local previewToggle = frame.__puiPreviewToggleButton
  local titleRightInset = previewToggle and previewToggle:IsShown()
    and (previewToggle:GetWidth() + 28) or 14

  box.title:ClearAllPoints()
  box.title:SetPoint("TOPLEFT", box, "TOPLEFT", 14, -12)
  box.title:SetPoint("TOPRIGHT", box, "TOPRIGHT", -titleRightInset, -12)

  box:ClearAllPoints()
  box:SetPoint("TOPLEFT", previewHost, "TOPLEFT", 0, 0)
  box:SetPoint("TOPRIGHT", previewHost, "TOPRIGHT", 0, 0)
  box:SetPoint("BOTTOMRIGHT", previewHost, "BOTTOMRIGHT", 0, 0)

  local boxLevel = previewHost:GetFrameLevel() + 1
  local canvas = box:GetCanvas()

  box:SetFrameStrata(previewHost:GetFrameStrata())
  box:SetFrameLevel(boxLevel)

  if box._puiBg then
    box._puiBg:SetFrameStrata(box:GetFrameStrata())
    box._puiBg:SetFrameLevel(math_max(0, boxLevel - 1))
  end

  canvas:SetFrameStrata(box:GetFrameStrata())
  canvas:SetFrameLevel(boxLevel + 1)

  if canvas._puiBg then
    canvas._puiBg:SetFrameStrata(canvas:GetFrameStrata())
    canvas._puiBg:SetFrameLevel(boxLevel)
  end

  canvas:SetClipsChildren(true)

  box.__puiPCMPreviewAddon = addon
  box:Show()
  PCMPreview.RefreshBox(box)

  return true
end
PCMPreview_EnsureContents = P:Def("EnsureContents", PCMPreview_EnsureContents)
PCMPreview_Layout = P:Def("Layout", PCMPreview_Layout)
PCMPreview_Configure = P:Def("Configure", PCMPreview_Configure)
PCMPreview_UpdateIcon = P:Def("UpdateIcon", PCMPreview_UpdateIcon)
PCMPreview_UpdateDurationVisuals = P:Def("UpdateDurationVisuals", PCMPreview_UpdateDurationVisuals)
PCMPreview_UpdateBar = P:Def("UpdateBar", PCMPreview_UpdateBar)
PCMPreview_UpdateAnimation = P:Def("UpdateAnimation", PCMPreview_UpdateAnimation)
PCMPreview_OnUpdate = P:Def("OnUpdate", PCMPreview_OnUpdate)
PCMPreview.Build = P:Def("Build", PCMPreview.Build)
