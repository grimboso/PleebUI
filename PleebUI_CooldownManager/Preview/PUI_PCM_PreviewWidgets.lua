local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local Shared = {}
ns.PCMPreviewShared = Shared

local PCMPreview = {}
ns.PCMPreview = PCMPreview

local _G = _G
local CreateFrame = _G.CreateFrame
local C_Spell = _G.C_Spell
local issecretvalue = _G.issecretvalue
local setmetatable = _G.setmetatable
local ipairs = _G.ipairs
local select = _G.select
local math_max = _G.math.max
local math_min = _G.math.min

local Addon = ns.Addon
local Theme = ns.Theme
local PreviewBox = ns.PreviewBox
local Presentation = ns.Presentation
local Glow = ns.Glow
local IconSkin = ns.IconSkin
local IconSettings = ns.PCMIconSettings
local GroupManager = ns.PCMGroupManager
local Round = ns.Pixel.Round
local PCMPreviewBoxes = setmetatable({}, { __mode = "k" })

local P = select(1, ns.Pleebug:DropIn(PCMPreview, {
  name = "PCM",
  bucket = "Preview",
}))

local WHITE_TEXTURE = "Interface\\Buttons\\WHITE8x8"

local VIEWERS = {
  {
    key = "EssentialCooldownViewer",
    tab = "essential",
    title = "Essential",
    accent = { 0.95, 0.68, 0.20, 1 },
  },
  {
    key = "UtilityCooldownViewer",
    tab = "utility",
    title = "Utility",
    accent = { 0.28, 0.67, 0.95, 1 },
  },
}

local PREVIEW_PANEL_BY_TAB = {
  overview = "essential",
  essential = "essential",
  utility = "utility",
  consumables = "consumables",
  ["buff-icons"] = "buffs",
  ["buff-bars"] = "buffBars",
  customTrackers = "custom",
}

local function PCMPreview_GetEntryPath(entry, fallbackGroupID)
  local record = entry and ns.PCMGroupManager:GetActiveRecord(entry.catalogKey) or nil
  return {
    "CooldownManager",
    "groups",
    record and record.__puiPCMGroupID or fallbackGroupID,
    "entries",
    entry.catalogKey,
  }
end

local Clamp = ns.Util.Clamp

local UnpackColor = ns.Util.UnpackColor

local function PCMPreview_ConfigureGlow(owner, frame, width, height, style, color, design, thickness)
  if style == "NONE" then
    if owner.__puiPCMPreviewGlow then
      owner.__puiPCMPreviewGlow.root:Hide()
    end
    return
  end

  color = ns.Util.CopyColor(color, { 1, 0.55, 0.1, 1 })
  if not owner.__puiPCMPreviewGlow then
    owner.__puiPCMPreviewGlow = Glow.Create(
      frame,
      width,
      height,
      style,
      color,
      design,
      thickness
    )
  else
    Glow.Configure(
      owner.__puiPCMPreviewGlow,
      width,
      height,
      style,
      color,
      design,
      thickness
    )
  end
  owner.__puiPCMPreviewGlow.root:Show()
end

local function PCMPreview_HideGlow(owner)
  if owner.__puiPCMPreviewGlow then
    owner.__puiPCMPreviewGlow.root:Hide()
  end
  if owner.__puiPCMPreviewRefresh then
    PCMPreview_HideGlow(owner.__puiPCMPreviewRefresh)
  end
  if owner.__puiPCMPreviewCue then
    PCMPreview_HideGlow(owner.__puiPCMPreviewCue)
  end
end

-- The refresh window is the end of an active aura, so this shows on top of the active glow.
local function PCMPreview_ConfigureRefreshGlow(owner, frame, style, color, design)
  owner.__puiPCMPreviewRefresh = owner.__puiPCMPreviewRefresh or {}
  PCMPreview_ConfigureGlow(
    owner.__puiPCMPreviewRefresh,
    frame,
    math_max(1, frame:GetWidth()),
    math_max(1, frame:GetHeight()),
    style,
    color or Glow.REFRESH_COLOR,
    design
  )
end

