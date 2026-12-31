local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local UFHealPrediction = {}
ns.UFHealPrediction = UFHealPrediction
local P = select(1, ns.Pleebug:DropIn(UFHealPrediction, { name = "UnitFrames.HealPrediction" }))

local _G = _G
local CreateFrame = _G.CreateFrame
local Enum = _G.Enum
-- local Round = ns.Pixel.Round
local LSM = ns.LSM

local STRIPES_TEXTURE = LSM:Fetch("statusbar", "PUI Stripes")
local THIN_STRIPES_TEXTURE = LSM:Fetch("statusbar", "PUI Thin Stripes")

local DAMAGE_ABSORB_CLAMP_MODE = Enum.UnitDamageAbsorbClampMode.MaximumHealth
local HEAL_ABSORB_CLAMP_MODE = Enum.UnitHealAbsorbClampMode.CurrentHealth
local INCOMING_HEAL_CLAMP_MODE = Enum.UnitIncomingHealClampMode.MissingHealth
local HEAL_ABSORB_MODE = Enum.UnitHealAbsorbMode.Total
local INCOMING_HEAL_OVERFLOW = 1.05

local function CreatePredictionBar(parent)
  local bar = CreateFrame("StatusBar", nil, parent)
  bar:SetMinMaxValues(0, 1)
  bar:SetValue(0)
  bar:Hide()
  return bar
end

-- Overflow strips for incoming heals and heal absorbs are off. They are anchored outside the clipped health bar,
-- so they need anchors inside it before the commented lines here and in DrawHealth are enabled again.
-- local function CreatePredictionTexture(parent, texturePath)
--   local texture = parent:CreateTexture(nil, "OVERLAY")
--   texture:SetTexture(texturePath)
--   texture:SetBlendMode("ADD")
--   texture:SetAlpha(0)
--   texture:Hide()
--   return texture
-- end

function UFHealPrediction.ConfigurePredictionTexture(bar, texture)
  bar:SetStatusBarTexture(texture)

  local statusTexture = bar:GetStatusBarTexture()
  local tiled = texture == STRIPES_TEXTURE or texture == THIN_STRIPES_TEXTURE

  statusTexture:SetHorizTile(tiled)
  statusTexture:SetVertTile(tiled)
end

local function ConfigurePredictionBar(bar, texture, frameLevel, orientation, reverseFill, frameStrata)
  bar:SetFrameStrata(frameStrata)
  bar:SetFrameLevel(frameLevel)
  bar:SetOrientation(orientation)
  bar:SetReverseFill(reverseFill)
  UFHealPrediction.ConfigurePredictionTexture(bar, texture)
end

local function AnchorPredictionBar(bar, healthBar, relativeTexture, orientation, point, relativePoint)
  bar:ClearAllPoints()

  if orientation == "VERTICAL" then
    bar:SetPoint("LEFT", healthBar, "LEFT", 0, 0)
    bar:SetPoint("RIGHT", healthBar, "RIGHT", 0, 0)
  else
    bar:SetPoint("TOP", healthBar, "TOP", 0, 0)
    bar:SetPoint("BOTTOM", healthBar, "BOTTOM", 0, 0)
  end

  bar:SetPoint(point, relativeTexture, relativePoint, 0, 0)
end

-- local function AnchorOverflowIndicator(indicator, healthBar, orientation, point, relativePoint)
--   indicator:ClearAllPoints()
--
--   if orientation == "VERTICAL" then
--     indicator:SetPoint("LEFT", healthBar, "LEFT", 0, 0)
--     indicator:SetPoint("RIGHT", healthBar, "RIGHT", 0, 0)
--     indicator:SetPoint(point, healthBar, relativePoint, 0, 0)
--     indicator:SetHeight(Round(8))
--   else
--     indicator:SetPoint("TOP", healthBar, "TOP", 0, 0)
--     indicator:SetPoint("BOTTOM", healthBar, "BOTTOM", 0, 0)
--     indicator:SetPoint(point, healthBar, relativePoint, 0, 0)
--     indicator:SetWidth(Round(8))
--   end
-- end

local function HidePredictionWidgets(widgets)
  widgets.healingAll:Hide()
  widgets.damageAbsorb:Hide()
  widgets.healAbsorb:Hide()
  -- widgets.overHealIndicator:Hide()
  -- widgets.overHealAbsorbIndicator:Hide()
end

