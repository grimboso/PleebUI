local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
if ns.Client.IsForever then return end

local PlayerBuffs = ns.Modules.PlayerBuffs
local FrameUtil = ns.FrameUtil
local Theme = ns.Theme
local ClampField = ns.Util.ClampField
local OptionsUtil = ns.OptionsUtil
local Round = ns.Pixel.Round

local P = ns.Pleebug:DropIn(PlayerBuffs, { name = "Modules.PlayerBuffs" })

local AURA_TEMPLATES = { "PUI_PlayerAuraButtonTemplate" }
local ICON_SIZE = { name = "Icon size", min = 24, max = 64 }
local ICONS_PER_ROW = 8
local ICON_SPACING = 5

local MOVER_KEYS = { buffs = "PlayerBuffs", debuffs = "PlayerDebuffs" }
local GROUP_KEYS = { buffs = "pui_player_buffs", debuffs = "pui_player_debuffs" }

-- Each display holds its root frame, Blizzard's position for it, the aura container and the current sizes.
local displays
local hiddenParent = CreateFrame("Frame", nil, UIParent)
hiddenParent:Hide()
local blizzardPlaces
-- Aura buttons read their text color from a curve instead of the font.
local textColorCurves = {
  buffs = C_CurveUtil.CreateColorCurve(),
  debuffs = C_CurveUtil.CreateColorCurve(),
}
local buttonParts = setmetatable({}, { __mode = "k" })

local function GetTopRightOffsets(frame)
  local right = frame:GetRight()
  local top = frame:GetTop()
  local parentRight = UIParent:GetRight()
  local parentTop = UIParent:GetTop()

  if right and top and parentRight and parentTop then
    return Round(right - parentRight), Round(top - parentTop)
  end

  local point, relativeTo, relativePoint, x, y = frame:GetPoint(1)
  if point == "TOPRIGHT" and relativeTo == UIParent and relativePoint == "TOPRIGHT" then
    return Round(x), Round(y)
  end

  return 0, 0
end

local function GetActiveUnit()
  return PlayerFrame.unit or "player"
end

local function MeasureDisplay(display)
  local kind = display.kind
  local db = PlayerBuffs.db[kind]
  local maximum = kind == "debuffs" and DEBUFF_MAX_DISPLAY or BUFF_MAX_DISPLAY + 2
  local rows = math.ceil(maximum / ICONS_PER_ROW)

  display.iconSize = Round(ClampField(db.iconSize, ICON_SIZE))
  display.textHeight = Round(math.max(10, ClampField(db.textSize, OptionsUtil.FONT_SIZE) + 2))
  display.spacing = Round(ICON_SPACING)
  display.elementHeight = display.iconSize + display.textHeight
  display.width = display.iconSize * ICONS_PER_ROW + display.spacing * (ICONS_PER_ROW - 1)
  display.height = display.elementHeight * rows + display.spacing * (rows - 1)
end

local function GetButtonParts(button)
  local parts = buttonParts[button]
  if parts then
    return parts
  end

  parts = {
    icon = button.PUIIcon,
    applicationHolder = button.PUIApplicationHolder,
    applicationText = button.PUIApplicationHolder.PUIApplicationCount,
    durationTextHolder = button.PUIDurationTextHolder,
    durationText = button.PUIDurationTextHolder.PUIDurationText,
    durationCooldown = button.PUIDurationCooldown,
    borderTop = button.PUIBorderTop,
    borderBottom = button.PUIBorderBottom,
    borderLeft = button.PUIBorderLeft,
    borderRight = button.PUIBorderRight,
  }

  buttonParts[button] = parts
  return parts
end

local function ApplyAuraButtonBorder(display, button)
  local parts = GetButtonParts(button)
  local thickness = PlayerBuffs:GetBorderThickness(display.kind)
  local red, green, blue, alpha = ns.Util.UnpackColor(Theme.GetColors().border)
  local shown = thickness > 0

  if display.kind == "debuffs" then
    button:ClearDispelTypeTextures()
  end

  parts.borderTop:SetHeight(thickness)
  parts.borderBottom:SetHeight(thickness)
  parts.borderLeft:SetWidth(thickness)
  parts.borderRight:SetWidth(thickness)

  for _, texture in ipairs({ parts.borderTop, parts.borderBottom, parts.borderLeft, parts.borderRight }) do
    texture:SetVertexColor(red, green, blue, alpha)
    texture:SetShown(shown)
    if shown and display.kind == "debuffs" then
      button:AddDispelTypeTexture(texture, {
        style = Enum.CustomAuraButtonDispelTypeTextureStyle.PreserveAsset,
        showWhenHarmful = true,
        showWhenHelpful = false,
        showWithoutDispelType = true,
        customDispelColorMap = Theme.GetDispelColorMap(),
      })
    end
  end
