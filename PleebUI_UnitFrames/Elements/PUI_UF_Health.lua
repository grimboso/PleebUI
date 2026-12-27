
-- File: PUI_UF_Health.lua
-- Purpose: Shared UnitFrames native oUF Health construction, colors, and prediction sub-widgets.


local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace


local UFHealth = {}
ns.UFHealth = UFHealth


local P = select(1, ns.Pleebug:DropIn(UFHealth, { name = "UnitFrames.Health" }))


local _G = _G
local CreateFrame = _G.CreateFrame
local RAID_CLASS_COLORS = _G.RAID_CLASS_COLORS
local C_ClassColor = _G.C_ClassColor
local issecretvalue = _G.issecretvalue
local UnitClass = _G.UnitClass
local UnitGetDetailedHealPrediction = _G.UnitGetDetailedHealPrediction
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

local MAX_HEALTH_EVENTS = {
  UNIT_MAXHEALTH = true,
  UNIT_MAX_HEALTH_MODIFIERS_CHANGED = true,
}

local queuedFrames = {}
local queuedCount = 0
local healthUpdateFrame = CreateFrame("Frame")
healthUpdateFrame:Hide()

local function DrawHealth(frame, unit)
  local healthBar = frame.Health
  healthBar.__puiHealthQueued = nil

  local values = healthBar.values
  UnitGetDetailedHealPrediction(unit, "player", values)

  local max = values:GetMaximumHealth()
  local cur = values:GetCurrentHealth()
  if not healthBar.__puiHealthMaxDrawn then
    healthBar.__puiHealthMaxDrawn = true
    healthBar:SetMinMaxValues(0, max)
    if healthBar.HealingAll then
      healthBar.HealingAll:SetMinMaxValues(0, max)
    end
    if healthBar.DamageAbsorb then
      healthBar.DamageAbsorb:SetMinMaxValues(0, max)
    end
    if healthBar.HealAbsorb then
      healthBar.HealAbsorb:SetMinMaxValues(0, max)
    end
  end

  if UnitIsConnected(unit) then
    healthBar:SetValue(cur, healthBar.smoothing)
  else
    healthBar:SetValue(max, healthBar.smoothing)
  end

  local healingAll = healthBar.HealingAll
  if healingAll then
    healingAll:SetValue((values:GetIncomingHeals()))
    -- healthBar.OverHealIndicator:SetAlphaFromBoolean(select(4, values:GetIncomingHeals()), 1, 0)
  end

  local damageAbsorb = healthBar.DamageAbsorb
  if damageAbsorb then
    damageAbsorb:SetValue((values:GetDamageAbsorbs()))
  end

  local healAbsorb = healthBar.HealAbsorb
  if healAbsorb then
    healAbsorb:SetValue((values:GetHealAbsorbs()))
    -- healthBar.OverHealAbsorbIndicator:SetAlphaFromBoolean(select(2, values:GetHealAbsorbs()), 1, 0)
  end

  if healthBar.PostUpdate then
    healthBar:PostUpdate(unit, cur, max)
  end
end

local function FlushHealthUpdates()
  healthUpdateFrame:Hide()

  local count = queuedCount
  queuedCount = 0
  for index = 1, count do
    local frame = queuedFrames[index]
    queuedFrames[index] = nil

    local healthBar = frame.Health
    if healthBar.__puiHealthQueued then
      if frame.__puiElementsPaused then
        healthBar.__puiHealthQueued = nil
      else
        DrawHealth(frame, frame.__unit)
      end
    end
  end
end

-- Several health events for one unit can arrive in the same frame, so the bar is drawn once after them.
-- Any other update can mean a different unit and is drawn at once.
local function UpdateHealth(frame, event, unit)
  if not unit or frame.__unit ~= unit then
    return
  end

  local healthBar = frame.Health
  if not HEALTH_VALUE_EVENTS[event] then
    healthBar.__puiHealthMaxDrawn = nil
    DrawHealth(frame, unit)
    return
  end

  if MAX_HEALTH_EVENTS[event] then
    healthBar.__puiHealthMaxDrawn = nil
  end
  if healthBar.__puiHealthQueued then
    return
  end

  healthBar.__puiHealthQueued = true
  queuedCount = queuedCount + 1
  queuedFrames[queuedCount] = frame
  healthUpdateFrame:Show()
end

DrawHealth = P:Def("DrawHealth", DrawHealth)
FlushHealthUpdates = P:Def("FlushHealthUpdates", FlushHealthUpdates)
healthUpdateFrame:SetScript("OnUpdate", FlushHealthUpdates)

