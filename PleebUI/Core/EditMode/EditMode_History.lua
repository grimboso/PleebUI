local ns = select(2, ...)
local _G = _G
local UIParent = _G.UIParent
local InCombatLockdown = _G.InCombatLockdown
local type = _G.type
local pairs = _G.pairs
local ipairs = _G.ipairs
local wipe = _G.wipe
local FrameUtil = ns.FrameUtil
local CopyValue = ns.Util.CopyValue
local EditMode = ns.EditMode
local MoversByKey = EditMode.MoversByKey
local MoversList = EditMode.MoversList
local FinalizeEntryMove = EditMode.FinalizeEntryMove
local MoveEntryTo = EditMode.MoveEntryTo
local PendingSmartSnapRelayouts = EditMode.PendingSmartSnapRelayouts
local PendingSmartSnapRuntimeRelayouts = EditMode.PendingSmartSnapRuntimeRelayouts
local GetSmartSnapDB = EditMode.GetSmartSnapDB
local EnsureSmartSnapLoaded = EditMode.EnsureSmartSnapLoaded
local GetSmartSnapOptions = EditMode.GetSmartSnapOptions
local CaptureSmartSnapState = EditMode.CaptureSmartSnapState

local function ValuesEqual(first, second)
  if first == second then
    return true
  end
  if type(first) ~= type(second) then
    return false
  end
  if type(first) ~= "table" then
    return false
  end

  for key, value in pairs(first) do
    if not ValuesEqual(value, second[key]) then
      return false
    end
  end
  for key in pairs(second) do
    if first[key] == nil then
      return false
    end
  end
  return true
end

local function ApplyEditHistoryDelta(current, saved, opposite)
  for key, value in pairs(saved) do
    if not ValuesEqual(value, opposite[key]) then
      if type(value) == "table" and type(opposite[key]) == "table" and type(current[key]) == "table" then
        ApplyEditHistoryDelta(current[key], value, opposite[key])
      else
        current[key] = CopyValue(value)
      end
    end
  end
  for key in pairs(opposite) do
    if saved[key] == nil then current[key] = nil end
  end
end

FrameUtil._editHistory = { undo = {}, redo = {} }
FrameUtil._editHistoryParticipants = {}

function FrameUtil.RegisterEditHistoryParticipant(key, capture, restore)
  FrameUtil._editHistoryParticipants[key] = { capture = capture, restore = restore }
end

function FrameUtil.ClearEditHistory()
  local history = FrameUtil._editHistory
  wipe(history.undo)
  wipe(history.redo)
  history.pending = nil
  history.replaying = nil
  for _, entry in ipairs(MoversList) do entry._editHistoryDrag = nil end
end

function FrameUtil.CaptureEditHistoryState(previous)
  EnsureSmartSnapLoaded()
  local visibility = FrameUtil.GetMoverVisibilityConfig()
  local state = { movers = {}, settings = {}, participants = {}, snap = CopyValue(GetSmartSnapDB()),
    visibility = { sets = CopyValue(visibility.sets), selectedSet = visibility.selectedSet,
      followGroup = visibility.followGroup } }
  for _, entry in ipairs(MoversList) do
    local frame = entry.frame
    local x, y = frame:GetCenter()
    local width, height = frame:GetSize()
    if not _G.issecretvalue(x) and not _G.issecretvalue(y)
      and not _G.issecretvalue(width) and not _G.issecretvalue(height) and x and y
    then
      local ux, uy = UIParent:GetCenter()
      state.movers[entry.key] = { entry = entry, x = x - ux, y = y - uy,
        snapState = CaptureSmartSnapState(entry) }
    end
    if not previous then
      local spec = FrameUtil.GetMoverQuickSettingsSpec(entry, frame)
      for _, control in ipairs(spec and spec.controls or {}) do
        if control.get and control.set then
          state.settings[#state.settings + 1] = { get = control.get, set = control.set,
            ownerKey = entry.key, color = control.type == "color", value = CopyValue(control.get()) }
        end
      end
    end
  end
  for key, participant in pairs(FrameUtil._editHistoryParticipants) do
    state.participants[key] = CopyValue(participant.capture())
  end
  if previous then
    for _, control in ipairs(previous.settings) do
      state.settings[#state.settings + 1] = { get = control.get, set = control.set,
        ownerKey = control.ownerKey, color = control.color, value = CopyValue(control.get()) }
    end
  else
    for _, control in ipairs(ns.TestMode:GetEditHistoryControls()) do
      state.settings[#state.settings + 1] = { get = control.get, set = control.set,
        value = CopyValue(control.get()) }
    end
  end
  return state
