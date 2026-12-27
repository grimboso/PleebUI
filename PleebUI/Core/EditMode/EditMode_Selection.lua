local ns = select(2, ...)
local Addon = ns.Addon
local _G = _G
local UIParent = _G.UIParent
local CreateFrame = _G.CreateFrame
local InCombatLockdown = _G.InCombatLockdown
local IsControlKeyDown = _G.IsControlKeyDown
local IsShiftKeyDown = _G.IsShiftKeyDown
local type = _G.type
local tonumber = _G.tonumber
local tostring = _G.tostring
local pairs = _G.pairs
local ipairs = _G.ipairs
local wipe = _G.wipe
local math_abs = _G.math.abs
local math_min = _G.math.min
local math_max = _G.math.max
local Pixel = ns.Pixel
local Round = Pixel.Round
local FrameUtil = ns.FrameUtil
local EditMode = ns.EditMode
local MoversByKey = EditMode.MoversByKey
local MoversList = EditMode.MoversList
local GetRawOffsetsForFrame = EditMode.GetRawOffsetsForFrame
local GetOffsetsForFrame = EditMode.GetOffsetsForFrame
local FinalizeEntryMove = EditMode.FinalizeEntryMove
local MoveEntryTo = EditMode.MoveEntryTo
local GetMoverChromeStrata = EditMode.GetMoverChromeStrata
local SetEditModeVisualColors = EditMode.SetEditModeVisualColors
local ApplyHeaderMoverTheme = EditMode.ApplyHeaderMoverTheme
local GetFrameEdges = EditMode.GetFrameEdges
local ClearFrameSnapFeedback = EditMode.ClearFrameSnapFeedback
local UpdateFrameSnapFeedback = EditMode.UpdateFrameSnapFeedback
local IsSmartSnapRuntimeEntryActive = EditMode.IsSmartSnapRuntimeEntryActive
local GetSmartSnapCluster = EditMode.GetSmartSnapCluster
local ClearSmartSnapCandidate = EditMode.ClearSmartSnapCandidate

local EnableDrag

local SelectedEntries = {}

local function IsSelectableEntry(entry)
  if not entry
    or not entry.frame
    or entry._editSessionHidden
    or entry._presetHidden
    or entry._suppressed
  then
    return false
  end

  if entry.opts and entry.opts.ghost then
    return false
  end

  if not entry.frame:IsShown()
     and not (ns.Flags.IsEditing and entry.overlay and entry.overlay:IsShown()) then
    return false
  end

  return true
end

function FrameUtil._GetSelectedMoverCount()
  local count = 0

  for entry in pairs(SelectedEntries) do
    if IsSelectableEntry(entry) then
      count = count + 1
    end
  end

  return count
end

local function RefreshMoverPresentation(entry)
  local visual = entry.chrome or entry.overlay
  if not visual then return end
  local active = SelectedEntries[entry] or entry._editHovered
  if entry == EditMode.SelectedEntry then
    SetEditModeVisualColors(visual, 0.38, 1.00)
  elseif SelectedEntries[entry] then
    SetEditModeVisualColors(visual, 0.28, 1.00)
  elseif entry._editHovered then
    SetEditModeVisualColors(visual, 0.22, 1.00)
  elseif FrameUtil._compactMovers then
    SetEditModeVisualColors(visual, 0.05, 0.35)
  else
    SetEditModeVisualColors(visual, 0.16, 0.82)
  end
  entry.overlay._labelFS:SetAlpha(FrameUtil._compactMovers and not active and 0.28 or 1)
end

function FrameUtil._RefreshSelectionVisuals()
  for _, entry in ipairs(MoversList) do
    if SelectedEntries[entry] and not IsSelectableEntry(entry) then
      SelectedEntries[entry] = nil
    end
  end

  if not SelectedEntries[EditMode.SelectedEntry] or not IsSelectableEntry(EditMode.SelectedEntry) then
    EditMode.SelectedEntry = nil

    for _, entry in ipairs(MoversList) do
      if SelectedEntries[entry] and IsSelectableEntry(entry) then
        EditMode.SelectedEntry = entry
        break
      end
    end
  end

  for _, entry in ipairs(MoversList) do
    RefreshMoverPresentation(entry)

    if entry.nudgeGroup and entry ~= EditMode.SelectedEntry then
      entry.nudgeGroup:Hide()
    end
  end

  if EditMode.SelectedEntry then
    FrameUtil._ShowNudgeControls(EditMode.SelectedEntry, true)
  end

  FrameUtil._UpdateNudgeUI(EditMode.SelectedEntry)

  FrameUtil.RefreshMoverLayering()
  ns.TestMode:RefreshEditControlButtons()
