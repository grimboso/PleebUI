local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local Addon = ns.Addon
local FrameUtil = ns.FrameUtil
local IconSkin = ns.IconSkin
local Theme = ns.Theme
local Pixel = ns.Pixel
local FrameScale = ns.FrameScale

local ActionBar = Addon:NewModule("ActionBar", "NumyAceEvent-3.0")
ns.Modules.ActionBar = ActionBar
ActionBar.db = Addon.ActionBarsDB

local Core = {}
ns.ActionBarsCore = Core

local P = select(1, ns.Pleebug:DropIn(Core))
Core.LibKeyBound = LibStub("LibKeyBound-1.0")
Core.subsystems = {}
Core.subsystemOrder = {}
Core.bars = {}
Core.alphaBars = {}
Core.skinCache = {}
Core.skinVersion = 0
Core.pendingRefreshFlags = {}
Core.pendingSubsystemRefreshes = {}
Core.frameUpdateOwners = {}
Core.pendingFrameUpdates = {}
Core.pendingCooldownStyles = setmetatable({}, { __mode = "k" })
Core.equippedBorderButtons = setmetatable({}, { __mode = "k" })

local CreateFrame = CreateFrame
local InCombatLockdown = InCombatLockdown
local RegisterStateDriver = RegisterStateDriver
local UnregisterStateDriver = UnregisterStateDriver
local ClearOverrideBindings = ClearOverrideBindings
local SetOverrideBindingClick = SetOverrideBindingClick
local GetBindingKey = GetBindingKey
local GetBindingText = GetBindingText
local SetBinding = SetBinding
local SetCVar = SetCVar
local GetCVar = GetCVar
local pairs = pairs
local ipairs = ipairs
local next = next
local select = select
local type = type
local tostring = tostring
local math_floor = math.floor
local math_max = math.max
local unpack = unpack

local Round = Pixel.Round

local PADDING_X = 4
local PADDING_Y = 4
local CHARGE_SWIPE_COLOR = { 0, 0, 0, 0.4 }
local OUT_OF_RANGE_COLOR = { RED_FONT_COLOR:GetRGB() }
local EQUIPPED_BORDER_OUTER_ALPHA = 1
local EQUIPPED_BORDER_INNER_ALPHA = 0.5

local STANDARD_BAR_KEYS = {
  ["1"] = true,
  ["2"] = true,
  ["3"] = true,
  ["4"] = true,
  ["5"] = true,
  ["6"] = true,
  ["7"] = true,
  ["8"] = true,
  ["9"] = true,
  ["10"] = true,
  ["11"] = true,
  ["12"] = true,
}

local SPECIAL_BAR_SIZES = {
  pet = 17,
  stance = 23,
  vehicleExit = 36,
}

-- The settings pages and the Edit Mode quick settings build every appearance setting from this list.
-- quickName is used in Edit Mode, where the group heading is missing.
Core.SKIN_FIELDS = {
  iconSize = { type = "range", name = "Button size", min = 16, specialMin = 8, max = 96, step = 1, flags = { layout = true } },
  iconSpacing = { type = "range", name = "Button spacing", desc = "Space between buttons and rows.", min = 0, max = 16, step = 1, flags = { layout = true } },
  iconsPerRow = { type = "range", name = "Buttons per row", min = 1, max = 12, petMax = 10, step = 1, flags = { layout = true } },
  iconsPerBar = { type = "range", name = "Buttons per bar", min = 1, max = 12, step = 1, flags = { layout = true } },
  borderSize = { type = "range", name = "Thickness", quickName = "Border size", min = 0, max = 10, step = 1, flags = { skin = true } },
  borderColor = { type = "color", name = "Color", flags = { skin = true } },
  showBarBackground = { type = "toggle", name = "Show backdrop", desc = "Adds padding around the buttons. Turn off to snap bars directly together.", flags = { backdrop = true } },
  frameBgColor = { type = "color", name = "Backdrop color", flags = { skin = true } },
  frameBorderSize = { type = "range", name = "Backdrop border size", min = 0, max = 10, step = 1, flags = { skin = true } },
  frameBorderColor = { type = "color", name = "Backdrop border color", flags = { skin = true } },
  alpha = {
    type = "range", name = "Opacity", desc = "How visible this bar is normally.", sharedDesc = "How visible the bars are normally.",
    min = 0, max = 1, step = 0.05, isPercent = true, flags = { alpha = true },
  },
  fadeOutEnabled = {
    type = "toggle", name = "Show on mouseover", desc = "Fade this bar until you move the mouse over it.",
    sharedDesc = "Fade the bars until you move the mouse over them.", flags = { alpha = true },
  },
  fadeOutAlpha = {
    type = "range", name = "Fade-out opacity", desc = "How visible this bar is while faded.", sharedDesc = "How visible the bars are while faded.",
    min = 0, max = 1, step = 0.05, isPercent = true, flags = { alpha = true },
  },
  fadeOutDuration = { type = "range", name = "Fade-out time (seconds)", desc = "How long the fade-out takes.", min = 0, max = 10, step = 0.5, flags = { alpha = true } },
  showHotkeyText = { type = "toggle", name = "Show text", quickName = "Show keybinds", flags = { text = { hotkey = { visibility = true } } } },
  hotkeyFontSize = { type = "range", name = "Font size", quickName = "Keybind font size", min = 6, max = 36, step = 1, flags = { text = { hotkey = { font = true } } } },
  showMacroText = { type = "toggle", name = "Show text", quickName = "Show macro text", flags = { text = { macro = { visibility = true } } } },
  macroFontSize = { type = "range", name = "Font size", quickName = "Macro font size", min = 6, max = 36, step = 1, flags = { text = { macro = { font = true } } } },
  showChargeText = { type = "toggle", name = "Show text", quickName = "Show counts", flags = { text = { charge = { visibility = true } } } },
  chargeFontSize = { type = "range", name = "Font size", quickName = "Count font size", min = 6, max = 36, step = 1, flags = { text = { charge = { font = true } } } },
  showCooldownText = { type = "toggle", name = "Show text", quickName = "Show countdown", flags = { text = { cooldown = { visibility = true } } } },
  cooldownFontSize = { type = "range", name = "Font size", quickName = "Countdown font size", min = 6, max = 36, step = 1, flags = { text = { cooldown = { font = true } } } },
}

Core.TEXT_VISIBILITY_FIELDS = {
  hotkey = "showHotkeyText",
  macro = "showMacroText",
  charge = "showChargeText",
  cooldown = "showCooldownText",
}

local FLYOUT_DIRECTIONS = {
  UP = true,
  DOWN = true,
  LEFT = true,
  RIGHT = true,
}

local TOOLTIP_MODES = {
  enabled = true,
  nocombat = true,
  disabled = true,
}

local BLIZZARD_MULTI_BAR_FRAMES = {
  "MultiBarBottomLeft",
  "MultiBarBottomRight",
  "MultiBarRight",
  "MultiBarLeft",
  "MultiBar5",
  "MultiBar6",
  "MultiBar7",
}

local BLIZZARD_SPECIAL_BAR_FRAMES = {
  "PetActionBar",
  "StanceBar",
  "PossessActionBar",
}

local BLIZZARD_ACTION_BUTTON_PREFIXES = {
  "ActionButton",
  "MultiBarBottomLeftButton",
  "MultiBarBottomRightButton",
  "MultiBarRightButton",
  "MultiBarLeftButton",
  "MultiBar5Button",
  "MultiBar6Button",
  "MultiBar7Button",
}

-- PleebUI owns the replacement action buttons, the possess page, and optional custom override and vehicle pages.
-- Extra Action, Zone Ability, and Vehicle Exit remain live for SpecialActionBar.
local BLIZZARD_ACTION_BAR_HIDER = CreateFrame("Frame", nil, UIParent)
BLIZZARD_ACTION_BAR_HIDER:Hide()

local Clamp = ns.Util.Clamp

local function NormalizeFlyoutDirection(direction)
  return FLYOUT_DIRECTIONS[direction] and direction or "UP"
end

local function NormalizeTooltipMode(mode)
  return TOOLTIP_MODES[mode] and mode or "enabled"
end

function Core:ShouldShowActionTooltip()
  if self.tooltipMode == "disabled" then
    return false
  end
  return self.tooltipMode ~= "nocombat" or not InCombatLockdown()
end

local CopyColor = ns.Util.CopyColor

local function PickField(useCustom, customSkin, baseSkin, field)
  if useCustom and customSkin[field] ~= nil then
    return customSkin[field]
  end
  return baseSkin[field]
end

local function PickFontFace(useCustom, customSkin, baseSkin, prefix)
  local face = PickField(useCustom, customSkin, baseSkin, prefix .. "FontFace")
  local useGlobal = PickField(useCustom, customSkin, baseSkin, prefix .. "UseGlobalFont")

  if useGlobal == nil then
    useGlobal = not (type(face) == "string" and face ~= "")
  end

  if useGlobal then
    return nil
  end

  return face
end

function Core:GetDB()
  return ActionBar.db.profile
end

function Core:PrepareProfile()
  local db = self:GetDB()

  for barNumber = 1, 12 do
    local barDB = db.bars[tostring(barNumber)]
    barDB.buttonOffset = math_floor(Clamp(barDB.buttonOffset, 0, 11))
    barDB.flyoutDirection = NormalizeFlyoutDirection(barDB.flyoutDirection)
    if type(barDB.visibility) ~= "table" then
      barDB.visibility = {}
    end
  end
  db.bars.pet.buttonCount = Clamp(db.bars.pet.buttonCount, 1, 10)
  db.tooltipMode = NormalizeTooltipMode(db.tooltipMode)

  self:RefreshRuntimeSettings()
end

function Core:RefreshRuntimeSettings()
  local db = self:GetDB()
  self.lockActionBars = db.lockActionBars ~= false
  self.castOnKeyDown = db.castOnKeyDown ~= false
  self.alwaysShowGrid = db.alwaysShowGrid ~= false
  self.procGlowOnCooldown = db.procGlowOnCooldown == true
  self.countdownForCooldowns = db.countdownForCooldowns ~= false
  self.spellUIForceAlpha = db.spellUIForceAlpha == true
  self.tooltipMode = db.tooltipMode
  self.useBlizzardVehicleUI = db.useBlizzardVehicleUI == true
