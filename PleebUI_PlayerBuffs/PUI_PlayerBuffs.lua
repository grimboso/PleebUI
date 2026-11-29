local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
if ns.Client.IsForever then return end

local Addon = ns.Addon

local PlayerBuffs = Addon:NewModule("PlayerBuffs", "NumyAceEvent-3.0")
ns.Modules.PlayerBuffs = PlayerBuffs


local P = select(1, ns.Pleebug:DropIn(PlayerBuffs, { name = "Modules.PlayerBuffs" }))


local _G = _G

local AnchorUtil = _G.AnchorUtil
local AuraContainerItemEnchantmentSlot = _G.AuraContainerItemEnchantmentSlot
local AuraContainerItemEnchantmentSortMethod = _G.AuraContainerItemEnchantmentSortMethod
local AuraContainerSortDirection = _G.AuraContainerSortDirection
local AuraContainerSortMethod = _G.AuraContainerSortMethod
local C_Secrets = _G.C_Secrets
local CVarCallbackRegistry = _G.CVarCallbackRegistry
local CreateFont = _G.CreateFont
local CreateFrame = _G.CreateFrame
local InCombatLockdown = _G.InCombatLockdown
local ReloadUI = _G.ReloadUI
local UIParent = _G.UIParent
local math_ceil = _G.math.ceil
local math_max = _G.math.max
local ipairs = _G.ipairs
local pairs = _G.pairs
local setmetatable = _G.setmetatable
local tonumber = _G.tonumber
local type = _G.type

local Theme = ns.Theme
local FrameUtil = ns.FrameUtil

local PlayerBuffsHost = CreateFrame("Frame")
PlayerBuffsHost:Hide()
local StartPending = false
local QueuedSettings

local PLAYER_BUFFS_DEFAULTS_VERSION = 2
local PLAYER_BUFFS_MOVER_KEY = "PlayerBuffs"
local PLAYER_DEBUFFS_MOVER_KEY = "PlayerDebuffs"
local PLAYER_BUFFS_GROUP_KEY = "pui_player_buffs"
local PLAYER_DEBUFFS_GROUP_KEY = "pui_player_debuffs"
local PLAYER_AURA_TEMPLATE_NAMES = { "PUI_PlayerAuraButtonTemplate" }
local ICONS_PER_ROW = 8
local ICON_SPACING = 5

local FRAME_KIND_BY_KEY = {
  [PLAYER_BUFFS_MOVER_KEY] = "buffs",
  [PLAYER_DEBUFFS_MOVER_KEY] = "debuffs",
}

local DEFAULTS = ns.PlayerBuffsDefaults

local playerAuraFonts = {
  buffs = CreateFont("PUI_PlayerBuffFont"),
  debuffs = CreateFont("PUI_PlayerDebuffFont"),
}
local blizzardAuraParent = CreateFrame("Frame", nil, UIParent)
local buttonParts = setmetatable({}, { __mode = "k" })

blizzardAuraParent:Hide()

local function CopyTable(src)
  local out = {}

  for k, v in pairs(src) do
    if type(v) == "table" then
      out[k] = CopyTable(v)
    else
      out[k] = v
    end
  end

  return out
end

local function MergeDefaults(dst, src)
  for k, v in pairs(src) do
    if type(v) == "table" then
      if type(dst[k]) ~= "table" then
        dst[k] = {}
      end
      MergeDefaults(dst[k], v)
    elseif dst[k] == nil then
      dst[k] = v
    end
  end
end

local function Clamp(value, minValue, maxValue)
  value = tonumber(value) or minValue

  if value < minValue then
    return minValue
  end

  if value > maxValue then
    return maxValue
  end

  return value
end

local function Round(value)
  return ns.Pixel.Round(tonumber(value) or 0)
end

local function GetProfileDB()
  local profile = Addon.db.profile

  if type(profile.playerBuffs) ~= "table" then
    profile.playerBuffs = CopyTable(DEFAULTS)
  end

  local db = profile.playerBuffs

  if db.__puiDefaultsVersion ~= PLAYER_BUFFS_DEFAULTS_VERSION then
    for _, kind in ipairs({ "buffs", "debuffs" }) do
      if type(db[kind]) ~= "table" then db[kind] = {} end
      for _, key in ipairs({ "textSize", "fontOutline", "borderSize" }) do
        if db[kind][key] == nil then db[kind][key] = db[key] end
      end
    end
    db.textSize, db.fontOutline, db.borderSize = nil, nil, nil
    MergeDefaults(db, DEFAULTS)
    db.__puiDefaultsVersion = PLAYER_BUFFS_DEFAULTS_VERSION
  end

  return db
end

local function GetAuraFrameDB(db, kind)
  kind = kind == "debuffs" and "debuffs" or "buffs"

  local frameDB = db[kind]
  if type(frameDB) ~= "table" then
    frameDB = CopyTable(DEFAULTS[kind])
    db[kind] = frameDB
  end

  frameDB.iconSize = tonumber(frameDB.iconSize) or DEFAULTS[kind].iconSize

  if type(frameDB.anchor) ~= "table" then
    frameDB.anchor = CopyTable(DEFAULTS[kind].anchor)
  end

  return frameDB
end

local function GetAnchorDB(db, kind)
  local frameDB = GetAuraFrameDB(db, kind)
  local anchor = frameDB.anchor

  anchor.moved = anchor.moved == true
  anchor.x = tonumber(anchor.x) or 0
  anchor.y = tonumber(anchor.y) or 0

  return anchor
end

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
  return _G.PlayerFrame.unit or "player"
end

local function GetRoot(kind)
  if kind == "debuffs" then
    return PlayerBuffs.debuffRoot
  end

  return PlayerBuffs.buffRoot
end

local function GetMaximumFrameCount(kind)
  if kind == "debuffs" then
    return _G.DEBUFF_MAX_DISPLAY
  end

  return _G.BUFF_MAX_DISPLAY + 2
end

