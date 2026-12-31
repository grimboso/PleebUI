local _, ns = ...
local Addon = ns.Addon

local ModuleSettings = {}
ns.ModuleSettings = ModuleSettings

local PLAYER_AURA_FRAMES = { PlayerBuffs = true, PlayerDebuffs = true }
local WINDOW_ANIMATION_KEYS = { animateBlizzardWindows = true, blizzardWindowFadeSpeed = true }
local SCREEN_EFFECT_KEYS = {
  disableScreenGlow = true, disableScreenEffects = true, customWeatherDensity = true, weatherDensity = true,
}
local COMBAT_KEY_PATTERNS = {
  "^combat", "^noTargetWarning$", "^notAttackingWarning$", "^pet", "PetWarning", "^crosshair", "^cursorRing",
  "^bres", "^lust", "^raidUtility", "^weapon", "^consumableReminder",
}

local function MatchesAny(key, patterns)
  for _, pattern in ipairs(patterns) do
    if key:find(pattern) then return true end
  end
  return false
end

local function IsPlayerAuraFrame(key) return PLAYER_AURA_FRAMES[key] == true end
local function IsOtherHUDFrame(key) return not PLAYER_AURA_FRAMES[key] end
local function IsWindowAnimation(key) return WINDOW_ANIMATION_KEYS[key] == true end
local function IsInterfaceOption(key) return not WINDOW_ANIMATION_KEYS[key] end
local function IsScreenEffect(key) return SCREEN_EFFECT_KEYS[key] == true end
local function IsCombatTool(key) return MatchesAny(key, COMBAT_KEY_PATTERNS) end
local function IsMediaSetting(key) return key ~= "runtimeFontSlugNoticePending" end

-- accessibilityOriginalCVars restores the player's own game settings, so it always stays with its profile.
-- Plugins still read the old trinket settings from here.
local function IsConvenience(key)
  return key ~= "accessibilityOriginalCVars" and not key:find("[tT]rinket") and not IsScreenEffect(key) and not IsCombatTool(key)
end

-- key is the options page. namespaces and tables hold the settings of that page. Tables that several
-- pages share have an owns function. movers are the patterns of its Edit Mode keys.
local MODULES = {
  { key = "ACTIONBARS", namespaces = { "ActionBars" },
    movers = { "^ACTIONBAR_", "^PUI_ExperienceBar$", "^PUI_HonorBar$", "^PUI_ReputationBar$" } },
  { key = "CooldownManager",
    tables = { { "cooldownManager" }, { "pcmBuffs" }, { "pcmToggles" }, { "customCooldowns" } },
    movers = { "^PCM", "^BuffIconCooldownViewer$", "^BuffBarCooldownViewer$" } },
  { key = "PRD", namespaces = { "PRD" }, movers = { "^PRD" } },
  { key = "unitframes", namespaces = { "UnitFrames", "PartyFrames", "RaidFrames", "CastBar" },
    movers = { "^UF_", "^CastBar_", "^PartyFrames$", "^PartyPets$", "^RaidFrames$", "^RaidMainTankFrames$" } },
  { key = "PLAYER_BUFFS",
    tables = {
      { "playerBuffs" },
      { "pui", "hudMoverPositions", owns = IsPlayerAuraFrame },
      { "pui", "hudMoverScales", owns = IsPlayerAuraFrame },
    },
    movers = { "^PlayerBuffs$", "^PlayerDebuffs$" } },
  { key = "CombatTools",
    tables = { { "hunterTools" }, { "movementWarning" }, { "quality", owns = IsCombatTool } },
    movers = { "^quality_", "^hunter_", "^movement_warning$" } },
  { key = "DamageMeters", namespaces = { "DamageMeters" }, movers = { "^DamageMeter%d" } },
  { key = "Chat", namespaces = { "ChatLinks" }, movers = { "^Chat_" } },
  { key = "Minimap", namespaces = { "Minimap" }, movers = { "^Minimap$" } },
  { key = "Dragonriding", tables = { { "dragonriding" } }, movers = { "^Dragonriding$" } },
  { key = "Quality", tables = { { "quality", owns = IsConvenience } }, movers = { "^FlightTimer$" } },
  { key = "BlizzardWindows", name = "Blizzard windows and HUD", namespaces = { "CharacterSheet" },
    tables = {
      { "pui", "blizzardSkins" },
      { "blizzardFonts" },
      { "pui", "options", owns = IsWindowAnimation },
      { "pui", "hudMoverPositions", owns = IsOtherHUDFrame },
      { "pui", "hudMoverScales", owns = IsOtherHUDFrame },
    },
    movers = {
      "^ObjectiveTracker$", "^MirrorTimerContainer$", "^ExternalDefensivesFrame$", "^AlertFrame$",
      "^ChatAlertFrame$", "^AuctionHouseMultisellProgressFrame$",
    } },
  { key = "UITheme", name = "UI Settings and Accessibility",
    tables = {
      { "pui", "media", owns = IsMediaSetting },
      { "pui", "options", owns = IsInterfaceOption },
      { "quality", owns = IsScreenEffect },
    },
    movers = {} },
}