end

local function SizeAuraButton(display, button)
  local parts = GetButtonParts(button)
  button:SetSize(display.iconSize, display.elementHeight)
  parts.icon:SetSize(display.iconSize, display.iconSize)
  parts.durationTextHolder:SetHeight(display.textHeight)
end

local function BuildGroupLayout(display, layoutIndex)
  return {
    elementSpacing = display.spacing,
    lineSpacing = display.spacing,
    groupSpacing = 0,
    groupLineSpacing = display.spacing,
    forceNewLine = false,
    elementWidth = display.iconSize,
    elementHeight = display.elementHeight,
    layoutIndex = layoutIndex,
  }
end

local function BuildEnchantmentLayout(display)
  local layout = BuildGroupLayout(display, 1)
  layout.placement = CustomAuraContainerItemEnchantmentPlacement.BeforeAuraGroups
  return layout
end

local function InitializeAuraButton(display, button)
  local parts = GetButtonParts(button)
  local font = PlayerBuffs.fonts[display.kind]

  display.buttons[button] = true
  SizeAuraButton(display, button)

  parts.icon:ClearAllPoints()
  parts.icon:SetPoint("TOP", button, "TOP", 0, 0)
  parts.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  parts.icon:SetDrawLayer("ARTWORK", -1)

  parts.applicationHolder:ClearAllPoints()
  parts.applicationHolder:SetAllPoints(parts.icon)
  parts.applicationHolder:SetFrameLevel(button:GetFrameLevel() + 3)

  parts.applicationText:ClearAllPoints()
  parts.applicationText:SetPoint("BOTTOMRIGHT", parts.icon, "BOTTOMRIGHT", -1, 1)
  parts.applicationText:SetDrawLayer("OVERLAY", 7)
  parts.applicationText:SetFontObject(font)

  parts.durationTextHolder:ClearAllPoints()
  parts.durationTextHolder:SetPoint("TOPLEFT", parts.icon, "BOTTOMLEFT", 0, 0)
  parts.durationTextHolder:SetPoint("TOPRIGHT", parts.icon, "BOTTOMRIGHT", 0, 0)
  parts.durationTextHolder:SetFrameLevel(button:GetFrameLevel() + 3)

  parts.durationText:SetDrawLayer("OVERLAY", 7)
  parts.durationText:SetFontObject(font)

  parts.durationCooldown:ClearAllPoints()
  parts.durationCooldown:SetAllPoints(parts.icon)
  parts.durationCooldown:SetFrameLevel(button:GetFrameLevel() + 1)
  parts.durationCooldown:SetDrawEdge(false)
  parts.durationCooldown:SetDrawBling(false)
  parts.durationCooldown:SetUseCircularEdge(false)
  parts.durationCooldown:SetDrawSwipe(true)
  parts.durationCooldown:SetHideCountdownNumbers(true)
  parts.durationCooldown:SetReverse(true)
  parts.durationCooldown:SetSwipeColor(0, 0, 0, 0.65)

  parts.borderTop:ClearAllPoints()
  parts.borderTop:SetPoint("TOPLEFT", parts.icon, "TOPLEFT", 0, 0)
  parts.borderTop:SetPoint("TOPRIGHT", parts.icon, "TOPRIGHT", 0, 0)

  parts.borderBottom:ClearAllPoints()
  parts.borderBottom:SetPoint("BOTTOMLEFT", parts.icon, "BOTTOMLEFT", 0, 0)
  parts.borderBottom:SetPoint("BOTTOMRIGHT", parts.icon, "BOTTOMRIGHT", 0, 0)

  parts.borderLeft:ClearAllPoints()
  parts.borderLeft:SetPoint("TOPLEFT", parts.icon, "TOPLEFT", 0, 0)
  parts.borderLeft:SetPoint("BOTTOMLEFT", parts.icon, "BOTTOMLEFT", 0, 0)

  parts.borderRight:ClearAllPoints()
  parts.borderRight:SetPoint("TOPRIGHT", parts.icon, "TOPRIGHT", 0, 0)
  parts.borderRight:SetPoint("BOTTOMRIGHT", parts.icon, "BOTTOMRIGHT", 0, 0)

  ApplyAuraButtonBorder(display, button)

  parts.icon:Show()
  parts.applicationHolder:Show()
  parts.applicationText:Show()
  parts.durationTextHolder:Show()
  parts.durationText:Show()
  parts.durationCooldown:Show()

  button:EnableMouse(true)
  button:SetMouseMotionEnabled(true)
  button:SetMouseClickEnabled(display.kind == "buffs")
  button:SetTooltipAnchorPoint("ANCHOR_BOTTOMLEFT", 0, 0)
  button:SetHideTooltipInCombat(false)
  button:SetCancelAuraButtons(display.kind == "buffs" and "RightButtonUp" or nil)

  button:SetIcon(parts.icon)
  button:SetApplicationCount(parts.applicationText)
  button:SetDurationCooldown(parts.durationCooldown)
  button:SetDurationText(parts.durationText, {
    textColor = {
      curve = textColorCurves[display.kind],
      property = Enum.DurationTextBindingProperty.RemainingDuration,
    },
  })
