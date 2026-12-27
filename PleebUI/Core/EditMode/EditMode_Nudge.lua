local ns = select(2, ...)
local _G = _G
local UIParent = _G.UIParent
local CreateFrame = _G.CreateFrame
local tonumber = _G.tonumber
local tostring = _G.tostring
local ipairs = _G.ipairs
local math_floor = _G.math.floor
local Pixel = ns.Pixel
local Round = Pixel.Round
local FrameUtil = ns.FrameUtil
local EditMode = ns.EditMode
local MoversList = EditMode.MoversList
local GetRawOffsetsForFrame = EditMode.GetRawOffsetsForFrame
local GetOffsetsForFrame = EditMode.GetOffsetsForFrame
local GetMoverChromeStrata = EditMode.GetMoverChromeStrata
local IsSelectableEntry = EditMode.IsSelectableEntry

local NUDGE_MIN, NUDGE_MAX, NUDGE_DEFAULT = 1, 10, 1

FrameUtil._nudgeStep           = NUDGE_DEFAULT
FrameUtil._keyboardMoveEnabled = false

local function PositionNudgeControls(entry)
  if not entry or not entry.frame or not entry.nudgeGroup then
    return
  end
  local frame = entry.frame
  local g     = entry.nudgeGroup

  local cx, cy = frame:GetCenter()
  local ux, uy = UIParent:GetCenter()
  ux = ux or 0
  uy = uy or 0

  local leftBtn  = g.left
  local rightBtn = g.right
  local upBtn    = g.up
  local downBtn  = g.down
  if not (leftBtn and rightBtn and upBtn and downBtn) then
    return
  end

  leftBtn:ClearAllPoints()
  rightBtn:ClearAllPoints()
  upBtn:ClearAllPoints()
  downBtn:ClearAllPoints()

  if cy and uy and cy > uy then
    leftBtn:SetPoint("BOTTOMRIGHT", frame, "TOP", -14, 6)
    rightBtn:SetPoint("BOTTOMLEFT", frame, "TOP", 14, 6)
  else
    leftBtn:SetPoint("TOPRIGHT", frame, "BOTTOM", -14, -6)
    rightBtn:SetPoint("TOPLEFT", frame, "BOTTOM", 14, -6)
  end

  if cx and ux and cx > ux then
    upBtn:SetPoint("TOPRIGHT", frame, "LEFT", -6, -4)
    downBtn:SetPoint("BOTTOMRIGHT", frame, "LEFT", -6, 4)
  else
    upBtn:SetPoint("TOPLEFT", frame, "RIGHT", 6, -4)
    downBtn:SetPoint("BOTTOMLEFT", frame, "RIGHT", 6, 4)
  end
end

local function CreateArrowTextureButton(parent, atlasNormal, atlasPressed, rotationRadians)
  -- IMPORTANT: CreateFrame expects the frame type as a STRING.
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(Round(22), Round(22))

  local tex = b:CreateTexture(nil, "ARTWORK")
  tex:SetAllPoints()
  tex:SetAtlas(atlasNormal)
  tex:SetRotation(rotationRadians)
  b.tex = tex

  if atlasPressed then
    local ptex = b:CreateTexture(nil, "ARTWORK")
    ptex:SetAllPoints()
    ptex:SetAtlas(atlasPressed)
    ptex:SetRotation(rotationRadians)
    b:SetPushedTexture(ptex)
    b.ptex = ptex
  end

  return b
end

local function StopHoldGroup(g)
  if not g then return end

  if g._holdDelayTimer then
    g._holdDelayTimer:Cancel()
    g._holdDelayTimer = nil
  end
  if g._holdTicker then
    g._holdTicker:Cancel()
    g._holdTicker = nil
  end
  local history = g._editHistoryHold
  g._editHistoryHold = nil
  FrameUtil.CommitEditHistory(history)
  g._holdPending = nil
  g._holdDx = nil
  g._holdDy = nil

  local cf = g._captureFrame
  if cf then
    cf:Hide()
    cf:SetScript("OnMouseUp", nil)
    cf:SetScript("OnHide", nil)
    cf:SetScript("OnUpdate", nil)
  end

end

function FrameUtil._StopAllNudgeHolds()
  for _, e in ipairs(MoversList) do
    if e.nudgeGroup then
      StopHoldGroup(e.nudgeGroup)
    end
  end
