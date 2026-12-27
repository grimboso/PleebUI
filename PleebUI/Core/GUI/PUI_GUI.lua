local _, ns = ...
local PUI_OptionsProfiler = ns.Pleebug:DropIn({})
local Addon = ns.Addon
local optionsRegistry = ns.Registry.Options
local OptionsUI = ns.OptionsUI
local PUI_OPTIONS_APP = OptionsUI.OPTIONS_APP
local State = OptionsUI.State
local _PUI_CopyOptionsPath = OptionsUI.CopyOptionsPath
local _PUI_GetValidatedOptionsPath = OptionsUI.GetValidatedOptionsPath
local _PUI_GetStoredOptionsPath = OptionsUI.GetStoredOptionsPath
local _PUI_GetCurrentOptionsPath = OptionsUI.GetCurrentOptionsPath
local _PUI_GetFallbackOptionsPath = OptionsUI.GetFallbackOptionsPath
local _PUI_GetOptionsStateDB = OptionsUI.GetOptionsStateDB
local _PUI_BuildOptionsPath = OptionsUI.BuildOptionsPath
local _PUI_GetOptionsRootPathKey = OptionsUI.GetOptionsRootPathKey
local _PUI_GetOptionsRoot = OptionsUI.GetOptionsRoot
local _PUI_RebindOptionsGroup = OptionsUI.RebindOptionsGroup
local _PUI_NormalizeRequestedOptionsPath = OptionsUI.NormalizeRequestedOptionsPath
local _PUI_OptionsPathsEqual = OptionsUI.OptionsPathsEqual
local _PUI_RecordOptionsHistory = OptionsUI.RecordOptionsHistory
local _PUI_NavigateOptionsHistory = OptionsUI.NavigateOptionsHistory
local _PUI_GetToggleMode = OptionsUI.GetToggleMode
local _PUI_GetRootNavGroup = OptionsUI.GetRootNavGroup
local _PUI_SetRootNavGroupExpanded = OptionsUI.SetRootNavGroupExpanded
local _PUI_CancelRootNavSearchIndex = OptionsUI.CancelRootNavSearchIndex
local _PUI_RefreshRootRegistryNav = OptionsUI.RefreshRootRegistryNav
local _PUI_RememberLastSectionFromPath = OptionsUI.RememberLastSectionFromPath
local _PUI_UpdateOptionsWindowSize = OptionsUI.UpdateOptionsWindowSize
local _PUI_SaveOptionsWindowState = OptionsUI.SaveOptionsWindowState
local _PUI_RestoreOptionsWindowState = OptionsUI.RestoreOptionsWindowState
local _PUI_ApplyShellBackdrop = OptionsUI.ApplyShellBackdrop
local _PUI_EnsurePleebUIOptionsChrome = OptionsUI.EnsurePleebUIOptionsChrome

local function _PUI_ApplyAuraSpellIDTooltipCVarForOptions(optionsOpen)
  local enabled = optionsOpen == true

  if not enabled then
    local quality = Addon.db.profile.quality
    enabled = quality and quality.showAuraSpellIDs == true or false
  end

  ns.AuraTooltipSettings.ApplyCVar(enabled)
end
_PUI_ApplyAuraSpellIDTooltipCVarForOptions = PUI_OptionsProfiler:Def("_PUI_ApplyAuraSpellIDTooltipCVarForOptions", _PUI_ApplyAuraSpellIDTooltipCVarForOptions)
local _PUI_RefreshCustomPageShell
local _PUI_HideActiveCustomOptionsPage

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

    local user = widget:GetUserDataTable()
    local widgetPath = user.path
    local depth = type(widgetPath) == "table" and #widgetPath or 0

    if user.appName == PUI_OPTIONS_APP
      and depth < #path
      and depth > bestDepth
      and _PUI_OptionsPathStartsWith(path, widgetPath)
      and widget.type == "TreeGroup"
    then
      local remainder = {}
      for index = depth + 1, #path do
        remainder[#remainder + 1] = path[index]
      end

      bestWidget = widget
      bestValue = table.concat(remainder, "\001")
      bestDepth = depth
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

OptionsUI.ApplySelectedOptionsPath = _PUI_ApplySelectedOptionsPath
OptionsUI.OptionsPathStartsWith = _PUI_OptionsPathStartsWith
