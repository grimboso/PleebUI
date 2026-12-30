local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local M = ns.Modules.PRD
local Secondary = ns.PRDSecondary
local AuraWidget = ns.AuraWidget
local AuraSlotDriver = ns.AuraSlotDriver
local BarWidget = ns.BarWidget
local Glow = ns.Glow
local P = ns.Pleebug:DropIn({}, { name = "PRD_Secondary_AuraStacks" })

local PLAYER_CLASS_COLOR = RAID_CLASS_COLORS[select(2, UnitClass("player"))]
local APPLICATION_TEMPLATE = { "PUI_AuraApplicationDurationTemplate" }
local FIVE_BAR_SEGMENTS = 5
local OVERFLOW_LAYER_COUNT = 3

-- Each bar has a track with the aura buttons that draw it. Blizzard fills the buttons, because the
-- stack count can be secret. A button can only be changed while auras are readable; a change that
-- comes too early sets track.pending and runs again from the bar's events.
local function CanStyleButton(track, initializing)
  if not initializing and C_Secrets.ShouldAurasBeSecret() then
    track.pending = true
    return false
  end
  return true
end

local function CreateSlot(track, options)
  return AuraSlotDriver:CreateSlot(track.unit, track.filter, options)
end

local function GetFormatter(track)
  local bar = track.bar
  local config, maximum = bar.config, bar.maximum
  local mode = config.text.mode
  if not config.text.showNumber or mode == "HIDE" then
    return nil
  end

  local countdown = Secondary.ShouldShowApplicationCountdown(config)
  local key = mode .. "|" .. maximum .. "|" .. tostring(countdown)
  if track.formatterKey == key then
    return track.formatter
  end

  local formatter = C_StringUtil.CreateNumericRuleFormatter()
  if countdown then
    for applications = 0, maximum do
      formatter:AddBreakpoint({
        threshold = applications,
        format = Secondary.FormatApplicationCountdown(config, config.applicationCountdownMax - applications),
      })
    end
  else
    local format = mode == "PCT" and "%.0f%%" or mode == "BOTH" and "%.0f / " .. maximum or "%.0f"
    formatter:AddBreakpoint({ threshold = 0, format = format })
    if mode == "BOTH" and bar.definition.maximumApplications then
      for applications = maximum + 1, bar.definition.maximumApplications do
        formatter:AddBreakpoint({ threshold = applications, format = "%.0f / " .. applications })
      end
    end
  end

  track.formatterKey = key
  track.formatter = formatter
  return formatter
end

-- Without the aura there is no button, so the full countdown is drawn on the bar behind it.
local function ConfigureCountdownFallback(track)
  local bar = track.bar
  local config = bar.config
  if not Secondary.ShouldShowApplicationCountdown(config) then
    if track.countdownCover then
      track.countdownCover:Hide()
      track.countdownText:Hide()
    end
    return
  end

  if not track.countdownCover then
    track.countdownCover = track.button:CreateTexture(nil, "BACKGROUND", nil, 7)
    track.countdownCover:SetAllPoints(track.button)
    track.countdownText = bar.content:CreateFontString(nil, "OVERLAY")
    track.countdownText:SetPoint("CENTER", bar.content, "CENTER", 0, 0)
  end
  local r, g, b = unpack(config.style.bgColor)
  track.countdownCover:SetColorTexture(r, g, b, 1)
  track.countdownCover:Show()
  Secondary.StyleResourceText(track.countdownText, config)
  track.countdownText:SetText(Secondary.FormatApplicationCountdown(config, config.applicationCountdownMax))
  track.countdownText:Show()
end

local function ConfigureText(track, initializing)
  if not CanStyleButton(track, initializing) then
    return
  end

  ConfigureCountdownFallback(track)
  local parts = track.parts
  local formatter = GetFormatter(track)
  if formatter then
    Secondary.StyleResourceText(parts.applicationText, track.bar.config)
    AuraWidget.ConfigureApplicationCount(parts, formatter)
  else
    parts.applicationText:SetText("")
    AuraWidget.DisableApplicationCount(parts)
  end
end

local function GetOverlayFrameLevel(track)
  return math.max(track.bar.content:GetFrameLevel() + 5, track.topFrameLevel + 2)
end

