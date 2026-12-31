local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local M = ns.Modules.PRD
local Secondary = ns.PRDSecondary
local P = ns.Pleebug:DropIn({}, { name = "PRD_Secondary_Resources" })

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

local function BuildSpellCount(bar)
  Secondary.BuildStatus(bar, bar.maximum, bar.maximum)
end

local function UpdateSpellCount(bar)
  local status = bar.status
  local spellID = bar.definition.castCountSpellID
  local count = C_Spell.GetSpellCastCount(spellID)
  local isSecret = issecretvalue(count)

  Secondary.SetText(bar, nil)
  Secondary.SetBarColor(status, bar.r, bar.g, bar.b, bar.a)
  if ns.Client.IsRetail122 then
    -- A secret count cannot fill the bar there, but Blizzard still gives a text for it.
    status:SetShown(not isSecret)
    if isSecret then
      if bar.config.text.showNumber then
        bar.textValue = false
        bar.text:SetText(C_Spell.GetSpellDisplayCount(spellID))
        bar.text:Show()
      end
      return
    end
  end
  status:SetValue(count)
end

local function OnSpellCountEvent(bar, event, spellID, baseSpellID)
  if event == "SPELL_UPDATE_USES" then
    local trackedSpellID = bar.definition.castCountSpellID
    if issecretvalue(spellID) or issecretvalue(baseSpellID) then
      if not ns.Client.IsRetail122 then
        return
      end
    elseif spellID ~= trackedSpellID and baseSpellID ~= trackedSpellID then
      return
    end
  end
  UpdateSpellCount(bar)
end

UpdateSpellCount = P:Def("SpellCount.Update", UpdateSpellCount)

Secondary:RegisterAdapter("SPELL_COUNT", {
  events = {
    SPELL_UPDATE_USES = true,
    ADDON_RESTRICTION_STATE_CHANGED = ns.Client.IsRetail122 or nil,
  },
  Build = P:Def("SpellCount.Build", BuildSpellCount),
  OnEvent = P:Def("SpellCount.OnEvent", OnSpellCountEvent),
  Update = UpdateSpellCount,
})

-- Stagger drains without an event of its own.
local POLL_INTERVAL = 0.3
local PURIFYING_BREW = 119582
local pollBar

local function BuildStagger(bar)
  Secondary.BuildStatus(bar, 1, nil)
end

local function UpdateStagger(bar)
  local status = bar.status
  local config = bar.config
  local behavior = config.behavior
  local stagger = UnitStagger("player")
  local maxHealth = UnitHealthMax("player")

  if issecretvalue(stagger) or issecretvalue(maxHealth) then
    bar.drawnValue = nil
    if issecretvalue(maxHealth) then
      status:SetMinMaxValues(0, maxHealth)
      Secondary.UpdatePurifyPreview(status, behavior, stagger, nil, maxHealth)
    else
      local barMaximum = math.max(1, maxHealth) * behavior.fillCeiling / 100
      status:SetMinMaxValues(0, barMaximum)
      Secondary.UpdatePurifyPreview(status, behavior, stagger, barMaximum, maxHealth)
    end
    status:SetValue(stagger)
    Secondary.SetBarColor(status, bar.r, bar.g, bar.b, bar.a)
    Secondary.SetText(bar, nil)
    return
  end

  maxHealth = math.max(1, maxHealth)
  if bar.drawnValue == stagger and bar.drawnMaximum == maxHealth then
    return
  end
  bar.drawnValue = stagger
  bar.drawnMaximum = maxHealth

  local severity = Secondary.GetStaggerSeverity(behavior, stagger / maxHealth * 100)
  local barMaximum = maxHealth * behavior.fillCeiling / 100
  status:SetMinMaxValues(0, barMaximum)
  status:SetValue(stagger)
  Secondary.UpdatePurifyPreview(status, behavior, stagger, barMaximum, maxHealth)
  if behavior.useSeverityColors then
    Secondary.SetBarColor(status, unpack(severity.color))
  else
    Secondary.SetBarColor(status, bar.r, bar.g, bar.b, bar.a)
  end

  local text = Secondary.FormatResourceText(
    config,
    stagger,
    maxHealth,
    math.floor(stagger + 0.5),
    math.floor(maxHealth + 0.5)
  )
  if text and behavior.showSeverityLabel then
    text = severity.label .. "  " .. text
  end
  Secondary.SetText(bar, text)
