local ns = select(2, ...)
local _G = _G
local UIParent = _G.UIParent
local CreateFrame = _G.CreateFrame
local InCombatLockdown = _G.InCombatLockdown
local type = _G.type
local tonumber = _G.tonumber
local tostring = _G.tostring
local pairs = _G.pairs
local ipairs = _G.ipairs
local next = _G.next
local wipe = _G.wipe
local math_abs = _G.math.abs
local math_min = _G.math.min
local math_max = _G.math.max
local Pixel = ns.Pixel
local Round = Pixel.Round
local LSM = ns.LSM
local FrameUtil = ns.FrameUtil
local EditMode = ns.EditMode
local MoversByKey = EditMode.MoversByKey
local MoversList = EditMode.MoversList
local GhostMoverHelpers = EditMode.GhostMoverHelpers
local GetRawOffsetsForFrame = EditMode.GetRawOffsetsForFrame
local GetOffsetsForFrame = EditMode.GetOffsetsForFrame
local MoveEntryTo = EditMode.MoveEntryTo
local GetFrameEdges = EditMode.GetFrameEdges

FrameUtil._smartSnapEnabled = true
FrameUtil._SmartSnapLinks = {}
FrameUtil._SmartSnapMasters = {}
FrameUtil._smartSnapLoaded = false
FrameUtil._smartSnapApplying = false
FrameUtil._pendingSmartSnapRelayouts = {}
FrameUtil._pendingSmartSnapRuntimeRelayouts = {}
FrameUtil._startupLayoutParticipants = {}
FrameUtil._startupLayoutParticipantOrder = {}

local SmartSnapLinks = FrameUtil._SmartSnapLinks
local SmartSnapMasters = FrameUtil._SmartSnapMasters
local PendingSmartSnapRelayouts = FrameUtil._pendingSmartSnapRelayouts
local PendingSmartSnapRuntimeRelayouts = FrameUtil._pendingSmartSnapRuntimeRelayouts
local StartupLayoutParticipants = FrameUtil._startupLayoutParticipants
local StartupLayoutParticipantOrder = FrameUtil._startupLayoutParticipantOrder
FrameUtil._smartSnapRuntimeRelayoutScheduled = false
FrameUtil._smartSnapWorldReady = false