end

function Core:InvalidateCaches(flags)
  if flags.full or flags.layout or flags.skin or flags.fonts or flags.alpha or flags.text or flags.backdrop then
    self.skinCache = {}
  end

  if flags.full or flags.skin or flags.fonts then
    self.skinVersion = self.skinVersion + 1
  end
end

function Core:InvalidateBarCache(barKey, flags)
  if flags.full or flags.layout or flags.skin or flags.fonts or flags.alpha or flags.text or flags.backdrop then
    self.skinCache[barKey] = nil
  end

  if flags.full or flags.skin or flags.fonts then
    self.skinVersion = self.skinVersion + 1
  end
end

function Core:GetEffectiveSkin(barKey)
  local cached = self.skinCache[barKey]
  if cached then
    return cached
  end

  local db = self:GetDB()
  local base = db.skin
  local override = db.overrides[barKey]
  local custom = override and override.skin
  local useCustom = custom and override.useCustom == true
  local skin = {}

  skin.iconSize = Round(PickField(useCustom, custom, base, "iconSize"))
  skin.iconSpacing = Round(PickField(useCustom, custom, base, "iconSpacing"))
  skin.iconsPerRow = Clamp(PickField(useCustom, custom, base, "iconsPerRow"), 1, 12)
  skin.iconsPerBar = math_floor(Clamp(PickField(useCustom, custom, base, "iconsPerBar"), 1, 12) + 0.5)

  skin.borderSize = PickField(useCustom, custom, base, "borderSize")
  skin.borderColor = CopyColor(PickField(useCustom, custom, base, "borderColor"))

  skin.frameBorderSize = PickField(useCustom, custom, base, "frameBorderSize")
  skin.frameBorderColor = CopyColor(PickField(useCustom, custom, base, "frameBorderColor"))
  skin.frameBgColor = CopyColor(PickField(useCustom, custom, base, "frameBgColor"))
  skin.showBarBackground = PickField(useCustom, custom, base, "showBarBackground") ~= false

  skin.fontSize = PickField(useCustom, custom, base, "fontSize")
  skin.fontOutline = PickField(useCustom, custom, base, "fontOutline")
  skin.fontColor = CopyColor(PickField(useCustom, custom, base, "fontColor"))

  skin.hotkeyFontFace = PickFontFace(useCustom, custom, base, "hotkey")
  skin.hotkeyFontSize = PickField(useCustom, custom, base, "hotkeyFontSize")
  skin.hotkeyFontOutline = PickField(useCustom, custom, base, "hotkeyFontOutline") or skin.fontOutline
  skin.hotkeyFontColor = CopyColor(PickField(useCustom, custom, base, "hotkeyFontColor"), skin.fontColor)

  skin.macroFontFace = PickFontFace(useCustom, custom, base, "macro")
  skin.macroFontSize = PickField(useCustom, custom, base, "macroFontSize")
  skin.macroFontOutline = PickField(useCustom, custom, base, "macroFontOutline") or skin.fontOutline
  skin.macroFontColor = CopyColor(PickField(useCustom, custom, base, "macroFontColor"), skin.fontColor)

  skin.chargeFontFace = PickFontFace(useCustom, custom, base, "charge")
  skin.chargeFontSize = PickField(useCustom, custom, base, "chargeFontSize")
  skin.chargeFontOutline = PickField(useCustom, custom, base, "chargeFontOutline") or skin.fontOutline
  skin.chargeFontColor = CopyColor(PickField(useCustom, custom, base, "chargeFontColor"), skin.fontColor)

  skin.cooldownFontFace = PickFontFace(useCustom, custom, base, "cooldown")
  skin.cooldownFontSize = PickField(useCustom, custom, base, "cooldownFontSize")
  skin.cooldownFontOutline = PickField(useCustom, custom, base, "cooldownFontOutline") or skin.fontOutline
  skin.cooldownFontColor = CopyColor(PickField(useCustom, custom, base, "cooldownFontColor"), skin.fontColor)

  skin.showCooldownText = PickField(useCustom, custom, base, "showCooldownText") ~= false
  skin.showHotkeyText = PickField(useCustom, custom, base, "showHotkeyText") ~= false
  skin.showMacroText = PickField(useCustom, custom, base, "showMacroText") ~= false
  skin.showChargeText = PickField(useCustom, custom, base, "showChargeText") ~= false

  skin.alpha = Clamp(PickField(useCustom, custom, base, "alpha"), 0, 1)
  skin.fadeOutAlpha = Clamp(PickField(useCustom, custom, base, "fadeOutAlpha"), 0, 1)
  skin.fadeOutEnabled = PickField(useCustom, custom, base, "fadeOutEnabled") == true
  skin.fadeOutDuration = Clamp(PickField(useCustom, custom, base, "fadeOutDuration"), 0, 10)
  skin.version = self.skinVersion

  self.skinCache[barKey] = skin
  return skin
end

function Core:GetSpecialSkin(barKey, defaultSize)
  local skin = self:GetEffectiveSkin(barKey)
  local override = self:GetDB().overrides[barKey]

  if not (override and override.useCustom == true and override.skin and override.skin.iconSize) then
    skin.iconSize = Round(defaultSize or SPECIAL_BAR_SIZES[barKey])
  end

  return skin
end

-- barKey may be "shared", which has no overrides and returns the shared appearance.
function Core:GetBarSkin(barKey)
  if SPECIAL_BAR_SIZES[barKey] then
    return self:GetSpecialSkin(barKey)
  end
  return self:GetEffectiveSkin(barKey)
end

function Core:GetSkinFieldRange(field, barKey)
  local definition = self.SKIN_FIELDS[field]
  local minimum = SPECIAL_BAR_SIZES[barKey] and definition.specialMin or definition.min
  local maximum = barKey == "pet" and definition.petMax or definition.max
  return minimum, maximum
end

local function HideRegion(region)
  if not region then return end
  region:Hide()
  region:SetAlpha(0)
end

local function StyleButtonStateTexture(texture, icon, red, green, blue, alpha)
  if not texture then return end

  texture:SetColorTexture(red, green, blue, alpha)
  texture:ClearAllPoints()
  texture:SetAllPoints(icon)
  texture:SetBlendMode("ADD")
end

local function StyleButtonStateTextures(button, icon)
  if button.__puiActionBarStateTexturesStyled then
    return
  end

  button.__puiActionBarStateTexturesStyled = true

  StyleButtonStateTexture(button:GetPushedTexture(), icon, 0.9, 0.8, 0.1, 0.3)
  StyleButtonStateTexture(button:GetHighlightTexture(), icon, 1, 1, 1, 0.3)
  if button.__puiActionBarManaged then
    StyleButtonStateTexture(button.Flash, icon, 1, 0.08, 0.08, 0.55)
    HideRegion(button:GetCheckedTexture())
    local border = CreateFrame("Frame", nil, button, "BackdropTemplate")
    border:SetFrameLevel(button:GetFrameLevel() + 11)
    border:SetAllPoints(icon)
    border:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 3 })
    border:SetBackdropBorderColor(1, 0.78, 0.15, 1)
    border:SetShown(button:GetChecked())
    button.__puiCheckedBorder = border
  elseif button:IsObjectType("CheckButton") then
    StyleButtonStateTexture(button:GetCheckedTexture(), icon, 1, 1, 1, 0.3)
  end
end

local function CreateEquippedBorderEdge(parent, alpha)
  local edge = parent:CreateTexture(nil, "OVERLAY")
  Pixel.SetColorTexture(edge, 0, 1, 0, alpha)
  return edge
end

local function LayoutEquippedBorderRing(edges, anchor, inset, edgeSize)
  local sideInset = inset + edgeSize

  edges.top:ClearAllPoints()
  edges.top:SetPoint("TOPLEFT", anchor, "TOPLEFT", inset, -inset)
  edges.top:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", -inset, -inset)
  edges.top:SetHeight(edgeSize)

  edges.bottom:ClearAllPoints()
  edges.bottom:SetPoint("BOTTOMLEFT", anchor, "BOTTOMLEFT", inset, inset)
  edges.bottom:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", -inset, inset)
  edges.bottom:SetHeight(edgeSize)

  edges.left:ClearAllPoints()
  edges.left:SetPoint("TOPLEFT", anchor, "TOPLEFT", inset, -sideInset)
  edges.left:SetPoint("BOTTOMLEFT", anchor, "BOTTOMLEFT", inset, sideInset)
  edges.left:SetWidth(edgeSize)

  edges.right:ClearAllPoints()
  edges.right:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", -inset, -sideInset)
  edges.right:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", -inset, sideInset)
  edges.right:SetWidth(edgeSize)
end

local function EnsureEquippedBorderVisual(button, icon)
  local visual = button.__puiActionBarEquippedBorder
  if visual then
    return visual
  end

  local frame = CreateFrame("Frame", nil, button)
  frame:SetFrameLevel(button:GetFrameLevel() + 10)
  frame:EnableMouse(false)
  frame:SetAllPoints(icon)
  frame:Hide()

  visual = {
    frame = frame,
    outer = {
      top = CreateEquippedBorderEdge(frame, EQUIPPED_BORDER_OUTER_ALPHA),
      bottom = CreateEquippedBorderEdge(frame, EQUIPPED_BORDER_OUTER_ALPHA),
      left = CreateEquippedBorderEdge(frame, EQUIPPED_BORDER_OUTER_ALPHA),
      right = CreateEquippedBorderEdge(frame, EQUIPPED_BORDER_OUTER_ALPHA),
    },
    inner = {
      top = CreateEquippedBorderEdge(frame, EQUIPPED_BORDER_INNER_ALPHA),
      bottom = CreateEquippedBorderEdge(frame, EQUIPPED_BORDER_INNER_ALPHA),
      left = CreateEquippedBorderEdge(frame, EQUIPPED_BORDER_INNER_ALPHA),
      right = CreateEquippedBorderEdge(frame, EQUIPPED_BORDER_INNER_ALPHA),
    },
  }

  button.__puiActionBarEquippedBorder = visual
  return visual
