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

-- oUF Mouseover element for UnitFrames tooltip and highlight handling.

ns.UFMouseover = ns.UFMouseover or {}

local UFMouseover = ns.UFMouseover
P = ns.Pleebug:DropIn(UFMouseover, { name = "UnitFrames.Mouseover" })
local GameTooltip = _G.GameTooltip
local GameTooltip_SetDefaultAnchor = _G.GameTooltip_SetDefaultAnchor
local __PUI_SHARED_MOUSEOVER_FRAME_GLOW_SIZE = 3
local __PUI_MOUSEOVER_FRAME_GLOW_LEVEL = 40
local MouseoverRuntimeConfig = nil

local function Mouseover_SuppressGroupQuestLine(tooltip)
  if tooltip == GameTooltip then
    return true
  end
end

_G.TooltipDataProcessor.AddLinePreCall(_G.Enum.TooltipDataLineType.QuestPlayer, Mouseover_SuppressGroupQuestLine)

local function BuildMouseoverRuntimeConfig()
  local db = ns.UnitFrames.db.profile
  return {
    tooltipsEnabled = db.enableMouseoverTooltips ~= false,
    highlightEnabled = db.enableMouseoverHighlight ~= false,
    highlightMode = db.mouseoverHighlightMode,
    highlightStrength = db.mouseoverHighlightStrength,
    borderSize = db.mouseoverHighlightBorderSize,
  }
end

local function EnsureMouseoverRuntimeConfig()
  if not MouseoverRuntimeConfig then
    MouseoverRuntimeConfig = BuildMouseoverRuntimeConfig()
  end

  return MouseoverRuntimeConfig
end

function UFMouseover.InvalidateRuntimeConfigCache()
  MouseoverRuntimeConfig = nil
end

local function PositionMouseoverTexture(frame, texture)
  local health = frame.Health
  local fill = health:GetStatusBarTexture()
  if texture.__puiCachedHealthAnchor == health and texture.__puiCachedFillAnchor == fill then
    return
  end

  texture:ClearAllPoints()
  texture:SetPoint("TOPLEFT", health, "TOPLEFT", 0, 0)
  texture:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", 0, 0)

  texture.__puiCachedHealthAnchor = health
  texture.__puiCachedFillAnchor = fill
  texture.__puiPositionReady = true
end

function UFMouseover.HideSharedMouseoverHighlight(frame)
  if frame.__puiMouseoverActive ~= true
    and frame.__puiMouseoverTextureShown ~= true
    and frame.__puiMouseoverFrameGlowShown ~= true
  then
    return
  end

  local highlight = frame.__puiMouseoverHighlight
  if not highlight then
    frame.__puiIsMouseover = false
    frame.__puiMouseoverActive = false
    frame.__puiMouseoverTextureShown = false
    frame.__puiMouseoverFrameGlowShown = false
    frame.__puiMouseoverMode = nil
    frame.__puiMouseoverStrength = nil
    frame.__puiMouseoverShowTexture = nil
    frame.__puiMouseoverShowFrameGlow = nil
    return
  end

  local texture = highlight.Texture
  if texture and frame.__puiMouseoverTextureShown == true then
    texture:Hide()
  end

  local frameGlow = highlight.FrameGlow
  if frameGlow and frame.__puiMouseoverFrameGlowShown == true then
    frameGlow.__puiBorderShown = false
    if frameGlow:IsShown() then
      frameGlow:Hide()
    end
  end

  frame.__puiIsMouseover = false
  frame.__puiMouseoverActive = false
  frame.__puiMouseoverTextureShown = false
  frame.__puiMouseoverFrameGlowShown = false
  frame.__puiMouseoverMode = nil
  frame.__puiMouseoverStrength = nil
  frame.__puiMouseoverShowTexture = nil
  frame.__puiMouseoverShowFrameGlow = nil
end

function UFMouseover.EnsureSharedMouseoverHighlight(frame)
  if frame.__puiMouseoverHighlight then
    return frame.__puiMouseoverHighlight
  end

  local highlight = {}
  frame.__puiMouseoverHighlight = highlight
  return highlight
