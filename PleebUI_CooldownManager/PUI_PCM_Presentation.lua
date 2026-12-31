local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local Presentation = ns.Presentation
local BarWidget = ns.BarWidget
local IconSkin = ns.IconSkin
local AuraSlotDriver = ns.AuraSlotDriver
local AuraWidget = ns.AuraWidget
local Glow = ns.Glow
local ProcGlow = ns.ProcGlow
local Theme = ns.Theme
local Round = ns.Pixel.Round

local PCMPresentation = {}
ns.PCMPresentation = PCMPresentation

local CreateFrame = CreateFrame
local UIParent = UIParent
local C_DurationUtil = C_DurationUtil
local C_Secrets = C_Secrets
local issecretvalue = issecretvalue
local math_max = math.max
local next = next
local pairs = pairs
local type = type
local tostring = tostring

local WHITE_TEXTURE = "Interface\\Buttons\\WHITE8x8"
-- Clears the aura timer and its border, which sit up to 11 levels above the icon.
local OWNED_PROC_GLOW_FRAME_LEVEL_OFFSET = 12
local ICON_COUNT_FRAME_LEVEL_OFFSET = 13

local DEFAULT_BACKGROUND_COLOR = { 0.12, 0.12, 0.12, 0.95 }
local DEFAULT_BORDER_COLOR = { 0.20, 0.20, 0.24, 1 }
local DEFAULT_BAR_COLOR = { 0.28, 0.67, 0.95, 1 }
local EMPTY = {}

local function ApplyRuntimeRootLayer(frame, parent)
  if parent == UIParent then
    frame:SetFrameStrata("LOW")
    frame:SetFrameLevel(1)
  end
end

local CHARGE_SLOT_DEFAULT_COLORS = {
  [1] = { 0.8, 0.2, 0.2, 1 },
  [2] = { 0.8, 0.8, 0.2, 1 },
  [3] = { 0.2, 0.8, 0.2, 1 },
  [4] = { 0.2, 0.6, 0.8, 1 },
  [5] = { 0.6, 0.2, 0.8, 1 },
}

local CopyColor = ns.Util.CopyColor
local UnpackColor = ns.Util.UnpackColor
local Clamp = ns.Util.Clamp

local function ApplyFont(fontString, config, fallbackSize, maxSize)
  config = config or EMPTY
  local path = ns.OptionsUtil.FetchFontPath(config.font)
  local size = config.size or fallbackSize
  Theme.SetRuntimeFont(fontString, path, maxSize and math.min(size, maxSize) or size, Theme.GetOutlineFlags(config, "flags"))
  fontString:SetShadowColor(0, 0, 0, 1)
  fontString:SetShadowOffset(1, -1)

  if config.color then
    fontString:SetTextColor(UnpackColor(config.color))
  end
end

local function SetBackground(texture, color)
  texture:SetColorTexture(UnpackColor(color, DEFAULT_BACKGROUND_COLOR))
end


local function ApplyTemplateBorder(borderFrame, thickness, color, edges)
  local shown = thickness > 0
  local c = color
  edges = edges or EMPTY

  local topShown = shown and edges.top ~= false
  local bottomShown = shown and edges.bottom ~= false
  local leftShown = shown and edges.left ~= false
  local rightShown = shown and edges.right ~= false

  local top, bottom, left, right = borderFrame.top, borderFrame.bottom, borderFrame.left, borderFrame.right

  top:ClearAllPoints()
  top:SetPoint("TOPLEFT", borderFrame, "TOPLEFT", 0, 0)
  top:SetPoint("TOPRIGHT", borderFrame, "TOPRIGHT", 0, 0)
  top:SetHeight(thickness)
  top:SetColorTexture(c[1], c[2], c[3], c[4])
  top:SetShown(topShown)

  bottom:ClearAllPoints()
  if edges.centerBottom == true then
    bottom:SetPoint("LEFT", borderFrame, "BOTTOMLEFT", 0, 0)
    bottom:SetPoint("RIGHT", borderFrame, "BOTTOMRIGHT", 0, 0)
  else
    bottom:SetPoint("BOTTOMLEFT", borderFrame, "BOTTOMLEFT", 0, 0)
    bottom:SetPoint("BOTTOMRIGHT", borderFrame, "BOTTOMRIGHT", 0, 0)
  end
  bottom:SetHeight(thickness)
  bottom:SetColorTexture(c[1], c[2], c[3], c[4])
  bottom:SetShown(bottomShown)

  left:ClearAllPoints()
  if edges.centerLeft == true then
    left:SetPoint("TOP", borderFrame, "TOPLEFT", 0, 0)
    left:SetPoint("BOTTOM", borderFrame, "BOTTOMLEFT", 0, 0)
  else
    left:SetPoint("TOPLEFT", borderFrame, "TOPLEFT", 0, 0)
    left:SetPoint("BOTTOMLEFT", borderFrame, "BOTTOMLEFT", 0, 0)
  end
  left:SetWidth(thickness)
  left:SetColorTexture(c[1], c[2], c[3], c[4])
  left:SetShown(leftShown)

  right:ClearAllPoints()
  right:SetPoint("TOPRIGHT", borderFrame, "TOPRIGHT", 0, 0)
  right:SetPoint("BOTTOMRIGHT", borderFrame, "BOTTOMRIGHT", 0, 0)
  right:SetWidth(thickness)
  right:SetColorTexture(c[1], c[2], c[3], c[4])
  right:SetShown(rightShown)

  borderFrame:SetShown(topShown or bottomShown or leftShown or rightShown)
end

local function CreateDurationParts(parent, context)
  local frame = CreateFrame("Frame", context.name, parent, "PUI_DurationBarTemplate")
  ApplyRuntimeRootLayer(frame, parent)
  local parts = BarWidget.BindDurationBarFrame(frame, {})

  parts.kind = context.kind
  parts.status = parts.cooldownBar
  parts.background = parts.bg
  parts.valueTextFrame = parts.textFrame
  parts.valueText = parts.text
  parts.stackSegments = {}
  parts.chargeSlots = {}

  parts.label = frame:CreateFontString(nil, "OVERLAY")
  parts.label:SetJustifyH("RIGHT")
  parts.label:Hide()

  parts.barFrame:SetFrameStrata(frame:GetFrameStrata())
  parts.barFrame:SetFrameLevel(frame:GetFrameLevel())
  parts.barFrame:EnableMouse(false)
  parts.background:SetAllPoints(parts.barFrame)

  parts.iconFrame:SetFrameStrata(frame:GetFrameStrata())
  parts.iconFrame:SetFrameLevel(frame:GetFrameLevel() + 10)
  parts.iconFrame:EnableMouse(false)
  parts.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

  parts.status:SetFrameStrata(frame:GetFrameStrata())
  parts.status:SetFrameLevel(frame:GetFrameLevel())
  parts.status:SetMinMaxValues(0, 1)
  parts.status:SetValue(1)
  parts.status:SetStatusBarTexture(Theme.GetBarTexture())
  parts.status:GetStatusBarTexture():SetDrawLayer("ARTWORK", 0)

  parts.valueTextFrame:SetFrameStrata(frame:GetFrameStrata())
  parts.valueTextFrame:SetFrameLevel(frame:GetFrameLevel() + 20)
  parts.valueTextFrame:EnableMouse(false)
  parts.valueText:SetDrawLayer("OVERLAY", 7)

  return parts
end

local function CreateChargeParts(parent, context)
  local frame = CreateFrame("Frame", context.name, parent, "PUI_ChargeBarTemplate")
  ApplyRuntimeRootLayer(frame, parent)
  local parts = BarWidget.BindChargeBarFrame(frame, {})

  parts.kind = "charge"
  parts.chargeRoot = parts.slotsContainer
  parts.valueTextFrame = parts.timerTextContainer
  parts.valueText = parts.timerText
  parts.chargeSlots = {}
  parts.chargeSlotPool = {}
  parts.stackSegments = {}

  parts.iconFrame:SetFrameLevel(frame:GetFrameLevel() + 4)
  parts.icon:SetAllPoints(parts.iconFrame)
  parts.slotsContainer:SetFrameLevel(frame:GetFrameLevel() + 2)
  parts.chargeTrackerBar:SetFrameLevel(parts.slotsContainer:GetFrameLevel())
  parts.timerTextContainer:SetFrameStrata(frame:GetFrameStrata())
  parts.timerTextContainer:SetFrameLevel(frame:GetFrameLevel() + 24)
  parts.timerTextContainer:EnableMouse(false)
  parts.timerText:SetDrawLayer("OVERLAY", 7)
  parts.timerText:SetShadowOffset(1, -1)

  local countTextHolder = CreateFrame("Frame", nil, frame)
  countTextHolder:SetAllPoints(parts.slotsContainer)
  countTextHolder:SetFrameLevel(frame:GetFrameLevel() + 25)
  countTextHolder:EnableMouse(false)
  parts.countText = countTextHolder:CreateFontString(nil, "OVERLAY")
  ApplyFont(parts.countText, nil, 14)
  parts.countText:SetShadowOffset(1, -1)

  if ns.Client.IsRetail122 then
    parts.chargeTrackerBar:Hide()
  end

  return parts
end

local function EnsureStackSegments(parts, count)
  for index = #parts.stackSegments + 1, count do
    local segment = CreateFrame("StatusBar", nil, parts.status)
    segment:SetMinMaxValues(0, 1)
    segment:SetValue(0)
    segment:SetFrameLevel(parts.status:GetFrameLevel() + 1)
    parts.stackSegments[index] = segment
  end

  for index = count + 1, #parts.stackSegments do
    parts.stackSegments[index]:Hide()
  end

  return parts.stackSegments
end

local function BindChargeSlot(frame)
  local state = BarWidget.BindChargeSlotFrame(frame, {})
  state.rechargeBar:SetMinMaxValues(0, 1)
  state.fullBar:SetMinMaxValues(0, 1)
  state.fullBar:SetValue(1)
  state.rechargeBar:SetValue(0)
  return state
end