-- The shared setting turns a bar off everywhere. Each frame type can also turn it off for itself.
function UFHealPrediction.GetEnabledBars(config)
  local settings = ns.UnitFrames.db.profile.healthPrediction
  return settings.incomingHeals ~= false and config.showIncomingHeals ~= false,
    settings.damageAbsorbs ~= false and config.showDamageAbsorbs ~= false,
    settings.healAbsorbs ~= false and config.showHealAbsorbs ~= false
end

local function GetPredictionFlags(frame)
  if frame.config.hideHealth == true then
    return false, false, false
  end
  return UFHealPrediction.GetEnabledBars(frame.config)
end

local function ApplyNativePredictionWidgets(frame)
  local healthBar = frame.Health
  local widgets = healthBar.__puiPredictionWidgets
  local incomingHeals, damageAbsorbs, healAbsorbs = GetPredictionFlags(frame)
  local selectionChanged = (healthBar.HealingAll == widgets.healingAll) ~= incomingHeals
    or (healthBar.DamageAbsorb == widgets.damageAbsorb) ~= damageAbsorbs
    or (healthBar.HealAbsorb == widgets.healAbsorb) ~= healAbsorbs
  local initialized = frame.__puiUF_oUFInitialized == true
  local enabled = initialized and frame:IsElementEnabled("Health") == true
  local paused = enabled and frame:IsElementPaused("Health") == true
  local rebind = selectionChanged and enabled and not paused
  if rebind then
    frame:DisableElement("Health")
  end
  healthBar.HealingAll = incomingHeals and widgets.healingAll or nil
  -- healthBar.OverHealIndicator = incomingHeals and widgets.overHealIndicator or nil
  healthBar.DamageAbsorb = damageAbsorbs and widgets.damageAbsorb or nil
  healthBar.HealAbsorb = healAbsorbs and widgets.healAbsorb or nil
  -- healthBar.OverHealAbsorbIndicator = healAbsorbs and widgets.overHealAbsorbIndicator or nil
  if not incomingHeals then
    widgets.healingAll:Hide()
    -- widgets.overHealIndicator:Hide()
  end
  if not damageAbsorbs then
    widgets.damageAbsorb:Hide()
  end
  if not healAbsorbs then
    widgets.healAbsorb:Hide()
    -- widgets.overHealAbsorbIndicator:Hide()
  end
  if rebind then
    frame:EnableElement("Health")
  end
  return incomingHeals, damageAbsorbs, healAbsorbs, rebind
end

function UFHealPrediction.Construct(healthBar)
  healthBar.__puiPredictionWidgets = {
    healingAll = CreatePredictionBar(healthBar),
    damageAbsorb = CreatePredictionBar(healthBar),
    healAbsorb = CreatePredictionBar(healthBar),
    -- overHealIndicator = CreatePredictionTexture(healthBar, [[Interface\RaidFrame\Shield-Overshield]]),
    -- overHealAbsorbIndicator = CreatePredictionTexture(healthBar, [[Interface\RaidFrame\Absorb-Overabsorb]]),
  }
  healthBar.damageAbsorbClampMode = DAMAGE_ABSORB_CLAMP_MODE
  healthBar.healAbsorbClampMode = HEAL_ABSORB_CLAMP_MODE
  healthBar.healAbsorbMode = HEAL_ABSORB_MODE
  healthBar.incomingHealClampMode = INCOMING_HEAL_CLAMP_MODE
  healthBar.incomingHealOverflow = INCOMING_HEAL_OVERFLOW
  ApplyNativePredictionWidgets(healthBar:GetParent())
end

