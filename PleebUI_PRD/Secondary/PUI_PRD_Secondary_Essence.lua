local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local M = ns.Modules.PRD
local Secondary = ns.PRDSecondary
local P = ns.Pleebug:DropIn({}, { name = "PRD_Secondary_Essence" })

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

local function Build(bar)
  Secondary.BuildSegments(bar, math.min(bar.maximum, MAX_SEGMENTS))
end

local function Update(bar)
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

local function OnEvent(bar, event, _, powerToken)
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
  Update(bar)
end

local function StartAndUpdate(bar)
  RefreshRechargeTime()
  Update(bar)
end

local function Activate(bar)
  for index = 1, bar.segmentCount do
    bar.segments[index]:Show()
  end
end

local function Deactivate(bar)
  Secondary.HideSegments(bar.segments, 0)
end

RefreshRechargeTime = P:Def("Essence.RefreshRechargeTime", RefreshRechargeTime)
UpdateRecharge = P:Def("Essence.UpdateRecharge", UpdateRecharge)
Update = P:Def("Essence.Update", Update)

Secondary:RegisterAdapter("ESSENCE", {
  events = {
    UNIT_POWER_FREQUENT = "player",
    UNIT_MAXPOWER = "player",
    UNIT_SPELL_HASTE = "player",
    PLAYER_REGEN_ENABLED = true,
  },
  Build = P:Def("Essence.Build", Build),
  Activate = P:Def("Essence.Activate", Activate),
  Deactivate = P:Def("Essence.Deactivate", Deactivate),
  OnEvent = P:Def("Essence.OnEvent", OnEvent),
  Update = StartAndUpdate,
})
