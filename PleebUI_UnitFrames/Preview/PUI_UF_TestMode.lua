local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local TestMode = ns.TestMode
local Presentation = ns.Presentation
local UFStyle = ns.UFStyle
local UFHealPrediction = ns.UFHealPrediction
local UF = ns.Modules.UnitFrames
local PartyFrames = ns.Modules.PartyFrames
local RaidFrames = ns.Modules.RaidFrames
local CastBar = ns.Modules.CastBar
local AuraButtons = ns.UFAuraButtons
local AuraLayout = ns.UFAuraLayout
local Theme = ns.Theme
local AuraFilters = ns.UFAuraFilters
local Glow = ns.Glow
local Inspector = ns.UFTestInspector

local AuraUtil = _G.AuraUtil
local CreateFrame = _G.CreateFrame
local InCombatLockdown = _G.InCombatLockdown
local RAID_CLASS_COLORS = _G.RAID_CLASS_COLORS
local UIParent = _G.UIParent
local ipairs = _G.ipairs
local math_floor = _G.math.floor
local math_max = _G.math.max
local math_min = _G.math.min
local math_sin = _G.math.sin
local next = _G.next
local pairs = _G.pairs
local wipe = _G.wipe

local PARTICIPANT_KEY = "unitframes"
local UPDATE_INTERVAL = 0.1

local PERCENT_TEXT = {}
for value = 0, 100 do
  PERCENT_TEXT[value] = value .. "%"
end

local TEST_CLASS_TOKENS = {
  "WARRIOR",
  "PALADIN",
  "HUNTER",
  "ROGUE",
  "PRIEST",
  "DEATHKNIGHT",
  "SHAMAN",
  "MAGE",
  "WARLOCK",
  "MONK",
  "DRUID",
  "DEMONHUNTER",
  "EVOKER",
}

local TEST_ACTIVITY_VALUES = {
  { value = "MIXED", label = "Mixed" },
  { value = "DAMAGE", label = "Damage" },
  { value = "HEALING", label = "Healing" },
  { value = "AURAS", label = "Auras" },
  { value = "CASTING", label = "Casting" },
}

local TEST_ROLE_ATLASES = {
  "UI-LFG-RoleIcon-Tank-Micro-Raid",
  "UI-LFG-RoleIcon-Healer-Micro-Raid",
  "UI-LFG-RoleIcon-DPS-Micro-Raid",
}

local TEST_ASSIGNED_ROLES = { "TANK", "HEALER", "DAMAGER" }

local TEST_STATUS_ATLASES = {
  "UI-LFG-ReadyMark-Raid",
  "RaidFrame-Icon-SummonPending",
  "RaidFrame-Icon-Rez",
}

local TEST_HELPFUL_TEXTURES = {
  "Interface\\Icons\\Spell_Holy_PowerWordShield",
  "Interface\\Icons\\Spell_Nature_Rejuvenation",
  "Interface\\Icons\\Spell_Holy_Renew",
  "Interface\\Icons\\Spell_Nature_Riptide",
}

local TEST_HARMFUL_TEXTURES = {
  "Interface\\Icons\\Spell_Shadow_ShadowWordPain",
  "Interface\\Icons\\Spell_Shadow_CurseOfSargeras",
  "Interface\\Icons\\Spell_Nature_NullifyPoison",
  "Interface\\Icons\\Spell_DeathKnight_FrostFever",
}


local TEST_PARTY_DISPEL_TYPES = {
  "Curse",
  "Poison",
}

local TEST_RAID_DISPEL_TYPES = {
  "Magic",
  "Curse",
  "Disease",
  "Poison",
  "Bleed",
  "Magic",
}

local TEST_THREAT_COLORS = {
  { 1.00, 0.82, 0.00, 0.95 },
  { 1.00, 0.48, 0.00, 0.95 },
  { 1.00, 0.08, 0.08, 0.95 },
}


local SINGLE_FAMILIES = {
  {
    control = "uf.player",
    units = { "player", "pet" },
    names = { "Player", "Pet" },
  },
  {
    control = "uf.target",
    units = { "target", "targettarget" },
    names = { "Target", "Target's target" },
  },
  {
    control = "uf.focus",
    units = { "focus", "focustarget" },
    names = { "Focus", "Focus target" },
  },
  {
    control = "uf.boss",
    units = { "boss1", "boss2", "boss3", "boss4", "boss5" },
    names = { "Boss 1", "Boss 2", "Boss 3", "Boss 4", "Boss 5" },
  },
}

local UnitFrameTest = {
  activeFrames = {},
  presentationFrames = {
    single = {},
    party = {},
    partyPets = {},
    raid = {},
    raidGroups = {},
  },
  partyLayoutActive = false,
  raidLayoutActive = false,
  castbarUnits = {},
  auraDisplayCache = {},
  activity = "MIXED",
  elapsed = 0,
  animationTime = 0,
}
ns.UnitFrameTest = UnitFrameTest

function UnitFrameTest:GetQuickSettingsFrame(moverKey)
  local requestedUnit = moverKey:match("^UF_(.+)$")
  local fallback

  for frame, sample in pairs(self.activeFrames) do
    if frame:IsShown() then
      local matchesMover = moverKey == "PartyFrames" and sample.groupKind == "party" and not sample.isPet
        or moverKey == "RaidFrames" and sample.groupKind == "raid"
        or requestedUnit and sample.unit == requestedUnit

      if matchesMover then
        if frame:IsMouseOver() then
          return frame
        end
        fallback = fallback or frame
      end
    end
  end

  return fallback
end

function UnitFrameTest:OpenQuickSettings(moverKey)
  local frame = self:GetQuickSettingsFrame(moverKey)
  if frame then
    return Inspector:BuildFrameSpec(frame)
  end
end

local function SetColor(target, source)
  target[1] = source[1] or source.r
  target[2] = source[2] or source.g
  target[3] = source[3] or source.b
  target[4] = source[4] or source.a or 1
end

local function CreateTestBorder(parent)
  local border = CreateFrame("Frame", nil, parent)
  border:SetAllPoints(parent)
  border:EnableMouse(false)
  border:Hide()

  border.top = border:CreateTexture(nil, "OVERLAY")
  border.bottom = border:CreateTexture(nil, "OVERLAY")
  border.left = border:CreateTexture(nil, "OVERLAY")
  border.right = border:CreateTexture(nil, "OVERLAY")

  return border