-- The buff comes and goes on its own, so this shows for part of the time in every state.
local function PCMPreview_ConfigureCueGlow(owner, frame, entry, viewerKey)
  local spellID, source = IconSettings:GetCueGlow(entry, viewerKey)
  owner.__puiPCMPreviewCueEnabled = spellID ~= nil
  if not spellID then
    if owner.__puiPCMPreviewCue then
      PCMPreview_HideGlow(owner.__puiPCMPreviewCue)
    end
    return
  end

  owner.__puiPCMPreviewCue = owner.__puiPCMPreviewCue or {}
  PCMPreview_ConfigureGlow(
    owner.__puiPCMPreviewCue,
    frame,
    math_max(1, frame:GetWidth()),
    math_max(1, frame:GetHeight()),
    source.cueGlowStyle or "PROC",
    source.cueGlowColor or Glow.PROC_COLOR,
    source.cueGlowDesign
  )
end

local function PCMPreview_UpdateCueGlow(owner, phase)
  if owner.__puiPCMPreviewCueEnabled then
    local elapsed = (phase + owner.__puiPCMPreviewPhaseOffset + 4) % 8
    owner.__puiPCMPreviewCue.__puiPCMPreviewGlow.root:SetShown(elapsed < 3)
  end
end

local function PCMPreview_GetDisplayScale(panel)
  return panel.__puiPCMPreviewZoom / Theme.GetOptionsUIScale()
end

local function PCMPreview_GetSafeSpellTexture(spellID)
  local texture = C_Spell.GetSpellTexture(spellID)
  if not issecretvalue(texture) then
    return texture
  end
end

local function PCMPreview_ApplyFont(fontString, config, role, fallbackSize, zoom)
  local size = Clamp((config.size or fallbackSize) * zoom, 4, 96)
  local flags = Theme.GetOutlineFlags(config, "flags")

  if config.font then
    Theme.SetRuntimeFont(fontString, ns.OptionsUtil.FetchFontPath(config.font), size, flags)
  else
    Theme.ApplyFont(fontString, role, size, flags)
  end
  fontString:SetTextColor(UnpackColor(config.color))
end

local function PCMPreview_ApplyTextAnchor(fontString, frame, role, config, displayScale)
  local point, x, y = IconSkin.ResolveTextAnchor(
    role,
    config.point,
    config.offsetX,
    config.offsetY
  )

  fontString:ClearAllPoints()
  fontString:SetPoint(
    point,
    frame,
    point,
    Round(x * displayScale),
    Round(y * displayScale)
  )
end

local function PCMPreview_ApplyBackdrop(frame, background, border, thickness)
  Theme.SetSquareBackdrop(frame, {
    bg = background,
    border = border,
  }, Clamp(thickness, 1, 6))
end

