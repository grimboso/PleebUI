local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local _G = _G
local CreateFrame = _G.CreateFrame
local C_Spell = _G.C_Spell
local InCombatLockdown = _G.InCombatLockdown
local issecretvalue = _G.issecretvalue
local UnitClass = _G.UnitClass
local RAID_CLASS_COLORS = _G.RAID_CLASS_COLORS
local ipairs = _G.ipairs
local pairs = _G.pairs
local table_sort = _G.table.sort
local tostring = _G.tostring
local math_ceil = _G.math.ceil
local math_floor = _G.math.floor
local math_max = _G.math.max
local math_min = _G.math.min
local Theme = ns.Theme
local BarWidget = ns.BarWidget
local Presentation = ns.Presentation
local PCMPresentation = ns.PCMPresentation
local Round = ns.Pixel.Round
local DB = ns.PCM_DBExports
local Cooldowns = ns.Modules.CooldownManager
local BuffBars = ns.Modules.PCM_BB
local _, PLAYER_CLASS = UnitClass("player")
local PLAYER_CLASS_COLOR = RAID_CLASS_COLORS[PLAYER_CLASS]
local P = ns.Pleebug:DropIn({})
local Clamp = ns.Util.Clamp
local UnpackColor = ns.Util.UnpackColor
local Shared = ns.PCMPreviewShared
local WHITE_TEXTURE = Shared.WHITE_TEXTURE
local PCMPreview_ConfigureGlow = Shared.ConfigureGlow
local PCMPreview_HideGlow = Shared.HideGlow
local PCMPreview_ConfigureRefreshGlow = Shared.ConfigureRefreshGlow
local PCMPreview_GetDisplayScale = Shared.GetDisplayScale
local PCMPreview_GetSafeSpellTexture = Shared.GetSafeSpellTexture
local PCMPreview_ApplyFont = Shared.ApplyFont
local PCMPreview_ApplyBackdrop = Shared.ApplyBackdrop
local PCMPreview_SetInteraction = Shared.SetInteraction
local PCMPreview_EnsureIconCount = Shared.EnsureIconCount
local PCMPreview_EnsureBarCount = Shared.EnsureBarCount