local function EnsureChargeSlots(parts, count)
  for index = #parts.chargeSlots + 1, count do
    local slot = table.remove(parts.chargeSlotPool)
    if not slot then
      local frame = CreateFrame("Frame", nil, parts.slotsContainer, "PUI_ChargeSlotTemplate")
      slot = BindChargeSlot(frame)
      if ns.Client.IsRetail122 then
        local offsetBar = CreateFrame("StatusBar", nil, frame)
        offsetBar:SetStatusBarTexture(WHITE_TEXTURE)
        offsetBar:SetStatusBarColor(1, 1, 1, 0)
        slot.offsetBar = offsetBar

        local mask = frame:CreateMaskTexture()
        ns.Pixel.SetTexture(mask, WHITE_TEXTURE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(slot.fullBar)
        slot.rechargeMask = mask
      end
    else
      slot.frame:SetParent(parts.slotsContainer)
    end

    parts.chargeSlots[index] = slot
  end

  for index = #parts.chargeSlots, count + 1, -1 do
    local slot = table.remove(parts.chargeSlots, index)
    if slot.offsetBar then
      BarWidget.StopTimerBar(slot.rechargeBar)
      slot.rechargeBar:Hide()
    end
    slot.frame:Hide()
    slot.borderFrame:Hide()
    parts.chargeSlotPool[#parts.chargeSlotPool + 1] = slot
  end

  return parts.chargeSlots
end

local function LayoutChargeSlots(parts, state)
  local cfg = state.config
  local count = state.maxCharges
  local vertical = cfg.orientation == "vertical"
  local scale = state.scale or 1
  local totalSize = vertical and parts.slotsContainer:GetHeight() or parts.slotsContainer:GetWidth()
  local thickness = vertical and parts.slotsContainer:GetWidth() or parts.slotsContainer:GetHeight()
  local spacing = cfg.slotSpacing * scale
  local available = math_max(1, totalSize - spacing * (count - 1))
  local span = available / count
  local slots = EnsureChargeSlots(parts, count)
  local texture = BarWidget.ResolveStatusBarTexture(cfg.texture)
  local background = CopyColor(cfg.slotBackgroundColor)
  local opacity = cfg.opacity
  background[4] = background[4] * opacity
  local barColor = CopyColor(state.color)
  barColor[4] = barColor[4] * opacity
  local fullColor = barColor
  if cfg.useDifferentFullColor == true then
    fullColor = CopyColor(cfg.fullChargeColor)
    fullColor[4] = fullColor[4] * opacity
  end
  local borderColor = CopyColor(cfg.slotBorderColor)
  borderColor[4] = borderColor[4] * opacity
  local borderSize = cfg.showSlotBorder == true
    and cfg.slotBorderThickness * scale
    or 0
  local inset = borderSize * ns.Pixel.GetOnePixel()
  local joinedSlots = spacing == 0
  local reverseFill = vertical and cfg.fillDirection == "DOWN"
    or not vertical and cfg.fillDirection == "LEFT"
  local rotateTexture = cfg.rotateTexture == true or (cfg.rotateTexture ~= false and vertical)

  local orientation = vertical and "VERTICAL" or "HORIZONTAL"
  local pitch = span + spacing
  if not ns.Client.IsRetail122 then
    parts.chargeTrackerBar:ClearAllPoints()
    parts.chargeTrackerBar:SetPoint("BOTTOMLEFT", parts.slotsContainer, "BOTTOMLEFT", 0, 0)
    parts.chargeTrackerBar:SetMinMaxValues(0, count)
    parts.chargeTrackerBar:SetValue(0)
    parts.chargeTrackerBar:SetOrientation(orientation)
    parts.chargeTrackerBar:SetSize(vertical and thickness or totalSize, vertical and totalSize or thickness)
    parts.chargeTrackerBar:Show()
  end

  for index = 1, count do
    local slot = slots[index]
    local offset = (index - 1) * pitch
    local size = index == count and math_max(1, totalSize - offset) or span
    local width = vertical and thickness or size
    local height = vertical and size or thickness
    local leftInset = inset
    local rightInset = inset
    local bottomInset = inset
    local topInset = inset
    local slotColor = barColor

    if joinedSlots and vertical then
      bottomInset = index == 1 and inset or 0
      topInset = index == count and inset or 0
    elseif joinedSlots then
      leftInset = index == 1 and inset or 0
      rightInset = index == count and inset or 0
    end

    local contentWidth = math_max(1, width - leftInset - rightInset)
    local contentHeight = math_max(1, height - bottomInset - topInset)

    if cfg.usePerSlotColors == true then
      local configured = cfg["chargeSlot" .. index .. "Color"]
      slotColor = CopyColor(configured, CHARGE_SLOT_DEFAULT_COLORS[index] or barColor)
      slotColor[4] = slotColor[4] * opacity
    end

    slot.slotIndex = index
    slot.contentWidth = contentWidth
    slot.contentHeight = contentHeight
    slot.contentInset = vertical and bottomInset or leftInset

    slot.frame:ClearAllPoints()
    slot.frame:SetSize(width, height)
    slot.frame:SetPoint("BOTTOMLEFT", parts.slotsContainer, "BOTTOMLEFT", vertical and 0 or offset, vertical and offset or 0)
    slot.frame:SetFrameLevel(parts.slotsContainer:GetFrameLevel() + 1)
    slot.frame:SetClipsChildren(true)

    slot.background:ClearAllPoints()
    slot.background:SetAllPoints(slot.frame)
    SetBackground(slot.background, background)
    slot.background:Show()

    slot.rechargeBar:SetParent(slot.frame)
    slot.rechargeBar:ClearAllPoints()
    slot.rechargeBar:SetSize(contentWidth, contentHeight)
    if slot.offsetBar then
      -- Include the gaps in the offset bar so its fill edge lands at the next slot.
      slot.offsetBar:ClearAllPoints()
      slot.offsetBar:SetPoint("BOTTOMLEFT", slot.frame, "BOTTOMLEFT", vertical and 0 or -offset, vertical and -offset or 0)
      slot.offsetBar:SetSize(vertical and thickness or pitch * count, vertical and pitch * count or thickness)
      slot.offsetBar:SetOrientation(orientation)
      slot.offsetBar:SetMinMaxValues(0, count)

      local fill = slot.offsetBar:GetStatusBarTexture()
      local edge = vertical and "TOPLEFT" or "BOTTOMRIGHT"
      slot.rechargeBar:SetPoint("BOTTOMLEFT", fill, edge, leftInset, bottomInset)
    elseif vertical then
      slot.rechargeBar:SetPoint("BOTTOM", parts.chargeTrackerTexture, "TOP", 0, bottomInset)
    else
      slot.rechargeBar:SetPoint("LEFT", parts.chargeTrackerTexture, "RIGHT", leftInset, 0)
    end
    if slot.rechargeMask and slot.rechargeTexture then
      slot.rechargeTexture:RemoveMaskTexture(slot.rechargeMask)
    end
    ns.Pixel.SetStatusBarTexture(slot.rechargeBar, texture)
    if slot.rechargeMask then
      slot.rechargeTexture = slot.rechargeBar:GetStatusBarTexture()
      slot.rechargeTexture:AddMaskTexture(slot.rechargeMask)
    end
    slot.rechargeBar:SetStatusBarColor(slotColor[1], slotColor[2], slotColor[3], slotColor[4])
    slot.rechargeBar:SetOrientation(vertical and "VERTICAL" or "HORIZONTAL")
    slot.rechargeBar:SetReverseFill(reverseFill)
    slot.rechargeBar:SetRotatesTexture(rotateTexture)
    slot.rechargeBar:SetFrameLevel(slot.frame:GetFrameLevel() + 1)

    slot.fullBar:SetParent(slot.frame)
    slot.fullBar:ClearAllPoints()
    slot.fullBar:SetSize(contentWidth, contentHeight)
    slot.fullBar:SetPoint("BOTTOMLEFT", slot.frame, "BOTTOMLEFT", leftInset, bottomInset)
    ns.Pixel.SetStatusBarTexture(slot.fullBar, texture)
    local resolvedFull = cfg.usePerSlotColors == true and cfg.useDifferentFullColor ~= true and slotColor or fullColor
    slot.fullBar:SetStatusBarColor(resolvedFull[1], resolvedFull[2], resolvedFull[3], resolvedFull[4])
    slot.fullBar:SetOrientation(vertical and "VERTICAL" or "HORIZONTAL")
    slot.fullBar:SetReverseFill(reverseFill)
    slot.fullBar:SetRotatesTexture(rotateTexture)
    slot.fullBar:SetFrameLevel(slot.frame:GetFrameLevel() + 2)
    slot.fullBar:SetMinMaxValues(ns.Client.IsRetail122 and index - 1 or index - 0.01, index)
    slot.fullBar:SetValue(0)

    slot.borderFrame:SetParent(parts.slotsContainer)
    slot.borderFrame:ClearAllPoints()
    slot.borderFrame:SetAllPoints(slot.frame)
    slot.borderFrame:SetFrameLevel(slot.frame:GetFrameLevel() + 3)

    local edges
    if joinedSlots and vertical then
      edges = {
        top = index == count,
        bottom = true,
        left = true,
        right = true,
        centerBottom = index > 1,
      }
    elseif joinedSlots then
      edges = {
        top = true,
        bottom = true,
        left = true,
        right = index == count,
        centerLeft = index > 1,
      }
    end

    ApplyTemplateBorder(slot.borderFrame, inset, borderColor, edges)
    slot.fullBar:Show()
    slot.frame:Show()
  end
end

function PCMPresentation.ApplyChargeCount(parts, currentCharges)
  if parts.countTextEnabled then
    parts.countText:SetText(currentCharges)
  end
  if not ns.Client.IsRetail122 then
    parts.chargeTrackerBar:SetValue(currentCharges)
  end

  for _, slot in ipairs(parts.chargeSlots) do
    slot.fullBar:SetValue(currentCharges)
    if slot.offsetBar then
      slot.offsetBar:SetValue(currentCharges)
    end
  end
end

function PCMPresentation.AnchorChargeTimerText(parts, cfg, isRecharging, rechargeBar)
  local container = parts.timerTextContainer
  local slots = parts.chargeSlots
  local firstSlot = slots[1]
  local lastSlot = slots[#slots]

  container:ClearAllPoints()

  if ns.Client.IsRetail122 then
    local timerBar = rechargeBar or (isRecharging and firstSlot.rechargeBar)
    container:SetAllPoints(timerBar or parts.slotsContainer)
    return
  end

  if cfg.dynamicTextOnSlot == false then
    container:SetAllPoints(parts.slotsContainer)
    return
  end

  if isRecharging then
    container:SetSize(firstSlot.contentWidth, firstSlot.contentHeight)
    if cfg.orientation == "vertical" then
      container:SetPoint("BOTTOM", parts.chargeTrackerTexture, "TOP", 0, firstSlot.contentInset)
    else
      container:SetPoint("LEFT", parts.chargeTrackerTexture, "RIGHT", firstSlot.contentInset, 0)
    end
    return
  end

  container:SetAllPoints(lastSlot.fullBar)
end

local BAR_TEXT_INSETS = {
  LEFT = { 4, 0 },
  RIGHT = { -4, 0 },
  TOP = { 0, -2 },
  BOTTOM = { 0, 2 },
}

function PCMPresentation.AnchorBarText(fontString, bar, point, offsetX, offsetY)
  local inset = BAR_TEXT_INSETS[point]
  local x, y = offsetX, offsetY
  if inset then
    x, y = x + inset[1], y + inset[2]
  end

  fontString:ClearAllPoints()
  fontString:SetPoint(point, bar, point, x, y)
  fontString:SetJustifyH((point == "LEFT" or point == "RIGHT") and point or "CENTER")
end

local PCMBarAdapter = {}

function PCMBarAdapter.Create(parent, context)
  if context.template == "charge" then
    return CreateChargeParts(parent, context)
  end
  return CreateDurationParts(parent, context)
end

function PCMBarAdapter.BindDataProvider(parts, provider)
  parts.provider = provider
end

function PCMBarAdapter.ApplyStyle(parts, state)
  ApplyFont(parts.valueText, state.font, 14)
  IconSkin.MakeIconSquare(parts.icon, { crop = 0.08 })
  local cfg = state.config
  if parts.kind == "charge" then
    parts.countTextEnabled = cfg.showChargeText == true
    parts.countText:SetShown(parts.countTextEnabled)
    if parts.countTextEnabled then
      ApplyFont(parts.countText, {
        font = state.font.font,
        size = cfg.chargeTextSize * (state.scale or 1),
        flags = state.font.flags,
        color = state.font.color,
      }, 14)
    end
    return
  end

  if state.applyBackground ~= false then
    SetBackground(parts.background, state.backgroundColor or cfg.backgroundColor)
    parts.background:Show()
  end
  ns.Pixel.SetStatusBarTexture(parts.status, BarWidget.ResolveStatusBarTexture(state.texture))
  parts.status:SetStatusBarColor(UnpackColor(state.color, DEFAULT_BAR_COLOR))
  if state.applyBorder ~= false then
    BarWidget.ApplyBorder(
      parts.barFrame,
      state.borderSize or cfg.borderSize,
      CopyColor(state.borderColor or cfg.borderColor, DEFAULT_BORDER_COLOR)
    )
  end
  ApplyFont(parts.label, state.labelFont or state.font, 10)
end

function PCMBarAdapter.ApplyGeometry(parts, state)
  if state.skipGeometry == true then
    return
  end

  local cfg = state.config
  local minimumSize = Round(1)
  local width = math_max(minimumSize, Round(state.width))
  local height = math_max(minimumSize, Round(state.height))
  local vertical = cfg.orientation == "vertical"
  local showIcon = state.showIcon == true
  local scale = state.scale or 1
  local iconSize = showIcon and math_max(minimumSize, Round(state.iconSize)) or 0

  if iconSize >= width then
    iconSize = math_max(1, width - 1)
  end

  local isCharge = parts.kind == "charge"
  local bar = isCharge and parts.slotsContainer or parts.barFrame
  local barLength = showIcon and math_max(1, width - iconSize) or width
  if vertical then
    parts.frame:SetSize(math_max(height, iconSize), width)
    bar:SetSize(height, barLength)
  else
    parts.frame:SetSize(width, math_max(height, iconSize))
    bar:SetSize(barLength, height)
  end

  local side, oppositeSide
  if vertical then
    side, oppositeSide = "TOP", "BOTTOM"
  else
    side, oppositeSide = "LEFT", "RIGHT"
  end
  if cfg.iconAnchor == "bottom" or cfg.iconAnchor == "right" then
    side, oppositeSide = oppositeSide, side
  end

  bar:ClearAllPoints()
  parts.iconFrame:ClearAllPoints()
  parts.iconFrame:SetShown(showIcon)
  parts.icon:SetShown(showIcon)
  if showIcon then
    parts.iconFrame:SetSize(iconSize, iconSize)
    parts.iconFrame:SetPoint(side, parts.frame, side, 0, 0)
    bar:SetPoint(side, parts.iconFrame, oppositeSide, 0, 0)
    parts.icon:ClearAllPoints()
    parts.icon:SetAllPoints(parts.iconFrame)
  else
    bar:SetPoint("CENTER", parts.frame, "CENTER", 0, 0)
  end

  if isCharge then
    LayoutChargeSlots(parts, state)

    parts.timerTextContainer:SetParent(parts.slotsContainer)
    PCMPresentation.AnchorChargeTimerText(parts, cfg, true)
    PCMPresentation.AnchorBarText(
      parts.timerText,
      parts.timerTextContainer,
      cfg.textAnchor,
      cfg.textOffsetX * scale,
      cfg.textOffsetY * scale
    )
    if parts.countTextEnabled then
      PCMPresentation.AnchorBarText(
        parts.countText,
        parts.slotsContainer,
        cfg.chargeTextAnchor,
        cfg.chargeTextOffsetX * scale,
        cfg.chargeTextOffsetY * scale
      )
    end
    return
  end

  parts.status:ClearAllPoints()
  local borderInset = (state.borderSize or cfg.borderSize) * ns.Pixel.GetOnePixel()
  parts.status:SetPoint("TOPLEFT", parts.barFrame, "TOPLEFT", borderInset, -borderInset)
  parts.status:SetPoint("BOTTOMRIGHT", parts.barFrame, "BOTTOMRIGHT", -borderInset, borderInset)
  parts.status:SetOrientation(vertical and "VERTICAL" or "HORIZONTAL")

  parts.status:SetReverseFill(
    vertical and cfg.fillDirection ~= "UP" or not vertical and cfg.fillDirection == "LEFT"
  )

  parts.contentWidth = math_max(minimumSize, (vertical and height or barLength) - borderInset * 2)
  parts.contentHeight = math_max(minimumSize, (vertical and barLength or height) - borderInset * 2)

  PCMPresentation.AnchorBarText(
    parts.valueText,
    parts.barFrame,
    cfg.textAnchor,
    cfg.textOffsetX * scale,
    cfg.textOffsetY * scale
  )
  parts.label:ClearAllPoints()
  parts.label:SetPoint("RIGHT", parts.frame, "LEFT", -6, 0)
end

function PCMBarAdapter.ApplyVisibility(parts, state)
  if state.skipVisibility == true then
    return
  end

  local visible = state.visible ~= false and state.config.enabled ~= false
  parts.frame:SetShown(visible)
  if not visible then
    return
  end

  parts.frame:SetAlpha(1)

  local provider = parts.provider
  local iconTexture = Presentation.Read(provider, "icon", nil, parts, state)
  if iconTexture then
    parts.icon:SetTexture(iconTexture)
  end

  parts.valueText:SetText(Presentation.Read(provider, "text", "", parts, state))
  parts.valueText:SetShown(state.showText ~= false)

  if parts.kind == "charge" then
    return
  end

  local maximum = Presentation.Read(provider, "maximum", 1, parts, state)
  parts.status:SetMinMaxValues(Presentation.Read(provider, "minimum", 0, parts, state), maximum)
  parts.status:SetValue(Presentation.Read(provider, "value", maximum, parts, state))

  local label = Presentation.Read(provider, "label", "", parts, state)
  parts.label:SetText(label)
  parts.label:SetShown(label ~= "")
end

function PCMBarAdapter.Release(parts)
  parts.provider = nil
  parts.frame:Hide()
  parts.frame:ClearAllPoints()
end

local PCMIconAdapter = {}

function PCMIconAdapter.Create(parent)
  local frame = CreateFrame("Frame", nil, parent)
  ApplyRuntimeRootLayer(frame, parent)
  local background = frame:CreateTexture(nil, "BACKGROUND")
  local icon = frame:CreateTexture(nil, "ARTWORK")
  local cooldown = CreateFrame("Cooldown", nil, frame, "CooldownFrameTemplate")
  local chargeCooldown = CreateFrame("Cooldown", nil, frame, "CooldownFrameTemplate")
  local cooldownText = cooldown:CreateFontString(nil, "OVERLAY")
  local chargeHolder = CreateFrame("Frame", nil, frame)
  local chargeText = chargeHolder:CreateFontString(nil, "OVERLAY")
  local keybindHolder = CreateFrame("Frame", nil, frame)
  local keybindText = keybindHolder:CreateFontString(nil, "OVERLAY")
  local glow = frame:CreateTexture(nil, "OVERLAY", nil, 5)

  ApplyFont(cooldownText, nil, 11)
  ApplyFont(chargeText, nil, 10)
  ApplyFont(keybindText, nil, 8)
  local qualityHolder = CreateFrame("Frame", nil, frame)
  local qualityTexture = qualityHolder:CreateTexture(nil, "OVERLAY", nil, 7)

  background:SetAllPoints(frame)
  icon:SetAllPoints(frame)
  cooldown:SetAllPoints(icon)
  cooldown:SetDrawBling(false)
  cooldown:SetDrawEdge(false)
  cooldown:SetHideCountdownNumbers(true)
  cooldown:SetSwipeColor(0, 0, 0, 0.72)
  cooldown:SetSwipeTexture(WHITE_TEXTURE)
  IconSkin.SquareCooldown(cooldown)

  chargeCooldown:SetAllPoints(icon)
  chargeCooldown:SetDrawBling(false)
  chargeCooldown:SetDrawEdge(false)
  chargeCooldown:SetHideCountdownNumbers(true)
  chargeCooldown:SetSwipeColor(0, 0, 0, 0.72)
  chargeCooldown:SetSwipeTexture(WHITE_TEXTURE)
  IconSkin.SquareCooldown(chargeCooldown)

  cooldownText:SetPoint("CENTER", frame, "CENTER", 0, 0)
  chargeText:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -3, 3)
  keybindText:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -3, -3)
  chargeHolder:SetAllPoints(frame)
  chargeHolder:EnableMouse(false)
  keybindHolder:SetAllPoints(frame)
  keybindHolder:EnableMouse(false)
  glow:SetPoint("TOPLEFT", frame, "TOPLEFT", -2, 2)
  glow:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 2, -2)
  glow:SetTexture(WHITE_TEXTURE)
  glow:SetBlendMode("ADD")
  glow:Hide()
  qualityHolder:SetAllPoints(frame)
  qualityHolder:EnableMouse(false)
  qualityHolder:Hide()

  return {
    frame = frame,
    background = background,
    icon = icon,
    cooldown = cooldown,
    chargeCooldown = chargeCooldown,
    cooldownText = cooldownText,
    chargeHolder = chargeHolder,
    chargeText = chargeText,
    keybindHolder = keybindHolder,
    keybindText = keybindText,
    glow = glow,
    qualityHolder = qualityHolder,
    qualityTexture = qualityTexture,
  }
