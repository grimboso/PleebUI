local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local Secondary = ns.PRDSecondary
local AuraWidget = ns.AuraWidget
local AuraSlotDriver = ns.AuraSlotDriver
local Glow = ns.Glow
local P = ns.Pleebug:DropIn({}, { name = "PRD_Secondary_AuraStacks" })
local _, PLAYER_CLASS = UnitClass("player")
local PLAYER_CLASS_COLOR = RAID_CLASS_COLORS[PLAYER_CLASS]

local OVERFLOW_LAYER_COUNT = 3
local nativeSpellSets = setmetatable({}, { __mode = "k" })
local ConfigureOverflowLayers

local function NativeButtonRestricted()
  return C_Secrets.ShouldAurasBeSecret() == true
end

local function GetNativeFormatter(owner, track)
  local config = track.config
  local textConfig = config.text
  local mode = textConfig.mode or "CUR"
  if config.resourceKey ~= "IGNORE_PAIN" and (mode == "PCT" or mode == "CURP") then
    mode = "CUR"
  end

  local showNumber = textConfig.showNumber ~= false and mode ~= "HIDE"
  local countdown = Secondary.ShouldShowApplicationCountdown(config)
  local key = showNumber
    and table.concat({
      mode,
      track.maximum,
      countdown and 1 or 0,
      config.applicationCountdownMax or 0,
    }, "|")
    or "HIDE"

  if track.formatterKey == key then
    return track.formatter
  end

  track.formatterKey = key

  if not showNumber then
    track.formatter = nil
    return nil
  end

  local formatter = C_StringUtil.CreateNumericRuleFormatter()

  if countdown then
    local countdownMaximum = tonumber(config.applicationCountdownMax) or 0
    for applications = 0, track.maximum do
      formatter:AddBreakpoint({
        threshold = applications,
        format = Secondary.FormatApplicationCountdown(
          config,
          countdownMaximum - applications
        ),
      })
    end
  else
    local format = config.resourceKey == "IGNORE_PAIN" and (mode == "PCT" or mode == "CURP")
      and "%.0f%%" or mode == "BOTH" and ("%.0f / " .. track.maximum) or "%.0f"
    formatter:AddBreakpoint({ threshold = 0, format = format })
    if mode == "BOTH" and track.definition.maximumApplications then
      for applications = track.maximum + 1, track.definition.maximumApplications do
        formatter:AddBreakpoint({ threshold = applications, format = "%.0f / " .. applications })
      end
    end
  end

  track.formatter = formatter
  return formatter
end

local function GetNativeSpellSet(definition)
  local set = nativeSpellSets[definition]
  if set then
    return set
  end

  set = {}
  for i = 1, #definition.auraSpellIDs do
    set[definition.auraSpellIDs[i]] = true
  end
  nativeSpellSets[definition] = set
  return set
end

local function CopyNativeTextStyle(source, target)
  local fontPath, fontSize, fontFlags = ns.Theme.GetRuntimeFont(source)
  ns.Theme.SetRuntimeFont(target, fontPath, fontSize, fontFlags)
  target:SetTextColor(source:GetTextColor())
  target:SetShadowColor(source:GetShadowColor())
  target:SetShadowOffset(source:GetShadowOffset())
end

local function HideNativeDividers(track)
  local dividers = track and track.dividers
  if dividers then
    for i = 1, #dividers do
      dividers[i]:Hide()
    end
  end

  if track and track.dividerFrame then
    track.dividerFrame:Hide()
  end
  if track then
    track.nativeDividerLayoutValid = nil
  end
end