end

-- The preview only shows while the spell can be cast. The state can be secret, so it goes straight
-- into the alpha.
local function UpdatePurifyReady(bar)
  local preview = bar.status.purifyPreview
  if not bar.config.behavior.showPurifyPreview or not preview then
    return
  end

  local duration = C_SpellBook.IsSpellKnown(PURIFYING_BREW)
    and C_Spell.GetSpellCooldownDuration(PURIFYING_BREW, true)
  if duration then
    preview:SetAlphaFromBoolean(duration:IsZero(), 1, 0)
  else
    preview:SetAlpha(0)
  end
end

UpdateStagger = P:Def("Stagger.Update", UpdateStagger)
UpdatePurifyReady = P:Def("Stagger.UpdatePurifyReady", UpdatePurifyReady)

local pollGroup = CreateFrame("Frame"):CreateAnimationGroup()
pollGroup:SetLooping("REPEAT")
pollGroup:CreateAnimation("Animation"):SetDuration(POLL_INTERVAL)
pollGroup:SetScript("OnLoop", function()
  UpdateStagger(pollBar)
  UpdatePurifyReady(pollBar)
end)

local function StartStagger(bar)
  pollBar = bar
  if not pollGroup:IsPlaying() then
    pollGroup:Play()
  end
  UpdateStagger(bar)
  UpdatePurifyReady(bar)
end

local function StopStagger()
  pollGroup:Stop()
end

Secondary:RegisterAdapter("STAGGER", {
  events = {
    UNIT_HEALTH = "player",
    UNIT_MAXHEALTH = "player",
  },
  Build = P:Def("Stagger.Build", BuildStagger),
  Deactivate = P:Def("Stagger.Deactivate", StopStagger),
  OnEvent = UpdateStagger,
  Update = StartStagger,
})

local RUNE_COUNT = 6
local MAX_RECHARGING_RUNES = 3
local runes = {}
for index = 1, RUNE_COUNT do
  runes[index] = {}
end

-- Ready runes first, then by start time. A rune without a start time is paused.
local function CompareRunes(left, right)
  if left.ready ~= right.ready then
    return left.ready
  end
  if (left.start == 0) ~= (right.start == 0) then
    return right.start == 0
  end
  return left.start < right.start
end

-- A queued rune starts when the first recharging rune is done.
local function ResolveQueuedRunes()
  for index = 1, RUNE_COUNT do
    local rune = runes[index]
    if rune.state == "QUEUED" then
      local first
      for otherIndex = 1, RUNE_COUNT do
        local other = runes[otherIndex]
        if other.nextFreeAt and (not first or other.nextFreeAt < first.nextFreeAt) then
          first = other
        end
      end
      if first then
        rune.readyAt = first.nextFreeAt + rune.duration
        first.nextFreeAt = rune.readyAt
      end
    end
  end
end

local function ReadRunes(resolveQueue)
  local readyCount, rechargingCount = 0, 0
  for index = 1, RUNE_COUNT do
    local rune = runes[index]
    rune.start, rune.duration, rune.ready = GetRuneCooldown(index)
    rune.nextFreeAt = nil
    rune.readyAt = nil
  end
  table.sort(runes, CompareRunes)

  for index = 1, RUNE_COUNT do
    local rune = runes[index]
    if rune.ready then
      readyCount = readyCount + 1
      rune.state = "READY"
    elseif rune.start == 0 then
      rune.state = "PAUSED"
    elseif rechargingCount < MAX_RECHARGING_RUNES then
      rechargingCount = rechargingCount + 1
      rune.state = "CHARGING"
      rune.readyAt = rune.start + rune.duration
      rune.nextFreeAt = rune.readyAt
    else
      rune.state = "QUEUED"
    end
  end

  if resolveQueue and rechargingCount == MAX_RECHARGING_RUNES then
    ResolveQueuedRunes()
  end
  return readyCount
end