end

function PCMIconAdapter.BindDataProvider(parts, provider)
  parts.provider = provider
end

function PCMIconAdapter.ApplyStyle(parts, state)
  local size = math_max(Round(1), Round(state.size))
  local inset = Round(state.inset or 0)

  parts.frame:SetSize(size, size)
  SetBackground(parts.background, state.backgroundColor)
  BarWidget.ApplyBorder(parts.frame, state.borderSize, state.borderColor)

  parts.icon:ClearAllPoints()
  parts.icon:SetPoint("TOPLEFT", parts.frame, "TOPLEFT", inset, -inset)
  parts.icon:SetPoint("BOTTOMRIGHT", parts.frame, "BOTTOMRIGHT", -inset, inset)
  IconSkin.MakeIconSquare(parts.icon, { crop = 0.08 })

  parts.cooldown:ClearAllPoints()
  parts.cooldown:SetAllPoints(parts.icon)
  IconSkin.SquareCooldown(parts.cooldown)
  parts.chargeCooldown:ClearAllPoints()
  parts.chargeCooldown:SetAllPoints(parts.icon)
  IconSkin.SquareCooldown(parts.chargeCooldown)

  ApplyFont(parts.cooldownText, state.cooldownFont, 11)
  ApplyFont(parts.chargeText, state.chargeFont, 10)
  ApplyFont(parts.keybindText, state.keybindFont, 8)

  parts.keybindHolder:SetFrameLevel(parts.frame:GetFrameLevel() + 12)
  parts.chargeHolder:SetFrameLevel(parts.frame:GetFrameLevel() + ICON_COUNT_FRAME_LEVEL_OFFSET)
  parts.qualityHolder:SetFrameLevel(parts.frame:GetFrameLevel() + 2)
  parts.qualityTexture:ClearAllPoints()
  local qualityOffset = Round(size * 11 / 36)
  parts.qualityTexture:SetPoint("CENTER", parts.qualityHolder, "TOPLEFT", qualityOffset, -qualityOffset)
  parts.qualityTexture:SetScale(size / 36)