end

local function EnsureNudgeControls(entry)
  if not entry or not entry.frame then
    return nil
  end
  if entry.nudgeGroup and entry.nudgeGroup:IsObjectType("Frame") then
    return entry.nudgeGroup
  end

  local g = CreateFrame("Frame", nil, UIParent)
  g:SetFrameStrata(GetMoverChromeStrata())
  g:SetFrameLevel(1100)
  g:SetSize(Round(1), Round(1))

  local atlasNormal  = "CovenantSanctum-Renown-Arrow"
  local atlasPressed = "CovenantSanctum-Renown-Arrow-Depressed"

  g.left  = CreateArrowTextureButton(g, atlasNormal, atlasPressed, 0)
  g.up    = CreateArrowTextureButton(g, atlasNormal, atlasPressed, _G.math.pi / 2)
  g.right = CreateArrowTextureButton(g, atlasNormal, atlasPressed, _G.math.pi)
  g.down  = CreateArrowTextureButton(g, atlasNormal, atlasPressed, (_G.math.pi * 3) / 2)

  local HOLD_DELAY = 0.25
  local HOLD_RATE  = 0.03

  local function EnsureHoldCaptureFrame()
    if g._captureFrame and g._captureFrame:IsObjectType("Frame") then
      return g._captureFrame
    end

    local cf = CreateFrame("Frame", nil, UIParent)
    cf:SetAllPoints(UIParent)
    cf:SetFrameStrata("TOOLTIP")
    cf:SetFrameLevel(5000)
    cf:EnableMouse(true)
    cf:Hide()

    g._captureFrame = cf
    return cf
  end

  local function StopHold()
    StopHoldGroup(g)
  end

  local function StartRepeat(dx, dy)
    if EditMode.SelectedEntry ~= entry then
      StopHold()
      return
    end

    local cf = EnsureHoldCaptureFrame()
    cf:Show()
    cf:SetScript("OnMouseUp", function() StopHold() end)
    cf:SetScript("OnHide", function() StopHold() end)

    -- No tickers: use OnUpdate while holding, throttled by HOLD_RATE.
    g._holdDx = dx
    g._holdDy = dy
    g._holdNext = 0

    cf:SetScript("OnUpdate", function(_, elapsed)
      if not ns.Flags.IsEditing then
        StopHold()
        return
      end
      if EditMode.SelectedEntry ~= entry then
        StopHold()
        return
      end

      local now = _G.GetTime()
      if now >= (g._holdNext or 0) then
        g._holdNext = now + HOLD_RATE
        FrameUtil._NudgeSelected(g._holdDx or 0, g._holdDy or 0)
      end
    end)
  end

  local function OnArrowMouseDown(dx, dy)
    if EditMode.SelectedEntry ~= entry then
      return
    end

    StopHold()
    g._editHistoryHold = FrameUtil.BeginEditHistory("Nudge movers")
    g._holdPending = true
    g._holdDx = dx or 0
    g._holdDy = dy or 0

    g._holdDelayTimer = _G.C_Timer.NewTimer(HOLD_DELAY, function()
      g._holdDelayTimer = nil
      if g._holdPending and EditMode.SelectedEntry == entry then
        g._holdPending = nil
        StartRepeat(g._holdDx, g._holdDy)
      end
    end)
  end

  local function OnArrowMouseUp()
    if g._holdPending and EditMode.SelectedEntry == entry then
      FrameUtil._NudgeSelected(g._holdDx or 0, g._holdDy or 0)
    end
    StopHold()
  end

  local function WireHold(button, dirX, dirY)
    if not button then return end

    button:SetScript("OnMouseDown", function(_, btn)
      if btn ~= "LeftButton" then return end
      local step = FrameUtil._nudgeStep or NUDGE_DEFAULT
      OnArrowMouseDown((dirX or 0) * step, (dirY or 0) * step)
    end)

    button:SetScript("OnMouseUp", function()
      OnArrowMouseUp()
    end)

    button:HookScript("OnHide", function()
      StopHold()
    end)
  end

  WireHold(g.left,  -1, 0)
  WireHold(g.right,  1, 0)
  WireHold(g.up,     0, -1)
  WireHold(g.down,   0, 1)

  g:Hide()
  entry.nudgeGroup = g

  PositionNudgeControls(entry)
  return g