local function LayoutNativeDividers(track)
  local config = track.config
  local maximum = tonumber(track.maximum) or 0
  if config.showDividers == false or maximum <= 1
    or config.behavior.fillMode == "DURATION" or config.behavior.fiveBarStyle
  then
    HideNativeDividers(track)
    return
  end

  local pattern = config.stackTickValues or "ALL"
  if track.nativeTickPattern ~= pattern or track.nativeTickMaximum ~= maximum then
    track.nativeTickValues = Secondary.GetResourceTickValues(config, maximum)
    track.nativeTickPattern = pattern
    track.nativeTickMaximum = maximum
  end

  local tickValues = track.nativeTickValues
  if not tickValues then
    HideNativeDividers(track)
    return
  end

  local parent = track.parent
  local width = parent:GetWidth() or 0
  if width <= 0 then
    return
  end

  local strata = parent:GetFrameStrata()
  local parentLevel = parent:GetFrameLevel()
  local level = math.max(
    parentLevel + 4,
    (track.applicationThresholdTopFrameLevel or parentLevel + 3) + 1
  )
  local dividerSize = Secondary.GetSecondaryDividerSize(config)
  local dividerColor = Secondary.ResolveSecondaryDividerColor(config)
  local geometryChanged = track.nativeDividerParent ~= parent
    or track.nativeDividerWidth ~= width
    or track.nativeDividerMaximum ~= maximum
    or track.nativeDividerPattern ~= pattern
    or track.nativeDividerSize ~= dividerSize
  local colorChanged = track.nativeDividerR ~= dividerColor.r
    or track.nativeDividerG ~= dividerColor.g
    or track.nativeDividerB ~= dividerColor.b
    or track.nativeDividerA ~= dividerColor.a
  local layerChanged = track.nativeDividerStrata ~= strata
    or track.nativeDividerLevel ~= level

  local dividerFrame = track.dividerFrame
  if track.nativeDividerLayoutValid
    and not geometryChanged
    and not colorChanged
    and not layerChanged
    and dividerFrame
    and dividerFrame:IsShown()
  then
    return
  end

  if not dividerFrame then
    dividerFrame = CreateFrame("Frame", nil, parent)
    dividerFrame:EnableMouse(false)
    track.dividerFrame = dividerFrame
  elseif dividerFrame:GetParent() ~= parent then
    dividerFrame:SetParent(parent)
  end

  if geometryChanged then
    dividerFrame:ClearAllPoints()
    dividerFrame:SetAllPoints(parent)
  end
  if layerChanged then
    dividerFrame:SetFrameStrata(strata)
    dividerFrame:SetFrameLevel(level)
  end
  dividerFrame:Show()

  local dividers = track.dividers
  if not dividers then
    dividers = {}
    track.dividers = dividers
  end

  local dividerCount = #tickValues
  for i = 1, dividerCount do
    local divider = dividers[i]
    if not divider then
      divider = dividerFrame:CreateTexture(nil, "OVERLAY", nil, 7)
      dividers[i] = divider
      divider:SetDrawLayer("OVERLAY", 7)
      divider:SetColorTexture(
        dividerColor.r, dividerColor.g, dividerColor.b, dividerColor.a
      )
    elseif colorChanged then
      divider:SetColorTexture(
        dividerColor.r, dividerColor.g, dividerColor.b, dividerColor.a
      )
    end

    if geometryChanged then
      local x = (width * tickValues[i] / maximum) - (dividerSize / 2)
      divider:ClearAllPoints()
      divider:SetWidth(dividerSize)
      divider:SetPoint("TOPLEFT", dividerFrame, "TOPLEFT", x, 0)
      divider:SetPoint("BOTTOMLEFT", dividerFrame, "BOTTOMLEFT", x, 0)
    end
    divider:Show()
  end

  for i = dividerCount + 1, #dividers do
    dividers[i]:Hide()
  end

  track.nativeDividerParent = parent
  track.nativeDividerWidth = width
  track.nativeDividerMaximum = maximum
  track.nativeDividerPattern = pattern
  track.nativeDividerSize = dividerSize
  track.nativeDividerStrata = strata
  track.nativeDividerLevel = level
  track.nativeDividerR = dividerColor.r
  track.nativeDividerG = dividerColor.g
  track.nativeDividerB = dividerColor.b
  track.nativeDividerA = dividerColor.a
  track.nativeDividerLayoutValid = true
end

local function AttachNativeDividers(owner, track)
  local view = track.view
  if view and view.secondaryDividerFrame then
    view.secondaryDividerFrame:Hide()
  end

  local parent = track.parent
  parent._puiAuraStackDividerOwner = owner
  parent._puiAuraStackDividerTrack = track

  if parent._puiAuraStackDividerHooked ~= true then
    parent._puiAuraStackDividerHooked = true
    parent:HookScript("OnSizeChanged", function(frame)
      local dividerOwner = frame._puiAuraStackDividerOwner
      local dividerTrack = frame._puiAuraStackDividerTrack
      if dividerOwner and dividerTrack then
        LayoutNativeDividers(dividerTrack)
        if dividerTrack.enabled and dividerTrack.overflowLayers then
          ConfigureOverflowLayers(dividerTrack)
        end
      end
    end)
  end

  LayoutNativeDividers(track)
end

local function ConfigureNativeCountdownFallback(track, button, sourceText)
  local config = track.config
  local shown = Secondary.ShouldShowApplicationCountdown(config)

  if not shown then
    if track.countdownFallbackText then
      track.countdownFallbackText:Hide()
    end
    if track.countdownCover then
      track.countdownCover:Hide()
    end
    return
  end

  local view = track.view
  if not track.countdownFallbackText then
    track.countdownFallbackText = track.parent:CreateFontString(nil, "OVERLAY")
    track.countdownFallbackText:SetPoint("CENTER", track.parent, "CENTER", 0, 0)
  end

  local fallbackText = track.countdownFallbackText
  CopyNativeTextStyle(sourceText, fallbackText)
  Secondary.ApplyResourceFont(view, fallbackText, config)
  fallbackText:SetText(
    Secondary.FormatApplicationCountdown(
      config,
      config.applicationCountdownMax or 0
    )
  )
  fallbackText:Show()

  if not track.countdownCover then
    track.countdownCover = button:CreateTexture(nil, "BACKGROUND", nil, 7)
  end

  local background = config.style.bgColor or { 0, 0, 0, 0.65 }
  local inset = track.inset or 0
  local cover = track.countdownCover
  cover:ClearAllPoints()
  cover:SetPoint("TOPLEFT", button, "TOPLEFT", inset, -inset)
  cover:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -inset, inset)
  cover:SetColorTexture(
    background[1] or 0,
    background[2] or 0,
    background[3] or 0,
    1
  )
  cover:Show()
end

local function CreateNativeResourceView(owner)
  return {
    db = owner.db,
    GetBarBorderThickness = owner.GetBarBorderThickness,
    GetBarBorderColor = owner.GetBarBorderColor,
    ApplyBarBorder = owner.ApplyBarBorder,
    ResolveIconTextFont = owner.ResolveIconTextFont,
  }