local function GetDisplayMetrics(db, kind)
  local frameDB = GetAuraFrameDB(db, kind)
  local iconSize = Round(Clamp(frameDB.iconSize, 24, 64))
  local textHeight = Round(math_max(10, Clamp(frameDB.textSize, 8, 32) + 2))
  local spacing = Round(ICON_SPACING)
  local elementHeight = iconSize + textHeight
  local width = (iconSize * ICONS_PER_ROW) + (spacing * (ICONS_PER_ROW - 1))
  local rows = math_ceil(GetMaximumFrameCount(kind) / ICONS_PER_ROW)
  local height = (elementHeight * rows) + (spacing * math_max(0, rows - 1))

  return iconSize, textHeight, elementHeight, spacing, width, height
end

local puiStyleSerial = 0
local puiStyleCaches = {
  buffs = { serial = 0, textColorCurve = _G.C_CurveUtil.CreateColorCurve() },
  debuffs = { serial = 0, textColorCurve = _G.C_CurveUtil.CreateColorCurve() },
}

local function GetFontFlags(db)
  local flags = db and db.fontOutline or "OUTLINE"

  flags = Theme.NormalizeOutlineFlags(flags)

  if flags == nil then
    flags = "OUTLINE"
  end

  return flags
end

local function GetThemeStyleColors(frameDB)
  local colors = Theme.GetColors()
  local text = frameDB.textColor or colors.text
  local border = colors.border

  return text[1] or 1,
    text[2] or 1,
    text[3] or 1,
    text[4] or 1,
    border[1] or 1,
    border[2] or 1,
    border[3] or 1,
    border[4] or 1
end

local function ApplyFontObject(style, kind)
  local playerAuraFont = playerAuraFonts[kind]
  ns.Theme.SetRuntimeFont(playerAuraFont, style.fontPath, style.fontSize, style.fontFlags)
  playerAuraFont:SetTextColor(style.textR, style.textG, style.textB, style.textA)
  playerAuraFont:SetShadowColor(0, 0, 0, 0.9)
  playerAuraFont:SetShadowOffset(1, -1)
end

local function RefreshStyleCache(db, kind)
  local frameDB = GetAuraFrameDB(db, kind)
  local puiStyleCache = puiStyleCaches[kind]
  local fontPath = ns.OptionsUtil.FetchFontPath(frameDB.font, frameDB.font == nil)
  local fontSize = Theme.ResolveFontSize(Clamp(frameDB.textSize, 8, 32), "playerBuffs")
  local fontFlags = GetFontFlags(frameDB)
  local textR, textG, textB, textA, borderR, borderG, borderB, borderA = GetThemeStyleColors(frameDB)
  local borderSize = Clamp(frameDB.borderSize, 0, 8)
  local borderThickness = math_max(
    0,
    Round(borderSize * ns.Pixel.GetOnePixel())
  )

  local changed = puiStyleCache.serial == 0
    or puiStyleCache.fontPath ~= fontPath
    or puiStyleCache.fontSize ~= fontSize
    or puiStyleCache.fontFlags ~= fontFlags
    or puiStyleCache.textR ~= textR
    or puiStyleCache.textG ~= textG
    or puiStyleCache.textB ~= textB
    or puiStyleCache.textA ~= textA
    or puiStyleCache.borderSize ~= borderSize
    or puiStyleCache.borderThickness ~= borderThickness
    or puiStyleCache.borderR ~= borderR
    or puiStyleCache.borderG ~= borderG
    or puiStyleCache.borderB ~= borderB
    or puiStyleCache.borderA ~= borderA

  if not changed then
    return false
  end

  puiStyleSerial = puiStyleSerial + 1

  puiStyleCache.serial = puiStyleSerial
  puiStyleCache.fontPath = fontPath
  puiStyleCache.fontSize = fontSize
  puiStyleCache.fontFlags = fontFlags
  puiStyleCache.textR = textR
  puiStyleCache.textG = textG
  puiStyleCache.textB = textB
  puiStyleCache.textA = textA
  puiStyleCache.borderSize = borderSize
  puiStyleCache.borderThickness = borderThickness
  puiStyleCache.borderR = borderR
  puiStyleCache.borderG = borderG
  puiStyleCache.borderB = borderB
  puiStyleCache.borderA = borderA

  puiStyleCache.textColorCurve:ClearPoints()
  puiStyleCache.textColorCurve:AddPoint(0, _G.CreateColor(textR, textG, textB, textA))
  ApplyFontObject(puiStyleCache, kind)
  return true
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

local function ApplyAuraButtonBorder(runtime, button)
  local parts = GetButtonParts(button)
  local style = puiStyleCaches[runtime.kind]
  local thickness = style.borderThickness
  local shown = thickness > 0

  if runtime.kind == "debuffs" then
    button:ClearDispelTypeTextures()
  end

  parts.borderTop:SetHeight(thickness)
  parts.borderBottom:SetHeight(thickness)
  parts.borderLeft:SetWidth(thickness)
  parts.borderRight:SetWidth(thickness)

  for _, texture in ipairs({ parts.borderTop, parts.borderBottom, parts.borderLeft, parts.borderRight }) do
    texture:SetVertexColor(style.borderR, style.borderG, style.borderB, style.borderA)
    texture:SetShown(shown)
    if shown and runtime.kind == "debuffs" then
      button:AddDispelTypeTexture(texture, {
        style = _G.Enum.CustomAuraButtonDispelTypeTextureStyle.PreserveAsset,
        showWhenHarmful = true,
        showWhenHelpful = false,
        showWithoutDispelType = true,
      })
    end
  end
end

local function SizeAuraButton(runtime, button)
  local parts = GetButtonParts(button)
  button:SetSize(runtime.iconSize, runtime.elementHeight)
  parts.icon:SetSize(runtime.iconSize, runtime.iconSize)
  parts.durationTextHolder:SetHeight(runtime.textHeight)
end

local function BuildGroupLayout(runtime, layoutIndex)
  return {
    elementSpacing = runtime.spacing,
    lineSpacing = runtime.spacing,
    groupSpacing = 0,
    groupLineSpacing = runtime.spacing,
    forceNewLine = false,
    elementWidth = runtime.iconSize,
    elementHeight = runtime.elementHeight,
    layoutIndex = layoutIndex,
  }
end

