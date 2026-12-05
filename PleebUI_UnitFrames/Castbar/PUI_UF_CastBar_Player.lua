
-- File: PUI_UF_CastBar_Player.lua
-- Purpose: Player-only castbar extras and event routing.


local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace


local CastBar = ns.Modules.CastBar

local P = select(1, ns.Pleebug:DropIn(CastBar, { name = "UnitFrames.CastBar.Player" }))

local CreateFrame = CreateFrame
local GetNetStats = GetNetStats
local issecretvalue = issecretvalue
local _, PLAYER_CLASS = UnitClass("player")

local string_format = string.format



local function RegisterCraftBatchEvents(frame)
  frame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
  frame:RegisterEvent("UPDATE_TRADESKILL_CAST_STOPPED")
  frame:RegisterEvent("PLAYER_ENTERING_WORLD")
end

local function EndCraftBatch(bar)
  local batch = bar and bar.__puiCraftBatch
  if not batch then
    return
  end

  bar.__puiCraftBatch = nil
  CastBar.StopTimeText(bar)
  bar.status:SetScript("OnUpdate", batch.castUpdate)
  CastBar.HideIndexedWidgets(bar.__puiCraftTicks)

  local frame = CastBar.__puiPlayerSpellcastEventFrame
  frame:UnregisterEvent("UPDATE_TRADESKILL_CAST_STOPPED")
  frame:UnregisterEvent("PLAYER_ENTERING_WORLD")
  if not CastBar.__puiPlayerInstantEventsEnabled and not CastBar.__puiUseDisintegrateLogic then
    frame:UnregisterEvent("UNIT_SPELLCAST_SUCCEEDED")
  end
end

