
-- File: PUI_UF_Indicators.lua
-- Purpose: Shared UnitFrames indicator construction and oUF-native indicator positioning.


local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local UFIndicators = {}
ns.UFIndicators = UFIndicators
local Theme = ns.Theme
local oUF = ns.oUF
local P = select(1, ns.Pleebug:DropIn(UFIndicators, { name = "UnitFrames.Indicators" }))
local _G = _G
local CreateFrame = _G.CreateFrame
local UnitIsConnected = _G.UnitIsConnected
local UnitIsDeadOrGhost = _G.UnitIsDeadOrGhost
local type = _G.type
local pairs = _G.pairs
local math_max = _G.math.max

local Round = ns.Pixel.Round

local function GetFrameIndicatorConfig(frame)
  local module = frame.__puiGroupKind == "party" and ns.Modules.PartyFrames or ns.Modules.RaidFrames
  return module.db.profile
end

local function IsElementEnabled(frame, elementName)
  return frame:IsElementEnabled(elementName) == true
end

local function EnableElement(frame, elementName, unit)
  if not IsElementEnabled(frame, elementName) then
    frame:EnableElement(elementName, unit)
  end
end

local function DisableElement(frame, elementName)
  if IsElementEnabled(frame, elementName) then
    frame:DisableElement(elementName)
  end
end


local function IsPetUnit(unit)
  return unit ~= nil and unit:find("pet", 1, true) ~= nil
end

local function IsIndicatorEnabled(config, key)
  return config[key] ~= false
end

local function SetTexturePoint(texture, point, relativeTo, relativePoint, x, y, size)
  size = math_max(Round(1), Round(size))

  texture:ClearAllPoints()
  texture:SetPoint(point, relativeTo, relativePoint, Round(x), Round(y))
  texture:SetSize(size, size)
end

local function LayoutRaidRoleIndicators(frame)
  local layout = frame.__puiRaidRoleLayout
  if not layout then
    return
  end

  local anchor = frame.PUIRaidRoleAnchor
  local size = layout.size
  local direction = layout.point:find("RIGHT", 1, true) and -1 or 1

  -- Blizzard can set secret widths; each slot anchors directly to our container.
  SetTexturePoint(frame.LeaderIndicator, layout.point, anchor, layout.point, layout.x, layout.y, size)
  SetTexturePoint(frame.AssistantIndicator, layout.point, anchor, layout.point, layout.x + direction * size, layout.y, size)
  SetTexturePoint(frame.RaidRoleIndicator, layout.point, anchor, layout.point, layout.x + direction * size * 2, layout.y, size)
end

local function CreatePhaseIndicator(parent)
  local indicator = CreateFrame("Frame", nil, parent)
  indicator:SetSize(Round(18), Round(18))
  indicator:EnableMouse(true)
  indicator:Hide()

  local icon = indicator:CreateTexture(nil, "OVERLAY")
  icon:SetAllPoints(indicator)
  indicator.Icon = icon

  return indicator
end

local function UpdateSingleRaidTargetIndicator(frame)
  local indicator = frame.RaidTargetIndicator
  local index = GetRaidTargetIndex(frame.__unit)
  if not issecretvalue(index) and type(index) == "number" then
    SetRaidTargetIconTexture(indicator, index)
    indicator:Show()
  else
    indicator:Hide()
  end
end

function UFIndicators.RefreshPlayerRaidTargetIndicator(frame)
  if frame.__puiElementsPaused then
    return
  end

  if ns.FrameUtil.HasSmartSnapLinks("UF_player") then
    DisableElement(frame, "RaidTargetIndicator")
  elseif not IsElementEnabled(frame, "RaidTargetIndicator") then
    EnableElement(frame, "RaidTargetIndicator", frame.__unit)
    frame.RaidTargetIndicator:ForceUpdate()
  end
end

