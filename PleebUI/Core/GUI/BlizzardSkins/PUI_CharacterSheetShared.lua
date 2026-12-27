local ADDON_NAME, ns = ...
local Shared = {}
ns.CharacterSheetShared = Shared
local Addon = ns.Addon
local Theme     = ns.Theme
local EnsureBackdropFrame = Theme.EnsureBackdropFrame
local _G              = _G
local CreateFrame     = _G.CreateFrame
local ipairs          = _G.ipairs
local unpack          = _G.unpack
local CharacterSheet = {}
ns.Registry.CharacterSheet = CharacterSheet

local P = ns.Pleebug:DropIn(CharacterSheet, { name = "Modules.CharacterSheet" })

-- Internal state
CharacterSheet._shellExtended   = true
CharacterSheet._shellHost       = nil
CharacterSheet._initialized     = false
CharacterSheet._inspectHost     = nil
CharacterSheet._inspectInit     = false
CharacterSheet._inspectSlotHook = false
CharacterSheet._inspectReadyGUID = nil
CharacterSheet._activeItemStatHighlight = false
CharacterSheet._hoveredStatFrame = nil
CharacterSheet._statFontFrames = {}
CharacterSheet._groupedStatFrames = {}
CharacterSheet._attributeStatFrames = {}
CharacterSheet._statTextWidgets = {}

local _CSSubDB

local function _CS_GetDB()
  if not _CSSubDB then
    _CSSubDB = Addon.db:RegisterNamespace("CharacterSheet", {
      profile = {
        showEnchants = true,
        showSocketIcons = true,
        showSocketStrip = true,
        showBagItemLevel = false,
        showStatRatings = false,
        highlightStatGear = true,
        showMaxHealth = true,
        usePleebUIFont = false,
      },
    })
  end

  return _CSSubDB.profile
end

local function CS_GetShowEnchants()
  return _CS_GetDB().showEnchants
end

local function CS_SetShowEnchants(v)
  _CS_GetDB().showEnchants = v
end

local function CS_GetShowSocketIcons()
  return _CS_GetDB().showSocketIcons
end

local function CS_SetShowSocketIcons(v)
  _CS_GetDB().showSocketIcons = v
end

function CharacterSheet:GetShowSocketStrip()
  return _CS_GetDB().showSocketStrip
end

local function GetTextColor()
  return unpack(Theme.GetColors().text)
end

local function CS_BG()
  return unpack(Theme.GetColors().background)
end

local function CS_CONTROL()
  return unpack(Theme.GetColors().control)
end

local function CS_B()
  return unpack(Theme.GetColors().border)
end

local function CS_ACCENT()
  return unpack(Theme.GetColors().accent)
end

-- Supplemental character / inspect parity skinning
local function CS_ApplyBackdrop(frame, colorFunc)
  local bg = EnsureBackdropFrame(frame)
  bg:SetBackdrop({
    bgFile   = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Buttons\\WHITE8x8",
    edgeSize = Theme.GetEdgeSize(),
  })
  bg:SetBackdropColor(colorFunc())
  bg:SetBackdropBorderColor(CS_B())

  return bg
end

local function CS_SkinButton(button)
  if not button._puiCharButtonSkinned then
    ns.Theme.StripTextures(button)
    button._puiCharButtonSkinned = true
  end

  ns.Theme.WidgetSkins.Button(button)

  if button.Text then
    ns.Theme.ApplyFont(button.Text, "body")
    local tr, tg, tb, ta = GetTextColor()
    button.Text:SetTextColor(tr, tg, tb, ta)
  end
end

local function CS_SkinCloseButton(button)
  if not button._puiCharCloseSkinned then
    ns.Theme.StripTextures(button)
    button._puiCharCloseSkinned = true
  end

  ns.Theme.WidgetSkins.CloseButton(button)
end

local function CS_SkinTextureIcon(icon)
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

  local host = icon._puiCharIconBackdrop
  if not host then
    host = CreateFrame("Frame", nil, icon:GetParent(), "BackdropTemplate")
    icon._puiCharIconBackdrop = host
  end

  host:ClearAllPoints()
  host:SetPoint("TOPLEFT", icon, -1, 1)
  host:SetPoint("BOTTOMRIGHT", icon, 1, -1)
  CS_ApplyBackdrop(host, CS_CONTROL)
end

local function CS_SkinModelControlButtons(controlFrame)
  for _, key in ipairs({
    "zoomInButton",
    "zoomOutButton",
    "rotateLeftButton",
    "rotateRightButton",
    "resetButton",
  }) do
    local button = controlFrame[key]
    CS_SkinButton(button)
    button:Init()
    button.Icon:SetAlpha(1)
    button.Icon:Show()
  end
end
_CS_GetDB = P:Def("_CS_GetDB", _CS_GetDB)
CS_GetShowEnchants = P:Def("CS_GetShowEnchants", CS_GetShowEnchants)
CS_SetShowEnchants = P:Def("CS_SetShowEnchants", CS_SetShowEnchants)
CS_GetShowSocketIcons = P:Def("CS_GetShowSocketIcons", CS_GetShowSocketIcons)
CS_SetShowSocketIcons = P:Def("CS_SetShowSocketIcons", CS_SetShowSocketIcons)
CharacterSheet.GetShowSocketStrip = P:Def("CharacterSheet.GetShowSocketStrip", CharacterSheet.GetShowSocketStrip)
GetTextColor = P:Def("GetTextColor", GetTextColor)
CS_BG = P:Def("CS_BG", CS_BG)
CS_CONTROL = P:Def("CS_CONTROL", CS_CONTROL)
CS_B = P:Def("CS_B", CS_B)
CS_ACCENT = P:Def("CS_ACCENT", CS_ACCENT)
CS_ApplyBackdrop = P:Def("CS_ApplyBackdrop", CS_ApplyBackdrop)
CS_SkinButton = P:Def("CS_SkinButton", CS_SkinButton)
CS_SkinCloseButton = P:Def("CS_SkinCloseButton", CS_SkinCloseButton)
CS_SkinTextureIcon = P:Def("CS_SkinTextureIcon", CS_SkinTextureIcon)
CS_SkinModelControlButtons = P:Def("CS_SkinModelControlButtons", CS_SkinModelControlButtons)

CharacterSheet.GetShowEnchants = CS_GetShowEnchants

Shared.GetDB = _CS_GetDB
Shared.GetShowEnchants = CS_GetShowEnchants
Shared.SetShowEnchants = CS_SetShowEnchants
Shared.GetShowSocketIcons = CS_GetShowSocketIcons
Shared.SetShowSocketIcons = CS_SetShowSocketIcons
Shared.GetTextColor = GetTextColor
Shared.BG = CS_BG
Shared.CONTROL = CS_CONTROL
Shared.B = CS_B
Shared.ACCENT = CS_ACCENT
Shared.ApplyBackdrop = CS_ApplyBackdrop
Shared.SkinButton = CS_SkinButton
Shared.SkinCloseButton = CS_SkinCloseButton
Shared.SkinTextureIcon = CS_SkinTextureIcon
Shared.SkinModelControlButtons = CS_SkinModelControlButtons
