local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local P = ns.Pleebug:DropIn({})
local _G = _G
local CreateFrame = _G.CreateFrame
local C_Spell = _G.C_Spell
local C_Timer = _G.C_Timer
local GetCursorPosition = _G.GetCursorPosition
local GetTime = _G.GetTime
local InCombatLockdown = _G.InCombatLockdown
local UIParent = _G.UIParent
local ipairs = _G.ipairs
local math_floor = _G.math.floor
local math_max = _G.math.max
local math_min = _G.math.min
local pairs = _G.pairs
local tostring = _G.tostring
local Theme = ns.Theme
local AuraButtons = ns.UFAuraButtons
local AuraLayout = ns.UFAuraLayout
local Shared = ns.UFPreviewShared
local DISPEL_PREVIEW_INTERVAL = Shared.DISPEL_PREVIEW_INTERVAL
local DISPEL_PREVIEW_TYPES = Shared.DISPEL_PREVIEW_TYPES
local UNIT_FRAME_PREVIEW_CLASS_TOKENS = Shared.UNIT_FRAME_PREVIEW_CLASS_TOKENS
local INLINE_PARTY_PREVIEW_DEFAULT_MEMBERS = Shared.INLINE_PARTY_PREVIEW_DEFAULT_MEMBERS
local INLINE_RAID_PREVIEW_DEFAULT_GROUPS = Shared.INLINE_RAID_PREVIEW_DEFAULT_GROUPS
local INLINE_RAID_PREVIEW_DEFAULT_MEMBERS_PER_GROUP = Shared.INLINE_RAID_PREVIEW_DEFAULT_MEMBERS_PER_GROUP
local AURA_PREVIEW_SNAP_RADIUS_PX = Shared.AURA_PREVIEW_SNAP_RADIUS_PX
local CopyPreviewPath = Shared.CopyPreviewPath
local ApplyDispelPreviewVisuals = Shared.ApplyDispelPreviewVisuals
local SetAuraPreviewSelected = Shared.SetAuraPreviewSelected
local AcquireAuraPreviewIcon = Shared.AcquireAuraPreviewIcon
local EnableAuraPreviewDurationUpdates = Shared.EnableAuraPreviewDurationUpdates
local IsUnitFrameOverviewPath = Shared.IsUnitFrameOverviewPath
local IsDispelPreviewOptionsPath = Shared.IsDispelPreviewOptionsPath
local GetPreviewAuraSample = Shared.GetPreviewAuraSample
local GetPreviewScale = Shared.GetPreviewScale
local BuildAuraPreviewFrame = Shared.BuildAuraPreviewFrame
local Preview = ns.UFPreview

local AURA_PREVIEW_ANCHOR_POINTS = {
  "TOPLEFT",
  "TOP",
  "TOPRIGHT",
  "LEFT",
  "CENTER",
  "RIGHT",
  "BOTTOMLEFT",
  "BOTTOM",
  "BOTTOMRIGHT",
}

local StartAuraPreviewDrag
local StopAuraPreviewDrag
local BuildAuraManagerDisplayPath
local FocusAuraManagerOption
local NavigateAuraPreviewElement
local BuildAuraPreviewDisplay
local CenterGroupedAuraPreviewPositions
local BuildPartyAuraPreviewPositions
local BuildRaidAuraPreviewPositions

local function CopyAuraPreviewContext(context)
  local output = {}

  for key, value in pairs(context) do
    output[key] = value
  end

  return output
end

local function GetInlineGroupedPreviewDensity(box)
  local density = box.__puiInlineGroupedPreviewDensity

  if density then
    return density
  end

  density = {
    partyMembers = INLINE_PARTY_PREVIEW_DEFAULT_MEMBERS,
    raidGroups = INLINE_RAID_PREVIEW_DEFAULT_GROUPS,
    raidMembersPerGroup = INLINE_RAID_PREVIEW_DEFAULT_MEMBERS_PER_GROUP,
  }
  box.__puiInlineGroupedPreviewDensity = density
  return density
end

local function GetInlineGroupedPreviewInsets(box, context)
  local topInset = 8

  if context.supportsAuraManager then
    topInset = topInset
      + box.__puiAuraCreateToolbarHeight
      + 38
      + box.__puiAuraInteractionHintHeight
  end

  local bottomInset = context.unitKey == "raid" and 86 or 64
  return {
    left = 8,
    right = 8,
    top = topInset,
    bottom = bottomInset,
  }
end