-- Temporary maximum health changes can arrive without UNIT_MAXHEALTH.
local function UpdateModifiedMaxHealth(frame, event, unit)
  if frame:IsElementEnabled("Health") then
    UpdateHealth(frame, event, unit)
  end
end

local function EnableModifiedMaxHealth(frame)
  frame:RegisterEvent("UNIT_MAX_HEALTH_MODIFIERS_CHANGED", UpdateModifiedMaxHealth)
  return true
end

local function DisableModifiedMaxHealth(frame)
  frame:UnregisterEvent("UNIT_MAX_HEALTH_MODIFIERS_CHANGED", UpdateModifiedMaxHealth)
end

UpdateModifiedMaxHealth = P:Def("UpdateModifiedMaxHealth", UpdateModifiedMaxHealth)
oUF:AddElement("PUIModifiedMaxHealth", nil, EnableModifiedMaxHealth, DisableModifiedMaxHealth)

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

  -- Class data can arrive after the frame is shown.
  frame:RegisterEvent("UNIT_NAME_UPDATE", RefreshGroupHealthColor)
  return true
end

local function DisableGroupHealthColor(frame)
  frame:UnregisterEvent("UNIT_NAME_UPDATE", RefreshGroupHealthColor)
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
  local healthBar = frame.Health
  local useClassColor = frame.__puiUseClassColor
  if useClassColor == nil then
    useClassColor = true
  end

  local useReactionColor = colors.useReactionForNPC ~= false
  local useCustomHealthColor = useClassColor == false

  if useCustomHealthColor then
    local custom = cfg.colors and cfg.colors.healthBar or colors.healthBar
    local healthColor = frame.__puiCustomHealthColor

    if healthColor then
      healthColor:SetRGBA(custom[1], custom[2], custom[3], custom[4] or 1)
    else
      healthColor = oUF:CreateColor(custom[1], custom[2], custom[3], custom[4] or 1)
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

  local healthBar = CreateFrame("StatusBar", nil, frame, "PleebUI_UnitFrameBarTemplate")
  healthBar:SetMinMaxValues(0, 1)
  healthBar:SetValue(1)
  healthBar:SetClipsChildren(true)

  local healthBG = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
  healthBG:SetAllPoints(healthBar)
  healthBG:SetTexture("Interface\\Buttons\\WHITE8x8")
  frame.healthBG = healthBG
  frame.Health = healthBar

  healthBar.colorDisconnected = true
  healthBar.colorTapping = true
  healthBar.colorClass = true
  healthBar.colorSelection = true
  healthBar.colorReaction = true
  healthBar.colorHealth = nil
  healthBar.Override = UpdateHealth
  healthBar.UpdateColor = frame.__puiGroupKind and UpdateGroupHealthColor or nil
  UFHealPrediction.Construct(healthBar)
end

function UFHealth.ConfigureFrame(frame, unit, cfg, layout, colors)
  local healthBar = frame.Health
  local showHealth = cfg.hideHealth ~= true

  healthBar.PostUpdate = frame.isForced == true and UFHealth.PostUpdateHealth or nil
  healthBar.colorDisconnected = true
  healthBar.colorTapping = true

  frame.healthBG:SetShown(showHealth)

  local background = frame.__pui_bg
  healthBar:ClearAllPoints()
  healthBar:SetPoint("TOPLEFT", background, "TOPLEFT", layout.contentLeft, -layout.inset)
  healthBar:SetPoint("TOPRIGHT", background, "TOPRIGHT", -layout.contentRight, -layout.inset)
  healthBar:SetHeight(layout.healthHeight)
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
  local missing = cfg.colors and cfg.colors.healthMissing or colors.healthMissing
  frame.healthBG:SetVertexColor(missing[1], missing[2], missing[3], missing[4] or 1)
end






  P:SecDef("UFHealth.PostUpdateHealth", UFHealth, "PostUpdateHealth")
  EnsureFrameColors = P:Def("EnsureFrameColors", EnsureFrameColors)
  ConfigureHealthColors = P:Def("ConfigureHealthColors", ConfigureHealthColors)
  UFHealth.RefreshMissingColor = P:Def("UFHealth.RefreshMissingColor", UFHealth.RefreshMissingColor)
  UFHealth.RefreshColors = P:Def("UFHealth.RefreshColors", UFHealth.RefreshColors)
  UFHealth.Construct = P:Def("UFHealth.Construct", UFHealth.Construct)
  UFHealth.ConfigureFrame = P:Def("UFHealth.ConfigureFrame", UFHealth.ConfigureFrame)
