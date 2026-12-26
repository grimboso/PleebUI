
-- File: PUI_UF_CastBar_Player_Empower.lua
-- Purpose: Shared oUF empower pip handling for unit frame castbars.


local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace


local CastBar = ns.Modules.CastBar

local Module = {}
ns.PUICastBarEmpower = Module

local CreateFrame = CreateFrame
local next = next
local Round = ns.Pixel.Round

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

function Module:OnCreate(frame, holder, element, unit)
  holder.empowerPips = {}
  frame.empowerPips = holder.empowerPips
  element.Pips = holder.empowerPips

  holder.empowerHold = element:CreateTexture(nil, "ARTWORK", nil, 2)
  holder.empowerHold:Hide()
  frame.empowerHold = holder.empowerHold

  element.setupPips = true
end

function Module:OnBindElement(frame, element, unit)
  element.CreatePip = CB_OUF_EnsurePip
  element.UpdatePips = nil
  element.UpdatePipStep = CB_OUF_UpdatePipStep
  element.PostUpdatePip = CB_OUF_PostUpdatePip
  element.PostUpdatePips = CB_OUF_PostUpdatePips
  element.setupPips = true

  Module:ApplyConfig(frame, element, frame.__puiState.cfg)
end

function Module:ApplyConfig(bar, element, cfg)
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

function Module:UpdatePipColors(element)
  for stage, pip in next, element.Pips do
    CB_OUF_CastBarUpdatePip(element, pip, stage)
  end
end


local P = select(1, ns.Pleebug:DropIn(Module, { name = "UnitFrames.CastBar.Empower" }))


  CB_GetStageColor = P:Def("CB_GetStageColor", CB_GetStageColor)
  CB_ApplyHold = P:Def("CB_ApplyHold", CB_ApplyHold)
  CB_OUF_UpdatePips = P:Def("CB_OUF_UpdatePips", CB_OUF_UpdatePips)
  CB_OUF_CastBarUpdatePip = P:Def("CB_OUF_CastBarUpdatePip", CB_OUF_CastBarUpdatePip)
  CB_PipFadeOut = P:Def("CB_PipFadeOut", CB_PipFadeOut)
  CB_OUF_UpdatePipStep = P:Def("CB_OUF_UpdatePipStep", CB_OUF_UpdatePipStep)
  CB_OUF_PostUpdatePip = P:Def("CB_OUF_PostUpdatePip", CB_OUF_PostUpdatePip)
  CB_OUF_EnsurePip = P:Def("CB_OUF_EnsurePip", CB_OUF_EnsurePip)
  CB_OUF_PostUpdatePips = P:Def("CB_OUF_PostUpdatePips", CB_OUF_PostUpdatePips)
  Module.OnCreate = P:Def("Empower.OnCreate", Module.OnCreate)
  Module.OnBindElement = P:Def("Empower.OnBindElement", Module.OnBindElement)
  Module.ApplyConfig = P:Def("Empower.ApplyConfig", Module.ApplyConfig)
  Module.UpdatePipColors = P:Def("Empower.UpdatePipColors", Module.UpdatePipColors)