local function PCMPreview_GetGroupEntries(viewerKey, groupID)
  local group = GroupManager:GetActiveGroup(groupID)
  local data = group and group.data or GroupManager:GetGroups().byID[groupID]
  local custom = data and not data.isDefault
  if not group then
    return custom and {} or IconSettings:GetViewerEntries(viewerKey), nil, custom and data
  end

  local entries = {}
  for _, record in ipairs(group.records) do
    if custom or record.viewerKey == viewerKey then
      entries[#entries + 1] = record.entry
    end
  end
  return entries, group, custom and data
end

local function PCMPreview_ApplyOrderSlot(frame, slot)
  frame:ClearAllPoints()
  frame:SetPoint(unpack(slot.anchor))
  frame:SetSize(slot.width, slot.height)
end

local function PCMPreview_CancelOrderDrag(box)
  local drag = box.__puiPCMOrderDrag
  if not drag then
    return
  end
  box.__puiPCMOrderDrag = nil
  for index, frame in ipairs(drag.frames) do
    PCMPreview_ApplyOrderSlot(frame, drag.slots[index])
  end
  drag.frame:SetFrameLevel(drag.level)
end

local function PCMPreview_HasCurrentOrder(order)
  local previous = order.group
  local group = GroupManager:GetActiveGroup(previous.id)
  if not group or group.data ~= previous.data or group.data.arrangeWithPleebUI ~= true then
    return false
  end
  if group == previous then
    return true
  end

  -- A layout pass can rebuild the group without changing the entries on screen.
  local index = 0
  for _, record in ipairs(group.records) do
    if record.viewerKey == group.data.defaultViewerKey then
      index = index + 1
      local entry = order.entries[index]
      if not entry or record.entry.catalogKey ~= entry.catalogKey then
        return false
      end
    end
  end
  if index ~= #order.entries then
    return false
  end

  order.group = group
  return true
end

local function PCMPreview_UpdateOrderDrag(box)
  local drag = box.__puiPCMOrderDrag
  if not drag then
    return
  end
  if GroupManager:IsStructureLocked() or not PCMPreview_HasCurrentOrder(drag.order) then
    PCMPreview_CancelOrderDrag(box)
    return
  end

  local cursorX, cursorY = GetCursorPosition()
  local scale = drag.content:GetEffectiveScale()
  local x, y = cursorX / scale, cursorY / scale
  local left, bottom = drag.content:GetLeft(), drag.content:GetBottom()
  local width, height = drag.content:GetSize()
  if not left or not bottom or width <= 0 or height <= 0 then
    PCMPreview_CancelOrderDrag(box)
    return
  end
  drag.inside = x >= left and x <= left + width and y >= bottom and y <= bottom + height

  local closest, distance = drag.from, math.huge
  for index, slot in ipairs(drag.slots) do
    local dx, dy = x - slot.x, y - slot.y
    local candidateDistance = dx * dx + dy * dy
    if candidateDistance < distance then
      closest, distance = index, candidateDistance
    end
  end

  if closest ~= drag.to then
    local slotIndex = 1
    for index, frame in ipairs(drag.frames) do
      if index ~= drag.from then
        if slotIndex == closest then
          slotIndex = slotIndex + 1
        end
        PCMPreview_ApplyOrderSlot(frame, drag.slots[slotIndex])
        slotIndex = slotIndex + 1
      end
    end
    drag.to = closest
  end

  local insetX = math_min(drag.slots[drag.from].width / 2, width / 2)
  local insetY = math_min(drag.slots[drag.from].height / 2, height / 2)
  drag.frame:ClearAllPoints()
  drag.frame:SetPoint(
    "CENTER", drag.content, "BOTTOMLEFT",
    Clamp(x - left, insetX, width - insetX),
    Clamp(y - bottom, insetY, height - insetY)
  )
end

local function PCMPreview_StartOrderDrag(box, order)
  if GroupManager:IsStructureLocked() or box.__puiPCMOrderDrag or not PCMPreview_HasCurrentOrder(order) then
    return
  end

  local frames, slots = {}, {}
  for index = 1, #order.entries do
    local frame = order.items[index].frame
    local x, y = frame:GetCenter()
    if not x or not y then
      return
    end
    frames[index] = frame
    slots[index] = {
      x = x, y = y,
      anchor = { frame:GetPoint() },
      width = frame:GetWidth(),
      height = frame:GetHeight(),
    }
  end

  local frame = frames[order.index]
  box.__puiPCMOrderDrag = {
    order = order,
    content = frame:GetParent(),
    from = order.index, to = order.index,
    frames = frames, slots = slots,
    frame = frame, level = frame:GetFrameLevel(),
  }
  frame:SetFrameLevel(frame:GetFrameLevel() + 50)
  PCMPreview_UpdateOrderDrag(box)
end

local function PCMPreview_FinishOrderDrag(box)
  PCMPreview_UpdateOrderDrag(box)
  local drag = box.__puiPCMOrderDrag
  if not drag then
    return
  end

  PCMPreview_CancelOrderDrag(box)
  if drag.inside and drag.from ~= drag.to then
    local order = drag.order
    GroupManager:MoveRecord(order.entries[drag.from].catalogKey, order.group.id, drag.to)
  end
end

local function PCMPreview_Navigate(box, path, sectionKey, optionKey)
  PreviewBox.NavigateToOption(
    box.__puiPCMPreviewAddon or Addon,
    path,
    sectionKey,
    optionKey
  )
end

local function PCMPreview_SetInteraction(
  interaction,
  title,
  description,
  path,
  sectionKey,
  optionKey,
  beforeNavigate,
  orderGroup,
  orderItems,
  orderIndex,
  orderEntries
)
  local box = interaction.__puiPCMPreviewBox
  local draggable = orderGroup and orderGroup.data.arrangeWithPleebUI == true
    and box.__puiPCMPreviewGroupID == orderGroup.id and #orderEntries > 1
  local order = draggable and {
    group = orderGroup, items = orderItems, index = orderIndex, entries = orderEntries,
  }
  interaction:SetPreviewInteractionOptions({
    title = title,
    description = draggable and "Drag to rearrange. Click to open settings." or description,
    draggable = draggable == true,
    onDragStart = order and function() PCMPreview_StartOrderDrag(box, order) end,
    onClick = function()
      if beforeNavigate then
        beforeNavigate()
      end
      PCMPreview_Navigate(
        interaction.__puiPCMPreviewBox,
        path,
        sectionKey,
        optionKey
      )
    end,
  })
end

local function PCMPreview_CreateInteraction(box, parent, anchor, frameLevel)
  local interaction = PreviewBox.CreateInteraction(parent, anchor, {
    frameLevel = frameLevel,
  })

  interaction.__puiPCMPreviewBox = box
  return interaction
end

local function PCMPreview_CreatePanel(box, canvas, key, title)
  local colors = Theme.GetColors()
  local panel = CreateFrame("Frame", nil, canvas)
  local titleText = panel:CreateFontString(nil, "OVERLAY")
  local content = CreateFrame("Frame", nil, panel)

  panel:SetFrameLevel(canvas:GetFrameLevel() + 5)
  PCMPreview_ApplyBackdrop(
    panel,
    { colors.background[1], colors.background[2], colors.background[3], 0.96 },
    colors.border,
    Theme.GetEdgeSize()
  )

  local zoomControl = PreviewBox.CreateZoomControl(panel, {
    width = 220,
    height = 14,
    sliderWidth = 128,
    sliderHeight = 14,
    gap = 8,
    fontSize = 9,
    frameLevel = panel:GetFrameLevel() + 40,
    onValueChanged = function(_, zoom)
      panel.__puiPCMPreviewZoom = zoom
      box.__puiPCMPreviewState.pcmZooms[key] = zoom
      PCMPreview.RefreshBox(box)
    end,
  })
  zoomControl:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -10, -6)

  titleText:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -6)
  titleText:SetPoint("TOPRIGHT", zoomControl, "TOPLEFT", -6, 0)
  titleText:SetJustifyH("LEFT")
  Theme.ApplyFont(titleText, "header", 10, "OUTLINE")
  titleText:SetText(title)

  content:SetPoint("TOPLEFT", panel, "TOPLEFT", 7, -22)
  content:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -7, 7)
  content:SetFrameLevel(panel:GetFrameLevel() + 2)
  content:SetClipsChildren(true)

  panel.__puiPCMPreviewZoom = 1
  panel.__puiPCMPreviewZoomControl = zoomControl
  panel.__puiPCMPreviewContent = content
  panel.__puiPCMPreviewTitle = titleText

  return panel
