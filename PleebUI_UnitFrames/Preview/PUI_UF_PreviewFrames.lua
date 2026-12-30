local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local Shared = {}
ns.UFPreviewShared = Shared

local Preview = {}
ns.UFPreview = Preview

local P = select(1, ns.Pleebug:DropIn(Preview))

local _G = _G
local AuraUtil = _G.AuraUtil
local CreateFrame = _G.CreateFrame
local GetTime = _G.GetTime
local RAID_CLASS_COLORS = _G.RAID_CLASS_COLORS
local UnitClass = _G.UnitClass
local ipairs = _G.ipairs
local math_floor = _G.math.floor
local math_max = _G.math.max
local math_min = _G.math.min
local pairs = _G.pairs
local sort = _G.table.sort
local tonumber = _G.tonumber

local Theme = ns.Theme
local Presentation = ns.Presentation
local AuraButtons = ns.UFAuraButtons

local AURA_MANAGER_UNITS = {
  player = true,
  pet = true,
  target = true,
  focus = true,
  boss = true,
  party = true,
  raid = true,
}

local DISPEL_PREVIEW_INTERVAL = 2
local DISPEL_PREVIEW_TYPES = {
  "Magic",
  "Curse",
  "Disease",
  "Bleed",
  "Poison",
}

local NESTED_UNIT_FRAME_PREVIEW_UNITS = {
  pet = true,
  targettarget = true,
  focustarget = true,
}

local PREVIEW_DISPEL_COLORS = {
  MAGIC = { 0.20, 0.60, 1.00, 1 },
  CURSE = { 0.60, 0.00, 1.00, 1 },
  DISEASE = { 0.60, 0.40, 0.00, 1 },
  POISON = { 0.00, 0.60, 0.00, 1 },
}

local PREVIEW_BUFF_SPELL_IDS = {
  21562,
  139,
  774,
  1459,
  1126,
  6673,
}

local PREVIEW_DEFENSIVE_SPELL_IDS = {
  6940,
  102342,
  116849,
  33206,
  47788,
  1022,
}

local PREVIEW_DEBUFF_SAMPLES = {
  { spellID = 118, dispelColor = PREVIEW_DISPEL_COLORS.MAGIC },
  { spellID = 51514, dispelColor = PREVIEW_DISPEL_COLORS.CURSE },
  { spellID = 55078, dispelColor = PREVIEW_DISPEL_COLORS.DISEASE },
  { spellID = 2818, dispelColor = PREVIEW_DISPEL_COLORS.POISON },
  { spellID = 589 },
}

local UNIT_FRAME_PREVIEW_CLASS_TOKENS = {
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
local INLINE_PARTY_PREVIEW_DEFAULT_MEMBERS = 1
local INLINE_RAID_PREVIEW_DEFAULT_GROUPS = 1
local INLINE_RAID_PREVIEW_DEFAULT_MEMBERS_PER_GROUP = 1
local INLINE_DENSITY_CONTROL_WIDTH = 188
local INLINE_DENSITY_CONTROL_HEIGHT = 16
local INLINE_DENSITY_CONTROL_GAP = 6
local UNIT_FRAME_OVERVIEW_CARD_GAP = 8
local UNIT_FRAME_OVERVIEW_CARD_INSET = 8
local UNIT_FRAME_OVERVIEW_TITLE_HEIGHT = 24
local UNIT_FRAME_OVERVIEW_FRAME_GAP = 5
local UNIT_FRAME_OVERVIEW_FAMILIES = {
  {
    key = "player",
    label = "Player",
    columns = 1,
    rows = 1,
    names = { "Player" },
  },
  {
    key = "target",
    label = "Target",
    columns = 1,
    rows = 1,
    names = { "Target" },
  },
  {
    key = "focus",
    label = "Focus",
    columns = 1,
    rows = 1,
    names = { "Focus" },
  },
  {
    key = "party",
    label = "Party",
    columns = 1,
    rows = 2,
    names = { "Party 1", "Party 2" },
  },
  {
    key = "raid",
    label = "Raid",
    columns = 2,
    rows = 2,
    names = { "Raid 1", "Raid 2", "Raid 3", "Raid 4" },
  },
  {
    key = "boss",
    label = "Boss",
    columns = 1,
    rows = 2,
    names = { "Boss 1", "Boss 2" },
  },
}
local AURA_PREVIEW_SNAP_RADIUS_PX = 4
local AURA_PREVIEW_DURATION_BATCH = 60

local function CopyPreviewPath(path)
  local output = {}

  for index = 1, #path do
    output[index] = path[index]
  end

  return output
end

local CopyColor = ns.Util.CopyColor

local function ResolveAuraPreviewHealthColor(context, frameColors, themeColors)
  local useClassColor

  if context.grouped then
    useClassColor = context.frameDB.useClassColor ~= false
  elseif context.unitKey == "player" then
    useClassColor = context.frameDB.useClassColor ~= false
  else
    useClassColor = true
  end

  if useClassColor then
    local classToken = context.previewClassToken

    if not classToken then
      local _, playerClassToken = UnitClass("player")
      classToken = playerClassToken
    end

    local classColor = RAID_CLASS_COLORS[classToken]

    if classColor then
      return CopyColor(classColor)
    end
  end

  return CopyColor(frameColors.healthBar, themeColors.healthBar)
end

local function ResolveAuraPreviewNameColor(context, frameColors, themeColors)
  local colors = frameColors

  if not context.grouped then
    colors = ns.UnitFrames.db.profile.colors
  end

  if colors.useClassForNames == true then
    local classToken = context.previewClassToken

    if not classToken then
      local _, playerClassToken = UnitClass("player")
      classToken = playerClassToken
    end

    local classColor = RAID_CLASS_COLORS[classToken]

    if classColor then
      return CopyColor(classColor)
    end
  end

  return CopyColor(colors.nameText, themeColors.nameText)
end

local function CreatePreviewBorder(frame)
  if frame.__puiPreviewBorder then
    return
  end

  local top = frame:CreateTexture(nil, "OVERLAY", nil, 7)
  top:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
  top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)

  local bottom = frame:CreateTexture(nil, "OVERLAY", nil, 7)
  bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
  bottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)

  local left = frame:CreateTexture(nil, "OVERLAY", nil, 7)
  left:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
  left:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)

  local right = frame:CreateTexture(nil, "OVERLAY", nil, 7)
  right:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
  right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)

  frame.__puiPreviewBorder = {
    top,
    bottom,
    left,
    right,
  }
end

local function SetPreviewBorder(frame, color, thickness)
  local border = frame.__puiPreviewBorder
  thickness = math_max(0, ns.Pixel.Round(thickness * ns.Pixel.GetOnePixel()))

  border[1]:SetHeight(thickness)
  border[2]:SetHeight(thickness)
  border[3]:SetWidth(thickness)
  border[4]:SetWidth(thickness)

  for index = 1, 4 do
    border[index]:SetColorTexture(color[1], color[2], color[3], color[4])
    border[index]:SetShown(thickness > 0)
  end
end