end

local function LayoutEquippedBorderVisual(button)
  local visual = button.__puiActionBarEquippedBorder
  if not visual then
    return
  end

  local onePixel = Pixel.GetOnePixel()
  if visual.onePixel == onePixel then
    return
  end

  visual.onePixel = onePixel
  LayoutEquippedBorderRing(visual.outer, visual.frame, 0, onePixel)
  LayoutEquippedBorderRing(visual.inner, visual.frame, onePixel, onePixel)
end

local function ManagedEquippedBorderShown(border)
  border:SetAlpha(0)
  local visual = Core.equippedBorderButtons[border].__puiActionBarEquippedBorder
  if visual then
    visual.frame:Show()
  end
end

local function ManagedEquippedBorderHidden(border)
  local visual = Core.equippedBorderButtons[border].__puiActionBarEquippedBorder
  if visual then
    visual.frame:Hide()
  end
end

local function StyleManagedEquippedBorder(button, icon)
  local border = button.Border

  if not button.__puiActionBarEquippedBorderStyled then
    Core.equippedBorderButtons[border] = button
    hooksecurefunc(border, "Show", ManagedEquippedBorderShown)
    hooksecurefunc(border, "Hide", ManagedEquippedBorderHidden)
    button.__puiActionBarEquippedBorderStyled = true
  end

  border:SetAlpha(0)

  if button.__puiActionBarEquippedBorder then
    LayoutEquippedBorderVisual(button)
  elseif border:IsShown() and not InCombatLockdown() then
    EnsureEquippedBorderVisual(button, icon)
    LayoutEquippedBorderVisual(button)
  end

  if border:IsShown() then
    ManagedEquippedBorderShown(border)
  end
end

local TEXT_REGIONS = {
  hotkey = { region = "HotKey", point = "TOPRIGHT", x = -2, y = -2 },
  charge = { region = "Count", point = "BOTTOMRIGHT", x = -2, y = 2 },
  macro = { region = "Name", point = "BOTTOM", x = 0, y = 2 },
}

function Core:ApplyTextColor(button, skin, role)
  local text = button[TEXT_REGIONS[role].region]
  local color = skin[role .. "FontColor"]
  if role == "hotkey" and button.__puiOutOfRange then
    color = OUT_OF_RANGE_COLOR
  end
  text:SetTextColor(unpack(color))
  text:SetAlpha(skin[self.TEXT_VISIBILITY_FIELDS[role]] and 1 or 0)
end

function Core:ApplyAuxiliaryFonts(button, skin, changes)
  for role, definition in pairs(TEXT_REGIONS) do
    local change = changes and changes[role]
    local text = button[definition.region]
    if text and (not changes or change) then
      if not changes or change.font then
        Theme.SetRuntimeFont(text, ns.OptionsUtil.FetchFontPath(skin[role .. "FontFace"]),
          Theme.ResolveFontSize(Clamp(skin[role .. "FontSize"], 6, 72), "actionBars"), skin[role .. "FontOutline"])
        self:ApplyTextColor(button, skin, role)
      elseif change.visibility then
        text:SetAlpha(skin[self.TEXT_VISIBILITY_FIELDS[role]] and 1 or 0)
      end
      if not changes then
        text:ClearAllPoints()
        text:SetPoint(definition.point, button, definition.point, definition.x, definition.y)
      end
    end
  end
end

function Core:QueueCooldownFont(cooldown, skin)
  if cooldown and not cooldown:IsForbidden() and skin.showCooldownText then
    IconSkin.QueueCooldownText(cooldown, {
      font = skin.cooldownFontFace,
      size = Clamp(skin.cooldownFontSize, 6, 72),
      flags = skin.cooldownFontOutline,
      color = skin.cooldownFontColor,
      scope = "actionBars",
    })
  end
end

function Core:RefreshOptionState(flags, barKey)
  for _, bar in pairs(self.bars) do
    local key = bar.dbKey
    if (not barKey or key == barKey) and (STANDARD_BAR_KEYS[key] or key == "pet" or key == "stance") then
      local skin = self:GetBarSkin(key)
      if flags.backdrop then
        if STANDARD_BAR_KEYS[key] then self.subsystems.standard:RefreshLayout(key)
        elseif key == "pet" then self.subsystems.pet:RefreshLayout()
        else self.subsystems.stance:RefreshLayout() end
        self:ApplyBackdrop(bar, skin)
      end
      for _, button in ipairs(bar.buttons) do
        if flags.text then
          self:ApplyAuxiliaryFonts(button, skin, flags.text)
          local cooldown = flags.text.cooldown
          if cooldown then
            if cooldown.font or cooldown.visibility then
              self:QueueCooldownFont(button.cooldown, skin)
              self:QueueCooldownFont(button.chargeCooldown, skin)
            end
            self:ApplyButtonCooldownAppearance(button, skin)
          end
          button.__puiActionBarSkin = skin
        end
        if STANDARD_BAR_KEYS[key] then
          if flags.buttonLock then button:SetAttribute("buttonlock", self.lockActionBars) end
          if flags.keyDown then button:SetAttribute("pui-cast-on-down", self.castOnKeyDown) end
          if flags.grid and button.__puiActionActive and button.__puiHasAction ~= true then
            button:SetAlpha((self.alwaysShowGrid or self.actionGridShown) and 1 or 0)
          end
        end
      end
    end
  end
  if flags.text and (not barKey or barKey == "1") then
    local skin = self:GetEffectiveSkin("1")
    for button in pairs(self.subsystems.standard.skinnedFlyoutButtons) do
      self:ApplyAuxiliaryFonts(button, skin, flags.text)
      if flags.text.cooldown then
        self:QueueCooldownFont(button.cooldown, skin)
        self:ApplyButtonCooldownAppearance(button, skin)
      end
      button.__puiActionBarSkin = skin
    end
  end
  if flags.grid or flags.buttonLock or flags.petCooldowns then
    local pet = self.subsystems.pet
    pet:LoadRuntimeConfig()
    if flags.grid then pet:UpdateUsability() end
    if flags.petCooldowns then
      if pet.showCooldowns then pet:UpdateCooldowns() else pet:ClearCooldowns() end
    end
  end
  if flags.spellUI then self:UpdateSpellUIVisibility() end
end

function Core:ApplyCooldownAppearance(cooldown, skin, hideNumbers, swipeColor)
  if not cooldown or cooldown:IsForbidden() then
    return
  end

  local version = skin.version
  local needsStyle = cooldown.__puiActionBarStyleVersion ~= version
  local needsDrawSwipe = cooldown.__puiActionBarDrawSwipe ~= true
  local needsSwipeColor = swipeColor
    and cooldown.__puiActionBarSwipeColor ~= swipeColor
  local needsHideNumbers = cooldown.__puiActionBarHideNumbers ~= hideNumbers

  if needsHideNumbers then
    cooldown:SetHideCountdownNumbers(hideNumbers)
    cooldown.__puiActionBarHideNumbers = hideNumbers
  end

  if not needsStyle and not needsDrawSwipe and not needsSwipeColor then
    return
  end

  if InCombatLockdown() and (cooldown:IsProtected() or cooldown:GetParent():IsProtected()) then
    self:QueueCooldownStyle(cooldown, skin, hideNumbers, swipeColor)
    return
  end

  if needsStyle then
    IconSkin.SquareCooldown(cooldown)
    if hideNumbers then
      cooldown:SetHideCountdownNumbers(true)
    end

    self:QueueCooldownFont(cooldown, skin)

    cooldown.__puiActionBarStyleVersion = version
  end

  if needsDrawSwipe then
    cooldown.__puiActionBarDrawSwipe = true
    cooldown:SetDrawSwipe(true)
  end

  if needsSwipeColor then
    cooldown.__puiActionBarSwipeColor = swipeColor
    cooldown:SetSwipeColor(unpack(swipeColor))
  end

end

function Core:ApplyButtonCooldownAppearance(button, skin)
  local hideNumbers = not skin.showCooldownText
  self:ApplyCooldownAppearance(button.cooldown, skin, hideNumbers)
  self:ApplyCooldownAppearance(button.chargeCooldown, skin, hideNumbers, CHARGE_SWIPE_COLOR)
  self:ApplyCooldownAppearance(button.lossOfControlCooldown, skin, true)
end

function Core:ApplyButtonAppearance(button, skin)
  local icon = button.icon

  if not button.__puiActionBarStripped then
    button.__puiActionBarStripped = true

    HideRegion(button.SlotBackground)
    HideRegion(button.SlotArt)
    HideRegion(button.NormalTexture)
    HideRegion(button.NewActionTexture)
    HideRegion(button.SpellHighlightTexture)

    IconSkin.MakeIconSquare(button, { crop = 0.08 })
  end

  local visualVersion = skin.version
  if button.__puiActionBarVisualVersion ~= visualVersion then
    button.__puiActionBarVisualVersion = visualVersion

    IconSkin.ApplyBorder(button, {
      thickness = skin.borderSize,
      color = skin.borderColor,
    })

    StyleButtonStateTextures(button, icon)

    if button.__puiActionBarManaged then
      StyleManagedEquippedBorder(button, icon)
    else
      HideRegion(button.Border)
    end

    self:ApplyAuxiliaryFonts(button, skin)
  end

  button.__puiActionBarSkin = skin
  self:ApplyButtonCooldownAppearance(button, skin)
end

function Core:CreateBar(key, frameName, moverKey, label, defaultPoint, dbKey, parent)
  local existing = self.bars[key]
  if existing then
    return existing
  end

  local frame = CreateFrame("Frame", frameName, parent or UIParent, "SecureHandlerStateTemplate")
  frame:SetFrameStrata("LOW")
  frame:SetFrameLevel(1)
  frame:SetClampedToScreen(true)
  frame.actionButtons = {}

  local bar = {
    key = key,
    dbKey = dbKey or key,
    frame = frame,
    buttons = frame.actionButtons,
    moverKey = moverKey,
    label = label,
    defaultPoint = defaultPoint,
    enabled = true,
  }

  self.bars[key] = bar
  return bar
end