end

local function SetTestBorder(border, color, edge)
  edge = math_max(1, math_floor(edge + 0.5))
  local r = color[1] or color.r
  local g = color[2] or color.g
  local b = color[3] or color.b
  local a = color[4] or color.a or 1

  border.top:ClearAllPoints()
  border.top:SetPoint("TOPLEFT", border, "TOPLEFT", 0, 0)
  border.top:SetPoint("TOPRIGHT", border, "TOPRIGHT", 0, 0)
  border.top:SetHeight(edge)

  border.bottom:ClearAllPoints()
  border.bottom:SetPoint("BOTTOMLEFT", border, "BOTTOMLEFT", 0, 0)
  border.bottom:SetPoint("BOTTOMRIGHT", border, "BOTTOMRIGHT", 0, 0)
  border.bottom:SetHeight(edge)

  border.left:ClearAllPoints()
  border.left:SetPoint("TOPLEFT", border, "TOPLEFT", 0, 0)
  border.left:SetPoint("BOTTOMLEFT", border, "BOTTOMLEFT", 0, 0)
  border.left:SetWidth(edge)

  border.right:ClearAllPoints()
  border.right:SetPoint("TOPRIGHT", border, "TOPRIGHT", 0, 0)
  border.right:SetPoint("BOTTOMRIGHT", border, "BOTTOMRIGHT", 0, 0)
  border.right:SetWidth(edge)

  for _, texture in ipairs({
    border.top,
    border.bottom,
    border.left,
    border.right,
  }) do
    texture:SetColorTexture(r, g, b, a)
  end

  border:Show()
end

local function CreateTestAuraIcon(parent)
  local icon = CreateFrame("Button", nil, parent, "BackdropTemplate")
  Theme.SetSquareBackdrop(icon, {
    bg = { 0.04, 0.04, 0.04, 0.95 },
    border = { 0, 0, 0, 1 },
  }, 1)

  local texture = icon:CreateTexture(nil, "ARTWORK")
  texture:SetPoint("TOPLEFT", icon, "TOPLEFT", 1, -1)
  texture:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", -1, 1)
  texture:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  icon.texture = texture

  local duration = icon:CreateFontString(nil, "OVERLAY")
  duration:SetPoint("CENTER", icon, "CENTER", 0, 0)
  Theme.ApplyFont(duration, "tiny", 9, "OUTLINE")
  icon.duration = duration

  local count = icon:CreateFontString(nil, "OVERLAY")
  count:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", -1, 1)
  Theme.ApplyFont(count, "tiny", 8, "OUTLINE")
  icon.count = count

  icon:Hide()
  return icon
end

local function CreateTestHealthSegment(parent, frameLevel)
  local segment = CreateFrame("StatusBar", nil, parent)
  segment:SetMinMaxValues(0, 1)
  segment:SetValue(1)
  segment:SetFrameLevel(frameLevel)
  segment:Hide()
  return segment
end

local function EnsureTestVisuals(frame)
  local visuals = frame.__puiTestScenarioVisuals
  if visuals then
    visuals.root:SetFrameLevel(frame:GetFrameLevel() + 80)
    return visuals
  end

  local root = CreateFrame("Frame", nil, frame)
  root:SetAllPoints(frame)
  root:SetFrameLevel(frame:GetFrameLevel() + 80)
  root:EnableMouse(false)

  local role = root:CreateTexture(nil, "OVERLAY")
  role:Hide()

  local status = root:CreateTexture(nil, "OVERLAY")
  status:Hide()

  local dispelFill = frame.Health:CreateTexture(nil, "ARTWORK", nil, 1)
  dispelFill:SetAllPoints(frame.Health:GetStatusBarTexture())
  dispelFill:SetBlendMode("BLEND")
  dispelFill:Hide()

  local dispelBorder = CreateTestBorder(root)
  dispelBorder:SetFrameLevel(root:GetFrameLevel() + 3)

  local dispelBlizzard = root:CreateTexture(nil, "OVERLAY", nil, 4)
  dispelBlizzard:Hide()

  local threat = CreateTestBorder(root)
  threat:SetFrameLevel(root:GetFrameLevel() + 1)

  local target = CreateTestBorder(root)
  target:SetFrameLevel(root:GetFrameLevel() + 2)

  local healthLevel = frame.Health:GetFrameLevel()
  local prediction = CreateTestHealthSegment(frame.Health, healthLevel + 1)
  local absorb = CreateTestHealthSegment(frame.Health, healthLevel + 3)
  local healAbsorb = CreateTestHealthSegment(frame.Health, healthLevel + 4)

  visuals = {
    root = root,
    role = role,
    status = status,
    dispelFill = dispelFill,
    dispelBorder = dispelBorder,
    dispelBlizzard = dispelBlizzard,
    threat = threat,
    target = target,
    prediction = prediction,
    absorb = absorb,
    healAbsorb = healAbsorb,
    auraHolders = {},
    auraIcons = {},
    auraLooks = {},
  }

  frame.__puiTestScenarioVisuals = visuals
  return visuals
end

local function HideTestVisuals(frame)
  local visuals = frame and frame.__puiTestScenarioVisuals
  if not visuals then
    return
  end

  visuals.root:Hide()
  visuals.role:Hide()
  visuals.status:Hide()
  visuals.dispelFill:Hide()
  visuals.dispelBorder:Hide()
  visuals.dispelBlizzard:Hide()
  visuals.threat:Hide()
  visuals.target:Hide()
  visuals.prediction:Hide()
  visuals.absorb:Hide()
  visuals.healAbsorb:Hide()

  for _, holder in pairs(visuals.auraHolders) do
    holder:Hide()
  end

  for _, icon in ipairs(visuals.auraIcons) do
    icon:Hide()
  end

  for _, button in pairs(visuals.auraLooks) do
    button:Hide()
  end
end

local function AcquireTestAuraHolder(visuals, displayID)
  local holder = visuals.auraHolders[displayID]
  if holder then
    return holder
  end

  holder = CreateFrame("Frame", nil, visuals.root)
  holder:SetSize(1, 1)
  holder:EnableMouse(false)
  holder:Hide()
  visuals.auraHolders[displayID] = holder
  return holder
end