local function EnsureDispelPreviewVisuals(frame)
  local visuals = frame.__puiDispelPreviewVisuals
  if visuals then
    return visuals
  end

  local fill = frame.Health:CreateTexture(nil, "OVERLAY", nil, 5)
  fill:SetBlendMode("BLEND")
  fill:Hide()

  local borderHost = CreateFrame("Frame", nil, frame)
  borderHost:EnableMouse(false)
  borderHost:SetFrameLevel(frame:GetFrameLevel() + 5)

  local border = {
    top = borderHost:CreateTexture(nil, "OVERLAY", nil, 5),
    bottom = borderHost:CreateTexture(nil, "OVERLAY", nil, 5),
    left = borderHost:CreateTexture(nil, "OVERLAY", nil, 5),
    right = borderHost:CreateTexture(nil, "OVERLAY", nil, 5),
  }

  local icon = frame:CreateTexture(nil, "OVERLAY", nil, 6)
  icon:Hide()

  visuals = {
    fill = fill,
    borderHost = borderHost,
    border = border,
    icon = icon,
  }
  frame.__puiDispelPreviewVisuals = visuals
  return visuals
end

local function HideDispelPreviewVisuals(frame)
  local visuals = frame.__puiDispelPreviewVisuals
  if not visuals then
    return
  end

  visuals.fill:Hide()
  visuals.borderHost:Hide()
  visuals.icon:Hide()
end

local function ConfigureDispelPreviewBorder(visuals, health, bottom, thickness, color)
  local border = visuals.border
  local edge = math_max(0, ns.Pixel.Round(thickness))

  border.top:ClearAllPoints()
  border.top:SetPoint("BOTTOMLEFT", health, "TOPLEFT", -edge, 0)
  border.top:SetPoint("BOTTOMRIGHT", health, "TOPRIGHT", edge, 0)
  border.top:SetHeight(edge)

  border.bottom:ClearAllPoints()
  border.bottom:SetPoint("TOPLEFT", bottom, "BOTTOMLEFT", -edge, 0)
  border.bottom:SetPoint("TOPRIGHT", bottom, "BOTTOMRIGHT", edge, 0)
  border.bottom:SetHeight(edge)

  border.left:ClearAllPoints()
  border.left:SetPoint("TOPRIGHT", health, "TOPLEFT", 0, edge)
  border.left:SetPoint("BOTTOMRIGHT", bottom, "BOTTOMLEFT", 0, -edge)
  border.left:SetWidth(edge)

  border.right:ClearAllPoints()
  border.right:SetPoint("TOPLEFT", health, "TOPRIGHT", 0, edge)
  border.right:SetPoint("BOTTOMLEFT", bottom, "BOTTOMRIGHT", 0, -edge)
  border.right:SetWidth(edge)

  for _, texture in pairs(border) do
    texture:SetColorTexture(color:GetRGBA())
  end

  visuals.borderHost:SetShown(edge > 0)
end

local function ApplyDispelPreviewVisuals(frame, context, dispelType)
  local profile = context.styleDB
  local highlight = profile.debuffHighlight
  local mode = profile.debuffHighlighting
  local visuals = EnsureDispelPreviewVisuals(frame)

  HideDispelPreviewVisuals(frame)

  local color = AuraUtil.GetAuraBorderColor(dispelType)
  local health = frame.Health
  local healthTexture = health:GetStatusBarTexture()
  local power = frame.Power
  local bottom = power:IsShown() and power or health

  visuals.borderHost:SetFrameStrata(frame:GetFrameStrata())
  visuals.borderHost:SetFrameLevel(frame:GetFrameLevel() + 5)

  if profile.hideHealth ~= true and (mode == "FILL" or mode == "BOTH") then
    visuals.fill:ClearAllPoints()
    visuals.fill:SetAllPoints(healthTexture)
    visuals.fill:SetTexture(healthTexture:GetTexture())
    visuals.fill:SetVertexColor(color:GetRGBA())
    visuals.fill:Show()
  end

  if mode == "GLOW" or mode == "BOTH" then
    ConfigureDispelPreviewBorder(visuals, health, bottom, highlight.borderSize, color)
  end

  if highlight.blizzardIndicator == true then
    local size = math_max(8, ns.Pixel.Round(highlight.blizzardIndicatorSize))
    local position = highlight.blizzardIndicatorPosition
    local xOffset = ns.Pixel.Round(highlight.blizzardIndicatorXOffset)
    local yOffset = ns.Pixel.Round(highlight.blizzardIndicatorYOffset)

    visuals.icon:ClearAllPoints()
    visuals.icon:SetPoint(position, frame, position, xOffset, yOffset)
    visuals.icon:SetSize(size, size)
    visuals.icon:SetAtlas(
      ns.UFAuraHighlight.GetPreviewDispelIconAtlas(dispelType),
      false
    )
    visuals.icon:Show()
  end
end

local function EnsureAuraPreviewSelection(frame)
  local selection = frame.__puiAuraPreviewSelection
  if selection then
    return selection
  end

  selection = CreateFrame("Frame", nil, frame)
  selection:SetAllPoints(frame)
  selection:SetFrameLevel(frame:GetFrameLevel() + 20)
  selection:EnableMouse(false)
  CreatePreviewBorder(selection)
  selection:Hide()

  frame.__puiAuraPreviewSelection = selection
  return selection
end

local function SetAuraPreviewSelected(frame, selected)
  local selection = EnsureAuraPreviewSelection(frame)

  if selected then
    local color = Theme.GetColors().accent
    SetPreviewBorder(selection, color, 2)
    selection:Show()
  else
    selection:Hide()
  end
end

local function ResetAuraPreviewIcon(icon)
  icon:Hide()
  icon:ClearAllPoints()
  icon:SetScript("OnClick", nil)
  icon:EnableMouse(false)
  icon:SetAlpha(1)
  icon.__puiAuraDisplayID = nil
  icon.__puiAuraPreviewDurationValue = nil
  icon.__puiAuraPreviewExpiration = nil
  icon.__puiAuraPreviewShowDurationText = nil
  icon.Icon:SetTexture(nil)
  icon.Cooldown:SetCooldown(0, 0)
  icon.Cooldown:Hide()
  icon.Duration:SetText("")
  icon.Count:SetText("")
  icon.__puiAuraPreviewOverflow:SetText("")
  icon.__puiAuraPreviewOverflow:Hide()

  local navigation = icon.__puiAuraPreviewElementNavigation
  if navigation then
    navigation.previewDisplay = nil

    for _, button in ipairs(navigation.buttons) do
      button:Hide()
    end
  end

  SetPreviewBorder(icon, { 1, 1, 1, 1 }, 0)
  SetAuraPreviewSelected(icon, false)
end

local function BeginAuraPreviewIconPool(box)
  box.__puiAuraPreviewIconPoolIndex = 0

  if box.__puiAuraPreviewDurationDriver then
    box.__puiAuraPreviewDurationDriver:Hide()
  end

  for _, icon in ipairs(box.__puiAuraPreviewIconPool or {}) do
    ResetAuraPreviewIcon(icon)
  end
end

