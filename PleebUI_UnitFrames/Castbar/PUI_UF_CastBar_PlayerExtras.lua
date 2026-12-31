-- Retained player castbar channel tick markers.


local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local CastBar = ns.Modules.CastBar

local ChannelTickMarkers = {}
ns.PUICastBarPlayerChannelTicks = ChannelTickMarkers

local _G = _G
local issecretvalue = _G.issecretvalue
local pairs = _G.pairs
local math_max = _G.math.max
local Round = ns.Pixel.Round

local CB_CHANNEL_TICK_SPELLS = {
  [291944] = 6,
  [198590] = 4,
  [234153] = 5,
  [755] = 5,
  [15407] = 6,
  [47757] = 3,
  [47758] = 3,
  [373129] = 3,
  [400171] = 3,
  [64843] = 4,
  [64902] = 5,
  [5143] = 4,
  [12051] = 6,
  [205021] = 5,
  [740] = 4,
  [206931] = 3,
  [198013] = 10,
  [212084] = 10,
  [120360] = 15,
  [257044] = 7,
  [1261215] = 4,
  [113656] = 4,
}

local CB_MAX_CHANNEL_TICK_MARKERS = 0

for _, tickCount in pairs(CB_CHANNEL_TICK_SPELLS) do
  CB_MAX_CHANNEL_TICK_MARKERS = math_max(CB_MAX_CHANNEL_TICK_MARKERS, tickCount - 1)
end

local function CB_CreateTicks(bar, element)
  local ticks = {}

  for index = 1, CB_MAX_CHANNEL_TICK_MARKERS do
    local tick = element:CreateTexture(nil, "OVERLAY", nil, 6)
    tick:Hide()
    ticks[index] = tick
  end

  bar.__puiChannelTicks = ticks
  bar.__puiChannelTickState = {
    active = false,
    rendered = 0,
  }
end

local function CB_LayoutTicks(bar, element, cfg)
  local thickness = math_max(Round(1), Round(ns.Util.Clamp(cfg.channelTickThickness, 1, 10)))
  local height = Round(element:GetHeight())

  bar.__puiChannelTickThickness = thickness

  for index = 1, #bar.__puiChannelTicks do
    local tick = bar.__puiChannelTicks[index]
    tick:SetColorTexture(0, 0, 0, 0.8)
    tick:SetWidth(thickness)
    tick:SetHeight(height)
  end

  local state = bar.__puiChannelTickState
  state.width = nil
end

local function CB_IsSameLayout(state, width, reverseFill, count, data)
  local disintegrate = data ~= nil

  if state.width ~= width
    or state.reverseFill ~= reverseFill
    or state.count ~= count
    or state.disintegrate ~= disintegrate
  then
    return false
  end

  if not disintegrate then
    return true
  end

  return state.duration == data.duration
    and state.firstTick == data.firstTick
    and state.interval == data.hastedTickInterval
    and state.chaining == data.chaining
end

local function CB_SaveLayout(state, width, reverseFill, count, data, rendered)
  state.active = true
  state.width = width
  state.reverseFill = reverseFill
  state.count = count
  state.disintegrate = data ~= nil
  state.rendered = rendered

  if data then
    state.duration = data.duration
    state.firstTick = data.firstTick
    state.interval = data.hastedTickInterval
    state.chaining = data.chaining
  else
    state.duration = nil
    state.firstTick = nil
    state.interval = nil
    state.chaining = nil
  end
end

local function CB_ShowTicks(bar, count)
  for index = 1, count do
    bar.__puiChannelTicks[index]:Show()
  end
end

local function CB_RenderStandardTicks(bar, element, width, count, reverseFill)
  local ticks = bar.__puiChannelTicks
  local rendered = count - 1
  local inverseCount = 1 / count

  for index = 1, rendered do
    local fraction = index * inverseCount
    local offset = reverseFill and fraction or 1 - fraction
    local tick = ticks[index]

    tick:ClearAllPoints()
    tick:SetPoint("CENTER", element, "LEFT", Round(width * offset), 0)
    tick:Show()
  end

  return rendered
end

local function CB_RenderDisintegrateTicks(bar, element, width, data)
  local ticks = bar.__puiChannelTicks
  local rendered = 0
  local duration = data.duration
  local inverseDuration = 1 / duration
  local maxTicks = data.maxTicks
  local firstTick = data.firstTick
  local hastedTickInterval = data.hastedTickInterval
  local chaining = data.chaining
  local lastVisibleTime = duration * 0.99
  local chainedTickInterval

  if chaining then
    chainedTickInterval = (duration - firstTick) / (maxTicks - 1)
  end

  for index = 1, maxTicks do
    local tickTime

    if chaining then
      tickTime = firstTick + ((index - 1) * chainedTickInterval)
    else
      tickTime = index * hastedTickInterval
    end

    if tickTime < lastVisibleTime then
      rendered = rendered + 1

      local tick = ticks[rendered]
      local offset = (duration - tickTime) * inverseDuration

      tick:ClearAllPoints()
      tick:SetPoint("CENTER", element, "LEFT", Round(width * offset), 0)
      tick:Show()
    end
  end

  return rendered