local function InitializeAuraButton(runtime, button)
  local parts = GetButtonParts(button)
  local style = puiStyleCaches[runtime.kind]
  local playerAuraFont = playerAuraFonts[runtime.kind]

  runtime.buttons[button] = true
  SizeAuraButton(runtime, button)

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
  parts.applicationText:SetFontObject(playerAuraFont)

  parts.durationTextHolder:ClearAllPoints()
  parts.durationTextHolder:SetPoint("TOPLEFT", parts.icon, "BOTTOMLEFT", 0, 0)
  parts.durationTextHolder:SetPoint("TOPRIGHT", parts.icon, "BOTTOMRIGHT", 0, 0)
  parts.durationTextHolder:SetFrameLevel(button:GetFrameLevel() + 3)

  parts.durationText:SetDrawLayer("OVERLAY", 7)
  parts.durationText:SetFontObject(playerAuraFont)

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

  ApplyAuraButtonBorder(runtime, button)

  parts.icon:Show()
  parts.applicationHolder:Show()
  parts.applicationText:Show()
  parts.durationTextHolder:Show()
  parts.durationText:Show()
  parts.durationCooldown:Show()

  button:EnableMouse(true)
  button:SetMouseMotionEnabled(true)
  button:SetMouseClickEnabled(runtime.kind == "buffs")
  button:SetTooltipAnchorPoint("ANCHOR_BOTTOMLEFT", 0, 0)
  button:SetHideTooltipInCombat(false)
  button:SetCancelAuraButtons(runtime.kind == "buffs" and "RightButtonUp" or nil)

  button:SetIcon(parts.icon)
  button:SetApplicationCount(parts.applicationText)
  button:SetDurationCooldown(parts.durationCooldown)
  button:SetDurationText(parts.durationText, {
    textColor = {
      curve = style.textColorCurve,
      property = _G.Enum.DurationTextBindingProperty.RemainingDuration,
    },
  })
end



local function CreateAuraRoot(frameName)
  local root = CreateFrame("Frame", frameName, UIParent)
  root:SetFrameStrata("LOW")
  root:EnableMouse(false)
  root:Hide()
  return root
end

local function CreateAuraRuntime(kind)
  local root = GetRoot(kind)
  local runtime = {
    kind = kind,
    buttons = {},
    groupKey = kind == "debuffs" and PLAYER_DEBUFFS_GROUP_KEY or PLAYER_BUFFS_GROUP_KEY,
    groupLayoutIndex = kind == "buffs" and 2 or 1,
  }
  runtime.iconSize, runtime.textHeight, runtime.elementHeight, runtime.spacing, runtime.width, runtime.height =
    GetDisplayMetrics(PlayerBuffs.db, kind)
  runtime.styleSerial = puiStyleCaches[kind].serial

  local container = CreateFrame("AuraContainer", nil, root, "CustomAuraContainerTemplate")
  runtime.container = container

  container:SetSize(1, 1)
  container:SetPoint("TOPRIGHT", root, "TOPRIGHT", 0, 0)
  container:SetFrameStrata("LOW")
  container:SetFlowLayoutAnchorPoint("TOPRIGHT")
  container:SetFlowLayoutAxis(AnchorUtil.FlowLayoutAxis.Horizontal)
  container:SetFlowLayoutMaximumLineSize(runtime.width + ns.Pixel.GetOnePixel())
  container:SetFlowLayoutGrowthDirection(AnchorUtil.FlowDirection.Left, AnchorUtil.FlowDirection.Down)
  container:SetFlowLayoutPadding(0, 0, 0, 0)
  container:SetUnit(GetActiveUnit())
  container:SetEnabled(false)
  container:Hide()

  local initializeFrame = function(button)
    InitializeAuraButton(runtime, button)
  end
  local filterString = kind == "debuffs" and "HARMFUL" or "HELPFUL"
  local maxFrameCount = kind == "debuffs" and _G.DEBUFF_MAX_DISPLAY or _G.BUFF_MAX_DISPLAY

  if kind == "buffs" then
    container:AddItemEnchantment(AuraContainerItemEnchantmentSlot.MainHand, {
      templateNames = PLAYER_AURA_TEMPLATE_NAMES,
      initializeFrame = initializeFrame,
      hidePermanent = false,
    })
    container:AddItemEnchantment(AuraContainerItemEnchantmentSlot.OffHand, {
      templateNames = PLAYER_AURA_TEMPLATE_NAMES,
      initializeFrame = initializeFrame,
      hidePermanent = false,
    })
    container:SetItemEnchantmentSortMethod(
      AuraContainerItemEnchantmentSortMethod.Slot,
      AuraContainerSortDirection.Normal
    )

    local enchantmentLayout = BuildGroupLayout(runtime, 1)
    enchantmentLayout.placement = _G.CustomAuraContainerItemEnchantmentPlacement.BeforeAuraGroups
    container:SetItemEnchantmentLayout(enchantmentLayout)
  end

  container:AddAuraGroup(runtime.groupKey, filterString, {
    maxFrameCount = maxFrameCount,
    templateNames = PLAYER_AURA_TEMPLATE_NAMES,
    initializeFrame = initializeFrame,
    sortMethod = AuraContainerSortMethod.Default,
    sortDirection = AuraContainerSortDirection.Normal,
    layout = BuildGroupLayout(runtime, runtime.groupLayoutIndex),
  })

  return runtime
end

local function UpdateAuraRuntime(runtime)
  local kind = runtime.kind
  local iconSize, textHeight, elementHeight, spacing, width, height = GetDisplayMetrics(PlayerBuffs.db, kind)
  local layoutChanged = iconSize ~= runtime.iconSize or textHeight ~= runtime.textHeight
    or spacing ~= runtime.spacing or width ~= runtime.width or height ~= runtime.height
  local styleSerial = puiStyleCaches[kind].serial
  local styleChanged = styleSerial ~= runtime.styleSerial

  if layoutChanged then
    runtime.iconSize, runtime.textHeight, runtime.elementHeight = iconSize, textHeight, elementHeight
    runtime.spacing, runtime.width, runtime.height = spacing, width, height
    local container = runtime.container
    container:SetFlowLayoutMaximumLineSize(width + ns.Pixel.GetOnePixel())
    container:SetAuraGroupLayout(runtime.groupKey, BuildGroupLayout(runtime, runtime.groupLayoutIndex))
    if kind == "buffs" then
      local enchantmentLayout = BuildGroupLayout(runtime, 1)
      enchantmentLayout.placement = _G.CustomAuraContainerItemEnchantmentPlacement.BeforeAuraGroups
      container:SetItemEnchantmentLayout(enchantmentLayout)
    end
  end

  if layoutChanged or styleChanged then
    for button in pairs(runtime.buttons) do
      if layoutChanged then
        SizeAuraButton(runtime, button)
      end
      if styleChanged then
        ApplyAuraButtonBorder(runtime, button)
      end
    end
    runtime.styleSerial = styleSerial
  end
