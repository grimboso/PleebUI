local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local _G = _G
local UnitClass = _G.UnitClass
local RAID_CLASS_COLORS = _G.RAID_CLASS_COLORS
local tostring = _G.tostring
local math_max = _G.math.max
local Theme = ns.Theme
local BarWidget = ns.BarWidget
local IconSettings = ns.PCMIconSettings
local GroupManager = ns.PCMGroupManager
local Round = ns.Pixel.Round
local DB = ns.PCM_DBExports
local Cooldowns = ns.Modules.CooldownManager
local _, PLAYER_CLASS = UnitClass("player")
local PLAYER_CLASS_COLOR = RAID_CLASS_COLORS[PLAYER_CLASS]
local P = ns.Pleebug:DropIn({})
local Clamp = ns.Util.Clamp
local UnpackColor = ns.Util.UnpackColor
local Shared = ns.PCMPreviewShared
local PCMPreview_GetEntryPath = Shared.GetEntryPath
local PCMPreview_ConfigureGlow = Shared.ConfigureGlow
local PCMPreview_HideGlow = Shared.HideGlow
local PCMPreview_ConfigureRefreshGlow = Shared.ConfigureRefreshGlow
local PCMPreview_ConfigureCueGlow = Shared.ConfigureCueGlow
local PCMPreview_GetDisplayScale = Shared.GetDisplayScale
local PCMPreview_ApplyFont = Shared.ApplyFont
local PCMPreview_ApplyTextAnchor = Shared.ApplyTextAnchor
local PCMPreview_ApplyBackdrop = Shared.ApplyBackdrop
local PCMPreview_GetGroupEntries = Shared.GetGroupEntries
local PCMPreview_SetInteraction = Shared.SetInteraction
local PCMPreview_CreateInteraction = Shared.CreateInteraction
local PCMPreview_EnsureIconCount = Shared.EnsureIconCount
local PCMPreview_EnsureBarCount = Shared.EnsureBarCount
local PCMPreview = ns.PCMPreview

local function PCMPreview_GetAbilityViewerStyle(root, viewerKey)
  local style = DB.GetStyleDB(root)
  return {
    iconSize = Cooldowns._GetIconSizeForViewer(viewerKey, style),
    spacing = Cooldowns._GetIconSpacingForViewer(viewerKey, style),
    columns = Clamp(style.viewerColumns[viewerKey] or 0, 0, 40),
    rowGrowth = style.viewerRowGrowth[viewerKey] == "UP" and "UP" or "DOWN",
    widthMode = Cooldowns._GetWidthModeForViewer(viewerKey, style),
    fixedWidth = Cooldowns._GetFixedWidthForViewer(viewerKey, style),
  }
end

local function PCMPreview_GetBuffIconStyle(root, viewerKey)
  local style = root.style
  local growth = style.viewerGrowth[viewerKey]
  return {
    iconSize = Clamp(style.viewerSizes[viewerKey] or style.iconSize, 8, 96),
    spacing = Clamp(style.viewerSpacing[viewerKey] or style.iconSpacing, -20, 40),
    columns = Clamp(style.viewerColumns[viewerKey] or 0, 0, 40),
    growth = (growth == "RIGHT" or growth == "LEFT") and growth or "CENTER",
  }
end

local function PCMPreview_GetEffectiveIconText(entry, role, viewerConfig)
  local record = IconSettings:GetRecordForEntry(entry, false)
  local override = record and record[role]
  if not override then
    return viewerConfig, nil
  end

  return {
    font = override.font ~= nil and override.font or viewerConfig.font,
    size = override.size ~= nil and override.size or viewerConfig.size,
    flags = override.flags ~= nil and override.flags or Theme.GetOutlineFlags(viewerConfig, "flags"),
    color = override.color ~= nil and override.color or viewerConfig.color,
    point = override.point ~= nil and override.point or viewerConfig.point,
    offsetX = override.offsetX ~= nil and override.offsetX or viewerConfig.offsetX,
    offsetY = override.offsetY ~= nil and override.offsetY or viewerConfig.offsetY,
  }, override.show
end

local PREVIEW_ABILITY_CAPABILITIES = {
  "COOLDOWN",
  "CHARGE",
  "AURA",
  "TOTEM",
  "EQUIPMENT",
  "ITEM",
}