local function ConfigureRefreshGlow(track)
  local bar = track.bar
  local refreshGlow = bar.config.refreshGlow
  local width, height = bar.body:GetSize()
  track.refreshGlow = Glow.ConfigureRefresh(
    track.refreshGlow,
    track.button,
    width,
    height,
    refreshGlow.style,
    refreshGlow.color,
    refreshGlow.design
  )
  if track.refreshGlow then
    -- The button sits inside the border. The glow goes around it.
    track.refreshGlow.root:SetAllPoints(bar.body)
  end
  track.glowWidth, track.glowHeight = width, height
end

local function ConfigureButton(track, initializing)
  if not CanStyleButton(track, initializing) then
    return
  end

  local bar, button = track.bar, track.button
  local config, content = bar.config, bar.content
  local parts = track.parts
  if not parts then
    parts = AuraWidget.BindApplicationDurationButton(button)
    parts.applicationThresholdParent = content
    track.parts = parts
  end

  local level = content:GetFrameLevel() + 1
  button:ClearAllPoints()
  button:SetAllPoints(content)
  button:SetFrameStrata(content:GetFrameStrata())
  button:SetFrameLevel(level)
  button:EnableMouse(false)
  parts.applicationBase:Hide()

  local showsDuration = config.behavior.fillMode == "DURATION"
  local texture = BarWidget.ResolveStatusBarTexture(config.texture)
  local fill = showsDuration and parts.durationBar or parts.applicationBar
  fill:ClearAllPoints()
  fill:SetAllPoints(button)
  fill:SetFrameLevel(level + 1)
  fill:SetStatusBarTexture(texture)
  fill:SetOrientation("HORIZONTAL")
  fill:SetReverseFill(false)
  fill:SetStatusBarColor(bar.r, bar.g, bar.b, bar.a)
  fill:SetAlpha(1)

  if showsDuration or config.behavior.fiveBarStyle then
    AuraWidget.ClearApplicationThresholdBar(parts)
    AuraWidget.DisableApplicationBar(parts)
  else
    AuraWidget.ConfigureApplicationThresholds(
      parts,
      config.stackColorThresholds,
      texture,
      "HORIZONTAL",
      false,
      PLAYER_CLASS_COLOR,
      bar.maximum
    )
    AuraWidget.ConfigureApplicationBar(parts, bar.maximum, Enum.StatusBarInterpolation.ExponentialEaseOut)
  end
  if showsDuration then
    AuraWidget.ConfigureDurationBar(
      parts,
      Enum.StatusBarInterpolation.ExponentialEaseOut,
      Enum.StatusBarTimerDirection.RemainingTime
    )
  else
    AuraWidget.DisableDurationBar(parts)
  end
  track.topFrameLevel = level + 1 + (parts.applicationThresholdLayerCount or 0)

  local holder, text = parts.applicationHolder, parts.applicationText
  holder:SetFrameLevel(GetOverlayFrameLevel(track)
    + (bar.definition.maximumApplications and OVERFLOW_LAYER_COUNT or 0))
  holder:ClearAllPoints()
  holder:SetAllPoints(button)
  text:ClearAllPoints()
  text:SetPoint("CENTER", holder, "CENTER", 0, 0)

  ConfigureRefreshGlow(track)
  ConfigureText(track, initializing)
end

local function ConfigureFiveBarButton(track, entry, initializing)
  if not CanStyleButton(track, initializing) then
    return
  end

  local bar, button = track.bar, entry.button
  local parts = AuraWidget.BindApplicationDurationButton(button)
  local fill = parts.applicationBar
  button:ClearAllPoints()
  button:SetAllPoints(entry.segment)
  button:SetFrameLevel(bar.content:GetFrameLevel() + (entry.overflow and 3 or 2))
  button:EnableMouse(false)
  fill:ClearAllPoints()
  fill:SetAllPoints(button)
  fill:SetFrameLevel(button:GetFrameLevel() + 1)
  fill:SetStatusBarTexture(BarWidget.ResolveStatusBarTexture(bar.config.texture))
  if entry.overflow then
    fill:SetStatusBarColor(unpack(bar.config.behavior.overflowColor))
  else
    fill:SetStatusBarColor(bar.r, bar.g, bar.b, bar.a)
  end
  parts.applicationBase:Hide()
  parts.applicationHolder:Hide()
  button:SetApplicationBar(fill, {
    minApplications = entry.minimum,
    maxApplications = entry.minimum + 1,
    interpolation = Enum.StatusBarInterpolation.Immediate,
  })
  fill:Show()