end

local function DisableAuraRuntime(runtime)
  if not runtime then
    return
  end

  runtime.container:SetEnabled(false)
  runtime.container:Hide()
end

local function ActivateAuraRuntime(kind)
  local runtime = PlayerBuffs.activeRuntimes[kind]
  if runtime then
    UpdateAuraRuntime(runtime)
  else
    runtime = CreateAuraRuntime(kind)
    PlayerBuffs.activeRuntimes[kind] = runtime
  end

  local root = GetRoot(kind)
  root:SetScale(1)
  root:SetSize(runtime.width, runtime.height)
  if not runtime.container:IsEnabled() then
    runtime.container:SetUnit(GetActiveUnit())
    runtime.container:Show()
    runtime.container:SetEnabled(true)
  end
  root:Show()
end

local function CaptureBlizzardAuraOffsets()
  if not PlayerBuffs.defaultBuffOffsets then
    local x, y = GetTopRightOffsets(_G.BuffFrame)
    PlayerBuffs.defaultBuffOffsets = { x = x, y = y }
  end

  if not PlayerBuffs.defaultDebuffOffsets then
    local x, y = GetTopRightOffsets(_G.DebuffFrame)
    PlayerBuffs.defaultDebuffOffsets = { x = x, y = y }
  end
end

local function DisableBlizzardAuraFrames()
  if PlayerBuffs.blizzardFramesDisabled then
    return
  end

  local buffFrame = _G.BuffFrame
  local debuffFrame = _G.DebuffFrame
  local deadlyDebuffFrame = _G.DeadlyDebuffFrame

  PlayerBuffs.blizzardBuffParent = buffFrame:GetParent()
  PlayerBuffs.blizzardDebuffParent = debuffFrame:GetParent()
  PlayerBuffs.blizzardDeadlyDebuffParent = deadlyDebuffFrame:GetParent()

  buffFrame:UnregisterEvent("UNIT_AURA")
  buffFrame:UnregisterEvent("GROUP_ROSTER_UPDATE")
  buffFrame:UnregisterEvent("PLAYER_SPECIALIZATION_CHANGED")
  buffFrame:UnregisterEvent("PLAYER_ENTERING_WORLD")
  buffFrame:UnregisterEvent("PLAYER_IN_COMBAT_CHANGED")
  buffFrame:UnregisterEvent("WEAPON_ENCHANT_CHANGED")
  buffFrame:UnregisterEvent("WEAPON_SLOT_CHANGED")

  debuffFrame:UnregisterEvent("UNIT_AURA")
  debuffFrame:UnregisterEvent("GROUP_ROSTER_UPDATE")
  debuffFrame:UnregisterEvent("PLAYER_SPECIALIZATION_CHANGED")
  debuffFrame:UnregisterEvent("PLAYER_ENTERING_WORLD")
  debuffFrame:UnregisterEvent("PLAYER_IN_COMBAT_CHANGED")

  CVarCallbackRegistry:UnregisterCallback("consolidateBuffs", buffFrame)
  CVarCallbackRegistry:UnregisterCallback("collapseExpandBuffs", buffFrame)

  buffFrame:SetScript("OnUpdate", nil)
  debuffFrame:SetScript("OnUpdate", nil)

  for _, anchor in ipairs(debuffFrame.PrivateAuraAnchors) do
    anchor:SetUnit(nil)
  end
  debuffFrame.unit = nil

  buffFrame:Hide()
  debuffFrame:Hide()
  deadlyDebuffFrame:Hide()
  buffFrame:SetParent(blizzardAuraParent)
  debuffFrame:SetParent(blizzardAuraParent)
  deadlyDebuffFrame:SetParent(blizzardAuraParent)

  PlayerBuffs.blizzardFramesDisabled = true
end

local function RestoreBlizzardAuraFrames()
  if not PlayerBuffs.blizzardFramesDisabled then
    return
  end

  local buffFrame = _G.BuffFrame
  local debuffFrame = _G.DebuffFrame
  local deadlyDebuffFrame = _G.DeadlyDebuffFrame

  buffFrame:SetParent(PlayerBuffs.blizzardBuffParent)
  debuffFrame:SetParent(PlayerBuffs.blizzardDebuffParent)
  deadlyDebuffFrame:SetParent(PlayerBuffs.blizzardDeadlyDebuffParent)

  PlayerBuffs.blizzardBuffParent = nil
  PlayerBuffs.blizzardDebuffParent = nil
  PlayerBuffs.blizzardDeadlyDebuffParent = nil

  buffFrame:RegisterUnitEvent("UNIT_AURA", "player", "vehicle")
  buffFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
  buffFrame:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
  buffFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
  buffFrame:RegisterEvent("PLAYER_IN_COMBAT_CHANGED")
  buffFrame:RegisterEvent("WEAPON_ENCHANT_CHANGED")
  buffFrame:RegisterEvent("WEAPON_SLOT_CHANGED")

  debuffFrame:RegisterUnitEvent("UNIT_AURA", "player", "vehicle")
  debuffFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
  debuffFrame:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
  debuffFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
  debuffFrame:RegisterEvent("PLAYER_IN_COMBAT_CHANGED")

  CVarCallbackRegistry:RegisterCallback(
    "consolidateBuffs",
    buffFrame.OnConsolidationSettingsChanged,
    buffFrame
  )
  CVarCallbackRegistry:RegisterCallback(
    "collapseExpandBuffs",
    buffFrame.OnConsolidationSettingsChanged,
    buffFrame
  )

  buffFrame:Update()
  debuffFrame:Update()
  buffFrame:UpdateShownState()
  debuffFrame:UpdateShownState()

  PlayerBuffs.blizzardFramesDisabled = nil
end

