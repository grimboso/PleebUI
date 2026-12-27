local ns = select(2, ...)
local _G = _G
local UIParent = _G.UIParent
local CreateFrame = _G.CreateFrame
local tonumber = _G.tonumber
local ipairs = _G.ipairs
local math_abs = _G.math.abs
local math_min = _G.math.min
local math_max = _G.math.max
local math_floor = _G.math.floor
local Pixel = ns.Pixel
local Round = Pixel.Round
local FrameUtil = ns.FrameUtil
local EditMode = ns.EditMode
local MoversList = EditMode.MoversList
local GetOffsetsForFrame = EditMode.GetOffsetsForFrame
local MoveEntryTo = EditMode.MoveEntryTo
local MoverRound = EditMode.MoverRound
local GetMoverChromeStrata = EditMode.GetMoverChromeStrata

FrameUtil._gridSize      = 16
FrameUtil._showGrid      = false
FrameUtil._snapToGrid    = false
FrameUtil._snapToFrame   = false
FrameUtil._snapTolerance = 8

local GridOverlay
local GridLines = {}

local function ClearGrid()
  if not GridOverlay then return end

  for i = 1, #GridLines do
    GridLines[i]:Hide()
  end
end

local function AcquireGridLine(index)
  local line = GridLines[index]
  if not line then
    line = GridOverlay:CreateTexture(nil, "BACKGROUND")
    GridLines[index] = line
  end

  line:ClearAllPoints()
  line:Show()
  return line
end

local function TrimGridLines(activeCount)
  for i = activeCount + 1, #GridLines do
    GridLines[i]:Hide()
  end
end

local function EnsureGridOverlay()
  if GridOverlay then
    return GridOverlay
  end

  local f = CreateFrame("Frame", "PUI_EditModeGrid", UIParent)
  f:SetAllPoints(UIParent)
  f:SetFrameStrata("FULLSCREEN")
  f:SetFrameLevel(5)
  f:EnableMouse(false)
  f:Hide()
  GridOverlay = f
  return f
end

local function BuildGrid(size)
  local f = EnsureGridOverlay()
  ClearGrid()

  if not size or size <= 0 then
    return
  end
  local w = UIParent:GetWidth()
  local h = UIParent:GetHeight()
  if not w or not h or w <= 0 or h <= 0 then
    return
  end

  local index = 0

  for x = 0, w, size do
    index = index + 1
    local l = AcquireGridLine(index)
    l:SetColorTexture(1, 1, 1, 0.08)
    l:SetPoint("TOPLEFT", f, "TOPLEFT", x, 0)
    l:SetPoint("BOTTOMRIGHT", f, "TOPLEFT", x + 1, -h)
  end

  for y = 0, h, size do
    index = index + 1
    local l = AcquireGridLine(index)
    l:SetColorTexture(1, 1, 1, 0.08)
    l:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -y)
    l:SetPoint("BOTTOMRIGHT", f, "TOPLEFT", w, -(y + 1))
  end

  TrimGridLines(index)
end

function FrameUtil.SetGridSize(size)
  size = tonumber(size)
  if not size or size <= 0 then
    FrameUtil._gridSize = 16
  else
    FrameUtil._gridSize = size
  end

  local db = FrameUtil._GetEditModeDB()
  db.gridSize = FrameUtil._gridSize

  if FrameUtil._showGrid and ns.Flags.IsEditing then
    BuildGrid(FrameUtil._gridSize)
    EnsureGridOverlay():Show()
  end
end

function FrameUtil.ShowGrid(show)
  FrameUtil._showGrid = show and true or false

  local db = FrameUtil._GetEditModeDB()
  db.showGrid = FrameUtil._showGrid

  local f = EnsureGridOverlay()

  if FrameUtil._showGrid and ns.Flags.IsEditing then
    BuildGrid(FrameUtil._gridSize)
    f:Show()
  else
    f:Hide()
  end
end

function FrameUtil.SetSnapTolerance(px)
  px = tonumber(px)
  if not px or px < 1 then
    px = 1
  end
  FrameUtil._snapTolerance = Round(px)

  local db = FrameUtil._GetEditModeDB()
  db.snapTolerance = FrameUtil._snapTolerance
end

local function GetFrameEdges(frame)
  local l, r, t, b = frame:GetLeft(), frame:GetRight(), frame:GetTop(), frame:GetBottom()
  if _G.issecretvalue(l) or _G.issecretvalue(r) or _G.issecretvalue(t) or _G.issecretvalue(b) then return end
  if not l or not r or not t or not b then return end
  return l, r, t, b
end

local function RoundToNearestGrid(value, size)
  local scaled = value / size
  if scaled >= 0 then
    return MoverRound(math_floor(scaled + 0.5) * size)
  end

  return MoverRound(_G.math.ceil(scaled - 0.5) * size)
end

