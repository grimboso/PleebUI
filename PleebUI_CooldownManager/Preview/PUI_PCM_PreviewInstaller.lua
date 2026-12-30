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