end

local function CB_HideTickRange(bar, firstIndex, lastIndex)
  for index = firstIndex, lastIndex do
    bar.__puiChannelTicks[index]:Hide()
  end
end

function ChannelTickMarkers:OnCreate(bar, element)
  CB_CreateTicks(bar, element)
end

function ChannelTickMarkers:OnLayout(bar, element, cfg)
  CB_LayoutTicks(bar, element, cfg)
end

function ChannelTickMarkers:Hide(bar)
  local state = bar.__puiChannelTickState
  if not state or state.active ~= true then
    return
  end

  local rendered = state.rendered or 0
  if rendered > 0 then
    CB_HideTickRange(bar, 1, rendered)
  end

  state.active = false
end

function ChannelTickMarkers:GetChannelTickCount(spellID)
  return CB_CHANNEL_TICK_SPELLS[spellID] or 0
end

function ChannelTickMarkers:Update(bar, element, cfg, spellID)
  if cfg.showChannelTicks == false
    or not spellID
    or issecretvalue(spellID)
  then
    self:Hide(bar)
    return
  end

  local disintegrateData
  if CastBar.__puiUseDisintegrateLogic == true
    and spellID == ns.PUICastBarPlayerDisintegrate.DISINTEGRATE_SPELL_ID
  then
    disintegrateData = ns.PUICastBarPlayerDisintegrate:GetTickData(element, spellID)
  end

  local count = disintegrateData and disintegrateData.maxTicks or self:GetChannelTickCount(spellID)
  if count <= 1 then
    self:Hide(bar)
    return
  end

  local width = Round(element:GetWidth())
  if width <= 0 then
    self:Hide(bar)
    return
  end

  local reverseFill = element:GetReverseFill() == true
  local state = bar.__puiChannelTickState

  if CB_IsSameLayout(state, width, reverseFill, count, disintegrateData) then
    if state.active ~= true then
      state.active = true
      CB_ShowTicks(bar, state.rendered or 0)
    end
    return
  end

  local wasActive = state.active == true
  local previousRendered = state.rendered or 0
  local rendered

  if disintegrateData then
    rendered = CB_RenderDisintegrateTicks(bar, element, width, disintegrateData)
  else
    rendered = CB_RenderStandardTicks(bar, element, width, count, reverseFill)
  end

  if wasActive and previousRendered > rendered then
    CB_HideTickRange(bar, rendered + 1, previousRendered)
  end

  CB_SaveLayout(state, width, reverseFill, count, disintegrateData, rendered)
end

local P = select(1, ns.Pleebug:DropIn(ChannelTickMarkers, { name = "UnitFrames.CastBar.ChannelTicks" }))

CB_CreateTicks = P:Def("CB_CreateTicks", CB_CreateTicks)
CB_LayoutTicks = P:Def("CB_LayoutTicks", CB_LayoutTicks)
CB_IsSameLayout = P:Def("CB_IsSameLayout", CB_IsSameLayout)
CB_SaveLayout = P:Def("CB_SaveLayout", CB_SaveLayout)
CB_ShowTicks = P:Def("CB_ShowTicks", CB_ShowTicks)
CB_RenderStandardTicks = P:Def("CB_RenderStandardTicks", CB_RenderStandardTicks)
CB_RenderDisintegrateTicks = P:Def("CB_RenderDisintegrateTicks", CB_RenderDisintegrateTicks)
CB_HideTickRange = P:Def("CB_HideTickRange", CB_HideTickRange)
ChannelTickMarkers.OnCreate = P:Def("ChannelTicks.OnCreate", ChannelTickMarkers.OnCreate)
ChannelTickMarkers.OnLayout = P:Def("ChannelTicks.OnLayout", ChannelTickMarkers.OnLayout)
ChannelTickMarkers.Hide = P:Def("ChannelTicks.Hide", ChannelTickMarkers.Hide)
ChannelTickMarkers.GetChannelTickCount = P:Def("ChannelTicks.GetChannelTickCount", ChannelTickMarkers.GetChannelTickCount)
ChannelTickMarkers.Update = P:Def("ChannelTicks.Update", ChannelTickMarkers.Update)

-- Player Disintegrate and Mass Disintegrate castbar logic.

local DisintegrateTracker = {}
ns.PUICastBarPlayerDisintegrate = DisintegrateTracker

local GetTime = GetTime
local GetSpecialization = GetSpecialization
local GetSpecializationInfo = GetSpecializationInfo
local UnitChannelInfo = UnitChannelInfo
local C_SpellBook = C_SpellBook

local math_fmod = math.fmod

local CB_DEVASTATION_SPEC_ID = 1467
local CB_DISINTEGRATE_SPELL_ID = 356995
local CB_DISINTEGRATE_BASE_TICKS = 4
local CB_DISINTEGRATE_AZURE_CELERITY_SPELL_ID = 1219723
local CB_DISINTEGRATE_NATURAL_CONVERGENCE_SPELL_ID = 369913
local CB_MASS_DISINTEGRATE_SPELL_ID = 436335
local CB_FIRE_BREATH_SPELL_ID = 357208
local CB_FIRE_BREATH_FONT_OF_MAGIC_SPELL_ID = 382266
local CB_ETERNITY_SURGE_SPELL_ID = 359073
local CB_ETERNITY_SURGE_FONT_OF_MAGIC_SPELL_ID = 382411

