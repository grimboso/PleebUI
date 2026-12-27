local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local P = ns.Pleebug:DropIn({})
local _G = _G
local Pixel = ns.Pixel
local Round = Pixel.Round
local UnpackColor = ns.Util.UnpackColor
local AuraWidget = ns.AuraWidget
local Glow = ns.Glow
local AuraSlotDriver = ns.AuraSlotDriver
local BarWidget = ns.BarWidget
local PCMPresentation = ns.PCMPresentation
local DurationSource = ns.PCMCustomDurationSource
local UnitClass           = _G.UnitClass
local wipe                = _G.wipe
local C_Spell             = _G.C_Spell
local C_Secrets = _G.C_Secrets
local C_StringUtil = _G.C_StringUtil
local _, PLAYER_CLASS = UnitClass("player")
local PLAYER_CLASS_COLOR = RAID_CLASS_COLORS[PLAYER_CLASS]
local BuffBars = ns.PCMCustomBuffBars
local DEFAULT_BACKGROUND_COLOR = BuffBars.DEFAULT_BACKGROUND_COLOR
local DEFAULT_BORDER_COLOR = BuffBars.DEFAULT_BORDER_COLOR
local _CustomBars = BuffBars.CustomBars
local _CustomBars_GetAccentRGBA = BuffBars.GetAccentRGBA
local _CustomBars_ApplyVisibility = BuffBars.ApplyVisibility
local _CustomBars_IsTrackedSpellAvailable = BuffBars.IsTrackedSpellAvailable
local _CustomBars_CompleteFrameRetirement = BuffBars.CompleteFrameRetirement

local _customBarsAuraDriver
local _CustomBars_RefreshDurationSource

_customBarsAuraDriver = {
  attachments = setmetatable({}, { __mode = "k" }),
  slotCache = setmetatable({}, { __mode = "k" }),
  candidateCache = setmetatable({}, { __mode = "k" }),
  styleDeferred = setmetatable({}, { __mode = "k" }),
}

function _customBarsAuraDriver:IsButtonRestyleLocked()
  return C_Secrets.ShouldAurasBeSecret() == true
end

function _customBarsAuraDriver:ApplyButtonAlpha(button, f, cfg)
  if not button:CanBeAccessedInContext() then
    self.styleDeferred[f] = cfg
    return
  end

  local activeAlpha = cfg.activeAuraEnabled == true
    and cfg.activeAlpha / 100 or 1
  button:SetAlpha((f.__puiCBBVisAlpha or 1) * activeAlpha)
end

function _customBarsAuraDriver:InvalidateCandidateCache()
  wipe(self.candidateCache)
end