local function DrawRune(segment, rune, config)
  local state = rune.state
  if segment.state == state and segment.readyAt == rune.readyAt then
    return
  end

  local behavior = config.behavior
  local wasRecharging = segment.state ~= nil and segment.state ~= "READY"
  segment.state = state
  segment.readyAt = rune.readyAt

  if state == "READY" then
    Secondary.HideSegmentTime(segment)
    Secondary.SetSegmentValue(segment, 1)
    if wasRecharging and behavior.showReadyGlow and not behavior.simpleRunes then
      Secondary.PlaySegmentGlow(segment, config)
    end
    return
  end

  Secondary.SetSegmentGlow(segment, 0)
  if not rune.readyAt or behavior.simpleRunes then
    Secondary.HideSegmentTime(segment)
    Secondary.SetSegmentValue(segment, 0)
  elseif state == "CHARGING" then
    Secondary.StartSegmentTimer(segment, rune.start, rune.duration, true, behavior.showRechargeTime)
  else
    local now = GetTime()
    Secondary.StartSegmentTimer(segment, now, math.max(0, rune.readyAt - now), false, behavior.showRechargeTime)
  end
end

local function BuildRunes(bar)
  Secondary.BuildSegments(bar, RUNE_COUNT)
  bar.dividerMaximum = nil
end

local function UpdateRunes(bar)
  local config = bar.config
  local behavior = config.behavior
  local readyCount = ReadRunes(behavior.showQueuedRuneTime)
  local r, g, b, a = Secondary.ResolveResourceCueColor(config, readyCount, bar.r, bar.g, bar.b, bar.a)
  Secondary.UpdateResourceThresholdCue(bar.host, config, readyCount)

  for index = 1, RUNE_COUNT do
    local segment, rune = bar.segments[index], runes[index]
    if behavior.customRechargeColor and not rune.ready then
      Secondary.SetBarColor(segment, unpack(behavior.rechargeColor))
    else
      Secondary.SetBarColor(segment, r, g, b, a)
    end
    Secondary.SetSegmentGlowColor(segment, r, g, b)
    DrawRune(segment, rune, config)
  end
  Secondary.SetText(bar, behavior.simpleRunes and Secondary.FormatResourceText(config, readyCount, RUNE_COUNT) or nil)
end

local function HideBarSegments(bar)
  Secondary.HideSegments(bar.segments, 0)
end

local function ShowRunes(bar)
  for index = 1, RUNE_COUNT do
    bar.segments[index]:Show()
  end
end

ReadRunes = P:Def("Runes.Read", ReadRunes)
DrawRune = P:Def("Runes.DrawRune", DrawRune)
UpdateRunes = P:Def("Runes.Update", UpdateRunes)

Secondary:RegisterAdapter("RUNES", {
  events = { RUNE_POWER_UPDATE = true },
  Build = P:Def("Runes.Build", BuildRunes),
  Activate = P:Def("Runes.Activate", ShowRunes),
  Deactivate = P:Def("HideBarSegments", HideBarSegments),
  OnEvent = UpdateRunes,
  Update = UpdateRunes,
})

local ESSENCE = Enum.PowerType.Essence
local MAX_SEGMENTS = 6
local PARTIAL_SCALE = 1000
local DEFAULT_RECHARGE_TIME = 5
-- The spell has a 10 second base cast and scales with haste like the 5 second Essence recharge.
-- Unlike the player's haste, its cast time stays readable.
local HASTE_REFERENCE_SPELL_ID = 361227
local READY_GLOW_ALPHA = 0.25
-- The timer is only corrected when the game is this far ahead of it.
local MAX_PROGRESS_DRIFT = 0.02
local rechargeTime = DEFAULT_RECHARGE_TIME

local function RefreshRechargeTime()
  local spellInfo = C_Spell.GetSpellInfo(HASTE_REFERENCE_SPELL_ID)
  local castTime = spellInfo and spellInfo.castTime
  if castTime and not issecretvalue(castTime) and castTime > 0 then
    rechargeTime = castTime / 2000
  end
end

-- Returns nil while the value is secret.
local function ReadProgress()
  local partial = UnitPartialPower("player", ESSENCE)
  if issecretvalue(partial) then
    return nil
  end
  return ns.Util.Clamp(partial / PARTIAL_SCALE, 0, 1)
end