end

local function EnsureSharedMouseoverTexture(frame, highlight)
  if highlight.Texture then
    return highlight.Texture
  end

  local texture = frame.TextureParent:CreateTexture(nil, "ARTWORK", nil, 1)
  texture:SetTexture("Interface\\Buttons\\WHITE8x8")
  texture:Hide()
  highlight.Texture = texture

  return texture
end

local function EnsureSharedMouseoverFrameGlow(frame, highlight)
  if highlight.FrameGlow then
    return highlight.FrameGlow
  end

  local frameGlow = UFFrameGlow.EnsureSharedBorderHighlight(frame, "__puiMouseoverFrameGlow", __PUI_SHARED_MOUSEOVER_FRAME_GLOW_SIZE)
  highlight.FrameGlow = frameGlow
  return frameGlow
end

local function WarmMouseoverHighlight(frame)
  local cfg = MouseoverRuntimeConfig or EnsureMouseoverRuntimeConfig()
  if cfg.highlightEnabled ~= true then
    return
  end

  local mode = cfg.highlightMode
  local highlight = UFMouseover.EnsureSharedMouseoverHighlight(frame)
  if mode == "BORDER" or mode == "BOTH" then
    PositionMouseoverTexture(frame, EnsureSharedMouseoverTexture(frame, highlight))
  end

  if mode == "FRAME" or mode == "BOTH" then
    local frameGlow = EnsureSharedMouseoverFrameGlow(frame, highlight)
    UFFrameGlow.PositionBorderHighlight(frame, frameGlow, cfg.borderSize, __PUI_MOUSEOVER_FRAME_GLOW_LEVEL)
  end
end

local function Mouseover_UpdateUnitTooltip(self)
  local unit = self.__unit
  if GameTooltip:IsForbidden() or type(unit) ~= "string" or unit == "" then
    self.UpdateTooltip = nil
    return false
  end

  GameTooltip_SetDefaultAnchor(GameTooltip, self)
  if GameTooltip:SetUnit(unit) then
    self.UpdateTooltip = Mouseover_UpdateUnitTooltip
    return true
  end

  self.UpdateTooltip = nil
  return false
end

local function Mouseover_HideUnitTooltip(self)
  self.UpdateTooltip = nil

  if self.__puiUnitTooltipActive == true and not GameTooltip:IsForbidden() then
    GameTooltip:Hide()
  end

  self.__puiUnitTooltipActive = false
end

local function Mouseover_OnEnter(self)
  self.__puiIsMouseover = true

  local cfg = MouseoverRuntimeConfig or EnsureMouseoverRuntimeConfig()
  if cfg.tooltipsEnabled == true then
    if Mouseover_UpdateUnitTooltip(self) then
      self.__puiUnitTooltipActive = true
    else
      Mouseover_HideUnitTooltip(self)
    end
  else
    Mouseover_HideUnitTooltip(self)
  end

  if cfg.highlightEnabled ~= true then
    return
  end

  local mode = cfg.highlightMode
  local strength = cfg.highlightStrength
  local borderSize = cfg.borderSize
  local showTexture = mode == "BORDER" or mode == "BOTH"
  local showFrameGlow = mode == "FRAME" or mode == "BOTH"
  local highlight = self.__puiMouseoverHighlight

  if not highlight then
    return
  end

  if self.__puiMouseoverActive == true
    and self.__puiMouseoverMode == mode
    and self.__puiMouseoverStrength == strength
    and self.__puiMouseoverBorderSize == borderSize
    and self.__puiMouseoverShowTexture == showTexture
    and self.__puiMouseoverShowFrameGlow == showFrameGlow
  then
    return
  end

  local texture = highlight.Texture
  if texture then
    if showTexture then
      texture:SetVertexColor(1.0, 0.96, 0.78, strength * 0.30)
      texture:Show()
      self.__puiMouseoverTextureShown = true
    elseif self.__puiMouseoverTextureShown == true then
      texture:Hide()
      self.__puiMouseoverTextureShown = false
    end
  end

  local frameGlow = highlight.FrameGlow
  if frameGlow then
    if showFrameGlow then
      if frameGlow.__puiForcePositionRefresh == true then
        UFFrameGlow.PositionBorderHighlight(self, frameGlow, borderSize, __PUI_MOUSEOVER_FRAME_GLOW_LEVEL)
      end

      UFFrameGlow.ShowPreparedBorderHighlight(frameGlow, 1.0, 0.96, 0.78, strength * 0.85)
      self.__puiMouseoverFrameGlowShown = true
    elseif self.__puiMouseoverFrameGlowShown == true then
      UFFrameGlow.HideBorderHighlight(frameGlow)
      self.__puiMouseoverFrameGlowShown = false
    end
  end

  self.__puiMouseoverActive = true
  self.__puiMouseoverMode = mode
  self.__puiMouseoverStrength = strength
  self.__puiMouseoverBorderSize = borderSize
  self.__puiMouseoverShowTexture = showTexture
  self.__puiMouseoverShowFrameGlow = showFrameGlow
