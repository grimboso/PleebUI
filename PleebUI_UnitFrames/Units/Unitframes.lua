local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local Addon = ns.Addon
local oUF = ns.oUF
local UFDefaults = ns.UFDefaults
local UFStyle = ns.UFStyle
local UFHealth = ns.UFHealth
local UFPower = ns.UFPower
local UFText = ns.UFText
local Presentation = ns.Presentation
local UFTags = ns.UFTags
local UFIndicators = ns.UFIndicators
local UFAuraContainers = ns.UFAuraContainers
local UFAuraLayout = ns.UFAuraLayout

local UFHealPrediction = ns.UFHealPrediction
local UFThreat = ns.UFThreat
local UFFrameGlow = ns.UFFrameGlow
local FrameUtil = ns.FrameUtil
local Range = ns.Range
local UFMouseover = ns.UFMouseover


local _G = _G
local UIParent = _G.UIParent
local CreateFrame = _G.CreateFrame
local InCombatLockdown = _G.InCombatLockdown
local UnitExists = _G.UnitExists
local tonumber = _G.tonumber
local type = _G.type
local pairs = _G.pairs
local math_max = _G.math.max
local math_min = _G.math.min

local UF = Addon:NewModule("UnitFrames", "NumyAceEvent-3.0")
local MAX_BOSS_FRAMES = 5
local BossHeader = CreateFrame("Frame", "PleebUI_BossHeader", UIParent)

ns.UnitFrames = UF
ns.Modules.UnitFrames = UF

UF.SIZE_FIELDS = {
  playerWidth = { name = "Width", quickName = "Frame width", min = 120, max = 600 },
  width = { name = "Width", quickName = "Frame width", min = 30, max = 500 },
  raidWidth = { name = "Width", quickName = "Frame width", min = 30, max = 400 },
  height = { name = "Height", quickName = "Frame height", min = 8, max = 150 },
  powerHeight = { name = "Height", quickName = "Power height", min = 0, max = 30 },
}

local SINGLE_UNITS = {
  "player",
  "pet",
  "target",
  "targettarget",
  "focus",
  "focustarget",
  "boss1",
  "boss2",
  "boss3",
  "boss4",
  "boss5",
}

local BLIZZARD_DISABLE_UNITS = {
  player = true,
  pet = true,
  target = true,
  focus = true,
  boss1 = true,
}

local blizzardBossContainerDisabled = false

-- 12.2 has a second set of boss frames next to the ones oUF disables.
local function DisableBlizzardBossContainer()
  if not ns.Client.IsRetail122 or blizzardBossContainerDisabled then
    return
  end
  blizzardBossContainerDisabled = true

  local container = _G.BossFrameContainer
  container:UnregisterAllEvents()
  container:SetRolesets("alwaysBlocked")

  for bossFrame in container.unitFramePool:EnumerateActive() do
    bossFrame:UnregisterAllEvents()
    bossFrame.castBar:UnregisterAllEvents()
  end
end

local function DisableBlizzardUnit(unit)
  if BLIZZARD_DISABLE_UNITS[unit] then
    oUF:DisableBlizzard(unit)
  end

  if unit == "boss1" then
    DisableBlizzardBossContainer()
  end
end

local GHOST_LABELS = {
  player = "Player",
  pet = "Pet",
  target = "Target",
  targettarget = "Target of Target",
  focus = "Focus",
  focustarget = "Focus Target",
  boss1 = "Boss Frames",
}

local FORCE_NO_POWER = {
  pet = true,
  targettarget = true,
  focus = true,
  focustarget = true,
}

local INDIVIDUAL_RANGE_UNITS = {
  target = true,
  focus = true,
  boss1 = true,
  boss2 = true,
  boss3 = true,
  boss4 = true,
  boss5 = true,
}

local ROOT_SINGLE_UNIT_ANCHORS = {
  player = true,
  target = true,
  focus = true,
  boss1 = true,
}

local CHILD_SINGLE_UNIT_ANCHORS = {
  pet = "player",
  targettarget = "target",
  focustarget = "focus",
  boss2 = "boss1",
  boss3 = "boss2",
  boss4 = "boss3",
  boss5 = "boss4",
}

local TAG_TEXT_FIELDS = {
  "NameText",
  "HealthText",
  "PowerText",
}

local DEFERRED_REFRESH_ORDER = {
  "appearance",
  "resize",
  "layout",
  "visibility",
  "data",
  "text",
  "range",
  "spawns",
}

local DEFERRED_REFRESH_MODES = {
  appearance = true,
  resize = true,
  layout = true,
  visibility = true,
  data = true,
  text = true,
  range = true,
  spawns = true,
}

local function ResolveDeferredRefreshRequest(request)
  local unit
  local mode

  if type(request) == "table" then
    unit = request.unit

    if request.mode then
      mode = request.mode
    elseif request.resize then
      mode = "resize"
    elseif request.layout then
      mode = "layout"
    elseif request.appearance then
      mode = "appearance"
    elseif request.visibility then
      mode = "visibility"
    elseif request.data then
      mode = "data"
    elseif request.text then
      mode = "text"
    elseif request.range then
      mode = "range"
    end
  else
    mode = request
  end

  mode = mode or "all"
  if mode ~= "all" and DEFERRED_REFRESH_MODES[mode] ~= true then
    mode = "all"
  end

  return unit, mode
end

local function AddDeferredMode(modes, mode)
  if modes.all == true then
    return
  end

  if mode == "all" then
    for key in pairs(modes) do
      modes[key] = nil
    end
    modes.all = true
    return
  end

  modes[mode] = true
end

local function QueueDeferredRefresh(owner, request)
  local unit, mode = ResolveDeferredRefreshRequest(request)
  local pending = owner.__puiDeferredRefresh

  if not pending then
    pending = {
      global = {},
      units = {},
    }
    owner.__puiDeferredRefresh = pending
  end

  if pending.all ~= true then
    if unit then
      local modes = pending.units[unit]
      if not modes then
        modes = {}
        pending.units[unit] = modes
      end

      AddDeferredMode(modes, mode)
    elseif mode == "all" then
      pending.all = true
      pending.global = {}
      pending.units = {}
    else
      AddDeferredMode(pending.global, mode)
    end
  end

  owner:RegisterEvent("PLAYER_REGEN_ENABLED")
end

local function RunDeferredModes(modes, callback)
  if modes.all == true then
    callback("all")
    return
  end

  for index = 1, #DEFERRED_REFRESH_ORDER do
    local mode = DEFERRED_REFRESH_ORDER[index]
    if modes[mode] == true then
      callback(mode)
    end
  end
end

local function FlushDeferredRefreshes(owner, refreshGlobal, refreshUnit)
  local pending = owner.__puiDeferredRefresh
  owner.__puiDeferredRefresh = nil

  if not pending then
    return false
  end

  if pending.all == true then
    refreshGlobal("all")
    return true
  end

  RunDeferredModes(pending.global, refreshGlobal)

  if refreshUnit then
    for unit, modes in pairs(pending.units) do
      RunDeferredModes(modes, function(mode)
        refreshUnit(unit, mode)
      end)
    end
  end

  return true
end

local function MergeMissing(dst, src)
  for key, value in pairs(src) do
    if type(value) == "table" then
      if type(dst[key]) ~= "table" then
        dst[key] = {}
      end
      MergeMissing(dst[key], value)
    elseif dst[key] == nil then
      dst[key] = value
    end
  end
end



local Round = ns.Pixel.Round

local POSITION_CONTEXTS = { "Shared", "Solo", "Party", "Raid" }
local CONTEXT_ROOT_UNITS = { target = true, focus = true, boss1 = true }
local ConfigureBossHeader
local EnsureSingleUnitPositionHolder

local function CurrentGroupContext()
  if _G.IsInRaid() then
    return "Raid"
  elseif _G.IsInGroup() then
    return "Party"
  end
  return "Solo"
end

function UF:GetPositionSettings()
  local profile = self.db.profile
  profile.positionContexts = profile.positionContexts or {}
  local settings = profile.positionContexts
  if settings.switchMode ~= "Auto" and settings.switchMode ~= "Prompt" then
    settings.switchMode = "Never"
  end
  if settings.active ~= "Solo" and settings.active ~= "Party" and settings.active ~= "Raid" then
    settings.active = "Shared"
  end
  return settings
end

function UF:GetPositionEditContext(unit)
  return self._positionEditContexts and self._positionEditContexts[unit] or "Shared"
end

function UF:GetPositionConfig(unit, editing)
  local shared = self.db.profile.units[unit]
  if not shared or not CONTEXT_ROOT_UNITS[unit] then
    return shared
  end

  local settings = self:GetPositionSettings()
  local selected = editing and self:GetPositionEditContext(unit) or settings.active
  local contexts = shared.contextPositions
  local override = contexts and contexts.enabled == true and contexts[selected]
  if override and override.enabled == true then
    return override
  end
  return shared
end

function UF:HasSeparatePosition(key)
  local unit = type(key) == "string" and key:match("^UF_(.+)$")
  local shared = CONTEXT_ROOT_UNITS[unit] and self.db.profile.units[unit]
  return shared and shared.contextPositions and shared.contextPositions.enabled == true or false
end