local function EnsureRuntime()
  if PlayerBuffs.buffRoot then
    return false
  end

  CaptureBlizzardAuraOffsets()

  PlayerBuffs.activeRuntimes = {}
  PlayerBuffs.buffRoot = CreateAuraRoot("PUI_PlayerBuffContainer")
  PlayerBuffs.debuffRoot = CreateAuraRoot("PUI_PlayerDebuffContainer")
  return true
end

local function DisableRuntime()
  PlayerBuffs.runtimeEnabled = false

  if not PlayerBuffs.buffRoot then
    return
  end

  DisableAuraRuntime(PlayerBuffs.activeRuntimes.buffs)
  DisableAuraRuntime(PlayerBuffs.activeRuntimes.debuffs)
  PlayerBuffs.buffRoot:Hide()
  PlayerBuffs.debuffRoot:Hide()
end

local function PreviewAuraIconSize(kind, value)
  local runtimes = PlayerBuffs.activeRuntimes
  local runtime = runtimes and runtimes[kind]
  if not runtime or not PlayerBuffs.runtimeEnabled or InCombatLockdown() then
    return
  end

  local iconSize = value and Round(Clamp(value, 24, 64)) or runtime.iconSize
  GetRoot(kind):SetScale(iconSize / runtime.iconSize)
end

local function PreviewAuraTextSize(kind, value)
  if not PlayerBuffs.runtimeEnabled or InCombatLockdown() then
    return
  end

  local puiStyleCache = puiStyleCaches[kind]
  local size = value and Theme.ResolveFontSize(Clamp(value, 8, 32), "playerBuffs")
    or puiStyleCache.fontSize
  ns.Theme.SetRuntimeFont(playerAuraFonts[kind], puiStyleCache.fontPath, size, puiStyleCache.fontFlags)
end

local function ResolveApplyFlags(flags)
  if flags == nil then
    return true, true, true, true
  end

  if type(flags) ~= "table" then
    return false, false, false, false
  end

  local applyAll = flags.playerBuffs == true or flags.profile == true
  local applyStyle = applyAll
    or flags.playerBuffsStyle == true
    or flags.theme == true
    or flags.fonts == true
  local applyBuffSize = applyAll or flags.playerBuffsBuffSize == true
  local applyDebuffSize = applyAll or flags.playerBuffsDebuffSize == true

  return applyAll, applyStyle, applyBuffSize, applyDebuffSize
end

local function MergePendingApplyFlags(pending, flags)
  pending = pending or {}

  if flags == nil then
    pending.playerBuffs = true
    return pending
  end

  for key, value in pairs(flags) do
    if value == true then
      pending[key] = true
    end
  end

  return pending
end

function PlayerBuffs:ApplyAnchorPosition(kind)
  if not self.buffRoot then
    return
  end

  local function ApplyOne(frameKind)
    local root = GetRoot(frameKind)
    local anchor = GetAnchorDB(self.db, frameKind)
    local defaults = frameKind == "debuffs" and self.defaultDebuffOffsets or self.defaultBuffOffsets
    local x = anchor.moved and anchor.x or defaults.x
    local y = anchor.moved and anchor.y or defaults.y

    root:ClearAllPoints()
    root:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", Round(x), Round(y))
  end

  if not kind or kind == "buffs" then
    ApplyOne("buffs")
  end

  if not kind or kind == "debuffs" then
    ApplyOne("debuffs")
  end

end

function PlayerBuffs:SaveAnchorPosition(frame, key)
  local db = GetProfileDB()
  local kind = FRAME_KIND_BY_KEY[key] or "buffs"
  local anchor = GetAnchorDB(db, kind)
  local x, y = GetTopRightOffsets(frame)

  anchor.moved = true
  anchor.x = x
  anchor.y = y

  self.db = db
  self:ApplyAnchorPosition(kind)
end

function PlayerBuffs:ResetAnchorPosition(_, key)
  local kind = FRAME_KIND_BY_KEY[key] or "buffs"
  local db = GetProfileDB()
  local anchor = GetAnchorDB(db, kind)

  anchor.moved = false
  anchor.x = 0
  anchor.y = 0

  self.db = db
  self:ApplyAnchorPosition(kind)
  self:RefreshMover(kind)
end

function PlayerBuffs:RefreshMover(kind)
  if kind == "buffs" then
    FrameUtil:RefreshGhostMover(PLAYER_BUFFS_MOVER_KEY)
    return
  end

  if kind == "debuffs" then
    FrameUtil:RefreshGhostMover(PLAYER_DEBUFFS_MOVER_KEY)
    return
  end

  FrameUtil:RefreshGhostMover(PLAYER_BUFFS_MOVER_KEY)
  FrameUtil:RefreshGhostMover(PLAYER_DEBUFFS_MOVER_KEY)
end

function PlayerBuffs:EnsureMovers()
  if not self.buffRoot or self.db.enabled == false then
    return
  end

  local function RegisterAuraMover(kind, key, frameName, label)
    FrameUtil:EnsureGhostMover(key, {
      frameName = frameName,
      label = label,
      ghost = false,
      moduleKey = "playerBuffs",
      moduleLabel = "Player Buffs",
      useOverlayDrag = true,
      smartSnap = {
        family = "positionOnly",
        isRuntimeActive = function()
          return GetProfileDB().enabled ~= false
        end,
      },
      liveFrame = function()
        return GetRoot(kind)
      end,
      getSize = function(_, liveFrame)
        return liveFrame:GetSize()
      end,
      getPoint = function(_, liveFrame)
        return liveFrame:GetPoint(1)
      end,
      shouldShow = function()
        return GetProfileDB().enabled ~= false
          and ns.Flags.IsEditing
          and GetRoot(kind):IsShown()
      end,
      savePosition = function(frame, moverKey)
        PlayerBuffs:SaveAnchorPosition(frame, moverKey)
      end,
      onDragStop = function()
        PlayerBuffs:RefreshMover(kind)
      end,
      resetPosition = function(frame, moverKey)
        PlayerBuffs:ResetAnchorPosition(frame, moverKey)
      end,
      optionsSection = "PLAYER_BUFFS",
      optionsKey = kind,
      quickSettings = function()
        local db = GetProfileDB()
        local frameDB = GetAuraFrameDB(db, kind)
        return {
          ownerKey = key,
          title = label,
          description = "Live aura frame settings.",
          controls = {
            {
              type = "slider",
              label = "Icon size",
              min = 24,
              max = 64,
              step = 1,
              commitOnRelease = true,
              liveSet = function(value)
                PreviewAuraIconSize(kind, value)
              end,
              get = function() return frameDB.iconSize end,
              set = function(value)
                frameDB.iconSize = Round(Clamp(value, 24, 64))
                PlayerBuffs:ApplySettings({
                  playerBuffsBuffSize = kind == "buffs",
                  playerBuffsDebuffSize = kind == "debuffs",
                })
              end,
            },
            {
              type = "slider",
              label = "Font size",
              min = 8,
              max = 32,
              step = 1,
              commitOnRelease = true,
              liveSet = function(value) PreviewAuraTextSize(kind, value) end,
              get = function() return frameDB.textSize end,
              set = function(value)
                frameDB.textSize = Round(Clamp(value, 8, 32))
                PlayerBuffs:ApplySettings({ playerBuffsStyle = true })
              end,
            },
            {
              type = "slider",
              label = "Border thickness",
              min = 0,
              max = 8,
              step = 1,
              get = function() return frameDB.borderSize end,
              set = function(value)
                frameDB.borderSize = Round(Clamp(value, 0, 8))
                PlayerBuffs:ApplySettings({ playerBuffsStyle = true })
              end,
            },
          },
        }
      end,
    })
  end

  RegisterAuraMover("buffs", PLAYER_BUFFS_MOVER_KEY, "PUI_PlayerBuffsMover", "Player Buffs")
  RegisterAuraMover("debuffs", PLAYER_DEBUFFS_MOVER_KEY, "PUI_PlayerDebuffsMover", "Player Debuffs")