end

local function PCMPreview_CreateIcon(box, parent)
  local icon = Presentation.Create("PCMIcon", parent)
  local frame = icon.frame

  frame:SetFrameLevel(parent:GetFrameLevel() + 4)

  Presentation.Apply("PCMIcon", icon, {
    size = 36,
    inset = 2,
    backgroundColor = { 0.03, 0.03, 0.04, 1 },
    borderColor = { 0.10, 0.10, 0.12, 1 },
    borderSize = 2,
    cooldownFont = { size = 11, flags = "OUTLINE" },
    chargeFont = { size = 10, flags = "OUTLINE" },
    keybindFont = { size = 8, flags = "OUTLINE" },
  }, {
    icon = WHITE_TEXTURE,
  })

  icon.interactions = {
    body = PCMPreview_CreateInteraction(
      box,
      frame,
      frame,
      frame:GetFrameLevel() + 30
    ),
  }

  icon.selection = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  icon.selection:SetPoint("TOPLEFT", frame, "TOPLEFT", -3, 3)
  icon.selection:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 3, -3)
  icon.selection:SetFrameLevel(frame:GetFrameLevel() + 25)
  icon.selection:EnableMouse(false)
  PCMPreview_ApplyBackdrop(
    icon.selection,
    { 0, 0, 0, 0 },
    { 0.95, 0.68, 0.20, 1 },
    2
  )
  icon.selection:Hide()

  return icon
end

local function PCMPreview_EnsureIconCount(box, panel, count)
  local icons = panel.__puiPCMPreviewIcons
  for index = #icons + 1, count do
    icons[index] = PCMPreview_CreateIcon(
      box,
      panel.__puiPCMPreviewContent
    )
  end

  panel.__puiPCMPreviewVisibleIconCount = count

  for index = count + 1, #icons do
    icons[index].frame:Hide()
    icons[index].selection:Hide()
    if icons[index].customLabel then
      icons[index].customLabel:Hide()
    end
    if icons[index].customStrip then
      icons[index].customStrip:Hide()
    end
  end
