local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local Presentation = ns.Presentation
local UFStyle = ns.UFStyle
local UFHealth = ns.UFHealth
local UFPower = ns.UFPower
local UFPortrait = ns.UFPortrait
local UFText = ns.UFText

local UnitFramePresentation = {}
ns.UFPresentation = UnitFramePresentation

local CreateFrame = CreateFrame
local InCombatLockdown = InCombatLockdown
local UnpackColor = ns.Util.UnpackColor

local PreviewFrameIndex = 0

local function SetElementEnabled(frame, element, enabled)
  frame.__puiPresentationElements[element] = enabled == true
end

local function PreparePreviewFrame(frame)
  frame.__puiPresentationElements = {}

  frame.IsElementEnabled = function(self, element)
    return self.__puiPresentationElements[element] == true
  end

  frame.EnableElement = function(self, element)
    SetElementEnabled(self, element, true)
  end

  frame.DisableElement = function(self, element)
    SetElementEnabled(self, element, false)
  end

  frame.UpdateAllElements = function() end
  frame.RegisterForClicks = function() end
end

local function ApplyProvider(frame, state)
  local provider = frame.__puiPresentationProvider
  local healthMax = Presentation.Read(provider, "healthMax", 100, frame, state)
  local health = Presentation.Read(provider, "health", healthMax, frame, state)
  local powerMin = Presentation.Read(provider, "powerMin", 0, frame, state)
  local powerMax = Presentation.Read(provider, "powerMax", 100, frame, state)
  local power = Presentation.Read(provider, "power", powerMax, frame, state)

  frame.Health:SetMinMaxValues(0, healthMax)
  frame.Health:SetValue(health)

  frame.Power:SetMinMaxValues(powerMin, powerMax)
  frame.Power:SetValue(power)

  local name = Presentation.Read(provider, "name", nil, frame, state)
  if ns.Client.IsForever then
    local format = state.config.text.nameFormat or "full"
    if frame.unit == "player" then
      local playerName = ns.UFTags.GetDisplayName("player", format)
      if issecretvalue(playerName) or playerName then name = playerName end
    else
      name = ns.UFTags.FormatCharacterName(name, Presentation.Read(provider, "surname", nil, frame, state), format)
    end
  end
  if frame.__puiTextApplyShowLevel then
    local level = frame.unit:match("^boss%d+$") and "??" or UnitEffectiveLevel("player")
    frame.NameText:SetFormattedText("%s %s", level, name)
  else
    frame.NameText:SetText(name)
  end

  frame.HealthText:SetText(Presentation.Read(provider, "healthText", nil, frame, state))
  frame.PowerText:SetText(Presentation.Read(provider, "powerText", nil, frame, state))
  frame.Health:SetStatusBarColor(UnpackColor(Presentation.Read(provider, "healthColor", nil, frame, state)))
  frame.Power:SetStatusBarColor(UnpackColor(Presentation.Read(provider, "powerColor", nil, frame, state)))
  frame.healthBG:SetVertexColor(UnpackColor(Presentation.Read(provider, "healthMissingColor", nil, frame, state)))
end

function UnitFramePresentation.Create(parent, context)
  PreviewFrameIndex = PreviewFrameIndex + 1

  local frame = CreateFrame(
    "Frame",
    "PleebUI_UnitFramePresentation" .. PreviewFrameIndex,
    parent
  )

  PreparePreviewFrame(frame)
  frame.__puiPresentationFrame = true

  local unit = context.unit
  local cfg = context.config

  frame.unit = unit
  frame.config = cfg
  frame.__puiUseConfigText = context.useConfigText == true
  frame.__puiUseClassColor = context.useClassColor

  UFStyle.CreateRaisedElement(frame)
  UFHealth.Construct(frame)
  UFPower.Construct(frame, unit)
  UFText.Construct(frame, unit, cfg, true)

  frame.__puiAuraPreviewBackground = frame.__pui_bg
  frame.__puiAuraPreviewHealth = frame.Health
  frame.__puiAuraPreviewPower = frame.Power
  frame.__puiAuraPreviewName = frame.NameText
  frame.__puiAuraPreviewHealthText = frame.HealthText
  frame.__puiAuraPreviewPowerText = frame.PowerText

  return frame
