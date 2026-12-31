local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace



local Addon = ns.Addon
local _G = _G
local UnitClass = UnitClass
local UnitIsPlayer = UnitIsPlayer
local issecretvalue = issecretvalue
local C_ClassColor = C_ClassColor
local C_Spell = C_Spell
local CreateColor = CreateColor
local Glow = ns.Glow
local UnitSpellTargetName = UnitSpellTargetName
local UnitChannelDuration = UnitChannelDuration
local UnitEmpoweredChannelDuration = UnitEmpoweredChannelDuration
local C_DurationUtil = C_DurationUtil
local C_StringUtil = C_StringUtil
local pairs = pairs
local math_abs = math.abs
local math_floor = math.floor
local string_format = string.format


local CastBar = Addon:NewModule("CastBar", "NumyAceEvent-3.0")
ns.Modules.CastBar = CastBar
CastBar.defaults = ns.CastBarDefaults
CastBar.DefaultColors = ns.CastBarDefaultColors
CastBar.bars = {}

local P = select(1, ns.Pleebug:DropIn(CastBar, { name = "UnitFrames.CastBar" }))

local CB_TIME_TEXT_UPDATE_INTERVAL = 0.10
local CB_SetIdleVisuals

local CB_TIME_TEXT_FORMATTER = C_StringUtil.CreateNumericRuleFormatter()
CB_TIME_TEXT_FORMATTER:AddBreakpoint({ threshold = 0, format = "%.1f" })

local CB_REMAINING_TIME_COMPONENTS = {
  {
    property = Enum.DurationTextBindingProperty.RemainingDuration,
    formatter = CB_TIME_TEXT_FORMATTER,
  },
}

local CB_REMAINING_TOTAL_TIME_COMPONENTS = {
  CB_REMAINING_TIME_COMPONENTS[1],
  {
    property = Enum.DurationTextBindingProperty.TotalDuration,
    formatter = CB_TIME_TEXT_FORMATTER,
  },
}

local CB_TOTAL_TIME_COMPONENTS = {
  CB_REMAINING_TOTAL_TIME_COMPONENTS[2],
}

function CastBar:GetBar(unit)
  return self.bars[unit]
end

CastBar.Units = {
  "player",
  "pet",
  "target",
  "focus",
  "boss1",
  "boss2",
  "boss3",
  "boss4",
  "boss5",
}

CastBar.UnitLookup = {
  player = true,
  pet = true,
  target = true,
  focus = true,
  boss1 = true,
  boss2 = true,
  boss3 = true,
  boss4 = true,
  boss5 = true,
}


function CastBar:RefreshFromProfile()
  self:NormalizeConfigProfile()
  self:RefreshPlayerSpellcastEvents()
  self:UpdateAllLayouts()
end


function CastBar:SetMoversVisible(enable)
  enable = enable and true or false
  self.__puiMoversVisible = enable or nil

  for _, bar in pairs(self.bars) do
    local idle = bar.__puiIsIdle ~= false

    if enable and idle then
      bar.__puiCastbarEditMoverVisible = true
      bar:SetAlpha(0)
      bar:Show()
    elseif not enable and bar.__puiCastbarEditMoverVisible then
      bar.__puiCastbarEditMoverVisible = nil
      bar:SetAlpha(1)
      bar:Hide()
    end
  end
end

-- Test mode lives in PUI_UF_CastBar_Test.lua.

local UNINTERRUPTIBLE_COLOR = CreateColor(
  CastBar.DefaultColors.uninterruptible[1],
  CastBar.DefaultColors.uninterruptible[2],
  CastBar.DefaultColors.uninterruptible[3],
  CastBar.DefaultColors.uninterruptible[4]
)

local function CB_IsEnemyCastUnit(unit)
  return unit == "target"
    or unit == "focus"
    or unit:match("^boss%d")
end

local function CB_HideIndexedWidgets(widgets)
  if not widgets then
    return
  end

  for i = 1, #widgets do
    widgets[i]:Hide()
  end
end

local UnpackColor = ns.Util.UnpackColor