function UF:ApplyActivePositionHolders(unitKey)
  if InCombatLockdown() then
    self._pendingPositionApply = true
    self:RegisterEvent("PLAYER_REGEN_ENABLED")
    return
  end

  self._pendingPositionApply = nil
  if not self:IsEnabled() or self.db.profile.enabled == false then
    return
  end

  for _, unit in ipairs({ "target", "focus" }) do
    local frame = (not unitKey or unitKey == unit) and self.frames[unit]
    if frame then
      local config = self:ResolveUnitConfig(unit)
      if config.enabled ~= false then
        EnsureSingleUnitPositionHolder(frame, unit, config)
      end
    end
  end

  local boss = self.db.profile.units.boss1
  if (not unitKey or unitKey == "boss1") and boss.enabled ~= false then
    ConfigureBossHeader()
  end
end

function UF:RefreshPositionEditing(unit)
  if not InCombatLockdown() then
    FrameUtil:RefreshGhostMover("UF_" .. unit)
    if ns.TestMode:IsActive() then
      ns.TestMode:Refresh("unitframes", "position-edit", "uf.singleSettings")
    end
  end
end

function UF:SetPositionEditContext(unit, context)
  if not CONTEXT_ROOT_UNITS[unit] then
    return
  end
  for _, valid in ipairs(POSITION_CONTEXTS) do
    if context == valid then
      self._positionEditContexts = self._positionEditContexts or {}
      self._positionEditContexts[unit] = context
      self:RefreshPositionEditing(unit)
      return
    end
  end
end

function UF:SetSeparatePosition(unit, enabled)
  if not CONTEXT_ROOT_UNITS[unit] or InCombatLockdown() then
    return false
  end
  local shared = self.db.profile.units[unit]
  if enabled and FrameUtil.HasSmartSnapLinks("UF_" .. unit) then
    Addon:Print("Remove the existing Smart Snap links before enabling separate positions for this frame.")
    return false
  end

  shared.contextPositions = shared.contextPositions or {}
  shared.contextPositions.enabled = enabled == true
  self:ApplyActivePositionHolders(unit)
  self:RefreshPositionEditing(unit)
  return true
end

function UF:SetContextPositionEnabled(unit, context, enabled)
  if not CONTEXT_ROOT_UNITS[unit] or context == "Shared" or InCombatLockdown() then
    return
  end
  local shared = self.db.profile.units[unit]
  local contexts = shared.contextPositions
  if not contexts or contexts.enabled ~= true then
    return
  end
  if not contexts[context] then
    contexts[context] = {
      point = shared.point, relativeTo = shared.relativeTo,
      relativePoint = shared.relativePoint, x = shared.x, y = shared.y,
    }
  end
  contexts[context].enabled = enabled == true
  self:ApplyActivePositionHolders(unit)
  self:RefreshPositionEditing(unit)
end

function UF:RemoveContextPosition(unit, context)
  if not CONTEXT_ROOT_UNITS[unit] or context == "Shared" or InCombatLockdown() then
    return
  end
  local shared = self.db.profile.units[unit]
  if shared.contextPositions then
    shared.contextPositions[context] = nil
  end
  self:ApplyActivePositionHolders(unit)
  self:RefreshPositionEditing(unit)
end

function UF:ActivatePositionContext(context)
  if context ~= "Shared" and context ~= "Solo" and context ~= "Party" and context ~= "Raid" then
    return
  end
  self:GetPositionSettings().active = context
  self:ApplyActivePositionHolders()
end

function UF:SetPositionSwitchMode(mode)
  if mode ~= "Auto" and mode ~= "Prompt" and mode ~= "Never" then
    return
  end
  self:GetPositionSettings().switchMode = mode
  self._pendingPositionGroup = nil
  if mode == "Auto" then
    self:ActivatePositionContext(CurrentGroupContext())
  end
end

function UF:PromptPositionContext(context)
  if self:GetPositionSettings().switchMode ~= "Prompt" or CurrentGroupContext() ~= context then
    return
  end
  local profile = self.db.profile
  Addon:PUI_ConfirmAction({
    title = "Switch Unit Frame positions?",
    text = "Your group changed to " .. context .. ". Use the " .. context .. " positions?",
    yesText = "Switch positions",
    noText = "Keep current",
    onYes = function()
      if self:IsEnabled() and self.db.profile == profile and CurrentGroupContext() == context
        and self:GetPositionSettings().switchMode == "Prompt"
      then
        self:ActivatePositionContext(context)
      end
    end,
  })
end

function UF:GROUP_ROSTER_UPDATE()
  local context = CurrentGroupContext()
  if self._lastPositionGroup == context then
    return
  end
  self._lastPositionGroup = context
  local settings = self:GetPositionSettings()
  if settings.switchMode == "Never" then
    self._pendingPositionGroup = nil
    return
  end
  if settings.switchMode == "Auto" then
    self._pendingPositionGroup = nil
    self:ActivatePositionContext(context)
    return
  end
  if settings.active == context then
    self._pendingPositionGroup = nil
    return
  end
  if InCombatLockdown() then
    self._pendingPositionGroup = context
    self:RegisterEvent("PLAYER_REGEN_ENABLED")
    return
  end

  self._pendingPositionGroup = nil
  self:PromptPositionContext(context)
end

local function ResolveRelativeToObject(cfg, frame, unit)
  if ROOT_SINGLE_UNIT_ANCHORS[unit] then
    cfg.relativeTo = "UIParent"
  end

  local relTo = cfg.relativeTo
  local parent = UIParent

  if relTo and relTo ~= "" and relTo ~= "UIParent" then
    parent = _G[relTo] or UIParent
  end

  local parentName = parent:GetName()
  if parent == frame
    or (parentName and (parentName:match("^PleebUI_UnitFrame_") or parentName:match("^PleebUI_UF_Ghost_")))
  then
    cfg.relativeTo = "UIParent"
    return UIParent
  end

  local check = parent
  while check do
    if check == frame then
      cfg.relativeTo = "UIParent"
      return UIParent
    end

    check = check:GetParent()
  end

  return parent
end

local function GetSingleUnitHolderName(unit)
  return "PleebUI_UnitFrame_" .. unit .. "_Holder"
end

local function GetSingleUnitHolder(unit)
  return _G[GetSingleUnitHolderName(unit)]
end

local function IsBossUnit(unit)
  return unit:match("^boss%d+$") ~= nil
end

local function GetBossIndex(unit)
  return tonumber(unit:match("^boss(%d+)$"))
end

local function GetBossGrowthDirection(cfg)
  local growthDirection = cfg.growthDirection

  if growthDirection == "UP" or growthDirection == "LEFT" or growthDirection == "RIGHT" then
    return growthDirection
  end

  return "DOWN"
end

local function GetBossHeaderSize()
  local shared = UF.db.profile.units.boss
  local width, height = UFStyle.ResolveFrameSize(shared)
  local spacing = Round(shared.spacing)
  local growthDirection = GetBossGrowthDirection(shared)

  if growthDirection == "UP" or growthDirection == "DOWN" then
    return width, height + ((height + spacing) * (MAX_BOSS_FRAMES - 1)), growthDirection, spacing
  end

  return width + ((width + spacing) * (MAX_BOSS_FRAMES - 1)), height, growthDirection, spacing
end

ConfigureBossHeader = function()
  local anchor = UF:GetPositionConfig("boss1", false)
  local width, height, growthDirection, spacing = GetBossHeaderSize()

  BossHeader:SetSize(width, height)

  local parent = ResolveRelativeToObject(anchor, BossHeader, "boss1")
  BossHeader:ClearAllPoints()
  BossHeader:SetPoint(anchor.point, parent, anchor.relativePoint, Round(anchor.x), Round(anchor.y))
  BossHeader:Show()

  return BossHeader, growthDirection, spacing
end

local function GetAnchorCoordinate(width, height, point)
  local x = width * 0.5
  if point:find("LEFT", 1, true) then
    x = 0
  elseif point:find("RIGHT", 1, true) then
    x = width
  end

  local y = height * 0.5
  if point:find("TOP", 1, true) then
    y = height
  elseif point:find("BOTTOM", 1, true) then
    y = 0
  end

  return x, y
end

local function GetAnchoredIconBounds(anchorX, anchorY, anchorPoint, width, height)
  local left = anchorX - (width * 0.5)
  if anchorPoint:find("LEFT", 1, true) then
    left = anchorX
  elseif anchorPoint:find("RIGHT", 1, true) then
    left = anchorX - width
  end

  local bottom = anchorY - (height * 0.5)
  if anchorPoint:find("TOP", 1, true) then
    bottom = anchorY - height
  elseif anchorPoint:find("BOTTOM", 1, true) then
    bottom = anchorY
  end

  return left, left + width, bottom + height, bottom
end

local function GetAuraDisplayBounds(frameWidth, frameHeight, healthHeight, display)
  local look = ns.UFAuraFilters.BuildLook(display)
  if look.showAs == "GLOW" or look.showAs == "HEALTH" then
    return 0, frameWidth, frameHeight, 0
  end

  local metrics = UFAuraLayout.ResolveDisplayMetrics(
    frameWidth,
    healthHeight,
    1,
    false,
    display
  )
  local buttonWidth, buttonHeight = UFAuraLayout.ResolveButtonSize(
    look,
    metrics.size,
    frameWidth,
    frameHeight,
    1
  )
  local anchorX, anchorY = GetAnchorCoordinate(
    frameWidth,
    frameHeight,
    display.relativePoint
  )
  anchorX = anchorX + Round(display.xOffset)
  anchorY = anchorY + Round(display.yOffset)

  local left
  local right
  local top
  local bottom

  for index = 1, metrics.maxIcons do
    local xOffset, yOffset = UFAuraLayout.GetIconOffset(metrics, index)
    local iconLeft, iconRight, iconTop, iconBottom = GetAnchoredIconBounds(
      anchorX + xOffset,
      anchorY + yOffset,
      display.anchorPoint,
      buttonWidth,
      buttonHeight
    )

    left = left and math_min(left, iconLeft) or iconLeft
    right = right and math_max(right, iconRight) or iconRight
    top = top and math_max(top, iconTop) or iconTop
    bottom = bottom and math_min(bottom, iconBottom) or iconBottom
  end

  return left, right, top, bottom