function UFIndicators.ConstructNativeStatusElements(frame, unit, cfg)
  local parent = frame.TextureParent
  local health = frame.Health
  local size = Round(14)
  local isPlayer = unit == "player"
  local isGroupFrame = frame.__puiGroupKind == "party" or frame.__puiGroupKind == "raid"

  if ((isPlayer and IsIndicatorEnabled(cfg, "showCombatIndicator")) or isGroupFrame) and not frame.CombatIndicator then
    frame.CombatIndicator = parent:CreateTexture(nil, "OVERLAY", nil, 6)
    frame.CombatIndicator:Hide()
  end

  if frame.CombatIndicator then
    frame.CombatIndicator:ClearAllPoints()
    frame.CombatIndicator:SetSize(size, size)
    frame.CombatIndicator:SetPoint(
      "TOPRIGHT",
      health,
      "TOPRIGHT",
      -Round(1),
      -Round(1)
    )

    if isPlayer and frame.__puiUF_oUFInitialized == true then
      if IsIndicatorEnabled(cfg, "showCombatIndicator") then
        local wasEnabled = IsElementEnabled(frame, "CombatIndicator")
        EnableElement(frame, "CombatIndicator", unit)
        if not wasEnabled then
          -- oUF's CombatIndicator ForceUpdate does not supply its required unit.
          frame:UpdateAllElements("PUI_UNITFRAME_INDICATORS")
        end
      else
        DisableElement(frame, "CombatIndicator")
      end
    end
  end

  if isPlayer and IsIndicatorEnabled(cfg, "showRestingIndicator") and not frame.RestingIndicator then
    frame.RestingIndicator = parent:CreateTexture(nil, "OVERLAY", nil, 6)
    frame.RestingIndicator:Hide()
  end

  if frame.RestingIndicator then
    frame.RestingIndicator:ClearAllPoints()
    frame.RestingIndicator:SetSize(size, size)
    frame.RestingIndicator:SetPoint(
      "TOPRIGHT",
      health,
      "TOPRIGHT",
      -Round(17),
      -Round(1)
    )

    if frame.__puiUF_oUFInitialized == true then
      if cfg.showRestingIndicator == false then
        DisableElement(frame, "RestingIndicator")
        frame.RestingIndicator:Hide()
      else
        local wasEnabled = IsElementEnabled(frame, "RestingIndicator")
        EnableElement(frame, "RestingIndicator", unit)

        if not wasEnabled then
          frame.RestingIndicator:ForceUpdate()
        end
      end
    end
  end

  if isPlayer and IsIndicatorEnabled(cfg, "showPvPIndicator") and not frame.PvPIndicator then
    frame.PvPIndicator = parent:CreateTexture(nil, "OVERLAY", nil, 6)
    frame.PvPIndicator:Hide()
  end

  if frame.PvPIndicator then
    frame.PvPIndicator:ClearAllPoints()
    frame.PvPIndicator:SetSize(size, size)
    frame.PvPIndicator:SetPoint("TOPLEFT", health, "TOPLEFT", Round(1), -Round(1))

    if frame.__puiUF_oUFInitialized == true then
      if IsIndicatorEnabled(cfg, "showPvPIndicator") then
        local wasEnabled = IsElementEnabled(frame, "PvPIndicator")
        EnableElement(frame, "PvPIndicator", unit)
        if not wasEnabled then
          frame.PvPIndicator:ForceUpdate()
        end
      else
        DisableElement(frame, "PvPIndicator")
      end
    end
  end

  local showRaidMarker = not isGroupFrame
    and (isPlayer or unit == "target" or unit == "focus" or frame.__puiBossIndex ~= nil)
  if showRaidMarker and not frame.RaidTargetIndicator then
    local indicator = parent:CreateTexture(nil, "OVERLAY", nil, 6)
    SetTexturePoint(indicator, "BOTTOM", frame, "TOP", 0, 1, 18)
    indicator.Override = UpdateSingleRaidTargetIndicator
    indicator:Hide()
    frame.RaidTargetIndicator = indicator
  end

  if isPlayer and frame.__puiUF_oUFInitialized == true then
    UFIndicators.RefreshPlayerRaidTargetIndicator(frame)
  end

  if unit == "target" and not frame.QuestIndicator then
    frame.QuestIndicator = parent:CreateTexture(nil, "OVERLAY", nil, 6)
    frame.QuestIndicator:Hide()
  end

  if frame.QuestIndicator then
    frame.QuestIndicator:ClearAllPoints()
    frame.QuestIndicator:SetSize(size, size)
    frame.QuestIndicator:SetPoint(
      "BOTTOMRIGHT",
      health,
      "BOTTOMRIGHT",
      -Round(1),
      Round(1)
    )
  end
