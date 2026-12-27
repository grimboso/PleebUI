local _, ns = ...
local PUI_OptionsProfiler = ns.Pleebug:DropIn({})
local Addon = ns.Addon
local STANDARD_FONT_KEY = ns.FontDropdown.STANDARD_FONT_KEY
local Theme = ns.Theme

local _PUI_BlizzBaseSize = setmetatable({}, { __mode = "k" })

local function _PUI_GetBaseSize(obj, curSize)
  local base = _PUI_BlizzBaseSize[obj]
  if base == nil then
    base = tonumber(curSize) or 14
    _PUI_BlizzBaseSize[obj] = base
  end
  return base
end
_PUI_GetBaseSize = PUI_OptionsProfiler:Def("_PUI_GetBaseSize", _PUI_GetBaseSize)

local function _PUI_ApplyToFontObjectKeepSize(fontObject, fontPath, sizeDelta, forcedFlags)
  local _, curSize, curFlags = fontObject:GetFont()
  local base = _PUI_GetBaseSize(fontObject, curSize)

  local size = base + sizeDelta
  if size < 6 then size = 6 end
  if size > 72 then size = 72 end

  local flags = (forcedFlags == nil) and (curFlags or "") or forcedFlags
  fontObject:SetFont(fontPath, size, flags)
end
_PUI_ApplyToFontObjectKeepSize = PUI_OptionsProfiler:Def("_PUI_ApplyToFontObjectKeepSize", _PUI_ApplyToFontObjectKeepSize)

local function _PUI_ApplyToFontStringKeepSize(fs, fontPath, sizeDelta, forcedFlags)
  local _, curSize, curFlags = fs:GetFont()
  if issecretvalue(curSize) or issecretvalue(curFlags) then return end
  local base = _PUI_GetBaseSize(fs, curSize)

  local size = base + sizeDelta
  if size < 6 then size = 6 end
  if size > 72 then size = 72 end

  local flags = (forcedFlags == nil) and (curFlags or "") or forcedFlags
  fs:SetFont(fontPath, size, flags)
end
_PUI_ApplyToFontStringKeepSize = PUI_OptionsProfiler:Def("_PUI_ApplyToFontStringKeepSize", _PUI_ApplyToFontStringKeepSize)

local function _PUI_ForEachFontString(root, fn)
  local regions = { root:GetRegions() }
  for i = 1, #regions do
    local r = regions[i]
    if r:GetObjectType() == "FontString" then
      fn(r)
    end
  end
end
_PUI_ForEachFontString = PUI_OptionsProfiler:Def("_PUI_ForEachFontString", _PUI_ForEachFontString)

local function _PUI_ApplyFrameFontsKeepSize(frame, fontPath, sizeDelta, forcedFlags)
  local function ApplyFS(fs)
    _PUI_ApplyToFontStringKeepSize(fs, fontPath, sizeDelta, forcedFlags)
  end
  ApplyFS = PUI_OptionsProfiler:DefCallback("_PUI_ApplyFrameFontsKeepSize > ApplyFS", ApplyFS)

  _PUI_ForEachFontString(frame, ApplyFS)

  local n = frame:GetNumChildren()
  for i = 1, n do
    _PUI_ForEachFontString(select(i, frame:GetChildren()), ApplyFS)
  end
end
_PUI_ApplyFrameFontsKeepSize = PUI_OptionsProfiler:Def("_PUI_ApplyFrameFontsKeepSize", _PUI_ApplyFrameFontsKeepSize)

function Theme.SeedBlizzardFontsDB(db)
  local bf = db.blizzardFonts

  local function Seed(areaKey)
    bf[areaKey] = bf[areaKey] or {}
    local a = bf[areaKey]
    if a.enabled == nil then a.enabled = false end
    if a.font == STANDARD_FONT_KEY then
      a.font = nil
      a.useGlobalFont = true
    end
    if a.useGlobalFont == nil then
      a.useGlobalFont = not (type(a.font) == "string" and a.font ~= "")
    end
    if a.flags == nil then a.flags = "" end

    if a.sizeOffset == nil then
      a.sizeOffset = 0
    end
  end
  Seed = PUI_OptionsProfiler:DefCallback("Theme.SeedBlizzardFontsDB > Seed", Seed)

  Seed("tooltips",         14)
  Seed("friendsList",      14)
  Seed("chat",             14)
  Seed("chatBubbles",      14)
  Seed("questText",        16)
  Seed("objectives",       14)
  Seed("adventureGuide",   14)

  Seed("characterPanel",   14)
  Seed("reputation",       14)
  Seed("spellbook",        14)
  Seed("achievements",     14)

  Seed("talentTree",       14)

  -- Accessibility / system-wide font objects
  Seed("systemFont",           14)
  Seed("gameFont",             14)
  Seed("combatTextFont",       18)
  Seed("gameNormalNumberFont", 14)
end
Theme.SeedBlizzardFontsDB = PUI_OptionsProfiler:Def("Theme.SeedBlizzardFontsDB", Theme.SeedBlizzardFontsDB)