end

local function PCMPreview_CreateBar(parent)
  local bar = Presentation.Create("PCMBar", parent, {
    kind = "preview",
  })
  local frame = bar.frame

  frame:SetFrameLevel(parent:GetFrameLevel() + 4)
  bar.valueTextFrame:SetFrameLevel(frame:GetFrameLevel() + 20)

  local chargePresentation = Presentation.Create("PCMBar", frame, {
    template = "charge",
  })
  chargePresentation.frame:ClearAllPoints()
  chargePresentation.frame:SetAllPoints(frame)
  chargePresentation.frame:SetFrameLevel(frame:GetFrameLevel() + 1)
  chargePresentation.frame:Hide()

  local durationFrame = CreateFrame("Frame", nil, parent)
  local durationStatus = CreateFrame("StatusBar", nil, durationFrame)
  local durationValueTextFrame = CreateFrame("Frame", nil, durationFrame)
  local durationValueText = durationValueTextFrame:CreateFontString(nil, "OVERLAY")
  local durationIconFrame = CreateFrame("Frame", nil, parent)
  local durationIcon = durationIconFrame:CreateTexture(nil, "ARTWORK")
  local durationCooldown = CreateFrame(
    "Cooldown",
    nil,
    durationIconFrame,
    "CooldownFrameTemplate"
  )
  local durationIconText = durationIconFrame:CreateFontString(nil, "OVERLAY")

  durationFrame:SetFrameLevel(parent:GetFrameLevel() + 4)
  durationFrame:Hide()
  durationValueTextFrame:SetAllPoints(durationFrame)
  durationValueTextFrame:SetFrameLevel(durationFrame:GetFrameLevel() + 20)
  durationValueTextFrame:EnableMouse(false)
  PCMPreview_ApplyBackdrop(
    durationFrame,
    { 0.06, 0.06, 0.07, 0.95 },
    { 0.18, 0.18, 0.20, 1 },
    2
  )

  durationStatus:SetPoint("TOPLEFT", durationFrame, "TOPLEFT", 2, -2)
  durationStatus:SetPoint("BOTTOMRIGHT", durationFrame, "BOTTOMRIGHT", -2, 2)
  durationStatus:SetMinMaxValues(0, 1)
  durationStatus:SetValue(1)
  durationStatus:SetStatusBarTexture(Theme.GetBarTexture())
  durationStatus:SetFrameLevel(durationFrame:GetFrameLevel() + 1)

  durationValueText:SetPoint("CENTER", durationStatus, "CENTER", 0, 0)
  durationValueText:SetJustifyH("CENTER")
  Theme.ApplyFont(durationValueText, "tiny", 10, "OUTLINE")

  durationIconFrame:SetFrameLevel(parent:GetFrameLevel() + 4)
  durationIconFrame:Hide()
  PCMPreview_ApplyBackdrop(
    durationIconFrame,
    { 0.03, 0.03, 0.04, 1 },
    { 0.18, 0.18, 0.20, 1 },
    2
  )

  durationIcon:SetPoint("TOPLEFT", durationIconFrame, "TOPLEFT", 2, -2)
  durationIcon:SetPoint("BOTTOMRIGHT", durationIconFrame, "BOTTOMRIGHT", -2, 2)
  durationIcon:SetTexture(WHITE_TEXTURE)
  IconSkin.StripIconMasks(durationIcon)
  IconSkin.MakeIconSquare(durationIcon, { crop = 0.08 })

  durationCooldown:SetAllPoints(durationIcon)
  durationCooldown:SetDrawEdge(false)
  durationCooldown:SetDrawBling(false)
  durationCooldown:SetHideCountdownNumbers(true)
  durationCooldown:SetSwipeTexture(WHITE_TEXTURE)
  IconSkin.SquareCooldown(durationCooldown)

  durationIconText:SetPoint("CENTER", durationIconFrame, "CENTER", 0, 0)
  durationIconText:SetJustifyH("CENTER")
  Theme.ApplyFont(durationIconText, "tiny", 10, "OUTLINE")

  bar.chargePresentation = chargePresentation
  bar.chargeRoot = chargePresentation.slotsContainer
  bar.chargeSlots = chargePresentation.chargeSlots
  bar.durationFrame = durationFrame
  bar.durationStatus = durationStatus
  bar.durationValueText = durationValueText
  bar.durationIconFrame = durationIconFrame
  bar.durationIcon = durationIcon
  bar.durationCooldown = durationCooldown
  bar.durationIconText = durationIconText

  return bar