local function CB_GetBaseCastColor(unit, cfg)
  if cfg.useClassColor and UnitIsPlayer(unit) then
    local _, class = UnitClass(unit)
    local color
    if issecretvalue(class) then
      color = C_ClassColor.GetClassColor(class)
    elseif class then
      color = RAID_CLASS_COLORS[class]
    end

    if color then
      local r, g, b = color:GetRGB()
      return r, g, b, 1
    end
  end

  if cfg.useCustomColor == true and cfg.customColor then
    return cfg.customColor[1], cfg.customColor[2], cfg.customColor[3], cfg.customColor[4] or 1
  end

  return UnpackColor(cfg.color)
end

local function CB_ShouldShowSpellName(cfg)
  return cfg.__puiShowSpellName ~= false
end

local function CB_ShouldShowCastTime(cfg)
  return cfg.__puiShowCastTime ~= false
end

local function CB_ClearCastTarget(bar)
  if bar.__puiTargetTextCleared then
    return
  end

  bar.targetText:SetText("")
  bar.targetText:Hide()
  bar.__puiTargetTextCleared = true
end

local function CB_UpdateCastTarget(bar, cfg, unit)
  if cfg.displayTarget ~= true then
    CB_ClearCastTarget(bar)
    return
  end

  bar.__puiTargetTextCleared = nil
  if bar.__puiTestPresentation then
    bar.targetText:SetText(bar.__puiTestTargetName)
  else
    bar.targetText:SetText(UnitSpellTargetName(unit))
  end

  bar.targetText:Show()
end

local function CB_StopCraftBatchTimeText(bar)
  if bar.__puiCraftBatchTimeTextEnabled then
    bar.craftBatchTimeTextBinding:Disable()
    bar.craftBatchTimeText:Hide()
    bar.__puiCraftBatchTimeTextEnabled = nil
    CastBar.SetTimeTextAnchors(bar, bar.__puiState.cfg)
  end
end

local function CB_StopTimeText(bar)
  if bar.__puiTimeTextStopped then
    return
  end

  if bar.__puiTimeTextEnabled then
    bar.timeTextBinding:Disable()
    bar.__puiTimeTextEnabled = nil
  end
  bar.timeText:SetText("")
  bar.timeText:Hide()
  CB_StopCraftBatchTimeText(bar)
  bar.__puiTestTimeShowRemaining = nil
  bar.__puiTestTimeShowTotal = nil
  bar.__puiTestTimeRemainingTenths = nil
  bar.__puiTestTimeTotalTenths = nil
  bar.__puiTimeTextStopped = true
end

local function CB_SetTestCastVisuals(bar, cfg, spellName)
  bar.__puiTestSpellName = spellName

  bar.spellName:SetText(spellName)
  CB_UpdateCastTarget(bar, cfg, bar.__puiUnit)

  if CB_ShouldShowSpellName(cfg) then
    bar.spellName:Show()
  else
    bar.spellName:Hide()
  end

  if cfg.showIcon == false then
    bar.icon:Hide()
  else
    bar.icon:Show()
  end
end

local function CB_SetTestTimeText(bar, cfg, remaining, total)
  local showRemaining = cfg.showRemainingTime ~= false
  local showTotal = cfg.showTotal ~= false

  if cfg.__puiShowCastTime ~= false and (showRemaining or showTotal) then
    bar.__puiTimeTextStopped = nil
    bar.timeText:Show()

    local remainingTenths = showRemaining
      and math_floor((remaining * 10) + 0.5)
      or nil
    local totalTenths = showTotal
      and math_floor((total * 10) + 0.5)
      or nil

    if bar.__puiTestTimeShowRemaining == showRemaining
      and bar.__puiTestTimeShowTotal == showTotal
      and bar.__puiTestTimeRemainingTenths == remainingTenths
      and bar.__puiTestTimeTotalTenths == totalTenths
    then
      return
    end

    bar.__puiTestTimeShowRemaining = showRemaining
    bar.__puiTestTimeShowTotal = showTotal
    bar.__puiTestTimeRemainingTenths = remainingTenths
    bar.__puiTestTimeTotalTenths = totalTenths

    if showRemaining and showTotal then
      bar.timeText:SetFormattedText("%.1f / %.1f", remainingTenths * 0.1, totalTenths * 0.1)
    elseif showRemaining then
      bar.timeText:SetFormattedText("%.1f", remainingTenths * 0.1)
    else
      bar.timeText:SetFormattedText("%.1f", totalTenths * 0.1)
    end
  else
    CB_StopTimeText(bar)
  end