DisintegrateTracker.DISINTEGRATE_SPELL_ID = CB_DISINTEGRATE_SPELL_ID
CastBar.__puiMassDisintegrateStacks = 0
CastBar.__puiMassDisintegrateLastGained = 0

function DisintegrateTracker:IsMassDisintegrateEmpowerSpell(spellID)
  return spellID == CB_FIRE_BREATH_SPELL_ID
    or spellID == CB_FIRE_BREATH_FONT_OF_MAGIC_SPELL_ID
    or spellID == CB_ETERNITY_SURGE_SPELL_ID
    or spellID == CB_ETERNITY_SURGE_FONT_OF_MAGIC_SPELL_ID
end

function DisintegrateTracker:PlayerHasSpell(spellID)
  return C_SpellBook.IsSpellKnownOrInSpellBook(spellID) == true
end

function DisintegrateTracker:RefreshEnabled(owner)
  local specializationIndex = GetSpecialization()
  local specializationID = specializationIndex and GetSpecializationInfo(specializationIndex) or nil
  local enabled = specializationID == CB_DEVASTATION_SPEC_ID
    and (
      self:PlayerHasSpell(CB_DISINTEGRATE_SPELL_ID)
      or self:PlayerHasSpell(CB_MASS_DISINTEGRATE_SPELL_ID)
    )
  owner.__puiUseDisintegrateLogic = enabled or nil

  if not enabled then
    self:ResetDeadState(owner)
  end

  return enabled
end

function DisintegrateTracker:AddMassDisintegrateStack()
  CastBar.__puiMassDisintegrateStacks = CastBar.__puiMassDisintegrateStacks + 1
  CastBar.__puiMassDisintegrateLastGained = GetTime()
end

function DisintegrateTracker:ResetDeadState(owner)
  owner.__puiMassDisintegrateStacks = 0
  owner.__puiMassDisintegrateLastGained = 0
  owner.__puiHasTipTheScalesActive = false
end

function DisintegrateTracker:ResetClipWarning(bar)
  bar.clipWarningText:Hide()
end

function DisintegrateTracker:IsPlayerCastElement(element)
  return element.__owner.__unit == "player"
end

function DisintegrateTracker:UpdateClipWarning(bar, element, spellID)
  local cfg = bar.__puiState.cfg

  if CastBar.__puiUseDisintegrateLogic ~= true or cfg.showDisintegrateClipWarning ~= true or not self:IsPlayerCastElement(element) then
    bar.clipWarningText:Hide()
    return
  end

  if not spellID or issecretvalue(spellID) or spellID ~= CB_DISINTEGRATE_SPELL_ID then
    return nil
  end

  local stacks = CastBar.__puiMassDisintegrateStacks
  local gainedAt = CastBar.__puiMassDisintegrateLastGained
  local expired = gainedAt <= 0 or ((GetTime() - gainedAt) > 15)

  if expired then
    CastBar.__puiMassDisintegrateStacks = 0
    bar.clipWarningText:Hide()
    return
  end

  if stacks > 0 then
    CastBar.__puiMassDisintegrateStacks = stacks - 1
    bar.clipWarningText:SetText(cfg.disintegrateClipWarningText)
    bar.clipWarningText:Show()
    return
  end

  bar.clipWarningText:Hide()
end

function DisintegrateTracker:GetDisintegrateBaseTickCount()
  local ticks = CB_DISINTEGRATE_BASE_TICKS

  if self:PlayerHasSpell(CB_DISINTEGRATE_AZURE_CELERITY_SPELL_ID) then
    ticks = ticks + 1
  end

  return ticks
end

function DisintegrateTracker:GetDisintegrateHastedTickInterval(duration)
  local baseDuration = 3.0
  local baseInterval = 1

  if self:PlayerHasSpell(CB_DISINTEGRATE_AZURE_CELERITY_SPELL_ID) then
    baseInterval = baseInterval * 0.75
  end

  if self:PlayerHasSpell(CB_DISINTEGRATE_NATURAL_CONVERGENCE_SPELL_ID) then
    baseDuration = baseDuration * 0.8
    baseInterval = baseInterval * 0.8
  end

  return baseInterval * duration / baseDuration
end