function Core:IsBarEnabled(bar)
  if type(bar.enabled) == "function" then
    return bar.enabled(bar) ~= false
  end
  return bar.enabled ~= false
end

-- Sizes the frame and places the first buttonCount buttons, for live bars and the settings preview.
function Core:PlaceButtons(frame, buttons, skin, buttonCount, perRow)
  local size = skin.iconSize
  local spacing = skin.iconSpacing
  local paddingX = skin.showBarBackground and Round(PADDING_X) or 0
  local paddingY = skin.showBarBackground and Round(PADDING_Y) or 0
  local count = Clamp(buttonCount, 1, #buttons)
  local columns = Clamp(perRow, 1, count)
  local rows = math_floor((count - 1) / columns) + 1
  local width = (columns * size) + ((columns - 1) * spacing) + (paddingX * 2)
  local height = (rows * size) + ((rows - 1) * spacing) + (paddingY * 2)

  frame:SetSize(width, height)

  for index, button in ipairs(buttons) do
    if index <= count then
      local column = (index - 1) % columns
      local row = math_floor((index - 1) / columns)
      button:ClearAllPoints()
      button:SetSize(size, size)
      button:SetPoint(
        "TOPLEFT",
        frame,
        "TOPLEFT",
        paddingX + (column * (size + spacing)),
        -paddingY - (row * (size + spacing))
      )
    end
  end

  return count, width, height
end

function Core:LayoutButtons(bar, skin, buttonCount, perRow)
  local count = self:PlaceButtons(bar.frame, bar.buttons, skin, buttonCount, perRow)

  for index, button in ipairs(bar.buttons) do
    if index <= count then
      button:SetAttribute("statehidden", nil)
      button:Show()
    else
      button:SetAttribute("statehidden", true)
      button:Hide()
    end
  end

  bar.visibleButtonCount = count
  self:ApplyBarPosition(bar)
end

function Core:ApplyBackdrop(bar, skin)
  local frame = bar.frame
  local backdrop = bar.backdrop

  if not backdrop then
    backdrop = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    backdrop:SetFrameLevel(math_max(0, frame:GetFrameLevel() - 1))
    backdrop:SetAllPoints(frame)
    backdrop:EnableMouse(false)

    local background = backdrop:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints(backdrop)
    backdrop.background = background
    bar.backdrop = backdrop
  end

  if skin.showBarBackground == false then
    backdrop:Hide()
    return
  end

  local bg = skin.frameBgColor
  backdrop.background:SetColorTexture(bg[1], bg[2], bg[3], bg[4])
  IconSkin.ApplyBorder(backdrop, {
    thickness = skin.frameBorderSize,
    color = skin.frameBorderColor,
  })
  backdrop:Show()
end

function Core:GetMoverOptionsString(moverKey)
  for _, bar in pairs(self.bars) do
    if bar.moverKey == moverKey then
      if STANDARD_BAR_KEYS[bar.dbKey] then
        return "ACTIONBARS," .. bar.dbKey .. ",behavior"
      elseif bar.dbKey == "pet" or bar.dbKey == "stance" then
        return "ACTIONBARS,special," .. bar.dbKey .. ",behavior"
      end
      break
    end
  end
  return "ACTIONBARS"
end

function Core:GetDataBarLift()
  local dataBar = _G.PleebUI_DataBar
  return dataBar and dataBar:GetHeight() * dataBar:GetScale() or 0
end

function Core:ResolveDefaultPoint(defaultPoint)
  if type(defaultPoint) == "function" then
    defaultPoint = defaultPoint()
  end

  local point, relativeTo, relativePoint, x, y = unpack(defaultPoint)
  if type(relativeTo) == "string" then
    relativeTo = _G[relativeTo]
  end

  if relativeTo == UIParent and relativePoint == "BOTTOM" then
    y = y + self:GetDataBarLift()
  end

  return point, relativeTo, relativePoint, x, y
end

function Core:GetSavedPoint(bar)
  local db = self:GetDB()
  local saved = db.movers[bar.moverKey]

  if saved then
    local relativeName = saved.relName or "UIParent"
    return saved.point or "CENTER", _G[relativeName] or UIParent, saved.relPoint or "CENTER", saved.xOfs or 0, saved.yOfs or 0
  end

  return self:ResolveDefaultPoint(bar.defaultPoint)
end

local HORIZONTAL_CENTER_POINTS = {
  TOP = true,
  CENTER = true,
  BOTTOM = true,
}

local VERTICAL_CENTER_POINTS = {
  LEFT = true,
  CENTER = true,
  RIGHT = true,
}

local function SnapActionBarAnchorOffset(value, frameSize, frameCentered, relativeSize, relativeCentered)
  local onePixel = Pixel.GetOnePixel()
  local valuePixels = value / onePixel
  local framePixels = math_floor((frameSize / onePixel) + 0.5)
  local relativePixels = math_floor((relativeSize / onePixel) + 0.5)
  local frameHalfPixel = frameCentered and (framePixels % 2 == 1)
  local relativeHalfPixel = relativeCentered and (relativePixels % 2 == 1)

  if frameHalfPixel ~= relativeHalfPixel then
    return (math_floor(valuePixels) + 0.5) * onePixel
  end

  return math_floor(valuePixels + 0.5) * onePixel
end

local function SnapActionBarPoint(frame, point, relativeTo, relativePoint, x, y)
  local width, height = frame:GetSize()
  local relativeWidth, relativeHeight = relativeTo:GetSize()

  x = SnapActionBarAnchorOffset(
    x,
    width,
    HORIZONTAL_CENTER_POINTS[point] == true,
    relativeWidth,
    HORIZONTAL_CENTER_POINTS[relativePoint] == true
  )
  y = SnapActionBarAnchorOffset(
    y,
    height,
    VERTICAL_CENTER_POINTS[point] == true,
    relativeHeight,
    VERTICAL_CENTER_POINTS[relativePoint] == true
  )

  return x, y
end

function Core:ApplyBarPosition(bar)
  local point, relativeTo, relativePoint, x, y = self:GetSavedPoint(bar)
  x, y = SnapActionBarPoint(bar.frame, point, relativeTo, relativePoint, x, y)
  bar.frame:ClearAllPoints()
  bar.frame:SetPoint(point, relativeTo, relativePoint, x, y)
end

function Core:SaveMoverPosition(bar, moverFrame)
  local x, y = moverFrame:GetCenter()
  local parentX, parentY = UIParent:GetCenter()
  if not x or not y or not parentX or not parentY then
    return
  end

  local xOfs, yOfs = SnapActionBarPoint(
    bar.frame,
    "CENTER",
    UIParent,
    "CENTER",
    x - parentX,
    y - parentY
  )

  local db = self:GetDB()
  db.movers[bar.moverKey] = {
    point = "CENTER",
    relName = "UIParent",
    relPoint = "CENTER",
    xOfs = xOfs,
    yOfs = yOfs,
  }

  self:ApplyBarPosition(bar)
end

function Core:RegisterMover(bar)
  if bar.mover then
    FrameUtil:RefreshGhostMover(bar.moverKey)
    return
  end

  local barKey = bar.dbKey

  local function GetCustomSkin()
    local db = self:GetDB()
    local override = db.overrides[barKey]
    if not override then
      override = {}
      db.overrides[barKey] = override
    end
    override.useCustom = true
    override.skin = override.skin or {}
    return override.skin
  end

  local function Refresh(flags)
    if STANDARD_BAR_KEYS[barKey]
      or barKey == "pet"
      or barKey == "stance"
    then
      self:RefreshBar(barKey, flags)
    else
      self:RefreshAll(flags)
    end
  end

  local function BuildQuickSettings()
    local db = self:GetDB()
    local isStandard = STANDARD_BAR_KEYS[barKey]
    local isPet = barKey == "pet"
    local controls = {}

    local function Add(control)
      controls[#controls + 1] = control
    end

    local function AddField(field)
      local definition = self.SKIN_FIELDS[field]
      local minimum, maximum = self:GetSkinFieldRange(field, barKey)
      Add({
        type = definition.type == "range" and "slider" or "toggle",
        label = definition.quickName or definition.name,
        min = minimum,
        max = maximum,
        step = definition.step,
        get = function() return self:GetBarSkin(barKey)[field] end,
        set = function(value)
          GetCustomSkin()[field] = value
          Refresh(CopyTable(definition.flags))
        end,
      })
    end

    if isStandard and barKey ~= "1" then
      Add({
        type = "toggle",
        label = "Show bar",
        get = function() return db.bars[barKey].enabled ~= false end,
        set = function(value)
          db.bars[barKey].enabled = value == true
          Refresh({ visibility = true })
        end,
      })
    end

    -- Blizzard sets the size of the extra action and zone ability buttons.
    if isStandard or SPECIAL_BAR_SIZES[barKey] then
      AddField("iconSize")
    end

    if isPet then
      Add({
        type = "slider",
        label = "Buttons per bar",
        min = 1,
        max = 10,
        step = 1,
        get = function() return db.bars.pet.buttonCount end,
        set = function(value)
          value = Round(value)
          if db.bars.pet.buttonCount ~= value then
            db.bars.pet.buttonCount = value
            Refresh({ full = true })
          end
        end,
      })
    elseif isStandard then
      AddField("iconsPerBar")
    end

    if isStandard or isPet then
      AddField("iconsPerRow")
    end

    AddField("borderSize")

    if isStandard or isPet or barKey == "stance" then
      AddField("fadeOutEnabled")
      AddField("fadeOutAlpha")
      AddField("fadeOutDuration")
      AddField("showHotkeyText")
      AddField("hotkeyFontSize")
    end

    if isStandard then
      AddField("showMacroText")
      AddField("macroFontSize")
      AddField("chargeFontSize")
    end

    return {
      ownerKey = bar.moverKey,
      title = bar.label,
      description = "Live Action Bar settings.",
      controls = controls,
    }
  end

  bar.mover = FrameUtil:EnsureGhostMover(bar.moverKey, {
    frameName = bar.frame:GetName() .. "Mover",
    label = bar.label,
    moduleKey = "actionBars",
    moduleLabel = "Action Bars",
    ghost = false,
    useOverlayDrag = true,
    liveFrame = bar.frame,
    getSize = function(_, liveFrame)
      return liveFrame:GetSize()
    end,
    getPoint = function()
      return self:GetSavedPoint(bar)
    end,
    shouldShow = function()
      return ActionBar:IsEnabled() and ns.Flags.IsEditing and self:IsBarEnabled(bar)
    end,
    savePosition = function(moverFrame)
      self:SaveMoverPosition(bar, moverFrame)
    end,
    onDragStop = function()
      FrameUtil:RefreshGhostMover(bar.moverKey)
    end,
    resetPosition = function()
      local db = self:GetDB()
      db.movers[bar.moverKey] = nil
      self:ApplyBarPosition(bar)
      FrameUtil:RefreshGhostMover(bar.moverKey)
    end,
    optionsString = self:GetMoverOptionsString(bar.moverKey),
    quickSettings = BuildQuickSettings,
    smartSnap = STANDARD_BAR_KEYS[barKey] and {
      family = "actionBars",
      isRuntimeActive = function()
        return ActionBar:IsEnabled() and self:IsBarEnabled(bar)
      end,
      getSizeState = function()
        local effective = self:GetEffectiveSkin(barKey)
        return {
          iconSize = effective.iconSize,
          iconSpacing = effective.iconSpacing,
        }
      end,
      copySizeFrom = function(sourceEntry)
        local getSizeState = sourceEntry.opts.smartSnap.getSizeState
        if not getSizeState then
          return
        end

        local sourceState = getSizeState(sourceEntry.frame, sourceEntry.key)
        local custom = GetCustomSkin()
        custom.iconSize = Round(sourceState.iconSize)
        custom.iconSpacing = Round(sourceState.iconSpacing)
        Refresh({ layout = true, skin = true })
      end,
      getDesign = function()
        local effective = self:GetEffectiveSkin(barKey)
        return {
          borderSize = effective.borderSize,
          borderColor = CopyColor(effective.borderColor),
          frameBorderSize = effective.frameBorderSize,
          frameBorderColor = CopyColor(effective.frameBorderColor),
          frameBgColor = CopyColor(effective.frameBgColor),
          showBarBackground = effective.showBarBackground,
          alpha = effective.alpha,
          fadeOutEnabled = effective.fadeOutEnabled,
          fadeOutAlpha = effective.fadeOutAlpha,
          fadeOutDuration = effective.fadeOutDuration,
          showCooldownText = effective.showCooldownText,
          cooldownFontSize = effective.cooldownFontSize,
          showHotkeyText = effective.showHotkeyText,
          hotkeyFontSize = effective.hotkeyFontSize,
          showMacroText = effective.showMacroText,
          macroFontSize = effective.macroFontSize,
          showChargeText = effective.showChargeText,
          chargeFontSize = effective.chargeFontSize,
        }
      end,
      applyDesign = function(design)
        local custom = GetCustomSkin()
        custom.borderSize = design.borderSize
        custom.borderColor = CopyColor(design.borderColor)
        custom.frameBorderSize = design.frameBorderSize
        custom.frameBorderColor = CopyColor(design.frameBorderColor)
        custom.frameBgColor = CopyColor(design.frameBgColor)
        custom.showBarBackground = design.showBarBackground
        custom.alpha = design.alpha
        custom.fadeOutEnabled = design.fadeOutEnabled == true
        custom.fadeOutAlpha = design.fadeOutAlpha
        custom.fadeOutDuration = design.fadeOutDuration
        custom.showCooldownText = design.showCooldownText ~= false
        custom.cooldownFontSize = design.cooldownFontSize
        custom.showHotkeyText = design.showHotkeyText ~= false
        custom.hotkeyFontSize = design.hotkeyFontSize
        custom.showMacroText = design.showMacroText ~= false
        custom.macroFontSize = design.macroFontSize
        custom.showChargeText = design.showChargeText ~= false
        custom.chargeFontSize = design.chargeFontSize
        Refresh({ layout = true, skin = true, alpha = true, fonts = true })
      end,
    } or (barKey == "pet" and {
      family = "actionBars",
      families = { unitFramesPet = true },
      syncAxis = "NONE",
      isRuntimeActive = function()
        return ActionBar:IsEnabled() and self:IsBarEnabled(bar)
      end,
    } or ((barKey == "stance" or barKey == "vehicleExit") and {
      family = "actionBars",
      syncAxis = "NONE",
      isRuntimeActive = function()
        return ActionBar:IsEnabled() and self:IsBarEnabled(bar)
      end,
    } or ((barKey == "extraAbility" or barKey == "zoneAbility") and {
      family = "positionOnly",
      syncAxis = "NONE",
      isRuntimeActive = function()
        return ActionBar:IsEnabled() and self:IsBarEnabled(bar)
      end,
    } or nil))),
  })
end

function Core:SetBarVisibilityDriver(bar, driver)
  if InCombatLockdown() then
    self:QueueRefresh({ visibility = true })
    return
  end

  local visibilityDriver = driver or (self:IsBarEnabled(bar) and "show" or "hide")
  if bar.visibilityDriver == visibilityDriver then
    return
  end

  UnregisterStateDriver(bar.frame, "visibility")
  RegisterStateDriver(bar.frame, "visibility", visibilityDriver)
  bar.visibilityDriver = visibilityDriver
end

function Core:BindButtonKeys(bar, button, bindingAction, mouseButton)
  local buttonName = button:GetName()
  for index = 1, select("#", GetBindingKey(bindingAction)) do
    local key = select(index, GetBindingKey(bindingAction))
    if key and key ~= "" then
      SetOverrideBindingClick(bar.frame, false, key, buttonName, mouseButton)
    end
  end
end

local function GetButtonHotkey(button)
  for _, binding in ipairs(button.__puiBindings) do
    local key = GetBindingKey(binding)
    if key then
      return Core.LibKeyBound:ToShortKey(key)
    end
  end
  return nil
end

local function UpdateButtonHotkey(button)
  local key = GetButtonHotkey(button)
  button.HotKey:SetText(key or "")
  button.HotKey:SetShown(key ~= nil and key ~= "")
end

local function GetButtonBindings(button)
  local names = {}
  for _, binding in ipairs(button.__puiBindings) do
    for index = 1, select("#", GetBindingKey(binding)) do
      local key = select(index, GetBindingKey(binding))
      if key and key ~= "" then
        names[#names + 1] = GetBindingText(key, "KEY_")
      end
    end
  end
  return table.concat(names, ", ")
end

local function SetButtonKey(button, key)
  SetBinding(key, button.__puiBindings[1])
end

local function ClearButtonBindings(button)
  for _, binding in ipairs(button.__puiBindings) do
    local key = GetBindingKey(binding)
    while key do
      SetBinding(key, nil)
      key = GetBindingKey(binding)
    end
  end
end

local function OnAuxiliaryButtonEnter(button, ...)
  button:__puiOriginalOnEnter(...)
  if not Core:ShouldShowActionTooltip()
    and not GameTooltip:IsForbidden()
    and GameTooltip:GetOwner() == button
  then
    GameTooltip:Hide()
  end
  Core.LibKeyBound:Set(button)
end

-- The first binding receives keys that are set in keybind mode.
function Core:SetButtonBindings(button, ...)
  button.__puiBindings = { ... }
  button.UpdateHotkeys = UpdateButtonHotkey
  button.GetHotkey = GetButtonHotkey
  button.GetBindings = GetButtonBindings
  button.SetKey = SetButtonKey
  button.ClearBindings = ClearButtonBindings
end

-- Pet and stance buttons answer to Blizzard's own binding and to a click binding on the button itself.
function Core:AttachAuxiliaryBindings(button, bindingAction)
  self:SetButtonBindings(button, bindingAction, "CLICK " .. button:GetName() .. ":LeftButton")
  button.__puiOriginalOnEnter = button:GetScript("OnEnter")
  button:SetScript("OnEnter", OnAuxiliaryButtonEnter)
end

function Core:ReassignBarBindings(bar, mapping)
  if InCombatLockdown() then
    return
  end

  ClearOverrideBindings(bar.frame)

  for index, button in ipairs(bar.buttons) do
    self:BindButtonKeys(bar, button, mapping:format(index), "PUI_Keybind")
  end
end

-- One frame runs the queued OnFrameUpdate of every owner, in the order they were registered.
function Core:RegisterFrameUpdates(owner)
  self.frameUpdateOwners[#self.frameUpdateOwners + 1] = owner
end

function Core:QueueFrameUpdate(owner)
  self.pendingFrameUpdates[owner] = true
  self.frameUpdateFrame:Show()
end

function Core:CancelFrameUpdate(owner)
  self.pendingFrameUpdates[owner] = nil
end

local function RunFrameUpdates(frame)
  frame:Hide()

  local pending = Core.pendingFrameUpdates
  for _, owner in ipairs(Core.frameUpdateOwners) do
    if pending[owner] then
      pending[owner] = nil
      owner:OnFrameUpdate()
    end
  end
end

-- Changing several keys at once sends one event per key.
function Core:OnFrameUpdate()
  self:UpdateBindings()
end

-- Shared by the pet and stance bars, which set barKey and create their own bar.
local AuxiliaryBarMixin = {}
Core.AuxiliaryBarMixin = AuxiliaryBarMixin

function AuxiliaryBarMixin:RefreshFonts()
  if not self.bar then return end
  local skin = Core:GetSpecialSkin(self.barKey)
  for _, button in ipairs(self.bar.buttons) do
    Core:ApplyAuxiliaryFonts(button, skin)
    Core:ApplyButtonCooldownAppearance(button, skin)
  end
end

function AuxiliaryBarMixin:RefreshSkin()
  if not self.bar then return end
  local skin = Core:GetSpecialSkin(self.barKey)
  for _, button in ipairs(self.bar.buttons) do
    Core:ApplyButtonAppearance(button, skin)
  end
  Core:ApplyBackdrop(self.bar, skin)
end

function AuxiliaryBarMixin:RefreshAlpha()
  if self.bar then
    Core:RefreshBarAlpha(self.bar, false)
  end
end

function AuxiliaryBarMixin:Refresh(flags)
  if InCombatLockdown() then
    Core:QueueRefresh(flags)
    return
  end

  if flags.full then self:RefreshFull(); return end
  if flags.cvars and self.RefreshRuntimeConfig then self:RefreshRuntimeConfig() end
  if flags.fonts then self:RefreshFonts() end
  if flags.skin then self:RefreshSkin() end
  if flags.layout then self:RefreshLayout() end
  if flags.visibility then self:RefreshVisibility() end
  if flags.alpha then self:RefreshAlpha() end
  if flags.bindings then self:UpdateBindings() end
end

function AuxiliaryBarMixin:HideBar()
  local bar = self.bar
  if not bar then return end
  ClearOverrideBindings(bar.frame)
  UnregisterStateDriver(bar.frame, "visibility")
  bar.visibilityDriver = nil
  bar.frame:Hide()
end

function Core:RegisterSubsystem(key, subsystem)
  self.subsystemOrder[#self.subsystemOrder + 1] = key
  self.subsystems[key] = subsystem
end

function Core:ForEachSubsystem(method, ...)
  for _, key in ipairs(self.subsystemOrder) do
    local subsystem = self.subsystems[key]
    local callback = subsystem[method]
    if callback then
      callback(subsystem, ...)
    end
  end
end

local function SetCVarIfChanged(name, value)
  if GetCVar(name) ~= value then
    SetCVar(name, value)
  end
end

function Core:SyncCVars(flags)
  local all = flags.full or flags.cvars
  if all or flags.buttonLock then SetCVarIfChanged("lockActionBars", self.lockActionBars and "1" or "0") end
  if all or flags.keyDown then SetCVarIfChanged("ActionButtonUseKeyDown", self.castOnKeyDown and "1" or "0") end
  if all or flags.grid then SetCVarIfChanged("alwaysShowActionBars", self.alwaysShowGrid and "1" or "0") end
  if all or flags.countdown then SetCVarIfChanged("countdownForCooldowns", self.countdownForCooldowns and "1" or "0") end
end


local function HideBlizzardActionFrame(frame, clearEvents)
  if clearEvents then
    frame:UnregisterAllEvents()
  end

  frame:HideBase()
  frame:SetParent(BLIZZARD_ACTION_BAR_HIDER)
end

local function HideBlizzardActionButton(button)
  button:Hide()
  button:UnregisterAllEvents()
  if ns.Client.IsForever then
    button:SetAttribute("statehidden", true)
  else
    button:SetAttributeNoHandler("statehidden", true)
  end
  button.bar = nil
end

function Core:ApplyVehicleUIOwnership()
  if self.useBlizzardVehicleUI then
    _G.OverrideActionBar:SetParent(UIParent)
    if ActionBarController_GetCurrentActionBarState() ~= LE_ACTIONBAR_STATE_OVERRIDE then
      _G.OverrideActionBar:Hide()
    end
  else
    _G.OverrideActionBar:SetParent(BLIZZARD_ACTION_BAR_HIDER)
  end
end

function Core:HideBlizzardBars()
  if self.blizzardBarsHidden then
    return
  end

  HideBlizzardActionFrame(_G.MainActionBar, false)

  for _, frameName in ipairs(BLIZZARD_MULTI_BAR_FRAMES) do
    HideBlizzardActionFrame(_G[frameName], true)
  end

  local replacedButtons = {}
  for index = 1, 12 do
    for _, prefix in ipairs(BLIZZARD_ACTION_BUTTON_PREFIXES) do
      replacedButtons[_G[prefix .. index]] = true
    end
  end

  if not ns.Client.IsForever then
    -- These buttons are replaced for the rest of the session. UnregisterAllEvents
    -- alone leaves them in Blizzard's shared dispatchers alongside the override buttons.
    local frames = _G.ActionBarButtonEventsFrame.frames
    for key, button in pairs(frames) do
      if replacedButtons[button] then
        -- Keep the remaining entries in place to avoid rewriting live button references.
        frames[key] = nil
      end
    end

    for button in pairs(replacedButtons) do
      _G.ActionBarActionEventsFrame:UnregisterFrame(button)
    end
  end

  for button in pairs(replacedButtons) do
    HideBlizzardActionButton(button)
  end

  for _, frameName in ipairs(BLIZZARD_SPECIAL_BAR_FRAMES) do
    HideBlizzardActionFrame(_G[frameName], true)
  end

  self:ApplyVehicleUIOwnership()

  self.blizzardBarsHidden = true
end

function Core:ApplyBarAlpha(bar, useFade)
  bar.alphaFadeGroup:Stop()

  if self.actionGridShown
    or (self.spellUIForceAlpha and self.spellUIVisible)
  then
    bar.frame:SetAlpha(1)
    return
  end

  if bar.fadeOutEnabled and not bar.alphaHovered then
    if useFade and bar.fadeOutDuration > 0 and bar.alpha ~= bar.fadeOutAlpha then
      bar.frame:SetAlpha(bar.alpha)
      bar.alphaFadeGroup:Play()
    else
      bar.frame:SetAlpha(bar.fadeOutAlpha)
    end
    return
  end

  bar.frame:SetAlpha(bar.alpha)
end

function Core:SetActionGridShown(shown)
  shown = shown == true
  if self.actionGridShown == shown then
    return
  end

  self.actionGridShown = shown

  for _, bar in pairs(self.bars) do
    for _, button in ipairs(bar.buttons) do
      if button.__puiActionActive and button.__puiHasAction ~= true then
        button:SetAlpha((self.alwaysShowGrid or shown) and 1 or 0)
      end
    end
  end

  for _, bar in ipairs(self.alphaBars) do
    self:ApplyBarAlpha(bar, false)
  end
end

function Core:RefreshBarAlpha(bar, useFade)
  local skin = self:GetEffectiveSkin(bar.dbKey)

  bar.alpha = skin.alpha
  bar.fadeOutAlpha = skin.fadeOutAlpha
  bar.fadeOutEnabled = skin.fadeOutEnabled
  bar.fadeOutDuration = skin.fadeOutDuration

  bar.alphaFadeAnimation:SetFromAlpha(bar.alpha)
  bar.alphaFadeAnimation:SetToAlpha(bar.fadeOutAlpha)
  bar.alphaFadeAnimation:SetDuration(bar.fadeOutDuration)

  self:ApplyBarAlpha(bar, useFade)
end

function Core:AttachAlphaHandlers(bar)
  if not bar.alphaHandlersAttached then
    bar.alphaHandlersAttached = true
    self.alphaBars[#self.alphaBars + 1] = bar
    bar.alphaHovered = false

    local fadeGroup = bar.frame:CreateAnimationGroup()
    fadeGroup:SetToFinalAlpha(true)

    local fadeAnimation = fadeGroup:CreateAnimation("Alpha")

    bar.alphaFadeGroup = fadeGroup
    bar.alphaFadeAnimation = fadeAnimation

    self:RefreshBarAlpha(bar, false)

    local function Enter()
      if bar.alphaHovered then
        return
      end

      bar.alphaHovered = true
      Core:ApplyBarAlpha(bar, false)
    end

    local function Leave()
      if not bar.alphaHovered then
        return
      end

      bar.alphaHovered = false
      Core:ApplyBarAlpha(bar, true)
    end

    local function Show()
      Core:ApplyBarAlpha(bar, false)
    end

    local function Hide()
      bar.alphaHovered = false
      fadeGroup:Stop()
    end

    Enter = P:Def("Core:AttachAlphaHandlers.Enter", Enter)
    Leave = P:Def("Core:AttachAlphaHandlers.Leave", Leave)
    Show = P:Def("Core:AttachAlphaHandlers.Show", Show)
    Hide = P:Def("Core:AttachAlphaHandlers.Hide", Hide)

    bar.frame:HookScript("OnEnter", Enter)
    bar.frame:HookScript("OnLeave", Leave)
    bar.frame:HookScript("OnShow", Show)
    bar.frame:HookScript("OnHide", Hide)
    bar.frame:SetMouseMotionEnabled(true)
    bar.frame:SetMouseClickEnabled(false)
  end

  for _, button in ipairs(bar.buttons) do
    if not button.__puiActionBarMouseMotionPropagates then
      button.__puiActionBarMouseMotionPropagates = true
      button:SetPropagateMouseMotion(true)
    end
  end
end

function Core:UpdateSpellUIVisibility()
  local visible = PlayerSpellsFrame and PlayerSpellsFrame:IsShown() or false
  self.spellUIVisible = visible
  for _, bar in ipairs(self.alphaBars) do
    self:RefreshBarAlpha(bar, false)
  end
end

function Core:RegisterSpellUICallbacks()
  if self.spellUICallbacksRegistered then
    return
  end

  EventRegistry:RegisterCallback("PlayerSpellsFrame.OpenFrame", self.UpdateSpellUIVisibility, self)
  EventRegistry:RegisterCallback("PlayerSpellsFrame.CloseFrame", self.UpdateSpellUIVisibility, self)
  self.spellUICallbacksRegistered = true
end

local function MergeRefreshFlags(target, flags)
  for key, value in pairs(flags) do
    if type(value) == "table" then
      local child = target[key]
      if not child then
        child = {}
        target[key] = child
      end
      MergeRefreshFlags(child, value)
    elseif value then
      target[key] = value
    end
  end
end

local function HasBarStyleRefresh(barRequests)
  if not barRequests then
    return false
  end

  for _, flags in pairs(barRequests) do
    if flags.full or flags.skin or flags.fonts then
      return true
    end
  end

  return false
end

function Core:RegisterCombatFlush()
  if self.combatFlushRegistered then
    return
  end

  ActionBar:RegisterEvent("PLAYER_REGEN_ENABLED", Core.DispatchEvent, Core)
  self.combatFlushRegistered = true
end

local function RefreshPendingOptions()
  local window = Addon._OptionsWindow
  local path = ns._PUIActiveOptionsPath
  if window and window:IsShown() and path and path[1] == "ACTIONBARS" then
    Addon:NotifyOptionsTreeChanged("ACTIONBARS", path)
  end
end

function Core:QueueRefresh(flags)
  local alreadyPending = next(self.pendingRefreshFlags) ~= nil
  MergeRefreshFlags(self.pendingRefreshFlags, flags)
  if not self.combatFlushRegistered then
    self:RegisterCombatFlush()
  end
  if not alreadyPending and next(self.pendingRefreshFlags) then
    RefreshPendingOptions()
  end
end

function Core:QueueBindings()
  if self.pendingBindings then
    return
  end

  self.pendingBindings = true
  if not self.combatFlushRegistered then
    self:RegisterCombatFlush()
  end
end

function Core:QueueSubsystemRefresh(subsystemKey, refreshKey)
  local pending = self.pendingSubsystemRefreshes[subsystemKey]
  if not pending then
    pending = {}
    self.pendingSubsystemRefreshes[subsystemKey] = pending
  elseif pending[refreshKey] then
    return
  end

  pending[refreshKey] = true
  if not self.combatFlushRegistered then
    self:RegisterCombatFlush()
  end
end

function Core:QueueCooldownStyle(cooldown, skin, hideNumbers, swipeColor)
  local version = skin.version
  local request = self.pendingCooldownStyles[cooldown]

  if request then
    if request.version == version
      and request.hideNumbers == hideNumbers
      and request.swipeColor == swipeColor
    then
      return
    end
  else
    request = {}
    self.pendingCooldownStyles[cooldown] = request
  end

  request.skin = skin
  request.version = version
  request.hideNumbers = hideNumbers
  request.swipeColor = swipeColor

  if not self.combatFlushRegistered then
    self:RegisterCombatFlush()
  end
end

function Core:FlushCombatWork()
  ActionBar:UnregisterEvent("PLAYER_REGEN_ENABLED")
  self.combatFlushRegistered = nil

  local refreshFlags = self.pendingRefreshFlags
  local pendingBindings = self.pendingBindings
  local subsystemRefreshes = self.pendingSubsystemRefreshes
  local cooldownStyles = self.pendingCooldownStyles

  self.pendingRefreshFlags = {}
  self.pendingBindings = nil
  self.pendingSubsystemRefreshes = {}
  self.pendingCooldownStyles = setmetatable({}, { __mode = "k" })

  if next(refreshFlags) then
    RefreshPendingOptions()
  end

  if refreshFlags.full then
    self:RefreshAll(refreshFlags)
    return
  end

  if next(refreshFlags) then
    self:RefreshAll(refreshFlags)
  end

  for subsystemKey, pending in pairs(subsystemRefreshes) do
    self.subsystems[subsystemKey]:RefreshDeferred(pending)
  end

  if pendingBindings and not refreshFlags.bindings then
    self:UpdateBindings()
  end

  local barRequests = refreshFlags.bars
  if not refreshFlags.skin
    and not refreshFlags.fonts
    and not HasBarStyleRefresh(barRequests)
  then
    for cooldown, request in pairs(cooldownStyles) do
      self:ApplyCooldownAppearance(cooldown, request.skin, request.hideNumbers, request.swipeColor)
    end
  end

  IconSkin.ProcessFontQueue()

end

function Core:RefreshBar(barKey, flags)
  if InCombatLockdown() then
    self:QueueRefresh({ bars = { [barKey] = flags } })
    return
  end
  self:InvalidateBarCache(barKey, flags)

  if not flags.full and (flags.text or flags.backdrop or flags.petCooldowns) then
    self:RefreshOptionState(flags, barKey)
  end

  if STANDARD_BAR_KEYS[barKey] then
    self.subsystems.standard:RefreshBar(barKey, flags)
  elseif barKey == "pet" then
    self.subsystems.pet:Refresh(flags)
  elseif barKey == "stance" then
    self.subsystems.stance:Refresh(flags)
  else
    return
  end

  for _, bar in pairs(self.bars) do
    if bar.dbKey == barKey then
      if flags.full or flags.layout or flags.visibility or flags.backdrop then
        FrameUtil:RefreshGhostMover(bar.moverKey)
      end
      if STANDARD_BAR_KEYS[barKey] and (flags.full or flags.layout or flags.visibility or flags.backdrop) then
        FrameUtil.RefreshSmartSnapState(bar.moverKey)
      end
      break
    end
  end
end

function Core:RefreshAll(flags)
  if ns.Client.IsForever and flags.profile then
    self:ApplySpellRankUpgrades(ActionBar:IsEnabled() and self:GetDB().upgradeSpellRanks)
  end

  if InCombatLockdown() then
    self:QueueRefresh(flags)
    return
  end

  if flags.worldState and not flags.full then
    self:ReconcileWorldState()
  end

  if flags.profile then
    self:PrepareProfile()
  elseif flags.full or flags.cvars or flags.tooltips or flags.buttonLock or flags.keyDown or flags.grid or flags.countdown or flags.spellUI or flags.procGlow then
    self:RefreshRuntimeSettings()
  end

  self:InvalidateCaches(flags)

  if flags.full or flags.alpha then
    self.spellUIVisible = PlayerSpellsFrame and PlayerSpellsFrame:IsShown() or false
  end

  if flags.full or flags.cvars or flags.buttonLock or flags.keyDown or flags.grid or flags.countdown then
    self:SyncCVars(flags)
  end

  if not flags.full and (flags.text or flags.backdrop or flags.buttonLock or flags.keyDown or flags.grid or flags.spellUI) then
    self:RefreshOptionState(flags)
  end

  if flags.full then
    self:ApplyVehicleUIOwnership()
  end

  local hasGlobalRefresh = flags.full
    or flags.cvars
    or flags.fonts
    or flags.skin
    or flags.layout
    or flags.visibility
    or flags.alpha
    or flags.bindings

  if hasGlobalRefresh then
    self:ForEachSubsystem("Refresh", flags)
  end

  local barRequests = flags.bars
  local cooldownTextChanged = flags.text and flags.text.cooldown
  if not cooldownTextChanged and barRequests then
    for _, barFlags in pairs(barRequests) do
      if barFlags.text and barFlags.text.cooldown then cooldownTextChanged = true; break end
    end
  end
  if not flags.full and barRequests then
    for barKey, barFlags in pairs(barRequests) do
      self:RefreshBar(barKey, barFlags)
    end
  end

  if flags.full or flags.tooltips then
    ns.ActionButtonEngine:RefreshTooltipPolicy()
  end

  if flags.full or flags.procGlow then
    ns.ActionButtonEngine:RefreshProcGlowCooldowns()
  end

  if flags.pixelGeometry then
    for _, bar in pairs(self.bars) do
      self:ApplyBarPosition(bar)
    end
  end

  if flags.full or flags.layout or flags.visibility or flags.backdrop then
    FrameUtil:RefreshAllGhostMovers()
  end

  if (flags.full
      or flags.fonts
      or flags.skin
      or cooldownTextChanged
      or HasBarStyleRefresh(barRequests))
  then
    IconSkin.ProcessFontQueue()
  end

  if flags.full then
    self.runtimeInitialized = true
  end
  ns.ActionBarsPreview.ApplyOptions(flags)
end

function Core:ReconcileWorldState()
  if InCombatLockdown() then
    self:QueueRefresh({ worldState = true })
    return
  end

  self:ForEachSubsystem("ReconcileWorldState")
end

function Core:UpdateBindings()
  if InCombatLockdown() then
    self:QueueBindings()
    return
  end

  self:ForEachSubsystem("UpdateBindings")
end

function Core:DispatchEvent(event)
  if event == "PLAYER_REGEN_ENABLED" then
    self:FlushCombatWork()
    return
  end

  if event == "UPDATE_BINDINGS" or event == "GAME_PAD_ACTIVE_CHANGED" then
    self:QueueFrameUpdate(self)
    return
  end

  if event == "ACTIONBAR_SHOWGRID" or event == "ACTIONBAR_HIDEGRID" then
    self:SetActionGridShown(event == "ACTIONBAR_SHOWGRID")
    return
  end

  if event == "PLAYER_ENTERING_WORLD" then
    self.hasEnteredWorld = true
    if self.runtimeInitialized then
      self:ReconcileWorldState()
    else
      self:RefreshAll({ full = true })
    end
  end
end

local function ActionBarScaleChanged()
  if Core.runtimeInitialized then
    Core:RefreshAll({ skin = true, layout = true, pixelGeometry = true })
  end
end

function Core:DisableAll()
  self:ForEachSubsystem("Disable")

  for _, bar in ipairs(self.alphaBars) do
    bar.alphaHovered = false
    bar.alphaFadeGroup:Stop()
  end

  FrameUtil:RefreshAllGhostMovers()
end

function ActionBar:OnInitialize()
  Core:PrepareProfile()
  Core:HideBlizzardBars()
end

function ActionBar:OnEnable()
  if ns.Client.IsForever then Core:ApplySpellRankUpgrades(Core:GetDB().upgradeSpellRanks) end
  self:RegisterEvent("PLAYER_ENTERING_WORLD", Core.DispatchEvent, Core)
  self:RegisterEvent("UPDATE_BINDINGS", Core.DispatchEvent, Core)
  self:RegisterEvent("GAME_PAD_ACTIVE_CHANGED", Core.DispatchEvent, Core)
  self:RegisterEvent("ACTIONBAR_SHOWGRID", Core.DispatchEvent, Core)
  self:RegisterEvent("ACTIONBAR_HIDEGRID", Core.DispatchEvent, Core)

  Core:RegisterSpellUICallbacks()
  ns.ActionButtonEngine:Enable()
  FrameScale:RegisterScaleListener(ActionBarScaleChanged)

  if Core.hasEnteredWorld then
    Core:RefreshAll({ full = true })
  end
end

function ActionBar:OnDisable()
  if ns.Client.IsForever then Core:ApplySpellRankUpgrades(false) end
  self:UnregisterAllEvents()
  FrameScale:UnregisterScaleListener(ActionBarScaleChanged)

  Core:CancelFrameUpdate(Core)
  Core:DisableAll()
  ns.ActionButtonEngine:Disable()

  Core.runtimeInitialized = nil
  Core.pendingRefreshFlags = {}
  Core.pendingBindings = nil
  Core.combatFlushRegistered = nil
  Core.pendingSubsystemRefreshes = {}
  Core.pendingCooldownStyles = setmetatable({}, { __mode = "k" })
  Core.actionGridShown = nil

  if Core.spellUICallbacksRegistered then
    EventRegistry:UnregisterCallback("PlayerSpellsFrame.OpenFrame", Core)
    EventRegistry:UnregisterCallback("PlayerSpellsFrame.CloseFrame", Core)
    Core.spellUICallbacksRegistered = nil
  end
end

RunFrameUpdates = P:Def("Core:RunFrameUpdates", RunFrameUpdates)

Core.frameUpdateFrame = CreateFrame("Frame")
Core.frameUpdateFrame:Hide()
Core.frameUpdateFrame:SetScript("OnUpdate", RunFrameUpdates)
Core:RegisterFrameUpdates(Core)

Core.GetDB = P:Def("Core:GetDB", Core.GetDB)
Core.ShouldShowActionTooltip = P:Def("Core:ShouldShowActionTooltip", Core.ShouldShowActionTooltip)
Core.PrepareProfile = P:Def("Core:PrepareProfile", Core.PrepareProfile)
Core.RefreshRuntimeSettings = P:Def("Core:RefreshRuntimeSettings", Core.RefreshRuntimeSettings)
Core.InvalidateCaches = P:Def("Core:InvalidateCaches", Core.InvalidateCaches)
Core.InvalidateBarCache = P:Def("Core:InvalidateBarCache", Core.InvalidateBarCache)
Core.GetEffectiveSkin = P:Def("Core:GetEffectiveSkin", Core.GetEffectiveSkin)
Core.GetSpecialSkin = P:Def("Core:GetSpecialSkin", Core.GetSpecialSkin)
Core.GetBarSkin = P:Def("Core:GetBarSkin", Core.GetBarSkin)
Core.ApplyTextColor = P:Def("Core:ApplyTextColor", Core.ApplyTextColor)
Core.ApplyAuxiliaryFonts = P:Def("Core:ApplyAuxiliaryFonts", Core.ApplyAuxiliaryFonts)
Core.QueueCooldownFont = P:Def("Core:QueueCooldownFont", Core.QueueCooldownFont)
Core.RefreshOptionState = P:Def("Core:RefreshOptionState", Core.RefreshOptionState)
Core.ApplyCooldownAppearance = P:Def("Core:ApplyCooldownAppearance", Core.ApplyCooldownAppearance)
Core.ApplyButtonCooldownAppearance = P:Def("Core:ApplyButtonCooldownAppearance", Core.ApplyButtonCooldownAppearance)
Core.ApplyButtonAppearance = P:Def("Core:ApplyButtonAppearance", Core.ApplyButtonAppearance)
Core.CreateBar = P:Def("Core:CreateBar", Core.CreateBar)
Core.IsBarEnabled = P:Def("Core:IsBarEnabled", Core.IsBarEnabled)
Core.PlaceButtons = P:Def("Core:PlaceButtons", Core.PlaceButtons)
Core.LayoutButtons = P:Def("Core:LayoutButtons", Core.LayoutButtons)
Core.ApplyBackdrop = P:Def("Core:ApplyBackdrop", Core.ApplyBackdrop)
Core.GetMoverOptionsString = P:Def("Core:GetMoverOptionsString", Core.GetMoverOptionsString)
Core.GetDataBarLift = P:Def("Core:GetDataBarLift", Core.GetDataBarLift)
Core.ResolveDefaultPoint = P:Def("Core:ResolveDefaultPoint", Core.ResolveDefaultPoint)
Core.GetSavedPoint = P:Def("Core:GetSavedPoint", Core.GetSavedPoint)
Core.ApplyBarPosition = P:Def("Core:ApplyBarPosition", Core.ApplyBarPosition)
Core.SaveMoverPosition = P:Def("Core:SaveMoverPosition", Core.SaveMoverPosition)
Core.RegisterMover = P:Def("Core:RegisterMover", Core.RegisterMover)
Core.SetBarVisibilityDriver = P:Def("Core:SetBarVisibilityDriver", Core.SetBarVisibilityDriver)
Core.BindButtonKeys = P:Def("Core:BindButtonKeys", Core.BindButtonKeys)
Core.SetButtonBindings = P:Def("Core:SetButtonBindings", Core.SetButtonBindings)
Core.AttachAuxiliaryBindings = P:Def("Core:AttachAuxiliaryBindings", Core.AttachAuxiliaryBindings)
GetButtonHotkey = P:Def("GetButtonHotkey", GetButtonHotkey)
UpdateButtonHotkey = P:Def("UpdateButtonHotkey", UpdateButtonHotkey)
GetButtonBindings = P:Def("GetButtonBindings", GetButtonBindings)
SetButtonKey = P:Def("SetButtonKey", SetButtonKey)
ClearButtonBindings = P:Def("ClearButtonBindings", ClearButtonBindings)
OnAuxiliaryButtonEnter = P:Def("OnAuxiliaryButtonEnter", OnAuxiliaryButtonEnter)
Core.ReassignBarBindings = P:Def("Core:ReassignBarBindings", Core.ReassignBarBindings)
Core.RegisterSubsystem = P:Def("Core:RegisterSubsystem", Core.RegisterSubsystem)
Core.ForEachSubsystem = P:Def("Core:ForEachSubsystem", Core.ForEachSubsystem)
Core.SyncCVars = P:Def("Core:SyncCVars", Core.SyncCVars)
Core.ApplyVehicleUIOwnership = P:Def("Core:ApplyVehicleUIOwnership", Core.ApplyVehicleUIOwnership)
Core.HideBlizzardBars = P:Def("Core:HideBlizzardBars", Core.HideBlizzardBars)
Core.ApplyBarAlpha = P:Def("Core:ApplyBarAlpha", Core.ApplyBarAlpha)
Core.SetActionGridShown = P:Def("Core:SetActionGridShown", Core.SetActionGridShown)
Core.RefreshBarAlpha = P:Def("Core:RefreshBarAlpha", Core.RefreshBarAlpha)
Core.AttachAlphaHandlers = P:Def("Core:AttachAlphaHandlers", Core.AttachAlphaHandlers)
Core.UpdateSpellUIVisibility = P:Def("Core:UpdateSpellUIVisibility", Core.UpdateSpellUIVisibility)
Core.RegisterSpellUICallbacks = P:Def("Core:RegisterSpellUICallbacks", Core.RegisterSpellUICallbacks)
MergeRefreshFlags = P:Def("MergeRefreshFlags", MergeRefreshFlags)
HasBarStyleRefresh = P:Def("HasBarStyleRefresh", HasBarStyleRefresh)
Core.RegisterCombatFlush = P:Def("Core:RegisterCombatFlush", Core.RegisterCombatFlush)
Core.QueueRefresh = P:Def("Core:QueueRefresh", Core.QueueRefresh)
Core.QueueBindings = P:Def("Core:QueueBindings", Core.QueueBindings)
Core.QueueSubsystemRefresh = P:Def("Core:QueueSubsystemRefresh", Core.QueueSubsystemRefresh)
Core.QueueCooldownStyle = P:Def("Core:QueueCooldownStyle", Core.QueueCooldownStyle)
Core.FlushCombatWork = P:Def("Core:FlushCombatWork", Core.FlushCombatWork)
Core.RefreshBar = P:Def("Core:RefreshBar", Core.RefreshBar)
Core.RefreshAll = P:Def("Core:RefreshAll", Core.RefreshAll)
Core.ReconcileWorldState = P:Def("Core:ReconcileWorldState", Core.ReconcileWorldState)
Core.UpdateBindings = P:Def("Core:UpdateBindings", Core.UpdateBindings)
Core.DispatchEvent = P:Def("Core:DispatchEvent", Core.DispatchEvent)
Core.DisableAll = P:Def("Core:DisableAll", Core.DisableAll)
ActionBar.OnInitialize = P:Def("ActionBar:OnInitialize", ActionBar.OnInitialize)
ActionBar.OnEnable = P:Def("ActionBar:OnEnable", ActionBar.OnEnable)
ActionBar.OnDisable = P:Def("ActionBar:OnDisable", ActionBar.OnDisable)
NormalizeFlyoutDirection = P:Def("NormalizeFlyoutDirection", NormalizeFlyoutDirection)
NormalizeTooltipMode = P:Def("NormalizeTooltipMode", NormalizeTooltipMode)
PickField = P:Def("PickField", PickField)
PickFontFace = P:Def("PickFontFace", PickFontFace)
SetCVarIfChanged = P:Def("SetCVarIfChanged", SetCVarIfChanged)
HideBlizzardActionFrame = P:Def("HideBlizzardActionFrame", HideBlizzardActionFrame)
HideBlizzardActionButton = P:Def("HideBlizzardActionButton", HideBlizzardActionButton)
HideRegion = P:Def("HideRegion", HideRegion)
StyleButtonStateTexture = P:Def("StyleButtonStateTexture", StyleButtonStateTexture)
StyleButtonStateTextures = P:Def("StyleButtonStateTextures", StyleButtonStateTextures)
CreateEquippedBorderEdge = P:Def("CreateEquippedBorderEdge", CreateEquippedBorderEdge)
LayoutEquippedBorderRing = P:Def("LayoutEquippedBorderRing", LayoutEquippedBorderRing)
EnsureEquippedBorderVisual = P:Def("EnsureEquippedBorderVisual", EnsureEquippedBorderVisual)
LayoutEquippedBorderVisual = P:Def("LayoutEquippedBorderVisual", LayoutEquippedBorderVisual)
ManagedEquippedBorderShown = P:Def("ManagedEquippedBorderShown", ManagedEquippedBorderShown)
ManagedEquippedBorderHidden = P:Def("ManagedEquippedBorderHidden", ManagedEquippedBorderHidden)
StyleManagedEquippedBorder = P:Def("StyleManagedEquippedBorder", StyleManagedEquippedBorder)
SnapActionBarAnchorOffset = P:Def("SnapActionBarAnchorOffset", SnapActionBarAnchorOffset)
SnapActionBarPoint = P:Def("SnapActionBarPoint", SnapActionBarPoint)
ActionBarScaleChanged = P:Def("ActionBarScaleChanged", ActionBarScaleChanged)

