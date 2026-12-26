local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local _G = _G
local AuraButtons = {}
ns.UFAuraButtons = AuraButtons

local C_StringUtil = _G.C_StringUtil
local CreateFrame = _G.CreateFrame
local Enum = _G.Enum
local math_max = _G.math.max
local table_concat = _G.table.concat
local tostring = _G.tostring

local Theme = ns.Theme
local OptionsUtil = ns.OptionsUtil
local AuraWidget = ns.AuraWidget
local Round = ns.Pixel.Round

local DurationFormatter = C_StringUtil.CreateNumericRuleFormatter()
DurationFormatter:SetBreakpoints({
  {
    threshold = 0,
    step = 1,
    rounding = Enum.NumericRuleFormatRounding.Up,
    format = "%d",
  },
  {
    threshold = 60,
    step = 1,
    rounding = Enum.NumericRuleFormatRounding.Up,
    format = "%d:%02d",
    components = {
      {
        div = 60,
        step = 1,
        rounding = Enum.NumericRuleFormatRounding.Down,
      },
      {
        mod = 60,
        step = 1,
        rounding = Enum.NumericRuleFormatRounding.Down,
      },
    },
  },
  {
    threshold = 120,
    step = 60,
    rounding = Enum.NumericRuleFormatRounding.Up,
    format = "%dm",
    components = {
      {
        div = 60,
      },
    },
  },
})
AuraButtons.DurationFormatter = DurationFormatter

local function GetColorChannels(color)
  if color.GetRGBA then
    return color:GetRGBA()
  end

  return color.r or color[1] or 0,
    color.g or color[2] or 0,
    color.b or color[3] or 0,
    color.a or color[4] or 1
end

local function GetColorSignature(color)
  local r, g, b, a = GetColorChannels(color)
  return table_concat({ tostring(r), tostring(g), tostring(b), tostring(a) }, ",")
end

function AuraButtons.BuildAppearanceSignature(appearance)
  return table_concat({
    appearance.tooltips ~= false and "1" or "0",
    appearance.clickThrough == true and "1" or "0",
    appearance.disableSwipe == true and "1" or "0",
    appearance.disableCountdownText == true and "1" or "0",
    tostring(appearance.borderSize),
    GetColorSignature(appearance.borderColor),
    tostring(appearance.dispelBorderSize),
    tostring(Theme.ResolveFontSize(appearance.durationTextSize, "unitFrames")),
    tostring(OptionsUtil.FetchFontPath(appearance.durationFont, false)),
    tostring(Theme.NormalizeOutlineFlags(appearance.durationOutline)),
    tostring(appearance.durationAnchor),
    tostring(appearance.durationXOffset),
    tostring(appearance.durationYOffset),
    tostring(Theme.ResolveFontSize(appearance.stackTextSize, "unitFrames")),
    tostring(OptionsUtil.FetchFontPath(appearance.stackFont, false)),
    tostring(Theme.NormalizeOutlineFlags(appearance.stackOutline)),
    tostring(appearance.stackAnchor),
    tostring(appearance.stackXOffset),
    tostring(appearance.stackYOffset),
  }, "\31")
end

local function CreateBorderTexture(button, subLevel)
  local texture = button:CreateTexture(nil, "OVERLAY", nil, subLevel)
  texture:SetColorTexture(1, 1, 1, 1)
  return texture
end

local function EnsureSquareBorder(button, key, subLevel)
  local border = button[key]
  if border then
    return border
  end

  border = {
    CreateBorderTexture(button, subLevel),
    CreateBorderTexture(button, subLevel),
    CreateBorderTexture(button, subLevel),
    CreateBorderTexture(button, subLevel),
  }
  border.Top = border[1]
  border.Bottom = border[2]
  border.Left = border[3]
  border.Right = border[4]
  button[key] = border

  return border
end

