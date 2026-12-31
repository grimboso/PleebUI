local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local BuffBars = {}
ns.PCMCustomBuffBars = BuffBars

local Addon = ns.Addon
local BB = Addon:NewModule("PCM_BB")
ns.Modules.PCM_BB = BB

local P = ns.Pleebug:DropIn(BB, { name = "PCM", bucket = "CustomBuffBars" })

local function _PCM_BB_Enabled()
  if ns.PCM_IsTransitionPending() then
    return false
  end

  return ns.PCM_IsModuleEnabledFast() == true
end

local API = BB

local _G = _G
local Theme = ns.Theme
local Pixel = ns.Pixel
local Round = Pixel.Round
local Clamp = ns.Util.Clamp
local ClampField = ns.Util.ClampField
local BAR_FIELDS = ns.PCMFields.customBars.stack
local AuraWidget = ns.AuraWidget
local PCMRuntime = ns.PCMRuntime
local PCMPresentation = ns.PCMPresentation
local CustomBars = ns.PCMCustomBars
local CustomIcons = ns.PCMCustomIcons
local DurationSource = ns.PCMCustomDurationSource
local IsSecret = issecretvalue
local C_CooldownViewer    = _G.C_CooldownViewer
local wipe                = _G.wipe
local InCombatLockdown    = _G.InCombatLockdown
local C_Spell             = _G.C_Spell

local VIEWER_KEY = "BuffIconCooldownViewer"
local DEFAULT_BACKGROUND_COLOR = { 0.12, 0.12, 0.12, 0.95 }
local DEFAULT_BORDER_COLOR = { 0.20, 0.20, 0.24, 1 }

local _cache = {
  cm = nil,
}

local function _GetBuffsDB()
  if not _cache.cm then
    _cache.cm = ns.PCM_DBExports.GetProfileBuffsDB()
  end

  return _cache.cm
end

-- Custom stack bars DB (per-profile, under the same CooldownManager root)
local function _GetStackBarsDB()
  local cm = _GetBuffsDB()
  cm.stackBars = cm.stackBars or {}
  return cm.stackBars
end

-- The game reports another number for these buffs than they reach.
local MAX_STACKS_BY_SPELL_ID = {
  [182104] = 2, -- Shining Light
  [192081] = 10, -- Ironfur
  [203981] = 6, -- Soul Fragments
}

local function GetReportedMaxStacks(spellID)
  local maximum = MAX_STACKS_BY_SPELL_ID[spellID] or C_Spell.GetSpellMaxCumulativeAuraApplications(spellID)
  -- The number is secret while auras are restricted.
  return IsSecret(maximum) and 0 or maximum
end

-- Returns nil for buffs without a known maximum above 1. The tracked spell goes first, because an
-- entry can also list related buffs.
function API.GetDetectedMaxStacks(trackedSpellID, spellIDs)
  local maximum = GetReportedMaxStacks(trackedSpellID)
  if maximum <= 1 then
    for spellID in pairs(spellIDs) do
      maximum = math.max(maximum, GetReportedMaxStacks(spellID))
    end
  end
  return maximum > 1 and math.min(maximum, 30) or nil
end

-- While auras are restricted the number cannot be read, so the saved one counts as detected.
function API.HasDetectedMaxStacks(cfg)
  return cfg.autoMaxStacks == true
    and (PCMRuntime:IsAuraRestricted()
      or API.GetDetectedMaxStacks(cfg.trackedSpellID, BuffBars.AuraDriver:ResolveCandidate(cfg).spellIDs) ~= nil)
end

-- The number is saved, so it stays in use while it cannot be detected.
local function UpdateDetectedMaxStacks(cfg)
  if cfg.autoMaxStacks == true and cfg.kind == "stack" then
    cfg.maxStacks = API.GetDetectedMaxStacks(
      cfg.trackedSpellID,
      BuffBars.AuraDriver:ResolveCandidate(cfg).spellIDs
    ) or cfg.maxStacks
  end
end

local _CustomBars = {
  frames = {},
  retiredFrames = {},
  barsByCooldownID = {},
  barsBySpellID = {},
}