end

local function CB_ApplyUninterruptTextureMode(bar, cfg)
  local mode = cfg.uninterruptTextureMode
  local r, g, b, a = 0.70, 0.70, 0.70, 1.00

  if mode == "DIM" then
    r, g, b, a = 0.35, 0.35, 0.35, 0.80
  end

  bar.uninterruptLeft:SetVertexColor(r, g, b, a)
  bar.uninterruptRight:SetVertexColor(r, g, b, a)
end


local function CB_UpdateInterruptShield(bar, unit, cfg)
  local testColor = bar.__puiTestPresentation and bar.__puiTestColor or nil
  local r, g, b, a

  if testColor then
    r, g, b, a = UnpackColor(testColor)
  else
    r, g, b, a = CB_GetBaseCastColor(unit, cfg)
  end

  bar.status:SetStatusBarColor(r, g, b, a)

  local isEnemyUnit = CB_IsEnemyCastUnit(unit)
  if isEnemyUnit and cfg.grayUninterruptible ~= false then
    local castColor = bar.__puiCastColor
    if not castColor then
      castColor = CreateColor(1, 1, 1, 1)
      bar.__puiCastColor = castColor
    end
    castColor:SetRGBA(r, g, b, a)
    -- Whether the cast can be interrupted can be secret, so the texture picks the color itself.
    bar.status:GetStatusBarTexture():SetVertexColorFromBoolean(
      bar.__puiNotInterruptible,
      UNINTERRUPTIBLE_COLOR,
      castColor
    )
  end

  local shieldMode = cfg.uninterruptShieldMode
  local showShield = isEnemyUnit and shieldMode ~= "NONE"

  bar.uninterrupt:SetShown(showShield)
  bar.uninterruptLeft:SetShown(showShield and (shieldMode == "LEFT" or shieldMode == "BOTH"))
  bar.uninterruptRight:SetShown(showShield and (shieldMode == "RIGHT" or shieldMode == "BOTH"))
end

local function CB_HideImportantGlow(bar)
  if bar.importantGlow then
    Glow.Hide(bar.importantGlow)
  end
end

local function CB_UpdateImportantGlow(bar, unit, cfg)
  if not CB_IsEnemyCastUnit(unit) or cfg.showImportantGlow == false then
    CB_HideImportantGlow(bar)
    return
  end

  local glow = bar.importantGlow
  if not glow then
    glow = Glow.Attach(bar.status, 8)
    bar.importantGlow = glow
  end

  -- Whether the spell is important can be secret, so the glow runs on every cast and only its alpha follows it.
  glow.root:SetAlphaFromBoolean(bar.__puiImportantCast, 1, 0)
  Glow.Show(glow, cfg.importantGlowStyle, cfg.importantGlowColor, cfg.importantGlowDesign)
end

local function CB_HideHolderAfterOUFHide(bar)
  CB_StopTimeText(bar)
  CB_ClearCastTarget(bar)
  CB_HideImportantGlow(bar)

  if bar.__puiInstantCast then
    return
  end

  bar.__puiIsIdle = true
  bar.__puiCastbarEditMoverVisible = nil

  bar.messageText:Hide()
  bar.stopOverlay:SetAlpha(0)
  bar.stopOverlay:Hide()
  bar.bg:SetAlpha(0)

  bar.icon:Hide()
  bar.spellName:SetText("")
  bar.spellName:Hide()
  bar.spark:Hide()
  bar.uninterrupt:Hide()
  bar.uninterruptLeft:Hide()
  bar.uninterruptRight:Hide()

  bar:SetAlpha(1)
  bar:Hide()
end

function CB_SetIdleVisuals(bar, idle)
  bar.__puiIsIdle = idle and true or false

  bar.messageText:Hide()
  bar.stopOverlay:SetAlpha(0)
  bar.stopOverlay:Hide()
  bar.bg:SetAlpha(idle and 0 or 1)

  if idle then
    bar.status:SetValue(0)
    CB_HideHolderAfterOUFHide(bar)
  else
    bar.__puiCastbarEditMoverVisible = nil
    bar:SetAlpha(1)
    bar:Show()
  end