local function LayoutCraftTicks(bar, firstIndex)
  local batch = bar.__puiCraftBatch
  local element = bar.status
  local ticks = bar.__puiCraftTicks
  local width = element:GetWidth()
  local pixel = ns.Pixel.GetOnePixel()
  if width < batch.total * pixel * 2 then
    CastBar.HideIndexedWidgets(ticks)
    return
  end

  local reverse = element:GetReverseFill()
  local edge = reverse and "RIGHT" or "LEFT"
  local step = (reverse and -width or width) / batch.total
  local lastIndex = math.min(batch.completed, batch.total - 1)
  if not firstIndex then
    for index = lastIndex + 1, #ticks do
      ticks[index]:Hide()
    end
  end

  for index = math.min(firstIndex or 1, #ticks + 1), lastIndex do
    local tick = ticks[index]
    if not tick then
      tick = element:CreateTexture(nil, "OVERLAY", nil, -1)
      tick:SetColorTexture(0, 0, 0, 0.65)
      ticks[index] = tick
    end

    local x = ns.Pixel.Round(step * index)
    tick:ClearAllPoints()
    tick:SetWidth(pixel)
    tick:SetPoint("TOP", element, "TOP" .. edge, x, 0)
    tick:SetPoint("BOTTOM", element, "BOTTOM" .. edge, x, 0)
    tick:Show()
  end
end

function CastBar:UpdateCraftBatch(bar, isTradeSkill)
  if isTradeSkill ~= true then
    EndCraftBatch(bar)
    return
  end

  local _, _, _, startMS, endMS, _, castGUID, _, spellID = UnitCastingInfo("player")
  if issecretvalue(startMS) or issecretvalue(endMS) or issecretvalue(castGUID) or issecretvalue(spellID)
    or not startMS or not endMS or not castGUID or not spellID or endMS <= startMS
  then
    EndCraftBatch(bar)
    return
  end

  local remaining = C_TradeSkillUI.GetRemainingRecasts()
  if issecretvalue(remaining) then
    EndCraftBatch(bar)
    return
  end

  local batch = bar.__puiCraftBatch
  local startTime, endTime = startMS / 1000, endMS / 1000
  local element = bar.status
  if batch and batch.castGUID ~= castGUID then
    if batch.spellID == spellID and batch.succeeded then
      batch.succeeded = nil
    else
      EndCraftBatch(bar)
      batch = nil
    end
  end

  if not batch then
    if remaining <= 0 then
      return
    end

    bar.__puiCraftDuration = bar.__puiCraftDuration or C_DurationUtil.CreateDuration()
    bar.__puiCraftTicks = bar.__puiCraftTicks or {}
    batch = {
      castUpdate = element:GetScript("OnUpdate"),
      firstStart = startTime,
      spellID = spellID,
      completed = 0,
    }
    bar.__puiCraftBatch = batch
    -- The regular update hides the bar between casts, even while the profession queue is active.
    element:SetScript("OnUpdate", nil)
    RegisterCraftBatchEvents(self.__puiPlayerSpellcastEventFrame)
  end

  batch.castGUID = castGUID
  local previousCrafts = batch.completed - (batch.succeeded and 1 or 0)
  local total = previousCrafts + 1 + remaining
  if not batch.succeeded and total ~= batch.total then
    batch.total = total
    LayoutCraftTicks(bar)
  end

  local castTime = endTime - startTime
  local timePerCraft = previousCrafts > 0
    and math.max(castTime, (startTime - batch.firstStart) / previousCrafts)
    or castTime
  local finishTime = endTime + (batch.total - previousCrafts - 1) * timePerCraft
  batch.itemDuration = element:GetTimerDuration()
  bar.__puiCraftDuration:SetTimeFromStart(batch.firstStart, finishTime - batch.firstStart)
  element:SetTimerDuration(bar.__puiCraftDuration, element.smoothing, Enum.StatusBarTimerDirection.ElapsedTime)
end

function CastBar:CreatePlayerCastbarExtras(frame, holder, element, unit)
  holder.safeZone = element:CreateTexture(nil, "OVERLAY")
  holder.safeZone:SetColorTexture(1, 0.15, 0.15, 0.35)
  holder.safeZone:Hide()
  frame.safeZone = holder.safeZone

  holder.safeZoneBorder = CreateFrame("Frame", nil, element, "BackdropTemplate")
  holder.safeZoneBorder:SetFrameLevel((element:GetFrameLevel() or 0) + 5)
  holder.__puiSafeZoneBorderBackdrop = {
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = ns.Pixel.GetOnePixel(),
  }
  holder.safeZoneBorder:SetBackdrop(holder.__puiSafeZoneBorderBackdrop)
  holder.safeZoneBorder:SetBackdropBorderColor(1, 0.15, 0.15, 0.90)
  holder.safeZoneBorder:SetAllPoints(holder.safeZone)
  holder.safeZoneBorder:Hide()
  frame.safeZoneBorder = holder.safeZoneBorder

  holder.safeZoneText = element:CreateFontString(nil, "OVERLAY")
  holder.safeZoneText:SetJustifyH("RIGHT")
  self.SetFont(holder.safeZoneText, nil, 12, "OUTLINE")
  holder.safeZoneText:Hide()
  frame.safeZoneText = holder.safeZoneText

  holder.craftBatchTimeText = element:CreateFontString(nil, "OVERLAY")
  holder.craftBatchTimeText:Hide()
  holder.craftBatchTimeTextBinding = CastBar.CreateTimeTextBinding(holder.craftBatchTimeText)
  holder.craftBatchTimeTextBinding:SetExpiredText("(0s)")

  element.SafeZone = holder.safeZone

  holder.instantStatus = CreateFrame("StatusBar", nil, holder)
  holder.instantStatus:SetAllPoints(element)
  holder.instantStatus:SetMinMaxValues(0, 1)
  holder.instantStatus:SetValue(0)
  holder.instantStatus:Hide()
  frame.instantStatus = holder.instantStatus

  holder.instantSpellName = holder.instantStatus:CreateFontString(nil, "OVERLAY")
  holder.instantSpellName:SetWordWrap(false)
  holder.instantSpellName:SetMaxLines(1)
  holder.instantSpellName:SetJustifyH("LEFT")
  self.SetFont(holder.instantSpellName, nil, 14, "OUTLINE")
  holder.instantSpellName:Hide()
  frame.instantSpellName = holder.instantSpellName

  holder.instantOverlay = holder.instantStatus:CreateTexture(nil, "OVERLAY", nil, 2)
  holder.instantOverlay:SetAllPoints(holder.instantStatus)
  holder.instantOverlay:Hide()
  frame.instantOverlay = holder.instantOverlay

  ns.PUICastBarPlayerInstant:OnCreate(holder)
  ns.PUICastBarPlayerChannelTicks:OnCreate(holder, element)

  if PLAYER_CLASS == "EVOKER" then
    ns.PUICastBarPlayerDisintegrate:OnCreate(frame, holder, element, unit)
  end
end

function CastBar:BindPlayerCastbarElement(frame, element, unit)
  element.SafeZone = frame.safeZone
end

function CastBar:LayoutPlayerCastbar(bar, unit, cfg, statusHost)
  local edgeSize = ns.Pixel.GetOnePixel()
  local backdrop = bar.__puiSafeZoneBorderBackdrop

  if backdrop.edgeSize ~= edgeSize then
    backdrop.edgeSize = edgeSize
    bar.safeZoneBorder:SetBackdrop(backdrop)
  end

  CastBar.GetBorder(bar.instantStatus, cfg)
  ns.PUICastBarPlayerChannelTicks:OnLayout(bar, statusHost, cfg)
  if bar.__puiCraftBatch then
    LayoutCraftTicks(bar)
  end

  if PLAYER_CLASS == "EVOKER" then
    ns.PUICastBarPlayerDisintegrate:OnLayout(bar, unit, cfg, statusHost)
  end
end

function CastBar:PlayerPostCastStart(element, unit, bar, cfg, spellID, isChanneling)
  if not (element.__puiTestCasting or element.__puiTestChanneling) then
    ns.PUICastBarPlayerInstant:CancelForCastStart(bar)
  end

  element.curStage = 0

  if cfg.showPingOverlay ~= false and not bar.__puiCraftBatch then
    bar.safeZone:Show()
    bar.safeZoneBorder:Show()

    local _, _, home, world = GetNetStats()
    local ms = (home + world) * 0.5

    bar.safeZoneText:Show()
    bar.safeZoneText:SetText(string_format("%.0fms", ms))

    local anchor = isChanneling and "LEFT" or "RIGHT"
    if bar.__puiSafeZoneTextAnchor ~= anchor then
      bar.__puiSafeZoneTextAnchor = anchor
      bar.safeZoneText:ClearAllPoints()
      bar.safeZoneText:SetPoint(anchor, bar.status, "BOTTOM" .. anchor, 0, 0)
    end
  else
    bar.safeZone:Hide()
    bar.safeZoneBorder:Hide()
    bar.safeZoneText:Hide()
  end

  if isChanneling then
    ns.PUICastBarPlayerChannelTicks:Update(bar, element, cfg, spellID)
  else
    ns.PUICastBarPlayerChannelTicks:Hide(bar)
  end

  if self.__puiUseDisintegrateLogic == true then
    ns.PUICastBarPlayerDisintegrate:UpdateClipWarning(bar, element, spellID)
  end
end

function CastBar:PlayerPostCastStop(element, unit, bar, cfg, spellID, empowerComplete)
  if self.__puiUseDisintegrateLogic == true and empowerComplete ~= nil then
    ns.PUICastBarPlayerDisintegrate:HandleEmpowerStop(self, spellID, empowerComplete)
  end

  element.chainTick = nil
  element.chainTime = nil
  element.curStage = nil
  element.__puiDisintegrateChanneling = false
  element.__puiDisintegrateChaining = false

  bar.safeZone:Hide()
  bar.safeZoneBorder:Hide()
  bar.safeZoneText:Hide()

  if self.__puiUseDisintegrateLogic == true then
    ns.PUICastBarPlayerDisintegrate:ResetClipWarning(bar)
  end

  ns.PUICastBarPlayerChannelTicks:Hide(bar)
end

function CastBar:PlayerPostCastFail(element, unit, bar, cfg)
  EndCraftBatch(bar)
  bar.safeZone:Hide()
  bar.safeZoneBorder:Hide()
  bar.safeZoneText:Hide()

  element.__puiDisintegrateChanneling = false
  element.__puiDisintegrateChaining = false

  if self.__puiUseDisintegrateLogic == true then
    ns.PUICastBarPlayerDisintegrate:ResetClipWarning(bar)
  end

  ns.PUICastBarPlayerChannelTicks:Hide(bar)
end

local function PlayerSpellcastEvent(_, event, unitOrIsScrapping, arg2, arg3, arg4)
  local bar = CastBar.__puiPlayerCastBar
  if event == "PLAYER_ENTERING_WORLD" or event == "UPDATE_TRADESKILL_CAST_STOPPED" then
    if not unitOrIsScrapping or event == "PLAYER_ENTERING_WORLD" then
      EndCraftBatch(bar)
    end
    return
  end

  if event == "UNIT_SPELLCAST_SENT" then
    ns.PUICastBarPlayerInstant:MarkSpellSent(arg3, arg4)
    return
  end

  local castGUID = arg2
  local spellID = arg3

  if event == "UNIT_SPELLCAST_SUCCEEDED" then
    local batch = bar and bar.__puiCraftBatch
    if batch and not batch.succeeded and not issecretvalue(castGUID) and castGUID == batch.castGUID then
      batch.succeeded = true
      batch.completed = batch.completed + 1
      if batch.completed == batch.total then
        EndCraftBatch(bar)
      else
        LayoutCraftTicks(bar, batch.completed)
      end
    end

    if CastBar.__puiUseDisintegrateLogic == true then
      ns.PUICastBarPlayerDisintegrate:HandleSucceeded(CastBar, spellID)
    end

    if CastBar.__puiPlayerInstantEventsEnabled == true then
      ns.PUICastBarPlayerInstant:HandleSucceeded(CastBar, castGUID, spellID, arg4)
    end
    return
  end

  if CastBar.__puiPlayerInstantEventsEnabled ~= true then
    return
  end

  if event == "UNIT_SPELLCAST_FAILED"
    or event == "UNIT_SPELLCAST_FAILED_QUIET"
    or event == "UNIT_SPELLCAST_INTERRUPTED"
  then
    ns.PUICastBarPlayerInstant:MarkCastFailed(castGUID, spellID)
  end
end

CastBar.__puiPlayerSpellcastEventFrame = CreateFrame("Frame")

function CastBar:RefreshPlayerSpellcastEvents()
  local cfg = self:GetUnitConfig("player")
  local playerBar = self:GetBar("player")
  local playerBarEnabled = self.db.profile.enabled ~= false
    and playerBar ~= nil
    and cfg.enabled ~= false
  local instantEnabled = playerBarEnabled and cfg.showInstantCasts ~= false
  local succeededEnabled = playerBarEnabled and (instantEnabled or self.__puiUseDisintegrateLogic == true)

  if not playerBarEnabled or self.__puiPlayerCastBar ~= playerBar then
    EndCraftBatch(self.__puiPlayerCastBar)
  end

  self.__puiPlayerCastBar = playerBar
  self.__puiPlayerInstantEventsEnabled = instantEnabled or nil
  ns.PUICastBarPlayerInstant:SetEnabled(self, instantEnabled)

  local frame = self.__puiPlayerSpellcastEventFrame
  frame:UnregisterAllEvents()
  if playerBarEnabled and playerBar.__puiCraftBatch then
    RegisterCraftBatchEvents(frame)
  elseif succeededEnabled then
    frame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
  end

  if instantEnabled then
    frame:RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player")
    frame:RegisterUnitEvent("UNIT_SPELLCAST_FAILED", "player")
    frame:RegisterUnitEvent("UNIT_SPELLCAST_FAILED_QUIET", "player")
    frame:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
  end
end

function CastBar:SPELL_ACTIVATION_OVERLAY_GLOW_SHOW(_, spellID)
  if self.__puiUseDisintegrateLogic == true then
    ns.PUICastBarPlayerDisintegrate:HandleGlowShow(self, spellID)
  end
end

function CastBar:SPELL_ACTIVATION_OVERLAY_GLOW_HIDE(_, spellID)
  if self.__puiUseDisintegrateLogic == true then
    ns.PUICastBarPlayerDisintegrate:HandleGlowHide(self, spellID)
  end
end

function CastBar:PLAYER_DEAD()
  if self.__puiUseDisintegrateLogic == true then
    ns.PUICastBarPlayerDisintegrate:ResetDeadState(self)
  end
end

function CastBar:RefreshDisintegrateLogic()
  if PLAYER_CLASS ~= "EVOKER" then
    self.__puiUseDisintegrateLogic = nil
    self:UnregisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW")
    self:UnregisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE")
    self:UnregisterEvent("PLAYER_DEAD")
    self:RefreshPlayerSpellcastEvents()
    return false
  end

  local enabled = ns.PUICastBarPlayerDisintegrate:RefreshEnabled(self)

  if enabled then
    self:RegisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW")
    self:RegisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE")
    self:RegisterEvent("PLAYER_DEAD")
  else
    self:UnregisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW")
    self:UnregisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE")
    self:UnregisterEvent("PLAYER_DEAD")
  end

  self:RefreshPlayerSpellcastEvents()
  return enabled
end

function CastBar:PLAYER_SPECIALIZATION_CHANGED(_, unit)
  if unit and unit ~= "player" then
    return
  end

  self:RefreshDisintegrateLogic()
end

function CastBar:EnablePlayerCastbarEvents()
  if PLAYER_CLASS == "EVOKER" then
    self:RegisterEvent("SPELLS_CHANGED", "RefreshDisintegrateLogic")
    self:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
    self:RefreshDisintegrateLogic()
  else
    self.__puiUseDisintegrateLogic = nil
    self:RefreshPlayerSpellcastEvents()
  end
end

function CastBar:DisablePlayerCastbarEvents()
  self:UnregisterEvent("SPELLS_CHANGED")
  self:UnregisterEvent("PLAYER_SPECIALIZATION_CHANGED")
  self:UnregisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW")
  self:UnregisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE")
  self:UnregisterEvent("PLAYER_DEAD")

  self.__puiPlayerInstantEventsEnabled = nil
  EndCraftBatch(self.__puiPlayerCastBar)

  self.__puiPlayerSpellcastEventFrame:UnregisterAllEvents()

  ns.PUICastBarPlayerInstant:SetEnabled(self, false)
end



  LayoutCraftTicks = P:Def("LayoutCraftTicks", LayoutCraftTicks)
  CastBar.UpdateCraftBatch = P:Def("CastBar.UpdateCraftBatch", CastBar.UpdateCraftBatch)
  PlayerSpellcastEvent = P:Def("PlayerSpellcastEvent", PlayerSpellcastEvent)
  CastBar.__puiPlayerSpellcastEventFrame:SetScript("OnEvent", PlayerSpellcastEvent)
  CastBar.RefreshPlayerSpellcastEvents = P:Def("CastBar.RefreshPlayerSpellcastEvents", CastBar.RefreshPlayerSpellcastEvents)
  CastBar.SPELL_ACTIVATION_OVERLAY_GLOW_SHOW = P:Def("CastBar.SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", CastBar.SPELL_ACTIVATION_OVERLAY_GLOW_SHOW)
  CastBar.SPELL_ACTIVATION_OVERLAY_GLOW_HIDE = P:Def("CastBar.SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", CastBar.SPELL_ACTIVATION_OVERLAY_GLOW_HIDE)
  CastBar.PLAYER_DEAD = P:Def("CastBar.PLAYER_DEAD", CastBar.PLAYER_DEAD)
  CastBar.RefreshDisintegrateLogic = P:Def("CastBar.RefreshDisintegrateLogic", CastBar.RefreshDisintegrateLogic)
  CastBar.PLAYER_SPECIALIZATION_CHANGED = P:Def("CastBar.PLAYER_SPECIALIZATION_CHANGED", CastBar.PLAYER_SPECIALIZATION_CHANGED)
  CastBar.EnablePlayerCastbarEvents = P:Def("CastBar.EnablePlayerCastbarEvents", CastBar.EnablePlayerCastbarEvents)
  CastBar.DisablePlayerCastbarEvents = P:Def("CastBar.DisablePlayerCastbarEvents", CastBar.DisablePlayerCastbarEvents)