local function EnsureStackBarDefaults(cfg, id)
  cfg.id = cfg.id or id
  if cfg.enabled == nil then cfg.enabled = true end
  cfg.hideOutOfCombat = cfg.hideOutOfCombat == true or cfg.hideOutOfCombat == 1
  if cfg.outOfCombatAlpha == nil then cfg.outOfCombatAlpha = 0 end
  cfg.showOnlyWhenActive = cfg.showOnlyWhenActive == true or cfg.showOnlyWhenActive == 1
  cfg.__puiCooldownID = nil
  cfg.__puiTrackedAvailable = nil
  cfg.viewerName = cfg.viewerName or VIEWER_KEY
  cfg.kind = cfg.kind or "stack"

  ns.Modules.CooldownManager.NormalizeSpecAssignments(cfg)
  ns.Modules.CooldownManager.NormalizeCustomBarBuffGlow(cfg)
  ns.Modules.CooldownManager.NormalizeCustomTrackerPresentation(cfg, cfg.kind)
  DurationSource:Normalize(cfg)

  local isDuration = cfg.kind == "duration"
  if not isDuration then
    AuraWidget.EnsureStackColorThresholds(cfg)
  end

  if cfg.auraTrackMode ~= "target_debuff" and cfg.auraTrackMode ~= "automatic" then
    cfg.auraTrackMode = "player_buff"
  end

  if not cfg.label or cfg.label == "" then
    cfg.label = (isDuration and "Duration Bar " or "Stack Duration Bar ") .. tostring(id or "")
  end

  -- Hide this buff from the visible buff icon list (viewer), while still tracking stacks/duration.
  if cfg.hideViewerIcon == nil then cfg.hideViewerIcon = false end

  -- Optional: show the tracked spell icon next to the stack/duration bar.
  if cfg.showSpellIconNextToBar == nil then cfg.showSpellIconNextToBar = true end

  cfg.maxStacks = isDuration and 1 or Clamp(cfg.maxStacks or 3, 1, 30)
  cfg.width = ClampField(cfg.width or 250, BAR_FIELDS.width)
  cfg.height = ClampField(cfg.height or 25, BAR_FIELDS.height)

  -- Optional duration element (bar for TOP/BOTTOM, icon+swipe for LEFT/RIGHT).
  -- Duration-only bars are the duration element, so they must always drive duration.
  cfg.showDuration = isDuration or cfg.showDuration == true
  cfg.durationAnchor = cfg.durationAnchor or "BOTTOM"
  cfg.durationHeight = Clamp(cfg.durationHeight or 10, 2, 40)
  if cfg.durationIconSize then
    cfg.durationIconSize = Clamp(cfg.durationIconSize, 8, 86)
  end

  -- Duration icon: allow hiding the spell texture while still showing swipe/numbers.
  if cfg.durationHideSpellIcon == nil then cfg.durationHideSpellIcon = false end

  -- Duration icon frame: allow hiding the entire icon (still keep the duration bar).
  if cfg.durationHideIconFrame == nil then cfg.durationHideIconFrame = false end

  cfg.durationCountFontSize = ClampField(cfg.durationCountFontSize or 14, BAR_FIELDS.fontSize)
  cfg.durationGap = Clamp(cfg.durationGap or 2, 0, 20)
  if cfg.durationBarFillMode ~= "fill" then
    cfg.durationBarFillMode = "drain"
  end
  cfg.stackTexture = cfg.stackTexture or "Pleebar"
  cfg.durationTexture = cfg.durationTexture or "Pleebar"
  cfg.borderSize = ClampField(cfg.borderSize or 2, BAR_FIELDS.borderSize)

  -- 0 uses the bar's border size.
  cfg.durationIconBorderSize = ClampField(cfg.durationIconBorderSize or 0, BAR_FIELDS.borderSize)

  if cfg.useClassColor == nil then cfg.useClassColor = true end
  cfg.outline = cfg.outline or "OUTLINE"
  cfg.fontSize = ClampField(cfg.fontSize or 14, BAR_FIELDS.fontSize)
  cfg.fontOffsetX = Clamp(cfg.fontOffsetX or 0, -200, 200)
  cfg.fontOffsetY = Clamp(cfg.fontOffsetY or 0, -200, 200)

  cfg.pos = cfg.pos or {
    point = "CENTER",
    rel = "UIParent",
    relPoint = "CENTER",
    x = 0,
    y = 0,
  }

  return cfg
end

local function _CustomBars_GetAccentRGBA()
  local color = Theme.GetColors().accent
  return color[1], color[2], color[3], color[4]
end

local function _CustomBars_GetLayoutGeometry(cfg)
  local totalLength = Round(cfg.width)
  local thickness = Round(cfg.height)
  local isVertical = cfg.orientation == "vertical"
  local gap = Round(cfg.durationGap)
  local iconAnchor = cfg.iconAnchor:upper()

  local inlineKind
  local inlineAnchor
  local requestedIconSize

  if cfg.kind == "duration" then
    if cfg.durationHideIconFrame ~= true then
      inlineKind = "duration"
      inlineAnchor = iconAnchor
      requestedIconSize = cfg.durationIconSize or thickness
    end
  else
    local durationAnchor = cfg.durationAnchor
    local durationUsesIcon = cfg.showDuration == true
      and (durationAnchor == "LEFT" or durationAnchor == "RIGHT")

    if durationUsesIcon then
      inlineKind = "duration"
      inlineAnchor = isVertical and iconAnchor or durationAnchor
      requestedIconSize = cfg.durationIconSize or thickness
    elseif cfg.showSpellIconNextToBar == true then
      inlineKind = "spell"
      inlineAnchor = iconAnchor
      requestedIconSize = thickness
    end
  end

  local inlineIconSize = 0
  if requestedIconSize then
    inlineIconSize = math.min(Round(requestedIconSize), math.max(1, totalLength - gap - 1))
  end

  local mainLength = totalLength
  if inlineIconSize > 0 then
    mainLength = math.max(1, totalLength - inlineIconSize - gap)
  end

  local frameWidth = isVertical and thickness or mainLength
  local frameHeight = isVertical and mainLength or thickness
  local visualWidth = isVertical
    and math.max(thickness, inlineIconSize)
    or totalLength
  local visualHeight = isVertical
    and totalLength
    or math.max(thickness, inlineIconSize)

  return {
    totalLength = totalLength,
    thickness = thickness,
    isVertical = isVertical,
    gap = gap,
    inlineKind = inlineKind,
    inlineAnchor = inlineAnchor,
    inlineIconSize = inlineIconSize,
    mainLength = mainLength,
    frameWidth = frameWidth,
    frameHeight = frameHeight,
    visualWidth = visualWidth,
    visualHeight = visualHeight,
  }
end

API.GetCustomBarLayoutGeometry = _CustomBars_GetLayoutGeometry

local function _CustomBars_GetAnchorVisualOffset(cfg)
  local geometry = _CustomBars_GetLayoutGeometry(cfg)
  if geometry.inlineIconSize <= 0 then
    return 0, 0
  end

  local half = Round((geometry.inlineIconSize + geometry.gap) * 0.5)
  if geometry.inlineAnchor == "RIGHT" then
    return -half, 0
  elseif geometry.inlineAnchor == "BOTTOM" then
    return 0, half
  elseif geometry.inlineAnchor == "TOP" then
    return 0, -half
  end

  return half, 0
end

local function _CustomBars_ApplyAnchor(f, cfg)
  local pos = cfg.pos
  local ox, oy = _CustomBars_GetAnchorVisualOffset(cfg)

  -- Pixel-snap anchors for crisp borders.
  f:ClearAllPoints()
  f:SetPoint(pos.point, UIParent, pos.relPoint, Round(pos.x + ox), Round(pos.y + oy))
end