end

function FrameUtil.BeginEditHistory(label)
  local history = FrameUtil._editHistory
  if not ns.Flags.IsEditing or InCombatLockdown() or history.replaying then return end
  if history.pending then return end
  local transaction = { label = label, before = FrameUtil.CaptureEditHistoryState() }
  history.pending = transaction
  return transaction
end

function FrameUtil.CommitEditHistory(transaction)
  local history = FrameUtil._editHistory
  if not transaction or history.pending ~= transaction then return end
  history.pending = nil
  if not ns.Flags.IsEditing or InCombatLockdown() then return end
  transaction.after = FrameUtil.CaptureEditHistoryState(transaction.before)
  if ValuesEqual(transaction.before, transaction.after) then return end
  history.undo[#history.undo + 1] = transaction
  if #history.undo > 100 then _G.table.remove(history.undo, 1) end
  wipe(history.redo)
  ns.TestMode:RefreshEditControlButtons()
end

function FrameUtil.RemoveMoverEditHistory(key)
  local history = FrameUtil._editHistory
  if history.pending then
    FrameUtil.CommitEditHistory(history.pending)
  end
  for _, stack in ipairs({ history.undo, history.redo }) do
    for index = #stack, 1, -1 do
      local transaction = stack[index]
      local before, after = transaction.before, transaction.after
      local first, last = before.movers[key], after.movers[key]
      local affected = not ValuesEqual(first, last)
        or not ValuesEqual(before.snap.links[key], after.snap.links[key])
        or before.snap.masters[key] ~= after.snap.masters[key]
        or before.snap.widthSyncDisabled[key] ~= after.snap.widthSyncDisabled[key]
      for controlIndex, control in ipairs(before.settings) do
        if control.ownerKey == key and not ValuesEqual(control.value, after.settings[controlIndex].value) then
          affected = true
        end
      end
      if affected then
        _G.table.remove(stack, index)
      else
        for _, snapshot in ipairs({ before, after }) do
          snapshot.movers[key] = nil
          for controlIndex = #snapshot.settings, 1, -1 do
            if snapshot.settings[controlIndex].ownerKey == key then
              _G.table.remove(snapshot.settings, controlIndex)
            end
          end
          snapshot.snap.links[key] = nil
          snapshot.snap.masters[key] = nil
          snapshot.snap.widthSyncDisabled[key] = nil
          for _, peers in pairs(snapshot.snap.links) do peers[key] = nil end
        end
      end
    end
  end
  ns.TestMode:RefreshEditControlButtons()
end

function FrameUtil.RestoreEditHistoryState(state, other)
  local db = FrameUtil._GetEditModeDB()
  FrameUtil._smartSnapApplying = true
  wipe(PendingSmartSnapRelayouts)
  wipe(PendingSmartSnapRuntimeRelayouts)
  ApplyEditHistoryDelta(db.smartSnap, state.snap, other.snap)
  FrameUtil._smartSnapLoaded = false
  EnsureSmartSnapLoaded()
  for key, value in pairs(state.participants) do
    if not ValuesEqual(value, other.participants[key]) then
      FrameUtil._editHistoryParticipants[key].restore(CopyValue(value))
    end
  end
  for index, control in ipairs(state.settings) do
    if not ValuesEqual(control.value, other.settings[index].value) then
      if control.color then
        control.set(_G.unpack(CopyValue(control.value)))
      else
        control.set(CopyValue(control.value))
      end
    end
  end
  for key, point in pairs(state.movers) do
    local entry = MoversByKey[key]
    local opposite = other.movers[key]
    if entry == point.entry and opposite then
      local saved, changed = point.snapState, opposite.snapState
      local current = CaptureSmartSnapState(entry)
      local options = GetSmartSnapOptions(entry)
      if saved and changed and current and not ValuesEqual(saved.size, changed.size)
        and not ValuesEqual(saved.size, current.size) then
        if options.syncAxis == "WIDTH" and options.applySyncWidth then
          options.applySyncWidth(saved.size.width, entry)
        elseif options.copySizeFrom then
          options.copySizeFrom({ frame = entry.frame, key = entry.key,
            opts = { smartSnap = { getSizeState = function() return CopyValue(saved.size) end } } })
        elseif options.applyDimensions then
          options.applyDimensions(saved.size.width, saved.size.height, entry)
        end
      end
      if saved and changed and current and options.applyDesign
        and not ValuesEqual(saved.design, changed.design)
        and not ValuesEqual(saved.design, current.design) then
        options.applyDesign(CopyValue(saved.design), entry)
      end
    end
  end
  -- Restore screen positions before saving any owner-relative offsets.
  local moved = {}
  for key, point in pairs(state.movers) do
    local entry = MoversByKey[key]
    local opposite = other.movers[key]
    if entry == point.entry and opposite and (point.x ~= opposite.x or point.y ~= opposite.y
      or not ValuesEqual(point.snapState, opposite.snapState)) then
      MoveEntryTo(entry, point.x, point.y, true)
      moved[entry] = true
    end
  end
  for entry in pairs(moved) do
    FinalizeEntryMove(entry)
    entry._smartSnapState = CaptureSmartSnapState(entry)
  end
  FrameUtil._smartSnapApplying = false
  if not ValuesEqual(state.visibility, other.visibility) then
    local visibility = FrameUtil.GetMoverVisibilityConfig()
    visibility.sets = CopyValue(state.visibility.sets)
    visibility.selectedSet = state.visibility.selectedSet
    visibility.followGroup = state.visibility.followGroup
    FrameUtil.ApplyMoverVisibilityPreset()
  end
  local panel = ns.EditModeQuickSettings.panel
  if panel and panel:IsShown() and panel.fadeDirection ~= "out" then
    local key = FrameUtil.GetMoverKeyForAnchor(panel.anchor)
    local entry = key and MoversByKey[key]
    if EditMode.IsSelectableEntry(entry) then
      if not ns.EditModeQuickSettings:Refresh(panel.ownerKey, panel.anchor,
        FrameUtil.GetMoverQuickSettingsSpec(entry, entry.frame)) then
        ns.EditModeQuickSettings:Hide(true)
      end
    else
      ns.EditModeQuickSettings:Hide(true)
    end
  end
  ns.TestMode:QueueToolbarRefresh()
  FrameUtil._RefreshSelectionVisuals()
end

function FrameUtil.ReplayEditHistory(redo)
  local history = FrameUtil._editHistory
  if not ns.Flags.IsEditing or InCombatLockdown() or history.pending or history.replaying then return false end
  local from, to = history.undo, history.redo
  if redo then from, to = history.redo, history.undo end
  local transaction = from[#from]
  if not transaction then return false end
  history.replaying = true
  FrameUtil._StopAllNudgeHolds()
  if redo then
    FrameUtil.RestoreEditHistoryState(transaction.after, transaction.before)
  else
    FrameUtil.RestoreEditHistoryState(transaction.before, transaction.after)
  end
  history.replaying = nil
  from[#from] = nil
  to[#to + 1] = transaction
  ns.TestMode:RefreshEditControlButtons()
  return true
end

EditMode.ValuesEqual = ValuesEqual
EditMode.ApplyEditHistoryDelta = ApplyEditHistoryDelta