local function ApplyTooltips(db, area)
  local fontPath = ns.OptionsUtil.FetchFontPath(area.font, area.useGlobalFont)

  local delta = area.sizeOffset
  local flags = area.flags

  _PUI_ApplyToFontObjectKeepSize(GameTooltipHeaderText, fontPath, delta + 2, flags)
  _PUI_ApplyToFontObjectKeepSize(GameTooltipText,       fontPath, delta,     flags)
  _PUI_ApplyToFontObjectKeepSize(GameTooltipTextSmall,  fontPath, delta - 1, flags)

  _PUI_ApplyToFontObjectKeepSize(Tooltip_Small, fontPath, delta - 1, flags)
  _PUI_ApplyToFontObjectKeepSize(Tooltip_Med, fontPath, delta, flags)
end
ApplyTooltips = PUI_OptionsProfiler:Def("ApplyTooltips", ApplyTooltips)

local function ApplyFriendsList(db, area)
  local fontPath = ns.OptionsUtil.FetchFontPath(area.font, area.useGlobalFont)

  local delta = area.sizeOffset
  _PUI_ApplyFrameFontsKeepSize(FriendsFrame, fontPath, delta, area.flags)
end
ApplyFriendsList = PUI_OptionsProfiler:Def("ApplyFriendsList", ApplyFriendsList)

local function ApplyChat(db, area)
  local fontPath = ns.OptionsUtil.FetchFontPath(area.font, area.useGlobalFont)

  local delta = area.sizeOffset

  local function NormalizeFlags(f)
    if f == "NONE" then
      return nil -- nil = keep current flags
    end
    if f == nil or f == "" then
      return nil
    end
    return f
  end
  NormalizeFlags = PUI_OptionsProfiler:DefCallback("ApplyChat > NormalizeFlags", NormalizeFlags)

  local forcedFlags = NormalizeFlags(area.flags)

  local function ApplyChatFrame(chatFrame)
    local _, curSize, curFlags = chatFrame:GetFont()
    local size = math.max(6, math.min(72, _PUI_GetBaseSize(chatFrame, curSize) + delta))
    chatFrame:SetFont(fontPath, size, forcedFlags or curFlags)
  end
  ApplyChatFrame = PUI_OptionsProfiler:DefCallback("ApplyChat > ApplyChatFrame", ApplyChatFrame)

  for i = 1, Constants.ChatFrameConstants.MaxChatWindows do
    ApplyChatFrame(_G["ChatFrame" .. i])
  end

  if GMChatFrame then
    ApplyChatFrame(GMChatFrame)
  end
end
ApplyChat = PUI_OptionsProfiler:Def("ApplyChat", ApplyChat)

local function ApplyQuestText(db, area)
  local fontPath = ns.OptionsUtil.FetchFontPath(area.font, area.useGlobalFont)

  local delta = area.sizeOffset
  local flags = area.flags

  _PUI_ApplyToFontObjectKeepSize(QuestTitleFont,       fontPath, delta + 2, flags)
  _PUI_ApplyToFontObjectKeepSize(QuestFont,            fontPath, delta,     flags)
  _PUI_ApplyToFontObjectKeepSize(QuestFontNormalSmall, fontPath, delta - 3, flags)
end
ApplyQuestText = PUI_OptionsProfiler:Def("ApplyQuestText", ApplyQuestText)

local function ApplyObjectiveTracker(db, area)
  local fontPath = ns.OptionsUtil.FetchFontPath(area.font, area.useGlobalFont)

  local delta = area.sizeOffset
  local flags = area.flags

  for s = 12, 22 do
    local obj = _G["ObjectiveTrackerFont" .. s]
    _PUI_ApplyToFontObjectKeepSize(obj, fontPath, delta, flags)
  end
end
ApplyObjectiveTracker = PUI_OptionsProfiler:Def("ApplyObjectiveTracker", ApplyObjectiveTracker)

local function ApplyWindowFonts(frame, area)
  local fontPath = ns.OptionsUtil.FetchFontPath(area.font, area.useGlobalFont)

  local function ApplyNow()
    _PUI_ApplyFrameFontsKeepSize(frame, fontPath, area.sizeOffset, area.flags)
  end
  ApplyNow = PUI_OptionsProfiler:DefCallback("ApplyWindowFonts > ApplyNow", ApplyNow)

  ApplyNow()

  if not frame.__puiFontHooked then
    frame.__puiFontHooked = true
    frame:HookScript("OnShow", ApplyNow)
  end
end
ApplyWindowFonts = PUI_OptionsProfiler:Def("ApplyWindowFonts", ApplyWindowFonts)

local function ApplyReputation(area)
  local fontPath = ns.OptionsUtil.FetchFontPath(area.font, area.useGlobalFont)
  _PUI_ApplyFrameFontsKeepSize(ReputationFrame, fontPath, area.sizeOffset, area.flags)
end
ApplyReputation = PUI_OptionsProfiler:Def("ApplyReputation", ApplyReputation)

