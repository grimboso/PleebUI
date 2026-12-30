local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local Secondary = ns.PRDSecondary
local P = ns.Pleebug:DropIn({}, { name = "PRD_Secondary_Runes" })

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

local function Build(bar)
  Secondary.BuildSegments(bar, RUNE_COUNT)
  bar.dividerMaximum = nil
end

local function Update(bar)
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

local function Deactivate(bar)
  Secondary.HideSegments(bar.segments, 0)
end

local function Activate(bar)
  for index = 1, RUNE_COUNT do
    bar.segments[index]:Show()
  end
end

ReadRunes = P:Def("Runes.Read", ReadRunes)
DrawRune = P:Def("Runes.DrawRune", DrawRune)
Update = P:Def("Runes.Update", Update)

Secondary:RegisterAdapter("RUNES", {
  events = { RUNE_POWER_UPDATE = true },
  Build = P:Def("Runes.Build", Build),
  Activate = P:Def("Runes.Activate", Activate),
  Deactivate = P:Def("Runes.Deactivate", Deactivate),
  OnEvent = Update,
  Update = Update,
})