end

local function CreateDisplay(kind, frameName, blizzardFrame)
  local root = CreateFrame("Frame", frameName, UIParent)
  root:SetFrameStrata("LOW")
  root:EnableMouse(false)
  root:Hide()

  local isBuffs = kind == "buffs"
  local display = { kind = kind, root = root, buttons = {}, groupLayoutIndex = isBuffs and 2 or 1 }
  display.defaultX, display.defaultY = GetTopRightOffsets(blizzardFrame)
  MeasureDisplay(display)

  local container = CreateFrame("AuraContainer", nil, root, "CustomAuraContainerTemplate")
  display.container = container
  container:SetSize(1, 1)
  container:SetPoint("TOPRIGHT", root, "TOPRIGHT", 0, 0)
  container:SetFrameStrata("LOW")
  container:SetFlowLayoutAnchorPoint("TOPRIGHT")
  container:SetFlowLayoutAxis(AnchorUtil.FlowLayoutAxis.Horizontal)
  container:SetFlowLayoutMaximumLineSize(display.width + ns.Pixel.GetOnePixel())
  container:SetFlowLayoutGrowthDirection(AnchorUtil.FlowDirection.Left, AnchorUtil.FlowDirection.Down)
  container:SetFlowLayoutPadding(0, 0, 0, 0)
  container:SetUnit(GetActiveUnit())
  container:SetEnabled(false)
  container:Hide()

  local function InitializeButton(button)
    InitializeAuraButton(display, button)
  end

  if isBuffs then
    for _, slot in ipairs({ AuraContainerItemEnchantmentSlot.MainHand, AuraContainerItemEnchantmentSlot.OffHand }) do
      container:AddItemEnchantment(slot, {
        templateNames = AURA_TEMPLATES,
        initializeFrame = InitializeButton,
        hidePermanent = false,
      })
    end
    container:SetItemEnchantmentSortMethod(
      AuraContainerItemEnchantmentSortMethod.Slot,
      AuraContainerSortDirection.Normal
    )
    container:SetItemEnchantmentLayout(BuildEnchantmentLayout(display))
  end

  -- The container also shows private auras.
  container:AddAuraGroup(GROUP_KEYS[kind], isBuffs and "HELPFUL" or "HARMFUL", {
    maxFrameCount = isBuffs and BUFF_MAX_DISPLAY or DEBUFF_MAX_DISPLAY,
    templateNames = AURA_TEMPLATES,
    initializeFrame = InitializeButton,
    sortMethod = AuraContainerSortMethod.Default,
    sortDirection = AuraContainerSortDirection.Normal,
    layout = BuildGroupLayout(display, display.groupLayoutIndex),
  })
  return display
end

local function UpdateDisplay(display)
  MeasureDisplay(display)
  local container = display.container
  container:SetFlowLayoutMaximumLineSize(display.width + ns.Pixel.GetOnePixel())
  container:SetAuraGroupLayout(GROUP_KEYS[display.kind], BuildGroupLayout(display, display.groupLayoutIndex))
  if display.kind == "buffs" then
    container:SetItemEnchantmentLayout(BuildEnchantmentLayout(display))
  end
  for button in pairs(display.buttons) do
    SizeAuraButton(display, button)
    ApplyAuraButtonBorder(display, button)
  end
end

local function PositionDisplay(display)
  local anchor = PlayerBuffs.db[display.kind].anchor
  local x = anchor.moved and anchor.x or display.defaultX
  local y = anchor.moved and anchor.y or display.defaultY
  display.root:ClearAllPoints()
  display.root:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", Round(x), Round(y))
end

local function ShowDisplay(display)
  local root, container = display.root, display.container
  root:SetScale(1)
  root:SetSize(display.width, display.height)
  PositionDisplay(display)
  container:SetUnit(GetActiveUnit())
  container:Show()
  container:SetEnabled(true)
  root:Show()
end

