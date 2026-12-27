local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local Addon = ns.Addon
local Cooldowns = ns.Modules.CooldownManager
local AuraWidget = ns.AuraWidget
local Options = ns.PCMOptions
local P = ns.Pleebug:DropIn({})
local Config = ns.PCMConfig
local _PCM_RefreshPreview = Config.RefreshPreview

local GetNumSpecializations = GetNumSpecializations
local GetSpecializationInfo = GetSpecializationInfo
if ns.Client.IsForever then
  GetNumSpecializations = ns.Client.GetNumSpecializations
  GetSpecializationInfo = C_SpecializationInfo.GetSpecializationInfo
end

local function _PCM_GetNextCustomBarID(root)
  local nextId = 1
  for id in pairs(root) do
    if id >= nextId then
      nextId = id + 1
    end
  end
  return nextId
end

local function _PCM_MakeUniqueCustomBarLabel(root, base)
  local used = {}
  for _, entry in pairs(root) do
    if entry.label then
      used[entry.label] = true
    end
  end

  if not used[base] then
    return base
  end

  local suffix = 2
  while used[base .. " " .. suffix] do
    suffix = suffix + 1
  end
  return base .. " " .. suffix
end

local function _PCM_GetPlayerClassColor()
  local color = RAID_CLASS_COLORS[select(2, UnitClass("player"))]
  return color.r, color.g, color.b
end

local function _PCM_CreateNewSpellBar(draft)
  local CM = Cooldowns
  local root = CM:GetSpellBarsDB()
  local nextId = _PCM_GetNextCustomBarID(root)
  local cr, cg, cb = _PCM_GetPlayerClassColor()

  local cfg = CM.NormalizeSpellBarEntry({
    id = nextId,
    label = _PCM_MakeUniqueCustomBarLabel(
      root,
      (draft.presentation == "BUTTON" and "Cooldown Button " or "Cooldown Bar ") .. nextId
    ),
    enabled = true,
    presentation = draft.presentation == "BUTTON" and "BUTTON" or "BAR",
    icon = draft.presentation == "BUTTON" and draft.icon or nil,
    specAssignments = {
      [CM:GetCurrentSpecializationID()] = { enabled = true },
    },
    mode = "cooldown",
    direction = "fill",
    width = draft.width,
    height = draft.height,
    texture = "Pleebar",
    showIcon = draft.showBarIcon ~= false,
    useClassColor = true,
    barColor = { cr, cg, cb, 1 },
    fontSize = 14,
  }, nextId)

  root[nextId] = cfg

  CM:Enable()
  CM:SpellBars_Rebuild()

  return nextId, cfg
end

local function _PCM_CreateNewChargeCooldownBar(draft)
  local CM = Cooldowns
  local root = CM:GetCooldownStackBarsDB()
  local nextId = _PCM_GetNextCustomBarID(root)
  local cr, cg, cb = _PCM_GetPlayerClassColor()

  local cfg = CM.NormalizeCooldownStackBarEntry({
    id = nextId,
    label = _PCM_MakeUniqueCustomBarLabel(
      root,
      (draft.presentation == "BUTTON" and "Charge Button " or "Charge Bar ") .. nextId
    ),
    enabled = true,
    presentation = draft.presentation == "BUTTON" and "BUTTON" or "BAR",
    icon = draft.presentation == "BUTTON" and draft.icon or nil,
    specAssignments = {
      [CM:GetCurrentSpecializationID()] = { enabled = true },
    },
    width = draft.width,
    height = draft.height,
    texture = "Pleebar",
    showIcon = draft.showBarIcon ~= false,
    useClassColor = true,
    barColor = { cr, cg, cb, 1 },
    font = "PleebUI",
    showSlotBorder = true,
    slotBorderThickness = 2,
    slotBorderColor = { 0.20, 0.20, 0.24, 1.00 },
  }, nextId)

  root[nextId] = cfg

  CM:Enable()
  CM:CooldownStackBars_Rebuild()

  return nextId, cfg
end

local function _PCM_GetCustomBarsRootLists()
  local API = ns.Modules.PCM_BB
  return Cooldowns, API, Cooldowns:GetSpellBarsDB(), Cooldowns:GetCooldownStackBarsDB(), API.GetStackBarsDB()
end