end

local function CB_GetBarState(element, unit)
  local bar = element.__puiOwnerBar
  local state = bar.__puiState
  unit = unit or element.__owner.__unit or state.unit

  state.unit = unit

  return bar, state.cfg, unit
end

local function CB_CreateTimeTextBinding(fontString)
  local binding = C_DurationUtil.CreateDurationTextBinding()
  binding:SetFontString(fontString)
  binding:SetUpdateInterval(CB_TIME_TEXT_UPDATE_INTERVAL)
  binding:SetZeroDurationText("")
  binding:SetExpiredText("")
  binding:Disable()
  return binding
end

local function CB_StartTimeText(bar, refreshDuration)
  local element = bar.status
  local cfg = bar.__puiState.cfg

  if cfg.__puiShowCastTime == false
    or (cfg.showRemainingTime == false and cfg.showTotal == false)
  then
    CB_StopTimeText(bar)
    return
  end

  local showRemaining = cfg.showRemainingTime ~= false
  local showTotal = cfg.showTotal ~= false
  local batch = bar.__puiCraftBatch
  local itemDuration = batch and showRemaining and batch.itemDuration
  local durationObject
  if refreshDuration ~= false or batch then
    durationObject = element:GetTimerDuration()
    if not durationObject then
      CB_StopTimeText(bar)
      return
    end
  end

  local delay = bar.__puiCastDelay or 0
  local format, components, expiredText

  if batch then
    format = itemDuration and "{}s" or "({}s)"
    components = CB_REMAINING_TIME_COMPONENTS
    expiredText = itemDuration and "0s" or "(0s)"
  elseif cfg.__puiShowDelayText ~= false
    and showRemaining
    and delay > 0
  then
    local sign = bar.__puiChanneling and "-" or "+"
    format = string_format("{} (%s%.1f)", sign, delay)
    components = CB_REMAINING_TIME_COMPONENTS
  elseif showRemaining and showTotal then
    format = "{} / {}"
    components = CB_REMAINING_TOTAL_TIME_COMPONENTS
  elseif showRemaining then
    format = "{}"
    components = CB_REMAINING_TIME_COMPONENTS
  else
    format = "{}"
    components = CB_TOTAL_TIME_COMPONENTS
  end

  if bar.__puiTimeTextFormat ~= format or bar.__puiTimeTextComponents ~= components then
    bar.__puiTimeTextFormat = format
    bar.__puiTimeTextComponents = components
    bar.timeTextBinding:SetTextFormat(format, components)
    bar.timeTextBinding:SetExpiredText(expiredText or "")
  end

  if durationObject then
    bar.timeTextBinding:SetDuration(itemDuration or durationObject)
  end
  bar.__puiTimeTextStopped = nil
  if not bar.__puiTimeTextEnabled then
    bar.timeTextBinding:Enable()
    bar.__puiTimeTextEnabled = true
  end
  bar.timeTextBinding:UpdateFontString()
  bar.timeText:Show()

  if itemDuration and showTotal then
    local binding = bar.craftBatchTimeTextBinding
    binding:SetDuration(durationObject)
    if not bar.__puiCraftBatchTimeTextEnabled then
      binding:SetTextFormat("({}s)", CB_REMAINING_TIME_COMPONENTS)
      binding:Enable()
      bar.craftBatchTimeText:Show()
      bar.__puiCraftBatchTimeTextEnabled = true
      CastBar.SetTimeTextAnchors(bar, cfg)
    end
    binding:UpdateFontString()
  else
    CB_StopCraftBatchTimeText(bar)
  end
end

local function CB_OUF_CustomDelayText(element, delay, isChanneling)
  local bar = element.__puiOwnerBar
  local tenths = math_floor(math_abs(delay) * 10 + 0.5)
  if bar.__puiCastDelayTenths == tenths and bar.__puiChanneling == (isChanneling == true) then
    return
  end

  bar.__puiCastDelayTenths = tenths
  bar.__puiCastDelay = tenths / 10
  bar.__puiChanneling = isChanneling == true
  CB_StartTimeText(bar, false)
end


