
local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local UFFrameGlow = {}
ns.UFFrameGlow = UFFrameGlow

local _G = _G
local C_Secrets = _G.C_Secrets
local C_Timer = _G.C_Timer
local CreateFrame = _G.CreateFrame
local InCombatLockdown = _G.InCombatLockdown
local UnitIsUnit = _G.UnitIsUnit
local issecretvalue = _G.issecretvalue
local pairs = _G.pairs
local type = _G.type
local CanCompareUnitTokens = C_Secrets.CanCompareUnitTokens
local TargetGlowFrames = {}
local TargetGlowDriver = CreateFrame("Frame")
local TargetGlowRosterTimer
local P = select(1, ns.Pleebug:DropIn(UFFrameGlow, { name = "UnitFrames.FrameGlow" }))
local __PUI_SHARED_TARGET_BORDER_SIZE = 3
local Round = ns.Pixel.Round

local function ClampBorderSize(value)
  return ns.Util.Clamp(value, 0, 12)
end

local function ScaleBorderSize(value)
  return Round(value * ns.Pixel.GetOnePixel())
end

local function GetTargetBorderSize()
  return ClampBorderSize(ns.UnitFrames.db.profile.targetHighlightBorderSize)
end

local __PUI_LAYER_THREAT = 41
local __PUI_LAYER_TARGET = 42

function UFFrameGlow.InvalidateAnchorCache(frame)
  if frame.__puiBorderHighlights then
    for _, border in pairs(frame.__puiBorderHighlights) do
      border.__puiForcePositionRefresh = true
      border.__puiPositionReady = false
    end
  end

  local mouseover = frame.__puiMouseoverHighlight
  local texture = mouseover and mouseover.Texture or nil
  if texture then
    texture.__puiCachedHealthAnchor = nil
    texture.__puiCachedFillAnchor = nil
    texture.__puiPositionReady = false
  end
end

local function RefreshBottomAnchor(frame)
  local power = frame.Power
  local powerVisible = power:IsShown() and power:GetHeight() > 0

  frame.__puiCachedHighlightBottomAnchor = powerVisible and power or frame.Health
end


function UFFrameGlow.PositionBorderHighlight(frame, border, edge, levelOffset)
  local logicalEdge = ClampBorderSize(edge)
  local physicalEdge = ScaleBorderSize(logicalEdge)

  if border.__puiPositionReady == true
    and border.__puiForcePositionRefresh ~= true
    and border.__puiLogicalEdge == logicalEdge
    and border.__puiCachedEdge == physicalEdge
    and border.__puiCachedLevelOffset == levelOffset
  then
    return
  end

  RefreshBottomAnchor(frame)

  if border.__puiBackdropEdgeSize ~= physicalEdge then
    border:SetBackdrop({
      edgeFile = "Interface\\Buttons\\WHITE8x8",
      edgeSize = physicalEdge,
    })
    border:SetBackdropColor(0, 0, 0, 0)
    border.__puiBackdropEdgeSize = physicalEdge
  end

  local parent = frame.RaisedElementParent
  local topAnchor = frame.Health
  local bottomAnchor = frame.__puiCachedHighlightBottomAnchor
  local strata = parent:GetFrameStrata()
  local baseLevel = parent:GetFrameLevel() + levelOffset

  if border.__puiCachedFrameStrata ~= strata then
    border:SetFrameStrata(strata)
    border.__puiCachedFrameStrata = strata
  end

  if border.__puiCachedFrameLevel ~= baseLevel then
    border:SetFrameLevel(baseLevel)
    border.__puiCachedFrameLevel = baseLevel
  end

  if border.__puiCachedTopAnchor ~= topAnchor
    or border.__puiCachedBottomAnchor ~= bottomAnchor
    or border.__puiCachedEdge ~= physicalEdge
    or border.__puiForcePositionRefresh == true
  then
    border:ClearAllPoints()
    border:SetPoint(
      "TOPLEFT",
      topAnchor,
      "TOPLEFT",
      -physicalEdge,
      physicalEdge
    )
    border:SetPoint(
      "BOTTOMRIGHT",
      bottomAnchor,
      "BOTTOMRIGHT",
      physicalEdge,
      -physicalEdge
    )
    border.__puiCachedTopAnchor = topAnchor
    border.__puiCachedBottomAnchor = bottomAnchor
    border.__puiCachedEdge = physicalEdge
  end

  border.__puiLogicalEdge = logicalEdge
  border.__puiCachedLevelOffset = levelOffset
  border.__puiPositionReady = true
  border.__puiForcePositionRefresh = false
