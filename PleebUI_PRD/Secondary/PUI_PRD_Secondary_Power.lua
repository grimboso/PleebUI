local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local M = ns.Modules.PRD
local Secondary = ns.PRDSecondary
local P = ns.Pleebug:DropIn({}, { name = "PRD_Secondary_Power" })

local EMPTY_CHARGED_ALPHA = 0.5

local function UsesTargetComboPoints(bar)
  return ns.Client.IsForever and bar.definition.powerType == Enum.PowerType.ComboPoints
end

local function ShowsChargedPoints(bar)
  return bar.config.perSegment and bar.config.behavior.colorChargedPoints
end

-- Returns the exact value and the value for the text. Both are nil while the value is secret.
local function ReadPower(bar)
  if UsesTargetComboPoints(bar) then
    local points = GetComboPoints("player", "target")
    if issecretvalue(points) then
      return nil
    end
    return points, points
  end

  local powerType = bar.definition.powerType
  if bar.powerDivisor then
    local current = UnitPower("player", powerType, true) / bar.powerDivisor
    return current, math.floor(current + 0.0001)
  end
  local current = UnitPower("player", powerType)
  return current, current
end

-- One bit for each charged combo point.
local function ReadChargedPoints(bar)
  local mask = 0
  if ShowsChargedPoints(bar) then
    local points = GetUnitChargedPowerPoints("player")
    if not issecretvalue(points) and points then
      for index = 1, #points do
        local point = points[index]
        if not issecretvalue(point) then
          mask = bit.bor(mask, bit.lshift(1, point - 1))
        end
      end
    end
  end
  return mask
end

local function DrawPoints(bar, current, chargedMask, r, g, b, a)
  local config = bar.config
  local behavior = config.behavior
  local full = math.floor(current + 0.0001)

  for index = 1, bar.segmentCount do
    local segment = bar.segments[index]
    local value = index <= full and 1 or index == full + 1 and math.max(0, current - full) or 0
    local alpha = value > 0 and 1 or config.inactiveAlpha

    if bit.band(chargedMask, bit.lshift(1, index - 1)) ~= 0 then
      Secondary.SetBarColor(segment, unpack(behavior.chargedColor))
      if value == 0 then
        value, alpha = 1, EMPTY_CHARGED_ALPHA
      end
    elseif behavior.darkenPartial and value > 0 and value < 1 then
      local partialR, partialG, partialB = Secondary.ShadePartial(r, g, b)
      Secondary.SetBarColor(segment, partialR, partialG, partialB, a)
    else
      Secondary.SetBarColor(segment, r, g, b, a)
    end
    Secondary.SetSegmentValue(segment, value)
    Secondary.SetSegmentAlpha(segment, alpha)
  end
end

local function BuildPower(bar)
  if bar.config.perSegment then
    Secondary.BuildSegments(bar, bar.maximum)
  else
    Secondary.BuildStatus(bar, bar.maximum, bar.maximum)
  end
end

local function UpdatePower(bar)
  local current, displayCurrent = ReadPower(bar)
  local chargedMask = ReadChargedPoints(bar)
  local value = current or 0
  if bar.drawnValue == value and bar.drawnCharged == chargedMask and bar.drawnKnown == (current ~= nil) then
    return
  end
  bar.drawnValue = value
  bar.drawnCharged = chargedMask
  bar.drawnKnown = current ~= nil

  local config = bar.config
  local r, g, b, a = Secondary.ResolveResourceCueColor(config, current, bar.r, bar.g, bar.b, bar.a)
  Secondary.UpdateResourceThresholdCue(bar.host, config, current)
  if bar.segmentCount > 0 then
    DrawPoints(bar, value, chargedMask, r, g, b, a)
  else
    bar.status:SetValue(value)
    Secondary.SetBarColor(bar.status, r, g, b, a)
  end
  Secondary.SetText(bar, current and Secondary.FormatResourceText(config, current, bar.maximum, displayCurrent))
end

local function OnPowerEvent(bar, event, _, powerToken)
  if (event == "UNIT_POWER_UPDATE" or event == "UNIT_MAXPOWER") and powerToken ~= bar.definition.token then
    return
  end

  if event == "UNIT_MAXPOWER" or event == "ADDON_RESTRICTION_STATE_CHANGED" then
    local maximum = UnitPowerMax("player", bar.definition.powerType)
    if not issecretvalue(maximum) and maximum ~= bar.maximum then
      M._puiSecondaryDefinitionDirty = true
      M:RebuildSecondary()
      return
    end
  end
  UpdatePower(bar)
end

local function BuildSecretPower(bar)
  Secondary.BuildStatus(bar, 1, nil)
end

local function UpdateSecretPower(bar)
  local powerType = bar.definition.powerType
  local status = bar.status
  status:SetMinMaxValues(0, UnitPowerMax("player", powerType))
  status:SetValue(UnitPower("player", powerType))
  Secondary.SetBarColor(status, bar.r, bar.g, bar.b, bar.a)
  Secondary.SetText(bar, nil)
end

local function OnSecretPowerEvent(bar, _, _, powerToken)
  if powerToken == bar.definition.token then
    UpdateSecretPower(bar)
  end
end

local POWER_EVENTS = {
  UNIT_POWER_UPDATE = "player",
  UNIT_MAXPOWER = "player",
}
local CHARGED_POWER_EVENTS = {
  UNIT_POWER_UPDATE = "player",
  UNIT_MAXPOWER = "player",
  UNIT_POWER_POINT_CHARGE = "player",
}
local FOREVER_COMBO_EVENTS = {
  UNIT_POWER_UPDATE = "player",
  UNIT_MAXPOWER = "player",
  PLAYER_TARGET_CHANGED = true,
  COMBO_TARGET_CHANGED = true,
  ADDON_RESTRICTION_STATE_CHANGED = true,
}

local function GetEvents(bar)
  if UsesTargetComboPoints(bar) then
    return FOREVER_COMBO_EVENTS
  end
  return ShowsChargedPoints(bar) and CHARGED_POWER_EVENTS or POWER_EVENTS
end

ReadPower = P:Def("Power.Read", ReadPower)
DrawPoints = P:Def("Power.DrawPoints", DrawPoints)
UpdatePower = P:Def("Power.Update", UpdatePower)
UpdateSecretPower = P:Def("PowerSecret.Update", UpdateSecretPower)

Secondary:RegisterAdapter("POWER", {
  GetEvents = GetEvents,
  Build = P:Def("Power.Build", BuildPower),
  OnEvent = P:Def("Power.OnEvent", OnPowerEvent),
  Update = UpdatePower,
})

Secondary:RegisterAdapter("POWER_SECRET", {
  events = POWER_EVENTS,
  Build = P:Def("PowerSecret.Build", BuildSecretPower),
  OnEvent = P:Def("PowerSecret.OnEvent", OnSecretPowerEvent),
  Update = UpdateSecretPower,
})