end

local function GetUnitFrameAuraSnapInsets(unitKey, owner)
  if unitKey ~= "target" and unitKey ~= "focus" and unitKey ~= "boss1" then
    return 0, 0, 0, 0
  end

  local frame = owner.frames[unitKey]
  if not frame then
    return 0, 0, 0, 0
  end

  local cfg = owner:ResolveUnitConfig(unitKey)

  local frameWidth, frameHeight = UFStyle.ResolveFrameSize(cfg)
  local healthHeight = frame.Health:GetHeight()
  if healthHeight <= 0 then
    local layout = UFStyle.CalculateFrameLayout(cfg, owner.db.profile, {
      forceNoPower = FORCE_NO_POWER[unitKey] == true,
    })
    healthHeight = layout.healthHeight
  end

  local auraDB = ns.UFAuraFilters.BuildFrameAuraDB(frame, unitKey)
  if auraDB.enabled == false then
    return 0, 0, 0, 0
  end

  local left = 0
  local right = frameWidth
  local top = frameHeight
  local bottom = 0

  for _, display in pairs(auraDB.customDisplays) do
    if UFAuraContainers.IsDisplayEnabled(auraDB, display) then
      local displayLeft, displayRight, displayTop, displayBottom = GetAuraDisplayBounds(
        frameWidth,
        frameHeight,
        healthHeight,
        display
      )
      left = math_min(left, displayLeft)
      right = math_max(right, displayRight)
      top = math_max(top, displayTop)
      bottom = math_min(bottom, displayBottom)
    end
  end

  return
    Round(math_max(0, -left)),
    Round(math_max(0, right - frameWidth)),
    Round(math_max(0, top - frameHeight)),
    Round(math_max(0, -bottom))
end

local function PositionBossHolder(holder, unit, cfg)
  local header, growthDirection, spacing = ConfigureBossHeader()
  local index = GetBossIndex(unit)
  local width, height = UFStyle.ResolveFrameSize(cfg)

  holder:SetParent(UIParent)
  holder:SetSize(width, height)
  holder:ClearAllPoints()

  if index == 1 then
    if growthDirection == "UP" then
      holder:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 0, 0)
    elseif growthDirection == "RIGHT" then
      holder:SetPoint("LEFT", header, "LEFT", 0, 0)
    elseif growthDirection == "LEFT" then
      holder:SetPoint("RIGHT", header, "RIGHT", 0, 0)
    else
      holder:SetPoint("TOPRIGHT", header, "TOPRIGHT", 0, 0)
    end
  else
    local previous = GetSingleUnitHolder("boss" .. (index - 1)) or header

    if growthDirection == "UP" then
      holder:SetPoint("BOTTOMRIGHT", previous, "TOPRIGHT", 0, spacing)
    elseif growthDirection == "RIGHT" then
      holder:SetPoint("LEFT", previous, "RIGHT", spacing, 0)
    elseif growthDirection == "LEFT" then
      holder:SetPoint("RIGHT", previous, "LEFT", -spacing, 0)
    else
      holder:SetPoint("TOPRIGHT", previous, "BOTTOMRIGHT", 0, -spacing)
    end
  end

  holder:Show()
end

local function ResolveSingleUnitHolderParent(cfg, frame, unit)
  local parentUnit = CHILD_SINGLE_UNIT_ANCHORS[unit]
  if parentUnit then
    local relativeTo = cfg.relativeTo
    local defaultRelativeTo = "PleebUI_UnitFrame_" .. parentUnit
    local defaultHolderName = GetSingleUnitHolderName(parentUnit)

    if relativeTo == nil
      or relativeTo == ""
      or relativeTo == defaultRelativeTo
      or relativeTo == defaultHolderName
    then
      return GetSingleUnitHolder(parentUnit) or UIParent
    end
  end

  return ResolveRelativeToObject(cfg, frame, unit)
end

EnsureSingleUnitPositionHolder = function(frame, unit, cfg)
  local position = CONTEXT_ROOT_UNITS[unit] and UF:GetPositionConfig(unit, false) or cfg
  local holder = frame.__puiPositionHolder or GetSingleUnitHolder(unit) or CreateFrame("Frame", GetSingleUnitHolderName(unit), UIParent)

  frame.__puiPositionHolder = holder

  if IsBossUnit(unit) then
    PositionBossHolder(holder, unit, cfg)
    return holder
  end

  local parent = ResolveSingleUnitHolderParent(position, frame, unit)
  local width, height = UFStyle.ResolveFrameSize(cfg)

  holder:SetParent(UIParent)
  holder:SetSize(width, height)
  holder:ClearAllPoints()
  holder:SetPoint(position.point, parent, position.relativePoint, Round(position.x), Round(position.y))
  holder:Show()

  return holder
end

local function ApplySingleUnitFlags(frame, unit)
  frame.__puiSingleUnitKey = unit
  frame.__puiBossIndex = GetBossIndex(unit)
  frame.__puiForceNoPower = FORCE_NO_POWER[unit] == true
  frame.__puiUseIndividualRange = INDIVIDUAL_RANGE_UNITS[unit] == true

  if unit == "player" or unit == "pet" then
    frame.__puiSingleUnitFamily = "player"
  elseif unit == "target" or unit == "targettarget" then
    frame.__puiSingleUnitFamily = "target"
  elseif unit == "focus" or unit == "focustarget" then
    frame.__puiSingleUnitFamily = "focus"
  elseif IsBossUnit(unit) then
    frame.__puiSingleUnitFamily = "boss"
  end
end

local function NormalizeTextOverrideOwnership(config)
  local text = config.text
  if not text then
    return
  end

  if text.useOverrideFont == true then
    if text.nameUseCustomTypography == nil then
      text.nameUseCustomTypography = true
    end
    if text.healthUseCustomTypography == nil then
      text.healthUseCustomTypography = true
    end
    if text.powerUseCustomTypography == nil then
      text.powerUseCustomTypography = true
    end
    if text.nameUseCustomPosition == nil then
      text.nameUseCustomPosition = true
    end
    if text.healthUseCustomPosition == nil then
      text.healthUseCustomPosition = true
    end
    if text.powerUseCustomPosition == nil then
      text.powerUseCustomPosition = true
    end
  end

  text.useOverrideFont = nil
  text.nameUseGlobalFont = nil
  text.healthUseGlobalFont = nil
  text.powerUseGlobalFont = nil
end

function UF:EnsureConfigDefaults(db)
  MergeMissing(db, UFDefaults.Profile)

  for unit, defaults in pairs(UFDefaults.Player) do
    db.units[unit] = db.units[unit] or {}
    MergeMissing(db.units[unit], defaults)
  end

  for unit, defaults in pairs(UFDefaults.Target) do
    db.units[unit] = db.units[unit] or {}
    MergeMissing(db.units[unit], defaults)
  end

  for unit, defaults in pairs(UFDefaults.Focus) do
    db.units[unit] = db.units[unit] or {}
    MergeMissing(db.units[unit], defaults)
  end

  db.units.boss = db.units.boss or {}
  MergeMissing(db.units.boss, UFDefaults.Boss.boss)

  for index = 1, 5 do
    local unit = "boss" .. index
    db.units[unit] = db.units[unit] or {}
    MergeMissing(db.units[unit], UFDefaults.Boss[unit])
  end

  ns.UFAuraFilters.NormalizeDisplays(db.auras)

  for _, config in pairs(db.units) do
    NormalizeTextOverrideOwnership(config)

    if config.auras then
      ns.UFAuraFilters.NormalizeDisplays(config.auras)
    end
  end
end

function UF:GetDefaultUnitConfig(unit)
  if UFDefaults.Player[unit] then
    return UFDefaults.Player[unit]
  elseif UFDefaults.Target[unit] then
    return UFDefaults.Target[unit]
  elseif UFDefaults.Focus[unit] then
    return UFDefaults.Focus[unit]
  elseif unit == "boss" then
    return UFDefaults.Boss.boss
  elseif UFDefaults.Boss[unit] then
    return UFDefaults.Boss[unit]
  end
end

function UF:ResolveUnitConfig(unit, db)
  if not unit then
    return nil
  end

  db = db or self.db.profile

  if IsBossUnit(unit) then
    self._bossConfigProxy = self._bossConfigProxy or {}

    local proxy = self._bossConfigProxy[unit]
    if not proxy then
      proxy = {}
      self._bossConfigProxy[unit] = proxy

      setmetatable(proxy, {
        __index = function(t, key)
          local per = rawget(t, "__per")
          local shared = rawget(t, "__shared")

          if key == "enabled" or key == "point" or key == "relativeTo" or key == "relativePoint" or key == "x" or key == "y" then
            return per[key]
          end

          if per[key] ~= nil then
            return per[key]
          end

          return shared[key]
        end,
      })
    end

    proxy.__per = db.units[unit]
    proxy.__shared = db.units.boss
    return proxy
  end

  return db.units[unit]
end