function DisintegrateTracker:GetTickData(element, spellID)
  if CastBar.__puiUseDisintegrateLogic ~= true or not self:IsPlayerCastElement(element) then
    return nil
  end

  if not spellID or issecretvalue(spellID) or spellID ~= CB_DISINTEGRATE_SPELL_ID then
    return nil
  end

  local _, _, _, startTimeMS, endTimeMS = UnitChannelInfo("player")
  if not startTimeMS or not endTimeMS then
    return nil
  end

  local startTime = startTimeMS / 1000
  local endTime = endTimeMS / 1000
  local duration = endTime - startTime
  if duration <= 0 then
    return nil
  end

  local cached = element.__puiDisintegrateTickData
  if cached and cached.startTime == startTime and cached.endTime == endTime then
    return cached
  end

  local hastedTickInterval = self:GetDisintegrateHastedTickInterval(duration)

  if element.__puiDisintegrateStartTime ~= startTime then
    local firstTick = 0
    local chaining = false

    local prevEndTime = element.__puiDisintegratePrevEndTime
    local prevTickInterval = element.__puiDisintegratePrevHastedTickInterval
    if prevEndTime and startTime < prevEndTime then
      local remaining = prevEndTime - startTime
      firstTick = math_max(0, math_fmod(remaining, prevTickInterval))
      chaining = true
    end

    element.__puiDisintegrateFirstTick = firstTick
    element.__puiDisintegrateChaining = chaining
    element.__puiDisintegrateStartTime = startTime
  end

  element.__puiDisintegratePrevEndTime = endTime
  element.__puiDisintegratePrevHastedTickInterval = hastedTickInterval
  element.__puiDisintegrateChanneling = true

  local data = element.__puiDisintegrateTickData or {}
  element.__puiDisintegrateTickData = data
  data.startTime = startTime
  data.endTime = endTime
  data.duration = duration
  data.firstTick = element.__puiDisintegrateFirstTick
  data.hastedTickInterval = hastedTickInterval
  data.maxTicks = self:GetDisintegrateBaseTickCount()
  data.chaining = element.__puiDisintegrateChaining

  return data
end

function DisintegrateTracker:OnCreate(frame, holder, element, unit)
  holder.clipWarningText = holder:CreateFontString(nil, "OVERLAY")
  holder.clipWarningText:SetPoint(
    "BOTTOM",
    element,
    "TOP",
    0,
    Round(14)
  )
  holder.clipWarningText:SetJustifyH("CENTER")

  CastBar.SetFont(holder.clipWarningText, nil, 18, "OUTLINE")

  holder.clipWarningText:Hide()
  frame.clipWarningText = holder.clipWarningText
end

function DisintegrateTracker:OnLayout(bar, unit, cfg, statusHost)
  CastBar.SetFont(bar.clipWarningText, nil, 18, "OUTLINE")

  bar.clipWarningText:ClearAllPoints()
  bar.clipWarningText:SetPoint("BOTTOM", statusHost, "TOP", 0, Round(14))
  bar.clipWarningText:SetText(cfg.disintegrateClipWarningText)

  if cfg.showDisintegrateClipWarning ~= true then
    bar.clipWarningText:Hide()
  end
end

function DisintegrateTracker:HandleSucceeded(owner, spellID)
  if owner.__puiUseDisintegrateLogic == true
    and owner.__puiHasTipTheScalesActive
    and self:IsMassDisintegrateEmpowerSpell(spellID)
    and self:PlayerHasSpell(CB_MASS_DISINTEGRATE_SPELL_ID)
  then
    owner.__puiHasTipTheScalesActive = false
    self:AddMassDisintegrateStack()
  end
end

function DisintegrateTracker:HandleEmpowerStop(owner, spellID, complete)
  if owner.__puiUseDisintegrateLogic == true
    and complete
    and self:IsMassDisintegrateEmpowerSpell(spellID)
    and self:PlayerHasSpell(CB_MASS_DISINTEGRATE_SPELL_ID)
  then
    self:AddMassDisintegrateStack()
  end
end

function DisintegrateTracker:HandleGlowShow(owner, spellID)
  if owner.__puiUseDisintegrateLogic == true and self:IsMassDisintegrateEmpowerSpell(spellID) then
    owner.__puiHasTipTheScalesActive = true
  end
end

function DisintegrateTracker:HandleGlowHide(owner, spellID)
  if owner.__puiUseDisintegrateLogic == true and self:IsMassDisintegrateEmpowerSpell(spellID) then
    owner.__puiHasTipTheScalesActive = false
  end
end