local function _CustomBars_GetChromeColors(cfg)
  return cfg.backgroundColor or DEFAULT_BACKGROUND_COLOR, cfg.borderColor or DEFAULT_BORDER_COLOR
end

local function _CustomBars_GetIconBorder(cfg, borderColor, borderSize)
  return cfg.durationIconBorderColor or borderColor,
    cfg.durationIconBorderSize > 0 and cfg.durationIconBorderSize or borderSize
end

local function _CustomBars_ApplyAppearance(f, cfg)
  local backgroundColor, borderColor = _CustomBars_GetChromeColors(cfg)
  local borderSize = f.__puiBorderThickness
  local iconBorderColor, iconBorderSize = _CustomBars_GetIconBorder(cfg, borderColor, borderSize)

  CustomBars.ApplyChrome(f.chrome, f, backgroundColor, borderColor, borderSize)
  CustomBars.ApplyChrome(f.durChrome, f.durFrame, backgroundColor, borderColor, borderSize)
  CustomBars.ApplyChrome(f.durIconChrome, f.durIconFrame, backgroundColor, iconBorderColor, iconBorderSize)
  CustomBars.ApplyChrome(f.spellIconChrome, f.spellIconFrame, backgroundColor, borderColor, borderSize)

  local texture = f.__puiTrackedSpellID
    and C_Spell.GetSpellTexture(f.__puiTrackedSpellID)
    or nil

  local showStaticDurationIcon = texture ~= nil
    and f.__puiDurHideSpellIcon ~= true
    and f.__puiShowOnlyWhenActive ~= true
  local showStaticSpellIcon = texture ~= nil
    and f.__puiShowSpellIconNextToBar == true
    and f.__puiShowOnlyWhenActive ~= true

  f.durIconTex:SetTexture(texture)
  f.durIconTex:SetShown(showStaticDurationIcon)
  f.spellIconTex:SetTexture(texture)
  f.spellIconTex:SetShown(showStaticSpellIcon)
end

local _CustomBars_ApplyVisibility
local _CustomBars_IsLoaded
local _CustomBars_CompleteFrameRetirement

local function _CustomBars_EnsureFrame(id)
  local f = _CustomBars.frames[id]
  if f then
    return f
  end

  local retiredIndex = #_CustomBars.retiredFrames
  if retiredIndex > 0 then
    f = _CustomBars.retiredFrames[retiredIndex]
    _CustomBars.retiredFrames[retiredIndex] = nil
    f.__puiBarId = id
    f.__puiRetiredBarID = nil
    _CustomBars.frames[id] = f
    return f
  end

  local name = "PleebUI_PCM_CustomBar_" .. tostring(id)
  f = CreateFrame("Frame", name, UIParent)
  f:SetSize(180, 10)
  f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  f:SetFrameStrata("LOW")
  f:SetFrameLevel(1)
  f:SetClampedToScreen(true)
  f.__puiBorderThickness = 2

  f.chrome = CustomBars.CreateChrome(f, "BORDER")

  f.durFrame = CreateFrame("Frame", nil, f)
  f.durChrome = CustomBars.CreateChrome(f.durFrame, "BORDER")

  f.durIconFrame = CreateFrame("Frame", nil, f)
  f.durIconChrome = CustomBars.CreateChrome(f.durIconFrame, "BORDER")
  f.durIconTex = f.durIconFrame:CreateTexture(nil, "ARTWORK")
  f.durIconTex:SetAllPoints(f.durIconFrame)
  f.durIconTex:SetTexCoord(0.07, 0.93, 0.07, 0.93)

  f.spellIconFrame = CreateFrame("Frame", nil, f)
  f.spellIconChrome = CustomBars.CreateChrome(f.spellIconFrame, "BORDER")
  f.spellIconTex = f.spellIconFrame:CreateTexture(nil, "ARTWORK")
  f.spellIconTex:SetAllPoints(f.spellIconFrame)
  f.spellIconTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)

  f.__puiBarId = id
  _CustomBars.frames[id] = f
  return f
end

_CustomBars_CompleteFrameRetirement = function(f)
  if f.__puiRetiredBarID == nil then
    return
  end

  f.__puiRetiredBarID = nil
  f.__puiBarId = nil
  f.__puiCBBVisAlpha = nil
  f:Hide()
  f:ClearAllPoints()
  _CustomBars.retiredFrames[#_CustomBars.retiredFrames + 1] = f
end

local function _CustomBars_AnchorInlineIcon(iconFrame, f, geometry)
  local anchor, gap, size = geometry.inlineAnchor, geometry.gap, geometry.inlineIconSize
  iconFrame:ClearAllPoints()
  if anchor == "TOP" then
    iconFrame:SetPoint("BOTTOM", f, "TOP", 0, gap)
  elseif anchor == "BOTTOM" then
    iconFrame:SetPoint("TOP", f, "BOTTOM", 0, -gap)
  elseif anchor == "RIGHT" then
    iconFrame:SetPoint("LEFT", f, "RIGHT", gap, 0)
  else
    iconFrame:SetPoint("RIGHT", f, "LEFT", -gap, 0)
  end
  iconFrame:SetSize(size, size)
end

local function _CustomBars_LayoutNativeFrame(f, cfg)
  local geometry = _CustomBars_GetLayoutGeometry(cfg)
  local gap = geometry.gap

  f:SetSize(geometry.frameWidth, geometry.frameHeight)

  local border = Round(cfg.borderSize)
  f.__puiBorderThickness = border

  if cfg.kind == "duration" then
    f.durFrame:ClearAllPoints()
    f.durFrame:SetPoint("TOPLEFT", f, "TOPLEFT", border, -border)
    f.durFrame:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -border, border)

    local hideIconFrame = cfg.durationHideIconFrame == true
    local iconSize = geometry.inlineIconSize

    if iconSize > 0 then
      _CustomBars_AnchorInlineIcon(f.durIconFrame, f, geometry)
    end
    f.durIconFrame:SetShown(not hideIconFrame and iconSize > 0)

    f.spellIconFrame:Hide()
    f.__puiIsDurationOnly = true
    f.__puiDurEnabled = true
    f.__puiDurUseIcon = false
    f.__puiDurHideIconFrame = hideIconFrame
    return
  end

  f.__puiIsDurationOnly = false

  local durationEnabled = cfg.showDuration == true
  local durationAnchor = cfg.durationAnchor
  local durationUsesIcon = geometry.inlineKind == "duration"
  f.__puiDurEnabled = durationEnabled
  f.__puiDurUseIcon = durationUsesIcon
  f.__puiDurHideIconFrame = false
  f.__puiShowSpellIconNextToBar = cfg.showSpellIconNextToBar == true

  f.durFrame:ClearAllPoints()
  if durationEnabled and not durationUsesIcon then
    if durationAnchor == "TOP" then
      f.durFrame:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 0, gap)
      f.durFrame:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", 0, gap)
    else
      f.durFrame:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, -gap)
      f.durFrame:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", 0, -gap)
    end
    f.durFrame:SetHeight(Round(cfg.durationHeight))
    f.durFrame:Show()
  else
    f.durFrame:Hide()
  end

  if durationUsesIcon then
    _CustomBars_AnchorInlineIcon(f.durIconFrame, f, geometry)
  end
  f.durIconFrame:SetShown(durationUsesIcon)

  local spellIconShown = geometry.inlineKind == "spell"
  if spellIconShown then
    _CustomBars_AnchorInlineIcon(f.spellIconFrame, f, geometry)
  end
  f.spellIconFrame:SetShown(spellIconShown)
