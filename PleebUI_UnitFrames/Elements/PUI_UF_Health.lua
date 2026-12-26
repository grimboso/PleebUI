
-- File: PUI_UF_Health.lua
-- Purpose: Shared UnitFrames native oUF Health construction, colors, and prediction sub-widgets.


local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace


ns.UFHealth = ns.UFHealth or {}
local UFHealth = ns.UFHealth


local P = select(1, ns.Pleebug:DropIn(UFHealth, { name = "UnitFrames.Health" }))


local _G = _G
local CreateFrame = _G.CreateFrame
local RAID_CLASS_COLORS = _G.RAID_CLASS_COLORS
local C_ClassColor = _G.C_ClassColor
local issecretvalue = _G.issecretvalue
local UnitClass = _G.UnitClass
local UnitInPartyIsAI = _G.UnitInPartyIsAI
local UnitIsConnected = _G.UnitIsConnected
local UnitIsPlayer = _G.UnitIsPlayer
local UnitIsTapDenied = _G.UnitIsTapDenied
local UnitPlayerControlled = _G.UnitPlayerControlled
local UnitReaction = _G.UnitReaction
local UnitSelectionType = _G.UnitSelectionType
local setmetatable = _G.setmetatable
local oUF = ns.oUF
local UFHealPrediction = ns.UFHealPrediction

local FrameColorsMeta = {
  __index = oUF.colors,
}

local HEALTH_VALUE_EVENTS = {
  UNIT_HEALTH = true,
  UNIT_MAXHEALTH = true,
  UNIT_HEAL_PREDICTION = true,
  UNIT_ABSORB_AMOUNT_CHANGED = true,
  UNIT_HEAL_ABSORB_AMOUNT_CHANGED = true,
  UNIT_MAX_HEALTH_MODIFIERS_CHANGED = true,
}

local function UpdateGroupHealthColor(frame, event, unit)
  if HEALTH_VALUE_EVENTS[event] or not unit or frame.__unit ~= unit then
    return
  end

  local healthBar = frame.Health
  local colors = frame.colors
  local color
  if not UnitIsConnected(unit) then
    color = colors.disconnected
  elseif not UnitPlayerControlled(unit) and UnitIsTapDenied(unit) then
    color = colors.tapped
  elseif healthBar.colorClass and (UnitIsPlayer(unit) or UnitInPartyIsAI(unit)) then
    local _, class = UnitClass(unit)
    if issecretvalue(class) then
      color = C_ClassColor.GetClassColor(class)
    elseif class then
      color = colors.class[class]
    end
  elseif healthBar.colorHealth then
    color = colors.health
  else
    if healthBar.colorSelection then
      color = colors.selection[UnitSelectionType(unit, true)]
    end
    if not color and healthBar.colorReaction then
      local reaction = UnitReaction(unit, "player")
      color = reaction and colors.reaction[reaction]
    end
  end

  if color then
    healthBar:SetStatusBarColor(color:GetRGB())
  end
end

local function RefreshGroupHealthColor(frame, event)
  UpdateGroupHealthColor(frame, event, frame.__unit)
end

local function EnableGroupHealthColor(frame)
  if not frame.__puiGroupKind then return end

  -- Class data can arrive after the frame is shown, and a slot can change players without a readable GUID.
  frame:RegisterEvent("UNIT_NAME_UPDATE", RefreshGroupHealthColor)
  frame:RegisterEvent("GROUP_ROSTER_UPDATE", RefreshGroupHealthColor, true)
  return true
end

local function DisableGroupHealthColor(frame)
  frame:UnregisterEvent("UNIT_NAME_UPDATE", RefreshGroupHealthColor)
  frame:UnregisterEvent("GROUP_ROSTER_UPDATE", RefreshGroupHealthColor)
end

UpdateGroupHealthColor = P:Def("UpdateGroupHealthColor", UpdateGroupHealthColor)
RefreshGroupHealthColor = P:Def("RefreshGroupHealthColor", RefreshGroupHealthColor)
EnableGroupHealthColor = P:Def("EnableGroupHealthColor", EnableGroupHealthColor)
DisableGroupHealthColor = P:Def("DisableGroupHealthColor", DisableGroupHealthColor)
oUF:AddElement("PUIGroupHealthColor", nil, EnableGroupHealthColor, DisableGroupHealthColor)

function UFHealth.PostUpdateHealth(element, unit, cur, max)
  local owner = element.__owner

  if owner.isForced ~= true then
    return
  end

  cur = owner.__puiPreviewHealth or 72
  max = owner.__puiPreviewHealthMax or 100
  element:SetMinMaxValues(0, max)
  element:SetValue(cur)
end


local function EnsureFrameColors(frame)
  local frameColors = frame.__puiFrameColors
  if frameColors then
    return frameColors
  end

  frameColors = setmetatable({
    class = RAID_CLASS_COLORS,
  }, FrameColorsMeta)
  frame.__puiFrameColors = frameColors
  frame.colors = frameColors
  return frameColors
end