function FrameUtil:RegisterStartupLayoutParticipant(key, prepare, complete)
  if self._smartSnapWorldReady then
    return
  end

  if not StartupLayoutParticipants[key] then
    StartupLayoutParticipantOrder[#StartupLayoutParticipantOrder + 1] = key
  end

  StartupLayoutParticipants[key] = {
    prepare = prepare,
    complete = complete,
  }
end

function FrameUtil.BeginProfileTransition()
  FrameUtil.ClearEditHistory()
  FrameUtil._profileTransitionActive = true
  FrameUtil._editModeConfigDB = nil
  FrameUtil._smartSnapDBRef = nil
  wipe(PendingSmartSnapRelayouts)
  wipe(PendingSmartSnapRuntimeRelayouts)
end

local SMART_SNAP_RELATIONS = {
  ABOVE = true,
  BELOW = true,
  LEFT = true,
  RIGHT = true,
}
local SMART_SNAP_OPPOSITE = {
  ABOVE = "BELOW",
  BELOW = "ABOVE",
  LEFT = "RIGHT",
  RIGHT = "LEFT",
}
local SMART_SNAP_ALIGNMENTS = {
  LEFT = true,
  CENTER = true,
  RIGHT = true,
  TOP = true,
  BOTTOM = true,
}
local SMART_SNAP_RELATION_ORDER = {
  "ABOVE",
  "BELOW",
  "LEFT",
  "RIGHT",
}
local SMART_SNAP_GAP_MAX = 200
local SMART_SNAP_SIDE_OFFSET_MAX = 200

local function NormalizeSmartSnapGap(value)
  return Round(math_min(
    SMART_SNAP_GAP_MAX,
    math_max(-SMART_SNAP_GAP_MAX, tonumber(value) or 0)
  ))
end

local function NormalizeSmartSnapSideOffset(value)
  return Round(math_min(
    SMART_SNAP_SIDE_OFFSET_MAX,
    math_max(-SMART_SNAP_SIDE_OFFSET_MAX, tonumber(value) or 0)
  ))
end

local CopyValue = ns.Util.CopyValue

local function GetSmartSnapDB()
  local db = FrameUtil._GetEditModeDB()
  db.smartSnap = db.smartSnap or {}
  db.smartSnap.links = db.smartSnap.links or {}
  db.smartSnap.masters = db.smartSnap.masters or {}
  db.smartSnap.widthSyncDisabled = db.smartSnap.widthSyncDisabled or {}
  return db.smartSnap
end

local function EnsureSmartSnapLoaded()
  local db = GetSmartSnapDB()
  if FrameUtil._smartSnapLoaded and FrameUtil._smartSnapDBRef == db then
    return
  end

  wipe(SmartSnapLinks)
  wipe(SmartSnapMasters)
  FrameUtil._smartSnapLoaded = true
  FrameUtil._smartSnapDBRef = db

  local persisted = db.links
  for keyA, peers in pairs(persisted) do
    if type(peers) == "table" then
      for keyB, link in pairs(peers) do
        if type(link) == "table" and SMART_SNAP_RELATIONS[link.relation] then
          SmartSnapLinks[keyA] = SmartSnapLinks[keyA] or {}
          SmartSnapLinks[keyA][keyB] = {
            relation = link.relation,
            alignment = SMART_SNAP_ALIGNMENTS[link.alignment] and link.alignment or "CENTER",
            gap = NormalizeSmartSnapGap(link.gap),
            sideOffset = NormalizeSmartSnapSideOffset(link.sideOffset),
            syncSize = link.syncSize == true,
            syncDesign = link.syncDesign == true,
          }
        end
      end
    end
  end

  for key, isMaster in pairs(db.masters) do
    if isMaster == true then
      SmartSnapMasters[key] = true
    end
  end
end

local function PersistSmartSnapLinks()
  local db = GetSmartSnapDB()
  wipe(db.links)

  for keyA, peers in pairs(SmartSnapLinks) do
    if next(peers) then
      db.links[keyA] = {}
      for keyB, link in pairs(peers) do
        db.links[keyA][keyB] = {
          relation = link.relation,
          alignment = SMART_SNAP_ALIGNMENTS[link.alignment] and link.alignment or "CENTER",
          gap = NormalizeSmartSnapGap(link.gap),
          sideOffset = NormalizeSmartSnapSideOffset(link.sideOffset),
          syncSize = link.syncSize == true,
          syncDesign = link.syncDesign == true,
        }
      end
    end
  end
end

function FrameUtil.HasSmartSnapLinks(key)
  EnsureSmartSnapLoaded()
  return SmartSnapLinks[key] ~= nil and next(SmartSnapLinks[key]) ~= nil
end

local function GetSmartSnapTopologyKeys(startKey)
  EnsureSmartSnapLoaded()

  local keys = {}
  local function AddKey(key)
    if not key or keys[key] then
      return
    end

    keys[key] = true
    local peers = SmartSnapLinks[key]
    if peers then
      for peerKey in pairs(peers) do
        AddKey(peerKey)
      end
    end
  end

  AddKey(startKey)
  return keys
end

local function PersistSmartSnapMasters()
  local db = GetSmartSnapDB()
  wipe(db.masters)

  for masterKey, isMaster in pairs(SmartSnapMasters) do
    if isMaster == true and SmartSnapLinks[masterKey] then
      db.masters[masterKey] = true
    end
  end
end

local function GetSmartSnapClusterMasterKey(startKey)
  if not startKey then
    return nil
  end

  local topology = GetSmartSnapTopologyKeys(startKey)
  local masterKey
  local duplicateMaster = false

  for memberKey in pairs(topology) do
    if SmartSnapMasters[memberKey] == true then
      if not masterKey or tostring(memberKey) < tostring(masterKey) then
        if masterKey then
          duplicateMaster = true
        end
        masterKey = memberKey
      else
        duplicateMaster = true
      end
    end
  end

  if duplicateMaster then
    for memberKey in pairs(topology) do
      if memberKey ~= masterKey then
        SmartSnapMasters[memberKey] = nil
      end
    end
    PersistSmartSnapMasters()
  end

  return masterKey
end

local function SetSmartSnapClusterMaster(startKey, masterKey)
  if not startKey or not masterKey then
    return
  end

  local topology = GetSmartSnapTopologyKeys(startKey)
  if not topology[masterKey] then
    return
  end

  for memberKey in pairs(topology) do
    SmartSnapMasters[memberKey] = nil
  end
  SmartSnapMasters[masterKey] = true

  PersistSmartSnapMasters()
end

local function ClearSmartSnapClusterMaster(startKey)
  if not startKey then
    return
  end

  for memberKey in pairs(GetSmartSnapTopologyKeys(startKey)) do
    SmartSnapMasters[memberKey] = nil
  end

  PersistSmartSnapMasters()
end

local function GetSmartSnapOptions(entry)
  local opts = entry and entry.opts
  local smartSnap = opts and opts.smartSnap
  if type(smartSnap) ~= "table" or type(smartSnap.family) ~= "string" or smartSnap.family == "" then
    return nil
  end
  return smartSnap
end

local function GetSmartSnapInsets(entry)
  local smartSnap = GetSmartSnapOptions(entry)
  if not smartSnap or type(smartSnap.getSnapInsets) ~= "function" then
    return 0, 0, 0, 0
  end

  local left, right, top, bottom = smartSnap.getSnapInsets(entry.frame, entry)
  return
    math_max(0, Round(tonumber(left) or 0)),
    math_max(0, Round(tonumber(right) or 0)),
    math_max(0, Round(tonumber(top) or 0)),
    math_max(0, Round(tonumber(bottom) or 0))
end

local function GetSmartSnapGeometry(entry)
  if not entry or not entry.frame then
    return nil
  end

  local left, right, top, bottom = GetFrameEdges(entry.frame)
  if not left then
    return nil
  end

  local insetLeft, insetRight, insetTop, insetBottom = GetSmartSnapInsets(entry)
  left = left - insetLeft
  right = right + insetRight
  top = top + insetTop
  bottom = bottom - insetBottom

  return {
    left = left,
    right = right,
    top = top,
    bottom = bottom,
    centerX = (left + right) * 0.5,
    centerY = (top + bottom) * 0.5,
    insetLeft = insetLeft,
    insetRight = insetRight,
    insetTop = insetTop,
    insetBottom = insetBottom,
  }
end

local function SmartSnapHasFamily(smartSnap, family)
  if not smartSnap or type(family) ~= "string" or family == "" then
    return false
  end

  if smartSnap.family == family then
    return true
  end

  local families = smartSnap.families
  return type(families) == "table" and families[family] == true
end

local function SmartSnapSharesSyncFamily(firstOpts, secondOpts)
  if not firstOpts or not secondOpts then
    return false
  end

  if firstOpts.family == "positionOnly" or secondOpts.family == "positionOnly" then
    return false
  end

  if SmartSnapHasFamily(secondOpts, firstOpts.family)
    or SmartSnapHasFamily(firstOpts, secondOpts.family)
  then
    return true
  end

  local families = firstOpts.families
  if type(families) == "table" then
    for family, enabled in pairs(families) do
      if enabled == true and SmartSnapHasFamily(secondOpts, family) then
        return true
      end
    end
  end

  return false
end

local function SmartSnapSupportsSize(smartSnap)
  if not smartSnap or smartSnap.syncAxis == "NONE" then
    return false
  end

  if smartSnap.syncAxis == "WIDTH" then
    return type(smartSnap.getSyncWidth) == "function"
      and type(smartSnap.applySyncWidth) == "function"
  end

  return type(smartSnap.copySizeFrom) == "function"
    or type(smartSnap.applyDimensions) == "function"
end

local function IsSmartSnapWidthSyncAllowed(entry)
  local smartSnap = GetSmartSnapOptions(entry)
  if not smartSnap or smartSnap.syncAxis ~= "WIDTH" then
    return true
  end

  local db = GetSmartSnapDB()
  return db.widthSyncDisabled[entry.key] ~= true
end

local function SmartSnapAllowsSizeSync(entry)
  local smartSnap = GetSmartSnapOptions(entry)
  if not SmartSnapSupportsSize(smartSnap) then
    return false
  end

  if smartSnap.syncAxis == "WIDTH" then
    return IsSmartSnapWidthSyncAllowed(entry)
  end

  return true
end

local function SmartSnapCanSyncSize(firstEntry, secondEntry)
  local firstOpts = GetSmartSnapOptions(firstEntry)
  local secondOpts = GetSmartSnapOptions(secondEntry)
  return SmartSnapSharesSyncFamily(firstOpts, secondOpts)
    and SmartSnapSupportsSize(firstOpts)
    and SmartSnapSupportsSize(secondOpts)
end

local function SmartSnapUsesRelationSizeSync(firstEntry, secondEntry)
  local firstOpts = GetSmartSnapOptions(firstEntry)
  local secondOpts = GetSmartSnapOptions(secondEntry)
  return SmartSnapCanSyncSize(firstEntry, secondEntry)
    and firstOpts.relationSizeSync == true
    and secondOpts.relationSizeSync == true
end

local function SmartSnapLinkSyncsSize(firstEntry, secondEntry, link)
  return SmartSnapCanSyncSize(firstEntry, secondEntry)
    and (SmartSnapUsesRelationSizeSync(firstEntry, secondEntry)
      or (link and link.syncSize == true))
end

local function SmartSnapCanSyncDesign(firstEntry, secondEntry)
  local firstOpts = GetSmartSnapOptions(firstEntry)
  local secondOpts = GetSmartSnapOptions(secondEntry)
  if not SmartSnapSharesSyncFamily(firstOpts, secondOpts) then
    return false
  end

  return (
    type(firstOpts.getDesign) == "function"
      and type(secondOpts.applyDesign) == "function"
  ) or (
    type(secondOpts.getDesign) == "function"
      and type(firstOpts.applyDesign) == "function"
  )
end

local function IsSmartSnapRuntimeEntryActive(entry)
  -- Presets filter edit interactions; saved links still drive runtime layouts.
  if not entry or not entry.frame or entry._suppressed
    or (ns.Flags.IsEditing and entry._presetHidden)
  then
    return false
  end

  local smartSnap = GetSmartSnapOptions(entry)
  if smartSnap
    and type(smartSnap.isRuntimeActive) == "function"
    and smartSnap.isRuntimeActive(entry.frame, entry.key) ~= true
  then
    return false
  end

  if GhostMoverHelpers[entry.key] then
    return entry._smartSnapRuntimeActive == true
  end

  return true
end

function FrameUtil.GetSmartSnapWidthSyncAllowed(key)
  local entry = key and MoversByKey[key]
  if not entry then
    return true
  end

  return IsSmartSnapWidthSyncAllowed(entry)
end

local function IsSmartSnapMoverVisible(entry)
  if not entry.frame then
    return false
  end
  if entry.frame:IsShown() then
    return true
  end
  return ns.Flags.IsEditing == true
    and entry.overlay
    and entry.overlay:IsShown()
end

function FrameUtil.CanMoversShareSnapGroup(first, second)
  if first.opts.snapGroup ~= second.opts.snapGroup then
    return false
  end

  local uf = ns.Modules.UnitFrames
  return not (uf and uf.HasSeparatePosition and (
    uf:HasSeparatePosition(first.key) or uf:HasSeparatePosition(second.key)
  ))
end

local function CanSmartSnap(first, second)
  if first == second or not first or not second then
    return false
  end
  if not FrameUtil.CanMoversShareSnapGroup(first, second)
    or first._suppressed
    or second._suppressed
    or first._editSessionHidden
    or second._editSessionHidden
    or (ns.Flags.IsEditing and (first._presetHidden or second._presetHidden))
  then
    return false
  end
  if not IsSmartSnapMoverVisible(first) or not IsSmartSnapMoverVisible(second) then
    return false
  end

  if not ns.Flags.IsEditing then
    local firstSnap = GetSmartSnapOptions(first)
    local secondSnap = GetSmartSnapOptions(second)
    if not firstSnap
      or not secondSnap
      or firstSnap.family ~= secondSnap.family
    then
      return false
    end
  end

  return true
end

local function SetSmartSnapLink(firstKey, secondKey, relation, alignment, syncSize, syncDesign, gap, sideOffset)
  if not firstKey or not secondKey or firstKey == secondKey or not SMART_SNAP_RELATIONS[relation] then
    return
  end

  alignment = SMART_SNAP_ALIGNMENTS[alignment] and alignment or "CENTER"
  gap = NormalizeSmartSnapGap(gap)
  sideOffset = NormalizeSmartSnapSideOffset(sideOffset)

  local firstEntry = MoversByKey[firstKey]
  local secondEntry = MoversByKey[secondKey]
  syncSize = syncSize == true and SmartSnapCanSyncSize(firstEntry, secondEntry)
  syncDesign = syncDesign == true and SmartSnapCanSyncDesign(firstEntry, secondEntry)

  SmartSnapLinks[firstKey] = SmartSnapLinks[firstKey] or {}
  SmartSnapLinks[secondKey] = SmartSnapLinks[secondKey] or {}

  SmartSnapLinks[firstKey][secondKey] = {
    relation = SMART_SNAP_OPPOSITE[relation],
    alignment = alignment,
    gap = gap,
    sideOffset = -sideOffset,
    syncSize = syncSize == true,
    syncDesign = syncDesign == true,
  }
  SmartSnapLinks[secondKey][firstKey] = {
    relation = relation,
    alignment = alignment,
    gap = gap,
    sideOffset = sideOffset,
    syncSize = syncSize == true,
    syncDesign = syncDesign == true,
  }

  PersistSmartSnapLinks()
end

function FrameUtil.SeedSmartSnapLink(firstKey, secondKey, relation, syncSize, syncDesign, alignment, gap, sideOffset)
  if not firstKey or not secondKey or firstKey == secondKey or not SMART_SNAP_RELATIONS[relation] then
    return false
  end

  EnsureSmartSnapLoaded()

  local firstEntry = MoversByKey[firstKey]
  local secondEntry = MoversByKey[secondKey]
  if not firstEntry or not secondEntry
    or not FrameUtil.CanMoversShareSnapGroup(firstEntry, secondEntry)
  then
    return false
  end

  local existing = SmartSnapLinks[firstKey] and SmartSnapLinks[firstKey][secondKey]
  if existing then
    return true
  end

  local masterKey = GetSmartSnapClusterMasterKey(secondKey) or secondKey
  alignment = SMART_SNAP_ALIGNMENTS[alignment] and alignment or "CENTER"

  local opposite = SMART_SNAP_OPPOSITE[relation]
  for peerKey, link in pairs(SmartSnapLinks[firstKey] or {}) do
    if peerKey ~= secondKey
      and link.relation == opposite
      and link.alignment == alignment
    then
      return false
    end
  end
  for peerKey, link in pairs(SmartSnapLinks[secondKey] or {}) do
    if peerKey ~= firstKey
      and link.relation == relation
      and link.alignment == alignment
    then
      return false
    end
  end

  SetSmartSnapLink(firstKey, secondKey, relation, alignment, syncSize, syncDesign, gap, sideOffset)
  SetSmartSnapClusterMaster(secondKey, masterKey)
  return true
end

local function RemoveSmartSnapLink(firstKey, secondKey)
  local firstLinks = SmartSnapLinks[firstKey]
  if firstLinks then
    firstLinks[secondKey] = nil
    if not next(firstLinks) then
      SmartSnapLinks[firstKey] = nil
    end
  end

  local secondLinks = SmartSnapLinks[secondKey]
  if secondLinks then
    secondLinks[firstKey] = nil
    if not next(secondLinks) then
      SmartSnapLinks[secondKey] = nil
    end
  end
end

function FrameUtil.ClearSmartSnapForKey(key)
  if not key then
    return
  end

  EnsureSmartSnapLoaded()
  local previousMasterKey = GetSmartSnapClusterMasterKey(key)
  ClearSmartSnapClusterMaster(key)

  local bridgeFirstKey
  local bridgeSecondKey
  local bridgeRelation
  local bridgeAlignment
  local bridgeGap
  local bridgeSideOffset
  local bridgeSyncSize
  local bridgeSyncDesign
  local peers = SmartSnapLinks[key]

  if peers then
    local peerRecords = {}
    for peerKey, link in pairs(peers) do
      peerRecords[#peerRecords + 1] = {
        key = peerKey,
        link = link,
      }
    end

    if #peerRecords == 2 then
      local first = peerRecords[1]
      local second = peerRecords[2]

      if SMART_SNAP_OPPOSITE[first.link.relation] == second.link.relation then
        bridgeFirstKey = first.key
        bridgeSecondKey = second.key
        bridgeRelation = second.link.relation
        bridgeAlignment = first.link.alignment == second.link.alignment and first.link.alignment or "CENTER"
        bridgeGap = NormalizeSmartSnapGap(first.link.gap) + NormalizeSmartSnapGap(second.link.gap)
        bridgeSideOffset = NormalizeSmartSnapSideOffset(second.link.sideOffset)
          - NormalizeSmartSnapSideOffset(first.link.sideOffset)
        bridgeSyncSize = first.link.syncSize == true and second.link.syncSize == true
        bridgeSyncDesign = first.link.syncDesign == true and second.link.syncDesign == true
      end
    end

    for _, record in ipairs(peerRecords) do
      RemoveSmartSnapLink(key, record.key)
    end
  end

  SmartSnapLinks[key] = nil

  if bridgeFirstKey and bridgeSecondKey then
    SetSmartSnapLink(
      bridgeSecondKey,
      bridgeFirstKey,
      bridgeRelation,
      bridgeAlignment,
      bridgeSyncSize,
      bridgeSyncDesign,
      bridgeGap,
      bridgeSideOffset
    )
  else
    PersistSmartSnapLinks()
  end

  if previousMasterKey
    and previousMasterKey ~= key
    and SmartSnapLinks[previousMasterKey]
  then
    SetSmartSnapClusterMaster(previousMasterKey, previousMasterKey)
  end

  if bridgeFirstKey and bridgeSecondKey then
    FrameUtil.RelayoutSmartSnapCluster(bridgeFirstKey, true)
  end
end

local function GetSmartSnapCluster(entry)
  EnsureSmartSnapLoaded()

  local cluster = {}
  if not entry or not entry.key then
    return cluster
  end

  local visited = {}
  local function AddKey(key)
    if not key or visited[key] then
      return
    end
    visited[key] = true

    local current = MoversByKey[key]
    if not IsSmartSnapRuntimeEntryActive(current) then
      return
    end

    cluster[current] = true

    local peers = SmartSnapLinks[key]
    if peers then
      for peerKey in pairs(peers) do
        AddKey(peerKey)
      end
    end
  end

  AddKey(entry.key)
  return cluster
end

local function GetSmartSnapSizeSyncCluster(entry)
  local cluster = {}
  if not entry or not entry.key then
    return cluster
  end

  local visited = {}
  local function AddKey(key)
    if not key or visited[key] then
      return
    end

    visited[key] = true
    local current = MoversByKey[key]
    if not IsSmartSnapRuntimeEntryActive(current) or not SmartSnapAllowsSizeSync(current) then
      return
    end

    cluster[current] = true

    local peers = SmartSnapLinks[key]
    if peers then
      for peerKey, link in pairs(peers) do
        local peer = MoversByKey[peerKey]
        if IsSmartSnapRuntimeEntryActive(peer)
          and SmartSnapLinkSyncsSize(current, peer, link)
        then
          AddKey(peerKey)
        end
      end
    end
  end

  AddKey(entry.key)
  return cluster
end

local function ClampSmartSnapWidthForEntry(entry, width)
  width = tonumber(width)
  if not width then
    return nil
  end

  local opts = GetSmartSnapOptions(entry)
  local minimum = opts and tonumber(opts.syncWidthMin) or nil
  local maximum = opts and tonumber(opts.syncWidthMax) or nil

  if minimum and width < minimum then
    width = minimum
  end
  if maximum and width > maximum then
    width = maximum
  end

  return Round(width)
end

local function GetSmartSnapClusterWidthBounds(entry)
  local minimum
  local maximum

  for member in pairs(GetSmartSnapSizeSyncCluster(entry)) do
    local opts = GetSmartSnapOptions(member)
    if SmartSnapSupportsSize(opts) and opts.syncAxis == "WIDTH" then
      local memberMinimum = tonumber(opts.syncWidthMin)
      local memberMaximum = tonumber(opts.syncWidthMax)

      if memberMinimum then
        minimum = minimum and math_max(minimum, memberMinimum) or memberMinimum
      end
      if memberMaximum then
        maximum = maximum and math_min(maximum, memberMaximum) or memberMaximum
      end
    end
  end

  return minimum, maximum
end

local function ClampSmartSnapClusterWidth(entry, width)
  width = tonumber(width)
  if not width then
    return nil
  end

  local minimum, maximum = GetSmartSnapClusterWidthBounds(entry)
  if minimum and width < minimum then
    width = minimum
  end
  if maximum and width > maximum then
    width = maximum
  end

  return Round(width)
end

local function CaptureSmartSnapState(entry)
  local smartSnap = GetSmartSnapOptions(entry)
  if not smartSnap then
    return nil
  end

  local sizeState
  if smartSnap.syncAxis == "WIDTH" and type(smartSnap.getSyncWidth) == "function" then
    sizeState = {
      width = Round(smartSnap.getSyncWidth(entry.frame, entry.key) or 0),
      frameWidth = entry.frame and Round(entry.frame:GetWidth() or 0) or 0,
      frameHeight = entry.frame and Round(entry.frame:GetHeight() or 0) or 0,
    }
  elseif type(smartSnap.getSizeState) == "function" then
    sizeState = smartSnap.getSizeState(entry.frame, entry.key)
  elseif entry.frame then
    sizeState = {
      width = Round(entry.frame:GetWidth() or 0),
      height = Round(entry.frame:GetHeight() or 0),
    }
  end

  local designState
  if type(smartSnap.getDesign) == "function" then
    designState = smartSnap.getDesign(entry.frame, entry.key)
  end

  return {
    size = CopyValue(sizeState),
    design = CopyValue(designState),
  }
end

local function CopySmartSnapSize(targetEntry, sourceEntry, relation, fullSize, allowCustomDefault)
  local targetOpts = GetSmartSnapOptions(targetEntry)
  local sourceOpts = GetSmartSnapOptions(sourceEntry)
  if not SmartSnapSharesSyncFamily(targetOpts, sourceOpts) then
    return
  end

  if SmartSnapUsesRelationSizeSync(targetEntry, sourceEntry) then
    fullSize = false
  end

  if targetOpts.syncAxis == "WIDTH" and sourceOpts.syncAxis == "WIDTH" then
    if not IsSmartSnapWidthSyncAllowed(targetEntry) or not IsSmartSnapWidthSyncAllowed(sourceEntry) then
      return
    end

    if (fullSize == true or allowCustomDefault == true)
      and type(targetOpts.getSyncWidth) == "function"
      and type(targetOpts.applySyncWidth) == "function"
      and type(sourceOpts.getSyncWidth) == "function"
    then
      local width = Round(sourceOpts.getSyncWidth(sourceEntry.frame, sourceEntry.key) or 0)
      width = ClampSmartSnapWidthForEntry(targetEntry, width)
      local currentWidth = Round(targetOpts.getSyncWidth(targetEntry.frame, targetEntry.key) or 0)
      if width and width > 0 and width ~= currentWidth then
        targetOpts.applySyncWidth(width, sourceEntry)
      end
    end
    return
  end

  if type(targetOpts.copySizeFrom) == "function" then
    if fullSize == true or allowCustomDefault == true then
      targetOpts.copySizeFrom(sourceEntry, relation, fullSize == true)
    end
    return
  end

  if type(targetOpts.applyDimensions) ~= "function" or not sourceEntry.frame then
    return
  end

  local width
  local height
  if fullSize == true or relation == "ABOVE" or relation == "BELOW" then
    width = Round(sourceEntry.frame:GetWidth() or 0)
  end
  if fullSize == true or relation == "LEFT" or relation == "RIGHT" then
    height = Round(sourceEntry.frame:GetHeight() or 0)
  end

  if (width and width > 0) or (height and height > 0) then
    targetOpts.applyDimensions(width, height, sourceEntry)
  end
end

function FrameUtil.SetSmartSnapWidthSyncAllowed(key, allowed)
  local entry = key and MoversByKey[key]
  local smartSnap = GetSmartSnapOptions(entry)
  if not entry or not smartSnap or smartSnap.syncAxis ~= "WIDTH" then
    return
  end

  local db = GetSmartSnapDB()
  if allowed == false then
    db.widthSyncDisabled[key] = true
  else
    db.widthSyncDisabled[key] = nil
  end

  entry._smartSnapState = CaptureSmartSnapState(entry)

  if SmartSnapLinks[key] then
    FrameUtil.RelayoutSmartSnapCluster(key, true)
  end
end

local function ApplySmartSnapDesign(targetEntry, design, sourceEntry)
  local targetOpts = GetSmartSnapOptions(targetEntry)
  local sourceOpts = GetSmartSnapOptions(sourceEntry)
  if not SmartSnapSharesSyncFamily(targetOpts, sourceOpts)
    or type(targetOpts.applyDesign) ~= "function"
    or type(design) ~= "table"
  then
    return
  end

  targetOpts.applyDesign(CopyValue(design), sourceEntry)
end

local function GetSmartSnapPosition(entry, target, relation, alignment, gap, sideOffset)
  if not entry or not target or not entry.frame or not target.frame then
    return nil
  end

  local entryGeometry = GetSmartSnapGeometry(entry)
  local targetGeometry = GetSmartSnapGeometry(target)
  local width = entry.frame:GetWidth()
  local height = entry.frame:GetHeight()
  local uiCenterX, uiCenterY = UIParent:GetCenter()
  if not entryGeometry or not targetGeometry or not width or not height or not uiCenterX or not uiCenterY then
    return nil
  end

  alignment = SMART_SNAP_ALIGNMENTS[alignment] and alignment or "CENTER"
  gap = NormalizeSmartSnapGap(gap)
  sideOffset = NormalizeSmartSnapSideOffset(sideOffset)

  local centerX = targetGeometry.centerX
    - ((entryGeometry.insetRight - entryGeometry.insetLeft) * 0.5)
  local centerY = targetGeometry.centerY
    - ((entryGeometry.insetTop - entryGeometry.insetBottom) * 0.5)

  if relation == "ABOVE" then
    centerY = targetGeometry.top + gap + entryGeometry.insetBottom + (height * 0.5)
    if alignment == "LEFT" then
      centerX = targetGeometry.left + entryGeometry.insetLeft + (width * 0.5)
    elseif alignment == "RIGHT" then
      centerX = targetGeometry.right - entryGeometry.insetRight - (width * 0.5)
    end
    centerX = centerX + sideOffset
  elseif relation == "BELOW" then
    centerY = targetGeometry.bottom - gap - entryGeometry.insetTop - (height * 0.5)
    if alignment == "LEFT" then
      centerX = targetGeometry.left + entryGeometry.insetLeft + (width * 0.5)
    elseif alignment == "RIGHT" then
      centerX = targetGeometry.right - entryGeometry.insetRight - (width * 0.5)
    end
    centerX = centerX + sideOffset
  elseif relation == "LEFT" then
    centerX = targetGeometry.left - gap - entryGeometry.insetRight - (width * 0.5)
    if alignment == "TOP" then
      centerY = targetGeometry.top - entryGeometry.insetTop - (height * 0.5)
    elseif alignment == "BOTTOM" then
      centerY = targetGeometry.bottom + entryGeometry.insetBottom + (height * 0.5)
    end
    centerY = centerY + sideOffset
  elseif relation == "RIGHT" then
    centerX = targetGeometry.right + gap + entryGeometry.insetLeft + (width * 0.5)
    if alignment == "TOP" then
      centerY = targetGeometry.top - entryGeometry.insetTop - (height * 0.5)
    elseif alignment == "BOTTOM" then
      centerY = targetGeometry.bottom + entryGeometry.insetBottom + (height * 0.5)
    end
    centerY = centerY + sideOffset
  else
    return nil
  end

  return centerX - uiCenterX, centerY - uiCenterY
end

local function PositionSmartSnapEntry(entry, target, relation, alignment, gap, sideOffset)
  local x, y = GetSmartSnapPosition(entry, target, relation, alignment, gap, sideOffset)
  if x == nil or y == nil then
    return
  end

  MoveEntryTo(entry, x, y, true)
end

local function GetStableSmartSnapRoot(startKey)
  local startEntry = MoversByKey[startKey]
  local cluster = GetSmartSnapCluster(startEntry)
  local masterKey = GetSmartSnapClusterMasterKey(startKey)

  if masterKey then
    local masterEntry = MoversByKey[masterKey]
    if masterEntry and cluster[masterEntry] and GetSmartSnapGeometry(masterEntry) then
      return masterEntry, true
    end
  end

  local bestEntry
  local bestTop
  local bestLeft

  for entry in pairs(cluster) do
    local geometry = GetSmartSnapGeometry(entry)
    if geometry then
      local left, top = geometry.left, geometry.top
      if not bestEntry
        or bestTop == nil
        or top > bestTop
        or (top == bestTop and left < bestLeft)
      then
        bestEntry = entry
        bestTop = top
        bestLeft = left
      end
    elseif not bestEntry then
      bestEntry = entry
    end
  end

  if bestEntry and not masterKey then
    SetSmartSnapClusterMaster(startKey, bestEntry.key)
    return bestEntry, true
  end

  return bestEntry, false
end

local function GetSmartSnapAlignmentOrder(relation, alignment)
  if relation == "ABOVE" or relation == "BELOW" then
    if alignment == "LEFT" then
      return 1
    elseif alignment == "RIGHT" then
      return 3
    end
    return 2
  end

  if alignment == "TOP" then
    return 1
  elseif alignment == "BOTTOM" then
    return 3
  end
  return 2
end

local function GetNextActiveSmartSnapPeers(startKey, relation)
  local results = {}

  for peerKey, link in pairs(SmartSnapLinks[startKey] or {}) do
    local entry = MoversByKey[peerKey]
    if link.relation == relation and IsSmartSnapRuntimeEntryActive(entry) then
      results[#results + 1] = {
        entry = entry,
        relation = relation,
        alignment = link.alignment,
        gap = NormalizeSmartSnapGap(link.gap),
        sideOffset = NormalizeSmartSnapSideOffset(link.sideOffset),
        syncSize = link.syncSize == true,
        syncDesign = link.syncDesign == true,
      }
    end
  end

  _G.table.sort(results, function(first, second)
    local firstOrder = GetSmartSnapAlignmentOrder(relation, first.alignment)
    local secondOrder = GetSmartSnapAlignmentOrder(relation, second.alignment)
    if firstOrder ~= secondOrder then
      return firstOrder < secondOrder
    end
    return tostring(first.entry.key) < tostring(second.entry.key)
  end)

  return results
end

local function GetSmartSnapSizeSource(startEntry)
  if IsSmartSnapRuntimeEntryActive(startEntry) and SmartSnapAllowsSizeSync(startEntry) then
    return startEntry
  end

  local bestEntry
  local bestTop
  local bestLeft

  for entry in pairs(GetSmartSnapSizeSyncCluster(startEntry)) do
    local left, _, top = GetFrameEdges(entry.frame)
    if left and top then
      if not bestEntry
        or bestTop == nil
        or top > bestTop
        or (top == bestTop and left < bestLeft)
      then
        bestEntry = entry
        bestTop = top
        bestLeft = left
      end
    elseif not bestEntry then
      bestEntry = entry
    end
  end

  return bestEntry
end

local function ApplySmartSnapSizeSync(sourceEntry)
  if not sourceEntry or not SmartSnapAllowsSizeSync(sourceEntry) then
    return {}
  end

  local affected = { [sourceEntry] = true }
  local sourceOpts = GetSmartSnapOptions(sourceEntry)

  if sourceOpts.syncAxis == "WIDTH"
    and type(sourceOpts.getSyncWidth) == "function"
    and type(sourceOpts.applySyncWidth) == "function"
  then
    local currentWidth = Round(sourceOpts.getSyncWidth(sourceEntry.frame, sourceEntry.key) or 0)
    local clampedWidth = ClampSmartSnapClusterWidth(sourceEntry, currentWidth)
    if clampedWidth and clampedWidth > 0 and clampedWidth ~= currentWidth then
      sourceOpts.applySyncWidth(clampedWidth, sourceEntry)
    end
  end

  if sourceOpts.relationSizeSync == true then
    local visited = {
      WIDTH = { [sourceEntry.key] = true },
      HEIGHT = { [sourceEntry.key] = true },
    }
    local queue = {
      { key = sourceEntry.key, axis = "WIDTH" },
      { key = sourceEntry.key, axis = "HEIGHT" },
    }
    local index = 1

    while queue[index] do
      local state = queue[index]
      index = index + 1

      local current = MoversByKey[state.key]
      local peers = SmartSnapLinks[state.key]
      if peers then
        for peerKey, link in pairs(peers) do
          local peer = MoversByKey[peerKey]
          local relationMatchesAxis = (
            state.axis == "WIDTH"
              and (link.relation == "ABOVE" or link.relation == "BELOW")
          ) or (
            state.axis == "HEIGHT"
              and (link.relation == "LEFT" or link.relation == "RIGHT")
          )

          if relationMatchesAxis
            and not visited[state.axis][peerKey]
            and SmartSnapUsesRelationSizeSync(current, peer)
          then
            visited[state.axis][peerKey] = true

            if IsSmartSnapRuntimeEntryActive(peer) and SmartSnapAllowsSizeSync(peer) then
              CopySmartSnapSize(peer, sourceEntry, link.relation, false, false)
              affected[peer] = true
            end

            queue[#queue + 1] = {
              key = peerKey,
              axis = state.axis,
            }
          end
        end
      end
    end

    return affected
  end

  local visited = { [sourceEntry.key] = true }
  local queue = { sourceEntry.key }
  local index = 1

  while queue[index] do
    local currentKey = queue[index]
    index = index + 1

    local current = MoversByKey[currentKey]
    local peers = SmartSnapLinks[currentKey]
    if peers then
      for peerKey, link in pairs(peers) do
        local peer = MoversByKey[peerKey]
        if link.syncSize == true
          and not visited[peerKey]
          and SmartSnapCanSyncSize(current, peer)
        then
          visited[peerKey] = true

          if IsSmartSnapRuntimeEntryActive(peer) and SmartSnapAllowsSizeSync(peer) then
            CopySmartSnapSize(peer, sourceEntry, link.relation, true, false)
            affected[peer] = true
          end

          queue[#queue + 1] = peerKey
        end
      end
    end
  end

  return affected
end

local function ApplySmartSnapRuntimePosition(entry)
  if type(entry.savePosition) == "function" then
    entry.savePosition(entry.frame, entry.key)
  end
end

local function BuildSmartSnapLayoutSteps(layoutRoot)
  local visited = { [layoutRoot.key] = true }
  local queue = { layoutRoot }
  local index = 1
  local layoutSteps = {}

  while queue[index] do
    local current = queue[index]
    index = index + 1

    for _, relation in ipairs(SMART_SNAP_RELATION_ORDER) do
      for _, link in ipairs(GetNextActiveSmartSnapPeers(current.key, relation)) do
        local peer = link.entry
        if peer and not visited[peer.key] then
          visited[peer.key] = true
          layoutSteps[#layoutSteps + 1] = {
            entry = peer,
            target = current,
            relation = link.relation,
            alignment = link.alignment,
            gap = link.gap,
            sideOffset = link.sideOffset,
          }
          queue[#queue + 1] = peer
        end
      end
    end
  end

  return layoutSteps
end

local function RelayoutSmartSnapCluster(startEntry, finalize, syncSize, sizeSource)
  if FrameUtil._profileTransitionActive == true or not startEntry or not startEntry.key then
    return
  end

  EnsureSmartSnapLoaded()

  if InCombatLockdown() then
    local shouldFinalize = finalize ~= false
    if shouldFinalize or PendingSmartSnapRelayouts[startEntry.key] == nil then
      PendingSmartSnapRelayouts[startEntry.key] = shouldFinalize
    end
    return
  end

  local layoutRoot, pinnedRoot = GetStableSmartSnapRoot(startEntry.key)
  if not layoutRoot then
    return
  end

  local pinnedX
  local pinnedY
  if pinnedRoot then
    pinnedX, pinnedY = GetRawOffsetsForFrame(layoutRoot.frame)
  end

  FrameUtil._smartSnapApplying = true

  local moved = syncSize == false and {} or ApplySmartSnapSizeSync(GetSmartSnapSizeSource(sizeSource or startEntry))
  if pinnedRoot then
    moved[layoutRoot] = nil
    MoveEntryTo(layoutRoot, pinnedX, pinnedY, true)
  else
    moved[layoutRoot] = true
  end

  local layoutSteps = BuildSmartSnapLayoutSteps(layoutRoot)

  for _, step in ipairs(layoutSteps) do
    moved[step.entry] = true
    PositionSmartSnapEntry(
      step.entry,
      step.target,
      step.relation,
      step.alignment,
      step.gap,
      step.sideOffset
    )
  end

  FrameUtil._smartSnapApplying = false

  if not finalize then
    for entry in pairs(moved) do
      ApplySmartSnapRuntimePosition(entry)
    end
  end

  for entry in pairs(moved) do
    entry._smartSnapState = CaptureSmartSnapState(entry)
  end
  if pinnedRoot then
    layoutRoot._smartSnapState = CaptureSmartSnapState(layoutRoot)
  end

  if finalize then
    local finalizePrimary = startEntry ~= layoutRoot and moved[startEntry] and startEntry or nil
    FrameUtil._FinalizeMovedGroup(moved, finalizePrimary)
  end
end

function FrameUtil.RelayoutSmartSnapCluster(key, finalize)
  if not key then
    return
  end

  EnsureSmartSnapLoaded()

  local entry = MoversByKey[key] or GetStableSmartSnapRoot(key)
  if entry then
    RelayoutSmartSnapCluster(entry, finalize ~= false)
  end
end

local function FlushPendingSmartSnapRelayouts(allowStartup)
  FrameUtil._smartSnapRuntimeRelayoutScheduled = false

  if InCombatLockdown() or FrameUtil._profileTransitionActive == true
    or (ns.Modules.CooldownManager and ns.PCM_IsTransitionPending() and not ns.PCMRuntime:IsDataRestricted())
  then
    return
  end

  local startup = allowStartup == true and not FrameUtil._smartSnapWorldReady
  if (not startup and not FrameUtil._smartSnapWorldReady)
    or (not next(PendingSmartSnapRelayouts) and not next(PendingSmartSnapRuntimeRelayouts))
  then
    return
  end

  local roots = {}
  for key, finalize in pairs(PendingSmartSnapRelayouts) do
    local root = GetStableSmartSnapRoot(key)
    if root then
      local current = roots[root.key]
      if not current or finalize == true then
        roots[root.key] = {
          finalize = finalize == true,
          syncSize = true,
        }
      end
    end
  end
  wipe(PendingSmartSnapRelayouts)

  for key, syncSize in pairs(PendingSmartSnapRuntimeRelayouts) do
    local root = GetStableSmartSnapRoot(key)
    if root then
      local options = roots[root.key]
      if not options then
        options = { finalize = false, syncSize = startup }
        roots[root.key] = options
      end
      if syncSize then
        options.syncSize = true
        if not options.sizeSource or key == root.key then
          options.sizeSource = MoversByKey[key]
        end
      end
    end
  end
  wipe(PendingSmartSnapRuntimeRelayouts)

  for rootKey, options in pairs(roots) do
    local root = MoversByKey[rootKey]
    if root then
      RelayoutSmartSnapCluster(root, options.finalize, options.syncSize, options.sizeSource)
    end
  end
end

local function SchedulePendingSmartSnapRelayouts()
  if FrameUtil._smartSnapRuntimeRelayoutScheduled
    or FrameUtil._profileTransitionActive == true
    or (ns.Modules.CooldownManager and ns.PCM_IsTransitionPending() and not ns.PCMRuntime:IsDataRestricted())
    or not FrameUtil._smartSnapWorldReady
    or InCombatLockdown()
  then
    return
  end

  FrameUtil._smartSnapRuntimeRelayoutScheduled = true
  _G.C_Timer.After(0, FlushPendingSmartSnapRelayouts)
end

function FrameUtil:CompleteStartupLayout()
  if self._smartSnapWorldReady then
    return true
  end

  if InCombatLockdown() then
    return false
  end

  FlushPendingSmartSnapRelayouts(true)

  for index = 1, #StartupLayoutParticipantOrder do
    local participant = StartupLayoutParticipants[StartupLayoutParticipantOrder[index]]
    if participant.prepare then
      participant.prepare()
    end
  end

  FlushPendingSmartSnapRelayouts(true)

  for index = 1, #StartupLayoutParticipantOrder do
    local participant = StartupLayoutParticipants[StartupLayoutParticipantOrder[index]]
    if participant.complete then
      participant.complete()
    end
  end

  wipe(StartupLayoutParticipants)
  wipe(StartupLayoutParticipantOrder)

  self._smartSnapWorldReady = true
  SchedulePendingSmartSnapRelayouts()
  return true
end

local function QueueSmartSnapRuntimeRelayout(key, syncSize)
  if FrameUtil._profileTransitionActive == true or not key then
    return
  end

  PendingSmartSnapRuntimeRelayouts[key] = PendingSmartSnapRuntimeRelayouts[key] or syncSize == true
  if FrameUtil._smartSnapWorldReady then
    SchedulePendingSmartSnapRelayouts()
  end
end

function FrameUtil.RefreshSmartSnapRuntimeLayout(key, syncSize)
  if not key then
    return
  end

  EnsureSmartSnapLoaded()

  if FrameUtil._smartSnapApplying or not MoversByKey[key] or not SmartSnapLinks[key] then
    return
  end

  QueueSmartSnapRuntimeRelayout(key, syncSize)
end

local function PropagateSmartSnapDesign(startEntry)
  EnsureSmartSnapLoaded()

  local sourceOpts = GetSmartSnapOptions(startEntry)
  if not sourceOpts or type(sourceOpts.getDesign) ~= "function" then
    return
  end

  local design = sourceOpts.getDesign(startEntry.frame, startEntry.key)
  if type(design) ~= "table" then
    return
  end

  local visited = { [startEntry.key] = true }
  local queue = { startEntry.key }
  local index = 1

  FrameUtil._smartSnapApplying = true

  while queue[index] do
    local currentKey = queue[index]
    index = index + 1

    local current = MoversByKey[currentKey]
    local peers = SmartSnapLinks[currentKey]
    if peers then
      for peerKey, link in pairs(peers) do
        local peer = MoversByKey[peerKey]
        if link.syncDesign == true
          and not visited[peerKey]
          and SmartSnapCanSyncDesign(current, peer)
        then
          visited[peerKey] = true

          if IsSmartSnapRuntimeEntryActive(peer) then
            ApplySmartSnapDesign(peer, design, startEntry)
          end

          queue[#queue + 1] = peerKey
        end
      end
    end
  end

  FrameUtil._smartSnapApplying = false

  for key in pairs(visited) do
    local entry = MoversByKey[key]
    if entry then
      entry._smartSnapState = CaptureSmartSnapState(entry)
    end
  end
end

function FrameUtil.RefreshSmartSnapState(key)
  local entry = MoversByKey[key]
  if not entry or not GetSmartSnapOptions(entry) then
    return
  end

  local nextState = CaptureSmartSnapState(entry)
  local previousState = entry._smartSnapState
  entry._smartSnapState = nextState

  if FrameUtil._profileTransitionActive == true
    or FrameUtil._smartSnapApplying
    or not previousState
    or not SmartSnapLinks[key]
  then
    return
  end

  if not EditMode.ValuesEqual(previousState.size, nextState.size) then
    RelayoutSmartSnapCluster(entry, true)
  end

  if not EditMode.ValuesEqual(previousState.design, nextState.design) then
    PropagateSmartSnapDesign(entry)
  end
end

local function GetSmartSnapCompatibility(option)
  if option == "syncSize" then
    return SmartSnapCanSyncSize
  elseif option == "syncDesign" then
    return SmartSnapCanSyncDesign
  end
  return nil
end

local function GetSmartSnapCompatibleCluster(entry, compatibility)
  local cluster = {}
  if not entry or not entry.key or type(compatibility) ~= "function" then
    return cluster
  end

  local visited = {}
  local function AddKey(key)
    if not key or visited[key] then
      return
    end

    visited[key] = true
    local current = MoversByKey[key]
    if not current then
      return
    end

    cluster[current] = true

    for peerKey in pairs(SmartSnapLinks[key] or {}) do
      local peer = MoversByKey[peerKey]
      if peer and compatibility(current, peer) then
        AddKey(peerKey)
      end
    end
  end

  AddKey(entry.key)
  return cluster
end

local function GetSmartSnapGroupOption(entry, option)
  EnsureSmartSnapLoaded()

  local compatibility = GetSmartSnapCompatibility(option)
  if not entry or not entry.key or not compatibility then
    return false
  end

  local cluster = GetSmartSnapCompatibleCluster(entry, compatibility)
  local found = false

  for member in pairs(cluster) do
    local peers = SmartSnapLinks[member.key]
    if peers then
      for peerKey, link in pairs(peers) do
        local peer = MoversByKey[peerKey]
        if peer and cluster[peer] and compatibility(member, peer) then
          found = true
          if link[option] ~= true then
            return false
          end
        end
      end
    end
  end

  return found
end

local function SmartSnapGroupSupportsSize(entry)
  if not SmartSnapSupportsSize(GetSmartSnapOptions(entry)) then
    return false
  end

  local cluster = GetSmartSnapCompatibleCluster(entry, SmartSnapCanSyncSize)
  for member in pairs(cluster) do
    if member ~= entry then
      return true
    end
  end
  return false
end

local function SmartSnapGroupUsesWidthSync(entry)
  local cluster = GetSmartSnapCompatibleCluster(entry, SmartSnapCanSyncSize)
  local count = 0

  for member in pairs(cluster) do
    local opts = GetSmartSnapOptions(member)
    if SmartSnapSupportsSize(opts) then
      if opts.syncAxis ~= "WIDTH" then
        return false
      end
      count = count + 1
    end
  end

  return count > 1
end

local function SmartSnapGroupSupportsDesign(entry)
  local sourceOpts = GetSmartSnapOptions(entry)
  if not sourceOpts or type(sourceOpts.getDesign) ~= "function" then
    return false
  end

  local cluster = GetSmartSnapCompatibleCluster(entry, SmartSnapCanSyncDesign)
  for member in pairs(cluster) do
    if member ~= entry then
      local opts = GetSmartSnapOptions(member)
      if SmartSnapSharesSyncFamily(sourceOpts, opts)
        and type(opts.applyDesign) == "function"
      then
        return true
      end
    end
  end

  return false
end

local function SetSmartSnapOptionForCluster(entry, option, value)
  local compatibility = GetSmartSnapCompatibility(option)
  if not compatibility then
    return
  end

  local cluster = GetSmartSnapCompatibleCluster(entry, compatibility)
  for member in pairs(cluster) do
    local peers = SmartSnapLinks[member.key]
    if peers then
      for peerKey, link in pairs(peers) do
        local peer = MoversByKey[peerKey]
        if peer and cluster[peer] and compatibility(member, peer) then
          link[option] = value == true
        end
      end
    end
  end
end

function FrameUtil.SetSmartSnapGroupOptions(key, syncSize, syncDesign)
  if syncSize == nil and syncDesign == nil then
    return
  end

  local entry = MoversByKey[key]
  if not entry then
    return
  end

  EnsureSmartSnapLoaded()

  if syncSize ~= nil then
    SetSmartSnapOptionForCluster(entry, "syncSize", syncSize)
  end
  if syncDesign ~= nil then
    SetSmartSnapOptionForCluster(entry, "syncDesign", syncDesign)
  end
  PersistSmartSnapLinks()

  if syncSize == true then
    RelayoutSmartSnapCluster(entry, true)
  end
  if syncDesign == true then
    PropagateSmartSnapDesign(entry)
  end
end

function FrameUtil.GetSmartSnapLinkGap(firstKey, secondKey)
  EnsureSmartSnapLoaded()

  local link = firstKey
    and secondKey
    and SmartSnapLinks[firstKey]
    and SmartSnapLinks[firstKey][secondKey]
  return link and NormalizeSmartSnapGap(link.gap) or 0
end

function FrameUtil.SetSmartSnapLinkGap(firstKey, secondKey, gap, finalize)
  EnsureSmartSnapLoaded()

  local firstLink = firstKey
    and secondKey
    and SmartSnapLinks[firstKey]
    and SmartSnapLinks[firstKey][secondKey]
  local secondLink = firstKey
    and secondKey
    and SmartSnapLinks[secondKey]
    and SmartSnapLinks[secondKey][firstKey]
  if not firstLink or not secondLink then
    return
  end

  gap = NormalizeSmartSnapGap(gap)
  local changed = firstLink.gap ~= gap or secondLink.gap ~= gap
  local shouldFinalize = finalize ~= false

  if changed then
    firstLink.gap = gap
    secondLink.gap = gap
  end

  if shouldFinalize then
    PersistSmartSnapLinks()
  end

  local firstEntry = MoversByKey[firstKey]
  local secondEntry = MoversByKey[secondKey]
  if firstEntry and secondEntry and (changed or shouldFinalize) then
    RelayoutSmartSnapCluster(firstEntry, shouldFinalize, shouldFinalize)
  end
end

function FrameUtil.GetSmartSnapLinkSideOffset(firstKey, secondKey)
  EnsureSmartSnapLoaded()

  local link = firstKey
    and secondKey
    and SmartSnapLinks[secondKey]
    and SmartSnapLinks[secondKey][firstKey]
  return link and NormalizeSmartSnapSideOffset(link.sideOffset) or 0
end

function FrameUtil.SetSmartSnapLinkSideOffset(firstKey, secondKey, sideOffset, finalize)
  EnsureSmartSnapLoaded()

  local firstLink = firstKey
    and secondKey
    and SmartSnapLinks[firstKey]
    and SmartSnapLinks[firstKey][secondKey]
  local secondLink = firstKey
    and secondKey
    and SmartSnapLinks[secondKey]
    and SmartSnapLinks[secondKey][firstKey]
  if not firstLink or not secondLink then
    return
  end

  sideOffset = NormalizeSmartSnapSideOffset(sideOffset)
  local changed = firstLink.sideOffset ~= -sideOffset or secondLink.sideOffset ~= sideOffset
  local shouldFinalize = finalize ~= false

  if changed then
    firstLink.sideOffset = -sideOffset
    secondLink.sideOffset = sideOffset
  end

  if shouldFinalize then
    PersistSmartSnapLinks()
  end

  local firstEntry = MoversByKey[firstKey]
  local secondEntry = MoversByKey[secondKey]
  if firstEntry and secondEntry and (changed or shouldFinalize) then
    RelayoutSmartSnapCluster(firstEntry, shouldFinalize, shouldFinalize)
  end
end

local function EnsureSmartSnapHighlight()
  if FrameUtil._smartSnapHighlight then
    return FrameUtil._smartSnapHighlight
  end

  local highlight = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
  highlight:SetFrameStrata("TOOLTIP")
  highlight:SetFrameLevel(1300)
  highlight:EnableMouse(false)
  highlight:Hide()

  ns.Theme.SetSquareBackdrop(highlight, {
    bg = { 0.10, 0.55, 1.00, 0.12 },
    border = { 0.20, 0.72, 1.00, 1.00 },
  }, math_max(2, ns.Theme.GetEdgeSize()))

  FrameUtil._smartSnapHighlight = highlight
  return highlight
end

local function EnsureSmartSnapPreview()
  if FrameUtil._smartSnapPreview then
    return FrameUtil._smartSnapPreview
  end

  local preview = CreateFrame("Frame", nil, UIParent)
  preview:SetFrameStrata("TOOLTIP")
  preview:SetFrameLevel(1299)
  preview:EnableMouse(false)
  preview:Hide()

  local fill = preview:CreateTexture(nil, "BACKGROUND")
  fill:SetAllPoints(preview)
  fill:SetTexture(LSM:Fetch("statusbar", "PUI Thin Stripes", true) or "Interface\\Buttons\\WHITE8x8")
  fill:SetVertexColor(0.20, 0.72, 1.00, 0.18)
  fill:SetHorizTile(true)
  fill:SetVertTile(true)
  preview.fill = fill

  preview.dashes = {}
  for index = 1, 20 do
    local dash = preview:CreateTexture(nil, "OVERLAY")
    dash:SetColorTexture(0.20, 0.72, 1.00, 0.92)
    preview.dashes[index] = dash
  end

  FrameUtil._smartSnapPreview = preview
  return preview
end

local function LayoutSmartSnapPreview(preview, width, height)
  width = math_max(1, Round(width or 0))
  height = math_max(1, Round(height or 0))
  preview:SetSize(width, height)

  local inset = 2
  local borderThickness = 4
  local horizontalSegments = 6
  local verticalSegments = 4
  local horizontalGap = 4
  local verticalGap = 4
  local usableWidth = math_max(0, width - (inset * 2))
  local usableHeight = math_max(0, height - (inset * 2))
  local horizontalLength = math_max(
    8,
    Round((usableWidth - ((horizontalSegments - 1) * horizontalGap)) / horizontalSegments)
  )
  local verticalLength = math_max(
    8,
    Round((usableHeight - ((verticalSegments - 1) * verticalGap)) / verticalSegments)
  )

  for _, dash in ipairs(preview.dashes) do
    dash:Hide()
    dash:ClearAllPoints()
  end

  local dashIndex = 1

  for index = 1, horizontalSegments do
    local x = inset + ((index - 1) * (horizontalLength + horizontalGap))

    local topDash = preview.dashes[dashIndex]
    topDash:SetSize(horizontalLength, borderThickness)
    topDash:SetPoint("TOPLEFT", preview, "TOPLEFT", x, -inset)
    topDash:Show()
    dashIndex = dashIndex + 1

    local bottomDash = preview.dashes[dashIndex]
    bottomDash:SetSize(horizontalLength, borderThickness)
    bottomDash:SetPoint("BOTTOMLEFT", preview, "BOTTOMLEFT", x, inset)
    bottomDash:Show()
    dashIndex = dashIndex + 1
  end

  for index = 1, verticalSegments do
    local y = inset + ((index - 1) * (verticalLength + verticalGap))

    local leftDash = preview.dashes[dashIndex]
    leftDash:SetSize(borderThickness, verticalLength)
    leftDash:SetPoint("BOTTOMLEFT", preview, "BOTTOMLEFT", inset, y)
    leftDash:Show()
    dashIndex = dashIndex + 1

    local rightDash = preview.dashes[dashIndex]
    rightDash:SetSize(borderThickness, verticalLength)
    rightDash:SetPoint("BOTTOMRIGHT", preview, "BOTTOMRIGHT", -inset, y)
    rightDash:Show()
    dashIndex = dashIndex + 1
  end
end

local function ClearSmartSnapCandidate(entry)
  if entry then
    entry._smartSnapCandidate = nil
  end
  if FrameUtil._smartSnapHighlight then
    FrameUtil._smartSnapHighlight:Hide()
  end
  if FrameUtil._smartSnapPreview then
    FrameUtil._smartSnapPreview:Hide()
  end
end

local function GetNearestSmartSnapAlignment(entry, target, relation)
  local frameGeometry = GetSmartSnapGeometry(entry)
  local targetGeometry = GetSmartSnapGeometry(target)
  if not frameGeometry or not targetGeometry then
    return "CENTER"
  end

  local fl, fr, ft, fb = frameGeometry.left, frameGeometry.right, frameGeometry.top, frameGeometry.bottom
  local tl, tr, tt, tb = targetGeometry.left, targetGeometry.right, targetGeometry.top, targetGeometry.bottom

  if relation == "ABOVE" or relation == "BELOW" then
    local leftDistance = math_abs(fl - tl)
    local centerDistance = math_abs(((fl + fr) * 0.5) - ((tl + tr) * 0.5))
    local rightDistance = math_abs(fr - tr)

    if leftDistance <= centerDistance and leftDistance <= rightDistance then
      return "LEFT"
    elseif rightDistance <= centerDistance then
      return "RIGHT"
    end

    return "CENTER"
  end

  local topDistance = math_abs(ft - tt)
  local centerDistance = math_abs(((ft + fb) * 0.5) - ((tt + tb) * 0.5))
  local bottomDistance = math_abs(fb - tb)

  if topDistance <= centerDistance and topDistance <= bottomDistance then
    return "TOP"
  elseif bottomDistance <= centerDistance then
    return "BOTTOM"
  end

  return "CENTER"
end

local function FindSmartSnapCandidate(entry, ignoreEntries)
  if not FrameUtil._smartSnapEnabled or not entry then
    return nil
  end

  local frameGeometry = GetSmartSnapGeometry(entry)
  if not frameGeometry then
    return nil
  end

  local fl, fr, ft, fb = frameGeometry.left, frameGeometry.right, frameGeometry.top, frameGeometry.bottom

  local tolerance = FrameUtil._snapTolerance or 8
  local best
  local bestDistance

  local function Consider(other, relation, distance)
    local absoluteDistance = math_abs(distance)
    if absoluteDistance <= tolerance and (not bestDistance or absoluteDistance < bestDistance) then
      best = {
        target = other,
        relation = relation,
        alignment = GetNearestSmartSnapAlignment(entry, other, relation),
      }
      bestDistance = absoluteDistance
    end
  end

  for _, other in ipairs(MoversList) do
    if not (ignoreEntries and ignoreEntries[other]) and CanSmartSnap(entry, other) then
      local otherGeometry = GetSmartSnapGeometry(other)
      if otherGeometry then
        local ol, orr = otherGeometry.left, otherGeometry.right
        local ot, ob = otherGeometry.top, otherGeometry.bottom
        local verticalOverlap = math_min(ft, ot) - math_max(fb, ob)
        local horizontalOverlap = math_min(fr, orr) - math_max(fl, ol)

        if verticalOverlap > 0 then
          Consider(other, "LEFT", ol - fr)
          Consider(other, "RIGHT", orr - fl)
        end
        if horizontalOverlap > 0 then
          Consider(other, "ABOVE", ot - fb)
          Consider(other, "BELOW", ob - ft)
        end
      end
    end
  end

  return best
end

function FrameUtil.UpdateSmartSnapCandidate(entry, ignoreEntries)
  ClearSmartSnapCandidate(entry)

  local candidate = FindSmartSnapCandidate(entry, ignoreEntries)
  if not candidate then
    return false
  end

  entry._smartSnapCandidate = candidate
  local highlight = EnsureSmartSnapHighlight()
  local left, right, top, bottom = GetSmartSnapInsets(candidate.target)
  highlight:ClearAllPoints()
  highlight:SetPoint("TOPLEFT", candidate.target.frame, "TOPLEFT", -left - 3, top + 3)
  highlight:SetPoint("BOTTOMRIGHT", candidate.target.frame, "BOTTOMRIGHT", right + 3, -bottom - 3)
  highlight:Show()

  local previewX, previewY = GetSmartSnapPosition(
    entry,
    candidate.target,
    candidate.relation,
    candidate.alignment,
    0,
    0
  )
  if previewX ~= nil and previewY ~= nil then
    local preview = EnsureSmartSnapPreview()
    LayoutSmartSnapPreview(preview, entry.frame:GetWidth(), entry.frame:GetHeight())
    preview:ClearAllPoints()
    preview:SetPoint("CENTER", UIParent, "CENTER", previewX, previewY)
    preview:Show()
  end

  return true
end

function FrameUtil.CommitSmartSnapCandidate(entry)
  local candidate = entry and entry._smartSnapCandidate
  ClearSmartSnapCandidate(entry)
  if not candidate or not CanSmartSnap(entry, candidate.target) then
    return false
  end

  local target = candidate.target
  local smartSnap = GetSmartSnapOptions(entry)
  local targetSmartSnap = GetSmartSnapOptions(target)
  local targetHasLinks = SmartSnapLinks[target.key] ~= nil
  local canSyncSize = SmartSnapCanSyncSize(entry, target)
  local canSyncDesign = SmartSnapCanSyncDesign(entry, target)
  local syncSize = canSyncSize and (
    targetHasLinks
      and GetSmartSnapGroupOption(target, "syncSize")
      or ((smartSnap and smartSnap.defaultSyncSize == true)
        or (targetSmartSnap and targetSmartSnap.defaultSyncSize == true))
  ) or false
  local syncDesign = canSyncDesign
    and targetHasLinks
    and GetSmartSnapGroupOption(target, "syncDesign")
    or false

  local occupiedPeerKey
  local occupiedLink
  local targetPeers = SmartSnapLinks[target.key]
  if targetPeers then
    for peerKey, link in pairs(targetPeers) do
      if link.relation == candidate.relation
        and link.alignment == candidate.alignment
      then
        occupiedPeerKey = peerKey
        occupiedLink = link
        break
      end
    end
  end

  if occupiedPeerKey then
    RemoveSmartSnapLink(target.key, occupiedPeerKey)
  end

  SetSmartSnapLink(entry.key, target.key, candidate.relation, candidate.alignment, syncSize, syncDesign)

  if occupiedPeerKey and occupiedLink then
    SetSmartSnapLink(
      occupiedPeerKey,
      entry.key,
      candidate.relation,
      occupiedLink.alignment or "CENTER",
      occupiedLink.syncSize == true,
      occupiedLink.syncDesign == true,
      occupiedLink.gap,
      occupiedLink.sideOffset
    )
  end

  SetSmartSnapClusterMaster(target.key, target.key)

  FrameUtil._smartSnapApplying = true
  CopySmartSnapSize(entry, target, candidate.relation, syncSize, true)
  FrameUtil._smartSnapApplying = false

  RelayoutSmartSnapCluster(target, true)
  return true
end

function FrameUtil.GetMoverEntry(key)
  return key and MoversByKey[key] or nil
end

function FrameUtil.GetMoverKeyForAnchor(anchor)
  if not anchor then
    return nil
  end

  for _, entry in ipairs(MoversList) do
    if entry.frame == anchor
      or entry.overlay == anchor
      or entry.chrome == anchor
    then
      return entry.key
    end
  end

  return nil
end

function FrameUtil.BeginExternalSmartSnapDrag(key, breakSnap)
  local entry = key and MoversByKey[key]
  if not entry or InCombatLockdown() or not IsSmartSnapRuntimeEntryActive(entry) then
    return nil
  end

  local history = FrameUtil.BeginEditHistory("Move " .. entry.label)
  EnsureSmartSnapLoaded()
  local snapBefore = CopyValue(GetSmartSnapDB())

  local suppressSnap = breakSnap == true
  if suppressSnap then
    FrameUtil.ClearSmartSnapForKey(key)
  end

  local group = GetSmartSnapCluster(entry)
  group[entry] = true

  local start = {}
  for member in pairs(group) do
    if member.frame then
      local x, y = GetOffsetsForFrame(member.frame)
      start[member] = { x = x, y = y }
    end
  end

  return {
    key = key,
    entry = entry,
    group = group,
    start = start,
    suppressSnap = suppressSnap,
    history = history,
    snapBefore = snapBefore,
  }
end

function FrameUtil.UpdateExternalSmartSnapDrag(state, deltaX, deltaY)
  if not state or not state.entry then
    return
  end

  deltaX = tonumber(deltaX) or 0
  deltaY = tonumber(deltaY) or 0

  for member, point in pairs(state.start or {}) do
    if member.frame then
      MoveEntryTo(member, point.x + deltaX, point.y + deltaY, true)
    end
  end

  if state.suppressSnap then
    ClearSmartSnapCandidate(state.entry)
  else
    FrameUtil.UpdateSmartSnapCandidate(state.entry, state.group)
  end
end

function FrameUtil.FinishExternalSmartSnapDrag(state)
  if not state or not state.entry or InCombatLockdown() then
    return false
  end

  local committed = false
  if state.suppressSnap then
    ClearSmartSnapCandidate(state.entry)
  else
    committed = FrameUtil.CommitSmartSnapCandidate(state.entry)
  end

  if not committed then
    FrameUtil._FinalizeMovedGroup(state.group or { [state.entry] = true }, state.entry)
  end

  FrameUtil.CommitEditHistory(state.history)
  return committed
end

function FrameUtil.CancelExternalSmartSnapDrag(state)
  if not state or not state.entry then
    return false
  end

  ClearSmartSnapCandidate(state.entry)

  if InCombatLockdown() then
    return false
  end

  local history = FrameUtil._editHistory
  if state.history and state.history == history.pending then
    local changed = FrameUtil.CaptureEditHistoryState(state.history.before)
    history.pending = nil
    history.replaying = true
    FrameUtil.RestoreEditHistoryState(state.history.before, changed)
    history.replaying = nil
    ns.TestMode:RefreshEditControlButtons()
    return true
  end

  local snap = GetSmartSnapDB()
  EditMode.ApplyEditHistoryDelta(snap, state.snapBefore, CopyValue(snap))
  FrameUtil._smartSnapLoaded = false
  EnsureSmartSnapLoaded()

  for member, point in pairs(state.start or {}) do
    if member.frame then
      MoveEntryTo(member, point.x, point.y, true)
    end
  end

  return true
end

local SmartSnapQuickSettingsExpanded = {}

function FrameUtil.AugmentSmartSnapQuickSettings(entry, spec)
  EnsureSmartSnapLoaded()
  if not entry then
    return spec
  end

  local smartSnap = GetSmartSnapOptions(entry)
  local hasLinks = SmartSnapLinks[entry.key] ~= nil
  local supportsLocalWidthSync = SmartSnapSupportsSize(smartSnap)
    and smartSnap.syncAxis == "WIDTH"

  if not hasLinks and not supportsLocalWidthSync then
    return spec
  end

  spec = type(spec) == "table" and spec or {
    ownerKey = entry.key,
    title = entry.label,
    description = "Mover settings.",
    controls = {},
  }
  spec.controls = spec.controls or {}

  local supportsSize = hasLinks and SmartSnapGroupSupportsSize(entry)
  local supportsDesign = hasLinks and SmartSnapGroupSupportsDesign(entry)
  local widthSync = supportsSize and SmartSnapGroupUsesWidthSync(entry)
  local designLabel = smartSnap and smartSnap.syncDesignLabel or "Sync visuals"

  local expanded = SmartSnapQuickSettingsExpanded[entry.key] == true
  spec.controls[#spec.controls + 1] = {
    type = "button",
    label = expanded and "Smart Snap  [-]" or "Smart Snap  [+]",
    action = function()
      SmartSnapQuickSettingsExpanded[entry.key] = not expanded
      local panel = ns.EditModeQuickSettings.panel
      if panel and panel:IsShown() then
        ns.EditModeQuickSettings:Refresh(panel.ownerKey, panel.anchor, function()
          return FrameUtil.GetMoverQuickSettingsSpec(entry, entry.frame)
        end)
      end
    end,
  }
  if not expanded then
    return spec
  end

  if hasLinks then
    spec.controls[#spec.controls + 1] = {
      type = "description",
      text = "Snapped frames move together. Gap moves them toward or away from the snapped edge; side offset moves them along it. Shift-click detaches; Shift-drag detaches and disables snapping for that drag.",
    }

    local linkedMovers = {}
    for peerKey in pairs(SmartSnapLinks[entry.key]) do
      local peer = MoversByKey[peerKey]
      if peer then
        linkedMovers[#linkedMovers + 1] = {
          key = peerKey,
          label = peer.label or peerKey,
        }
      end
    end
    _G.table.sort(linkedMovers, function(first, second)
      return tostring(first.label) < tostring(second.label)
    end)

    for _, linkedMover in ipairs(linkedMovers) do
      local peerKey = linkedMover.key
      spec.controls[#spec.controls + 1] = {
        type = "slider",
        label = "Gap to " .. linkedMover.label,
        min = -SMART_SNAP_GAP_MAX,
        max = SMART_SNAP_GAP_MAX,
        step = 1,
        commitOnRelease = true,
        get = function()
          return FrameUtil.GetSmartSnapLinkGap(entry.key, peerKey)
        end,
        liveSet = function(value)
          FrameUtil.SetSmartSnapLinkGap(entry.key, peerKey, value, false)
        end,
        set = function(value)
          FrameUtil.SetSmartSnapLinkGap(entry.key, peerKey, value, true)
        end,
      }

      spec.controls[#spec.controls + 1] = {
        type = "slider",
        label = "Side offset from " .. linkedMover.label,
        min = -SMART_SNAP_SIDE_OFFSET_MAX,
        max = SMART_SNAP_SIDE_OFFSET_MAX,
        step = 1,
        commitOnRelease = true,
        get = function()
          return FrameUtil.GetSmartSnapLinkSideOffset(entry.key, peerKey)
        end,
        liveSet = function(value)
          FrameUtil.SetSmartSnapLinkSideOffset(entry.key, peerKey, value, false)
        end,
        set = function(value)
          FrameUtil.SetSmartSnapLinkSideOffset(entry.key, peerKey, value, true)
        end,
      }
    end
  end

  if supportsLocalWidthSync then
    spec.controls[#spec.controls + 1] = {
      type = "toggle",
      label = "Allow width sync",
      get = function()
        return FrameUtil.GetSmartSnapWidthSyncAllowed(entry.key)
      end,
      set = function(value)
        FrameUtil.SetSmartSnapWidthSyncAllowed(entry.key, value)
      end,
    }
  end

  if supportsSize and smartSnap.relationSizeSync ~= true then
    spec.controls[#spec.controls + 1] = {
      type = "toggle",
      label = widthSync and "Sync width" or "Sync size",
      get = function()
        return GetSmartSnapGroupOption(entry, "syncSize")
      end,
      set = function(value)
        FrameUtil.SetSmartSnapGroupOptions(entry.key, value, nil)
      end,
    }
  end

  if supportsDesign then
    spec.controls[#spec.controls + 1] = {
      type = "toggle",
      label = designLabel,
      get = function()
        return GetSmartSnapGroupOption(entry, "syncDesign")
      end,
      set = function(value)
        FrameUtil.SetSmartSnapGroupOptions(entry.key, nil, value)
      end,
    }
  end

  if hasLinks then
    spec.controls[#spec.controls + 1] = {
      type = "button",
      label = "Detach",
      action = function()
        FrameUtil.ClearSmartSnapForKey(entry.key)
        ns.EditModeQuickSettings:Hide()
      end,
    }
  end

  return spec
end

function FrameUtil.SetSmartSnapEnabled(enabled)
  FrameUtil._smartSnapEnabled = enabled == true
  FrameUtil._GetEditModeDB().smartSnapEnabled = FrameUtil._smartSnapEnabled
end

local P = ns.Pleebug:DropIn({}, { name = "EditMode" })
RelayoutSmartSnapCluster = P:Def("RelayoutSmartSnapCluster", RelayoutSmartSnapCluster)
FlushPendingSmartSnapRelayouts = P:Def("FlushPendingSmartSnapRelayouts", FlushPendingSmartSnapRelayouts)
ApplySmartSnapSizeSync = P:Def("ApplySmartSnapSizeSync", ApplySmartSnapSizeSync)
FindSmartSnapCandidate = P:Def("FindSmartSnapCandidate", FindSmartSnapCandidate)
FrameUtil.BeginProfileTransition = P:Def("FrameUtil.BeginProfileTransition", FrameUtil.BeginProfileTransition)
FrameUtil.CompleteStartupLayout = P:Def("FrameUtil.CompleteStartupLayout", FrameUtil.CompleteStartupLayout)
FrameUtil.RefreshSmartSnapRuntimeLayout = P:Def("FrameUtil.RefreshSmartSnapRuntimeLayout", FrameUtil.RefreshSmartSnapRuntimeLayout)
FrameUtil.RefreshSmartSnapState = P:Def("FrameUtil.RefreshSmartSnapState", FrameUtil.RefreshSmartSnapState)
FrameUtil.UpdateSmartSnapCandidate = P:Def("FrameUtil.UpdateSmartSnapCandidate", FrameUtil.UpdateSmartSnapCandidate)
FrameUtil.CommitSmartSnapCandidate = P:Def("FrameUtil.CommitSmartSnapCandidate", FrameUtil.CommitSmartSnapCandidate)

EditMode.SmartSnapLinks = SmartSnapLinks
EditMode.PendingSmartSnapRelayouts = PendingSmartSnapRelayouts
EditMode.PendingSmartSnapRuntimeRelayouts = PendingSmartSnapRuntimeRelayouts
EditMode.GetSmartSnapDB = GetSmartSnapDB
EditMode.EnsureSmartSnapLoaded = EnsureSmartSnapLoaded
EditMode.GetSmartSnapOptions = GetSmartSnapOptions
EditMode.IsSmartSnapRuntimeEntryActive = IsSmartSnapRuntimeEntryActive
EditMode.GetSmartSnapCluster = GetSmartSnapCluster
EditMode.CaptureSmartSnapState = CaptureSmartSnapState
EditMode.GetStableSmartSnapRoot = GetStableSmartSnapRoot
EditMode.RelayoutSmartSnapCluster = RelayoutSmartSnapCluster
EditMode.SchedulePendingSmartSnapRelayouts = SchedulePendingSmartSnapRelayouts
EditMode.QueueSmartSnapRuntimeRelayout = QueueSmartSnapRuntimeRelayout
EditMode.ClearSmartSnapCandidate = ClearSmartSnapCandidate
EditMode.SmartSnapQuickSettingsExpanded = SmartSnapQuickSettingsExpanded