local function _PCM_GetCustomBarNodeLabel(kind, id, cfg)
  local label = Cooldowns.GetCustomBarDisplayName(cfg)
  local previewKind
  if cfg and cfg.presentation == "BUTTON" then
    previewKind = "ICON"
  elseif kind == "chargeSpell" then
    previewKind = "CHARGE"
  elseif cfg and cfg.kind == "stack" then
    previewKind = "STACK"
  else
    previewKind = "DURATION"
  end

  Cooldowns.NormalizeSpecAssignments(cfg)

  local assignment = Cooldowns.GetCurrentSpecAssignment(cfg)
  if not (assignment and assignment.spellID) then
    local assignments = cfg.specAssignments

    for specIndex = 1, GetNumSpecializations() do
      local specID = GetSpecializationInfo(specIndex)
      local candidate = assignments[specID]
      if candidate and candidate.spellID then
        assignment = candidate
        break
      end
    end
  end

  local spellID = assignment and assignment.spellID
  local icon = spellID and (C_Spell.GetSpellTexture(spellID) or assignment.spellIcon) or nil
  icon = icon or 134400
  if assignment and spellID then
    assignment.spellIcon = icon
  end

  return string.format(
    "|T%s:16:16:0:0|t |c00000000PUI_PCM_TRACKER:%s|r %s",
    tostring(icon),
    previewKind,
    tostring(label)
  )
end

local _PCM_RefreshCustomBarsOptionsTree
local _PCM_BuildCustomBarsTreeNodes

local function _PCM_GetCustomBarsTargetPath(targetKey)
  if targetKey then
    local nodes = _PCM_BuildCustomBarsTreeNodes(false)
    if nodes[targetKey] then
      return { "CooldownManager", "customTrackers", targetKey }
    end

    local unavailable = nodes.__disabledNotLoaded
    if unavailable and unavailable.args[targetKey] then
      return { "CooldownManager", "customTrackers", "__disabledNotLoaded", targetKey }
    end
  end

  return { "CooldownManager", "customTrackers" }
end

local _PCMValueCache = {}

