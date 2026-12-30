local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local Secondary = ns.PRDSecondary
local P = ns.Pleebug:DropIn({}, { name = "PRD_Secondary_Stagger" })

-- Stagger drains without an event of its own.
local POLL_INTERVAL = 0.3
local pollBar

local function Build(bar)
  Secondary.BuildStatus(bar, 1, nil)
end

local function Update(bar)
  local status = bar.status
  local config = bar.config
  local behavior = config.behavior
  local stagger = UnitStagger("player")
  local maxHealth = UnitHealthMax("player")

  if issecretvalue(stagger) or issecretvalue(maxHealth) then
    bar.drawnValue = nil
    if issecretvalue(maxHealth) then
      status:SetMinMaxValues(0, maxHealth)
    else
      status:SetMinMaxValues(0, math.max(1, maxHealth) * behavior.fillCeiling / 100)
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
  status:SetMinMaxValues(0, maxHealth * behavior.fillCeiling / 100)
  status:SetValue(stagger)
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

Update = P:Def("Stagger.Update", Update)

local pollGroup = CreateFrame("Frame"):CreateAnimationGroup()
pollGroup:SetLooping("REPEAT")
pollGroup:CreateAnimation("Animation"):SetDuration(POLL_INTERVAL)
pollGroup:SetScript("OnLoop", function()
  Update(pollBar)
end)

local function StartAndUpdate(bar)
  pollBar = bar
  if not pollGroup:IsPlaying() then
    pollGroup:Play()
  end
  Update(bar)
end

local function Deactivate()
  pollGroup:Stop()
end

Secondary:RegisterAdapter("STAGGER", {
  events = {
    UNIT_HEALTH = "player",
    UNIT_MAXHEALTH = "player",
  },
  Build = P:Def("Stagger.Build", Build),
  Deactivate = P:Def("Stagger.Deactivate", Deactivate),
  OnEvent = Update,
  Update = StartAndUpdate,
})
