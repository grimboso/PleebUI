local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local Secondary = ns.PRDSecondary
local P = ns.Pleebug:DropIn({}, { name = "PRD_Secondary_SpellCount" })

local function Build(bar)
  Secondary.BuildStatus(bar, bar.maximum, bar.maximum)
end

local function Update(bar)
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

local function OnEvent(bar, event, spellID, baseSpellID)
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
  Update(bar)
end

Update = P:Def("SpellCount.Update", Update)

Secondary:RegisterAdapter("SPELL_COUNT", {
  events = {
    SPELL_UPDATE_USES = true,
    ADDON_RESTRICTION_STATE_CHANGED = ns.Client.IsRetail122 or nil,
  },
  Build = P:Def("SpellCount.Build", Build),
  OnEvent = P:Def("SpellCount.OnEvent", OnEvent),
  Update = Update,
})