local function GetGridCornerDelta(cornerX, cornerY, parentLeft, parentTop, maxGridX, maxGridY, size, preserveAxis)
  local gridOffsetX = RoundToNearestGrid(cornerX - parentLeft, size)
  local gridOffsetY = RoundToNearestGrid(parentTop - cornerY, size)

  gridOffsetX = math_max(0, math_min(gridOffsetX, maxGridX))
  gridOffsetY = math_max(0, math_min(gridOffsetY, maxGridY))

  local dx = (parentLeft + gridOffsetX) - cornerX
  local dy = (parentTop - gridOffsetY) - cornerY
  if preserveAxis == "H" then dx = 0 end
  if preserveAxis == "V" then dy = 0 end
  local distance = (dx * dx) + (dy * dy)

  return dx, dy, distance
end

function FrameUtil._ApplyGridSnap(entry, preserveAxis)
  if not entry or not entry.frame then return end
  if not FrameUtil._snapToGrid then return end

  local size = FrameUtil._gridSize or 16
  if size <= 0 then return end

  local frame = entry.frame
  local fl, fr, ft, fb = GetFrameEdges(frame)
  if not fl then return end

  local parentLeft = UIParent:GetLeft()
  local parentTop = UIParent:GetTop()
  local parentWidth = UIParent:GetWidth()
  local parentHeight = UIParent:GetHeight()
  if not parentLeft or not parentTop or not parentWidth or not parentHeight then
    return
  end

  local maxGridX = math_floor(parentWidth / size) * size
  local maxGridY = math_floor(parentHeight / size) * size

  local bestDx, bestDy, bestDistance =
    GetGridCornerDelta(fl, ft, parentLeft, parentTop, maxGridX, maxGridY, size, preserveAxis)

  local dx, dy, distance =
    GetGridCornerDelta(fr, ft, parentLeft, parentTop, maxGridX, maxGridY, size, preserveAxis)
  if distance < bestDistance then
    bestDx, bestDy, bestDistance = dx, dy, distance
  end

  dx, dy, distance =
    GetGridCornerDelta(fl, fb, parentLeft, parentTop, maxGridX, maxGridY, size, preserveAxis)
  if distance < bestDistance then
    bestDx, bestDy, bestDistance = dx, dy, distance
  end

  dx, dy, distance =
    GetGridCornerDelta(fr, fb, parentLeft, parentTop, maxGridX, maxGridY, size, preserveAxis)
  if distance < bestDistance then
    bestDx, bestDy = dx, dy
  end

  if bestDx == 0 and bestDy == 0 then
    return
  end

  local cx, cy = frame:GetCenter()
  local ux, uy = UIParent:GetCenter()
  if not cx or not cy or not ux or not uy then
    return
  end

  MoveEntryTo(entry, (cx - ux) + bestDx, (cy - uy) + bestDy, true)
end

-- Helpers: "near in Y" / "near in X" using EDGE distance with tolerance.
local function IsVerticallyNear(ft, fb, ot, ob, tol)
  -- Using same separation logic as FramesTouching but with a tolerance band.
  if fb > ot then
    -- A below B
    return (fb - ot) <= tol
  elseif ob > ft then
    -- B below A
    return (ob - ft) <= tol
  else
    -- Overlapping vertically
    return true
  end
end

local function IsHorizontallyNear(fl, fr, ol, orr, tol)
  if fr < ol then
    -- A left of B
    return (ol - fr) <= tol
  elseif orr < fl then
    -- B left of A
    return (fl - orr) <= tol
  else
    -- Overlapping horizontally
    return true
  end
end

local function FindFrameSnap(entry, ignoreEntries)
  if not entry or not entry.frame then return end
  if not FrameUtil._snapToFrame then return end

  local tol = FrameUtil._snapTolerance or 8

  local f = entry.frame
  local fl, fr, ft, fb = GetFrameEdges(f)
  if not fl then return end

  local bestDx, bestDy
  local bestPeer, guidePosition
  local bestAxis -- "H" or "V"

  for _, other in ipairs(MoversList) do
    if other ~= entry
       and not (ignoreEntries and ignoreEntries[other])
       and other.frame
       and other.frame:IsShown()
       and not other._editSessionHidden
       and not other._suppressed
       and not other._presetHidden
       and FrameUtil.CanMoversShareSnapGroup(entry, other) then
      local ol, orr, ot, ob = GetFrameEdges(other.frame)
      if ol then
        local nearVert  = IsVerticallyNear(ft, fb, ot, ob, tol)
        local nearHoriz = IsHorizontallyNear(fl, fr, ol, orr, tol)

        -- Horizontal snap (left/right) – only if vertically near.
        if nearVert then
          local dx1 = ol  - fr
          local dx2 = orr - fl

          local absDx1 = math_abs(dx1)
          if absDx1 <= tol then
            if not bestDx or absDx1 < math_abs(bestDx) then
              bestDx, bestDy, bestPeer, bestAxis = dx1, nil, other, "H"
              guidePosition = ol
            end
          end

          local absDx2 = math_abs(dx2)
          if absDx2 <= tol then
            if not bestDx or absDx2 < math_abs(bestDx) then
              bestDx, bestDy, bestPeer, bestAxis = dx2, nil, other, "H"
              guidePosition = orr
            end
          end
        end

        -- Vertical snap (top/bottom) – only if horizontally near.
        if nearHoriz then
          local dy1 = ot - fb
          local dy2 = ob - ft

          local absDy1 = math_abs(dy1)
          if absDy1 <= tol then
            if not bestDy or absDy1 < math_abs(bestDy) then
              bestDy, bestDx, bestPeer, bestAxis = dy1, nil, other, "V"
              guidePosition = ot
            end
          end

          local absDy2 = math_abs(dy2)
          if absDy2 <= tol then
            if not bestDy or absDy2 < math_abs(bestDy) then
              bestDy, bestDx, bestPeer, bestAxis = dy2, nil, other, "V"
              guidePosition = ob
            end
          end
        end
      end
    end
  end

  if not bestPeer then
    return
  end

  return bestPeer, bestAxis, bestDx, bestDy, guidePosition