function UF:GetTestFrameConfig(unit)
  local db = self.db.profile
  local cfg = self:ResolveUnitConfig(unit, db)

  return cfg, db, FORCE_NO_POWER[unit] == true
end

function UF:LayoutTestFrame(frame, unit)
  if InCombatLockdown() then
    return false
  end

  local cfg = self:ResolveUnitConfig(unit)
  if IsBossUnit(unit) then
    local index = GetBossIndex(unit)
    local mover = self.ghosts and self.ghosts.boss1
    local previous = ns.UnitFrameTest.presentationFrames.single["boss" .. (index - 1)]
    local anchor = index == 1 and (mover or BossHeader) or previous
    local _, _, direction, spacing = GetBossHeaderSize()
    frame:SetParent(UIParent)
    frame:ClearAllPoints()
    if index == 1 then
      local point = (direction == "UP") and "BOTTOMRIGHT"
        or (direction == "RIGHT") and "LEFT"
        or (direction == "LEFT") and "RIGHT" or "TOPRIGHT"
      frame:SetPoint(point, anchor, point, 0, 0)
    elseif direction == "UP" then
      frame:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT", 0, spacing)
    elseif direction == "RIGHT" then
      frame:SetPoint("LEFT", anchor, "RIGHT", spacing, 0)
    elseif direction == "LEFT" then
      frame:SetPoint("RIGHT", anchor, "LEFT", -spacing, 0)
    else
      frame:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -spacing)
    end
    frame:Show()
    return true
  end

  local mover = self.ghosts and self.ghosts[unit]
  if mover then
    frame:SetParent(UIParent)
    frame:ClearAllPoints()
    frame:SetAllPoints(mover)
    frame:Show()
    return true
  end

  local holder = EnsureSingleUnitPositionHolder(frame, unit, cfg)
  frame:SetParent(UIParent)
  frame:ClearAllPoints()
  frame:SetAllPoints(holder)
  frame:Show()
  return true
end

function UF:RefreshFrameColors(frame, flags)
  if not frame.__puiFrameLayout then
    return
  end

  local colors = UFStyle.GetUFThemeColors()

  if flags then
    local targeted = false

    if flags.healthColor then
      UFHealth.RefreshColors(frame, frame.config, colors)
      targeted = true
    elseif flags.healthMissingColor then
      UFHealth.RefreshMissingColor(frame, frame.config, colors)
      targeted = true
    end

    if flags.powerMissingColor then
      UFPower.RefreshColors(frame, frame.config, colors)
      targeted = true
    end

    if targeted then
      return
    end
  end

  ns.UFPresentation.ApplyStyle(frame, {
    config = frame.config,
    layout = frame.__puiFrameLayout,
    colors = colors,
    textColors = self.db.profile.colors,
    refreshOnly = true,
  })
end

function UF:RefreshFramePowerLayout(frame, cfg, opts)
  local unit = frame.__puiConfigUnit
  if not unit then
    return
  end

  local db = opts.db
  local textColors = db.colors
  local forceNoPower = opts.forceNoPower == true or FORCE_NO_POWER[unit] == true or frame.__puiForceNoPower == true
  local layout = UFStyle.CalculateFrameLayout(cfg, db, {
    forceNoPower = forceNoPower,
  })
  local colors = UFStyle.GetUFThemeColors()
  local powerWasEnabled = frame:IsElementEnabled("Power")

  frame.config = cfg
  frame.__puiFrameLayout = layout
  frame.__puiUseConfigText = opts.groupKind == "party" or opts.groupKind == "raid" or frame.__puiUseConfigText == true

  Presentation.Apply("UnitFrame", frame, {
    unit = unit,
    config = cfg,
    layout = layout,
    colors = colors,
    textColors = textColors,
    fontRevision = self._fontRev,
    skipVisibility = true,
    options = {
      forceNoPower = forceNoPower,
      groupKind = opts.groupKind,
      useConfigText = opts.groupKind == "party" or opts.groupKind == "raid",
    },
  })

  if frame.Power:IsShown() and not powerWasEnabled then
    frame.Power:ForceUpdate()
  end
end

function UF:ConstructUnitFrame(frame, unit, cfg, opts)
  frame.__puiUF_oUFInitialized = false
  frame.__puiConfigUnit = unit
  frame.config = cfg
  frame.__puiGroupKind = opts.groupKind
  frame.__puiUseClassColor = opts.useClassColor
  frame.__puiUseConfigText = opts.groupKind == "party" or opts.groupKind == "raid"
  frame.__puiAuraDBBuilder = opts.auraDBBuilder
  frame.__puiTrackingDBBuilder = opts.trackingDBBuilder
  frame.__puiTrackingDB = opts.trackingDBBuilder and opts.trackingDBBuilder(unit) or cfg.tracking
  frame.__puiEnableMouseover = nil


  if opts.singleUnit then
    ApplySingleUnitFlags(frame, unit)
  end

  frame:SetFrameStrata("LOW")
  frame:SetFrameLevel(1)
  frame:RegisterForClicks("AnyUp")

  UFStyle.BuildUnitFrameVisuals(frame, unit, cfg)

  UFMouseover.ApplyScripts(frame)

  if opts.groupKind == "party" or opts.groupKind == "raid" then
    UFIndicators.ConstructSharedUnitIndicators(frame)
    UFThreat.Construct(frame)
  end

  frame.__puiAuraContainerDB = ns.UFAuraFilters.BuildFrameAuraDB(frame, unit)

  if ns.Modules.CastBar.UnitLookup[unit] then
    ns.Modules.CastBar:AttachToUnitFrame(frame, unit)
  end

  if opts.groupKind == "party" or opts.groupKind == "raid" then
    UFFrameGlow.ConstructTargetHighlight(frame)
  end
end

function UF:PrepareFrameState(frame, unit, cfg, opts)
  if cfg.enabled == false then
    return nil
  end

  frame.__puiConfigUnit = unit
  frame.config = cfg
  frame.__puiGroupKind = opts.groupKind or frame.__puiGroupKind

  if opts.useClassColor ~= nil then
    frame.__puiUseClassColor = opts.useClassColor
  elseif unit == "player" then
    frame.__puiUseClassColor = cfg.useClassColor ~= false
  else
    frame.__puiUseClassColor = true
  end

  frame.__puiUseConfigText = opts.useConfigText == true
    or opts.groupKind == "party"
    or opts.groupKind == "raid"
  frame.__puiAuraDBBuilder = opts.auraDBBuilder or frame.__puiAuraDBBuilder
  frame.__puiTrackingDBBuilder = opts.trackingDBBuilder or frame.__puiTrackingDBBuilder
  frame.__puiTrackingDB = frame.__puiTrackingDBBuilder
    and frame.__puiTrackingDBBuilder(unit)
    or cfg.tracking
  frame.__puiEnableMouseover = nil

  local forceNoPower = opts.forceNoPower == true
    or FORCE_NO_POWER[unit] == true
    or frame.__puiForceNoPower == true
  local layout = UFStyle.CalculateFrameLayout(cfg, opts.db, {
    forceNoPower = forceNoPower,
  })

  frame.__puiFrameLayout = layout

  return {
    unit = unit,
    config = cfg,
    db = opts.db,
    layout = layout,
    colors = UFStyle.GetUFThemeColors(),
    forceNoPower = forceNoPower,
    options = opts,
  }
end

function UF:ApplyFrameAppearance(frame, state, refreshOnly)
  ns.UFPresentation.ApplyStyle(frame, {
    config = state.config,
    layout = state.layout,
    colors = state.colors,
    textColors = state.db.colors,
    useClassColor = frame.__puiUseClassColor,
    refreshOnly = refreshOnly == true,
  })
end

function UF:ApplyFrameLayout(frame, state)
  UFStyle.ApplyBarSmoothing(frame)
  ns.UFPresentation.ApplyGeometry(frame, {
    unit = state.unit,
    config = state.config,
    layout = state.layout,
    colors = state.colors,
    textColors = state.db.colors,
    fontRevision = self._fontRev,
    options = {
      forceNoPower = state.forceNoPower,
      groupKind = state.options.groupKind,
      useConfigText = state.options.groupKind == "party" or state.options.groupKind == "raid",
    },
  })
end

function UF:ApplyFrameIndicators(frame, state)
  local absorbTexture = UFStyle.ResolveStatusbarTexture("absorb", state.unit, state.config)
  UFHealPrediction.Configure(frame, absorbTexture)
  UFIndicators.ConstructNativeStatusElements(frame, state.unit, state.config)

  if state.options.groupKind == "party" or state.options.groupKind == "raid" then
    UFIndicators.ConfigureSharedUnitIndicators(frame, state.layout)
    UFFrameGlow.UpdateSharedTargetHighlight(frame)
    UFThreat.Configure(frame)
  end

  if ns.Modules.CastBar.UnitLookup[state.unit] then
    ns.Modules.CastBar:UpdateUnitLayout(state.unit)
  end
end

function UF:ApplyFramePosition(frame, state)
  if state.options.skipPosition == true then
    return
  end

  local holder = EnsureSingleUnitPositionHolder(frame, state.unit, state.config)
  frame:ClearAllPoints()
  frame:SetAllPoints(holder)
end

function UF:ApplyFrameVisibilityAndRange(frame, state)
  frame:SetAlpha(1)

  if state.options.groupKind == nil then
    if frame.isForced == true or UnitExists(state.unit) or state.unit == "player" then
      frame:Show()
    else
      frame:Hide()
    end
  end

  if state.options.groupKind ~= nil or frame.__puiUseIndividualRange == true then
    Range.RegisterFrame(
      state.options.rangeOwner or self,
      frame,
      state.db.range
    )
  end
