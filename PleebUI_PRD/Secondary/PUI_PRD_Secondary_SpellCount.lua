local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local Secondary = ns.PRDSecondary
local P = ns.Pleebug:DropIn({}, { name = "PRD_Secondary_SpellCount" })

local function Build(owner)
  Secondary.BuildContinuous(owner, owner.secondaryMax, owner.secondaryMax)
  owner.secondaryStatusBar._puiSpellCountLastValue = nil

  local text = Secondary.PrepareSecondaryText(owner, owner.secondaryBar)
  Secondary.SetSecondaryCenterText(text, nil, false)
end

local function Update(owner)
  if owner.secondaryUsesCustom ~= true then
    return
  end

  local statusBar = owner.secondaryStatusBar
  local spellID = owner.secondaryDef.castCountSpellID
  local count = C_Spell.GetSpellCastCount(spellID)
  local secretCount = issecretvalue(count)

  if ns.Client.IsRetail122 then
    local text = Secondary.PrepareSecondaryText(owner, owner.secondaryBar)
    local showText = secretCount and owner.secondaryResourceConfig.text.showNumber
    statusBar:SetShown(not secretCount)
    if showText then
      text._puiLastValue = nil
      text._puiShown = true
      text:SetText(C_Spell.GetSpellDisplayCount(spellID))
      text:Show()
    else
      Secondary.SetSecondaryCenterText(text, nil, false)
    end
    if secretCount then
      statusBar._puiSpellCountLastValue = nil
      return
    end
  end

  if secretCount then
    statusBar._puiSpellCountLastValue = nil
    statusBar:SetValue(count)
  elseif statusBar._puiSpellCountLastValue ~= count then
    statusBar._puiSpellCountLastValue = count
    statusBar:SetValue(count)
  end

  if statusBar._puiLastColorP ~= owner._puiSecColorKey then
    statusBar._puiLastColorP = owner._puiSecColorKey
    statusBar:SetStatusBarColor(
      owner._puiSecColorR,
      owner._puiSecColorG,
      owner._puiSecColorB,
      owner._puiSecColorA
    )
  end
end

local function OnEvent(owner, event, spellID, baseSpellID)
  local trackedSpellID = owner.secondaryDef.castCountSpellID
  if event == "SPELL_UPDATE_USES" then
    if issecretvalue(spellID) or issecretvalue(baseSpellID) then
      if not ns.Client.IsRetail122 then return end
    elseif spellID ~= trackedSpellID and baseSpellID ~= trackedSpellID then
      return
    end
  end

  owner:UpdateSecondary()
end

Update = P:Def("SpellCount.Update", Update)
OnEvent = P:Def("SpellCount.OnEvent", OnEvent)

Secondary:RegisterAdapter("SPELL_COUNT", {
  directUpdate = true,
  events = {
    SPELL_UPDATE_USES = true,
    ADDON_RESTRICTION_STATE_CHANGED = ns.Client.IsRetail122 or nil,
  },
  Build = P:Def("SpellCount.Build", Build),
  OnEvent = OnEvent,
  Update = Update,
})