local function _PCM_RefreshCustomTrackerOptions(targetKey)
  wipe(_PCMValueCache)

  local targetPath = _PCM_GetCustomBarsTargetPath(targetKey)
  local activePath = ns._PUIActiveOptionsPath
  if targetKey and targetPath[#targetPath] == targetKey
    and activePath and activePath[1] == "CooldownManager" and activePath[2] == "customTrackers"
  then
    local trackerIndex = activePath[3] == "__disabledNotLoaded" and 4 or 3
    if activePath[trackerIndex] == targetKey then
      for index = trackerIndex + 1, #activePath do
        targetPath[#targetPath + 1] = activePath[index]
      end
    end
  end
  Addon:NotifyOptionsTreeChanged("CooldownManager", targetPath)
end

local function _PCM_GetSpellBarById(id)
  local cfg = Cooldowns:GetSpellBarsDB()[id]
  if cfg then
    Cooldowns.NormalizeSpellBarEntry(cfg, id)
  end
  return cfg
end

local function _PCM_GetSpecializations()
  local specs = {}

  for specIndex = 1, GetNumSpecializations() do
    local specID, name, _, icon = GetSpecializationInfo(specIndex)
    specs[#specs + 1] = {
      index = specIndex,
      id = specID,
      name = name,
      icon = icon,
    }
  end

  return specs
end

local function _PCM_GetSpecAssignment(cfg, specID)
  return cfg and cfg.specAssignments[specID] or nil
end

local function _PCM_SaveTrackedSpellIdentity(cfg, specID, spellID)
  Cooldowns.NormalizeSpecAssignments(cfg)

  local assignments = cfg.specAssignments
  local assignment = assignments[specID]

  if not assignment then
    assignment = { enabled = true }
    assignments[specID] = assignment
  end

  spellID = tonumber(spellID)
  if not spellID or spellID <= 0 then
    assignment.spellID = nil
    assignment.spellName = nil
    assignment.spellIcon = nil
  else
    assignment.spellID = spellID
    assignment.spellName = C_Spell.GetSpellName(spellID)
    assignment.spellIcon = C_Spell.GetSpellTexture(spellID)
  end

  Cooldowns.NormalizeSpecAssignments(cfg)
end

function ns.PCM_ApplyInstallerDraft(cfg, draft)
  local icon = draft.icon
  icon.readyAlpha = draft.showReady and draft.readyAlpha or 0
  icon.onCooldownAlpha = draft.showCooldown and draft.cooldownAlpha or 0
  icon.desaturateReady = draft.desaturateReady == true
  icon.desaturateCooldown = draft.desaturateCooldown == true
  icon.readyGlowStyle = draft.readyGlowStyle
  icon.cooldownGlowStyle = draft.cooldownGlowStyle
  icon.activeAuraEnabled = (draft.kind == "cooldown" or draft.kind == "charge")
    and draft.showActive == true
  icon.activeAuraAlpha = draft.activeAlpha
  icon.activeAuraDesaturate = draft.desaturateActive == true
  icon.activeAuraGlowStyle = draft.customGlowEnabled == true
    and draft.activeGlowStyle or "NONE"
  icon.combatOnly = draft.combatOnly == true
  icon.visibility = (draft.kind == "duration" or draft.kind == "stack")
    and draft.showOnlyWhenActive == true and "ACTIVE" or "ALWAYS"
  icon.showCount = (draft.kind == "charge" or draft.kind == "stack")
    and icon.showCount ~= false
  icon.showStackStrip = draft.kind == "stack" and draft.addColorShift == true

  cfg.presentation = draft.presentation == "BUTTON" and "BUTTON" or "BAR"
  cfg.hideOutOfCombat = draft.combatOnly == true
  cfg.outOfCombatAlpha = 0
  cfg.showOnlyWhenActive = draft.showOnlyWhenActive == true
  cfg.readyAlpha = draft.showReady and draft.readyAlpha or 0
  cfg.onCooldownAlpha = draft.showCooldown and draft.cooldownAlpha or 0
  cfg.activeAlpha = draft.showActive and draft.activeAlpha or 0
  cfg.desaturateReady = draft.desaturateReady == true
  cfg.desaturateCooldown = draft.desaturateCooldown == true
  cfg.desaturateActive = draft.desaturateActive == true
  cfg.activeAuraEnabled = draft.showActive == true
  cfg.readyGlowStyle = draft.readyGlowStyle
  cfg.cooldownGlowStyle = draft.cooldownGlowStyle
  cfg.activeGlowStyle = draft.customGlowEnabled == true
    and draft.activeGlowStyle or "NONE"
  cfg.activeGlowColor = draft.icon.activeAuraGlowColor
  cfg.buffGlowColor = draft.icon.activeAuraGlowColor
  cfg.buffGlowEnabled = draft.customGlowEnabled == true
    and draft.showActive == true
    and draft.activeGlowStyle ~= nil and draft.activeGlowStyle ~= "NONE"
  cfg.buffGlowThickness = draft.customGlowThickness
  cfg.buffGlowHideViewerIcon = draft.activeAuraHideViewerIcon == true

  if draft.kind == "cooldown" or draft.kind == "charge" then
    cfg.buffGlowSource = draft.activeAuraSource == "CUSTOM" and "CUSTOM" or "CDM"
    cfg.buffGlowSpellID = tonumber(draft.activeAuraSpellID)
  else
    cfg.buffGlowSource = "CDM"
    cfg.buffGlowSpellID = tonumber(draft.spellID)
  end

  if draft.kind == "duration" or draft.kind == "stack" then
    cfg.auraTrackMode = draft.auraTrackMode
    if draft.kind == "duration" then
      cfg.durationSource = draft.durationSource
    end
    cfg.hideViewerIcon = draft.kind == "stack" and draft.hideViewerIcon == true
    cfg.maxStacks = draft.kind == "stack" and draft.maximum or 1
    if draft.kind == "stack" and draft.addColorShift == true then
      AuraWidget.AddStackColorThreshold(cfg, cfg.maxStacks)
    end
  end

  if cfg.presentation == "BUTTON" then
    cfg.icon = draft.icon
  else
    cfg.icon = nil
    cfg.width = draft.width
    cfg.height = draft.height
    cfg.orientation = draft.orientation == "vertical" and "vertical" or "horizontal"
    cfg.fillDirection = draft.fillDirection
    cfg.showText = draft.showText ~= false

    if draft.kind == "cooldown" then
      cfg.direction = draft.barMode == "drain" and "drain" or "fill"
      cfg.texture = draft.texture
      cfg.showIcon = draft.showBarIcon ~= false
    elseif draft.kind == "charge" then
      cfg.durationBarFillMode = draft.barMode == "drain" and "drain" or "fill"
      cfg.texture = draft.texture
      cfg.showIcon = draft.showBarIcon ~= false
    elseif draft.kind == "duration" then
      cfg.durationBarFillMode = draft.barMode == "drain" and "drain" or "fill"
      cfg.durationTexture = draft.texture
      cfg.durationHideIconFrame = draft.showBarIcon ~= true
    else
      cfg.durationBarFillMode = draft.barMode == "drain" and "drain" or "fill"
      cfg.stackTexture = draft.texture
      cfg.showSpellIconNextToBar = draft.showBarIcon ~= false
    end
  end

  local spellID = tonumber(draft.spellID)
  if spellID and spellID > 0 then
    _PCM_SaveTrackedSpellIdentity(cfg, Cooldowns:GetCurrentSpecializationID(), spellID)
  end
end

function ns.PCM_CreateCustomTrackerFromDraft(draft)
  local kind = draft.kind
  if kind == "cooldown" then
    local id, cfg = _PCM_CreateNewSpellBar(draft)
    ns.PCM_ApplyInstallerDraft(cfg, draft)
    Cooldowns.NormalizeSpellBarEntry(cfg, id)
    Cooldowns:SpellBars_Rebuild()
    local key = "spell:" .. tostring(id)
    _PCM_RefreshCustomTrackerOptions(key)
    return key
  end

  if kind == "charge" then
    local id, cfg = _PCM_CreateNewChargeCooldownBar(draft)
    ns.PCM_ApplyInstallerDraft(cfg, draft)
    Cooldowns.NormalizeCooldownStackBarEntry(cfg, id)
    Cooldowns:CooldownStackBars_Rebuild()
    local key = "chargeSpell:" .. tostring(id)
    _PCM_RefreshCustomTrackerOptions(key)
    return key
  end

  local API = ns.Modules.PCM_BB
  local id, cfg
  if kind == "duration" then
    id, cfg = API.CreateNewDurationBar()
  else
    id, cfg = API.CreateNewStackBar()
  end

  ns.PCM_ApplyInstallerDraft(cfg, draft)
  cfg.kind = kind
  local root = API.GetStackBarsDB()
  cfg.label = _PCM_MakeUniqueCustomBarLabel(
    root,
    (kind == "duration" and "Duration " or "Stack ")
      .. (draft.presentation == "BUTTON" and "Button " or "Bar ")
      .. tostring(id)
  )
  API.EnsureStackBarDefaults(cfg, id)
  API.RebuildCustomBars()
  local key = "bb:" .. tostring(id)
  _PCM_RefreshCustomTrackerOptions(key)
  return key
end

local function _PCM_BuildTrackedSpellDropdown(list, sorting, assignment, editable)
  local out = { ["none"] = "-- Select --" }
  local outSorting = { "none" }

  if editable then
    for key, value in pairs(list) do
      if key ~= "none" then
        out[key] = value
      end
    end

    for index = 1, #sorting do
      local key = sorting[index]
      if key ~= "none" and out[key] then
        outSorting[#outSorting + 1] = key
      end
    end
  end

  local spellID = assignment and assignment.spellID
  if not spellID then
    return out, outSorting
  end

  local key = tostring(spellID)
  if out[key] then
    return out, outSorting
  end

  local resolvedName = C_Spell.GetSpellName(spellID)
  local resolvedIcon = C_Spell.GetSpellTexture(spellID)
  local name = resolvedName or assignment.spellName or ("Spell " .. key)
  local icon = resolvedIcon or assignment.spellIcon

  if resolvedName then
    assignment.spellName = resolvedName
  end
  if resolvedIcon then
    assignment.spellIcon = resolvedIcon
  end

  local label = name .. " (" .. key .. ")"
  if icon then
    label = string.format("|T%s:16:16:0:0|t %s", tostring(icon), label)
  end

  out[key] = "|cff808080" .. label .. "|r"
  outSorting[#outSorting + 1] = key
  return out, outSorting
end

local function _PCM_IsSpecializationEnabled(cfg, specID)
  local assignment = _PCM_GetSpecAssignment(cfg, specID)
  return assignment and assignment.enabled ~= false or false
end

local function _PCM_SetSpecializationEnabled(cfg, specID, enabled)
  Cooldowns.NormalizeSpecAssignments(cfg)

  local assignments = cfg.specAssignments
  local assignment = assignments[specID]
  local currentlyEnabled = assignment and assignment.enabled ~= false or false

  if enabled ~= true and currentlyEnabled then
    local enabledCount = 0
    for _, spec in ipairs(_PCM_GetSpecializations()) do
      local other = assignments[spec.id]
      if other and other.enabled ~= false then
        enabledCount = enabledCount + 1
      end
    end

    if enabledCount <= 1 then
      return false
    end
  end

  if not assignment then
    assignment = {}
    assignments[specID] = assignment
  end

  assignment.enabled = enabled == true
  Cooldowns.NormalizeSpecAssignments(cfg)
  return true
end

local function _PCM_BuildSpecializationSpellGroup(GetCfg, GetSpellList, OnChanged, order)
  local specs = _PCM_GetSpecializations()
  local rows = {
    help = {
      type = "description",
      name = "Choose which specializations use this bar, then select a spell for each.",
      order = 1,
    },
    enabled = {
      type = "group",
      name = "Specializations",
      inline = true,
      order = 10,
      args = {},
    },
    spells = {
      type = "group",
      name = "Spell assignments",
      inline = true,
      order = 20,
      args = {},
    },
  }

  local function BuildEnabledOption(spec)
    local specID = spec.id
    local specName = spec.name
    local specIcon = spec.icon
    local optionName = specName

    if specIcon then
      optionName = string.format("|T%s:16:16:0:0|t %s", tostring(specIcon), specName)
    end

    if Cooldowns:GetCurrentSpecializationID() == specID then
      optionName = optionName .. " |cffffff00(Current)|r"
    end

    return {
      type = "toggle",
      name = optionName,
      order = spec.index,
      get = function()
        local cfg = GetCfg()
        return cfg and _PCM_IsSpecializationEnabled(cfg, specID) or false
      end,
      set = function(_, value)
        local cfg = GetCfg()
        if not cfg then return end

        if _PCM_SetSpecializationEnabled(cfg, specID, value) then
          OnChanged()
        end
      end,
    }
  end

  local function BuildSpellOption(spec)
    local specID = spec.id
    local specName = spec.name

    local function GetDropdownData()
      local cfg = GetCfg()
      local assignment = cfg and _PCM_GetSpecAssignment(cfg, specID) or nil
      local editable = cfg and _PCM_IsSpecializationEnabled(cfg, specID)
      local list, sorting

      if editable then
        list, sorting = GetSpellList(cfg)
      end

      return _PCM_BuildTrackedSpellDropdown(list, sorting, assignment, editable)
    end

    return {
      type = "select",
      name = "Tracked spell",
      order = spec.index,
      disabled = function()
        local cfg = GetCfg()
        return not (cfg and _PCM_IsSpecializationEnabled(cfg, specID))
      end,
      desc = function()
        local cfg = GetCfg()
        if not (cfg and _PCM_IsSpecializationEnabled(cfg, specID)) then
          return "Enable " .. specName .. " to use this specialization."
        end

        return "You can select any available Cooldown Manager spell, even if it is not currently shown there. Shown spells are listed first; spells not currently shown are grey."
      end,
      values = function()
        local values = GetDropdownData()
        return values
      end,
      sorting = function()
        local _, sorting = GetDropdownData()
        return sorting
      end,
      get = function()
        local cfg = GetCfg()
        local assignment = cfg and _PCM_GetSpecAssignment(cfg, specID) or nil
        return assignment and assignment.spellID and tostring(assignment.spellID) or "none"
      end,
      set = function(_, key)
        local cfg = GetCfg()
        if not cfg then return end

        local spellID = nil
        key = tostring(key or "none")
        if key ~= "none" then
          spellID = tonumber(key)
        end

        _PCM_SaveTrackedSpellIdentity(cfg, specID, spellID)
        OnChanged()
      end,
    }
  end

  for _, spec in ipairs(specs) do
    rows.enabled.args["spec_" .. tostring(spec.id)] = BuildEnabledOption(spec)
    rows.spells.args["spec_" .. tostring(spec.id)] = BuildSpellOption(spec)
  end

  return {
    type = "group",
    name = "Spell picker",
    order = order,
    inline = true,
    args = rows,
  }
end

local function _PCM_GetCustomBarSpellList(kind)
  local cache = _PCMValueCache
  cache.customBarSpellLists = cache.customBarSpellLists or {}

  local cached = cache.customBarSpellLists[kind]
  if cached then
    return cached.values, cached.sorting
  end

  local values, sorting = Cooldowns:GetCustomBarSpellDropdown(kind)
  cached = {
    values = values,
    sorting = sorting,
  }
  cache.customBarSpellLists[kind] = cached
  return values, sorting
end

local TEXT_ANCHOR_VALUES = {
  CENTER = "Center",
  TOP = "Top",
  BOTTOM = "Bottom",
  LEFT = "Left",
  RIGHT = "Right",
  TOPLEFT = "Top left",
  TOPRIGHT = "Top right",
  BOTTOMLEFT = "Bottom left",
  BOTTOMRIGHT = "Bottom right",
}

-- Refresh kinds for the option builders of the custom trackers.
local REFRESH_STYLE = { presentation = true }
local REFRESH_LAYOUT = { presentation = true, layout = true }
local REFRESH_VISIBILITY = { visibility = true }
local REFRESH_TRACKER = {}
local REFRESH_STACK_ORDER = {}

local function _PCM_IsAuraTracker(cfg)
  return cfg.kind == "duration" or cfg.kind == "stack"
end

local function _PCM_IsButtonTracker(cfg)
  return cfg.presentation == "BUTTON"
end

local function _PCM_IsSpellBarLoaded(cfg)
  if cfg.enabled == false then
    return false
  end

  Cooldowns.NormalizeSpecAssignments(cfg)

  local spellID = Cooldowns.GetTrackedSpellIDForCurrentSpec(cfg)
  if not spellID then
    return false
  end

  if cfg.forceShow == true then
    return true
  end

  return Cooldowns.DoesPlayerKnowSavedSpell(spellID) == true
end

local function _PCM_IsChargeCooldownBarLoaded(cfg)
  if cfg.enabled == false then
    return false
  end

  Cooldowns.NormalizeSpecAssignments(cfg)

  local spellID = Cooldowns.GetTrackedSpellIDForCurrentSpec(cfg)
  if not spellID then
    return false
  end

  return Cooldowns.DoesPlayerKnowSavedSpell(spellID) == true
end

local function _PCM_IsBuffBarLoaded(cfg)
  if cfg.enabled == false then
    return false
  end

  Cooldowns.NormalizeSpecAssignments(cfg)
  return ns.Modules.PCM_BB.IsTrackedSpellAvailable(cfg) == true
end

local function _PCM_SortedCustomBarIds(root)
  local ids = {}
  for id in pairs(root) do
    ids[#ids + 1] = id
  end

  table.sort(ids, function(a, b)
    local ea = root[a]
    local eb = root[b]
    local la = Cooldowns.GetCustomBarDisplayName(ea)
    local lb = Cooldowns.GetCustomBarDisplayName(eb)
    if la == lb then
      return tostring(a) < tostring(b)
    end
    return la < lb
  end)

  return ids
end

_PCM_BuildCustomBarsTreeNodes = function(buildLeaves)
  local out = {}
  local unavailableArgs = {
    help = {
      type = "description",
      name = "These trackers are disabled, unavailable in the current specialization, or not enabled for this specialization.",
      order = 1,
    },
  }

  local _, _, spellRoot, chargeRoot, stackRoot = _PCM_GetCustomBarsRootLists()

  local loadedOrder = 2
  local unavailableOrder = 2
  local unavailableCount = 0

  local function AddNode(kind, id, cfg, loaded, buildArgs)
    local key = kind .. ":" .. tostring(id)
    local name = _PCM_GetCustomBarNodeLabel(kind, id, cfg)

    if not loaded then
      name = "|cff808080" .. name .. "|r"
    end

    local activePath = ns._PUIActiveOptionsPath or {}
    local selectedKey = activePath[3] == "__disabledNotLoaded" and activePath[4] or activePath[3]
    local nodeArgs = buildLeaves ~= false and selectedKey == key
      and Options:BuildSections(buildArgs(id), { customTracker = true, auraTracker = cfg.kind == "duration" or cfg.kind == "stack" }) or {}

    local node = {
      type = "group",
      name = name,
      childGroups = "tab",
      arg = { puiSingleRowTabs = true },
      args = nodeArgs,
    }

    if loaded then
      node.order = loadedOrder
      loadedOrder = loadedOrder + 1
      out[key] = node
    else
      node.order = unavailableOrder
      unavailableOrder = unavailableOrder + 1
      unavailableArgs[key] = node
      unavailableCount = unavailableCount + 1
    end
  end

  for _, id in ipairs(_PCM_SortedCustomBarIds(spellRoot)) do
    AddNode("spell", id, spellRoot[id], _PCM_IsSpellBarLoaded(spellRoot[id]), Config.BuildSpellBarLeafArgs)
  end

  for _, id in ipairs(_PCM_SortedCustomBarIds(chargeRoot)) do
    AddNode("chargeSpell", id, chargeRoot[id], _PCM_IsChargeCooldownBarLoaded(chargeRoot[id]), Config.BuildChargeCooldownBarLeafArgs)
  end

  for _, id in ipairs(_PCM_SortedCustomBarIds(stackRoot)) do
    AddNode("bb", id, stackRoot[id], _PCM_IsBuffBarLoaded(stackRoot[id]), Config.BuildBuffBarLeafArgs)
  end

  if unavailableCount > 0 then
    out.__disabledNotLoaded = {
      type = "group",
      name = "Unavailable trackers",
      order = loadedOrder,
      childGroups = "tree",
      args = unavailableArgs,
    }
  end

  if loadedOrder == 2 and unavailableCount == 0 then
    out.__empty = {
      type = "group",
      name = "No custom trackers yet",
      order = 1,
      args = {
        help = {
          type = "description",
          name = "Click Create custom tracker to begin.",
          order = 1,
        },
      },
    }
  end

  return out
end

_PCM_RefreshCustomBarsOptionsTree = function()
  wipe(_PCMValueCache)
  Addon:InvalidateOptionsRender("CooldownManager")
end

function ns.PCM_RefreshCustomBarsOptionsAfterSpecializationChange()
  local activePath = ns._PUIActiveOptionsPath
  if not activePath
    or activePath[1] ~= "CooldownManager"
    or activePath[2] ~= "customTrackers"
  then
    _PCM_RefreshCustomBarsOptionsTree()
    _PCM_RefreshPreview()
    return
  end

  local targetKey = activePath[#activePath]
  if targetKey == "customTrackers" or targetKey == "__disabledNotLoaded" then
    targetKey = nil
  end

  _PCM_RefreshCustomTrackerOptions(targetKey)
  _PCM_RefreshPreview()
end

local function _PCM_BuildCustomBarsManagerArgs(buildContent)
  local args = {}

  if buildContent ~= false then
    args.create_controls = {
      type = "group",
      name = "Create custom tracker",
      inline = true,
      order = 1,
      args = {
        description = {
          type = "description",
          name = "Build a button or bar in a guided setup with a live state preview.",
          order = 1,
        },
        createButton = {
          type = "execute",
          name = function()
            return ns.PCMCustomTrackerInstaller:HasDraft()
              and "Resume custom tracker" or "Create custom tracker"
          end,
          desc = "Open the guided tracker installer.",
          order = 2,
          width = 1.5,
          func = function()
            ns.PCMCustomTrackerInstaller:Open()
          end,
        },
      },
    }
  end

  local barArgs = _PCM_BuildCustomBarsTreeNodes(buildContent ~= false)
  for key, value in pairs(barArgs) do
    args[key] = value
  end

  return args
end
_PCM_GetNextCustomBarID = P:Def('_PCM_GetNextCustomBarID', _PCM_GetNextCustomBarID)
_PCM_MakeUniqueCustomBarLabel = P:Def('_PCM_MakeUniqueCustomBarLabel', _PCM_MakeUniqueCustomBarLabel)
_PCM_GetPlayerClassColor = P:Def('_PCM_GetPlayerClassColor', _PCM_GetPlayerClassColor)
_PCM_CreateNewSpellBar = P:Def('_PCM_CreateNewSpellBar', _PCM_CreateNewSpellBar)
_PCM_CreateNewChargeCooldownBar = P:Def('_PCM_CreateNewChargeCooldownBar', _PCM_CreateNewChargeCooldownBar)
_PCM_GetCustomBarsRootLists = P:Def('_PCM_GetCustomBarsRootLists', _PCM_GetCustomBarsRootLists)
_PCM_GetCustomBarNodeLabel = P:Def('_PCM_GetCustomBarNodeLabel', _PCM_GetCustomBarNodeLabel)
_PCM_GetCustomBarsTargetPath = P:Def('_PCM_GetCustomBarsTargetPath', _PCM_GetCustomBarsTargetPath)
_PCM_RefreshCustomTrackerOptions = P:Def('_PCM_RefreshCustomTrackerOptions', _PCM_RefreshCustomTrackerOptions)
_PCM_GetSpellBarById = P:Def('_PCM_GetSpellBarById', _PCM_GetSpellBarById)
_PCM_GetSpecializations = P:Def('_PCM_GetSpecializations', _PCM_GetSpecializations)
_PCM_GetSpecAssignment = P:Def('_PCM_GetSpecAssignment', _PCM_GetSpecAssignment)
_PCM_SaveTrackedSpellIdentity = P:Def('_PCM_SaveTrackedSpellIdentity', _PCM_SaveTrackedSpellIdentity)
_PCM_BuildTrackedSpellDropdown = P:Def('_PCM_BuildTrackedSpellDropdown', _PCM_BuildTrackedSpellDropdown)
_PCM_IsSpecializationEnabled = P:Def('_PCM_IsSpecializationEnabled', _PCM_IsSpecializationEnabled)
_PCM_SetSpecializationEnabled = P:Def('_PCM_SetSpecializationEnabled', _PCM_SetSpecializationEnabled)
_PCM_BuildSpecializationSpellGroup = P:Def('_PCM_BuildSpecializationSpellGroup', _PCM_BuildSpecializationSpellGroup)
_PCM_GetCustomBarSpellList = P:Def('_PCM_GetCustomBarSpellList', _PCM_GetCustomBarSpellList)
_PCM_IsSpellBarLoaded = P:Def('_PCM_IsSpellBarLoaded', _PCM_IsSpellBarLoaded)
_PCM_IsChargeCooldownBarLoaded = P:Def('_PCM_IsChargeCooldownBarLoaded', _PCM_IsChargeCooldownBarLoaded)
_PCM_IsBuffBarLoaded = P:Def('_PCM_IsBuffBarLoaded', _PCM_IsBuffBarLoaded)
  Cooldowns.IsSpellBarLoaded = _PCM_IsSpellBarLoaded
  Cooldowns.IsChargeCooldownBarLoaded = _PCM_IsChargeCooldownBarLoaded
  Cooldowns.IsBuffBarLoaded = _PCM_IsBuffBarLoaded
_PCM_SortedCustomBarIds = P:Def('_PCM_SortedCustomBarIds', _PCM_SortedCustomBarIds)
_PCM_BuildCustomBarsManagerArgs = P:Def('_PCM_BuildCustomBarsManagerArgs', _PCM_BuildCustomBarsManagerArgs)
_PCM_BuildCustomBarsTreeNodes = P:Def('_PCM_BuildCustomBarsTreeNodes', _PCM_BuildCustomBarsTreeNodes)
_PCM_RefreshCustomBarsOptionsTree = P:Def('_PCM_RefreshCustomBarsOptionsTree', _PCM_RefreshCustomBarsOptionsTree)
ns.PCM_RefreshCustomBarsOptionsAfterSpecializationChange = P:Def('ns.PCM_RefreshCustomBarsOptionsAfterSpecializationChange', ns.PCM_RefreshCustomBarsOptionsAfterSpecializationChange)

Config.GetPlayerClassColor = _PCM_GetPlayerClassColor
Config.GetCustomBarsRootLists = _PCM_GetCustomBarsRootLists
Config.ValueCache = _PCMValueCache
Config.RefreshCustomTrackerOptions = _PCM_RefreshCustomTrackerOptions
Config.GetSpellBarById = _PCM_GetSpellBarById
Config.BuildSpecializationSpellGroup = _PCM_BuildSpecializationSpellGroup
Config.GetCustomBarSpellList = _PCM_GetCustomBarSpellList
Config.TEXT_ANCHOR_VALUES = TEXT_ANCHOR_VALUES
Config.REFRESH_STYLE = REFRESH_STYLE
Config.REFRESH_LAYOUT = REFRESH_LAYOUT
Config.REFRESH_VISIBILITY = REFRESH_VISIBILITY
Config.REFRESH_TRACKER = REFRESH_TRACKER
Config.REFRESH_STACK_ORDER = REFRESH_STACK_ORDER
Config.IsAuraTracker = _PCM_IsAuraTracker
Config.IsButtonTracker = _PCM_IsButtonTracker
Config.BuildCustomBarsManagerArgs = _PCM_BuildCustomBarsManagerArgs
