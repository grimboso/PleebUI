local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local Secondary = ns.PRDSecondary
local P = ns.Pleebug:DropIn({}, { name = "PRD_Secondary_Stagger" })

-- Stagger drains without an event of its own.
local POLL_INTERVAL = 0.3
local PURIFYING_BREW = 119582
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

Update = P:Def("Stagger.Update", Update)
UpdatePurifyReady = P:Def("Stagger.UpdatePurifyReady", UpdatePurifyReady)

local pollGroup = CreateFrame("Frame"):CreateAnimationGroup()
pollGroup:SetLooping("REPEAT")
pollGroup:CreateAnimation("Animation"):SetDuration(POLL_INTERVAL)
pollGroup:SetScript("OnLoop", function()
  Update(pollBar)
  UpdatePurifyReady(pollBar)
end)

local function StartAndUpdate(bar)
  pollBar = bar
  if not pollGroup:IsPlaying() then
    pollGroup:Play()
  end
  Update(bar)
  UpdatePurifyReady(bar)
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