end

function PCMIconAdapter.ApplyGeometry() end

function PCMIconAdapter.ApplyVisibility(parts, state)
  if state.skipVisibility == true then
    return
  end

  local provider = parts.provider
  local visible = state.visible ~= false
  parts.frame:SetShown(visible)
  if not visible then
    return
  end

  local texture = Presentation.Read(provider, "icon", nil, parts, state)
  if texture then
    parts.icon:SetTexture(texture)
  end
  parts.cooldownText:SetText(Presentation.Read(provider, "cooldownText", "", parts, state))
  parts.chargeText:SetText(Presentation.Read(provider, "chargeText", "", parts, state))
  parts.keybindText:SetText(Presentation.Read(provider, "keybindText", "", parts, state))
  parts.glow:SetShown(Presentation.Read(provider, "glow", false, parts, state) == true)
  local qualityAtlas = Presentation.Read(provider, "qualityAtlas", nil, parts, state)
  if qualityAtlas then
    parts.qualityTexture:SetAtlas(qualityAtlas, true)
    parts.qualityHolder:Show()
  else
    parts.qualityHolder:Hide()
  end
end

function PCMIconAdapter.Release(parts)
  parts.provider = nil
  parts.frame:Hide()
  parts.frame:ClearAllPoints()
end

function PCMPresentation.CreateOwnedIcon(parent)
  local parts = Presentation.Create("PCMIcon", parent, {})
  parts.itemDuration = C_DurationUtil.CreateDuration()

  parts.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  if ns.Client.IsRetail122 then
    local cooldownIcon = parts.frame:CreateTexture(nil, "ARTWORK", nil, 1)
    cooldownIcon:SetAllPoints(parts.icon)
    cooldownIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    cooldownIcon:SetAlpha(0)
    parts.cooldownIcon = cooldownIcon
  end
  parts.cooldownText:Hide()
  parts.chargeCooldown:SetFrameLevel(parts.frame:GetFrameLevel() + 3)
  parts.cooldown:SetFrameLevel(parts.frame:GetFrameLevel() + 4)
  parts.chargeHolder:SetFrameLevel(parts.frame:GetFrameLevel() + ICON_COUNT_FRAME_LEVEL_OFFSET)
  parts.keybindHolder:SetFrameLevel(parts.frame:GetFrameLevel() + 12)
  parts.qualityHolder:SetFrameLevel(parts.frame:GetFrameLevel() + 2)

  local unavailable = parts.frame:CreateTexture(nil, "OVERLAY", nil, 3)
  unavailable:SetAllPoints(parts.icon)
  unavailable:SetTexture(WHITE_TEXTURE)
  unavailable:SetVertexColor(0, 0, 0, 1)
  unavailable:SetAlpha(0)

  local outOfRange = parts.frame:CreateTexture(nil, "OVERLAY", nil, 4)
  outOfRange:SetAllPoints(parts.icon)
  outOfRange:SetTexture(WHITE_TEXTURE)
  outOfRange:SetVertexColor(0.65, 0.05, 0.05, 1)
  outOfRange:SetBlendMode("MOD")
  outOfRange:SetAlpha(0)

  parts.unavailable = unavailable
  parts.outOfRange = outOfRange
  parts.glow:Show()
  parts.glow:SetAlpha(0)
  return parts
end

function PCMPresentation.CreateOwnedAuraIcon(parent)
  local frame = CreateFrame("Frame", nil, parent)
  ApplyRuntimeRootLayer(frame, parent)
  frame:EnableMouse(false)

  local background = frame:CreateTexture(nil, "BACKGROUND")
  background:SetAllPoints(frame)
  local icon = frame:CreateTexture(nil, "ARTWORK")
  icon:SetAllPoints(frame)

  return {
    frame = frame,
    background = background,
    icon = icon,
  }
end

local function ApplyOwnedTextStyle(fontString, parent, config, role, fallbackSize)
  ApplyFont(fontString, config, fallbackSize)
  local point, x, y = IconSkin.ResolveTextAnchor(role, config.point, config.offsetX, config.offsetY)
  fontString:ClearAllPoints()
  fontString:SetPoint(point, parent, point, x, y)
end

local function ApplyOwnedCooldownDisplay(parts, isOnGCD, isTotem)
  local mode = isTotem and "totem" or isOnGCD and "gcd" or "cooldown"
  if parts.appliedCooldownDisplayMode == mode then
    return
  end

  local swipe = parts.resolvedSwipe
  local show, edge, color = swipe.showCooldown, swipe.cooldownEdge, swipe.cooldownColor
  local edgeColor = swipe.cooldownEdgeColor
  local reverse = swipe.reverse
  local showText = parts.showCooldownText
  if isTotem then
    show, edge, color = swipe.showDuration, swipe.durationEdge, swipe.durationColor
    edgeColor = swipe.durationEdgeColor
    reverse = swipe.durationReverse
    showText = parts.showDurationText
  elseif isOnGCD then
    show, edge, color = swipe.showGCD, swipe.gcdEdge, swipe.gcdColor
    edgeColor = swipe.gcdEdgeColor
  end
  parts.cooldown:SetDrawSwipe(show)
  parts.cooldown:SetDrawEdge(show and edge)
  parts.cooldown:SetEdgeColor(UnpackColor(edgeColor))
  parts.cooldown:SetReverse(reverse)
  parts.cooldown:SetSwipeColor(UnpackColor(color))
  parts.cooldown:SetHideCountdownNumbers(not showText)
  parts.chargeCooldown:SetDrawSwipe(not isTotem and swipe.showCooldown)
  parts.chargeCooldown:SetDrawEdge(not isTotem and swipe.showCooldown and swipe.rechargeEdge)
  parts.chargeCooldown:SetEdgeColor(UnpackColor(swipe.cooldownEdgeColor))
  parts.chargeCooldown:SetHideCountdownNumbers(isTotem or not parts.showRechargeText)

  parts.appliedCooldownDisplayMode = mode
end

function PCMPresentation.ApplyOwnedIconStyle(parts, style, isOnGCD)
  local size = math_max(Round(1), Round(style.size))

  SetBackground(parts.background, style.backgroundColor)
  BarWidget.ApplyBorder(parts.frame, style.borderSize, style.borderColor)

  IconSkin.StyleCooldownText(parts.cooldown, style.cooldownFont)
  IconSkin.StyleCooldownText(parts.chargeCooldown, style.cooldownFont)
  ApplyOwnedTextStyle(parts.chargeText, parts.frame, style.chargeFont, "charge", 10)
  ApplyOwnedTextStyle(parts.keybindText, parts.frame, style.keybindFont, "keybind", 8)

  parts.qualityTexture:ClearAllPoints()
  local qualityOffset = Round(size * 11 / 36)
  parts.qualityTexture:SetPoint(
    "CENTER",
    parts.qualityHolder,
    "TOPLEFT",
    qualityOffset,
    -qualityOffset
  )
  parts.qualityTexture:SetScale(size / 36)

  parts.tooltipsEnabled = style.tooltips == true
  parts.frame:SetMouseClickEnabled(false)
  parts.frame:SetMouseMotionEnabled(parts.tooltipsEnabled)

  local swipe = style.resolvedSwipe
  parts.resolvedSwipe = swipe
  parts.showDurationText = style.showDurationText
  parts.chargeCooldown:SetReverse(swipe.reverse)
  parts.chargeCooldown:SetSwipeColor(UnpackColor(swipe.cooldownColor))

  local cooldownCount = style.cooldown and style.cooldown.show
  if cooldownCount == nil then
    cooldownCount = style.viewerCounts.cooldown ~= false
  end
  parts.showCooldownText = swipe.cooldownEnabled and cooldownCount == true

  local rechargeCount = cooldownCount
  if style.hasCharges
    and style.cooldown
    and style.cooldown.rechargeShow ~= nil
  then
    rechargeCount = style.cooldown.rechargeShow == true
  end
  parts.showRechargeText = swipe.cooldownEnabled and rechargeCount == true
  parts.appliedCooldownDisplayMode = nil
  ApplyOwnedCooldownDisplay(parts, isOnGCD == true, parts.totemDisplayActive == true)
  local appearance = style.appearance or EMPTY
  parts.readyDesaturation = 1 - Clamp(appearance.readySaturation or 1, 0, 1)
  parts.cooldownDesaturation = 1 - Clamp(
    appearance.cooldownSaturation or (swipe.desaturateCooldown and 0 or 1), 0, 1
  )
  parts.auraDesaturation = 1 - Clamp(appearance.auraSaturation or 1, 0, 1)

  parts.chargeHolder:SetFrameLevel(parts.frame:GetFrameLevel() + ICON_COUNT_FRAME_LEVEL_OFFSET)
  parts.chargeText:SetShown(style.charge.show == true)

  parts.customTexture = appearance.texture