local function AcquireAuraPreviewIcon(box, parent)
  local pool = box.__puiAuraPreviewIconPool
  if not pool then
    pool = {}
    box.__puiAuraPreviewIconPool = pool
  end

  local index = (box.__puiAuraPreviewIconPoolIndex or 0) + 1
  box.__puiAuraPreviewIconPoolIndex = index

  local icon = pool[index]
  if not icon then
    icon = CreateFrame("Button", nil, parent)
    icon:EnableMouse(false)

    local texture = icon:CreateTexture(nil, "ARTWORK")
    texture:SetAllPoints(icon)
    texture:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    local cooldown = CreateFrame("Cooldown", nil, icon, "CooldownFrameTemplate")
    cooldown:SetAllPoints(icon)
    cooldown:SetDrawEdge(false)
    cooldown:SetDrawBling(false)
    cooldown:SetHideCountdownNumbers(true)
    cooldown:SetReverse(true)
    cooldown:SetSwipeColor(0, 0, 0, 0.65)

    local textParent = CreateFrame("Frame", nil, icon)
    textParent:SetAllPoints(icon)
    textParent:SetFrameLevel(cooldown:GetFrameLevel() + 1)

    local duration = textParent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    local applications = textParent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    local overflow = icon:CreateFontString(nil, "OVERLAY", "GameFontNormal")

    icon.Icon = texture
    icon.Cooldown = cooldown
    icon.Duration = duration
    icon.Count = applications
    icon.__puiAuraPreviewOverflow = overflow

    CreatePreviewBorder(icon)
    pool[index] = icon
  end

  icon:SetParent(parent)
  icon:SetFrameLevel(parent:GetFrameLevel() + 20)
  icon:Show()
  return icon
end

local function UpdateAuraPreviewDurations(box, elapsed)
  local driver = box.__puiAuraPreviewDurationDriver

  if driver.cursor == 0 then
    driver.elapsed = driver.elapsed + elapsed

    if driver.elapsed < 0.2 then
      return
    end

    driver.elapsed = 0
  end

  if not box:IsVisible() then
    driver:Hide()
    return
  end

  local now = GetTime()
  local iconCount = box.__puiAuraPreviewIconPoolIndex
  local lastIndex = math_min(iconCount, driver.cursor + AURA_PREVIEW_DURATION_BATCH)

  for index = driver.cursor + 1, lastIndex do
    local icon = box.__puiAuraPreviewIconPool[index]
    local duration = icon.__puiAuraPreviewDurationValue

    if duration then
      local remaining = icon.__puiAuraPreviewExpiration - now

      if remaining <= 0 then
        remaining = duration
        icon.__puiAuraPreviewExpiration = now + duration
        icon.Cooldown:SetCooldown(now, duration)
      end

      if icon.DurationBar then
        icon.DurationBar:SetValue(remaining / duration)
      end

      if icon.__puiAuraPreviewShowDurationText ~= false then
        icon.Duration:SetText(AuraButtons.DurationFormatter:FormatNumber(remaining))
      end
    end
  end

  driver.cursor = lastIndex < iconCount and lastIndex or 0
end

local function EnableAuraPreviewDurationUpdates(box)
  local driver = box.__puiAuraPreviewDurationDriver

  if not driver then
    driver = CreateFrame("Frame", nil, box)
    driver.elapsed = 0
    driver:SetScript("OnUpdate", function(_, elapsed)
      UpdateAuraPreviewDurations(box, elapsed)
    end)
    box.__puiAuraPreviewDurationDriver = driver
  end

  driver.elapsed = 0
  driver.cursor = 0
  driver:Show()
end

local function IsUnitFrameOverviewPath(path)
  return path[1] == "unitframes" and path[2] == "general"
end

local function GetAuraManagerUnitKey(path)
  local nestedUnitKey = path[3]
  if NESTED_UNIT_FRAME_PREVIEW_UNITS[nestedUnitKey] then
    return nestedUnitKey
  end

  local unitKey = path[2]
  return AURA_MANAGER_UNITS[unitKey] and unitKey or "player"
end

function Preview.IsUnitFramesOptionsPath(path)
  return path ~= nil and path[1] == "unitframes"
end

local function IsDispelPreviewOptionsPath(path)
  return path ~= nil
    and path[1] == "unitframes"
    and (path[2] == "party" or path[2] == "raid")
    and path[3] == "dispels"
end

local function GetAuraManagerPathSelection(path)
  local categoryIndex = path[2] == "player"
    and path[3] == "pet"
    and 6
    or 5
  local categoryKey = path[categoryIndex]
  local selectedID = categoryKey
    and tonumber(categoryKey:match("^display_(%d+)$")) or nil
  local auraType
  local builtInIDs = ns.UFAuraFilters.BUILT_IN_DISPLAY_IDS

  if categoryKey == "buffs" then
    auraType = "HELPFUL"
    selectedID = builtInIDs.DEFAULT_BUFF
  elseif categoryKey == "defensives" then
    auraType = "HELPFUL"
    selectedID = builtInIDs.DEFENSIVES_EXTERNALS
  elseif categoryKey == "important" then
    auraType = "HELPFUL"
    selectedID = builtInIDs.IMPORTANT_BUFFS
  elseif categoryKey == "debuffs" then
    auraType = "HARMFUL"
    selectedID = builtInIDs.DEFAULT_DEBUFF
  end

  return selectedID, auraType
end