end

local function GetNativeResourceView(owner, resource)
  if resource.index == 1 then
    return owner
  end

  owner._puiAuraStackResourceViews = owner._puiAuraStackResourceViews or {}
  local views = owner._puiAuraStackResourceViews
  local resourceKey = resource.definition.resourceKey
  local view = views[resourceKey]

  if not view then
    view = CreateNativeResourceView(owner)
    views[resourceKey] = view
  end

  view.db = owner.db
  view.secondary = resource.frame
  view.secondaryDef = resource.definition
  view.secondaryAdapter = resource.adapter
  view.secondaryMax = resource.maximum
  view.secondaryResolvedMax = resource.maximum
  view.secondaryTexture = resource.texture
  view.secondaryPowerPrecise = resource.precisePower == true
  view.secondaryCurrentDivisor = resource.currentDivisor or 1
  view.secondaryDisplayFloor = resource.definition.displayFloor == true
  view.secondaryResourceConfig = resource.config
  view.secondaryUsesCustom = owner.secondaryUsesCustom
  view.secondaryCustomEnabled = owner.secondaryCustomEnabled
  view._puiSecInactiveAlpha = nil
  view._puiSecColorDirty = true
  view._puiSecFontsDirty = true
  resource.view = view
  return view
end

local function ConfigureFiveBarButton(track, entry, button, initializing)
  if initializing ~= true and NativeButtonRestricted() then
    track.owner._puiAuraStackButtonPending = true
    return
  end

  local parts = AuraWidget.BindApplicationDurationButton(button)
  entry.button = button
  button:ClearAllPoints()
  button:SetAllPoints(entry.parent)
  button:SetFrameLevel(track.parent:GetFrameLevel() + (entry.overflow and 3 or 2))
  button:EnableMouse(false)
  parts.applicationBar:ClearAllPoints()
  parts.applicationBar:SetAllPoints(button)
  parts.applicationBar:SetFrameLevel(button:GetFrameLevel() + 1)
  parts.applicationBar:SetStatusBarTexture(Secondary.FetchStatusbarTexture(track.config.texture))
  local r, g, b, a = Secondary.ResolveResourceColor(track.config, track.definition)
  if entry.overflow then
    r, g, b, a = unpack(track.config.behavior.overflowColor)
  end
  parts.applicationBar:SetStatusBarColor(r, g, b, a)
  parts.applicationBase:Hide()
  parts.applicationHolder:Hide()
  button:SetApplicationBar(parts.applicationBar, {
    minApplications = entry.minimum,
    maxApplications = entry.minimum + 1,
    interpolation = Enum.StatusBarInterpolation.Immediate,
  })
  parts.applicationBar:Show()
end

local function LayoutFiveBarSegments(track)
  local segments = track.fiveBarSegments
  if not segments then return end
  local width = track.parent:GetWidth()
  local height = track.parent:GetHeight()
  local gap = track.config.showDividers and Secondary.GetSecondaryDividerSize(track.config) or 0
  local segmentWidth = math.max(1, (width - gap * 4) / 5)
  for index = 1, 5 do
    local segment = segments[index]
    segment:ClearAllPoints()
    segment:SetPoint("TOPLEFT", track.parent, "TOPLEFT", (index - 1) * (segmentWidth + gap), 0)
    segment:SetSize(segmentWidth, height)
    segment:SetShown(track.config.behavior.fiveBarStyle)
  end
end

local function ConfigureFiveBarSlots(track)
  local enabled = track.config.behavior.fiveBarStyle
  if enabled and not track.fiveBarSlots then
    track.fiveBarSegments = {}
    track.fiveBarSlots = {}
    for index = 1, 5 do
      track.fiveBarSegments[index] = CreateFrame("Frame", nil, track.parent)
    end
    track.parent:HookScript("OnSizeChanged", function()
      if track.auraSlot.active and track.config.behavior.fiveBarStyle then
        LayoutFiveBarSegments(track)
      end
    end)
    LayoutFiveBarSegments(track)
    for index = 1, 10 do
      local entry = {
        parent = track.fiveBarSegments[(index - 1) % 5 + 1],
        minimum = index - 1,
        overflow = index > 5,
      }
      track.fiveBarSlots[index] = entry
      entry.auraSlot = AuraSlotDriver:CreateSlot(track.unit, track.filter, {
        candidateFilters = { includeSpellIDs = track.candidateSpellIDs },
        templateNames = { "PUI_AuraApplicationDurationTemplate" },
        initializeFrame = function(button)
          ConfigureFiveBarButton(track, entry, button, true)
        end,
      })
    end
  end
  for _, entry in ipairs(track.fiveBarSlots or {}) do
    if enabled and entry.button then
      ConfigureFiveBarButton(track, entry, entry.button)
    end
    AuraSlotDriver:SetSlotActive(entry.auraSlot, enabled)
  end
  LayoutFiveBarSegments(track)
end

local function GetOverlayFrameLevel(track)
  return math.max(
    track.parent:GetFrameLevel() + 5,
    track.applicationThresholdTopFrameLevel + 2
  )
end