function _customBarsAuraDriver:ResolveCandidate(cfg)
  local trackedSpellID = cfg.trackedSpellID
  local cooldownID = cfg.__puiCooldownID
  local candidate = self.candidateCache[cfg]

  if candidate
    and candidate.trackedSpellID == trackedSpellID
    and candidate.cooldownID == cooldownID
  then
    return candidate
  end

  local resolvedCooldownID, spellIDs = ns.Modules.CooldownManager:ResolveCustomBarAuraEntry(
    trackedSpellID,
    cooldownID
  )
  if resolvedCooldownID then
    cooldownID = resolvedCooldownID
    cfg.__puiCooldownID = cooldownID
  end

  if not spellIDs then
    spellIDs = { [trackedSpellID] = true }
  end

  local signatureParts = {}
  for spellID in pairs(spellIDs) do
    signatureParts[#signatureParts + 1] = spellID
  end
  table.sort(signatureParts)

  candidate = {
    trackedSpellID = trackedSpellID,
    cooldownID = cooldownID,
    spellIDs = spellIDs,
    signature = table.concat(signatureParts, ":"),
  }
  self.candidateCache[cfg] = candidate
  return candidate
end

function _customBarsAuraDriver:SetSlotAttached(sub, attached)
  if sub.attached == attached then
    return
  end

  sub.attached = attached
  AuraSlotDriver:SetSlotActive(sub.auraSlot, attached)
end

function _customBarsAuraDriver:ApplyFont(target, fontKey, fontSize, fontFlags)
  local fontPath = ns.OptionsUtil.FetchFontPath(fontKey)

  if fontFlags == "NONE" then
    fontFlags = nil
  end

  if target.__puiFontPath ~= fontPath
    or target.__puiFontSize ~= fontSize
    or target.__puiFontFlags ~= fontFlags
  then
    target.__puiFontPath = fontPath
    target.__puiFontSize = fontSize
    target.__puiFontFlags = fontFlags
    ns.Theme.SetRuntimeFont(target, fontPath, fontSize, fontFlags)
  end

  target:SetTextColor(1, 1, 1, 1)
  target:SetShadowColor(0, 0, 0, 1)
  target:SetShadowOffset(1, -1)
end

function _customBarsAuraDriver:GetBarAppearance(cfg, duration)
  local textureKey = duration and cfg.durationTexture or cfg.stackTexture
  local texturePath = BarWidget.ResolveStatusBarTexture(textureKey)
  local orientation = cfg.orientation == "vertical" and "VERTICAL" or "HORIZONTAL"
  local reverseFill = orientation == "VERTICAL" and cfg.fillDirection == "DOWN"
    or orientation == "HORIZONTAL" and cfg.fillDirection == "LEFT"

  local r, g, b, a = _CustomBars_GetAccentRGBA()
  if cfg.useClassColor ~= false then
    r, g, b = PLAYER_CLASS_COLOR.r, PLAYER_CLASS_COLOR.g, PLAYER_CLASS_COLOR.b
  elseif cfg.barColor then
    r, g, b, a = UnpackColor(cfg.barColor)
  end

  if duration and cfg.durationBarColor then
    r, g, b, a = UnpackColor(cfg.durationBarColor)
  end

  return texturePath, orientation, reverseFill, r, g, b, a
end

function _customBarsAuraDriver:CreateChrome(button)
  return {
    background = button:CreateTexture(nil, "BACKGROUND", nil, -8),
    top = button:CreateTexture(nil, "OVERLAY", nil, 7),
    bottom = button:CreateTexture(nil, "OVERLAY", nil, 7),
    left = button:CreateTexture(nil, "OVERLAY", nil, 7),
    right = button:CreateTexture(nil, "OVERLAY", nil, 7),
  }
end

function _customBarsAuraDriver:ApplyChrome(chrome, target, bgR, bgG, bgB, bgA, borderR, borderG, borderB, borderA, borderSize, shown)
  chrome.background:ClearAllPoints()
  chrome.background:SetAllPoints(target)
  chrome.background:SetColorTexture(bgR, bgG, bgB, bgA)

  chrome.top:ClearAllPoints()
  chrome.top:SetPoint("TOPLEFT", target, "TOPLEFT", 0, 0)
  chrome.top:SetPoint("TOPRIGHT", target, "TOPRIGHT", 0, 0)
  chrome.top:SetHeight(borderSize)
  chrome.top:SetColorTexture(borderR, borderG, borderB, borderA)

  chrome.bottom:ClearAllPoints()
  chrome.bottom:SetPoint("BOTTOMLEFT", target, "BOTTOMLEFT", 0, 0)
  chrome.bottom:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", 0, 0)
  chrome.bottom:SetHeight(borderSize)
  chrome.bottom:SetColorTexture(borderR, borderG, borderB, borderA)

  chrome.left:ClearAllPoints()
  chrome.left:SetPoint("TOPLEFT", target, "TOPLEFT", 0, 0)
  chrome.left:SetPoint("BOTTOMLEFT", target, "BOTTOMLEFT", 0, 0)
  chrome.left:SetWidth(borderSize)
  chrome.left:SetColorTexture(borderR, borderG, borderB, borderA)

  chrome.right:ClearAllPoints()
  chrome.right:SetPoint("TOPRIGHT", target, "TOPRIGHT", 0, 0)
  chrome.right:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", 0, 0)
  chrome.right:SetWidth(borderSize)
  chrome.right:SetColorTexture(borderR, borderG, borderB, borderA)

  chrome.background:SetShown(shown)
  chrome.top:SetShown(shown)
  chrome.bottom:SetShown(shown)
  chrome.left:SetShown(shown)
  chrome.right:SetShown(shown)
end

function _customBarsAuraDriver:SetExternalChromeShown(background, top, bottom, left, right, shown)
  background:SetShown(shown)
  top:SetShown(shown)
  bottom:SetShown(shown)
  left:SetShown(shown)
  right:SetShown(shown)
end

function _customBarsAuraDriver:GetChromeColors(cfg)
  local isDuration = cfg.kind == "duration"
  local bgR, bgG, bgB, bgA = UnpackColor(isDuration and cfg.backgroundColor or DEFAULT_BACKGROUND_COLOR)
  local borderR, borderG, borderB, borderA = UnpackColor(isDuration and cfg.borderColor or DEFAULT_BORDER_COLOR)

  return bgR, bgG, bgB, bgA, borderR, borderG, borderB, borderA
end

function _customBarsAuraDriver:UpdateActivity(f)
  local attachment = self.attachments[f]
  local configured = attachment ~= nil and attachment.slot.attached
  local durationEnabled = f.__puiDurEnabled ~= false
  local durationOnly = f.__puiIsDurationOnly == true
  local durationUsesIcon = f.__puiDurUseIcon == true
  local hideIconFrame = f.__puiDurHideIconFrame == true
  local showOnlyWhenActive = f.__puiShowOnlyWhenActive == true

  if f.__puiAuraDriverActive == configured
    and f.__puiAuraDriverDurationEnabled == durationEnabled
    and f.__puiAuraDriverDurationOnly == durationOnly
    and f.__puiAuraDriverUsesIcon == durationUsesIcon
    and f.__puiAuraDriverHideIconFrame == hideIconFrame
    and f.__puiAuraDriverShowOnlyWhenActive == showOnlyWhenActive
  then
    return
  end

  f.__puiAuraDriverActive = configured
  f.__puiAuraDriverDurationEnabled = durationEnabled
  f.__puiAuraDriverDurationOnly = durationOnly
  f.__puiAuraDriverUsesIcon = durationUsesIcon
  f.__puiAuraDriverHideIconFrame = hideIconFrame
  f.__puiAuraDriverShowOnlyWhenActive = showOnlyWhenActive
  f.__puiHasActiveAura = configured
  f.__puiHasActiveDurationObject = configured and durationEnabled
  f.__puiIsActive = configured

  if durationOnly then
    f.durFrame:SetShown(configured and durationEnabled)
    f.durIconFrame:SetShown(configured and durationEnabled and not hideIconFrame)
  elseif durationUsesIcon then
    f.durFrame:Hide()
    f.durIconFrame:SetShown(configured and durationEnabled)
  else
    f.durIconFrame:Hide()
    f.durFrame:SetShown(configured and durationEnabled)
  end

  _CustomBars_ApplyVisibility(f, f.__puiCfg, _CustomBars._lastCombatState)
end

function _customBarsAuraDriver:ApplyAuraExternalChrome(f, applicationsEnabled, durationEnabled, mode)
  local secretVisibility = f.__puiShowOnlyWhenActive == true
  local durationBarEnabled = durationEnabled and (mode == "bar" or mode == "bar+icon")
  local durationFrameEnabled = durationEnabled and (mode == "icon" or mode == "bar+icon")

  self:SetExternalChromeShown(
    f.bg,
    f.__puiBorderTop,
    f.__puiBorderBottom,
    f.__puiBorderLeft,
    f.__puiBorderRight,
    not secretVisibility
  )

  self:SetExternalChromeShown(
    f.durBG,
    f.__puiDurBorderTop,
    f.__puiDurBorderBottom,
    f.__puiDurBorderLeft,
    f.__puiDurBorderRight,
    durationBarEnabled and not secretVisibility
  )

  self:SetExternalChromeShown(
    f.durIconBG,
    f.__puiDurIconBorderTop,
    f.__puiDurIconBorderBottom,
    f.__puiDurIconBorderLeft,
    f.__puiDurIconBorderRight,
    durationFrameEnabled and not secretVisibility
  )

  self:SetExternalChromeShown(
    f.spellIconBG,
    f.__puiSpellIconBorderTop,
    f.__puiSpellIconBorderBottom,
    f.__puiSpellIconBorderLeft,
    f.__puiSpellIconBorderRight,
    applicationsEnabled
      and f.__puiShowSpellIconNextToBar == true
      and not durationFrameEnabled
      and not secretVisibility
  )
end

function _customBarsAuraDriver:ApplyCombinedStyle(sub, f, cfg)
  local button = sub.button
  sub.applicationThresholdParent = f
  sub.refreshGlow = Glow.ConfigureRefresh(
    sub.refreshGlow,
    button,
    f:GetWidth(),
    f:GetHeight(),
    cfg.refreshGlowStyle,
    cfg.refreshGlowColor,
    cfg.refreshGlowDesign
  )
  local applicationsEnabled = sub.applicationsEnabled
  local textEnabled = cfg.showText ~= false
  local applicationTextEnabled = textEnabled
    and applicationsEnabled
    and cfg.fontSize > 0
  local durationBarEnabled = sub.durationEnabled and (sub.mode == "bar" or sub.mode == "bar+icon")
  local durationTextEnabled = textEnabled and durationBarEnabled and sub.textEnabled
  local durationFrameEnabled = sub.durationEnabled and (sub.mode == "icon" or sub.mode == "bar+icon")
  local durationIconEnabled = durationFrameEnabled and cfg.durationHideSpellIcon ~= true
  local secretVisibility = f.__puiShowOnlyWhenActive == true
  local activeOnlySpellIconEnabled = applicationsEnabled
    and f.__puiShowSpellIconNextToBar == true
    and not durationFrameEnabled
    and secretVisibility
  local auraIconTarget = durationFrameEnabled and f.durIconFrame
    or activeOnlySpellIconEnabled and f.spellIconFrame
    or nil
  local auraIconEnabled = durationIconEnabled or activeOnlySpellIconEnabled
  local bgR, bgG, bgB, bgA, borderR, borderG, borderB, borderA = self:GetChromeColors(cfg)
  local borderSize = f.__puiBorderThickness

  self:ApplyChrome(
    sub.applicationChrome,
    f,
    bgR, bgG, bgB, bgA,
    borderR, borderG, borderB, borderA,
    borderSize,
    secretVisibility
  )

  self:ApplyChrome(
    sub.durationChrome,
    f.durFrame,
    bgR, bgG, bgB, bgA,
    borderR, borderG, borderB, borderA,
    borderSize,
    durationBarEnabled and secretVisibility
  )

  local iconBorderSize = cfg.durationIconBorderSize > 0 and cfg.durationIconBorderSize or borderSize
  local iconBorderR, iconBorderG, iconBorderB, iconBorderA = borderR, borderG, borderB, borderA
  if cfg.durationIconBorderColor then
    iconBorderR, iconBorderG, iconBorderB, iconBorderA = UnpackColor(cfg.durationIconBorderColor)
  end

  self:ApplyChrome(
    sub.iconChrome,
    auraIconTarget or f.durIconFrame,
    bgR, bgG, bgB, bgA,
    iconBorderR, iconBorderG, iconBorderB, iconBorderA,
    iconBorderSize,
    (durationFrameEnabled and secretVisibility) or activeOnlySpellIconEnabled
  )

  if applicationsEnabled then
    local engineBar = sub.applicationBar
    sub.applicationBase:Hide()

    local texturePath, orientation, reverseFill, r, g, b, a = self:GetBarAppearance(cfg, false)
    if sub.applicationTexture ~= texturePath then
      sub.applicationTexture = texturePath
      engineBar:SetStatusBarTexture(texturePath)
    end

    if sub.applicationOrientation ~= orientation then
      sub.applicationOrientation = orientation
      engineBar:SetOrientation(orientation)
    end

    if sub.applicationReverseFill ~= reverseFill then
      sub.applicationReverseFill = reverseFill
      engineBar:SetReverseFill(reverseFill)
    end

    if sub.applicationR ~= r
      or sub.applicationG ~= g
      or sub.applicationB ~= b
      or sub.applicationA ~= a
    then
      sub.applicationR = r
      sub.applicationG = g
      sub.applicationB = b
      sub.applicationA = a
      engineBar:SetStatusBarColor(r, g, b, a)
    end

    local inset = f.__puiBorderThickness
    if sub.applicationInset ~= inset then
      sub.applicationInset = inset
      engineBar:ClearAllPoints()
      engineBar:SetPoint("TOPLEFT", button, "TOPLEFT", inset, -inset)
      engineBar:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -inset, inset)
    end

    local applicationFrameLevel = button:GetFrameLevel() + 1
    if sub.applicationFrameLevel ~= applicationFrameLevel then
      sub.applicationFrameLevel = applicationFrameLevel
      engineBar:SetFrameLevel(applicationFrameLevel)
    end

    local maxStacks = cfg.maxStacks
    sub.applicationThresholdAlpha = cfg.activeAuraEnabled == true
      and cfg.activeAlpha / 100 or 1
    engineBar:SetAlpha(1)
    engineBar:GetStatusBarTexture():SetAlpha(1)

    AuraWidget.ConfigureApplicationThresholds(
      sub,
      cfg.stackColorThresholds,
      texturePath,
      orientation,
      reverseFill,
      PLAYER_CLASS_COLOR,
      maxStacks
    )

    AuraWidget.ConfigureApplicationBar(
      sub,
      maxStacks,
      Enum.StatusBarInterpolation.Immediate
    )

    local dividerFrame = sub.applicationDividerFrame
    dividerFrame:ClearAllPoints()
    dividerFrame:SetAllPoints(engineBar)
    dividerFrame:SetFrameStrata(engineBar:GetFrameStrata())

    sub.applicationThresholdTopFrameLevel =
      engineBar:GetFrameLevel() + (sub.applicationThresholdLayerCount or 0)
    dividerFrame:SetFrameLevel(math.max(
      engineBar:GetFrameLevel() + 3,
      sub.applicationThresholdTopFrameLevel + 1
    ))
    dividerFrame:Show()

    sub.dividers = sub.dividers or {}
    local width = f:GetWidth() - (inset * 2)
    local height = f:GetHeight() - (inset * 2)

    if sub.dividerMax ~= maxStacks
      or sub.dividerOrientation ~= orientation
      or sub.dividerWidth ~= width
      or sub.dividerHeight ~= height
    then
      sub.dividerMax = maxStacks
      sub.dividerOrientation = orientation
      sub.dividerWidth = width
      sub.dividerHeight = height

      local dividerSize = Round(1)
      for i = 1, maxStacks - 1 do
        local divider = sub.dividers[i]
        if not divider then
          divider = dividerFrame:CreateTexture(nil, "OVERLAY")
          divider:SetColorTexture(0, 0, 0, 0.65)
          sub.dividers[i] = divider
        end

        divider:ClearAllPoints()
        if orientation == "VERTICAL" then
          local y = Round((height * i) / maxStacks)
          divider:SetPoint("BOTTOMLEFT", dividerFrame, "BOTTOMLEFT", 0, y)
          divider:SetPoint("BOTTOMRIGHT", dividerFrame, "BOTTOMRIGHT", 0, y)
          divider:SetHeight(dividerSize)
        else
          local x = Round((width * i) / maxStacks)
          divider:SetPoint("TOPLEFT", dividerFrame, "TOPLEFT", x, 0)
          divider:SetPoint("BOTTOMLEFT", dividerFrame, "BOTTOMLEFT", x, 0)
          divider:SetWidth(dividerSize)
        end
        divider:Show()
      end

      for i = maxStacks, #sub.dividers do
        sub.dividers[i]:Hide()
      end
    end

    if applicationTextEnabled then
      if not sub.applicationFormatter then
        local formatter = C_StringUtil.CreateNumericRuleFormatter()
        formatter:AddBreakpoint({ threshold = 0, format = "%.0f" })
        sub.applicationFormatter = formatter
      end

      self:ApplyFont(sub.applicationText, cfg.font, cfg.fontSize, cfg.outline)
      AuraWidget.ConfigureApplicationCount(sub, sub.applicationFormatter)
      local x = cfg.fontOffsetX
      local y = 2 + cfg.fontOffsetY
      if sub.applicationTextPoint ~= "BOTTOM"
        or sub.applicationTextX ~= x
        or sub.applicationTextY ~= y
      then
        sub.applicationTextPoint = "BOTTOM"
        sub.applicationTextX = x
        sub.applicationTextY = y
        sub.applicationText:ClearAllPoints()
        sub.applicationText:SetPoint("BOTTOM", sub.applicationHolder, "TOP", x, y)
      end

      local strata = f:GetFrameStrata()
      local level = math.max(
        f:GetFrameLevel() + 12,
        sub.applicationThresholdTopFrameLevel + 2
      )
      if sub.applicationHolderStrata ~= strata then
        sub.applicationHolderStrata = strata
        sub.applicationHolder:SetFrameStrata(strata)
      end
      if sub.applicationHolderLevel ~= level then
        sub.applicationHolderLevel = level
        sub.applicationHolder:SetFrameLevel(level)
      end
    else
      AuraWidget.DisableApplicationCount(sub)
    end
  else
    AuraWidget.ClearApplicationThresholdBar(sub)
    AuraWidget.DisableApplicationBar(sub)
    AuraWidget.DisableApplicationCount(sub)
    sub.applicationDividerFrame:Hide()
    if sub.dividers then
      for i = 1, #sub.dividers do
        sub.dividers[i]:Hide()
      end
      sub.dividerMax = nil
    end
  end

  if durationBarEnabled then
    local target = f.durFrame
    local engineBar = sub.durationBar
    local texturePath, orientation, reverseFill, r, g, b, a = self:GetBarAppearance(cfg, true)
    if sub.durationTexture ~= texturePath then
      sub.durationTexture = texturePath
      Pixel.SetStatusBarTexture(engineBar, texturePath)
    end

    if sub.durationOrientation ~= orientation then
      sub.durationOrientation = orientation
      engineBar:SetOrientation(orientation)
    end

    if sub.durationReverseFill ~= reverseFill then
      sub.durationReverseFill = reverseFill
      engineBar:SetReverseFill(reverseFill)
    end

    if sub.durationR ~= r
      or sub.durationG ~= g
      or sub.durationB ~= b
      or sub.durationA ~= a
    then
      sub.durationR = r
      sub.durationG = g
      sub.durationB = b
      sub.durationA = a
      engineBar:SetStatusBarColor(r, g, b, a)
    end

    if sub.durationBarTarget ~= target then
      sub.durationBarTarget = target
      engineBar:ClearAllPoints()
      engineBar:SetAllPoints(target)
    end

    local strata = target:GetFrameStrata()
    local level = target:GetFrameLevel() + 1
    if sub.durationBarStrata ~= strata then
      sub.durationBarStrata = strata
      engineBar:SetFrameStrata(strata)
    end
    if sub.durationBarLevel ~= level then
      sub.durationBarLevel = level
      engineBar:SetFrameLevel(level)
    end

    local timerDirection = cfg.durationBarFillMode == "fill"
      and Enum.StatusBarTimerDirection.ElapsedTime
      or Enum.StatusBarTimerDirection.RemainingTime

    AuraWidget.ConfigureDurationBar(
      sub,
      Enum.StatusBarInterpolation.None,
      timerDirection
    )

    if durationTextEnabled then
      self:ApplyFont(
        sub.durationText,
        cfg.durationFont,
        cfg.durationCountFontSize,
        cfg.durationOutline
      )
      AuraWidget.ConfigureDurationText(sub, BarWidget.GetDurationFormatter())
      if sub.durationTextTarget ~= target then
        sub.durationTextTarget = target
        sub.durationTextHolder:ClearAllPoints()
        sub.durationTextHolder:SetAllPoints(target)
      end

      level = target:GetFrameLevel() + 2
      if sub.durationTextStrata ~= strata then
        sub.durationTextStrata = strata
        sub.durationTextHolder:SetFrameStrata(strata)
      end
      if sub.durationTextLevel ~= level then
        sub.durationTextLevel = level
        sub.durationTextHolder:SetFrameLevel(level)
      end
    else
      AuraWidget.DisableDurationText(sub)
    end
  else
    AuraWidget.DisableDurationBar(sub)
    AuraWidget.DisableDurationText(sub)
  end

  if auraIconTarget then
    if sub.iconTarget ~= auraIconTarget then
      sub.iconTarget = auraIconTarget
      sub.icon:ClearAllPoints()
      sub.icon:SetAllPoints(auraIconTarget)
    end

    if auraIconEnabled then
      AuraWidget.ConfigureIcon(sub)
    else
      AuraWidget.DisableIcon(sub)
    end
  else
    AuraWidget.DisableIcon(sub)
  end

  if durationFrameEnabled then
    local target = f.durIconFrame

    if sub.durationCooldownTarget ~= target then
      sub.durationCooldownTarget = target
      sub.durationCooldown:ClearAllPoints()
      sub.durationCooldown:SetAllPoints(target)
    end

    local strata = target:GetFrameStrata()
    local level = target:GetFrameLevel() + 2
    if sub.durationCooldownStrata ~= strata then
      sub.durationCooldownStrata = strata
      sub.durationCooldown:SetFrameStrata(strata)
    end
    if sub.durationCooldownLevel ~= level then
      sub.durationCooldownLevel = level
      sub.durationCooldown:SetFrameLevel(level)
    end

    local hideNumbers = cfg.showText == false
      or cfg.durationCountFontSize <= 0
    if sub.durationNumbersHidden ~= hideNumbers then
      sub.durationNumbersHidden = hideNumbers
      sub.durationCooldown:SetHideCountdownNumbers(hideNumbers)
    end

    AuraWidget.ConfigureDurationCooldown(sub)

    self:ApplyFont(
      sub.durationCooldown:GetCountdownFontString(),
      cfg.durationFont,
      cfg.durationCountFontSize,
      cfg.durationOutline
    )
  else
    AuraWidget.DisableDurationCooldown(sub)
  end

  local activeAppearanceEnabled = cfg.activeAuraEnabled == true
  local activeDesaturated = activeAppearanceEnabled and cfg.desaturateActive == true
  self:ApplyButtonAlpha(button, f, cfg)
  sub.icon:SetDesaturated(activeDesaturated)
  if sub.applicationBar:GetStatusBarTexture() then
    sub.applicationBar:GetStatusBarTexture():SetDesaturated(activeDesaturated)
  end
  if sub.durationBar:GetStatusBarTexture() then
    sub.durationBar:GetStatusBarTexture():SetDesaturated(activeDesaturated)
  end