end

function UFFrameGlow.EnsureSharedBorderHighlight(frame, key, edge)
  if frame[key] then
    return frame[key]
  end

  local logicalEdge = ClampBorderSize(edge)
  local physicalEdge = ScaleBorderSize(logicalEdge)

  local border = CreateFrame("Frame", nil, frame.RaisedElementParent, "BackdropTemplate")
  border:SetBackdrop({
    edgeFile = "Interface\\Buttons\\WHITE8x8",
    edgeSize = physicalEdge,
  })
  border:EnableMouse(false)
  border:Hide()
  border.__puiBorderShown = false
  border.__puiLogicalEdge = logicalEdge
  border.__puiCachedEdge = physicalEdge
  border.__puiBackdropEdgeSize = physicalEdge
  border.__puiForcePositionRefresh = true

  frame.__puiBorderHighlights = frame.__puiBorderHighlights or {}
  frame.__puiBorderHighlights[key] = border
  frame[key] = border

  return border
end


function UFFrameGlow.ShowPreparedBorderHighlight(border, r, g, b, a)
  if border.__puiCachedBorderR ~= r
    or border.__puiCachedBorderG ~= g
    or border.__puiCachedBorderB ~= b
    or border.__puiCachedBorderA ~= a
  then
    border:SetBackdropBorderColor(r, g, b, a)
    border.__puiCachedBorderR = r
    border.__puiCachedBorderG = g
    border.__puiCachedBorderB = b
    border.__puiCachedBorderA = a
  end

  if border.__puiBorderShown ~= true then
    border.__puiBorderShown = true
    border:Show()
  end
end

function UFFrameGlow.GetLayerLevelOffset(kind)
  if kind == "threat" then
    return __PUI_LAYER_THREAT
  end

  return __PUI_LAYER_TARGET
end

function UFFrameGlow.HideBorderHighlight(border)
  if border.__puiBorderShown ~= true then
    return
  end

  border.__puiBorderShown = false
  border:Hide()
end

local function UnitTokensAreSame(unit1, unit2)
  if issecretvalue(unit1) or issecretvalue(unit2) then
    return false
  end

  if type(unit1) ~= "string" or unit1 == "" or type(unit2) ~= "string" or unit2 == "" then
    return false
  end

  local canCompare = CanCompareUnitTokens(unit1, unit2)
  if issecretvalue(canCompare) or canCompare ~= true then
    return false
  end

  local isUnit = UnitIsUnit(unit1, unit2)
  if issecretvalue(isUnit) then
    return false
  end

  return isUnit == true
end

local function IsGroupedFrameGlowFrame(frame)
  local kind = frame.__puiGroupKind
  return kind == "party" or kind == "raid"
end

local function ShouldShowTargetGlow(frame)
  if not frame:IsVisible() then
    return false
  end

  if not IsGroupedFrameGlowFrame(frame) then
    return false
  end

  return UnitTokensAreSame(frame.__unit, "target")
end

function UFFrameGlow.HideTargetHighlight(frame)
  if frame.__puiTargetHighlight then
    UFFrameGlow.HideBorderHighlight(frame.__puiTargetHighlight)
  end

  frame.__puiTargetHighlightShown = false
  frame.__puiTargetHighlightEdge = nil
end

function UFFrameGlow.UpdateTargetHighlight(frame)
  if not ShouldShowTargetGlow(frame) then
    if frame.__puiTargetHighlightShown == true then
      UFFrameGlow.HideTargetHighlight(frame)
    end
    return
  end

  local glow = frame.__puiTargetHighlight
  local edge = GetTargetBorderSize()

  if edge <= 0 then
    UFFrameGlow.HideTargetHighlight(frame)
    return
  end

  if glow.__puiPositionReady ~= true
    or glow.__puiForcePositionRefresh == true
    or glow.__puiLogicalEdge ~= edge
  then
    UFFrameGlow.PositionBorderHighlight(frame, glow, edge, UFFrameGlow.GetLayerLevelOffset("target"))
  end

  if frame.__puiTargetHighlightShown == true
    and frame.__puiTargetHighlightEdge == edge
    and glow.__puiBorderShown == true
  then
    return
  end

  frame.__puiTargetHighlightShown = true
  frame.__puiTargetHighlightEdge = edge

  UFFrameGlow.ShowPreparedBorderHighlight(glow, 1, 1, 1, 0.95)