end

local function Mouseover_OnLeave(self)
  self.__puiIsMouseover = false

  Mouseover_HideUnitTooltip(self)

  local highlight = self.__puiMouseoverHighlight
  if highlight then
    local texture = highlight.Texture
    if texture and self.__puiMouseoverTextureShown == true then
      texture:Hide()
    end

    local frameGlow = highlight.FrameGlow
    if frameGlow and self.__puiMouseoverFrameGlowShown == true then
      UFFrameGlow.HideBorderHighlight(frameGlow)
    end
  end

  self.__puiMouseoverActive = false
  self.__puiMouseoverTextureShown = false
  self.__puiMouseoverFrameGlowShown = false
  self.__puiMouseoverMode = nil
  self.__puiMouseoverStrength = nil
  self.__puiMouseoverShowTexture = nil
  self.__puiMouseoverShowFrameGlow = nil
end

function UFMouseover.ApplyScripts(frame)
  if frame.__puiMouseoverScriptsHooked ~= true then
    frame:HookScript("OnEnter", Mouseover_OnEnter)
    frame:HookScript("OnLeave", Mouseover_OnLeave)
    frame.__puiMouseoverScriptsHooked = true
  end

  WarmMouseoverHighlight(frame)
end

function UFMouseover.RefreshFrame(frame)
  local wasMouseover = frame.__puiIsMouseover == true

  UFMouseover.ApplyScripts(frame)
  UFMouseover.HideSharedMouseoverHighlight(frame)

  if wasMouseover then
    Mouseover_OnEnter(frame)
  end
end

  BuildMouseoverRuntimeConfig = P:Def("BuildMouseoverRuntimeConfig", BuildMouseoverRuntimeConfig)
  EnsureMouseoverRuntimeConfig = P:Def("EnsureMouseoverRuntimeConfig", EnsureMouseoverRuntimeConfig)
  UFMouseover.InvalidateRuntimeConfigCache = P:Def("UFMouseover.InvalidateRuntimeConfigCache", UFMouseover.InvalidateRuntimeConfigCache)
  UFMouseover.ApplyScripts = P:Def("UFMouseover.ApplyScripts", UFMouseover.ApplyScripts)
  UFMouseover.RefreshFrame = P:Def("UFMouseover.RefreshFrame", UFMouseover.RefreshFrame)
  PositionMouseoverTexture = P:Def("PositionMouseoverTexture", PositionMouseoverTexture)
  UFMouseover.HideSharedMouseoverHighlight = P:Def("UFMouseover.HideSharedMouseoverHighlight", UFMouseover.HideSharedMouseoverHighlight)
  UFMouseover.EnsureSharedMouseoverHighlight = P:Def("UFMouseover.EnsureSharedMouseoverHighlight", UFMouseover.EnsureSharedMouseoverHighlight)
  EnsureSharedMouseoverTexture = P:Def("EnsureSharedMouseoverTexture", EnsureSharedMouseoverTexture)
  EnsureSharedMouseoverFrameGlow = P:Def("EnsureSharedMouseoverFrameGlow", EnsureSharedMouseoverFrameGlow)
  Mouseover_UpdateUnitTooltip = P:Def("Mouseover_UpdateUnitTooltip", Mouseover_UpdateUnitTooltip)
  Mouseover_HideUnitTooltip = P:Def("Mouseover_HideUnitTooltip", Mouseover_HideUnitTooltip)
  Mouseover_OnEnter = P:Def("Mouseover_OnEnter", Mouseover_OnEnter)
  Mouseover_OnLeave = P:Def("Mouseover_OnLeave", Mouseover_OnLeave)
  WarmMouseoverHighlight = P:Def("WarmMouseoverHighlight", WarmMouseoverHighlight)