end

function _customBarsAuraDriver:ApplyStyle(f, cfg)
  if f.__puiGroundSelected == true then
    self:ApplyGroundStyle(f, cfg, f.__puiGroundParts.groundDuration)
  end
  local attachment = self.attachments[f]
  if not attachment then
    return
  end

  if self:IsButtonRestyleLocked() or not attachment.slot.button:CanBeAccessedInContext() then
    self.styleDeferred[f] = cfg
    return
  end

  self.styleDeferred[f] = nil
  self:ApplyCombinedStyle(attachment.slot, f, cfg)
end

function _customBarsAuraDriver:WireCombinedButton(button, f, cfg, sub)
  AuraWidget.BindApplicationDurationButton(button, sub)
  sub.applicationChrome = self:CreateChrome(button)
  sub.durationChrome = self:CreateChrome(button)
  sub.iconChrome = self:CreateChrome(button)
  sub.applicationDividerFrame = CreateFrame("Frame", nil, button)
  sub.applicationDividerFrame:EnableMouse(false)

  sub.applicationTexture = nil
  sub.applicationOrientation = nil
  sub.applicationReverseFill = nil
  sub.applicationR = nil
  sub.applicationG = nil
  sub.applicationB = nil
  sub.applicationA = nil
  sub.applicationInset = nil
  sub.applicationFrameLevel = nil
  sub.applicationBarEnabled = false
  sub.applicationCountEnabled = false
  sub.maxApplications = nil
  sub.applicationTextPoint = nil
  sub.applicationTextX = nil
  sub.applicationTextY = nil
  sub.applicationHolderStrata = nil
  sub.applicationHolderLevel = nil
  sub.dividers = nil
  sub.dividerMax = nil
  sub.dividerOrientation = nil
  sub.dividerWidth = nil
  sub.dividerHeight = nil

  sub.durationTexture = nil
  sub.durationOrientation = nil
  sub.durationReverseFill = nil
  sub.durationR = nil
  sub.durationG = nil
  sub.durationB = nil
  sub.durationA = nil
  sub.durationBarTarget = nil
  sub.durationBarStrata = nil
  sub.durationBarLevel = nil
  sub.durationBarEnabled = false
  sub.durationTextEnabled = false
  sub.durationTextTarget = nil
  sub.durationTextStrata = nil
  sub.durationTextLevel = nil
  sub.iconTarget = nil
  sub.iconEnabled = false
  sub.durationCooldownTarget = nil
  sub.durationCooldownStrata = nil
  sub.durationCooldownLevel = nil
  sub.durationNumbersHidden = nil
  sub.durationCooldownEnabled = false

  button:ClearAllPoints()
  button:SetAllPoints(f)
  button:SetFrameStrata(f:GetFrameStrata())
  button:SetFrameLevel(f:GetFrameLevel() + 1)
  button:EnableMouse(false)

  self:ApplyCombinedStyle(sub, f, cfg)