end

local moverAdapter = {
  moverPrefix = "PCM_CustomStackBar_",
  optionsPrefix = "bb:",
  groupKey = "buffBars",
  groupLabel = "Custom Buff Bars",
  quickSettingsDescription = "Live aura bar settings.",
  textureKeys = { "stackTexture", "durationTexture" },
  borderColorKey = "borderColor",
  backgroundColorKey = "backgroundColor",
  fields = BAR_FIELDS,
}

function moverAdapter.GetFontSizeKey(cfg)
  return cfg.kind == "duration" and "durationCountFontSize" or "fontSize"
end

function moverAdapter.GetBorderSize(cfg)
  return cfg.borderSize
end

function moverAdapter.SetBorderSize(cfg, size)
  cfg.borderSize = size
end

function moverAdapter.GetFrame(id)
  return _CustomBars.frames[id]
end

function moverAdapter.IsShown(id)
  local f = _CustomBars.frames[id]
  return f ~= nil and f.__puiCfg ~= nil and f.__puiCfg.presentation == "BAR"
end

-- The mover covers the bar without its icon, while the saved position is the center of both.
function moverAdapter.SavePosition(id, cfg, x, y)
  local offsetX, offsetY = _CustomBars_GetAnchorVisualOffset(cfg)
  cfg.pos.point = "CENTER"
  cfg.pos.rel = "UIParent"
  cfg.pos.relPoint = "CENTER"
  cfg.pos.x = Round(x - offsetX)
  cfg.pos.y = Round(y - offsetY)
  _CustomBars_ApplyAnchor(_CustomBars.frames[id], cfg)
end

function moverAdapter.ResetPosition(id, cfg)
  moverAdapter.SavePosition(id, cfg, _CustomBars_GetAnchorVisualOffset(cfg))
end

function moverAdapter.Refresh(id)
  API.RefreshCustomBar(id)
end

_CustomBars_ApplyVisibility = function(f, cfg)
  CustomIcons:RefreshVisibility("aura:" .. tostring(f.__puiBarId), CustomBars.inCombat)
  if cfg.presentation ~= "BAR" then
    f:Hide()
    return
  end
  f:Show()

  local hideWhenInactive = false
  if f.__puiShowOnlyWhenActive then
    if f.__puiIsDurationOnly then
      hideWhenInactive = f.__puiHasActiveDurationObject ~= true
    else
      hideWhenInactive = f.__puiHasActiveAura ~= true
    end
  end

  local alpha = hideWhenInactive and 0 or CustomBars.GetVisibilityAlpha(cfg)
  if f.__puiCBBVisAlpha ~= alpha then
    f.__puiCBBVisAlpha = alpha
    f:SetAlpha(alpha)
  end
  local attachment = BuffBars.AuraDriver.attachments[f]
  if attachment then
    BuffBars.AuraDriver:ApplyContextAlpha(attachment.slot, f)
  end
  PCMPresentation.SetCustomBarBuffGlowContextAlpha(
    "buff:" .. tostring(f.__puiBarId),
    alpha
  )
end

local function _CustomBars_ReleaseBar(id, f)
  DurationSource:Detach(f)
  BuffBars.AuraDriver:ClearGroundDuration(f)
  BuffBars.AuraDriver:Detach(f)
  PCMPresentation.DisableCustomBarBuffGlow("buff:" .. tostring(id))
  CustomIcons:Release("aura:" .. tostring(id))
  f.__puiCfg = nil
  f.__puiIsActive = false
  f.__puiHasActiveAura = false
  f.__puiHasActiveDurationObject = false
  f:Hide()
  CustomBars.UnregisterMover(moverAdapter, id)
end