end

local function AddEntryToMoveGroup(group, entry, includeSmartSnap)
  if not IsSelectableEntry(entry) then
    return
  end

  group[entry] = true

  if includeSmartSnap then
    local cluster = GetSmartSnapCluster(entry)
    for peer in pairs(cluster) do
      if peer.frame
        and not peer._suppressed
        and not peer._presetHidden
        and IsSmartSnapRuntimeEntryActive(peer)
        and (
          peer._editSessionHidden
          or peer.frame:IsShown()
          or (ns.Flags.IsEditing and peer.overlay and peer.overlay:IsShown())
        )
      then
        group[peer] = true
      end
    end
  end
end

function FrameUtil._GetSelectedMoveGroup(primary, includeSmartSnap)
  local group = {}

  if SelectedEntries[primary] then
    for entry in pairs(SelectedEntries) do
      AddEntryToMoveGroup(group, entry, includeSmartSnap)
    end
  else
    AddEntryToMoveGroup(group, primary, includeSmartSnap)
  end

  return group
end

function FrameUtil._FinalizeMovedGroup(group, primary)
  if not group then
    return
  end

  if primary and group[primary] then
    FinalizeEntryMove(primary)
  end

  for entry in pairs(group) do
    if entry ~= primary then
      FinalizeEntryMove(entry)
    end
  end
end

function FrameUtil._MoveGroupBy(group, dx, dy, primary, label)
  if not group then
    return
  end

  local history = FrameUtil.BeginEditHistory(label or ("Move " .. (primary and primary.label or "movers")))
  dx = dx or 0
  dy = dy or 0

  -- Moving an anchor can shift other movers before their own movement is applied.
  local origins = {}
  for entry in pairs(group) do
    local x, y = GetRawOffsetsForFrame(entry.frame)
    origins[entry] = { x = x, y = y }
  end
  for entry, origin in pairs(origins) do
    MoveEntryTo(entry, origin.x + dx, origin.y + dy, true)
  end

  FrameUtil._FinalizeMovedGroup(group, primary)
  FrameUtil.CommitEditHistory(history)
end

FrameUtil._IsMoverSelected = function(entry)
  return SelectedEntries[entry] == true
end

function FrameUtil.RefreshTheme()
  local textColor = ns.Theme.GetColors().text

  for _, entry in ipairs(MoversList) do
    if entry.overlay then
      entry.overlay._labelFS:SetTextColor(
        textColor[1],
        textColor[2],
        textColor[3],
        textColor[4]
      )
    end

    if entry.frame and entry.frame.__puiHeaderMoverHelper then
      ApplyHeaderMoverTheme(
        entry.frame,
        entry.opts and entry.opts.overlayBelowFrame == true
      )
    end
  end

  if FrameUtil._selectionBox then
    SetEditModeVisualColors(FrameUtil._selectionBox, 0.18, 0.95)
  end

  FrameUtil._RefreshSelectionVisuals()
end

local function GetCursorUIPosition()
  local x, y = _G.GetCursorPosition()
  local scale = UIParent:GetEffectiveScale()

  if not scale or scale <= 0 then
    scale = 1
  end

  return x / scale, y / scale
end

local function ApplyBoxSelection(left, right, bottom, top, additive)
  if not additive then
    wipe(SelectedEntries)
    EditMode.SelectedEntry = nil
  end

  local primary = additive and EditMode.SelectedEntry or nil

  for _, entry in ipairs(MoversList) do
    if IsSelectableEntry(entry) then
      local frameLeft, frameRight, frameTop, frameBottom = GetFrameEdges(entry.frame)
      if frameLeft
         and frameRight >= left
         and frameLeft <= right
         and frameTop >= bottom
         and frameBottom <= top then
        SelectedEntries[entry] = true
        primary = primary or entry
      end
    end
  end

  EditMode.SelectedEntry = primary
  FrameUtil._RefreshSelectionVisuals()
end