local function CB_OUF_PostCastStart(element, unit, spellID, notInterruptible, displayName, texture, isTradeSkill)
  local bar, cfg, resolvedUnit = CB_GetBarState(element, unit)

  element.__puiActiveUnit = resolvedUnit
  element.__puiMissingCastSince = nil
  element.__puiNextStaleCastWatchdog = nil
  bar.__puiCastDelay = 0
  bar.__puiCastDelayTenths = 0

  if resolvedUnit == "player" and bar.__puiTestPresentation ~= true then
    local channelDuration = UnitChannelDuration(resolvedUnit)
    bar.__puiChanneling = channelDuration ~= nil
      and UnitEmpoweredChannelDuration(resolvedUnit) == nil
  else
    bar.__puiChanneling = element.__puiTestChanneling == true
  end

  CB_SetIdleVisuals(bar, false)

  if cfg.showIcon ~= false then
    bar.icon:Show()
  end

  if CB_ShouldShowSpellName(cfg) then
    bar.spellName:Show()
  else
    bar.spellName:SetText("")
    bar.spellName:Hide()
  end

  CB_UpdateCastTarget(bar, cfg, resolvedUnit)

  if resolvedUnit == "player" and bar.__puiTestPresentation ~= true then
    CastBar:UpdateCraftBatch(bar, isTradeSkill)
  end

  if not bar.__puiTestState then
    CB_StartTimeText(bar)
  end

  bar.__puiNotInterruptible = notInterruptible
  if bar.__puiTestPresentation then
    bar.__puiImportantCast = not bar.__puiChanneling
  elseif CB_IsEnemyCastUnit(resolvedUnit) then
    bar.__puiImportantCast = C_Spell.IsSpellImportant(spellID)
  end

  CB_UpdateInterruptShield(bar, resolvedUnit, cfg)
  CB_UpdateImportantGlow(bar, resolvedUnit, cfg)

  if resolvedUnit == "player" and bar.__puiTestPresentation ~= true then
    CastBar:PlayerPostCastStart(element, resolvedUnit, bar, cfg, spellID, bar.__puiChanneling)
  end
end

local function CB_OUF_PostCastUpdate(element, unit, spellID, duration, direction)
  local bar, _, resolvedUnit = CB_GetBarState(element, unit)

  element.__puiActiveUnit = resolvedUnit
  element.__puiMissingCastSince = nil
  element.__puiNextStaleCastWatchdog = nil
  bar.__puiChanneling = direction == Enum.StatusBarTimerDirection.RemainingTime

  if bar.__puiCraftBatch then
    CastBar:UpdateCraftBatch(bar, true)
  end

  if not bar.__puiTestState then
    CB_StartTimeText(bar)
  end
end

local function CB_OUF_PostCastStop(element, unit, spellID, empowerComplete)
  local bar, cfg, resolvedUnit = CB_GetBarState(element, unit)

  if not bar.__puiCraftBatch then
    CB_StopTimeText(bar)
  end
  CB_ClearCastTarget(bar)
  CB_HideImportantGlow(bar)

  element.__puiActiveUnit = nil
  element.__puiMissingCastSince = nil
  element.__puiNextStaleCastWatchdog = nil

  if resolvedUnit == "player" and bar.__puiTestPresentation ~= true then
    CastBar:PlayerPostCastStop(element, resolvedUnit, bar, cfg, spellID, empowerComplete)
  end

  bar.__puiChanneling = nil
  bar.__puiCastDelay = nil
  bar.__puiCastDelayTenths = nil
end

local function CB_OUF_PostInterruptible(element, unit, spellID, notInterruptible)
  local bar = element.__puiOwnerBar
  local cfg = bar.__puiState.cfg

  bar.__puiNotInterruptible = notInterruptible
  CB_UpdateInterruptShield(bar, unit, cfg)
end

local function CB_OUF_PostCastFail(element, unit, spellID)
  local bar = element.__puiOwnerBar

  CB_StopTimeText(bar)
  CB_ClearCastTarget(bar)
  CB_HideImportantGlow(bar)

  element.__puiActiveUnit = nil
  element.__puiMissingCastSince = nil
  element.__puiNextStaleCastWatchdog = nil

  if unit == "player" then
    CastBar:PlayerPostCastFail(element, unit, bar, bar.__puiState.cfg, spellID)
  end


  bar.__puiChanneling = nil
  bar.__puiCastDelay = nil
  bar.__puiCastDelayTenths = nil