end

local function LayoutFiveBars(track)
  local bar = track.bar
  Secondary.LayoutSegments(track.fiveBarSegments, FIVE_BAR_SEGMENTS, bar.content, Secondary.GetSegmentGap(bar.config))
end

-- Stacks 1 to 5 fill the segments. Stacks 6 to 10 cover them again in the overflow color.
local function ConfigureFiveBars(track)
  if not track.bar.config.behavior.fiveBarStyle then
    return
  end

  if track.fiveBars then
    for _, entry in ipairs(track.fiveBars) do
      ConfigureFiveBarButton(track, entry)
    end
    return
  end

  track.fiveBarSegments = {}
  track.fiveBars = {}
  for index = 1, FIVE_BAR_SEGMENTS do
    track.fiveBarSegments[index] = CreateFrame("Frame", nil, track.bar.content)
  end
  LayoutFiveBars(track)
  for index = 1, FIVE_BAR_SEGMENTS * 2 do
    local entry = {
      segment = track.fiveBarSegments[(index - 1) % FIVE_BAR_SEGMENTS + 1],
      minimum = index - 1,
      overflow = index > FIVE_BAR_SEGMENTS,
    }
    track.fiveBars[index] = entry
    entry.auraSlot = CreateSlot(track, {
      candidateFilters = { includeSpellIDs = track.spellIDs },
      templateNames = APPLICATION_TEMPLATE,
      initializeFrame = function(button)
        entry.button = button
        ConfigureFiveBarButton(track, entry, true)
      end,
    })
  end
end

local function ConfigureTimerText(track, initializing)
  if not CanStyleButton(track, initializing) then
    return
  end

  local config = track.bar.config
  local parts = track.timerParts
  if config.behavior.showTimerText then
    Secondary.ApplyResourceFont(parts.durationText, config.timerText)
    AuraWidget.ConfigureDurationText(parts, BarWidget.GetDurationFormatter())
  else
    AuraWidget.DisableDurationText(parts)
  end
end

local function ConfigureTimerButton(track, initializing)
  if not CanStyleButton(track, initializing) then
    return
  end

  local config = track.bar.config
  local behavior = config.behavior
  local frame, button = track.timerFrame, track.timerButton
  local level = frame:GetFrameLevel() + 1
  local inset = Secondary.GetBorderThickness(behavior.timerBorderSize, config.timerHeight)
  local parts = track.timerParts
  if not parts then
    parts = AuraWidget.BindApplicationDurationButton(button)
    track.timerParts = parts
    track.timerBackground = button:CreateTexture(nil, "BACKGROUND")
    track.timerBackground:SetAllPoints(button)
    track.timerBase = button:CreateTexture(nil, "BORDER")
    track.timerBorder = CreateFrame("Frame", nil, button, "DisableUntrustedLayoutScriptsTemplate")
    track.timerBorder:SetAllPoints(button)
  end

  button:ClearAllPoints()
  button:SetAllPoints(frame)
  button:SetFrameStrata(frame:GetFrameStrata())
  button:SetFrameLevel(level)
  button:EnableMouse(false)
  track.timerBackground:SetColorTexture(unpack(config.style.bgColor))
  track.timerBorder:SetFrameLevel(level + 20)
  M:ApplyBarBorder(track.timerBorder, inset, behavior.timerBorderColor)

  local texture = BarWidget.ResolveStatusBarTexture(config.texture)
  local r, g, b, a = unpack(behavior.timerColor)
  local fill = parts.durationBar
  fill:ClearAllPoints()
  fill:SetPoint("TOPLEFT", button, "TOPLEFT", inset, -inset)
  fill:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -inset, inset)
  fill:SetFrameLevel(level + 1)
  fill:SetStatusBarTexture(texture)
  fill:SetStatusBarColor(r, g, b, a)
  AuraWidget.ConfigureDurationBar(
    parts,
    Enum.StatusBarInterpolation.Immediate,
    Enum.StatusBarTimerDirection.RemainingTime
  )

  -- Voidform can be paused without a remaining time; this keeps the bar visible then.
  track.timerBase:SetAllPoints(fill)
  track.timerBase:SetTexture(texture)
  track.timerBase:SetVertexColor(r, g, b, a * 0.25)

  parts.durationTextHolder:SetAllPoints(button)
  parts.durationTextHolder:SetFrameLevel(level + 21)
  Secondary.AnchorTimerText(parts.durationText, button, behavior.timerTextPosition)
  ConfigureTimerText(track, initializing)