local function RenderInlineGroupedPreview(box, addon, context)
  local density = GetInlineGroupedPreviewDensity(box)
  local positions
  local effectiveScale = GetPreviewScale(context.previewZoom)
  local insets = GetInlineGroupedPreviewInsets(box, context)

  if context.unitKey == "raid" then
    positions = BuildRaidAuraPreviewPositions(
      box,
      context.frameDB,
      density.raidGroups,
      density.raidMembersPerGroup,
      effectiveScale,
      insets
    )
  else
    positions = BuildPartyAuraPreviewPositions(
      box,
      context.frameDB,
      density.partyMembers,
      effectiveScale,
      insets
    )
  end

  local primaryContext

  if context.dispelPreview then
    box.__puiDispelPreviewEntries = {}
  end

  for memberIndex, position in ipairs(positions) do
    local memberContext = CopyAuraPreviewContext(context)
    local classToken = UNIT_FRAME_PREVIEW_CLASS_TOKENS[
      ((memberIndex - 1) % #UNIT_FRAME_PREVIEW_CLASS_TOKENS) + 1
    ]

    memberContext.addon = addon
    memberContext.allowDrag = memberIndex == 1 and context.allowDrag == true
    memberContext.supportsAuraManager = memberIndex == 1
      and context.supportsAuraManager == true
    memberContext.sampleIndex = memberIndex
    memberContext.previewHealth = 38 + ((memberIndex * 13) % 59)
    memberContext.previewPower = 20 + ((memberIndex * 17) % 73)
    memberContext.previewClassToken = classToken
    memberContext.previewX = position.x
    memberContext.previewY = position.y

    if context.unitKey == "raid" then
      memberContext.previewName = "G"
        .. tostring(position.groupIndex)
        .. " "
        .. classToken
    else
      memberContext.previewName = "Party "
        .. tostring(memberIndex)
        .. " "
        .. classToken
    end

    BuildAuraPreviewFrame(box, box:GetCanvas(), memberContext)

    if context.dispelPreview then
      local entries = box.__puiDispelPreviewEntries
      entries[#entries + 1] = {
        frame = memberContext.frame,
        context = memberContext,
      }
    end

    if memberIndex == 1 then
      primaryContext = memberContext

      if not context.dispelPreview then
        for displayIndex, display in ipairs(ns.UFAuraFilters.GetSortedDisplays(memberContext.displays)) do
          local previewDisplay = BuildAuraPreviewDisplay(
            box,
            memberContext,
            display,
            displayIndex
          )

          if previewDisplay then
            box.__puiAuraPreviewDisplays[display.id] = previewDisplay
          end
        end
      end
    end
  end

  return primaryContext
end

BuildAuraManagerDisplayPath = function(context, display)
  local path = CopyPreviewPath(context.managerPath)

  if display.builtInKey == "DEFAULT_BUFF" then
    path[#path + 1] = "buffs"
  elseif display.builtInKey == "DEFENSIVES_EXTERNALS" then
    path[#path + 1] = "defensives"
  elseif display.builtInKey == "IMPORTANT_BUFFS" then
    path[#path + 1] = "important"
  elseif display.builtInKey == "DEFAULT_DEBUFF" then
    path[#path + 1] = "debuffs"
  else
    path[#path + 1] = "display_" .. tostring(display.id)
  end

  return path
end

local function ShowAuraPreviewTooltip(owner, title, description)
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:SetText(title, 1, 1, 1)

  GameTooltip:AddLine(description, 0.82, 0.82, 0.82, true)
  GameTooltip:Show()
end

local function HideAuraPreviewTooltip()
  GameTooltip:Hide()
end

local function DismissAuraPreviewHint(context)
  if context.previewHintSeen then
    return
  end

  context.previewHintSeen = true
  context.selectionDB.auraPreviewHintSeen = true

  Shared.UpdateAuraPreviewHint(context.box, context)
end

local function AuraManagerOptionPathMatches(path, sectionKey, optionKey)
  if not path then
    return false
  end

  for index = 1, #path - 1 do
    if path[index] == sectionKey and path[index + 1] == optionKey then
      return true
    end
  end

  return false
end

local function FindAuraManagerOptionWidget(root, sectionKey, optionKey)
  local targetWidget
  local targetScroll

  local function Walk(widget, scrollWidget)
    if widget.type == "ScrollFrame" then
      scrollWidget = widget
    end

    if AuraManagerOptionPathMatches(widget:GetUserDataTable().path, sectionKey, optionKey) then
      targetWidget = widget
      targetScroll = scrollWidget
      return true
    end

    for _, child in ipairs(widget.children or {}) do
      if Walk(child, scrollWidget) then
        return true
      end
    end

    return false
  end

  Walk(root)
  return targetWidget, targetScroll
end

local function ShowAuraManagerOptionGlow(targetFrame)
  local glow = Preview.__puiAuraManagerOptionGlow

  if not glow then
    glow = CreateFrame("Frame", nil, UIParent)

    local function CreateEdge()
      local edge = glow:CreateTexture(nil, "OVERLAY")
      edge:SetColorTexture(1, 1, 1, 1)
      return edge
    end

    glow.top = CreateEdge()
    glow.bottom = CreateEdge()
    glow.left = CreateEdge()
    glow.right = CreateEdge()

    glow.top:SetHeight(2)
    glow.top:SetPoint("TOPLEFT")
    glow.top:SetPoint("TOPRIGHT")
    glow.bottom:SetHeight(2)
    glow.bottom:SetPoint("BOTTOMLEFT")
    glow.bottom:SetPoint("BOTTOMRIGHT")
    glow.left:SetWidth(2)
    glow.left:SetPoint("TOPLEFT", glow.top, "BOTTOMLEFT")
    glow.left:SetPoint("BOTTOMLEFT", glow.bottom, "TOPLEFT")
    glow.right:SetWidth(2)
    glow.right:SetPoint("TOPRIGHT", glow.top, "BOTTOMRIGHT")
    glow.right:SetPoint("BOTTOMRIGHT", glow.bottom, "TOPRIGHT")

    Preview.__puiAuraManagerOptionGlow = glow
  end

  local color = Theme.GetColors().accent

  glow:SetParent(targetFrame)
  glow:ClearAllPoints()
  glow:SetAllPoints(targetFrame)
  glow:SetFrameLevel(targetFrame:GetFrameLevel() + 20)
  glow.top:SetColorTexture(color[1], color[2], color[3], 1)
  glow.bottom:SetColorTexture(color[1], color[2], color[3], 1)
  glow.left:SetColorTexture(color[1], color[2], color[3], 1)
  glow.right:SetColorTexture(color[1], color[2], color[3], 1)
  glow.elapsed = 0
  glow:SetAlpha(1)
  glow:Show()
  glow:SetScript("OnUpdate", function(self, elapsed)
    self.elapsed = self.elapsed + elapsed

    if self.elapsed >= 0.8 then
      self:Hide()
      self:SetScript("OnUpdate", nil)
      return
    end

    self:SetAlpha(1 - self.elapsed / 0.8)
  end)
end

FocusAuraManagerOption = function(sectionKey, optionKey)
  C_Timer.After(0.05, function()
    local optionsFrame = ns.Addon._OptionsWindow
    local shell = optionsFrame and optionsFrame.__puiPageShell
    local root = shell and shell.acdContainer

    if not root then
      return
    end

    local targetWidget, scrollWidget = FindAuraManagerOptionWidget(root, sectionKey, optionKey)
    if not targetWidget then
      return
    end

    local targetFrame = targetWidget.frame

    if scrollWidget then
      local contentTop = scrollWidget.content:GetTop()
      local targetTop = targetFrame:GetTop()
      local scrollRange = math_max(0, scrollWidget.content:GetHeight() - scrollWidget.scrollframe:GetHeight())

      if contentTop and targetTop and scrollRange > 0 then
        local offset = math_min(scrollRange, math_max(0, contentTop - targetTop - 24))
        scrollWidget.scrollbar:SetValue(offset / scrollRange * 1000)
      end
    end

    C_Timer.After(0.1, function()
      ShowAuraManagerOptionGlow(targetFrame)
    end)
  end)
end

NavigateAuraPreviewElement = function(previewDisplay, sectionKey, optionKey)
  local context = previewDisplay.context
  local path = BuildAuraManagerDisplayPath(context, previewDisplay.display)

  local advancedSections = {
    spellIDs = true,
    regularFilters = true,
    blacklist = true,
    appearance = true,
    sorting = true,
  }

  path[#path + 1] = advancedSections[sectionKey] and "advanced" or "overview"

  DismissAuraPreviewHint(context)
  context.addon:SelectOptionsPath(path)
  FocusAuraManagerOption(sectionKey, optionKey)
end

local function GetPreviewAuraState(display, displayIndex, iconIndex, sample)
  local seed = display.id * 17 + displayIndex * 11 + iconIndex * 7
  local durations = {
    12,
    18,
    24,
    35,
    45,
    60,
  }
  local duration = durations[((seed - 1) % #durations) + 1]
  local applications = iconIndex % 3 == 1 and 2 or iconIndex % 3 == 0 and 3 or 0

  return {
    duration = sample.duration or duration,
    applications = sample.applications or applications,
    dispelColor = sample.dispelColor,
    elapsedFraction = 0.18 + ((seed % 5) * 0.12),
  }
end

local function CreateAuraPreviewIcon(box, context, display, appearance, spellID, size, state)
  local icon = AcquireAuraPreviewIcon(box, box:GetCanvas())
  icon.__puiAuraDisplayID = display.id

  icon.Icon:SetTexture(C_Spell.GetSpellTexture(spellID) or "Interface\\Icons\\INV_Misc_QuestionMark")
  icon.Count:Show()
  icon.__puiAuraPreviewShowDurationText = appearance.disableCountdownText ~= true
  AuraButtons.ApplyButtonAppearance(icon, appearance, size, context.scale)

  if state.duration > 0 then
    local elapsed = state.duration * state.elapsedFraction
    icon.__puiAuraPreviewDurationValue = state.duration
    icon.__puiAuraPreviewExpiration = GetTime() + state.duration - elapsed
    icon.Cooldown:SetCooldown(GetTime() - elapsed, state.duration)
    icon.Cooldown:Show()
    icon.Duration:SetText(AuraButtons.DurationFormatter:FormatNumber(state.duration - elapsed))
    EnableAuraPreviewDurationUpdates(box)
  else
    icon.Cooldown:SetCooldown(0, 0)
    icon.Cooldown:Hide()
    icon.Duration:SetText("")
  end

  icon.Count:SetText(state.applications > 1 and tostring(state.applications) or "")

  if state.dispelColor then
    AuraButtons.ApplyPreviewDispelBorder(
      icon,
      appearance.dispelBorderSize * context.scale,
      state.dispelColor
    )
  else
    AuraButtons.ApplyPreviewDispelBorder(icon, 0, { 1, 1, 1, 1 })
  end

  return icon
end

local function ResetAuraPreviewDisplayControl(control)
  control:Hide()
  control:ClearAllPoints()
  control.__puiAuraPreviewDisplay = nil
  SetAuraPreviewSelected(control, false)
end

local function BeginAuraPreviewDisplayPool(box)
  box.__puiAuraPreviewDisplayPoolIndex = 0

  for _, control in ipairs(box.__puiAuraPreviewDisplayPool or {}) do
    ResetAuraPreviewDisplayControl(control)
  end
end

local function AcquireAuraPreviewDisplayControl(box, parent)
  local pool = box.__puiAuraPreviewDisplayPool
  if not pool then
    pool = {}
    box.__puiAuraPreviewDisplayPool = pool
  end

  local index = (box.__puiAuraPreviewDisplayPoolIndex or 0) + 1
  box.__puiAuraPreviewDisplayPoolIndex = index

  local control = pool[index]
  if not control then
    control = ns.PreviewBox.CreateInteraction(parent, parent, {
      draggable = true,
      frameLevel = parent:GetFrameLevel() + 70,
      title = function(button)
        local previewDisplay = button.__puiAuraPreviewDisplay
        return previewDisplay.display.name
      end,
      description = "Click to configure this exact aura display. Drag to reposition it.",
      onClick = function(button)
        local previewDisplay = button.__puiAuraPreviewDisplay
        local context = previewDisplay.context

        if context.supportsAuraManager == false then
          return
        end

        DismissAuraPreviewHint(context)
        context.addon:SelectOptionsPath(
          BuildAuraManagerDisplayPath(context, previewDisplay.display)
        )
      end,
      onDragStart = function(button)
        StartAuraPreviewDrag(button)
      end,
      onDragStop = function(button)
        StopAuraPreviewDrag(button, true)
      end,
    })
    pool[index] = control
  end

  control:SetParent(parent)
  control:SetFrameLevel(parent:GetFrameLevel() + 70)
  control:EnableMouse(true)
  control:Show()
  return control
end

local function CreateAuraPreviewElementButton(icon, navigation, title, description, sectionKey, optionKey)
  local button = ns.PreviewBox.CreateInteraction(icon, icon, {
    draggable = true,
    title = title,
    description = description,
    onClick = function(self)
      NavigateAuraPreviewElement(
        self.navigation.previewDisplay,
        self.sectionKey,
        self.optionKey
      )
    end,
    onDragStart = function(self)
      StartAuraPreviewDrag(self.navigation.previewDisplay.control)
    end,
    onDragStop = function(self)
      StopAuraPreviewDrag(self.navigation.previewDisplay.control, true)
    end,
  })

  button.navigation = navigation
  button.sectionKey = sectionKey
  button.optionKey = optionKey

  navigation.buttons[#navigation.buttons + 1] = button
  return button
end

local function ConfigureAuraPreviewElementNavigation(previewDisplay)
  local context = previewDisplay.context
  local icon = previewDisplay.icons[1]

  if context.supportsAuraManager == false then
    return
  end

  local navigation = icon.__puiAuraPreviewElementNavigation

  if not navigation then
    navigation = {
      buttons = {},
      borderButtons = {},
    }

    for _ = 1, 4 do
      navigation.borderButtons[#navigation.borderButtons + 1] = CreateAuraPreviewElementButton(
        icon,
        navigation,
        "Border settings",
        "Open the selected display and highlight its border-size control.",
        "appearance",
        "borderSize"
      )
    end

    navigation.durationButton = CreateAuraPreviewElementButton(
      icon,
      navigation,
      "Duration text settings",
      "Open the selected display and highlight its duration-font control.",
      "appearance",
      "durationTextSize"
    )
    navigation.stackButton = CreateAuraPreviewElementButton(
      icon,
      navigation,
      "Stack text settings",
      "Open the selected display and highlight its stack-font control.",
      "appearance",
      "stackTextSize"
    )

    icon.__puiAuraPreviewElementNavigation = navigation
  end

  navigation.previewDisplay = previewDisplay

  local size = previewDisplay.metrics.size
  local edgeSize = math_max(3, math_floor(size * 0.12 + 0.5))
  local top = navigation.borderButtons[1]
  local bottom = navigation.borderButtons[2]
  local left = navigation.borderButtons[3]
  local right = navigation.borderButtons[4]

  top:ClearAllPoints()
  top:SetPoint("TOPLEFT", icon, "TOPLEFT", 0, 0)
  top:SetPoint("TOPRIGHT", icon, "TOPRIGHT", 0, 0)
  top:SetHeight(edgeSize)

  bottom:ClearAllPoints()
  bottom:SetPoint("BOTTOMLEFT", icon, "BOTTOMLEFT", 0, 0)
  bottom:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 0, 0)
  bottom:SetHeight(edgeSize)

  left:ClearAllPoints()
  left:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, 0)
  left:SetPoint("BOTTOMLEFT", bottom, "TOPLEFT", 0, 0)
  left:SetWidth(edgeSize)

  right:ClearAllPoints()
  right:SetPoint("TOPRIGHT", top, "BOTTOMRIGHT", 0, 0)
  right:SetPoint("BOTTOMRIGHT", bottom, "TOPRIGHT", 0, 0)
  right:SetWidth(edgeSize)

  navigation.durationButton:ClearAllPoints()
  navigation.durationButton:SetPoint("CENTER", icon, "CENTER", 0, 0)
  navigation.durationButton:SetSize(
    math_max(10, math_floor(size * 0.68 + 0.5)),
    math_max(8, math_floor(size * 0.42 + 0.5))
  )

  navigation.stackButton:ClearAllPoints()
  navigation.stackButton:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 0, 0)
  navigation.stackButton:SetSize(
    math_max(8, math_floor(size * 0.42 + 0.5)),
    math_max(8, math_floor(size * 0.42 + 0.5))
  )

  for index, button in ipairs(navigation.buttons) do
    button:SetFrameLevel(icon:GetFrameLevel() + 60 + index)
    button:Show()
  end
end

local function GetAnchorRelativeBounds(point, xOffset, yOffset, width, height)
  local left
  local bottom

  if point == "TOPRIGHT" or point == "RIGHT" or point == "BOTTOMRIGHT" then
    left = xOffset - width
  elseif point == "TOP" or point == "CENTER" or point == "BOTTOM" then
    left = xOffset - width * 0.5
  else
    left = xOffset
  end

  if point == "TOPLEFT" or point == "TOP" or point == "TOPRIGHT" then
    bottom = yOffset - height
  elseif point == "LEFT" or point == "CENTER" or point == "RIGHT" then
    bottom = yOffset - height * 0.5
  else
    bottom = yOffset
  end

  return left, bottom, left + width, bottom + height
end

local function PositionAuraPreviewDisplay(previewDisplay, xOffset, yOffset, anchorPoint, relativePoint)
  local metrics = previewDisplay.metrics
  local display = previewDisplay.display
  local target = previewDisplay.target

  previewDisplay.previewXOffset = xOffset
  previewDisplay.previewYOffset = yOffset
  previewDisplay.previewAnchorPoint = anchorPoint
  previewDisplay.previewRelativePoint = relativePoint

  local minX
  local minY
  local maxX
  local maxY
  local centeredX, centeredY = AuraLayout.GetSyntheticDisplayAnchorOffset(
    metrics,
    display,
    anchorPoint,
    #previewDisplay.icons
  )

  for index, icon in ipairs(previewDisplay.icons) do
    local iconX, iconY = AuraLayout.GetIconOffset(metrics, index)
    local currentX = xOffset + centeredX + iconX
    local currentY = yOffset + centeredY + iconY

    icon:ClearAllPoints()
    icon:SetPoint(anchorPoint, target, relativePoint, currentX, currentY)

    local left, bottom, right, top = GetAnchorRelativeBounds(
      anchorPoint,
      currentX,
      currentY,
      metrics.size,
      metrics.size
    )

    minX = minX and math_min(minX, left) or left
    minY = minY and math_min(minY, bottom) or bottom
    maxX = maxX and math_max(maxX, right) or right
    maxY = maxY and math_max(maxY, top) or top
  end

  if not previewDisplay.context.installer then
    local control = previewDisplay.control
    control:ClearAllPoints()
    control:SetPoint("BOTTOMLEFT", target, relativePoint, minX, minY)
    control:SetSize(math_max(1, maxX - minX), math_max(1, maxY - minY))
  end
end

local function GetRegionAnchorOffset(region, point)
  local halfWidth = region:GetWidth() * 0.5
  local halfHeight = region:GetHeight() * 0.5

  if point == "TOPLEFT" then
    return -halfWidth, halfHeight
  elseif point == "TOP" then
    return 0, halfHeight
  elseif point == "TOPRIGHT" then
    return halfWidth, halfHeight
  elseif point == "LEFT" then
    return -halfWidth, 0
  elseif point == "RIGHT" then
    return halfWidth, 0
  elseif point == "BOTTOMLEFT" then
    return -halfWidth, -halfHeight
  elseif point == "BOTTOM" then
    return 0, -halfHeight
  elseif point == "BOTTOMRIGHT" then
    return halfWidth, -halfHeight
  end

  return 0, 0
end

local function EnsureAuraPreviewDragAnchors(box, parent)
  if box.__puiAuraPreviewDragAnchors then
    return box.__puiAuraPreviewDragAnchors
  end

  local anchors = {}

  for index, point in ipairs(AURA_PREVIEW_ANCHOR_POINTS) do
    local anchor = CreateFrame("Frame", nil, parent)
    anchor:SetSize(9, 9)
    anchor:SetFrameLevel(parent:GetFrameLevel() + 80)

    local texture = anchor:CreateTexture(nil, "OVERLAY")
    texture:SetAllPoints(anchor)

    local anchorColor = Theme.GetColors().mutedText
    texture:SetColorTexture(
      anchorColor[1],
      anchorColor[2],
      anchorColor[3],
      anchorColor[4]
    )

    anchor.point = point
    anchor.texture = texture
    anchor:Hide()
    anchors[index] = anchor
  end

  box.__puiAuraPreviewDragAnchors = anchors
  return anchors
end

local function HideAuraPreviewDragAnchors(box)
  for _, anchor in ipairs(box.__puiAuraPreviewDragAnchors) do
    anchor:Hide()
  end
end

local function ShowAuraPreviewDragAnchors(box, target)
  local anchors = EnsureAuraPreviewDragAnchors(box, box:GetCanvas())
  local anchorColor = Theme.GetColors().mutedText

  for _, anchor in ipairs(anchors) do
    anchor:SetParent(box:GetCanvas())
    anchor:ClearAllPoints()
    anchor:SetPoint("CENTER", target, anchor.point, 0, 0)
    anchor.texture:SetColorTexture(
      anchorColor[1],
      anchorColor[2],
      anchorColor[3],
      anchorColor[4]
    )
    anchor:Show()
  end
end

local function UpdateAuraPreviewDropAnchor(box)
  local cursorX, cursorY = GetCursorPosition()
  local nearest
  local nearestDistance

  for _, anchor in ipairs(box.__puiAuraPreviewDragAnchors) do
    local centerX, centerY = anchor:GetCenter()
    local scale = anchor:GetEffectiveScale()
    local deltaX = cursorX - centerX * scale
    local deltaY = cursorY - centerY * scale
    local distance = deltaX * deltaX + deltaY * deltaY
    local maximumDistance =
      AURA_PREVIEW_SNAP_RADIUS_PX * AURA_PREVIEW_SNAP_RADIUS_PX

    if distance <= maximumDistance
      and (not nearestDistance or distance < nearestDistance)
    then
      nearest = anchor
      nearestDistance = distance
    end
  end

  local colors = Theme.GetColors()
  local hoverColor = colors.accent
  local anchorColor = colors.mutedText

  for _, anchor in ipairs(box.__puiAuraPreviewDragAnchors) do
    if anchor == nearest then
      anchor.texture:SetColorTexture(hoverColor[1], hoverColor[2], hoverColor[3], hoverColor[4])
    else
      anchor.texture:SetColorTexture(
        anchorColor[1],
        anchorColor[2],
        anchorColor[3],
        anchorColor[4]
      )
    end
  end

  box.__puiAuraPreviewDragState.dropAnchor = nearest and nearest.point or nil
end

local function UpdateAuraPreviewDrag(box)
  local state = box.__puiAuraPreviewDragState
  local cursorX, cursorY = GetCursorPosition()
  local parentScale = box:GetCanvas():GetEffectiveScale()
  local deltaX = (cursorX - state.startCursorX) / parentScale
  local deltaY = (cursorY - state.startCursorY) / parentScale

  state.currentXOffset = state.startXOffset + deltaX
  state.currentYOffset = state.startYOffset + deltaY

  PositionAuraPreviewDisplay(
    state.previewDisplay,
    state.currentXOffset,
    state.currentYOffset,
    state.previewDisplay.previewAnchorPoint,
    state.previewDisplay.previewRelativePoint
  )
  UpdateAuraPreviewDropAnchor(box)
end

StartAuraPreviewDrag = function(control)
  local previewDisplay = control.__puiAuraPreviewDisplay
  local context = previewDisplay.context

  if context.allowDrag == false or InCombatLockdown() then
    return
  end

  DismissAuraPreviewHint(context)

  local box = previewDisplay.box
  local cursorX, cursorY = GetCursorPosition()
  local driver = box.__puiAuraPreviewDragDriver

  if not driver then
    driver = CreateFrame("Frame", nil, box:GetCanvas())
    driver:SetScript("OnUpdate", function()
      UpdateAuraPreviewDrag(box)
    end)
    driver:Hide()
    box.__puiAuraPreviewDragDriver = driver
  end

  box.__puiAuraPreviewDragState = {
    previewDisplay = previewDisplay,
    startCursorX = cursorX,
    startCursorY = cursorY,
    startXOffset = previewDisplay.previewXOffset,
    startYOffset = previewDisplay.previewYOffset,
    currentXOffset = previewDisplay.previewXOffset,
    currentYOffset = previewDisplay.previewYOffset,
    dropAnchor = previewDisplay.previewRelativePoint,
  }

  ShowAuraPreviewDragAnchors(box, previewDisplay.target)
  Shared.UpdateAuraPreviewHint(box, context, previewDisplay.display)
  driver:Show()
end

StopAuraPreviewDrag = function(control, commit)
  -- Redrawing the preview during a drag clears the display from its control.
  local previewDisplay = control.__puiAuraPreviewDisplay
  local box = previewDisplay and previewDisplay.box
  local state = box and box.__puiAuraPreviewDragState

  if not state then
    return
  end

  box.__puiAuraPreviewDragState = nil
  box.__puiAuraPreviewDragDriver:Hide()
  HideAuraPreviewDragAnchors(box)
  Shared.UpdateAuraPreviewHint(box, state.previewDisplay.context)

  if not commit or InCombatLockdown() then
    Preview.RefreshAuraManagerPreview()
    return
  end

  local display = state.previewDisplay.display
  local anchorPoint = state.previewDisplay.previewAnchorPoint
  local oldRelativePoint = state.previewDisplay.previewRelativePoint
  local newRelativePoint = state.dropAnchor or oldRelativePoint
  local target = state.previewDisplay.target
  local oldAnchorX, oldAnchorY = GetRegionAnchorOffset(target, oldRelativePoint)
  local newAnchorX, newAnchorY = GetRegionAnchorOffset(target, newRelativePoint)
  local xOffset = ns.Pixel.Round(
    (oldAnchorX + state.currentXOffset - newAnchorX) / state.previewDisplay.context.scale
  )
  local yOffset = ns.Pixel.Round(
    (oldAnchorY + state.currentYOffset - newAnchorY) / state.previewDisplay.context.scale
  )

  display.relativePoint = newRelativePoint
  display.xOffset = xOffset
  display.yOffset = yOffset

  PositionAuraPreviewDisplay(
    state.previewDisplay,
    xOffset * state.previewDisplay.context.scale,
    yOffset * state.previewDisplay.context.scale,
    anchorPoint,
    newRelativePoint
  )

  Preview.AuraManagerPositionCommitter(
    state.previewDisplay.context.unitKey,
    display.id,
    anchorPoint,
    newRelativePoint,
    xOffset,
    yOffset
  )
end

BuildAuraPreviewDisplay = function(box, context, display, displayIndex)
  if context.auraDB.enabled == false or display.enabled == false then
    return nil
  end

  local target = context.frame
  local metrics = AuraLayout.ResolveDisplayMetrics(
    context.rawWidth,
    context.healthRawHeight,
    context.scale,
    context.grouped,
    display
  )
  local shown = AuraLayout.GetSyntheticDisplayIconCount(display, metrics.maxIcons)
  if shown <= 0 then
    return nil
  end

  local xOffset = math_floor(display.xOffset * context.scale + 0.5)
  local yOffset = math_floor(display.yOffset * context.scale + 0.5)
  local anchorPoint = display.anchorPoint
  local relativePoint = display.relativePoint
  local appearance = ns.UFAuraFilters.BuildEffectiveAppearance(context.auraDB, display)
  local output = {
    box = box,
    context = context,
    display = display,
    icons = {},
    metrics = metrics,
    target = target,
  }

  for index = 1, shown do
    local iconX, iconY = AuraLayout.GetIconOffset(metrics, index)
    local sample = GetPreviewAuraSample(
      display,
      displayIndex + (context.sampleIndex or 0) * 3 + index - 1
    )
    local icon = CreateAuraPreviewIcon(
      box,
      context,
      display,
      appearance,
      sample.spellID,
      metrics.size,
      GetPreviewAuraState(
        display,
        displayIndex + (context.sampleIndex or 0) * 3,
        index,
        sample
      )
    )

    icon:SetPoint(
      anchorPoint,
      target,
      relativePoint,
      xOffset + iconX,
      yOffset + iconY
    )

    output.icons[#output.icons + 1] = icon
  end

  if not context.installer then
    local control = AcquireAuraPreviewDisplayControl(box, box:GetCanvas())
    output.control = control
    control.__puiAuraPreviewDisplay = output
  end
  PositionAuraPreviewDisplay(output, xOffset, yOffset, anchorPoint, relativePoint)
  ConfigureAuraPreviewElementNavigation(output)

  if metrics.maxIcons > shown then
    local lastIcon = output.icons[#output.icons]
    local overflow = lastIcon.__puiAuraPreviewOverflow
    overflow:ClearAllPoints()
    overflow:SetPoint("CENTER", lastIcon, "CENTER", 0, 0)
    Theme.ApplyFont(overflow, "tiny", math_max(8, math_floor(metrics.size * 0.42)), "OUTLINE")
    overflow:SetText("+" .. tostring(metrics.maxIcons - shown))
    overflow:Show()
    output.overflow = overflow
  end

  return output
end

local function ApplyAuraManagerPreviewSelection(box, selectedID)
  box.__puiAuraPreviewSelectedID = selectedID

  for displayID, previewDisplay in pairs(box.__puiAuraPreviewDisplays) do
    SetAuraPreviewSelected(previewDisplay.control, displayID == selectedID)
  end

  local context = box.__puiAuraPreviewContext
  SetAuraPreviewSelected(context.frame, false)
  SetAuraPreviewSelected(context.health, false)
  SetAuraPreviewSelected(context.power, false)

  local selectedDisplay = selectedID and box.__puiAuraPreviewDisplays[selectedID]
  if selectedDisplay then
    SetAuraPreviewSelected(selectedDisplay.target, true)
  end

  Shared.UpdateAuraPreviewSelectionUI(box, context)
end

local function UpdateUnitFramePreviewMode(box, path)
  local overview = IsUnitFrameOverviewPath(path)

  if overview then
    box:SetTitle("Unit frame overview")
    box:SetDescription("Global Unit Frame settings update every family below. Click a card to open that family, or click a bar or text element for its exact setting.")
  elseif IsDispelPreviewOptionsPath(path) then
    box:SetTitle("Dispel preview")
    box:SetDescription("Shows only the enabled dispel indicators and cycles Magic, Curse, Disease, Bleed, and Poison every 2 seconds.")
  else
    box:SetTitle("Unit frame preview")
    box:SetDescription("Click frame bars, text, indicators, buffs, or debuffs to open their exact settings. Aura displays remain draggable without triggering navigation.")
  end

  return overview
end

local function ApplyCurrentDispelPreview(box)
  local dispelType = DISPEL_PREVIEW_TYPES[box.__puiDispelPreviewTypeIndex]

  for _, entry in ipairs(box.__puiDispelPreviewEntries) do
    ApplyDispelPreviewVisuals(entry.frame, entry.context, dispelType)
  end
end

local function StopDispelPreviewCycle(box)
  local ticker = box.__puiDispelPreviewTicker
  if ticker then
    ticker:Cancel()
    box.__puiDispelPreviewTicker = nil
  end
end

local function StartDispelPreviewCycle(box)
  StopDispelPreviewCycle(box)

  if not box.__puiDispelPreviewHideHooked then
    box:HookScript("OnHide", StopDispelPreviewCycle)
    box.__puiDispelPreviewHideHooked = true
  end

  box.__puiDispelPreviewTypeIndex = box.__puiDispelPreviewTypeIndex or 1
  ApplyCurrentDispelPreview(box)

  box.__puiDispelPreviewTicker = C_Timer.NewTicker(DISPEL_PREVIEW_INTERVAL, function()
    if not box:IsVisible() or not IsDispelPreviewOptionsPath(ns._PUIActiveOptionsPath) then
      StopDispelPreviewCycle(box)
      return
    end

    local index = box.__puiDispelPreviewTypeIndex + 1
    if index > #DISPEL_PREVIEW_TYPES then
      index = 1
    end

    box.__puiDispelPreviewTypeIndex = index
    ApplyCurrentDispelPreview(box)
  end)
end

CenterGroupedAuraPreviewPositions = function(
  host,
  positions,
  frameWidth,
  frameHeight,
  insets
)
  local minLeft
  local maxRight
  local maxTop
  local minBottom

  for _, position in ipairs(positions) do
    local left = position.x
    local right = left + frameWidth
    local top = position.y
    local bottom = top - frameHeight

    minLeft = minLeft and math_min(minLeft, left) or left
    maxRight = maxRight and math_max(maxRight, right) or right
    maxTop = maxTop and math_max(maxTop, top) or top
    minBottom = minBottom and math_min(minBottom, bottom) or bottom
  end

  local canvas = host:GetCanvas()
  local canvasWidth = math_max(1, canvas:GetWidth())
  local canvasHeight = math_max(1, canvas:GetHeight())
  local leftInset = insets.left
  local rightInset = insets.right
  local topInset = insets.top
  local bottomInset = insets.bottom
  local availableWidth = math_max(1, canvasWidth - leftInset - rightInset)
  local availableHeight = math_max(1, canvasHeight - topInset - bottomInset)
  local totalWidth = math_max(1, maxRight - minLeft)
  local totalHeight = math_max(1, maxTop - minBottom)
  local desiredLeft = leftInset
    + math_floor((availableWidth - totalWidth) * 0.5 + 0.5)
  local desiredTop = -(
    topInset
      + math_floor((availableHeight - totalHeight) * 0.5 + 0.5)
  )
  local xShift = desiredLeft - minLeft
  local yShift = desiredTop - maxTop

  for _, position in ipairs(positions) do
    position.x = math_floor(position.x + xShift + 0.5)
    position.y = math_floor(position.y + yShift + 0.5)
  end

  return positions, totalWidth, totalHeight
end

BuildPartyAuraPreviewPositions = function(
  host,
  frameDB,
  memberCount,
  zoom,
  insets
)
  local resolvedWidth, resolvedHeight = ns.UFStyle.ResolveFrameSize(frameDB)
  local frameWidth = math_max(
    1,
    math_floor(resolvedWidth * zoom + 0.5)
  )
  local frameHeight = math_max(
    1,
    math_floor(resolvedHeight * zoom + 0.5)
  )
  local spacing = math_max(
    0,
    math_floor(frameDB.spacing * zoom + 0.5)
  )
  local horizontal = frameDB.orientation == "HORIZONTAL"
  local growsUp = not horizontal and frameDB.growthY == "UP"
  local positions = {}

  for memberIndex = 1, memberCount do
    local offset = memberIndex - 1

    positions[memberIndex] = {
      x = horizontal and offset * (frameWidth + spacing) or 0,
      y = horizontal
        and 0
        or offset * (frameHeight + spacing) * (growsUp and 1 or -1),
    }
  end

  local centered, totalWidth, totalHeight = CenterGroupedAuraPreviewPositions(
    host,
    positions,
    frameWidth,
    frameHeight,
    insets
  )

  return centered, frameWidth, frameHeight, totalWidth, totalHeight
end

BuildRaidAuraPreviewPositions = function(
  host,
  frameDB,
  groupCount,
  membersPerGroup,
  zoom,
  insets
)
  local frameWidth = math_max(
    1,
    math_floor(frameDB.width * zoom + 0.5)
  )
  local frameHeight = math_max(
    1,
    math_floor(frameDB.height * zoom + 0.5)
  )
  local rowSpacing = math_max(
    0,
    math_floor(frameDB.rowSpacing * zoom + 0.5)
  )
  local columnSpacing = math_max(
    0,
    math_floor(frameDB.columnSpacing * zoom + 0.5)
  )
  local orientation = ns.UFLayout.GetGroupSortOrientation(frameDB)
  local growthDirection = frameDB.growthDirection
  local xMultiplier = growthDirection:find("LEFT", 1, true) and -1 or 1
  local yMultiplier = growthDirection:find("UP", 1, true) and 1 or -1
  local lockedGroups = frameDB.lockMembersToGroup ~= false
  local positions = {}

  if lockedGroups then
    local rawGroupSpacing = frameDB.groupSpacing
      or orientation == "VERTICAL" and frameDB.columnSpacing
      or frameDB.rowSpacing
    local groupSpacing = math_max(
      0,
      math_floor(rawGroupSpacing * zoom + 0.5)
    )
    local groupsPerRowCol = math_max(
      1,
      math_min(groupCount, math_floor(frameDB.groupsPerRowCol or 1))
    )

    for groupIndex = 1, groupCount do
      local groupOffset = groupIndex - 1
      local groupColumn
      local groupRow
      local groupX
      local groupY

      if orientation == "VERTICAL" then
        groupRow = groupOffset % groupsPerRowCol
        groupColumn = math_floor(groupOffset / groupsPerRowCol)
        groupX = groupColumn
          * (frameWidth + columnSpacing + groupSpacing)
          * xMultiplier
        groupY = groupRow
          * (((frameHeight + rowSpacing) * membersPerGroup) + groupSpacing)
          * yMultiplier
      else
        groupColumn = groupOffset % groupsPerRowCol
        groupRow = math_floor(groupOffset / groupsPerRowCol)
        groupX = groupColumn
          * (((frameWidth + columnSpacing) * membersPerGroup) + groupSpacing)
          * xMultiplier
        groupY = groupRow
          * (frameHeight + rowSpacing + groupSpacing)
          * yMultiplier
      end

      for memberIndex = 1, membersPerGroup do
        local memberOffset = memberIndex - 1
        local previewIndex = groupOffset * membersPerGroup + memberIndex

        positions[previewIndex] = {
          x = groupX
            + (orientation == "VERTICAL"
              and 0
              or memberOffset * (frameWidth + columnSpacing) * xMultiplier),
          y = groupY
            + (orientation == "VERTICAL"
              and memberOffset * (frameHeight + rowSpacing) * yMultiplier
              or 0),
          groupIndex = groupIndex,
          groupMemberIndex = memberIndex,
        }
      end
    end
  else
    local outerXMultiplier = xMultiplier
    local outerYMultiplier = yMultiplier

    if frameDB.invertGroupingOrder == true then
      if orientation == "VERTICAL" then
        outerXMultiplier = -outerXMultiplier
      else
        outerYMultiplier = -outerYMultiplier
      end
    end

    for groupIndex = 1, groupCount do
      for memberIndex = 1, membersPerGroup do
        local previewIndex = (groupIndex - 1) * membersPerGroup + memberIndex
        local x
        local y

        if orientation == "VERTICAL" then
          x = (groupIndex - 1)
            * (frameWidth + columnSpacing)
            * outerXMultiplier
          y = (memberIndex - 1)
            * (frameHeight + rowSpacing)
            * yMultiplier
        else
          x = (memberIndex - 1)
            * (frameWidth + columnSpacing)
            * xMultiplier
          y = (groupIndex - 1)
            * (frameHeight + rowSpacing)
            * outerYMultiplier
        end

        positions[previewIndex] = {
          x = x,
          y = y,
          groupIndex = groupIndex,
          groupMemberIndex = memberIndex,
        }
      end
    end
  end

  local centered, totalWidth, totalHeight = CenterGroupedAuraPreviewPositions(
    host,
    positions,
    frameWidth,
    frameHeight,
    insets
  )

  return centered, frameWidth, frameHeight, totalWidth, totalHeight
end
BuildAuraManagerDisplayPath = P:Def("BuildAuraManagerDisplayPath", BuildAuraManagerDisplayPath)
ShowAuraPreviewTooltip = P:Def("ShowAuraPreviewTooltip", ShowAuraPreviewTooltip)
HideAuraPreviewTooltip = P:Def("HideAuraPreviewTooltip", HideAuraPreviewTooltip)
DismissAuraPreviewHint = P:Def("DismissAuraPreviewHint", DismissAuraPreviewHint)
AuraManagerOptionPathMatches = P:Def("AuraManagerOptionPathMatches", AuraManagerOptionPathMatches)
FindAuraManagerOptionWidget = P:Def("FindAuraManagerOptionWidget", FindAuraManagerOptionWidget)
ShowAuraManagerOptionGlow = P:Def("ShowAuraManagerOptionGlow", ShowAuraManagerOptionGlow)
FocusAuraManagerOption = P:Def("FocusAuraManagerOption", FocusAuraManagerOption)
NavigateAuraPreviewElement = P:Def("NavigateAuraPreviewElement", NavigateAuraPreviewElement)
GetPreviewAuraState = P:Def("GetPreviewAuraState", GetPreviewAuraState)
CreateAuraPreviewIcon = P:Def("CreateAuraPreviewIcon", CreateAuraPreviewIcon)
ResetAuraPreviewDisplayControl = P:Def("ResetAuraPreviewDisplayControl", ResetAuraPreviewDisplayControl)
BeginAuraPreviewDisplayPool = P:Def("BeginAuraPreviewDisplayPool", BeginAuraPreviewDisplayPool)
AcquireAuraPreviewDisplayControl = P:Def("AcquireAuraPreviewDisplayControl", AcquireAuraPreviewDisplayControl)
CreateAuraPreviewElementButton = P:Def("CreateAuraPreviewElementButton", CreateAuraPreviewElementButton)
ConfigureAuraPreviewElementNavigation = P:Def("ConfigureAuraPreviewElementNavigation", ConfigureAuraPreviewElementNavigation)
GetAnchorRelativeBounds = P:Def("GetAnchorRelativeBounds", GetAnchorRelativeBounds)
PositionAuraPreviewDisplay = P:Def("PositionAuraPreviewDisplay", PositionAuraPreviewDisplay)
GetRegionAnchorOffset = P:Def("GetRegionAnchorOffset", GetRegionAnchorOffset)
EnsureAuraPreviewDragAnchors = P:Def("EnsureAuraPreviewDragAnchors", EnsureAuraPreviewDragAnchors)
HideAuraPreviewDragAnchors = P:Def("HideAuraPreviewDragAnchors", HideAuraPreviewDragAnchors)
ShowAuraPreviewDragAnchors = P:Def("ShowAuraPreviewDragAnchors", ShowAuraPreviewDragAnchors)
UpdateAuraPreviewDropAnchor = P:Def("UpdateAuraPreviewDropAnchor", UpdateAuraPreviewDropAnchor)
UpdateAuraPreviewDrag = P:Def("UpdateAuraPreviewDrag", UpdateAuraPreviewDrag)
StartAuraPreviewDrag = P:Def("StartAuraPreviewDrag", StartAuraPreviewDrag)
StopAuraPreviewDrag = P:Def("StopAuraPreviewDrag", StopAuraPreviewDrag)
BuildAuraPreviewDisplay = P:Def("BuildAuraPreviewDisplay", BuildAuraPreviewDisplay)
ApplyAuraManagerPreviewSelection = P:Def("ApplyAuraManagerPreviewSelection", ApplyAuraManagerPreviewSelection)
UpdateUnitFramePreviewMode = P:Def("UpdateUnitFramePreviewMode", UpdateUnitFramePreviewMode)
CopyAuraPreviewContext = P:Def("CopyAuraPreviewContext", CopyAuraPreviewContext)
GetInlineGroupedPreviewDensity = P:Def("GetInlineGroupedPreviewDensity", GetInlineGroupedPreviewDensity)
GetInlineGroupedPreviewInsets = P:Def("GetInlineGroupedPreviewInsets", GetInlineGroupedPreviewInsets)
RenderInlineGroupedPreview = P:Def("RenderInlineGroupedPreview", RenderInlineGroupedPreview)
CenterGroupedAuraPreviewPositions = P:Def("CenterGroupedAuraPreviewPositions", CenterGroupedAuraPreviewPositions)
BuildPartyAuraPreviewPositions = P:Def("BuildPartyAuraPreviewPositions", BuildPartyAuraPreviewPositions)
BuildRaidAuraPreviewPositions = P:Def("BuildRaidAuraPreviewPositions", BuildRaidAuraPreviewPositions)

Shared.StopAuraPreviewDrag = StopAuraPreviewDrag
Shared.BuildAuraPreviewDisplay = BuildAuraPreviewDisplay
Shared.BuildPartyAuraPreviewPositions = BuildPartyAuraPreviewPositions
Shared.BuildRaidAuraPreviewPositions = BuildRaidAuraPreviewPositions
Shared.CopyAuraPreviewContext = CopyAuraPreviewContext
Shared.GetInlineGroupedPreviewDensity = GetInlineGroupedPreviewDensity
Shared.RenderInlineGroupedPreview = RenderInlineGroupedPreview
Shared.ShowAuraPreviewTooltip = ShowAuraPreviewTooltip
Shared.HideAuraPreviewTooltip = HideAuraPreviewTooltip
Shared.DismissAuraPreviewHint = DismissAuraPreviewHint
Shared.BeginAuraPreviewDisplayPool = BeginAuraPreviewDisplayPool
Shared.ApplyAuraManagerPreviewSelection = ApplyAuraManagerPreviewSelection
Shared.UpdateUnitFramePreviewMode = UpdateUnitFramePreviewMode
Shared.StopDispelPreviewCycle = StopDispelPreviewCycle
Shared.StartDispelPreviewCycle = StartDispelPreviewCycle