end

function UF:SuspendFrameElements(frame)
  if frame.__puiElementsPaused == true then
    return
  end

  frame.__puiElementsPaused = true
  frame.__puiTextApplyUnit = nil
  frame.Health.__puiHealthMaxDrawn = nil
  frame:PauseAllElements()

  for index = 1, #TAG_TEXT_FIELDS do
    UFText.TagOrClearFrame(frame, frame[TAG_TEXT_FIELDS[index]], "")
  end
end

function UF:RestoreFrameElements(frame, unit)
  if frame.__puiElementsPaused ~= true or not unit then
    return
  end

  frame.__puiElementsPaused = nil
  frame:ResumeAllElements()
  UFText.RefreshTextForFrame(frame, self._fontRev)

  UFAuraContainers.RestoreConfiguredState(frame)
end

function UF:RefreshUnitFrame(frame, unit, cfg, opts, mode)
  if not unit then
    return
  end

  if mode == "data" then
    local activeUnit = frame.__unit
    frame.config = cfg
    self:RestoreFrameElements(frame, activeUnit)
    frame:UpdateAllElements("PUI_UNITFRAME_DATA")
    return
  elseif mode == "text" then
    frame.config = cfg
    UFText.RefreshTextForFrame(frame, self._fontRev)
    return
  end

  local state = self:PrepareFrameState(frame, unit, cfg, opts)
  if not state then
    self:DisableFrameRuntime(frame)
    return
  end

  self:RestoreFrameElements(frame, frame.__unit)
  UFMouseover.ApplyScripts(frame)
  if ns.Client.IsForever and state.unit == "target" and ns.UFTargetComboPoints.supported then
    ns.UFTargetComboPoints.Configure(frame, state.config.showComboPoints == true)
  end

  if mode == "visibility" then
    self:ApplyFramePosition(frame, state)
    self:ApplyFrameVisibilityAndRange(frame, state)
    return
  elseif mode == "appearance" then
    self:ApplyFrameAppearance(frame, state, true)
    return
  elseif mode == "healthPrediction" then
    local predictionTexture = UFStyle.ResolveStatusbarTexture("absorb", state.unit, state.config)
    UFHealPrediction.Configure(frame, predictionTexture)
    return
  elseif mode == "indicators" then
    UFIndicators.ConstructNativeStatusElements(frame, state.unit, state.config)
    return
  elseif mode == "resize" then
    self:ApplyFrameAppearance(frame, state, false)
    self:ApplyFrameLayout(frame, state)

    local absorbTexture = UFStyle.ResolveStatusbarTexture("absorb", state.unit, state.config)
    UFHealPrediction.Configure(frame, absorbTexture)
    UFIndicators.ConstructNativeStatusElements(frame, state.unit, state.config)

    self:ApplyFramePosition(frame, state)
    UFAuraContainers.Configure(frame)
    return
  elseif mode == "layout" then
    self:ApplyFramePosition(frame, state)
    return
  end

  self:ApplyFrameAppearance(frame, state, false)
  self:ApplyFrameLayout(frame, state)
  self:ApplyFrameIndicators(frame, state)
  self:ApplyFramePosition(frame, state)
  UFAuraContainers.Configure(frame)
  self:ApplyFrameVisibilityAndRange(frame, state)

  if mode == "all" then
    frame:UpdateAllElements("PUI_UNITFRAME_UPDATE")
  end
end

function UF:DisableFrameRuntime(frame)
  Range.Detach(frame)
  self:SuspendFrameElements(frame)

  frame:Hide()
end

function UF:RegisterSingleStyle()
  if self._singleStyleRegistered then
    return
  end

  self._singleStyleRegistered = true

  oUF:RegisterStyle("PleebUI_SingleUnitFrame", function(frame, unit)
    local cfg = UF:ResolveUnitConfig(unit)
    UF:ConstructUnitFrame(frame, unit, cfg, {
      singleUnit = true,
    })
  end)
end

function UF:SpawnUnit(unit)
  if InCombatLockdown() then
    QueueDeferredRefresh(self, {
      unit = unit,
      mode = "all",
    })
    return nil
  end

  local cfg = self:ResolveUnitConfig(unit)
  if self.db.profile.enabled == false then
    if self.frames[unit] then
      self.frames[unit]:Hide()
    end
    return nil
  end

  if cfg.enabled == false then
    if self.db.profile.hideBlizzard == true then
      DisableBlizzardUnit(unit)
    end

    if self.frames[unit] then
      self.frames[unit]:Hide()
    end
    return nil
  end

  if self.frames[unit] then
    self.units[unit] = self.frames[unit]
    self[unit] = self.frames[unit]

    self:RefreshUnitFrame(self.frames[unit], unit, cfg, {
      db = self.db.profile,
      singleUnit = true,
    }, "all")
    return self.frames[unit]
  end

  self:RegisterSingleStyle()

  local previousStyle = oUF:GetActiveStyle()
  oUF:SetActiveStyle("PleebUI_SingleUnitFrame")

  local frame = oUF:Spawn(unit, "PleebUI_UnitFrame_" .. unit)

  oUF:SetActiveStyle(previousStyle)

  if unit == "boss1" then
    DisableBlizzardBossContainer()
  end

  self.frames[unit] = frame
  self.units[unit] = frame
  self[unit] = frame

  self:RefreshUnitFrame(frame, unit, cfg, {
    db = self.db.profile,
    singleUnit = true,
  }, "all")

  return frame
end

function UF:HideSingleUnitFrame(unit)
  local frame = self.frames[unit]
  if frame then
    self:DisableFrameRuntime(frame)
  end
end


function UF:IterateSingleFrames(callback)
  for _, frame in pairs(self.frames) do
    callback(frame)
  end
end

function UF:IterateHeaderChildren(header, callback)
  local index = 1
  local frame = header:GetAttribute("child1")

  while frame do
    if frame.__puiUF_oUFInitialized == true then
      callback(frame, index)
    end

    index = index + 1
    frame = header:GetAttribute("child" .. index)
  end
end



function UF:RefreshNameTags()
  self:IterateSingleFrames(function(frame)
    UFText.RefreshTextForFrame(frame, self._fontRev)
  end)
end


function UF:RefreshMouseoverSettings()
  UFMouseover.InvalidateRuntimeConfigCache()

  self:IterateSingleFrames(function(frame)
    UFMouseover.RefreshFrame(frame)
  end)
end

local function RefreshAuraSnapMovers(unit)
  if InCombatLockdown() then
    return
  end

  if unit == nil then
    FrameUtil:RefreshGhostMover("UF_target")
    FrameUtil:RefreshGhostMover("UF_focus")
    FrameUtil:RefreshGhostMover("UF_boss1")
  elseif unit == "target" or unit == "focus" then
    FrameUtil:RefreshGhostMover("UF_" .. unit)
  elseif unit == "boss" or IsBossUnit(unit) then
    FrameUtil:RefreshGhostMover("UF_boss1")
  end
end

function UF:RefreshAuraDisplay(flags)
  local unit = flags and flags.unit

  if unit == "boss" then
    for index = 1, MAX_BOSS_FRAMES do
      local frame = self.frames["boss" .. index]
      if frame then
        UFAuraContainers.RefreshFrame(frame, flags)
      end
    end
    RefreshAuraSnapMovers(unit)
    return
  end

  if unit then
    local frame = self.frames[unit]
    if frame then
      UFAuraContainers.RefreshFrame(frame, flags)
    end
    RefreshAuraSnapMovers(unit)
    return
  end

  self:IterateSingleFrames(function(frame)
    UFAuraContainers.RefreshFrame(frame, flags)
  end)
  RefreshAuraSnapMovers(nil)
end

function UF:PLAYER_SPECIALIZATION_CHANGED(_, unit)
  if unit ~= "player" then
    return
  end

  for unitKey, config in pairs(self.db.profile.units) do
    if config.auras then
      UFAuraContainers.RefreshSpecializationDisplays(config.auras, function(request)
        request.unit = unitKey
        self:RefreshAuraDisplay(request)
      end)
    end
  end
end

local function GetUnitFrameOptionsTab(unitKey)
  if unitKey == "player" then
    return "player"
  elseif unitKey == "target" then
    return "target"
  elseif unitKey == "targettarget" then
    return "targettarget"
  elseif unitKey == "focus" then
    return "focus"
  elseif unitKey == "focustarget" then
    return "focustarget"
  elseif unitKey == "boss1" then
    return "boss"
  elseif unitKey == "pet" then
    return "special"
  end

  return "general"
end