end

local function ConfigureTimer(track)
  local bar = track.bar
  local config = bar.config
  if config.timerHeight <= 0 then
    return
  end

  local frame = track.timerFrame
  if not frame then
    frame = CreateFrame("Frame", nil, bar.host)
    track.timerFrame = frame
  end
  local edge = config.behavior.timerPosition == "ABOVE" and "TOP" or "BOTTOM"
  frame:ClearAllPoints()
  frame:SetPoint(edge .. "LEFT", bar.host, edge .. "LEFT", 0, 0)
  frame:SetPoint(edge .. "RIGHT", bar.host, edge .. "RIGHT", 0, 0)
  frame:SetHeight(config.timerHeight)

  if track.timerSlot then
    ConfigureTimerButton(track)
  else
    track.timerSlot = CreateSlot(track, {
      candidateFilters = { includeSpellIDs = bar.definition.timerSpellIDs },
      templateNames = APPLICATION_TEMPLATE,
      initializeFrame = function(button)
        track.timerButton = button
        ConfigureTimerButton(track, true)
      end,
    })
  end
end

local function ResolveOverflowColor(bar, applications)
  local r, g, b, a = bar.r, bar.g, bar.b, bar.a
  for _, threshold in ipairs(bar.config.stackColorThresholds or {}) do
    if threshold.enabled and threshold.value <= applications then
      r, g, b, a = AuraWidget.ResolveStackColorThresholdColor(threshold, PLAYER_CLASS_COLOR)
    end
  end
  return r, g, b, a
end

local function LayoutOverflowDividers(track, layer)
  local config = track.bar.config
  local applications = layer.applications
  local values = Secondary.GetResourceTickValues(config, applications)
  local count = values and #values or 0
  local width = track.bar.content:GetWidth()
  local size = Secondary.GetDividerSize(config)

  for index = 1, count do
    local divider = layer.dividers[index]
    if not divider then
      divider = layer.bar:CreateTexture(nil, "OVERLAY")
      layer.dividers[index] = divider
    end
    local x = width * values[index] / applications - size / 2
    divider:ClearAllPoints()
    divider:SetWidth(size)
    divider:SetPoint("TOPLEFT", layer.button, "TOPLEFT", x, 0)
    divider:SetPoint("BOTTOMLEFT", layer.button, "BOTTOMLEFT", x, 0)
    divider:SetColorTexture(unpack(config.dividerColor))
    divider:Show()
  end
  for index = count + 1, #layer.dividers do
    layer.dividers[index]:Hide()
  end
end

local function ConfigureOverflowButton(track, layer, initializing)
  if not CanStyleButton(track, initializing) then
    return
  end

  local bar, button = track.bar, layer.button
  local fillBar = layer.bar
  if not fillBar then
    fillBar = CreateFrame("StatusBar", nil, button, "DisableUntrustedLayoutScriptsTemplate")
    fillBar:SetAllPoints(button)
    fillBar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    fillBar:SetStatusBarColor(1, 1, 1, 0)
    layer.background = fillBar:CreateTexture(nil, "BACKGROUND")
    layer.background:SetAllPoints(button)
    layer.fill = fillBar:CreateTexture(nil, "ARTWORK")
    layer.fill:SetAllPoints(button)
    layer.dividers = {}
    layer.bar = fillBar
  end

  local r, g, b = unpack(bar.config.style.bgColor)
  button:ClearAllPoints()
  button:SetAllPoints(bar.content)
  button:SetFrameStrata(bar.content:GetFrameStrata())
  button:EnableMouse(false)
  fillBar:SetFrameLevel(GetOverlayFrameLevel(track) + layer.index - 1)
  layer.background:SetColorTexture(r, g, b, 1)
  layer.fill:SetTexture(BarWidget.ResolveStatusBarTexture(bar.config.texture))
  layer.fill:SetVertexColor(ResolveOverflowColor(bar, layer.applications))
  LayoutOverflowDividers(track, layer)

  if layer.boundApplications ~= layer.applications then
    layer.boundApplications = layer.applications
    -- Blizzard shows the bar only from minApplications, which reveals this layout without reading the count.
    button:SetApplicationBar(fillBar, {
      minApplications = layer.applications,
      maxApplications = layer.applications + 1,
      interpolation = Enum.StatusBarInterpolation.Immediate,
    })
  end