end

function _customBarsAuraDriver:ApplyGroundStyle(f, cfg, duration)
  local parts = f.__puiGroundParts
  if not parts then
    local button = CreateFrame("Frame", nil, f, "PUI_AuraApplicationDurationTemplate")
    parts = AuraWidget.BindApplicationDurationButton(button)
    f.__puiGroundParts = parts
    button:SetAllPoints(f)
    button:SetFrameLevel(f:GetFrameLevel() + 1)
    button:EnableMouse(false)
    parts.durationChrome = self:CreateChrome(button)
    parts.iconChrome = self:CreateChrome(button)
    parts.frameChrome = self:CreateChrome(button)
    parts.glow = Glow.Create(button, f:GetWidth(), f:GetHeight(), "NONE", cfg.buffGlowColor)
    parts.durationBinding = BarWidget.CreateDurationBinding(parts.durationText)
    parts.expiryCooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    parts.expiryCooldown:SetAllPoints(f)
    parts.expiryCooldown:SetDrawSwipe(false)
    parts.expiryCooldown:SetDrawEdge(false)
    parts.expiryCooldown:SetDrawBling(false)
    parts.expiryCooldown:SetHideCountdownNumbers(true)
    parts.expiryCooldown:SetScript("OnCooldownDone", function()
      DurationSource:Expire(f)
    end)
    button:Hide()
  end

  parts.groundDuration = duration
  local texture, orientation, reverse, r, g, b, a = self:GetBarAppearance(cfg, true)
  parts.button:SetFrameStrata(f:GetFrameStrata())
  local bar = parts.durationBar
  Pixel.SetStatusBarTexture(bar, texture)
  bar:SetOrientation(orientation)
  bar:SetReverseFill(reverse)
  bar:SetStatusBarColor(r, g, b, a)
  bar:ClearAllPoints()
  bar:SetAllPoints(f.durFrame)
  bar:SetFrameStrata(f.durFrame:GetFrameStrata())
  bar:SetFrameLevel(f.durFrame:GetFrameLevel() + 1)
  bar:Show()
  parts.durationDirection = cfg.durationBarFillMode == "fill"
    and Enum.StatusBarTimerDirection.ElapsedTime or Enum.StatusBarTimerDirection.RemainingTime
  parts.durationTextHolder:ClearAllPoints()
  parts.durationTextHolder:SetAllPoints(f.durFrame)
  parts.durationTextHolder:SetFrameStrata(bar:GetFrameStrata())
  parts.durationTextHolder:SetFrameLevel(bar:GetFrameLevel() + 2)
  local textEnabled = cfg.showText ~= false and cfg.durationCountFontSize > 0
  parts.durationTextHolder:SetShown(textEnabled)
  self:ApplyFont(parts.durationText, cfg.durationFont, cfg.durationCountFontSize, cfg.durationOutline)
  parts.icon:ClearAllPoints()
  parts.icon:SetAllPoints(f.durIconFrame)
  parts.icon:SetTexture(C_Spell.GetSpellTexture(cfg.trackedSpellID))
  parts.icon:SetShown(cfg.durationHideIconFrame ~= true and cfg.durationHideSpellIcon ~= true)
  parts.durationCooldown:ClearAllPoints()
  parts.durationCooldown:SetAllPoints(f.durIconFrame)
  parts.durationCooldown:SetFrameStrata(f.durIconFrame:GetFrameStrata())
  parts.durationCooldown:SetFrameLevel(f.durIconFrame:GetFrameLevel() + 2)
  parts.durationCooldown:SetHideCountdownNumbers(not textEnabled)
  self:ApplyFont(parts.durationCooldown:GetCountdownFontString(),
    cfg.durationFont, cfg.durationCountFontSize, cfg.durationOutline)
  parts.durationCooldown:SetShown(cfg.durationHideIconFrame ~= true)

  local bgR, bgG, bgB, bgA, edgeR, edgeG, edgeB, edgeA = self:GetChromeColors(cfg)
  local activeOnly = f.__puiShowOnlyWhenActive == true
  self:SetExternalChromeShown(f.bg, f.__puiBorderTop, f.__puiBorderBottom,
    f.__puiBorderLeft, f.__puiBorderRight, not activeOnly)
  self:SetExternalChromeShown(f.durBG, f.__puiDurBorderTop, f.__puiDurBorderBottom,
    f.__puiDurBorderLeft, f.__puiDurBorderRight, false)
  self:SetExternalChromeShown(f.durIconBG, f.__puiDurIconBorderTop, f.__puiDurIconBorderBottom,
    f.__puiDurIconBorderLeft, f.__puiDurIconBorderRight, false)
  f.durIconTex:Hide()
  self:ApplyChrome(parts.frameChrome, f,
    bgR, bgG, bgB, bgA, edgeR, edgeG, edgeB, edgeA, f.__puiBorderThickness, activeOnly)
  self:ApplyChrome(parts.durationChrome, f.durFrame,
    bgR, bgG, bgB, bgA, edgeR, edgeG, edgeB, edgeA, f.__puiBorderThickness, true)
  local iconEdgeR, iconEdgeG, iconEdgeB, iconEdgeA = edgeR, edgeG, edgeB, edgeA
  if cfg.durationIconBorderColor then
    iconEdgeR, iconEdgeG, iconEdgeB, iconEdgeA = UnpackColor(cfg.durationIconBorderColor)
  end
  self:ApplyChrome(parts.iconChrome, f.durIconFrame,
    bgR, bgG, bgB, bgA, iconEdgeR, iconEdgeG, iconEdgeB, iconEdgeA,
    cfg.durationIconBorderSize > 0 and cfg.durationIconBorderSize or f.__puiBorderThickness,
    cfg.durationHideIconFrame ~= true)
  local glowStyle = "NONE"
  if duration ~= nil and cfg.buffGlowEnabled == true
    and (cfg.buffGlowSpellID == nil or cfg.buffGlowSpellID == cfg.trackedSpellID)
  then
    glowStyle = cfg.activeGlowStyle
    if glowStyle == "NONE" then glowStyle = "PIXEL" end
  end
  parts.glowColor = cfg.buffGlowColor
  Glow.Configure(parts.glow, f:GetWidth(), f:GetHeight(), glowStyle,
    parts.glowColor, cfg.buffGlowDesign, cfg.buffGlowThickness)
  local appearanceEnabled = cfg.activeAuraEnabled == true
  local desaturated = appearanceEnabled and cfg.desaturateActive == true
  parts.icon:SetDesaturated(desaturated)
  bar:GetStatusBarTexture():SetDesaturated(desaturated)
  parts.button:SetAlpha(appearanceEnabled and cfg.activeAlpha / 100 or 1)
  if parts.groundDuration then
    bar:SetTimerDuration(parts.groundDuration, Enum.StatusBarInterpolation.None, parts.durationDirection)
    parts.durationBinding:SetDuration(parts.groundDuration)
    if textEnabled then parts.durationBinding:Enable() else parts.durationBinding:Disable() end
  end