local function EnsureSelectionSurface()
  if FrameUtil._selectionSurface then
    return FrameUtil._selectionSurface
  end

  local surface = CreateFrame("Frame", "PUI_EditModeSelectionSurface", UIParent)
  FrameUtil._selectionSurface = surface

  surface:SetAllPoints(UIParent)
  surface:SetFrameStrata("HIGH")
  surface:SetFrameLevel(0)
  surface:EnableMouse(false)
  surface:Hide()

  local box = CreateFrame("Frame", "PUI_EditModeSelectionBox", UIParent, "BackdropTemplate")
  FrameUtil._selectionBox = box

  box:SetFrameStrata(GetMoverChromeStrata())
  box:SetFrameLevel(1200)
  box:EnableMouse(false)
  box:SetBackdrop({
    bgFile = "Interface/ChatFrame/ChatFrameBackground",
    edgeFile = "Interface/ChatFrame/ChatFrameBackground",
    edgeSize = 1,
  })
  SetEditModeVisualColors(box, 0.18, 0.95)
  box:Hide()

  local function StopSelection(self, apply)
    if self._selecting and apply then
      if self._moved then
        local left = math_min(self._startX, self._currentX)
        local right = math_max(self._startX, self._currentX)
        local bottom = math_min(self._startY, self._currentY)
        local top = math_max(self._startY, self._currentY)

        ApplyBoxSelection(left, right, bottom, top, self._additive)
      elseif not self._additive then
        FrameUtil._ClearSelection()
      end
    end

    self:SetScript("OnUpdate", nil)
    self._selecting = nil
    self._startX = nil
    self._startY = nil
    self._currentX = nil
    self._currentY = nil
    self._additive = nil
    self._moved = nil

    box:Hide()
  end

  surface:SetScript("OnMouseDown", function(self, button)
    if ns.Flags.IsEditing and (button == "LeftButton" or button == "RightButton") then
      ns.EditModeQuickSettings:Hide()
    end

    if button ~= "LeftButton"
       or not ns.Flags.IsEditing
       or InCombatLockdown() then
      return
    end

    local x, y = GetCursorUIPosition()

    self._selecting = true
    self._startX = x
    self._startY = y
    self._currentX = x
    self._currentY = y
    self._additive = IsControlKeyDown() and true or false
    self._moved = false

    self:SetScript("OnUpdate", function(selectionSurface)
      if not ns.Flags.IsEditing then
        StopSelection(selectionSurface, false)
        return
      end

      local currentX, currentY = GetCursorUIPosition()
      selectionSurface._currentX = currentX
      selectionSurface._currentY = currentY

      local dx = currentX - (selectionSurface._startX or currentX)
      local dy = currentY - (selectionSurface._startY or currentY)

      if not selectionSurface._moved
         and (math_abs(dx) >= 4 or math_abs(dy) >= 4) then
        selectionSurface._moved = true
        box:Show()
      end

      if selectionSurface._moved then
        local left = math_min(selectionSurface._startX, currentX)
        local right = math_max(selectionSurface._startX, currentX)
        local bottom = math_min(selectionSurface._startY, currentY)
        local top = math_max(selectionSurface._startY, currentY)

        box:ClearAllPoints()
        box:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, bottom)
        box:SetSize(math_max(1, right - left), math_max(1, top - bottom))
      end
    end)
  end)

  surface:SetScript("OnMouseUp", function(self, button)
    if button == "LeftButton" then
      StopSelection(self, true)
    end
  end)

  surface:SetScript("OnShow", function(self)
    self:EnableMouse(ns.Flags.IsEditing == true)
  end)

  surface:SetScript("OnHide", function(self)
    self:EnableMouse(false)
    StopSelection(self, false)
    if ns.Flags.IsEditing then
      Addon:SetEditMode(false)
    end
  end)

  return surface
end

function FrameUtil.HandleEditModeKeyDown(key)
  if not ns.Flags.IsEditing or InCombatLockdown() then return false end
  if _G.GetCurrentKeyBoardFocus() then return false end
  if IsControlKeyDown() and (key == "Z" or key == "Y") then
    FrameUtil.ReplayEditHistory(key == "Y" or IsShiftKeyDown())
    return true
  end
  if not FrameUtil._keyboardMoveEnabled then
    return
  end
  if key == "1" or key == "2" or key == "3"
    or key == "4" or key == "5" or key == "6"
    or key == "7" or key == "8" or key == "9"
  then
    FrameUtil._SetNudgeStepFromSlider(tonumber(key))
  elseif key == "TAB" then
    FrameUtil._SelectNextMover(not IsShiftKeyDown())
  elseif key == "UP" or key == "DOWN" or key == "LEFT" or key == "RIGHT" then
    local step = FrameUtil._nudgeStep or EditMode.NUDGE_DEFAULT
    if not EditMode.SelectedEntry then
      FrameUtil._SelectNextMover(true)
    end
    if key == "UP" then
      FrameUtil._NudgeSelected(0, step)
    elseif key == "DOWN" then
      FrameUtil._NudgeSelected(0, -step)
    elseif key == "LEFT" then
      FrameUtil._NudgeSelected(-step, 0)
    else
      FrameUtil._NudgeSelected(step, 0)
    end
  else
    return false
  end
  return true