end

function PlayerBuffs:ApplyRuntimeSettings(flags)
  if self.pendingApply then
    flags = MergePendingApplyFlags(self.pendingApply, flags)
  end
  local applyAll, applyStyle, applyBuffSize, applyDebuffSize = ResolveApplyFlags(flags)

  if not applyAll and not applyStyle and not applyBuffSize and not applyDebuffSize then
    return
  end

  if InCombatLockdown() then
    self.pendingApply = MergePendingApplyFlags(self.pendingApply, flags)
    return
  end

  local db = GetProfileDB()
  self.db = db

  if db.enabled == false then
    self.pendingApply = nil
    DisableRuntime()
    RestoreBlizzardAuraFrames()
    self:RefreshMover()
    return
  end

  -- Existing aura buttons deny addon access while auras are secret.
  if self.activeRuntimes and C_Secrets.ShouldAurasBeSecret() then
    self.pendingApply = MergePendingApplyFlags(self.pendingApply, flags)
    return
  end

  self.pendingApply = nil
  local buffStyleChanged, debuffStyleChanged
  if applyStyle or puiStyleCaches.buffs.serial == 0 then
    buffStyleChanged = RefreshStyleCache(db, "buffs")
  end
  if applyStyle or puiStyleCaches.debuffs.serial == 0 then
    debuffStyleChanged = RefreshStyleCache(db, "debuffs")
  end

  local runtimeCreated = EnsureRuntime()
  DisableBlizzardAuraFrames()
  self.runtimeEnabled = true

  if runtimeCreated or applyAll or applyStyle or applyBuffSize then
    ActivateAuraRuntime("buffs")
  end

  if runtimeCreated or applyAll or applyStyle or applyDebuffSize then
    ActivateAuraRuntime("debuffs")
  end

  if applyAll then
    self:ApplyAnchorPosition()
    self:EnsureMovers()
    self:RefreshMover()
  else
    if applyBuffSize or buffStyleChanged then
      self:RefreshMover("buffs")
    end

    if applyDebuffSize or debuffStyleChanged then
      self:RefreshMover("debuffs")
    end
  end
end

function PlayerBuffs:RefreshFonts()
  local db = GetProfileDB()
  if db.enabled == false then
    return
  end

  RefreshStyleCache(db, "buffs")
  RefreshStyleCache(db, "debuffs")
end

function PlayerBuffs:UpdateUnit(event, unit)
  if (event == "UNIT_ENTERED_VEHICLE" or event == "UNIT_EXITED_VEHICLE")
    and unit ~= "player"
  then
    return
  end

  if not self.buffRoot or self.db.enabled == false then
    return
  end

  local activeUnit = GetActiveUnit()
  local buffRuntime = self.activeRuntimes.buffs
  local debuffRuntime = self.activeRuntimes.debuffs

  if buffRuntime then
    buffRuntime.container:SetUnit(activeUnit)
  end

  if debuffRuntime then
    debuffRuntime.container:SetUnit(activeUnit)
  end
end

function PlayerBuffs:OnRestrictionsChanged()
  if InCombatLockdown() then
    return
  end

  if self.pendingBlizzardRestore then
    self.pendingBlizzardRestore = nil
    self:UnregisterEvent("PLAYER_REGEN_ENABLED")
    RestoreBlizzardAuraFrames()
    return
  end

  if self.pendingApply then
    local pending = self.pendingApply
    self.pendingApply = nil
    self:ApplySettings(pending)
  end
end