P = ns.Pleebug:DropIn(DisintegrateTracker, { name = "UnitFrames.CastBar.Disintegrate" })

  DisintegrateTracker.IsMassDisintegrateEmpowerSpell = P:Def("Disintegrate.IsMassDisintegrateEmpowerSpell", DisintegrateTracker.IsMassDisintegrateEmpowerSpell)
  DisintegrateTracker.PlayerHasSpell = P:Def("Disintegrate.PlayerHasSpell", DisintegrateTracker.PlayerHasSpell)
  DisintegrateTracker.RefreshEnabled = P:Def("Disintegrate.RefreshEnabled", DisintegrateTracker.RefreshEnabled)
  DisintegrateTracker.AddMassDisintegrateStack = P:Def("Disintegrate.AddMassDisintegrateStack", DisintegrateTracker.AddMassDisintegrateStack)
  DisintegrateTracker.ResetDeadState = P:Def("Disintegrate.ResetDeadState", DisintegrateTracker.ResetDeadState)
  DisintegrateTracker.ResetClipWarning = P:Def("Disintegrate.ResetClipWarning", DisintegrateTracker.ResetClipWarning)
  DisintegrateTracker.IsPlayerCastElement = P:Def("Disintegrate.IsPlayerCastElement", DisintegrateTracker.IsPlayerCastElement)
  DisintegrateTracker.UpdateClipWarning = P:Def("Disintegrate.UpdateClipWarning", DisintegrateTracker.UpdateClipWarning)
  DisintegrateTracker.GetDisintegrateBaseTickCount = P:Def("Disintegrate.GetDisintegrateBaseTickCount", DisintegrateTracker.GetDisintegrateBaseTickCount)
  DisintegrateTracker.GetDisintegrateHastedTickInterval = P:Def("Disintegrate.GetDisintegrateHastedTickInterval", DisintegrateTracker.GetDisintegrateHastedTickInterval)
  DisintegrateTracker.GetTickData = P:Def("Disintegrate.GetTickData", DisintegrateTracker.GetTickData)
  DisintegrateTracker.OnCreate = P:Def("Disintegrate.OnCreate", DisintegrateTracker.OnCreate)
  DisintegrateTracker.OnLayout = P:Def("Disintegrate.OnLayout", DisintegrateTracker.OnLayout)
  DisintegrateTracker.HandleSucceeded = P:Def("Disintegrate.HandleSucceeded", DisintegrateTracker.HandleSucceeded)
  DisintegrateTracker.HandleEmpowerStop = P:Def("Disintegrate.HandleEmpowerStop", DisintegrateTracker.HandleEmpowerStop)
  DisintegrateTracker.HandleGlowShow = P:Def("Disintegrate.HandleGlowShow", DisintegrateTracker.HandleGlowShow)
  DisintegrateTracker.HandleGlowHide = P:Def("Disintegrate.HandleGlowHide", DisintegrateTracker.HandleGlowHide)

-- Shared oUF empower pip handling for unit frame castbars.

local EmpowerPips = {}
ns.PUICastBarEmpower = EmpowerPips

local CreateFrame = CreateFrame
local next = next

local UnpackColor = ns.Util.UnpackColor

local WHITE = { 1, 1, 1, 1 }
-- The saved colors cover four stages unless the user edited them.
local FIFTH_STAGE_COLOR = { 0.36, 0.90, 0.80, 0.5 }

local function CB_GetStageColor(element, stage)
  local colors = element.__puiOwnerBar.__puiState.cfg.empowerSegmentColors
  return colors and colors[stage]
    or CastBar:GetUnitConfig("player").empowerSegmentColors[stage]
    or FIFTH_STAGE_COLOR
end

local function CB_ApplyHold(element, stages)
  local bar = element.__puiOwnerBar
  local hold = bar.empowerHold
  local cfg = bar.__puiState.cfg

  if not stages or cfg.showEmpowerHold == false then
    hold:Hide()
    return
  end

  local holdStart = 0
  for _, stageSection in next, stages do
    holdStart = holdStart + stageSection
  end

  local holdFraction = 1 - holdStart
  if holdFraction <= 0 then
    hold:Hide()
    return
  end

  local isHorizontal = element:GetOrientation() == "HORIZONTAL"
  local elementSize = isHorizontal and element:GetWidth() or element:GetHeight()
  local holdSize = Round(elementSize * holdFraction)

  if holdSize <= 0 then
    hold:Hide()
    return
  end

  hold:SetColorTexture(UnpackColor(cfg.empowerHoldColor, WHITE))
  hold:ClearAllPoints()

  if isHorizontal then
    hold:SetWidth(holdSize)
    hold:SetPoint("TOP", element, "TOP", 0, 0)
    hold:SetPoint("BOTTOM", element, "BOTTOM", 0, 0)

    if element:GetReverseFill() then
      hold:SetPoint("LEFT", element, "LEFT", 0, 0)
    else
      hold:SetPoint("RIGHT", element, "RIGHT", 0, 0)
    end
  else
    hold:SetHeight(holdSize)
    hold:SetPoint("LEFT", element, "LEFT", 0, 0)
    hold:SetPoint("RIGHT", element, "RIGHT", 0, 0)

    if element:GetReverseFill() then
      hold:SetPoint("TOP", element, "TOP", 0, 0)
    else
      hold:SetPoint("BOTTOM", element, "BOTTOM", 0, 0)
    end
  end

  hold:Show()
end

local function CB_OUF_UpdatePips(element, stages)
  CastBar.HideIndexedWidgets(element.Pips)
  CB_ApplyHold(element, stages)
end

local function CB_OUF_CastBarUpdatePip(element, pip, stage)
  pip.texture:SetColorTexture(1, 1, 1, 1)
  pip.texture:SetVertexColor(UnpackColor(CB_GetStageColor(element, stage)))

  pip.separator:SetColorTexture(1, 1, 1, 0.95)
  pip.separator:Show()
end

local function CB_PipFadeOut(pip)
  local texture = pip.texture

  texture:SetAlpha(pip.pipStart)

  if not texture.__puiFadeAnim then
    local ag = texture:CreateAnimationGroup()
    ag:SetToFinalAlpha(true)

    local fade = ag:CreateAnimation("Alpha")
    fade:SetOrder(1)
    fade:SetFromAlpha(pip.pipStart)
    fade:SetToAlpha(pip.pipFaded)
    fade:SetDuration(pip.pipTimer)

    texture.__puiFadeAnim = ag
  end

  texture.__puiFadeAnim:Stop()
  texture.__puiFadeAnim:Play()