local function ApplySquareBorderLayout(border, button, size, manageVisibility)
  size = math_max(0, Round(size * ns.Pixel.GetOnePixel()))

  border.Top:ClearAllPoints()
  border.Top:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
  border.Top:SetPoint("TOPRIGHT", button, "TOPRIGHT", 0, 0)
  border.Top:SetHeight(size)

  border.Bottom:ClearAllPoints()
  border.Bottom:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 0, 0)
  border.Bottom:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 0, 0)
  border.Bottom:SetHeight(size)

  border.Left:ClearAllPoints()
  border.Left:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
  border.Left:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 0, 0)
  border.Left:SetWidth(size)

  border.Right:ClearAllPoints()
  border.Right:SetPoint("TOPRIGHT", button, "TOPRIGHT", 0, 0)
  border.Right:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 0, 0)
  border.Right:SetWidth(size)

  if manageVisibility then
    local shown = size > 0
    border.Top:SetShown(shown)
    border.Bottom:SetShown(shown)
    border.Left:SetShown(shown)
    border.Right:SetShown(shown)
  end
end

local function ApplyStaticBorder(button, size, color)
  local border = EnsureSquareBorder(button, "StaticBorder", 6)
  ApplySquareBorderLayout(border, button, size, true)

  local r, g, b, a = GetColorChannels(color)
  border.Top:SetVertexColor(r, g, b, a)
  border.Bottom:SetVertexColor(r, g, b, a)
  border.Left:SetVertexColor(r, g, b, a)
  border.Right:SetVertexColor(r, g, b, a)
end

local function ApplyAuraTextFont(fontString, fontKey, size, outline)
  local flags = Theme.NormalizeOutlineFlags(outline)
  local shadow = flags:find("^SHADOW") ~= nil

  if shadow then
    flags = flags:gsub("^SHADOW", "")
  end

  ns.Theme.SetRuntimeFont(
    fontString,
    OptionsUtil.FetchFontPath(fontKey, false),
    Theme.ResolveFontSize(size, "unitFrames"),
    flags
  )

  if shadow then
    fontString:SetShadowColor(0, 0, 0, 1)
    fontString:SetShadowOffset(1, -1)
  else
    fontString:SetShadowColor(0, 0, 0, 0)
    fontString:SetShadowOffset(0, 0)
  end
end

local function ApplyAuraTextPoint(fontString, button, anchor, xOffset, yOffset)
  fontString:ClearAllPoints()
  fontString:SetPoint(anchor, button, anchor, Round(xOffset), Round(yOffset))
end

local function ApplyMouseSettings(button, appearance)
  local tooltipEnabled = appearance.tooltips ~= false
  local clickEnabled = tooltipEnabled and appearance.clickThrough ~= true

  button:EnableMouse(tooltipEnabled)
  button:SetMouseMotionEnabled(tooltipEnabled)
  button:SetMouseClickEnabled(clickEnabled)
  button:SetTooltipAnchorPoint("ANCHOR_CURSOR", 0, 0)
  button:SetHideTooltipInCombat(false)
end

local function CreateIconButtonParts(button)
  local icon = button:CreateTexture(nil, "ARTWORK")
  icon:SetAllPoints(button)
  button.PUIIcon = icon

  local cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
  cooldown:SetAllPoints(button)
  button.PUIDurationCooldown = cooldown

  local textHolder = CreateFrame("Frame", nil, button)
  textHolder:SetAllPoints(button)
  button.PUITextHolder = textHolder

  local count = textHolder:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
  textHolder.PUIApplicationCount = count

  local duration = textHolder:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
  textHolder.PUIDurationText = duration
end

function AuraButtons.ApplyButtonAppearance(button, appearance, size, renderScale)
  renderScale = renderScale or 1
  size = math_max(Round(1), Round(size))

  button:SetSize(size, size)
  button.Cooldown:SetDrawSwipe(appearance.disableSwipe ~= true)
  ApplyAuraTextFont(
    button.Count,
    appearance.stackFont,
    appearance.stackTextSize * renderScale,
    appearance.stackOutline
  )
  ApplyAuraTextPoint(
    button.Count,
    button,
    appearance.stackAnchor,
    appearance.stackXOffset * renderScale,
    appearance.stackYOffset * renderScale
  )
  ApplyAuraTextFont(
    button.Duration,
    appearance.durationFont,
    appearance.durationTextSize * renderScale,
    appearance.durationOutline
  )
  ApplyAuraTextPoint(
    button.Duration,
    button,
    appearance.durationAnchor,
    appearance.durationXOffset * renderScale,
    appearance.durationYOffset * renderScale
  )
  button.Duration:SetShown(appearance.disableCountdownText ~= true)
  ApplyStaticBorder(
    button,
    appearance.borderSize * renderScale,
    appearance.borderColor
  )