local function AcquireTestAuraIcon(visuals, index, parent)
  local icon = visuals.auraIcons[index]

  if not icon then
    icon = CreateTestAuraIcon(parent)
    visuals.auraIcons[index] = icon
  end

  icon:SetParent(parent)
  icon:Show()
  return icon
end

local function AcquireTestAuraLook(visuals, displayID)
  local button = visuals.auraLooks[displayID]
  if not button then
    button = CreateFrame("Button", nil, visuals.root)
    AuraButtons.CreateBarButtonParts(button)
    visuals.auraLooks[displayID] = button
  end

  button:ClearAllPoints()
  button:Show()
  return button
end

-- Bars, frame glows and health colors. Icons come from the shared icon pool.
local function ShowTestAuraLook(frame, sample, visuals, display, look, appearance)
  local button = AcquireTestAuraLook(visuals, display.id)
  local width, height = AuraLayout.ResolveButtonSize(look, 0, frame:GetWidth(), frame:GetHeight(), 1)
  local isBar = look.showAs == "BAR"

  if isBar then
    button:SetPoint(
      display.anchorPoint,
      AuraLayout.ResolveAttachTarget(frame, display.attachTo),
      display.relativePoint,
      display.xOffset,
      display.yOffset
    )
    Inspector:AttachAura(button, frame, {
      displayID = display.id,
      display = display,
      name = display.name,
    })
  elseif look.showAs == "HEALTH" then
    button:SetAllPoints(frame.Health:GetStatusBarTexture())
    button:SetFrameLevel(frame.Health:GetFrameLevel())
  else
    button:SetAllPoints(frame)
    button:SetFrameLevel(frame:GetFrameLevel() + 80)
  end

  button:EnableMouse(isBar)
  AuraButtons.ApplyPreviewLook(button, look, appearance, width, height)
  button.Duration:SetText(isBar and look.barShowTime and tostring(5 + (sample.index % 13)) or "")
  button.Count:SetText(isBar and look.barShowStacks and "2" or "")
  if isBar then
    button.DurationBar:SetValue(0.35 + (sample.index % 5) * 0.12)
  end
end

local function GetTestAuraDB(frame, sample)
  if sample.groupKind then
    return AuraFilters.BuildGroupedAuraDB(sample.groupKind, sample.db, sample.unit)
  end

  return AuraFilters.BuildFrameAuraDB(frame, sample.unit)
end

local function GetTestAuraCount(activity, display, sampleIndex, maximum)
  if activity == "CASTING" then
    return 0
  elseif activity == "DAMAGE" and display.auraType ~= "HARMFUL" then
    return 0
  elseif activity == "HEALING" and display.auraType ~= "HELPFUL" then
    return 0
  end

  maximum = AuraLayout.GetSyntheticDisplayIconCount(display, maximum)
  if maximum == 0 then
    return 0
  end

  if activity == "AURAS" then
    return math_min(maximum, display.displayType == "slot" and 1 or 8)
  elseif activity == "DAMAGE" or activity == "HEALING" then
    return math_min(maximum, display.displayType == "slot" and 1 or 2)
  end

  return math_min(maximum, display.displayType == "slot" and 1 or 1 + (sampleIndex % 2))
end