end

local function CB_BindCallbacks(self, frame, element, unit)
  if not element.__puiHolderHideHooked then
    element.__puiHolderHideHooked = true
    element:HookScript("OnHide", function(owner)
      CB_HideHolderAfterOUFHide(owner.__puiOwnerBar)
    end)
  end



  element.Icon = frame.icon
  element.Text = frame.spellName
  element.Time = nil
  element.Delay = frame.delayText
  element.Shield = frame.uninterrupt
  element.Spark = frame.spark

  ns.PUICastBarEmpower:OnBindElement(frame, element, unit)

  if unit == "player" then
    self:BindPlayerCastbarElement(frame, element, unit)
  end

  element.PostCastStart = CB_OUF_PostCastStart
  element.PostCastUpdate = CB_OUF_PostCastUpdate
  element.PostCastStop = CB_OUF_PostCastStop
  element.PostCastInterruptible = CB_OUF_PostInterruptible
  element.CustomTimeText = nil
  element.CustomDelayText = CB_OUF_CustomDelayText
  element.PostCastFail = CB_OUF_PostCastFail
  element.PostCastInterrupted = CB_OUF_PostCastFail
  element.smoothing = Enum.StatusBarInterpolation.Immediate
end




function CastBar:OnInitialize()
  self.db = Addon.CastBarDB
  self:NormalizeConfigProfile()
  Addon.db.RegisterCallback(self, "OnProfileChanged", "NormalizeConfigProfile")
  Addon.db.RegisterCallback(self, "OnProfileCopied", "NormalizeConfigProfile")
  Addon.db.RegisterCallback(self, "OnProfileReset", "NormalizeConfigProfile")
end

function CastBar:StartRuntime()
  self:EnablePlayerCastbarEvents()
  self:RefreshFromProfile()
end

function CastBar:OnEnable()
  ns.JobQueue:ScheduleStart(self)
end

function CastBar:OnDisable()
  ns.JobQueue:Cancel(self)
  self:DisablePlayerCastbarEvents()

  for _, bar in pairs(self.bars) do
    local frame = bar.__puiUnitFrame
    if frame:IsElementEnabled("Castbar") then
      frame:DisableElement("Castbar")
    end

    CB_StopTimeText(bar)
    CB_ClearCastTarget(bar)
    if bar.clipWarningText then
      bar.clipWarningText:Hide()
    end
    bar:Hide()
  end

end


function CastBar:SoftRebuild(flags)
  if not flags then
    return
  end

  if flags.profile == true or flags.layout == true or flags.movers == true then
    self:RefreshFromProfile()

    if flags.profile == true and self:IsEnabled() then
      self:RefreshDisintegrateLogic()
    end
  end