-- PleebUI styling for the oUF ThreatIndicator element.

local UFThreat = {}
ns.UFThreat = UFThreat
P = ns.Pleebug:DropIn(UFThreat, { name = "UnitFrames.Threat" })

local __PUI_SHARED_THREAT_BORDER_SIZE = 3
local __PUI_SHARED_THREAT_FRAME_GLOW_SIZE = 3

function UFThreat.GetThreatConfigForFrame(frame)
  local module = frame.__puiGroupKind == "party" and ns.Modules.PartyFrames or ns.Modules.RaidFrames
  return module.db.profile.threatIndicator
end

function UFThreat.HideThreatHighlight(frame)
  if frame.__puiThreatHighlightShown == false then
    return
  end

  local threat = frame.ThreatIndicator
  UFFrameGlow.HideBorderHighlight(threat.BorderGlow)
  UFFrameGlow.HideBorderHighlight(threat.MainGlow)
  frame.__puiThreatHighlightShown = false
end

function UFThreat.Construct(frame)
  local threat = CreateFrame("Frame", nil, frame)
  threat:SetAllPoints(frame)
  threat:EnableMouse(false)
  threat:Hide()
  threat.PostUpdate = UFThreat.PostUpdate
  threat.BorderGlow = UFFrameGlow.EnsureSharedBorderHighlight(frame, "__puiThreatHighlight", __PUI_SHARED_THREAT_BORDER_SIZE)
  threat.MainGlow = UFFrameGlow.EnsureSharedBorderHighlight(frame, "__puiThreatFrameGlow", __PUI_SHARED_THREAT_FRAME_GLOW_SIZE)

  frame.ThreatIndicator = threat
  return threat
end

function UFThreat.Configure(frame)
  local cfg = UFThreat.GetThreatConfigForFrame(frame)
  local threat = frame.ThreatIndicator
  frame.__puiThreatConfig = cfg

  if cfg.enabled == false or cfg.borderSize <= 0 then
    frame.__puiThreatShowBorderGlow = false
    frame.__puiThreatShowFrameGlow = false

    if frame:IsElementEnabled("ThreatIndicator") then
      frame:DisableElement("ThreatIndicator")
    end

    UFThreat.HideThreatHighlight(frame)
    return threat
  end

  local style = cfg.style
  local edge = cfg.borderSize
  local level = UFFrameGlow.GetLayerLevelOffset("threat")
  local showBorderGlow = style == "BORDER_GLOW" or style == "BOTH"
  local showFrameGlow = style == "FRAME_GLOW" or style == "BOTH"
  local presentationChanged = frame.__puiThreatShowBorderGlow ~= showBorderGlow
    or frame.__puiThreatShowFrameGlow ~= showFrameGlow
    or frame.__puiThreatBorderSize ~= edge
    or frame.__puiThreatLevelOffset ~= level

  frame.__puiThreatShowBorderGlow = showBorderGlow
  frame.__puiThreatShowFrameGlow = showFrameGlow
  frame.__puiThreatBorderSize = edge
  frame.__puiThreatLevelOffset = level

  if presentationChanged then
    frame.__puiThreatColorObject = nil
  end

  if showBorderGlow and (threat.BorderGlow.__puiPositionReady ~= true
    or threat.BorderGlow.__puiForcePositionRefresh == true
    or threat.BorderGlow.__puiLogicalEdge ~= edge
    or threat.BorderGlow.__puiCachedLevelOffset ~= level)
  then
    UFFrameGlow.PositionBorderHighlight(frame, threat.BorderGlow, edge, level)
  end

  if showFrameGlow and (threat.MainGlow.__puiPositionReady ~= true
    or threat.MainGlow.__puiForcePositionRefresh == true
    or threat.MainGlow.__puiLogicalEdge ~= edge
    or threat.MainGlow.__puiCachedLevelOffset ~= level)
  then
    UFFrameGlow.PositionBorderHighlight(frame, threat.MainGlow, edge, level)
  end

  if not showBorderGlow then
    UFFrameGlow.HideBorderHighlight(threat.BorderGlow)
  end

  if not showFrameGlow then
    UFFrameGlow.HideBorderHighlight(threat.MainGlow)
  end

  threat.feedbackUnit = nil

  if not frame:IsElementEnabled("ThreatIndicator") and not frame:IsElementPaused("ThreatIndicator") then
    frame:EnableElement("ThreatIndicator")
  end

  return threat