end

function PCMPresentation.ApplyOwnedAuraIconStyle(parts, style)
  SetBackground(parts.background, style.backgroundColor)
  BarWidget.ApplyBorder(parts.frame, style.borderSize, style.borderColor)

  IconSkin.MakeIconSquare(parts.icon, { crop = 0.08 })

  parts.customTexture = style.appearance and style.appearance.texture or nil
end

function PCMPresentation.ApplyOwnedIconVisibility(parts, style)
  parts.frame:SetShown(style.visible ~= false)
end

function PCMPresentation.ConfigureOwnedAuraLayer(parts, button, unit, style)
  local auraParts = AuraWidget.BindApplicationDurationButton(button)
  local isTotem = unit == "totem"
  button:ClearAllPoints()
  if parts.cooldown then
    button:SetScale(parts.frame:GetEffectiveScale() / button:GetParent():GetEffectiveScale())
    button:SetAllPoints(parts.frame)
  else
    button:SetPoint("TOPLEFT", parts.frame, "TOPLEFT")
    button:SetSize(style.size, style.size)
  end
  button:SetFrameStrata(parts.frame:GetFrameStrata())
  button:SetFrameLevel(parts.frame:GetFrameLevel() + (unit == "player" and 7 or 6))

  if isTotem then
    auraParts.icon:Show()
  else
    AuraWidget.ConfigureIcon(auraParts)
  end
  auraParts.icon:ClearAllPoints()
  auraParts.icon:SetAllPoints(button)
  IconSkin.MakeIconSquare(auraParts.icon, { crop = 0.08 })
  if not auraParts.ownedBackground then
    auraParts.ownedBackground = button:CreateTexture(nil, "BACKGROUND")
    auraParts.ownedBackground:SetAllPoints(button)
  end
  SetBackground(auraParts.ownedBackground, style.backgroundColor)
  if not auraParts.ownedCustomTexture then
    auraParts.ownedCustomTexture = button:CreateTexture(nil, "ARTWORK", nil, 2)
    auraParts.ownedCustomTexture:SetAllPoints(auraParts.icon)
  end
  auraParts.ownedCustomTexture:SetTexture(parts.customTexture)
  auraParts.ownedCustomTexture:SetShown(parts.customTexture ~= nil)
  if isTotem then
    auraParts.durationCooldown:Show()
  else
    AuraWidget.ConfigureDurationCooldown(auraParts)
  end
  IconSkin.SquareCooldown(auraParts.durationCooldown)
  auraParts.durationCooldown:SetFrameLevel(button:GetFrameLevel() + 3)
  local swipe = style.resolvedSwipe
  auraParts.durationCooldown:SetReverse(swipe.durationReverse)
  auraParts.durationCooldown:SetDrawEdge(swipe.showDuration and swipe.durationEdge)
  auraParts.durationCooldown:SetEdgeColor(UnpackColor(swipe.durationEdgeColor))
  auraParts.durationCooldown:SetDrawSwipe(swipe.showDuration)
  auraParts.durationCooldown:SetHideCountdownNumbers(style.showDurationText ~= true)
  IconSkin.StyleCooldownText(auraParts.durationCooldown, style.cooldownFont)
  auraParts.durationCooldown:SetSwipeColor(UnpackColor(swipe.durationColor))

  if not auraParts.ownedIconBorder then
    auraParts.ownedIconBorder = CreateFrame("Frame", nil, button)
    auraParts.ownedIconBorder:SetAllPoints(button)
  end
  auraParts.ownedIconBorder:SetFrameLevel(auraParts.durationCooldown:GetFrameLevel() + 1)
  BarWidget.ApplyBorder(auraParts.ownedIconBorder, style.borderSize, style.borderColor)

  auraParts.applicationHolder:ClearAllPoints()
  auraParts.applicationHolder:SetAllPoints(button)
  auraParts.applicationHolder:SetFrameLevel(button:GetFrameLevel() + 5)
  ApplyOwnedTextStyle(
    auraParts.applicationText,
    auraParts.applicationHolder,
    style.chargeFont,
    "charge",
    10
  )
  if isTotem then
    auraParts.applicationHolder:Hide()
  elseif style.charge.show and not style.resourceCountSpellID then
    AuraWidget.ConfigureApplicationCount(auraParts)
  else
    AuraWidget.DisableApplicationCount(auraParts)
  end

  local appearance = style.appearance or EMPTY
  local auraAlpha = appearance.auraAlpha or 1
  button:SetAlpha(auraAlpha)
  button:SetMouseClickEnabled(false)
  button:SetMouseMotionEnabled(style.tooltips == true and auraAlpha > 0)
  local desaturation = 1 - Clamp(appearance.auraSaturation or 1, 0, 1)
  auraParts.icon:SetDesaturation(desaturation)
  auraParts.ownedCustomTexture:SetDesaturation(desaturation)

  local glowStyle = appearance.auraGlowStyle or "NONE"
  local glowColor = CopyColor(appearance.auraGlowColor, { 1, 1, 1, 1 })
  local auraSize = style.size
  if auraParts.ownedAuraGlow then
    Glow.Configure(
      auraParts.ownedAuraGlow,
      auraSize,
      auraSize,
      glowStyle,
      glowColor,
      appearance.auraGlowDesign
    )
  elseif glowStyle ~= "NONE" then
    auraParts.ownedAuraGlow = Glow.Create(
      button,
      auraSize,
      auraSize,
      glowStyle,
      glowColor,
      appearance.auraGlowDesign
    )
  end

  if not isTotem then
    auraParts.refreshGlow = Glow.ConfigureRefresh(
      auraParts.refreshGlow,
      button,
      auraSize,
      auraSize,
      style.refreshGlow.refreshGlowStyle,
      style.refreshGlow.refreshGlowColor,
      style.refreshGlow.refreshGlowDesign
    )
  end
end

-- Without an entry the glow is off.
function PCMPresentation.ConfigureCueGlow(host, entry, viewerKey, width, height)
  local spellID, source
  if entry then
    spellID, source = ns.PCMIconSettings:GetCueGlow(entry, viewerKey)
  end
  if not spellID then
    ProcGlow.Configure(host)
    return
  end

  local spellIDs = {}
  ns.PCMCatalog:AddAuraCandidates(spellIDs, spellID)
  ProcGlow.Configure(
    host,
    spellIDs,
    width,
    height,
    source.cueGlowStyle or "PROC",
    source.cueGlowColor or Glow.PROC_COLOR,
    source.cueGlowDesign
  )
end

function PCMPresentation.CreateOwnedAuraBar(parent)
  local frame = CreateFrame("Frame", nil, parent)
  ApplyRuntimeRootLayer(frame, parent)
  frame:SetSize(250, 20)
  frame:EnableMouse(false)
  return {
    frame = frame,
  }
end