function UFHealPrediction.Configure(frame, predictionTexture)
  local healthBar = frame.Health
  local widgets = healthBar.__puiPredictionWidgets
  local profile = ns.UnitFrames.db.profile
  local incomingHeals, damageAbsorbs, healAbsorbs, rebound = ApplyNativePredictionWidgets(frame)
  if not incomingHeals and not damageAbsorbs and not healAbsorbs then
    HidePredictionWidgets(widgets)
    if rebound then
      healthBar:ForceUpdate()
    end
    return
  end
  local incomingHealColor = profile.colors.healthIncomingPlayer
  local absorbColor = profile.colors.healthAbsorb
  local healAbsorbColor = profile.colors.healthHealAbsorb
  local orientation = healthBar:GetOrientation()
  local reverseFill = healthBar:GetReverseFill()
  local baseLevel = healthBar:GetFrameLevel()
  local frameStrata = healthBar:GetFrameStrata()
  local healthTexture = healthBar:GetStatusBarTexture()
  local point
  local relativePoint
  local backfillPoint
  if orientation == "VERTICAL" then
    point = reverseFill and "TOP" or "BOTTOM"
    relativePoint = reverseFill and "BOTTOM" or "TOP"
    backfillPoint = reverseFill and "BOTTOM" or "TOP"
  else
    point = reverseFill and "RIGHT" or "LEFT"
    relativePoint = reverseFill and "LEFT" or "RIGHT"
    backfillPoint = reverseFill and "LEFT" or "RIGHT"
  end
  if incomingHeals then
    ConfigurePredictionBar(widgets.healingAll, predictionTexture, baseLevel + 1, orientation, reverseFill, frameStrata)
    widgets.healingAll:SetStatusBarColor(incomingHealColor[1], incomingHealColor[2], incomingHealColor[3], incomingHealColor[4])
    AnchorPredictionBar(widgets.healingAll, healthBar, healthTexture, orientation, point, relativePoint)
    -- AnchorOverflowIndicator(widgets.overHealIndicator, healthBar, orientation, point, relativePoint)
  end
  if damageAbsorbs then
    ConfigurePredictionBar(widgets.damageAbsorb, predictionTexture, baseLevel + 3, orientation, not reverseFill, frameStrata)
    widgets.damageAbsorb:SetStatusBarColor(absorbColor[1], absorbColor[2], absorbColor[3], absorbColor[4])
    AnchorPredictionBar(widgets.damageAbsorb, healthBar, healthTexture, orientation, backfillPoint, backfillPoint)
  end
  if healAbsorbs then
    ConfigurePredictionBar(widgets.healAbsorb, predictionTexture, baseLevel + 4, orientation, not reverseFill, frameStrata)
    widgets.healAbsorb:SetStatusBarColor(healAbsorbColor[1], healAbsorbColor[2], healAbsorbColor[3], healAbsorbColor[4])
    AnchorPredictionBar(widgets.healAbsorb, healthBar, healthTexture, orientation, backfillPoint, backfillPoint)
    -- AnchorOverflowIndicator(widgets.overHealAbsorbIndicator, healthBar, orientation, relativePoint, point)
  end
  if rebound then
    healthBar:ForceUpdate()
  end
end

CreatePredictionBar = P:Def("CreatePredictionBar", CreatePredictionBar)
-- CreatePredictionTexture = P:Def("CreatePredictionTexture", CreatePredictionTexture)
UFHealPrediction.ConfigurePredictionTexture = P:Def(
  "UFHealPrediction.ConfigurePredictionTexture",
  UFHealPrediction.ConfigurePredictionTexture
)
ConfigurePredictionBar = P:Def("ConfigurePredictionBar", ConfigurePredictionBar)
AnchorPredictionBar = P:Def("AnchorPredictionBar", AnchorPredictionBar)
-- AnchorOverflowIndicator = P:Def("AnchorOverflowIndicator", AnchorOverflowIndicator)
HidePredictionWidgets = P:Def("HidePredictionWidgets", HidePredictionWidgets)
UFHealPrediction.GetEnabledBars = P:Def("UFHealPrediction.GetEnabledBars", UFHealPrediction.GetEnabledBars)
GetPredictionFlags = P:Def("GetPredictionFlags", GetPredictionFlags)
ApplyNativePredictionWidgets = P:Def("ApplyNativePredictionWidgets", ApplyNativePredictionWidgets)
UFHealPrediction.Construct = P:Def("UFHealPrediction.Construct", UFHealPrediction.Construct)
UFHealPrediction.Configure = P:Def("UFHealPrediction.Configure", UFHealPrediction.Configure)

-- Shared UnitFrames native oUF Health construction, colors, and prediction sub-widgets.

local UFHealth = {}
ns.UFHealth = UFHealth

P = ns.Pleebug:DropIn(UFHealth, { name = "UnitFrames.Health" })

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

-- Shared UnitFrames native oUF Power widget construction and configuration.

local Power = {}
ns.UFPower = Power
P = ns.Pleebug:DropIn(Power, { name = "UnitFrames.Power" })

function Power.PostUpdatePower(element, unit, cur, min, max)
  local owner = element.__owner

  if owner.isForced == true then
    cur = owner.__puiPreviewPower or 62
    min = owner.__puiPreviewPowerMin or 0
    max = owner.__puiPreviewPowerMax or 100
    element:SetMinMaxValues(min, max)
    element:SetValue(cur)

    element.cur = cur
    element.min = min
    element.max = max
  elseif element.frequentUpdates then
    local text = owner.PowerText
    if text.UpdateTag and text:IsVisible() then
      text:UpdateTag()
    end
  end
