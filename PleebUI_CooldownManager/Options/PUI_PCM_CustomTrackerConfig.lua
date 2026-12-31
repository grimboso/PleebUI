local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local Addon = ns.Addon
local Cooldowns = ns.Modules.CooldownManager
local AuraWidget = ns.AuraWidget
local Options = ns.PCMOptions
local P = ns.Pleebug:DropIn({})
local OptionsUtil = ns.OptionsUtil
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
  ns.PCMCustomBars.CooldownBars:Rebuild()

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
  ns.PCMCustomBars.ChargeBars:Rebuild()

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
  local auraKind = draft.kind == "duration" or draft.kind == "stack"
  icon.visibility = auraKind and draft.showOnlyWhenMissing == true and "INACTIVE"
    or auraKind and draft.showOnlyWhenActive == true and "ACTIVE"
    or "ALWAYS"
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
    cfg.autoMaxStacks = draft.kind == "stack" and draft.autoMaximum or nil
    if cfg.autoMaxStacks and draft.spellID then
      local _, spellIDs = Cooldowns:ResolveCustomBarAuraEntry(draft.spellID)
      cfg.maxStacks = ns.Modules.PCM_BB.GetDetectedMaxStacks(draft.spellID, spellIDs or {}) or cfg.maxStacks
    end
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
    ns.PCMCustomBars.CooldownBars:Rebuild()
    local key = "spell:" .. tostring(id)
    _PCM_RefreshCustomTrackerOptions(key)
    return key
  end

  if kind == "charge" then
    local id, cfg = _PCM_CreateNewChargeCooldownBar(draft)
    ns.PCM_ApplyInstallerDraft(cfg, draft)
    Cooldowns.NormalizeCooldownStackBarEntry(cfg, id)
    ns.PCMCustomBars.ChargeBars:Rebuild()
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

  local assignments = OptionsUtil.NewBuilder({ Get = GetCfg, Changed = OnChanged })

  local function BuildEnabledOption(spec)
    local specID = spec.id
    local optionName = spec.name
    if spec.icon then
      optionName = string.format("|T%s:16:16:0:0|t %s", tostring(spec.icon), spec.name)
    end
    if Cooldowns:GetCurrentSpecializationID() == specID then
      optionName = optionName .. " |cffffff00(Current)|r"
    end

    return assignments:Toggle("specAssignments", {
      name = optionName,
      order = spec.index,
      read = function(cfg) return _PCM_IsSpecializationEnabled(cfg, specID) end,
      write = function(cfg, enabled) _PCM_SetSpecializationEnabled(cfg, specID, enabled) end,
    })
  end

  local function BuildSpellOption(spec)
    local specID = spec.id

    local function IsEnabled(cfg)
      return cfg and _PCM_IsSpecializationEnabled(cfg, specID)
    end

    local function GetDropdownData(cfg)
      local assignment = cfg and _PCM_GetSpecAssignment(cfg, specID) or nil
      local editable = IsEnabled(cfg)
      local list, sorting
      if editable then
        list, sorting = GetSpellList(cfg)
      end
      return _PCM_BuildTrackedSpellDropdown(list, sorting, assignment, editable)
    end

    return assignments:Select("specAssignments", {
      name = "Tracked spell",
      order = spec.index,
      disabled = function(cfg) return not IsEnabled(cfg) end,
      desc = function(cfg)
        if not IsEnabled(cfg) then
          return "Enable " .. spec.name .. " to use this specialization."
        end
        return "You can select any available Cooldown Manager spell, even if it is not currently shown there. Shown spells are listed first; spells not currently shown are grey."
      end,
      values = function(cfg) return (GetDropdownData(cfg)) end,
      sorting = function(cfg) return (select(2, GetDropdownData(cfg))) end,
      default = "none",
      read = function(cfg)
        local assignment = _PCM_GetSpecAssignment(cfg, specID)
        return assignment and assignment.spellID and tostring(assignment.spellID) or nil
      end,
      write = function(cfg, key) _PCM_SaveTrackedSpellIdentity(cfg, specID, tonumber(key)) end,
    })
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
    AddNode("spell", id, spellRoot[id], ns.PCMCustomBars.CooldownBars.IsLoaded(spellRoot[id]), Config.BuildSpellBarLeafArgs)
  end

  for _, id in ipairs(_PCM_SortedCustomBarIds(chargeRoot)) do
    AddNode("chargeSpell", id, chargeRoot[id], ns.PCMCustomBars.ChargeBars.IsLoaded(chargeRoot[id]), Config.BuildChargeCooldownBarLeafArgs)
  end

  for _, id in ipairs(_PCM_SortedCustomBarIds(stackRoot)) do
    AddNode("bb", id, stackRoot[id], Cooldowns.IsBuffBarLoaded(stackRoot[id]), Config.BuildBuffBarLeafArgs)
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
Config.REFRESH_STYLE = REFRESH_STYLE
Config.REFRESH_LAYOUT = REFRESH_LAYOUT
Config.REFRESH_VISIBILITY = REFRESH_VISIBILITY
Config.REFRESH_TRACKER = REFRESH_TRACKER
Config.REFRESH_STACK_ORDER = REFRESH_STACK_ORDER
Config.IsAuraTracker = _PCM_IsAuraTracker
Config.IsButtonTracker = _PCM_IsButtonTracker
Config.BuildCustomBarsManagerArgs = _PCM_BuildCustomBarsManagerArgs
local Glow = ns.Glow
local _PCM_AddRefreshGlowOptions = Config.AddRefreshGlowOptions