function PCMPresentation.ConfigureOwnedAuraBar(parts, button, style, isTotem)
  local auraParts = AuraWidget.BindApplicationDurationButton(button)
  local vertical = style.orientation == "VERTICAL"
  local length = style.width
  local thickness = style.height
  local iconPlacement = style.iconPlacement
  local showIcon = iconPlacement ~= "HIDE"
  local iconSize = showIcon and thickness or 0
  local barLength = showIcon and math_max(1, length - iconSize) or length
  local barWidth = vertical and thickness or barLength
  local barHeight = vertical and barLength or thickness

  button:ClearAllPoints()
  button:SetAllPoints(parts.frame)
  button:SetFrameStrata(parts.frame:GetFrameStrata())
  button:SetFrameLevel(parts.frame:GetFrameLevel() + 1)
  button:EnableMouse(style.tooltips == true)

  ApplyFont(auraParts.durationText, style.durationFont, 12)
  ApplyFont(auraParts.applicationText, style.applicationFont, 10)

  if isTotem then
    auraParts.durationBar:Show()
    auraParts.durationTextHolder:Show()
    auraParts.durationText:Show()
    auraParts.durationCooldown:Hide()
    if not auraParts.totemDurationBinding then
      auraParts.totemDurationBinding = BarWidget.CreateDurationBinding(auraParts.durationText)
    end
  else
    AuraWidget.ConfigureDurationBar(
      auraParts,
      nil,
      Enum.StatusBarTimerDirection.RemainingTime
    )
    AuraWidget.ConfigureDurationText(auraParts, BarWidget.GetDurationFormatter())
    AuraWidget.ConfigureIcon(auraParts)
  end

  auraParts.durationBar:ClearAllPoints()
  auraParts.durationBar:SetSize(barWidth, barHeight)
  auraParts.durationBar:SetOrientation(vertical and "VERTICAL" or "HORIZONTAL")
  auraParts.durationBar:SetReverseFill(
    vertical and style.drainDirection == "TOP_TO_BOTTOM"
      or not vertical and style.drainDirection == "LEFT_TO_RIGHT"
  )
  auraParts.durationBar:SetStatusBarTexture(
    BarWidget.ResolveStatusBarTexture(style.texture)
  )
  auraParts.durationBar:SetStatusBarColor(UnpackColor(style.color))

  if not auraParts.ownedBackground then
    auraParts.ownedBackground = auraParts.durationBar:CreateTexture(nil, "BACKGROUND")
    auraParts.ownedBackground:SetAllPoints(auraParts.durationBar)
  end
  SetBackground(auraParts.ownedBackground, style.backgroundColor)
  auraParts.ownedBackground:Show()

  if not auraParts.ownedBarBorder then
    auraParts.ownedBarBorder = CreateFrame("Frame", nil, button, "DisableUntrustedLayoutScriptsTemplate")
  end
  auraParts.ownedBarBorder:ClearAllPoints()
  auraParts.ownedBarBorder:SetAllPoints(auraParts.durationBar)
  auraParts.ownedBarBorder:SetFrameLevel(auraParts.durationBar:GetFrameLevel() + 2)
  BarWidget.ApplyBorder(auraParts.ownedBarBorder, style.borderThickness, style.borderColor)

  auraParts.icon:ClearAllPoints()
  if showIcon then
    auraParts.icon:SetSize(iconSize, iconSize)
    if vertical then
      if iconPlacement == "BOTTOM" then
        auraParts.icon:SetPoint("BOTTOM", button, "BOTTOM", 0, 0)
        auraParts.durationBar:SetPoint("BOTTOM", auraParts.icon, "TOP", 0, 0)
      else
        auraParts.icon:SetPoint("TOP", button, "TOP", 0, 0)
        auraParts.durationBar:SetPoint("TOP", auraParts.icon, "BOTTOM", 0, 0)
      end
    elseif iconPlacement == "RIGHT" then
      auraParts.icon:SetPoint("RIGHT", button, "RIGHT", 0, 0)
      auraParts.durationBar:SetPoint("RIGHT", auraParts.icon, "LEFT", 0, 0)
    else
      auraParts.icon:SetPoint("LEFT", button, "LEFT", 0, 0)
      auraParts.durationBar:SetPoint("LEFT", auraParts.icon, "RIGHT", 0, 0)
    end
    IconSkin.MakeIconSquare(auraParts.icon, { crop = 0.08 })
    auraParts.icon:Show()
  else
    auraParts.durationBar:SetPoint("CENTER", button, "CENTER", 0, 0)
    if isTotem then
      auraParts.icon:Hide()
    else
      AuraWidget.DisableIcon(auraParts)
    end
  end

  if not auraParts.ownedIconBorder then
    auraParts.ownedIconBorder = CreateFrame("Frame", nil, button)
  end
  auraParts.ownedIconBorder:ClearAllPoints()
  auraParts.ownedIconBorder:SetAllPoints(auraParts.icon)
  auraParts.ownedIconBorder:SetFrameLevel(button:GetFrameLevel() + 3)
  BarWidget.ApplyBorder(auraParts.ownedIconBorder, showIcon and style.borderThickness or 0, style.borderColor)
  auraParts.ownedIconBorder:SetShown(showIcon)

  local nameCreated = auraParts.ownedName == nil
  if nameCreated then
    auraParts.ownedName = auraParts.durationTextHolder:CreateFontString(nil, "OVERLAY")
    auraParts.ownedName:SetWordWrap(false)
  end
  ApplyFont(auraParts.ownedName, style.nameFont, 12, math_max(4, math.min(12, thickness - 4)))
  if nameCreated and not isTotem then
    button:SetSpellName(auraParts.ownedName)
  end
  auraParts.ownedName:ClearAllPoints()
  auraParts.durationTextHolder:ClearAllPoints()
  auraParts.durationTextHolder:SetAllPoints(auraParts.durationBar)
  auraParts.durationText:ClearAllPoints()
  if vertical then
    auraParts.ownedName:Hide()
    auraParts.durationText:SetPoint("CENTER", auraParts.durationBar, "CENTER", 0, 0)
  else
    auraParts.ownedName:SetPoint("LEFT", auraParts.durationBar, "LEFT", 5, 0)
    auraParts.ownedName:SetPoint("RIGHT", auraParts.durationBar, "RIGHT", -32, 0)
    auraParts.ownedName:SetJustifyH("LEFT")
    auraParts.ownedName:SetShown(style.showName == true)
    auraParts.durationText:SetPoint("RIGHT", auraParts.durationBar, "RIGHT", -8, 0)
  end

  auraParts.applicationHolder:ClearAllPoints()

  if isTotem then
    auraParts.applicationHolder:Hide()
  elseif showIcon and style.counts.buff ~= false then
    auraParts.applicationHolder:SetAllPoints(auraParts.icon)
    AuraWidget.ConfigureApplicationCount(auraParts)

    auraParts.applicationText:ClearAllPoints()
    auraParts.applicationText:SetPoint(
      "BOTTOMRIGHT",
      auraParts.applicationHolder,
      "BOTTOMRIGHT",
      -5,
      5
    )
    auraParts.applicationText:SetJustifyH("RIGHT")
  else
    AuraWidget.DisableApplicationCount(auraParts)
  end

  auraParts.durationTextHolder:SetFrameLevel(auraParts.durationBar:GetFrameLevel() + 3)
  auraParts.applicationHolder:SetFrameLevel(button:GetFrameLevel() + 5)

  if not isTotem then
    auraParts.refreshGlow = Glow.ConfigureRefresh(
      auraParts.refreshGlow,
      button,
      vertical and thickness or length,
      vertical and length or thickness,
      style.refreshGlow.refreshGlowStyle,
      style.refreshGlow.refreshGlowColor,
      style.refreshGlow.refreshGlowDesign
    )
  end
  return auraParts
end

function PCMPresentation.SetBuffTotemDuration(auraParts, duration)
  if auraParts.totemDurationBinding then
    if duration == nil then
      auraParts.totemDurationBinding:Disable()
      BarWidget.StopTimerBar(auraParts.durationBar)
      auraParts.durationText:SetText("")
      return
    end

    auraParts.durationBar:SetTimerDuration(
      duration,
      Enum.StatusBarInterpolation.Immediate,
      Enum.StatusBarTimerDirection.RemainingTime
    )
    auraParts.totemDurationBinding:SetDuration(duration)
    auraParts.totemDurationBinding:Enable()
  elseif duration == nil then
    auraParts.durationCooldown:Clear()
  else
    auraParts.durationCooldown:SetCooldownFromDurationObject(duration, true)
  end
end

function PCMPresentation.SetStaticIcon(parts, texture)
  local source = parts.customTexture or texture
  parts.icon:SetTexture(source)
  if parts.cooldownIcon then
    parts.cooldownIcon:SetTexture(source)
  end
end

function PCMPresentation.SetSpellCooldownDuration(parts, duration, isOnGCD)
  parts.totemDisplayActive = false
  ApplyOwnedCooldownDisplay(parts, isOnGCD == true, false)

  if duration == nil then
    parts.cooldown:Clear()
    return
  end
  parts.cooldown:SetCooldownFromDurationObject(duration, true)
end

function PCMPresentation.SetChargeDuration(parts, duration)
  if duration == nil then
    parts.chargeCooldown:Clear()
    return
  end
  parts.chargeCooldown:SetCooldownFromDurationObject(duration, true)
end

function PCMPresentation.SetDisplayCount(parts, displayCount)
  parts.chargeText:SetText(displayCount)
end

function PCMPresentation.SetUsableState(parts, usable)
  if not issecretvalue(usable) and type(usable) ~= "boolean" then
    parts.unavailable:SetAlpha(0)
  else
    parts.unavailable:SetAlphaFromBoolean(usable, 0, 0.45)
  end
end

function PCMPresentation.SetRangeState(parts, inRange)
  if not issecretvalue(inRange) and type(inRange) ~= "boolean" then
    parts.outOfRange:SetAlpha(0)
    return
  end
  parts.outOfRange:SetAlphaFromBoolean(inRange, 0, 0.35)
end

function PCMPresentation.SetProcState(parts, active, procGlow)
  local glow = parts.procGlow
  if active ~= true then
    if glow then Glow.Hide(glow) end
    return
  end

  if not glow then
    glow = Glow.Attach(parts.frame, OWNED_PROC_GLOW_FRAME_LEVEL_OFFSET)
    parts.procGlow = glow
  end
  Glow.Show(glow, procGlow.style, procGlow.color, procGlow.design)
end

function PCMPresentation.DeactivateOwnedIcon(parts)
  if parts.procGlow then Glow.Hide(parts.procGlow) end
  if parts.totemGlow then Glow.Hide(parts.totemGlow) end
  if parts.ownedStateGlowKey then
    PCMPresentation.ApplyCustomTrackerStateGlow(parts.ownedStateGlowKey, nil)
  end
  parts.totemDisplayActive = false
  parts.appliedCooldownDisplayMode = nil
  parts.cooldown:Clear()
  parts.chargeCooldown:Clear()
  parts.cooldownText:SetText(nil)
  parts.chargeText:SetText(nil)
  parts.keybindText:SetText(nil)
  parts.frame:SetAlpha(1)
  parts.frame:SetMouseMotionEnabled(false)
  parts.icon:SetDesaturation(0)
  if parts.cooldownIcon then
    parts.icon:SetAlpha(1)
    parts.cooldownIcon:SetAlpha(0)
  end
  parts.unavailable:SetAlpha(0)
  parts.outOfRange:SetAlpha(0)
  parts.glow:SetAlpha(0)
end

function PCMPresentation.DeactivateOwnedAuraIcon(parts)
  parts.frame:SetAlpha(1)
  parts.frame:SetMouseMotionEnabled(false)
  parts.icon:SetDesaturation(0)
end

function PCMPresentation.SetTotemDuration(parts, duration)
  parts.totemDisplayActive = duration ~= nil
  ApplyOwnedCooldownDisplay(parts, false, parts.totemDisplayActive)
  if duration == nil then
    parts.cooldown:Clear()
    return
  end
  parts.cooldown:SetCooldownFromDurationObject(duration, true)
end

function PCMPresentation.SetOwnedIconSaturation(parts, duration, isAura, cooldownActive)
  local cooldownIcon = parts.cooldownIcon
  if cooldownIcon then
    local active = cooldownActive
    if active == nil and not isAura and duration and parts.readyDesaturation ~= parts.cooldownDesaturation then
      active = duration:IsActive()
    end
    if issecretvalue(active) then
      -- With no public cooldown state, select between textures using the duration's secret boolean.
      parts.icon:SetDesaturation(parts.readyDesaturation)
      cooldownIcon:SetDesaturation(parts.cooldownDesaturation)
      parts.icon:SetAlphaFromBoolean(active, 0, 1)
      cooldownIcon:SetAlphaFromBoolean(active, 1, 0)
    else
      local desaturation = parts.readyDesaturation
      if isAura then
        desaturation = parts.auraDesaturation
      elseif active then
        desaturation = parts.cooldownDesaturation
      end
      parts.icon:SetDesaturation(desaturation)
      parts.icon:SetAlpha(1)
      cooldownIcon:SetAlpha(0)
    end
  elseif isAura == true then
    parts.icon:SetDesaturation(parts.auraDesaturation)
  elseif duration == nil then
    parts.icon:SetDesaturation(parts.readyDesaturation)
  else
    -- Forward restricted cooldown state through Blizzard's supported color evaluation.
    parts.icon:SetDesaturation(C_CurveUtil.EvaluateColorValueFromBoolean(
      duration:IsActive(), parts.cooldownDesaturation, parts.readyDesaturation
    ))
  end
end

