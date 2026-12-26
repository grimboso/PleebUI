
-- File: PUI_UF_CastBar_Layout.lua
-- Purpose: Shared castbar layout, anchoring, sizing, textures, and fonts.


local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace


local CastBar = ns.Modules.CastBar
local BarWidget = ns.BarWidget

local _G = _G
local UIParent = UIParent
local math_max = math.max

local Round = ns.Pixel.Round

local function CB_SetCastbarElementEnabled(bar, enabled)
  local frame = bar.__puiUnitFrame

  if enabled and not frame:IsElementEnabled("Castbar") then
    frame:EnableElement("Castbar")
  elseif not enabled and frame:IsElementEnabled("Castbar") then
    frame:DisableElement("Castbar")
  end
end

function CastBar.SetTimeTextAnchors(bar, cfg)
  local timeConfig = cfg.timeText
  local anchor = timeConfig.anchor
  local align = anchor:find("LEFT") and "LEFT" or "RIGHT"
  local x, y = Round(timeConfig.offX), Round(timeConfig.offY)
  local timeText = bar.timeText
  timeText:ClearAllPoints()
  timeText:SetJustifyH(align)

  if not bar.__puiCraftBatchTimeTextEnabled then
    timeText:SetPoint(anchor, bar.status, anchor, x, y)
    return
  end

  local batchText = bar.craftBatchTimeText
  batchText:ClearAllPoints()
  batchText:SetJustifyH(align)
  if align == "LEFT" then
    timeText:SetPoint(anchor, bar.status, anchor, x, y)
    batchText:SetPoint("LEFT", timeText, "RIGHT", Round(4), 0)
  else
    batchText:SetPoint(anchor, bar.status, anchor, x, y)
    timeText:SetPoint("RIGHT", batchText, "LEFT", -Round(4), 0)
  end
end