local function UpdateRecharge(bar, segment, isNew)
  local now = GetTime()
  local shown = isNew and 0 or math.min(1, (now - bar.rechargeStart) / bar.rechargeTime)
  local progress = math.max(shown, ReadProgress() or 0)
  if not isNew and bar.rechargeTime == rechargeTime and progress - shown <= MAX_PROGRESS_DRIFT then
    return
  end

  bar.rechargeTime = rechargeTime
  bar.rechargeStart = now - progress * rechargeTime
  Secondary.StartSegmentTimer(
    segment,
    bar.rechargeStart,
    rechargeTime,
    true,
    bar.config.behavior.showRechargeTime
  )
end

local function BuildEssence(bar)
  Secondary.BuildSegments(bar, math.min(bar.maximum, MAX_SEGMENTS))
end

local function UpdateEssence(bar)
  local config = bar.config
  local behavior = config.behavior
  local count = bar.segmentCount
  local full = UnitPower("player", ESSENCE)
  local r, g, b, a = Secondary.ResolveResourceCueColor(config, full, bar.r, bar.g, bar.b, bar.a)
  local inactiveAlpha = behavior.completionAnimation == "PULSE" and config.inactiveAlpha or 1
  Secondary.UpdateResourceThresholdCue(bar.host, config, full)

  for index = 1, count do
    local segment = bar.segments[index]
    local state = index <= full and "READY" or index == full + 1 and "CHARGING" or "EMPTY"
    local isNew = segment.state ~= state
    local wasDrawn = segment.state ~= nil
    segment.state = state

    if state == "CHARGING" and behavior.darkenPartial then
      local partialR, partialG, partialB = Secondary.ShadePartial(r, g, b)
      Secondary.SetBarColor(segment, partialR, partialG, partialB, a)
    else
      Secondary.SetBarColor(segment, r, g, b, a)
    end
    Secondary.SetSegmentGlowColor(segment, r, g, b)
    Secondary.SetSegmentAlpha(segment, state == "EMPTY" and inactiveAlpha or 1)

    if state == "CHARGING" then
      if isNew then
        Secondary.SetSegmentGlow(segment, 0)
      end
      UpdateRecharge(bar, segment, isNew)
    elseif isNew then
      Secondary.HideSegmentTime(segment)
      Secondary.SetSegmentValue(segment, state == "READY" and 1 or 0)
      Secondary.SetSegmentGlow(segment, state == "READY" and behavior.showReadyGlow and READY_GLOW_ALPHA or 0)
      if state == "READY" and wasDrawn then
        Secondary.PlaySegmentGlow(segment, config)
      end
    end
  end
  Secondary.SetText(bar, Secondary.FormatResourceText(config, full, count))
end

local function OnEssenceEvent(bar, event, _, powerToken)
  if event == "UNIT_POWER_FREQUENT" or event == "UNIT_MAXPOWER" then
    if powerToken ~= "ESSENCE" then
      return
    end
    if event == "UNIT_MAXPOWER" then
      M._puiSecondaryDefinitionDirty = true
      M:RebuildSecondary()
      return
    end
  else
    RefreshRechargeTime()
  end
  UpdateEssence(bar)
end

local function StartEssence(bar)
  RefreshRechargeTime()
  UpdateEssence(bar)
end

local function ShowEssence(bar)
  for index = 1, bar.segmentCount do
    bar.segments[index]:Show()
  end
end

RefreshRechargeTime = P:Def("Essence.RefreshRechargeTime", RefreshRechargeTime)
UpdateRecharge = P:Def("Essence.UpdateRecharge", UpdateRecharge)
UpdateEssence = P:Def("Essence.Update", UpdateEssence)

Secondary:RegisterAdapter("ESSENCE", {
  events = {
    UNIT_POWER_FREQUENT = "player",
    UNIT_MAXPOWER = "player",
    UNIT_SPELL_HASTE = "player",
    PLAYER_REGEN_ENABLED = true,
  },
  Build = P:Def("Essence.Build", BuildEssence),
  Activate = P:Def("Essence.Activate", ShowEssence),
  Deactivate = P:Def("HideBarSegments", HideBarSegments),
  OnEvent = P:Def("Essence.OnEvent", OnEssenceEvent),
  Update = StartEssence,
})