end

local function PCMPreview_EnsureBarCount(panel, count)
  local bars = panel.__puiPCMPreviewBars
  for index = #bars + 1, count do
    bars[index] = PCMPreview_CreateBar(
      panel.__puiPCMPreviewContent
    )
  end

  panel.__puiPCMPreviewVisibleBarCount = count

  for index = count + 1, #bars do
    local bar = bars[index]
    bar.frame:Hide()
    bar.durationFrame:Hide()
    bar.durationIconFrame:Hide()
  end
end

PCMPreview_GetDisplayScale = P:Def("GetDisplayScale", PCMPreview_GetDisplayScale)
PCMPreview_GetSafeSpellTexture = P:Def("GetSafeSpellTexture", PCMPreview_GetSafeSpellTexture)

PCMPreview_ApplyFont = P:Def("ApplyFont", PCMPreview_ApplyFont)
PCMPreview_ApplyBackdrop = P:Def("ApplyBackdrop", PCMPreview_ApplyBackdrop)
PCMPreview_GetGroupEntries = P:Def("GetGroupEntries", PCMPreview_GetGroupEntries)
PCMPreview_UpdateOrderDrag = P:Def("UpdateOrderDrag", PCMPreview_UpdateOrderDrag)
PCMPreview_Navigate = P:Def("Navigate", PCMPreview_Navigate)
PCMPreview_SetInteraction = P:Def("SetInteraction", PCMPreview_SetInteraction)
PCMPreview_CreateInteraction = P:Def("CreateInteraction", PCMPreview_CreateInteraction)
PCMPreview_CreatePanel = P:Def("CreatePanel", PCMPreview_CreatePanel)
PCMPreview_CreateIcon = P:Def("CreateIcon", PCMPreview_CreateIcon)
PCMPreview_CreateBar = P:Def("CreateBar", PCMPreview_CreateBar)
PCMPreview_EnsureIconCount = P:Def("EnsureIconCount", PCMPreview_EnsureIconCount)
PCMPreview_EnsureBarCount = P:Def("EnsureBarCount", PCMPreview_EnsureBarCount)

Shared.PCMPreviewBoxes = PCMPreviewBoxes
Shared.WHITE_TEXTURE = WHITE_TEXTURE
Shared.VIEWERS = VIEWERS
Shared.PREVIEW_PANEL_BY_TAB = PREVIEW_PANEL_BY_TAB
Shared.GetEntryPath = PCMPreview_GetEntryPath
Shared.ConfigureGlow = PCMPreview_ConfigureGlow
Shared.HideGlow = PCMPreview_HideGlow
Shared.ConfigureRefreshGlow = PCMPreview_ConfigureRefreshGlow
Shared.ConfigureCueGlow = PCMPreview_ConfigureCueGlow
Shared.UpdateCueGlow = PCMPreview_UpdateCueGlow
Shared.GetDisplayScale = PCMPreview_GetDisplayScale
Shared.GetSafeSpellTexture = PCMPreview_GetSafeSpellTexture
Shared.ApplyFont = PCMPreview_ApplyFont
Shared.ApplyTextAnchor = PCMPreview_ApplyTextAnchor
Shared.ApplyBackdrop = PCMPreview_ApplyBackdrop
Shared.GetGroupEntries = PCMPreview_GetGroupEntries
Shared.CancelOrderDrag = PCMPreview_CancelOrderDrag
Shared.UpdateOrderDrag = PCMPreview_UpdateOrderDrag
Shared.FinishOrderDrag = PCMPreview_FinishOrderDrag
Shared.SetInteraction = PCMPreview_SetInteraction
Shared.CreateInteraction = PCMPreview_CreateInteraction
Shared.CreatePanel = PCMPreview_CreatePanel
Shared.EnsureIconCount = PCMPreview_EnsureIconCount
Shared.CreateBar = PCMPreview_CreateBar
Shared.EnsureBarCount = PCMPreview_EnsureBarCount
