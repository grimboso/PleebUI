local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local CastBar = ns.Modules.CastBar
local Theme = ns.Theme
local FrameUtil = ns.FrameUtil

local CreateFrame = CreateFrame

local Round = ns.Pixel.Round

CastBar.SIZE_FIELDS = {
  width = { name = "Width (bar + icon)", quickName = "Width", min = 80, max = 800 },
  height = { name = "Height", min = 6, max = 80 },
}


local function CB_RefreshTestMode()
  local testMode = ns.TestMode
  if testMode:IsActive() then
    testMode:Refresh("unitframes", "castbar-mover", "uf.castbars")
  end
end

local function CB_SetFont(fs, fontKey, size, flags)
  ns.Theme.SetRuntimeFont(fs, ns.OptionsUtil.FetchFontPath(fontKey), Theme.ResolveFontSize(size, "unitFrames"), flags)
end

local function CB_ApplyBorder(frame, cfg)
  local thickness = Round(cfg.borderSize * ns.Pixel.GetOnePixel())

  if not frame.border then
    local border = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    border:SetFrameStrata(frame:GetFrameStrata())
    border:SetFrameLevel(frame:GetFrameLevel() + 50)
    frame.border = border
  end

  local border = frame.border

  if thickness <= 0 then
    border:Hide()
    return
  end

  border:Show()
  border:ClearAllPoints()
  border:SetPoint("TOPLEFT", frame, "TOPLEFT", -thickness, thickness)
  border:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", thickness, -thickness)

  -- SetBackdrop ignores a table it already has, so a new thickness needs a new table.
  if border.__puiEdgeSize ~= thickness then
    border.__puiEdgeSize = thickness
    border:SetBackdrop({
      edgeFile = "Interface\\Buttons\\WHITE8X8",
      edgeSize = thickness,
    })
  end
  local color = cfg.borderColor
  border:SetBackdropBorderColor(color[1], color[2], color[3], color[4])
end

