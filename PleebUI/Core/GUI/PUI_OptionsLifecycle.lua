local _, ns = ...
local PUI_OptionsProfiler = ns.Pleebug:DropIn({})
local Addon = ns.Addon
local OptionsUI = ns.OptionsUI
local PUI_OPTIONS_APP = OptionsUI.OPTIONS_APP
local GUI = OptionsUI.GUI
local State = OptionsUI.State
local _PUI_GetOptionsRoot = OptionsUI.GetOptionsRoot
local _PUI_DoesOptionsPathExist = OptionsUI.DoesOptionsPathExist
local _PUI_RefreshRootNavOffTags = OptionsUI.RefreshRootNavOffTags
local _PUI_ApplySelectedOptionsPath = OptionsUI.ApplySelectedOptionsPath
local _PUI_OptionsPathStartsWith = OptionsUI.OptionsPathStartsWith

do
  local Lifecycle = {}
  ns.OptionsLifecycle = Lifecycle
  local sessions = setmetatable({}, { __mode = "k" })
  local interactionEvents = { "OnClick", "OnValueChanged", "OnMouseUp", "OnValueConfirmed", "OnEnterPressed", "OnKeyChanged", "OnClosed" }
  local inheritedFields = { get = true, disabled = true, hidden = true }
  local literalStrings = { name = true, desc = true, width = true, image = true, fontSize = true }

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
          image = image, imageCoords = ns.Util.CopyValue(ReadMember(control, "imageCoords")),
          imageWidth = imageWidth or ReadMember(control, "imageWidth"), imageHeight = imageHeight or ReadMember(control, "imageHeight"),
          itemControl = option.itemControl, descStyle = option.descStyle, hasArg = not not option.arg,
        }
        if option.type == "group" then
          item.name = ReadMember(control, "name")
          item.disabled = not inline and not not ReadMember(control, "disabled") or nil
          item.args = DescribeChildren(options, option, path, controls and inline, inline)
        elseif option.style == "radio" or option.type == "multiselect" and not item.control then
          item.name = ReadMember(control, "name")
          item.values = ns.Util.CopyValue(ReadMember(control, "values"))
          item.sorting = ns.Util.CopyValue(ReadMember(control, "sorting"))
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
    local path = ns.Util.CopyValue(page.path)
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
      return SameData(previous[field], value) and previous[field] or ns.Util.CopyValue(value)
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
    container.__puiOptionsFeed = { rootframe = rootframe, path = ns.Util.CopyValue(path), isRoot = isRoot }
  end
  Lifecycle.RecordGroup = PUI_OptionsProfiler:Def("Lifecycle.RecordGroup", Lifecycle.RecordGroup)

  function Lifecycle.Bind(rootframe)
    local user = rootframe:GetUserDataTable()
    if user.appName ~= PUI_OPTIONS_APP or rootframe.__puiACDHostContainer ~= true then sessions[rootframe] = nil; return end
    local options = _PUI_GetOptionsRoot()
    local path = user.basepath
    local session = { container = rootframe, frame = Addon._OptionsWindow, rootKey = path[1],
      basepath = ns.Util.CopyValue(path), generation = State.optionsPathGeneration, options = options, controls = {}, pages = {} }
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
      local path = ns.Util.CopyValue(State.currentOptionsPath)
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
          session.targetPath = ns.Util.CopyValue(targetPath)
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