local function GetAuraManagerPreviewContext(path)
  local unitKey = GetAuraManagerUnitKey(path)
  local grouped = unitKey == "party" or unitKey == "raid"
  local dispelPreview = IsDispelPreviewOptionsPath(path)
  local partyPetPreview = grouped
    and unitKey == "party"
    and path[3] == "partypets"
  local frameDB
  local styleDB
  local forceNoPower
  local auraDB
  local selectionDB

  if grouped then
    local module = ns.Modules[unitKey == "raid" and "RaidFrames" or "PartyFrames"]
    local profile = module.db.profile

    selectionDB = profile.auras
    frameDB, styleDB, forceNoPower = module:GetTestFrameConfig(partyPetPreview)

    if partyPetPreview then
      auraDB = ns.UFAuraFilters.BuildGroupedAuraDB("party", profile, "partypet1")
    else
      auraDB = ns.UFAuraFilters.BuildGroupedAuraDB(
        unitKey,
        profile,
        unitKey == "raid" and "raid1" or "party1"
      )
    end
  else
    frameDB, styleDB, forceNoPower = ns.UnitFrames:GetTestFrameConfig(unitKey)
    auraDB = frameDB.auras
    selectionDB = auraDB
  end

  local displays = dispelPreview and {} or ns.UFAuraFilters.NormalizeDisplays(auraDB)
  local selectedID

  if not dispelPreview then
    local selectedAuraType
    selectedID, selectedAuraType = GetAuraManagerPathSelection(path)

    if not (selectedID and displays[selectedID]) then
      selectedID = nil

      if not selectedAuraType and path[#path] ~= "add" then
        selectedID = selectionDB.selectedCustomDisplayID
      end
    end
  end

  return {
    unitKey = unitKey,
    grouped = grouped,
    dispelPreview = dispelPreview,
    frameDB = frameDB,
    styleDB = styleDB,
    forceNoPower = forceNoPower == true,
    auraDB = auraDB,
    selectionDB = selectionDB,
    displays = displays,
    selectedID = selectedID,
    previewZoom = math_min(2, math_max(0.25, selectionDB.auraPreviewZoom or 1)),
    previewHintSeen = selectionDB.auraPreviewHintSeen == true,
    previewName = partyPetPreview and "Party pet" or nil,
    optionsPath = CopyPreviewPath(path),
    partyPetPreview = partyPetPreview == true,
    nestedPreview = NESTED_UNIT_FRAME_PREVIEW_UNITS[path[3]] == true,
    managerPath = unitKey == "pet" and {
      "unitframes",
      "player",
      "pet",
      "auras",
      "customDisplays",
    } or {
      "unitframes",
      unitKey,
      "auras",
      "customDisplays",
    },
  }
end

local function GetPreviewAuraSample(display, index)
  if display.builtInKey == "CROWD_CONTROL" then
    return {
      spellID = 118,
      dispelColor = PREVIEW_DISPEL_COLORS.MAGIC,
      duration = 8,
      applications = 0,
    }
  end

  local spellIDs = {}

  for spellID in pairs(display.includeSpellIDs) do
    spellIDs[#spellIDs + 1] = spellID
  end

  if #spellIDs > 0 then
    sort(spellIDs)

    return {
      spellID = spellIDs[((index - 1) % #spellIDs) + 1],
      dispelColor = display.auraType == "HARMFUL"
        and PREVIEW_DEBUFF_SAMPLES[((index - 1) % #PREVIEW_DEBUFF_SAMPLES) + 1].dispelColor
        or nil,
    }
  end

  if display.specialType == "DEFENSIVES_EXTERNALS" then
    return {
      spellID = PREVIEW_DEFENSIVE_SPELL_IDS[((index - 1) % #PREVIEW_DEFENSIVE_SPELL_IDS) + 1],
    }
  end

  if display.auraType == "HARMFUL" then
    return PREVIEW_DEBUFF_SAMPLES[((index - 1) % #PREVIEW_DEBUFF_SAMPLES) + 1]
  end

  return {
    spellID = PREVIEW_BUFF_SPELL_IDS[((index - 1) % #PREVIEW_BUFF_SPELL_IDS) + 1],
  }
end

local function BeginAuraPreviewFramePool(box)
  box.__puiAuraPreviewFramePoolIndex = 0

  for _, frame in ipairs(box.__puiAuraPreviewFramePool or {}) do
    HideDispelPreviewVisuals(frame)
    frame:Hide()
  end
end

local function BuildUnitFramePreviewOptionsPath(context, leafKey)
  local path

  if context.partyPetPreview then
    path = {
      "unitframes",
      "party",
      "partypets",
    }
  elseif context.nestedPreview then
    path = {
      "unitframes",
      context.optionsPath[2],
      context.optionsPath[3],
    }

    if leafKey then
      path[#path + 1] = leafKey
    end
  else
    path = {
      "unitframes",
      context.unitKey,
    }

    if leafKey then
      path[#path + 1] = leafKey
    end
  end

  return path
end

local function NavigateUnitFramePreviewElement(
  context,
  leafKey,
  sectionKey,
  optionKey
)
  ns.PreviewBox.NavigateToOption(
    context.addon,
    BuildUnitFramePreviewOptionsPath(context, leafKey),
    sectionKey,
    optionKey
  )
end

local function CreateUnitFramePreviewTextInteraction(
  frame,
  fontString,
  frameLevel
)
  local interaction = ns.PreviewBox.CreateInteraction(frame, frame, {
    frameLevel = frameLevel,
  })

  interaction:ClearAllPoints()
  interaction:SetPoint("TOPLEFT", fontString, "TOPLEFT", -3, 3)
  interaction:SetPoint("BOTTOMRIGHT", fontString, "BOTTOMRIGHT", 3, -3)
  interaction:Hide()

  return interaction
end

local function CreateUnitFramePreviewInteractions(frame)
  local health = frame.__puiAuraPreviewHealth
  local power = frame.__puiAuraPreviewPower
  local name = frame.__puiAuraPreviewName
  local healthText = frame.__puiAuraPreviewHealthText
  local powerText = frame.__puiAuraPreviewPowerText
  local roleIndicator = frame.__puiAuraPreviewRoleIndicator
  local statusIndicator = frame.__puiAuraPreviewStatusIndicator
  local baseLevel = frame:GetFrameLevel()

  local interactions = {
    health = ns.PreviewBox.CreateInteraction(frame, health, {
      frameLevel = baseLevel + 40,
    }),
    power = ns.PreviewBox.CreateInteraction(frame, power, {
      frameLevel = baseLevel + 41,
    }),
    name = CreateUnitFramePreviewTextInteraction(
      frame,
      name,
      baseLevel + 50
    ),
    healthText = CreateUnitFramePreviewTextInteraction(
      frame,
      healthText,
      baseLevel + 51
    ),
    powerText = CreateUnitFramePreviewTextInteraction(
      frame,
      powerText,
      baseLevel + 52
    ),
    roleIndicator = ns.PreviewBox.CreateInteraction(
      frame,
      roleIndicator,
      {
        frameLevel = baseLevel + 60,
      }
    ),
    statusIndicator = ns.PreviewBox.CreateInteraction(
      frame,
      statusIndicator,
      {
        frameLevel = baseLevel + 61,
      }
    ),
  }

  interactions.roleIndicator:Hide()
  interactions.statusIndicator:Hide()

  return interactions
end

local function ClearUnitFramePreviewInteractionAnchors(frame)
  local interactions = frame.__puiAuraPreviewInteractions
  if not interactions then
    return
  end

  for _, interaction in pairs(interactions) do
    interaction:Hide()
    interaction:ClearAllPoints()
  end
end

local function LayoutUnitFramePreviewInteractions(frame)
  local interactions = frame.__puiAuraPreviewInteractions
  if not interactions then
    interactions = CreateUnitFramePreviewInteractions(frame)
    frame.__puiAuraPreviewInteractions = interactions
  end

  interactions.health:ClearAllPoints()
  interactions.health:SetAllPoints(frame.__puiAuraPreviewHealth)

  interactions.power:ClearAllPoints()
  interactions.power:SetAllPoints(frame.__puiAuraPreviewPower)

  interactions.name:ClearAllPoints()
  interactions.name:SetPoint("TOPLEFT", frame.__puiAuraPreviewName, "TOPLEFT", -3, 3)
  interactions.name:SetPoint("BOTTOMRIGHT", frame.__puiAuraPreviewName, "BOTTOMRIGHT", 3, -3)

  interactions.healthText:ClearAllPoints()
  interactions.healthText:SetPoint("TOPLEFT", frame.__puiAuraPreviewHealthText, "TOPLEFT", -3, 3)
  interactions.healthText:SetPoint("BOTTOMRIGHT", frame.__puiAuraPreviewHealthText, "BOTTOMRIGHT", 3, -3)

  interactions.powerText:ClearAllPoints()
  interactions.powerText:SetPoint("TOPLEFT", frame.__puiAuraPreviewPowerText, "TOPLEFT", -3, 3)
  interactions.powerText:SetPoint("BOTTOMRIGHT", frame.__puiAuraPreviewPowerText, "BOTTOMRIGHT", 3, -3)

  interactions.roleIndicator:ClearAllPoints()
  interactions.roleIndicator:SetAllPoints(frame.__puiAuraPreviewRoleIndicator)

  interactions.statusIndicator:ClearAllPoints()
  interactions.statusIndicator:SetAllPoints(frame.__puiAuraPreviewStatusIndicator)

  local baseLevel = frame:GetFrameLevel()
  interactions.health:SetFrameLevel(baseLevel + 40)
  interactions.power:SetFrameLevel(baseLevel + 41)
  interactions.name:SetFrameLevel(baseLevel + 50)
  interactions.healthText:SetFrameLevel(baseLevel + 51)
  interactions.powerText:SetFrameLevel(baseLevel + 52)
  interactions.roleIndicator:SetFrameLevel(baseLevel + 60)
  interactions.statusIndicator:SetFrameLevel(baseLevel + 61)
end

local function SetUnitFramePreviewInteraction(
  interaction,
  shown,
  title,
  description,
  onDragStart,
  onClick
)
  interaction:SetPreviewInteractionOptions({
    title = title,
    description = description,
    draggable = onDragStart ~= nil,
    onDragStart = onDragStart,
    onClick = onClick,
  })
  interaction:SetShown(shown == true)
end

local function ConfigureUnitFramePreviewInteractions(context)
  local frame = context.frame
  local interactions = frame.__puiAuraPreviewInteractions
  local textNavigation = not context.partyPetPreview
  local onDragStart

  if not context.compactOverview then
    onDragStart = function()
      Shared.StartPreviewPan(context.box)
    end
  end

  local healthLeaf = "layout"
  local powerLeaf = "layout"
  local healthTextureSection = "health"
  local powerTextureSection = "power"
  local healthTextureOption = "texture"
  local powerTextureOption = "texture"

  if context.partyPetPreview then
    healthLeaf = nil
    powerLeaf = nil
    healthTextureSection = "size"
    powerTextureSection = "size"
    healthTextureOption = "height"
    powerTextureOption = "height"
  end

  SetUnitFramePreviewInteraction(
    interactions.health,
    context.health:IsShown(),
    "Health bar",
    "Click to configure this unit frame's Health settings.",
    onDragStart,
    function()
      NavigateUnitFramePreviewElement(
        context,
        healthLeaf,
        healthTextureSection,
        healthTextureOption
      )
    end
  )

  SetUnitFramePreviewInteraction(
    interactions.power,
    context.power:IsShown(),
    "Power bar",
    "Click to configure this unit frame's Power settings.",
    onDragStart,
    function()
      NavigateUnitFramePreviewElement(
        context,
        powerLeaf,
        powerTextureSection,
        powerTextureOption
      )
    end
  )

  SetUnitFramePreviewInteraction(
    interactions.name,
    textNavigation and frame.__puiAuraPreviewName:IsShown(),
    "Name text",
    "Click to configure Name settings.",
    onDragStart,
    function()
      NavigateUnitFramePreviewElement(
        context,
        "text",
        "name",
        "fontSize"
      )
    end
  )

  SetUnitFramePreviewInteraction(
    interactions.healthText,
    textNavigation and frame.__puiAuraPreviewHealthText:IsShown(),
    "Health text",
    "Click to configure Health Text settings.",
    onDragStart,
    function()
      NavigateUnitFramePreviewElement(
        context,
        "text",
        "health",
        "mode"
      )
    end
  )

  SetUnitFramePreviewInteraction(
    interactions.powerText,
    textNavigation and frame.__puiAuraPreviewPowerText:IsShown(),
    "Power text",
    "Click to configure Power Text settings.",
    onDragStart,
    function()
      NavigateUnitFramePreviewElement(
        context,
        "text",
        "power",
        "mode"
      )
    end
  )

  local indicatorLeaf = "indicators"

  SetUnitFramePreviewInteraction(
    interactions.roleIndicator,
    frame.__puiAuraPreviewRoleIndicator:IsShown(),
    "Group role indicator",
    "Click to configure the matching role-indicator settings.",
    onDragStart,
    function()
      NavigateUnitFramePreviewElement(
        context,
        indicatorLeaf,
        "roleIcon",
        "roleIconSize"
      )
    end
  )

  SetUnitFramePreviewInteraction(
    interactions.statusIndicator,
    frame.__puiAuraPreviewStatusIndicator:IsShown(),
    "Status indicators",
    "Click to configure ready check, summon, combat, resurrection, and phase indicators.",
    onDragStart,
    function()
      NavigateUnitFramePreviewElement(
        context,
        indicatorLeaf,
        "remainingIndicators",
        "statusIconSize"
      )
    end
  )
end

local function AcquireAuraPreviewFrame(box, canvas)
  local pool = box.__puiAuraPreviewFramePool
  if not pool then
    pool = {}
    box.__puiAuraPreviewFramePool = pool
  end

  local index = (box.__puiAuraPreviewFramePoolIndex or 0) + 1
  box.__puiAuraPreviewFramePoolIndex = index

  local frame = pool[index]
  if not frame then
    frame = Presentation.Create("UnitFrame", canvas, {
      unit = "player",
    })

    local roleIndicator = CreateFrame("Frame", nil, frame)
    local roleBackground = roleIndicator:CreateTexture(nil, "ARTWORK")
    roleBackground:SetAllPoints(roleIndicator)
    roleBackground:SetColorTexture(0.18, 0.56, 1, 0.95)
    local roleText = roleIndicator:CreateFontString(nil, "OVERLAY")
    roleText:SetPoint("CENTER")
    Theme.ApplyFont(roleText, "tiny", 9, "OUTLINE")
    roleText:SetText("R")
    roleIndicator:Hide()

    local statusIndicator = CreateFrame("Frame", nil, frame)
    local statusBackground = statusIndicator:CreateTexture(nil, "ARTWORK")
    statusBackground:SetAllPoints(statusIndicator)
    statusBackground:SetColorTexture(0.20, 0.85, 0.35, 0.95)
    local statusText = statusIndicator:CreateFontString(nil, "OVERLAY")
    statusText:SetPoint("CENTER")
    Theme.ApplyFont(statusText, "tiny", 9, "OUTLINE")
    statusText:SetText("!")
    statusIndicator:Hide()

    frame.__puiAuraPreviewRoleIndicator = roleIndicator
    frame.__puiAuraPreviewRoleText = roleText
    frame.__puiAuraPreviewStatusIndicator = statusIndicator
    frame.__puiAuraPreviewStatusText = statusText
    pool[index] = frame
  end

  frame:SetParent(canvas)
  frame:SetFrameLevel(canvas:GetFrameLevel() + 10)
  frame.__puiAuraPreviewRoleIndicator:SetFrameLevel(frame:GetFrameLevel() + 20)
  frame.__puiAuraPreviewStatusIndicator:SetFrameLevel(frame:GetFrameLevel() + 21)
  frame:Show()
  return frame
end

local function GetPreviewScale(zoom)
  return zoom / Theme.GetOptionsUIScale()
end

local function BuildAuraPreviewFrame(box, canvas, context)
  local frameDB = context.frameDB
  local resolvedWidth, resolvedHeight = ns.UFStyle.ResolveFrameSize(frameDB)
  local rawWidth = math_max(40, resolvedWidth)
  local rawHeight = math_max(12, resolvedHeight)
  local scale = GetPreviewScale(context.previewZoom)
  local forceNoPower = context.forceNoPower == true
  local themeColors = ns.UFStyle.GetUFThemeColors()
  local frameColors = frameDB.colors or themeColors
  local healthColor = ResolveAuraPreviewHealthColor(context, frameColors, themeColors)
  local nameColor = ResolveAuraPreviewNameColor(context, frameColors, themeColors)
  local missingColor = CopyColor(frameColors.healthMissing, themeColors.healthMissing)
  local borderColor = CopyColor(frameColors.borderColor or frameColors.border, themeColors.border)
  local powerColor = CopyColor(Theme.GetColors().accent)
  local layout = ns.UFStyle.CalculateFrameLayout(frameDB, context.styleDB, {
    forceNoPower = forceNoPower,
  })
  local presentationColors = {
    bg = frameColors.bg or themeColors.bg,
    border = borderColor,
    healthBar = frameColors.healthBar or themeColors.healthBar,
    healthMissing = missingColor,
    powerMissing = frameColors.powerMissing or themeColors.powerMissing,
    nameText = nameColor,
    healthText = frameColors.healthText or themeColors.healthText,
    powerText = frameColors.powerText or themeColors.powerText,
  }
  local useClassColor

  if context.grouped or context.unitKey == "player" then
    useClassColor = frameDB.useClassColor ~= false
  end

  local frame = AcquireAuraPreviewFrame(box, canvas)
  ClearUnitFramePreviewInteractionAnchors(frame)
  frame:SetScale(scale)
  frame:SetParent(canvas)
  frame:ClearAllPoints()

  if context.previewX and context.previewY then
    frame:SetPoint(
      "TOPLEFT",
      canvas,
      "TOPLEFT",
      ns.Pixel.Round(context.previewX / scale),
      ns.Pixel.Round(context.previewY / scale)
    )
  else
    frame:SetPoint("CENTER", canvas, "CENTER", 0, 0)
  end

  Presentation.Apply("UnitFrame", frame, {
    unit = context.unitKey,
    config = frameDB,
    layout = layout,
    colors = presentationColors,
    textColors = presentationColors,
    fontRevision = ns.UnitFrames._fontRev,
    useClassColor = useClassColor,
    forceShown = context.forceShown == true,
    options = {
      forceNoPower = forceNoPower,
      groupKind = context.grouped and context.unitKey or nil,
      useConfigText = context.grouped == true,
    },
  }, {
    health = context.previewHealth or 73,
    healthMax = 100,
    power = context.previewPower or 62,
    powerMin = 0,
    powerMax = 100,
    name = context.previewName
      or (context.grouped and (context.unitKey == "raid" and "Raid member" or "Party member") or "Preview unit"),
    surname = ns.Client.IsForever and context.grouped and not context.partyPetPreview and "Stormwind" or nil,
    healthText = (context.previewHealth or 73) .. "%",
    powerText = (context.previewPower or 62) .. "%",
    healthColor = healthColor,
    powerColor = powerColor,
    healthMissingColor = missingColor,
  })

  frame.__puiAuraPreviewBackground = frame.__pui_bg

  local health = frame.Health
  local power = frame.Power
  local roleIndicator = frame.__puiAuraPreviewRoleIndicator
  local statusIndicator = frame.__puiAuraPreviewStatusIndicator

  local showGroupedIndicators = context.grouped
    and not context.partyPetPreview
    and not context.compactOverview
    and not context.dispelPreview

  if showGroupedIndicators and frameDB.showRoleIcon ~= false then
    local roleSize = math_max(
      ns.Pixel.Round(8),
      ns.Pixel.Round(frameDB.roleIconSize)
    )
    local rolePoint = frameDB.roleIconPosition

    roleIndicator:ClearAllPoints()
    roleIndicator:SetPoint(
      rolePoint,
      frame,
      rolePoint,
      ns.Pixel.Round(frameDB.roleIconXOffset),
      ns.Pixel.Round(frameDB.roleIconYOffset)
    )
    roleIndicator:SetSize(roleSize, roleSize)
    Theme.ApplyFont(
      frame.__puiAuraPreviewRoleText,
      "tiny",
      math_max(7, roleSize * 0.55),
      "OUTLINE"
    )
    roleIndicator:Show()
  else
    roleIndicator:Hide()
  end

  local showStatusIndicator = showGroupedIndicators
    and (
      frameDB.showReadyCheck ~= false
      or frameDB.showSummon ~= false
      or frameDB.showInCombat ~= false
      or frameDB.showCombatRes ~= false
      or frameDB.showPhase ~= false
    )

  if showStatusIndicator then
    local statusSize = math_max(
      ns.Pixel.Round(8),
      ns.Pixel.Round(frameDB.statusIconSize)
    )

    statusIndicator:ClearAllPoints()
    statusIndicator:SetPoint(
      "TOPRIGHT",
      frame,
      "TOPRIGHT",
      -ns.Pixel.Round(2),
      -ns.Pixel.Round(2)
    )
    statusIndicator:SetSize(statusSize, statusSize)
    Theme.ApplyFont(
      frame.__puiAuraPreviewStatusText,
      "tiny",
      math_max(7, statusSize * 0.55),
      "OUTLINE"
    )
    statusIndicator:Show()
  else
    statusIndicator:Hide()
  end

  if ns.Client.IsForever and ns.UFTargetComboPoints.supported then
    ns.UFTargetComboPoints.Preview(frame, context.unitKey == "target" and frameDB.showComboPoints == true)
  end

  context.frame = frame
  context.health = health
  context.power = power
  context.rawWidth = rawWidth
  context.rawHeight = rawHeight
  context.scale = scale
  context.healthRawHeight = layout.healthHeight

  if not context.installer then
    LayoutUnitFramePreviewInteractions(frame)
    ConfigureUnitFramePreviewInteractions(context)
  end
  return frame
end

local function BeginUnitFrameOverviewCardPool(box)
  for _, card in ipairs(box.__puiUnitFrameOverviewCardPool or {}) do
    card:Hide()
    card:ClearAllPoints()
    card.__puiUnitFrameOverviewAddon = nil
    card.__puiUnitFrameOverviewFamily = nil
  end
end

local function AcquireUnitFrameOverviewCard(box, canvas)
  local pool = box.__puiUnitFrameOverviewCardPool
  if not pool then
    pool = {}
    box.__puiUnitFrameOverviewCardPool = pool
  end

  local index = (box.__puiUnitFrameOverviewCardPoolIndex or 0) + 1
  box.__puiUnitFrameOverviewCardPoolIndex = index

  local card = pool[index]
  if not card then
    card = CreateFrame("Button", nil, canvas, "BackdropTemplate")
    card:SetFrameLevel(canvas:GetFrameLevel() + 2)
    card:EnableMouse(true)

    local colors = Theme.GetColors()
    Theme.SetSquareBackdrop(card, {
      bg = colors.background,
      border = colors.border,
    }, Theme.GetEdgeSize())

    local hover = card:CreateTexture(nil, "BORDER")
    hover:SetAllPoints(card)
    hover:SetTexture("Interface\\Buttons\\WHITE8x8")
    hover:SetVertexColor(
      colors.accent[1],
      colors.accent[2],
      colors.accent[3],
      0.10
    )
    hover:Hide()
    card.__puiUnitFrameOverviewHover = hover

    local title = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -6)
    title:SetPoint("TOPRIGHT", card, "TOPRIGHT", -8, -6)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    Theme.ApplyFont(title, "header", 11)
    card.__puiUnitFrameOverviewTitle = title

    card:SetScript("OnEnter", function(self)
      self.__puiUnitFrameOverviewHover:Show()
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(self.__puiUnitFrameOverviewTitle:GetText(), 1, 1, 1)
      GameTooltip:AddLine("Open this unit-frame family.", 0.82, 0.82, 0.82, true)
      GameTooltip:Show()
    end)
    card:SetScript("OnLeave", function(self)
      self.__puiUnitFrameOverviewHover:Hide()
      GameTooltip:Hide()
    end)
    card:SetScript("OnClick", function(self)
      local addon = self.__puiUnitFrameOverviewAddon
      local family = self.__puiUnitFrameOverviewFamily

      if addon and family then
        ns.PreviewBox.NavigateToOption(addon, {
          "unitframes",
          family,
        })
      end
    end)

    pool[index] = card
  end

  local colors = Theme.GetColors()
  Theme.SetSquareBackdrop(card, {
    bg = colors.background,
    border = colors.border,
  }, Theme.GetEdgeSize())
  card.__puiUnitFrameOverviewHover:SetVertexColor(
    colors.accent[1],
    colors.accent[2],
    colors.accent[3],
    0.10
  )
  card.__puiUnitFrameOverviewTitle:SetTextColor(
    colors.text[1],
    colors.text[2],
    colors.text[3],
    colors.text[4] or 1
  )
  card:SetParent(canvas)
  card:SetFrameLevel(canvas:GetFrameLevel() + 2)
  card.__puiUnitFrameOverviewHover:Hide()
  card:Show()
  return card
end

local function HideAuraManagerPreviewControls(box)
  box.__puiAuraCreateToolbar:Hide()

  box.__puiAuraSelectionLabel:Hide()
  box.__puiAuraVisibilityButton:Hide()
  box.__puiAuraInteractionHint:Hide()
  box.__puiAuraPreviewZoomControl:Hide()
  Shared.DisablePreviewPan(box)

  for _, control in pairs(box.__puiInlineDensityControls) do
    control:Hide()
  end
end

local function RenderUnitFrameOverviewGallery(box, addon)
  local canvas = box:GetCanvas()
  local canvasWidth = math_floor(canvas:GetWidth() + 0.5)
  local canvasHeight = math_floor(canvas:GetHeight() + 0.5)

  if canvasWidth < 1 then
    canvasWidth = 300
  end

  if canvasHeight < 1 then
    canvasHeight = 180
  end

  local horizontalGaps = UNIT_FRAME_OVERVIEW_CARD_GAP * 2
  local verticalGaps = UNIT_FRAME_OVERVIEW_CARD_GAP
  local usableWidth = canvasWidth - UNIT_FRAME_OVERVIEW_CARD_INSET * 2 - horizontalGaps
  local usableHeight = canvasHeight - UNIT_FRAME_OVERVIEW_CARD_INSET * 2 - verticalGaps
  local cardWidth = math_max(84, math_floor(usableWidth / 3))
  local cardHeight = math_max(70, math_floor(usableHeight / 2))

  box.__puiUnitFrameOverviewCardPoolIndex = 0

  for familyIndex, definition in ipairs(UNIT_FRAME_OVERVIEW_FAMILIES) do
    local column = (familyIndex - 1) % 3
    local row = math_floor((familyIndex - 1) / 3)
    local cardX = UNIT_FRAME_OVERVIEW_CARD_INSET
      + column * (cardWidth + UNIT_FRAME_OVERVIEW_CARD_GAP)
    local cardY = -(UNIT_FRAME_OVERVIEW_CARD_INSET
      + row * (cardHeight + UNIT_FRAME_OVERVIEW_CARD_GAP))
    local card = AcquireUnitFrameOverviewCard(box, canvas)

    card:ClearAllPoints()
    card:SetPoint("TOPLEFT", canvas, "TOPLEFT", cardX, cardY)
    card:SetSize(cardWidth, cardHeight)
    card.__puiUnitFrameOverviewTitle:SetText(definition.label)
    card.__puiUnitFrameOverviewAddon = addon
    card.__puiUnitFrameOverviewFamily = definition.key

    local baseContext = GetAuraManagerPreviewContext({
      "unitframes",
      definition.key,
    })
    local resolvedWidth, resolvedHeight = ns.UFStyle.ResolveFrameSize(baseContext.frameDB)
    local rawWidth = math_max(40, resolvedWidth)
    local rawHeight = math_max(12, resolvedHeight)
    local clusterRawWidth = rawWidth * definition.columns
      + UNIT_FRAME_OVERVIEW_FRAME_GAP * (definition.columns - 1)
    local clusterRawHeight = rawHeight * definition.rows
      + UNIT_FRAME_OVERVIEW_FRAME_GAP * (definition.rows - 1)
    local frameAreaWidth = math_max(1, cardWidth - 16)
    local frameAreaHeight = math_max(1, cardHeight - UNIT_FRAME_OVERVIEW_TITLE_HEIGHT - 8)
    local baseScale = GetPreviewScale(1)
    local zoom = math_min(
      1,
      frameAreaWidth / (clusterRawWidth * baseScale),
      frameAreaHeight / (clusterRawHeight * baseScale)
    )
    local renderedScale = GetPreviewScale(zoom)
    local clusterWidth = clusterRawWidth * renderedScale
    local clusterHeight = clusterRawHeight * renderedScale
    local clusterX = (cardWidth - clusterWidth) * 0.5
    local clusterY = -UNIT_FRAME_OVERVIEW_TITLE_HEIGHT
      - (frameAreaHeight - clusterHeight) * 0.5

    for frameIndex = 1, #definition.names do
      local frameColumn = (frameIndex - 1) % definition.columns
      local frameRow = math_floor((frameIndex - 1) / definition.columns)
      local context = GetAuraManagerPreviewContext({
        "unitframes",
        definition.key,
      })

      context.box = box
      context.addon = addon
      context.supportsAuraManager = false
      context.allowDrag = false
      context.compactOverview = true
      context.forceShown = true
      context.previewZoom = zoom
      context.previewX = clusterX
        + frameColumn * (rawWidth + UNIT_FRAME_OVERVIEW_FRAME_GAP) * renderedScale
      context.previewY = clusterY
        - frameRow * (rawHeight + UNIT_FRAME_OVERVIEW_FRAME_GAP) * renderedScale
      context.previewName = definition.names[frameIndex]
      context.previewHealth = 42 + ((familyIndex * 11 + frameIndex * 9) % 51)
      context.previewPower = 24 + ((familyIndex * 13 + frameIndex * 7) % 65)
      context.previewClassToken = UNIT_FRAME_PREVIEW_CLASS_TOKENS[
        ((familyIndex + frameIndex - 2) % #UNIT_FRAME_PREVIEW_CLASS_TOKENS) + 1
      ]

      BuildAuraPreviewFrame(box, card, context)
    end
  end
end

CopyPreviewPath = P:Def("CopyPreviewPath", CopyPreviewPath)
ResolveAuraPreviewHealthColor = P:Def("ResolveAuraPreviewHealthColor", ResolveAuraPreviewHealthColor)
ResolveAuraPreviewNameColor = P:Def("ResolveAuraPreviewNameColor", ResolveAuraPreviewNameColor)
CreatePreviewBorder = P:Def("CreatePreviewBorder", CreatePreviewBorder)
SetPreviewBorder = P:Def("SetPreviewBorder", SetPreviewBorder)
EnsureAuraPreviewSelection = P:Def("EnsureAuraPreviewSelection", EnsureAuraPreviewSelection)
SetAuraPreviewSelected = P:Def("SetAuraPreviewSelected", SetAuraPreviewSelected)
ResetAuraPreviewIcon = P:Def("ResetAuraPreviewIcon", ResetAuraPreviewIcon)
BeginAuraPreviewIconPool = P:Def("BeginAuraPreviewIconPool", BeginAuraPreviewIconPool)
AcquireAuraPreviewIcon = P:Def("AcquireAuraPreviewIcon", AcquireAuraPreviewIcon)
UpdateAuraPreviewDurations = P:Def("UpdateAuraPreviewDurations", UpdateAuraPreviewDurations)
EnableAuraPreviewDurationUpdates = P:Def("EnableAuraPreviewDurationUpdates", EnableAuraPreviewDurationUpdates)
IsUnitFrameOverviewPath = P:Def("IsUnitFrameOverviewPath", IsUnitFrameOverviewPath)
GetAuraManagerUnitKey = P:Def("GetAuraManagerUnitKey", GetAuraManagerUnitKey)
Preview.IsUnitFramesOptionsPath = P:Def("Preview:IsUnitFramesOptionsPath", Preview.IsUnitFramesOptionsPath)
GetAuraManagerPathSelection = P:Def("GetAuraManagerPathSelection", GetAuraManagerPathSelection)
GetAuraManagerPreviewContext = P:Def("GetAuraManagerPreviewContext", GetAuraManagerPreviewContext)
GetPreviewAuraSample = P:Def("GetPreviewAuraSample", GetPreviewAuraSample)
BeginAuraPreviewFramePool = P:Def("BeginAuraPreviewFramePool", BeginAuraPreviewFramePool)
BuildUnitFramePreviewOptionsPath = P:Def("BuildUnitFramePreviewOptionsPath", BuildUnitFramePreviewOptionsPath)
NavigateUnitFramePreviewElement = P:Def("NavigateUnitFramePreviewElement", NavigateUnitFramePreviewElement)
CreateUnitFramePreviewTextInteraction = P:Def("CreateUnitFramePreviewTextInteraction", CreateUnitFramePreviewTextInteraction)
CreateUnitFramePreviewInteractions = P:Def("CreateUnitFramePreviewInteractions", CreateUnitFramePreviewInteractions)
ClearUnitFramePreviewInteractionAnchors = P:Def("ClearUnitFramePreviewInteractionAnchors", ClearUnitFramePreviewInteractionAnchors)
LayoutUnitFramePreviewInteractions = P:Def("LayoutUnitFramePreviewInteractions", LayoutUnitFramePreviewInteractions)
SetUnitFramePreviewInteraction = P:Def("SetUnitFramePreviewInteraction", SetUnitFramePreviewInteraction)
ConfigureUnitFramePreviewInteractions = P:Def("ConfigureUnitFramePreviewInteractions", ConfigureUnitFramePreviewInteractions)
AcquireAuraPreviewFrame = P:Def("AcquireAuraPreviewFrame", AcquireAuraPreviewFrame)
GetPreviewScale = P:Def("GetPreviewScale", GetPreviewScale)
BuildAuraPreviewFrame = P:Def("BuildAuraPreviewFrame", BuildAuraPreviewFrame)
BeginUnitFrameOverviewCardPool = P:Def("BeginUnitFrameOverviewCardPool", BeginUnitFrameOverviewCardPool)
AcquireUnitFrameOverviewCard = P:Def("AcquireUnitFrameOverviewCard", AcquireUnitFrameOverviewCard)
HideAuraManagerPreviewControls = P:Def("HideAuraManagerPreviewControls", HideAuraManagerPreviewControls)
RenderUnitFrameOverviewGallery = P:Def("RenderUnitFrameOverviewGallery", RenderUnitFrameOverviewGallery)

Shared.AURA_MANAGER_UNITS = AURA_MANAGER_UNITS
Shared.DISPEL_PREVIEW_INTERVAL = DISPEL_PREVIEW_INTERVAL
Shared.DISPEL_PREVIEW_TYPES = DISPEL_PREVIEW_TYPES
Shared.UNIT_FRAME_PREVIEW_CLASS_TOKENS = UNIT_FRAME_PREVIEW_CLASS_TOKENS
Shared.INLINE_PARTY_PREVIEW_DEFAULT_MEMBERS = INLINE_PARTY_PREVIEW_DEFAULT_MEMBERS
Shared.INLINE_RAID_PREVIEW_DEFAULT_GROUPS = INLINE_RAID_PREVIEW_DEFAULT_GROUPS
Shared.INLINE_RAID_PREVIEW_DEFAULT_MEMBERS_PER_GROUP = INLINE_RAID_PREVIEW_DEFAULT_MEMBERS_PER_GROUP
Shared.INLINE_DENSITY_CONTROL_WIDTH = INLINE_DENSITY_CONTROL_WIDTH
Shared.INLINE_DENSITY_CONTROL_HEIGHT = INLINE_DENSITY_CONTROL_HEIGHT
Shared.INLINE_DENSITY_CONTROL_GAP = INLINE_DENSITY_CONTROL_GAP
Shared.AURA_PREVIEW_SNAP_RADIUS_PX = AURA_PREVIEW_SNAP_RADIUS_PX
Shared.CopyPreviewPath = CopyPreviewPath
Shared.ApplyDispelPreviewVisuals = ApplyDispelPreviewVisuals
Shared.SetAuraPreviewSelected = SetAuraPreviewSelected
Shared.BeginAuraPreviewIconPool = BeginAuraPreviewIconPool
Shared.AcquireAuraPreviewIcon = AcquireAuraPreviewIcon
Shared.EnableAuraPreviewDurationUpdates = EnableAuraPreviewDurationUpdates
Shared.IsUnitFrameOverviewPath = IsUnitFrameOverviewPath
Shared.IsDispelPreviewOptionsPath = IsDispelPreviewOptionsPath
Shared.GetAuraManagerPathSelection = GetAuraManagerPathSelection
Shared.GetAuraManagerPreviewContext = GetAuraManagerPreviewContext
Shared.GetPreviewAuraSample = GetPreviewAuraSample
Shared.BeginAuraPreviewFramePool = BeginAuraPreviewFramePool
Shared.GetPreviewScale = GetPreviewScale
Shared.BuildAuraPreviewFrame = BuildAuraPreviewFrame
Shared.BeginUnitFrameOverviewCardPool = BeginUnitFrameOverviewCardPool
Shared.HideAuraManagerPreviewControls = HideAuraManagerPreviewControls
Shared.RenderUnitFrameOverviewGallery = RenderUnitFrameOverviewGallery