end

-- For resources that can go above the maximum. Every extra stack has a full bar with its own dividers.
local function ConfigureOverflowLayers(track)
  local bar = track.bar
  local limit = bar.definition.maximumApplications
  if not limit then
    return
  end

  track.overflowLayers = track.overflowLayers or {}
  for index = 1, OVERFLOW_LAYER_COUNT do
    local applications = bar.maximum + index
    local layer = track.overflowLayers[index]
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
      track.overflowLayers[index] = layer
      layer.auraSlot = CreateSlot(track, {
        candidateFilters = { includeSpellIDs = track.spellIDs },
        initializeFrame = function(button)
          layer.button = button
          ConfigureOverflowButton(track, layer, true)
        end,
      })
    end
  end
end

local function SetSlotsActive(track, active)
  local config = track.bar.config
  AuraSlotDriver:SetSlotActive(track.auraSlot, active)
  if track.timerSlot then
    AuraSlotDriver:SetSlotActive(track.timerSlot, active and config.timerHeight > 0)
  end
  for _, layer in ipairs(track.overflowLayers or {}) do
    AuraSlotDriver:SetSlotActive(layer.auraSlot, active and layer.enabled)
  end
  for _, entry in ipairs(track.fiveBars or {}) do
    AuraSlotDriver:SetSlotActive(entry.auraSlot, active and config.behavior.fiveBarStyle)
  end
end

local function CreateTrack(bar)
  local definition = bar.definition
  local spellIDs = {}
  for index = 1, #definition.auraSpellIDs do
    spellIDs[definition.auraSpellIDs[index]] = true
  end

  local track = {
    bar = bar,
    unit = definition.unit or "player",
    filter = definition.filter or "HELPFUL|PLAYER",
    spellIDs = spellIDs,
  }
  bar.track = track
  track.auraSlot = CreateSlot(track, {
    candidateFilters = { includeSpellIDs = spellIDs },
    templateNames = APPLICATION_TEMPLATE,
    initializeFrame = function(button)
      track.button = button
      ConfigureButton(track, true)
    end,
  })
  return track
end

local function ConfigureParts(track)
  ConfigureFiveBars(track)
  ConfigureOverflowLayers(track)
  ConfigureTimer(track)
end

local function Build(bar)
  local track = bar.track
  if track then
    track.pending = nil
    ConfigureButton(track)
  else
    track = CreateTrack(bar)
  end
  AuraWidget.ConfigureApplicationThresholdSource("PRD", track.parts, track.auraSlot, track.spellIDs)
  ConfigureParts(track)
  SetSlotsActive(track, true)
end

-- Runs after a new build and when the bar gets another size.
local function Reflow(bar)
  local track = bar.track
  local behavior = bar.config.behavior
  if behavior.fillMode == "DURATION" or behavior.fiveBarStyle then
    bar.dividerMaximum = nil
  else
    bar.dividerMaximum = bar.maximum
    bar.dividerLevel = math.max(bar.content:GetFrameLevel() + 4, track.topFrameLevel + 1)
  end

  if behavior.fiveBarStyle then
    LayoutFiveBars(track)
  end
  local width, height = bar.body:GetSize()
  if (track.glowWidth ~= width or track.glowHeight ~= height) and CanStyleButton(track) then
    ConfigureRefreshGlow(track)
    for _, layer in ipairs(track.overflowLayers or {}) do
      LayoutOverflowDividers(track, layer)
    end
  end
end

local function Activate(bar)
  SetSlotsActive(bar.track, true)
end