end

local function CB_OUF_UpdatePipStep(element, stage)
  local pipIndex
  if stage == 4 or (stage == 3 and element.numStages == 3) then
    pipIndex = 1
  elseif stage < 4 then
    pipIndex = stage + 1
  else
    pipIndex = stage
  end

  local pip = element.Pips[pipIndex]
  if pip then
    CB_PipFadeOut(pip)
  end
end

local function CB_OUF_PostUpdatePip(element, pip, stage)
  CB_OUF_CastBarUpdatePip(element, pip, stage)

  local followingBoundary = element.Pips[stage + 1] or element
  local leftBoundary = pip
  local rightBoundary = followingBoundary

  if element:GetReverseFill() then
    leftBoundary, rightBoundary = rightBoundary, leftBoundary
  end

  pip.texture:ClearAllPoints()
  pip.texture:SetPoint("TOP", pip, "TOP", 0, 0)
  pip.texture:SetPoint("BOTTOM", pip, "BOTTOM", 0, 0)
  pip.texture:SetPoint("LEFT", leftBoundary, "LEFT", Round(4), 0)
  pip.texture:SetPoint("RIGHT", rightBoundary, "RIGHT", -Round(4), 0)
end

local function CB_OUF_EnsurePip(element, stage)
  local pip = CreateFrame("Frame", nil, element, "CastingBarFrameStagePipTemplate")

  pip.BasePip:SetAlpha(0)
  pip:SetFrameLevel(element:GetFrameLevel() + 10)

  pip.texture = pip:CreateTexture(nil, "ARTWORK", nil, 1)
  pip.texture:SetPoint("BOTTOM", pip, "BOTTOM", 0, 0)
  pip.texture:SetPoint("TOP", pip, "TOP", 0, 0)

  pip.separator = pip:CreateTexture(nil, "OVERLAY", nil, 7)
  pip.separator:SetPoint("TOP", pip, "TOP", 0, 0)
  pip.separator:SetPoint("BOTTOM", pip, "BOTTOM", 0, 0)
  pip.separator:SetWidth(Round(2))
  pip.separator:SetColorTexture(1, 1, 1, 0.95)

  pip.pipStart = 1.0
  pip.pipAlpha = 0.3
  pip.pipFaded = 0.6
  pip.pipTimer = 0.4

  CB_OUF_CastBarUpdatePip(element, pip, stage)

  local bar = element.__puiOwnerBar
  bar.empowerPips[stage] = pip

  return pip
end

local function CB_OUF_PostUpdatePips(element, stages)
  local numStages = 0
  for stage in next, stages do
    numStages = numStages + 1

    local pip = element.Pips[stage]
    CB_OUF_PostUpdatePip(element, pip, stage)
    pip:Show()
  end

  element.numStages = numStages
  CB_ApplyHold(element, stages)
end

function EmpowerPips:OnCreate(frame, holder, element, unit)
  holder.empowerPips = {}
  frame.empowerPips = holder.empowerPips
  element.Pips = holder.empowerPips

  holder.empowerHold = element:CreateTexture(nil, "ARTWORK", nil, 2)
  holder.empowerHold:Hide()
  frame.empowerHold = holder.empowerHold

  element.setupPips = true
end

function EmpowerPips:OnBindElement(frame, element, unit)
  element.CreatePip = CB_OUF_EnsurePip
  element.UpdatePips = nil
  element.UpdatePipStep = CB_OUF_UpdatePipStep
  element.PostUpdatePip = CB_OUF_PostUpdatePip
  element.PostUpdatePips = CB_OUF_PostUpdatePips
  element.setupPips = true

  EmpowerPips:ApplyConfig(frame, element, frame.__puiState.cfg)
end

function EmpowerPips:ApplyConfig(bar, element, cfg)
  if cfg.showEmpowerPips == false then
    element.UpdatePips = CB_OUF_UpdatePips
    CastBar.HideIndexedWidgets(bar.empowerPips)
  else
    element.UpdatePips = nil
  end

  if cfg.showEmpowerHold == false then
    bar.empowerHold:Hide()
  end
end

function EmpowerPips:UpdatePipColors(element)
  for stage, pip in next, element.Pips do
    CB_OUF_CastBarUpdatePip(element, pip, stage)
  end
end