function UF:EnsureMovers()
  local function SavePosition(unitKey, owner, mover)
    local cfg = owner:GetPositionConfig(unitKey, true)
    if CONTEXT_ROOT_UNITS[unitKey]
      and owner:GetPositionEditContext(unitKey) ~= "Shared"
      and cfg == owner.db.profile.units[unitKey]
    then
      FrameUtil:RefreshGhostMover("UF_" .. unitKey)
      return
    end

    local xOfs, yOfs = FrameUtil.GetMoverOffsets(mover)

    cfg.point = "CENTER"
    cfg.relativeTo = "UIParent"
    cfg.relativePoint = "CENTER"
    cfg.x = Round(xOfs)
    cfg.y = Round(yOfs)

    if InCombatLockdown() then
      return
    end

    if CONTEXT_ROOT_UNITS[unitKey] then
      if cfg == owner:GetPositionConfig(unitKey, false) then
        owner:ApplyActivePositionHolders(unitKey)
      end
    else
      local real = owner.frames[unitKey]
      if real then
        local holder = EnsureSingleUnitPositionHolder(real, unitKey, cfg)
        real:ClearAllPoints()
        real:SetAllPoints(holder)
        if unitKey == "player" then
          UFIndicators.RefreshPlayerRaidTargetIndicator(real)
        end
      end
    end
  end

  FrameUtil.EnsureGhostMovers(self, {
    labels = GHOST_LABELS,
    moduleKey = "unitFrames",
    moduleLabel = "Unit Frames",
    keyPrefix = "UF_",
    frameNamePrefix = "PleebUI_UF_Ghost_",
    optionsString = function(unitKey)
      return "unitframes," .. GetUnitFrameOptionsTab(unitKey)
    end,
    overlayBelowFrame = false,
    quickSettings = function(unitKey)
      return ns.UnitFrameTest:OpenQuickSettings("UF_" .. unitKey)
    end,
    smartSnap = function(unitKey, owner)
      local function IsActive()
        return owner.db.profile.enabled ~= false
          and owner:ResolveUnitConfig(unitKey).enabled ~= false
      end

      if unitKey == "player" then
        return {
          family = "unitFramesPlayer",
          families = { combatBars = true },
          isRuntimeActive = IsActive,
          syncAxis = "WIDTH",
          syncWidthMin = UF.SIZE_FIELDS.playerWidth.min,
          syncWidthMax = UF.SIZE_FIELDS.playerWidth.max,
          getSyncWidth = function()
            return owner:ResolveUnitConfig("player").width
          end,
          applySyncWidth = function(width)
            owner:ResolveUnitConfig("player").width = Round(width)
            FrameUtil:RefreshGhostMover("UF_player")
            owner:RefreshSingleUnit("player", "resize")

            if ns.TestMode:IsActive() then
              ns.TestMode:Refresh("unitframes", "smart-snap-width", "uf.singleSettings")
            end
          end,
        }
      elseif unitKey == "target" or unitKey == "targettarget" then
        return {
          family = "unitFramesTarget",
          isRuntimeActive = IsActive,
          getSnapInsets = function()
            return GetUnitFrameAuraSnapInsets(unitKey, owner)
          end,
        }
      elseif unitKey == "focus" or unitKey == "focustarget" then
        return {
          family = "unitFramesFocus",
          isRuntimeActive = IsActive,
          getSnapInsets = function()
            return GetUnitFrameAuraSnapInsets(unitKey, owner)
          end,
        }
      elseif unitKey == "pet" then
        return {
          family = "unitFramesPet",
          isRuntimeActive = IsActive,
        }
      elseif unitKey == "boss1" then
        return {
          family = "unitFramesBoss",
          families = {
            unitFramesFocus = true,
            unitFramesTarget = true,
          },
          isRuntimeActive = IsActive,
          syncAxis = "NONE",
          getSnapInsets = function()
            return GetUnitFrameAuraSnapInsets(unitKey, owner)
          end,
        }
      end

      return nil
    end,
    overlayInsets = function(unitKey, owner)
      return GetUnitFrameAuraSnapInsets(unitKey, owner)
    end,
    liveFrame = function(unitKey, owner)
      if unitKey == "boss1" then
        return BossHeader
      end

      return owner.frames[unitKey]
    end,
    getConfig = function(unitKey, owner)
      return owner:ResolveUnitConfig(unitKey)
    end,
    getSize = function(unitKey, owner, cfg)
      if cfg.enabled == false then
        return nil, nil
      end

      if unitKey == "boss1" then
        local width, height = GetBossHeaderSize()
        return Round(width), Round(height)
      end

      return UFStyle.ResolveFrameSize(cfg)
    end,
    getPoint = function(unitKey, owner, cfg)
      local position = owner:GetPositionConfig(unitKey, true)
      local relTo = ResolveSingleUnitHolderParent(position, owner.frames[unitKey], unitKey)
      return position.point, relTo, position.relativePoint, Round(position.x), Round(position.y)
    end,
    shouldShow = function(unitKey, owner, cfg)
      return owner.db.profile.enabled ~= false
        and cfg.enabled ~= false
        and ns.Flags.IsEditing == true
    end,
    onGhostSavePosition = SavePosition,
    onGhostResetPosition = function(unitKey, owner)
      local cfg = owner:GetPositionConfig(unitKey, true)
      local defaults = owner:GetDefaultUnitConfig(unitKey)

      cfg.point = defaults.point
      cfg.relativeTo = defaults.relativeTo
      cfg.relativePoint = defaults.relativePoint
      cfg.x = defaults.x
      cfg.y = defaults.y

      if CONTEXT_ROOT_UNITS[unitKey] then
        if cfg == owner:GetPositionConfig(unitKey, false) then
          owner:ApplyActivePositionHolders(unitKey)
        end
      else
        owner:RefreshSingleUnit(unitKey, "layout")
      end

      FrameUtil:RefreshGhostMover("UF_" .. unitKey)
    end,
    onGhostDragStop = function()
      if ns.TestMode:IsActive() then
        ns.TestMode:Refresh("unitframes", "mover", "uf.singleSettings")
      end
    end,
  })
end

function UF:SetMoversVisible(show)
  if show then
    self:EnsureMovers()
  elseif self.frames.player then
    UFIndicators.RefreshPlayerRaidTargetIndicator(self.frames.player)
  end

  FrameUtil.SetGhostMoversVisible(self, show, {
    keyPrefix = "UF_",
    isEnabled = function(owner)
      return owner.db.profile.enabled ~= false
    end,
  })
end

function UF:IsPlayerFrameActive()
  return self.__puiRuntimeAvailable == true
    and self.db.profile.enabled ~= false
    and self.frames.player ~= nil
    and self:ResolveUnitConfig("player").enabled ~= false
end

function UF:NotifyPlayerFrameActive()
  local active = self:IsPlayerFrameActive()
  if self.__puiPlayerFrameActive == active then
    return
  end

  self.__puiPlayerFrameActive = active
  if ns.Modules.PRD then ns.Modules.PRD:RefreshPlayerHealthReplacement() end
end

function UF:RefreshSingleUnit(unit, mode)
  if InCombatLockdown() then
    QueueDeferredRefresh(self, {
      unit = unit,
      mode = mode or "resize",
    })
    return
  end

  local db = self.db.profile
  mode = mode or "resize"

  if db.enabled == false then
    if unit == "boss" then
      for index = 1, 5 do
        self:HideSingleUnitFrame("boss" .. index)
      end
    else
      self:HideSingleUnitFrame(unit)
    end

    if unit == "player" then
      self:NotifyPlayerFrameActive()
    end
    return
  end

  if mode == "all" or mode == "appearance" then
    UFStyle.ResolveMedia(self)
  end

  local function RefreshUnit(unitToken)
    local cfg = self:ResolveUnitConfig(unitToken, db)
    local frame = self.frames[unitToken]

    if cfg.enabled == false then
      self:HideSingleUnitFrame(unitToken)

      if db.hideBlizzard == true then
        DisableBlizzardUnit(unitToken)
      end

      return
    end

    if not frame or mode == "all" or mode == "spawns" then
      self:SpawnUnit(unitToken)
      return
    end

    self:RefreshUnitFrame(frame, unitToken, cfg, {
      db = db,
      singleUnit = true,
    }, mode)
  end

  if unit == "boss" then
    for index = 1, 5 do
      RefreshUnit("boss" .. index)
    end

    FrameUtil:RefreshGhostMover("UF_boss1")
    FrameUtil.RefreshSmartSnapState("UF_boss1")
    return
  end

  RefreshUnit(unit)

  if unit == "player" then
    FrameUtil:RefreshGhostMover("UF_player")
    FrameUtil.RefreshSmartSnapState("UF_player")
    self:NotifyPlayerFrameActive()
  elseif unit == "target" or unit == "focus" then
    FrameUtil:RefreshGhostMover("UF_" .. unit)
    FrameUtil.RefreshSmartSnapState("UF_" .. unit)
  end
end

function UF:SafeRefresh(mode)
  local flags = type(mode) == "table" and mode or nil
  if flags then
    if flags.mode then
      mode = flags.mode
    elseif flags.resize then
      mode = "resize"
    elseif flags.layout then
      mode = "layout"
    elseif flags.appearance then
      mode = "appearance"
    elseif flags.visibility then
      mode = "visibility"
    elseif flags.data then
      mode = "data"
    elseif flags.text then
      mode = "text"
    elseif flags.range then
      mode = "range"
    else
      mode = "all"
    end
  end

  if InCombatLockdown() then
    QueueDeferredRefresh(self, flags or mode or "all")
    return
  end

  local db = self.db.profile
  mode = mode or "all"
  local completesInitialRefresh = mode == "all" and (not flags or not flags.unit)

  if flags and flags.unit then
    self:RefreshSingleUnit(flags.unit, mode)
    return
  end

  if db.enabled == false then
    self:IterateSingleFrames(function(frame)
      self:DisableFrameRuntime(frame)
    end)
    self:NotifyPlayerFrameActive()
    if completesInitialRefresh then
      self._initialRefreshComplete = true
    end
    return
  end

  if mode == "text" then
    self._fontRev = self._fontRev + 1
    self:IterateSingleFrames(function(frame)
      UFText.RefreshTextForFrame(frame, self._fontRev)
    end)
  elseif mode == "range" then
    Range.RefreshRangeOwnerConfig(self, db.range)
  else
    for index = 1, #SINGLE_UNITS do
      self:RefreshSingleUnit(SINGLE_UNITS[index], mode)
    end
  end

  if mode == "visibility" or mode == "all" then
    self:EnsureMovers()
  end

  if mode == "data" or mode == "all" then
    self:RefreshNameTags()
  end

  if completesInitialRefresh then
    self._initialRefreshComplete = true
  end