local function PCMPreview_SortedKeys(root)
  local keys = {}

  for key in pairs(root) do
    keys[#keys + 1] = key
  end

  table_sort(keys, function(left, right)
    local leftConfig = root[left]
    local rightConfig = root[right]
    local leftLabel = leftConfig.label or ""
    local rightLabel = rightConfig.label or ""

    if leftLabel == rightLabel then
      return tostring(left) < tostring(right)
    end

    return leftLabel < rightLabel
  end)

  return keys
end

local function PCMPreview_GetClassBarColor(config, fallback)
  if config.useClassColor ~= false then
    return PLAYER_CLASS_COLOR.r, PLAYER_CLASS_COLOR.g, PLAYER_CLASS_COLOR.b, 1
  end

  return UnpackColor(config.barColor, fallback)
end

local function PCMPreview_GetStackSegmentColor(config, stackIndex, r, g, b, a)
  for _, threshold in ipairs(config.stackColorThresholds) do
    if threshold.enabled == true and stackIndex >= threshold.value then
      if threshold.colorMode == "CLASS" then
        r, g, b, a = PLAYER_CLASS_COLOR.r, PLAYER_CLASS_COLOR.g, PLAYER_CLASS_COLOR.b, 1
      else
        r, g, b, a = UnpackColor(threshold.color)
      end
    end
  end

  return r, g, b, a
end

local function PCMPreview_GetCustomEntries()
  local entries = {}

  if InCombatLockdown() then
    return entries
  end

  local spellRoot = Cooldowns.GetSpellBarsDB()
  local spellKeys = PCMPreview_SortedKeys(spellRoot)

  for index = 1, #spellKeys do
    local key = spellKeys[index]
    local config = Cooldowns.NormalizeSpellBarEntry(spellRoot[key], key)
    local spellID = config.enabled ~= false
      and Cooldowns.GetTrackedSpellIDForCurrentSpec(config)
      or nil

    if spellID and Cooldowns.IsSpellBarLoaded(config) then
      local texture = PCMPreview_GetSafeSpellTexture(spellID)

      if texture then
        entries[#entries + 1] = {
          targetKey = "spell:" .. tostring(key),
          kind = "cooldown",
          title = Cooldowns.GetCustomBarDisplayName(config),
          spellID = spellID,
          texture = texture,
          config = config,
        }
      end
    end
  end

  local chargeRoot = Cooldowns.GetCooldownStackBarsDB()
  local chargeKeys = PCMPreview_SortedKeys(chargeRoot)

  for index = 1, #chargeKeys do
    local key = chargeKeys[index]
    local config = Cooldowns.NormalizeCooldownStackBarEntry(chargeRoot[key], key)
    local spellID = config.enabled ~= false
      and Cooldowns.GetTrackedSpellIDForCurrentSpec(config)
      or nil

    if spellID and Cooldowns.IsChargeCooldownBarLoaded(config) then
      local texture = PCMPreview_GetSafeSpellTexture(spellID)

      if texture then
        entries[#entries + 1] = {
          targetKey = "chargeSpell:" .. tostring(key),
          kind = "charge",
          title = Cooldowns.GetCustomBarDisplayName(config),
          spellID = spellID,
          texture = texture,
          config = config,
        }
      end
    end
  end

  local buffRoot = BuffBars.GetStackBarsDB()
  local buffKeys = PCMPreview_SortedKeys(buffRoot)

  for index = 1, #buffKeys do
    local key = buffKeys[index]
    local config = BuffBars.EnsureStackBarDefaults(buffRoot[key], key)
    local spellID = config.enabled ~= false
      and Cooldowns.GetTrackedSpellIDForCurrentSpec(config)
      or nil

    if spellID and Cooldowns.IsBuffBarLoaded(config) then
      local texture = PCMPreview_GetSafeSpellTexture(spellID)

      if texture then
        entries[#entries + 1] = {
          targetKey = "bb:" .. tostring(key),
          kind = config.kind == "duration" and "duration" or "stack",
          title = Cooldowns.GetCustomBarDisplayName(config),
          spellID = spellID,
          texture = texture,
          config = config,
        }
      end
    end
  end

  return entries
end

local function PCMPreview_GetCustomPath(entry)
  return {
    "CooldownManager",
    "customTrackers",
    entry.targetKey,
  }
end

local function PCMPreview_ResetCustomBar(bar)
  BarWidget.ApplyBorder(bar.barFrame, 0, { 0, 0, 0, 0 })
  bar.barFrame:ClearAllPoints()
  bar.barFrame:SetAllPoints(bar.frame)
  bar.background:Hide()
  bar.status:SetAlpha(1)
  bar.status:Show()
  bar.iconFrame:Hide()
  bar.icon:Hide()
  bar.chargeRoot:Hide()
  bar.chargePresentation.frame:Hide()
  PCMPreview_HideGlow(bar)
  bar.valueText:Show()
  bar.durationFrame:Hide()
  bar.durationStatus:SetValue(1)
  bar.durationValueText:Hide()
  bar.durationIconFrame:Hide()
  bar.durationCooldown:Hide()
  bar.durationIconText:Hide()

  bar.__puiPCMPreviewDurationStatus = nil
  bar.__puiPCMPreviewDurationText = nil
  bar.__puiPCMPreviewDurationIcon = false
  bar.__puiPCMPreviewDurationCycle = nil
  bar.__puiPCMPreviewChargeDuration = nil
  bar.__puiPCMPreviewChargeSpendDuration = nil
  bar.__puiPCMPreviewChargeConfig = nil
  bar.__puiPCMPreviewMaxCharges = nil
  bar.__puiPCMPreviewMaxStacks = nil
  bar.__puiPCMPreviewStackReverse = nil
  bar.__puiPCMPreviewDurationDrain = nil
  bar.__puiPCMPreviewCustomGlowEnabled = nil
  bar.__puiPCMPreviewRefreshGlowEnabled = nil
  bar.__puiPCMPreviewCueEnabled = nil

  for index = 1, #bar.stackSegments do
    bar.stackSegments[index]:Hide()
  end

  for index = 1, #bar.chargeSlots do
    bar.chargeSlots[index].frame:Hide()
  end
end

local function PCMPreview_LayoutCustomFrame(
  bar,
  config,
  entry,
  content,
  yOffset,
  zoom
)
  local rawWidth = config.width
  local rawHeight = config.height
  local isVertical = config.orientation == "vertical"
  local gap = config.durationGap or 0
  local durationAnchor = config.durationAnchor
  local durationEnabled = entry.kind == "duration"
    or entry.kind == "stack"
      and config.showDuration == true
  local durationUsesIcon = entry.kind == "stack"
    and durationEnabled
    and (durationAnchor == "LEFT" or durationAnchor == "RIGHT")
  local showMainIcon = false
  local showDurationIcon = false
  local mainWidth = rawWidth
  local mainHeight = rawHeight
  local topExtent = 0
  local bottomExtent = 0
  local leftExtent = 0
  local mainIconSize = 0
  local durationIconSize = 0
  local auraGeometry = (entry.kind == "stack" or entry.kind == "duration")
    and BuffBars.GetCustomBarLayoutGeometry(config)
    or nil

  if entry.kind == "cooldown" or entry.kind == "charge" then
    showMainIcon = config.showIcon == true
    if showMainIcon then
      mainIconSize = rawHeight
      if mainIconSize >= rawWidth then
        mainIconSize = math_max(1, rawWidth - 1)
      end
    end

    if isVertical then
      mainWidth = math_max(rawHeight, mainIconSize)
      mainHeight = rawWidth
    else
      mainWidth = rawWidth
      mainHeight = math_max(rawHeight, mainIconSize)
    end
  elseif entry.kind == "duration" then
    mainWidth = auraGeometry.frameWidth
    mainHeight = auraGeometry.frameHeight
    showDurationIcon = auraGeometry.inlineKind == "duration"
    durationIconSize = auraGeometry.inlineIconSize

    if showDurationIcon then
      if isVertical then
        bottomExtent = durationIconSize + gap
      else
        leftExtent = durationIconSize + gap
      end
    end
  else
    mainWidth = auraGeometry.frameWidth
    mainHeight = auraGeometry.frameHeight

    if auraGeometry.inlineKind == "duration" then
      showDurationIcon = true
      durationIconSize = auraGeometry.inlineIconSize

      if isVertical then
        bottomExtent = durationIconSize + gap
      elseif auraGeometry.inlineAnchor == "LEFT" then
        leftExtent = durationIconSize + gap
      end
    elseif durationEnabled then
      local durationHeight = config.durationHeight

      if durationAnchor == "TOP" then
        topExtent = durationHeight + gap
      else
        bottomExtent = durationHeight + gap
      end
    end

    showMainIcon = auraGeometry.inlineKind == "spell"
    mainIconSize = showMainIcon and auraGeometry.inlineIconSize or 0
    if showMainIcon then
      if isVertical then
        bottomExtent = math_max(bottomExtent, mainIconSize + gap)
      else
        leftExtent = math_max(leftExtent, mainIconSize + gap)
      end
    end
  end

  if showDurationIcon and not isVertical and durationIconSize > mainHeight then
    local extraHeight = durationIconSize - mainHeight
    topExtent = math_max(topExtent, extraHeight * 0.5)
    bottomExtent = math_max(bottomExtent, extraHeight * 0.5)
  end

  local displayMainWidth = math_max(1, Round(mainWidth * zoom))
  local displayMainHeight = math_max(1, Round(mainHeight * zoom))
  local displayTopExtent = Round(topExtent * zoom)
  local displayBottomExtent = Round(bottomExtent * zoom)
  local displayLeftExtent = Round(leftExtent * zoom)
  local displayGap = Round(gap * zoom)
  local labelWidth = math_max(88, Round(132 * zoom))

  bar.frame:ClearAllPoints()
  bar.frame:SetPoint(
    "TOP",
    content,
    "TOP",
    0,
    -(yOffset + displayTopExtent)
  )
  bar.__puiPCMPreviewLayoutY = yOffset + displayTopExtent
  bar.frame:SetSize(displayMainWidth, displayMainHeight)
  bar.frame:Show()

  bar.label:ClearAllPoints()
  bar.label:SetPoint(
    "RIGHT",
    bar.frame,
    "LEFT",
    -(displayLeftExtent + Round(6 * zoom)),
    0
  )
  bar.label:SetWidth(labelWidth)
  bar.label:SetJustifyH("RIGHT")

  bar.iconFrame:ClearAllPoints()
  bar.iconFrame:SetShown(showMainIcon)
  bar.icon:SetShown(showMainIcon)

  bar.status:ClearAllPoints()
  bar.chargeRoot:ClearAllPoints()
  bar.durationFrame:ClearAllPoints()
  bar.durationIconFrame:ClearAllPoints()

  if entry.kind == "cooldown" or entry.kind == "charge" then
    local displayThickness = math_max(1, Round(rawHeight * zoom))
    local displayIconSize = math_max(1, Round(mainIconSize * zoom))
    local displayBarLength = math_max(
      1,
      Round((showMainIcon and rawWidth - mainIconSize or rawWidth) * zoom)
    )

    if isVertical then
      if showMainIcon then
        local anchor = entry.kind == "cooldown" and config.iconAnchor or "bottom"

        if anchor == "top" then
          bar.iconFrame:SetPoint("TOP", bar.frame, "TOP", 0, 0)
          bar.status:SetPoint("TOP", bar.iconFrame, "BOTTOM", 0, 0)
          bar.chargeRoot:SetPoint("TOP", bar.iconFrame, "BOTTOM", 0, 0)
        else
          bar.iconFrame:SetPoint("BOTTOM", bar.frame, "BOTTOM", 0, 0)
          bar.status:SetPoint("BOTTOM", bar.iconFrame, "TOP", 0, 0)
          bar.chargeRoot:SetPoint("BOTTOM", bar.iconFrame, "TOP", 0, 0)
        end

        bar.iconFrame:SetSize(displayIconSize, displayIconSize)
      else
        bar.status:SetPoint("BOTTOM", bar.frame, "BOTTOM", 0, 0)
        bar.chargeRoot:SetPoint("BOTTOM", bar.frame, "BOTTOM", 0, 0)
      end

      bar.status:SetSize(displayThickness, displayBarLength)
      bar.chargeRoot:SetSize(displayThickness, displayBarLength)
    else
      if showMainIcon then
        local anchor = entry.kind == "cooldown" and config.iconAnchor or "left"

        if anchor == "right" then
          bar.iconFrame:SetPoint("RIGHT", bar.frame, "RIGHT", 0, 0)
          bar.status:SetPoint("RIGHT", bar.iconFrame, "LEFT", 0, 0)
          bar.chargeRoot:SetPoint("RIGHT", bar.iconFrame, "LEFT", 0, 0)
        else
          bar.iconFrame:SetPoint("LEFT", bar.frame, "LEFT", 0, 0)
          bar.status:SetPoint("LEFT", bar.iconFrame, "RIGHT", 0, 0)
          bar.chargeRoot:SetPoint("LEFT", bar.iconFrame, "RIGHT", 0, 0)
        end

        bar.iconFrame:SetSize(displayIconSize, displayIconSize)
      else
        bar.status:SetPoint("LEFT", bar.frame, "LEFT", 0, 0)
        bar.chargeRoot:SetPoint("LEFT", bar.frame, "LEFT", 0, 0)
      end

      bar.status:SetSize(displayBarLength, displayThickness)
      bar.chargeRoot:SetSize(displayBarLength, displayThickness)
    end
  else
    local inset = Round(config.borderSize * zoom)

    bar.status:SetPoint("TOPLEFT", bar.frame, "TOPLEFT", inset, -inset)
    bar.status:SetPoint("BOTTOMRIGHT", bar.frame, "BOTTOMRIGHT", -inset, inset)

    if showMainIcon then
      local displayIconSize = math_max(1, Round(mainIconSize * zoom))

      if isVertical then
        bar.iconFrame:SetPoint(
          "TOP",
          bar.frame,
          "BOTTOM",
          0,
          -displayGap
        )
      else
        bar.iconFrame:SetPoint(
          "RIGHT",
          bar.frame,
          "LEFT",
          -displayGap,
          0
        )
      end

      bar.iconFrame:SetSize(displayIconSize, displayIconSize)
    end

    if entry.kind == "stack" and durationEnabled and not durationUsesIcon then
      local displayDurationHeight = math_max(
        1,
        Round(config.durationHeight * zoom)
      )

      if durationAnchor == "TOP" then
        bar.durationFrame:SetPoint(
          "BOTTOMLEFT",
          bar.frame,
          "TOPLEFT",
          0,
          displayGap
        )
        bar.durationFrame:SetPoint(
          "BOTTOMRIGHT",
          bar.frame,
          "TOPRIGHT",
          0,
          displayGap
        )
      else
        bar.durationFrame:SetPoint(
          "TOPLEFT",
          bar.frame,
          "BOTTOMLEFT",
          0,
          -displayGap
        )
        bar.durationFrame:SetPoint(
          "TOPRIGHT",
          bar.frame,
          "BOTTOMRIGHT",
          0,
          -displayGap
        )
      end

      bar.durationFrame:SetHeight(displayDurationHeight)
      bar.durationFrame:Show()
    end

    if showDurationIcon then
      local displayDurationIconSize = math_max(1, Round(durationIconSize * zoom))

      if isVertical then
        bar.durationIconFrame:SetPoint(
          "TOP",
          bar.frame,
          "BOTTOM",
          0,
          -displayGap
        )
      elseif entry.kind == "duration" or durationAnchor == "LEFT" then
        bar.durationIconFrame:SetPoint(
          "RIGHT",
          bar.frame,
          "LEFT",
          -displayGap,
          0
        )
      else
        bar.durationIconFrame:SetPoint(
          "LEFT",
          bar.frame,
          "RIGHT",
          displayGap,
          0
        )
      end

      bar.durationIconFrame:SetSize(
        displayDurationIconSize,
        displayDurationIconSize
      )
      bar.durationIconFrame:Show()
    end
  end

  bar.__puiPCMPreviewDurationBarEnabled = entry.kind == "stack"
    and durationEnabled
    and not durationUsesIcon
  bar.__puiPCMPreviewDurationIconEnabled = showDurationIcon

  return displayTopExtent + displayMainHeight + displayBottomExtent
end

local function PCMPreview_ConfigureStackSegments(bar, config, zoom)
  local maxStacks = config.maxStacks
  local r, g, b, a = PCMPreview_GetClassBarColor(
    config,
    { 0.74, 0.48, 0.92, 1 }
  )

  bar.stackSegments = PCMPresentation.LayoutStackSegments(bar, {
    config = config,
    maxStacks = maxStacks,
    gap = math_max(0, Round(zoom)),
    color = { r, g, b, a },
  })

  for index = 1, maxStacks do
    local segment = bar.stackSegments[index]
    local stackIndex = bar.stackReverse and (maxStacks - index + 1) or index
    segment:SetStatusBarColor(PCMPreview_GetStackSegmentColor(config, stackIndex, r, g, b, a))
  end

  bar.__puiPCMPreviewMaxStacks = bar.maxStacks
  bar.__puiPCMPreviewStackReverse = bar.stackReverse
end

local function PCMPreview_GetLiveMaxCharges(spellID)
  local chargeInfo = spellID and C_Spell.GetSpellCharges(spellID) or nil
  if issecretvalue(chargeInfo) or not chargeInfo then
    return 2
  end

  return Clamp(chargeInfo.maxCharges, 1, 60)
end

local function PCMPreview_ConfigureChargeSlots(bar, config, spellID, zoom, texture)
  local maxCharges = PCMPreview_GetLiveMaxCharges(spellID)
  local r, g, b, a = PCMPreview_GetClassBarColor(
    config,
    { 0.28, 0.67, 0.95, 1 }
  )
  local charge = bar.chargePresentation
  local width = config.width * zoom
  local height = config.height * zoom

  charge.frame:Show()
  Presentation.Apply("PCMBar", charge, {
    config = config,
    width = width,
    height = height,
    showIcon = config.showIcon == true,
    iconSize = height,
    maxCharges = maxCharges,
    scale = zoom,
    color = { r, g, b, a },
    font = {
      font = config.font,
      size = config.fontSize * zoom,
      flags = config.fontOutline,
      color = config.fontColor,
    },
    visible = true,
    showText = config.showText ~= false,
  }, {
    icon = texture,
  })

  bar.chargeRoot = charge.slotsContainer
  bar.chargeSlots = charge.chargeSlots
  bar.chargeRoot:Show()
  bar.background:Hide()
  bar.status:Hide()
  bar.iconFrame:Hide()
  bar.icon:Hide()
  bar.valueText:Hide()
  charge.timerTextContainer:SetShown(config.showText ~= false)

  bar.__puiPCMPreviewChargeDuration = 5
  bar.__puiPCMPreviewChargeSpendDuration = 0.75
  bar.__puiPCMPreviewChargeDrain = config.durationBarFillMode == "drain"
  bar.__puiPCMPreviewChargeConfig = config
  bar.__puiPCMPreviewMaxCharges = maxCharges
end

local function PCMPreview_ConfigureDurationVisuals(bar, config, entry, zoom)
  local texture = BarWidget.ResolveStatusBarTexture(config.durationTexture)
  local orientation = config.orientation == "vertical" and "VERTICAL" or "HORIZONTAL"
  local direction = config.fillDirection
  local reverseFill = orientation == "VERTICAL" and direction == "DOWN"
    or orientation == "HORIZONTAL" and direction == "LEFT"
  local r, g, b, a = PCMPreview_GetClassBarColor(
    config,
    { 0.28, 0.67, 0.95, 1 }
  )
  local backgroundColor = entry.kind == "stack"
    and { 0.12, 0.12, 0.12, 0.95 }
    or config.backgroundColor
  local borderColor = entry.kind == "stack"
    and { 0.20, 0.20, 0.24, 1 }
    or config.borderColor
  local bgR, bgG, bgB, bgA = UnpackColor(
    backgroundColor,
    { 0.12, 0.12, 0.12, 0.95 }
  )
  local borderR, borderG, borderB, borderA = UnpackColor(
    borderColor,
    { 0.20, 0.20, 0.24, 1 }
  )
  local borderSize = config.borderSize

  if config.durationBarColor then
    r, g, b, a = UnpackColor(config.durationBarColor)
  end

  if entry.kind == "duration" then
    bar.status:SetStatusBarTexture(texture)
    bar.status:SetStatusBarColor(r, g, b, a)
    bar.status:SetOrientation(orientation)
    bar.status:SetReverseFill(reverseFill)
    bar.__puiPCMPreviewDurationStatus = bar.status
    bar.__puiPCMPreviewDurationText = bar.valueText
  elseif bar.__puiPCMPreviewDurationBarEnabled then
    local durationInset = math_max(0, Round(borderSize * zoom))

    bar.durationStatus:ClearAllPoints()
    bar.durationStatus:SetPoint(
      "TOPLEFT",
      bar.durationFrame,
      "TOPLEFT",
      durationInset,
      -durationInset
    )
    bar.durationStatus:SetPoint(
      "BOTTOMRIGHT",
      bar.durationFrame,
      "BOTTOMRIGHT",
      -durationInset,
      durationInset
    )
    bar.durationStatus:SetStatusBarTexture(texture)
    bar.durationStatus:SetStatusBarColor(r, g, b, a)
    bar.durationStatus:SetOrientation(orientation)
    bar.durationStatus:SetReverseFill(reverseFill)
    bar.durationValueText:SetShown(
      config.showText ~= false
        and config.durationCountFontSize > 0
    )

    PCMPreview_ApplyFont(
      bar.durationValueText,
      {
        font = config.durationFont,
        size = config.durationCountFontSize,
        flags = config.durationOutline,
        color = { 1, 1, 1, 1 },
      },
      "tiny",
      14,
      zoom
    )
    PCMPreview_ApplyBackdrop(
      bar.durationFrame,
      { bgR, bgG, bgB, bgA },
      borderSize > 0 and { borderR, borderG, borderB, borderA }
        or { 0, 0, 0, 0 },
      math_max(1, borderSize * zoom)
    )

    bar.__puiPCMPreviewDurationStatus = bar.durationStatus
    bar.__puiPCMPreviewDurationText = bar.durationValueText
  end

  if bar.__puiPCMPreviewDurationIconEnabled then
    local iconBorderR, iconBorderG, iconBorderB, iconBorderA =
      borderR, borderG, borderB, borderA
    local iconBorderSize = config.durationIconBorderSize > 0 and config.durationIconBorderSize or borderSize

    if config.durationIconBorderColor then
      iconBorderR, iconBorderG, iconBorderB, iconBorderA = UnpackColor(config.durationIconBorderColor)
    end

    bar.durationIcon:SetTexture(entry.texture)
    bar.durationIcon:SetShown(config.durationHideSpellIcon ~= true)
    bar.durationCooldown:Show()
    bar.durationIconText:SetShown(
      config.showText ~= false
        and config.durationCountFontSize > 0
    )
    PCMPreview_ApplyFont(
      bar.durationIconText,
      {
        font = config.durationFont,
        size = config.durationCountFontSize,
        flags = config.durationOutline,
        color = { 1, 1, 1, 1 },
      },
      "tiny",
      14,
      zoom
    )
    PCMPreview_ApplyBackdrop(
      bar.durationIconFrame,
      { bgR, bgG, bgB, bgA },
      iconBorderSize > 0
        and { iconBorderR, iconBorderG, iconBorderB, iconBorderA }
        or { 0, 0, 0, 0 },
      math_max(1, iconBorderSize * zoom)
    )

    bar.__puiPCMPreviewDurationIcon = true
  end
end

local function PCMPreview_ConfigureCustomBar(
  bar,
  entry,
  index,
  content,
  yOffset,
  zoom
)
  local config = entry.config

  PCMPreview_ResetCustomBar(bar)

  local displayHeight = PCMPreview_LayoutCustomFrame(
    bar,
    config,
    entry,
    content,
    yOffset,
    zoom
  )
  local r, g, b, a = PCMPreview_GetClassBarColor(
    config,
    { 0.28, 0.67, 0.95, 1 }
  )
  local backgroundColor = entry.kind == "stack"
    and { 0.12, 0.12, 0.12, 0.95 }
    or config.backgroundColor
  local borderColor = entry.kind == "stack"
    and { 0.20, 0.20, 0.24, 1 }
    or config.borderColor
  local bgR, bgG, bgB, bgA = UnpackColor(
    backgroundColor,
    { 0.12, 0.12, 0.12, 0.95 }
  )
  local borderR, borderG, borderB, borderA = UnpackColor(
    borderColor,
    { 0.20, 0.20, 0.24, 1 }
  )
  local borderSize = config.borderSize or 0
  local previewWidth = config.width * zoom
  local previewHeight = config.height * zoom

  local textureKey = entry.kind == "stack" and config.stackTexture
    or entry.kind == "duration" and config.durationTexture
    or config.texture

  Presentation.Apply("PCMBar", bar, {
    config = config,
    skipGeometry = entry.kind ~= "cooldown",
    width = previewWidth,
    height = previewHeight,
    showIcon = config.showIcon == true,
    iconSize = previewHeight,
    scale = zoom,
    texture = textureKey,
    color = { r, g, b, a },
    backgroundColor = { bgR, bgG, bgB, bgA },
    borderColor = { borderR, borderG, borderB, borderA },
    borderSize = borderSize * zoom,
    applyBackground = entry.kind ~= "charge",
    applyBorder = entry.kind ~= "charge",
    font = {
      font = config.font,
      size = config.fontSize * zoom,
      flags = config.fontOutline or config.outline,
      color = config.fontColor,
    },
    labelFont = {
      font = config.font,
      size = config.fontSize * zoom,
      flags = config.fontOutline or config.outline,
      color = config.fontColor,
    },
    visible = true,
    showText = entry.kind ~= "charge" and config.showText ~= false,
  }, {
    icon = entry.texture,
    label = entry.title,
  })

  bar.__puiPCMPreviewMode = entry.kind
  bar.__puiPCMPreviewDrain = config.direction == "drain"
  bar.__puiPCMPreviewDurationDrain = config.durationBarFillMode ~= "fill"
  bar.__puiPCMPreviewDuration = entry.kind == "stack"
      and 5
    or 14 + index * 3
  bar.__puiPCMPreviewPhaseOffset = index * 1.1

  local valueFont = {
    font = config.font,
    size = config.fontSize,
    flags = config.fontOutline or config.outline,
    color = config.fontColor,
  }

  if entry.kind == "stack" then
    valueFont.flags = config.outline
    valueFont.color = { 1, 1, 1, 1 }
  elseif entry.kind == "duration" then
    valueFont.font = config.durationFont
    valueFont.size = config.durationCountFontSize
    valueFont.flags = config.durationOutline
    valueFont.color = { 1, 1, 1, 1 }
  end

  PCMPreview_ApplyFont(
    bar.valueText,
    valueFont,
    "cooldown",
    valueFont.size,
    zoom
  )

  bar.valueText:ClearAllPoints()

  if entry.kind == "stack" then
    bar.valueText:SetPoint(
      "BOTTOM",
      bar.status,
      "TOP",
      Round(config.fontOffsetX * zoom),
      Round((2 + config.fontOffsetY) * zoom)
    )
    bar.valueText:SetShown(config.showText ~= false and config.fontSize > 0)
    PCMPreview_ConfigureStackSegments(bar, config, zoom)
    PCMPreview_ConfigureDurationVisuals(bar, config, entry, zoom)
  elseif entry.kind == "charge" then
    PCMPreview_ConfigureChargeSlots(bar, config, entry.spellID, zoom, entry.texture)
  elseif entry.kind == "duration" then
    bar.valueText:SetPoint("CENTER", bar.status, "CENTER", 0, 0)
    bar.valueText:SetShown(config.showText ~= false and config.durationCountFontSize > 0)
    PCMPreview_ConfigureDurationVisuals(bar, config, entry, zoom)
  else
    bar.valueText:SetPoint("CENTER", bar.status, "CENTER", 0, 0)
  end

  local auraTracker = entry.kind == "duration" or entry.kind == "stack"
  local activeGlow = not auraTracker and config.activeAuraEnabled == true
    and config.activeGlowStyle ~= "NONE"
  local glowStyle = activeGlow and config.activeGlowStyle or "NONE"
  local glowColor = activeGlow and config.activeGlowColor or config.buffGlowColor
  if auraTracker and glowStyle == "NONE" and config.buffGlowEnabled == true then
    glowStyle = config.activeGlowStyle
    if glowStyle == "NONE" then
      glowStyle = "PIXEL"
    end
  end

  if glowStyle ~= "NONE" then
    PCMPreview_ConfigureGlow(
      bar,
      bar.frame,
      math_max(1, bar.frame:GetWidth()),
      math_max(1, bar.frame:GetHeight()),
      glowStyle,
      glowColor,
      config.buffGlowDesign,
      config.buffGlowThickness * zoom
    )
    bar.__puiPCMPreviewGlow.root:Hide()
    bar.__puiPCMPreviewCustomGlowEnabled = true
  end

  if config.refreshGlowStyle and (auraTracker or config.activeAuraEnabled == true) then
    PCMPreview_ConfigureRefreshGlow(
      bar,
      bar.frame,
      config.refreshGlowStyle,
      config.refreshGlowColor,
      config.refreshGlowDesign
    )
    bar.__puiPCMPreviewRefresh.__puiPCMPreviewGlow.root:Hide()
    bar.__puiPCMPreviewRefreshGlowEnabled = true
  end

  return displayHeight
end

local function PCMPreview_ConfigureCustomPanel(box, panel)
  local entries = PCMPreview_GetCustomEntries()
  local content = panel.__puiPCMPreviewContent
  local zoom = PCMPreview_GetDisplayScale(panel)
  local yOffset = 0
  local barEntries = {}
  local iconEntries = {}

  for index = 1, #entries do
    local entry = entries[index]
    if entry.config.presentation == "BAR" then
      barEntries[#barEntries + 1] = entry
    end
    if entry.config.presentation == "BUTTON" then
      iconEntries[#iconEntries + 1] = entry
    end
  end

  PCMPreview_EnsureBarCount(panel, #barEntries)
  PCMPreview_EnsureIconCount(box, panel, #iconEntries)

  for index = 1, #barEntries do
    local displayHeight = PCMPreview_ConfigureCustomBar(
      panel.__puiPCMPreviewBars[index],
      barEntries[index],
      index,
      content,
      yOffset,
      zoom
    )

    yOffset = yOffset + displayHeight + math_max(6, Round(8 * zoom))
  end

  for index = 1, #iconEntries do
    local entry = iconEntries[index]
    local config = entry.config
    local iconConfig = config.icon
    local icon = panel.__puiPCMPreviewIcons[index]
    local size = math_max(20, Round(iconConfig.size * zoom))
    local statefulIcon = entry.kind == "cooldown" or entry.kind == "charge"
    local previewActive = statefulIcon and iconConfig.visibility ~= "INACTIVE"
    local countText = entry.kind == "charge" and iconConfig.showCount == true and (previewActive and "1" or "3")
      or entry.kind == "stack" and iconConfig.showCount == true and "3"
      or ""
    local countdownText = previewActive and iconConfig.showDuration == true and tostring(7 + index) or ""

    Presentation.Apply("PCMIcon", icon, {
      size = size,
      inset = 0,
      backgroundColor = iconConfig.backgroundColor,
      borderColor = iconConfig.borderColor,
      borderSize = iconConfig.chromeStyle == "BLIZZARD" and 0
        or iconConfig.chromeStyle == "SQUARE" and math_max(1, zoom)
        or iconConfig.borderSize * zoom,
      cooldownFont = {
        font = iconConfig.font,
        size = iconConfig.fontSize * iconConfig.durationTextScale / 100 * zoom,
        flags = iconConfig.outline,
        color = iconConfig.durationTextColor,
      },
      chargeFont = {
        font = iconConfig.font,
        size = iconConfig.countFontSize * iconConfig.countTextScale / 100 * zoom,
        flags = iconConfig.outline,
        color = iconConfig.countTextColor,
      },
      visible = true,
    }, {
      icon = entry.texture,
      cooldownText = countdownText,
      chargeText = countText,
      glow = false,
    })

    icon.cooldown:SetDrawSwipe(previewActive and iconConfig.showSwipe == true)
    icon.cooldown:SetShown(previewActive and iconConfig.showSwipe == true)
    icon.cooldownText:SetShown(countdownText ~= "")
    icon.chargeText:SetShown(countText ~= "")
    icon.icon:SetTexCoord(
      iconConfig.chromeStyle == "SQUARE" and 0 or 0.08,
      iconConfig.chromeStyle == "SQUARE" and 1 or 0.92,
      iconConfig.chromeStyle == "SQUARE" and 0 or 0.08,
      iconConfig.chromeStyle == "SQUARE" and 1 or 0.92
    )
    icon.cooldownText:ClearAllPoints()
    icon.cooldownText:SetPoint(
      iconConfig.durationTextAnchor,
      icon.frame,
      iconConfig.durationTextAnchor,
      iconConfig.durationTextX * zoom,
      iconConfig.durationTextY * zoom
    )
    icon.chargeText:ClearAllPoints()
    icon.chargeText:SetPoint(
      iconConfig.countTextAnchor,
      icon.frame,
      iconConfig.countTextAnchor,
      iconConfig.countTextX * zoom,
      iconConfig.countTextY * zoom
    )
    icon.cooldownText:SetTextColor(UnpackColor(iconConfig.durationTextColor))
    icon.chargeText:SetTextColor(UnpackColor(iconConfig.countTextColor))
    if not icon.customBlizzardBorder then
      icon.customBlizzardBorder = icon.frame:CreateTexture(nil, "OVERLAY", nil, 7)
      icon.customBlizzardBorder:SetTexture("Interface\\Buttons\\UI-Quickslot2")
      icon.customBlizzardBorder:SetPoint("TOPLEFT", icon.frame, "TOPLEFT", -12, 12)
      icon.customBlizzardBorder:SetPoint("BOTTOMRIGHT", icon.frame, "BOTTOMRIGHT", 12, -12)
    end
    icon.customBlizzardBorder:SetShown(iconConfig.chromeStyle == "BLIZZARD")

    local auraTracker = entry.kind == "duration" or entry.kind == "stack"
    local auraGlowStyle = iconConfig.activeAuraGlowStyle
    local auraGlowColor = iconConfig.activeAuraGlowColor
    local auraGlowDesign = iconConfig.activeAuraGlowDesign
    if auraTracker and auraGlowStyle == "NONE" and config.buffGlowEnabled == true then
      auraGlowStyle = config.activeGlowStyle
      if auraGlowStyle == "NONE" then
        auraGlowStyle = "PIXEL"
      end
      auraGlowColor = config.buffGlowColor
      auraGlowDesign = config.buffGlowDesign
    end
    icon.__puiPCMPreviewReadyGlowStyle = statefulIcon and iconConfig.readyGlowStyle or "NONE"
    icon.__puiPCMPreviewReadyGlowColor = iconConfig.readyGlowColor
    icon.__puiPCMPreviewReadyGlowDesign = iconConfig.readyGlowDesign
    icon.__puiPCMPreviewCooldownGlowStyle = statefulIcon and iconConfig.cooldownGlowStyle or "NONE"
    icon.__puiPCMPreviewCooldownGlowColor = iconConfig.cooldownGlowColor
    icon.__puiPCMPreviewCooldownGlowDesign = iconConfig.cooldownGlowDesign
    icon.__puiPCMPreviewAuraGlowStyle = auraGlowStyle
    icon.__puiPCMPreviewAuraGlowColor = auraGlowColor
    icon.__puiPCMPreviewAuraGlowDesign = auraGlowDesign
    icon.__puiPCMPreviewRefreshSource = iconConfig
    icon.__puiPCMPreviewAuraGlowThickness = config.buffGlowThickness
    icon.__puiPCMPreviewAutoAura = auraTracker or iconConfig.activeAuraEnabled == true
    icon.__puiPCMPreviewCooldownSwipeEnabled = iconConfig.showSwipe == true
    icon.__puiPCMPreviewDurationSwipeEnabled = iconConfig.showSwipe == true
    icon.__puiPCMPreviewCooldownTextEnabled = iconConfig.showDuration == true
    icon.__puiPCMPreviewDurationTextEnabled = iconConfig.showDuration == true
    icon.__puiPCMPreviewGlowState = nil
    PCMPreview_HideGlow(icon)

    icon.frame:ClearAllPoints()
    icon.frame:SetPoint(
      "TOP",
      content,
      "TOP",
      0,
      -yOffset
    )
    icon.__puiPCMPreviewLayoutY = yOffset
    icon.frame:SetAlpha(statefulIcon and (previewActive and iconConfig.onCooldownAlpha or iconConfig.readyAlpha) / 100 or 1)
    icon.icon:SetDesaturated(statefulIcon and (
      previewActive and iconConfig.desaturateCooldown == true
        or not previewActive and iconConfig.desaturateReady == true
    ))
    icon.__puiPCMPreviewCooldownEnabled = previewActive and iconConfig.showSwipe == true
    icon.__puiPCMPreviewDuration = 8 + index
    icon.__puiPCMPreviewPhaseOffset = index * 0.7
    icon.__puiPCMPreviewCooldownCycle = nil
    icon.frame:Show()

    if not icon.customLabel then
      icon.customLabel = content:CreateFontString(nil, "OVERLAY")
      Theme.ApplyFont(icon.customLabel, "tiny", 10, "OUTLINE")
    end
    icon.customLabel:ClearAllPoints()
    icon.customLabel:SetPoint("RIGHT", icon.frame, "LEFT", -6, 0)
    icon.customLabel:SetWidth(Round(132 * zoom))
    icon.customLabel:SetJustifyH("RIGHT")
    icon.customLabel:SetText(
      entry.title .. " icon" .. (iconConfig.group > 0 and " (Group " .. tostring(iconConfig.group) .. ")" or "")
    )
    icon.customLabel:Show()

    if not icon.customStrip then
      icon.customStrip = CreateFrame("StatusBar", nil, icon.frame)
      icon.customStrip:SetStatusBarTexture(WHITE_TEXTURE)
      icon.customStrip:SetStatusBarColor(0.25, 0.75, 1, 1)
      icon.customStrip:SetMinMaxValues(0, 3)
    end
    icon.customStrip:ClearAllPoints()
    icon.customStrip:SetPoint("BOTTOMLEFT", icon.frame, "BOTTOMLEFT", 1, 1)
    icon.customStrip:SetPoint("BOTTOMRIGHT", icon.frame, "BOTTOMRIGHT", -1, 1)
    icon.customStrip:SetHeight(math_max(2, Round(3 * zoom)))
    icon.customStrip:SetValue(2)
    icon.customStrip:SetShown(
      entry.kind == "stack" and iconConfig.showStackStrip == true
        or entry.kind == "charge" and iconConfig.showPips == true
    )

    local path = PCMPreview_GetCustomPath(entry)
    PCMPreview_SetInteraction(
      icon.interactions.body,
      entry.title .. " icon",
      "Click to configure this custom icon.",
      { path[1], path[2], path[3], "layout" },
      "layout",
      "showIcon"
    )

    yOffset = yOffset + size + math_max(6, Round(8 * zoom))
  end

  local rowGap = math_max(6, Round(8 * zoom))
  local totalHeight = math_max(0, yOffset - rowGap)
  local centerOffset = Round(math_max(0, (content:GetHeight() - totalHeight) * 0.5))

  for index = 1, #barEntries do
    local bar = panel.__puiPCMPreviewBars[index]
    bar.frame:ClearAllPoints()
    bar.frame:SetPoint(
      "TOP",
      content,
      "TOP",
      0,
      -(centerOffset + bar.__puiPCMPreviewLayoutY)
    )
  end

  for index = 1, #iconEntries do
    local icon = panel.__puiPCMPreviewIcons[index]
    icon.frame:ClearAllPoints()
    icon.frame:SetPoint(
      "TOP",
      content,
      "TOP",
      0,
      -(centerOffset + icon.__puiPCMPreviewLayoutY)
    )
  end
end

local function PCMPreview_ConfigureConsumablesPanel(box, panel)
  local cfg = DB.GetConsumableTrackerDB()
  local definitions = Cooldowns:GetConsumableTrackerDefinitions()
  local entries = {}

  for index = 1, #definitions do
    local definition = definitions[index]
    local slot = cfg.slots[definition.key]
    if slot.enabled ~= false then
      entries[#entries + 1] = {
        definition = definition,
        slot = slot,
      }
    end
  end

  table_sort(entries, function(left, right)
    return (left.slot.order or 99) < (right.slot.order or 99)
  end)

  local visible = {}
  for index = 1, #entries do
    local entry = entries[index]
    local available = entry.definition.spellIDs ~= nil
      or entry.definition.supportsQuality == true
      or entry.definition.previewAvailable == true
    if available or entry.slot.missing ~= "HIDE" then
      entry.available = available
      visible[#visible + 1] = entry
    end
  end

  PCMPreview_EnsureIconCount(box, panel, #visible)

  local content = panel.__puiPCMPreviewContent
  local count = #visible
  local showCounts = cfg.countVisibility ~= "NEVER"

  if count == 0 then
    return
  end

  local displayScale = PCMPreview_GetDisplayScale(panel)
  local spacing = Round(math_max(0, cfg.spacing) * displayScale)
  local availableWidth = math_max(1, content:GetWidth())
  local availableHeight = math_max(1, content:GetHeight())
  local configuredSize = Clamp(cfg.iconSize, 16, 86) * displayScale
  local wrap = math_max(1, math_floor(cfg.wrap))
  local horizontal = cfg.orientation ~= "VERTICAL"
  local primaryNegative = cfg.growth == "LEFT" or cfg.growth == "DOWN"
  local primaryCount = math_min(wrap, count)
  local secondaryCount = math_max(1, math_ceil(count / wrap))
  local widthCount = horizontal and primaryCount or secondaryCount
  local heightCount = horizontal and secondaryCount or primaryCount
  local size = math_max(8, Round(configuredSize))
  local totalWidth = widthCount * size + math_max(0, widthCount - 1) * spacing
  local totalHeight = heightCount * size + math_max(0, heightCount - 1) * spacing
  local startX = Round((availableWidth - totalWidth) * 0.5)
  local startY = -Round((availableHeight - totalHeight) * 0.5)

  for index = 1, count do
    local entry = visible[index]
    local definition = entry.definition
    local icon = panel.__puiPCMPreviewIcons[index]
    local itemID = definition.itemIDs and definition.itemIDs[1]
      or definition.equipSlot and GetInventoryItemID("player", definition.equipSlot)
    local spellID = nil
    if definition.spellIDs then
      for spellIndex = 1, #definition.spellIDs do
        local candidate = definition.spellIDs[spellIndex]
        local isKnown = C_SpellBook.IsSpellInSpellBook(candidate)
        if not issecretvalue(isKnown) and isKnown == true then
          spellID = candidate
          break
        end
      end
      spellID = spellID or definition.spellIDs[1]
    end
    local texture = nil
    if not issecretvalue(spellID) and spellID then
      texture = C_Spell.GetSpellTexture(spellID)
    elseif not issecretvalue(itemID) and itemID then
      texture = C_Item.GetItemIconByID(itemID)
    end
    local qualityAtlas = cfg.showItemQuality
      and definition.supportsQuality
      and Cooldowns:GetConsumableItemQualityAtlas(itemID)
      or nil

    Presentation.Apply("PCMIcon", icon, {
      size = size,
      inset = displayScale,
      backgroundColor = cfg.backgroundColor,
      borderColor = cfg.borderColor,
      borderSize = cfg.borderSize * displayScale,
      cooldownFont = {
        font = cfg.font,
        size = Theme.ResolveFontSize(cfg.cooldownFontSize, "cooldownManager") * displayScale,
        flags = "OUTLINE",
      },
      chargeFont = { font = cfg.font, size = cfg.countFontSize * displayScale, flags = "OUTLINE" },
      keybindFont = { font = cfg.font, size = cfg.keybindFontSize * displayScale, flags = "OUTLINE" },
    }, {
      icon = not issecretvalue(texture) and texture or WHITE_TEXTURE,
      cooldownText = cfg.showCooldownText and tostring(8 + index) or "",
      chargeText = showCounts and tostring(index + 1) or "",
      keybindText = cfg.showKeybinds and (index % 2 == 0 and "S" .. index or tostring(index)) or "",
      qualityAtlas = qualityAtlas,
    })

    local zero = index - 1
    local primary = zero % wrap
    local secondary = math_floor(zero / wrap)
    local x
    local y

    if horizontal then
      x = primary * (size + spacing)
      y = -secondary * (size + spacing)
      if primaryNegative then
        x = totalWidth - size - x
      end
    else
      x = secondary * (size + spacing)
      y = -primary * (size + spacing)
      if not primaryNegative then
        y = -totalHeight + size + primary * (size + spacing)
      end
    end

    icon.frame:ClearAllPoints()
    icon.frame:SetPoint(
      "TOPLEFT",
      content,
      "TOPLEFT",
      Round(startX + x),
      Round(startY + y)
    )
    icon.frame:SetAlpha(entry.available and 1 or cfg.missingAlpha)
    icon.icon:SetDesaturated(not entry.available)
    icon.__puiPCMPreviewCooldownEnabled = entry.available
    icon.__puiPCMPreviewCooldownSwipeEnabled = entry.available
    icon.__puiPCMPreviewDurationSwipeEnabled = entry.available and cfg.showDurationSwipe == true
    icon.__puiPCMPreviewCooldownTextEnabled = entry.available and cfg.showCooldownText == true
    icon.__puiPCMPreviewDurationTextEnabled = entry.available and cfg.showDurationText == true
    icon.__puiPCMPreviewAutoAura = entry.available and cfg.timerSource == "AUTOMATIC"
      and (definition.tracksDuration == true or definition.equipSlot ~= nil or definition.spellIDs ~= nil)
    icon.__puiPCMPreviewAuraGlowStyle = cfg.glowDuringDurationSwipe and "PIXEL" or "NONE"
    icon.__puiPCMPreviewAuraGlowColor = { 1, 0.55, 0.1, 1 }
    icon.__puiPCMPreviewAuraGlowDesign = nil
    icon.__puiPCMPreviewAuraGlowThickness = nil
    icon.__puiPCMPreviewGlowState = nil
    icon.__puiPCMPreviewDuration = 10 + index
    icon.__puiPCMPreviewPhaseOffset = index * 0.6
    icon.__puiPCMPreviewCooldownCycle = nil
    icon.frame:Show()

    PCMPreview_SetInteraction(
      icon.interactions.body,
      definition.label,
      definition.spellIDs and "Click to configure this tracked ability."
        or "Click to configure this tracked item.",
      { "CooldownManager", "consumables", "slots", definition.key },
      nil,
      nil
    )
  end
end
PCMPreview_SortedKeys = P:Def("SortedKeys", PCMPreview_SortedKeys)
PCMPreview_GetCustomEntries = P:Def("GetCustomEntries", PCMPreview_GetCustomEntries)
PCMPreview_GetCustomPath = P:Def("GetCustomPath", PCMPreview_GetCustomPath)
PCMPreview_GetClassBarColor = P:Def("GetClassBarColor", PCMPreview_GetClassBarColor)
PCMPreview_ResetCustomBar = P:Def("ResetCustomBar", PCMPreview_ResetCustomBar)
PCMPreview_LayoutCustomFrame = P:Def("LayoutCustomFrame", PCMPreview_LayoutCustomFrame)
PCMPreview_ConfigureStackSegments = P:Def("ConfigureStackSegments", PCMPreview_ConfigureStackSegments)
PCMPreview_ConfigureChargeSlots = P:Def("ConfigureChargeSlots", PCMPreview_ConfigureChargeSlots)
PCMPreview_ConfigureCustomBar = P:Def("ConfigureCustomBar", PCMPreview_ConfigureCustomBar)
PCMPreview_ConfigureCustomPanel = P:Def("ConfigureCustomPanel", PCMPreview_ConfigureCustomPanel)

Shared.GetClassBarColor = PCMPreview_GetClassBarColor
Shared.GetLiveMaxCharges = PCMPreview_GetLiveMaxCharges
Shared.ConfigureCustomBar = PCMPreview_ConfigureCustomBar
Shared.ConfigureCustomPanel = PCMPreview_ConfigureCustomPanel
Shared.ConfigureConsumablesPanel = PCMPreview_ConfigureConsumablesPanel