local function ConfigureTimerButton(track, button, initializing)
  if initializing ~= true and NativeButtonRestricted() then
    track.owner._puiAuraStackButtonPending = true
    return
  end

  local parts = AuraWidget.BindApplicationDurationButton(button)
  local config = track.config
  local behavior = config.behavior
  local frame = track.timerFrame
  local level = frame:GetFrameLevel() + 1
  local inset = Secondary.GetBorderThicknessForHeight(behavior.timerBorderSize, config.timerHeight)

  button:ClearAllPoints()
  button:SetAllPoints(frame)
  button:SetFrameStrata(frame:GetFrameStrata())
  button:SetFrameLevel(level)
  button:EnableMouse(false)

  local border = track.timerBorder
  if not border then
    track.timerBackground = button:CreateTexture(nil, "BACKGROUND")
    track.timerBackground:SetAllPoints(button)
    track.timerBase = button:CreateTexture(nil, "BORDER")
    border = CreateFrame("Frame", nil, button, "DisableUntrustedLayoutScriptsTemplate")
    border:SetAllPoints(button)
    track.timerBorder = border
  end
  track.timerBackground:SetColorTexture(unpack(config.style.bgColor))
  border:SetFrameLevel(level + 20)
  track.view:ApplyBarBorder(border, inset, behavior.timerBorderColor)

  local texture = Secondary.FetchStatusbarTexture(config.texture)
  local r, g, b, a = unpack(behavior.timerColor)
  local bar = parts.durationBar
  bar:ClearAllPoints()
  bar:SetPoint("TOPLEFT", button, "TOPLEFT", inset, -inset)
  bar:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -inset, inset)
  bar:SetFrameLevel(level + 1)
  bar:SetStatusBarTexture(texture)
  bar:SetStatusBarColor(r, g, b, a)
  AuraWidget.ConfigureDurationBar(parts, Enum.StatusBarInterpolation.Immediate,
    Enum.StatusBarTimerDirection.RemainingTime)

  -- Voidform can be paused without a remaining time; this keeps the bar visible then.
  track.timerBase:SetAllPoints(bar)
  track.timerBase:SetTexture(texture)
  track.timerBase:SetVertexColor(r, g, b, a * 0.25)

  if behavior.showTimerText then
    parts.durationTextHolder:SetAllPoints(button)
    parts.durationTextHolder:SetFrameLevel(level + 21)
    Secondary.AnchorTimerText(parts.durationText, button, behavior.timerTextPosition)
    Secondary.ApplyResourceFont(track.view, parts.durationText, config.timerText)
    AuraWidget.ConfigureDurationText(parts, ns.BarWidget.GetDurationFormatter())
  else
    AuraWidget.DisableDurationText(parts)
  end
end

local function ConfigureNativeTimer(track)
  local config = track.config
  local height = config.timerHeight
  local frame = track.timerFrame

  if height <= 0 then
    return
  end

  local host = track.view.secondary
  if not frame then
    frame = CreateFrame("Frame", nil, host)
    frame:EnableMouse(false)
    track.timerFrame = frame
  elseif frame:GetParent() ~= host then
    frame:SetParent(host)
  end

  local edge = config.behavior.timerPosition == "ABOVE" and "TOP" or "BOTTOM"
  frame:ClearAllPoints()
  frame:SetPoint(edge .. "LEFT", host, edge .. "LEFT", 0, 0)
  frame:SetPoint(edge .. "RIGHT", host, edge .. "RIGHT", 0, 0)
  frame:SetHeight(height)
  frame:SetFrameLevel(host:GetFrameLevel() + 1)

  if track.timerSlot then
    ConfigureTimerButton(track, track.timerButton)
  else
    track.timerSlot = AuraSlotDriver:CreateSlot(track.unit, track.filter, {
      candidateFilters = { includeSpellIDs = track.definition.timerSpellIDs },
      templateNames = { "PUI_AuraApplicationDurationTemplate" },
      initializeFrame = function(button)
        track.timerButton = button
        ConfigureTimerButton(track, button, true)
      end,
    })
  end
end

local function ResolveOverflowColor(track, applications)
  local r, g, b, a = Secondary.ResolveResourceColor(track.config, track.definition)
  for _, threshold in ipairs(track.config.stackColorThresholds or {}) do
    if threshold.enabled and threshold.value <= applications then
      r, g, b, a = AuraWidget.ResolveStackColorThresholdColor(threshold, PLAYER_CLASS_COLOR)
    end
  end
  return r, g, b, a
end

local function LayoutOverflowDividers(track, layer)
  local config = track.config
  local applications = layer.applications
  local tickValues = config.showDividers and Secondary.GetResourceTickValues(config, applications)
  local count = tickValues and #tickValues or 0
  local width = track.parent:GetWidth()
  local size = Secondary.GetSecondaryDividerSize(config)
  local color = Secondary.ResolveSecondaryDividerColor(config)

  for index = 1, count do
    local divider = layer.dividers[index]
    if not divider then
      divider = layer.bar:CreateTexture(nil, "OVERLAY")
      layer.dividers[index] = divider
    end
    local x = width * tickValues[index] / applications - size / 2
    divider:ClearAllPoints()
    divider:SetWidth(size)
    divider:SetPoint("TOPLEFT", layer.button, "TOPLEFT", x, 0)
    divider:SetPoint("BOTTOMLEFT", layer.button, "BOTTOMLEFT", x, 0)
    divider:SetColorTexture(color.r, color.g, color.b, color.a)
    divider:Show()
  end
  for index = count + 1, #layer.dividers do
    layer.dividers[index]:Hide()
  end