-- The glow is saved as <field>Style, <field>Color and <field>Design.
local function _PCM_AddStateGlowOptions(args, options, field, order, spec)
  local styleKey, colorKey, designKey = field .. "Style", field .. "Color", field .. "Design"
  local optionPrefix = spec.optionPrefix or field
  local colorOrder = order + (spec.orderStep or 1)

  local function IsOff(settings)
    return settings[styleKey] == "NONE"
  end

  args[spec.styleOption or styleKey] = options:Select(styleKey, {
    name = spec.name,
    order = order,
    values = Glow.GetStyleValues(true),
    hidden = spec.hidden,
    read = function(settings) return Glow.ResolveStyle(settings[styleKey], settings[designKey]) end,
    write = function(settings, value)
      settings[styleKey], settings[designKey] = Glow.StoreStyle(value, settings[designKey])
    end,
  })
  args[optionPrefix .. "Color"] = options:Color(colorKey, {
    name = spec.name .. " color",
    order = colorOrder,
    hidden = spec.hideColorWhenOff and function(settings)
      return IsOff(settings) or spec.hidden ~= nil and spec.hidden(settings)
    end or nil,
    disabled = function(settings)
      return IsOff(settings) or Glow.UsesBlizzardColor(settings[styleKey], settings[designKey])
    end,
  })
  Glow.AddDesignOptions(args, optionPrefix, colorOrder + 0.1, {
    GetStyle = function()
      local settings = options.owner.Get()
      if not settings or spec.hidden and spec.hidden(settings) then return "NONE" end
      return settings[styleKey]
    end,
    GetDesign = function() return options:GetValue(designKey) end,
    SetDesign = function(design) options:SetValue(designKey, design) end,
    GetColor = function() return options:GetValue(colorKey) end,
    SetColor = function(color) options:SetValue(colorKey, color) end,
    GetThickness = spec.GetThickness,
    SetThickness = spec.SetThickness,
  })
end

