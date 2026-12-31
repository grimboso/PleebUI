local _, ns = ...
local PUI_OptionsProfiler = ns.Pleebug:DropIn({})
local Addon = ns.Addon
local OptionsTooltip = LibStub("AceConfigDialog-3.0").tooltip
local optionsRegistry = ns.Registry.Options
local OptionsUI = ns.OptionsUI
local _PUI_CopyOptionsPath = OptionsUI.CopyOptionsPath
local _PUI_GetSortedRegistryNodes = OptionsUI.GetSortedRegistryNodes
local _PUI_GetValidatedOptionsPath = OptionsUI.GetValidatedOptionsPath
local _PUI_GetStoredOptionsPath = OptionsUI.GetStoredOptionsPath
local _PUI_GetCurrentOptionsPath = OptionsUI.GetCurrentOptionsPath
local _PUI_GetFallbackOptionsPath = OptionsUI.GetFallbackOptionsPath
local _PUI_GetRootHomeSelectionPath = OptionsUI.GetRootHomeSelectionPath
local _PUI_GetPreferredRootSelectionPath = OptionsUI.GetPreferredRootSelectionPath
local _PUI_CreateProviderOption = OptionsUI.CreateProviderOption
local _PUI_GetOptionsStateDB = OptionsUI.GetOptionsStateDB
local PUI_COLUMN_WIDTH_OPTION_TYPES = OptionsUI.COLUMN_WIDTH_OPTION_TYPES

local PUI_ROOT_NAV_GENERAL_KEYS = {
  Accessibility = true,
  BlizzardWindows = true,
  Chat = true,
  EditMode = true,
  Minimap = true,
  DamageMeters = true,
  PLAYER_BUFFS = true,
  Dragonriding = true,
  UITheme = true,
}

local PUI_ROOT_NAV_GENERAL_LABELS = {
  BlizzardWindows = "Blizzard Window Skins",
}

local PUI_ROOT_NAV_MAIN_ORDER = {
  "ACTIONBARS",
  "CooldownManager",
  "PRD",
  "unitframes",
  "CombatTools",
  "Quality",
  "Profiles",
}

local PUI_ROOT_NAV_CHILD_ADDONS = {
  ACTIONBARS = "PleebUI_ActionBars",
  Chat = "PleebUI_Chat",
  CombatTools = "PleebUI_CombatTools",
  CooldownManager = "PleebUI_CooldownManager",
  DamageMeters = "PleebUI_DamageMeters",
  PLAYER_BUFFS = "PleebUI_PlayerBuffs",
  PRD = "PleebUI_PRD",
  unitframes = "PleebUI_UnitFrames",
}

-- Profile tables that a module creates on first use can be missing right after a profile change.
local PUI_ROOT_NAV_MODULE_SWITCHED_OFF = {
  BlizzardWindows = function()
    local db = Addon.db.profile.pui.blizzardSkins
    return db ~= nil and db.enabled == false
  end,
  Chat = function() return Addon.ChatLinksDB.profile.manualDisabled == true end,
  DamageMeters = function() return Addon.DamageMetersDB.profile.enabled == false end,
  Dragonriding = function()
    local db = Addon.db.profile.dragonriding
    return db ~= nil and db.enabled == false
  end,
  Minimap = function() return ns.Registry.Minimap.db.profile.enabled == false end,
  PLAYER_BUFFS = function()
    local db = Addon.db.profile.playerBuffs
    return db ~= nil and db.enabled == false
  end,
}

local PUI_ROOT_NAV_SEARCH_MAX_RESULTS = 40
local PUI_ROOT_NAV_SEARCH_INDEX_MS = 2

local PUI_ROOT_NAV_SEARCH_ALIAS_BY_KEY = {
  UITheme = "general theme colors font scale",
  Accessibility = "text size contrast keyboard",
  BlizzardWindows = "windows skins bags",
  unitframes = "uf player target focus pet boss party raid health cast bar",
  PLAYER_BUFFS = "pb aura",
  PRD = "rd personal health power mana class",
  ACTIONBARS = "ab buttons keybinds",
  CooldownManager = "cd custom trackers",
  DamageMeters = "dm dps hps",
  Minimap = "mm map",
  Dragonriding = "vigor",
  CombatTools = "quality of life battle resurrection bloodlust cursor crosshair",
  Quality = "quality of life loot repair sell",
  Profiles = "import export copy",
  PluginsOverview = "plugins integrations",
}

-- Common words and nicknames for terms the settings call something else. A setting matches the typed word or any of these.
local PUI_SEARCH_SYNONYMS = {
  alpha = { "opacity" },
  behavior = { "behaviour" },
  behaviour = { "behavior" },
  brez = { "battle resurrection" },
  bres = { "battle resurrection" },
  castbar = { "cast bar" },
  castbars = { "cast bar" },
  cdm = { "cooldown manager" },
  cds = { "cooldown" },
  colour = { "color" },
  colours = { "color" },
  dragonriding = { "skyriding" },
  editmode = { "edit mode" },
  font = { "text size" },
  grey = { "gray" },
  greyscale = { "grayscale" },
  healthbar = { "health" },
  heroism = { "bloodlust" },
  hotkey = { "keybind" },
  hotkeys = { "keybind" },
  hp = { "health" },
  keybinding = { "keybind" },
  keybindings = { "keybind" },
  lust = { "bloodlust" },
  prd = { "resource display" },
  resurrect = { "resurrection" },
  shield = { "absorb" },
  shields = { "absorb" },
  transparency = { "opacity" },
  transparent = { "opacity" },
  unitframe = { "unit frame" },
  unitframes = { "unit frame" },
  vendor = { "junk" },
}

local function _PUI_GetRootNavGroup(key)
  if PUI_ROOT_NAV_GENERAL_KEYS[key] then
    return "General"
  end

  local record = optionsRegistry[key]
  local meta = record and record.meta
  if record and (record.pluginRoot == true or (meta and meta.navSection == "Plugins")) then
    return "Plugins"
  end

  return nil
end
_PUI_GetRootNavGroup = PUI_OptionsProfiler:Def("_PUI_GetRootNavGroup", _PUI_GetRootNavGroup)

local function _PUI_IsRootNavGroupExpanded(groupKey)
  local db = _PUI_GetOptionsStateDB()
  local expanded = db.rootNavExpanded
  return type(expanded) == "table" and expanded[groupKey] == true
end
_PUI_IsRootNavGroupExpanded = PUI_OptionsProfiler:Def("_PUI_IsRootNavGroupExpanded", _PUI_IsRootNavGroupExpanded)

local function _PUI_SetRootNavGroupExpanded(groupKey, expanded)
  local db = _PUI_GetOptionsStateDB()
  db.rootNavExpanded = db.rootNavExpanded or {}
  db.rootNavExpanded[groupKey] = expanded
end
_PUI_SetRootNavGroupExpanded = PUI_OptionsProfiler:Def("_PUI_SetRootNavGroupExpanded", _PUI_SetRootNavGroupExpanded)

local function _PUI_IsRootNavModuleOff(key)
  local addonName = PUI_ROOT_NAV_CHILD_ADDONS[key]
  if addonName and not C_AddOns.IsAddOnLoaded(addonName) then
    return true
  end

  local isSwitchedOff = PUI_ROOT_NAV_MODULE_SWITCHED_OFF[key]
  return isSwitchedOff ~= nil and isSwitchedOff()
end
_PUI_IsRootNavModuleOff = PUI_OptionsProfiler:Def("_PUI_IsRootNavModuleOff", _PUI_IsRootNavModuleOff)

local function _PUI_CopyRootNavNode(node, label, groupKey, isChild)
  local copy = {}
  for key, value in pairs(node) do
    copy[key] = value
  end

  local meta = {}
  for key, value in pairs(node.meta or {}) do
    meta[key] = value
  end

  if label then
    copy.label = label
  end

  if groupKey then
    meta.navGroup = groupKey
    meta.navHeight = isChild and 40 or 50
    meta.navGap = isChild and 4 or 10
    meta.navChild = isChild == true
    meta.navExpandable = not isChild
    meta.navExpanded = not isChild and _PUI_IsRootNavGroupExpanded(groupKey) or false
  end

  if _PUI_IsRootNavModuleOff(node.key) then
    meta.navModuleOff = true
    meta.navBadge = "Off"
  end

  copy.meta = meta
  return copy