local function _CustomBars_ApplyConfig(id, cfg)
  local f = _CustomBars_EnsureFrame(id)
  _CustomBars_ApplyAnchor(f, cfg)

  f.__puiTrackedSpellID = cfg.trackedSpellID
  f.__puiShowSpellIconNextToBar = cfg.showSpellIconNextToBar == true
  f.__puiDurHideSpellIcon = cfg.durationHideSpellIcon == true
  f.__puiShowOnlyWhenActive = cfg.showOnlyWhenActive
  f.__puiCfg = cfg

  _CustomBars_LayoutNativeFrame(f, cfg)
  _CustomBars_ApplyAppearance(f, cfg)

  local candidate = BuffBars.AuraDriver:ResolveCandidate(cfg)
  if cfg.presentation == "BAR" then
    CustomBars.SetEnemyTargetNeeded(cfg, false)
    CustomIcons:Release("aura:" .. tostring(id))
    if cfg.kind == "duration" then
      DurationSource:Attach(f, cfg, candidate.spellIDs, BuffBars.RefreshDurationSource)
    else
      DurationSource:Detach(f)
      BuffBars.AuraDriver:ClearGroundDuration(f)
      PCMPresentation.ConfigureCustomBarBuffGlow("buff:" .. tostring(id), f, cfg)
      BuffBars.AuraDriver:Attach(f, cfg)
    end
    CustomBars.RegisterMover(moverAdapter, id, cfg)
  else
    PCMPresentation.DisableCustomBarBuffGlow("buff:" .. tostring(id))
    DurationSource:Detach(f)
    BuffBars.AuraDriver:ClearGroundDuration(f)
    BuffBars.AuraDriver:Detach(f)
    CustomBars.UnregisterMover(moverAdapter, id)

    local unit, filter = DurationSource:GetAuraUnitAndFilter(cfg)
    CustomBars.SetEnemyTargetNeeded(cfg, unit == "target" and cfg.icon.visibility == "INACTIVE")
    CustomIcons:ConfigureAura("aura:" .. tostring(id), cfg, {
      auraKind = cfg.kind,
      label = ns.Modules.CooldownManager.GetCustomBarDisplayName(cfg) .. " icon",
      optionsString = "CooldownManager,customTrackers,bb:" .. tostring(id),
      moverKey = "PCM_CustomAuraIcon_" .. tostring(id),
      defaultY = -60 - ((id - 1) * 50),
      spellID = cfg.trackedSpellID,
      texture = PCMRuntime.GetDisplayedSpellTexture(cfg.trackedSpellID),
      inCombat = CustomBars.inCombat,
      unit = unit,
      filter = filter,
      candidateSpellIDs = candidate.spellIDs,
      maximum = cfg.kind == "duration" and 1 or cfg.maxStacks,
      rebuild = function() API.RefreshCustomBar(id) end,
    })
  end

  _CustomBars_ApplyVisibility(f, cfg)
end

local function _CustomBars_AddSourceIndex(index, key, id)
  if not key then
    return
  end

  local bucket = index[key]
  if not bucket then
    bucket = {}
    index[key] = bucket
  end

  bucket[id] = true
end

local function _CustomBars_GetBuildKey(cfg)
  local unit, filter = DurationSource:GetAuraUnitAndFilter(cfg)
  return cfg.presentation .. unit .. filter .. cfg.maxStacks .. "|"
    .. BuffBars.AuraDriver:ResolveCandidate(cfg).signature
end

local function _CustomBars_RetireBar(id)
  local f = _CustomBars.frames[id]
  PCMPresentation.ReleaseCustomBarBuffGlow("buff:" .. tostring(id))
  CustomIcons:Delete("aura:" .. tostring(id))
  f.__puiCfg = nil
  f.__puiBuildKey = nil
  f.__puiRetiredBarID = id
  _CustomBars.frames[id] = nil
  BuffBars.AuraDriver:Release(f)
  CustomBars.UnregisterMover(moverAdapter, id)
end