function CastBar:UpdateUnitLayout(unit, resolvedConfig, overrideBar, presentation)
  local bar = overrideBar or self:GetBar(unit)
  if not bar then
    return
  end

  local cfg = resolvedConfig or self:GetUnitConfig(unit)

  bar.__puiState.cfg = cfg
  bar.__puiState.unit = unit

  if self.db.profile.enabled == false or cfg.enabled == false then
    if presentation ~= true then
      CB_SetCastbarElementEnabled(bar, false)
    end
    bar:Hide()
    return
  end

  if presentation ~= true then
    CB_SetCastbarElementEnabled(bar, true)
  end

  local isBoss = unit:match("^boss%d") ~= nil

  local Empower = ns.PUICastBarEmpower
  Empower:ApplyConfig(bar, bar.status, cfg)
  Empower:UpdatePipColors(bar.status)

  local width = math_max(Round(1), Round(cfg.width))
  local height = math_max(Round(1), Round(cfg.height))
  local showIcon = (cfg.showIcon ~= false)
  local iconGap = showIcon and Round(6) or 0
  local iconSize = showIcon and math_max(Round(1), Round(cfg.iconSize or height)) or 0
  local statusHost = bar.status

  bar:SetSize(width, height)
  bar.status:ClearAllPoints()

  if showIcon then
    bar.status:SetPoint("TOPLEFT", bar, "TOPLEFT", iconSize + iconGap, 0)
    bar.status:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, 0)
    bar.icon:Show()
    bar.icon:SetSize(iconSize, iconSize)
    bar.icon:ClearAllPoints()
    bar.icon:SetPoint("LEFT", bar, "LEFT", 0, 0)
  else
    bar.status:SetAllPoints(bar)
    bar.icon:Hide()
    bar.icon:SetSize(Round(1), Round(1))
    bar.icon:ClearAllPoints()
    bar.icon:SetPoint("LEFT", bar, "LEFT", 0, 0)
  end

  CastBar.ApplyBorder(statusHost, cfg)

  local offsetX = Round(cfg.offsetX)
  local offsetY = Round(cfg.offsetY)

  bar:ClearAllPoints()

  if cfg.userMoved and not isBoss then
    bar:SetPoint("CENTER", UIParent, "CENTER", offsetX, offsetY)
  else
    local anchorFrame = cfg.relativeTo and _G[cfg.relativeTo]
      or cfg.attachToUF ~= false and bar.__puiUnitFrame
      or UIParent
    bar:SetPoint(cfg.point, anchorFrame, cfg.relativePoint, offsetX, offsetY)
  end

  local texture = BarWidget.ResolveStatusBarTexture(cfg.texture)
  bar.__puiNormalTexture = texture

  if unit == "player" then
    if cfg.instantCastTexture ~= "" then
      bar.__puiInstantTexture = BarWidget.ResolveStatusBarTexture(cfg.instantCastTexture)
    else
      bar.__puiInstantTexture = texture
    end

    ns.Pixel.SetStatusBarTexture(bar.instantStatus, bar.__puiInstantTexture)
    bar.instantStatus:SetReverseFill(cfg.reverseFill == true)
    bar.instantOverlay:SetTexture(BarWidget.ResolveStatusBarTexture(cfg.instantCastOverlayTexture))
    bar.instantOverlay:SetAlpha(ns.Util.Clamp(cfg.instantCastOverlayAlpha, 0, 1))
    bar.__puiInstantAlpha = ns.Util.Clamp(cfg.instantCastAlpha, 0.10, 1)
    bar.__puiInstantShowSpellName = cfg.__puiShowSpellName ~= false
    bar.__puiInstantShowIcon = cfg.showIcon ~= false
    bar.__puiInstantUseOverlay = cfg.instantCastUseOverlay ~= false

    if cfg.instantCastFillMode == "FILL" then
      bar.__puiInstantTimerDirection = Enum.StatusBarTimerDirection.ElapsedTime
    else
      bar.__puiInstantTimerDirection = Enum.StatusBarTimerDirection.RemainingTime
    end
  end

  ns.Pixel.SetStatusBarTexture(bar.status, texture)
  bar.status:SetReverseFill(cfg.reverseFill == true)

  bar.status.timeToHold = cfg.timeToHold

  if cfg.showSpark == false then
    bar.spark:Hide()
  else
    local tex = bar.status:GetStatusBarTexture()
    bar.spark:SetWidth(Round(16))
    bar.spark:SetHeight(Round(bar:GetHeight() * 2))
    bar.spark:ClearAllPoints()
    bar.spark:SetPoint("CENTER", tex, "RIGHT", 0, 0)
    bar.spark:Show()
  end

  local bgR, bgG, bgB, bgA = ns.Util.UnpackColor(cfg.bgColor)
  bar.bg:SetColorTexture(bgR, bgG, bgB, bgA)

  local testColor = presentation == true and bar.__puiTestColor or nil
  local statusR, statusG, statusB, statusA

  if testColor then
    statusR, statusG, statusB, statusA = ns.Util.UnpackColor(testColor)
  else
    statusR, statusG, statusB, statusA = CastBar.GetBaseCastColor(unit, cfg)
  end

  bar.status:SetStatusBarColor(statusR, statusG, statusB, statusA)

  if unit ~= "player" and bar.status.__puiActiveUnit then
    CastBar.UpdateInterruptShield(bar, unit, cfg)
    CastBar.UpdateImportantGlow(bar, unit, cfg)
  end

  if unit == "player" then
    bar.instantStatus:SetStatusBarColor(statusR, statusG, statusB, bar.__puiInstantAlpha)
  end

  do
    local fontKey = cfg.text.fontKey
    if cfg.text.useGlobalFont == true then
      fontKey = nil
    end

    CastBar.SetFont(bar.spellName, fontKey, cfg.text.size, cfg.text.flags)

    local r, g, b, a = ns.Util.UnpackColor(cfg.text.color)
    bar.spellName:SetTextColor(r, g, b, a)

    bar.spellName:ClearAllPoints()
    local anchor = cfg.text.anchor
    local maxNameWidth = math_max(Round(1), Round(cfg.nameMaxWidth))
    bar.spellName:SetWidth(maxNameWidth)
    bar.spellName:SetPoint(anchor, bar.spellNameClip, anchor, 0, 0)

    CastBar.SetFont(bar.targetText, fontKey, cfg.text.size, cfg.text.flags)
    bar.targetText:SetTextColor(r, g, b, a)

    if unit == "player" then
      CastBar.SetFont(bar.instantSpellName, fontKey, cfg.text.size, cfg.text.flags)
      bar.instantSpellName:SetTextColor(r, g, b, a)
      bar.instantSpellName:SetWidth(maxNameWidth)
      bar.instantSpellName:ClearAllPoints()
      bar.instantSpellName:SetPoint(
        anchor,
        bar.instantStatus,
        anchor,
        Round(cfg.text.offX),
        Round(cfg.text.offY)
      )
    end

    if not CastBar.ShouldShowSpellName(cfg) then
      bar.spellName:Hide()
    else
      bar.spellName:Show()
    end

    if anchor:find("RIGHT") then
      bar.spellName:SetJustifyH("RIGHT")
      if unit == "player" then
        bar.instantSpellName:SetJustifyH("RIGHT")
      end
    else
      bar.spellName:SetJustifyH("LEFT")
      if unit == "player" then
        bar.instantSpellName:SetJustifyH("LEFT")
      end
    end
  end

  do
    local fontKey = cfg.timeText.fontKey
    if cfg.timeText.useGlobalFont == true then
      fontKey = nil
    end

    CastBar.SetFont(bar.timeText, fontKey, cfg.timeText.size, cfg.timeText.flags)

    local r, g, b, a = ns.Util.UnpackColor(cfg.timeText.color)
    bar.timeText:SetTextColor(r, g, b, a)

    if unit == "player" then
      CastBar.SetFont(bar.craftBatchTimeText, fontKey, cfg.timeText.size, cfg.timeText.flags)
      bar.craftBatchTimeText:SetTextColor(r, g, b, a)
    end
    CastBar.SetTimeTextAnchors(bar, cfg)

    if not CastBar.ShouldShowCastTime(cfg)
      or (cfg.showRemainingTime == false and cfg.showTotal == false)
    then
      CastBar.StopTimeText(bar)
    elseif bar.__puiInstantCast then
      CastBar.StopTimeText(bar)
    elseif bar.status:IsShown() and not bar.__puiTestState then
      CastBar.StartTimeText(bar)
    else
      bar.__puiTimeTextStopped = nil
      bar.timeText:Show()
    end
  end

  local nameConfig = cfg.text
  local nameAnchor = nameConfig.anchor
  local nameX = Round(nameConfig.offX)
  local nameY = Round(nameConfig.offY)
  local nameClip = bar.spellNameClip

  nameClip:ClearAllPoints()
  nameClip:SetHeight(math_max(Round(1), Round(nameConfig.size * 1.6)))

  local showTime = CastBar.ShouldShowCastTime(cfg)
    and (cfg.showRemainingTime ~= false or cfg.showTotal ~= false)

  if nameAnchor == "LEFT"
    and cfg.timeText.anchor == "RIGHT"
    and showTime
  then
    nameClip:SetPoint("LEFT", statusHost, "LEFT", nameX, nameY)
    nameClip:SetPoint(
      "RIGHT",
      bar.timeText,
      "LEFT",
      -Round(8),
      nameY - Round(cfg.timeText.offY)
    )
  else
    nameClip:SetWidth(math_max(Round(1), Round(cfg.nameMaxWidth)))
    nameClip:SetPoint(nameAnchor, statusHost, nameAnchor, nameX, nameY)
  end

  local targetConfig = cfg.targetText
  local targetAnchor = targetConfig.anchor
  local targetX = Round(targetConfig.offX)
  local targetY = Round(targetConfig.offY)
  local targetText = bar.targetText

  targetText:ClearAllPoints()
  targetText:SetWidth(math_max(Round(1), Round(targetConfig.maxWidth)))

  if targetAnchor == "LEFT" then
    targetText:SetPoint("RIGHT", bar, "LEFT", targetX - Round(6), targetY)
    targetText:SetJustifyH("RIGHT")
  elseif targetAnchor == "TOP" then
    targetText:SetPoint("BOTTOM", bar, "TOP", targetX, targetY + Round(6))
    targetText:SetJustifyH("CENTER")
  elseif targetAnchor == "BOTTOM" then
    targetText:SetPoint("TOP", bar, "BOTTOM", targetX, targetY - Round(6))
    targetText:SetJustifyH("CENTER")
  else
    targetText:SetPoint("LEFT", bar, "RIGHT", targetX + Round(6), targetY)
    targetText:SetJustifyH("LEFT")
  end

  if presentation == true or (bar.status.__puiActiveUnit and not bar.__puiInstantCast) then
    CastBar.UpdateCastTarget(bar, cfg, unit)
  else
    CastBar.ClearCastTarget(bar)
  end

  if unit == "player" then
    self:LayoutPlayerCastbar(bar, unit, cfg, statusHost)
  end

  bar.uninterruptRight:SetSize(Round(16), Round(16))
  bar.uninterruptRight:ClearAllPoints()
  bar.uninterruptRight:SetPoint("RIGHT", bar.status, "RIGHT", Round(18), 0)
  bar.uninterruptRight:SetAtlas("UI-CastingBar-Shield", true)

  bar.uninterruptLeft:SetSize(Round(16), Round(16))
  bar.uninterruptLeft:ClearAllPoints()
  bar.uninterruptLeft:SetPoint("LEFT", bar.status, "LEFT", -Round(18), 0)
  bar.uninterruptLeft:SetAtlas("UI-CastingBar-Shield", true)

  CastBar.ApplyUninterruptTextureMode(bar, cfg)

  bar.status.Delay = cfg.__puiShowDelayText ~= false
    and cfg.__puiShowCastTime ~= false
    and cfg.showRemainingTime ~= false
    and bar.delayText or nil

  if unit == "player" and bar.__puiInstantCast then
    ns.PUICastBarPlayerInstant:ApplyVisualState(bar)
  end
end


function CastBar:UpdateAllLayouts()
  for i = 1, #self.Units do
    local unit = self.Units[i]
    self:UpdateUnitLayout(unit)
  end
end


local P = select(1, ns.Pleebug:DropIn(CastBar, { name = "UnitFrames.CastBar.Layout" }))

  CB_SetCastbarElementEnabled = P:Def("CB_SetCastbarElementEnabled", CB_SetCastbarElementEnabled)
  CastBar.UpdateUnitLayout = P:Def("CastBar.UpdateUnitLayout", CastBar.UpdateUnitLayout)
  CastBar.UpdateAllLayouts = P:Def("CastBar.UpdateAllLayouts", CastBar.UpdateAllLayouts)