end

function FrameUtil.EnsureEditCoordinates()
  if FrameUtil._coordinatePanel then
    return FrameUtil._coordinatePanel
  end

  local AceGUI = _G.LibStub("AceGUI-3.0")
  local popup = CreateFrame("Frame", "PUI_EditModeSelectionFrame", UIParent, "BackdropTemplate")
  FrameUtil._coordinatePanel = popup
  popup:SetSize(Round(300), 84)
  popup:SetPoint("CENTER", UIParent, "CENTER", 0, 160)
  popup:SetFrameStrata("FULLSCREEN_DIALOG")
  popup:SetClampedToScreen(true)
  popup:SetMovable(true)
  popup:EnableMouse(true)
  popup:RegisterForDrag("LeftButton")
  popup:SetScript("OnDragStart", function(self)
    if not InCombatLockdown() then
      self:StartMoving()
    end
  end)
  popup:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local x, y = self:GetCenter()
    local cx, cy = UIParent:GetCenter()
    if x and y and cx and cy then
      local db = FrameUtil._GetEditModeDB()
      db.coordinates = { x = x - cx, y = y - cy }
      self:ClearAllPoints()
      self:SetPoint("CENTER", UIParent, "CENTER", db.coordinates.x, db.coordinates.y)
    end
  end)
  ns.Theme.WidgetSkins.Frame(popup)

  local label = popup:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  label:SetPoint("TOPLEFT", popup, "TOPLEFT", 12, -10)
  label:SetJustifyH("LEFT")
  label:SetText("Selected: none")
  FrameUtil.ApplyGlobalEditFont(label, 12, nil)
  FrameUtil._selectedLabel = label

  local function AddCoordinate(labelText, xOffset)
    local box = AceGUI:Create("PUI_EditBox")
    box:SetLabel("")
    box:SetUserData("path", { "editMode", "coordinates", labelText })
    box:SetWidth(100)
    box:SetCallback("OnEnterPressed", FrameUtil._ApplyNudgeFromInputs)
    box.frame:SetParent(popup)
    box.frame:ClearAllPoints()
    box.frame:SetPoint("TOPRIGHT", popup, "TOPRIGHT", xOffset, -32)
    box.frame:Show()
    ns.AceHooks.TakeOwnership(box)
    local caption = popup:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    caption:SetPoint("RIGHT", box.frame, "LEFT", -6, 0)
    caption:SetText(labelText)
    FrameUtil.ApplyGlobalEditFont(caption, 12, nil)
    return box
  end
  FrameUtil._nudgeXInput = AddCoordinate("X", -164)
  FrameUtil._nudgeYInput = AddCoordinate("Y", -16)
  popup:Hide()
  return popup
end

