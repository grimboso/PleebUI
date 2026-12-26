
-- File: PUI_UF_Tags.lua
-- Purpose: Shared oUF tag registration and nickname tag runtime helpers.


local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace


ns.UFTags = ns.UFTags or {}
local Tags = ns.UFTags

local _G = _G
local pairs = _G.pairs
local type = _G.type
local UnitExists = _G.UnitExists
local UnitName = _G.UnitName
local UnitHealth = _G.UnitHealth
local UnitPower = _G.UnitPower
local UnitPowerMax = _G.UnitPowerMax
local issecretvalue = _G.issecretvalue
local AbbreviateLargeNumbers = _G.AbbreviateLargeNumbers
local UseNSRTNicknames = false
local NSRT_NICKNAME_EVENT = "NSRT_NICKNAME_UPDATED"
local P = select(1, ns.Pleebug:DropIn(Tags, { name = "UnitFrames.Tags" }))


local function RefreshNicknameSetting()
  local unitFrames = ns.UnitFrames
  local db = unitFrames and unitFrames.db and unitFrames.db.profile
  local textDB = db and db.text

  UseNSRTNicknames = textDB and textDB.useNSRTNicknames == true or false
  return UseNSRTNicknames
end

local nameConstants = Constants and Constants.CharacterNameSeparatorConsts
local SURNAME_SEPARATOR = nameConstants and nameConstants.CHARACTERNAME_SURNAME_SEPARATOR or " "