end

local function ConfigureOverflowButton(track, layer, initializing)
  if initializing ~= true and NativeButtonRestricted() then
    track.owner._puiAuraStackButtonPending = true
    return
  end

  local button = layer.button
  local bar = layer.bar
  if not bar then
    bar = CreateFrame("StatusBar", nil, button, "DisableUntrustedLayoutScriptsTemplate")
    bar:SetAllPoints(button)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    bar:SetStatusBarColor(1, 1, 1, 0)
    layer.background = bar:CreateTexture(nil, "BACKGROUND")
    layer.background:SetAllPoints(button)
    layer.fill = bar:CreateTexture(nil, "ARTWORK")
    layer.fill:SetAllPoints(button)
    layer.dividers = {}
    layer.bar = bar
  end

  local background = track.config.style.bgColor
  button:ClearAllPoints()
  button:SetAllPoints(track.parent)
  button:SetFrameStrata(track.parent:GetFrameStrata())
  button:EnableMouse(false)
  bar:SetFrameLevel(GetOverlayFrameLevel(track) + layer.index - 1)
  layer.background:SetColorTexture(background[1], background[2], background[3], 1)
  layer.fill:SetTexture(Secondary.FetchStatusbarTexture(track.config.texture))
  layer.fill:SetVertexColor(ResolveOverflowColor(track, layer.applications))
  LayoutOverflowDividers(track, layer)

  if layer.boundApplications ~= layer.applications then
    layer.boundApplications = layer.applications
    -- Blizzard shows the bar only from minApplications, which reveals this layout without reading the count.
    button:SetApplicationBar(bar, {
      minApplications = layer.applications,
      maxApplications = layer.applications + 1,
      interpolation = Enum.StatusBarInterpolation.Immediate,
    })
  end
end

ConfigureOverflowLayers = function(track)
  local limit = track.definition.maximumApplications
  if not limit then
    return
  end

  local layers = track.overflowLayers
  if not layers then
    layers = {}
    track.overflowLayers = layers
  end

  for index = 1, OVERFLOW_LAYER_COUNT do
    local applications = track.maximum + index
    local layer = layers[index]
    if applications > limit then
      if layer then
        layer.enabled = false
      end
    elseif layer then
      layer.enabled = true
      layer.applications = applications
      ConfigureOverflowButton(track, layer)
    else
      layer = { index = index, applications = applications, enabled = true }
      layers[index] = layer
      layer.auraSlot = AuraSlotDriver:CreateSlot(track.unit, track.filter, {
        candidateFilters = { includeSpellIDs = track.candidateSpellIDs },
        initializeFrame = function(button)
          layer.button = button
          ConfigureOverflowButton(track, layer, true)
        end,
      })
    end
  end
end

local function SetTrackSlotsActive(track, active)
  AuraSlotDriver:SetSlotActive(track.auraSlot, active)
  if track.timerSlot then
    AuraSlotDriver:SetSlotActive(track.timerSlot, active and track.config.timerHeight > 0)
  end
  for _, layer in ipairs(track.overflowLayers or {}) do
    AuraSlotDriver:SetSlotActive(layer.auraSlot, active and layer.enabled)
  end
end