end

function _customBarsAuraDriver:ClearGroundDuration(f)
  f.__puiGroundSelected = nil
  local parts = f.__puiGroundParts
  if not parts then return end
  parts.groundDuration = nil
  parts.button:Hide()
  parts.expiryCooldown:Clear()
  parts.durationCooldown:Clear()
  parts.durationBinding:Disable()
  parts.durationText:SetText("")
  Glow.Configure(parts.glow, f:GetWidth(), f:GetHeight(), "NONE", parts.glowColor)
  BarWidget.StopTimerBar(parts.durationBar)
end

_CustomBars_RefreshDurationSource = function(f, duration, useAura)
  local cfg = f.__puiCfg
  if useAura then
    _customBarsAuraDriver:ClearGroundDuration(f)
    PCMPresentation.ConfigureCustomBarBuffGlow("buff:" .. tostring(f.__puiBarId), f, cfg)
    _customBarsAuraDriver:Attach(f, cfg)
    return
  end

  if cfg.buffGlowSpellID == nil or cfg.buffGlowSpellID == cfg.trackedSpellID then
    PCMPresentation.DisableCustomBarBuffGlow("buff:" .. tostring(f.__puiBarId))
  else
    PCMPresentation.ConfigureCustomBarBuffGlow("buff:" .. tostring(f.__puiBarId), f, cfg)
  end
  _customBarsAuraDriver:Detach(f)
  f.__puiGroundSelected = true
  _customBarsAuraDriver:ApplyGroundStyle(f, cfg, duration)
  local parts = f.__puiGroundParts
  local active = duration ~= nil
  parts.button:SetShown(active)
  f.durFrame:SetShown(active)
  f.durIconFrame:SetShown(active and cfg.durationHideIconFrame ~= true)
  f.__puiHasActiveAura = false
  f.__puiHasActiveDurationObject = active
  f.__puiIsActive = active
  if active then
    parts.durationCooldown:SetCooldownFromDurationObject(duration, true)
    parts.expiryCooldown:SetCooldownFromDurationObject(duration, true)
  else
    parts.durationBinding:Disable()
    parts.durationText:SetText("")
    BarWidget.StopTimerBar(parts.durationBar)
    parts.durationCooldown:Clear()
    parts.expiryCooldown:Clear()
  end
  _CustomBars_ApplyVisibility(f, cfg, _CustomBars._lastCombatState)
