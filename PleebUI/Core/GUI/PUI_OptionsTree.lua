local _, ns = ...
local OptionsUI = {}
ns.OptionsUI = OptionsUI
local optionsRegistry = ns.Registry.Options
local PUI_OptionsProfiler = select(1, ns.Pleebug:DropIn({}))

local Addon = ns.Addon
local PUI_OPTIONS_APP = "PleebUI"

local GUI = {
  State = {
    dialogRegistered = false,
  },
}
ns.GUI = GUI

local State = GUI.State
local _PUI_OptionsApplyState = { buckets = {} }

local function _PUI_MergeApplyFlags(dst, src)
  for key, value in pairs(src) do
    if type(value) == "table" then
      local child = dst[key]
      if type(child) ~= "table" then
        child = {}
        dst[key] = child
      end
      _PUI_MergeApplyFlags(child, value)
    else
      dst[key] = value
    end
  end
end
_PUI_MergeApplyFlags = PUI_OptionsProfiler:Def("_PUI_MergeApplyFlags", _PUI_MergeApplyFlags)

local function _PUI_FlushOptionsApplyBucket(kind, flags)
  if kind == "ActionBars" then
    ns.ActionBarsCore:RefreshAll(flags)
  elseif kind == "PRD" then
    if ns.Modules.PRD then
      ns.Modules.PRD:RequestRefresh(flags)
    end
  elseif kind == "Quality" then
    ns.Modules.Quality:ApplySettings()
  elseif kind == "CombatTools" then
    ns.JobQueue:Request(ns.Modules.CombatQuality, "ApplyRuntimeSettings")
  elseif kind == "Minimap" then
    ns.Registry.Minimap:RefreshFromOptions(flags)
  elseif kind == "Dragonriding" then
    ns.Modules.Dragonriding:Refresh()
  end
end
_PUI_FlushOptionsApplyBucket = PUI_OptionsProfiler:Def("_PUI_FlushOptionsApplyBucket", _PUI_FlushOptionsApplyBucket)

function Addon:ApplyOptionsChange(kind, flags)
  if kind == "UnitFrames" or kind == "CastBar" then
    local module = ns.Modules[kind]
    if module then
      ns.JobQueue:Request(module, "ApplyOptions", flags)
      if kind == "UnitFrames" then ns.UFPreview.RefreshAuraManagerPreview() end
    end
    return
  end
  local buckets = _PUI_OptionsApplyState.buckets
  local bucket = buckets[kind]
  if not bucket then
    bucket = { flags = {}, queued = false }
    buckets[kind] = bucket
  end

  _PUI_MergeApplyFlags(bucket.flags, flags)

  if bucket.queued then
    return
  end

  bucket.queued = true

  C_Timer.After(0, PUI_OptionsProfiler:DefCallback("Addon.ApplyOptionsChange > C_Timer.After", function()
    local pending = bucket.flags
    bucket.flags = {}
    bucket.queued = false
    _PUI_FlushOptionsApplyBucket(kind, pending)
  end))
end
Addon.ApplyOptionsChange = PUI_OptionsProfiler:Def("Addon.ApplyOptionsChange", Addon.ApplyOptionsChange)

local _PUI_CopyOptionsPath

local function _PUI_ClearOptionsProviderCache(rec)
  if not rec then
    return
  end

  rec.__puiOptions = nil
  rec.__puiOptionsByPathKey = nil
  rec.__puiSearchEntries = nil
  rec.__puiSearchBuild = nil

  -- Pages registered under a parent are indexed with the parent's search entries.
  local parent = rec.parentKey and optionsRegistry[rec.parentKey]
  if parent then
    parent.__puiSearchEntries = nil
    parent.__puiSearchBuild = nil
  end
end
_PUI_ClearOptionsProviderCache = PUI_OptionsProfiler:Def("_PUI_ClearOptionsProviderCache", _PUI_ClearOptionsProviderCache)

local function _PUI_InvalidateOptionsProviderCache(sectionKey)
  if sectionKey then
    _PUI_ClearOptionsProviderCache(optionsRegistry[sectionKey])
    return
  end

  for _, rec in pairs(optionsRegistry) do
    _PUI_ClearOptionsProviderCache(rec)
  end
end
_PUI_InvalidateOptionsProviderCache = PUI_OptionsProfiler:Def("_PUI_InvalidateOptionsProviderCache", _PUI_InvalidateOptionsProviderCache)

function Addon:InvalidateOptionsRender(sectionKey)
  _PUI_InvalidateOptionsProviderCache(sectionKey)
  ns.__puiAceOptions = nil
  State.optionsRoot = nil
  State.optionsRootPathKey = nil

  local frame = Addon._OptionsWindow
  if frame then
    frame.__puiLastRenderedOptionsPathKey = nil
    if frame.__puiRootNavSearchNormalized then
      frame.__puiRootNavSignature = nil
    end
  end
end
Addon.InvalidateOptionsRender = PUI_OptionsProfiler:Def("Addon.InvalidateOptionsRender", Addon.InvalidateOptionsRender)

