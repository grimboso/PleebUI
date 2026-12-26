
-- File: PUI_UF_CastBar_Config.lua
-- Purpose: Castbar profile normalization and unit config cache.


local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace


local CastBar = ns.Modules.CastBar

local type = type
local pairs = pairs


local UNIT_CONFIG_KEYS = {
  player = "player",
  pet = "pet",
  target = "target",
  focus = "focus",
  boss1 = "boss",
  boss2 = "boss",
  boss3 = "boss",
  boss4 = "boss",
  boss5 = "boss",
}

local function CB_MergeMissing(dst, src)
  for key, value in pairs(src) do
    if type(value) == "table" then
      if type(dst[key]) ~= "table" then
        dst[key] = {}
      end
      CB_MergeMissing(dst[key], value)
    elseif dst[key] == nil then
      dst[key] = value
    end
  end
end

function CastBar:NormalizeConfigProfile()
  local db = self.db.profile
  CB_MergeMissing(db, self.defaults.profile)

  local units = {
    "player",
    "pet",
    "target",
    "focus",
    "boss",
  }

  for i = 1, #units do
    local cfg = db[units[i]]
    if cfg.useCustomColor == nil then
      cfg.useCustomColor = false
    end

    if cfg.text.showName == nil then
      cfg.text.showName = true
    end

    cfg.__puiShowSpellName = cfg.text.showName ~= false
    cfg.__puiShowCastTime = cfg.timeText.showCast ~= false
    cfg.__puiShowDelayText = cfg.showDelayText ~= false
  end
end

function CastBar:GetUnitConfig(unit)
  return self.db.profile[UNIT_CONFIG_KEYS[unit]]
end


local P = select(1, ns.Pleebug:DropIn(CastBar, { name = "UnitFrames.CastBar.Construct" }))


  CB_MergeMissing = P:Def("CB_MergeMissing", CB_MergeMissing)
  CastBar.NormalizeConfigProfile = P:Def("CastBar.NormalizeConfigProfile", CastBar.NormalizeConfigProfile)
  CastBar.GetUnitConfig = P:Def("CastBar.GetUnitConfig", CastBar.GetUnitConfig)