end

function _customBarsAuraDriver:CreateSlot(unit, filter, candidate, f, cfg, applicationsEnabled, durationEnabled, mode, textEnabled)
  local frameCache = self.slotCache[f]
  if not frameCache then
    frameCache = {}
    self.slotCache[f] = frameCache
  end

  local sub = frameCache[unit]
  if sub then
    sub.unit = unit
    sub.applicationsEnabled = applicationsEnabled
    sub.durationEnabled = durationEnabled
    sub.mode = mode
    sub.textEnabled = textEnabled

    if sub.filter ~= filter then
      sub.filter = filter
      AuraSlotDriver:SetSlotFilter(sub.auraSlot, filter)
    end

    if sub.candidateSignature ~= candidate.signature or sub.attached ~= true then
      sub.candidate = candidate
      sub.candidateSignature = candidate.signature
      AuraSlotDriver:SetSlotCandidates(sub.auraSlot, {
        includeSpellIDs = candidate.spellIDs,
      })
    end

    AuraWidget.ConfigureApplicationThresholdSource(
      "CooldownManager", sub, sub.auraSlot, candidate.spellIDs
    )
    self:SetSlotAttached(sub, true)

    if self:IsButtonRestyleLocked() or not sub.button:CanBeAccessedInContext() then
      self.styleDeferred[f] = cfg
    else
      self.styleDeferred[f] = nil
      self:ApplyCombinedStyle(sub, f, cfg)
    end

    return sub
  end

  sub = {
    filter = filter,
    candidate = candidate,
    candidateSignature = candidate.signature,
    unit = unit,
    attached = false,
    applicationsEnabled = applicationsEnabled,
    durationEnabled = durationEnabled,
    mode = mode,
    textEnabled = textEnabled,
  }
  frameCache[unit] = sub

  sub.auraSlot = AuraSlotDriver:CreateSlot(unit, filter, {
    candidateFilters = { includeSpellIDs = candidate.spellIDs },
    templateNames = { "PUI_AuraApplicationDurationTemplate" },
    initializeFrame = function(button)
      self:WireCombinedButton(button, f, cfg, sub)
    end,
  })

  AuraWidget.ConfigureApplicationThresholdSource(
    "CooldownManager", sub, sub.auraSlot, candidate.spellIDs
  )
  self:SetSlotAttached(sub, true)
  return sub