local function _PUI_ApplyFontObjectsByPrefixKeepSize(prefix, fontPath, sizeDelta, forcedFlags)
  for k, v in pairs(_G) do
    if type(k) == "string" and k:sub(1, #prefix) == prefix then
      if type(v) == "table" and v.SetFont and v.GetFont then
        _PUI_ApplyToFontObjectKeepSize(v, fontPath, sizeDelta, forcedFlags)
      end
    end
  end
end
_PUI_ApplyFontObjectsByPrefixKeepSize = PUI_OptionsProfiler:Def("_PUI_ApplyFontObjectsByPrefixKeepSize", _PUI_ApplyFontObjectsByPrefixKeepSize)

local function ApplySystemFont(db, area)
  local fontPath = ns.OptionsUtil.FetchFontPath(area.font, area.useGlobalFont)

  local delta = area.sizeOffset
  local flags = area.flags

  _PUI_ApplyFontObjectsByPrefixKeepSize("SystemFont_", fontPath, delta, flags)
end
ApplySystemFont = PUI_OptionsProfiler:Def("ApplySystemFont", ApplySystemFont)

local function ApplyGameFont(db, area)
  local fontPath = ns.OptionsUtil.FetchFontPath(area.font, area.useGlobalFont)

  local delta = area.sizeOffset
  local flags = area.flags

  _PUI_ApplyFontObjectsByPrefixKeepSize("GameFont", fontPath, delta, flags)
end
ApplyGameFont = PUI_OptionsProfiler:Def("ApplyGameFont", ApplyGameFont)

local function ApplyCombatTextFont(db, area)
  local fontPath = ns.OptionsUtil.FetchFontPath(area.font, area.useGlobalFont)

  local delta = area.sizeOffset
  local flags = area.flags

  _PUI_ApplyToFontObjectKeepSize(_G.CombatTextFont, fontPath, delta, flags)
  _PUI_ApplyToFontObjectKeepSize(_G.CombatTextFontOutline, fontPath, delta, flags)
end
ApplyCombatTextFont = PUI_OptionsProfiler:Def("ApplyCombatTextFont", ApplyCombatTextFont)

local function ApplyGameNormalNumberFont(db, area)
  local fontPath = ns.OptionsUtil.FetchFontPath(area.font, area.useGlobalFont)

  local delta = area.sizeOffset
  local flags = area.flags

  _PUI_ApplyToFontObjectKeepSize(_G.GameNormalNumberFont, fontPath, delta, flags)
end
ApplyGameNormalNumberFont = PUI_OptionsProfiler:Def("ApplyGameNormalNumberFont", ApplyGameNormalNumberFont)

function Theme.ApplyBlizzardFonts(db)
  if InCombatLockdown() then
    return
  end

  db = db or Addon.db.profile

  Theme.SeedBlizzardFontsDB(db)

  local bf = db.blizzardFonts

  if bf.tooltips.enabled then ApplyTooltips(db, bf.tooltips) end
  if bf.friendsList.enabled then ApplyFriendsList(db, bf.friendsList) end
  if bf.chat.enabled then ApplyChat(db, bf.chat) end
  if bf.questText.enabled then ApplyQuestText(db, bf.questText) end
  if bf.objectives.enabled then ApplyObjectiveTracker(db, bf.objectives) end

  if bf.characterPanel.enabled then ApplyWindowFonts(CharacterFrame, bf.characterPanel) end
  if bf.reputation.enabled then ApplyReputation(bf.reputation) end

  -- Blizzard loads these windows on demand.
  if bf.adventureGuide.enabled and EncounterJournal then ApplyWindowFonts(EncounterJournal, bf.adventureGuide) end
  if bf.achievements.enabled and AchievementFrame then ApplyWindowFonts(AchievementFrame, bf.achievements) end
  if bf.talentTree.enabled and PlayerSpellsFrame then ApplyWindowFonts(PlayerSpellsFrame, bf.talentTree) end

  if bf.systemFont.enabled then ApplySystemFont(db, bf.systemFont) end
  if bf.gameFont.enabled then ApplyGameFont(db, bf.gameFont) end
  if bf.combatTextFont.enabled then ApplyCombatTextFont(db, bf.combatTextFont) end
  if bf.gameNormalNumberFont.enabled then ApplyGameNormalNumberFont(db, bf.gameNormalNumberFont) end
end
Theme.ApplyBlizzardFonts = PUI_OptionsProfiler:Def("Theme.ApplyBlizzardFonts", Theme.ApplyBlizzardFonts)

do
  local f = CreateFrame("Frame")
  f:RegisterEvent("PLAYER_ENTERING_WORLD")
  f:RegisterEvent("ADDON_LOADED")

  f:SetScript("OnEvent", PUI_OptionsProfiler:Def("f.SetScript OnEvent", function(_, event, addonName)
    if event == "PLAYER_ENTERING_WORLD"
      or addonName == "Blizzard_EncounterJournal"
      or addonName == "Blizzard_AchievementUI"
      or addonName == "Blizzard_PlayerSpells"
    then
      Theme.ApplyBlizzardFonts()
    end
  end))
end
