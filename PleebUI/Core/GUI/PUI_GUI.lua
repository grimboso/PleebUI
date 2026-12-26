local ADDON_NAME, ns = ...
local PUI_OptionsProfiler = select(1, ns.Pleebug:DropIn({}))

local Addon = ns.Addon
local AceGUI = LibStub("AceGUI-3.0")
local OptionsTooltip = LibStub("AceConfigDialog-3.0").tooltip
local PUI_OPTIONS_APP = "PleebUI"

local GUI = {
  State = {
    dialogRegistered = false,
  },
}
ns.GUI = GUI

local State = GUI.State

local function _PUI_ApplyAuraSpellIDTooltipCVarForOptions(optionsOpen)
  local enabled = optionsOpen == true

  if not enabled then
    local profile = Addon.db and Addon.db.profile
    local quality = profile and profile.quality
    enabled = quality and quality.showAuraSpellIDs == true or false
  end

  ns.AuraTooltipSettings.ApplyCVar(enabled)
end
_PUI_ApplyAuraSpellIDTooltipCVarForOptions = PUI_OptionsProfiler:Def("_PUI_ApplyAuraSpellIDTooltipCVarForOptions", _PUI_ApplyAuraSpellIDTooltipCVarForOptions)



local function _PUI_RefreshConfirmDialogSkin(f)
  ns.Theme.WidgetSkins.Frame(f)
  local acceptButton = f._reloadButton and f._reloadButton:IsShown() and f._reloadButton or f._btnYes
  ns.Theme.WidgetSkins.UIButton(acceptButton)
  ns.Theme.WidgetSkins.UIButton(f._btnNo)

  local colors = ns.Theme.GetColors()
  local tr, tg, tb, ta = ns.Theme.UnpackColor(colors.text, { 1, 1, 1, 1 })

  ns.Theme.ApplyFont(f._title, "title", 18)
  f._title:SetTextColor(tr, tg, tb, ta)

  ns.Theme.ApplyFont(f._msg, "body", 12)
  f._msg:SetTextColor(tr, tg, tb, ta)
end
_PUI_RefreshConfirmDialogSkin = PUI_OptionsProfiler:Def("_PUI_RefreshConfirmDialogSkin", _PUI_RefreshConfirmDialogSkin)


local function _PUI_StopConfirmCountdown(dialog)
  if dialog._countdown then
    dialog._countdown:Cancel()
    dialog._countdown = nil
  end
  dialog._timeLeft = nil
end
_PUI_StopConfirmCountdown = PUI_OptionsProfiler:Def("_PUI_StopConfirmCountdown", _PUI_StopConfirmCountdown)


local function _PUI_DeclineConfirmation(dialog)
  _PUI_StopConfirmCountdown(dialog)
  dialog:Hide()
  local decline = dialog._onNo
  dialog._onYes, dialog._onNo = nil, nil
  if decline then decline() end
end
_PUI_DeclineConfirmation = PUI_OptionsProfiler:Def("_PUI_DeclineConfirmation", _PUI_DeclineConfirmation)


local function _PUI_ApplyConfirmation(dialog)
  _PUI_StopConfirmCountdown(dialog)
  local accept = dialog._onYes
  dialog._onYes, dialog._onNo = nil, nil
  if accept then accept() end
end

local function _PUI_CreateConfirmReloadButton(dialog)
  local button = CreateFrame("Button", "PleebUIConfirmReloadButton", dialog, "UIPanelButtonTemplate,InsecureActionButtonTemplate")
  button:SetAllPoints(dialog._btnYes)
  button:EnableMouse(true)
  button:RegisterForClicks("AnyUp")
  button:SetAttribute("useOnKeyDown", false)
  button:SetAttribute("type", "macro")
  button:SetAttribute("macrotext", "/reload")

  -- Apply settings before Blizzard processes the hardware click's reload action.
  button:SetScript("PreClick", function()
    _PUI_ApplyConfirmation(dialog)
  end)
  button:SetScript("PostClick", function()
    dialog:Hide()
  end)

  -- Clicking this button from Lua taints the macro, so Enter and Space need real bindings while it has focus.
  button._keyboardActions = {
    usesClickBinding = true,
    focus = function()
      SetOverrideBindingClick(button, true, "ENTER", button:GetName())
      SetOverrideBindingClick(button, true, "SPACE", button:GetName())
    end,
    blur = function()
      ClearOverrideBindings(button)
    end,
  }
  return button
end

local function _PUI_SetConfirmMessage(f, inCombat)
  local text = f._text
  if f._timeLeft then
    text = text .. "\n\n" .. f._timeoutText:format(f._timeLeft)
  end
  if inCombat and f._reloadUI and f._onYes then
    text = text .. "\n\nThese changes can't be applied during combat. The button unlocks when combat ends."
  end
  f._msg:SetText(text)
end
_PUI_SetConfirmMessage = PUI_OptionsProfiler:Def("_PUI_SetConfirmMessage", _PUI_SetConfirmMessage)


local function _PUI_RefreshConfirmDialog(f, inCombat)
  local showReloadButton = f._reloadUI and not inCombat
  if showReloadButton and not f._reloadButton then
    f._reloadButton = _PUI_CreateConfirmReloadButton(f)
  end
  if f._reloadButton then
    f._reloadButton:SetShown(showReloadButton)
  end
  f._btnYes:SetShown(not showReloadButton)
  -- Pending changes may touch protected frames, so only a plain reload stays available in combat.
  local reloadLocked = f._reloadUI and f._onYes ~= nil
  f._btnYes:SetEnabled(not reloadLocked)

  local acceptButton = showReloadButton and f._reloadButton or f._btnYes
  acceptButton:SetText(f._yesText)

  _PUI_SetConfirmMessage(f, inCombat)

  _PUI_RefreshConfirmDialogSkin(f)
  if showReloadButton then
    ns.KeyboardNavigation.RegisterFrame(acceptButton, "button", "button", nil, nil, nil, acceptButton._keyboardActions)
  end
  f:SetHeight(math.max(190, math.ceil(f._msg:GetStringHeight()) + 110))
end
_PUI_RefreshConfirmDialog = PUI_OptionsProfiler:Def("_PUI_RefreshConfirmDialog", _PUI_RefreshConfirmDialog)

local function _PUI_CreateConfirmDialog()

  local f = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
  f:SetSize(420, 190)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:SetFrameLevel(9999)
  f:SetToplevel(true)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)

  ns.Theme.WidgetSkins.Frame(f)

  local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -16)
  title:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -16)
  title:SetJustifyH("LEFT")
  f._title = title

  local msg = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  msg:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -12)
  msg:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -56)
  msg:SetJustifyH("LEFT")
  msg:SetJustifyV("TOP")
  msg:SetWordWrap(true)
  f._msg = msg

  local btnYes = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  btnYes:SetSize(140, 24)
  btnYes:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 16)
  f._btnYes = btnYes
  ns.Theme.WidgetSkins.UIButton(btnYes)

  local btnNo = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  btnNo:SetSize(140, 24)
  btnNo:SetPoint("RIGHT", btnYes, "LEFT", -10, 0)
  f._btnNo = btnNo
  ns.Theme.WidgetSkins.UIButton(btnNo)

  -- Wire clicks once (no re-SetScript each open)
  btnYes:SetScript("OnClick", function()
    if f._reloadUI then
      -- The game can refuse a reload requested after other work in the same click.
      ReloadUI()
      return
    end
    f:Hide()
    _PUI_ApplyConfirmation(f)
  end)

  btnNo:SetScript("OnClick", PUI_OptionsProfiler:DefCallback("_PUI_CreateConfirmDialog > btnNo.SetScript OnClick", function()
    _PUI_DeclineConfirmation(f)
  end))

  f:SetScript("OnEvent", PUI_OptionsProfiler:DefCallback("_PUI_CreateConfirmDialog > f.SetScript OnEvent", function(self, event)
    _PUI_RefreshConfirmDialog(self, event == "PLAYER_REGEN_DISABLED")
  end))
  f:SetScript("OnHide", PUI_OptionsProfiler:DefCallback("_PUI_CreateConfirmDialog > f.SetScript OnHide", function(self)
    self:UnregisterAllEvents()
  end))

  f:Hide()
  ns.KeyboardNavigation.BindWindow(f, false, PUI_OptionsProfiler:DefCallback("_PUI_CreateConfirmDialog > ns.KeyboardNavigation.BindWindow", function() f._btnNo:Click("LeftButton") end))
  return f
end
_PUI_CreateConfirmDialog = PUI_OptionsProfiler:Def("_PUI_CreateConfirmDialog", _PUI_CreateConfirmDialog)


local function _PUI_GetConfirmDialog()
  if not Addon._PUIConfirmDialog then
    Addon._PUIConfirmDialog = _PUI_CreateConfirmDialog()
  end
  return Addon._PUIConfirmDialog
end
_PUI_GetConfirmDialog = PUI_OptionsProfiler:Def("_PUI_GetConfirmDialog", _PUI_GetConfirmDialog)


function Addon:PUI_ConfirmAction(opts)
  opts = opts or {}

  local f = _PUI_GetConfirmDialog()

  -- Asking the same timed question again only restarts its countdown.
  if f._countdown and f._onNo ~= opts.onNo then
    _PUI_DeclineConfirmation(f)
  end
  _PUI_StopConfirmCountdown(f)

  f._onYes = opts.onYes
  f._onNo  = opts.onNo
  f._reloadUI = opts.reloadUI == true
  f._text = opts.text or ""
  f._yesText = opts.yesText or YES
  if opts.timeout then
    f._timeLeft = opts.timeout
    f._timeoutText = opts.timeoutText
    f._countdown = C_Timer.NewTicker(1, PUI_OptionsProfiler:DefCallback("Addon.PUI_ConfirmAction > C_Timer.NewTicker", function()
      f._timeLeft = f._timeLeft - 1
      if f._timeLeft <= 0 then
        _PUI_DeclineConfirmation(f)
      else
        _PUI_SetConfirmMessage(f, InCombatLockdown())
      end
    end))
  end

  f._title:SetText(opts.title or "Confirm")
  f._btnNo:SetText(opts.noText or CANCEL)

  f:UnregisterAllEvents()
  if f._reloadUI then
    f:RegisterEvent("PLAYER_REGEN_DISABLED")
    f:RegisterEvent("PLAYER_REGEN_ENABLED")
  end
  _PUI_RefreshConfirmDialog(f, InCombatLockdown())

  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:ClearAllPoints()
  f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  f:Show()
  f:Raise()
  ns.KeyboardNavigation.HandleKey("TAB", true)
end
Addon.PUI_ConfirmAction = PUI_OptionsProfiler:Def("Addon.PUI_ConfirmAction", Addon.PUI_ConfirmAction)


function Addon:PUI_ConfirmResetAndReload(opts)
  local title = opts.title or "Reset"
  local text  = opts.text or "Reset settings to defaults?\n\nThis will reload the UI."

  self:PUI_ConfirmAction({
    title   = title,
    text    = text,
    yesText = opts.yesText or "Reset + Reload",
    noText  = opts.noText or CANCEL,
    reloadUI = true,
    onYes   = opts.resetFn,
  })
end
Addon.PUI_ConfirmResetAndReload = PUI_OptionsProfiler:Def("Addon.PUI_ConfirmResetAndReload", Addon.PUI_ConfirmResetAndReload)


local optionsRegistry = ns.Registry.Options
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
    ns.Modules.Quality:ApplyAll()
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
      ns.UFRuntime:Request(module, "ApplyOptions", flags)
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

  -- Pages registered under a parent are indexed with the parent's search entries.
  local parent = rec.parentKey and optionsRegistry[rec.parentKey]
  if parent then
    parent.__puiSearchEntries = nil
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
local _PUI_RefreshCustomPageShell
local _PUI_HideActiveCustomOptionsPage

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

local PUI_COLUMN_WIDTH_OWNED = setmetatable({}, { __mode = "k" })

local function _PUI_GetOptionsColumnRelWidth()
  local frame = Addon._OptionsWindow
  local content = frame and frame.__puiContentShell
  local availableWidth = content and content:GetWidth()

  return 1 / ns.Theme.GetOptionsWidgetColumns(availableWidth)
end
_PUI_GetOptionsColumnRelWidth = PUI_OptionsProfiler:Def("_PUI_GetOptionsColumnRelWidth", _PUI_GetOptionsColumnRelWidth)


local function _PUI_ApplyColumnWidthMetadata(option, relWidth, seen, inheritedInline)
  if type(option) ~= "table" then
    return
  end

  seen = seen or {}
  if seen[option] then
    return
  end
  seen[option] = true

  local optionArg = option.type == "group" and option.arg or nil
  local widgetColumns = type(optionArg) == "table" and tonumber(optionArg.puiWidgetColumns) or nil
  local childRelWidth = widgetColumns and widgetColumns > 0 and (1 / widgetColumns) or relWidth

  if option.hidden ~= true and PUI_COLUMN_WIDTH_OPTION_TYPES[option.type] == true then
    if option.width == nil or option.width == "normal" or PUI_COLUMN_WIDTH_OWNED[option] == true then
      option.width = "relative"
      option.relWidth = relWidth
      PUI_COLUMN_WIDTH_OWNED[option] = true
    end
  end

  local args = option.args
  if type(args) == "table" then
    local inline = inheritedInline or _PUI_IsInlineOptionsGroup(option)
    for _, child in pairs(args) do
      if inline or child.type ~= "group" or _PUI_IsInlineOptionsGroup(child) then
        _PUI_ApplyColumnWidthMetadata(child, childRelWidth, seen, inline)
      end
    end
  end
end
_PUI_ApplyColumnWidthMetadata = PUI_OptionsProfiler:Def("_PUI_ApplyColumnWidthMetadata", _PUI_ApplyColumnWidthMetadata)


function GUI.PrepareOptionsGroup(root, path)
  if not PUI_RENDER_OPTIONS_ROOTS[root] then
    return
  end

  local group = root
  local relWidth = _PUI_GetOptionsColumnRelWidth()
  for index = 1, #path do
    local arg = group.arg
    local columns = type(arg) == "table" and tonumber(arg.puiWidgetColumns) or nil
    if columns and columns > 0 then
      relWidth = 1 / columns
    end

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

  _PUI_ApplyColumnWidthMetadata(group, relWidth)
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
  if type(history) ~= "table" then
    history = {}
    State.optionsHistory = history
    State.optionsHistoryIndex = 0
  end

  local index = tonumber(State.optionsHistoryIndex) or 0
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
  local index = tonumber(State.optionsHistoryIndex) or 0

  if type(history) ~= "table" or index < 1 then
    return false
  end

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