end

function FrameUtil._ShowNudgeControls(entry, show)
  if not entry then
    return
  end
  local g = EnsureNudgeControls(entry)
  if not g then
    return
  end

  if show and EditMode.SelectedEntry == entry then
    PositionNudgeControls(entry)
    g:Show()
  else
    g:Hide()
  end
end

function FrameUtil._NudgeSelected(dx, dy)
  dx = dx or 0
  dy = dy or 0

  if not EditMode.SelectedEntry then
    return
  end

  local onePixel = ns.Pixel.GetOnePixel()
  local moveGroup = FrameUtil._GetSelectedMoveGroup(EditMode.SelectedEntry, true)
  FrameUtil._MoveGroupBy(
    moveGroup,
    dx * onePixel,
    dy * onePixel,
    EditMode.SelectedEntry
  )
end

function FrameUtil._SetNudgeStepFromSlider(value)
  local v = tonumber(value) or NUDGE_DEFAULT
  if v < NUDGE_MIN then
    v = NUDGE_MIN
  elseif v > NUDGE_MAX then
    v = NUDGE_MAX
  end
  v = math_floor(v + 0.5)
  FrameUtil._nudgeStep = v

  local db = FrameUtil._GetEditModeDB()
  db.nudgeStep = v
  ns.TestMode:QueueToolbarRefresh()
end

function FrameUtil._ApplyNudgeFromInputs()
  if not EditMode.SelectedEntry then
    return
  end

  local xBox = FrameUtil._nudgeXInput
  local yBox = FrameUtil._nudgeYInput
  if not xBox or not yBox then
    return
  end

  local x = tonumber(xBox:GetText() or "")
  local y = tonumber(yBox:GetText() or "")
  if not x or not y then
    return
  end

  local oldX, oldY = GetRawOffsetsForFrame(EditMode.SelectedEntry.frame)
  local moveGroup = FrameUtil._GetSelectedMoveGroup(EditMode.SelectedEntry, true)
  FrameUtil._MoveGroupBy(moveGroup, x - oldX, y - oldY, EditMode.SelectedEntry, "Set mover position")
end

function FrameUtil._UpdateNudgeUI(entry)
  local labelFS = FrameUtil._selectedLabel
  local xBox    = FrameUtil._nudgeXInput
  local yBox    = FrameUtil._nudgeYInput

  if not labelFS or not xBox or not yBox then
    return
  end

  local xFrame = xBox.frame
  local yFrame = yBox.frame

  if FrameUtil._coordinatePanel then
    FrameUtil._coordinatePanel:SetShown(ns.Flags.IsEditing and IsSelectableEntry(entry))
  end

  if not IsSelectableEntry(entry) then
    if labelFS.__puiLastText ~= "Selected: none" then
      labelFS:SetText("Selected: none")
      labelFS.__puiLastText = "Selected: none"
    end

    if xBox.__puiLastText ~= "" then
      xBox:SetText("")
      xBox.__puiLastText = ""
    end
    if yBox.__puiLastText ~= "" then
      yBox:SetText("")
      yBox.__puiLastText = ""
    end
    if xFrame then xFrame:Show() end
    if yFrame then yFrame:Show() end

    return
  end

  local selectedCount = FrameUtil._GetSelectedMoverCount()
  local selectedText

  if selectedCount > 1 then
    selectedText = "Selected: " .. tostring(selectedCount) .. " movers"
  else
    local label = entry.label
    selectedText = "Selected: " .. tostring(label)
  end

  if labelFS.__puiLastText ~= selectedText then
    labelFS:SetText(selectedText)
    labelFS.__puiLastText = selectedText
  end

  local x, y = GetOffsetsForFrame(entry.frame)
  local xText = _G.string.format("%.0f", x)
  local yText = _G.string.format("%.0f", y)
  if xBox.__puiLastText ~= xText then
    xBox:SetText(xText)
    xBox.__puiLastText = xText
  end
  if yBox.__puiLastText ~= yText then
    yBox:SetText(yText)
    yBox.__puiLastText = yText
  end

  if xFrame then xFrame:Show() end
  if yFrame then yFrame:Show() end

end

EditMode.NUDGE_DEFAULT = NUDGE_DEFAULT
EditMode.PositionNudgeControls = PositionNudgeControls