-- Lets the user pick the buff that marks a tracker as active.
local function _PCM_AddActiveBuffOptions(args, options, keys, order, text, hidden)
  args[keys.source] = options:Select("buffGlowSource", {
    name = text.source,
    order = order,
    values = { CDM = "Buff from Cooldown Manager", CUSTOM = text.custom },
    hidden = hidden,
    write = function(cfg, value)
      cfg.buffGlowSource = value
      cfg.buffGlowSpellID = nil
    end,
  })
  args[keys.cooldownManager] = options:Select("buffGlowSpellID", {
    name = "Buff from Cooldown Manager",
    desc = text.cooldownManagerDesc,
    order = order + 0.01,
    values = function() return (_PCM_GetCustomBarSpellList("aura")) end,
    sorting = function() return (select(2, _PCM_GetCustomBarSpellList("aura"))) end,
    hidden = function(cfg) return hidden(cfg) or cfg.buffGlowSource == "CUSTOM" end,
    read = function(cfg) return cfg.buffGlowSpellID and tostring(cfg.buffGlowSpellID) or "none" end,
    write = function(cfg, value) cfg.buffGlowSpellID = tonumber(value) end,
  })
  args[keys.custom] = options:Input("buffGlowSpellID", {
    name = text.custom,
    desc = text.customDesc,
    order = order + 0.01,
    hidden = function(cfg) return hidden(cfg) or cfg.buffGlowSource ~= "CUSTOM" end,
    validate = function(_, value)
      if value == "" then return true end
      local spellID = tonumber(value)
      return spellID and spellID > 0 and spellID == math.floor(spellID) or "Enter a whole spell ID."
    end,
    write = function(cfg, value) cfg.buffGlowSpellID = tonumber(value) end,
  })
end