end

function UFIndicators.ConstructSharedUnitIndicators(frame)
  local parent = frame.TextureParent

  if not frame.isChild then
    frame.GroupRoleIndicator = parent:CreateTexture(nil, "ARTWORK")

    local roleAnchor = CreateFrame("Frame", nil, frame.RaisedElementParent)
    roleAnchor:SetSize(Round(36), Round(12))
    roleAnchor:EnableMouse(false)
    roleAnchor:SetFrameLevel(frame.RaisedElementParent.RaidRoleLevel)
    frame.PUIRaidRoleAnchor = roleAnchor

    frame.LeaderIndicator = roleAnchor:CreateTexture(nil, "OVERLAY")
    frame.AssistantIndicator = roleAnchor:CreateTexture(nil, "OVERLAY")
    frame.AssistantIndicator:SetTexture("Interface\\GroupFrame\\UI-Group-AssistantIcon")
    frame.RaidRoleIndicator = roleAnchor:CreateTexture(nil, "OVERLAY")
  end

  frame.RaidTargetIndicator = parent:CreateTexture(nil, "OVERLAY")

  frame.ReadyCheckIndicator = parent:CreateTexture(nil, "OVERLAY", nil, 7)
  frame.ReadyCheckIndicator.finishedTime = 10
  frame.ReadyCheckIndicator.fadeTime = 1.5
  frame.ReadyCheckIndicator.useAtlasSize = false
  frame.ReadyCheckIndicator:Hide()

  frame.PhaseIndicator = CreatePhaseIndicator(parent)

  frame.ResurrectIndicator = parent:CreateTexture(nil, "OVERLAY", nil, 7)
  frame.ResurrectIndicator:Hide()

  frame.SummonIndicator = parent:CreateTexture(nil, "OVERLAY", nil, 7)
  frame.SummonIndicator.useAtlasSize = false
  frame.SummonIndicator:Hide()

  frame.OfflineText = frame.TextParent:CreateFontString(nil, "OVERLAY")
  frame.OfflineText:SetPoint("CENTER", frame.Health, "CENTER", 0, 0)
  Theme.ApplyFont(frame.OfflineText, "tiny", 10, "OUTLINE")
  frame.OfflineText:SetText(_G.PLAYER_OFFLINE)
  frame.OfflineText:Hide()
end



function UFIndicators.UpdateOfflinePresentation(frame, isOffline)
  frame.__puiOfflineState = isOffline

  frame.NameText:SetAlpha(1)
  frame.HealthText:SetAlpha(isOffline and 0 or 1)
  frame.PowerText:SetAlpha(isOffline and 0 or 1)
  frame.OfflineText:SetShown(isOffline)
  frame.healthBG:SetAlpha(isOffline and 0.75 or 1)
  frame.Power:SetAlpha(isOffline and 0.20 or 1)
  frame.TextureParent:SetAlpha(isOffline and 0.45 or 1)
end