-- Without force, only bars whose settings table, view or tracked aura changed are built again.
local function _CustomBars_BuildBars(force)
  local db = _GetStackBarsDB()
  local anyChange = false

  wipe(_CustomBars.barsByCooldownID)
  wipe(_CustomBars.barsBySpellID)

  local staleIDs = {}
  for id in pairs(_CustomBars.frames) do
    if not db[id] then
      staleIDs[#staleIDs + 1] = id
    end
  end
  for i = 1, #staleIDs do
    anyChange = true
    _CustomBars_RetireBar(staleIDs[i])
  end

  for id, cfg in pairs(db) do
    EnsureStackBarDefaults(cfg, id)
    local f = _CustomBars.frames[id]

    if _CustomBars_IsLoaded(cfg) then
      UpdateDetectedMaxStacks(cfg)
      local buildKey = _CustomBars_GetBuildKey(cfg)
      if force or not f or f.__puiCfg ~= cfg or f.__puiBuildKey ~= buildKey then
        anyChange = true
        _CustomBars_ApplyConfig(id, cfg)
        _CustomBars.frames[id].__puiBuildKey = buildKey
        ns.FrameUtil.RefreshSmartSnapState(moverAdapter.moverPrefix .. tostring(id))
      end
      _CustomBars_AddSourceIndex(_CustomBars.barsByCooldownID, CustomBars.GetAuraState(cfg).cooldownID, id)
      _CustomBars_AddSourceIndex(_CustomBars.barsBySpellID, cfg.trackedSpellID, id)
    elseif f and f.__puiCfg then
      anyChange = true
      _CustomBars_ReleaseBar(id, f)
    end
  end

  CustomBars.UpdateRuleEvents()
  if anyChange then
    BB:QueueViewerHiddenState()
  end
end

local _glowAuraHiddenBySpellID = {}

local function _CustomBars_FindCatalogCooldownID(spellID)
  for _, entry in ipairs(ns.PCMCatalog:GetEntries()) do
    if entry.hasAura then
      for _, identitySpellID in ipairs(entry.identitySpellIDs) do
        if identitySpellID == spellID then
          return entry.cooldownID
        end
      end
    end
  end
end

_CustomBars_IsLoaded = function(cfg)
  if cfg.enabled == false then
    return false
  end

  local state = CustomBars.GetAuraState(cfg)
  if not ns.Modules.CooldownManager.AllowsCurrentSpecialization(cfg) then
    state.spellID = nil
    state.cooldownID = nil
    return false
  end

  local trackedSpellID = cfg.trackedSpellID
  local inCombat = InCombatLockdown()
  if inCombat and state.spellID == trackedSpellID then
    return state.available
  end

  -- After a reload in combat only entries that are already cataloged can be looked up.
  local cooldownID = inCombat and _CustomBars_FindCatalogCooldownID(trackedSpellID) or state.cooldownID
  cooldownID = ns.Modules.CooldownManager:ResolveCustomBarAuraEntry(trackedSpellID, cooldownID)

  local available = false
  if cooldownID then
    local info = C_CooldownViewer.GetCooldownViewerCooldownInfo(cooldownID)
    available = info ~= nil and info.isKnown == true
  end
  if not available then
    available = select(2, PCMRuntime:ResolveTrackedSpell(trackedSpellID))
  end

  if inCombat then
    BB.__puiPendingTrackedAvailabilityRefresh = true
  else
    state.spellID = trackedSpellID
    state.available = available
  end
  state.cooldownID = cooldownID
  return available
end

local function _BB_CustomTrackerUsesAuraGlow(cfg)
  if cfg.enabled == false
    or cfg.buffGlowHideViewerIcon ~= true
    or ns.Modules.CooldownManager.AllowsCurrentSpecialization(cfg) ~= true
  then
    return false
  end

  if cfg.presentation == "BAR" then
    local auraTracker = cfg.kind == "duration" or cfg.kind == "stack"
    if auraTracker then
      return cfg.buffGlowEnabled == true
    end
    return cfg.activeAuraEnabled == true and cfg.activeGlowStyle ~= "NONE"
  end

  if cfg.presentation == "BUTTON" then
    local auraKind = cfg.kind == "duration" or cfg.kind == "stack"
    return cfg.icon.activeAuraGlowStyle ~= nil
      and cfg.icon.activeAuraGlowStyle ~= "NONE"
      and (auraKind or cfg.icon.activeAuraEnabled == true)
  end

  return false
end

local function _BB_GetCustomTrackerGlowAuraSpellID(cfg)
  if cfg.presentation == "BUTTON" and (cfg.kind == "duration" or cfg.kind == "stack") then
    return cfg.trackedSpellID
  end

  return cfg.buffGlowSpellID or cfg.trackedSpellID
end

local function _BB_RebuildGlowAuraHiddenState()
  wipe(_glowAuraHiddenBySpellID)

  local resolved = {}

  local function AddSpell(spellID)
    if not spellID then
      return
    end

    local spellIDs = resolved[spellID]
    if spellIDs == nil then
      local _, resolvedSpellIDs = ns.Modules.CooldownManager:ResolveCustomBarAuraEntry(spellID)
      spellIDs = resolvedSpellIDs or false
      resolved[spellID] = spellIDs
    end

    if spellIDs then
      for resolvedSpellID in pairs(spellIDs) do
        _glowAuraHiddenBySpellID[resolvedSpellID] = true
      end
    else
      _glowAuraHiddenBySpellID[spellID] = true
    end
  end

  local function AddStore(store)
    for _, cfg in pairs(store) do
      if _BB_CustomTrackerUsesAuraGlow(cfg) then
        AddSpell(_BB_GetCustomTrackerGlowAuraSpellID(cfg))
      end
    end
  end

  AddStore(ns.Modules.CooldownManager.GetSpellBarsDB())
  AddStore(ns.Modules.CooldownManager.GetCooldownStackBarsDB())
  AddStore(_GetStackBarsDB())
end

local function _BB_RefreshViewerHiddenState()
  _BB_RebuildGlowAuraHiddenState()

  local needsViewerIdentity = next(_glowAuraHiddenBySpellID) ~= nil

  if not needsViewerIdentity then
    local db = _GetStackBarsDB()
    for _, cfg in pairs(db) do
      if cfg.enabled ~= false and cfg.hideViewerIcon == true then
        needsViewerIdentity = true
        break
      end
    end
  end

  BB.__puiNeedsViewerIdentity = needsViewerIdentity
  ns.PCMAuraRuntime:RefreshBuffIconVisibility()
end

function API.ShouldHideViewerEntry(entry)
  local spellIDs = entry.identitySpellIDs
  for index = 1, #spellIDs do
    local spellID = spellIDs[index]
    if _glowAuraHiddenBySpellID[spellID] then
      return true
    end
  end

  local db = _GetStackBarsDB()
  local bucket = _CustomBars.barsByCooldownID[entry.cooldownID]
  if bucket then
    for id in pairs(bucket) do
      local cfg = db[id]
      if cfg and cfg.enabled ~= false and cfg.hideViewerIcon == true then
        return true
      end
    end
  end
  for index = 1, #spellIDs do
    bucket = _CustomBars.barsBySpellID[spellIDs[index]]
    if bucket then
      for id in pairs(bucket) do
        local cfg = db[id]
        if cfg and cfg.enabled ~= false and cfg.hideViewerIcon == true then
          return true
        end
      end
    end
  end
  return false
end

function API.DeleteCustomBar(id)
  _GetStackBarsDB()[id] = nil
  if _CustomBars.frames[id] then
    _CustomBars_RetireBar(id)
  end
  CustomBars.DeleteMover(moverAdapter, id)
  BB:QueueViewerHiddenState()
end

function API.RefreshCustomBar(id)
  local f = _CustomBars.frames[id]
  local cfg = f and f.__puiCfg
  if not cfg then
    return
  end

  UpdateDetectedMaxStacks(cfg)
  _CustomBars_ApplyConfig(id, cfg)
  f.__puiBuildKey = _CustomBars_GetBuildKey(cfg)
end

local _bbRebuildQueued = false
local _bbAvailabilityRefreshQueued = false
local _bbDeferredFlushQueued = false
local _bbHiddenStateQueued = false
local _bbWorkFrame = _G.CreateFrame("Frame")
_bbWorkFrame:Hide()

function API.RebuildCustomBars()
  if _PCM_BB_Enabled() then
    _CustomBars_BuildBars(true)
  end
end

function BB:QueueViewerHiddenState()
  if self:IsEnabled() then
    _bbHiddenStateQueued = true
    _bbWorkFrame:Show()
  end
end

function API.ReconcileAvailability()
  if not _PCM_BB_Enabled() then
    return
  end
  if InCombatLockdown() then
    BB.__puiPendingTrackedAvailabilityRefresh = true
    return
  end

  BuffBars.AuraDriver:InvalidateCandidateCache()
  _CustomBars_BuildBars(false)
end

function API.RefreshCustomBarStyle(id)
  local frame = _CustomBars.frames[id]
  if not frame or not frame.__puiCfg then
    return
  end

  local cfg = frame.__puiCfg
  if cfg.presentation ~= "BAR" then
    CustomIcons:RefreshAuraStyle("aura:" .. tostring(id))
    return
  end

  BuffBars.AuraDriver:ApplyStyle(frame, cfg)
  if frame.__puiGroundSelected ~= true
    or (cfg.buffGlowSpellID ~= nil and cfg.buffGlowSpellID ~= cfg.trackedSpellID)
  then
    PCMPresentation.RefreshCustomBarBuffGlowStyle("buff:" .. tostring(id), cfg)
  end
end

function BB:RefreshFonts()
  if not _PCM_BB_Enabled() then
    return
  end

  for id in pairs(_CustomBars.frames) do
    API.RefreshCustomBarStyle(id)
  end
end

function BB:ApplySettings(flags)
  if not _PCM_BB_Enabled() then
    return
  end

  if flags.profile == true then
    _cache.cm = nil
  end

  if flags.theme == true then
    for _, frame in pairs(_CustomBars.frames) do
      local cfg = frame.__puiCfg
      if cfg then
        _CustomBars_ApplyAppearance(frame, cfg)
        BuffBars.AuraDriver:ApplyStyle(frame, cfg)
      end
    end
  end
end

function BB:RebuildLayout()
  if _PCM_BB_Enabled() then
    _bbRebuildQueued = true
    _bbWorkFrame:Show()
  end
end

local function _BB_UpdateCombatState(event)
  CustomBars.UpdateCombatState(event)
  for _, f in pairs(_CustomBars.frames) do
    if f.__puiCfg then
      _CustomBars_ApplyVisibility(f, f.__puiCfg)
    end
  end
end

local function _BB_QueueTrackedSpellAvailabilityRefresh()
  if ns.PCM_IsTransitionPending() then
    return
  end
  if InCombatLockdown() then
    BB.__puiPendingTrackedAvailabilityRefresh = true
    return
  end

  _bbAvailabilityRefreshQueued = true
  _bbWorkFrame:Show()
end

_bbWorkFrame:SetScript("OnUpdate", function(frame)
  frame:Hide()

  local rebuild = _bbRebuildQueued
  local availability = _bbAvailabilityRefreshQueued
  _bbRebuildQueued = false
  _bbAvailabilityRefreshQueued = false

  if rebuild then
    API.RebuildCustomBars()
  elseif availability then
    API.ReconcileAvailability()
  end

  if _bbDeferredFlushQueued then
    _bbDeferredFlushQueued = false
    BuffBars.AuraDriver:FlushDeferred()
    CustomIcons:FlushAuraStyles()
  end

  if _bbHiddenStateQueued then
    _bbHiddenStateQueued = false
    _BB_RefreshViewerHiddenState()
    frame:Hide()
  end
end)

function BB:_OnCooldownViewerSpellOverrideUpdated(baseSpellID, overrideSpellID)
  if IsSecret(baseSpellID) or type(baseSpellID) ~= "number" then
    return
  end
  if overrideSpellID ~= nil
    and (IsSecret(overrideSpellID) or type(overrideSpellID) ~= "number")
  then
    return
  end

  for _, cfg in pairs(_GetStackBarsDB()) do
    if cfg.enabled ~= false then
      local trackedSpellID = cfg.trackedSpellID
      local candidate = BuffBars.AuraDriver.candidateCache[cfg]
      local spellIDs = candidate and candidate.spellIDs
      if not spellIDs
        or trackedSpellID == baseSpellID
        or trackedSpellID == overrideSpellID
        or spellIDs[baseSpellID]
        or (overrideSpellID and spellIDs[overrideSpellID])
      then
        _BB_QueueTrackedSpellAvailabilityRefresh()
        return
      end
    end
  end
end

CustomBars.RegisterRuleHost(function(callback)
  for _, f in pairs(_CustomBars.frames) do
    if f.__puiCfg then
      callback(f, f.__puiCfg)
    end
  end
end, _CustomBars_ApplyVisibility)

PCMRuntime:RegisterSubscriber("CustomBuffBars", {
  OnLifecycleEvent = function(event, ...)
    if event == "PLAYER_REGEN_DISABLED" then
      _BB_UpdateCombatState(event)
    elseif event == "PLAYER_REGEN_ENABLED" then
      _BB_UpdateCombatState(event)
      if BB.__puiPendingTrackedAvailabilityRefresh then
        BB.__puiPendingTrackedAvailabilityRefresh = nil
        _BB_QueueTrackedSpellAvailabilityRefresh()
      end
    elseif event == "ADDON_RESTRICTION_STATE_CHANGED" then
      _bbDeferredFlushQueued = true
      _bbWorkFrame:Show()
    elseif event == "SPELLS_CHANGED"
      or event == "COOLDOWN_VIEWER_DATA_LOADED"
      or event == "COOLDOWN_VIEWER_TABLE_HOTFIXED"
    then
      _BB_QueueTrackedSpellAvailabilityRefresh()
    elseif event == "COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED" then
      BB:_OnCooldownViewerSpellOverrideUpdated(...)
    end
  end,
})

function BB:OnInitialize()
  self:SetEnabledState(false)
end

function BB:OnEnable()
  if not ns.PCM_IsModuleEnabledFast() then
    self:Disable()
    return
  end

  CustomBars.inCombat = InCombatLockdown()
  PCMRuntime:SetSubscriberEnabled("CustomBuffBars", true)
  ns.PCMAuraRuntime:SetBuffIconHiddenResolver(function(entry)
    return API.ShouldHideViewerEntry(entry)
  end)
  API.RebuildCustomBars()
end

function BB:OnDisable()
  PCMRuntime:SetSubscriberEnabled("CustomBuffBars", false)
  ns.PCMAuraRuntime:SetBuffIconHiddenResolver(nil)

  _bbWorkFrame:Hide()
  _bbRebuildQueued = false
  _bbAvailabilityRefreshQueued = false
  _bbDeferredFlushQueued = false
  _bbHiddenStateQueued = false
  self.__puiPendingTrackedAvailabilityRefresh = nil

  wipe(_glowAuraHiddenBySpellID)
  self.__puiNeedsViewerIdentity = nil
  for id, f in pairs(_CustomBars.frames) do
    _CustomBars_ReleaseBar(id, f)
  end
  BuffBars.AuraDriver:DetachAll()
  CustomBars.UpdateRuleEvents()
end

local function AddStackBar(cfg)
  local stackBars = _GetStackBarsDB()
  local nextId = 1
  for id in pairs(stackBars) do
    if id >= nextId then
      nextId = id + 1
    end
  end

  cfg.specAssignments = {
    [ns.Modules.CooldownManager:GetCurrentSpecializationID()] = { enabled = true },
  }
  stackBars[nextId] = EnsureStackBarDefaults(cfg, nextId)
  return nextId, cfg
end

local function CreateNewStackBar()
  return AddStackBar({ kind = "stack" })
end

local function CreateNewDurationBar()
  return AddStackBar({
    kind = "duration",
    durationSource = "automatic",
    auraTrackMode = "automatic",
    durationAnchor = "LEFT",
  })
end

_PCM_BB_Enabled = P:Def("_PCM_BB_Enabled", _PCM_BB_Enabled)
_GetBuffsDB = P:Def("_GetBuffsDB", _GetBuffsDB)
_GetStackBarsDB = P:Def("_GetStackBarsDB", _GetStackBarsDB)
_CustomBars_GetAccentRGBA = P:Def("_CustomBars_GetAccentRGBA", _CustomBars_GetAccentRGBA)
_CustomBars_GetLayoutGeometry = P:Def("_CustomBars_GetLayoutGeometry", _CustomBars_GetLayoutGeometry)
_CustomBars_GetAnchorVisualOffset = P:Def("_CustomBars_GetAnchorVisualOffset", _CustomBars_GetAnchorVisualOffset)
_CustomBars_ApplyAnchor = P:Def("_CustomBars_ApplyAnchor", _CustomBars_ApplyAnchor)
_CustomBars_ApplyAppearance = P:Def("_CustomBars_ApplyAppearance", _CustomBars_ApplyAppearance)
_CustomBars_EnsureFrame = P:Def("_CustomBars_EnsureFrame", _CustomBars_EnsureFrame)
_CustomBars_CompleteFrameRetirement = P:Def("_CustomBars_CompleteFrameRetirement", _CustomBars_CompleteFrameRetirement)
_CustomBars_LayoutNativeFrame = P:Def("_CustomBars_LayoutNativeFrame", _CustomBars_LayoutNativeFrame)
_CustomBars_ApplyVisibility = P:Def("_CustomBars_ApplyVisibility", _CustomBars_ApplyVisibility)
_CustomBars_ApplyConfig = P:Def("_CustomBars_ApplyConfig", _CustomBars_ApplyConfig)
_CustomBars_AddSourceIndex = P:Def("_CustomBars_AddSourceIndex", _CustomBars_AddSourceIndex)
_CustomBars_IsLoaded = P:Def("_CustomBars_IsLoaded", _CustomBars_IsLoaded)
_BB_QueueTrackedSpellAvailabilityRefresh = P:Def("_BB_QueueTrackedSpellAvailabilityRefresh", _BB_QueueTrackedSpellAvailabilityRefresh)
EnsureStackBarDefaults = P:Def("EnsureStackBarDefaults", EnsureStackBarDefaults)
CreateNewStackBar = P:Def("CreateNewStackBar", CreateNewStackBar)
CreateNewDurationBar = P:Def("CreateNewDurationBar", CreateNewDurationBar)

BB.ApplySettings = P:Def("BB:ApplySettings", BB.ApplySettings)
BB.RebuildLayout = P:Def("BB:RebuildLayout", BB.RebuildLayout)
BB._OnCooldownViewerSpellOverrideUpdated = P:Def("BB:_OnCooldownViewerSpellOverrideUpdated", BB._OnCooldownViewerSpellOverrideUpdated)
BB.OnInitialize = P:Def("BB:OnInitialize", BB.OnInitialize)
BB.OnEnable = P:Def("BB:OnEnable", BB.OnEnable)
BB.OnDisable = P:Def("BB:OnDisable", BB.OnDisable)

API.EnsureStackBarDefaults = EnsureStackBarDefaults
API.CreateNewStackBar = CreateNewStackBar
API.CreateNewDurationBar = CreateNewDurationBar
API.GetStackBarsDB = _GetStackBarsDB
ns.Modules.CooldownManager.IsBuffBarLoaded = _CustomBars_IsLoaded
API.RefreshCustomBarStyle = P:Def("API.RefreshCustomBarStyle", API.RefreshCustomBarStyle)
API.DeleteCustomBar = P:Def("API.DeleteCustomBar", API.DeleteCustomBar)
API.ShouldHideViewerEntry = P:Def("API.ShouldHideViewerEntry", API.ShouldHideViewerEntry)

BuffBars.GetChromeColors = _CustomBars_GetChromeColors
BuffBars.GetIconBorder = _CustomBars_GetIconBorder
API.GetChromeColors = _CustomBars_GetChromeColors
API.GetIconBorder = _CustomBars_GetIconBorder
BuffBars.GetAccentRGBA = _CustomBars_GetAccentRGBA
BuffBars.ApplyVisibility = _CustomBars_ApplyVisibility
BuffBars.IsLoaded = _CustomBars_IsLoaded
BuffBars.CompleteFrameRetirement = _CustomBars_CompleteFrameRetirement