local PUI_ROOT_NAV_SEARCH_ALIAS_BY_KEY = {
  UITheme = "General UI Settings Th",
  Accessibility = "Accessibility",
  BlizzardWindows = "Blizzard Window Skins",
  unitframes = "UF",
  PLAYER_BUFFS = "PB",
  PRD = "RD",
  ACTIONBARS = "AB",
  CooldownManager = "CD",
  DamageMeters = "DM",
  Chat = "CH",
  Minimap = "MM",
  Dragonriding = "SK",
  CombatTools = "Quality of Life",
  Quality = "Quality of Life",
  Profiles = "PR",
  PluginsOverview = "Plugins Integrations",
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


local function _PUI_GetOptionNodeSearchText(key, opt, labelPath)
  return string.lower(table.concat({
    _PUI_SearchValue(key),
    _PUI_SearchValue(opt and opt.type),
    _PUI_SearchValue(_PUI_GetOptionSearchName(key, opt)),
    _PUI_SearchValue(opt and opt.desc),
    _PUI_SearchValue(opt and opt.description),
    _PUI_SearchValue(opt and opt.pageDescription),
    _PUI_SearchValue(opt and opt.helpText),
    _PUI_SearchValue(opt and opt.help),
    table.concat(labelPath or {}, " "),
  }, " "))
end
_PUI_GetOptionNodeSearchText = PUI_OptionsProfiler:Def("_PUI_GetOptionNodeSearchText", _PUI_GetOptionNodeSearchText)


local function _PUI_SearchTextMatches(text, tokens)
  for i = 1, #tokens do
    if not text:find(tokens[i], 1, true) then
      return false
    end
  end

  return true
end
_PUI_SearchTextMatches = PUI_OptionsProfiler:Def("_PUI_SearchTextMatches", _PUI_SearchTextMatches)


local function _PUI_InsertRootNavSearchHeader(nodes)
  if type(nodes) ~= "table" or #nodes == 0 then
    return nodes or {}
  end

  local out = {
    {
      key = "__pui_nav_header_search",
      name = "Search Results",
      label = "Search Results",
      order = 0,
      parentKey = nil,
      factory = nil,
      meta = {
        navHeader = true,
        navHeight = 22,
        navGap = 8,
      },
      rec = nil,
    },
  }

  for i = 1, #nodes do
    out[#out + 1] = nodes[i]
  end

  return out
end
_PUI_InsertRootNavSearchHeader = PUI_OptionsProfiler:Def("_PUI_InsertRootNavSearchHeader", _PUI_InsertRootNavSearchHeader)


local function _PUI_NewRootNavSearchEntry(key, label, text, rank, targetPath, description, pageDescription, help)
  return {
    key = key,
    name = label,
    label = label,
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


local function _PUI_IndexOptionsSearchTree(entries, opt, key, path, labels, depth)
  if depth > 12 or opt.hidden == true then
    return
  end

  local isGroup = opt.type == "group" or type(opt.args) == "table"
  if not isGroup and PUI_COLUMN_WIDTH_OPTION_TYPES[opt.type] ~= true then
    return
  end

  local name = _PUI_GetOptionSearchName(key, opt)
  local optionPath = _PUI_CopySearchPathWith(path, key)
  local optionLabels = _PUI_CopySearchPathWith(labels, name)
  local breadcrumb = table.concat(optionLabels, " / ")
  local text = _PUI_GetOptionNodeSearchText(key, opt, optionLabels)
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
      "__pui_search_group_" .. table.concat(optionPath, "\031"), breadcrumb, text, 1000,
      optionPath, description, description, "Open this settings group."
    )
  else
    local entry = _PUI_NewRootNavSearchEntry(
      "__pui_search_option_" .. table.concat(optionPath, "\031"), name, text, 2000,
      path, breadcrumb, description ~= "" and description or breadcrumb, "Open and highlight this setting."
    )
    entry.__puiFocusOptionKey = key
    entries[#entries + 1] = entry
  end

  if type(opt.args) ~= "table" then
    return
  end

  local childNodes = {}
  for childKey, childOpt in pairs(opt.args) do
    if type(childKey) == "string" and type(childOpt) == "table" then
      childNodes[#childNodes + 1] = {
        key = childKey,
        opt = childOpt,
        order = tonumber(childOpt.order) or 50,
        name = _PUI_GetOptionSearchName(childKey, childOpt),
      }
    end
  end

  table.sort(childNodes, PUI_OptionsProfiler:DefCallback("_PUI_IndexOptionsSearchTree > table.sort", function(a, b)
    if a.order == b.order then
      return a.name < b.name
    end
    return a.order < b.order
  end))

  for i = 1, #childNodes do
    local child = childNodes[i]
    _PUI_IndexOptionsSearchTree(entries, child.opt, child.key, optionPath, optionLabels, depth + 1)
  end
end
_PUI_IndexOptionsSearchTree = PUI_OptionsProfiler:Def("_PUI_IndexOptionsSearchTree", _PUI_IndexOptionsSearchTree)


local function _PUI_IndexRootNavProvider(node)
  local meta = node.meta
  local entries = {
    _PUI_NewRootNavSearchEntry(
      "__pui_search_root_" .. node.key, node.label, _PUI_GetRootNavNodeSearchText(node), 100, { node.key },
      meta.navDescription or meta.pageDescription or meta.description or "",
      meta.pageDescription or meta.navDescription or meta.description or "",
      meta.pageHelp or meta.helpText or meta.help or "Open this page."
    ),
  }

  if node.rec.getSearchEntries then
    for _, entry in ipairs(node.rec.getSearchEntries()) do
      entries[#entries + 1] = _PUI_NewRootNavSearchEntry(
        "__pui_search_index_" .. table.concat(entry.path, "\031"), node.label .. " / " .. entry.label,
        string.lower(node.label .. " " .. entry.label .. " " .. entry.keywords), 1000,
        entry.path, entry.label, entry.label, "Open these settings."
      )
    end
  else
    local previousActivePath = ns._PUIActiveOptionsPath
    local searchPath = {}
    ns._PUIActiveOptionsPath = searchPath
    local option = _PUI_CreateProviderOption(node, searchPath)
    ns._PUIActiveOptionsPath = previousActivePath

    if type(option.args) == "table" then
      local rootPath, rootLabels = { node.key }, { node.label }
      for childKey, childOpt in pairs(option.args) do
        if type(childKey) == "string" and type(childOpt) == "table" then
          _PUI_IndexOptionsSearchTree(entries, childOpt, childKey, rootPath, rootLabels, 1)
        end
      end
    end

    for _, childNode in ipairs(_PUI_GetSortedRegistryNodes()) do
      if childNode.parentKey == node.key and not childNode.rec.ownerKey then
        _PUI_IndexOptionsSearchTree(entries, _PUI_CreateProviderOption(childNode, searchPath),
          childNode.key, { node.key }, { node.label }, 1)
      end
    end
  end

  node.rec.__puiSearchEntries = entries
end
_PUI_IndexRootNavProvider = PUI_OptionsProfiler:Def("_PUI_IndexRootNavProvider", _PUI_IndexRootNavProvider)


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

  local tokens = {}
  for token in searchText:gmatch("%S+") do
    tokens[#tokens + 1] = token
  end

  local results, seen = {}, {}
  for i = 1, #roots do
    local entry = roots[i].rec.__puiSearchEntries[1]
    if _PUI_SearchTextMatches(entry.searchText, tokens) then
      entry.order = entry.searchRank + #results
      results[#results + 1] = entry
    end
  end

  for i = 1, #roots do
    local entries = roots[i].rec.__puiSearchEntries
    for j = 2, #entries do
      local entry = entries[j]
      if not seen[entry.key] and _PUI_SearchTextMatches(entry.searchText, tokens) then
        entry.order = entry.searchRank + #results
        results[#results + 1] = entry
        seen[entry.key] = true
      end
    end
  end

  table.sort(results, PUI_OptionsProfiler:DefCallback("_PUI_GetRootRegistryNavNodes > table.sort", function(a, b)
    if a.order == b.order then
      return a.label < b.label
    end
    return a.order < b.order
  end))

  return _PUI_InsertRootNavSearchHeader(results)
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
  if btn.__puiRootNavLabel.SetMaxLines then
    btn.__puiRootNavLabel:SetMaxLines(1)
  end

  btn.__puiRootNavDescription = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  btn.__puiRootNavDescription.__puiOptionsFontOwned = true
  btn.__puiRootNavDescription:SetJustifyH("LEFT")
  btn.__puiRootNavDescription:SetJustifyV("TOP")
  btn.__puiRootNavDescription:SetWordWrap(false)
  if btn.__puiRootNavDescription.SetMaxLines then
    btn.__puiRootNavDescription:SetMaxLines(1)
  end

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
    local function IndexNextProvider()
      frame.__puiRootNavSearchIndexTimer = nil
      while index < #roots do
        index = index + 1
        local node = roots[index]
        if optionsRegistry[node.key] == node.rec and not node.rec.__puiSearchEntries then
          _PUI_IndexRootNavProvider(node)
          frame.__puiRootNavSearchIndexTimer = C_Timer.NewTimer(0, IndexNextProvider)
          return
        end
      end

      _PUI_RefreshRootRegistryNav(frame)
      if frame.__puiOpenFirstSearchResult and not frame.__puiRootNavSearchIndexTimer then
        frame.__puiOpenFirstSearchResult = nil
        _PUI_OpenFirstRootNavSearchResult(frame)
      end
    end
    IndexNextProvider = PUI_OptionsProfiler:DefCallback("_PUI_RefreshRootRegistryNav > IndexNextProvider", IndexNextProvider)

    -- Build one provider per timer tick to keep the initial scan off the keystroke handler.
    frame.__puiRootNavSearchIndexTimer = C_Timer.NewTimer(0, IndexNextProvider)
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
    frame.__puiRootNavNoResults:SetText(nodes and "No settings match your search." or "Searching settings…")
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
    tostring(frame:GetFrameStrata() or ""),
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
    tostring(scroll:GetFrameStrata() or ""),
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
    btn:SetFrameLevel((host:GetFrameLevel() or 1) + 1)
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



_PUI_GetOptionsStateDB = PUI_OptionsProfiler:Def("_PUI_GetOptionsStateDB", function()
  local globalPUI = Addon.db.global.pui
  globalPUI.optionsState = globalPUI.optionsState or {}
  globalPUI.optionsState.lastOptionsSection = nil
  return globalPUI.optionsState
end)

local PUI_OPTIONS_WINDOW_DEFAULT_WIDTH = 1024
local PUI_OPTIONS_WINDOW_DEFAULT_HEIGHT = 768
local PUI_OPTIONS_WINDOW_MIN_WIDTH = 800
local PUI_OPTIONS_WINDOW_MIN_HEIGHT = 600
local PUI_OPTIONS_WINDOW_SCREEN_MARGIN = 50

local function _PUI_GetOptionsWindowDB()
  local globalPUI = Addon.db.global.pui
  globalPUI.optionsWindow = globalPUI.optionsWindow or {}
  return globalPUI.optionsWindow
end
_PUI_GetOptionsWindowDB = PUI_OptionsProfiler:Def("_PUI_GetOptionsWindowDB", _PUI_GetOptionsWindowDB)


local function _PUI_GetOptionsWindowSize()
  local db = _PUI_GetOptionsWindowDB()
  return tonumber(db.optionsWindowWidth) or PUI_OPTIONS_WINDOW_DEFAULT_WIDTH,
    tonumber(db.optionsWindowHeight) or PUI_OPTIONS_WINDOW_DEFAULT_HEIGHT
end
_PUI_GetOptionsWindowSize = PUI_OptionsProfiler:Def("_PUI_GetOptionsWindowSize", _PUI_GetOptionsWindowSize)


local function _PUI_GetOptionsWindowScreenSize(frame)
  frame = frame or Addon._OptionsWindow
  local parentScale = UIParent:GetEffectiveScale()
  local scale = frame and frame:GetEffectiveScale() or parentScale * ns.Theme.GetOptionsUIScale()
  local ratio = parentScale / scale
  return GetScreenWidth() * ratio, GetScreenHeight() * ratio, ratio
end
_PUI_GetOptionsWindowScreenSize = PUI_OptionsProfiler:Def("_PUI_GetOptionsWindowScreenSize", _PUI_GetOptionsWindowScreenSize)


function Addon:GetOptionsWindowResizeBounds(frame)
  local screenWidth, screenHeight, ratio = _PUI_GetOptionsWindowScreenSize(frame or self._OptionsWindow)
  local maxWidth = math.max(1, screenWidth - PUI_OPTIONS_WINDOW_SCREEN_MARGIN * ratio)
  local maxHeight = math.max(1, screenHeight - PUI_OPTIONS_WINDOW_SCREEN_MARGIN * ratio)
  local minWidth = math.min(PUI_OPTIONS_WINDOW_MIN_WIDTH, maxWidth)
  local minHeight = math.min(PUI_OPTIONS_WINDOW_MIN_HEIGHT, maxHeight)

  return minWidth, minHeight, maxWidth, maxHeight
end
Addon.GetOptionsWindowResizeBounds = PUI_OptionsProfiler:Def("Addon.GetOptionsWindowResizeBounds", Addon.GetOptionsWindowResizeBounds)


local function _PUI_GetDefaultOptionsWindowSize(frame)
  local width, height = _PUI_GetOptionsWindowSize()
  local minWidth, minHeight, maxWidth, maxHeight = Addon:GetOptionsWindowResizeBounds(frame)

  width = math.max(minWidth, math.min(maxWidth, width))
  height = math.max(minHeight, math.min(maxHeight, height))

  return width, height
end
_PUI_GetDefaultOptionsWindowSize = PUI_OptionsProfiler:Def("_PUI_GetDefaultOptionsWindowSize", _PUI_GetDefaultOptionsWindowSize)


local function _PUI_ClampOptionsWindowBounds(width, height, frame)
  local defaultWidth, defaultHeight = _PUI_GetDefaultOptionsWindowSize(frame)
  local minWidth, minHeight, maxWidth, maxHeight = Addon:GetOptionsWindowResizeBounds(frame)

  width = math.max(minWidth, math.min(maxWidth, tonumber(width) or defaultWidth))
  height = math.max(minHeight, math.min(maxHeight, tonumber(height) or defaultHeight))

  return width, height
end
_PUI_ClampOptionsWindowBounds = PUI_OptionsProfiler:Def("_PUI_ClampOptionsWindowBounds", _PUI_ClampOptionsWindowBounds)


local function _PUI_UpdateOptionsWindowSize(frame, appName)
  local minWidth, minHeight, maxWidth, maxHeight = Addon:GetOptionsWindowResizeBounds(frame)

  if frame then
    frame:SetResizeBounds(minWidth, minHeight, maxWidth, maxHeight)
  end

  LibStub("AceConfigDialog-3.0"):SetDefaultSize(appName, _PUI_GetDefaultOptionsWindowSize(frame))
end
_PUI_UpdateOptionsWindowSize = PUI_OptionsProfiler:Def("_PUI_UpdateOptionsWindowSize", _PUI_UpdateOptionsWindowSize)


local function _PUI_SaveOptionsWindowState(frame)
  local db = _PUI_GetOptionsWindowDB()
  local width, height = _PUI_ClampOptionsWindowBounds(frame:GetWidth(), frame:GetHeight(), frame)

  db.optionsWindowWidth = width
  db.optionsWindowHeight = height
  local x, y = frame:GetCenter()
  if x and y then
    local screenWidth, screenHeight = _PUI_GetOptionsWindowScreenSize(frame)
    db.offsetX = x - screenWidth * 0.5
    db.offsetY = y - screenHeight * 0.5
  end
end
_PUI_SaveOptionsWindowState = PUI_OptionsProfiler:Def("_PUI_SaveOptionsWindowState", _PUI_SaveOptionsWindowState)


function Addon:GetOptionsWindowGeometry()
  local frame = self._OptionsWindow
  local db = _PUI_GetOptionsWindowDB()
  local width, height = _PUI_ClampOptionsWindowBounds(
    frame and frame:GetWidth() or db.optionsWindowWidth,
    frame and frame:GetHeight() or db.optionsWindowHeight, frame
  )
  local screenWidth, screenHeight = _PUI_GetOptionsWindowScreenSize(frame)
  local maxX = math.max(0, (screenWidth - width) * 0.5)
  local maxY = math.max(0, (screenHeight - height) * 0.5)
  local x, y = tonumber(db.offsetX) or 0, tonumber(db.offsetY) or 0
  if frame then
    local centerX, centerY = frame:GetCenter()
    if centerX and centerY then
      x = centerX - screenWidth * 0.5
      y = centerY - screenHeight * 0.5
    end
  end
  return width, height, math.max(-maxX, math.min(maxX, x)), math.max(-maxY, math.min(maxY, y)), maxX, maxY
end
Addon.GetOptionsWindowGeometry = PUI_OptionsProfiler:Def("Addon.GetOptionsWindowGeometry", Addon.GetOptionsWindowGeometry)


function Addon:PreviewOptionsWindowSize(width, height)
  local frame = self._OptionsWindow
  if not frame then
    return
  end

  width, height = _PUI_ClampOptionsWindowBounds(width or frame:GetWidth(), height or frame:GetHeight(), frame)
  frame:SetSize(width, height)

  local screenWidth, screenHeight = _PUI_GetOptionsWindowScreenSize(frame)
  local centerX, centerY = frame:GetCenter()
  if centerX < width * 0.5 or centerX > screenWidth - width * 0.5
    or centerY < height * 0.5 or centerY > screenHeight - height * 0.5
  then
    local _, _, x, y = self:GetOptionsWindowGeometry()
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", x, y)
  end
end
Addon.PreviewOptionsWindowSize = PUI_OptionsProfiler:Def("Addon.PreviewOptionsWindowSize", Addon.PreviewOptionsWindowSize)


function Addon:SetOptionsWindowGeometry(width, height, x, y)
  local currentWidth, currentHeight, currentX, currentY = self:GetOptionsWindowGeometry()
  local frame = self._OptionsWindow
  width, height = _PUI_ClampOptionsWindowBounds(width or currentWidth, height or currentHeight, frame)
  local screenWidth, screenHeight = _PUI_GetOptionsWindowScreenSize(frame)
  local maxX = math.max(0, (screenWidth - width) * 0.5)
  local maxY = math.max(0, (screenHeight - height) * 0.5)
  x = math.max(-maxX, math.min(maxX, x or currentX))
  y = math.max(-maxY, math.min(maxY, y or currentY))
  local db = _PUI_GetOptionsWindowDB()
  db.optionsWindowWidth, db.optionsWindowHeight, db.offsetX, db.offsetY = width, height, x, y
  if frame then
    frame:StopMovingOrSizing()
    frame:SetSize(width, height)
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", x, y)
    _PUI_UpdateOptionsWindowSize(frame, PUI_OPTIONS_APP)
  end
  -- AceConfig refreshes the controls after committing; only their geometry bounds changed.
  self:InvalidateOptionsRender("UITheme")
end
Addon.SetOptionsWindowGeometry = PUI_OptionsProfiler:Def("Addon.SetOptionsWindowGeometry", Addon.SetOptionsWindowGeometry)


local function _PUI_RestoreOptionsWindowState(frame)
  local db = _PUI_GetOptionsWindowDB()
  local width, height = _PUI_ClampOptionsWindowBounds(db.optionsWindowWidth, db.optionsWindowHeight, frame)

  frame:SetSize(width, height)

  local _, _, x, y, maxX, maxY = Addon:GetOptionsWindowGeometry()
  x = math.max(-maxX, math.min(maxX, tonumber(db.offsetX) or 0))
  y = math.max(-maxY, math.min(maxY, tonumber(db.offsetY) or 0))
  frame:ClearAllPoints()
  frame:SetPoint("CENTER", UIParent, "CENTER", x, y)
end
_PUI_RestoreOptionsWindowState = PUI_OptionsProfiler:Def("_PUI_RestoreOptionsWindowState", _PUI_RestoreOptionsWindowState)


local function _PUI_FitOptionsWindowToScreen(frame)
  local _, _, maxWidth, maxHeight = Addon:GetOptionsWindowResizeBounds(frame)
  local width = frame:GetWidth()
  local height = frame:GetHeight()

  if width <= maxWidth and height <= maxHeight then
    return false
  end

  frame:SetSize(math.min(width, maxWidth), math.min(height, maxHeight))
  frame:ClearAllPoints()
  frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)

  return true
end
_PUI_FitOptionsWindowToScreen = PUI_OptionsProfiler:Def("_PUI_FitOptionsWindowToScreen", _PUI_FitOptionsWindowToScreen)


local function _PUI_StopOptionsWindowDrag(frame)
  frame:StopMovingOrSizing()
  _PUI_SaveOptionsWindowState(frame)
end
_PUI_StopOptionsWindowDrag = PUI_OptionsProfiler:Def("_PUI_StopOptionsWindowDrag", _PUI_StopOptionsWindowDrag)


local function _PUI_StyleHeaderActionButton(btn)
  ns.Theme.WidgetSkins.UIButton(btn)

  local fs = btn:GetFontString()
  fs.__puiOptionsFontOwned = true
  ns.Theme.ApplyFont(fs, "body", 10)
  fs:ClearAllPoints()
  fs:SetPoint("TOPLEFT", btn, "TOPLEFT", 8, -1)
  fs:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -8, 1)
  fs:SetJustifyH("CENTER")
  fs:SetJustifyV("MIDDLE")
end
_PUI_StyleHeaderActionButton = PUI_OptionsProfiler:Def("_PUI_StyleHeaderActionButton", _PUI_StyleHeaderActionButton)


local function _PUI_CreateHeaderButton(parent, width, text, onClick)
  local btn = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  btn:SetSize(width, 30)
  btn:SetText(text)

  if onClick then
    btn:SetScript("OnClick", onClick)
  end

  _PUI_StyleHeaderActionButton(btn)

  return btn
end
_PUI_CreateHeaderButton = PUI_OptionsProfiler:Def("_PUI_CreateHeaderButton", _PUI_CreateHeaderButton)


local function _PUI_ApplyShellBackdrop(target, bgColor, borderColor, edge)
  ns.Theme.SetSquareBackdrop(target, {
    bg = bgColor,
    border = borderColor,
  }, edge)
end
_PUI_ApplyShellBackdrop = PUI_OptionsProfiler:Def("_PUI_ApplyShellBackdrop", _PUI_ApplyShellBackdrop)



local function _PUI_EnsurePleebUIOptionsChrome(frame, skipNavigationRefresh)
  local baseLevel = frame:GetFrameLevel()
  local colors = ns.Theme.GetColors()
  local edge = ns.Theme.GetEdgeSize()
  local chromeLevel = baseLevel + 40

  if not frame.__puiHeaderShell then
    frame.__puiHeaderShell = CreateFrame("Frame", nil, frame)
  end

  if not frame.__puiBodyShell then
    frame.__puiBodyShell = CreateFrame("Frame", nil, frame)
  end

  if not frame.__puiNavShell then
    frame.__puiNavShell = CreateFrame("Frame", nil, frame)
  end

  if not frame.__puiContentShell then
    frame.__puiContentShell = CreateFrame("Frame", nil, frame)
  end

  if not frame.__puiFooterShell then
    frame.__puiFooterShell = CreateFrame("Frame", nil, frame)
  end

  if not frame.__puiAccentLine then
    frame.__puiAccentLine = frame:CreateTexture(nil, "BORDER")
  end

  if not frame.__puiHeaderGlow then
    frame.__puiHeaderGlow = frame:CreateTexture(nil, "ARTWORK")
  end

  if not frame.__puiDragHeader then
    local drag = CreateFrame("Frame", nil, frame)
    drag:EnableMouse(true)
    drag:RegisterForDrag("LeftButton")
    drag:SetScript("OnDragStart", PUI_OptionsProfiler:DefCallback("_PUI_EnsurePleebUIOptionsChrome > drag.SetScript OnDragStart", function()
      frame:StartMoving()
    end))
    drag:SetScript("OnDragStop", PUI_OptionsProfiler:DefCallback("_PUI_EnsurePleebUIOptionsChrome > drag.SetScript OnDragStop", function()
      _PUI_StopOptionsWindowDrag(frame)
    end))
    drag:SetScript("OnMouseDown", PUI_OptionsProfiler:DefCallback("_PUI_EnsurePleebUIOptionsChrome > drag.SetScript OnMouseDown", function(_, button)
      if button == "LeftButton" then
        frame:StartMoving()
      end
    end))
    drag:SetScript("OnMouseUp", PUI_OptionsProfiler:DefCallback("_PUI_EnsurePleebUIOptionsChrome > drag.SetScript OnMouseUp", function(_, button)
      if button == "LeftButton" then
        _PUI_StopOptionsWindowDrag(frame)
      end
    end))
    frame.__puiDragHeader = drag
  end

  if not frame.__puiResizeGrip then
    local grip = CreateFrame("Frame", nil, controlsParent or frame)

    grip:EnableMouse(true)
    grip.tex = grip:CreateTexture(nil, "OVERLAY")
    grip.tex:SetPoint("BOTTOMRIGHT", grip, "BOTTOMRIGHT", 0, 0)
    grip.tex:SetSize(16, 16)
    grip.tex:SetTexture("Interface\\Buttons\\WHITE8x8")

    grip:SetScript("OnEnter", PUI_OptionsProfiler:DefCallback("_PUI_EnsurePleebUIOptionsChrome > grip.SetScript OnEnter", function(self)
      local accent = ns.Theme.GetColors().accent
      self.tex:SetVertexColor(accent[1], accent[2], accent[3], 0.75)
    end))

    grip:SetScript("OnLeave", PUI_OptionsProfiler:DefCallback("_PUI_EnsurePleebUIOptionsChrome > grip.SetScript OnLeave", function(self)
      local accent = ns.Theme.GetColors().accent
      self.tex:SetVertexColor(accent[1], accent[2], accent[3], 0.35)
    end))

    grip:SetScript("OnMouseDown", PUI_OptionsProfiler:DefCallback("_PUI_EnsurePleebUIOptionsChrome > grip.SetScript OnMouseDown", function(_, button)
      if button ~= "LeftButton" then
        return
      end

      frame:StartSizing("BOTTOMRIGHT")
    end))

    grip:SetScript("OnMouseUp", PUI_OptionsProfiler:DefCallback("_PUI_EnsurePleebUIOptionsChrome > grip.SetScript OnMouseUp", function()
      frame:StopMovingOrSizing()
      _PUI_SaveOptionsWindowState(frame)

      local path = ns._PUIActiveOptionsPath
      if frame:IsShown() and type(path) == "table" then
        Addon:NotifyOptionsTreeChanged(path[1], path)
      end
    end))

    frame.__puiResizeGrip = grip
  end

  if not frame.__puiSubtitle then
    local subtitle = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subtitle.__puiOptionsFontOwned = true
    subtitle:SetJustifyH("LEFT")
    subtitle:SetJustifyV("MIDDLE")
    frame.__puiSubtitle = subtitle
  end

  if not frame.__puiTopHeaderTitle then
    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title.__puiOptionsFontOwned = true
    title:SetJustifyH("LEFT")
    title:SetJustifyV("MIDDLE")
    frame.__puiTopHeaderTitle = title
  end

  if not frame.__puiTopHeaderSubtitle then
    local subtitle = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subtitle.__puiOptionsFontOwned = true
    subtitle:SetJustifyH("LEFT")
    subtitle:SetJustifyV("MIDDLE")
    frame.__puiTopHeaderSubtitle = subtitle
  end

  local headerBg = colors.background
  local navBg = colors.background
  local bodyBg = colors.background
  local borderColor = colors.border

  local outerPad = 8
  local topHeaderHeight = 78
  local footerHeight = 62 + ns.KeyboardNavigation.GetGuideHeight(frame)
  local navWidth = 282
  local gutter = 12

  frame.__puiFooterShell:SetFrameStrata(frame:GetFrameStrata())
  frame.__puiFooterShell:SetFrameLevel(baseLevel + 12)
  frame.__puiFooterShell:ClearAllPoints()
  frame.__puiFooterShell:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", outerPad, outerPad)
  frame.__puiFooterShell:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -outerPad, outerPad)
  frame.__puiFooterShell:SetHeight(footerHeight)
  _PUI_ApplyShellBackdrop(frame.__puiFooterShell, headerBg, borderColor, edge)
  frame.__puiFooterShell:Show()

  frame.__puiBodyShell:SetFrameStrata(frame:GetFrameStrata())
  frame.__puiBodyShell:SetFrameLevel(baseLevel + 4)
  frame.__puiBodyShell:ClearAllPoints()
  frame.__puiBodyShell:SetPoint("TOPLEFT", frame, "TOPLEFT", outerPad, -outerPad)
  frame.__puiBodyShell:SetPoint("BOTTOMRIGHT", frame.__puiFooterShell, "TOPRIGHT", 0, gutter)
  _PUI_ApplyShellBackdrop(frame.__puiBodyShell, bodyBg, { 0, 0, 0, 0 }, edge)
  frame.__puiBodyShell:Show()

  frame.__puiHeaderShell:SetParent(frame)
  frame.__puiHeaderShell:SetFrameStrata(frame:GetFrameStrata())
  frame.__puiHeaderShell:SetFrameLevel(baseLevel + 12)
  frame.__puiHeaderShell:ClearAllPoints()
  frame.__puiHeaderShell:SetPoint("TOPLEFT", frame.__puiBodyShell, "TOPLEFT", 0, 0)
  frame.__puiHeaderShell:SetSize(navWidth, topHeaderHeight)
  _PUI_ApplyShellBackdrop(frame.__puiHeaderShell, headerBg, borderColor, edge)
  frame.__puiHeaderShell:Show()

  frame.__puiTopHeaderTitle:SetParent(frame.__puiHeaderShell)
  frame.__puiTopHeaderTitle:ClearAllPoints()
  frame.__puiTopHeaderTitle:SetPoint("TOPLEFT", frame.__puiHeaderShell, "TOPLEFT", 18, -16)
  frame.__puiTopHeaderTitle:SetText("PleebUI")
  frame.__puiTopHeaderTitle:Show()

  frame.__puiTopHeaderSubtitle:SetParent(frame.__puiHeaderShell)
  frame.__puiTopHeaderSubtitle:ClearAllPoints()
  frame.__puiTopHeaderSubtitle:SetPoint("TOPLEFT", frame.__puiTopHeaderTitle, "BOTTOMLEFT", 0, -6)
  frame.__puiTopHeaderSubtitle:SetPoint("RIGHT", frame.__puiHeaderShell, "RIGHT", -14, 0)
  frame.__puiTopHeaderSubtitle:SetText("Set up PleebUI and its modules.")
  frame.__puiTopHeaderSubtitle:Show()

  ns.Theme.ApplyFont(frame.__puiTopHeaderTitle, "title", 20, "OUTLINE")
  ns.Theme.ApplyFont(frame.__puiTopHeaderSubtitle, "body", 11)
  frame.__puiTopHeaderTitle:SetTextColor(colors.text[1], colors.text[2], colors.text[3], colors.text[4])
  frame.__puiTopHeaderSubtitle:SetTextColor(colors.text[1], colors.text[2], colors.text[3], colors.text[4] * 0.68)

  frame.__puiNavShell:SetFrameStrata(frame:GetFrameStrata())
  frame.__puiNavShell:SetFrameLevel(baseLevel + 35)
  frame.__puiNavShell:ClearAllPoints()
  frame.__puiNavShell:SetPoint("TOPLEFT", frame.__puiHeaderShell, "BOTTOMLEFT", 0, -gutter)
  frame.__puiNavShell:SetPoint("BOTTOMLEFT", frame.__puiBodyShell, "BOTTOMLEFT", 0, 0)
  frame.__puiNavShell:SetWidth(navWidth)
  _PUI_ApplyShellBackdrop(frame.__puiNavShell, navBg, borderColor, edge)
  frame.__puiNavShell:Show()

  frame.__puiContentShell:SetFrameStrata(frame:GetFrameStrata())
  frame.__puiContentShell:SetFrameLevel(baseLevel + 10)
  frame.__puiContentShell:ClearAllPoints()
  frame.__puiContentShell:SetPoint("TOPLEFT", frame.__puiHeaderShell, "TOPRIGHT", gutter, 0)
  frame.__puiContentShell:SetPoint("BOTTOMRIGHT", frame.__puiBodyShell, "BOTTOMRIGHT", 0, 0)
  _PUI_ApplyShellBackdrop(frame.__puiContentShell, { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, edge)
  frame.__puiContentShell:Show()

  frame.__puiHeaderGlow:SetParent(frame)
  frame.__puiHeaderGlow:ClearAllPoints()
  frame.__puiHeaderGlow:Hide()

  frame.__puiAccentLine:SetParent(frame)
  frame.__puiAccentLine:ClearAllPoints()
  frame.__puiAccentLine:Hide()

  frame.__puiDragHeader:SetParent(frame)
  frame.__puiDragHeader:SetFrameStrata(frame:GetFrameStrata())
  frame.__puiDragHeader:SetFrameLevel(frame.__puiHeaderShell:GetFrameLevel() + 20)
  frame.__puiDragHeader:ClearAllPoints()
  frame.__puiDragHeader:SetPoint("TOPLEFT", frame.__puiHeaderShell, "TOPLEFT", 0, 0)
  frame.__puiDragHeader:SetPoint("TOPRIGHT", frame.__puiBodyShell, "TOPRIGHT", 0, 0)
  frame.__puiDragHeader:SetHeight(topHeaderHeight)
  frame.__puiDragHeader:Show()
  frame.__puiDragHeader:EnableMouse(true)

  frame.__puiSubtitle:SetParent(frame)
  frame.__puiSubtitle:ClearAllPoints()
  frame.__puiSubtitle:Hide()

  if not frame.__puiHeaderButtons then
    local holder = CreateFrame("Frame", nil, frame)
    holder:SetFrameStrata(frame:GetFrameStrata())
    holder:SetFrameLevel(chromeLevel)
    frame.__puiHeaderButtons = holder
  end

  frame.__puiHeaderButtons:SetParent(frame.__puiFooterShell)
  frame.__puiHeaderButtons:ClearAllPoints()
  frame.__puiHeaderButtons:SetPoint("BOTTOMLEFT", frame.__puiFooterShell, "BOTTOMLEFT", 14, 14)
  local gripSize = ns.Theme.GetOptionsPointerTargetSize(16)
  local footerRightInset = gripSize > 16 and math.max(14, gripSize + 8) or 14
  frame.__puiHeaderButtons:SetPoint("BOTTOMRIGHT", frame.__puiFooterShell, "BOTTOMRIGHT", -footerRightInset, 14)
  frame.__puiHeaderButtons:SetHeight(34)
  frame.__puiHeaderButtons:SetFrameStrata(frame:GetFrameStrata())
  frame.__puiHeaderButtons:SetFrameLevel(chromeLevel)
  frame.__puiHeaderButtons:Show()

  local buttons = {
    {
      key = "__puiBtnDebug",
      width = 70,
      text = "Close",
      onClick = PUI_OptionsProfiler:DefCallback("_PUI_EnsurePleebUIOptionsChrome > onClick", function()
        frame:Hide()
      end),
    },
    {
      key = "__puiBtnPCM",
      width = 108,
      text = "Blizzard cooldowns",
      onClick = PUI_OptionsProfiler:DefCallback("_PUI_EnsurePleebUIOptionsChrome > onClick #2", function()
        _G.CooldownViewerSettings:ShowUIPanel(false)
      end),
    },
    {
      key = "__puiBtnEditMode",
      width = 120,
      text = "Move and test",
      onClick = PUI_OptionsProfiler:DefCallback("_PUI_EnsurePleebUIOptionsChrome > onClick #3", function()
        Addon:SetEditMode(not Addon:IsEditMode())
      end),
    },
    {
      key = "__puiBtnSetup",
      width = 70,
      text = "Setup",
      onClick = PUI_OptionsProfiler:DefCallback("_PUI_EnsurePleebUIOptionsChrome > onClick #4", function()
        Addon:ShowInstallWizard(true)
      end),
    },
    {
      key = "__puiBtnWhatsNew",
      width = 92,
      text = "What's new",
      onClick = PUI_OptionsProfiler:DefCallback("_PUI_EnsurePleebUIOptionsChrome > onClick #5", function()
        Addon:ShowWhatsNew(true)
      end),
    },
  }

  local previous = nil

  for i = 1, #buttons do
    local info = buttons[i]
    local btn = frame[info.key]

    if not btn then
      btn = _PUI_CreateHeaderButton(frame.__puiHeaderButtons, info.width, info.text, info.onClick)
      frame[info.key] = btn
    end

    btn:SetParent(frame.__puiHeaderButtons)
    btn:SetFrameStrata(frame.__puiHeaderButtons:GetFrameStrata())
    btn:SetFrameLevel(frame.__puiHeaderButtons:GetFrameLevel() + 1)

    local buttonWidth = info.width
    local measured = math.ceil(btn:GetFontString():GetUnboundedStringWidth() + 22)
    if measured > buttonWidth then
      buttonWidth = measured
    end

    btn:SetSize(buttonWidth, ns.Theme.GetOptionsPointerTargetSize(30))
    btn:ClearAllPoints()
    _PUI_StyleHeaderActionButton(btn)

    btn:SetScript("OnClick", info.onClick)
    if previous then
      btn:SetPoint("RIGHT", previous, "LEFT", -4, 0)
    else
      btn:SetPoint("RIGHT", frame.__puiHeaderButtons, "RIGHT", 0, 0)
    end
    btn:Show()
    previous = btn
  end

  if not skipNavigationRefresh then
    _PUI_RefreshRootRegistryNav(frame)
  end

  local resizeAccent = colors.accent
  local resizeAlpha = frame.__puiResizeGrip:IsMouseOver() and 0.75 or 0.35
  frame.__puiResizeGrip.tex:SetVertexColor(resizeAccent[1], resizeAccent[2], resizeAccent[3], resizeAlpha)

  frame.__puiResizeGrip:ClearAllPoints()
  frame.__puiResizeGrip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -12, 12)
  frame.__puiResizeGrip:SetSize(gripSize, gripSize)
  frame.__puiResizeGrip:SetFrameStrata(frame:GetFrameStrata())
  frame.__puiResizeGrip:SetFrameLevel(baseLevel + 60)
  frame.__puiResizeGrip:Show()
  frame.__puiResizeGrip:EnableMouse(true)
end
_PUI_EnsurePleebUIOptionsChrome = PUI_OptionsProfiler:Def("_PUI_EnsurePleebUIOptionsChrome", _PUI_EnsurePleebUIOptionsChrome)


function Addon:ApplyOptionsUIScale()
  local frame = self._OptionsWindow
  if not frame then
    return
  end

  frame:SetScale(ns.Theme.GetOptionsUIScale())

  local resized = _PUI_FitOptionsWindowToScreen(frame)
  _PUI_UpdateOptionsWindowSize(frame, PUI_OPTIONS_APP)

  if resized then
    _PUI_SaveOptionsWindowState(frame)
  end
end
Addon.ApplyOptionsUIScale = PUI_OptionsProfiler:Def("Addon.ApplyOptionsUIScale", Addon.ApplyOptionsUIScale)


function Addon:RefreshOptionsTheme()
  ns.OptionsMotion.Reset()
  local frame = self._OptionsWindow
  if not frame then
    ns.AceHooks.RefreshOwnedWidgets()
    ns.KeyboardNavigation.RefreshWindows()
    return
  end

  local colors = ns.Theme.GetColors()

  _PUI_ApplyShellBackdrop(frame, colors.background, colors.border, ns.Theme.GetEdgeSize())
  _PUI_EnsurePleebUIOptionsChrome(frame)

  local shell = frame.__puiPageShell
  if shell then
    shell:RefreshTheme()
  end

  local previewToggle = frame.__puiPreviewToggleButton
  if previewToggle then
    local bg = colors.control
    local border = colors.controlBorder

    ns.Theme.ApplyFont(previewToggle.text, "button", 11)
    previewToggle.text:SetTextColor(colors.text[1], colors.text[2], colors.text[3], colors.text[4])
    ns.Theme.SetSquareBackdrop(previewToggle, {
      bg = { bg[1], bg[2], bg[3], 0.92 },
      border = { border[1], border[2], border[3], border[4] * 0.72 },
    }, ns.Theme.GetEdgeSize())
  end

  ns.AceHooks.RefreshOwnedWidgets()
  ns.TestMode:RefreshToolbarTheme()

  frame.__puiRootNavSignature = nil
  _PUI_RefreshRootRegistryNav(frame)

  if ns.PCMPreview then
    ns.PCMPreview.Refresh()
    ns.PCMCustomTrackerInstaller:RefreshTheme()
  end
  if ns.UFPreview then
    ns.UFPreview.RefreshAuraManagerPreview()
  end
  ns.KeyboardNavigation.RefreshWindows()
end
Addon.RefreshOptionsTheme = PUI_OptionsProfiler:Def("Addon.RefreshOptionsTheme", Addon.RefreshOptionsTheme)



local function _PUI_GetPageShellInfo(path)
  local registry = ns.Registry.Options
  local safePath = _PUI_CopyOptionsPath(path)
  local rootKey = safePath and safePath[1] or nil
  local rootRec = rootKey and registry[rootKey] or nil
  local activeRec = rootRec

  for index = safePath and #safePath or 0, 2, -1 do
    local record = registry[safePath[index]]
    if record then
      activeRec = record
      break
    end
  end

  if type(activeRec) ~= "table" then
    return nil
  end

  local rootMeta = type(rootRec and rootRec.meta) == "table" and rootRec.meta or {}
  local activeMeta = type(activeRec.meta) == "table" and activeRec.meta or {}
  local rootPage = type(rootMeta.page) == "table" and rootMeta.page or {}
  local activePage = type(activeMeta.page) == "table" and activeMeta.page or {}
  local page = {}

  for k, v in pairs(rootPage) do
    page[k] = v
  end
  for k, v in pairs(activePage) do
    page[k] = v
  end

  local function Pick(...)
    for i = 1, select("#", ...) do
      local v = select(i, ...)
      if v ~= nil and v ~= "" then
        return v
      end
    end
    return nil
  end
  Pick = PUI_OptionsProfiler:DefCallback("_PUI_GetPageShellInfo > Pick", Pick)


  local title = Pick(page.title, activeMeta.pageTitle, activeMeta.title, rootMeta.pageTitle, rootMeta.title, activeRec.label, activeRec.name, activeRec.key)
  local description = Pick(page.description, activeMeta.pageDescription, activeMeta.description, rootMeta.pageDescription, rootMeta.description)
  local helpText = Pick(page.helpText, page.help, activeMeta.pageHelp, activeMeta.helpText, rootMeta.pageHelp, rootMeta.helpText)
  local previewWidth = tonumber(Pick(page.previewWidth, activeMeta.previewWidth, rootMeta.previewWidth)) or 300
  local previewHeight = tonumber(Pick(page.previewHeight, activeMeta.previewHeight, rootMeta.previewHeight)) or 168
  local previewStateKey = tostring(Pick(
    page.previewStateKey,
    activeMeta.previewStateKey,
    rootMeta.previewStateKey,
    rootKey,
    "default"
  ))
  local previewAllowed = rootMeta.allowPreview == true
    or activeMeta.allowPreview == true
    or rootKey == "unitframes"
    or rootKey == "ACTIONBARS"
    or rootKey == "CooldownManager"
    or rootKey == "PRD"

  local previewPathMatches = type(page.previewPathMatches) ~= "function"
    or page.previewPathMatches(safePath) == true
  local pageSupportsPreview = previewAllowed
    and previewPathMatches
    and type(page.buildPreview) == "function"

  return {
    path = safePath,
    page = page,
    title = title,
    description = description,
    helpText = helpText,
    previewWidth = previewWidth,
    previewHeight = previewHeight,
    previewStateKey = previewStateKey,
    pageSupportsPreview = pageSupportsPreview,
    customPage = activeRec.customPage,
    pluginKey = activeRec.ownerKey,
    pluginPageKey = activeRec.pluginPageKey,
  }
end
_PUI_GetPageShellInfo = PUI_OptionsProfiler:Def("_PUI_GetPageShellInfo", _PUI_GetPageShellInfo)


local function _PUI_BuildSelectedOptionsPath(widget, uniquevalue)
  local user = widget:GetUserDataTable()
  if user.appName ~= PUI_OPTIONS_APP or type(user.path) ~= "table" then
    return nil
  end

  local path = _PUI_CopyOptionsPath(user.path)

  for key in string.gmatch(tostring(uniquevalue or ""), "[^\001]+") do
    path[#path + 1] = key
  end

  return _PUI_GetValidatedOptionsPath(path)
end
_PUI_BuildSelectedOptionsPath = PUI_OptionsProfiler:Def("_PUI_BuildSelectedOptionsPath", _PUI_BuildSelectedOptionsPath)


local function _PUI_GetOptionsPagePathKey(path)
  if type(path) ~= "table" then
    return ""
  end

  local record = optionsRegistry[path[1]]
  return tostring(path[1] or "") .. "\031"
    .. (record and record.optionsCacheKey and record.optionsCacheKey(path) or tostring(path[2] or ""))
end
_PUI_GetOptionsPagePathKey = PUI_OptionsProfiler:Def("_PUI_GetOptionsPagePathKey", _PUI_GetOptionsPagePathKey)


local function _PUI_ApplySelectedOptionsPath(path)
  path = _PUI_GetValidatedOptionsPath(path)
  if not path then
    return false
  end

  _PUI_RecordOptionsHistory(path)

  local selectionChanged = not _PUI_OptionsPathsEqual(State.currentOptionsPath, path)
  local previousPagePathKey = _PUI_GetOptionsPagePathKey(State.currentOptionsPath)
  local nextPagePathKey = _PUI_GetOptionsPagePathKey(path)
  local pageChanged = previousPagePathKey ~= nextPagePathKey
  local previousOptionsRootPathKey = _PUI_GetOptionsRootPathKey(State.currentOptionsPath)
  local nextOptionsRootPathKey = _PUI_GetOptionsRootPathKey(path)
  local optionsModelChanged = previousOptionsRootPathKey ~= nextOptionsRootPathKey
  local nextInfo = _PUI_GetPageShellInfo(path)

  State.currentOptionsPath = _PUI_CopyOptionsPath(path)
  ns._PUIActiveOptionsPath = _PUI_CopyOptionsPath(path)

  if optionsModelChanged then
    State.optionsRoot = nil
    State.optionsRootPathKey = nil
  end

  State.optionsPathGeneration = (State.optionsPathGeneration or 0) + 1
  _PUI_RememberLastSectionFromPath(path)

  local frame = Addon._OptionsWindow
  if not (frame and frame:IsShown()) then
    return false
  end

  frame.__puiSelectedOptionsPathKey = table.concat(path, "\031")
  local callback = nextInfo and nextInfo.page and nextInfo.page.onOptionsPathChanged
  if type(callback) == "function" then
    callback(Addon, frame, frame.__puiPageShell, path)
  end

  if pageChanged then
    _PUI_RefreshCustomPageShell(frame, path)
  end
  if selectionChanged then ns.KeyboardNavigation.QueueFocusRegion(frame, 4) end
  return true, optionsModelChanged
end
_PUI_ApplySelectedOptionsPath = PUI_OptionsProfiler:Def("_PUI_ApplySelectedOptionsPath", _PUI_ApplySelectedOptionsPath)


function Addon:HandleOptionsGroupSelection(widget, uniquevalue)
  local path = _PUI_BuildSelectedOptionsPath(widget, uniquevalue)
  if not path then
    return false
  end

  local applied, optionsModelChanged = _PUI_ApplySelectedOptionsPath(path)
  if not applied then
    return false
  end

  if optionsModelChanged and not _PUI_RebindOptionsGroup(widget) then
    return false
  end

  return true, optionsModelChanged
end
Addon.HandleOptionsGroupSelection = PUI_OptionsProfiler:Def("Addon.HandleOptionsGroupSelection", Addon.HandleOptionsGroupSelection)


local function _PUI_OptionsPathStartsWith(path, prefix)
  if type(path) ~= "table" or type(prefix) ~= "table" or #prefix > #path then
    return false
  end

  for index = 1, #prefix do
    if path[index] ~= prefix[index] then
      return false
    end
  end

  return true
end
_PUI_OptionsPathStartsWith = PUI_OptionsProfiler:Def("_PUI_OptionsPathStartsWith", _PUI_OptionsPathStartsWith)


local function _PUI_FindRetainedOptionsGroup(root, path)
  local bestWidget
  local bestValue
  local bestDepth = -1

  local function Walk(widget)
    if not widget then
      return
    end

    if widget.GetUserDataTable then
      local user = widget:GetUserDataTable()
      local widgetPath = user and user.path
      local depth = type(widgetPath) == "table" and #widgetPath or 0

      if user
        and user.appName == PUI_OPTIONS_APP
        and depth < #path
        and depth > bestDepth
        and _PUI_OptionsPathStartsWith(path, widgetPath)
      then
        if widget.type == "TreeGroup" and widget.SelectByValue then
          local remainder = {}
          for index = depth + 1, #path do
            remainder[#remainder + 1] = path[index]
          end

          bestWidget = widget
          bestValue = table.concat(remainder, "\001")
          bestDepth = depth
        end
      end
    end

    for _, child in ipairs(widget.children or {}) do
      Walk(child)
    end
  end
  Walk = PUI_OptionsProfiler:DefCallback("_PUI_FindRetainedOptionsGroup > Walk", Walk)


  Walk(root)
  return bestWidget, bestValue
end
_PUI_FindRetainedOptionsGroup = PUI_OptionsProfiler:Def("_PUI_FindRetainedOptionsGroup", _PUI_FindRetainedOptionsGroup)


function Addon:NavigateOpenOptionsPath(targetPath)
  local path = _PUI_GetValidatedOptionsPath(targetPath)
  local frame = Addon._OptionsWindow
  local shell = frame and frame.__puiPageShell
  local container = shell and shell.acdContainer

  if not path
    or not (frame and frame:IsShown())
    or not container
    or _PUI_GetOptionsPagePathKey(State.currentOptionsPath) ~= _PUI_GetOptionsPagePathKey(path)
  then
    return false
  end

  local widget, value = _PUI_FindRetainedOptionsGroup(container, path)
  if not widget or not value then
    return false
  end

  local status = widget.status or widget.localstatus
  if status and status.selected == value then
    return _PUI_ApplySelectedOptionsPath(path) == true
  end

  if not self:HandleOptionsGroupSelection(widget, value) then
    return false
  end

  widget:SelectByValue(value)
  return true
end
Addon.NavigateOpenOptionsPath = PUI_OptionsProfiler:Def("Addon.NavigateOpenOptionsPath", Addon.NavigateOpenOptionsPath)


function Addon:SelectOptionsPath(targetPath)
  local path = _PUI_GetValidatedOptionsPath(targetPath)
  if not path then
    return
  end

  _PUI_ApplySelectedOptionsPath(path)
  LibStub("AceConfigDialog-3.0"):SelectGroup(PUI_OPTIONS_APP, unpack(path))
end
Addon.SelectOptionsPath = PUI_OptionsProfiler:Def("Addon.SelectOptionsPath", Addon.SelectOptionsPath)


local function _PUI_EnsureCustomOptionsFrame()
  local frame = Addon._OptionsWindow

  if not frame then
    frame = CreateFrame("Frame", "PleebUI_OptionsFrame", UIParent, "BackdropTemplate")
    frame.__puiCustomOptionsWindow = true
    frame.__puiOwnedApp = PUI_OPTIONS_APP
    table.insert(_G.UISpecialFrames, "PleebUI_OptionsFrame")

    frame:Hide()
    frame:SetFrameStrata("DIALOG")
    frame:SetFrameLevel(100)
    frame:SetResizable(true)
    frame:SetMovable(true)
    frame:SetToplevel(true)
    frame:SetClampedToScreen(false)
    frame:EnableMouse(true)
    frame:SetUserPlaced(false)

    frame:SetScript("OnShow", PUI_OptionsProfiler:DefCallback("_PUI_EnsureCustomOptionsFrame > frame.SetScript OnShow", function(self)
      self:RegisterEvent("GLOBAL_MOUSE_DOWN")
    end))

    frame:SetScript("OnEvent", PUI_OptionsProfiler:DefCallback("_PUI_EnsureCustomOptionsFrame > frame.SetScript OnEvent", function(_, event, button)
      if event ~= "GLOBAL_MOUSE_DOWN" then
        return
      end

      if button == "Button4" then
        _PUI_NavigateOptionsHistory(-1)
      elseif button == "Button5" then
        _PUI_NavigateOptionsHistory(1)
      end
    end))

    frame:SetScript("OnHide", PUI_OptionsProfiler:DefCallback("_PUI_EnsureCustomOptionsFrame > frame.SetScript OnHide", function(self)
      ns.OptionsMotion.Reset()
      self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
      _PUI_CancelRootNavSearchIndex(self)

      _PUI_RememberLastSectionFromPath(_PUI_GetCurrentOptionsPath())
      _PUI_SaveOptionsWindowState(self)

      LibStub("AceGUI-3.0"):ClearFocus()

      _PUI_HideActiveCustomOptionsPage(self)

      local shell = self.__puiPageShell
      local container = shell and shell.acdContainer
      if container then
        container:ReleaseChildren()
      end

      self.__puiLastRenderedOptionsPathKey = nil
      self.__puiSelectedOptionsPathKey = nil
      ns.Theme.ResetWidgetRowBackgrounds()
      ns.Flags.__puiPCM_OptionsOpen = nil
      _PUI_ApplyAuraSpellIDTooltipCVarForOptions(false)
    end))

    Addon._OptionsWindow = frame
    ns.KeyboardNavigation.BindWindow(frame)
    ns.KeyboardNavigation.AttachGuide(frame, {
      bottom = 62,
      text = "Ctrl+Tab Areas · Tab Next control · Enter Select · F1 Help",
      layout = PUI_OptionsProfiler:DefCallback("_PUI_EnsureCustomOptionsFrame > layout", function() _PUI_EnsurePleebUIOptionsChrome(frame) end),
    })

    Addon:ApplyOptionsUIScale()
    _PUI_RestoreOptionsWindowState(frame)
    _PUI_UpdateOptionsWindowSize(frame, PUI_OPTIONS_APP)
  end

  State.optionsFrame = frame

  local colors = ns.Theme.GetColors()
  _PUI_ApplyShellBackdrop(frame, colors.background, colors.border, ns.Theme.GetEdgeSize())
  _PUI_EnsurePleebUIOptionsChrome(frame, true)

  return frame
end
_PUI_EnsureCustomOptionsFrame = PUI_OptionsProfiler:Def("_PUI_EnsureCustomOptionsFrame", _PUI_EnsureCustomOptionsFrame)



local _PUI_RefreshShellNavigationContext

_PUI_HideActiveCustomOptionsPage = PUI_OptionsProfiler:Def("_PUI_HideActiveCustomOptionsPage", function(frame)
  local active = frame and frame.__puiActiveCustomOptionsPage
  if not active then
    return
  end

  frame.__puiActiveCustomOptionsPage = nil

  if type(active.page.onHide) == "function" then
    active.page.onHide(active.host, active.context)
  end

  if active.root and active.root.Hide then
    active.root:Hide()
  end

  if active.restoreSpecialFrame and active.rootName then
    local exists
    for index = 1, #UISpecialFrames do
      if UISpecialFrames[index] == active.rootName then
        exists = true
        break
      end
    end

    if not exists then
      UISpecialFrames[#UISpecialFrames + 1] = active.rootName
    end
  end
end)

local function _PUI_SuspendEmbeddedSpecialFrame(root)
  local rootName = root and root.GetName and root:GetName() or nil
  local removed

  if not rootName then
    return nil, false
  end

  for index = #UISpecialFrames, 1, -1 do
    if UISpecialFrames[index] == rootName then
      table.remove(UISpecialFrames, index)
      removed = true
    end
  end

  return rootName, removed == true
end
_PUI_SuspendEmbeddedSpecialFrame = PUI_OptionsProfiler:Def("_PUI_SuspendEmbeddedSpecialFrame", _PUI_SuspendEmbeddedSpecialFrame)


_PUI_RefreshCustomPageShell = PUI_OptionsProfiler:Def("_PUI_RefreshCustomPageShell", function(frame, path)
  _PUI_HideActiveCustomOptionsPage(frame)
  local info = _PUI_GetPageShellInfo(path)
  local contentShell = frame.__puiContentShell
  local shell = ns.PageShell.Ensure(contentShell)
  frame.__puiPageShell = shell
  ns.KeyboardNavigation.SetRegions(frame, {
    frame.__puiNavShell, shell.stickyStrip, shell.previewDock, shell.contentHost, frame,
  })

  shell:SetParent(contentShell)
  shell:SetFrameStrata(frame:GetFrameStrata())
  shell:SetFrameLevel(contentShell:GetFrameLevel() + 20)
  shell:ClearAllPoints()
  shell:SetPoint("TOPLEFT", contentShell, "TOPLEFT", 0, 0)
  shell:SetPoint("BOTTOMRIGHT", contentShell, "BOTTOMRIGHT", 0, 0)
  shell:Show()
  shell:BeginLayoutBatch()
  shell.__puiTabsBeforeHeader = info.page.tabsBeforeHeader == true

  local rootKey = info.path[1]
  local preserveShellChrome = rootKey and shell.__puiLastOptionsRootKey == rootKey

  if preserveShellChrome then
    shell:ResetPageContent()
  else
    shell:Reset()
  end

  shell.__puiLastOptionsRootKey = rootKey
  shell:SetTitle(info.title or "")
  shell:SetDescription(info.description or "")
  shell:SetHelpText(info.helpText or "")

  local stateDB = _PUI_GetOptionsStateDB()
  stateDB.previewStates = stateDB.previewStates or {}

  local previewState = stateDB.previewStates[info.previewStateKey]
  if type(previewState) ~= "table" then
    previewState = {}
    stateDB.previewStates[info.previewStateKey] = previewState
  end

  shell:SetPreviewState(previewState)

  local alwaysShowPreview = info.page.previewAlwaysShown
  local previewAlwaysShown = alwaysShowPreview == true
    or (type(alwaysShowPreview) == "function" and alwaysShowPreview(info.path) == true)
  local previewEnabled = previewAlwaysShown or stateDB.previewBoxEnabled == true
  local wantsPreview = info.pageSupportsPreview and previewEnabled

  if info.pageSupportsPreview and not previewAlwaysShown then
    local host = shell.body
    local btn = frame.__puiPreviewToggleButton

    if not btn then
      btn = CreateFrame("Button", nil, host, "BackdropTemplate")
      btn.text = btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
      btn.text.__puiOptionsFontOwned = true
      btn.text:SetPoint("LEFT", btn, "LEFT", 10, 0)
      btn.text:SetPoint("RIGHT", btn, "RIGHT", -10, 0)
      btn.text:SetJustifyH("CENTER")
      btn.text:SetJustifyV("MIDDLE")
      btn.text:SetWordWrap(false)
      ns.Theme.ApplyFont(btn.text, "button", 11)
      ns.KeyboardNavigation.RegisterFrame(btn, "button", "previewToggle")
      frame.__puiPreviewToggleButton = btn
    end

    btn:SetParent(host)
    btn.text:SetText(previewEnabled and "Hide Preview" or "Show Preview")

    local buttonWidth = math.max(
      150,
      math.ceil(btn.text:GetUnboundedStringWidth() + 24)
    )
    local buttonHeight = math.max(
      32,
      math.ceil(btn.text:GetStringHeight() + 14)
    )

    btn:SetSize(buttonWidth, buttonHeight)
    btn:SetFrameLevel(shell:GetFrameLevel() + 80)
    btn:ClearAllPoints()

    if wantsPreview then
      btn:SetPoint("TOPRIGHT", shell.previewDock, "TOPRIGHT", -12, -8)
    else
      btn:SetPoint("BOTTOMRIGHT", shell.contentHost, "TOPRIGHT", -12, 8)
    end

    do
      local colors = ns.Theme.GetColors()
      local bg = colors.control
      local border = colors.controlBorder
      ns.Theme.SetSquareBackdrop(btn, {
        bg = { bg[1], bg[2], bg[3], 0.92 },
        border = { border[1], border[2], border[3], border[4] * 0.72 },
      }, ns.Theme.GetEdgeSize())
      btn.text:SetTextColor(colors.text[1], colors.text[2], colors.text[3], colors.text[4])
    end

    btn:SetScript("OnClick", PUI_OptionsProfiler:DefCallback("_PUI_RefreshCustomPageShell > btn.SetScript OnClick", function()
      local db = _PUI_GetOptionsStateDB()
      db.previewBoxEnabled = not (db.previewBoxEnabled == true)
      _PUI_RefreshCustomPageShell(frame, info.path)
    end))

    btn:Show()
  elseif frame.__puiPreviewToggleButton then
    frame.__puiPreviewToggleButton:Hide()
  end

  _PUI_RefreshShellNavigationContext(frame, shell, info.path)

  if info.customPage and info.customPage.ownsHeader then
    shell:SetTitle("")
    shell:SetDescription("")
    shell:SetHelpText("")
  end

  shell:SetPreviewShown(wantsPreview, info.previewWidth, info.previewHeight)
  shell:EndLayoutBatch()

  if wantsPreview then
    local previewBuilt = info.page.buildPreview(Addon, frame, shell, info.path) == true

    if not previewBuilt then
      local previewHost = shell.previewHost
      local box = ns.PreviewBox.Create(previewHost)
      box:SetPoint("TOPLEFT", previewHost, "TOPLEFT", 0, 0)
      box:SetPoint("TOPRIGHT", previewHost, "TOPRIGHT", 0, 0)
      box:SetPoint("BOTTOMRIGHT", previewHost, "BOTTOMRIGHT", 0, 0)
      box:SetTitle(info.page.previewTitle or "Preview")
      box:SetDescription(info.page.previewDescription or "Preview support is owned by the PleebUI shell.")
    end
  end

  return shell, info
end)

local PUI_SHELL_TOP_TAB_UX = {
  unitframes = {
    general = { name = "Overview", desc = "Shared frame style, textures, text behavior, mouseover rules, and global unit-frame settings." },
    player = { name = "Player", desc = "Your own player frame, pet frame, cast bar, auras, text, and frame layout." },
    target = { name = "Target", desc = "Target and target-of-target frame layout, text, cast bar, and aura behavior." },
    focus = { name = "Focus", desc = "Focus and focus-target frame layout, text, cast bar, and aura behavior." },
    boss = { name = "Boss", desc = "Boss frame layout, spacing, text, cast bar, and shared boss-frame settings." },
    party = { name = "Party", desc = "Party frame layout, role indicators, aura display, test mode, and group behavior." },
    raid = { name = "Raid", desc = "Raid frame layout, role indicators, aura display, test mode, and group behavior." },
  },
  ACTIONBARS = {
    general = { name = "Shared settings", desc = "Default behavior, layout, appearance, visibility, and text for your action bars." },
    ["1"] = { name = "Bar 1", desc = "Layout, visibility, and text overrides for bar 1." },
    ["2"] = { name = "Bar 2", desc = "Layout, visibility, and text overrides for bar 2." },
    ["3"] = { name = "Bar 3", desc = "Layout, visibility, and text overrides for bar 3." },
    ["4"] = { name = "Bar 4", desc = "Layout, visibility, and text overrides for bar 4." },
    ["5"] = { name = "Bar 5", desc = "Layout, visibility, and text overrides for bar 5." },
    ["6"] = { name = "Bar 6", desc = "Layout, visibility, and text overrides for bar 6." },
    ["7"] = { name = "Bar 7", desc = "Layout, visibility, and text overrides for bar 7." },
    ["8"] = { name = "Bar 8", desc = "Layout, visibility, and text overrides for bar 8." },
    ["9"] = { name = "Bar 9", desc = "Layout, visibility, and text overrides for bar 9." },
    ["10"] = { name = "Bar 10", desc = "Layout, visibility, and text overrides for bar 10." },
    ["11"] = { name = "Bar 11", desc = "Layout, visibility, and text overrides for bar 11." },
    ["12"] = { name = "Bar 12", desc = "Layout, visibility, and text overrides for bar 12." },
    special = { name = "Special bars", desc = "Layout, appearance, visibility, and text for pet and stance bars." },
  },
  PRD = {
    general = { name = "Overview", desc = "Visibility, stack layout, outer border, and copying appearance between Resource Display bars." },
    health = { name = "Health", desc = "Health bar layout, color, text, texture, and frame style." },
    primary = { name = "Primary Power", desc = "Mana, energy, rage, focus, runic power, and primary resource display." },
    secondary = { name = "Resources & tracked effects", desc = "Class resources and tracked effects, with layout, appearance, text, and cues." },
  },
  CooldownManager = {
    overview = { name = "Overview", desc = "Your groups and trackers, with shortcuts to setup and layout." },
    groups = { name = "Groups", desc = "Arrange groups and edit their spells, items, timers, and appearance." },
    customTrackers = { name = "Custom trackers", desc = "Create and edit duration, cooldown, charge, and stack trackers." },
    consumables = { name = "Items & racials", desc = "Track consumables, trinkets, and racial abilities." },
    advanced = { name = "Advanced", desc = "Blizzard Cooldown Manager status and group resets." },
  },
  Chat = {
    general = { name = "General", desc = "Chat features, timestamps, scrolling, and saved history." },
    appearance = { name = "Appearance", desc = "Chat window colors and fonts for messages, tabs, and input." },
    tools = { name = "Copying and fading", desc = "Copy-window appearance and fading for chat windows, text, and tabs." },
  },
  CombatTools = {
    combatTab = { name = "Warnings", desc = "Target, range, pet, and class-specific warnings." },
    buffTab = { name = "Buff reminders", desc = "Reminders for missing weapon buffs and consumables." },
    statusTab = { name = "Timer and messages", desc = "Time in combat and messages when combat starts or ends." },
    cursorTab = { name = "Cursor and crosshair", desc = "Cursor rings and a separate screen-center crosshair." },
    groupTab = { name = "Group tools", desc = "Battle resurrection, Bloodlust, and raid utilities." },
  },
  Quality = {
    itemsTab = { name = "Items and loot", desc = "Looting, repairs, selling junk, and item deletion." },
    socialTab = { name = "Group and social", desc = "Invites, role checks, queues, summons, and resurrection." },
    interfaceTab = { name = "Interface and camera", desc = "Movies, camera zoom, and interface clutter." },
  },
}

local function _PUI_GetShellTopTabUX(rootKey, childKey)
  local root = PUI_SHELL_TOP_TAB_UX[rootKey]
  if root then
    return root[childKey]
  end
  return nil
end
_PUI_GetShellTopTabUX = PUI_OptionsProfiler:Def("_PUI_GetShellTopTabUX", _PUI_GetShellTopTabUX)


_PUI_RefreshShellNavigationContext = PUI_OptionsProfiler:Def("_PUI_RefreshShellNavigationContext", function(_, shell, path)
  local rootKey = path[1]
  local activeChildKey = path[2]
  local rootOption = _PUI_GetOptionsRoot().args[rootKey]
  local args = rootOption and rootOption.args
  local registry = ns.Registry.Options

  if type(args) ~= "table" then
    shell:SetStickyShown(false)
    return false
  end

  local activeOption = activeChildKey and args[activeChildKey] or nil

  if type(activeOption) ~= "table" then
    local firstKey
    local firstOrder

    for key, opt in pairs(args) do
      if type(opt) == "table"
        and opt.hidden ~= true
        and opt.inline ~= true
        and (opt.type == "group" or type(opt.args) == "table")
      then
        local order = tonumber(opt.order) or 50

        if not firstKey
          or order < firstOrder
          or (order == firstOrder and tostring(key) < tostring(firstKey))
        then
          firstKey = key
          firstOrder = order
        end
      end
    end

    activeChildKey = firstKey
    activeOption = firstKey and args[firstKey] or nil
  end

  if type(activeOption) == "table" then
    local rootRec = registry[rootKey]
    local rootMeta = type(rootRec and rootRec.meta) == "table" and rootRec.meta or {}
    local childRec = registry[activeChildKey]
    local childMeta = type(childRec and childRec.meta) == "table" and childRec.meta or {}
    local childUX = _PUI_GetShellTopTabUX(rootKey, activeChildKey)
    local rootName = rootMeta.pageTitle
      or rootMeta.title
      or (rootRec and (rootRec.label or rootRec.name or rootRec.key))
      or rootOption.name
      or rootKey
    local childName = (childUX and childUX.name)
      or activeOption.name
      or activeOption.label
      or activeChildKey
    local childDescription = (childUX and childUX.desc)
      or activeOption.desc
      or activeOption.description
      or activeOption.pageDescription
      or activeOption.helpText
      or activeOption.help
      or childMeta.navDescription
      or childMeta.pageDescription
      or childMeta.description
      or childMeta.pageHelp
    local titleParts = { rootName }

    if type(childName) == "string"
      and childName ~= ""
      and childName ~= " "
      and childName ~= rootName
    then
      titleParts[#titleParts + 1] = childName
    end

    local option = activeOption
    for index = 3, #path do
      local childArgs = option and option.args
      local child = type(childArgs) == "table" and childArgs[path[index]] or nil
      if type(child) ~= "table" then
        break
      end

      local name = child.name
      if type(name) ~= "string" or name == "" or name == " " then
        name = child.label
      end

      if type(name) == "string"
        and name ~= ""
        and name ~= " "
        and name ~= titleParts[#titleParts]
      then
        titleParts[#titleParts + 1] = name
      end

      local description = child.desc
        or child.description
        or child.pageDescription
        or child.helpText
        or child.help
        or child.pageHelp

      if type(description) == "string" and description ~= "" then
        childDescription = description
      end

      option = child
    end

    shell:SetTitle(table.concat(titleParts, " / "))

    if type(childDescription) == "string" and childDescription ~= "" then
      shell:SetHelpText(childDescription)
    end
  end



  shell:SetStickyShown(false)
  return false
end)

local function _PUI_GetRenderableOptionsPath(path)
  path = _PUI_CopyOptionsPath(path)
  if not path then
    return nil
  end

  local root = _PUI_GetOptionsRoot()
  local node = root
  local out = {}

  for i = 1, #path do
    local key = path[i]
    local args = node and node.args or nil
    local child = args and args[key] or nil

    if type(child) ~= "table" then
      break
    end

    out[#out + 1] = key
    node = child
  end

  if #out > 0 then
    return out
  end

  return path
end
_PUI_GetRenderableOptionsPath = PUI_OptionsProfiler:Def("_PUI_GetRenderableOptionsPath", _PUI_GetRenderableOptionsPath)


local function _PUI_SelectEmbeddedOptionsPath(AceConfigDialog, appName, path)
  local option = _PUI_GetOptionsRoot().args[path[1]]
  local statusPath = { path[1] }
  local treeValue
  local treeStatus

  for index = 2, #path do
    local key = path[index]
    local status = AceConfigDialog:GetStatusTable(appName, statusPath)
    status.groups = status.groups or {}

    if option.childGroups == "tab" or option.childGroups == "select" then
      status.groups.selected = key
      treeValue = nil
      treeStatus = nil
    else
      treeValue = treeValue and (treeValue .. "\001" .. key) or key
      treeStatus = treeStatus or status.groups
      treeStatus.selected = treeValue
      treeStatus.groups = treeStatus.groups or {}
      treeStatus.groups[treeValue] = true
    end

    statusPath[#statusPath + 1] = key
    option = option.args[key]
  end
end
_PUI_SelectEmbeddedOptionsPath = PUI_OptionsProfiler:Def("_PUI_SelectEmbeddedOptionsPath", _PUI_SelectEmbeddedOptionsPath)


local function _PUI_RenderCustomOptionsPath(frame, AceConfigDialog, APP, path, openingWindow)
  local requestedPath = _PUI_GetValidatedOptionsPath(path)
    or _PUI_GetStoredOptionsPath()
    or _PUI_GetFallbackOptionsPath()

  if frame.__puiRenderingOptionsPath then
    frame.__puiQueuedOptionsPath = _PUI_CopyOptionsPath(requestedPath)
    return
  end

  if _PUI_OptionsPathsEqual(State.currentOptionsPath, requestedPath)
    and ns.OptionsLifecycle.RefreshModel(requestedPath) then return end

  _PUI_RecordOptionsHistory(requestedPath)

  frame.__puiRenderingOptionsPath = true
  frame.__puiQueuedOptionsPath = nil

  local pathKey = table.concat(requestedPath, "\031")
  local revealContent = frame.__puiSelectedOptionsPathKey ~= pathKey
  ns.OptionsMotion.Reset()
  local previousOptionsRootPathKey = _PUI_GetOptionsRootPathKey(State.currentOptionsPath)
  local nextOptionsRootPathKey = _PUI_GetOptionsRootPathKey(requestedPath)

  State.currentOptionsPath = _PUI_CopyOptionsPath(requestedPath)
  ns._PUIActiveOptionsPath = _PUI_CopyOptionsPath(requestedPath)

  if previousOptionsRootPathKey ~= nextOptionsRootPathKey then
    State.optionsRoot = nil
    State.optionsRootPathKey = nil
  end

  local renderPath = _PUI_GetRenderableOptionsPath({ requestedPath[1] })
  State.optionsPathGeneration = (State.optionsPathGeneration or 0) + 1

  _PUI_RememberLastSectionFromPath(requestedPath)
  local navGroup = _PUI_GetRootNavGroup(requestedPath[1])
  if navGroup then
    _PUI_SetRootNavGroupExpanded(navGroup, true)
  end
  _PUI_RefreshRootRegistryNav(frame)

  local shell, info = _PUI_RefreshCustomPageShell(frame, requestedPath)

  if info.customPage then
    local host = shell:GetNativeContentHost()
    local context = {
      optionsFrame = frame,
      shell = shell,
      path = _PUI_CopyOptionsPath(requestedPath),
      pluginKey = info.pluginKey,
      pageKey = info.pluginPageKey,
    }
    local root = info.customPage.build(host, context)
    local rootName, restoreSpecialFrame = _PUI_SuspendEmbeddedSpecialFrame(root)

    if root and root.GetObjectType and root.SetParent and root.Show then
      root:SetParent(host)
      root:Show()
    end

    frame.__puiActiveCustomOptionsPage = {
      page = info.customPage,
      host = host,
      context = context,
      root = root,
      rootName = rootName,
      restoreSpecialFrame = restoreSpecialFrame,
    }

    if type(info.customPage.refresh) == "function" then
      info.customPage.refresh(host, context)
    end
  else
    local container = shell:GetACDContainer()

    if #requestedPath > 1 then
      _PUI_SelectEmbeddedOptionsPath(AceConfigDialog, APP, requestedPath)
    end

    ns.Theme.ResetWidgetRowBackgrounds()
    AceConfigDialog:Open(APP, container, unpack(renderPath))
  end

  if ns.Modules.CooldownManager then
    Addon:HandleOptionsPathOpened(requestedPath)
  end

  frame.__puiLastRenderedOptionsPathKey = pathKey
  frame.__puiSelectedOptionsPathKey = pathKey
  frame.__puiRenderingOptionsPath = nil

  if revealContent then
    if not openingWindow then ns.OptionsMotion.Reveal(shell.body) end
    ns.KeyboardNavigation.QueueFocusRegion(frame, 4)
  end

  local queuedPath = frame.__puiQueuedOptionsPath
  frame.__puiQueuedOptionsPath = nil

  if queuedPath and not _PUI_OptionsPathsEqual(queuedPath, requestedPath) then
    C_Timer.After(0, PUI_OptionsProfiler:DefCallback("_PUI_RenderCustomOptionsPath > C_Timer.After", function()
      if frame:IsShown() then
        _PUI_RenderCustomOptionsPath(frame, AceConfigDialog, APP, queuedPath)
      end
    end))
  end
end
_PUI_RenderCustomOptionsPath = PUI_OptionsProfiler:Def("_PUI_RenderCustomOptionsPath", _PUI_RenderCustomOptionsPath)


local function _PUI_EnsureOptionsDialog()
  local AceConfigRegistry = LibStub("AceConfigRegistry-3.0")
  local AceConfigDialog = LibStub("AceConfigDialog-3.0")
  local APP = PUI_OPTIONS_APP

  if not State.dialogRegistered then
    State.dialogRegistered = true
    AceConfigRegistry:RegisterOptionsTable(APP, PUI_OptionsProfiler:DefCallback("_PUI_EnsureOptionsDialog > AceConfigRegistry.RegisterOptionsTable", function()
      return _PUI_GetOptionsRoot()
    end))
  end

  _PUI_UpdateOptionsWindowSize(nil, APP)
  return AceConfigDialog, APP
end
_PUI_EnsureOptionsDialog = PUI_OptionsProfiler:Def("_PUI_EnsureOptionsDialog", _PUI_EnsureOptionsDialog)


function Addon:RefreshOpenOptions()
  local frame = Addon._OptionsWindow

  self:InvalidateOptionsRender()

  if not (frame and frame.__puiCustomOptionsWindow and frame:IsShown()) then
    return
  end

  self:ApplyOptionsUIScale()
  self:RefreshOptionsTheme()

  local AceConfigDialog, APP = _PUI_EnsureOptionsDialog()
  local path = _PUI_GetCurrentOptionsPath()
    or _PUI_GetStoredOptionsPath()
    or _PUI_GetFallbackOptionsPath()

  if ns.OptionsLifecycle.RefreshModel(path) then return end
  _PUI_RenderCustomOptionsPath(frame, AceConfigDialog, APP, path)
end
Addon.RefreshOpenOptions = PUI_OptionsProfiler:Def("Addon.RefreshOpenOptions", Addon.RefreshOpenOptions)


function Addon:OpenOptions(request, preserveEditMode, forceOpen)
  local wasEditing = preserveEditMode and Addon:IsEditMode() or false
  local AceConfigDialog, APP = _PUI_EnsureOptionsDialog()
  local frame = _PUI_EnsureCustomOptionsFrame()
  local requestedPath
  local mode = "Open"

  if forceOpen then
    requestedPath = _PUI_NormalizeRequestedOptionsPath(request)
    if requestedPath == nil and ((type(request) == "string" and request ~= "") or type(request) == "table") then
      requestedPath = _PUI_GetFallbackOptionsPath()
    end
  else
    mode, requestedPath = _PUI_GetToggleMode(frame, request)
  end

  if mode == "Close" then
    _PUI_RememberLastSectionFromPath(_PUI_GetCurrentOptionsPath())
    frame:Hide()
  else
    ns.EditModeQuickSettings:Hide()

    local targetPath = requestedPath or _PUI_GetStoredOptionsPath() or _PUI_GetFallbackOptionsPath()
    local openingWindow = not frame:IsShown()
    _PUI_ApplyAuraSpellIDTooltipCVarForOptions(true)
    frame:Show()
    frame:Raise()
    _PUI_RenderCustomOptionsPath(frame, AceConfigDialog, APP, targetPath, openingWindow)
    if openingWindow then ns.OptionsMotion.Reveal(frame, 0.24) end
  end

  if wasEditing then
    Addon:SetEditMode(true)
  end
end
Addon.OpenOptions = PUI_OptionsProfiler:Def("Addon.OpenOptions", Addon.OpenOptions)



function Addon:OpenOptionsSection(sectionKey, inlineTabKey, key)
  local path = _PUI_GetValidatedOptionsPath(_PUI_BuildOptionsPath(sectionKey, inlineTabKey, key))

  if not path then
    Addon:OpenOptions(sectionKey, true, false)
    return
  end

  Addon:OpenOptions(path, true, #path > 2)
end
Addon.OpenOptionsSection = PUI_OptionsProfiler:Def("Addon.OpenOptionsSection", Addon.OpenOptionsSection)


do
  local Lifecycle = {}
  ns.OptionsLifecycle = Lifecycle
  local sessions = setmetatable({}, { __mode = "k" })
  local interactionEvents = { "OnClick", "OnValueChanged", "OnMouseUp", "OnValueConfirmed", "OnEnterPressed", "OnKeyChanged", "OnClosed" }
  local inheritedFields = { get = true, disabled = true, hidden = true }
  local literalStrings = { name = true, desc = true, width = true, image = true, fontSize = true }

  local function CopyData(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for key, item in pairs(value) do result[key] = CopyData(item) end
    return result
  end
  CopyData = PUI_OptionsProfiler:Def("CopyData", CopyData)


  local function SameData(first, second)
    if type(first) ~= "table" or type(second) ~= "table" then return first == second end
    for key, value in pairs(first) do if not SameData(value, second[key]) then return false end end
    for key in pairs(second) do if first[key] == nil then return false end end
    return true
  end
  SameData = PUI_OptionsProfiler:Def("SameData", SameData)


  local function FindOption(options, path)
    local node = options
    for _, key in ipairs(path) do
      local child
      if node.plugins then
        for _, plugin in pairs(node.plugins) do if plugin[key] then child = plugin[key]; break end end
      end
      node = child or node.args[key]
      if not node then return nil end
    end
    return node
  end
  FindOption = PUI_OptionsProfiler:Def("FindOption", FindOption)


  local function BuildControlState(options, path)
    local node = options
    local info = { [0] = PUI_OPTIONS_APP, appName = PUI_OPTIONS_APP, options = options, uiType = "dialog", uiName = "AceConfigDialog-3.0" }
    local members = { get = node.get, disabled = node.disabled, hidden = node.hidden }
    info.handler = node.handler
    for index, key in ipairs(path) do
      local child
      if node.plugins then
        for _, plugin in pairs(node.plugins) do if plugin[key] then child = plugin[key]; break end end
      end
      node = child or node.args[key]
      if not node then return nil end
      info[index] = key
      info.handler = node.handler or info.handler
      for field in pairs(inheritedFields) do if node[field] ~= nil then members[field] = node[field] end end
    end
    info.option, info.arg, info.type = node, node.arg, node.type
    if node.dialogDisabled ~= nil then members.disabled = node.dialogDisabled
    elseif node.guiDisabled ~= nil then members.disabled = node.guiDisabled end
    if node.dialogHidden ~= nil then members.hidden = node.dialogHidden
    elseif node.guiHidden ~= nil then members.hidden = node.guiHidden end
    return { info = info, members = members }
  end
  BuildControlState = PUI_OptionsProfiler:Def("BuildControlState", BuildControlState)


  local function ReadMember(control, field, ...)
    local member
    if inheritedFields[field] then member = control.members[field] else member = control.info.option[field] end
    if type(member) == "function" then return member(control.info, ...) end
    if type(member) == "string" and not literalStrings[field] then return control.info.handler[member](control.info.handler, control.info, ...) end
    return member
  end
  ReadMember = PUI_OptionsProfiler:Def("ReadMember", ReadMember)


  local function IsInline(option)
    if option.dialogInline ~= nil then return option.dialogInline end
    if option.guiInline ~= nil then return option.guiInline end
    return option.inline == true
  end
  IsInline = PUI_OptionsProfiler:Def("IsInline", IsInline)


  local function DescribeChildren(options, node, path, controls, forcedInline)
    local children = {}
    for key, option in pairs(node.args or {}) do children[key] = option end
    for _, plugin in pairs(node.plugins or {}) do for key, option in pairs(plugin) do children[key] = option end end
    local shape = {}
    for key, option in pairs(children) do
      path[#path + 1] = key
      local control = BuildControlState(options, path)
      local inline = forcedInline or IsInline(option)
      if not ReadMember(control, "hidden") and (controls or option.type == "group" and not inline) then
        local image, imageWidth, imageHeight = ReadMember(control, "image")
        local item = {
          type = option.type, control = option.dialogControl or option.control,
          style = option.style, multiline = option.multiline, tristate = option.tristate,
          inline = inline, childGroups = option.childGroups, order = ReadMember(control, "order"),
          width = ReadMember(control, "width"), relWidth = option.relWidth,
          image = image, imageCoords = CopyData(ReadMember(control, "imageCoords")),
          imageWidth = imageWidth or ReadMember(control, "imageWidth"), imageHeight = imageHeight or ReadMember(control, "imageHeight"),
          itemControl = option.itemControl, descStyle = option.descStyle, hasArg = not not option.arg,
        }
        if option.type == "group" then
          item.name = ReadMember(control, "name")
          item.disabled = not inline and not not ReadMember(control, "disabled") or nil
          item.args = DescribeChildren(options, option, path, controls and inline, inline)
        elseif option.style == "radio" or option.type == "multiselect" and not item.control then
          item.name = ReadMember(control, "name")
          item.values = CopyData(ReadMember(control, "values"))
          item.sorting = CopyData(ReadMember(control, "sorting"))
        end
        shape[key] = item
      end
      path[#path] = nil
    end
    return shape
  end
  DescribeChildren = PUI_OptionsProfiler:Def("DescribeChildren", DescribeChildren)


  local function DescribePage(options, page)
    local group = GUI.PrepareOptionsGroup(options, page.path)
    if not group then return nil end
    local path = CopyData(page.path)
    local forcedInline = false
    local ancestor = options
    for _, key in ipairs(path) do
      ancestor = FindOption(ancestor, { key })
      forcedInline = forcedInline or IsInline(ancestor)
    end
    return { childGroups = group.childGroups, inline = forcedInline,
      args = DescribeChildren(options, group, path, true, forcedInline) }
  end
  DescribePage = PUI_OptionsProfiler:Def("DescribePage", DescribePage)


  local function ReadState(control)
    local option = control.info.option
    local kind = option.type
    local state = { disabled = not not ReadMember(control, "disabled"), name = ReadMember(control, "name") }
    local previous = control.state or {}
    local function Snapshot(field)
      local value = ReadMember(control, field)
      return SameData(previous[field], value) and previous[field] or CopyData(value)
    end
    Snapshot = PUI_OptionsProfiler:DefCallback("ReadState > Snapshot", Snapshot)

    if kind == "color" then
      state.value = { ReadMember(control, "get") }
      state.hasAlpha = ReadMember(control, "hasAlpha")
    elseif kind == "multiselect" then
      state.values, state.sorting = Snapshot("values"), Snapshot("sorting")
      if control.itemValue ~= nil then state.value = ReadMember(control, "get", control.itemValue)
      else
        state.value = {}
        for key in pairs(state.values) do state.value[key] = ReadMember(control, "get", key) or false end
      end
    elseif kind ~= "execute" and kind ~= "description" and kind ~= "header" then
      state.value = ReadMember(control, "get")
      if kind == "select" then
        state.values, state.sorting = Snapshot("values"), Snapshot("sorting")
        if option.style == "radio" then state.value = state.value == control.itemValue
        elseif not state.values[state.value] then state.value = nil end
      elseif kind == "range" then
        if type(state.value) ~= "number" then state.value = 0 end
        state.range = { option.softMin or option.min or 0, option.softMax or option.max or 100, option.bigStep or option.step or 0 }
        state.isPercent = option.isPercent
      elseif kind == "input" and type(state.value) ~= "string" then state.value = "" end
    end
    if kind == "toggle" and option.descStyle == "inline" then state.description = ReadMember(control, "desc") end
    if control.itemValue ~= nil and (kind == "select" or kind == "multiselect") then state.name = state.values[control.itemValue] end
    state.fontSize = kind == "description" and ReadMember(control, "fontSize") or nil
    if kind == "execute" then
      local image = ReadMember(control, "image")
      state.icon = type(image) == "string" or type(image) == "number"
    end
    return state
  end
  ReadState = PUI_OptionsProfiler:Def("ReadState", ReadState)


  local function UpdateControl(control)
    local widget, previous = control.widget, control.state
    local state = ReadState(control)
    local option, kind = control.info.option, control.info.type
    local layout = false
    if widget.SetDisabled and previous.disabled ~= state.disabled then widget:SetDisabled(state.disabled) end
    if previous.name ~= state.name then
      if kind == "header" or kind == "description" or kind == "execute" and not state.icon then widget:SetText(state.name)
      else widget:SetLabel(state.name) end
      layout = true
    end
    local listChanged = false
    if kind == "select" or kind == "multiselect" and control.itemValue == nil then
      if option.style ~= "radio" and (not SameData(previous.values, state.values) or not SameData(previous.sorting, state.sorting)) then
        widget:SetList(state.values, state.sorting, option.itemControl)
        listChanged = true
      end
    end
    local rangeChanged = kind == "range" and not SameData(previous.range, state.range)
    if rangeChanged then widget:SetSliderValues(unpack(state.range)) end
    if kind == "range" and previous.isPercent ~= state.isPercent then widget:SetIsPercent(state.isPercent) end
    if kind == "color" and previous.hasAlpha ~= state.hasAlpha then widget:SetHasAlpha(state.hasAlpha) end
    if kind ~= "execute" and kind ~= "header" and kind ~= "description"
      and (control.committed or listChanged or rangeChanged or not SameData(previous.value, state.value)) then
      if kind == "color" then widget:SetColor(unpack(state.value))
      elseif kind == "input" then widget:SetText(state.value)
      elseif kind == "keybinding" then widget:SetKey(state.value)
      elseif kind == "multiselect" and control.itemValue == nil then
        for key, value in pairs(state.value) do if listChanged or control.committed or previous.value[key] ~= value then widget:SetItemValue(key, value) end end
      else widget:SetValue(state.value) end
    end
    if previous.description ~= state.description then widget:SetDescription(state.description); layout = true end
    if kind == "description" and previous.fontSize ~= state.fontSize then
      widget:SetFontObject(state.fontSize == "large" and GameFontHighlightLarge or state.fontSize == "medium" and GameFontHighlight or GameFontHighlightSmall)
      layout = true
    end
    control.state, control.committed = state, nil
    return layout
  end
  UpdateControl = PUI_OptionsProfiler:Def("UpdateControl", UpdateControl)


  local function IsCurrentSession(session)
    local frame = Addon._OptionsWindow
    return sessions[session.container] == session and frame == session.frame and frame:IsShown()
      and session.container.frame:IsShown() and State.optionsPathGeneration == session.generation
      and State.currentOptionsPath[1] == session.rootKey
  end
  IsCurrentSession = PUI_OptionsProfiler:Def("IsCurrentSession", IsCurrentSession)


  local function BindWidgets(widget, session)
    local feed = widget.__puiOptionsFeed
    if feed and feed.rootframe == session.container then
      local page = { container = widget, path = feed.path, isRoot = feed.isRoot }
      page.shape = DescribePage(session.options, page)
      session.pages[#session.pages + 1] = page
    end
    local user = widget:GetUserDataTable()
    if user.appName == PUI_OPTIONS_APP and user.rootframe == session.container and user.option then
      if user.option.type ~= "group" and not (widget.children and (user.option.type == "select" or user.option.type == "multiselect")) then
        local control = BuildControlState(session.options, user.path)
        control.widget, control.itemValue = widget, user.value
        control.state = ReadState(control)
        session.controls[#session.controls + 1] = control
        local bindings = widget.__puiOptionsLifecycleBindings or {}
        widget.__puiOptionsLifecycleBindings = bindings
        for _, event in ipairs(interactionEvents) do
          local callback = widget.events[event]
          if callback then
            local binding = bindings[event]
            if not binding or callback ~= binding.dispatch then
              binding = { callback = callback }
              binding.dispatch = PUI_OptionsProfiler:DefCallback("BindWidgets > binding.dispatch", function(controlWidget, eventName, ...)
                if not IsCurrentSession(binding.session) or controlWidget.__puiAceGUIOwnershipSerial ~= binding.serial or controlWidget.isQueuedForRelease then return end
                binding.control.committed = true
                return binding.callback(controlWidget, eventName, ...)
              end)
              bindings[event] = binding
              widget:SetCallback(event, binding.dispatch)
            end
            binding.session, binding.serial, binding.control = session, widget.__puiAceGUIOwnershipSerial, control
          end
        end
      end
    end
    if widget.children then for _, child in ipairs(widget.children) do BindWidgets(child, session) end end
  end
  BindWidgets = PUI_OptionsProfiler:Def("BindWidgets", BindWidgets)


  function Lifecycle.RecordGroup(rootframe, container, path, isRoot)
    container.__puiOptionsFeed = { rootframe = rootframe, path = CopyData(path), isRoot = isRoot }
  end
  Lifecycle.RecordGroup = PUI_OptionsProfiler:Def("Lifecycle.RecordGroup", Lifecycle.RecordGroup)


  function Lifecycle.Bind(rootframe)
    local user = rootframe:GetUserDataTable()
    if user.appName ~= PUI_OPTIONS_APP or rootframe.__puiACDHostContainer ~= true then sessions[rootframe] = nil; return end
    local options = _PUI_GetOptionsRoot()
    local path = user.basepath
    local session = { container = rootframe, frame = Addon._OptionsWindow, rootKey = path[1],
      basepath = CopyData(path), generation = State.optionsPathGeneration, options = options, controls = {}, pages = {} }
    sessions[rootframe] = session
    BindWidgets(rootframe, session)
  end
  Lifecycle.Bind = PUI_OptionsProfiler:Def("Lifecycle.Bind", Lifecycle.Bind)


  function Lifecycle.ReleaseWidget(widget)
    local rootframe = widget:GetUserData("rootframe")
    if rootframe then sessions[rootframe] = nil end
    sessions[widget] = nil
    widget.__puiOptionsLifecycleBindings, widget.__puiOptionsFeed = nil, nil
  end
  Lifecycle.ReleaseWidget = PUI_OptionsProfiler:Def("Lifecycle.ReleaseWidget", Lifecycle.ReleaseWidget)


  local function RebindWidgets(widget, options)
    local user = widget:GetUserDataTable()
    if user.appName == PUI_OPTIONS_APP and user.options then
      local option = FindOption(options, user.path)
      if option then
        local argChanged = user.option.arg ~= option.arg
        user.options, user.option = options, option
        if argChanged and widget.SetCustomData and option.arg then widget:SetCustomData(option.arg) end
      end
    end
    if widget.children then for _, child in ipairs(widget.children) do RebindWidgets(child, options) end end
  end
  RebindWidgets = PUI_OptionsProfiler:Def("RebindWidgets", RebindWidgets)


  function Lifecycle.PrepareFeed(options, rootframe, path)
    if rootframe.__puiACDHostContainer == true then
      if not _PUI_OptionsPathStartsWith(State.currentOptionsPath, path) then
        _PUI_ApplySelectedOptionsPath(path)
      end
      options = _PUI_GetOptionsRoot()
      GUI.PrepareOptionsGroup(options, path)
      RebindWidgets(rootframe, options)
    else
      GUI.PrepareOptionsGroup(options, path)
    end
    return options
  end
  Lifecycle.PrepareFeed = PUI_OptionsProfiler:Def("Lifecycle.PrepareFeed", Lifecycle.PrepareFeed)


  local function IsWithin(widget, ancestor)
    while widget do if widget == ancestor then return true end; widget = widget.parent end
    return false
  end
  IsWithin = PUI_OptionsProfiler:Def("IsWithin", IsWithin)


  local function Reconcile(session, dialog)
    local options = _PUI_GetOptionsRoot()
    if not _PUI_DoesOptionsPathExist(State.currentOptionsPath) then
      local path = CopyData(State.currentOptionsPath)
      repeat path[#path] = nil until #path == 1 or _PUI_DoesOptionsPathExist(path)
      Addon:OpenOptions(path, false, true)
      return
    end
    local changed = {}
    for _, page in ipairs(session.pages) do
      local shape = DescribePage(options, page)
      if not SameData(page.shape, shape) then
        local covered = false
        for _, parent in ipairs(changed) do if IsWithin(page.container, parent.container) then covered = true; break end end
        if not covered then changed[#changed + 1] = page end
      end
      page.shape = shape
    end
    RebindWidgets(session.container, options)
    session.options = options
    local layouts = {}
    for _, control in ipairs(session.controls) do
      local source = BuildControlState(options, control.widget:GetUserData("path"))
      if source then
        control.info, control.members = source.info, source.members
        if UpdateControl(control) and control.widget.parent then layouts[control.widget.parent] = true end
      end
    end
    for container in pairs(layouts) do container:DoLayout() end
    for _, page in ipairs(changed) do
      page.container:ReleaseChildren()
      dialog:FeedGroup(PUI_OPTIONS_APP, options, page.container, session.container, page.path, page.isRoot)
    end
  end
  Reconcile = PUI_OptionsProfiler:Def("Reconcile", Reconcile)


  local function QueueRefresh(session, dialog)
    if session.queued then return end
    session.queued = true
    C_Timer.After(0, PUI_OptionsProfiler:DefCallback("QueueRefresh > C_Timer.After", function()
      session.queued = nil
      if not IsCurrentSession(session) then return end
      if session.targetPath then
        local targetPath = session.targetPath
        session.targetPath = nil
        Addon:OpenOptions(targetPath, false, true)
      else
        Reconcile(session, dialog)
        _PUI_RefreshRootNavOffTags(session.frame)
      end
      if session.afterSelect then
        local afterSelect = session.afterSelect
        session.afterSelect = nil
        local generation = State.optionsPathGeneration
        C_Timer.After(0, PUI_OptionsProfiler:DefCallback("QueueRefresh > C_Timer.After > C_Timer.After", function()
          if session.frame:IsShown() and State.optionsPathGeneration == generation then afterSelect() end
        end))
      end
    end))
  end
  QueueRefresh = PUI_OptionsProfiler:Def("QueueRefresh", QueueRefresh)


  function Lifecycle.RequestRefresh(dialog, appName, container, ...)
    if appName ~= PUI_OPTIONS_APP or type(container) ~= "table" or container.__puiACDHostContainer ~= true then return false end
    local frame = Addon._OptionsWindow
    if frame.__puiRenderingOptionsPath then return false end
    local session = sessions[container]
    if not session or session.rootKey ~= (...) or not IsCurrentSession(session) then return true end
    QueueRefresh(session, dialog)
    return true
  end
  Lifecycle.RequestRefresh = PUI_OptionsProfiler:Def("Lifecycle.RequestRefresh", Lifecycle.RequestRefresh)


  function Lifecycle.RefreshModel(targetPath, afterSelect)
    local current = State.currentOptionsPath
    if not current then return false end
    if targetPath and current[1] ~= targetPath[1] then return false end
    for _, session in pairs(sessions) do
      if IsCurrentSession(session) then
        if targetPath and not _PUI_OptionsPathStartsWith(current, targetPath) then
          session.targetPath = CopyData(targetPath)
        end
        session.afterSelect = afterSelect or session.afterSelect
        QueueRefresh(session, LibStub("AceConfigDialog-3.0"))
        return true
      end
    end
    return false
  end
  Lifecycle.RefreshModel = PUI_OptionsProfiler:Def("Lifecycle.RefreshModel", Lifecycle.RefreshModel)

end