local function ReplaceTable(target, source, path)
  local depth = #path
  for index = 1, depth - 1 do
    target = target[path[index]]
    source = source and source[path[index]]
  end

  local key, owns = path[depth], path.owns
  local saved, replacement = target[key], source and source[key]
  if type(saved) ~= "table" then saved = {} end
  if type(replacement) ~= "table" then replacement = {} end

  for name in pairs(saved) do
    if not owns or owns(name) then saved[name] = nil end
  end
  for name, value in pairs(replacement) do
    if not owns or owns(name) then saved[name] = ns.CloneProfileData(value) end
  end
  target[key] = next(saved) ~= nil and saved or nil
end

local function ReplaceNamespace(db, name, profileName, sourceName)
  local namespace = db.sv.namespaces[name]
  if not namespace then return end

  namespace.profiles = namespace.profiles or {}
  namespace.profiles[profileName] = sourceName and ns.CloneProfileData(namespace.profiles[sourceName]) or nil
end

-- Snaps decide where a frame ends up, so they follow the settings. Snaps to frames of a module that
-- was not chosen are removed, and those frames stay at their saved position.
local function ReplaceSnaps(profile, source, movers)
  local snap = profile.EditMode and profile.EditMode.smartSnap
  local sourceSnap = source and source.EditMode and source.EditMode.smartSnap or {}
  if not snap then
    if not next(sourceSnap) then return end
    profile.EditMode = profile.EditMode or {}
    snap = {}
    profile.EditMode.smartSnap = snap
  end

  local links = snap.links or {}
  local masters = snap.masters or {}
  snap.links, snap.masters = links, masters
  for key, peers in pairs(links) do
    if MatchesAny(key, movers) then
      links[key] = nil
    else
      for peer in pairs(peers) do
        if MatchesAny(peer, movers) then peers[peer] = nil end
      end
      if not next(peers) then links[key] = nil end
    end
  end

  for key, peers in pairs(sourceSnap.links or {}) do
    if MatchesAny(key, movers) then
      for peer, link in pairs(peers) do
        if MatchesAny(peer, movers) then
          links[key] = links[key] or {}
          links[key][peer] = ns.CloneProfileData(link)
        end
      end
    end
  end

  for _, name in ipairs({ "masters", "widthSyncDisabled" }) do
    local saved = snap[name] or {}
    snap[name] = saved
    for key in pairs(saved) do
      if MatchesAny(key, movers) then saved[key] = nil end
    end
    for key, value in pairs(sourceSnap[name] or {}) do
      if MatchesAny(key, movers) then saved[key] = value end
    end
  end
  for key in pairs(masters) do
    if not links[key] then masters[key] = nil end
  end
end