local function CB_CreateCastBarFrame(frame, unit, options)
  local holder = CreateFrame("Frame", nil, frame, "BackdropTemplate")
  holder:SetSize(Round(240), Round(20))
  holder:SetFrameStrata(frame:GetFrameStrata())
  holder:SetFrameLevel(frame:GetFrameLevel() + 20)
  holder.__puiIsIdle = true
  holder.__puiUnitFrame = frame
  holder.__puiUnit = unit
  holder.__puiState = {
    unit = unit,
    cfg = CastBar:GetUnitConfig(unit),
  }
  holder:Hide()

  frame.__puiCastbarHolder = holder

  local element = CreateFrame("StatusBar", nil, holder)
  element:SetAllPoints(holder)
  element:SetMinMaxValues(0, 1)
  element:SetValue(0)
  element:SetStatusBarTexture(ns.BarWidget.ResolveStatusBarTexture("Pleebar"))

  holder.status = element

  holder.bg = holder:CreateTexture(nil, "BACKGROUND")
  holder.bg:SetAllPoints(element)
  holder.bg:SetColorTexture(0, 0, 0, 0.40)

  holder.spark = element:CreateTexture(nil, "OVERLAY", nil, 7)
  ns.Pixel.SetTexture(holder.spark, "Interface\\CastingBar\\UI-CastingBar-Spark")
  holder.spark:SetBlendMode("ADD")
  holder.spark:SetWidth(Round(16))
  holder.spark:Hide()

  holder.icon = holder:CreateTexture(nil, "ARTWORK")
  holder.icon:SetSize(Round(20), Round(20))
  holder.icon:SetPoint("LEFT", holder, "LEFT", 0, 0)
  holder.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

  holder.spellNameClip = CreateFrame("Frame", nil, element)
  holder.spellNameClip:SetClipsChildren(true)
  holder.spellNameClip:SetSize(Round(180), Round(24))
  holder.spellNameClip:SetPoint("LEFT", element, "LEFT", Round(6), 0)

  holder.spellName = holder.spellNameClip:CreateFontString(nil, "OVERLAY")
  holder.spellName:SetPoint("LEFT", holder.spellNameClip, "LEFT", 0, 0)
  holder.spellName:SetWidth(Round(180))
  holder.spellName:SetWordWrap(false)
  holder.spellName:SetMaxLines(1)
  holder.spellName:SetJustifyH("LEFT")
  CB_SetFont(holder.spellName, nil, 14, "OUTLINE")

  holder.targetText = holder:CreateFontString(nil, "OVERLAY")
  holder.targetText:SetWidth(Round(160))
  holder.targetText:SetWordWrap(false)
  holder.targetText:SetMaxLines(1)
  holder.targetText:SetJustifyH("LEFT")
  holder.targetText:SetPoint("LEFT", holder, "RIGHT", Round(6), 0)
  CB_SetFont(holder.targetText, nil, 14, "OUTLINE")
  holder.targetText:Hide()

  holder.timeText = element:CreateFontString(nil, "OVERLAY")
  holder.timeText:SetPoint("RIGHT", element, "RIGHT", -Round(6), 0)
  holder.timeText:SetJustifyH("RIGHT")
  CB_SetFont(holder.timeText, nil, 14, "OUTLINE")
  holder.timeTextBinding = CastBar.CreateTimeTextBinding(holder.timeText)

  holder.delayText = element:CreateFontString(nil, "OVERLAY")
  CB_SetFont(holder.delayText, nil, 14, "OUTLINE")
  holder.delayText:Hide()

  holder.messageText = element:CreateFontString(nil, "OVERLAY")
  holder.messageText:SetPoint("CENTER", element, "CENTER", 0, 0)
  holder.messageText:SetJustifyH("CENTER")
  CB_SetFont(holder.messageText, nil, 14, "OUTLINE")
  holder.messageText:Hide()

  holder.stopOverlay = element:CreateTexture(nil, "OVERLAY")
  holder.stopOverlay:SetAllPoints(element)
  holder.stopOverlay:SetColorTexture(1, 0.10, 0.10, 0.00)
  holder.stopOverlay:Hide()

  holder.uninterrupt = CreateFrame("Frame", nil, holder)
  holder.uninterrupt:SetAllPoints(holder)
  holder.uninterrupt:SetAlpha(0)
  holder.uninterrupt:EnableMouse(false)
  holder.uninterrupt:Hide()

  holder.uninterruptLeft = holder.uninterrupt:CreateTexture(nil, "OVERLAY")
  holder.uninterruptLeft:SetSize(Round(16), Round(16))
  holder.uninterruptLeft:SetPoint("LEFT", holder, "LEFT", -Round(18), 0)
  holder.uninterruptLeft:SetAtlas("UI-CastingBar-Shield", true)
  holder.uninterruptLeft:Hide()

  holder.uninterruptRight = holder.uninterrupt:CreateTexture(nil, "OVERLAY")
  holder.uninterruptRight:SetSize(Round(16), Round(16))
  holder.uninterruptRight:SetPoint("RIGHT", holder, "RIGHT", Round(18), 0)
  holder.uninterruptRight:SetAtlas("UI-CastingBar-Shield", true)
  holder.uninterruptRight:Hide()

  element.Icon = holder.icon
  element.Text = holder.spellName
  element.Time = holder.timeText
  element.Shield = holder.uninterrupt
  element.Spark = holder.spark
  element.__puiOwnerBar = holder

  holder.Castbar = element
  frame.Castbar = element

  ns.PUICastBarEmpower:OnCreate(holder, holder, element, unit)

  if unit == "player" then
    CastBar:CreatePlayerCastbarExtras(holder, holder, element, unit)
  end

  if not (options and options.skipMover == true)
    and not unit:match("^boss%d")
  then
    local function SavePosition(mover)
      local cfg = CastBar:GetUnitConfig(unit)
      local x, y = FrameUtil.GetMoverOffsets(mover)

      cfg.offsetX = Round(x)
      cfg.offsetY = Round(y)
      cfg.userMoved = true
    end

    local function IsMoverActive()
      return CastBar.db.profile.enabled ~= false
        and CastBar:GetUnitConfig(unit).enabled ~= false
    end

    FrameUtil:RegisterMover("CastBar_" .. unit, holder, {
      label = "Cast bar: " .. unit,
      moduleKey = "unitFrames",
      moduleLabel = "Unit Frames",
      groupKey = "castbars",
      groupLabel = "Cast bars",
      useOverlayDrag = true,
      optionsString = "unitframes," .. (
        (unit == "target" and "target")
        or (unit == "focus" and "focus")
        or (unit == "pet" and "player,pet")
        or "player"
      ) .. ",castbar",
      overlayBelowFrame = true,
      smartSnap = (
        (unit == "player" and {
          family = "unitFramesPlayer",
          families = { combatBars = true },
          isRuntimeActive = IsMoverActive,
          syncAxis = "WIDTH",
          syncWidthMin = CastBar.SIZE_FIELDS.width.min,
          syncWidthMax = CastBar.SIZE_FIELDS.width.max,
          getSyncWidth = function()
            return CastBar:GetUnitConfig("player").width
          end,
          applySyncWidth = function(width)
            CastBar:GetUnitConfig("player").width = Round(width)
            CastBar:UpdateUnitLayout("player")
            CB_RefreshTestMode()
          end,
        })
        or (unit == "target" and {
          family = "unitFramesTarget",
          isRuntimeActive = IsMoverActive,
        })
        or (unit == "focus" and {
          family = "unitFramesFocus",
          isRuntimeActive = IsMoverActive,
        })
        or (unit == "pet" and {
          family = "unitFramesPet",
          isRuntimeActive = IsMoverActive,
        })
        or nil
      ),
      quickSettings = function()
        local cfg = CastBar:GetUnitConfig(unit)
        local function Refresh()
          CastBar:UpdateUnitLayout(unit)
          CB_RefreshTestMode()
        end

        local controls = {}

        controls[#controls + 1] = {
          type = "slider",
          field = CastBar.SIZE_FIELDS.width,
          commitOnRelease = true,
          get = function() return cfg.width end,
          set = function(value)
            cfg.width = Round(value)
            Refresh()
            FrameUtil.RefreshSmartSnapState("CastBar_" .. unit)
          end,
        }
        controls[#controls + 1] = {
          type = "slider",
          field = CastBar.SIZE_FIELDS.height,
          get = function() return cfg.height end,
          set = function(value)
            cfg.height = Round(value)
            Refresh()
            FrameUtil.RefreshSmartSnapState("CastBar_" .. unit)
          end,
        }
        controls[#controls + 1] = {
          type = "statusbar",
          label = "Texture",
          values = ns.OptionsUtil.BuildStatusbarValues(false),
          get = function() return cfg.texture end,
          set = function(value)
            cfg.texture = value
            Refresh()
          end,
        }
        controls[#controls + 1] = {
          type = "slider",
          field = ns.OptionsUtil.BORDER_SIZE,
          get = function() return cfg.borderSize end,
          set = function(value)
            cfg.borderSize = Round(value)
            Refresh()
          end,
        }
        controls[#controls + 1] = {
          type = "slider",
          field = ns.OptionsUtil.FONT_SIZE,
          get = function() return cfg.text.size end,
          set = function(value)
            cfg.text.size = Round(value)
            Refresh()
          end,
        }

        return {
          ownerKey = "CastBar_" .. unit,
          title = "Cast bar: " .. unit,
          description = "Live cast bar settings.",
          controls = controls,
        }
      end,
      savePosition = SavePosition,
      onDragStop = function()
        CastBar:UpdateUnitLayout(unit)
        CB_RefreshTestMode()
      end,
      resetPosition = function()
        local cfg = CastBar:GetUnitConfig(unit)

        if unit == "player" then
          cfg.offsetX = 0
          cfg.offsetY = -72
          cfg.userMoved = false
        elseif unit == "target" or unit == "focus" then
          cfg.offsetX = 0
          cfg.offsetY = 30
          cfg.userMoved = false
        else
          cfg.offsetX = 0
          cfg.offsetY = -12
          cfg.userMoved = false
        end

        CastBar:UpdateUnitLayout(unit)
        CB_RefreshTestMode()
      end,
    })

  end

  return holder