end
_PUI_CopyRootNavNode = PUI_OptionsProfiler:Def("_PUI_CopyRootNavNode", _PUI_CopyRootNavNode)

local function _PUI_BuildRootNavGroups(nodes)
  local roots = {}
  local generalChildren = {}
  local pluginChildren = {}

  for i = 1, #nodes do
    local node = nodes[i]
    roots[node.key] = node

    local groupKey = _PUI_GetRootNavGroup(node.key)
    if groupKey == "General" then
      generalChildren[#generalChildren + 1] = node
    elseif groupKey == "Plugins" then
      pluginChildren[#pluginChildren + 1] = node
    end
  end

  table.sort(generalChildren, PUI_OptionsProfiler:DefCallback("_PUI_BuildRootNavGroups > table.sort", function(a, b)
    if a.key == "UITheme" or b.key == "UITheme" then
      return a.key == "UITheme" and b.key ~= "UITheme"
    end
    local aLabel = string.lower(PUI_ROOT_NAV_GENERAL_LABELS[a.key] or a.label)
    local bLabel = string.lower(PUI_ROOT_NAV_GENERAL_LABELS[b.key] or b.label)
    if aLabel == bLabel then
      return a.key < b.key
    end
    return aLabel < bLabel
  end))

  table.sort(pluginChildren, PUI_OptionsProfiler:DefCallback("_PUI_BuildRootNavGroups > table.sort #2", function(a, b)
    local aOrder = tonumber(a.order) or 50
    local bOrder = tonumber(b.order) or 50
    if aOrder == bOrder then
      return tostring(a.label) < tostring(b.label)
    end
    return aOrder < bOrder
  end))

  local out = {}
  local placed = {}

  local function AddGroup(header, groupKey, children)
    out[#out + 1] = header

    for i = 1, #children do
      local child = children[i]
      placed[child.key] = true
      if _PUI_IsRootNavGroupExpanded(groupKey) then
        out[#out + 1] = _PUI_CopyRootNavNode(child, PUI_ROOT_NAV_GENERAL_LABELS[child.key], groupKey, true)
      end
    end
  end
  AddGroup = PUI_OptionsProfiler:DefCallback("_PUI_BuildRootNavGroups > AddGroup", AddGroup)

  AddGroup(_PUI_CopyRootNavNode({
    key = "__pui_nav_group_general",
    label = "General",
    order = 0,
    meta = {
      navFolder = true,
      navDescription = "UI settings, accessibility, window skins, and the pages for chat, minimap, and other displays.",
    },
  }, nil, "General", false), "General", generalChildren)

  for i = 1, #PUI_ROOT_NAV_MAIN_ORDER do
    local key = PUI_ROOT_NAV_MAIN_ORDER[i]
    local node = roots[key]
    if node then
      out[#out + 1] = _PUI_CopyRootNavNode(node)
      placed[key] = true
    end
  end

  placed.PluginsOverview = true
  AddGroup(_PUI_CopyRootNavNode(roots.PluginsOverview, "Plugins", "Plugins", false), "Plugins", pluginChildren)

  for i = 1, #nodes do
    local node = nodes[i]
    if not placed[node.key] then
      out[#out + 1] = node
    end
  end

  return out
end
_PUI_BuildRootNavGroups = PUI_OptionsProfiler:Def("_PUI_BuildRootNavGroups", _PUI_BuildRootNavGroups)

local function _PUI_NormalizeRootNavSearch(text)
  text = type(text) == "string" and text or ""
  text = text:gsub("^%s+", ""):gsub("%s+$", "")

  if text == "" or string.len(text) < 2 then
    return ""
  end

  return string.lower(text)
end
_PUI_NormalizeRootNavSearch = PUI_OptionsProfiler:Def("_PUI_NormalizeRootNavSearch", _PUI_NormalizeRootNavSearch)

local function _PUI_SearchValue(value)
  local valueType = type(value)
  if valueType == "string" or valueType == "number" or valueType == "boolean" then
    return tostring(value)
  end
  return ""
end
_PUI_SearchValue = PUI_OptionsProfiler:Def("_PUI_SearchValue", _PUI_SearchValue)

local function _PUI_CopySearchPath(path)
  local out = {}
  if type(path) == "table" then
    for i = 1, #path do
      out[i] = path[i]
    end
  end
  return out
end
_PUI_CopySearchPath = PUI_OptionsProfiler:Def("_PUI_CopySearchPath", _PUI_CopySearchPath)

local function _PUI_CopySearchPathWith(path, key)
  local out = _PUI_CopySearchPath(path)
  out[#out + 1] = key
  return out
end
_PUI_CopySearchPathWith = PUI_OptionsProfiler:Def("_PUI_CopySearchPathWith", _PUI_CopySearchPathWith)

local function _PUI_GetOptionSearchName(key, opt)
  local name = opt and opt.name
  if type(name) == "string" and name ~= "" then
    return name
  end

  local label = opt and opt.label
  if type(label) == "string" and label ~= "" then
    return label
  end

  return tostring(key or "")
end
_PUI_GetOptionSearchName = PUI_OptionsProfiler:Def("_PUI_GetOptionSearchName", _PUI_GetOptionSearchName)

local function _PUI_GetRootNavNodeSearchText(node)
  local meta = node and node.meta
  if type(meta) ~= "table" then
    meta = node and node.rec and node.rec.meta or nil
  end
  if type(meta) ~= "table" then
    meta = {}
  end

  return string.lower(table.concat({
    _PUI_SearchValue(node and node.key),
    _PUI_SearchValue(node and node.name),
    _PUI_SearchValue(node and node.label),
    _PUI_SearchValue(node and PUI_ROOT_NAV_SEARCH_ALIAS_BY_KEY[node.key]),
    _PUI_SearchValue(meta.navDescription),
    _PUI_SearchValue(meta.pageDescription),
    _PUI_SearchValue(meta.description),
    _PUI_SearchValue(meta.pageHelp),
    _PUI_SearchValue(meta.helpText),
    _PUI_SearchValue(meta.help),
  }, " "))
end
_PUI_GetRootNavNodeSearchText = PUI_OptionsProfiler:Def("_PUI_GetRootNavNodeSearchText", _PUI_GetRootNavNodeSearchText)

local function _PUI_GetOptionNodeSearchText(opt, labelPath)
  return string.lower(table.concat({
    _PUI_SearchValue(opt.desc),
    _PUI_SearchValue(opt.description),
    _PUI_SearchValue(opt.pageDescription),
    _PUI_SearchValue(opt.helpText),
    _PUI_SearchValue(opt.help),
    table.concat(labelPath, " "),
  }, " "))
end
_PUI_GetOptionNodeSearchText = PUI_OptionsProfiler:Def("_PUI_GetOptionNodeSearchText", _PUI_GetOptionNodeSearchText)

local function _PUI_GetSearchTerms(searchText)
  local terms = {}
  for token in searchText:gmatch("%S+") do
    local words = { token }
    for _, synonym in ipairs(PUI_SEARCH_SYNONYMS[token] or {}) do
      words[#words + 1] = synonym
    end
    if #token > 3 and token:find("[^s]s$") then
      words[#words + 1] = token:sub(1, -2)
    end
    terms[#terms + 1] = words
  end
  return terms
end
_PUI_GetSearchTerms = PUI_OptionsProfiler:Def("_PUI_GetSearchTerms", _PUI_GetSearchTerms)

local function _PUI_TextHasTerm(text, words)
  for i = 1, #words do
    if text:find(words[i], 1, true) then
      return true
    end
  end
  return false
end

local function _PUI_SearchTextMatches(text, terms)
  for i = 1, #terms do
    if not _PUI_TextHasTerm(text, terms[i]) then
      return false
    end
  end

  return true
end
_PUI_SearchTextMatches = PUI_OptionsProfiler:Def("_PUI_SearchTextMatches", _PUI_SearchTextMatches)

local function _PUI_InsertRootNavSearchHeader(nodes, total)
  if #nodes == 0 then
    return nodes
  end

  local label = "Search Results"
  if total > #nodes then
    label = "First " .. #nodes .. " of " .. total .. " results"
  end

  table.insert(nodes, 1, {
    key = "__pui_nav_header_search",
    name = label,
    label = label,
    order = 0,
    meta = {
      navHeader = true,
      navHeight = 22,
      navGap = 8,
    },
  })

  return nodes
end
_PUI_InsertRootNavSearchHeader = PUI_OptionsProfiler:Def("_PUI_InsertRootNavSearchHeader", _PUI_InsertRootNavSearchHeader)

local function _PUI_NewRootNavSearchEntry(key, label, searchName, text, rank, targetPath, description, pageDescription, help)
  return {
    key = key,
    name = label,
    label = label,
    searchName = string.lower(searchName),
    searchText = text,
    searchRank = rank,
    meta = {
      navDescription = description,
      pageDescription = pageDescription,
      pageHelp = help,
      navHeight = 62,
      navGap = 5,
      searchResult = true,
    },
    __puiTargetPath = targetPath,
  }
end
_PUI_NewRootNavSearchEntry = PUI_OptionsProfiler:Def("_PUI_NewRootNavSearchEntry", _PUI_NewRootNavSearchEntry)

local function _PUI_CompareSearchOptions(a, b)
  if a.order == b.order then
    return a.name < b.name
  end
  return a.order < b.order
end

local function _PUI_QueueSearchOptions(pending, args, path, labels, depth)
  local children = {}
  for key, opt in pairs(args) do
    if type(key) == "string" and type(opt) == "table" then
      children[#children + 1] = {
        key = key,
        opt = opt,
        path = path,
        labels = labels,
        depth = depth,
        order = tonumber(opt.order) or 50,
        name = _PUI_GetOptionSearchName(key, opt),
      }
    end
  end

  table.sort(children, _PUI_CompareSearchOptions)

  -- The list is read from the end.
  for i = #children, 1, -1 do
    pending[#pending + 1] = children[i]
  end
end
_PUI_QueueSearchOptions = PUI_OptionsProfiler:Def("_PUI_QueueSearchOptions", _PUI_QueueSearchOptions)

local function _PUI_IndexNextSearchOption(build)
  local pending = build.pending
  local item = pending[#pending]
  pending[#pending] = nil

  local key, path, depth = item.key, item.path, item.depth
  local opt = item.opt or _PUI_CreateProviderOption(item.node, build.activePath)
  if depth > 12 or opt.hidden == true or ns.OptionsUtil.IsTreeHeading(key) then
    return
  end

  local isGroup = opt.type == "group" or type(opt.args) == "table"
  if not isGroup and PUI_COLUMN_WIDTH_OPTION_TYPES[opt.type] ~= true then
    return
  end

  local entries = build.entries
  local name = _PUI_GetOptionSearchName(key, opt)
  local optionPath = _PUI_CopySearchPathWith(path, key)
  local optionLabels = _PUI_CopySearchPathWith(item.labels, name)
  local breadcrumb = table.concat(optionLabels, " / ")
  local text = _PUI_GetOptionNodeSearchText(opt, optionLabels)
  local description = _PUI_SearchValue(opt.desc)
  if description == "" then
    description = _PUI_SearchValue(opt.description)
  end

  if isGroup then
    if description == "" then
      description = _PUI_SearchValue(opt.pageDescription)
    end
    if description == "" then
      description = "Open " .. breadcrumb
    end
    entries[#entries + 1] = _PUI_NewRootNavSearchEntry(
      "__pui_search_group_" .. table.concat(optionPath, "\031"), breadcrumb, name, text, 2,
      optionPath, description, description, "Open this settings group."
    )
  else
    local entry = _PUI_NewRootNavSearchEntry(
      "__pui_search_option_" .. table.concat(optionPath, "\031"), name, name, text, 3,
      path, breadcrumb, description ~= "" and description or breadcrumb, "Open and highlight this setting."
    )
    entry.__puiFocusOptionKey = key
    entries[#entries + 1] = entry
  end

  if type(opt.args) == "table" then
    _PUI_QueueSearchOptions(pending, opt.args, optionPath, optionLabels, depth + 1)
  end
end
_PUI_IndexNextSearchOption = PUI_OptionsProfiler:Def("_PUI_IndexNextSearchOption", _PUI_IndexNextSearchOption)

local function _PUI_BeginRootNavProviderIndex(node)
  local meta = node.meta
  local build = {
    rec = node.rec,
    pending = {},
    activePath = {},
    entries = {
      _PUI_NewRootNavSearchEntry(
        "__pui_search_root_" .. node.key, node.label, node.label, _PUI_GetRootNavNodeSearchText(node), 1, { node.key },
        meta.navDescription or meta.pageDescription or meta.description or "",
        meta.pageDescription or meta.navDescription or meta.description or "",
        meta.pageHelp or meta.helpText or meta.help or "Open this page."
      ),
    },
  }

  if node.rec.getSearchEntries then
    local entries = build.entries
    for _, entry in ipairs(node.rec.getSearchEntries()) do
      entries[#entries + 1] = _PUI_NewRootNavSearchEntry(
        "__pui_search_index_" .. table.concat(entry.path, "\031"), node.label .. " / " .. entry.label, entry.label,
        string.lower(node.label .. " " .. entry.label .. " " .. entry.keywords), 2,
        entry.path, entry.label, entry.label, "Open these settings."
      )
    end
  else
    local previousActivePath = ns._PUIActiveOptionsPath
    ns._PUIActiveOptionsPath = build.activePath
    local option = _PUI_CreateProviderOption(node, build.activePath)
    ns._PUIActiveOptionsPath = previousActivePath

    local path, labels = { node.key }, { node.label }
    local registryNodes = _PUI_GetSortedRegistryNodes()
    for i = #registryNodes, 1, -1 do
      local childNode = registryNodes[i]
      if childNode.parentKey == node.key and not childNode.rec.ownerKey then
        build.pending[#build.pending + 1] = {
          key = childNode.key,
          node = childNode,
          path = path,
          labels = labels,
          depth = 1,
        }
      end
    end
    _PUI_QueueSearchOptions(build.pending, option.args, path, labels, 1)
  end

  -- Clearing the provider cache drops this reference, so an outdated index is never stored.
  node.rec.__puiSearchBuild = build
  return build
end
_PUI_BeginRootNavProviderIndex = PUI_OptionsProfiler:Def("_PUI_BeginRootNavProviderIndex", _PUI_BeginRootNavProviderIndex)

local function _PUI_SearchNameMatches(name, terms)
  for i = 1, #terms do
    if _PUI_TextHasTerm(name, terms[i]) then
      return true
    end
  end

  return false
end
_PUI_SearchNameMatches = PUI_OptionsProfiler:Def("_PUI_SearchNameMatches", _PUI_SearchNameMatches)

local function _PUI_GetRootRegistryNavNodes(searchText)
  local roots = {}
  for _, node in ipairs(_PUI_GetSortedRegistryNodes()) do
    if not node.parentKey or node.parentKey == "" then
      roots[#roots + 1] = node
    end
  end

  if searchText == "" then
    return _PUI_BuildRootNavGroups(roots)
  end

  for i = 1, #roots do
    if not roots[i].rec.__puiSearchEntries then
      return nil, roots
    end
  end

  local terms = _PUI_GetSearchTerms(searchText)

  -- Pages, groups and settings with a matching name come before matches in a description.
  local buckets, seen, total = { {}, {}, {}, {}, {}, {} }, {}, 0
  for i = 1, #roots do
    local entries = roots[i].rec.__puiSearchEntries
    for j = 1, #entries do
      local entry = entries[j]
      if not seen[entry.key] and _PUI_SearchTextMatches(entry.searchText, terms) then
        seen[entry.key] = true
        total = total + 1
        local rank = entry.searchRank
        if not _PUI_SearchNameMatches(entry.searchName, terms) then
          rank = rank + 3
        end
        local bucket = buckets[rank]
        bucket[#bucket + 1] = entry
      end
    end
  end

  local results = {}
  for rank = 1, #buckets do
    local bucket = buckets[rank]
    for i = 1, math.min(#bucket, PUI_ROOT_NAV_SEARCH_MAX_RESULTS - #results) do
      local entry = bucket[i]
      results[#results + 1] = entry
      entry.order = #results
    end
  end

  return _PUI_InsertRootNavSearchHeader(results, total)
end
_PUI_GetRootRegistryNavNodes = PUI_OptionsProfiler:Def("_PUI_GetRootRegistryNavNodes", _PUI_GetRootRegistryNavNodes)

local function _PUI_GetSelectedRootRegistryKeyFromPath(path)
  path = _PUI_CopyOptionsPath(path)
  return type(path) == "table" and path[1] or nil
end
_PUI_GetSelectedRootRegistryKeyFromPath = PUI_OptionsProfiler:Def("_PUI_GetSelectedRootRegistryKeyFromPath", _PUI_GetSelectedRootRegistryKeyFromPath)

local function _PUI_GetSelectedRootRegistryKey()
  local path = _PUI_GetCurrentOptionsPath() or _PUI_GetStoredOptionsPath() or _PUI_GetFallbackOptionsPath()
  return _PUI_GetSelectedRootRegistryKeyFromPath(path)
end
_PUI_GetSelectedRootRegistryKey = PUI_OptionsProfiler:Def("_PUI_GetSelectedRootRegistryKey", _PUI_GetSelectedRootRegistryKey)

local function _PUI_GetRootNavMeta(node)
  return node.meta
end
_PUI_GetRootNavMeta = PUI_OptionsProfiler:Def("_PUI_GetRootNavMeta", _PUI_GetRootNavMeta)

local function _PUI_ClearForeignRootNavArt(btn)
  for _, region in ipairs({ btn:GetRegions() }) do
    if region:GetObjectType() == "Texture" and not region.__puiRootNavOwned then
      region:SetTexture(nil)
      region:SetAlpha(0)
      region:Hide()
    end
  end
end
_PUI_ClearForeignRootNavArt = PUI_OptionsProfiler:Def("_PUI_ClearForeignRootNavArt", _PUI_ClearForeignRootNavArt)

local function _PUI_EnsureRootNavButton(btn)
  if btn.__puiRootNavReady then
    return
  end

  btn.__puiRootNavReady = true
  btn:SetText("")
  _PUI_ClearForeignRootNavArt(btn)

  btn.__puiRootNavHover = btn:CreateTexture(nil, "BORDER")
  btn.__puiRootNavHover.__puiRootNavOwned = true
  btn.__puiRootNavHover:SetAllPoints(btn)
  btn.__puiRootNavHover:SetTexture("Interface\\Buttons\\WHITE8x8")
  btn.__puiRootNavHover:SetAlpha(0)
  btn:HookScript("OnHide", PUI_OptionsProfiler:DefCallback("_PUI_EnsureRootNavButton > btn.HookScript OnHide", function(self) self.__puiRootNavHovered = nil end))

  btn.__puiRootNavSelected = btn:CreateTexture(nil, "ARTWORK")
  btn.__puiRootNavSelected.__puiRootNavOwned = true
  btn.__puiRootNavSelected:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
  btn.__puiRootNavSelected:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 0)
  btn.__puiRootNavSelected:SetWidth(3)
  btn.__puiRootNavSelected:SetTexture("Interface\\Buttons\\WHITE8x8")

  btn.__puiRootNavIconBack = btn:CreateTexture(nil, "ARTWORK")
  btn.__puiRootNavIconBack.__puiRootNavOwned = true
  btn.__puiRootNavIconBack:SetTexture("Interface\\Buttons\\WHITE8x8")
  btn.__puiRootNavIconBack:SetSize(24, 24)
  btn.__puiRootNavIconBack:SetPoint("LEFT", btn, "LEFT", 12, 0)

  btn.__puiRootNavIcon = btn:CreateTexture(nil, "OVERLAY")
  btn.__puiRootNavIcon.__puiRootNavOwned = true
  btn.__puiRootNavIcon:SetSize(18, 18)
  btn.__puiRootNavIcon:SetPoint("CENTER", btn.__puiRootNavIconBack, "CENTER", 0, 0)
  btn.__puiRootNavIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

  btn.__puiRootNavLabel = btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  btn.__puiRootNavLabel.__puiOptionsFontOwned = true
  btn.__puiRootNavLabel:SetJustifyH("LEFT")
  btn.__puiRootNavLabel:SetJustifyV("MIDDLE")
  btn.__puiRootNavLabel:SetWordWrap(false)
  btn.__puiRootNavLabel:SetMaxLines(1)

  btn.__puiRootNavDescription = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  btn.__puiRootNavDescription.__puiOptionsFontOwned = true
  btn.__puiRootNavDescription:SetJustifyH("LEFT")
  btn.__puiRootNavDescription:SetJustifyV("TOP")
  btn.__puiRootNavDescription:SetWordWrap(false)
  btn.__puiRootNavDescription:SetMaxLines(1)

  btn.__puiRootNavBadge = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  btn.__puiRootNavBadge.__puiOptionsFontOwned = true
  btn.__puiRootNavBadge:SetJustifyH("RIGHT")
  btn.__puiRootNavBadge:SetJustifyV("MIDDLE")

  btn.__puiRootNavExpand = btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  btn.__puiRootNavExpand.__puiOptionsFontOwned = true
  btn.__puiRootNavExpand:SetPoint("RIGHT", btn, "RIGHT", -12, 0)
  btn.__puiRootNavExpand:SetJustifyH("CENTER")
  btn.__puiRootNavExpand:SetWidth(16)

  ns.Theme.ApplyFont(btn.__puiRootNavDescription, "tiny", 10)
  ns.Theme.ApplyFont(btn.__puiRootNavBadge, "tiny", 9)
  ns.Theme.ApplyFont(btn.__puiRootNavExpand, "nav", 12)
end
_PUI_EnsureRootNavButton = PUI_OptionsProfiler:Def("_PUI_EnsureRootNavButton", _PUI_EnsureRootNavButton)

local function _PUI_StyleRootNavButton(btn, node, isSelected)
  _PUI_EnsureRootNavButton(btn)
  if node.meta.navHeader ~= true then
    ns.KeyboardNavigation.RegisterFrame(btn, "tree", "root:" .. node.key, btn:GetParent())
  end

  local colors = ns.Theme.GetColors()
  local meta = node.meta
  local labelFontSize = meta.navChild and 10 or ((meta.navHeader or meta.searchResult) and 12 or 13)
  ns.Theme.ApplyFont(btn.__puiRootNavLabel, "nav", labelFontSize)
  local fill = meta.searchResult == true and colors.hoverControl or colors.control
  local accent = colors.accent
  local text = colors.text

  if meta.navHeader == true then
    ns.Theme.SetSquareBackdrop(btn, {
      bg = { 0, 0, 0, 0 },
      border = { 0, 0, 0, 0 },
    }, 1)

    btn.__puiDisabled = true
    btn:EnableMouse(false)
    btn:SetAlpha(1)

    btn.__puiRootNavSelected:Hide()
    ns.OptionsMotion.Stop(btn.__puiRootNavHover)
    btn.__puiRootNavHover:Hide()
    btn.__puiRootNavIconBack:Hide()
    btn.__puiRootNavIcon:Hide()
    btn.__puiRootNavDescription:Hide()
    btn.__puiRootNavBadge:Hide()
    btn.__puiRootNavExpand:Hide()

    btn.__puiRootNavLabel:ClearAllPoints()
    btn.__puiRootNavLabel:SetPoint("LEFT", btn, "LEFT", 4, 0)
    btn.__puiRootNavLabel:SetPoint("RIGHT", btn, "RIGHT", -4, 0)
    btn.__puiRootNavLabel:SetText(string.upper(node.label))
    btn.__puiRootNavLabel:SetTextColor(accent[1], accent[2], accent[3], 0.78)
    return
  end

  local disabled = meta.disabled == true or meta.comingSoon == true
  local hovered = btn.__puiRootNavHovered == true
  local isSearchResult = meta.searchResult == true
  local bgAlpha = (isSelected or isSearchResult) and 0.92 or 0.58
  local borderColor = isSelected and accent or (isSearchResult and colors.hoverBorder or colors.controlBorder)
  local borderAlpha = borderColor[4] * (isSelected and 0.72 or (isSearchResult and 0.85 or 0.55))

  ns.Theme.SetSquareBackdrop(btn, {
    bg = { fill[1], fill[2], fill[3], bgAlpha },
    border = { borderColor[1], borderColor[2], borderColor[3], borderAlpha },
  }, ns.Theme.GetEdgeSize())

  btn.__puiDisabled = disabled
  btn:EnableMouse(true)
  btn:SetAlpha(disabled and 0.42 or 1)

  btn.__puiRootNavSelected:SetVertexColor(accent[1], accent[2], accent[3], isSelected and 1 or 0)
  btn.__puiRootNavSelected:SetShown(isSelected)

  ns.OptionsMotion.SetHoverColor(btn.__puiRootNavHover, accent)
  ns.OptionsMotion.Hover(btn, btn.__puiRootNavHover, hovered and not disabled)

  btn.__puiRootNavIconBack:SetVertexColor(accent[1], accent[2], accent[3], isSelected and 0.26 or 0.11)
  btn.__puiRootNavExpand:SetText(meta.navExpanded and "-" or "+")
  btn.__puiRootNavExpand:SetTextColor(accent[1], accent[2], accent[3], 0.95)
  btn.__puiRootNavExpand:SetShown(meta.navExpandable == true)

  local iconAtlas = not meta.navChild and (meta.navAtlas or meta.iconAtlas) or nil
  local iconPath = not meta.navChild and (meta.navIcon or meta.icon) or nil

  if iconAtlas then
    btn.__puiRootNavIcon:SetAtlas(iconAtlas, true)
    btn.__puiRootNavIcon:SetSize(18, 18)
    btn.__puiRootNavIcon:SetVertexColor(1, 1, 1, disabled and 0.45 or 0.95)
    btn.__puiRootNavIcon:Show()
  elseif iconPath then
    btn.__puiRootNavIcon:SetTexture(iconPath)
    btn.__puiRootNavIcon:SetSize(18, 18)
    btn.__puiRootNavIcon:SetVertexColor(1, 1, 1, disabled and 0.45 or 0.95)
    btn.__puiRootNavIcon:Show()
  else
    btn.__puiRootNavIcon:SetTexture(nil)
    btn.__puiRootNavIcon:Hide()
  end

  local hasIcon = iconAtlas ~= nil or iconPath ~= nil
  btn.__puiRootNavIconBack:SetShown(hasIcon)
  local labelLeft = hasIcon and 46 or 12
  local desc = meta.searchResult and (meta.navDescription or "") or ""
  if desc == node.label then desc = "" end
  local badgeText = meta.comingSoon and "Soon" or (meta.navBadge or "")
  local badgeShown = badgeText ~= ""

  btn.__puiRootNavLabel:SetText(node.label)
  btn.__puiRootNavDescription:SetText(desc)
  btn.__puiRootNavDescription:SetShown(desc ~= "")

  btn.__puiRootNavLabel:SetTextColor(text[1], text[2], text[3], disabled and 0.45 or (isSelected and text[4] or text[4] * 0.84))
  local muted = disabled and colors.disabledText or colors.mutedText
  btn.__puiRootNavDescription:SetTextColor(muted[1], muted[2], muted[3], muted[4])
  btn.__puiRootNavBadge:SetTextColor(accent[1], accent[2], accent[3], disabled and 0.40 or 0.78)
  btn.__puiRootNavBadge:SetText(badgeText)
  btn.__puiRootNavBadge:SetShown(badgeShown)

  btn.__puiRootNavLabel:ClearAllPoints()
  btn.__puiRootNavDescription:ClearAllPoints()
  btn.__puiRootNavBadge:ClearAllPoints()
  btn.__puiRootNavBadge:SetPoint("RIGHT", btn, "RIGHT", -10, 0)
  btn.__puiRootNavBadge:SetWidth(40)

  local rightAnchor = meta.navExpandable and btn.__puiRootNavExpand or (badgeShown and btn.__puiRootNavBadge or btn)
  local rightPoint = (meta.navExpandable or badgeShown) and "LEFT" or "RIGHT"
  local rightOffset = (meta.navExpandable or badgeShown) and -6 or -10

  btn.__puiRootNavLabel:SetHeight(ns.Theme.GetOptionsFontHeight("nav", labelFontSize))

  if desc ~= "" then
    btn.__puiRootNavLabel:SetPoint("TOPLEFT", btn, "TOPLEFT", labelLeft, -8)
    btn.__puiRootNavLabel:SetPoint("RIGHT", rightAnchor, rightPoint, rightOffset, 0)
    btn.__puiRootNavDescription:SetPoint("TOPLEFT", btn.__puiRootNavLabel, "BOTTOMLEFT", 0, -2)
    btn.__puiRootNavDescription:SetPoint("RIGHT", btn.__puiRootNavLabel, "RIGHT", 0, 0)
    btn.__puiRootNavDescription:SetHeight(ns.Theme.GetOptionsFontHeight("tiny", 10))
  else
    btn.__puiRootNavLabel:SetPoint("LEFT", btn, "LEFT", labelLeft, 0)
    btn.__puiRootNavLabel:SetPoint("RIGHT", rightAnchor, rightPoint, rightOffset, 0)
    btn.__puiRootNavDescription:Hide()
  end
end
_PUI_StyleRootNavButton = PUI_OptionsProfiler:Def("_PUI_StyleRootNavButton", _PUI_StyleRootNavButton)

local function _PUI_GetRootNavSignature(nodes)
  local parts = {
    ns.Theme.GetOptionsFontSignature("nav", 10),
    ns.Theme.GetOptionsFontSignature("nav", 12),
    ns.Theme.GetOptionsFontSignature("nav", 13),
    ns.Theme.GetOptionsFontSignature("tiny", 10),
  }

  for i = 1, #nodes do
    local node = nodes[i]
    local meta = node.meta
    parts[#parts + 1] = table.concat({
      tostring(node.key),
      tostring(node.label),
      tostring(node.order),
      tostring(meta.navHeight or ""),
      tostring(meta.navGap or ""),
      tostring(meta.navBadge or ""),
      tostring(meta.navHeader == true),
      tostring(meta.navChild == true),
      tostring(meta.navExpanded == true),
      tostring(meta.disabled == true),
      tostring(meta.comingSoon == true),
    }, "\030")
  end

  return table.concat(parts, "\031")
end
_PUI_GetRootNavSignature = PUI_OptionsProfiler:Def("_PUI_GetRootNavSignature", _PUI_GetRootNavSignature)

local function _PUI_ScrollRootNavButtonIntoView(frame, button)
  local scroll = frame.__puiRootNavScroll
  local host = frame.__puiRootNavHost
  if not (scroll and host and button and button:IsShown()) then
    return
  end

  local hostTop = host:GetTop()
  local buttonTop = button:GetTop()
  local buttonBottom = button:GetBottom()
  local viewportHeight = scroll:GetHeight()
  if not hostTop or not buttonTop or not buttonBottom or viewportHeight <= 0 then
    return
  end

  local current = scroll:GetVerticalScroll()
  local topOffset = hostTop - buttonTop
  local bottomOffset = hostTop - buttonBottom
  local target

  if topOffset < current then
    target = topOffset
  elseif bottomOffset > current + viewportHeight then
    target = bottomOffset - viewportHeight
  end

  if target then
    scroll:SetVerticalScroll(math.max(0, math.min(scroll:GetVerticalScrollRange(), target)))
  end
end
_PUI_ScrollRootNavButtonIntoView = PUI_OptionsProfiler:Def("_PUI_ScrollRootNavButtonIntoView", _PUI_ScrollRootNavButtonIntoView)

local function _PUI_UpdateRootNavSelection(frame, selectedKey)
  local previousKey = frame.__puiRootNavSelectedKey
  frame.__puiRootNavSelectedKey = selectedKey

  local selectedButton
  for _, btn in ipairs(frame.__puiRootNavHost.__puiButtons) do
    if btn.__puiNode and btn:IsShown() then
      local isSelected = btn.__puiSectionKey == selectedKey
      if isSelected or btn.__puiSectionKey == previousKey then
        _PUI_StyleRootNavButton(btn, btn.__puiNode, isSelected)
      end
      if isSelected then
        selectedButton = btn
      end
    end
  end

  _PUI_ScrollRootNavButtonIntoView(frame, selectedButton)
end
_PUI_UpdateRootNavSelection = PUI_OptionsProfiler:Def("_PUI_UpdateRootNavSelection", _PUI_UpdateRootNavSelection)

local function _PUI_CancelRootNavSearchIndex(frame)
  if frame.__puiRootNavSearchIndexTimer then
    frame.__puiRootNavSearchIndexTimer:Cancel()
    frame.__puiRootNavSearchIndexTimer = nil
  end
  frame.__puiOpenFirstSearchResult = nil
end
_PUI_CancelRootNavSearchIndex = PUI_OptionsProfiler:Def("_PUI_CancelRootNavSearchIndex", _PUI_CancelRootNavSearchIndex)

local function _PUI_OpenFirstRootNavSearchResult(frame)
  local host = frame.__puiRootNavHost
  if not host or not host:IsShown() then
    return
  end

  for _, button in ipairs(host.__puiButtons) do
    if button:IsShown() and not button.__puiDisabled then
      button:Click()
      return
    end
  end
end
_PUI_OpenFirstRootNavSearchResult = PUI_OptionsProfiler:Def("_PUI_OpenFirstRootNavSearchResult", _PUI_OpenFirstRootNavSearchResult)

local function _PUI_RefreshRootRegistryNav(frame)

  if not frame.__puiRootNavSearch then
    local search = CreateFrame("EditBox", nil, frame.__puiNavShell, "BackdropTemplate")
    search:SetAutoFocus(false)
    search:SetHeight(ns.Theme.GetOptionsPointerTargetSize(30))
    search:SetFontObject(GameFontHighlightSmall)
    search:SetTextInsets(10, 10, 0, 0)
    search:SetMaxLetters(64)
    search.__puiOptionsFontOwned = true
    search.__puiProminentInput = true

    search.__puiPlaceholder = search:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    search.__puiPlaceholder.__puiOptionsFontOwned = true
    search.__puiPlaceholder:SetPoint("LEFT", search, "LEFT", 10, 0)
    search.__puiPlaceholder:SetPoint("RIGHT", search, "RIGHT", -10, 0)
    search.__puiPlaceholder:SetJustifyH("LEFT")
    search.__puiPlaceholder:SetText("Search settings")

    ns.Theme.ApplyFont(search.__puiPlaceholder, "tiny", 10)

    search:SetScript("OnEnter", PUI_OptionsProfiler:DefCallback("_PUI_RefreshRootRegistryNav > search.SetScript OnEnter", function(self)
      OptionsTooltip:SetOwner(self, "ANCHOR_RIGHT")
      OptionsTooltip:SetText("Search settings", 1, 1, 1, 1, true)
      OptionsTooltip:AddLine("Type at least 2 letters to search settings.", 0.78, 0.78, 0.82, true)
      OptionsTooltip:AddLine("Press Enter to open the first result.", 0.55, 0.68, 0.86, true)
      OptionsTooltip:Show()
    end))

    search:SetScript("OnLeave", PUI_OptionsProfiler:DefCallback("_PUI_RefreshRootRegistryNav > search.SetScript OnLeave", function(self)
      if OptionsTooltip:IsOwned(self) then
        OptionsTooltip:Hide()
      end
    end))

    search:SetScript("OnEditFocusGained", PUI_OptionsProfiler:DefCallback("_PUI_RefreshRootRegistryNav > search.SetScript OnEditFocusGained", function(self)
      self.__puiPlaceholder:SetShown(self:GetText() == "")
    end))

    search:SetScript("OnEditFocusLost", PUI_OptionsProfiler:DefCallback("_PUI_RefreshRootRegistryNav > search.SetScript OnEditFocusLost", function(self)
      self.__puiPlaceholder:SetShown(self:GetText() == "")
    end))

    search:SetScript("OnEscapePressed", PUI_OptionsProfiler:DefCallback("_PUI_RefreshRootRegistryNav > search.SetScript OnEscapePressed", function(self)
      if self:GetText() ~= "" then
        self:SetText("")
      else
        self:ClearFocus()
      end
    end))

    search:SetScript("OnEnterPressed", PUI_OptionsProfiler:DefCallback("_PUI_RefreshRootRegistryNav > search.SetScript OnEnterPressed", function(self)
      self:ClearFocus()

      if frame.__puiRootNavSearchNormalized then
        if frame.__puiRootNavSearchIndexTimer then
          frame.__puiOpenFirstSearchResult = true
        else
          _PUI_OpenFirstRootNavSearchResult(frame)
        end
      end
    end))

    search:SetScript("OnTextChanged", PUI_OptionsProfiler:DefCallback("_PUI_RefreshRootRegistryNav > search.SetScript OnTextChanged", function(self)
      local text = self:GetText()
      local normalized = _PUI_NormalizeRootNavSearch(text)

      self.__puiPlaceholder:SetShown(text == "")

      if normalized == (frame.__puiRootNavSearchNormalized or "") then
        return
      end

      frame.__puiRootNavSearchNormalized = normalized ~= "" and normalized or nil
      frame.__puiOpenFirstSearchResult = nil

      if normalized == "" then
        _PUI_CancelRootNavSearchIndex(frame)
      end
      if frame.__puiRootNavScroll then
        frame.__puiRootNavScroll:SetVerticalScroll(0)
      end

      _PUI_RefreshRootRegistryNav(frame)
    end))

    frame.__puiRootNavSearch = search
  end

  local search = frame.__puiRootNavSearch
  local searchColors = ns.Theme.GetColors()

  ns.Theme.WidgetSkins.UIEditBox(search)
  ns.KeyboardNavigation.RegisterFrame(search, "text", "search")
  local searchHeight = ns.Theme.GetOptionsPointerTargetSize(30)
  search:SetHeight(searchHeight)

  ns.Theme.ApplyFont(search, "body", 11)
  ns.Theme.ApplyFont(search.__puiPlaceholder, "tiny", 10)
  search:SetTextColor(searchColors.text[1], searchColors.text[2], searchColors.text[3], searchColors.text[4])
  search.__puiPlaceholder:SetTextColor(
    searchColors.text[1],
    searchColors.text[2],
    searchColors.text[3],
    searchColors.text[4] * 0.62
  )

  search:SetParent(frame.__puiNavShell)
  search:SetFrameStrata(frame:GetFrameStrata())
  search:SetFrameLevel(frame.__puiNavShell:GetFrameLevel() + 80)
  search:ClearAllPoints()
  search:SetPoint("TOPLEFT", frame.__puiNavShell, "TOPLEFT", 14, -16)
  search:SetPoint("TOPRIGHT", frame.__puiNavShell, "TOPRIGHT", -16, -16)
  search:Show()

  local searchText = frame.__puiRootNavSearchNormalized or ""
  local nodes, roots = _PUI_GetRootRegistryNavNodes(searchText)

  if roots and not frame.__puiRootNavSearchIndexTimer and frame:IsShown() then
    local index = 0
    local build
    local function ContinueSearchIndex()
      frame.__puiRootNavSearchIndexTimer = nil
      local start = debugprofilestop()

      repeat
        if build and (#build.pending == 0 or build.rec.__puiSearchBuild ~= build) then
          if build.rec.__puiSearchBuild == build then
            build.rec.__puiSearchBuild = nil
            build.rec.__puiSearchEntries = build.entries
          end
          build = nil
        end

        if build then
          _PUI_IndexNextSearchOption(build)
        else
          local node
          repeat
            index = index + 1
            node = roots[index]
          until not node or (optionsRegistry[node.key] == node.rec and not node.rec.__puiSearchEntries)

          if not node then
            _PUI_RefreshRootRegistryNav(frame)
            if frame.__puiOpenFirstSearchResult and not frame.__puiRootNavSearchIndexTimer then
              frame.__puiOpenFirstSearchResult = nil
              _PUI_OpenFirstRootNavSearchResult(frame)
            end
            return
          end

          build = _PUI_BeginRootNavProviderIndex(node)
        end
      until debugprofilestop() - start >= PUI_ROOT_NAV_SEARCH_INDEX_MS

      frame.__puiRootNavSearchIndexTimer = C_Timer.NewTimer(0, ContinueSearchIndex)
    end
    ContinueSearchIndex = PUI_OptionsProfiler:DefCallback("_PUI_RefreshRootRegistryNav > ContinueSearchIndex", ContinueSearchIndex)

    frame.__puiRootNavSearchIndexTimer = C_Timer.NewTimer(0, ContinueSearchIndex)
  end

  if not nodes or #nodes == 0 then
    if frame.__puiRootNavHost then
      frame.__puiRootNavHost:Hide()
    end
    if frame.__puiRootNavScroll then
      frame.__puiRootNavScroll:Hide()
    end
    if frame.__puiRootNavSearchPanel then
      frame.__puiRootNavSearchPanel:Hide()
    end

    if not frame.__puiRootNavNoResults then
      frame.__puiRootNavNoResults = frame.__puiNavShell:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      frame.__puiRootNavNoResults.__puiOptionsFontOwned = true
      frame.__puiRootNavNoResults:SetJustifyH("CENTER")
      frame.__puiRootNavNoResults:SetJustifyV("TOP")
      frame.__puiRootNavNoResults:SetWordWrap(true)
    end

    ns.Theme.ApplyFont(frame.__puiRootNavNoResults, "tiny", 10)
    frame.__puiRootNavNoResults:SetTextColor(
      searchColors.text[1],
      searchColors.text[2],
      searchColors.text[3],
      searchColors.text[4] * 0.72
    )

    frame.__puiRootNavNoResults:SetParent(frame.__puiNavShell)
    frame.__puiRootNavNoResults:SetPoint("TOPLEFT", search, "BOTTOMLEFT", 8, -18)
    frame.__puiRootNavNoResults:SetPoint("RIGHT", search, "RIGHT", -8, 0)
    frame.__puiRootNavNoResults:SetText(nodes
      and "No settings match your search. Try fewer or shorter words, such as opacity or portrait."
      or "Searching settings…")
    frame.__puiRootNavNoResults:Show()
    return
  end

  if frame.__puiRootNavNoResults then
    frame.__puiRootNavNoResults:Hide()
  end

  if not frame.__puiRootNavScroll then
    local scroll = CreateFrame("ScrollFrame", nil, frame.__puiNavShell, "UIPanelScrollFrameTemplate")
    scroll.scrollBarHideable = true
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", PUI_OptionsProfiler:DefCallback("_PUI_RefreshRootRegistryNav > scroll.SetScript OnMouseWheel", function(self, delta)
      local maxScroll = self:GetVerticalScrollRange()
      local target = self:GetVerticalScroll() - (delta * 42)
      self:SetVerticalScroll(math.max(0, math.min(maxScroll, target)))
    end))

    scroll:SetScript("OnSizeChanged", PUI_OptionsProfiler:DefCallback("_PUI_RefreshRootRegistryNav > scroll.SetScript OnSizeChanged", function(self, width, height)
      local child = self:GetScrollChild()
      width = math.max(120, width - 24)
      local rectKey = tostring(width) .. "\030" .. tostring(math.floor(height + 0.5))

      if child and child.__puiRootNavScrollWidth ~= width then
        child.__puiRootNavScrollWidth = width
        child:SetWidth(width)
      end

      if self.__puiRootNavScrollRectKey ~= rectKey then
        self.__puiRootNavScrollRectKey = rectKey
        self:UpdateScrollChildRect()
      end
    end))

    frame.__puiRootNavScroll = scroll
  end

  local scroll = frame.__puiRootNavScroll
  local navShell = frame.__puiNavShell
  local navShellWidth = math.floor(navShell:GetWidth() + 0.5)
  local navShellHeight = math.floor(navShell:GetHeight() + 0.5)
  local scrollFrameLevel = math.max(navShell:GetFrameLevel() + 40, frame:GetFrameLevel() + 90)
  local scrollbarWidth = ns.Theme.GetOptionsPointerTargetSize(20)
  local scrollRightInset = scrollbarWidth > 20 and scrollbarWidth + 12 or 14
  local scrollChromeKey = table.concat({
    tostring(searchHeight),
    tostring(scrollRightInset),
    tostring(navShellWidth),
    tostring(navShellHeight),
    frame:GetFrameStrata(),
    tostring(scrollFrameLevel),
  }, "\030")

  if scroll.__puiRootNavScrollChromeKey ~= scrollChromeKey or scroll:GetParent() ~= navShell then
    scroll.__puiRootNavScrollChromeKey = scrollChromeKey
    scroll:SetParent(navShell)
    scroll:SetFrameStrata(frame:GetFrameStrata())
    scroll:SetFrameLevel(scrollFrameLevel)
    scroll:ClearAllPoints()
    scroll:SetPoint("TOPLEFT", navShell, "TOPLEFT", 14, -searchHeight - 28)
    scroll:SetPoint("TOPRIGHT", navShell, "TOPRIGHT", -scrollRightInset, -searchHeight - 28)
    scroll:SetPoint("BOTTOM", navShell, "BOTTOM", 0, 16)
  end
  scroll:Show()

  local searchPanel = frame.__puiRootNavSearchPanel
  if searchText ~= "" then
    if not searchPanel then
      searchPanel = CreateFrame("Frame", nil, navShell)
      searchPanel:EnableMouse(false)
      frame.__puiRootNavSearchPanel = searchPanel
    end

    searchPanel:SetParent(navShell)
    searchPanel:SetFrameStrata(scroll:GetFrameStrata())
    searchPanel:SetFrameLevel(scroll:GetFrameLevel() - 2)
    searchPanel:ClearAllPoints()
    searchPanel:SetPoint("TOPLEFT", scroll, "TOPLEFT", -6, 6)
    searchPanel:SetPoint("BOTTOMRIGHT", scroll, "BOTTOMRIGHT", 4, -6)

    local accent = searchColors.accent
    ns.Theme.SetSquareBackdrop(searchPanel, {
      bg = searchColors.control,
      border = { accent[1], accent[2], accent[3], accent[4] * 0.48 },
    }, ns.Theme.GetEdgeSize())
    searchPanel:Show()
  elseif searchPanel then
    searchPanel:Hide()
  end

  if not frame.__puiRootNavHost then
    frame.__puiRootNavHost = CreateFrame("Frame", nil, scroll)
    frame.__puiRootNavHost.__puiButtons = {}
  end

  local host = frame.__puiRootNavHost
  local hostFrameLevel = scroll:GetFrameLevel() + 1
  local hostChromeKey = table.concat({
    scrollChromeKey,
    scroll:GetFrameStrata(),
    tostring(hostFrameLevel),
  }, "\030")

  if host.__puiRootNavHostChromeKey ~= hostChromeKey or host:GetParent() ~= scroll then
    host.__puiRootNavHostChromeKey = hostChromeKey
    host:SetParent(scroll)
    host:SetFrameStrata(scroll:GetFrameStrata())
    host:SetFrameLevel(hostFrameLevel)
    host:ClearAllPoints()
    host:SetPoint("TOPLEFT", scroll, "TOPLEFT", 0, 0)
  end

  local hostWidth = math.max(120, scroll:GetWidth() - 24)
  local viewportHeight = scroll:GetHeight()
  local selectedKey = _PUI_GetSelectedRootRegistryKey()
  local navSignature = _PUI_GetRootNavSignature(nodes)

  if host.__puiRootNavWidth ~= hostWidth then
    host.__puiRootNavWidth = hostWidth
    host:SetWidth(hostWidth)
  end

  if scroll:GetScrollChild() ~= host then
    scroll:SetScrollChild(host)
  end

  ns.Theme.WidgetSkins.Scrollbar(scroll.ScrollBar)
  local scrollbarInset = scrollbarWidth > 20 and scrollbarWidth or 18
  local scrollbarXOffset = scrollRightInset - scrollbarWidth - 6
  scroll.ScrollBar:ClearAllPoints()
  scroll.ScrollBar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", scrollbarXOffset, -scrollbarInset)
  scroll.ScrollBar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", scrollbarXOffset, scrollbarInset)

  host:EnableMouse(false)
  host:Show()

  if frame.__puiRootNavSignature == navSignature
    and frame.__puiRootNavHostWidth == hostWidth
    and frame.__puiRootNavNodeCount == #nodes
    and host.__puiButtons
    and host.__puiButtons[#nodes]
  then
    host:SetHeight(math.max(viewportHeight, host.__puiRootNavContentHeight or viewportHeight))
    scroll:UpdateScrollChildRect()
    _PUI_UpdateRootNavSelection(frame, selectedKey)
    return
  end

  frame.__puiRootNavSignature = navSignature
  frame.__puiRootNavHostWidth = hostWidth
  frame.__puiRootNavNodeCount = #nodes

  local previous = nil
  local contentHeight = 0

  for i = 1, #nodes do
    local node = nodes[i]
    local meta = _PUI_GetRootNavMeta(node)
    local navHeight = tonumber(meta.navHeight) or (meta.navChild and 40 or 50)
    local titleHeight = ns.Theme.GetOptionsFontHeight("nav", meta.navChild and 10 or ((meta.navHeader or meta.searchResult) and 12 or 13))
    local description = meta.searchResult and (meta.navDescription or "") or ""
    if meta.navHeader then
      navHeight = math.max(navHeight, titleHeight + 6)
    elseif description ~= "" and description ~= node.label then
      navHeight = math.max(navHeight, titleHeight + ns.Theme.GetOptionsFontHeight("tiny", 10) + 18)
    else
      navHeight = math.max(navHeight, titleHeight + 16)
    end
    local navGap = tonumber(meta.navGap) or (meta.navChild and 4 or 10)
    local btn = host.__puiButtons[i]

    if not btn then
      btn = CreateFrame("Button", nil, host, "BackdropTemplate")
      host.__puiButtons[i] = btn
    end

    btn:SetParent(host)
    btn:SetFrameStrata(host:GetFrameStrata())
    btn:SetFrameLevel(host:GetFrameLevel() + 1)
    btn:SetHeight(navHeight)
    btn:SetAlpha(1)
    btn:EnableMouse(true)
    btn.__puiSectionKey = node.key
    btn.__puiNode = node

    btn:ClearAllPoints()
    local buttonLeft = meta.navChild and 10 or 0
    if previous then
      btn:SetPoint("TOP", previous, "BOTTOM", 0, -navGap)
      btn:SetPoint("LEFT", host, "LEFT", buttonLeft, 0)
      btn:SetPoint("RIGHT", host, "RIGHT", 0, 0)
    else
      btn:SetPoint("TOPLEFT", host, "TOPLEFT", buttonLeft, 0)
      btn:SetPoint("TOPRIGHT", host, "TOPRIGHT", 0, 0)
    end

    btn:SetScript("OnEnter", PUI_OptionsProfiler:DefCallback("_PUI_RefreshRootRegistryNav > btn.SetScript OnEnter", function(self)
      self.__puiRootNavHovered = true
      _PUI_StyleRootNavButton(self, self.__puiNode, self.__puiSectionKey == (frame.__puiRootNavSelectedKey or _PUI_GetSelectedRootRegistryKey()))

      local meta = _PUI_GetRootNavMeta(self.__puiNode)
      if meta.navHeader == true or self.__puiDisabled == true then
        return
      end

      local tooltip = OptionsTooltip
      local label = self.__puiNode and (self.__puiNode.label or self.__puiNode.name or self.__puiNode.key) or "PleebUI"
      local description = meta.navDescription or meta.pageDescription or meta.description or ""
      local help = meta.pageHelp or meta.helpText or meta.help or ""

      if description == "" and help == ""
        and self.__puiRootNavLabel:GetUnboundedStringWidth() <= self.__puiRootNavLabel:GetWidth()
      then
        return
      end

      tooltip:SetOwner(self, "ANCHOR_RIGHT")
      tooltip:SetText(label, 1, 1, 1, 1, true)

      if description ~= "" then
        tooltip:AddLine(description, 0.78, 0.78, 0.82, true)
      end

      if help ~= "" then
        tooltip:AddLine(" ")
        tooltip:AddLine(help, 0.55, 0.68, 0.86, true)
      end

      tooltip:Show()
    end))

    btn:SetScript("OnLeave", PUI_OptionsProfiler:DefCallback("_PUI_RefreshRootRegistryNav > btn.SetScript OnLeave", function(self)
      self.__puiRootNavHovered = false

      if OptionsTooltip:IsOwned(self) then
        OptionsTooltip:Hide()
      end

      _PUI_StyleRootNavButton(self, self.__puiNode, self.__puiSectionKey == (frame.__puiRootNavSelectedKey or _PUI_GetSelectedRootRegistryKey()))
    end))

    btn:RegisterForClicks("LeftButtonUp")
    btn:SetScript("OnClick", PUI_OptionsProfiler:DefCallback("_PUI_RefreshRootRegistryNav > btn.SetScript OnClick", function(self)
      if self.__puiDisabled then
        return
      end

      local node = self.__puiNode
      local meta = node and _PUI_GetRootNavMeta(node)

      if meta and meta.navExpandable == true then
        _PUI_SetRootNavGroupExpanded(meta.navGroup, not meta.navExpanded)
        if meta.navFolder or node.key == _PUI_GetSelectedRootRegistryKey() then
          _PUI_RefreshRootRegistryNav(frame)
        else
          Addon:OpenOptions({ node.key }, false, true)
        end
        return
      end

      if (not meta or meta.searchResult ~= true)
        and self.__puiSectionKey == _PUI_GetSelectedRootRegistryKey()
      then
        local homePath = _PUI_GetRootHomeSelectionPath(self.__puiSectionKey)
        if homePath and #homePath > 0 then
          Addon:OpenOptions(homePath, false, true)
        end
        return
      end

      if meta and meta.searchResult == true then
        local search = frame.__puiRootNavSearch
        if search then
          search:ClearFocus()
        end
      end

      if node.__puiFocusOptionKey then
        ns.PreviewBox.NavigateToOption(Addon, node.__puiTargetPath, nil, node.__puiFocusOptionKey)
        return
      end

      if node and type(node.__puiTargetPath) == "table" and #node.__puiTargetPath > 0 then
        Addon:OpenOptions(node.__puiTargetPath, false, true)
        return
      end

      local targetPath = _PUI_GetPreferredRootSelectionPath(self.__puiSectionKey)
      if targetPath and #targetPath > 0 then
        Addon:OpenOptions(targetPath, false, true)
      else
        Addon:OpenOptions(self.__puiSectionKey, false, true)
      end
    end))

    _PUI_StyleRootNavButton(btn, node, node.key == selectedKey)
    btn:Show()

    contentHeight = contentHeight + navHeight
    if i > 1 then
      contentHeight = contentHeight + navGap
    end

    previous = btn
  end

  for i = #nodes + 1, #host.__puiButtons do
    local btn = host.__puiButtons[i]
    btn:Hide()
    btn:ClearAllPoints()
  end

  local finalHeight = contentHeight + 4
  host.__puiRootNavContentHeight = finalHeight
  host:SetHeight(math.max(viewportHeight, finalHeight))
  frame.__puiRootNavSelectedKey = selectedKey

  scroll:UpdateScrollChildRect()

  for _, button in ipairs(host.__puiButtons) do
    if button:IsShown() and button.__puiSectionKey == selectedKey then
      _PUI_ScrollRootNavButtonIntoView(frame, button)
      break
    end
  end
end
_PUI_RefreshRootRegistryNav = PUI_OptionsProfiler:Def("_PUI_RefreshRootRegistryNav", _PUI_RefreshRootRegistryNav)

local function _PUI_RefreshRootNavOffTags(frame)
  if frame.__puiRootNavSearchNormalized then
    return
  end

  for _, button in ipairs(frame.__puiRootNavHost.__puiButtons) do
    local node = button.__puiNode
    if button:IsShown() and (node.meta.navModuleOff == true) ~= _PUI_IsRootNavModuleOff(node.key) then
      _PUI_RefreshRootRegistryNav(frame)
      return
    end
  end
end
_PUI_RefreshRootNavOffTags = PUI_OptionsProfiler:Def("_PUI_RefreshRootNavOffTags", _PUI_RefreshRootNavOffTags)

local function _PUI_RememberLastSectionFromPath(path)
  path = _PUI_GetValidatedOptionsPath(path)
  if not path then
    return
  end

  local db = _PUI_GetOptionsStateDB()
  if db then
    db.lastOptionsPath = path
    db.lastOptionsPathByRoot = db.lastOptionsPathByRoot or {}
    db.lastOptionsPathByRoot[path[1]] = _PUI_CopyOptionsPath(path)
  end
end
_PUI_RememberLastSectionFromPath = PUI_OptionsProfiler:Def("_PUI_RememberLastSectionFromPath", _PUI_RememberLastSectionFromPath)

OptionsUI.GetRootNavGroup = _PUI_GetRootNavGroup
OptionsUI.SetRootNavGroupExpanded = _PUI_SetRootNavGroupExpanded
OptionsUI.CancelRootNavSearchIndex = _PUI_CancelRootNavSearchIndex
OptionsUI.RefreshRootRegistryNav = _PUI_RefreshRootRegistryNav
OptionsUI.RefreshRootNavOffTags = _PUI_RefreshRootNavOffTags
OptionsUI.RememberLastSectionFromPath = _PUI_RememberLastSectionFromPath