local function ConfigureNativeButton(owner, track, button, initializing, textOnly)
  local onlyText = textOnly == true
    and track.parts ~= nil
    and track.applicationThresholdTopFrameLevel ~= nil
    and track.nativeButtonParent == track.parent
    and track.nativeButtonMaximum == track.maximum
    and owner._puiAuraStackButtonPending ~= true
  local restricted = initializing ~= true and NativeButtonRestricted()
  if restricted then
    owner._puiAuraStackButtonPending = true
  else
    owner._puiAuraStackButtonPending = nil
  end

  local view = track.view
  local sourceText = Secondary.PrepareSecondaryText(view, view.secondaryBar)
  local parts = track.parts
  if not parts then
    parts = AuraWidget.BindApplicationDurationButton(button)
    track.parts = parts
  end
  local durationFill = track.config.behavior.fillMode == "DURATION"
  local engineBar = durationFill and parts.durationBar or parts.applicationBar
  local textHolder = parts.applicationHolder
  local text = parts.applicationText
  local inset = 0

  if not restricted and not onlyText then
    button:ClearAllPoints()
    button:SetAllPoints(track.parent)
    button:SetFrameStrata(track.parent:GetFrameStrata())
    button:SetFrameLevel(track.parent:GetFrameLevel() + 1)
    button:EnableMouse(false)
    parts.applicationBase:Hide()

    engineBar:ClearAllPoints()
    engineBar:SetPoint("TOPLEFT", button, "TOPLEFT", inset, -inset)
    engineBar:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -inset, inset)
    engineBar:SetFrameLevel(button:GetFrameLevel() + 1)

    local textureKey = track.config.texture or track.definition.texture
    local texturePath = Secondary.FetchStatusbarTexture(textureKey)
    local r, g, b, a = Secondary.ResolveResourceColor(track.config, track.definition)

    view.secondaryStatusBar:Hide()
    engineBar:SetStatusBarTexture(texturePath or "Interface\\Buttons\\WHITE8X8")
    engineBar:SetOrientation("HORIZONTAL")
    engineBar:SetReverseFill(false)
    engineBar:SetStatusBarColor(r, g, b, a)
    engineBar:SetAlpha(1)
    parts.applicationThresholdParent = track.parent
    if durationFill or track.config.behavior.fiveBarStyle then
      AuraWidget.ClearApplicationThresholdBar(parts)
    else
      AuraWidget.ConfigureApplicationThresholds(
        parts,
        track.config.stackColorThresholds,
        texturePath,
        "HORIZONTAL",
        false,
        PLAYER_CLASS_COLOR,
        track.maximum
      )
    end
    track.applicationThresholdTopFrameLevel =
      engineBar:GetFrameLevel() + (parts.applicationThresholdLayerCount or 0)
    if durationFill then
      AuraWidget.DisableApplicationBar(parts)
      AuraWidget.ConfigureDurationBar(parts, Enum.StatusBarInterpolation.ExponentialEaseOut,
        Enum.StatusBarTimerDirection.RemainingTime)
      HideNativeDividers(track)
    else
      AuraWidget.DisableDurationBar(parts)
      if track.config.behavior.fiveBarStyle then
        AuraWidget.DisableApplicationBar(parts)
        HideNativeDividers(track)
      else
        AuraWidget.ConfigureApplicationBar(parts, track.maximum, Enum.StatusBarInterpolation.ExponentialEaseOut)
        AttachNativeDividers(owner, track)
      end
    end
    local cues = track.config.cues
    local barFrame = track.parent:GetParent()
    track.refreshGlow = Glow.ConfigureRefresh(
      track.refreshGlow,
      button,
      barFrame:GetWidth(),
      barFrame:GetHeight(),
      cues.refreshGlowStyle,
      cues.refreshGlowColor,
      cues.refreshGlowDesign
    )
    if track.refreshGlow then
      -- The button sits inside the border. The glow goes around it.
      track.refreshGlow.root:SetAllPoints(barFrame)
    end
    track.nativeButtonParent = track.parent
    track.nativeButtonMaximum = track.maximum
  elseif restricted and not onlyText then
    if durationFill or track.config.behavior.fiveBarStyle then
      HideNativeDividers(track)
    else
      AttachNativeDividers(owner, track)
    end
  end

  if not restricted then
    ConfigureNativeCountdownFallback(track, button, sourceText)
  end

  local formatter = GetNativeFormatter(owner, track)
  if not restricted then
    if formatter then
      CopyNativeTextStyle(sourceText, text)
      Secondary.ApplyResourceFont(view, text, track.config)
      if not onlyText then
        textHolder:SetFrameLevel(GetOverlayFrameLevel(track)
          + (track.definition.maximumApplications and OVERFLOW_LAYER_COUNT or 0))
        textHolder:ClearAllPoints()
        textHolder:SetAllPoints(button)
        text:ClearAllPoints()
        text:SetPoint("CENTER", textHolder, "CENTER", 0, 0)
      end
      AuraWidget.ConfigureApplicationCount(parts, formatter)
    else
      text:SetText("")
      text:Hide()
      textHolder:Hide()
      AuraWidget.DisableApplicationCount(parts)
    end
  end

  sourceText:SetText("")
  sourceText:Hide()

  return restricted ~= true
end

local function EnsureNativeTrack(owner, resource, view)
  owner._puiAuraStackTracks = owner._puiAuraStackTracks or {}
  local definition = resource.definition
  local resourceKey = definition.resourceKey
  local track = owner._puiAuraStackTracks[resourceKey]

  if not track then
    track = {
      key = "pui_prd_secondary_" .. resourceKey,
      resourceKey = resourceKey,
    }
    owner._puiAuraStackTracks[resourceKey] = track
  end

  track.owner = owner
  track.resource = resource
  track.view = view
  track.definition = definition
  track.maximum = resource.maximum
  track.parent = view._puiSecondaryContent
  track.config = resource.config
  track.enabled = true

  local unit = definition.unit or "player"
  local filter = definition.filter or "HELPFUL|PLAYER"
  local spellSet = GetNativeSpellSet(definition)

  if track.auraSlot and track.unit ~= unit then
    AuraSlotDriver:SetSlotActive(track.auraSlot, false)
    track.auraSlot = nil
    track.button = nil
  end

  track.unit = unit

  if track.auraSlot then
    if track.filter ~= filter then
      track.filter = filter
      AuraSlotDriver:SetSlotFilter(track.auraSlot, filter)
    end

    if track.candidateSpellIDs ~= spellSet then
      AuraSlotDriver:SetSlotCandidates(track.auraSlot, { includeSpellIDs = spellSet })
      track.candidateSpellIDs = spellSet
    end
    ConfigureNativeButton(owner, track, track.button)
  else
    track.filter = filter
    track.candidateSpellIDs = spellSet
    track.auraSlot = AuraSlotDriver:CreateSlot(unit, filter, {
      candidateFilters = { includeSpellIDs = spellSet },
      templateNames = { "PUI_AuraApplicationDurationTemplate" },
      initializeFrame = function(button)
        track.button = button
        ConfigureNativeButton(owner, track, button, true)
      end,
    })
    track.candidateSpellIDs = spellSet
  end

  AuraWidget.ConfigureApplicationThresholdSource(
    "PRD",
    track.parts,
    track.auraSlot,
    spellSet
  )
  ConfigureFiveBarSlots(track)
  ConfigureOverflowLayers(track)
  ConfigureNativeTimer(track)
  SetTrackSlotsActive(track, true)
  track.active = resource.active
  return track