end

local function ClearFrameSnapFeedback()
  local feedback = FrameUtil._frameSnapFeedback
  if feedback then
    feedback.ownerKey, feedback.targetKey = nil, nil
    feedback.highlight:ClearAllPoints()
    feedback.guide:ClearAllPoints()
    feedback:Hide()
  end
end

local function UpdateFrameSnapFeedback(entry, ignoreEntries)
  local peer, axis, _, _, position = FindFrameSnap(entry, ignoreEntries)
  if not peer then
    ClearFrameSnapFeedback()
    return
  end
  local scale, parentScale = peer.frame:GetEffectiveScale(), UIParent:GetEffectiveScale()
  if _G.issecretvalue(scale) or _G.issecretvalue(parentScale) then
    ClearFrameSnapFeedback()
    return
  end
  local feedback = FrameUtil._frameSnapFeedback
  if not feedback then
    feedback = CreateFrame("Frame", nil, UIParent)
    feedback:EnableMouse(false)
    feedback:SetFrameStrata(GetMoverChromeStrata())
    feedback.highlight = CreateFrame("Frame", nil, feedback, "BackdropTemplate")
    feedback.highlight:EnableMouse(false)
    ns.Theme.SetSquareBackdrop(feedback.highlight, {
      bg = { 0, 0, 0, 0 }, border = { 0, 0, 0, 0 },
    }, 1)
    feedback.guide = feedback:CreateTexture(nil, "OVERLAY")
    FrameUtil._frameSnapFeedback = feedback
    FrameUtil.RefreshMoverLayering()
  end
  local accent = ns.Theme.GetColors().accent
  feedback.highlight:SetBackdropColor(accent[1], accent[2], accent[3], 0.06)
  feedback.highlight:SetBackdropBorderColor(accent[1], accent[2], accent[3], 0.85)
  feedback.highlight:ClearAllPoints()
  feedback.highlight:SetPoint("TOPLEFT", peer.frame, "TOPLEFT", -2, 2)
  feedback.highlight:SetPoint("BOTTOMRIGHT", peer.frame, "BOTTOMRIGHT", 2, -2)
  feedback.guide:ClearAllPoints()
  feedback.guide:SetColorTexture(accent[1], accent[2], accent[3], 0.45)
  position = position * scale / parentScale
  if axis == "H" then
    feedback.guide:SetSize(1, UIParent:GetHeight())
    feedback.guide:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", position, 0)
  else
    feedback.guide:SetSize(UIParent:GetWidth(), 1)
    feedback.guide:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, position)
  end
  feedback.ownerKey, feedback.targetKey = entry.key, peer.key
  feedback:Show()
end

function FrameUtil._ApplyFrameSnap(entry, live, ignoreEntries)
  local bestPeer, bestAxis, bestDx, bestDy = FindFrameSnap(entry, ignoreEntries)
  if not bestPeer then return end
  local f = entry.frame
  local ox, oy = GetOffsetsForFrame(f)
  local nx, ny = ox, oy

  if bestAxis == "H" and bestDx then
    nx = ox + bestDx
  elseif bestAxis == "V" and bestDy then
    ny = oy + bestDy
  end

  if nx ~= ox or ny ~= oy then
    MoveEntryTo(entry, nx, ny, live and true or false)
  end

  FrameUtil._InitEditModeConfig()
  return bestAxis
end

EditMode.GetFrameEdges = GetFrameEdges
EditMode.ClearFrameSnapFeedback = ClearFrameSnapFeedback
EditMode.UpdateFrameSnapFeedback = UpdateFrameSnapFeedback