end

  CastBar.RefreshFromProfile = P:Def("CastBar.RefreshFromProfile", CastBar.RefreshFromProfile)
  CastBar.SetMoversVisible = P:Def("CastBar.SetMoversVisible", CastBar.SetMoversVisible)

  CB_UpdateInterruptShield = P:Def("CB_UpdateInterruptShield", CB_UpdateInterruptShield)
  CB_UpdateImportantGlow = P:Def("CB_UpdateImportantGlow", CB_UpdateImportantGlow)
  CB_OUF_PostCastStart = P:Def("CB_OUF_PostCastStart", CB_OUF_PostCastStart)
  CB_OUF_PostCastUpdate = P:Def("CB_OUF_PostCastUpdate", CB_OUF_PostCastUpdate)
  CB_OUF_PostCastStop = P:Def("CB_OUF_PostCastStop", CB_OUF_PostCastStop)
  CB_OUF_PostInterruptible = P:Def("CB_OUF_PostInterruptible", CB_OUF_PostInterruptible)
  CB_OUF_PostCastFail = P:Def("CB_OUF_PostCastFail", CB_OUF_PostCastFail)
  CB_OUF_CustomDelayText = P:Def("CB_OUF_CustomDelayText", CB_OUF_CustomDelayText)
  CB_BindCallbacks = P:Def("CB_BindCallbacks", CB_BindCallbacks)

  CastBar.HideIndexedWidgets = CB_HideIndexedWidgets
  CastBar.GetBaseCastColor = CB_GetBaseCastColor
  CastBar.ShouldShowSpellName = CB_ShouldShowSpellName
  CastBar.ShouldShowCastTime = CB_ShouldShowCastTime
  CastBar.SetTestCastVisuals = CB_SetTestCastVisuals
  CastBar.SetTestTimeText = CB_SetTestTimeText
  CastBar.UpdateCastTarget = CB_UpdateCastTarget
  CastBar.ClearCastTarget = CB_ClearCastTarget
  CastBar.ApplyUninterruptTextureMode = CB_ApplyUninterruptTextureMode
  CastBar.UpdateInterruptShield = CB_UpdateInterruptShield
  CastBar.UpdateImportantGlow = CB_UpdateImportantGlow
  CastBar.SetIdleVisuals = CB_SetIdleVisuals
  CastBar.CreateTimeTextBinding = CB_CreateTimeTextBinding
  CastBar.StopTimeText = CB_StopTimeText
  CastBar.StartTimeText = CB_StartTimeText
  CastBar.PostCastStart = CB_OUF_PostCastStart
  CastBar.PostCastStop = CB_OUF_PostCastStop
  CastBar.BindCallbacks = CB_BindCallbacks

  CastBar.OnInitialize = P:Def("CastBar.OnInitialize", CastBar.OnInitialize)
  CastBar.StartRuntime = P:Def("CastBar.StartRuntime", CastBar.StartRuntime)
  CastBar.OnEnable = P:Def("CastBar.OnEnable", CastBar.OnEnable)
  CastBar.OnDisable = P:Def("CastBar.OnDisable", CastBar.OnDisable)
  CastBar.SoftRebuild = P:Def("CastBar.SoftRebuild", CastBar.SoftRebuild)

_G.PleebUIAPI:RegisterPlugin("PleebUI_UnitFrames", {
  name = "Unit Frames",
}):RegisterEditModeParticipant("castbars", {
  order = 130,
  onChanged = function(enable)
    CastBar:SetMoversVisible(enable)
  end,
})

function CastBar:ApplyOptions()
  self:UpdateAllLayouts()

  local testMode = ns.TestMode
  if testMode:IsActive() then
    testMode:Refresh("unitframes", "castbar-options", "uf.castbars")
  end
end

-- Castbar profile normalization and unit config cache.

local type = type

local UNIT_CONFIG_KEYS = {
  player = "player",
  pet = "pet",
  target = "target",
  focus = "focus",
  boss1 = "boss",
  boss2 = "boss",
  boss3 = "boss",
  boss4 = "boss",
  boss5 = "boss",
}

local function CB_MergeMissing(dst, src)
  for key, value in pairs(src) do
    if type(value) == "table" then
      if type(dst[key]) ~= "table" then
        dst[key] = {}
      end
      CB_MergeMissing(dst[key], value)
    elseif dst[key] == nil then
      dst[key] = value
    end
  end
end

function CastBar:NormalizeConfigProfile()
  local db = self.db.profile
  CB_MergeMissing(db, self.defaults.profile)

  local units = {
    "player",
    "pet",
    "target",
    "focus",
    "boss",
  }

  for i = 1, #units do
    local cfg = db[units[i]]
    if cfg.useCustomColor == nil then
      cfg.useCustomColor = false
    end

    if cfg.text.showName == nil then
      cfg.text.showName = true
    end

    cfg.__puiShowSpellName = cfg.text.showName ~= false
    cfg.__puiShowCastTime = cfg.timeText.showCast ~= false
    cfg.__puiShowDelayText = cfg.showDelayText ~= false
  end
end

function CastBar:GetUnitConfig(unit)
  return self.db.profile[UNIT_CONFIG_KEYS[unit]]
end

P = ns.Pleebug:DropIn(CastBar, { name = "UnitFrames.CastBar.Construct" })

  CB_MergeMissing = P:Def("CB_MergeMissing", CB_MergeMissing)
  CastBar.NormalizeConfigProfile = P:Def("CastBar.NormalizeConfigProfile", CastBar.NormalizeConfigProfile)
  CastBar.GetUnitConfig = P:Def("CastBar.GetUnitConfig", CastBar.GetUnitConfig)