local function RefreshGroupStatusPresentation(frame, event, unit, isConnected)
  if not unit or frame.__unit ~= unit then
    return
  end

  local isOffline = frame.__puiOfflineState
  if isOffline == nil or (event ~= "UNIT_HEALTH" and event ~= "PLAYER_FLAGS_CHANGED") then
    if event ~= "UNIT_CONNECTION" then
      isConnected = UnitIsConnected(unit)
    end

    isOffline = not isConnected
    if frame.__puiOfflineState ~= isOffline then
      UFIndicators.UpdateOfflinePresentation(frame, isOffline)
    end
  end

  local healthAlpha = isOffline and 0.35 or 1
  if not isOffline and frame.__puiTrackPartyDeaths and UnitIsDeadOrGhost(unit) then
    healthAlpha = 0
  end
  if frame.__puiHealthAlpha ~= healthAlpha then
    frame.__puiHealthAlpha = healthAlpha
    frame.Health:SetAlpha(healthAlpha)
  end
end

local function EnableGroupStatusPresentation(frame)
  local groupKind = frame.__puiGroupKind
  if groupKind ~= "party" and groupKind ~= "raid" then
    return false
  end

  frame:RegisterEvent("UNIT_CONNECTION", RefreshGroupStatusPresentation)
  frame.__puiTrackPartyDeaths = ns.Client.IsForever and groupKind == "party" and not frame.isChild
  if frame.__puiTrackPartyDeaths then
    frame:RegisterEvent("UNIT_HEALTH", RefreshGroupStatusPresentation)
    frame:RegisterEvent("PLAYER_FLAGS_CHANGED", RefreshGroupStatusPresentation)
  end
  return true
end

local function DisableGroupStatusPresentation(frame)
  frame:UnregisterEvent("UNIT_CONNECTION", RefreshGroupStatusPresentation)
  if frame.__puiTrackPartyDeaths then
    frame:UnregisterEvent("UNIT_HEALTH", RefreshGroupStatusPresentation)
    frame:UnregisterEvent("PLAYER_FLAGS_CHANGED", RefreshGroupStatusPresentation)
  end
end

oUF:AddElement(
  "PUIGroupStatusPresentation",
  RefreshGroupStatusPresentation,
  EnableGroupStatusPresentation,
  DisableGroupStatusPresentation
)