local function ReplaceSettings(db, chosen, profileName, sourceName)
  local profile = db.sv.profiles[profileName]
  local source = sourceName and db.sv.profiles[sourceName]
  local movers = {}

  for _, module in ipairs(MODULES) do
    if chosen[module.key] then
      for _, name in ipairs(module.namespaces or {}) do ReplaceNamespace(db, name, profileName, sourceName) end
      for _, path in ipairs(module.tables or {}) do ReplaceTable(profile, source, path) end
      for _, pattern in ipairs(module.movers) do movers[#movers + 1] = pattern end
    end
  end
  ReplaceSnaps(profile, source, movers)

  -- Resource Display hides the power bar once for some specializations when its settings are new.
  local char = db.sv.namespaces.PRD and db.sv.namespaces.PRD.char
  char = char and char[db.keys.char]
  if chosen.PRD and not sourceName and char then char.__puiSeededHidePrimaryBySpec = nil end
end

local pending

local function ApplyPending(_, db)
  if not pending then return end
  local request = pending
  pending = nil
  ReplaceSettings(db, request.chosen, request.profileName, request.sourceName)
end

-- The running modules keep using the old settings until the reload and could save them again, so the
-- new ones are written while the game saves.
local function ReplaceOnReload(chosen, sourceName)
  if not pending then
    Addon.db.RegisterCallback(ModuleSettings, "OnDatabaseShutdown", ApplyPending)
  end
  pending = { chosen = chosen, sourceName = sourceName, profileName = Addon.db:GetCurrentProfile() }
end

local function GetModuleName(module)
  return module.name or ns.Registry.Options[module.key].name
end

local chosenModules = {}
local sourceProfile

local function GetSourceProfile()
  local db = Addon.db
  if sourceProfile and (sourceProfile == db:GetCurrentProfile() or not db.profiles[sourceProfile]) then
    sourceProfile = nil
  end
  return sourceProfile
end

local function GetSourceProfiles()
  local current = Addon.db:GetCurrentProfile()
  local values = {}
  for _, name in ipairs(Addon.db:GetProfiles({})) do
    if name ~= current then values[name] = name end
  end
  return values
end

local function Confirm(title, text, yesText, sourceName)
  local chosen, names = {}, {}
  for _, module in ipairs(MODULES) do
    if chosenModules[module.key] then
      chosen[module.key] = true
      names[#names + 1] = GetModuleName(module)
    end
  end

  Addon:PUI_ConfirmAction({
    title = title,
    text = text .. "\n\n" .. table.concat(names, ", ")
      .. "\n\nThis also replaces anything you made there, such as custom trackers, auras and extra windows. You can't undo this.",
    yesText = yesText,
    reloadUI = true,
    onYes = function() ReplaceOnReload(chosen, sourceName) end,
  })
end

function ModuleSettings.GetOptions()
  local rows = ns.OptionsUtil.CustomRows
  local names, order = {}, {}
  for index, module in ipairs(MODULES) do
    names[module.key] = GetModuleName(module)
    order[index] = module.key
  end

  return {
    type = "group",
    name = "Copy or reset modules",
    order = 4,
    args = {
      description = {
        type = "description", order = 1, fontSize = "medium",
        name = "Choose one or more modules, then copy their settings from another profile or reset them. Positions are included. The rest of this profile stays the same.",
      },
      modules = rows:Multiselect("modules", {
        name = "Modules", order = 2, values = names, sorting = order,
        read = function(_, key) return chosenModules[key] end,
        write = function(_, key, chosen) chosenModules[key] = chosen or nil end,
      }),
      source = rows:Select("source", {
        name = "Copy from", order = 3, values = GetSourceProfiles,
        disabled = function() return next(GetSourceProfiles()) == nil end,
        read = GetSourceProfile,
        write = function(_, name) sourceProfile = name end,
      }),
      copy = {
        type = "execute", name = "Copy to this profile", order = 4,
        disabled = function() return next(chosenModules) == nil or not GetSourceProfile() end,
        func = function()
          local name = GetSourceProfile()
          Confirm("Copy modules", "Copy these modules from '" .. name .. "' to the current profile and reload the UI?",
            "Copy and reload", name)
        end,
      },
      reset = {
        type = "execute", name = "Reset to defaults", order = 5,
        disabled = function() return next(chosenModules) == nil end,
        func = function()
          Confirm("Reset modules", "Reset these modules in the current profile and reload the UI?", "Reset and reload")
        end,
      },
      status = {
        type = "description", order = 6,
        name = "Settings saved per character, such as Blizzard's own Cooldown Manager layouts, and the UI scale don't change.",
      },
    },
  }
end