P = ns.Pleebug:DropIn(EmpowerPips, { name = "UnitFrames.CastBar.Empower" })

  CB_GetStageColor = P:Def("CB_GetStageColor", CB_GetStageColor)
  CB_ApplyHold = P:Def("CB_ApplyHold", CB_ApplyHold)
  CB_OUF_UpdatePips = P:Def("CB_OUF_UpdatePips", CB_OUF_UpdatePips)
  CB_OUF_CastBarUpdatePip = P:Def("CB_OUF_CastBarUpdatePip", CB_OUF_CastBarUpdatePip)
  CB_PipFadeOut = P:Def("CB_PipFadeOut", CB_PipFadeOut)
  CB_OUF_UpdatePipStep = P:Def("CB_OUF_UpdatePipStep", CB_OUF_UpdatePipStep)
  CB_OUF_PostUpdatePip = P:Def("CB_OUF_PostUpdatePip", CB_OUF_PostUpdatePip)
  CB_OUF_EnsurePip = P:Def("CB_OUF_EnsurePip", CB_OUF_EnsurePip)
  CB_OUF_PostUpdatePips = P:Def("CB_OUF_PostUpdatePips", CB_OUF_PostUpdatePips)
  EmpowerPips.OnCreate = P:Def("Empower.OnCreate", EmpowerPips.OnCreate)
  EmpowerPips.OnBindElement = P:Def("Empower.OnBindElement", EmpowerPips.OnBindElement)
  EmpowerPips.ApplyConfig = P:Def("Empower.ApplyConfig", EmpowerPips.ApplyConfig)
  EmpowerPips.UpdatePipColors = P:Def("Empower.UpdatePipColors", EmpowerPips.UpdatePipColors)

-- Player instant cast pseudo-bar logic.

local InstantCastBar = {}
ns.PUICastBarPlayerInstant = InstantCastBar

local C_Spell = C_Spell
local C_DurationUtil = C_DurationUtil

local CB_GCD_DUMMY_SPELL_ID = ns.Client.IsForever and 1283885 or 61304
local CB_INSTANT_CLEANUP_DURATION = 1.50

local function CB_OnInstantCleanupFinished(group)
  local bar = group.__puiOwnerBar
  if bar.__puiInstantCast then
    InstantCastBar:Stop(bar)
  end
end

function InstantCastBar:OnCreate(bar)
  bar.__puiInstantFallbackDuration = C_DurationUtil.CreateDuration()
  bar.__puiInstantSpellNames = {}
  bar.__puiInstantSpellTextures = {}

  local group = bar.instantStatus:CreateAnimationGroup()
  group.__puiOwnerBar = bar
  group:SetScript("OnFinished", CB_OnInstantCleanupFinished)

  local animation = group:CreateAnimation("Alpha")
  animation:SetFromAlpha(1)
  animation:SetToAlpha(1)
  animation:SetDuration(CB_INSTANT_CLEANUP_DURATION)

  bar.__puiInstantCleanupGroup = group
  bar.__puiInstantCleanupAnimation = animation
end

local function CB_GetPublicGCDDuration()
  local duration = C_Spell.GetSpellCooldownDuration(CB_GCD_DUMMY_SPELL_ID)
  if not duration or duration:HasSecretValues() then
    return nil, nil
  end

  local startTime = duration:GetStartTime()
  local remainingDuration = duration:GetRemainingDuration()
  if not startTime or startTime <= 0 or not remainingDuration or remainingDuration <= 0 then
    return nil, nil
  end

  return duration, remainingDuration
end

function InstantCastBar:MarkSpellSent(castGUID, spellID)
  if self.enabled ~= true or not castGUID or not spellID then
    return
  end

  if C_Spell.IsAutoAttackSpell(spellID)
    or C_Spell.IsRangedAutoAttackSpell(spellID)
    or C_Spell.IsAutoRepeatSpell(spellID)
  then
    return
  end

  self.sentCastGUID = castGUID
  self.sentSpellID = spellID
  self.pendingCastGUID = nil
  self.pendingSpellID = nil
end

function InstantCastBar:CancelForCastStart(bar)
  if self.enabled ~= true then
    return
  end

  self.sentCastGUID = nil
  self.sentSpellID = nil
  self.pendingCastGUID = nil
  self.pendingSpellID = nil
  self.pendingBar = nil
  self.pendingFrame:Hide()

  if bar and bar.__puiInstantCast then
    self:Stop(bar, true)
  end
end

function InstantCastBar:MarkCastFailed(castGUID, spellID)
  if self.sentCastGUID == castGUID and self.sentSpellID == spellID then
    self.sentCastGUID = nil
    self.sentSpellID = nil
  end

  if self.pendingCastGUID == castGUID and self.pendingSpellID == spellID then
    self.pendingCastGUID = nil
    self.pendingSpellID = nil
    self.pendingBar = nil
    self.pendingFrame:Hide()
  end
end

function InstantCastBar:Stop(bar, preserveLiveCast)
  if bar.__puiInstantCleanupGroup:IsPlaying() then
    bar.__puiInstantCleanupGroup:Stop()
  end

  bar.__puiInstantCast = nil
  bar.instantStatus:Hide()
  bar.instantOverlay:Hide()
  bar.instantSpellName:SetText("")
  bar.instantSpellName:Hide()

  if preserveLiveCast == true then
    return
  end

  bar.icon:Hide()
  bar.bg:SetAlpha(0)
  bar.__puiIsIdle = true
  bar:Hide()
end

function InstantCastBar:StopActive(owner)
  local bar = owner.__puiPlayerCastBar

  self.sentCastGUID = nil
  self.sentSpellID = nil
  self.pendingCastGUID = nil
  self.pendingSpellID = nil
  self.pendingBar = nil
  self.pendingFrame:Hide()

  if bar and bar.__puiInstantCast then
    self:Stop(bar, false)
  end
end