local function _PCM_BuildCustomIconGroup(GetCfg, RebuildRuntime, kind, order)
  local auraKind = kind == "stack" or kind == "duration"
  local chargeKind = kind == "charge"
  local countKind = chargeKind or kind == "stack"
  local InlineGroup = OptionsUtil.InlineGroup

  local tracker = OptionsUtil.NewBuilder({ Get = GetCfg, Changed = RebuildRuntime })
  -- Bars have no icon settings, so these options are only shown for buttons.
  local options = OptionsUtil.NewBuilder({
    Get = function()
      local cfg = GetCfg()
      return cfg and cfg.icon
    end,
    Changed = RebuildRuntime,
  })

  -- These icons are only visible without the buff, so they have no timer, count or active state.
  local function ShowsMissing(icon)
    return auraKind and icon.visibility == "INACTIVE"
  end

  local function IsActiveHidden(icon)
    return ShowsMissing(icon) or not auraKind and icon.activeAuraEnabled ~= true
  end

  local function IsCfgActiveHidden(cfg)
    return not cfg.icon or IsActiveHidden(cfg.icon)
  end

  local readyArgs = {
    readyAlpha = options:Range("readyAlpha", {
      name = auraKind and "Inactive opacity" or "Ready opacity",
      desc = auraKind and "Opacity while the aura is inactive. Set this to 0 to hide the configured button until the aura appears."
        or chargeKind and "Opacity while all charges are available. Set this to 0 to hide the button while charges are full."
        or "Opacity while the cooldown is ready. Set this to 0 to hide the button while ready.",
      field = ns.PCMFields.customIconOpacity,
      order = 14,
      hidden = function(icon) return icon.visibility == "ACTIVE" end,
    }),
    desaturateReady = options:Toggle("desaturateReady", {
      name = auraKind and "Grayscale while inactive" or "Grayscale while ready",
      order = 16,
      hidden = function(icon) return icon.visibility == "ACTIVE" end,
    }),
  }

  local timerArgs = {
    showSwipe = options:Toggle("showSwipe", { name = "Show timer swipe", order = 20, hidden = ShowsMissing }),
    showDuration = options:Toggle("showDuration", { name = "Show countdown", order = 21, hidden = ShowsMissing }),
  }

  local activeArgs = {
    activeAuraAlpha = options:Range("activeAuraAlpha", {
      name = "Active aura opacity",
      field = ns.PCMFields.customIconOpacity,
      order = 25.2,
      hidden = IsActiveHidden,
    }),
    activeAuraDesaturate = options:Toggle("activeAuraDesaturate", {
      name = "Grayscale while buff is active",
      order = 25.3,
      hidden = IsActiveHidden,
    }),
    activeAuraHideViewerIcon = tracker:Toggle("buffGlowHideViewerIcon", {
      name = auraKind and "Hide tracked buff from Buff Icons" or "Hide glow buff from Buff Icons",
      desc = auraKind
        and "Hide this icon's tracked buff from the Buff Icons group when its active glow is enabled."
        or "Hide the buff selected for the active glow from the Buff Icons group. The cooldown icon stays visible.",
      order = 25.45,
      hidden = function(cfg) return IsCfgActiveHidden(cfg) or cfg.icon.activeAuraGlowStyle == "NONE" end,
    }),
  }
  _PCM_AddStateGlowOptions(activeArgs, options, "activeAuraGlow", 25.4, {
    name = "Active aura glow",
    orderStep = 0.1,
    hidden = IsActiveHidden,
    hideColorWhenOff = true,
    GetThickness = function() return tracker:GetValue("buffGlowThickness") end,
    SetThickness = function(value) tracker:SetValue("buffGlowThickness", value) end,
  })
  _PCM_AddRefreshGlowOptions(activeArgs, 31, {
    Get = function(key) return options:GetValue(key) end,
    Set = function(key, value)
      local icon = options.owner.Get()
      if icon then icon[key] = value end
    end,
    Refresh = RebuildRuntime,
    IsHidden = options:Condition(IsActiveHidden),
  })

  local fontArgs = {
    font = options:Font("font", { name = "Font", order = 60, hidden = ShowsMissing }),
    outline = options:Select("outline", {
      name = "Outline",
      order = 61,
      hidden = ShowsMissing,
      values = function() return OptionsUtil.BuildOutlineValues(false) end,
    }),
  }
  local function AddTextOptions(prefix, sizeKey, label, textOrder)
    fontArgs[sizeKey] = options:FontSize(sizeKey, { name = label .. " font size", order = textOrder, hidden = ShowsMissing })
    fontArgs[prefix .. "Scale"] = options:Range(prefix .. "Scale", { name = label .. " scale", order = textOrder + 1, min = 50, max = 200, hidden = ShowsMissing })
    fontArgs[prefix .. "Anchor"] = options:Anchor(prefix .. "Anchor", { name = label .. " anchor", order = textOrder + 2, hidden = ShowsMissing })
    fontArgs[prefix .. "X"] = options:OffsetX(prefix .. "X", { name = label .. " X", order = textOrder + 3, hidden = ShowsMissing })
    fontArgs[prefix .. "Y"] = options:OffsetY(prefix .. "Y", { name = label .. " Y", order = textOrder + 4, hidden = ShowsMissing })
    fontArgs[prefix .. "Color"] = options:Color(prefix .. "Color", { name = label .. " color", order = textOrder + 5, hidden = ShowsMissing })
  end
  AddTextOptions("durationText", "fontSize", "Countdown", 40)

  local countArgs = {}
  if countKind then
    AddTextOptions("countText", "countFontSize", "Count", 50)
    countArgs.showCount = options:Toggle("showCount", {
      name = chargeKind and "Show charge count" or "Show stack count",
      order = 22,
      hidden = ShowsMissing,
    })
  end

  local cooldownGroup
  if auraKind then
    if countKind then
      activeArgs.showCount = countArgs.showCount
      activeArgs.showStackStrip = options:Toggle("showStackStrip", { name = "Show stack strip", order = 24, hidden = ShowsMissing })
    end
    _PCM_AddStateGlowOptions(readyArgs, options, "readyGlow", 28, {
      name = "Missing glow",
      hidden = function(icon) return not ShowsMissing(icon) end,
      hideColorWhenOff = true,
    })
  else
    timerArgs.timerDisplay = options:Toggle("activeAuraEnabled", {
      name = "Enable buff duration timer",
      desc = "Tracks how long the buff, totem or other effect remains active. Its duration takes priority while active. When it ends, shows the spell cooldown if that timer is enabled.",
      order = 1,
    })
    _PCM_AddActiveBuffOptions(activeArgs, tracker, {
      source = "activeAuraSource",
      cooldownManager = "activeAuraCDM",
      custom = "activeAuraCustom",
    }, 25.11, { source = "Active aura source", custom = "Custom player buff" }, IsCfgActiveHidden)
    _PCM_AddStateGlowOptions(readyArgs, options, "readyGlow", 28, {
      name = chargeKind and "Full-charge glow" or "Ready glow",
      hideColorWhenOff = true,
    })

    local cooldownArgs = countArgs
    cooldownArgs.onCooldownAlpha = options:Range("onCooldownAlpha", {
      name = "On cooldown opacity",
      desc = chargeKind and "Opacity while charges are recharging. Set this to 0 to hide the icon while recharging."
        or "Opacity while the spell is cooling down. Set this to 0 to hide the icon while on cooldown.",
      field = ns.PCMFields.customIconOpacity,
      order = 15,
      hidden = function(icon) return icon.visibility == "INACTIVE" end,
    })
    cooldownArgs.desaturateCooldown = options:Toggle("desaturateCooldown", {
      name = chargeKind and "Grayscale while recharging" or "Grayscale on cooldown",
      order = 17,
      hidden = function(icon) return icon.visibility == "INACTIVE" end,
    })
    _PCM_AddStateGlowOptions(cooldownArgs, options, "cooldownGlow", 26, {
      name = chargeKind and "Recharging glow" or "Cooldown glow",
      hideColorWhenOff = true,
    })
    if chargeKind then
      cooldownArgs.showPips = options:Toggle("showPips", { name = "Show charge pips", order = 23 })
    end
    cooldownGroup = InlineGroup(chargeKind and "When recharging" or "When on CD", 30, cooldownArgs)
  end

  return InlineGroup("Button settings", order, {
    design = InlineGroup("Button Size & Design", 10, {
      size = options:Range("size", { field = ns.PCMFields.customIconSize, order = 10 }),
      visibility = options:Select("visibility", {
        name = "Show icon",
        order = 11,
        values = auraKind and { ALWAYS = "Always", ACTIVE = "While aura is active", INACTIVE = "While aura is missing" }
          or chargeKind and { ALWAYS = "Always", ACTIVE = "While recharging", INACTIVE = "At full charges" }
          or { ALWAYS = "Always", ACTIVE = "While cooling down", INACTIVE = "While ready" },
        write = function(icon, value)
          icon.visibility = value
          -- The inactive look is faded and gray by default, which is easy to miss for a reminder.
          if ShowsMissing(icon) then
            icon.readyAlpha = 100
            icon.desaturateReady = false
          end
        end,
      }),
      combatOnly = options:Toggle("combatOnly", { name = "Only show in combat", order = 12 }),
      outOfCombatAlpha = options:Range("outOfCombatAlpha", {
        name = "Out-of-combat opacity",
        field = ns.PCMFields.customIconOpacity,
        order = 13,
        hidden = function(icon) return icon.combatOnly ~= true end,
      }),
      showTooltip = options:Toggle("showTooltip", { name = "Show tooltips", order = 25, hidden = ShowsMissing }),
      chromeStyle = options:Select("chromeStyle", {
        name = "Icon style",
        order = 30,
        values = { PLEEBUI = "PleebUI", SQUARE = "Square", BLIZZARD = "Blizzard" },
      }),
      borderSize = options:BorderSize("borderSize", { order = 31 }),
      borderColor = options:Color("borderColor", { name = "Border color", order = 32 }),
      backgroundColor = options:Color("backgroundColor", { name = "Background color", order = 33 }),
    }),
    timer = InlineGroup("Timer", 15, timerArgs),
    ready = InlineGroup(auraKind and "When inactive" or chargeKind and "At full charges" or "When ready", 20, readyArgs),
    cooldown = cooldownGroup,
    active = InlineGroup("When Active", 40, activeArgs),
    fonts = InlineGroup("Font Settings", 50, fontArgs),
  }, options:Condition(function() return false end))