function UFIndicators.ConfigureSharedUnitIndicators(frame, layout)
  frame.__puiIndicatorLayout = layout

  local config = GetFrameIndicatorConfig(frame)
  local unit = frame.__unit
  local isPet = IsPetUnit(unit)

  if frame.__puiIndicatorConfiguredConfig == config
    and frame.__puiIndicatorConfiguredLayout == layout
    and frame.__puiIndicatorConfiguredPet == isPet
  then
    return
  end

  if frame.GroupRoleIndicator then
    local point = config.roleIconPosition
    SetTexturePoint(frame.GroupRoleIndicator, point, frame, point, config.roleIconXOffset, config.roleIconYOffset, config.roleIconSize)

    frame.GroupRoleIndicator.__puiShowRoleIcon = IsIndicatorEnabled(config, "showRoleIcon") and not isPet
    frame.GroupRoleIndicator:SetAlpha(frame.GroupRoleIndicator.__puiShowRoleIcon and 1 or 0)

    if isPet or not frame.GroupRoleIndicator.__puiShowRoleIcon then
      DisableElement(frame, "GroupRoleIndicator")
      frame.GroupRoleIndicator:Hide()
    else
      EnableElement(frame, "GroupRoleIndicator", unit)
    end
  end

  if frame.PUIRaidRoleAnchor then
    local point = config.raidRoleStripPosition
    local size = config.raidRoleStripSize

    local roleLayout = frame.__puiRaidRoleLayout
    if not roleLayout then
      roleLayout = {}
      frame.__puiRaidRoleLayout = roleLayout
    end

    roleLayout.point = point
    roleLayout.x = Round(config.raidRoleStripXOffset)
    roleLayout.y = Round(config.raidRoleStripYOffset)
    roleLayout.size = math_max(Round(1), Round(size))
    roleLayout.showMainTank = IsIndicatorEnabled(config, "showMainTank")
    roleLayout.showMainAssist = IsIndicatorEnabled(config, "showMainAssist")

    frame.PUIRaidRoleAnchor:ClearAllPoints()
    frame.PUIRaidRoleAnchor:SetPoint(point, frame, point, 0, 0)
    frame.PUIRaidRoleAnchor:SetSize(Round(size * 3), math_max(Round(1), Round(size)))
  end

  local useRaidRoleStrip = IsIndicatorEnabled(config, "showRaidRoleStrip") and not isPet

  if frame.LeaderIndicator then
    if useRaidRoleStrip and IsIndicatorEnabled(config, "showLeader") then
      EnableElement(frame, "LeaderIndicator", unit)
    else
      DisableElement(frame, "LeaderIndicator")
      frame.LeaderIndicator:Hide()
    end
  end

  if frame.AssistantIndicator then
    if useRaidRoleStrip and IsIndicatorEnabled(config, "showRaidAssistant") then
      EnableElement(frame, "AssistantIndicator", unit)
    else
      DisableElement(frame, "AssistantIndicator")
      frame.AssistantIndicator:Hide()
    end
  end

  if frame.RaidRoleIndicator then
    local mainTankAtlas = IsIndicatorEnabled(config, "showMainTank") and "RaidFrame-Icon-MainTank" or ""
    local mainAssistAtlas = IsIndicatorEnabled(config, "showMainAssist") and "RaidFrame-Icon-MainAssist" or ""
    local indicator = frame.RaidRoleIndicator

    if indicator.mainTankAtlas ~= mainTankAtlas or indicator.mainAssistAtlas ~= mainAssistAtlas then
      -- oUF copies the texture map on Enable, so changed options need a fresh map.
      DisableElement(frame, "RaidRoleIndicator")
      indicator.mainTankAtlas = mainTankAtlas
      indicator.mainAssistAtlas = mainAssistAtlas
    end

    if useRaidRoleStrip and (IsIndicatorEnabled(config, "showMainTank") or IsIndicatorEnabled(config, "showMainAssist")) then
      EnableElement(frame, "RaidRoleIndicator", unit)
    else
      DisableElement(frame, "RaidRoleIndicator")
      frame.RaidRoleIndicator:Hide()
    end
  end

  LayoutRaidRoleIndicators(frame)

  local raidTargetPoint = config.raidTargetAnchorPoint
  SetTexturePoint(
    frame.RaidTargetIndicator,
    raidTargetPoint,
    frame,
    raidTargetPoint,
    config.raidTargetXOffset,
    config.raidTargetYOffset,
    config.raidTargetSize
  )

  if IsIndicatorEnabled(config, "showRaidTarget") and not isPet then
    EnableElement(frame, "RaidTargetIndicator", unit)
  else
    DisableElement(frame, "RaidTargetIndicator")
    frame.RaidTargetIndicator:Hide()
  end

  if IsIndicatorEnabled(config, "showInCombat") and not isPet then
    EnableElement(frame, "CombatIndicator", unit)
  else
    DisableElement(frame, "CombatIndicator")
    frame.CombatIndicator:Hide()
  end

  local health = frame.Health
  local statusSize = config.statusIconSize

  SetTexturePoint(frame.PhaseIndicator, "CENTER", health, "CENTER", 0, 0, statusSize)
  if IsIndicatorEnabled(config, "showPhase") and not isPet then
    EnableElement(frame, "PhaseIndicator", unit)
  else
    DisableElement(frame, "PhaseIndicator")
    frame.PhaseIndicator:Hide()
  end

  SetTexturePoint(frame.ResurrectIndicator, "CENTER", health, "CENTER", 0, 0, statusSize)
  if IsIndicatorEnabled(config, "showCombatRes") and not isPet then
    EnableElement(frame, "ResurrectIndicator", unit)
  else
    DisableElement(frame, "ResurrectIndicator")
    frame.ResurrectIndicator:Hide()
  end

  SetTexturePoint(frame.SummonIndicator, "CENTER", health, "CENTER", 0, 0, statusSize)
  if IsIndicatorEnabled(config, "showSummon") and not isPet then
    EnableElement(frame, "SummonIndicator", unit)
  else
    DisableElement(frame, "SummonIndicator")
    frame.SummonIndicator:Hide()
  end

  local readyCheck = frame.ReadyCheckIndicator
  SetTexturePoint(readyCheck, "BOTTOM", health, "BOTTOM", 0, 2, 14)
  if not IsIndicatorEnabled(config, "showReadyCheck") or isPet then
    DisableElement(frame, "ReadyCheckIndicator")
    if readyCheck.Animation and readyCheck.Animation:IsPlaying() then
      readyCheck.Animation:Stop()
    end
    readyCheck:SetAlpha(1)
    readyCheck:Hide()
  else
    EnableElement(frame, "ReadyCheckIndicator", unit)
  end

  if ns.Client.IsForever and UFIndicators.supportsMissingBuffs then
    UFIndicators.ConfigureMissingBuffs(frame, config, isPet)
  end

  frame.__puiIndicatorConfiguredConfig = config
  frame.__puiIndicatorConfiguredLayout = layout
  frame.__puiIndicatorConfiguredPet = isPet