end

function CastBar:AttachToUnitFrame(frame, unit)
  local holder = frame.__puiCastbarHolder or CB_CreateCastBarFrame(frame, unit)
  local element = frame.Castbar

  self.bars[unit] = holder

  holder.__puiState.unit = unit
  holder.__puiState.cfg = self:GetUnitConfig(unit)

  self:BindCallbacks(holder, element, unit)

  if unit == "player" and self:IsEnabled() then
    self:EnablePlayerCastbarEvents()
  end

  return holder
end

local P = select(1, ns.Pleebug:DropIn(CastBar, { name = "UnitFrames.CastBar.Construct" }))


  CB_RefreshTestMode = P:Def("CB_RefreshTestMode", CB_RefreshTestMode)
  CB_SetFont = P:Def("CB_SetFont", CB_SetFont)
  CB_ApplyBorder = P:Def("CB_ApplyBorder", CB_ApplyBorder)
  CB_CreateCastBarFrame = P:Def("CB_CreateCastBarFrame", CB_CreateCastBarFrame)
  CastBar.AttachToUnitFrame = P:Def("CastBar.AttachToUnitFrame", CastBar.AttachToUnitFrame)

  CastBar.SetFont = CB_SetFont
  CastBar.ApplyBorder = CB_ApplyBorder
  CastBar.CreateCastBarFrame = CB_CreateCastBarFrame