local function PCMPreview_GetAbilityCapability(entry, index)
  if entry.entryKind == "equipmentSlot" then
    return "EQUIPMENT"
  end
  if entry.entryKind == "spellCategory" then
    return "ITEM"
  end
  if entry.charges == true then
    return "CHARGE"
  end
  if ns.ResourceSettings:GetCooldownCountResourceKey(entry) then
    return "RESOURCE_COUNT"
  end
  if entry.hasAura == true then
    return index % 2 == 0 and "TOTEM" or "AURA"
  end
  return PREVIEW_ABILITY_CAPABILITIES[((index - 1) % #PREVIEW_ABILITY_CAPABILITIES) + 1]
end

local function PCMPreview_LayoutViewerIcons(panel, icons, config, viewerKey, borderThickness)
  local content = panel.__puiPCMPreviewContent
  local count = panel.__puiPCMPreviewVisibleIconCount
  if count == 0 then
    return
  end

  if viewerKey == "EssentialCooldownViewer" or viewerKey == "UtilityCooldownViewer" then
    local plan = ns.PCMAbilityLayout:Plan(viewerKey, count, {
      widthMode = config.widthMode,
      fixedWidth = config.fixedWidth,
      iconSize = config.iconSize,
      spacing = config.spacing,
      firstRowLimit = config.columns,
      rowGrowth = config.rowGrowth,
      borderThickness = borderThickness,
    })

    local displayScale = PCMPreview_GetDisplayScale(panel)
    for index = 1, count do
      local icon = icons[index]
      local item = plan.items[index]
      icon.frame:ClearAllPoints()
      icon.frame:SetPoint(
        "CENTER",
        content,
        "CENTER",
        Round(item.x * displayScale),
        Round(item.y * displayScale)
      )
      local size = math_max(4, Round(item.size * displayScale))
      icon.frame:SetSize(size, size)
      icon.frame:Show()
    end
    return
  end

  local plan = GroupManager:PlanIconGrid(count, config)
  local displayScale = PCMPreview_GetDisplayScale(panel)
  for index = 1, count do
    local frame = icons[index].frame
    local item = plan.items[index]
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", content, "CENTER", Round(item.x * displayScale), Round(item.y * displayScale))
    local size = math_max(4, Round(item.width * displayScale))
    frame:SetSize(size, size)
    frame:Show()
  end
end

local function PCMPreview_ConfigureViewerPanel(box, panel, definition, root)
  local viewerKey = definition.key
  local style = PCMPreview_GetAbilityViewerStyle(root, viewerKey)
  local viewerBorder = Cooldowns.GetBorderConfig(viewerKey)
  local iconBorder = viewerBorder.color
  local counts = DB.GetViewerCountDB(viewerKey)
  local swipe = DB.GetViewerSwipeDB(viewerKey, root)
  local cooldownFont = Cooldowns._ResolveFontOpts("cooldown", viewerKey)
  local chargeFont = Cooldowns._ResolveFontOpts("charge", viewerKey)
  local keybindFont = Cooldowns._ResolveFontOpts("keybind", viewerKey)
  local displayScale = PCMPreview_GetDisplayScale(panel)
  local background = root.style.iconBgColor
  local procGlow = DB.RefreshProcGlow()
  local groupID = box.__puiPCMPreviewGroupID
  if groupID == "overview" then groupID = definition.tab end
  local entries, group, customGroup = PCMPreview_GetGroupEntries(viewerKey, groupID)
  panel.__puiPCMPreviewTitle:SetText(customGroup and customGroup.name or definition.title .. " cooldowns")
  local selectedEntry = IconSettings:GetSelectedEntry(viewerKey)

  PCMPreview_EnsureIconCount(box, panel, #entries)

  local viewerBg = Theme.GetColors().background
  local viewerBorderColor = viewerBorder.enabled
    and viewerBorder.thickness > 0
    and viewerBorder.color
    or { 0, 0, 0, 0 }

  PCMPreview_ApplyBackdrop(
    panel,
    { viewerBg[1], viewerBg[2], viewerBg[3], 0.96 },
    viewerBorderColor,
    math_max(1, viewerBorder.thickness * displayScale)
  )

  PCMPreview_LayoutViewerIcons(
    panel,
    panel.__puiPCMPreviewIcons,
    customGroup and customGroup.layout or style,
    not customGroup and viewerKey or nil,
    viewerBorder.enabled and viewerBorder.thickness or 0
  )

  for index = 1, #entries do
    local entry = entries[index]
    local icon = panel.__puiPCMPreviewIcons[index]
    local effectiveCooldownFont, cooldownShown = PCMPreview_GetEffectiveIconText(
      entry,
      "cooldown",
      cooldownFont
    )
    local effectiveChargeFont = PCMPreview_GetEffectiveIconText(
      entry,
      "charge",
      chargeFont
    )
    local effectiveKeybindFont, keybindShown = PCMPreview_GetEffectiveIconText(
      entry,
      "keybind",
      keybindFont
    )
    local record = IconSettings:GetRecordForEntry(entry, false)
    local effectiveSwipe = IconSettings:ResolveSwipeSettings(record and record.swipe, swipe, false)
    local appearance = record and record.appearance
    local bgR, bgG, bgB, bgA = UnpackColor(
      background,
      { 0, 0, 0, 0.35 }
    )
    local borderR, borderG, borderB, borderA = UnpackColor(iconBorder)
    local swipeR, swipeG, swipeB, swipeA = UnpackColor(
      effectiveSwipe.cooldownColor,
      { 0, 0, 0, 0.8 }
    )

    local capability = PCMPreview_GetAbilityCapability(entry, index)
    local durationText = record and record.cooldown and record.cooldown.durationShow
    if durationText == nil then durationText = Cooldowns:GetDurationCountEnabled(viewerKey) end
    local useAuraLayer = entry.hideAura ~= true
      and effectiveSwipe.source ~= "COOLDOWN"
    local previewState = selectedEntry == entry and IconSettings:GetPreviewState(viewerKey) or nil
    if previewState == nil then
      previewState = useAuraLayer and (capability == "AURA" or capability == "TOTEM")
        and "AURA"
        or "COOLDOWN"
    end
    local customTexture = appearance and appearance.texture or nil
    icon.background:SetVertexColor(bgR, bgG, bgB, bgA)
    icon.icon:SetTexture(customTexture or entry.texture)
    icon.icon:SetVertexColor(1, 1, 1, 1)
    icon.__puiPCMPreviewState = previewState
    icon.__puiPCMPreviewStateViewerKey = selectedEntry == entry and viewerKey or nil
    icon.__puiPCMPreviewAbilityCapability = capability
    icon.__puiPCMPreviewAuraMode = useAuraLayer
    icon.__puiPCMPreviewAutoAura = false
    icon.__puiPCMPreviewAuraAlpha = appearance and appearance.auraAlpha or 1
    icon.__puiPCMPreviewAuraSaturation = appearance and appearance.auraSaturation or nil
    icon.__puiPCMPreviewReadySaturation = appearance and appearance.readySaturation or nil
    local cooldownSaturation = appearance and appearance.cooldownSaturation
    if cooldownSaturation == nil then
      cooldownSaturation = effectiveSwipe.desaturateCooldown and 0 or 1
    end
    icon.__puiPCMPreviewCooldownSaturation = cooldownSaturation
    icon.__puiPCMPreviewResolvedSwipe = effectiveSwipe
    icon.cooldown:SetDrawEdge(effectiveSwipe.cooldownEdge)
    icon.cooldown:SetReverse(effectiveSwipe.reverse)
    icon.cooldown:SetSwipeColor(swipeR, swipeG, swipeB, swipeA)
    icon.cooldown:SetShown(effectiveSwipe.showCooldown)
    icon.__puiPCMPreviewCooldownEnabled = effectiveSwipe.showCooldown
    icon.__puiPCMPreviewCooldownSwipeEnabled = effectiveSwipe.showCooldown
    icon.__puiPCMPreviewDurationSwipeEnabled = effectiveSwipe.showDuration
    icon.__puiPCMPreviewReadyAlpha = appearance and appearance.readyAlpha or 1
    icon.__puiPCMPreviewCooldownAlpha = appearance and appearance.cooldownAlpha or 1
    icon.__puiPCMPreviewReadyGlowStyle = appearance and appearance.readyGlowStyle or "NONE"
    icon.__puiPCMPreviewReadyGlowColor = appearance and appearance.readyGlowColor or { 1, 1, 1, 1 }
    icon.__puiPCMPreviewReadyGlowDesign = appearance and appearance.readyGlowDesign
    icon.__puiPCMPreviewCooldownGlowStyle = appearance and appearance.cooldownGlowStyle or "NONE"
    icon.__puiPCMPreviewCooldownGlowColor = appearance and appearance.cooldownGlowColor or { 1, 1, 1, 1 }
    icon.__puiPCMPreviewCooldownGlowDesign = appearance and appearance.cooldownGlowDesign
    icon.__puiPCMPreviewAuraGlowStyle = appearance and appearance.auraGlowStyle or "NONE"
    icon.__puiPCMPreviewAuraGlowColor = appearance and appearance.auraGlowColor or { 1, 1, 1, 1 }
    icon.__puiPCMPreviewAuraGlowDesign = appearance and appearance.auraGlowDesign
    icon.__puiPCMPreviewRefreshSource = appearance and appearance.refreshGlowStyle and appearance
      or DB.GetViewerRefreshGlowDB(viewerKey)
    PCMPreview_ConfigureCueGlow(icon, icon.frame, entry, viewerKey)
    icon.__puiPCMPreviewAuraGlowThickness = nil
    icon.__puiPCMPreviewGlowState = nil
    icon.__puiPCMPreviewDuration = 7 + index * 2
    icon.__puiPCMPreviewPhaseOffset = index * 0.8
    icon.__puiPCMPreviewCooldownCycle = nil

    PCMPreview_ApplyBackdrop(
      icon.frame,
      { 0.03, 0.03, 0.04, 1 },
      { borderR, borderG, borderB, borderA },
      2 * displayScale
    )
    PCMPreview_ApplyBackdrop(
      icon.selection,
      { 0, 0, 0, 0 },
      definition.accent,
      2 * displayScale
    )

    PCMPreview_ApplyFont(icon.cooldownText, effectiveCooldownFont, "body", 11, displayScale)
    PCMPreview_ApplyFont(icon.chargeText, effectiveChargeFont, "tiny", 10, displayScale)
    PCMPreview_ApplyFont(icon.keybindText, effectiveKeybindFont, "tiny", 8, displayScale)

    PCMPreview_ApplyTextAnchor(
      icon.cooldownText,
      icon.frame,
      "cooldown",
      effectiveCooldownFont,
      displayScale
    )
    PCMPreview_ApplyTextAnchor(
      icon.chargeText,
      icon.frame,
      "charge",
      effectiveChargeFont,
      displayScale
    )
    PCMPreview_ApplyTextAnchor(
      icon.keybindText,
      icon.frame,
      "keybind",
      effectiveKeybindFont,
      displayScale
    )

    local showCooldownText = cooldownShown == nil and counts.cooldown or cooldownShown
    local showDurationText = durationText
    if capability == "CHARGE"
      and record
      and record.cooldown
      and record.cooldown.rechargeShow ~= nil
    then
      showCooldownText = record.cooldown.rechargeShow == true
    end
    local showChargeText = IconSettings:ResolveCountVisibility(entry, counts.charge)
    local showKeybindText = keybindShown == nil and counts.keybind or keybindShown
    showCooldownText = effectiveSwipe.cooldownEnabled and showCooldownText
    icon.__puiPCMPreviewCooldownTextEnabled = showCooldownText
    icon.__puiPCMPreviewDurationTextEnabled = showDurationText
    icon.cooldownText:SetShown(showCooldownText)
    icon.chargeText:SetShown(
      showChargeText
        and (capability == "CHARGE" or capability == "RESOURCE_COUNT" or capability == "AURA" or capability == "TOTEM")
    )
    icon.keybindText:SetShown(showKeybindText)
    icon.keybindText:SetText(index <= 4 and tostring(index) or "S" .. tostring(index - 4))

    local iconOverridePath = PCMPreview_GetEntryPath(entry, customGroup and groupID or definition.tab)

    local function SelectIcon()
      IconSettings:Select(viewerKey, entry.settingsKey)
      PCMPreview.RefreshBox(box)
    end

    icon.selection:SetShown(selectedEntry == entry)

    PCMPreview_SetInteraction(
      icon.interactions.body,
      entry.name,
      "Click to configure this icon's overrides.",
      iconOverridePath,
      nil,
      nil,
      SelectIcon,
      group,
      panel.__puiPCMPreviewIcons,
      index,
      entries
    )

    local showGlow = (entry.viewerKey or viewerKey) == "EssentialCooldownViewer"
      and (not root.glow or root.glow.enabled ~= false)
      and index == 1

    icon.glow:Hide()
    icon.__puiPCMPreviewProc = icon.__puiPCMPreviewProc or {}
    PCMPreview_ConfigureGlow(
      icon.__puiPCMPreviewProc,
      icon.frame,
      math_max(1, icon.frame:GetWidth()),
      math_max(1, icon.frame:GetHeight()),
      showGlow and procGlow.style or "NONE",
      procGlow.color,
      procGlow.design
    )
  end
end

local function PCMPreview_ConfigureBuffIconPanel(box, panel, root, pcmRoot)
  local viewerKey = "BuffIconCooldownViewer"
  local style = PCMPreview_GetBuffIconStyle(root, viewerKey)
  local viewerBorder = Cooldowns.GetBorderConfig(viewerKey)
  local fonts = DB.GetProfileBuffsViewerFontDB(viewerKey)
  local countFont = fonts.cooldown
  local stackFont = fonts.charge
  local displayScale = PCMPreview_GetDisplayScale(panel)
  local entries, group = PCMPreview_GetGroupEntries(viewerKey, "buff-icons")
  local selectedEntry = IconSettings:GetSelectedEntry(viewerKey)

  PCMPreview_EnsureIconCount(box, panel, #entries)

  local colors = Theme.GetColors()
  local viewerBorderColor = viewerBorder.enabled
    and viewerBorder.thickness > 0
    and viewerBorder.color
    or { 0, 0, 0, 0 }

  PCMPreview_ApplyBackdrop(
    panel,
    { colors.background[1], colors.background[2], colors.background[3], 0.96 },
    viewerBorderColor,
    math_max(1, viewerBorder.thickness * displayScale)
  )

  PCMPreview_LayoutViewerIcons(panel, panel.__puiPCMPreviewIcons, style)

  for index = 1, #entries do
    local entry = entries[index]
    local icon = panel.__puiPCMPreviewIcons[index]
    local effectiveCountFont, countShown = PCMPreview_GetEffectiveIconText(entry, "cooldown", countFont)
    local effectiveStackFont, stackShown = PCMPreview_GetEffectiveIconText(entry, "charge", stackFont)
    local record = IconSettings:GetRecordForEntry(entry, false)
    local appearance = record and record.appearance or nil
    local swipe = IconSettings:ResolveSwipeSettings(record and record.swipe, DB.GetViewerSwipeDB(viewerKey, pcmRoot), true)
    local br, bg, bb, ba = UnpackColor(viewerBorder.color)

    local customTexture = appearance and appearance.texture or nil
    icon.icon:SetTexture(customTexture or entry.texture)
    icon.icon:SetVertexColor(1, 1, 1, 1)
    icon.__puiPCMPreviewState = selectedEntry == entry and IconSettings:GetPreviewState(viewerKey) or "AURA"
    icon.__puiPCMPreviewStateViewerKey = selectedEntry == entry and viewerKey or nil
    icon.__puiPCMPreviewAuraAlpha = appearance and appearance.auraAlpha or 1
    icon.__puiPCMPreviewAuraSaturation = appearance and appearance.auraSaturation or nil
    icon.__puiPCMPreviewReadySaturation = nil
    icon.__puiPCMPreviewCooldownSaturation = nil
    icon.__puiPCMPreviewReadyGlowStyle = "NONE"
    icon.__puiPCMPreviewReadyGlowColor = nil
    icon.__puiPCMPreviewCooldownGlowStyle = "NONE"
    icon.__puiPCMPreviewCooldownGlowColor = nil
    icon.__puiPCMPreviewAuraGlowStyle = appearance and appearance.auraGlowStyle or "NONE"
    icon.__puiPCMPreviewAuraGlowColor = appearance and appearance.auraGlowColor or { 1, 1, 1, 1 }
    icon.__puiPCMPreviewAuraGlowDesign = appearance and appearance.auraGlowDesign
    icon.__puiPCMPreviewRefreshSource = appearance and appearance.refreshGlowStyle and appearance
      or DB.GetViewerRefreshGlowDB(viewerKey)
    PCMPreview_ConfigureCueGlow(icon, icon.frame, entry, viewerKey)
    icon.__puiPCMPreviewAuraGlowThickness = nil
    icon.__puiPCMPreviewGlowState = nil
    icon.__puiPCMPreviewResolvedSwipe = nil
    icon.cooldown:SetDrawEdge(swipe.showDuration and swipe.durationEdge)
    local er, eg, eb, ea = UnpackColor(swipe.durationEdgeColor, { 1, 1, 1, 1 })
    icon.cooldown:SetEdgeColor(er, eg, eb, ea)
    icon.cooldown:SetReverse(swipe.durationReverse)
    local sr, sg, sb, sa = UnpackColor(swipe.durationColor, { 0, 0, 0, 0.8 })
    icon.cooldown:SetSwipeColor(sr, sg, sb, sa)
    icon.cooldown:SetShown(swipe.showDuration)
    icon.__puiPCMPreviewCooldownEnabled = swipe.showDuration
    icon.__puiPCMPreviewCooldownSwipeEnabled = nil
    icon.__puiPCMPreviewDurationSwipeEnabled = nil
    icon.__puiPCMPreviewDuration = 9 + index * 2
    icon.__puiPCMPreviewPhaseOffset = index * 0.6
    icon.__puiPCMPreviewCooldownCycle = nil
    icon.__puiPCMPreviewAuraMode = true

    local showCountText = countShown == nil or countShown == true
    local showStackText = (stackShown == nil or stackShown == true) and index % 2 == 0
    icon.cooldownText:SetShown(showCountText)
    icon.chargeText:SetShown(showStackText)
    icon.keybindText:Hide()
    icon.glow:Hide()

    PCMPreview_ApplyFont(icon.cooldownText, effectiveCountFont, "body", 10, displayScale)
    PCMPreview_ApplyFont(icon.chargeText, effectiveStackFont, "tiny", 10, displayScale)
    PCMPreview_ApplyTextAnchor(
      icon.cooldownText,
      icon.frame,
      "cooldown",
      effectiveCountFont,
      displayScale
    )
    PCMPreview_ApplyTextAnchor(
      icon.chargeText,
      icon.frame,
      "charge",
      effectiveStackFont,
      displayScale
    )
    PCMPreview_ApplyBackdrop(
      icon.frame,
      { 0.03, 0.03, 0.04, 1 },
      { br, bg, bb, ba },
      2 * displayScale
    )
    PCMPreview_ApplyBackdrop(
      icon.selection,
      { 0, 0, 0, 0 },
      { 0.85, 0.55, 0.2, 1 },
      2 * displayScale
    )

    local iconOverridePath = PCMPreview_GetEntryPath(entry, "buff-icons")

    local function SelectIcon()
      IconSettings:Select(viewerKey, entry.settingsKey)
      PCMPreview.RefreshBox(box)
    end

    icon.selection:SetShown(selectedEntry == entry)
    PCMPreview_SetInteraction(
      icon.interactions.body,
      entry.name,
      "Click to configure this buff icon's overrides.",
      iconOverridePath,
      nil,
      nil,
      SelectIcon,
      group,
      panel.__puiPCMPreviewIcons,
      index,
      entries
    )

  end
end

local function PCMPreview_ConfigureBuffBarPanel(box, panel, style)
  local config = style.buffBar
  local groupID = box.__puiPCMPreviewGroupID
  local entries, group, customGroup = PCMPreview_GetGroupEntries("BuffBarCooldownViewer", groupID)
  panel.__puiPCMPreviewTitle:SetText(customGroup and customGroup.name or "Buff bars")
  if customGroup then
    config = Mixin({}, config, customGroup.layout)
  end
  local vertical, _, thickness, iconPlacement, showIcon, iconSize, barWidth, barHeight, rowWidth, rowHeight =
    ns.Modules.PCM_BuffBars.GetLayoutGeometry(config)
  local spacing = Clamp(config.rowSpacing, customGroup and -20 or 0, 40)
  local content = panel.__puiPCMPreviewContent
  local previewZoom = PCMPreview_GetDisplayScale(panel)
  local displayThickness = math_max(6, Round(thickness * previewZoom))
  local displaySpacing = Round(spacing * previewZoom)
  local displayIconSize = math_max(1, Round(iconSize * previewZoom))
  barWidth = math_max(1, Round(barWidth * previewZoom))
  barHeight = math_max(1, Round(barHeight * previewZoom))
  rowWidth = math_max(1, Round(rowWidth * previewZoom))
  rowHeight = math_max(1, Round(rowHeight * previewZoom))

  local texture = BarWidget.ResolveStatusBarTexture(config.texture)
  local bgR, bgG, bgB, bgA = UnpackColor(style.buffBarBgColor)
  local borderR, borderG, borderB, borderA = UnpackColor(config.borderColor)
  local borderThickness = Clamp(config.borderThickness, 0, 12)
  local arranging = group and group.data.arrangeWithPleebUI == true
  local grow = not customGroup and config.layoutMode == "GROW" and not arranging
  local displayCount = 0
  for index = 1, #entries do
    if not grow or index % 3 ~= 2 then
      displayCount = displayCount + 1
    end
  end
  local totalWidth
  local totalHeight

  if vertical then
    totalWidth = displayCount > 0
      and displayCount * rowWidth + (displayCount - 1) * displaySpacing
      or 0
    totalHeight = rowHeight
  else
    totalWidth = rowWidth
    totalHeight = displayCount > 0
      and displayCount * rowHeight + (displayCount - 1) * displaySpacing
      or 0
  end

  local startX = Round((content:GetWidth() - totalWidth) * 0.5)
  local startY = -Round(math_max(0, (content:GetHeight() - totalHeight) * 0.5))
  local growthDirection = config.growthDirection
  local reverseFill = vertical
    and config.drainDirection == "TOP_TO_BOTTOM"
    or (not vertical and config.drainDirection == "LEFT_TO_RIGHT")
  local fillR, fillG, fillB, fillA
  if style.buffBarUseClassColor ~= false then
    fillR, fillG, fillB, fillA = PLAYER_CLASS_COLOR.r, PLAYER_CLASS_COLOR.g, PLAYER_CLASS_COLOR.b, 1
  else
    fillR, fillG, fillB, fillA = UnpackColor(style.buffBarColor, { 1, 0.6, 0, 1 })
  end

  PCMPreview_EnsureBarCount(panel, #entries)

  local visibleIndex = 0
  for index = 1, #entries do
    local entry = entries[index]
    local bar = panel.__puiPCMPreviewBars[index]
    local sampleActive = not grow or index % 3 ~= 2
    if sampleActive then
      visibleIndex = visibleIndex + 1
    end
    local slotIndex = grow and visibleIndex or index
    local growthIndex
    local x
    local y

    if vertical then
      growthIndex = growthDirection == "LEFT" and (displayCount - slotIndex) or (slotIndex - 1)
      x = startX + growthIndex * (rowWidth + displaySpacing)
      y = startY
    else
      growthIndex = growthDirection == "UP" and (displayCount - slotIndex) or (slotIndex - 1)
      x = startX
      y = startY - growthIndex * (rowHeight + displaySpacing)
    end

    bar.frame:ClearAllPoints()
    bar.frame:SetPoint("TOPLEFT", content, "TOPLEFT", x, y)
    bar.frame:SetSize(rowWidth, rowHeight)
    bar.frame:SetShown(sampleActive)

    bar.label:SetParent(bar.valueTextFrame)
    bar.label:ClearAllPoints()
    bar.label:SetWordWrap(false)
    bar.label:SetShown(not vertical and config.showName == true)
    if not vertical then
      bar.label:SetPoint("LEFT", bar.status, "LEFT", 5 * previewZoom, 0)
      bar.label:SetPoint("RIGHT", bar.status, "RIGHT", -32 * previewZoom, 0)
      bar.label:SetJustifyH("LEFT")
    end

    bar.iconFrame:SetShown(showIcon)
    bar.icon:SetShown(showIcon)
    bar.status:ClearAllPoints()

    if showIcon then
      bar.iconFrame:ClearAllPoints()
      bar.iconFrame:SetSize(displayIconSize, displayIconSize)

      if vertical then
        if iconPlacement == "BOTTOM" then
          bar.iconFrame:SetPoint("BOTTOM", bar.frame, "BOTTOM", 0, 0)
          bar.status:SetPoint("BOTTOM", bar.iconFrame, "TOP", 0, 0)
        else
          bar.iconFrame:SetPoint("TOP", bar.frame, "TOP", 0, 0)
          bar.status:SetPoint("TOP", bar.iconFrame, "BOTTOM", 0, 0)
        end
      elseif iconPlacement == "RIGHT" then
        bar.iconFrame:SetPoint("RIGHT", bar.frame, "RIGHT", 0, 0)
        bar.status:SetPoint("RIGHT", bar.iconFrame, "LEFT", 0, 0)
      else
        bar.iconFrame:SetPoint("LEFT", bar.frame, "LEFT", 0, 0)
        bar.status:SetPoint("LEFT", bar.iconFrame, "RIGHT", 0, 0)
      end
    else
      bar.status:SetPoint("CENTER", bar.frame, "CENTER", 0, 0)
    end

    bar.status:SetSize(barWidth, barHeight)
    bar.valueTextFrame:ClearAllPoints()
    bar.valueTextFrame:SetAllPoints(bar.status)
    bar.icon:SetTexture(entry.texture)
    bar.icon:SetVertexColor(1, 1, 1, 1)
    bar.background:SetVertexColor(bgR, bgG, bgB, bgA)
    bar.status:SetStatusBarTexture(texture)
    bar.status:SetStatusBarColor(fillR, fillG, fillB, fillA)
    bar.status:SetOrientation(vertical and "VERTICAL" or "HORIZONTAL")
    bar.status:SetReverseFill(reverseFill)

    Theme.ApplyFont(bar.label, "body", math_max(4, math.min(12, thickness - 4)) * previewZoom, "OUTLINE")
    Theme.ApplyFont(bar.valueText, "tiny", math_max(4, displayThickness * 0.42), "OUTLINE")

    bar.label:SetText(entry.name)
    if not bar.orderInteraction then
      bar.orderInteraction = PCMPreview_CreateInteraction(box, bar.frame, bar.frame, bar.frame:GetFrameLevel() + 30)
    end
    PCMPreview_SetInteraction(
      bar.orderInteraction, entry.name, "Click to open settings.",
      PCMPreview_GetEntryPath(entry, groupID), nil, nil, nil,
      group, panel.__puiPCMPreviewBars, index, entries
    )
    bar.valueText:SetText("12")
    bar.__puiPCMPreviewMode = "duration"
    bar.__puiPCMPreviewDuration = 15 + index * 4
    bar.__puiPCMPreviewPhaseOffset = index * 1.4
    bar.__puiPCMPreviewDurationStatus = bar.status
    bar.__puiPCMPreviewDurationText = bar.valueText
    bar.__puiPCMPreviewDurationDrain = true

    local refreshGlow = DB.GetViewerRefreshGlowDB("BuffBarCooldownViewer")
    bar.__puiPCMPreviewRefreshGlowEnabled = refreshGlow.refreshGlowStyle ~= nil
    if bar.__puiPCMPreviewRefreshGlowEnabled then
      PCMPreview_ConfigureRefreshGlow(
        bar,
        bar.frame,
        refreshGlow.refreshGlowStyle,
        refreshGlow.refreshGlowColor,
        refreshGlow.refreshGlowDesign
      )
    elseif bar.__puiPCMPreviewRefresh then
      PCMPreview_HideGlow(bar.__puiPCMPreviewRefresh)
    end
    PCMPreview_ConfigureCueGlow(bar, bar.frame, entry, "BuffBarCooldownViewer")

    local visualBorder = borderThickness > 0
      and { borderR, borderG, borderB, borderA }
      or { 0, 0, 0, 0 }

    PCMPreview_ApplyBackdrop(
      bar.frame,
      { bgR, bgG, bgB, bgA },
      visualBorder,
      math_max(1, borderThickness * previewZoom)
    )
  end
end
PCMPreview_GetAbilityViewerStyle = P:Def("GetAbilityViewerStyle", PCMPreview_GetAbilityViewerStyle)
PCMPreview_GetBuffIconStyle = P:Def("GetBuffIconStyle", PCMPreview_GetBuffIconStyle)
PCMPreview_GetEffectiveIconText = P:Def("GetEffectiveIconText", PCMPreview_GetEffectiveIconText)
PCMPreview_LayoutViewerIcons = P:Def("LayoutViewerIcons", PCMPreview_LayoutViewerIcons)
PCMPreview_ConfigureViewerPanel = P:Def("ConfigureViewerPanel", PCMPreview_ConfigureViewerPanel)
PCMPreview_ConfigureBuffIconPanel = P:Def("ConfigureBuffIconPanel", PCMPreview_ConfigureBuffIconPanel)
PCMPreview_ConfigureBuffBarPanel = P:Def("ConfigureBuffBarPanel", PCMPreview_ConfigureBuffBarPanel)

Shared.ConfigureViewerPanel = PCMPreview_ConfigureViewerPanel
Shared.ConfigureBuffIconPanel = PCMPreview_ConfigureBuffIconPanel
Shared.ConfigureBuffBarPanel = PCMPreview_ConfigureBuffBarPanel