end



local unitDispatchRegistered = false

function UF.AfterStyleCallback(frame)
  frame.__puiUF_oUFInitialized = true

  if not unitDispatchRegistered and ns.Pleebug:IsDebuggingEnabled() then
    local onEvent = frame:GetScript("OnEvent")
    if type(onEvent) == "function" and not issecretvalue(onEvent) then
      local cpu = ns.Pleebug.CPU
      cpu:RegisterFunction("Unitframes", nil, "Unit frame event dispatch", onEvent, { kind = "frame-script" })
      cpu:RegisterFunction("Unitframes", nil, "Update all elements", frame.UpdateAllElements, { kind = "frame-script" })
      unitDispatchRegistered = true
    end
  end

  if frame.config and frame.config.hideHealth == true then
    frame:DisableElement("Health")
  end

  if frame.__puiGroupKind == "party" then
    if frame.childType ~= "pet" then
      ns.Modules.PartyFrames:Update_PartyFrames(frame)
    end
  elseif frame.__puiGroupKind == "raid" then
    ns.Modules.RaidFrames:Update_RaidFrames(frame)
  end
end

function UF:PLAYER_ENTERING_WORLD()
  self:UnregisterEvent("PLAYER_ENTERING_WORLD")

  if self._initialRefreshComplete == true then
    return
  end

  self.__puiDeferredRefresh = nil
  self:UnregisterEvent("PLAYER_REGEN_ENABLED")
  self:SafeRefresh("all")
end

function UF:PLAYER_REGEN_ENABLED()
  self:UnregisterEvent("PLAYER_REGEN_ENABLED")

  if self._pendingPositionApply then
    self:ApplyActivePositionHolders()
  end
  if self._pendingPositionGroup then
    local context = self._pendingPositionGroup
    self._pendingPositionGroup = nil
    self:PromptPositionContext(context)
  end

  FlushDeferredRefreshes(
    self,
    function(mode)
      self:SafeRefresh(mode)
    end,
    function(unit, mode)
      self:RefreshSingleUnit(unit, mode)
    end
  )
end

function UF:OnInitialize()
  self._fontRev = 0
  self._styleRev = 0
  self.Media = {}
  self.db = Addon.UnitFramesDB

  self.frames = {}
  self.units = {}

  self:EnsureConfigDefaults(self.db.profile)
  UFStyle.ResolveMedia(self)

  if not self.__puiInitCallbackRegistered then
    self.__puiInitCallbackRegistered = true
    oUF:RegisterInitCallback(UF.AfterStyleCallback)
  end

  UFTags.RegisterOUFTags()
end

function UF:StartRuntime()
  self.__puiRuntimeAvailable = true
  self._lastPositionGroup = CurrentGroupContext()
  self:RegisterEvent("GROUP_ROSTER_UPDATE")
  if not ns.Client.IsForever then
    self:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
  end
  local positionSettings = self:GetPositionSettings()
  if positionSettings.switchMode == "Auto" then
    positionSettings.active = self._lastPositionGroup
  end
  self:EnsureMovers()

  if self._initialRefreshComplete ~= true then
    self:RegisterEvent("PLAYER_ENTERING_WORLD")
  end

  oUF:Factory(function()
    self:RegisterSingleStyle()
    self:SafeRefresh("all")
  end)

  self.__puiLastFrameScale = ns.Pixel.GetOnePixel()

  if not self.__puiFrameScaleListener then
    self.__puiFrameScaleListener = function(_, scale)
      if self.__puiLastFrameScale == scale then
        return
      end

      self.__puiLastFrameScale = scale
      self:SafeRefresh("all")

      local party = ns.Modules.PartyFrames
      if party.db then
        party:SafeRefresh("all")
      end

      local raid = ns.Modules.RaidFrames
      if raid.db then
        raid:SafeRefresh("all")
      end
    end
  end

  ns.FrameScale:RegisterScaleListener(self.__puiFrameScaleListener)
  UFTags.RegisterNicknameCallback()
  UFTags.RefreshNicknames()
  self:NotifyPlayerFrameActive()
end

function UF:OnEnable()
  ns.JobQueue:ScheduleStart(self)
end

function UF:OnDisable()
  ns.JobQueue:Cancel(self)
  self.__puiRuntimeAvailable = nil
  UFTags.UnregisterNicknameCallback()

  if self.__puiFrameScaleListener then
    ns.FrameScale:UnregisterScaleListener(self.__puiFrameScaleListener)
  end

  self:UnregisterAllEvents()
  self.__puiDeferredRefresh = nil
  self._pendingPositionApply = nil
  self._pendingPositionGroup = nil
  self.__puiLastFrameScale = nil

  self:IterateSingleFrames(function(frame)
    self:DisableFrameRuntime(frame)
  end)

  self:NotifyPlayerFrameActive()
end

function UF:OnProfileChanged()
  self._pendingPositionApply = nil
  self._pendingPositionGroup = nil
  self._positionEditContexts = nil
  self._lastPositionGroup = CurrentGroupContext()
  local positionSettings = self:GetPositionSettings()
  if positionSettings.switchMode == "Auto" then
    positionSettings.active = self._lastPositionGroup
  end
  self:SafeRefresh("all")
  UFTags.RefreshNicknames()
end

-- What party and raid frames have in common. Each module adds IterateFrames and InvalidateAuraDB.
local GroupedFrames = {}
UF.GroupedFrames = GroupedFrames

function GroupedFrames:RefreshText()
  self._fontRev = self._fontRev + 1

  self:IterateFrames(function(frame)
    UFText.RefreshTextForFrame(frame, self._fontRev)
  end)
end

function GroupedFrames:RefreshAuraDisplay(flags)
  UFAuraContainers.QueueGroupedRefresh(self, flags, self.InvalidateAuraDB, self.IterateFrames)
end

function GroupedFrames:PLAYER_SPECIALIZATION_CHANGED(_, unit)
  if unit == "player" then
    UFAuraContainers.RefreshSpecializationDisplays(self.db.profile.auras, function(request)
      self:RefreshAuraDisplay(request)
    end)
  end
end

function GroupedFrames:RefreshTextures()
  UFStyle.ResolveMedia(UF)
  self:IterateFrames(UFStyle.UpdateFrameStyleElement)
end

function GroupedFrames:RefreshMouseoverSettings()
  UFMouseover.InvalidateRuntimeConfigCache()
  self:IterateFrames(UFMouseover.RefreshFrame)
end

function GroupedFrames:RefreshTargetHighlight()
  self:IterateFrames(UFFrameGlow.UpdateSharedTargetHighlight)
end

function GroupedFrames:RefreshRoleIcons(flags)
  self:IterateFrames(function(frame)
    if frame.isChild ~= true then
      UFIndicators.RefreshSharedUnitIndicators(frame, flags)
    end
  end)
end

function GroupedFrames:RefreshThreat()
  self:IterateFrames(UFThreat.Refresh)
end

function GroupedFrames:RefreshColors(flags)
  local useClassColor = self.db.profile.useClassColor ~= false

  self:IterateFrames(function(frame)
    frame.__puiUseClassColor = useClassColor
    UF:RefreshFrameColors(frame, flags)
  end)
end

function GroupedFrames:SafeRefresh(mode)
  if mode == "text" then
    self:RefreshText()
  elseif mode == "range" then
    Range.RefreshRangeOwnerConfig(self, self.db.profile.range)
  elseif mode == "layout" then
    self:RefreshLayout()
  elseif mode == "resize" or mode == "appearance" or mode == "data" then
    self:RefreshFrames(mode)
  else
    self:Refresh()
  end
end