function InstantCastBar:ApplyVisualState(bar)
  CastBar.StopTimeText(bar)
  CastBar.ClearCastTarget(bar)
  bar.safeZone:Hide()
  bar.safeZoneBorder:Hide()
  bar.safeZoneText:Hide()
  bar.spark:Hide()
  bar.uninterrupt:Hide()
  bar.uninterruptLeft:Hide()
  bar.uninterruptRight:Hide()

  bar.__puiIsIdle = false
  bar.__puiCastbarEditMoverVisible = nil
  bar.bg:SetAlpha(1)
  bar:SetAlpha(1)
  bar:Show()
  bar.instantSpellName:SetShown(bar.__puiInstantShowSpellName)
  bar.icon:SetShown(bar.__puiInstantShowIcon)
  bar.instantOverlay:SetShown(bar.__puiInstantUseOverlay)
end

local function CB_ApplyInstantVisuals(bar, spellID)
  local spellName = bar.__puiInstantSpellNames[spellID]
  local spellTexture = bar.__puiInstantSpellTextures[spellID]

  if not spellName then
    spellName = C_Spell.GetSpellName(spellID)
    if not spellName then
      return false
    end

    spellTexture = C_Spell.GetSpellTexture(spellID)
    bar.__puiInstantSpellNames[spellID] = spellName
    bar.__puiInstantSpellTextures[spellID] = spellTexture
  end

  if not bar.__puiInstantCast then
    InstantCastBar:ApplyVisualState(bar)
  end

  bar.instantSpellName:SetText(spellName)
  bar.icon:SetTexture(spellTexture)

  return true
end

local function CB_ApplyInstantTimer(bar, duration)
  local element = bar.instantStatus
  element:SetTimerDuration(
    duration,
    Enum.StatusBarInterpolation.Immediate,
    bar.__puiInstantTimerDirection
  )
  element:Show()
end

local function CB_StartInstantCleanup(bar, cleanupDuration)
  bar.__puiInstantCast = true
  bar.__puiInstantCleanupGroup:Stop()
  bar.__puiInstantCleanupAnimation:SetDuration(cleanupDuration)
  bar.__puiInstantCleanupGroup:Play()
end

local function CB_PresentInstant(bar, spellID, duration, cleanupDuration)
  if not CB_ApplyInstantVisuals(bar, spellID) then
    return
  end

  CB_ApplyInstantTimer(bar, duration)
  CB_StartInstantCleanup(bar, cleanupDuration)
end

local function CB_ConsumePendingInstant(frame)
  frame:Hide()

  local bar = InstantCastBar.pendingBar
  local castGUID = InstantCastBar.pendingCastGUID
  local spellID = InstantCastBar.pendingSpellID

  InstantCastBar.pendingBar = nil
  InstantCastBar.pendingCastGUID = nil
  InstantCastBar.pendingSpellID = nil

  if InstantCastBar.enabled ~= true or not bar or not castGUID or not spellID then
    return
  end

  return bar, spellID
end

local function CB_OnPendingFrameUpdate(frame)
  local bar, spellID = CB_ConsumePendingInstant(frame)
  if not bar then
    return
  end

  local duration, cleanupDuration = CB_GetPublicGCDDuration()
  if not duration then
    duration = bar.__puiInstantFallbackDuration
    duration:SetTimeFromStart(GetTime(), CB_INSTANT_CLEANUP_DURATION)
    cleanupDuration = CB_INSTANT_CLEANUP_DURATION
  end

  CB_PresentInstant(bar, spellID, duration, cleanupDuration)
end

function InstantCastBar:SetEnabled(owner, enabled)
  if enabled == true then
    self.enabled = true
    return
  end

  self.enabled = nil
  self:StopActive(owner)
end

function InstantCastBar:HandleSucceeded(owner, castGUID, spellID, castBarID)
  if self.enabled ~= true
    or not castGUID
    or not spellID
    or self.sentCastGUID ~= castGUID
    or self.sentSpellID ~= spellID
  then
    return
  end

  self.sentCastGUID = nil
  self.sentSpellID = nil

  if castBarID ~= nil then
    return
  end

  self.pendingBar = owner.__puiPlayerCastBar
  self.pendingCastGUID = castGUID
  self.pendingSpellID = spellID
  self.pendingFrame:Show()
end

P = ns.Pleebug:DropIn(InstantCastBar, { name = "UnitFrames.CastBar.Instant" })

CB_ApplyInstantVisuals = P:Def("Instant.Visuals", CB_ApplyInstantVisuals)
CB_ApplyInstantTimer = P:Def("Instant.Timer", CB_ApplyInstantTimer)
CB_StartInstantCleanup = P:Def("Instant.Cleanup", CB_StartInstantCleanup)
CB_ConsumePendingInstant = P:Def("Instant.Pending", CB_ConsumePendingInstant)
CB_GetPublicGCDDuration = P:Def("Instant.GetPublicGCDDuration", CB_GetPublicGCDDuration)

InstantCastBar.pendingFrame = CreateFrame("Frame")
InstantCastBar.pendingFrame:SetScript("OnUpdate", CB_OnPendingFrameUpdate)
InstantCastBar.pendingFrame:Hide()