local function HideDisplay(display)
  display.container:SetEnabled(false)
  display.container:Hide()
  display.root:Hide()
end

-- Blizzard's frames are only moved to a hidden parent and never updated from here, so their aura data stays untainted.
-- After they return, they refresh on their own next event.
local AURA_FRAME_EVENTS = {
  "GROUP_ROSTER_UPDATE",
  "PLAYER_SPECIALIZATION_CHANGED",
  "PLAYER_ENTERING_WORLD",
  "PLAYER_IN_COMBAT_CHANGED",
}

local function HideBlizzardFrames()
  if blizzardPlaces then return end
  blizzardPlaces = {}
  for _, frame in ipairs({ BuffFrame, DebuffFrame, DeadlyDebuffFrame }) do
    blizzardPlaces[frame] = { parent = frame:GetParent(), strata = frame:GetFrameStrata() }
    frame:SetParent(hiddenParent)
  end
  for _, frame in ipairs({ BuffFrame, DebuffFrame }) do
    frame:UnregisterEvent("UNIT_AURA")
    _G.FrameUtil.UnregisterFrameForEvents(frame, AURA_FRAME_EVENTS)
  end
  BuffFrame:UnregisterEvent("WEAPON_ENCHANT_CHANGED")
  BuffFrame:UnregisterEvent("WEAPON_SLOT_CHANGED")
end

local function RestoreBlizzardFrames()
  if not blizzardPlaces then return end
  for frame, place in pairs(blizzardPlaces) do
    frame:SetParent(place.parent)
    frame:SetFrameStrata(place.strata)
  end
  blizzardPlaces = nil
  for _, frame in ipairs({ BuffFrame, DebuffFrame }) do
    frame:RegisterUnitEvent("UNIT_AURA", "player", "vehicle")
    _G.FrameUtil.RegisterFrameForEvents(frame, AURA_FRAME_EVENTS)
  end
  BuffFrame:RegisterEvent("WEAPON_ENCHANT_CHANGED")
  BuffFrame:RegisterEvent("WEAPON_SLOT_CHANGED")
end

local function RefreshMovers()
  FrameUtil:RefreshGhostMover(MOVER_KEYS.buffs)
  FrameUtil:RefreshGhostMover(MOVER_KEYS.debuffs)
end

local function PreviewIconSize(kind, value)
  if not PlayerBuffs.running or InCombatLockdown() then return end
  local display = displays[kind]
  display.root:SetScale(value and Round(ClampField(value, ICON_SIZE)) / display.iconSize or 1)
end

function PlayerBuffs:PreviewTextSize(kind, value)
  if self.running and not InCombatLockdown() then self:ApplyFont(kind, value) end
end

function PlayerBuffs.BuildSizeOption(kind, options, option)
  option.field = ICON_SIZE
  option.arg = {
    puiRefreshOnRelease = true,
    puiLivePreview = function(value) PreviewIconSize(kind, value) end,
  }
  return options:Range("iconSize", option)
end

local function BuildQuickSettings(kind, label)
  local db = PlayerBuffs:GetSettings()[kind]
  local function Slider(key, field, Preview)
    return {
      type = "slider", field = field,
      commitOnRelease = Preview ~= nil,
      liveSet = Preview,
      get = function() return db[key] end,
      set = function(value)
        db[key] = Round(ClampField(value, field))
        PlayerBuffs:ApplySettings()
      end,
    }
  end
  return {
    ownerKey = MOVER_KEYS[kind],
    title = label,
    description = "Live aura frame settings.",
    controls = {
      Slider("iconSize", ICON_SIZE, function(value) PreviewIconSize(kind, value) end),
      Slider("textSize", OptionsUtil.FONT_SIZE, function(value) PlayerBuffs:PreviewTextSize(kind, value) end),
      Slider("borderSize", OptionsUtil.BORDER_SIZE),
    },
  }
end

local function EnsureMover(kind, frameName, label)
  local display = displays[kind]
  FrameUtil:EnsureGhostMover(MOVER_KEYS[kind], {
    frameName = frameName,
    label = label,
    ghost = false,
    moduleKey = "playerBuffs",
    moduleLabel = "Player Buffs",
    useOverlayDrag = true,
    smartSnap = {
      family = "positionOnly",
      isRuntimeActive = function() return PlayerBuffs.running end,
    },
    liveFrame = display.root,
    shouldShow = function()
      return PlayerBuffs.running and ns.Flags.IsEditing
    end,
    savePosition = function(frame)
      local anchor = PlayerBuffs:GetSettings()[kind].anchor
      anchor.moved = true
      anchor.x, anchor.y = GetTopRightOffsets(frame)
      PositionDisplay(display)
    end,
    onDragStop = RefreshMovers,
    resetPosition = function()
      local anchor = PlayerBuffs:GetSettings()[kind].anchor
      anchor.moved, anchor.x, anchor.y = false, 0, 0
      PositionDisplay(display)
      RefreshMovers()
    end,
    optionsSection = "PLAYER_BUFFS",
    optionsKey = kind,
    quickSettings = function() return BuildQuickSettings(kind, label) end,
  })