end

function AuraButtons.ApplyPreviewDispelBorder(button, size, color)
  local border = EnsureSquareBorder(button, "DispelBorder", 7)
  ApplySquareBorderLayout(border, button, size, true)

  local r, g, b, a = GetColorChannels(color)
  border.Top:SetVertexColor(r, g, b, a)
  border.Bottom:SetVertexColor(r, g, b, a)
  border.Left:SetVertexColor(r, g, b, a)
  border.Right:SetVertexColor(r, g, b, a)
end

function AuraButtons.CreateButton(element, options, button)
  local kind = options.__puiAuraKind
  local size = math_max(Round(1), Round(options.size))
  CreateIconButtonParts(button)
  local parts = AuraWidget.BindIconButton(button)

  local appearance = options.__puiAuraAppearance
  button:SetDurationText(parts.duration, {
    textFormatter = DurationFormatter,
  })

  local flash = button:CreateTexture(nil, "OVERLAY", nil, 4)
  flash:SetAllPoints(button)
  flash:SetColorTexture(1, 1, 1, 0.22)
  flash:SetBlendMode("ADD")
  flash:SetAlpha(0)

  local flashGroup = flash:CreateAnimationGroup()
  local flashAlpha = flashGroup:CreateAnimation("Alpha")
  flashAlpha:SetFromAlpha(1)
  flashAlpha:SetToAlpha(0)
  flashAlpha:SetDuration(0.3)

  button:AddAuraShownAnimation(flashGroup)

  if kind == "debuffs" then
    local dispelBorder = EnsureSquareBorder(button, "DispelBorder", 7)
    ApplySquareBorderLayout(
      dispelBorder,
      button,
      appearance.dispelBorderSize,
      false
    )

    for index = 1, #dispelBorder do
      button:AddDispelTypeTexture(dispelBorder[index], {
        style = Enum.CustomAuraButtonDispelTypeTextureStyle.PreserveAsset,
        showWhenHarmful = true,
        showWhenHelpful = false,
        showWithoutDispelType = false,
        customDispelColorMap = element.__owner.colors.dispel,
      })
    end
  end

  ApplyMouseSettings(button, appearance)
  AuraButtons.ApplyButtonAppearance(button, appearance, size)
end

local P = select(1, ns.Pleebug:DropIn(AuraButtons, { name = "UnitFrames.AuraButtons" }))
ApplyAuraTextFont = P:Def("AuraButtons.ApplyAuraTextFont", ApplyAuraTextFont)
ApplyAuraTextPoint = P:Def("AuraButtons.ApplyAuraTextPoint", ApplyAuraTextPoint)
GetColorSignature = P:Def("AuraButtons.GetColorSignature", GetColorSignature)
AuraButtons.BuildAppearanceSignature = P:Def("AuraButtons.BuildAppearanceSignature", AuraButtons.BuildAppearanceSignature)
CreateIconButtonParts = P:Def("AuraButtons.CreateIconButtonParts", CreateIconButtonParts)
AuraButtons.ApplyButtonAppearance = P:Def("AuraButtons.ApplyButtonAppearance", AuraButtons.ApplyButtonAppearance)
AuraButtons.ApplyPreviewDispelBorder = P:Def("AuraButtons.ApplyPreviewDispelBorder", AuraButtons.ApplyPreviewDispelBorder)
AuraButtons.CreateButton = P:Def("AuraButtons.CreateButton", AuraButtons.CreateButton)
GetColorChannels = P:Def("AuraButtons.GetColorChannels", GetColorChannels)
CreateBorderTexture = P:Def("AuraButtons.CreateBorderTexture", CreateBorderTexture)
EnsureSquareBorder = P:Def("AuraButtons.EnsureSquareBorder", EnsureSquareBorder)
ApplySquareBorderLayout = P:Def("AuraButtons.ApplySquareBorderLayout", ApplySquareBorderLayout)
ApplyStaticBorder = P:Def("AuraButtons.ApplyStaticBorder", ApplyStaticBorder)
ApplyMouseSettings = P:Def("AuraButtons.ApplyMouseSettings", ApplyMouseSettings)