function PCMPresentation.SetItemCooldown(parts, startTime, duration)
  parts.totemDisplayActive = false
  ApplyOwnedCooldownDisplay(parts, false, false)
  if startTime == 0 then
    PCMPresentation.SetOwnedIconSaturation(parts, nil, false)
    parts.cooldown:Clear()
    return
  end
  parts.itemDuration:SetTimeFromStart(startTime, duration)
  parts.cooldown:SetCooldownFromDurationObject(parts.itemDuration, true)
  PCMPresentation.SetOwnedIconSaturation(parts, parts.itemDuration, false)
end

function PCMPresentation.SetKeybindText(parts, text)
  parts.keybindText:SetText(text)
end

local CustomBarBuffGlowTracks = {}
local CustomBarBuffGlowTrackPool = {}
local CustomBarBuffGlowFadedTrackPool = {}
local CustomBarBuffGlowPending = {}
local CustomBarBuffGlowEventFrame = CreateFrame("Frame")
local CustomTrackerStateGlows = {}

local function ReleaseCustomTrackerStateGlow(trackKey)
  local glow = CustomTrackerStateGlows[trackKey]
  if glow then
    Glow.Hide(glow)
    CustomTrackerStateGlows[trackKey] = nil
  end
end

function PCMPresentation.ApplyCustomTrackerStateGlow(trackKey, targetFrame, style, color, design)
  local current = CustomTrackerStateGlows[trackKey]
  if not targetFrame or style == nil or style == "NONE" then
    if current then ReleaseCustomTrackerStateGlow(trackKey) end
    return
  end

  local glow = targetFrame.__puiStateGlow
  if not glow then
    glow = Glow.Attach(targetFrame, 8)
    targetFrame.__puiStateGlow = glow
  end
  if current and current ~= glow then
    ReleaseCustomTrackerStateGlow(trackKey)
  end
  CustomTrackerStateGlows[trackKey] = glow
  Glow.Show(glow, style, color, design)
end

local function SetTotemGlow(parts, appearance)
  local glow = parts.totemGlow
  local style = appearance and appearance.auraGlowStyle or "NONE"
  if style == "NONE" then
    if glow then Glow.Hide(glow) end
    return
  end

  if not glow then
    glow = Glow.Attach(parts.frame, 8)
    parts.totemGlow = glow
  end
  Glow.Show(glow, style, appearance.auraGlowColor, appearance.auraGlowDesign)
end

function PCMPresentation.ApplyOwnedStateAppearance(parts, cooldownID, appearance, stateName, atMaxCharges)
  appearance = appearance or EMPTY
  local alpha = 1
  local glowStyle
  local glowColor
  local glowDesign

  if stateName == "AURA" then
    alpha = appearance.auraAlpha or 1
  elseif stateName == "COOLDOWN" then
    alpha = appearance.cooldownAlpha or 1
    glowStyle = appearance.cooldownGlowStyle
    glowColor = appearance.cooldownGlowColor
    glowDesign = appearance.cooldownGlowDesign
  elseif stateName == "READY" then
    alpha = appearance.readyAlpha or 1
    if atMaxCharges == true and appearance.maxChargeGlowStyle ~= nil then
      glowStyle = appearance.maxChargeGlowStyle
      glowColor = appearance.maxChargeGlowColor
    else
      glowStyle = appearance.readyGlowStyle
      glowColor = appearance.readyGlowColor
      glowDesign = appearance.readyGlowDesign
    end
  else
    return
  end

  parts.frame:SetAlpha(alpha)
  parts.frame:SetMouseMotionEnabled(parts.tooltipsEnabled == true and alpha > 0)

  SetTotemGlow(parts, stateName == "AURA" and appearance or nil)
  parts.ownedStateGlowKey = parts.ownedStateGlowKey or ("pcm-owned:" .. tostring(cooldownID))
  PCMPresentation.ApplyCustomTrackerStateGlow(
    parts.ownedStateGlowKey,
    parts.frame,
    glowStyle,
    glowColor,
    glowDesign
  )
end

local function CustomBarBuffGlowRestyleLocked()
  return C_Secrets.ShouldAurasBeSecret() == true
end

local function IsCustomBarAuraGlowEnabled(cfg)
  if cfg.presentation ~= "BAR" then
    return false
  end

  if cfg.kind == "duration" or cfg.kind == "stack" then
    return cfg.buffGlowEnabled == true
  end

  return cfg.activeAuraEnabled == true and cfg.activeGlowStyle ~= "NONE"
end

-- Duration and stack bars show this glow on the aura they track, see CustomBuffBars.
local function IsCustomBarRefreshGlowEnabled(cfg)
  return cfg.presentation == "BAR"
    and cfg.refreshGlowStyle ~= nil
    and cfg.kind ~= "duration"
    and cfg.kind ~= "stack"
    and cfg.activeAuraEnabled == true
end

local function ResolveCustomBarAuraGlow(track)
  local cfg = track.config
  if not IsCustomBarAuraGlowEnabled(cfg) then
    return "NONE", { 1, 0.55, 0.1, 1 }
  end

  local auraTracker = cfg.kind == "duration" or cfg.kind == "stack"
  local style = cfg.activeGlowStyle
  if auraTracker and style == "NONE" then
    style = "PIXEL"
  end

  return style, CopyColor(auraTracker and cfg.buffGlowColor or cfg.activeGlowColor)
end

-- Bars that stay partly visible out of combat show their aura parts inside a frame of their own. The
-- aura buttons cannot be faded while auras are restricted, but that frame can.
function PCMPresentation.FadesOutOfCombat(cfg)
  return cfg.hideOutOfCombat == true and cfg.outOfCombatAlpha > 0 and cfg.outOfCombatAlpha < 100
end

local function ApplyCustomBarBuffGlowContextAlpha(track)
  if track.hasCandidates then
    AuraSlotDriver:SetSlotActive(track.auraSlot, track.contextAlpha > 0)
  end
  if track.fader then
    track.fader:SetAlpha(track.contextAlpha)
  end
end

local function ConfigureCustomBarBuffGlowButton(track, initializing)
  if initializing ~= true and CustomBarBuffGlowRestyleLocked() then
    track.stylePending = true
    return false
  end

  track.stylePending = nil

  local button = track.button
  local anchorFrame = track.anchorFrame
  if not button then
    return false
  end

  button:ClearAllPoints()
  button:SetAllPoints(anchorFrame)
  button:SetFrameStrata(anchorFrame:GetFrameStrata())
  button:SetFrameLevel(anchorFrame:GetFrameLevel() + 6)
  button:EnableMouse(false)

  local glowStyle, glowColor = ResolveCustomBarAuraGlow(track)
  local width = math_max(1, anchorFrame:GetWidth())
  local height = math_max(1, anchorFrame:GetHeight())

  if initializing == true then
    track.auraGlow = Glow.Create(
      button,
      width,
      height,
      glowStyle,
      glowColor,
      track.config.buffGlowDesign,
      track.config.buffGlowThickness
    )
  else
    Glow.Configure(
      track.auraGlow,
      width,
      height,
      glowStyle,
      glowColor,
      track.config.buffGlowDesign,
      track.config.buffGlowThickness
    )
  end

  track.refreshGlow = Glow.ConfigureRefresh(
    track.refreshGlow,
    button,
    width,
    height,
    IsCustomBarRefreshGlowEnabled(track.config) and track.config.refreshGlowStyle or "NONE",
    track.config.refreshGlowColor,
    track.config.refreshGlowDesign
  )

  return true
end

local function ResolveCustomBarBuffGlowSpellIDs(track)
  local spellID = track.spellID
  if track.config.buffGlowSource == "CUSTOM" then
    return {
      [spellID] = true,
    }
  end

  local _, spellIDs = ns.Modules.CooldownManager:ResolveCustomBarAuraEntry(spellID)
  return spellIDs
end

function PCMPresentation.SpellSetsMatch(left, right)
  if left == right then
    return true
  end
  for spellID in pairs(left) do
    if right[spellID] ~= true then
      return false
    end
  end
  for spellID in pairs(right) do
    if left[spellID] ~= true then
      return false
    end
  end
  return true
end

local function ApplyCustomBarBuffGlowTrack(track)
  track.hasCandidates = false
  if not track.enabled or not track.spellID then
    track.stylePending = nil
    if track.auraSlot then
      AuraSlotDriver:SetSlotActive(track.auraSlot, false)
    end
    return
  end

  local spellIDs = ResolveCustomBarBuffGlowSpellIDs(track)
  if not spellIDs or next(spellIDs) == nil then
    if track.auraSlot then
      AuraSlotDriver:SetSlotActive(track.auraSlot, false)
    end
    return
  end

  track.hasCandidates = true
  if not track.auraSlot then
    track.auraSlot = AuraSlotDriver:CreateSlot("player", "HELPFUL|PLAYER", {
      candidateFilters = {
        includeSpellIDs = spellIDs,
      },
      templateNames = { "PUI_AuraApplicationDurationTemplate" },
      initializeFrame = function(button)
        track.button = button
        ConfigureCustomBarBuffGlowButton(track, true)
      end,
    }, track.fader)
    track.candidateSpellIDs = spellIDs
  else
    if track.auraSlot.active ~= true
      or not PCMPresentation.SpellSetsMatch(track.candidateSpellIDs, spellIDs)
    then
      AuraSlotDriver:SetSlotCandidates(track.auraSlot, {
        includeSpellIDs = spellIDs,
      })
      track.candidateSpellIDs = spellIDs
    end
    ConfigureCustomBarBuffGlowButton(track, false)
  end

  ApplyCustomBarBuffGlowContextAlpha(track)
end

local function StopCustomBarBuffGlowPendingEvents()
  if next(CustomBarBuffGlowPending) then
    return
  end

  CustomBarBuffGlowEventFrame:UnregisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
end

local function QueueCustomBarBuffGlow(trackKey)
  CustomBarBuffGlowPending[trackKey] = true
  CustomBarBuffGlowEventFrame:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
end

local function FlushCustomBarBuffGlows()
  if CustomBarBuffGlowRestyleLocked() then
    return
  end

  for trackKey in pairs(CustomBarBuffGlowPending) do
    local track = CustomBarBuffGlowTracks[trackKey]
    if track and track.stylePending then
      ConfigureCustomBarBuffGlowButton(track, false)
    end
    CustomBarBuffGlowPending[trackKey] = nil
  end

  StopCustomBarBuffGlowPendingEvents()
end

CustomBarBuffGlowEventFrame:SetScript("OnEvent", FlushCustomBarBuffGlows)