end

local function DisableNativeTrack(track)
  if track.enabled ~= true then
    return
  end

  track.enabled = nil
  track.active = nil
  HideNativeDividers(track)
  for _, segment in ipairs(track.fiveBarSegments or {}) do segment:Hide() end
  for _, entry in ipairs(track.fiveBarSlots or {}) do
    AuraSlotDriver:SetSlotActive(entry.auraSlot, false)
  end
  SetTrackSlotsActive(track, false)
end

local function RefreshActiveResources(owner)
  local tracks = owner._puiAuraStackTracks
  if not tracks then
    return
  end

  for _, resource in ipairs(owner.secondaryResources) do
    local definition = resource.definition
    local track = tracks[definition.resourceKey]
    if definition.activeOverride and track and track.enabled then
      local active = Secondary.IsResourceActive(resource)
      resource.active = active

      if track.active ~= active then
        track.active = active
        resource.frame:SetShown(active)
        owner:LayoutAttachedBars()
        if active then
          Secondary.ConfigureResourceBuffCue(owner, resource.frame, resource.config)
        else
          Secondary.StopResourceCues(owner, resource.frame, resource.config)
        end
      end
    end
  end
end

local function BuildNative(owner)
  local activeTracks = {}
  local resources = owner.secondaryResources or {}

  for index = 1, #resources do
    local resource = resources[index]
    local definition = resource.definition

    if resource.visible and definition.adapter == "AURA_STACKS" then
      local view = GetNativeResourceView(owner, resource)
      view.secondaryUsesCustom = owner.secondaryUsesCustom
      view.secondaryCustomEnabled = owner.secondaryCustomEnabled

      Secondary.BuildContinuous(view, resource.maximum, 0)
      if view ~= owner then
        Secondary.ApplySecondaryAppearance(view)
      end
      EnsureNativeTrack(owner, resource, view)
      activeTracks[definition.resourceKey] = true
      resource.frame:SetShown(resource.active)
    end
  end

  local tracks = owner._puiAuraStackTracks
  if tracks then
    for resourceKey, track in pairs(tracks) do
      if activeTracks[resourceKey] ~= true then
        DisableNativeTrack(track)
      end
    end
  end
end

local NATIVE_EVENTS = {
  PLAYER_REGEN_ENABLED = true,
  PLAYER_ENTERING_WORLD = true,
  ZONE_CHANGED_NEW_AREA = true,
  ENCOUNTER_END = true,
  ADDON_RESTRICTION_STATE_CHANGED = true,
}

local NATIVE_SPELL_EVENTS = { SPELLS_CHANGED = true }
for event in pairs(NATIVE_EVENTS) do
  NATIVE_SPELL_EVENTS[event] = true
end

local NATIVE_OVERRIDE_EVENTS = {
  COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED = true,
  SPELL_UPDATE_ICON = true,
}
for event in pairs(NATIVE_SPELL_EVENTS) do
  NATIVE_OVERRIDE_EVENTS[event] = true
end

local function GetNativeEvents(owner)
  local resources = owner.secondaryResources or {}
  for index = 1, #resources do
    local resource = resources[index]
    local definition = resource.definition
    if resource.visible and definition.activeOverride then
      return NATIVE_OVERRIDE_EVENTS
    end
    if resource.visible and definition.adapter == "AURA_STACKS"
      and (definition.knownMaxSpellID or definition.maxAuraSpellID)
    then
      return NATIVE_SPELL_EVENTS
    end
  end
  return NATIVE_EVENTS
end

local function UpdateNative(owner, event)
  RefreshActiveResources(owner)

  if event == "SPELLS_CHANGED"
    or (event ~= nil and owner._puiAuraStackSpellRefreshPending)
  then
    local resources = owner.secondaryResources
    local maximumChanged = false
    local refreshPending = false

    for index = 1, #resources do
      local resource = resources[index]
      local definition = resource.definition

      if resource.visible and definition.adapter == "AURA_STACKS"
        and (definition.knownMaxSpellID or definition.maxAuraSpellID)
      then
        local maximum = Secondary.ResolveMaximum(definition, true)

        if maximum == nil then
          refreshPending = true
        elseif maximum ~= resource.maximum then
          maximumChanged = true
        end
      end
    end

    owner._puiAuraStackSpellRefreshPending = refreshPending or nil

    if maximumChanged and not refreshPending then
      owner._puiSecondaryDefinitionDirty = true
      owner:RebuildSecondary()
      return
    end
  end

  if owner._puiAuraStackButtonPending and not NativeButtonRestricted() then
    for _, track in pairs(owner._puiAuraStackTracks or {}) do
      if track.enabled then
        ConfigureNativeButton(owner, track, track.button)
        ConfigureFiveBarSlots(track)
        ConfigureOverflowLayers(track)
        ConfigureNativeTimer(track)
      end
    end
    return
  end
end