function Tags.FormatCharacterName(name, surname, format, hideSurname)
  if issecretvalue(name) or issecretvalue(surname) then return name end
  if type(name) ~= "string" or type(surname) ~= "string" or surname == "" then return name end

  local suffix = SURNAME_SEPARATOR .. surname
  local hasSurname = name:sub(-#suffix) == suffix
  if hideSurname or format == "first" then
    return hasSurname and name:sub(1, -#suffix - 1) or name
  elseif format == "last" then
    return surname
  end
  return hasSurname and name or name .. suffix
end

function Tags.GetDisplayName(unit, format)
  local fallback, surname = UnitName(unit)
  if ns.Client.IsForever and format and not issecretvalue(fallback) and not issecretvalue(surname) and surname and surname ~= "" then
    local hideSurname = false
    if not C_PlayerInfo.ShouldDisplaySurname() then
      local isSelf = UnitIsUnit(unit, "player")
      hideSurname = issecretvalue(isSelf) or isSelf
    end
    fallback = Tags.FormatCharacterName(fallback, surname, format, hideSurname)
  end

  if issecretvalue(fallback) then return fallback end

  if UseNSRTNicknames ~= true then
    return fallback
  end

  local api = _G.NSAPI
  if not api or type(api.GetName) ~= "function" then
    return fallback
  end

  local displayName = api:GetName(unit)
  if issecretvalue(displayName) then
    return displayName
  end

  return displayName or fallback
end

local function RegisterTag(oUF, name, events, method)
  if oUF.Tags.Methods[name] then
    oUF.Tags.Methods[name] = nil
  end

  oUF.Tags.Methods[name] = method
  oUF.Tags.Events[name] = events
  oUF.Tags:RefreshEvents(name)
  oUF.Tags:RefreshMethods(name)
end

function Tags.RegisterOUFTags()
  RefreshNicknameSetting()

  local oUF = ns.oUF

  if Tags._puiTagsRegistered == true then
    return true
  end

  local nameEvents = "UNIT_NAME_UPDATE PLAYER_ENTERING_WORLD"
  if ns.Client.IsForever then
    nameEvents = nameEvents .. " CVAR_UPDATE"
    oUF.Tags.SharedEvents.CVAR_UPDATE = true
  end
  RegisterTag(oUF, "pui:name", nameEvents, function(u, _, format)
    if not u then return "" end
    local exists = UnitExists(u)
    if issecretvalue(exists) or not exists then return "" end

    return Tags.GetDisplayName(u, format)
  end)

  RegisterTag(oUF, "pui:level", "UNIT_LEVEL PLAYER_LEVEL_UP", function(u)
    local exists = UnitExists(u)
    if issecretvalue(exists) or not exists then return "" end

    local level = _G.UnitEffectiveLevel(u)
    if issecretvalue(level) then return level end
    return level > 0 and level or "??"
  end)

  RegisterTag(oUF, "pui:curhp", "UNIT_HEALTH UNIT_MAXHEALTH", function(u)
    if not u or not UnitExists(u) then
      return ""
    end

    return AbbreviateLargeNumbers(UnitHealth(u))
  end)

  RegisterTag(oUF, "pui:curpp", "UNIT_DISPLAYPOWER UNIT_POWER_UPDATE UNIT_MAXPOWER", function(u)
    if not u or not UnitExists(u) then
      return ""
    end

    return AbbreviateLargeNumbers(UnitPower(u))
  end)

  RegisterTag(oUF, "pui:maxpp", "UNIT_DISPLAYPOWER UNIT_MAXPOWER", function(u)
    if not u or not UnitExists(u) then
      return ""
    end

    return AbbreviateLargeNumbers(UnitPowerMax(u))
  end)

  -- Group frames refresh these from their own unit's events instead of the shared tag events.
  for _, name in ipairs({ "curhp", "maxhp", "perhp", "pui:curhp" }) do
    RegisterTag(oUF, "pui:health:" .. name, "", oUF.Tags.Methods[name])
  end

  if ns.Client.IsForever then
    local methods = oUF.Tags.Methods
    local dead = methods.dead
    RegisterTag(oUF, "pui:health:dead", "", dead)
    RegisterTag(oUF, "pui:partyhp", "", function(unit, _, healthTag)
      if not dead(unit) then
        return methods[healthTag](unit)
      end
    end)

    -- The player power element drives these tags directly after updating the bar.
    for _, name in ipairs({ "curpp", "maxpp", "perpp", "pui:curpp", "pui:maxpp" }) do
      RegisterTag(oUF, "pui:power:" .. name, "", oUF.Tags.Methods[name])
    end
  end

  oUF.Tags.SharedEvents.PLAYER_ENTERING_WORLD = true

  Tags._puiTagsRegistered = true
  return true
end


local function RefreshFrameTags(frame)
  if frame and frame.NameText and frame.NameText.UpdateTag then
    frame.NameText:UpdateTag()
  end
end

function Tags.RefreshNameTags(owner)
  if not owner then
    return
  end

  if owner.UpdateTags or owner.NameText then
    RefreshFrameTags(owner)
    return
  end

  if not owner.frames then
    return
  end

  for _, frame in pairs(owner.frames) do
    RefreshFrameTags(frame)
  end
end

function Tags.RefreshAllNicknameTags()
  local objects = ns.oUF.objects

  for i = 1, #objects do
    RefreshFrameTags(objects[i])
  end
end

function Tags.RefreshNicknames()
  RefreshNicknameSetting()
  Tags.RefreshAllNicknameTags()
  ns.PublicAPI:_NotifyUnitFrameDisplayNameChanged()
end

function Tags.RegisterNicknameCallback()
  local api = _G.NSAPI
  if Tags._nicknameCallbackRegistered == true
    or not api
    or type(api.RegisterCallback) ~= "function"
  then
    return
  end

  api.RegisterCallback(Tags, NSRT_NICKNAME_EVENT, Tags.RefreshNicknames)
  Tags._nicknameCallbackRegistered = true
end

function Tags.UnregisterNicknameCallback()
  if Tags._nicknameCallbackRegistered ~= true then
    return
  end

  local api = _G.NSAPI
  if api and type(api.UnregisterCallback) == "function" then
    api.UnregisterCallback(Tags, NSRT_NICKNAME_EVENT)
  end

  Tags._nicknameCallbackRegistered = nil
end



  RefreshNicknameSetting = P:Def("RefreshNicknameSetting", RefreshNicknameSetting)
  Tags.RegisterOUFTags = P:Def("Tags.RegisterOUFTags", Tags.RegisterOUFTags)
  RefreshFrameTags = P:Def("RefreshFrameTags", RefreshFrameTags)
  Tags.RefreshNameTags = P:Def("Tags.RefreshNameTags", Tags.RefreshNameTags)
  Tags.RefreshAllNicknameTags = P:Def("Tags.RefreshAllNicknameTags", Tags.RefreshAllNicknameTags)
  Tags.RefreshNicknames = P:Def("Tags.RefreshNicknames", Tags.RefreshNicknames)
  Tags.RegisterNicknameCallback = P:Def("Tags.RegisterNicknameCallback", Tags.RegisterNicknameCallback)
  Tags.UnregisterNicknameCallback = P:Def("Tags.UnregisterNicknameCallback", Tags.UnregisterNicknameCallback)
  Tags.GetDisplayName = P:Def("Tags.GetDisplayName", Tags.GetDisplayName)
  RegisterTag = P:Def("RegisterTag", RegisterTag)