-- Shared castbar layout, anchoring, sizing, textures, and fonts.

local BarWidget = ns.BarWidget

local _G = _G
local UIParent = UIParent
local math_max = math.max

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
    local flags = Theme.GetOutlineFlags(cfg.text, "flags")
    local fontKey = cfg.text.fontKey
    if cfg.text.useGlobalFont == true then
      fontKey = nil
    end

    CastBar.SetFont(bar.spellName, fontKey, cfg.text.size, flags)

    local r, g, b, a = ns.Util.UnpackColor(cfg.text.color)
    bar.spellName:SetTextColor(r, g, b, a)

    bar.spellName:ClearAllPoints()
    local anchor = cfg.text.anchor
    local maxNameWidth = math_max(Round(1), Round(cfg.nameMaxWidth))
    bar.spellName:SetWidth(maxNameWidth)
    bar.spellName:SetPoint(anchor, bar.spellNameClip, anchor, 0, 0)

    CastBar.SetFont(bar.targetText, fontKey, cfg.text.size, flags)
    bar.targetText:SetTextColor(r, g, b, a)

    if unit == "player" then
      CastBar.SetFont(bar.instantSpellName, fontKey, cfg.text.size, flags)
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
    local flags = Theme.GetOutlineFlags(cfg.timeText, "flags")
    local fontKey = cfg.timeText.fontKey
    if cfg.timeText.useGlobalFont == true then
      fontKey = nil
    end

    CastBar.SetFont(bar.timeText, fontKey, cfg.timeText.size, flags)

    local r, g, b, a = ns.Util.UnpackColor(cfg.timeText.color)
    bar.timeText:SetTextColor(r, g, b, a)

    if unit == "player" then
      CastBar.SetFont(bar.craftBatchTimeText, fontKey, cfg.timeText.size, flags)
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

P = ns.Pleebug:DropIn(CastBar, { name = "UnitFrames.CastBar.Layout" })

  CB_SetCastbarElementEnabled = P:Def("CB_SetCastbarElementEnabled", CB_SetCastbarElementEnabled)
  CastBar.UpdateUnitLayout = P:Def("CastBar.UpdateUnitLayout", CastBar.UpdateUnitLayout)
  CastBar.UpdateAllLayouts = P:Def("CastBar.UpdateAllLayouts", CastBar.UpdateAllLayouts)