end

local function TargetGlow_Refresh()
  for frame in pairs(TargetGlowFrames) do
    UFFrameGlow.UpdateTargetHighlight(frame)
  end
end

local function QueueTargetGlowRosterRefresh()
  if InCombatLockdown() then
    if TargetGlowRosterTimer then
      return
    end
  elseif TargetGlowRosterTimer then
    TargetGlowRosterTimer:Cancel()
  end

  TargetGlowRosterTimer = C_Timer.NewTimer(0, function()
    TargetGlowRosterTimer = nil
    TargetGlow_Refresh()
  end)
end

local function TargetGlow_OnEvent(_, event)
  if event == "GROUP_ROSTER_UPDATE" then
    QueueTargetGlowRosterRefresh()
    return
  end

  TargetGlow_Refresh()
end

local function HasTargetGlowFrames()
  for _ in pairs(TargetGlowFrames) do
    return true
  end

  return false
end

TargetGlow_OnEvent = P:Def("TargetGlow_OnEvent", TargetGlow_OnEvent)
TargetGlowDriver:SetScript("OnEvent", TargetGlow_OnEvent)

local function EnsureFrameGlowDriver()
  local driver = TargetGlowDriver
  driver:RegisterEvent("PLAYER_TARGET_CHANGED")
  driver:RegisterEvent("GROUP_ROSTER_UPDATE")
  driver:RegisterEvent("PLAYER_ENTERING_WORLD")

  return driver
end

local function RegisterTargetGlowFrame(frame)
  if not TargetGlowFrames[frame] then
    TargetGlowFrames[frame] = true
    EnsureFrameGlowDriver()
  end

  UFFrameGlow.UpdateTargetHighlight(frame)
end

local function UnregisterTargetGlowFrame(frame)
  TargetGlowFrames[frame] = nil

  if frame.__puiTargetHighlightShown == true then
    UFFrameGlow.HideTargetHighlight(frame)
  end

  if not HasTargetGlowFrames() then
    TargetGlowDriver:UnregisterAllEvents()

    if TargetGlowRosterTimer then
      TargetGlowRosterTimer:Cancel()
      TargetGlowRosterTimer = nil
    end
  end
end

local function TargetGlowFrame_OnShow(frame)
  if not IsGroupedFrameGlowFrame(frame) then
    return
  end

  if GetTargetBorderSize() > 0 then
    RegisterTargetGlowFrame(frame)
  else
    UnregisterTargetGlowFrame(frame)
  end
end

local function TargetGlowFrame_OnHide(frame)
  UnregisterTargetGlowFrame(frame)
end

function UFFrameGlow.ConstructTargetHighlight(frame)
  if not IsGroupedFrameGlowFrame(frame) then
    return nil
  end

  local glow = frame.__puiTargetHighlight or UFFrameGlow.EnsureSharedBorderHighlight(frame, "__puiTargetHighlight", __PUI_SHARED_TARGET_BORDER_SIZE)
  local edge = GetTargetBorderSize()

  if edge > 0 then
    UFFrameGlow.PositionBorderHighlight(frame, glow, edge, UFFrameGlow.GetLayerLevelOffset("target"))
  end

  if frame.__puiTargetGlowLifecycleHooked ~= true then
    frame.__puiTargetGlowLifecycleHooked = true
    frame:HookScript("OnShow", TargetGlowFrame_OnShow)
    frame:HookScript("OnHide", TargetGlowFrame_OnHide)
  end

  if frame:IsVisible() and edge > 0 then
    RegisterTargetGlowFrame(frame)
  else
    UnregisterTargetGlowFrame(frame)
  end

  return glow
end

function UFFrameGlow.DisableTargetHighlight(frame)
  UnregisterTargetGlowFrame(frame)
  UFFrameGlow.HideTargetHighlight(frame)
