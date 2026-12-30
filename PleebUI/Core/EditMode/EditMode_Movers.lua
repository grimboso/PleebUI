local ns = select(2, ...)
local EditMode = {}
ns.EditMode = EditMode

local Addon = ns.Addon

local _G = _G
local UIParent = _G.UIParent
local CreateFrame = _G.CreateFrame
local InCombatLockdown = _G.InCombatLockdown
local type = _G.type
local tonumber = _G.tonumber
local tostring = _G.tostring
local pairs = _G.pairs
local ipairs = _G.ipairs
local wipe = _G.wipe

local Pixel = ns.Pixel
local Round = Pixel.Round

ns.FrameUtil = {}
local FrameUtil = ns.FrameUtil

local MoversByKey = {}
local MoversByFrame = _G.setmetatable({}, { __mode = "k" })
local MoversList = {}
local MoverLayerOrder = {}
local moverLayeringPending
local GhostFrameState = _G.setmetatable({}, { __mode = "k" })
local GhostMoverHelpers = {}

FrameUtil._dimAlpha = 0.7
FrameUtil._disableDimming = false

function FrameUtil._GetEditModeDB()
  Addon.db.profile.EditMode = Addon.db.profile.EditMode or {}
  return Addon.db.profile.EditMode
end

local VISIBILITY_SET_NAMES = { "Custom", "Solo", "Party", "Raid" }
local moverVisibilityDB

function FrameUtil.GetMoverVisibilityConfig()
  local db = FrameUtil._GetEditModeDB()
  if moverVisibilityDB == db.moverVisibility and moverVisibilityDB then
    return moverVisibilityDB
  end
  db.moverVisibility = db.moverVisibility or {}
  local config = db.moverVisibility
  config.sets = config.sets or {}
  config.expanded = config.expanded or {}

  for _, name in ipairs(VISIBILITY_SET_NAMES) do
    local set = config.sets[name]
    if not set then
      set = {}
      config.sets[name] = set
    end
    set.modules = set.modules or {}
    set.groups = set.groups or {}
    set.movers = set.movers or {}
  end

  if not config.sets[config.selectedSet] then
    config.selectedSet = "Custom"
  end

  moverVisibilityDB = config
  return config
end

function FrameUtil.GetMoverVisibilitySetNames()
  return VISIBILITY_SET_NAMES
end