end

function _customBarsAuraDriver:GetMode(f, cfg)
  if cfg.kind == "duration" then
    return cfg.durationHideIconFrame == true and "bar" or "bar+icon"
  end

  return f.__puiDurUseIcon == true and "icon" or "bar"
end

function _customBarsAuraDriver:Detach(f)
  self.styleDeferred[f] = nil

  local attachment = self.attachments[f]
  if not attachment then
    return
  end

  local sub = attachment.slot
  AuraWidget.ClearApplicationThresholdBar(sub)
  self:SetSlotAttached(sub, false)
  sub.applicationsEnabled = false
  sub.durationEnabled = false
  sub.candidate = nil
  sub.candidateSignature = nil

  self.attachments[f] = nil
  self:UpdateActivity(f)
end

function _customBarsAuraDriver:Release(f)
  DurationSource:Detach(f)
  self:ClearGroundDuration(f)
  self.styleDeferred[f] = nil

  local frameCache = self.slotCache[f]
  if frameCache then
    self.attachments[f] = nil

    for _, sub in pairs(frameCache) do
      AuraWidget.ClearApplicationThresholdBar(sub)
      self:SetSlotAttached(sub, false)
      sub.applicationsEnabled = false
      sub.durationEnabled = false
      sub.candidate = nil
      sub.candidateSignature = nil
    end
  else
    self.attachments[f] = nil
  end

  if f.__puiCfg then
    self:UpdateActivity(f)
  else
    f.__puiAuraDriverActive = false
    f.__puiHasActiveAura = false
    f.__puiHasActiveDurationObject = false
    f.__puiIsActive = false
    f.durFrame:Hide()
    f.durIconFrame:Hide()
    f.spellIconFrame:Hide()
    f:Hide()
  end

  _CustomBars_CompleteFrameRetirement(f)