end

function UFFrameGlow.UpdateSharedTargetHighlight(frame)
  if not IsGroupedFrameGlowFrame(frame) then
    UFFrameGlow.DisableTargetHighlight(frame)
    return
  end

  UFFrameGlow.ConstructTargetHighlight(frame)
end






  ClampBorderSize = P:Def("ClampBorderSize", ClampBorderSize)
  GetTargetBorderSize = P:Def("GetTargetBorderSize", GetTargetBorderSize)
  ScaleBorderSize = P:Def("ScaleBorderSize", ScaleBorderSize)
  UFFrameGlow.InvalidateAnchorCache = P:Def("UFFrameGlow.InvalidateAnchorCache", UFFrameGlow.InvalidateAnchorCache)
  RefreshBottomAnchor = P:Def("RefreshBottomAnchor", RefreshBottomAnchor)
  UFFrameGlow.ShowPreparedBorderHighlight = P:Def("UFFrameGlow.ShowPreparedBorderHighlight", UFFrameGlow.ShowPreparedBorderHighlight)
  UFFrameGlow.PositionBorderHighlight = P:Def("UFFrameGlow.PositionBorderHighlight", UFFrameGlow.PositionBorderHighlight)
  UFFrameGlow.EnsureSharedBorderHighlight = P:Def("UFFrameGlow.EnsureSharedBorderHighlight", UFFrameGlow.EnsureSharedBorderHighlight)
  UFFrameGlow.GetBorderSize = P:Def("UFFrameGlow.GetBorderSize", UFFrameGlow.GetBorderSize)
  UFFrameGlow.GetLayerLevelOffset = P:Def("UFFrameGlow.GetLayerLevelOffset", UFFrameGlow.GetLayerLevelOffset)
  UFFrameGlow.HideBorderHighlight = P:Def("UFFrameGlow.HideBorderHighlight", UFFrameGlow.HideBorderHighlight)
  IsGroupedFrameGlowFrame = P:Def("IsGroupedFrameGlowFrame", IsGroupedFrameGlowFrame)
  UFFrameGlow.HideTargetHighlight = P:Def("UFFrameGlow.HideTargetHighlight", UFFrameGlow.HideTargetHighlight)
  UFFrameGlow.UpdateTargetHighlight = P:Def("UFFrameGlow.UpdateTargetHighlight", UFFrameGlow.UpdateTargetHighlight)
  TargetGlow_Refresh = P:Def("TargetGlow_Refresh", TargetGlow_Refresh)
  QueueTargetGlowRosterRefresh = P:Def("QueueTargetGlowRosterRefresh", QueueTargetGlowRosterRefresh)
  EnsureFrameGlowDriver = P:Def("EnsureFrameGlowDriver", EnsureFrameGlowDriver)
  RegisterTargetGlowFrame = P:Def("RegisterTargetGlowFrame", RegisterTargetGlowFrame)
  UnregisterTargetGlowFrame = P:Def("UnregisterTargetGlowFrame", UnregisterTargetGlowFrame)
  UFFrameGlow.ConstructTargetHighlight = P:Def("UFFrameGlow.ConstructTargetHighlight", UFFrameGlow.ConstructTargetHighlight)
  UFFrameGlow.DisableTargetHighlight = P:Def("UFFrameGlow.DisableTargetHighlight", UFFrameGlow.DisableTargetHighlight)
  UFFrameGlow.UpdateSharedTargetHighlight = P:Def("UFFrameGlow.UpdateSharedTargetHighlight", UFFrameGlow.UpdateSharedTargetHighlight)
  UnitTokensAreSame = P:Def("UnitTokensAreSame", UnitTokensAreSame)
  ShouldShowTargetGlow = P:Def("ShouldShowTargetGlow", ShouldShowTargetGlow)
  HasTargetGlowFrames = P:Def("HasTargetGlowFrames", HasTargetGlowFrames)
  TargetGlowFrame_OnShow = P:Def("TargetGlowFrame_OnShow", TargetGlowFrame_OnShow)
  TargetGlowFrame_OnHide = P:Def("TargetGlowFrame_OnHide", TargetGlowFrame_OnHide)