end

Config.AddStateGlowOptions = _PCM_AddStateGlowOptions
Config.AddActiveBuffOptions = _PCM_AddActiveBuffOptions
Config.BuildCustomIconGroup = _PCM_BuildCustomIconGroup

local DB = ns.PCM_DBExports
local _PCM_NavigateAfterAceExecute = Config.NavigateAfterAceExecute

local _PCM_BuildConsumablesTabArgs

_PCM_BuildConsumablesTabArgs = function()
  local InlineGroup = OptionsUtil.InlineGroup

  local function Rebuild()
    Cooldowns:ConsumableTracker_Rebuild()
  end

  local options = OptionsUtil.NewBuilder({ Get = DB.GetConsumableTrackerDB, Changed = Rebuild })

  local function IsDurationTimerOff(cfg)
    return cfg.timerSource == "COOLDOWN"
  end

  local args = {
    general = InlineGroup("Tracker", 10, {
      enabled = options:Toggle("enabled", {
        name = "Enable tracker",
        order = 1,
        refresh = false,
        write = function(_, enabled) Cooldowns:SetConsumableTrackerEnabled(enabled) end,
      }),
      combatOnly = options:Toggle("combatOnly", { name = "Only show in combat", order = 2 }),
      countVisibility = options:Select("countVisibility", {
        name = "Show counts",
        order = 3,
        values = { ALWAYS = "Always", OOC = "Out of combat", NEVER = "Never" },
      }),
      showItemQuality = options:Toggle("showItemQuality", {
        name = "Show item quality",
        desc = "Show the crafted quality rank on tracked potions.",
        order = 4,
      }),
      showKeybinds = options:Toggle("showKeybinds", {
        name = "Show keybinds",
        order = 5,
        write = function(cfg, enabled)
          cfg.showKeybinds = enabled
          Cooldowns:_Keybinds_Enable()
        end,
      }),
      showTooltips = options:Toggle("showTooltips", { name = "Show tooltips", order = 6 }),
      showCooldownText = options:Toggle("showCooldownText", { name = "Show cooldown countdown", order = 7 }),
    }),
    trinkets = InlineGroup("Trinkets", 15, {
      onlyOnUseTrinkets = options:Toggle("onlyOnUseTrinkets", {
        name = "Only show on-use trinkets",
        desc = "Hide passive and proc trinkets.",
        order = 1,
      }),
    }),
    timer = InlineGroup("Timer", 16, {
      timerDisplay = options:Toggle("timerSource", {
        name = "Enable buff duration timer",
        desc = "Tracks how long the buff, totem or other effect remains active. Its duration takes priority while active. When it ends, shows the spell cooldown if that timer is enabled.",
        order = 1,
        read = function(cfg) return cfg.timerSource ~= "COOLDOWN" end,
        write = function(cfg, enabled) cfg.timerSource = enabled and "AUTOMATIC" or "COOLDOWN" end,
      }),
      showDurationSwipe = options:Toggle("showDurationSwipe", {
        name = "Show duration swipe", order = 3, disabled = IsDurationTimerOff,
      }),
      showDurationText = options:Toggle("showDurationText", {
        name = "Show duration countdown", order = 4, disabled = IsDurationTimerOff,
      }),
      glowDuringDurationSwipe = options:Toggle("glowDuringDurationSwipe", {
        name = "Glow while aura is active", order = 5, disabled = IsDurationTimerOff,
      }),
    }),
    layout = InlineGroup("Layout", 20, {
      iconSize = options:Range("iconSize", { field = ns.PCMFields.consumableIconSize, order = 1 }),
      spacing = options:Range("spacing", { field = ns.PCMFields.consumableSpacing, order = 2 }),
      orientation = options:Select("orientation", {
        name = "Orientation",
        order = 3,
        values = { HORIZONTAL = "Horizontal", VERTICAL = "Vertical" },
        write = function(cfg, value)
          cfg.orientation = value
          cfg.growth = value == "VERTICAL" and "DOWN" or "RIGHT"
        end,
      }),
      growth = options:Select("growth", {
        name = "Growth direction",
        order = 4,
        values = function(cfg)
          return cfg.orientation == "VERTICAL" and { DOWN = "Down", UP = "Up" }
            or { RIGHT = "Right", LEFT = "Left", CENTER = "Center" }
        end,
      }),
      wrap = options:Range("wrap", { name = "Icons per row or column", order = 5, min = 1, max = 8 }),
    }),
    appearance = InlineGroup("Appearance", 30, {
      missingAlpha = options:Opacity("missingAlpha", { name = "Unavailable opacity", order = 1 }),
      borderSize = options:BorderSize("borderSize", { order = 2 }),
      backgroundColor = options:Color("backgroundColor", { name = "Background color", order = 3 }),
      borderColor = options:Color("borderColor", { name = "Border color", order = 4 }),
      font = options:Font("font", { name = "Font", order = 5 }),
      cooldownFontSize = options:FontSize("cooldownFontSize", { name = "Countdown font size", order = 6 }),
      countFontSize = options:FontSize("countFontSize", { name = "Count font size", order = 7 }),
      keybindFontSize = options:FontSize("keybindFontSize", { name = "Keybind font size", order = 8 }),
    }),
  }

  local definitions = Cooldowns:GetConsumableTrackerDefinitions()

  local function SetSlotOrder(slotKey, newOrder)
    local slots = DB.GetConsumableTrackerDB().slots
    local slot = slots[slotKey]
    for otherKey, otherSlot in pairs(slots) do
      if otherKey ~= slotKey and otherSlot.order == newOrder then
        otherSlot.order = slot.order
        break
      end
    end
    slot.order = newOrder
  end

  local function BuildSlotArgs(slotKey)
    local recordKey = Cooldowns:GetConsumableTrackerRecordKey(slotKey)
    local slot = OptionsUtil.NewBuilder({
      Get = function() return DB.GetConsumableTrackerDB().slots[slotKey] end,
      Changed = Rebuild,
    })
    return {
      enabled = slot:Toggle("enabled", { name = "Enable", order = 1, default = true }),
      group = Config.BuildGroupSelect("ICON", {
        viewerKey = "ConsumableTracker",
        entry = { catalogKey = recordKey },
      }, {
        order = 2,
        GetGroupID = function()
          return ns.PCMGroupManager:GetRecordGroupID(recordKey) or Config.CONSUMABLE_TRACKER_VALUE
        end,
      }),
      missing = slot:Select("missing", {
        name = "When unavailable", order = 3, values = { GRAY = "Gray", HIDE = "Hide" },
      }),
      order = slot:Range("order", {
        name = "Order", order = 4, min = 1, max = #definitions,
        write = function(_, value) SetSlotOrder(slotKey, value) end,
      }),
    }
  end

  local slotArgs = {}
  for index, definition in ipairs(definitions) do
    slotArgs[definition.key] = {
      type = "group",
      name = definition.label,
      order = index,
      args = BuildSlotArgs(definition.key),
    }
  end

  local sections = Options:BuildSections(args, { items = true })
  sections.slots = { type = "group", name = "Items", order = 80, childGroups = "select", args = slotArgs }
  sections.returnToGroup = {
    type = "execute", name = "Back to group entry", order = 0,
    hidden = function() return Options.itemReturnPath == nil end,
    func = function() _PCM_NavigateAfterAceExecute(Options.itemReturnPath) end,
  }
  return sections
end

Config.BuildConsumablesTabArgs = _PCM_BuildConsumablesTabArgs