local function ConfigureHealthColors(frame, cfg, colors, forceUpdate)
  local healthBar = frame and frame.Health
  if not healthBar then
    return
  end

  local useClassColor = frame.__puiUseClassColor
  if useClassColor == nil then
    useClassColor = true
  end

  local useReactionColor = not colors or colors.useReactionForNPC ~= false
  local useCustomHealthColor = useClassColor == false

  if useCustomHealthColor then
    local custom = (cfg and cfg.colors and cfg.colors.healthBar)
      or (colors and colors.healthBar)
      or { 0.35, 0.35, 0.35, 1 }
    local healthColor = frame.__puiCustomHealthColor

    if healthColor then
      healthColor:SetRGBA(
        custom[1] or 0.35,
        custom[2] or 0.35,
        custom[3] or 0.35,
        custom[4] or 1
      )
    else
      healthColor = oUF:CreateColor(
        custom[1] or 0.35,
        custom[2] or 0.35,
        custom[3] or 0.35,
        custom[4] or 1
      )
      frame.__puiCustomHealthColor = healthColor
    end

    EnsureFrameColors(frame).health = healthColor
  elseif frame.__puiFrameColors then
    frame.__puiFrameColors.health = nil
  end

  healthBar.colorClass = not useCustomHealthColor
  local useReactionColors = not useCustomHealthColor and useReactionColor

  local active = frame.__puiUF_oUFInitialized == true
    and frame:IsElementEnabled("Health")
    and not frame:IsElementPaused("Health")
  if active then
    healthBar:SetColorSelection(useReactionColors)
    healthBar:SetColorReaction(useReactionColors)
  else
    healthBar.colorSelection = useReactionColors
    healthBar.colorReaction = useReactionColors
  end

  healthBar.colorHealth = useCustomHealthColor

  UFHealth.RefreshMissingColor(frame, cfg, colors)

  if forceUpdate and active then
    healthBar:ForceUpdate()
  end
end

function UFHealth.RefreshColors(frame, cfg, colors)
  ConfigureHealthColors(frame, cfg, colors, true)
end


function UFHealth.Construct(frame)
  EnsureFrameColors(frame)

  local healthBar = frame.Health
  if not healthBar then
    healthBar = CreateFrame("StatusBar", nil, frame, "PleebUI_UnitFrameBarTemplate")
    healthBar:SetMinMaxValues(0, 1)
    healthBar:SetValue(1)
  end

  healthBar:SetClipsChildren(true)

  if not frame.healthBG then
    local healthBG = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    healthBG:SetAllPoints(healthBar)
    healthBG:SetTexture("Interface\\Buttons\\WHITE8x8")
    frame.healthBG = healthBG
  end

  frame.Health = healthBar

  healthBar.PostUpdate = nil
  healthBar.colorDisconnected = true
  healthBar.colorTapping = true
  healthBar.colorClass = true
  healthBar.colorSelection = true
  healthBar.colorReaction = true
  healthBar.colorHealth = nil
  healthBar.UpdateColor = frame.__puiGroupKind and UpdateGroupHealthColor or nil
  UFHealPrediction.Construct(healthBar)
end

function UFHealth.ConfigureFrame(frame, unit, cfg, layout, colors)
  local healthBar = frame.Health
  local showHealth = not cfg or cfg.hideHealth ~= true

  healthBar.PostUpdate = frame.isForced == true and UFHealth.PostUpdateHealth or nil
  healthBar.colorDisconnected = true
  healthBar.colorTapping = true

  local contentLeft = layout.contentLeft or layout.inset or 0
  local contentRight = layout.contentRight or layout.inset or 0

  frame.healthBG:SetShown(showHealth)

  local background = frame.__pui_bg
  healthBar:ClearAllPoints()
  healthBar:SetPoint("TOPLEFT", background, "TOPLEFT", contentLeft, -(layout.inset or 0))
  healthBar:SetPoint("TOPRIGHT", background, "TOPRIGHT", -contentRight, -(layout.inset or 0))
  healthBar:SetHeight(layout.healthHeight or 1)
  healthBar:SetClipsChildren(true)
  healthBar:SetShown(showHealth)

  local healthTexture = ns.UFStyle.ResolveStatusbarTexture("health", unit, cfg)
  if frame.__puiUF_healthTexPath ~= healthTexture or not healthBar:GetStatusBarTexture() then
    frame.__puiUF_healthTexPath = healthTexture
    healthBar:SetStatusBarTexture(healthTexture)
  end

  local initialized = frame.__puiUF_oUFInitialized == true
  if initialized and not showHealth then
    frame:DisableElement("Health")
  end

  ConfigureHealthColors(frame, cfg, colors, false)

  if initialized and showHealth and not frame.__puiElementsPaused then
    if not frame:IsElementEnabled("Health") then
      frame:EnableElement("Health")
    end

    if not frame:IsElementPaused("Health") then
      healthBar:ForceUpdate()
    end
  end

  return healthBar
end

function UFHealth.RefreshMissingColor(frame, cfg, colors)
  if not frame or not frame.healthBG then
    return
  end

  local missing = (cfg and cfg.colors and cfg.colors.healthMissing)
    or (colors and colors.healthMissing)
    or { 1, 1, 1, 1 }
  frame.healthBG:SetVertexColor(missing[1], missing[2], missing[3], missing[4] or 1)
end






  P:SecDef("UFHealth.PostUpdateHealth", UFHealth, "PostUpdateHealth")
  EnsureFrameColors = P:Def("EnsureFrameColors", EnsureFrameColors)
  ConfigureHealthColors = P:Def("ConfigureHealthColors", ConfigureHealthColors)
  UFHealth.RefreshMissingColor = P:Def("UFHealth.RefreshMissingColor", UFHealth.RefreshMissingColor)
  UFHealth.RefreshColors = P:Def("UFHealth.RefreshColors", UFHealth.RefreshColors)
  UFHealth.Construct = P:Def("UFHealth.Construct", UFHealth.Construct)
  UFHealth.ConfigureFrame = P:Def("UFHealth.ConfigureFrame", UFHealth.ConfigureFrame)