function PCMPresentation.ConfigureCustomBarBuffGlow(trackKey, targetFrame, cfg)
  local track = CustomBarBuffGlowTracks[trackKey]
  local faded = PCMPresentation.FadesOutOfCombat(cfg)
  local contextAlpha = track and track.contextAlpha
  if track and (track.fader ~= nil) ~= faded then
    PCMPresentation.ReleaseCustomBarBuffGlow(trackKey)
    track = nil
  end
  if not track then
    if faded then
      track = table.remove(CustomBarBuffGlowFadedTrackPool) or { fader = CreateFrame("Frame", nil, UIParent) }
    else
      track = table.remove(CustomBarBuffGlowTrackPool) or {}
    end
    CustomBarBuffGlowTracks[trackKey] = track
  end

  track.anchorFrame = targetFrame
  track.config = cfg
  track.contextAlpha = contextAlpha or 1
  track.enabled = IsCustomBarAuraGlowEnabled(cfg) or IsCustomBarRefreshGlowEnabled(cfg)
  track.spellID = track.enabled and (cfg.buffGlowSpellID or cfg.trackedSpellID) or nil

  ApplyCustomBarBuffGlowTrack(track)

  if track.stylePending then
    QueueCustomBarBuffGlow(trackKey)
  else
    CustomBarBuffGlowPending[trackKey] = nil
    StopCustomBarBuffGlowPendingEvents()
  end
end

function PCMPresentation.SetCustomBarBuffGlowContextAlpha(trackKey, alpha)
  local track = CustomBarBuffGlowTracks[trackKey]
  if not track then
    return
  end

  track.contextAlpha = alpha
  ApplyCustomBarBuffGlowContextAlpha(track)
end

function PCMPresentation.RefreshCustomBarBuffGlowStyle(trackKey, cfg)
  local track = CustomBarBuffGlowTracks[trackKey]
  if not track then
    return
  end

  track.config = cfg
  track.enabled = IsCustomBarAuraGlowEnabled(cfg) or IsCustomBarRefreshGlowEnabled(cfg)
  if not track.enabled then
    ApplyCustomBarBuffGlowTrack(track)
    CustomBarBuffGlowPending[trackKey] = nil
    StopCustomBarBuffGlowPendingEvents()
    return
  end

  if not ConfigureCustomBarBuffGlowButton(track, false) then
    QueueCustomBarBuffGlow(trackKey)
    return
  end

  CustomBarBuffGlowPending[trackKey] = nil
  StopCustomBarBuffGlowPendingEvents()
end

function PCMPresentation.DisableCustomBarBuffGlow(trackKey)
  local track = CustomBarBuffGlowTracks[trackKey]
  if not track then
    return
  end

  track.enabled = false
  track.stylePending = nil
  CustomBarBuffGlowPending[trackKey] = nil
  ApplyCustomBarBuffGlowTrack(track)
  StopCustomBarBuffGlowPendingEvents()
end

function PCMPresentation.ReleaseCustomBarBuffGlow(trackKey)
  local track = CustomBarBuffGlowTracks[trackKey]
  if not track then
    return
  end

  track.enabled = false
  track.stylePending = nil
  CustomBarBuffGlowPending[trackKey] = nil
  ApplyCustomBarBuffGlowTrack(track)

  track.anchorFrame = nil
  track.config = nil
  track.spellID = nil
  track.candidateSpellIDs = nil
  track.contextAlpha = nil
  CustomBarBuffGlowTracks[trackKey] = nil
  local pool = track.fader and CustomBarBuffGlowFadedTrackPool or CustomBarBuffGlowTrackPool
  pool[#pool + 1] = track
  StopCustomBarBuffGlowPendingEvents()
end

function PCMPresentation.LayoutStackSegments(parts, state)
  local cfg = state.config
  local count = state.maxStacks
  local segments = EnsureStackSegments(parts, count)
  local vertical = cfg.orientation == "vertical"
  local gap = state.gap
  local width = math_max(1, parts.status:GetWidth())
  local height = math_max(1, parts.status:GetHeight())
  local totalSize = vertical and height or width
  local usableSize = math_max(count, totalSize - gap * (count - 1))
  local span = usableSize / count
  local texture = BarWidget.ResolveStatusBarTexture(cfg.stackTexture)
  local color = state.color

  for index = 1, count do
    local segment = segments[index]
    local offset = (index - 1) * (span + gap)
    segment:ClearAllPoints()

    if vertical then
      segment:SetPoint("BOTTOMLEFT", parts.status, "BOTTOMLEFT", 0, offset)
      segment:SetPoint("BOTTOMRIGHT", parts.status, "BOTTOMRIGHT", 0, offset)
      segment:SetHeight(math_max(1, span))
    else
      segment:SetPoint("TOPLEFT", parts.status, "TOPLEFT", offset, 0)
      segment:SetPoint("BOTTOMLEFT", parts.status, "BOTTOMLEFT", offset, 0)
      segment:SetWidth(math_max(1, span))
    end

    segment:SetStatusBarTexture(texture)
    segment:SetStatusBarColor(color[1], color[2], color[3], color[4])
    segment:SetMinMaxValues(0, 1)
    segment:SetValue(0)
    segment:Show()
  end

  parts.status:SetMinMaxValues(0, 1)
  parts.status:SetValue(0)
  parts.maxStacks = count
  parts.stackReverse = vertical and cfg.fillDirection == "DOWN"
    or not vertical and cfg.fillDirection == "LEFT"

  return segments
end

Presentation.Register("PCMBar", PCMBarAdapter)
Presentation.Register("PCMIcon", PCMIconAdapter)

local P = select(1, ns.Pleebug:DropIn(PCMPresentation, { name = "PCM.Presentation" }))
PCMPresentation.CreateOwnedIcon = P:Def("PCMPresentation.CreateOwnedIcon", PCMPresentation.CreateOwnedIcon)
PCMPresentation.CreateOwnedAuraIcon = P:Def("PCMPresentation.CreateOwnedAuraIcon", PCMPresentation.CreateOwnedAuraIcon)
PCMPresentation.ApplyOwnedIconStyle = P:Def("PCMPresentation.ApplyOwnedIconStyle", PCMPresentation.ApplyOwnedIconStyle)
PCMPresentation.ApplyOwnedAuraIconStyle = P:Def("PCMPresentation.ApplyOwnedAuraIconStyle", PCMPresentation.ApplyOwnedAuraIconStyle)
PCMPresentation.ApplyOwnedIconVisibility = P:Def("PCMPresentation.ApplyOwnedIconVisibility", PCMPresentation.ApplyOwnedIconVisibility)
PCMPresentation.ConfigureOwnedAuraLayer = P:Def("PCMPresentation.ConfigureOwnedAuraLayer", PCMPresentation.ConfigureOwnedAuraLayer)
PCMPresentation.CreateOwnedAuraBar = P:Def("PCMPresentation.CreateOwnedAuraBar", PCMPresentation.CreateOwnedAuraBar)
PCMPresentation.ConfigureOwnedAuraBar = P:Def("PCMPresentation.ConfigureOwnedAuraBar", PCMPresentation.ConfigureOwnedAuraBar)
PCMPresentation.SetBuffTotemDuration = P:Def("PCMPresentation.SetBuffTotemDuration", PCMPresentation.SetBuffTotemDuration)
P:SecDef("PCMPresentation.SetStaticIcon", PCMPresentation, "SetStaticIcon")
P:SecDef("PCMPresentation.SetSpellCooldownDuration", PCMPresentation, "SetSpellCooldownDuration")
P:SecDef("PCMPresentation.SetChargeDuration", PCMPresentation, "SetChargeDuration")
P:SecDef("PCMPresentation.SetDisplayCount", PCMPresentation, "SetDisplayCount")
P:SecDef("PCMPresentation.SetUsableState", PCMPresentation, "SetUsableState")
P:SecDef("PCMPresentation.SetRangeState", PCMPresentation, "SetRangeState")
P:SecDef("PCMPresentation.SetProcState", PCMPresentation, "SetProcState")
P:SecDef("PCMPresentation.DeactivateOwnedIcon", PCMPresentation, "DeactivateOwnedIcon")
P:SecDef("PCMPresentation.DeactivateOwnedAuraIcon", PCMPresentation, "DeactivateOwnedAuraIcon")
P:SecDef("PCMPresentation.SetTotemDuration", PCMPresentation, "SetTotemDuration")
P:SecDef("PCMPresentation.SetOwnedIconSaturation", PCMPresentation, "SetOwnedIconSaturation")
P:SecDef("PCMPresentation.SetItemCooldown", PCMPresentation, "SetItemCooldown")
P:SecDef("PCMPresentation.SetKeybindText", PCMPresentation, "SetKeybindText")
P:SecDef("PCMPresentation.ApplyOwnedStateAppearance", PCMPresentation, "ApplyOwnedStateAppearance")
PCMPresentation.LayoutStackSegments = P:Def("PCMPresentation.LayoutStackSegments", PCMPresentation.LayoutStackSegments)
PCMPresentation.ApplyChargeCount = P:Def("PCMPresentation.ApplyChargeCount", PCMPresentation.ApplyChargeCount)
PCMPresentation.AnchorChargeTimerText = P:Def("PCMPresentation.AnchorChargeTimerText", PCMPresentation.AnchorChargeTimerText)
PCMPresentation.ConfigureCustomBarBuffGlow = P:Def("PCMPresentation.ConfigureCustomBarBuffGlow", PCMPresentation.ConfigureCustomBarBuffGlow)
PCMPresentation.RefreshCustomBarBuffGlowStyle = P:Def("PCMPresentation.RefreshCustomBarBuffGlowStyle", PCMPresentation.RefreshCustomBarBuffGlowStyle)
PCMPresentation.DisableCustomBarBuffGlow = P:Def("PCMPresentation.DisableCustomBarBuffGlow", PCMPresentation.DisableCustomBarBuffGlow)
PCMPresentation.ReleaseCustomBarBuffGlow = P:Def("PCMPresentation.ReleaseCustomBarBuffGlow", PCMPresentation.ReleaseCustomBarBuffGlow)
P:SecDef("PCMPresentation.ApplyCustomTrackerStateGlow", PCMPresentation, "ApplyCustomTrackerStateGlow")
PCMPresentation.ReleaseCustomTrackerStateGlow = P:Def("PCMPresentation.ReleaseCustomTrackerStateGlow", ReleaseCustomTrackerStateGlow)
PCMPresentation.SetCustomBarBuffGlowContextAlpha = P:Def("PCMPresentation.SetCustomBarBuffGlowContextAlpha", PCMPresentation.SetCustomBarBuffGlowContextAlpha)