local function ApplyTestAuras(frame, sample, activity, visuals, auraDisplayCache)
  for _, icon in ipairs(visuals.auraIcons) do
    icon:Hide()
  end

  for _, button in pairs(visuals.auraLooks) do
    button:Hide()
  end

  for _, holder in pairs(visuals.auraHolders) do
    holder:Hide()
  end

  local cacheKey
  if sample.groupKind then
    cacheKey = sample.groupKind .. (sample.isPet and ":pet" or ":main")
  else
    cacheKey = sample.unit
  end

  local cached = auraDisplayCache[cacheKey]
  if cached == nil then
    local auraDB = GetTestAuraDB(frame, sample)
    cached = auraDB.enabled ~= false and {
      auraDB = auraDB,
      displays = AuraFilters.GetSortedDisplays(AuraFilters.NormalizeDisplays(auraDB)),
    } or false
    auraDisplayCache[cacheKey] = cached
  end

  if not cached then
    return
  end

  local iconIndex = 0

  for displayIndex, display in ipairs(cached.displays) do
    local look = AuraFilters.BuildLook(display)
    local enabled = display.enabled ~= false and AuraFilters.IsShownForPlayer(display)

    if enabled and look.showAs ~= "ICON" then
      if GetTestAuraCount(activity, display, sample.index + displayIndex, 1) > 0 then
        ShowTestAuraLook(
          frame,
          sample,
          visuals,
          display,
          look,
          AuraFilters.BuildEffectiveAppearance(cached.auraDB, display)
        )
      end
    elseif enabled then
      local metrics = AuraLayout.ResolveDisplayMetrics(
        frame:GetWidth(),
        frame.Health:GetHeight(),
        1,
        sample.groupKind == "party" or sample.groupKind == "raid",
        display
      )
      local shown = GetTestAuraCount(
        activity,
        display,
        sample.index + displayIndex,
        metrics.maxIcons
      )
      local centeredX, centeredY = AuraLayout.GetSyntheticDisplayAnchorOffset(
        metrics,
        display,
        display.anchorPoint,
        shown
      )
      local baseX = display.xOffset + centeredX
      local baseY = display.yOffset + centeredY
      local target = AuraLayout.ResolveAttachTarget(frame, display.attachTo)
      local anchorPoint = display.anchorPoint
      local relativePoint = display.relativePoint
      local holder = AcquireTestAuraHolder(visuals, display.id)

      holder:ClearAllPoints()
      holder:SetPoint(anchorPoint, target, relativePoint, baseX, baseY)
      holder:Show()

      for auraIndex = 1, shown do
        iconIndex = iconIndex + 1
        local icon = AcquireTestAuraIcon(visuals, iconIndex, holder)
        local iconX, iconY = AuraLayout.GetIconOffset(metrics, auraIndex)
        local textures = display.auraType == "HARMFUL"
          and TEST_HARMFUL_TEXTURES
          or TEST_HELPFUL_TEXTURES

        icon:ClearAllPoints()
        icon:SetPoint(anchorPoint, holder, anchorPoint, iconX, iconY)
        icon:SetSize(metrics.size, metrics.size)
        local isCrowdControl = display.builtInKey == "CROWD_CONTROL"
        local texture = isCrowdControl and C_Spell.GetSpellTexture(118)
          or textures[((sample.index + displayIndex + auraIndex - 2) % #textures) + 1]
        icon.texture:SetTexture(texture)
        icon.duration:SetText(isCrowdControl and "8" or tostring(5 + ((sample.index + auraIndex) % 13)))
        icon.count:SetText(not isCrowdControl and (sample.index + auraIndex) % 4 == 0 and "2" or "")
        Inspector:AttachAura(icon, frame, {
          displayID = display.id,
          display = display,
          name = display.name,
        })

        if look.glowStyle then
          icon.ActiveGlow = icon.ActiveGlow or Glow.Attach(icon, 8)
          Glow.Show(icon.ActiveGlow, look.glowStyle, look.glowColor, look.glowDesign)
        elseif icon.ActiveGlow then
          Glow.Hide(icon.ActiveGlow)
        end
      end
    end
  end
end

local function GetTestVisualConfig(frame, sample)
  return sample.groupKind and sample.db or frame.config
end

local function GetTestDispelType(sample)
  if sample.isPet or not sample.groupMemberIndex then
    return nil
  end

  if sample.groupKind == "party" then
    return TEST_PARTY_DISPEL_TYPES[sample.groupMemberIndex]
  elseif sample.groupKind == "raid" then
    return TEST_RAID_DISPEL_TYPES[sample.groupMemberIndex]
  end
end

local function GetTestDispelHighlightConfig(sample)
  local dispelType = GetTestDispelType(sample)
  if not dispelType then
    return nil
  end

  local cfg = sample.db
  local highlight = cfg.debuffHighlight
  local mode = cfg.debuffHighlighting
  if mode == "NONE" and highlight.blizzardIndicator ~= true then
    return nil
  end

  return dispelType, highlight, mode, cfg
end

local function ApplyTestDispelHighlight(frame, sample, visuals)
  local dispelType, highlight, mode, cfg = GetTestDispelHighlightConfig(sample)

  visuals.dispelFill:Hide()
  visuals.dispelBorder:Hide()
  visuals.dispelBlizzard:Hide()

  if not dispelType then
    return
  end

  local color = AuraUtil.GetAuraBorderColor(dispelType)

  if cfg.hideHealth ~= true and (mode == "FILL" or mode == "BOTH") then
    local healthTexture = frame.Health:GetStatusBarTexture()
    visuals.dispelFill:SetTexture(healthTexture:GetTexture())
    visuals.dispelFill:SetVertexColor(color:GetRGBA())
    visuals.dispelFill:Show()
  end

  local borderSize = highlight.borderSize
  if (mode == "GLOW" or mode == "BOTH") and borderSize > 0 then
    SetTestBorder(visuals.dispelBorder, color, borderSize)
  end

  if highlight.blizzardIndicator == true then
    local size = math_max(8, highlight.blizzardIndicatorSize)
    local position = highlight.blizzardIndicatorPosition
    local xOffset = highlight.blizzardIndicatorXOffset
    local yOffset = highlight.blizzardIndicatorYOffset
    visuals.dispelBlizzard:ClearAllPoints()
    visuals.dispelBlizzard:SetPoint(position, frame, position, xOffset, yOffset)
    visuals.dispelBlizzard:SetSize(size, size)
    visuals.dispelBlizzard:SetAtlas(
      ns.UFAuraHighlight.GetPreviewDispelIconAtlas(dispelType),
      false
    )
    visuals.dispelBlizzard:Show()
  end
end

local function ApplyTestRoleAndStatus(frame, sample, activity, visuals)
  local cfg = GetTestVisualConfig(frame, sample)
  local grouped = sample.groupKind == "party" or sample.groupKind == "raid"
  local isPet = sample.isPet == true

  visuals.role:Hide()
  visuals.status:Hide()

  if not grouped or isPet then
    return
  end

  if cfg.showRoleIcon ~= false then
    local roleSize = math_max(8, cfg.roleIconSize)
    local rolePoint = cfg.roleIconPosition

    visuals.role:ClearAllPoints()
    visuals.role:SetPoint(
      rolePoint,
      frame,
      rolePoint,
      cfg.roleIconXOffset,
      cfg.roleIconYOffset
    )
    visuals.role:SetSize(roleSize, roleSize)
    visuals.role:SetAtlas(
      TEST_ROLE_ATLASES[((sample.index - 1) % #TEST_ROLE_ATLASES) + 1],
      false
    )
    visuals.role:Show()
  end

  if activity == "CASTING" then
    return
  end

  local statusIndex = ((sample.index - 1) % #TEST_STATUS_ATLASES) + 1
  local statusAllowed = statusIndex == 1 and cfg.showReadyCheck ~= false
    or statusIndex == 2 and cfg.showSummon ~= false
    or statusIndex == 3 and cfg.showCombatRes ~= false

  if statusAllowed then
    local statusSize = math_max(8, cfg.statusIconSize)

    visuals.status:ClearAllPoints()
    visuals.status:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -2)
    visuals.status:SetSize(statusSize, statusSize)
    visuals.status:SetAtlas(TEST_STATUS_ATLASES[statusIndex], false)
    visuals.status:Show()
  end
end

local function ApplyTestBorders(frame, sample, activity, visuals)
  local threatConfig = GetTestVisualConfig(frame, sample).threatIndicator
  local grouped = sample.groupKind == "party" or sample.groupKind == "raid"
  local threatLevel = 0

  visuals.threat:Hide()
  visuals.target:Hide()

  if grouped
    and threatConfig.enabled ~= false
    and (activity == "MIXED" or activity == "DAMAGE")
  then
    threatLevel = ((sample.index - 1) % 4)
  end

  if threatLevel > 0 then
    SetTestBorder(
      visuals.threat,
      TEST_THREAT_COLORS[math_min(#TEST_THREAT_COLORS, threatLevel)],
      threatConfig.borderSize
    )
  end

  local targetEdge = UF.db.profile.targetHighlightBorderSize
  local targetShown = activity == "CASTING"
    or activity == "DAMAGE" and sample.index % 3 == 0
    or activity == "MIXED" and sample.index % 5 == 0

  if targetShown and targetEdge > 0 then
    SetTestBorder(visuals.target, { 1, 1, 1, 0.95 }, targetEdge)
  end
end

local function AnchorTestHealthSegment(texture, health, statusTexture, fraction, afterFill)
  local horizontal = health:GetOrientation() ~= "VERTICAL"
  local reverseFill = health:GetReverseFill()

  texture:ClearAllPoints()

  if horizontal then
    texture:SetPoint("TOP", health, "TOP", 0, 0)
    texture:SetPoint("BOTTOM", health, "BOTTOM", 0, 0)
    texture:SetWidth(math_max(1, health:GetWidth() * fraction))

    if afterFill then
      texture:SetPoint(
        reverseFill and "RIGHT" or "LEFT",
        statusTexture,
        reverseFill and "LEFT" or "RIGHT",
        0,
        0
      )
    else
      texture:SetPoint(
        reverseFill and "LEFT" or "RIGHT",
        statusTexture,
        reverseFill and "LEFT" or "RIGHT",
        0,
        0
      )
    end
  else
    texture:SetPoint("LEFT", health, "LEFT", 0, 0)
    texture:SetPoint("RIGHT", health, "RIGHT", 0, 0)
    texture:SetHeight(math_max(1, health:GetHeight() * fraction))

    if afterFill then
      texture:SetPoint(
        reverseFill and "TOP" or "BOTTOM",
        statusTexture,
        reverseFill and "BOTTOM" or "TOP",
        0,
        0
      )
    else
      texture:SetPoint(
        reverseFill and "BOTTOM" or "TOP",
        statusTexture,
        reverseFill and "BOTTOM" or "TOP",
        0,
        0
      )
    end
  end
end

local function ConfigureTestHealthSegment(
  segment,
  health,
  texture,
  color,
  reverseFill,
  frameLevel
)
  segment:SetFrameStrata(health:GetFrameStrata())
  segment:SetFrameLevel(frameLevel)
  segment:SetOrientation(health:GetOrientation())
  segment:SetReverseFill(reverseFill)
  UFHealPrediction.ConfigurePredictionTexture(segment, texture)
  segment:SetStatusBarColor(color[1], color[2], color[3], color[4])
end


local function ApplyTestHealthOverlay(frame, sample, activity, visuals)
  local health = frame.Health
  local healthTexture = health:GetStatusBarTexture()

  visuals.prediction:Hide()
  visuals.absorb:Hide()
  visuals.healAbsorb:Hide()

  local config = GetTestVisualConfig(frame, sample)
  local unit = sample.unit
  local predictionTexture = UFStyle.ResolveStatusbarTexture("absorb", unit, config)
  local profile = UF.db.profile
  local incomingHeals, damageAbsorbs, healAbsorbs = UFHealPrediction.GetEnabledBars(config)
  local colors = profile.colors
  local reverseFill = health:GetReverseFill()
  local baseLevel = health:GetFrameLevel()

  if incomingHeals then
    ConfigureTestHealthSegment(
      visuals.prediction,
      health,
      predictionTexture,
      colors.healthIncomingPlayer,
      reverseFill,
      baseLevel + 1
    )
  end
  if damageAbsorbs then
    ConfigureTestHealthSegment(
      visuals.absorb,
      health,
      predictionTexture,
      colors.healthAbsorb,
      not reverseFill,
      baseLevel + 3
    )
  end
  if healAbsorbs then
    ConfigureTestHealthSegment(
      visuals.healAbsorb,
      health,
      predictionTexture,
      colors.healthHealAbsorb,
      not reverseFill,
      baseLevel + 4
    )
  end

  if (activity == "HEALING" or activity == "MIXED")
    and incomingHeals
  then
    AnchorTestHealthSegment(visuals.prediction, health, healthTexture, 0.16, true)
    visuals.prediction:Show()
  end
  if (activity == "HEALING" or activity == "MIXED")
    and damageAbsorbs
  then
    AnchorTestHealthSegment(
      visuals.absorb,
      health,
      healthTexture,
      0.35,
      false
    )
    visuals.absorb:Show()
  end

  if (activity == "DAMAGE" or activity == "MIXED")
    and healAbsorbs
  then
    AnchorTestHealthSegment(
      visuals.healAbsorb,
      health,
      healthTexture,
      0.10,
      false
    )
    visuals.healAbsorb:Show()
  end
end

local function ApplyTestScenario(frame, sample, activity, auraDisplayCache)
  local visuals = EnsureTestVisuals(frame)

  visuals.root:SetFrameLevel(frame:GetFrameLevel() + 80)
  visuals.root:Show()

  ApplyTestRoleAndStatus(frame, sample, activity, visuals)
  ApplyTestDispelHighlight(frame, sample, visuals)
  ApplyTestBorders(frame, sample, activity, visuals)
  ApplyTestHealthOverlay(frame, sample, activity, visuals)
  ApplyTestAuras(frame, sample, activity, visuals, auraDisplayCache)
end

local function ApplyActivityToFrames(context)
  local activity = context:GetValue("uf.activity")
  local auraDisplayCache = UnitFrameTest.auraDisplayCache

  UnitFrameTest.activity = activity
  wipe(auraDisplayCache)

  for frame, sample in pairs(UnitFrameTest.activeFrames) do
    ApplyTestScenario(frame, sample, activity, auraDisplayCache)
  end
end

local function SetSyntheticValues(frame, sample)
  local phase = UnitFrameTest.animationTime + (sample.index * 0.67)
  local cycle = ((UnitFrameTest.animationTime * 0.16) + (sample.index * 0.13)) % 1
  local activity = UnitFrameTest.activity
  local health
  local power

  if activity == "DAMAGE" then
    health = math_floor(94 - cycle * 69 + 0.5)
    power = math_floor(74 - cycle * 38 + 0.5)
  elseif activity == "HEALING" then
    health = math_floor(24 + cycle * 54 + 0.5)
    power = math_floor(88 - cycle * 48 + 0.5)
  elseif activity == "AURAS" then
    health = 58 + ((sample.index * 9) % 35)
    power = 42 + ((sample.index * 11) % 49)
  elseif activity == "CASTING" then
    health = 88
    power = math_floor(66 + math_sin(phase * 0.38) * 22 + 0.5)
  else
    health = math_floor(62 + (math_sin(phase * 0.72) * 22) + 0.5)
    power = math_floor(50 + (math_sin((phase * 0.43) + 1.4) * 36) + 0.5)
  end

  frame.__puiPreviewHealth = health
  frame.__puiPreviewHealthMax = 100
  frame.__puiPreviewPower = power
  frame.__puiPreviewPowerMin = 0
  frame.__puiPreviewPowerMax = 100

  frame.Health:SetMinMaxValues(0, 100)
  frame.Health:SetValue(health)
  frame.Power:SetMinMaxValues(0, 100)
  frame.Power:SetValue(power)
  frame.NameText:SetText(sample.name)
  frame.HealthText:SetText(PERCENT_TEXT[health])
  frame.PowerText:SetText(PERCENT_TEXT[power])
end

local function UpdateAnimatedFrames(elapsed)
  UnitFrameTest.elapsed = UnitFrameTest.elapsed + elapsed
  if UnitFrameTest.elapsed < UPDATE_INTERVAL then
    return
  end

  UnitFrameTest.animationTime = UnitFrameTest.animationTime + UnitFrameTest.elapsed
  UnitFrameTest.elapsed = 0

  for frame, sample in pairs(UnitFrameTest.activeFrames) do
    SetSyntheticValues(frame, sample)
  end
end

local animationDriver = CreateFrame("Frame")
animationDriver:Hide()
animationDriver:SetScript("OnUpdate", function(_, elapsed)
  UpdateAnimatedFrames(elapsed)
end)

local function StartAnimation(reset)
  UnitFrameTest.elapsed = 0

  if reset == true then
    UnitFrameTest.animationTime = 0
  end

  for frame, sample in pairs(UnitFrameTest.activeFrames) do
    SetSyntheticValues(frame, sample)
  end

  if next(UnitFrameTest.activeFrames) and UnitFrameTest.activity ~= "AURAS" then
    animationDriver:Show()
  else
    animationDriver:Hide()
  end
end

local function StopAnimation()
  animationDriver:Hide()
  UnitFrameTest.elapsed = 0
end

local function HidePresentationFrame(frame)
  if not frame then
    return
  end

  UnitFrameTest.activeFrames[frame] = nil
  Inspector:OnFrameHidden(frame)
  HideTestVisuals(frame)

  if frame.__puiPresentationKey then
    Presentation.Release(frame)
  else
    frame:Hide()
    frame:ClearAllPoints()
  end
end

local function AcquirePresentationFrame(bucket, index, unit, cfg, useClassColor, groupKind)
  local frame = bucket[index]
  if frame then
    return frame
  end

  frame = Presentation.Create("UnitFrame", UIParent, {
    unit = unit,
    config = cfg,
    useConfigText = groupKind ~= nil,
    useClassColor = useClassColor,
  })

  frame:SetFrameStrata("HIGH")
  frame:SetFrameLevel(200)
  frame:EnableMouse(true)
  frame.__puiIsTestFrame = true
  frame.__puiTestProvider = {
    health = 72,
    healthMax = 100,
    power = 62,
    powerMin = 0,
    powerMax = 100,
    nameColor = {},
    healthColor = {},
    healthMissingColor = {},
    powerColor = {},
  }

  bucket[index] = frame
  return frame
end

local function AcquireLayoutFrame(bucket, index)
  local frame = bucket[index]
  if frame then
    return frame
  end

  frame = CreateFrame("Frame", nil, UIParent)
  frame:EnableMouse(false)
  frame:Hide()
  bucket[index] = frame
  return frame
end

local function ApplyPresentationFrame(
  frame,
  unit,
  cfg,
  db,
  groupKind,
  forceNoPower,
  name,
  index,
  useClassColor,
  groupMemberIndex
)
  useClassColor = useClassColor == true

  local themeColors = UFStyle.GetUFThemeColors()
  local colors = cfg.colors or themeColors
  local layout = UFStyle.CalculateFrameLayout(cfg, db, {
    forceNoPower = forceNoPower == true,
  })
  local provider = frame.__puiTestProvider
  local classToken = TEST_CLASS_TOKENS[((index - 1) % #TEST_CLASS_TOKENS) + 1]
  local classColor = useClassColor and RAID_CLASS_COLORS[classToken] or nil
  local classNameColor = db.colors.useClassForNames == true and RAID_CLASS_COLORS[classToken] or nil
  local healthColor = classColor or colors.healthBar or themeColors.healthBar
  local nameColor = classNameColor or db.colors.nameText
  local missingColor = colors.healthMissing or themeColors.healthMissing
  local powerColor = ns.Theme.GetColors().accent

  provider.name = name
  provider.healthText = "72%"
  provider.powerText = "62%"
  SetColor(provider.nameColor, nameColor)
  SetColor(provider.healthColor, healthColor)
  SetColor(provider.healthMissingColor, missingColor)
  SetColor(provider.powerColor, powerColor)

  Presentation.Apply("UnitFrame", frame, {
    unit = unit,
    config = cfg,
    layout = layout,
    colors = themeColors,
    textColors = db.colors,
    fontRevision = UF._fontRev,
    useClassColor = useClassColor,
    forceShown = true,
    options = {
      forceNoPower = forceNoPower == true,
      groupKind = groupKind,
      useConfigText = groupKind ~= nil,
    },
  }, provider)

  frame.NameText:SetTextColor(unpack(provider.nameColor))

  local sample = {
    index = index,
    name = name,
    unit = unit,
    db = db,
    groupKind = groupKind,
    groupMemberIndex = groupMemberIndex,
    assignedRole = TEST_ASSIGNED_ROLES[((index - 1) % #TEST_ASSIGNED_ROLES) + 1],
    isPet = unit:find("pet", 1, true) ~= nil,
  }

  UnitFrameTest.activeFrames[frame] = sample
  frame.__puiTestSample = sample
end

local function HidePresentationBucket(bucket)
  for _, frame in pairs(bucket) do
    HidePresentationFrame(frame)
  end
end

local function HidePresentationFrames(family)
  if family == "party" then
    HidePresentationBucket(UnitFrameTest.presentationFrames.party)
    HidePresentationBucket(UnitFrameTest.presentationFrames.partyPets)
    return
  elseif family == "raid" then
    HidePresentationBucket(UnitFrameTest.presentationFrames.raid)
    HidePresentationBucket(UnitFrameTest.presentationFrames.raidGroups)
    return
  end

  for _, bucket in pairs(UnitFrameTest.presentationFrames) do
    HidePresentationBucket(bucket)
  end
end

local function RefreshSingleFrames(context)
  local frames = UnitFrameTest.presentationFrames.single
  local sampleIndex = 0

  for _, family in ipairs(SINGLE_FAMILIES) do
    local enabled = context:GetValue(family.control) == true

    for index, unit in ipairs(family.units) do
      local frame = frames[unit]

      local moverUnit = family.control == "uf.boss" and "boss1" or unit
      if enabled and ns.FrameUtil.IsMoverPreviewVisible("UF_" .. moverUnit) then
        local cfg, db, forceNoPower = UF:GetTestFrameConfig(unit)

        sampleIndex = sampleIndex + 1
        local useClassColor = unit == "player" and cfg.useClassColor ~= false
        frame = AcquirePresentationFrame(frames, unit, unit, cfg, useClassColor)

        ApplyPresentationFrame(
          frame,
          unit,
          cfg,
          db,
          nil,
          forceNoPower,
          family.names[index],
          sampleIndex,
          useClassColor
        )

        if UF:LayoutTestFrame(frame, unit) == false then
          return false
        end
      else
        HidePresentationFrame(frame)
      end
    end
  end

  return true
end

local function RefreshPartyFrames(context)
  if context:GetValue("uf.party") ~= true or not ns.FrameUtil.IsMoverPreviewVisible("PartyFrames") then
    HidePresentationFrames("party")
    if UnitFrameTest.partyLayoutActive then
      UnitFrameTest.partyLayoutActive = false
      PartyFrames:Refresh()
    end
    return true
  end

  local memberCount = math_min(
    5,
    math_max(1, context:GetValue("uf.partyMembers"))
  )
  local memberConfig, db = PartyFrames:GetTestFrameConfig(false)
  local petConfig, _, forcePetNoPower = PartyFrames:GetTestFrameConfig(true)
  local memberFrames = UnitFrameTest.presentationFrames.party
  local petFrames = UnitFrameTest.presentationFrames.partyPets

  for index = 1, memberCount do
    local unit = "party" .. index
    local frame = AcquirePresentationFrame(memberFrames, index, unit, memberConfig, db.useClassColor ~= false, "party")

    ApplyPresentationFrame(
      frame,
      unit,
      memberConfig,
      db,
      "party",
      false,
      "Party member " .. index,
      20 + index,
      db.useClassColor ~= false,
      index
    )
  end

  local petCount = petConfig.enabled ~= false and math_min(4, memberCount) or 0

  for index = 1, petCount do
    local unit = "partypet" .. index
    local frame = AcquirePresentationFrame(petFrames, index, unit, petConfig, db.useClassColor ~= false, "party")

    ApplyPresentationFrame(
      frame,
      unit,
      petConfig,
      db,
      "party",
      forcePetNoPower,
      "Party pet " .. index,
      25 + index,
      db.useClassColor ~= false,
      index
    )
  end

  if PartyFrames:LayoutTestFrames(memberFrames, petFrames, memberCount) == false then
    return false
  end

  UnitFrameTest.partyLayoutActive = true
  return true
end

local function RefreshRaidFrames(context)
  if context:GetValue("uf.raid") ~= true or not ns.FrameUtil.IsMoverPreviewVisible("RaidFrames") then
    HidePresentationFrames("raid")
    if UnitFrameTest.raidLayoutActive then
      UnitFrameTest.raidLayoutActive = false
      RaidFrames:ApplyAnchor()
    end
    return true
  end

  local cfg, db, forceNoPower, configuredGroups = RaidFrames:GetTestFrameConfig()
  if context.changedKey == "uf.raidGroupSettings" then
    context.values["uf.raidGroups"] = configuredGroups
  end
  local groupCount = db.moverUseRaidSize == true and configuredGroups
    or math_min(context:GetValue("uf.raidGroups"), configuredGroups)
  local membersPerGroup = context:GetValue("uf.raidMembersPerGroup")
  local visibleCount = groupCount * membersPerGroup
  local frames = UnitFrameTest.presentationFrames.raid
  local groupFrames = UnitFrameTest.presentationFrames.raidGroups

  for index = 1, groupCount do
    AcquireLayoutFrame(groupFrames, index)
  end

  for index = 1, visibleCount do
    local groupIndex = math_floor((index - 1) / membersPerGroup) + 1
    local memberIndex = ((index - 1) % membersPerGroup) + 1
    local unit = "raid" .. index
    local frame = AcquirePresentationFrame(frames, index, unit, cfg, db.useClassColor ~= false, "raid")

    ApplyPresentationFrame(
      frame,
      unit,
      cfg,
      db,
      "raid",
      forceNoPower,
      "G" .. groupIndex .. " Member " .. memberIndex,
      40 + index,
      db.useClassColor ~= false,
      memberIndex
    )
  end

  for index = visibleCount + 1, #frames do
    UnitFrameTest.activeFrames[frames[index]] = nil
  end

  if RaidFrames:LayoutTestFrames(frames, groupFrames, groupCount, membersPerGroup) == false then
    return false
  end

  UnitFrameTest.raidLayoutActive = true
  return true
end

local function RefreshCastBars(context)
  local activity = context:GetValue("uf.activity")
  local enabled = context:GetValue("uf.castbars") == true
    and (activity == "MIXED" or activity == "CASTING")
  local units = UnitFrameTest.castbarUnits
  local playerShown = context:GetValue("uf.player") == true
  local bossShown = context:GetValue("uf.boss") == true

  units.player = playerShown
  units.pet = playerShown
  units.target = context:GetValue("uf.target") == true
  units.focus = context:GetValue("uf.focus") == true

  for index = 1, 5 do
    units["boss" .. index] = bossShown
  end

  local anyShown = false
  for unit, shown in pairs(units) do
    units[unit] = shown and ns.FrameUtil.IsMoverPreviewVisible("CastBar_" .. unit)
    anyShown = anyShown or units[unit]
  end

  return CastBar:SetTestMode(enabled and anyShown, units) ~= false
end

function UnitFrameTest:Refresh(context)
  if InCombatLockdown() then
    return false
  end

  local changedKey = context.changedKey

  if changedKey == "uf.castbars" then
    return RefreshCastBars(context)
  elseif changedKey == "uf.activity" then
    ApplyActivityToFrames(context)
    local ready = RefreshCastBars(context)
    StartAnimation()
    return ready ~= false
  elseif changedKey == "uf.auraSettings" then
    ApplyActivityToFrames(context)
    StartAnimation()
    return true
  elseif changedKey == "uf.party" or changedKey == "uf.partyMembers" then
    HidePresentationFrames("party")
    local ready = RefreshPartyFrames(context)
    ApplyActivityToFrames(context)
    StartAnimation()
    return ready ~= false
  elseif changedKey == "uf.partySettings" then
    local ready = RefreshPartyFrames(context)
    ApplyActivityToFrames(context)
    StartAnimation()
    return ready ~= false
  elseif changedKey == "uf.raid"
    or changedKey == "uf.raidGroups"
    or changedKey == "uf.raidMembersPerGroup"
  then
    HidePresentationFrames("raid")
    local ready = RefreshRaidFrames(context)
    ApplyActivityToFrames(context)
    StartAnimation()
    return ready ~= false
  elseif changedKey == "uf.raidSettings" or changedKey == "uf.raidGroupSettings" then
    local ready = RefreshRaidFrames(context)
    ApplyActivityToFrames(context)
    StartAnimation()
    return ready ~= false
  elseif changedKey == "uf.player"
    or changedKey == "uf.target"
    or changedKey == "uf.focus"
    or changedKey == "uf.boss"
    or changedKey == "uf.singleSettings"
  then
    local ready = RefreshSingleFrames(context)
    ApplyActivityToFrames(context)
    local castbarsReady = RefreshCastBars(context)
    StartAnimation()
    return ready ~= false and castbarsReady ~= false
  end

  HidePresentationFrames()
  self.activeFrames = {}
  local singleReady = RefreshSingleFrames(context)

  local partyReady = RefreshPartyFrames(context)
  local raidReady = RefreshRaidFrames(context)

  ApplyActivityToFrames(context)
  local castbarsReady = RefreshCastBars(context)

  StartAnimation(context.reason == "start" or context.reason == "enable")
  return singleReady ~= false
    and partyReady ~= false
    and raidReady ~= false
    and castbarsReady ~= false
end

function UnitFrameTest:Start(context)
  if InCombatLockdown() then
    return false
  end

  local _, _, _, raidGroupCount = RaidFrames:GetTestFrameConfig()

  context.values["uf.partyMembers"] = PartyFrames.db.profile.showPlayer == true and 5 or 4
  context.values["uf.raidGroups"] = raidGroupCount
  context.values["uf.raidMembersPerGroup"] = 5
  Inspector:SetActive(true)
  self.animationTime = 0

  if self:Refresh(context) == false then
    self:Stop()
    return false
  end

  return true
end

function UnitFrameTest:Stop()
  StopAnimation()
  Inspector:SetActive(false)
  HidePresentationFrames()
  CastBar:SuspendTestMode()

  if InCombatLockdown() then
    return false
  end

  CastBar:SetTestMode(false)

  if self.partyLayoutActive then
    self.partyLayoutActive = false
    PartyFrames:Refresh()
  end

  if self.raidLayoutActive then
    self.raidLayoutActive = false
    RaidFrames:ApplyAnchor()
  end

  self.activeFrames = {}
  return true
end

local function RegisterToggle(key, label, order, default)
  TestMode:RegisterControl(key, {
    participant = PARTICIPANT_KEY,
    type = "toggle",
    label = label,
    order = order,
    default = default,
  })
end

RegisterToggle("uf.player", "Player", 10, true)
RegisterToggle("uf.target", "Target", 20, true)
RegisterToggle("uf.focus", "Focus", 30, true)
RegisterToggle("uf.boss", "Boss", 40, true)
RegisterToggle("uf.party", "Party", 50, true)
RegisterToggle("uf.raid", "Raid", 60, true)
RegisterToggle("uf.castbars", "Cast bars", 70, true)

TestMode:RegisterControl("uf.activity", {
  participant = PARTICIPANT_KEY,
  type = "choice",
  label = "Activity",
  order = 75,
  default = "MIXED",
  values = TEST_ACTIVITY_VALUES,
})

TestMode:RegisterControl("uf.partyMembers", {
  participant = PARTICIPANT_KEY,
  type = "range",
  label = "Party members",
  order = 80,
  min = 1,
  max = 5,
  step = 1,
  default = 4,
  Visible = function(_, context)
    return context:GetValue("uf.party") == true
  end,
})

TestMode:RegisterControl("uf.raidGroups", {
  participant = PARTICIPANT_KEY,
  type = "range",
  label = "Raid groups",
  order = 90,
  min = 1,
  max = 8,
  step = 1,
  default = 4,
  Visible = function(_, context)
    return context:GetValue("uf.raid") == true
  end,
})

TestMode:RegisterControl("uf.raidMembersPerGroup", {
  participant = PARTICIPANT_KEY,
  type = "range",
  label = "Members per group",
  order = 100,
  min = 1,
  max = 5,
  step = 1,
  default = 5,
  Visible = function(_, context)
    return context:GetValue("uf.raid") == true
  end,
})

local P = select(1, ns.Pleebug:DropIn(UnitFrameTest, { name = "UnitFrames.TestMode" }))
AnchorTestHealthSegment = P:Def("AnchorTestHealthSegment", AnchorTestHealthSegment)
ApplyTestScenario = P:Def("ApplyTestScenario", ApplyTestScenario)
ApplyActivityToFrames = P:Def("ApplyActivityToFrames", ApplyActivityToFrames)
UnitFrameTest.Refresh = P:Def("UnitFrameTest:Refresh", UnitFrameTest.Refresh)
UnitFrameTest.GetQuickSettingsFrame = P:Def("UnitFrameTest:GetQuickSettingsFrame", UnitFrameTest.GetQuickSettingsFrame)
UnitFrameTest.OpenQuickSettings = P:Def("UnitFrameTest:OpenQuickSettings", UnitFrameTest.OpenQuickSettings)
UnitFrameTest.Start = P:Def("UnitFrameTest:Start", UnitFrameTest.Start)
UnitFrameTest.Stop = P:Def("UnitFrameTest:Stop", UnitFrameTest.Stop)

UnitFrameTest.label = "Unit Frames"
UnitFrameTest.order = 10
UnitFrameTest.defaultEnabled = true
TestMode:RegisterParticipant(PARTICIPANT_KEY, UnitFrameTest)