local P = select(1, ns.Pleebug:DropIn(UF, { name = "UnitFrames.Core", trackEmbeddedEvents = true }))


  UF.EnsureConfigDefaults = P:Def("UF.EnsureConfigDefaults", UF.EnsureConfigDefaults)
  UF.GetDefaultUnitConfig = P:Def("UF.GetDefaultUnitConfig", UF.GetDefaultUnitConfig)
  UF.ResolveUnitConfig = P:Def("UF.ResolveUnitConfig", UF.ResolveUnitConfig)
  UF.GetTestFrameConfig = P:Def("UF.GetTestFrameConfig", UF.GetTestFrameConfig)
  UF.LayoutTestFrame = P:Def("UF.LayoutTestFrame", UF.LayoutTestFrame)
  UF.RefreshFrameColors = P:Def("UF.RefreshFrameColors", UF.RefreshFrameColors)
  UF.RefreshFramePowerLayout = P:Def("UF.RefreshFramePowerLayout", UF.RefreshFramePowerLayout)
  UF.ConstructUnitFrame = P:Def("UF.ConstructUnitFrame", UF.ConstructUnitFrame)
  UF.PrepareFrameState = P:Def("UF.PrepareFrameState", UF.PrepareFrameState)
  UF.ApplyFrameAppearance = P:Def("UF.ApplyFrameAppearance", UF.ApplyFrameAppearance)
  UF.ApplyFrameLayout = P:Def("UF.ApplyFrameLayout", UF.ApplyFrameLayout)
  UF.ApplyFrameIndicators = P:Def("UF.ApplyFrameIndicators", UF.ApplyFrameIndicators)
  UF.ApplyFramePosition = P:Def("UF.ApplyFramePosition", UF.ApplyFramePosition)
  UF.ApplyFrameVisibilityAndRange = P:Def("UF.ApplyFrameVisibilityAndRange", UF.ApplyFrameVisibilityAndRange)
  UF.SuspendFrameElements = P:Def("UF.SuspendFrameElements", UF.SuspendFrameElements)
  UF.RestoreFrameElements = P:Def("UF.RestoreFrameElements", UF.RestoreFrameElements)
  UF.RefreshUnitFrame = P:Def("UF.RefreshUnitFrame", UF.RefreshUnitFrame)
  UF.DisableFrameRuntime = P:Def("UF.DisableFrameRuntime", UF.DisableFrameRuntime)
  UF.RegisterSingleStyle = P:Def("UF.RegisterSingleStyle", UF.RegisterSingleStyle)
  UF.SpawnUnit = P:Def("UF.SpawnUnit", UF.SpawnUnit)
  UF.HideSingleUnitFrame = P:Def("UF.HideSingleUnitFrame", UF.HideSingleUnitFrame)
  UF.IterateSingleFrames = P:Def("UF.IterateSingleFrames", UF.IterateSingleFrames)
  UF.IterateHeaderChildren = P:Def("UF.IterateHeaderChildren", UF.IterateHeaderChildren)
  UF.RefreshNameTags = P:Def("UF.RefreshNameTags", UF.RefreshNameTags)
  UF.RefreshMouseoverSettings = P:Def("UF.RefreshMouseoverSettings", UF.RefreshMouseoverSettings)
  UF.RefreshAuraDisplay = P:Def("UF.RefreshAuraDisplay", UF.RefreshAuraDisplay)
  UF.EnsureMovers = P:Def("UF.EnsureMovers", UF.EnsureMovers)
  UF.SetMoversVisible = P:Def("UF.SetMoversVisible", UF.SetMoversVisible)
  UF.RefreshSingleUnit = P:Def("UF.RefreshSingleUnit", UF.RefreshSingleUnit)
  UF.IsPlayerFrameActive = P:Def("UF.IsPlayerFrameActive", UF.IsPlayerFrameActive)
  UF.NotifyPlayerFrameActive = P:Def("UF.NotifyPlayerFrameActive", UF.NotifyPlayerFrameActive)
  UF.SafeRefresh = P:Def("UF.SafeRefresh", UF.SafeRefresh)
  UF.AfterStyleCallback = P:Def("UF.AfterStyleCallback", UF.AfterStyleCallback)
  UF.PLAYER_ENTERING_WORLD = P:Def("UF.PLAYER_ENTERING_WORLD", UF.PLAYER_ENTERING_WORLD)
  UF.PLAYER_REGEN_ENABLED = P:Def("UF.PLAYER_REGEN_ENABLED", UF.PLAYER_REGEN_ENABLED)
  UF.OnInitialize = P:Def("UF.OnInitialize", UF.OnInitialize)
  UF.StartRuntime = P:Def("UF.StartRuntime", UF.StartRuntime)
  UF.OnEnable = P:Def("UF.OnEnable", UF.OnEnable)
  UF.OnDisable = P:Def("UF.OnDisable", UF.OnDisable)
  UF.GROUP_ROSTER_UPDATE = P:Def("UF.GROUP_ROSTER_UPDATE", UF.GROUP_ROSTER_UPDATE)
  UF.GetPositionConfig = P:Def("UF.GetPositionConfig", UF.GetPositionConfig)
  UF.ActivatePositionContext = P:Def("UF.ActivatePositionContext", UF.ActivatePositionContext)
  UF.OnProfileChanged = P:Def("UF.OnProfileChanged", UF.OnProfileChanged)
  ResolveDeferredRefreshRequest = P:Def("ResolveDeferredRefreshRequest", ResolveDeferredRefreshRequest)
  AddDeferredMode = P:Def("AddDeferredMode", AddDeferredMode)
  QueueDeferredRefresh = P:Def("QueueDeferredRefresh", QueueDeferredRefresh)
  RunDeferredModes = P:Def("RunDeferredModes", RunDeferredModes)
  FlushDeferredRefreshes = P:Def("FlushDeferredRefreshes", FlushDeferredRefreshes)
  UF.QueueDeferredRefresh = QueueDeferredRefresh
  UF.FlushDeferredRefreshes = FlushDeferredRefreshes
  MergeMissing = P:Def("MergeMissing", MergeMissing)
  ResolveRelativeToObject = P:Def("ResolveRelativeToObject", ResolveRelativeToObject)
  GetSingleUnitHolderName = P:Def("GetSingleUnitHolderName", GetSingleUnitHolderName)
  GetSingleUnitHolder = P:Def("GetSingleUnitHolder", GetSingleUnitHolder)
  IsBossUnit = P:Def("IsBossUnit", IsBossUnit)
  GetBossIndex = P:Def("GetBossIndex", GetBossIndex)
  GetBossGrowthDirection = P:Def("GetBossGrowthDirection", GetBossGrowthDirection)
  GetBossHeaderSize = P:Def("GetBossHeaderSize", GetBossHeaderSize)
  ConfigureBossHeader = P:Def("ConfigureBossHeader", ConfigureBossHeader)
  GetAnchorCoordinate = P:Def("GetAnchorCoordinate", GetAnchorCoordinate)
  GetAnchoredIconBounds = P:Def("GetAnchoredIconBounds", GetAnchoredIconBounds)
  GetAuraDisplayBounds = P:Def("GetAuraDisplayBounds", GetAuraDisplayBounds)
  GetUnitFrameAuraSnapInsets = P:Def("GetUnitFrameAuraSnapInsets", GetUnitFrameAuraSnapInsets)
  PositionBossHolder = P:Def("PositionBossHolder", PositionBossHolder)
  ResolveSingleUnitHolderParent = P:Def("ResolveSingleUnitHolderParent", ResolveSingleUnitHolderParent)
  EnsureSingleUnitPositionHolder = P:Def("EnsureSingleUnitPositionHolder", EnsureSingleUnitPositionHolder)
  ApplySingleUnitFlags = P:Def("ApplySingleUnitFlags", ApplySingleUnitFlags)
  DisableBlizzardBossContainer = P:Def("DisableBlizzardBossContainer", DisableBlizzardBossContainer)
  DisableBlizzardUnit = P:Def("DisableBlizzardUnit", DisableBlizzardUnit)
  GetUnitFrameOptionsTab = P:Def("GetUnitFrameOptionsTab", GetUnitFrameOptionsTab)
  RefreshAuraSnapMovers = P:Def("RefreshAuraSnapMovers", RefreshAuraSnapMovers)

_G.PleebUIAPI:RegisterPlugin("PleebUI_UnitFrames", {
  name = "Unit Frames",
}):RegisterEditModeParticipant("singleUnits", {
  order = 100,
  onChanged = function(enable)
    UF:SetMoversVisible(enable)
    if not enable then
      UF._positionEditContexts = nil
      UF:ApplyActivePositionHolders()
    end
  end,
})

function UF:ApplyOptions(flags)
  local uf = self

  if flags.textures then
    ns.UFStyle.RefreshAllFrameTextures(uf)
  end

  if flags.mouseover then
    uf:RefreshMouseoverSettings()
  end

  if flags.auras then
    uf:RefreshAuraDisplay(flags)
  end

  local needsSafeRefresh = false
  for key, value in pairs(flags) do
    if value
      and key ~= "textures"
      and key ~= "mouseover"
      and key ~= "auras"
      and key ~= "unit"
      and key ~= "rebuildDB"
      and key ~= "displayID"
      and key ~= "auraChange"
      and key ~= "auraType"
      and key ~= "highlight"
      and key ~= "highlightState"
      and key ~= "highlightPresentation"
    then
      needsSafeRefresh = true
      break
    end
  end

  if needsSafeRefresh then
    uf:SafeRefresh(flags)
  end

  local testMode = ns.TestMode
  if testMode:IsActive() then
    testMode:Refresh("unitframes", "unit-frame-options", "uf.singleSettings")
  end
end

local POSITION_UNITS = { "target", "focus", "boss1" }
local POSITION_FIELDS = { "point", "relativeTo", "relativePoint", "x", "y", "contextPositions" }

ns.FrameUtil.RegisterEditHistoryParticipant("unit-frame-positions", function()
  local profile = UF.db.profile
  local state = { settings = profile.positionContexts, editing = UF._positionEditContexts, units = {} }
  for _, unit in ipairs(POSITION_UNITS) do
    local position = {}
    for _, key in ipairs(POSITION_FIELDS) do position[key] = profile.units[unit][key] end
    state.units[unit] = position
  end
  return state
end, function(state)
  if InCombatLockdown() then return end
  UF.db.profile.positionContexts = state.settings
  UF._positionEditContexts = state.editing
  UF._pendingPositionGroup = nil
  for _, unit in ipairs(POSITION_UNITS) do
    local config = UF.db.profile.units[unit]
    for _, key in ipairs(POSITION_FIELDS) do config[key] = state.units[unit][key] end
  end
  UF:ApplyActivePositionHolders()
  for _, unit in ipairs(POSITION_UNITS) do UF:RefreshPositionEditing(unit) end
end)