end

local REFRESHABLE_INDICATOR_ELEMENTS = {
  "GroupRoleIndicator",
  "LeaderIndicator",
  "AssistantIndicator",
  "RaidRoleIndicator",
  "RaidTargetIndicator",
  "ReadyCheckIndicator",
  "CombatIndicator",
  "PhaseIndicator",
  "ResurrectIndicator",
  "SummonIndicator",
}

local INDICATOR_ELEMENT_GROUPS = {
  indicatorRaidRoleStrip = {
    "LeaderIndicator",
    "AssistantIndicator",
    "RaidRoleIndicator",
  },
  indicatorGroupRole = {
    "GroupRoleIndicator",
  },
  indicatorRaidTarget = {
    "RaidTargetIndicator",
  },
  indicatorStatus = {
    "ReadyCheckIndicator",
    "CombatIndicator",
    "PhaseIndicator",
    "ResurrectIndicator",
    "SummonIndicator",
  },
}

local function ForceUpdateIndicatorElements(frame, elementNames)
  for index = 1, #elementNames do
    local elementName = elementNames[index]
    local element = frame[elementName]
    if element and IsElementEnabled(frame, elementName) then
      element:ForceUpdate()
    end
  end
end

function UFIndicators.RefreshSharedUnitIndicators(frame, flags)
  frame.__puiIndicatorConfiguredConfig = nil
  frame.__puiIndicatorConfiguredLayout = nil
  frame.__puiIndicatorConfiguredPet = nil
  UFIndicators.ConfigureSharedUnitIndicators(frame, frame.__puiIndicatorLayout)

  local targeted = false

  if flags then
    for flag, elementNames in pairs(INDICATOR_ELEMENT_GROUPS) do
      if flags[flag] then
        targeted = true
        ForceUpdateIndicatorElements(frame, elementNames)
      end
    end
  end

  if not targeted then
    ForceUpdateIndicatorElements(frame, REFRESHABLE_INDICATOR_ELEMENTS)
  end
end

local RAID_GROUP_LABEL_OFFSET = 4
local RAID_GROUP_SIDE_LABEL_WIDTH = 26
local RAID_GROUP_SIDE_LABEL_OFFSET = 6