end

local function ConstructPowerPrediction(power, unit)
  if unit ~= "player" or power.CostPrediction then
    return
  end

  local costPrediction = CreateFrame("StatusBar", nil, power)
  costPrediction:SetReverseFill(true)
  costPrediction:Hide()
  power.CostPrediction = costPrediction
end

local function ConfigurePowerPrediction(power, unit, cfg)
  if unit ~= "player" then
    if power.CostPrediction then
      power.CostPrediction:Hide()
    end
    return
  end

  ConstructPowerPrediction(power, unit)

  local costPrediction = power.CostPrediction

  costPrediction:SetReverseFill(true)
  costPrediction:ClearAllPoints()
  costPrediction:SetPoint("TOP")
  costPrediction:SetPoint("BOTTOM")
  costPrediction:SetPoint("RIGHT", power:GetStatusBarTexture(), "RIGHT")
  costPrediction:SetStatusBarTexture(ns.UFStyle.ResolveStatusbarTexture("power", unit, cfg))
  costPrediction:SetStatusBarColor(1, 1, 1, 0.35)
end

function Power.Construct(frame, unit)
  local powerBar = CreateFrame("StatusBar", "$parent_PowerBar", frame, "PleebUI_UnitFrameBarTemplate")
  powerBar:SetMinMaxValues(0, 1)
  powerBar:SetValue(1)
  frame.Power = powerBar

  powerBar.colorPower = true
  powerBar.colorDisconnected = false
  powerBar.colorTapping = false
  powerBar.displayAltPower = false
  powerBar.frequentUpdates = ns.Client.IsForever and unit == "player"
    and not frame.__puiGroupKind and not frame.__puiPresentationFrame

  local powerBG = powerBar:CreateTexture(nil, "BORDER")
  powerBG:SetAllPoints(powerBar)
  powerBG:SetTexture("Interface\\Buttons\\WHITE8x8")
  powerBar.bg = powerBG

  ConstructPowerPrediction(powerBar, unit)
end

function Power.RefreshColors(frame, cfg, colors)
  local missing = cfg.colors and cfg.colors.powerMissing or colors.powerMissing
  frame.Power.bg:SetVertexColor(missing[1], missing[2], missing[3], missing[4] or 1)
end

function Power.ConfigureFrame(frame, unit, cfg, layout, colors, opts)
  local powerBar = frame.Power

  powerBar.PostUpdate = (frame.isForced == true or powerBar.frequentUpdates) and Power.PostUpdatePower or nil
  powerBar.displayAltPower = cfg.displayAltPower == true

  local usePower = cfg.showPower ~= false and opts.forceNoPower ~= true and layout.powerHeight > 0

  if not usePower then
    if frame:IsElementEnabled("Power") then
      frame:DisableElement("Power")
    end

    powerBar.bg:Hide()
    powerBar:Hide()
    return nil
  end

  if not frame:IsElementEnabled("Power") then
    frame:EnableElement("Power")
  end

  if powerBar.CostPrediction then
    powerBar.CostPrediction:ClearAllPoints()
  end

  local healthBar = frame.Health
  local offsetY = -layout.gap
  powerBar:ClearAllPoints()
  powerBar:SetPoint("TOPLEFT", healthBar, "BOTTOMLEFT", 0, offsetY)
  powerBar:SetPoint("TOPRIGHT", healthBar, "BOTTOMRIGHT", 0, offsetY)
  powerBar:SetHeight(layout.powerHeight)

  powerBar:SetStatusBarTexture(ns.UFStyle.ResolveStatusbarTexture("power", unit, cfg))
  ConfigurePowerPrediction(powerBar, unit, cfg)

  powerBar.bg:ClearAllPoints()
  powerBar.bg:SetAllPoints(powerBar)

  Power.RefreshColors(frame, cfg, colors)
  powerBar.bg:Show()

  powerBar:Show()

  return powerBar
end

  P:SecDef("Power.PostUpdatePower", Power, "PostUpdatePower")
  ConstructPowerPrediction = P:Def("ConstructPowerPrediction", ConstructPowerPrediction)
  ConfigurePowerPrediction = P:Def("ConfigurePowerPrediction", ConfigurePowerPrediction)
  Power.RefreshColors = P:Def("Power.RefreshColors", Power.RefreshColors)
  Power.Construct = P:Def("Power.Construct", Power.Construct)
  Power.ConfigureFrame = P:Def("Power.ConfigureFrame", Power.ConfigureFrame)