function Addon:NotifyOptionsTreeChanged(sectionKey, targetPath, afterSelect)
  self:InvalidateOptionsRender(sectionKey)

  if ns.OptionsLifecycle.RefreshModel(targetPath, afterSelect) then return end

  LibStub("AceConfigRegistry-3.0"):NotifyChange(PUI_OPTIONS_APP)

  local frame = Addon._OptionsWindow

  if not (frame and frame.__puiCustomOptionsWindow and frame:IsShown() and targetPath) then
    return
  end

  local pathGeneration = State.optionsPathGeneration or 0

  C_Timer.After(0, PUI_OptionsProfiler:DefCallback("Addon.NotifyOptionsTreeChanged > C_Timer.After", function()
    if not (frame and frame:IsShown())
      or (State.optionsPathGeneration or 0) ~= pathGeneration
    then
      return
    end

    Addon:OpenOptions(targetPath, false, true)

    if type(afterSelect) == "function" then
      local selectedGeneration = State.optionsPathGeneration or 0

      C_Timer.After(0, PUI_OptionsProfiler:DefCallback("Addon.NotifyOptionsTreeChanged > C_Timer.After > C_Timer.After", function()
        if frame:IsShown() and (State.optionsPathGeneration or 0) == selectedGeneration then
          afterSelect()
        end
      end))
    end
  end))
end
Addon.NotifyOptionsTreeChanged = PUI_OptionsProfiler:Def("Addon.NotifyOptionsTreeChanged", Addon.NotifyOptionsTreeChanged)

local function _PUI_SortRegistryNodes(a, b)
  if a.order == b.order then
    return tostring(a.name) < tostring(b.name)
  end
  return a.order < b.order
end
_PUI_SortRegistryNodes = PUI_OptionsProfiler:Def("_PUI_SortRegistryNodes", _PUI_SortRegistryNodes)

local function _PUI_GetSortedRegistryNodes()
  local nodes = {}

  for key, rec in pairs(optionsRegistry) do
    nodes[#nodes + 1] = {
      key = key,
      name = rec.name,
      label = rec.label,
      order = rec.order,
      parentKey = rec.parentKey,
      factory = rec.factory,
      meta = rec.meta,
      rec = rec,
    }
  end

  table.sort(nodes, _PUI_SortRegistryNodes)
  return nodes
end
_PUI_GetSortedRegistryNodes = PUI_OptionsProfiler:Def("_PUI_GetSortedRegistryNodes", _PUI_GetSortedRegistryNodes)

local _PUI_GetSectionPath
local _PUI_GetValidatedOptionsPath
local _PUI_GetStoredOptionsPath
local _PUI_GetCurrentOptionsPath
local _PUI_GetFallbackOptionsPath

local function _PUI_GetFirstSelectableRegistryKey()
  for _, node in ipairs(_PUI_GetSortedRegistryNodes()) do
    if not node.parentKey or node.parentKey == "" then
      return node.key
    end
  end

  return nil
end
_PUI_GetFirstSelectableRegistryKey = PUI_OptionsProfiler:Def("_PUI_GetFirstSelectableRegistryKey", _PUI_GetFirstSelectableRegistryKey)

local PUI_DEFAULT_OPTIONS_CHILD = {
  unitframes = "general",
  ACTIONBARS = "general",
  CooldownManager = "overview",
  PRD = "health",
  CombatTools = "combatTab",
  Quality = "itemsTab",
}

local function _PUI_IsRootRegistryKey(sectionKey)
  local rec = optionsRegistry[sectionKey]
  return rec and (not rec.parentKey or rec.parentKey == "") or false
end
_PUI_IsRootRegistryKey = PUI_OptionsProfiler:Def("_PUI_IsRootRegistryKey", _PUI_IsRootRegistryKey)

local function _PUI_GetFirstChildRegistryKey(parentKey)
  if PUI_DEFAULT_OPTIONS_CHILD[parentKey] then
    return PUI_DEFAULT_OPTIONS_CHILD[parentKey]
  end

  local nodes = _PUI_GetSortedRegistryNodes()
  for i = 1, #nodes do
    local node = nodes[i]
    if node.parentKey == parentKey then
      return node.key
    end
  end

  return nil
end
_PUI_GetFirstChildRegistryKey = PUI_OptionsProfiler:Def("_PUI_GetFirstChildRegistryKey", _PUI_GetFirstChildRegistryKey)