local function EnsureRaidGroupLabel(header)
  local label = header.__puiGroupLabel
  if label then
    return label
  end

  -- The secure header shows the first button when its group has members.
  local firstMember = header:GetAttribute("child1")
  label = firstMember:CreateFontString(nil, "OVERLAY")
  label:SetIgnoreParentAlpha(true)
  Theme.ApplyFont(label, "body", 13, "OUTLINE")
  label:SetTextColor(1, 1, 1, 0.95)

  header.__puiGroupLabel = label
  return label
end

function UFIndicators.LayoutRaidGroupLabels(headers, groups, showNumbers, orientation, xDir)
  for i, header in ipairs(headers) do
    local label = header.__puiGroupLabel
    local groupNumber = groups[i]

    if showNumbers and groupNumber then
      label = label or EnsureRaidGroupLabel(header)
      label:ClearAllPoints()
      label:SetWidth(0)

      if orientation == "HORIZONTAL" then
        label:SetWidth(Round(RAID_GROUP_SIDE_LABEL_WIDTH))

        if xDir == "LEFT" then
          label:SetJustifyH("LEFT")
          label:SetPoint(
            "LEFT",
            header,
            "RIGHT",
            Round(RAID_GROUP_SIDE_LABEL_OFFSET),
            0
          )
        else
          label:SetJustifyH("RIGHT")
          label:SetPoint(
            "RIGHT",
            header,
            "LEFT",
            -Round(RAID_GROUP_SIDE_LABEL_OFFSET),
            0
          )
        end

        label:SetText("G" .. tostring(groupNumber))
      else
        label:SetJustifyH("LEFT")
        label:SetPoint(
          "BOTTOMLEFT",
          header,
          "TOPLEFT",
          0,
          Round(RAID_GROUP_LABEL_OFFSET)
        )
        label:SetText("Group " .. tostring(groupNumber))
      end

      label:Show()
    elseif label then
      label:Hide()
    end
  end
end




  GetFrameIndicatorConfig = P:Def("GetFrameIndicatorConfig", GetFrameIndicatorConfig)
  IsElementEnabled = P:Def("IsElementEnabled", IsElementEnabled)
  EnableElement = P:Def("EnableElement", EnableElement)
  DisableElement = P:Def("DisableElement", DisableElement)
  SetTexturePoint = P:Def("SetTexturePoint", SetTexturePoint)
  LayoutRaidRoleIndicators = P:Def("LayoutRaidRoleIndicators", LayoutRaidRoleIndicators)
  CreatePhaseIndicator = P:Def("CreatePhaseIndicator", CreatePhaseIndicator)
  UFIndicators.ConstructNativeStatusElements = P:Def("UFIndicators.ConstructNativeStatusElements", UFIndicators.ConstructNativeStatusElements)
  UFIndicators.ConstructSharedUnitIndicators = P:Def("UFIndicators.ConstructSharedUnitIndicators", UFIndicators.ConstructSharedUnitIndicators)
  UFIndicators.UpdateOfflinePresentation = P:Def("UFIndicators.UpdateOfflinePresentation", UFIndicators.UpdateOfflinePresentation)
  UFIndicators.ConfigureSharedUnitIndicators = P:Def("UFIndicators.ConfigureSharedUnitIndicators", UFIndicators.ConfigureSharedUnitIndicators)
  ForceUpdateIndicatorElements = P:Def("ForceUpdateIndicatorElements", ForceUpdateIndicatorElements)
  UFIndicators.RefreshSharedUnitIndicators = P:Def("UFIndicators.RefreshSharedUnitIndicators", UFIndicators.RefreshSharedUnitIndicators)
  EnsureRaidGroupLabel = P:Def("EnsureRaidGroupLabel", EnsureRaidGroupLabel)
  UFIndicators.LayoutRaidGroupLabels = P:Def("UFIndicators.LayoutRaidGroupLabels", UFIndicators.LayoutRaidGroupLabels)
  IsPetUnit = P:Def("IsPetUnit", IsPetUnit)
  IsIndicatorEnabled = P:Def("IsIndicatorEnabled", IsIndicatorEnabled)