function PlayerBuffs:GetOptions()
  local function GetValue(info)
    return GetProfileDB()[info[#info]]
  end

  local function BuildAuraOptions(kind, name, order)
    local function GetValue(info)
      return GetAuraFrameDB(GetProfileDB(), kind)[info[#info]]
    end
    local function SetValue(info, value)
      GetAuraFrameDB(GetProfileDB(), kind)[info[#info]] = value
      self:ApplySettings({ playerBuffsStyle = true })
    end
    return {
      type = "group", name = name, order = order, inline = true,
      arg = { puiExplicit = true },
      args = {
        iconSize = {
          type = "range", name = "Icon size", order = 10, width = "relative", relWidth = 1 / 3,
          min = 24, max = 64, step = 1,
          arg = { puiRefreshOnRelease = true, puiLivePreview = function(value) PreviewAuraIconSize(kind, value) end },
          get = GetValue, set = function(_, value)
            GetAuraFrameDB(GetProfileDB(), kind).iconSize = value
            self:ApplySettings({ playerBuffsBuffSize = kind == "buffs", playerBuffsDebuffSize = kind == "debuffs" })
          end,
        },
        borderSize = {
          type = "range", name = "Border thickness", order = 20, width = "relative", relWidth = 1 / 3,
          desc = kind == "debuffs" and "Uses Blizzard's debuff-type colors. Zero hides the border." or "Uses the UI theme border color. Zero hides the border.",
          min = 0, max = 8, step = 1, get = GetValue, set = SetValue,
        },
        textSize = {
          type = "range", name = "Font size", order = 30, width = "relative", relWidth = 1 / 3,
          min = 8, max = 32, step = 1,
          arg = { puiRefreshOnRelease = true, puiLivePreview = function(value) PreviewAuraTextSize(kind, value) end },
          get = GetValue, set = SetValue,
        },
        font = {
          type = "select", name = "Font", order = 40, width = "relative", relWidth = 1 / 2, dialogControl = "LSM30_Font",
          values = function() return ns.OptionsUtil.BuildFontValues(true) end,
          get = function() return GetAuraFrameDB(GetProfileDB(), kind).font or ns.FontDropdown.STANDARD_FONT_KEY end,
          set = function(_, value)
            GetAuraFrameDB(GetProfileDB(), kind).font = value ~= ns.FontDropdown.STANDARD_FONT_KEY and value or nil
            self:ApplySettings({ playerBuffsStyle = true })
          end,
        },
        useThemeTextColor = {
          type = "toggle", name = "Use theme text color", order = 60, width = "relative", relWidth = 1 / 2,
          desc = "Follow the UI theme text color. Turn off to choose a custom color.",
          get = function()
            return GetAuraFrameDB(GetProfileDB(), kind).textColor == nil
          end,
          set = function(_, value)
            local frameDB = GetAuraFrameDB(GetProfileDB(), kind)
            if value then
              frameDB.textColor = nil
            else
              frameDB.textColor = CopyTable(Theme.GetColors().text)
            end
            self:ApplySettings({ playerBuffsStyle = true })
          end,
        },
        textColor = {
          type = "color", name = "Text color", order = 70, width = "relative", relWidth = 1 / 2, hasAlpha = true,
          arg = { puiDisabledReason = "Uses the theme text color. Turn off Use theme text color to choose a custom color." },
          disabled = function()
            return GetAuraFrameDB(GetProfileDB(), kind).textColor == nil
          end,
          get = function()
            local color = GetAuraFrameDB(GetProfileDB(), kind).textColor or Theme.GetColors().text
            return color[1], color[2], color[3], color[4] or 1
          end,
          set = function(_, r, g, b, a)
            GetAuraFrameDB(GetProfileDB(), kind).textColor = { r, g, b, a }
            self:ApplySettings({ playerBuffsStyle = true })
          end,
        },
        fontOutline = {
          type = "select", name = "Outline", order = 50, width = "relative", relWidth = 1 / 2,
          values = Theme.GetOutlineList(), get = GetValue, set = SetValue,
        },
      },
    }
  end

  return {
    type = "group",
    name = "Player Buffs",
    args = {
      addon = Addon:GetPlayerBuffsAddonControl(),
      general = {
        type = "group",
        name = "Player buffs",
        order = 10,
        inline = true,
        args = {
          enabled = {
            type = "toggle",
            name = "Enable buffs and debuffs",
            order = 10,
            get = GetValue,
            set = function(_, value)
              local db = GetProfileDB()
              local enabled = value == true
              local previous = db.enabled == true

              if enabled == previous then
                return
              end

              local function RevertEnabled()
                db.enabled = previous
                ns.OptionsLifecycle.RefreshModel({ "PLAYER_BUFFS" })
              end

              db.enabled = enabled

              Addon:PUI_ConfirmAction({
                title = "Reload required",
                text = "Changing Player Buffs requires a reload.\n\nReload now?",
                yesText = "Reload",
                noText = "Cancel",
                onYes = function()
                  if InCombatLockdown() then
                    RevertEnabled()
                    Addon:Print("|cffff4444[PUI]|r Cannot reload while in combat.")
                    return
                  end

                  ReloadUI()
                end,
                onNo = RevertEnabled,
              })
            end,
          },
        },
      },
      buffs = BuildAuraOptions("buffs", "Buffs", 20),
      debuffs = BuildAuraOptions("debuffs", "Debuffs", 30),
    },
  }
end

function PlayerBuffs:OnInitialize()
  GetProfileDB()

  Addon:RegisterOptionsSection("PLAYER_BUFFS", function()
    return PlayerBuffs
  end, 32, "Player Buffs", nil, {
    preview = false,
  })
end

function PlayerBuffs:StartRuntime()
  local db = GetProfileDB()
  self.db = db
  self.pendingBlizzardRestore = nil

  if db.enabled == false then
    return
  end

  self:RegisterEvent("PLAYER_REGEN_ENABLED", "OnRestrictionsChanged")
  self:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED", "OnRestrictionsChanged")
  self:RegisterEvent("PLAYER_ENTERING_WORLD", "UpdateUnit")
  self:RegisterEvent("UNIT_ENTERED_VEHICLE", "UpdateUnit")
  self:RegisterEvent("UNIT_EXITED_VEHICLE", "UpdateUnit")
  self:ApplySettings({ playerBuffs = true })
end

function PlayerBuffs:ApplySettings(flags)
  QueuedSettings = MergePendingApplyFlags(QueuedSettings, flags)
  PlayerBuffsHost:Show()
end

function PlayerBuffs:OnEnable()
  StartPending = true
  PlayerBuffsHost:RegisterEvent("PLAYER_ENTERING_WORLD")
  PlayerBuffsHost:Show()
end

local function FlushPlayerBuffs()
  PlayerBuffsHost:Hide()
  PlayerBuffsHost:UnregisterAllEvents()
  if StartPending then
    StartPending = false
    PlayerBuffs:StartRuntime()
  end
  if QueuedSettings then
    local flags = QueuedSettings
    QueuedSettings = nil
    PlayerBuffs:ApplyRuntimeSettings(flags)
  end
  if not StartPending and not QueuedSettings then PlayerBuffsHost:Hide() end
end
PlayerBuffsHost:SetScript("OnUpdate", FlushPlayerBuffs)
PlayerBuffsHost:SetScript("OnEvent", FlushPlayerBuffs)

function PlayerBuffs:OnDisable()
  StartPending = false
  QueuedSettings = nil
  self.pendingApply = nil
  PlayerBuffsHost:Hide()
  PlayerBuffsHost:UnregisterAllEvents()
  self:UnregisterAllEvents()
  DisableRuntime()

  if InCombatLockdown() then
    self.pendingBlizzardRestore = true
    self:RegisterEvent("PLAYER_REGEN_ENABLED", "OnRestrictionsChanged")
  else
    RestoreBlizzardAuraFrames()
  end

  self:RefreshMover()
end



  CopyTable = P:Def("CopyTable", CopyTable)
  MergeDefaults = P:Def("MergeDefaults", MergeDefaults)
  Clamp = P:Def("Clamp", Clamp)
  Round = P:Def("Round", Round)
  GetProfileDB = P:Def("GetProfileDB", GetProfileDB)
  GetAuraFrameDB = P:Def("GetAuraFrameDB", GetAuraFrameDB)
  GetAnchorDB = P:Def("GetAnchorDB", GetAnchorDB)
  GetTopRightOffsets = P:Def("GetTopRightOffsets", GetTopRightOffsets)
  GetActiveUnit = P:Def("GetActiveUnit", GetActiveUnit)
  GetRoot = P:Def("GetRoot", GetRoot)
  GetMaximumFrameCount = P:Def("GetMaximumFrameCount", GetMaximumFrameCount)
  GetDisplayMetrics = P:Def("GetDisplayMetrics", GetDisplayMetrics)
  GetFontFlags = P:Def("GetFontFlags", GetFontFlags)
  GetThemeStyleColors = P:Def("GetThemeStyleColors", GetThemeStyleColors)
  ApplyFontObject = P:Def("ApplyFontObject", ApplyFontObject)
  RefreshStyleCache = P:Def("RefreshStyleCache", RefreshStyleCache)
  GetButtonParts = P:Def("GetButtonParts", GetButtonParts)
  ApplyAuraButtonBorder = P:Def("ApplyAuraButtonBorder", ApplyAuraButtonBorder)
  SizeAuraButton = P:Def("SizeAuraButton", SizeAuraButton)
  BuildGroupLayout = P:Def("BuildGroupLayout", BuildGroupLayout)
  InitializeAuraButton = P:Def("InitializeAuraButton", InitializeAuraButton)
  CreateAuraRoot = P:Def("CreateAuraRoot", CreateAuraRoot)
  CreateAuraRuntime = P:Def("CreateAuraRuntime", CreateAuraRuntime)
  UpdateAuraRuntime = P:Def("UpdateAuraRuntime", UpdateAuraRuntime)
  DisableAuraRuntime = P:Def("DisableAuraRuntime", DisableAuraRuntime)
  ActivateAuraRuntime = P:Def("ActivateAuraRuntime", ActivateAuraRuntime)
  CaptureBlizzardAuraOffsets = P:Def("CaptureBlizzardAuraOffsets", CaptureBlizzardAuraOffsets)
  DisableBlizzardAuraFrames = P:Def("DisableBlizzardAuraFrames", DisableBlizzardAuraFrames)
  RestoreBlizzardAuraFrames = P:Def("RestoreBlizzardAuraFrames", RestoreBlizzardAuraFrames)
  EnsureRuntime = P:Def("EnsureRuntime", EnsureRuntime)
  DisableRuntime = P:Def("DisableRuntime", DisableRuntime)
  PreviewAuraIconSize = P:Def("PreviewAuraIconSize", PreviewAuraIconSize)
  PreviewAuraTextSize = P:Def("PreviewAuraTextSize", PreviewAuraTextSize)
  ResolveApplyFlags = P:Def("ResolveApplyFlags", ResolveApplyFlags)
  MergePendingApplyFlags = P:Def("MergePendingApplyFlags", MergePendingApplyFlags)
  PlayerBuffs.ApplyAnchorPosition = P:Def("PlayerBuffs.ApplyAnchorPosition", PlayerBuffs.ApplyAnchorPosition)
  PlayerBuffs.SaveAnchorPosition = P:Def("PlayerBuffs.SaveAnchorPosition", PlayerBuffs.SaveAnchorPosition)
  PlayerBuffs.ResetAnchorPosition = P:Def("PlayerBuffs.ResetAnchorPosition", PlayerBuffs.ResetAnchorPosition)
  PlayerBuffs.RefreshMover = P:Def("PlayerBuffs.RefreshMover", PlayerBuffs.RefreshMover)
  PlayerBuffs.EnsureMovers = P:Def("PlayerBuffs.EnsureMovers", PlayerBuffs.EnsureMovers)
  PlayerBuffs.ApplySettings = P:Def("PlayerBuffs.ApplySettings", PlayerBuffs.ApplySettings)
  PlayerBuffs.ApplyRuntimeSettings = P:Def("PlayerBuffs.ApplyRuntimeSettings", PlayerBuffs.ApplyRuntimeSettings)
  PlayerBuffs.StartRuntime = P:Def("PlayerBuffs.StartRuntime", PlayerBuffs.StartRuntime)
  PlayerBuffs.RefreshFonts = P:Def("PlayerBuffs.RefreshFonts", PlayerBuffs.RefreshFonts)
  PlayerBuffs.UpdateUnit = P:Def("PlayerBuffs.UpdateUnit", PlayerBuffs.UpdateUnit)
  PlayerBuffs.OnRestrictionsChanged = P:Def("PlayerBuffs.OnRestrictionsChanged", PlayerBuffs.OnRestrictionsChanged)
  PlayerBuffs.GetOptions = P:Def("PlayerBuffs.GetOptions", PlayerBuffs.GetOptions)
  PlayerBuffs.OnInitialize = P:Def("PlayerBuffs.OnInitialize", PlayerBuffs.OnInitialize)
  PlayerBuffs.OnEnable = P:Def("PlayerBuffs.OnEnable", PlayerBuffs.OnEnable)
  PlayerBuffs.OnDisable = P:Def("PlayerBuffs.OnDisable", PlayerBuffs.OnDisable)

_G.PleebUIAPI:RegisterPlugin("PleebUI_PlayerBuffs", {
  name = "Player Buffs",
}):RegisterEditModeParticipant("runtime", {
  order = 150,
  onChanged = function(enable)
    if enable then
      PlayerBuffs:EnsureMovers()
    end
  end,
})