end

function UnitFramePresentation.BindDataProvider(frame, provider)
  frame.__puiPresentationProvider = provider
end

function UnitFramePresentation.ApplyStyle(frame, state)
  local cfg = state.config
  local colors = state.colors
  local layout = state.layout

  if state.useClassColor ~= nil then
    frame.__puiUseClassColor = state.useClassColor
  end

  UFStyle.ConfigureFrameChrome(frame, layout, colors)

  if state.refreshOnly == true then
    UFHealth.RefreshColors(frame, cfg, colors)
    UFPower.RefreshColors(frame, cfg, colors)
    UFText.ApplyTextColors(frame, state.textColors)
  end

  frame.__puiAuraPreviewBackground = frame.__pui_bg
end

function UnitFramePresentation.ApplyGeometry(frame, state)
  if state.refreshOnly == true then
    return
  end

  local unit = state.unit
  local cfg = state.config
  local layout = state.layout
  local colors = state.colors
  local opts = state.options

  if frame.__puiPresentationFrame == true then
    frame.unit = unit
    -- Preview frames are reused for single units and groups.
    frame.__puiUseConfigText = opts.useConfigText == true
  elseif opts.useConfigText == true then
    frame.__puiUseConfigText = true
  end
  frame.config = cfg

  if frame.__puiPresentationKey == "UnitFrame" or not InCombatLockdown() then
    frame:SetSize(layout.width, layout.totalHeight)
  end

  UFHealth.ConfigureFrame(frame, unit, cfg, layout, colors)
  UFPower.ConfigureFrame(frame, unit, cfg, layout, colors, {
    forceNoPower = opts.forceNoPower == true,
  })

  local portraitDB = cfg.portrait
  if portraitDB and portraitDB.enabled == true and UFPortrait.IsApplicableUnit(unit, opts.groupKind) then
    if frame.__puiPresentationFrame == true then
      UFPortrait.ConfigurePreview(frame, cfg, layout)
    else
      UFPortrait.ConfigureFrame(frame, cfg, layout)
    end
  elseif frame.__puiPresentationFrame == true then
    if frame.__puiPortraitPreviewEnabled == true then
      UFPortrait.DisablePreview(frame)
    end
  elseif frame.__puiPortraitEnabled == true then
    UFPortrait.Disable(frame)
  end

  UFText.ApplyFrame(frame, unit, cfg, state.fontRevision, {
    forceNoPower = opts.forceNoPower == true,
    colors = state.textColors,
    groupKind = opts.groupKind,
    useConfigText = opts.useConfigText == true,
  })
  UFStyle.UpdateOverlayLevels(frame)
end

function UnitFramePresentation.ApplyVisibility(frame, state)
  if state.skipVisibility == true then
    return
  end

  local cfg = state.config

  if cfg.enabled == false and state.forceShown ~= true then
    frame:Hide()
    return
  end

  ApplyProvider(frame, state)
  frame:Show()
end

function UnitFramePresentation.Release(frame)
  frame.__puiPresentationProvider = nil
  if frame.__puiPortraitPreviewEnabled == true then
    UFPortrait.DisablePreview(frame)
  end
  frame:Hide()
  frame:ClearAllPoints()
end

Presentation.Register("UnitFrame", UnitFramePresentation)

local P = select(1, ns.Pleebug:DropIn(UnitFramePresentation, { name = "UnitFrames.Presentation" }))
UnitFramePresentation.Create = P:Def("UnitFramePresentation.Create", UnitFramePresentation.Create)
UnitFramePresentation.BindDataProvider = P:Def("UnitFramePresentation.BindDataProvider", UnitFramePresentation.BindDataProvider)
UnitFramePresentation.ApplyStyle = P:Def("UnitFramePresentation.ApplyStyle", UnitFramePresentation.ApplyStyle)
UnitFramePresentation.ApplyGeometry = P:Def("UnitFramePresentation.ApplyGeometry", UnitFramePresentation.ApplyGeometry)
UnitFramePresentation.ApplyVisibility = P:Def("UnitFramePresentation.ApplyVisibility", UnitFramePresentation.ApplyVisibility)
UnitFramePresentation.Release = P:Def("UnitFramePresentation.Release", UnitFramePresentation.Release)