end

function _customBarsAuraDriver:Attach(f, cfg)
  local applicationsEnabled = cfg.enabled ~= false and cfg.kind ~= "duration"
  local durationEnabled = cfg.enabled ~= false and (cfg.kind == "duration" or cfg.showDuration == true)
  if (not applicationsEnabled and not durationEnabled) or not _CustomBars_IsTrackedSpellAvailable(cfg) then
    self:Detach(f)
    return
  end

  local unit, filter = DurationSource:GetAuraUnitAndFilter(cfg)
  local candidate = self:ResolveCandidate(cfg)
  local mode = self:GetMode(f, cfg)
  local textEnabled = cfg.durationCountFontSize > 0
  local previous = self.attachments[f]

  if previous and previous.slot.unit ~= unit then
    local oldSub = previous.slot
    AuraWidget.ClearApplicationThresholdBar(oldSub)
    self:SetSlotAttached(oldSub, false)
    oldSub.applicationsEnabled = false
    oldSub.durationEnabled = false
    oldSub.candidate = nil
    oldSub.candidateSignature = nil
  end

  self:ApplyAuraExternalChrome(f, applicationsEnabled, durationEnabled, mode)

  local slot = self:CreateSlot(
    unit,
    filter,
    candidate,
    f,
    cfg,
    applicationsEnabled,
    durationEnabled,
    mode,
    textEnabled
  )

  self.attachments[f] = {
    unit = unit,
    slot = slot,
  }

  self:UpdateActivity(f)
end

function _customBarsAuraDriver:FlushDeferred()
  if self:IsButtonRestyleLocked() then
    return
  end

  local deferred = {}
  for f, cfg in pairs(self.styleDeferred) do
    deferred[#deferred + 1] = { f, cfg }
  end
  for i = 1, #deferred do
    self:ApplyStyle(deferred[i][1], deferred[i][2])
  end
end

function _customBarsAuraDriver:DetachAll()
  wipe(self.styleDeferred)

  local frames = {}
  for f in pairs(self.attachments) do
    frames[#frames + 1] = f
  end
  for i = 1, #frames do
    self:Detach(frames[i])
  end
end

_customBarsAuraDriver.IsButtonRestyleLocked = P:Def("_customBarsAuraDriver:IsButtonRestyleLocked", _customBarsAuraDriver.IsButtonRestyleLocked)
_customBarsAuraDriver.InvalidateCandidateCache = P:Def("_customBarsAuraDriver:InvalidateCandidateCache", _customBarsAuraDriver.InvalidateCandidateCache)
_customBarsAuraDriver.ResolveCandidate = P:Def("_customBarsAuraDriver:ResolveCandidate", _customBarsAuraDriver.ResolveCandidate)
_customBarsAuraDriver.ApplyFont = P:Def("_customBarsAuraDriver:ApplyFont", _customBarsAuraDriver.ApplyFont)
_customBarsAuraDriver.GetBarAppearance = P:Def("_customBarsAuraDriver:GetBarAppearance", _customBarsAuraDriver.GetBarAppearance)
_customBarsAuraDriver.CreateChrome = P:Def("_customBarsAuraDriver:CreateChrome", _customBarsAuraDriver.CreateChrome)
_customBarsAuraDriver.ApplyChrome = P:Def("_customBarsAuraDriver:ApplyChrome", _customBarsAuraDriver.ApplyChrome)
_customBarsAuraDriver.SetExternalChromeShown = P:Def("_customBarsAuraDriver:SetExternalChromeShown", _customBarsAuraDriver.SetExternalChromeShown)
_customBarsAuraDriver.GetChromeColors = P:Def("_customBarsAuraDriver:GetChromeColors", _customBarsAuraDriver.GetChromeColors)
_customBarsAuraDriver.UpdateActivity = P:Def("_customBarsAuraDriver:UpdateActivity", _customBarsAuraDriver.UpdateActivity)
_customBarsAuraDriver.ApplyCombinedStyle = P:Def("_customBarsAuraDriver:ApplyCombinedStyle", _customBarsAuraDriver.ApplyCombinedStyle)
_customBarsAuraDriver.ApplyStyle = P:Def("_customBarsAuraDriver:ApplyStyle", _customBarsAuraDriver.ApplyStyle)
_customBarsAuraDriver.ApplyGroundStyle = P:Def("_customBarsAuraDriver:ApplyGroundStyle", _customBarsAuraDriver.ApplyGroundStyle)
_customBarsAuraDriver.ClearGroundDuration = P:Def("_customBarsAuraDriver:ClearGroundDuration", _customBarsAuraDriver.ClearGroundDuration)
_CustomBars_RefreshDurationSource = P:Def("_CustomBars_RefreshDurationSource", _CustomBars_RefreshDurationSource)
_customBarsAuraDriver.WireCombinedButton = P:Def("_customBarsAuraDriver:WireCombinedButton", _customBarsAuraDriver.WireCombinedButton)
_customBarsAuraDriver.CreateSlot = P:Def("_customBarsAuraDriver:CreateSlot", _customBarsAuraDriver.CreateSlot)
_customBarsAuraDriver.GetMode = P:Def("_customBarsAuraDriver:GetMode", _customBarsAuraDriver.GetMode)
_customBarsAuraDriver.Detach = P:Def("_customBarsAuraDriver:Detach", _customBarsAuraDriver.Detach)
_customBarsAuraDriver.Release = P:Def("_customBarsAuraDriver:Release", _customBarsAuraDriver.Release)
_customBarsAuraDriver.Attach = P:Def("_customBarsAuraDriver:Attach", _customBarsAuraDriver.Attach)
_customBarsAuraDriver.FlushDeferred = P:Def("_customBarsAuraDriver:FlushDeferred", _customBarsAuraDriver.FlushDeferred)
_customBarsAuraDriver.DetachAll = P:Def("_customBarsAuraDriver:DetachAll", _customBarsAuraDriver.DetachAll)

BuffBars.AuraDriver = _customBarsAuraDriver
BuffBars.RefreshDurationSource = _CustomBars_RefreshDurationSource