end

function UFThreat.PostUpdate(self, unit, status, color)
  local frame = self.__owner
  local cfg = frame.__puiThreatConfig
  -- The element runs once before its first Configure.
  if not cfg or cfg.enabled == false or not color then
    UFThreat.HideThreatHighlight(frame)
    return
  end

  local border = self.BorderGlow
  local glow = self.MainGlow
  local showBorderGlow = frame.__puiThreatShowBorderGlow == true
  local showFrameGlow = frame.__puiThreatShowFrameGlow == true
  local edge = frame.__puiThreatBorderSize
  local level = frame.__puiThreatLevelOffset

  local borderNeedsPosition = showBorderGlow
    and (border.__puiPositionReady ~= true
      or border.__puiForcePositionRefresh == true
      or border.__puiLogicalEdge ~= edge
      or border.__puiCachedLevelOffset ~= level)
  local glowNeedsPosition = showFrameGlow
    and (glow.__puiPositionReady ~= true
      or glow.__puiForcePositionRefresh == true
      or glow.__puiLogicalEdge ~= edge
      or glow.__puiCachedLevelOffset ~= level)

  if frame.__puiThreatHighlightShown == true
    and frame.__puiThreatColorObject == color
    and not borderNeedsPosition
    and not glowNeedsPosition
  then
    return
  end

  frame.__puiThreatColorObject = color
  local r, g, b = color:GetRGB()

  if showBorderGlow then
    if borderNeedsPosition then
      UFFrameGlow.PositionBorderHighlight(frame, border, edge, level)
    end
    UFFrameGlow.ShowPreparedBorderHighlight(border, r, g, b, 0.95)
  else
    UFFrameGlow.HideBorderHighlight(border)
  end

  if showFrameGlow then
    if glowNeedsPosition then
      UFFrameGlow.PositionBorderHighlight(frame, glow, edge, level)
    end
    UFFrameGlow.ShowPreparedBorderHighlight(glow, r, g, b, 0.95)
  else
    UFFrameGlow.HideBorderHighlight(glow)
  end

  frame.__puiThreatHighlightShown = true
end

function UFThreat.Refresh(frame)
  local threat = UFThreat.Configure(frame)
  if frame:IsElementEnabled("ThreatIndicator") and not frame:IsElementPaused("ThreatIndicator") then
    threat:ForceUpdate()
  end
end

UFThreat.GetThreatConfigForFrame = P:Def("UFThreat.GetThreatConfigForFrame", UFThreat.GetThreatConfigForFrame)
UFThreat.HideThreatHighlight = P:Def("UFThreat.HideThreatHighlight", UFThreat.HideThreatHighlight)
UFThreat.Construct = P:Def("UFThreat.Construct", UFThreat.Construct)
UFThreat.Configure = P:Def("UFThreat.Configure", UFThreat.Configure)
UFThreat.PostUpdate = P:Def("UFThreat.PostUpdate", UFThreat.PostUpdate)
UFThreat.Refresh = P:Def("UFThreat.Refresh", UFThreat.Refresh)