function FrameUtil.GetRegisteredMoverEntries()
  local entries = {}
  for _, entry in ipairs(MoversList) do
    entries[#entries + 1] = entry
  end
  return entries
end

function FrameUtil.GetMoverVisibilityChoice(entry, setName)
  local config = FrameUtil.GetMoverVisibilityConfig()
  local set = config.sets[setName or config.selectedSet]
  local selected = set.movers[entry.key]
  if selected ~= nil then
    return selected == true
  end

  local defaults = entry.opts.defaultVisibility
  return not (defaults and defaults[setName or config.selectedSet] == false)
end

function FrameUtil.IsMoverAvailable(entry)
  local available = entry.opts.isAvailable
  return type(available) ~= "function" or available(entry.frame, entry.key) ~= false
end

function FrameUtil.IsMoverPreviewVisible(key)
  if not ns.Flags.IsEditing then
    return true
  end

  local entry = MoversByKey[key]
  if not entry then
    return true
  end
  if entry._editSessionHidden then
    return false
  end
  return FrameUtil.IsMoverVisibleInPreset(entry)
end

function FrameUtil.IsMoverVisibleInPreset(entry)
  if not FrameUtil.IsMoverAvailable(entry) then
    return false
  end
  local config = FrameUtil.GetMoverVisibilityConfig()
  local set = config.sets[config.selectedSet]
  local opts = entry.opts

  if set.modules[opts.moduleKey] == false then
    return false
  end

  if opts.groupKey and set.groups[opts.moduleKey .. ":" .. opts.groupKey] == false then
    return false
  end

  return FrameUtil.GetMoverVisibilityChoice(entry, config.selectedSet)
end

function FrameUtil.GetMoverVisibilityNodeChoice(kind, key)
  local config = FrameUtil.GetMoverVisibilityConfig()
  local set = config.sets[config.selectedSet]
  return set[kind][key] ~= false
end

function FrameUtil.SelectMoverVisibilitySet(name)
  local config = FrameUtil.GetMoverVisibilityConfig()
  config.selectedSet = name
  FrameUtil.ApplyMoverVisibilityPreset()
end

function FrameUtil.SetMoverVisibilityNode(kind, key, visible)
  local history = FrameUtil.BeginEditHistory("Mover visibility")
  local config = FrameUtil.GetMoverVisibilityConfig()
  local set = config.sets[config.selectedSet]
  set[kind][key] = visible == true
  FrameUtil.ApplyMoverVisibilityPreset()
  FrameUtil.CommitEditHistory(history)
end

function FrameUtil.ResetMoverVisibilitySet()
  local history = FrameUtil.BeginEditHistory("Reset preset")
  local config = FrameUtil.GetMoverVisibilityConfig()
  config.sets[config.selectedSet] = { modules = {}, groups = {}, movers = {} }
  FrameUtil.ApplyMoverVisibilityPreset()
  FrameUtil.CommitEditHistory(history)
end

function FrameUtil.SelectGroupMoverVisibilitySet()
  local config = FrameUtil.GetMoverVisibilityConfig()
  if config.followGroup ~= true then
    return
  end
  if _G.IsInRaid() then
    config.selectedSet = "Raid"
  elseif _G.IsInGroup() then
    config.selectedSet = "Party"
  else
    config.selectedSet = "Solo"
  end
end

function FrameUtil._InitEditModeConfig()
  local db = FrameUtil._GetEditModeDB()
  if FrameUtil._editModeConfigDB == db then
    return
  end
  FrameUtil._editModeConfigDB = db

  FrameUtil._keyboardMoveEnabled = db.keyboardMoveEnabled == true
  FrameUtil._snapToGrid = db.snapToGrid == true
  FrameUtil._snapToFrame = db.snapToFrame == true
  FrameUtil._smartSnapEnabled = db.smartSnapEnabled ~= false
  FrameUtil._snapTolerance = db.snapTolerance or 8
  FrameUtil._nudgeStep = db.nudgeStep or EditMode.NUDGE_DEFAULT
  FrameUtil._gridSize = db.gridSize or 16
  FrameUtil._showGrid = db.showGrid == true
  FrameUtil._dimAlpha = db.dimAlpha or 0.7
  FrameUtil._disableDimming = db.disableDimming == true
  FrameUtil._compactMovers = db.compactMovers == true
end

function FrameUtil.ApplyGlobalEditFont(fs, sizeOverride, flagsOverride)
  if not fs then
    return
  end

  local _, size, flags = ns.Theme.GetRuntimeFont(fs)
  local globalFlags = select(2, ns.Theme.GetIconTextGlobal())

  size = sizeOverride or size or 14
  flags = flagsOverride or flags or "OUTLINE"

  if globalFlags and globalFlags ~= "" then
    flags = globalFlags
  end

  ns.Theme.SetRuntimeFont(fs, ns.OptionsUtil.FetchFontPath(nil, true), size, flags)
end

local function GetRawOffsetsForFrame(frame)
  local cx, cy = frame:GetCenter()
  if not cx or not cy then
    return 0, 0
  end

  local ux, uy = UIParent:GetCenter()
  return cx - ux, cy - uy
end

local function GetOffsetsForFrame(frame)
  local x, y = GetRawOffsetsForFrame(frame)
  return Round(x), Round(y)
end

local function FinalizeEntryMove(entry)
  if type(entry.savePosition) == "function" then
    entry.savePosition(entry.frame, entry.key)
  end

  if type(entry.onDragStop) == "function" then
    entry.onDragStop(entry.frame, entry.key)
  end

  FrameUtil._OnMoverMoved(entry)
end

local function MoveEntryTo(entry, x, y, silent)
  local frame = entry.frame

  frame:ClearAllPoints()
  -- Preserve half-pixel centers; each mover owner handles its anchor alignment.
  Pixel.DisableSnap(frame)
  frame:SetPoint("CENTER", UIParent, "CENTER", x, y)

  if not silent then
    FinalizeEntryMove(entry)
  end
end

-- Shared mover helpers
local function MoverRound(v)
  return Round(tonumber(v) or 0)
end

local function GetMoverChromeStrata()
  return "HIGH"
end

local function SetEditModeVisualColors(visual, fillAlpha, borderAlpha)
  local selection = ns.Theme.GetColors().selection
  local alpha = selection[4] or 1

  visual:SetBackdropColor(
    selection[1],
    selection[2],
    selection[3],
    alpha * fillAlpha
  )
  visual:SetBackdropBorderColor(
    selection[1],
    selection[2],
    selection[3],
    alpha * borderAlpha
  )
end

local function ApplyHeaderMoverTheme(mover, overlayBelowFrame)
  local selection = ns.Theme.GetColors().selection
  local alpha = selection[4] or 1

  ns.IconSkin.ApplyBorder(mover, {
    enabled = overlayBelowFrame ~= true,
    thickness = 1,
    color = {
      selection[1],
      selection[2],
      selection[3],
      alpha * 0.75,
    },
  })
end

function FrameUtil.RefreshMoverLayering()
  local strata = GetMoverChromeStrata()
  wipe(MoverLayerOrder)
  for _, entry in ipairs(MoversList) do
    local overlay = entry.overlay
    if overlay and overlay:IsShown() then
      local width, height = overlay:GetWidth(), overlay:GetHeight()
      if not _G.issecretvalue(width) and not _G.issecretvalue(height) then
        entry._editOverlayArea = width * height
        MoverLayerOrder[#MoverLayerOrder + 1] = entry
      else
        overlay:SetFrameLevel(1000)
      end
    end
  end
  _G.table.sort(MoverLayerOrder, function(first, second)
    if first._editOverlayArea == second._editOverlayArea then
      return first.key < second.key
    end
    return first._editOverlayArea > second._editOverlayArea
  end)
  local selectedLevel = 1001 + #MoverLayerOrder
  for index, entry in ipairs(MoverLayerOrder) do
    entry.overlay:SetFrameLevel(1000 + index)
  end

  for _, entry in ipairs(MoversList) do
    if entry.overlay then
      entry.overlay:SetFrameStrata(strata)
      if EditMode.SelectedEntries[entry] then
        entry.overlay:SetFrameLevel(selectedLevel)
      end
    end

    if entry.chrome then
      entry.chrome:SetFrameStrata("HIGH")
      entry.chrome:SetFrameLevel(190)
    end

    if entry.nudgeGroup then
      entry.nudgeGroup:SetFrameStrata(strata)
      entry.nudgeGroup:SetFrameLevel(selectedLevel + 10)
    end

    if entry.frame and entry.frame.__puiEditMoverHelper then
      entry.frame:SetFrameStrata(strata)
    end
  end

  if FrameUtil._selectionSurface then
    FrameUtil._selectionSurface:SetFrameStrata("HIGH")
  end

  if FrameUtil._selectionBox then
    FrameUtil._selectionBox:SetFrameStrata(GetMoverChromeStrata())
    FrameUtil._selectionBox:SetFrameLevel(selectedLevel + 20)
  end
  if FrameUtil._frameSnapFeedback then
    FrameUtil._frameSnapFeedback:SetFrameLevel(selectedLevel + 1)
  end
end

local function QueueMoverLayeringRefresh()
  if not ns.Flags.IsEditing or moverLayeringPending then return end
  moverLayeringPending = true
  _G.C_Timer.After(0, function()
    moverLayeringPending = nil
    if ns.Flags.IsEditing then
      FrameUtil.RefreshMoverLayering()
    else
      wipe(MoverLayerOrder)
    end
  end)
end

function FrameUtil.GetMoverOffsets(frame)
  local x, y = GetOffsetsForFrame(frame)
  return x or 0, y or 0
end

function FrameUtil.SetMoverFrameVisible(frame, show, applyPolicy)
  if not frame then
    return
  end

  show = show and true or false
  if not applyPolicy and frame.__puiEditMoverHelper then
    frame.__puiEditMoverAvailable = show
  end
  local entry = MoversByFrame[frame]
  if show and ns.Flags.IsEditing and entry
    and (entry._presetHidden or entry._editSessionHidden or entry._suppressed)
  then
    show = false
  end

  local useOverlayDrag = frame.__puiUseOverlayDrag == true

  frame:SetShown(show)
  frame:EnableMouse(show and not useOverlayDrag)
  frame:EnableMouseWheel(show and not useOverlayDrag)

  if show and not useOverlayDrag then
    frame:RegisterForDrag("LeftButton")

    if frame.RegisterForClicks then
      frame:RegisterForClicks("AnyUp")
    end

    frame:Raise()
  end
end

function FrameUtil.SetMoverFramesVisible(frames, show)
  for _, frame in pairs(frames) do
    FrameUtil.SetMoverFrameVisible(frame, show)
  end
end

function FrameUtil.UpdateLinearHeaderAnchorSize(owner, opts)
  if not owner or not owner.anchor then
    return
  end

  opts = opts or {}

  local count = tonumber(opts.count) or 1
  if count < 1 then
    count = 1
  end

  local width = MoverRound(opts.width or 0)
  local height = MoverRound(opts.height or 0)
  local spacing = MoverRound(opts.spacing or 0)
  local isHorizontal = opts.isHorizontal == true or opts.orientation == "HORIZONTAL"

  local totalWidth = width
  local totalHeight = height

  if isHorizontal then
    totalWidth = (width * count) + (spacing * (count - 1))
  else
    totalHeight = (height * count) + (spacing * (count - 1))
  end

  Pixel.Size(owner.anchor, totalWidth, totalHeight)

  if owner.mover then
    Pixel.Size(owner.mover, totalWidth, totalHeight)
  end
end

function FrameUtil.GetGroupedLayoutDirectionParts(db)
  local dir = db and db.growthDirection or "RIGHT_DOWN"

  local xDir = "RIGHT"
  local yDir = "DOWN"

  if dir == "LEFT_DOWN" then
    xDir = "LEFT"
    yDir = "DOWN"
  elseif dir == "RIGHT_UP" then
    xDir = "RIGHT"
    yDir = "UP"
  elseif dir == "LEFT_UP" then
    xDir = "LEFT"
    yDir = "UP"
  end

  return xDir, yDir
end

function FrameUtil.GetGroupedMoverAnchorPoint(db)
  local xDir, yDir = FrameUtil.GetGroupedLayoutDirectionParts(db)

  if xDir == "LEFT" then
    return (yDir == "UP") and "BOTTOMRIGHT" or "TOPRIGHT"
  end

  return (yDir == "UP") and "BOTTOMLEFT" or "TOPLEFT"
end

function FrameUtil.GetPointOffsetsForFrame(frame, point)
  if not frame or not UIParent then
    return 0, 0
  end

  local parentLeft = UIParent:GetLeft()
  local parentBottom = UIParent:GetBottom()
  local parentWidth = UIParent:GetWidth()
  local parentHeight = UIParent:GetHeight()
  if not parentLeft or not parentBottom or not parentWidth or not parentHeight then
    return 0, 0
  end

  local parentRight = parentLeft + parentWidth
  local parentTop = parentBottom + parentHeight
  local parentCenterX = parentLeft + (parentWidth * 0.5)
  local parentCenterY = parentBottom + (parentHeight * 0.5)
  local left = frame:GetLeft()
  local right = frame:GetRight()
  local top = frame:GetTop()
  local bottom = frame:GetBottom()
  local centerX, centerY = frame:GetCenter()

  if point == "TOP" then
    if not centerX or not top then
      return 0, 0
    end
    return MoverRound(centerX - parentCenterX), MoverRound(top - parentTop)
  elseif point == "TOPRIGHT" then
    if not right or not top then
      return 0, 0
    end
    return MoverRound(right - parentRight), MoverRound(top - parentTop)
  elseif point == "RIGHT" then
    if not right or not centerY then
      return 0, 0
    end
    return MoverRound(right - parentRight), MoverRound(centerY - parentCenterY)
  elseif point == "BOTTOMRIGHT" then
    if not right or not bottom then
      return 0, 0
    end
    return MoverRound(right - parentRight), MoverRound(bottom - parentBottom)
  elseif point == "BOTTOM" then
    if not centerX or not bottom then
      return 0, 0
    end
    return MoverRound(centerX - parentCenterX), MoverRound(bottom - parentBottom)
  elseif point == "BOTTOMLEFT" then
    if not left or not bottom then
      return 0, 0
    end
    return MoverRound(left - parentLeft), MoverRound(bottom - parentBottom)
  elseif point == "LEFT" then
    if not left or not centerY then
      return 0, 0
    end
    return MoverRound(left - parentLeft), MoverRound(centerY - parentCenterY)
  elseif point == "CENTER" then
    if not centerX or not centerY then
      return 0, 0
    end
    return MoverRound(centerX - parentCenterX), MoverRound(centerY - parentCenterY)
  end

  if not left or not top then
    return 0, 0
  end

  return MoverRound(left - parentLeft), MoverRound(top - parentTop)
end

function FrameUtil.EnsureHeaderMover(owner, key, frameName, anchor, db, opts)
  if not owner or not key or not frameName or not anchor or type(db) ~= "table" then
    return nil
  end

  opts = opts or {}

  local function GetDB()
    if type(opts.getDB) == "function" then
      local current = opts.getDB(owner)
      if type(current) == "table" then
        return current
      end
    end

    return db
  end

  local function GetMoverAnchorPoint(current)
    if type(opts.getMoverAnchorPoint) == "function" then
      return opts.getMoverAnchorPoint(owner, current)
    end

    return nil
  end

  local mover = owner.mover
  if not mover then
    mover = CreateFrame("Frame", frameName, UIParent, "BackdropTemplate")
    owner.mover = mover
  end

  local point = db.point or opts.defaultPoint or "CENTER"
  local relativeTo = _G[db.relativeTo or "UIParent"] or UIParent
  local relativePoint = db.relativePoint or opts.defaultRelativePoint or point
  local moverAnchorPoint = GetMoverAnchorPoint(db)
  local anchorPoint = moverAnchorPoint or opts.anchorPoint or point
  local anchorRelativePoint = moverAnchorPoint or opts.anchorRelativePoint or anchorPoint

  local width, height
  if type(opts.getSize) == "function" then
    width, height = opts.getSize(owner, db, anchor)
  end

  if not width or not height then
    width, height = anchor:GetSize()
  end

  mover.__puiEditMoverHelper = true
  mover.__puiHeaderMoverHelper = true
  mover:SetFrameStrata(GetMoverChromeStrata())
  mover:SetFrameLevel(900)
  mover:SetToplevel(true)
  mover:SetClampedToScreen(true)

  if not mover.__pui_bg then
    local t = mover:CreateTexture(nil, "BACKGROUND")
    Pixel.AllPoints(t, mover)
    mover.__pui_bg = t
  end
  Pixel.SetColorTexture(mover.__pui_bg, 0, 0, 0, opts.overlayBelowFrame and 0 or 0.35)

  ApplyHeaderMoverTheme(mover, opts.overlayBelowFrame == true)

  mover:ClearAllPoints()
  Pixel.Point(mover, point, relativeTo, relativePoint, db.x or 0, db.y or 0)
  Pixel.Size(mover, width or 0, height or 0)
  mover.__puiUseOverlayDrag = opts.useOverlayDrag ~= false

  if moverAnchorPoint
    and (
      point ~= moverAnchorPoint
      or relativeTo ~= UIParent
      or relativePoint ~= moverAnchorPoint
    )
  then
    local x, y = FrameUtil.GetPointOffsetsForFrame(mover, moverAnchorPoint)

    db.point = moverAnchorPoint
    db.relativeTo = "UIParent"
    db.relativePoint = moverAnchorPoint
    db.x = MoverRound(x or 0)
    db.y = MoverRound(y or 0)

    mover:ClearAllPoints()
    Pixel.Point(mover, moverAnchorPoint, UIParent, moverAnchorPoint, db.x, db.y)
  end

  local editing = ns.Flags.IsEditing == true
  FrameUtil.SetMoverFrameVisible(mover, editing)

  anchor:ClearAllPoints()
  Pixel.Point(anchor, anchorPoint, mover, anchorRelativePoint, 0, 0)

  local function SavePosition(frame)
    local current = GetDB()
    local currentMoverAnchorPoint = GetMoverAnchorPoint(current)

    if currentMoverAnchorPoint then
      local x, y = FrameUtil.GetPointOffsetsForFrame(frame, currentMoverAnchorPoint)

      current.point = currentMoverAnchorPoint
      current.relativeTo = "UIParent"
      current.relativePoint = currentMoverAnchorPoint
      current.x = MoverRound(x or 0)
      current.y = MoverRound(y or 0)

      frame:ClearAllPoints()
      Pixel.Point(frame, currentMoverAnchorPoint, UIParent, currentMoverAnchorPoint, current.x, current.y)
    else
      local x, y = FrameUtil.GetMoverOffsets(frame)

      current.point = "CENTER"
      current.relativeTo = "UIParent"
      current.relativePoint = "CENTER"
      current.x = MoverRound(x or 0)
      current.y = MoverRound(y or 0)
    end

    if InCombatLockdown() then
      return
    end

    if owner.anchor and owner.mover then
      local currentAnchorPoint = currentMoverAnchorPoint or anchorPoint
      local currentAnchorRelativePoint = currentMoverAnchorPoint or anchorRelativePoint

      owner.anchor:ClearAllPoints()
      Pixel.Point(owner.anchor, currentAnchorPoint, owner.mover, currentAnchorRelativePoint, 0, 0)
    end
  end

  FrameUtil:RegisterMover(key, mover, {
    label = opts.label,
    moduleKey = opts.moduleKey,
    moduleLabel = opts.moduleLabel,
    groupKey = opts.groupKey,
    groupLabel = opts.groupLabel,
    defaultVisibility = opts.defaultVisibility,
    isAvailable = opts.isAvailable,
    onPreviewVisibilityChanged = opts.onPreviewVisibilityChanged,
    snapGroup = opts.snapGroup,
    optionsString = opts.optionsString,
    quickSettings = opts.quickSettings,
    overlayBelowFrame = opts.overlayBelowFrame,
    useOverlayDrag = true,
    smartSnap = opts.smartSnap,
    savePosition = SavePosition,
    resetPosition = type(opts.resetPosition) == "function" and function(frame)
      opts.resetPosition(frame, GetDB(), owner)
    end or nil,
    onDragStop = function(frame)
      if type(opts.onDragStop) == "function" then
        opts.onDragStop(frame, GetDB(), owner)
      end
    end,
  })

  return mover
end

function FrameUtil.EnsureGhostMovers(owner, opts)
  -- Ghosts are addon-owned; initial load must register them before SmartSnap restores its topology.
  if InCombatLockdown() and FrameUtil._smartSnapWorldReady then
    return
  end

  owner.ghosts = owner.ghosts or {}

  for moverKey, label in pairs(opts.labels) do
    owner.ghosts[moverKey] = FrameUtil:EnsureGhostMover(opts.keyPrefix .. tostring(moverKey), {
      frameName = opts.frameNamePrefix .. tostring(moverKey),
      label = label,
      moduleKey = opts.moduleKey,
      moduleLabel = opts.moduleLabel,
      groupKey = opts.groupKey,
      groupLabel = opts.groupLabel,
      defaultVisibility = opts.defaultVisibility,
      useOverlayDrag = opts.useOverlayDrag ~= false,
      optionsString = opts.optionsString(moverKey, owner),
      quickSettings = type(opts.quickSettings) == "function" and function(frame, key, entry)
        return opts.quickSettings(moverKey, owner, frame, key, entry)
      end or nil,
      smartSnap = type(opts.smartSnap) == "function"
        and opts.smartSnap(moverKey, owner)
        or opts.smartSnap,
      overlayInsets = type(opts.overlayInsets) == "function" and function()
        return opts.overlayInsets(moverKey, owner)
      end or opts.overlayInsets,
      overlayBelowFrame = opts.overlayBelowFrame == true,
      liveFrame = function()
        return opts.liveFrame(moverKey, owner)
      end,
      getConfig = type(opts.getConfig) == "function" and function()
        return opts.getConfig(moverKey, owner)
      end or nil,
      getSize = function(_, _, config)
        return opts.getSize(moverKey, owner, config)
      end,
      getPoint = function(_, _, config)
        return opts.getPoint(moverKey, owner, config)
      end,
      shouldShow = function(_, _, config)
        return opts.shouldShow(moverKey, owner, config)
      end,
      savePosition = type(opts.onGhostSavePosition) == "function" and function(mover)
        opts.onGhostSavePosition(moverKey, owner, mover)
      end or nil,
      resetPosition = type(opts.onGhostResetPosition) == "function" and function(mover)
        opts.onGhostResetPosition(moverKey, owner, mover)
      end or nil,
      onDragStop = type(opts.onGhostDragStop) == "function" and function(mover)
        opts.onGhostDragStop(moverKey, owner, mover)
      end or nil,
    })
  end
end

function FrameUtil.SetGhostMoversVisible(owner, show, opts)
  if not owner.ghosts then
    return
  end

  if not opts.isEnabled(owner) then
    show = false
  end

  FrameUtil.SetMoverFramesVisible(owner.ghosts, show and true or false)
  for unitKey in pairs(owner.ghosts) do
    FrameUtil:RefreshGhostMover(opts.keyPrefix .. unitKey)
  end
end

function FrameUtil.SetFrameGhosted(frame, enabled, opts)
  local state = GhostFrameState[frame]
  if not state then
    state = {}
    GhostFrameState[frame] = state
  end

  local wasEnabled = state.enabled == true
  state.enabled = enabled and true or false
  state.opts = opts

  local function CaptureState(self)
    state.alpha = self:GetAlpha()
    state.mouseClickEnabled = self:IsMouseClickEnabled()
    state.mouseMotionEnabled = self:IsMouseMotionEnabled()
    state.mouseWheelEnabled = self:IsMouseWheelEnabled()
  end

  local function ApplyGhost(self, activeOpts)
    self:SetMouseClickEnabled(false)
    self:SetMouseMotionEnabled(false)
    self:EnableMouseWheel(false)
    self:SetAlpha(tonumber(activeOpts.alpha) or 0)
  end

  local function ClearGhost(self)
    self:SetAlpha(state.alpha)
    self:SetMouseClickEnabled(state.mouseClickEnabled)
    self:SetMouseMotionEnabled(state.mouseMotionEnabled)
    self:EnableMouseWheel(state.mouseWheelEnabled)
  end

  if state.enabled then
    if not wasEnabled then
      CaptureState(frame)
    end

    ApplyGhost(frame, opts)

    if opts.reapplyOnShow ~= false and not state.hooked then
      state.hooked = true
      frame:HookScript("OnShow", function(self)
        local current = GhostFrameState[self]
        if current and current.enabled then
          ApplyGhost(self, current.opts)
        end
      end)
    end
  elseif wasEnabled then
    ClearGhost(frame)
  end
end

local function GhostAnchorDependsOnFrame(startFrame, targetFrame)
  if not startFrame or not targetFrame or startFrame == targetFrame then
    return true
  end

  local current = startFrame
  local seen = {}

  for _ = 1, 16 do
    if not current or seen[current] then
      break
    end

    seen[current] = true

    if current == targetFrame then
      return true
    end

    local _, relativeTo = current:GetPoint(1)
    if type(relativeTo) == "string" then
      relativeTo = _G[relativeTo]
    end

    if not relativeTo then
      break
    end

    if relativeTo == targetFrame then
      return true
    end

    current = relativeTo
  end

  return false
end

local function ResolveSafeGhostRelativeTo(ghost, relativeTo, opts)
  if type(relativeTo) == "string" then
    relativeTo = _G[relativeTo] or UIParent
  end

  if not relativeTo or relativeTo == ghost then
    local fallback = opts and opts.fallbackAnchor or nil
    local fallbackTo = fallback and fallback.relativeTo or nil
    if type(fallbackTo) == "string" then
      fallbackTo = _G[fallbackTo] or UIParent
    end
    return fallbackTo or UIParent
  end

  if GhostMoverHelpers then
    for _, helper in pairs(GhostMoverHelpers) do
      local helperFrame = helper and helper.frame or nil
      if helperFrame and helperFrame == relativeTo then
        if GhostAnchorDependsOnFrame(relativeTo, ghost) then
          local fallback = opts and opts.fallbackAnchor or nil
          local fallbackTo = fallback and fallback.relativeTo or nil
          if type(fallbackTo) == "string" then
            fallbackTo = _G[fallbackTo] or UIParent
          end
          return fallbackTo or UIParent
        end
        break
      end
    end
  end

  return relativeTo
end

function FrameUtil:RefreshGhostMover(key)
  local helper = GhostMoverHelpers[key]
  if not helper then
    return nil
  end

  EditMode.EnsureSmartSnapLoaded()

  local ghost = helper.frame
  local opts = helper.opts
  local liveFrame = opts.liveFrame

  if type(liveFrame) == "function" then
    liveFrame = liveFrame(ghost, key, helper)
  end

  local config = type(opts.getConfig) == "function" and opts.getConfig(ghost, liveFrame) or nil

  local width, height
  if type(opts.getSize) == "function" then
    width, height = opts.getSize(ghost, liveFrame, config)
  elseif liveFrame and liveFrame.GetSize then
    width, height = liveFrame:GetSize()
  end

  if width and height and width > 0 and height > 0 then
    ghost:SetSize(Round(width), Round(height))
  end

  ghost:ClearAllPoints()

  local point, relativeTo, relativePoint, x, y
  if type(opts.getPoint) == "function" then
    point, relativeTo, relativePoint, x, y = opts.getPoint(ghost, liveFrame, config)
  elseif liveFrame and liveFrame.GetPoint then
    point, relativeTo, relativePoint, x, y = liveFrame:GetPoint(1)
  end

  relativeTo = ResolveSafeGhostRelativeTo(ghost, relativeTo, opts)

  if point and relativePoint then
    ghost:SetPoint(point, relativeTo or UIParent, relativePoint, x or 0, y or 0)
  else
    local fallback = opts.fallbackAnchor or {}
    local fallbackTo = fallback.relativeTo
    if type(fallbackTo) == "string" then
      fallbackTo = _G[fallbackTo] or UIParent
    end

    ghost:SetPoint(
      fallback.point or "CENTER",
      fallbackTo or UIParent,
      fallback.relativePoint or "CENTER",
      fallback.x or 0,
      fallback.y or 0
    )
  end

  local runtimeActive
  if type(opts.getSize) == "function" then
    runtimeActive = width ~= nil
      and height ~= nil
      and width > 0
      and height > 0
  else
    runtimeActive = liveFrame ~= nil
  end

  local shouldShow = false
  if type(opts.shouldShow) == "function" then
    shouldShow = opts.shouldShow(ghost, liveFrame, config) and true or false
  elseif opts.show ~= nil then
    shouldShow = opts.show and true or false
  end

  ghost:SetShown(shouldShow)
  if not shouldShow then
    ghost:EnableMouse(false)
  end
  ghost:EnableMouseWheel(false)

  local entry = MoversByKey[key]
  if entry then
    entry._ghostManaged = true
    entry._ghostVisible = shouldShow and true or false
    entry._smartSnapRuntimeActive = runtimeActive and true or false

    if ns.Flags.IsEditing then
      local moverVisible = EditMode.RefreshMoverEditSessionVisibility(entry)

      if not moverVisible and FrameUtil._IsMoverSelected(entry) then
        FrameUtil._RemoveMoverSelection(entry)
      end
    end

    if EditMode.SmartSnapLinks[key]
      and not FrameUtil._smartSnapApplying
    then
      EditMode.QueueSmartSnapRuntimeRelayout(key)
    end
  end

  return ghost
end

function FrameUtil:EnsureGhostMover(key, opts)
  local helper = GhostMoverHelpers[key]
  if not helper then
    helper = {}
    GhostMoverHelpers[key] = helper
  end

  helper.opts = opts

  local ghost = helper.frame
  if not ghost then
    local frameName = opts.frameName
    if frameName == "" then
      frameName = nil
    end

    ghost = CreateFrame("Frame", frameName, UIParent)
    helper.frame = ghost

    ghost.__puiEditMoverHelper = true
    ghost:SetFrameStrata(GetMoverChromeStrata())
    ghost:SetFrameLevel(900)
    ghost:SetToplevel(true)
    ghost:SetClampedToScreen(true)
    ghost:SetAlpha(0)

    ghost:EnableMouse(false)
    ghost:EnableMouseWheel(false)
    ghost:Hide()
  end

  ghost.__puiUseOverlayDrag = opts.useOverlayDrag ~= false

  self:RefreshGhostMover(key)

  self:RegisterMover(key, ghost, {
    label = opts.label,
    moduleKey = opts.moduleKey,
    moduleLabel = opts.moduleLabel,
    groupKey = opts.groupKey,
    groupLabel = opts.groupLabel,
    defaultVisibility = opts.defaultVisibility,
    isAvailable = opts.isAvailable,
    onPreviewVisibilityChanged = opts.onPreviewVisibilityChanged,
    snapGroup = opts.snapGroup,
    ghost = opts.ghost and true or false,
    useOverlayDrag = opts.useOverlayDrag ~= false,
    savePosition = opts.savePosition,
    onDragStop = opts.onDragStop,
    resetPosition = opts.resetPosition,
    openOptions = opts.openOptions,
    quickSettings = opts.quickSettings,
    smartSnap = opts.smartSnap,
    overlayInsets = opts.overlayInsets,
    onDragUpdate = opts.onDragUpdate,
    onDrop = opts.onDrop,
    overlayBelowFrame = opts.overlayBelowFrame,
    optionsString = opts.optionsString,
    optionsSection = opts.optionsSection,
    optionsTab = opts.optionsTab,
    optionsKey = opts.optionsKey,
  })

  return self:RefreshGhostMover(key)
end

function FrameUtil:RefreshAllGhostMovers()
  for key in pairs(GhostMoverHelpers) do
    self:RefreshGhostMover(key)
  end
end

function FrameUtil:ReleaseGhostMover(key)
  if not key then
    return false
  end

  local helper = GhostMoverHelpers[key]
  local ghost = helper and helper.frame or nil

  self:UnregisterMover(key)
  GhostMoverHelpers[key] = nil

  if ghost then
    ghost:Hide()
    ghost:EnableMouse(false)
    ghost:EnableMouseWheel(false)
    ghost:ClearAllPoints()
  end

  return true
end

function FrameUtil.CompleteProfileTransition()
  if FrameUtil._profileTransitionActive ~= true then
    return
  end

  if (ns.Modules.CooldownManager and ns.PCM_IsTransitionPending() and not ns.PCMRuntime:IsDataRestricted())
    or Addon._puiStaggeredUpdate.running
  then
    return
  end

  FrameUtil._editModeConfigDB = nil
  FrameUtil._smartSnapDBRef = nil
  FrameUtil._InitEditModeConfig()
  EditMode.EnsureSmartSnapLoaded()
  FrameUtil.ApplyMoverVisibilityPreset()
  FrameUtil:RefreshAllGhostMovers()

  if ns.TestMode.toolbar and ns.TestMode.toolbar:IsShown() then
    ns.TestMode:QueueToolbarRefresh()
  end

  local roots = {}
  for key in pairs(EditMode.SmartSnapLinks) do
    local root = EditMode.GetStableSmartSnapRoot(key)
    if root then
      roots[root.key] = true
    end
  end

  FrameUtil._profileTransitionActive = nil

  for rootKey in pairs(roots) do
    local root = MoversByKey[rootKey]
    if root then
      if InCombatLockdown() then
        EditMode.QueueSmartSnapRuntimeRelayout(rootKey)
      else
        EditMode.RelayoutSmartSnapCluster(root, false, false)
      end
    end
  end
end

function FrameUtil:RegisterMover(key, frame, opts)
  local smartSnap = opts.smartSnap
  if type(smartSnap) ~= "table"
    or type(smartSnap.family) ~= "string"
    or smartSnap.family == ""
  then
    opts.smartSnap = {
      family = "positionOnly",
    }
  end

  local label = tostring(opts.label or frame:GetName() or key)

  local entry = MoversByKey[key]
  local smartSnapRegistrationChanged = not entry or entry.frame ~= frame
  local editSessionHidden = entry and entry._editSessionHidden == true

  if not entry then
    entry = {
      key           = key,
      frame         = frame,
      opts          = opts,
      ghost         = opts.ghost and true or false,
      savePosition  = opts.savePosition or nil,
      onDragStop    = opts.onDragStop or nil,
      resetPosition = opts.resetPosition or nil,
      openOptions   = opts.openOptions or nil,
      quickSettings = opts.quickSettings or nil,
      label         = label,
    }

    local dx, dy = GetOffsetsForFrame(frame)
    entry.defaultX = dx
    entry.defaultY = dy

    MoversByKey[key] = entry
    table.insert(MoversList, entry)
  else
    if entry.frame ~= frame then
      MoversByFrame[entry.frame] = nil
      if editSessionHidden then
        EditMode.SetMoverEditSessionHidden(entry, false)
      end

      EditMode.ClearSmartSnapCandidate(entry)

      if entry.overlay then
        entry.overlay:Hide()
        entry.overlay:SetParent(nil)
      end
      entry.overlay = nil

      if entry.chrome then
        entry.chrome:Hide()
        entry.chrome:SetParent(nil)
      end
      entry.chrome = nil

      if entry.nudgeGroup then
        entry.nudgeGroup:Hide()
        entry.nudgeGroup:SetParent(nil)
      end
      entry.nudgeGroup = nil

      if entry.frame and entry.frame._puiMoverInit then
        entry.frame._puiMoverInit = nil
      end
      if frame then
        frame._puiMoverInit = nil
      end

      local dx, dy = GetOffsetsForFrame(frame)
      entry.defaultX = dx
      entry.defaultY = dy
    elseif entry.defaultX == nil or entry.defaultY == nil then
      local dx, dy = GetOffsetsForFrame(frame)
      entry.defaultX = dx
      entry.defaultY = dy
    end

    entry.frame = frame
    entry.opts  = opts
    entry.ghost = opts.ghost and true or false

    entry.savePosition  = opts.savePosition
    entry.onDragStop    = opts.onDragStop
    entry.resetPosition = opts.resetPosition
    entry.openOptions   = opts.openOptions
    entry.quickSettings = opts.quickSettings
    entry.label         = label

    if editSessionHidden and not entry._editSessionHidden then
      EditMode.SetMoverEditSessionHidden(entry, true)
    end
  end

  MoversByFrame[frame] = entry
  ns.Registry.Movers[key] = { frame = frame, opts = entry.opts }
  entry._presetHidden = not FrameUtil.IsMoverVisibleInPreset(entry)

  EditMode.EnsureSmartSnapLoaded()

  if ns.Flags.IsEditing then
    EditMode.RefreshMoverEditSessionVisibility(entry)
    FrameUtil._OnMoverMoved(entry)
    FrameUtil._RefreshSelectionVisuals()
  end

  FrameUtil.RefreshSmartSnapState(key)

  if ns.TestMode.toolbar and ns.TestMode.toolbar:IsShown() then
    ns.TestMode:QueueToolbarRefresh()
  end

  if smartSnapRegistrationChanged
    and EditMode.SmartSnapLinks[key]
    and not GhostMoverHelpers[key]
    and not FrameUtil._smartSnapApplying
  then
    EditMode.QueueSmartSnapRuntimeRelayout(key)
  end
end

function FrameUtil:RefreshMoverOverlay(key)
  local entry = key and MoversByKey[key]
  if not entry then
    return
  end

  if entry.overlay then
    EditMode.SyncOverlay(entry, entry.overlay)
  end
  if entry.chrome then
    EditMode.SyncOverlay(entry, entry.chrome)
  end

  FrameUtil._OnMoverMoved(entry)
  FrameUtil._RefreshSelectionVisuals()
end

function FrameUtil:UnregisterMover(key)
  if not key then
    return
  end

  EditMode.EnsureSmartSnapLoaded()

  local entry = MoversByKey[key]
  if not entry then
    return
  end

  FrameUtil.RemoveMoverEditHistory(key)

  local feedback = FrameUtil._frameSnapFeedback
  if feedback and (feedback.ownerKey == key or feedback.targetKey == key) then
    EditMode.ClearFrameSnapFeedback()
  end
  local relayoutSmartSnap = EditMode.SmartSnapLinks[key] ~= nil

  EditMode.SetMoverEditSessionHidden(entry, false)

  -- Clear current selection if this was selected
  if FrameUtil._IsMoverSelected(entry) then
    FrameUtil._RemoveMoverSelection(entry)
  end

  EditMode.ClearSmartSnapCandidate(entry)

  -- Kill overlay
  if entry.overlay then
    entry.overlay:Hide()
    entry.overlay:SetParent(nil)
    entry.overlay = nil
  end

  if entry.chrome then
    entry.chrome:Hide()
    entry.chrome:SetParent(nil)
    entry.chrome = nil
  end

  -- Kill nudge group
  if entry.nudgeGroup then
    entry.nudgeGroup:Hide()
    entry.nudgeGroup:SetParent(nil)
    entry.nudgeGroup = nil
  end

  -- Clear marker on the frame itself
  if entry.frame and entry.frame._puiMoverInit then
    entry.frame._puiMoverInit = nil
  end

  -- Remove from key map and global registry
  MoversByKey[key] = nil
  MoversByFrame[entry.frame] = nil
  ns.Registry.Movers[key] = nil

  -- Remove from linear list
  for i = #MoversList, 1, -1 do
    if MoversList[i] == entry then
      table.remove(MoversList, i)
      break
    end
  end

  -- Some mover frames are protected in combat, and layering only matters while editing.
  if ns.Flags.IsEditing then
    FrameUtil.RefreshMoverLayering()
  end

  if relayoutSmartSnap and not FrameUtil._smartSnapApplying then
    EditMode.QueueSmartSnapRuntimeRelayout(key)
  end

  if ns.TestMode.toolbar and ns.TestMode.toolbar:IsShown() then
    ns.TestMode:QueueToolbarRefresh()
  end
end

local P = ns.Pleebug:DropIn({}, { name = "EditMode" })
FrameUtil.RefreshMoverLayering = P:Def("FrameUtil.RefreshMoverLayering", FrameUtil.RefreshMoverLayering)
FrameUtil.SetMoverFrameVisible = P:Def("FrameUtil.SetMoverFrameVisible", FrameUtil.SetMoverFrameVisible)
FrameUtil.UpdateLinearHeaderAnchorSize = P:Def("FrameUtil.UpdateLinearHeaderAnchorSize", FrameUtil.UpdateLinearHeaderAnchorSize)
FrameUtil.EnsureHeaderMover = P:Def("FrameUtil.EnsureHeaderMover", FrameUtil.EnsureHeaderMover)
FrameUtil.EnsureGhostMovers = P:Def("FrameUtil.EnsureGhostMovers", FrameUtil.EnsureGhostMovers)
FrameUtil.RefreshGhostMover = P:Def("FrameUtil.RefreshGhostMover", FrameUtil.RefreshGhostMover)
FrameUtil.EnsureGhostMover = P:Def("FrameUtil.EnsureGhostMover", FrameUtil.EnsureGhostMover)
FrameUtil.RefreshAllGhostMovers = P:Def("FrameUtil.RefreshAllGhostMovers", FrameUtil.RefreshAllGhostMovers)
FrameUtil.CompleteProfileTransition = P:Def("FrameUtil.CompleteProfileTransition", FrameUtil.CompleteProfileTransition)
FrameUtil.RegisterMover = P:Def("FrameUtil.RegisterMover", FrameUtil.RegisterMover)
FrameUtil.RefreshMoverOverlay = P:Def("FrameUtil.RefreshMoverOverlay", FrameUtil.RefreshMoverOverlay)

EditMode.MoversByKey = MoversByKey
EditMode.MoversList = MoversList
EditMode.GhostMoverHelpers = GhostMoverHelpers
EditMode.GetRawOffsetsForFrame = GetRawOffsetsForFrame
EditMode.GetOffsetsForFrame = GetOffsetsForFrame
EditMode.FinalizeEntryMove = FinalizeEntryMove
EditMode.MoveEntryTo = MoveEntryTo
EditMode.MoverRound = MoverRound
EditMode.GetMoverChromeStrata = GetMoverChromeStrata
EditMode.SetEditModeVisualColors = SetEditModeVisualColors
EditMode.ApplyHeaderMoverTheme = ApplyHeaderMoverTheme
EditMode.QueueMoverLayeringRefresh = QueueMoverLayeringRefresh