local function Deactivate(bar)
  if bar.track then
    SetSlotsActive(bar.track, false)
  end
end

local function RefreshText(bar)
  local track = bar.track
  if track and bar.built then
    ConfigureText(track)
    if bar.config.timerHeight > 0 then
      ConfigureTimerText(track)
    end
  end
end

local function Update(bar)
  if bar.definition.activeOverride then
    Secondary.SetBarActive(bar, Secondary.IsResourceActive(bar))
  end
end

local function HasTalentMaximum(definition)
  return definition.knownMaxSpellID or definition.maxAuraSpellID
end

-- Returns true when the bar was rebuilt for another maximum.
local function RefreshMaximum(bar)
  local maximum = Secondary.ResolveMaximum(bar.definition, M.secondarySpecID)
  bar.maximumPending = maximum == nil
  if maximum == nil or maximum == bar.maximum then
    return false
  end
  M._puiSecondaryDefinitionDirty = true
  M:RebuildSecondary()
  return true
end

local function OnEvent(bar, event)
  local track = bar.track
  Update(bar)
  if HasTalentMaximum(bar.definition)
    and (event == "SPELLS_CHANGED" or bar.maximumPending)
    and RefreshMaximum(bar)
  then
    return
  end

  if track.pending and not C_Secrets.ShouldAurasBeSecret() then
    track.pending = nil
    ConfigureButton(track)
    ConfigureParts(track)
    Reflow(bar)
  end
end

local EVENTS = {
  PLAYER_REGEN_ENABLED = true,
  PLAYER_ENTERING_WORLD = true,
  ZONE_CHANGED_NEW_AREA = true,
  ENCOUNTER_END = true,
  ADDON_RESTRICTION_STATE_CHANGED = true,
}
local TALENT_EVENTS = Mixin({ SPELLS_CHANGED = true }, EVENTS)
local OVERRIDE_EVENTS = Mixin({
  COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED = true,
  SPELL_UPDATE_ICON = true,
}, TALENT_EVENTS)

local function GetEvents(bar)
  if bar.definition.activeOverride then
    return OVERRIDE_EVENTS
  end
  return HasTalentMaximum(bar.definition) and TALENT_EVENTS or EVENTS
end

GetFormatter = P:Def("AuraStacks.GetFormatter", GetFormatter)
ConfigureText = P:Def("AuraStacks.ConfigureText", ConfigureText)
ConfigureRefreshGlow = P:Def("AuraStacks.ConfigureRefreshGlow", ConfigureRefreshGlow)
ConfigureButton = P:Def("AuraStacks.ConfigureButton", ConfigureButton)
ConfigureFiveBarButton = P:Def("AuraStacks.ConfigureFiveBarButton", ConfigureFiveBarButton)
ConfigureFiveBars = P:Def("AuraStacks.ConfigureFiveBars", ConfigureFiveBars)
ConfigureTimerButton = P:Def("AuraStacks.ConfigureTimerButton", ConfigureTimerButton)
ConfigureTimer = P:Def("AuraStacks.ConfigureTimer", ConfigureTimer)
LayoutOverflowDividers = P:Def("AuraStacks.LayoutOverflowDividers", LayoutOverflowDividers)
ConfigureOverflowButton = P:Def("AuraStacks.ConfigureOverflowButton", ConfigureOverflowButton)
ConfigureOverflowLayers = P:Def("AuraStacks.ConfigureOverflowLayers", ConfigureOverflowLayers)
SetSlotsActive = P:Def("AuraStacks.SetSlotsActive", SetSlotsActive)
CreateTrack = P:Def("AuraStacks.CreateTrack", CreateTrack)
Reflow = P:Def("AuraStacks.Reflow", Reflow)
Update = P:Def("AuraStacks.Update", Update)

Secondary:RegisterAdapter("AURA_STACKS", {
  GetEvents = GetEvents,
  Build = P:Def("AuraStacks.Build", Build),
  Activate = P:Def("AuraStacks.Activate", Activate),
  Deactivate = P:Def("AuraStacks.Deactivate", Deactivate),
  Reflow = Reflow,
  RefreshText = P:Def("AuraStacks.RefreshText", RefreshText),
  OnEvent = P:Def("AuraStacks.OnEvent", OnEvent),
  Update = Update,
})