local function OpenOptionsForEntry(entry, frame)
  local opts = entry.opts

  if entry.openOptions then
    entry.openOptions(frame, entry.key)
    return
  end

  if opts.optionsString or opts.optionsRoute or opts.optionsSection then
    local section, tab, key
    local route = opts.optionsString or opts.optionsRoute

    if route and route ~= "" then
      local parts = {}
      for token in route:gmatch("([^,]+)") do
        token = token:gsub("^%s+", ""):gsub("%s+$", "")
        if token ~= "" then
          parts[#parts + 1] = token
        end
      end

      section = parts[1]
      tab = parts[2]
      key = parts[3]
    else
      section = opts.optionsSection
      tab = opts.optionsTab
      key = opts.optionsKey or opts.optionsSubKey
    end

    if tab ~= nil and type(tab) ~= "string" then
      tab = tostring(tab)
    end

    local routeKey = tostring(section or "") .. "," .. tostring(tab or "") .. "," .. tostring(key or "")
    local win = Addon._OptionsWindow

    if win and win:IsShown() and Addon.__puiLastOptionsRoute == routeKey then
      win:Hide()
      Addon.__puiLastOptionsRoute = nil
      return
    end

    if section and key ~= nil then
      Addon:OpenOptionsSection(section, tab, key)
    elseif section and tab ~= nil then
      Addon:OpenOptionsSection(section, tab)
    elseif section then
      Addon:OpenOptionsSection(section)
    end
    return
  end

  Addon:OpenOptions()
end

function FrameUtil.GetMoverQuickSettingsSpec(keyOrEntry, providerFrame)
  local entry = type(keyOrEntry) == "table" and keyOrEntry or MoversByKey[keyOrEntry]
  if not entry then
    return nil
  end

  local provider = entry.quickSettings or (entry.opts and entry.opts.quickSettings)
  local spec
  if type(provider) == "function" then
    spec = provider(providerFrame or entry.frame, entry.key, entry)
    if spec == false then
      return false
    end
  end

  spec = FrameUtil.AugmentSmartSnapQuickSettings(entry, spec)
  if type(spec) ~= "table" then
    return nil
  end

  if spec.openAllSettings == nil then
    spec.openAllSettings = function()
      OpenOptionsForEntry(entry, entry.frame)
    end
  end

  return spec
end

local function OpenQuickSettingsForEntry(entry, frame)
  local anchor = entry.overlay or frame
  local spec = FrameUtil.GetMoverQuickSettingsSpec(entry, frame)
  if spec == false then
    return true
  end
  if type(spec) ~= "table" then
    return false
  end

  local panel = ns.EditModeQuickSettings.panel
  if panel
    and panel:IsShown()
    and panel.anchor == anchor
    and panel.ownerKey == spec.ownerKey
  then
    ns.EditModeQuickSettings:Hide()
    return true
  end

  ns.EditModeQuickSettings:Hide()
  return ns.EditModeQuickSettings:Open(anchor, spec)
end

local function GetMoverOverlapEdges(entry)
  local left, right, top, bottom = GetFrameEdges(entry.frame)
  if not left then return end
  local scale = entry.frame:GetEffectiveScale()
  if _G.issecretvalue(scale) then return end
  scale = scale / UIParent:GetEffectiveScale()
  return left * scale, right * scale, top * scale, bottom * scale
end

function FrameUtil.GetOverlappingMovers()
  local entries = {}
  if not ns.Flags.IsEditing or not IsSelectableEntry(EditMode.SelectedEntry) then return entries end
  local left, right, top, bottom = GetMoverOverlapEdges(EditMode.SelectedEntry)
  if not left then return entries end
  for _, entry in ipairs(MoversList) do
    if IsSelectableEntry(entry) then
      local l, r, t, b = GetMoverOverlapEdges(entry)
      if l and r > left and l < right and t > bottom and b < top then
        entries[#entries + 1] = entry
      end
    end
  end
  _G.table.sort(entries, function(first, second)
    if first.label == second.label then return first.key < second.key end
    return first.label < second.label
  end)
  return entries
end

function FrameUtil.ShowOverlappingMoverChooser()
  if InCombatLockdown() then return false end
  local entries = FrameUtil.GetOverlappingMovers()
  if #entries < 2 then return false end
  local choices, order = {}, {}
  for _, entry in ipairs(entries) do
    choices[entry.key] = entry.label
    order[#order + 1] = entry.key
  end
  return ns.EditModeQuickSettings:Open(EditMode.SelectedEntry.overlay or EditMode.SelectedEntry.frame, {
    ownerKey = "overlapping-movers", title = "Overlapping movers",
    description = "Choose a mover to select it and open its settings.",
    controls = {{ type = "select", label = "Mover", values = choices, sorting = order,
      get = function() return EditMode.SelectedEntry.key end,
      set = function(key)
        local entry = MoversByKey[key]
        if IsSelectableEntry(entry) then
          FrameUtil._SelectMover(entry, false)
          ns.EditModeQuickSettings:Hide(true)
          OpenQuickSettingsForEntry(entry, entry.frame)
        end
      end,
    }},
  })
end

local function AttachDrag(entry)
  local frame = entry.frame
  if entry.ghost or frame._puiMoverInit then
    return
  end
  frame._puiMoverInit = true

  frame._puiPrevMovable = frame:IsMovable()
  frame._puiPrevMouse   = frame:IsMouseEnabled()

  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:SetClampedToScreen(true)

  local dragFrame = entry.overlay or EditMode.EnsureOverlay(entry)
  dragFrame:EnableMouse(true)
  dragFrame:RegisterForDrag("LeftButton")

  dragFrame:HookScript("OnMouseDown", function(_, button)
    if not ns.Flags.IsEditing then
      return
    end

    if button == "LeftButton" then
      local controlClick = IsControlKeyDown()
      local shiftClick = IsShiftKeyDown()
      entry.__puiLeftDragStarted = nil
      entry.__puiPendingSelectionAction = nil
      entry.__puiPendingQuickSettings = not controlClick and not shiftClick
      entry.__puiShiftDrag = shiftClick and true or nil

      if shiftClick and entry.key then
        entry._editHistoryDrag = FrameUtil.BeginEditHistory("Detach and move")
        FrameUtil.ClearSmartSnapForKey(entry.key)
      end

      if controlClick then
        if FrameUtil._IsMoverSelected(entry) then
          entry.__puiPendingSelectionAction = "REMOVE"
        else
          FrameUtil._SelectMover(entry, true)
        end
      elseif FrameUtil._IsMoverSelected(entry) then
        if FrameUtil._GetSelectedMoverCount() > 1 then
          entry.__puiPendingSelectionAction = "SINGLE"
        end
      else
        FrameUtil._SelectMover(entry, false)
      end
    elseif button == "RightButton" then
      if IsShiftKeyDown() then
        FrameUtil.HideMoverForEditSession(entry.key)
        return
      end

      if _G.IsAltKeyDown() then
        if entry.key then
          local history = FrameUtil.BeginEditHistory("Detach mover")
          FrameUtil.ClearSmartSnapForKey(entry.key)
          FrameUtil.CommitEditHistory(history)
          Addon:Print("|cffd0ff00[PUI]|r Detached Smart Snap links for '" .. entry.label .. "'.")
        end
        return
      end

      if IsControlKeyDown() then
        local resetPosition = entry.resetPosition
          or (entry.opts and entry.opts.resetPosition)
        if type(resetPosition) == "function" then
          local history = FrameUtil.BeginEditHistory("Reset mover position")
          FrameUtil.ClearSmartSnapForKey(entry.key)
          resetPosition(frame, entry.key)
          FrameUtil._OnMoverMoved(entry)
          FrameUtil.CommitEditHistory(history)
        else
          Addon:Print("|cffd0ff00[PUI]|r No resetPosition handler for mover '" .. tostring(entry.key) .. "'.")
        end
        return
      end

      entry.__puiPendingRightClickOpen = true
    end
  end)

  dragFrame:HookScript("OnMouseUp", function(_, button)
    if not ns.Flags.IsEditing then
      return
    end

    if button == "LeftButton" then
      if not entry.__puiLeftDragStarted then
        if entry.__puiPendingSelectionAction == "REMOVE" then
          FrameUtil._RemoveMoverSelection(entry)
        elseif entry.__puiPendingSelectionAction == "SINGLE" then
          FrameUtil._SelectMover(entry, false)
        end

        if entry.__puiPendingQuickSettings then
          OpenQuickSettingsForEntry(entry, frame)
        end
      end

      if not entry.__puiLeftDragStarted then
        FrameUtil.CommitEditHistory(entry._editHistoryDrag)
        entry._editHistoryDrag = nil
      end
      entry.__puiLeftDragStarted = nil
      entry.__puiPendingSelectionAction = nil
      entry.__puiPendingQuickSettings = nil
      entry.__puiShiftDrag = nil
      return
    end

    if button == "RightButton" and entry.__puiPendingRightClickOpen then
      entry.__puiPendingRightClickOpen = nil
      OpenOptionsForEntry(entry, frame)
    end
  end)

  dragFrame:HookScript("OnDragStart", function()
    if not ns.Flags.IsEditing or InCombatLockdown() then
      return
    end

    if not FrameUtil._IsMoverSelected(entry) then
      FrameUtil._SelectMover(entry, false)
    end

    entry._editHistoryDrag = entry._editHistoryDrag or FrameUtil.BeginEditHistory("Move " .. entry.label)
    entry.__puiLeftDragStarted = true
    entry.__puiPendingSelectionAction = nil
    entry.__puiPendingQuickSettings = nil

    dragFrame:SetScript("OnUpdate", entry._puiDragOnUpdate)

    entry._dragSnapSuppressed = entry.__puiShiftDrag == true or IsShiftKeyDown()
    if entry._dragSnapSuppressed then
      FrameUtil.ClearSmartSnapForKey(entry.key)
      ClearSmartSnapCandidate(entry)
    end

    entry._dragStartX, entry._dragStartY = GetOffsetsForFrame(frame)

    local moveGroup = FrameUtil._GetSelectedMoveGroup(entry, not entry._dragSnapSuppressed)
    moveGroup[entry] = true

    entry._dragMoveGroup = moveGroup
    entry._dragPeersStart = {}

    for peer in pairs(moveGroup) do
      if peer ~= entry and peer.frame then
        local px, py = GetOffsetsForFrame(peer.frame)
        entry._dragPeersStart[peer] = { x = px, y = py }
      end
    end

    if entry.opts and type(entry.opts.onDragStart) == "function" then
      entry.opts.onDragStart(frame, entry.key)
    end

    frame:StartMoving()
  end)

  entry._puiDragOnUpdate = function()
    if not ns.Flags.IsEditing then
      return
    end

    if entry == EditMode.SelectedEntry then
      local now = _G.GetTime()
      if not entry._puiLiveCoordNext or now >= entry._puiLiveCoordNext then
        entry._puiLiveCoordNext = now + 0.05
        FrameUtil._UpdateNudgeUI(entry)
      end
    end

    if not entry._dragPeersStart then
      return
    end

    local cx, cy = GetOffsetsForFrame(frame)
    local dx = cx - (entry._dragStartX or cx)
    local dy = cy - (entry._dragStartY or cy)

    for peer, data in pairs(entry._dragPeersStart) do
      if peer.frame then
        MoveEntryTo(peer, data.x + dx, data.y + dy, true)
      end
    end

    local attachmentActive = false
    if entry.opts and type(entry.opts.onDragUpdate) == "function" then
      attachmentActive = entry.opts.onDragUpdate(frame, entry.key, entry) == true
    end

    if attachmentActive or entry._dragSnapSuppressed then
      ClearSmartSnapCandidate(entry)
      ClearFrameSnapFeedback()
    elseif FrameUtil.UpdateSmartSnapCandidate(entry, entry._dragMoveGroup) then
      ClearFrameSnapFeedback()
    else
      UpdateFrameSnapFeedback(entry, entry._dragMoveGroup)
    end
  end

  dragFrame:HookScript("OnDragStop", function()
    frame:StopMovingOrSizing()
    dragFrame:SetScript("OnUpdate", nil)

    local moveGroup = entry._dragMoveGroup or { [entry] = true }
    local peersStart = entry._dragPeersStart

    local currentX, currentY = GetOffsetsForFrame(frame)
    local dx = currentX - (entry._dragStartX or currentX)
    local dy = currentY - (entry._dragStartY or currentY)

    if peersStart then
      for peer, data in pairs(peersStart) do
        if peer.frame then
          MoveEntryTo(peer, data.x + dx, data.y + dy, true)
        end
      end
    end

    local attachmentCommitted = false
    if entry.opts and type(entry.opts.onDrop) == "function" then
      attachmentCommitted = entry.opts.onDrop(frame, entry.key, entry) == true
    end

    local smartSnapCommitted = false
    if not attachmentCommitted and not entry._dragSnapSuppressed then
      smartSnapCommitted = FrameUtil.CommitSmartSnapCandidate(entry)
    else
      ClearSmartSnapCandidate(entry)
    end

    if not attachmentCommitted and not smartSnapCommitted then
      if not entry._dragSnapSuppressed then
        local beforeSnapX, beforeSnapY = GetOffsetsForFrame(frame)

        local snapAxis = FrameUtil._ApplyFrameSnap(entry, true, moveGroup)
        FrameUtil._ApplyGridSnap(entry, snapAxis)

        local afterSnapX, afterSnapY = GetOffsetsForFrame(frame)
        local snapDx = afterSnapX - beforeSnapX
        local snapDy = afterSnapY - beforeSnapY

        if snapDx ~= 0 or snapDy ~= 0 then
          for peer in pairs(moveGroup) do
            if peer ~= entry and peer.frame then
              local peerX, peerY = GetOffsetsForFrame(peer.frame)
              MoveEntryTo(peer, peerX + snapDx, peerY + snapDy, true)
            end
          end
        end
      end

      FrameUtil._FinalizeMovedGroup(moveGroup, entry)
    elseif attachmentCommitted then
      for peer in pairs(moveGroup) do
        if peer ~= entry then
          FinalizeEntryMove(peer)
        end
      end
      FrameUtil._OnMoverMoved(entry)
    end

    ClearFrameSnapFeedback()
    FrameUtil.CommitEditHistory(entry._editHistoryDrag)
    entry._editHistoryDrag = nil
    entry._dragMoveGroup = nil
    entry._dragPeersStart = nil
    entry._dragStartX = nil
    entry._dragStartY = nil
    entry._dragSnapSuppressed = nil
    entry.__puiShiftDrag = nil
  end)
end

EnableDrag = function(entry, enable)
  local feedback = FrameUtil._frameSnapFeedback
  if not enable and feedback and (feedback.ownerKey == entry.key or feedback.targetKey == entry.key) then
    ClearFrameSnapFeedback()
  end
  local frame = entry.frame
  if not frame then return end

  if entry.ghost then
    return
  end

  local dragOverlay = entry.overlay or EditMode.EnsureOverlay(entry)

  if enable then
    AttachDrag(entry)
    frame:SetMovable(true)

    frame:EnableMouse(false)
    dragOverlay:EnableMouse(true)
  else
    dragOverlay:SetScript("OnUpdate", nil)
    dragOverlay:EnableMouse(false)
    entry._dragMoveGroup = nil
    entry._dragPeersStart = nil

    if frame._puiPrevMovable ~= nil then
      frame:SetMovable(frame._puiPrevMovable)
    end
    if frame._puiPrevMouse ~= nil then
      frame:EnableMouse(frame._puiPrevMouse)
    end
  end
end

function FrameUtil._ClearSelection()
  wipe(SelectedEntries)
  EditMode.SelectedEntry = nil

  FrameUtil._StopAllNudgeHolds()
  FrameUtil._RefreshSelectionVisuals()
end

function FrameUtil._RemoveMoverSelection(entry)
  if not entry or not SelectedEntries[entry] then
    return
  end

  SelectedEntries[entry] = nil

  if EditMode.SelectedEntry == entry then
    EditMode.SelectedEntry = nil
  end

  FrameUtil._StopAllNudgeHolds()
  FrameUtil._RefreshSelectionVisuals()
end

function FrameUtil._OnMoverMoved(entry)
  if not entry then
    return
  end

  if entry.nudgeGroup and entry == EditMode.SelectedEntry then
    EditMode.PositionNudgeControls(entry)
  end

  if entry == EditMode.SelectedEntry then
    FrameUtil._UpdateNudgeUI(entry)
  end
end

function FrameUtil._SelectMover(entry, additive)
  if not IsSelectableEntry(entry) then
    return
  end

  FrameUtil._StopAllNudgeHolds()

  if not additive then
    wipe(SelectedEntries)
  end

  SelectedEntries[entry] = true
  EditMode.SelectedEntry = entry

  FrameUtil._RefreshSelectionVisuals()
end

function FrameUtil._SelectNextMover(forward)
  forward = (forward ~= false)
  local count = #MoversList
  if count == 0 then
    return
  end

  local idx = 0
  if EditMode.SelectedEntry then
    for i, e in ipairs(MoversList) do
      if e == EditMode.SelectedEntry then
        idx = i
        break
      end
    end
  end

  if idx == 0 then
    idx = 1
  else
    idx = idx + (forward and 1 or -1)
    if idx < 1 then
      idx = count
    elseif idx > count then
      idx = 1
    end
  end

  local start = idx
  local step  = forward and 1 or -1

  local entry = MoversList[idx]
  if IsSelectableEntry(entry) then
    FrameUtil._SelectMover(entry)
    return
  end

  local i = idx
  while true do
    i = i + step
    if i < 1 then
      i = count
    elseif i > count then
      i = 1
    end
    if i == start then
      break
    end

    local e = MoversList[i]
    if IsSelectableEntry(e) then
      FrameUtil._SelectMover(e)
      return
    end
  end
end

EditMode.EnableDrag = EnableDrag
EditMode.SelectedEntries = SelectedEntries
EditMode.IsSelectableEntry = IsSelectableEntry
EditMode.RefreshMoverPresentation = RefreshMoverPresentation
EditMode.EnsureSelectionSurface = EnsureSelectionSurface