local function _PUI_GetRootHomeSelectionPath(sectionKey)
  local path = _PUI_GetSectionPath(sectionKey)
  if not path or #path == 0 then
    return nil
  end

  local firstChildKey = _PUI_GetFirstChildRegistryKey(sectionKey)
  if firstChildKey then
    path[#path + 1] = firstChildKey
  end

  return _PUI_GetValidatedOptionsPath(path)
end
_PUI_GetRootHomeSelectionPath = PUI_OptionsProfiler:Def("_PUI_GetRootHomeSelectionPath", _PUI_GetRootHomeSelectionPath)

local function _PUI_GetPreferredRootSelectionPath(sectionKey)
  local stateDB = Addon.db.global.pui.optionsState
  local rootPaths = stateDB and stateDB.lastOptionsPathByRoot
  local rememberedPath = rootPaths and _PUI_GetValidatedOptionsPath(rootPaths[sectionKey])
  if rememberedPath and rememberedPath[1] == sectionKey then
    return rememberedPath
  end

  return _PUI_GetRootHomeSelectionPath(sectionKey)
end
_PUI_GetPreferredRootSelectionPath = PUI_OptionsProfiler:Def("_PUI_GetPreferredRootSelectionPath", _PUI_GetPreferredRootSelectionPath)

local function _PUI_ShouldCacheProviderOptions(node)
  return node.rec.disableProviderCache ~= true
end
_PUI_ShouldCacheProviderOptions = PUI_OptionsProfiler:Def("_PUI_ShouldCacheProviderOptions", _PUI_ShouldCacheProviderOptions)

local function _PUI_GetProviderOptionsCacheKey(rec, activePath)
  if rec.dynamicOptions ~= true then
    return "__root"
  end

  activePath = activePath or State.currentOptionsPath or ns._PUIActiveOptionsPath
  if rec.optionsCacheKey then
    return rec.optionsCacheKey(activePath)
  end
  return tostring(type(activePath) == "table" and activePath[2] or "")
end
_PUI_GetProviderOptionsCacheKey = PUI_OptionsProfiler:Def("_PUI_GetProviderOptionsCacheKey", _PUI_GetProviderOptionsCacheKey)

local function _PUI_SanitizeOptionsNode(opts)
  if type(opts) ~= "table" then
    return opts
  end

  for k in pairs(opts) do
    if type(k) == "string" and k:match("^__pui") then
      opts[k] = nil
    end
  end

  local optType = opts.type

  if optType ~= "group"
    and optType ~= "description"
    and optType ~= "header"
  then
    opts.width = nil
    opts.fullWidth = nil
    opts.fixedWidth = nil
  end

  if (optType == "select" or optType == "multiselect") and opts.values == nil then
    opts.values = {}
  end

  if type(opts.args) == "table" then
    for _, child in pairs(opts.args) do
      _PUI_SanitizeOptionsNode(child)
    end
  end

  return opts
end
_PUI_SanitizeOptionsNode = PUI_OptionsProfiler:Def("_PUI_SanitizeOptionsNode", _PUI_SanitizeOptionsNode)

local function _PUI_CreateProviderOption(node, activePath)
  local rec = node.rec
  local useCache = _PUI_ShouldCacheProviderOptions(node)
  local cacheKey = _PUI_GetProviderOptionsCacheKey(rec, activePath)
  local cachedOptions

  if useCache then
    if rec.dynamicOptions == true then
      local optionsByPathKey = rec.__puiOptionsByPathKey
      cachedOptions = optionsByPathKey and optionsByPathKey[cacheKey] or nil
    else
      cachedOptions = rec.__puiOptions
    end
  end

  if type(cachedOptions) == "table" then
    local opts = cachedOptions
    opts.type = opts.type or "group"
    opts.name = opts.name or node.name or node.key or "PleebUI"
    opts.order = node.order or opts.order or 50
    opts.args = opts.args or {}
    return opts
  end

  local provider = useCache and rec.__puiProvider or nil
  if not provider then
    provider = node.factory(Addon)

    if useCache then
      rec.__puiProvider = provider
    end
  end

  local opts = _PUI_SanitizeOptionsNode(provider:GetOptions())
  opts.type = opts.type or "group"
  opts.name = opts.name or node.name or node.key or "PleebUI"
  opts.order = node.order or opts.order or 50
  opts.args = opts.args or {}

  if not rec.ownerKey and node.key ~= "Profiles" then
    ns.OptionsSchema.Apply(opts, node.key)
  end

  if useCache then
    if rec.dynamicOptions == true then
      rec.__puiOptionsByPathKey = rec.__puiOptionsByPathKey or {}
      rec.__puiOptionsByPathKey[cacheKey] = opts
    else
      rec.__puiOptions = opts
    end
  end

  return opts
end
_PUI_CreateProviderOption = PUI_OptionsProfiler:Def("_PUI_CreateProviderOption", _PUI_CreateProviderOption)

_PUI_GetSectionPath = PUI_OptionsProfiler:Def("_PUI_GetSectionPath", function(sectionKey)
  if not optionsRegistry[sectionKey] then
    return nil
  end

  local path = {}
  local key = sectionKey

  while key do
    path[#path + 1] = key
    key = optionsRegistry[key].parentKey
    if key == "" then
      key = nil
    end
  end

  local out = {}
  for i = #path, 1, -1 do
    out[#out + 1] = path[i]
  end

  return out
end)

_PUI_CopyOptionsPath = PUI_OptionsProfiler:Def("_PUI_CopyOptionsPath", function(path)
  if type(path) ~= "table" or #path == 0 then
    return nil
  end

  local out = {}
  for i = 1, #path do
    local segment = path[i]
    if type(segment) ~= "string" or segment == "" then
      return nil
    end
    out[#out + 1] = segment
  end

  return (#out > 0) and out or nil
end)

local _PUI_GetOptionsStateDB

local function _PUI_BuildOptionsPath(sectionKey, inlineTabKey, key)
  local path = _PUI_GetSectionPath(sectionKey)
  if not path or #path == 0 then
    return nil
  end

  if type(inlineTabKey) == "string" and inlineTabKey ~= "" then
    path[#path + 1] = inlineTabKey
  end

  if type(key) == "string" and key ~= "" then
    path[#path + 1] = key
  end

  return path
end
_PUI_BuildOptionsPath = PUI_OptionsProfiler:Def("_PUI_BuildOptionsPath", _PUI_BuildOptionsPath)

local PUI_RENDER_OPTIONS_ROOTS = setmetatable({}, { __mode = "k" })
local PUI_RENDER_OPTIONS_GROUPS = setmetatable({}, { __mode = "k" })

local function _PUI_IsInlineOptionsGroup(option)
  if option.dialogInline ~= nil then
    return option.dialogInline
  end
  if option.guiInline ~= nil then
    return option.guiInline
  end
  return option.inline == true
end
_PUI_IsInlineOptionsGroup = PUI_OptionsProfiler:Def("_PUI_IsInlineOptionsGroup", _PUI_IsInlineOptionsGroup)

function GUI.CopyOptionsNode(src, seen, deferGroups, inheritedInline)
  if type(src) ~= "table" then
    return src
  end

  seen = seen or {}
  if seen[src] then
    return seen[src]
  end

  local out = {}
  seen[src] = out

  for k, v in pairs(src) do
    if k == "handler" then
      out[k] = v
    elseif k == "args" and src.type == "group" and deferGroups then
      local args = {}
      out.args = args
      local inline = inheritedInline or _PUI_IsInlineOptionsGroup(src)
      for key, child in pairs(v) do
        if child.type == "group" and not inline and not _PUI_IsInlineOptionsGroup(child) then
          -- Navigation can read unopened groups without preparing their controls.
          args[key] = child
        else
          args[key] = GUI.CopyOptionsNode(child, seen, deferGroups, inline)
        end
      end
    elseif type(v) == "table" then
      out[k] = GUI.CopyOptionsNode(v, seen, deferGroups)
    else
      out[k] = v
    end
  end

  local control = out.dialogControl or out.control

  if out.type == "toggle" and (control == nil or control == "CheckBox") then
    out.dialogControl = "PUI_Checkbox"
    out.control = nil
  elseif out.type == "execute"
    and out.image == nil
    and (control == nil or control == "Button")
  then
    out.dialogControl = "PUI_Button"
    out.control = nil
  elseif out.type == "range" and (control == nil or control == "Slider") then
    out.dialogControl = "PUI_Slider"
    out.control = nil
  elseif out.type == "select" and control == "LSM30_Font" then
    out.dialogControl = "PUI_FontDropdown"
    out.control = nil
  elseif (out.type == "select" and out.style ~= "radio" or out.type == "multiselect")
    and (control == nil or control == "Dropdown")
  then
    out.dialogControl = "PUI_Dropdown"
    out.control = nil
  elseif out.type == "input" then
    if out.multiline then
      if control == nil or control == "MultiLineEditBox" then
        out.dialogControl = "PUI_MultiLineEditBox"
        out.control = nil
      end
    elseif control == nil or control == "EditBox" then
      out.dialogControl = "PUI_EditBox"
      out.control = nil
    end
  elseif out.type == "description" and (control == nil or control == "Label") then
    out.dialogControl = "PUI_Label"
    out.control = nil
  elseif out.type == "header" and (control == nil or control == "Heading") then
    out.dialogControl = "PUI_Heading"
    out.control = nil
  end

  if deferGroups and out.type == "group" then
    PUI_RENDER_OPTIONS_GROUPS[out] = true
  end

  return out
end
GUI.CopyOptionsNode = PUI_OptionsProfiler:Def("GUI.CopyOptionsNode", GUI.CopyOptionsNode)

local PUI_COLUMN_WIDTH_OPTION_TYPES = {
  toggle = true,
  range = true,
  select = true,
  multiselect = true,
  input = true,
  multiline = true,
  color = true,
  execute = true,
  keybinding = true,
}

-- Options whose width follows the column setting. The value is the row share the page arranged, or false.
local PUI_COLUMN_WIDTH_SHARES = setmetatable({}, { __mode = "k" })

local function _PUI_ApplyColumnWidthMetadata(option, seen, inheritedInline)
  if type(option) ~= "table" then
    return
  end

  seen = seen or {}
  if seen[option] then
    return
  end
  seen[option] = true

  if option.hidden ~= true and PUI_COLUMN_WIDTH_OPTION_TYPES[option.type] == true
    and PUI_COLUMN_WIDTH_SHARES[option] == nil
  then
    if option.width == nil or option.width == "normal" then
      option.width = "relative"
      option.relWidth = 1
      PUI_COLUMN_WIDTH_SHARES[option] = false
    elseif option.width == "relative" and type(option.relWidth) == "number" and option.relWidth < 1 then
      PUI_COLUMN_WIDTH_SHARES[option] = option.relWidth
    end
  end

  local args = option.args
  if type(args) == "table" then
    local inline = inheritedInline or _PUI_IsInlineOptionsGroup(option)
    for _, child in pairs(args) do
      if inline or child.type ~= "group" or _PUI_IsInlineOptionsGroup(child) then
        _PUI_ApplyColumnWidthMetadata(child, seen, inline)
      end
    end
  end
end
_PUI_ApplyColumnWidthMetadata = PUI_OptionsProfiler:Def("_PUI_ApplyColumnWidthMetadata", _PUI_ApplyColumnWidthMetadata)

local columnFitRefreshQueued = false

-- The column setting names how many columns fit on its page, which is only known once the page is laid out.
local function _PUI_UpdateColumnFit(columns)
  if State.fittingColumns == columns then return end
  State.fittingColumns = columns
  if columnFitRefreshQueued then return end
  columnFitRefreshQueued = true
  C_Timer.After(0, PUI_OptionsProfiler:DefCallback("_PUI_UpdateColumnFit > C_Timer.After", function()
    columnFitRefreshQueued = false
    ns.OptionsLifecycle.RefreshModel()
  end))
end
_PUI_UpdateColumnFit = PUI_OptionsProfiler:Def("_PUI_UpdateColumnFit", _PUI_UpdateColumnFit)

-- Runs before each layout, when the container knows how much room its rows really have.
function OptionsUI.ApplyColumnWidths(container)
  local availableWidth = container.content.width or container.content:GetWidth()
  for _, child in ipairs(container.children) do
    local option = child:GetUserData("option")
    local arrangedShare = option and PUI_COLUMN_WIDTH_SHARES[option]
    if arrangedShare ~= nil and child.width == "relative" then
      child.relWidth = ns.Theme.GetOptionsRowShare(availableWidth, arrangedShare)
      if availableWidth > 0 and type(option.arg) == "table" and option.arg.puiShowsColumnFit then
        _PUI_UpdateColumnFit(ns.Theme.GetFittingOptionsColumns(availableWidth))
      end
    end
    if child.SetStacked and availableWidth > 0 then
      local rowWidth = child.width == "relative" and availableWidth * child.relWidth
        or child.width == "fill" and availableWidth
      child:SetStacked(rowWidth and rowWidth < ns.Theme.GetOptionsRowMinimumWidth())
    end
  end
end
OptionsUI.ApplyColumnWidths = PUI_OptionsProfiler:Def("OptionsUI.ApplyColumnWidths", OptionsUI.ApplyColumnWidths)

function GUI.PrepareOptionsGroup(root, path)
  if not PUI_RENDER_OPTIONS_ROOTS[root] then
    return
  end

  local group = root
  for index = 1, #path do
    local key = path[index]
    local args = group.args
    if group.plugins then
      for _, pluginArgs in pairs(group.plugins) do
        if pluginArgs[key] then
          args = pluginArgs
          break
        end
      end
    end

    local child = args[key]
    if type(child) ~= "table" or child.type ~= "group" then
      return
    end
    if not PUI_RENDER_OPTIONS_GROUPS[child] then
      child = GUI.CopyOptionsNode(child, nil, true)
      args[key] = child
    end
    group = child
  end

  _PUI_ApplyColumnWidthMetadata(group)
  return group
end
GUI.PrepareOptionsGroup = PUI_OptionsProfiler:Def("GUI.PrepareOptionsGroup", GUI.PrepareOptionsGroup)

local function _PUI_BuildActiveOptionsTree(activePath)
  local root = {
    type = "group",
    name = "PleebUI",
    childGroups = "tree",
    args = {},
  }

  local nodes = _PUI_GetSortedRegistryNodes()
  local activeRootKey = type(activePath) == "table" and activePath[1] or nil
  local activeChildKey = type(activePath) == "table" and activePath[2] or nil

  if not activeRootKey then
    activeRootKey = _PUI_GetFirstSelectableRegistryKey()
  end

  if not activeChildKey then
    activeChildKey = _PUI_GetFirstChildRegistryKey(activeRootKey)
  end

  local childrenByParent = {}
  for i = 1, #nodes do
    local node = nodes[i]
    if node.parentKey and node.parentKey ~= "" then
      childrenByParent[node.parentKey] = childrenByParent[node.parentKey] or {}
      childrenByParent[node.parentKey][#childrenByParent[node.parentKey] + 1] = node
    end
  end

  local built = {}

  local function BuildNode(node)
    if not node then
      return nil
    end

    if built[node.key] then
      return built[node.key]
    end

    local sourceOption = _PUI_CreateProviderOption(node, activePath)
    local option = GUI.CopyOptionsNode(sourceOption, nil, true)
    local kids = childrenByParent[node.key]

    if kids and #kids > 0 then
      option.type = option.type or "group"
      option.name = option.name or node.name or node.key
      option.childGroups = option.childGroups or "tree"
      option.args = option.args or {}

      for i = 1, #kids do
        local child = kids[i]
        option.args[child.key] = BuildNode(child)
      end
    end

    option.order = node.order or option.order or 50

    built[node.key] = option
    return option
  end
  BuildNode = PUI_OptionsProfiler:DefCallback("_PUI_BuildActiveOptionsTree > BuildNode", BuildNode)

  for i = 1, #nodes do
    local node = nodes[i]
    if not node.parentKey or node.parentKey == "" then
      if node.key == activeRootKey then
        root.args[node.key] = BuildNode(node)
      else
        root.args[node.key] = {
          type = "group",
          name = node.name or node.label or node.key,
          order = node.order or 50,
          args = {},
        }
      end
    end
  end

  PUI_RENDER_OPTIONS_ROOTS[root] = true

  return root
end
_PUI_BuildActiveOptionsTree = PUI_OptionsProfiler:Def("_PUI_BuildActiveOptionsTree", _PUI_BuildActiveOptionsTree)

local function _PUI_GetOptionsRootPathKey(path)
  local rootKey = type(path) == "table" and path[1] or nil
  if not rootKey then
    return "__root"
  end

  local rec = optionsRegistry[rootKey]
  if rec and rec.dynamicOptions == true then
    return rootKey .. "\031" .. _PUI_GetProviderOptionsCacheKey(rec, path)
  end

  return rootKey
end
_PUI_GetOptionsRootPathKey = PUI_OptionsProfiler:Def("_PUI_GetOptionsRootPathKey", _PUI_GetOptionsRootPathKey)

local function _PUI_GetOptionsRoot()
  local activePath = _PUI_CopyOptionsPath(State.currentOptionsPath) or _PUI_GetStoredOptionsPath()
  local pathKey = _PUI_GetOptionsRootPathKey(activePath)

  if State.optionsRoot and State.optionsRootPathKey == pathKey then
    return State.optionsRoot
  end

  local root = _PUI_BuildActiveOptionsTree(activePath)
  State.optionsRoot = root
  State.optionsRootPathKey = pathKey
  ns.__puiAceOptions = root

  return root
end
_PUI_GetOptionsRoot = PUI_OptionsProfiler:Def("_PUI_GetOptionsRoot", _PUI_GetOptionsRoot)

local function _PUI_RebindOptionsGroup(widget)
  local user = widget and widget:GetUserDataTable()
  if not user
    or user.appName ~= PUI_OPTIONS_APP
    or type(user.path) ~= "table"
  then
    return false
  end

  local options = _PUI_GetOptionsRoot()
  local option = GUI.PrepareOptionsGroup(options, user.path)
  if not option then
    return false
  end

  user.options = options
  user.option = option
  return true
end
_PUI_RebindOptionsGroup = PUI_OptionsProfiler:Def("_PUI_RebindOptionsGroup", _PUI_RebindOptionsGroup)

local function _PUI_DoesOptionsPathExist(path)
  path = _PUI_CopyOptionsPath(path)
  if not path then
    return false
  end

  local registry = ns.Registry.Options
  local rootKey = path[1]
  local rootRec = rootKey and registry[rootKey] or nil

  if type(rootRec) ~= "table" then
    return false
  end

  if #path == 1 then
    return true
  end

  local knownLazyChildren = {
    unitframes = {
      general = true,
      player = true,
      target = true,
      focus = true,
      boss = true,
      party = true,
      raid = true,
    },
    PRD = {
      general = true,
      health = true,
      primary = true,
      secondary = true,
    },
    CombatTools = {
      combatTab = true,
      statusTab = true,
      cursorTab = true,
      groupTab = true,
    },
    Quality = {
      itemsTab = true,
      socialTab = true,
      interfaceTab = true,
    },
    ACTIONBARS = {
      general = true,
      ["1"] = true,
      ["2"] = true,
      ["3"] = true,
      ["4"] = true,
      ["5"] = true,
      ["6"] = true,
      ["7"] = true,
      ["8"] = true,
      ["9"] = true,
      ["10"] = true,
      ["11"] = true,
      ["12"] = true,
      special = true,
    },
    CooldownManager = {
      overview = true,
      groups = true,
      customTrackers = true,
      consumables = true,
      advanced = true,
    },
  }

  if knownLazyChildren[rootKey] and knownLazyChildren[rootKey][path[2]] and #path == 2 then
    return true
  end

  local node = {
    key = rootKey,
    name = rootRec.name or rootRec.label or rootKey,
    label = rootRec.label or rootRec.name or rootKey,
    order = rootRec.order or 50,
    parentKey = rootRec.parentKey,
    factory = rootRec.factory,
    meta = type(rootRec.meta) == "table" and rootRec.meta or {},
    rec = rootRec,
  }

  local previousActivePath = ns._PUIActiveOptionsPath
  if rootRec.dynamicOptions == true then
    ns._PUIActiveOptionsPath = path
  end

  local opts = _PUI_CreateProviderOption(node, path)

  if rootRec.dynamicOptions == true then
    ns._PUIActiveOptionsPath = previousActivePath
  end

  local current = opts

  for i = 2, #path do
    local segment = path[i]
    local childRec = registry[segment]

    if type(childRec) == "table" and childRec.parentKey == path[i - 1] then
      current = _PUI_CreateProviderOption({
        key = segment,
        name = childRec.name or childRec.label or segment,
        label = childRec.label or childRec.name or segment,
        order = childRec.order or 50,
        parentKey = childRec.parentKey,
        factory = childRec.factory,
        meta = type(childRec.meta) == "table" and childRec.meta or {},
        rec = childRec,
      }, path)
    else
      local args = current and current.args
      if type(args) ~= "table" or type(args[segment]) ~= "table" then
        return false
      end
      current = args[segment]
    end
  end

  return true
end
_PUI_DoesOptionsPathExist = PUI_OptionsProfiler:Def("_PUI_DoesOptionsPathExist", _PUI_DoesOptionsPathExist)

local function _PUI_ConfigStringToPath(configString)
  if type(configString) ~= "string" or configString == "" then
    return nil
  end

  local path = {}
  for raw in string.gmatch(configString, "([^,]+)") do
    local segment = raw and raw:match("^%s*(.-)%s*$") or nil
    if type(segment) ~= "string" or segment == "" then
      return nil
    end
    path[#path + 1] = segment
  end

  return _PUI_CopyOptionsPath(path)
end
_PUI_ConfigStringToPath = PUI_OptionsProfiler:Def("_PUI_ConfigStringToPath", _PUI_ConfigStringToPath)

_PUI_GetValidatedOptionsPath = PUI_OptionsProfiler:Def("_PUI_GetValidatedOptionsPath", function(path)
  path = _PUI_CopyOptionsPath(path)
  local record = path and optionsRegistry[path[1]]
  if record and record.parentKey and record.parentKey ~= "" then
    local sectionPath = _PUI_GetSectionPath(path[1])
    for index = 2, #path do
      sectionPath[#sectionPath + 1] = path[index]
    end
    path = sectionPath
    record = optionsRegistry[path[1]]
  end
  if record and record.resolveOptionsPath then
    path = record.resolveOptionsPath(path)
  end
  if not path or not _PUI_DoesOptionsPathExist(path) then
    return nil
  end

  return path
end)

local function _PUI_NormalizeRequestedOptionsPath(request)
  if type(request) == "table" then
    local path = _PUI_GetValidatedOptionsPath(request)
    if path and #path == 1 and _PUI_IsRootRegistryKey(path[1]) then
      return _PUI_GetPreferredRootSelectionPath(path[1]) or path
    end
    return path
  end

  if type(request) ~= "string" or request == "" then
    return nil
  end

  if string.find(request, ",", 1, true) then
    local path = _PUI_GetValidatedOptionsPath(_PUI_ConfigStringToPath(request))
    if path and #path == 1 and _PUI_IsRootRegistryKey(path[1]) then
      return _PUI_GetPreferredRootSelectionPath(path[1]) or path
    end
    return path
  end

  if _PUI_IsRootRegistryKey(request) then
    return _PUI_GetPreferredRootSelectionPath(request)
  end

  return _PUI_GetValidatedOptionsPath(_PUI_GetSectionPath(request))
end
_PUI_NormalizeRequestedOptionsPath = PUI_OptionsProfiler:Def("_PUI_NormalizeRequestedOptionsPath", _PUI_NormalizeRequestedOptionsPath)

_PUI_GetStoredOptionsPath = PUI_OptionsProfiler:Def("_PUI_GetStoredOptionsPath", function()
  local path = _PUI_GetValidatedOptionsPath(_PUI_GetOptionsStateDB().lastOptionsPath)

  if path and #path == 1 and _PUI_IsRootRegistryKey(path[1]) then
    return _PUI_GetPreferredRootSelectionPath(path[1]) or path
  end

  return path
end)

local function _PUI_OptionsPathsEqual(a, b)
  if not a or not b or #a ~= #b then
    return false
  end

  for i = 1, #a do
    if a[i] ~= b[i] then
      return false
    end
  end

  return true
end
_PUI_OptionsPathsEqual = PUI_OptionsProfiler:Def("_PUI_OptionsPathsEqual", _PUI_OptionsPathsEqual)

local function _PUI_RecordOptionsHistory(path)
  path = _PUI_GetValidatedOptionsPath(path)
  if not path or State.optionsHistoryNavigating == true then
    return
  end

  local frame = Addon._OptionsWindow
  if not (frame and frame:IsShown()) or frame.__puiRenderingOptionsPath then
    return
  end

  local history = State.optionsHistory
  if not history then
    history = {}
    State.optionsHistory = history
    State.optionsHistoryIndex = 0
  end

  local index = State.optionsHistoryIndex
  local current = history[index]

  if current and _PUI_OptionsPathsEqual(current, path) then
    return
  end

  for i = #history, index + 1, -1 do
    history[i] = nil
  end

  history[#history + 1] = _PUI_CopyOptionsPath(path)
  State.optionsHistoryIndex = #history
end
_PUI_RecordOptionsHistory = PUI_OptionsProfiler:Def("_PUI_RecordOptionsHistory", _PUI_RecordOptionsHistory)

local function _PUI_NavigateOptionsHistory(direction)
  local history = State.optionsHistory
  if not history then
    return false
  end

  local index = State.optionsHistoryIndex

  local targetIndex = index + direction

  while targetIndex >= 1 and targetIndex <= #history do
    local targetPath = _PUI_GetValidatedOptionsPath(history[targetIndex])

    if targetPath then
      State.optionsHistoryIndex = targetIndex
      State.optionsHistoryNavigating = true
      Addon:OpenOptions(targetPath, false, true)
      State.optionsHistoryNavigating = nil
      return true
    end

    targetIndex = targetIndex + direction
  end

  return false
end
_PUI_NavigateOptionsHistory = PUI_OptionsProfiler:Def("_PUI_NavigateOptionsHistory", _PUI_NavigateOptionsHistory)

_PUI_GetCurrentOptionsPath = PUI_OptionsProfiler:Def("_PUI_GetCurrentOptionsPath", function()
  return _PUI_GetValidatedOptionsPath(State.currentOptionsPath)
end)

_PUI_GetFallbackOptionsPath = PUI_OptionsProfiler:Def("_PUI_GetFallbackOptionsPath", function()
  local fallbackKey = _PUI_GetFirstSelectableRegistryKey()
  if not fallbackKey then
    return nil
  end

  return _PUI_GetPreferredRootSelectionPath(fallbackKey) or _PUI_GetValidatedOptionsPath(_PUI_GetSectionPath(fallbackKey))
end)

local function _PUI_GetToggleMode(frame, request)
  local requestedPath = _PUI_NormalizeRequestedOptionsPath(request)

  if requestedPath == nil and ((type(request) == "string" and request ~= "") or type(request) == "table") then
    requestedPath = _PUI_GetFallbackOptionsPath()
  end

  if not frame:IsShown() then
    return "Open", requestedPath
  end

  if not requestedPath then
    return "Close"
  end

  if _PUI_OptionsPathsEqual(_PUI_GetCurrentOptionsPath(), requestedPath) then
    return "Close", requestedPath
  end

  return "Open", requestedPath
end
_PUI_GetToggleMode = PUI_OptionsProfiler:Def("_PUI_GetToggleMode", _PUI_GetToggleMode)

_PUI_GetOptionsStateDB = PUI_OptionsProfiler:Def("_PUI_GetOptionsStateDB", function()
  local globalPUI = Addon.db.global.pui
  globalPUI.optionsState = globalPUI.optionsState or {}
  globalPUI.optionsState.lastOptionsSection = nil
  return globalPUI.optionsState
end)

OptionsUI.OPTIONS_APP = PUI_OPTIONS_APP
OptionsUI.GUI = GUI
OptionsUI.State = State
OptionsUI.CopyOptionsPath = _PUI_CopyOptionsPath
OptionsUI.GetSortedRegistryNodes = _PUI_GetSortedRegistryNodes
OptionsUI.GetValidatedOptionsPath = _PUI_GetValidatedOptionsPath
OptionsUI.GetStoredOptionsPath = _PUI_GetStoredOptionsPath
OptionsUI.GetCurrentOptionsPath = _PUI_GetCurrentOptionsPath
OptionsUI.GetFallbackOptionsPath = _PUI_GetFallbackOptionsPath
OptionsUI.GetRootHomeSelectionPath = _PUI_GetRootHomeSelectionPath
OptionsUI.GetPreferredRootSelectionPath = _PUI_GetPreferredRootSelectionPath
OptionsUI.CreateProviderOption = _PUI_CreateProviderOption
OptionsUI.GetOptionsStateDB = _PUI_GetOptionsStateDB
OptionsUI.BuildOptionsPath = _PUI_BuildOptionsPath
OptionsUI.COLUMN_WIDTH_OPTION_TYPES = PUI_COLUMN_WIDTH_OPTION_TYPES
OptionsUI.GetOptionsRootPathKey = _PUI_GetOptionsRootPathKey
OptionsUI.GetOptionsRoot = _PUI_GetOptionsRoot
OptionsUI.RebindOptionsGroup = _PUI_RebindOptionsGroup
OptionsUI.DoesOptionsPathExist = _PUI_DoesOptionsPathExist
OptionsUI.NormalizeRequestedOptionsPath = _PUI_NormalizeRequestedOptionsPath
OptionsUI.OptionsPathsEqual = _PUI_OptionsPathsEqual
OptionsUI.RecordOptionsHistory = _PUI_RecordOptionsHistory
OptionsUI.NavigateOptionsHistory = _PUI_NavigateOptionsHistory
OptionsUI.GetToggleMode = _PUI_GetToggleMode
OptionsUI.IsInlineOptionsGroup = _PUI_IsInlineOptionsGroup