end

local function EnsureMovers()
  if not PlayerBuffs.running then return end
  EnsureMover("buffs", "PUI_PlayerBuffsMover", "Player Buffs")
  EnsureMover("debuffs", "PUI_PlayerDebuffsMover", "Player Debuffs")
end

function PlayerBuffs:ApplyRuntimeSettings()
  if InCombatLockdown() then
    ns.JobQueue:AfterCombat("PlayerBuffs", function() self:ApplyRuntimeSettings() end)
    return
  end

  if not self:IsEnabled() or self:GetSettings().enabled == false then
    self.running = false
    self:UnregisterAllEvents()
    if displays then
      HideDisplay(displays.buffs)
      HideDisplay(displays.debuffs)
      RefreshMovers()
    end
    RestoreBlizzardFrames()
    return
  end

  -- Existing aura buttons deny addon access while auras are secret.
  if displays and C_Secrets.ShouldAurasBeSecret() then
    self:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED", "ApplyRuntimeSettings")
    return
  end
  self:UnregisterEvent("ADDON_RESTRICTION_STATE_CHANGED")

  for kind, curve in pairs(textColorCurves) do
    self:ApplyFont(kind)
    curve:ClearPoints()
    curve:AddPoint(0, CreateColor(self:GetTextColor(kind)))
  end

  if displays then
    UpdateDisplay(displays.buffs)
    UpdateDisplay(displays.debuffs)
  else
    displays = {
      buffs = CreateDisplay("buffs", "PUI_PlayerBuffContainer", BuffFrame),
      debuffs = CreateDisplay("debuffs", "PUI_PlayerDebuffContainer", DebuffFrame),
    }
  end
  ShowDisplay(displays.buffs)
  ShowDisplay(displays.debuffs)
  HideBlizzardFrames()

  self.running = true
  self:RegisterEvent("PLAYER_ENTERING_WORLD", "UpdateUnit")
  self:RegisterEvent("UNIT_ENTERED_VEHICLE", "UpdateUnit")
  self:RegisterEvent("UNIT_EXITED_VEHICLE", "UpdateUnit")
  EnsureMovers()
end

function PlayerBuffs:UpdateUnit(event, unit)
  if event ~= "PLAYER_ENTERING_WORLD" and unit ~= "player" then return end
  local activeUnit = GetActiveUnit()
  displays.buffs.container:SetUnit(activeUnit)
  displays.debuffs.container:SetUnit(activeUnit)
end

GetTopRightOffsets = P:Def("GetTopRightOffsets", GetTopRightOffsets)
MeasureDisplay = P:Def("MeasureDisplay", MeasureDisplay)
ApplyAuraButtonBorder = P:Def("ApplyAuraButtonBorder", ApplyAuraButtonBorder)
InitializeAuraButton = P:Def("InitializeAuraButton", InitializeAuraButton)
CreateDisplay = P:Def("CreateDisplay", CreateDisplay)
UpdateDisplay = P:Def("UpdateDisplay", UpdateDisplay)
ShowDisplay = P:Def("ShowDisplay", ShowDisplay)
HideBlizzardFrames = P:Def("HideBlizzardFrames", HideBlizzardFrames)
RestoreBlizzardFrames = P:Def("RestoreBlizzardFrames", RestoreBlizzardFrames)
PreviewIconSize = P:Def("PreviewIconSize", PreviewIconSize)
EnsureMovers = P:Def("EnsureMovers", EnsureMovers)
PlayerBuffs.PreviewTextSize = P:Def("PlayerBuffs.PreviewTextSize", PlayerBuffs.PreviewTextSize)
PlayerBuffs.ApplyRuntimeSettings = P:Def("PlayerBuffs.ApplyRuntimeSettings", PlayerBuffs.ApplyRuntimeSettings)
PlayerBuffs.UpdateUnit = P:Def("PlayerBuffs.UpdateUnit", PlayerBuffs.UpdateUnit)

_G.PleebUIAPI:RegisterPlugin("PleebUI_PlayerBuffs", {
  name = "Player Buffs",
}):RegisterEditModeParticipant("runtime", {
  order = 150,
  onChanged = function(enable)
    if enable then EnsureMovers() end
  end,
})