local function DeactivateNative(owner)
  local tracks = owner._puiAuraStackTracks

  if tracks then
    for _, track in pairs(tracks) do
      DisableNativeTrack(track)

      local view = track.view
      if view and view.secondaryStatusBar then
        view.secondaryStatusBar:SetValue(0)
      end
      if view and view.secondaryBar and view.secondaryBar._puiText then
        view.secondaryBar._puiText:SetText("")
        view.secondaryBar._puiText:Hide()
      end
      if track.resource and track.resource.frame then
        track.resource.frame:Hide()
      end
    end
  end

  owner._puiSecondaryBuildPending = true
end

local function RefreshNativeText(owner)
  local tracks = owner._puiAuraStackTracks
  local resources = owner.secondaryResourceByKey
  if not tracks or not resources then
    return
  end

  for resourceKey, track in pairs(tracks) do
    local resource = resources[resourceKey]
    if resource
      and resource.definition.adapter == "AURA_STACKS"
      and track.enabled
    then
      local view = GetNativeResourceView(owner, resource)
      track.resource = resource
      track.view = view
      track.config = resource.config
      track.maximum = resource.maximum
      track.parent = view._puiSecondaryContent
      ConfigureNativeButton(owner, track, track.button, nil, true)
      ConfigureNativeTimer(track)
    end
  end
end

local function IsNativeStructureReady(owner)
  local tracks = owner._puiAuraStackTracks
  local resources = owner.secondaryResources or {}
  local hasAuraResource = false

  for index = 1, #resources do
    local resource = resources[index]
    if resource.visible and resource.definition.adapter == "AURA_STACKS" then
      hasAuraResource = true
      local track = tracks and tracks[resource.definition.resourceKey]
      local view = resource.view or (index == 1 and owner or nil)

      if not track
        or not track.auraSlot
        or not view
        or not view.secondaryStatusBar
      then
        return false
      end
    end
  end

  return hasAuraResource
end

NativeButtonRestricted = P:Def("AuraStacks.NativeButtonRestricted", NativeButtonRestricted)
GetNativeFormatter = P:Def("AuraStacks.GetNativeFormatter", GetNativeFormatter)
GetNativeSpellSet = P:Def("AuraStacks.GetNativeSpellSet", GetNativeSpellSet)
CopyNativeTextStyle = P:Def("AuraStacks.CopyNativeTextStyle", CopyNativeTextStyle)
HideNativeDividers = P:Def("AuraStacks.HideNativeDividers", HideNativeDividers)
LayoutNativeDividers = P:Def("AuraStacks.LayoutNativeDividers", LayoutNativeDividers)
AttachNativeDividers = P:Def("AuraStacks.AttachNativeDividers", AttachNativeDividers)
CreateNativeResourceView = P:Def("AuraStacks.CreateNativeResourceView", CreateNativeResourceView)
GetNativeResourceView = P:Def("AuraStacks.GetNativeResourceView", GetNativeResourceView)
ConfigureNativeCountdownFallback = P:Def("AuraStacks.ConfigureNativeCountdownFallback", ConfigureNativeCountdownFallback)
ConfigureFiveBarButton = P:Def("AuraStacks.ConfigureFiveBarButton", ConfigureFiveBarButton)
LayoutFiveBarSegments = P:Def("AuraStacks.LayoutFiveBarSegments", LayoutFiveBarSegments)
ConfigureFiveBarSlots = P:Def("AuraStacks.ConfigureFiveBarSlots", ConfigureFiveBarSlots)
ConfigureTimerButton = P:Def("AuraStacks.ConfigureTimerButton", ConfigureTimerButton)
ConfigureNativeTimer = P:Def("AuraStacks.ConfigureNativeTimer", ConfigureNativeTimer)
ConfigureOverflowButton = P:Def("AuraStacks.ConfigureOverflowButton", ConfigureOverflowButton)
ConfigureOverflowLayers = P:Def("AuraStacks.ConfigureOverflowLayers", ConfigureOverflowLayers)
SetTrackSlotsActive = P:Def("AuraStacks.SetTrackSlotsActive", SetTrackSlotsActive)
ConfigureNativeButton = P:Def("AuraStacks.ConfigureNativeButton", ConfigureNativeButton)
EnsureNativeTrack = P:Def("AuraStacks.EnsureNativeTrack", EnsureNativeTrack)
DisableNativeTrack = P:Def("AuraStacks.DisableNativeTrack", DisableNativeTrack)
RefreshActiveResources = P:Def("AuraStacks.RefreshActiveResources", RefreshActiveResources)
BuildNative = P:Def("AuraStacks.BuildNative", BuildNative)
UpdateNative = P:Def("AuraStacks.UpdateNative", UpdateNative)

Secondary:RegisterAdapter("AURA_STACKS", {
  directUpdate = true,
  GetEvents = P:Def("AuraStacks.GetEvents", GetNativeEvents),
  Deactivate = P:Def("AuraStacks.Deactivate", DeactivateNative),
  Suspend = DeactivateNative,
  RefreshText = P:Def("AuraStacks.RefreshText", RefreshNativeText),
  IsStructureReady = P:Def("AuraStacks.IsStructureReady", IsNativeStructureReady),
  Build = BuildNative,
  OnEvent = UpdateNative,
  Update = UpdateNative,
})
