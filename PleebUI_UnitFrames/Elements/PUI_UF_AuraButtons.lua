local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local _G = _G
local AuraLayout = {}
ns.UFAuraLayout = AuraLayout

local math_ceil = _G.math.ceil
local math_floor = _G.math.floor
local math_max = _G.math.max
local math_min = _G.math.min

local Round = ns.Pixel.Round

function AuraLayout.ResolveAttachTarget(frame, attachTo)
  if attachTo == "HEALTH" then
    return frame.Health
  elseif attachTo == "POWER" then
    return frame.Power:IsShown() and frame.Power or frame
  end

  return frame
end

function AuraLayout.ResolveIconSize(healthHeight, display)
  if not display.autoIconSize then
    return display.iconSize
  end

  healthHeight = math_max(1, healthHeight)

  if display.autoIconSizeMode == "HEALTH" then
    return healthHeight
  end

  local size = math_floor(healthHeight * 0.62 + 0.5)

  if size < 18 then
    return 18
  elseif size > 30 then
    return 30
  end

  return size
end

function AuraLayout.ResolveDisplayMetrics(frameWidth, healthHeight, scale, grouped, display)
  local rawSize = math_max(1, AuraLayout.ResolveIconSize(healthHeight, display))
  local rawSpacing = display.spacing
  local size = math_max(Round(1), Round(rawSize * scale))
  local spacing = math_max(0, Round(rawSpacing * scale))
  local maxIcons = display.displayType == "slot" and 1 or display.maxIcons
  local iconsPerLine

  if grouped then
    iconsPerLine = maxIcons
  else
    local rawMaximumLineSize = math_max(rawSize, frameWidth)

    iconsPerLine = math_max(
      1,
      math_floor((rawMaximumLineSize + rawSpacing) / (rawSize + rawSpacing))
    )
    iconsPerLine = math_min(iconsPerLine, maxIcons)
  end

  local maximumLineSize = size * iconsPerLine + spacing * (iconsPerLine - 1)

  return {
    size = size,
    spacing = spacing,
    maxIcons = maxIcons,
    maximumLineSize = maximumLineSize,
    iconsPerLine = iconsPerLine,
    lineCount = math_ceil(maxIcons / iconsPerLine),
    growthX = display.growthX == "LEFT" and "LEFT" or "RIGHT",
    growthY = display.growthY == "UP" and "UP" or "DOWN",
  }
end

-- Size of one aura button. frameWidth and frameHeight are already scaled, the saved bar sizes are not.
function AuraLayout.ResolveButtonSize(look, iconSize, frameWidth, frameHeight, scale)
  if look.showAs == "BAR" then
    local length = look.barMatchFrame and (look.barVertical and frameHeight or frameWidth)
      or look.barLength * scale
    length = math_max(Round(1), Round(length))
    local thickness = math_max(Round(1), Round(look.barThickness * scale))

    if look.barVertical then
      return thickness, length
    end
    return length, thickness
  elseif look.showAs == "GLOW" or look.showAs == "HEALTH" then
    return Round(frameWidth), Round(frameHeight)
  end

  return iconSize, iconSize
end

function AuraLayout.GetSyntheticDisplayIconCount(display, maximum)
  if display.specialType ~= "DEFENSIVES_EXTERNALS" then
    return maximum
  end

  local count = 0

  if display.showDefensives ~= false then
    count = count + 1
  end

  if display.showExternals ~= false then
    count = count + 1
  end

  return math_min(maximum, count)
end

function AuraLayout.GetSyntheticDisplayAnchorOffset(metrics, display, anchorPoint, iconCount)
  if display.specialType ~= "DEFENSIVES_EXTERNALS" or anchorPoint ~= "CENTER" then
    return 0, 0
  end

  if iconCount == 0 then
    return 0, 0
  end

  local iconsInFirstLine = math_min(iconCount, metrics.iconsPerLine)
  local lineWidth = metrics.size * iconsInFirstLine
    + metrics.spacing * math_max(0, iconsInFirstLine - 1)
  local xOffset = (lineWidth - metrics.size) * 0.5

  if metrics.growthX == "RIGHT" then
    xOffset = -xOffset
  end

  return Round(xOffset), 0
end

function AuraLayout.GetIconOffset(metrics, index)
  local column = (index - 1) % metrics.iconsPerLine
  local row = math_floor((index - 1) / metrics.iconsPerLine)
  local xDirection = metrics.growthX == "LEFT" and -1 or 1
  local yDirection = metrics.growthY == "UP" and 1 or -1
  local step = metrics.size + metrics.spacing

  return column * step * xDirection, row * step * yDirection
end

local P = select(1, ns.Pleebug:DropIn(AuraLayout, { name = "UnitFrames.AuraLayout" }))
AuraLayout.ResolveAttachTarget = P:Def("AuraLayout.ResolveAttachTarget", AuraLayout.ResolveAttachTarget)
AuraLayout.ResolveIconSize = P:Def("AuraLayout.ResolveIconSize", AuraLayout.ResolveIconSize)
AuraLayout.ResolveDisplayMetrics = P:Def("AuraLayout.ResolveDisplayMetrics", AuraLayout.ResolveDisplayMetrics)
AuraLayout.ResolveButtonSize = P:Def("AuraLayout.ResolveButtonSize", AuraLayout.ResolveButtonSize)
AuraLayout.GetSyntheticDisplayIconCount = P:Def(
  "AuraLayout.GetSyntheticDisplayIconCount",
  AuraLayout.GetSyntheticDisplayIconCount
)
AuraLayout.GetSyntheticDisplayAnchorOffset = P:Def(
  "AuraLayout.GetSyntheticDisplayAnchorOffset",
  AuraLayout.GetSyntheticDisplayAnchorOffset
)
AuraLayout.GetIconOffset = P:Def("AuraLayout.GetIconOffset", AuraLayout.GetIconOffset)

local AuraButtons = {}
ns.UFAuraButtons = AuraButtons

local C_StringUtil = _G.C_StringUtil
local CreateFrame = _G.CreateFrame
local Enum = _G.Enum
local table_concat = _G.table.concat
local tostring = _G.tostring

local Theme = ns.Theme
local OptionsUtil = ns.OptionsUtil
local AuraWidget = ns.AuraWidget
local Glow = ns.Glow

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
AuraButtons.DEFAULT_REFRESH_GLOW_STYLE = "PULSE"

local WHITE_TEXTURE = [[Interface\Buttons\WHITE8X8]]
local DISPEL_BORDER_TEXTURE = [[Interface\AddOns\PleebUI\Media\Textures\SquareBorder.tga]]
-- Width of the border inside the texture, in pixels.
local DISPEL_BORDER_MARGIN = 4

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

local function GetRefreshGlowSignature(appearance)
  if appearance.refreshGlow ~= true then
    return "0"
  end

  return table_concat({
    tostring(appearance.refreshGlowStyle),
    GetColorSignature(appearance.refreshGlowColor or Glow.REFRESH_COLOR),
    Glow.GetDesignKey(appearance.refreshGlowDesign),
  }, ",")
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
    GetRefreshGlowSignature(appearance),
  }, "\31")
end

-- Blizzard locks the button after it is built, so every look setting has to be in here.
function AuraButtons.BuildLookSignature(look)
  local parts = { look.showAs }

  if look.showAs == "BAR" then
    parts[#parts + 1] = look.barVertical and "1" or "0"
    parts[#parts + 1] = look.barReverse and "1" or "0"
    parts[#parts + 1] = look.barShowTime and "1" or "0"
    parts[#parts + 1] = look.barShowStacks and "1" or "0"
    parts[#parts + 1] = GetColorSignature(look.barColor)
    parts[#parts + 1] = GetColorSignature(look.barBackgroundColor)
  elseif look.showAs == "HEALTH" then
    parts[#parts + 1] = GetColorSignature(look.healthColor)
    parts[#parts + 1] = tostring(look.healthStrength)
  end

  if look.glowStyle then
    parts[#parts + 1] = look.glowStyle
    parts[#parts + 1] = GetColorSignature(look.glowColor)
    parts[#parts + 1] = Glow.GetDesignKey(look.glowDesign)
  end

  return table_concat(parts, "\31")
end

local function CreateBorderTexture(button)
  local texture = button:CreateTexture(nil, "OVERLAY", nil, 6)
  texture:SetColorTexture(1, 1, 1, 1)
  return texture
end

local function EnsureStaticBorder(button)
  local border = button.StaticBorder
  if border then
    return border
  end

  border = {
    CreateBorderTexture(button),
    CreateBorderTexture(button),
    CreateBorderTexture(button),
    CreateBorderTexture(button),
  }
  border.Top = border[1]
  border.Bottom = border[2]
  border.Left = border[3]
  border.Right = border[4]
  button.StaticBorder = border

  return border
end

local function ApplyStaticBorderLayout(border, button, size)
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

  local shown = size > 0
  border.Top:SetShown(shown)
  border.Bottom:SetShown(shown)
  border.Left:SetShown(shown)
  border.Right:SetShown(shown)
end

local function ApplyStaticBorder(button, size, color)
  local border = EnsureStaticBorder(button)
  ApplyStaticBorderLayout(border, button, size)

  local r, g, b, a = GetColorChannels(color)
  border.Top:SetVertexColor(r, g, b, a)
  border.Bottom:SetVertexColor(r, g, b, a)
  border.Left:SetVertexColor(r, g, b, a)
  border.Right:SetVertexColor(r, g, b, a)
end

-- One sliced texture, because Blizzard updates every registered dispel texture on each aura change.
-- Returns nil when the border has no width.
local function ConfigureDispelBorder(button, size)
  size = Round(size * ns.Pixel.GetOnePixel())
  if size <= 0 then
    return nil
  end

  local border = button.DispelBorder
  if not border then
    border = button:CreateTexture(nil, "OVERLAY", nil, 7)
    border:SetAllPoints(button)
    border:SetTexture(DISPEL_BORDER_TEXTURE, "CLAMP", "CLAMP", "NEAREST")
    border:SetTextureSliceMargins(
      DISPEL_BORDER_MARGIN,
      DISPEL_BORDER_MARGIN,
      DISPEL_BORDER_MARGIN,
      DISPEL_BORDER_MARGIN
    )
    button.DispelBorder = border
  end

  border:SetScale(size / DISPEL_BORDER_MARGIN)
  return border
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

function AuraButtons.CreateBarButtonParts(button)
  local textHolder = CreateFrame("Frame", nil, button)
  textHolder:SetAllPoints(button)
  textHolder:SetFrameLevel(button:GetFrameLevel() + 1)
  button.Count = textHolder:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
  button.Duration = textHolder:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
end

-- The bar is one level below the button, so the border of the button stays on top of it.
function AuraButtons.ConfigureBar(button, look)
  local bar = button.DurationBar
  if not bar then
    bar = CreateFrame("StatusBar", nil, button)
    bar:SetAllPoints(button)
    bar:SetStatusBarTexture(WHITE_TEXTURE)
    bar:SetMinMaxValues(0, 1)
    bar:EnableMouse(false)
    bar.Background = bar:CreateTexture(nil, "BACKGROUND")
    bar.Background:SetAllPoints(bar)
    bar.Background:SetTexture(WHITE_TEXTURE)
    button.DurationBar = bar
  end

  bar:SetFrameLevel(math_max(0, button:GetFrameLevel() - 1))
  bar:SetOrientation(look.barVertical and "VERTICAL" or "HORIZONTAL")
  bar:SetReverseFill(look.barReverse == true)
  bar:SetStatusBarColor(GetColorChannels(look.barColor))
  bar.Background:SetVertexColor(GetColorChannels(look.barBackgroundColor))
  return bar
end

function AuraButtons.ConfigureHealthColor(button, look)
  local texture = button.HealthColor
  if not texture then
    texture = button:CreateTexture(nil, "ARTWORK", nil, 1)
    texture:SetAllPoints(button)
    texture:SetTexture(WHITE_TEXTURE)
    button.HealthColor = texture
  end

  local r, g, b = GetColorChannels(look.healthColor)
  texture:SetVertexColor(r, g, b, look.healthStrength)
  return texture
end

function AuraButtons.ApplyButtonAppearance(button, appearance, width, height, renderScale)
  renderScale = renderScale or 1

  button:SetSize(math_max(Round(1), Round(width)), math_max(Round(1), Round(height)))
  if button.Cooldown then
    button.Cooldown:SetDrawSwipe(appearance.disableSwipe ~= true)
  end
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
  ApplyStaticBorder(
    button,
    appearance.borderSize * renderScale,
    appearance.borderColor
  )
end

function AuraButtons.ApplyPreviewDispelBorder(button, size, color)
  local border = ConfigureDispelBorder(button, size)
  if border then
    border:SetVertexColor(GetColorChannels(color))
    border:Show()
  elseif button.DispelBorder then
    button.DispelBorder:Hide()
  end
end

-- For preview and test frames, which are reused with another look.
function AuraButtons.ApplyPreviewLook(button, look, appearance, width, height, renderScale)
  local coversFrame = look.showAs == "GLOW" or look.showAs == "HEALTH"

  if coversFrame then
    button:SetSize(width, height)
    if button.StaticBorder then
      for _, texture in ipairs(button.StaticBorder) do
        texture:Hide()
      end
    end
  else
    AuraButtons.ApplyButtonAppearance(button, appearance, width, height, renderScale)
  end

  if look.showAs == "BAR" then
    AuraButtons.ConfigureBar(button, look):Show()
  elseif button.DurationBar then
    button.DurationBar:Hide()
  end

  if look.showAs == "HEALTH" then
    AuraButtons.ConfigureHealthColor(button, look):Show()
  elseif button.HealthColor then
    button.HealthColor:Hide()
  end

  if look.glowStyle then
    button.ActiveGlow = button.ActiveGlow or Glow.Attach(button, 8)
    Glow.Show(button.ActiveGlow, look.glowStyle, look.glowColor, look.glowDesign)
  elseif button.ActiveGlow then
    Glow.Hide(button.ActiveGlow)
  end
end

local function BuildCoverButton(button, look)
  button:EnableMouse(false)
  button:SetMouseMotionEnabled(false)
  button:SetMouseClickEnabled(false)

  if look.showAs == "HEALTH" then
    AuraButtons.ConfigureHealthColor(button, look)
  end
end

local function BuildBarButton(button, look, appearance)
  local bar = AuraButtons.ConfigureBar(button, look)
  button:SetDurationBar(bar, {
    interpolation = Enum.StatusBarInterpolation.Immediate,
    direction = Enum.StatusBarTimerDirection.RemainingTime,
  })

  AuraButtons.CreateBarButtonParts(button)
  if look.barShowTime then
    button:SetDurationText(button.Duration, {
      textFormatter = DurationFormatter,
    })
  end
  if look.barShowStacks then
    button:SetApplicationCount(button.Count, {})
  end

  ApplyMouseSettings(button, appearance)
end

local function BuildIconButton(element, options, button, appearance)
  local kind = options.__puiAuraKind
  CreateIconButtonParts(button)
  local parts = AuraWidget.BindIconButton(button)

  if appearance.disableCountdownText ~= true then
    button:SetDurationText(parts.duration, {
      textFormatter = DurationFormatter,
    })
  end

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
    local dispelBorder = ConfigureDispelBorder(button, appearance.dispelBorderSize)
    if dispelBorder then
      button:AddDispelTypeTexture(dispelBorder, {
        style = Enum.CustomAuraButtonDispelTypeTextureStyle.PreserveAsset,
        showWhenHarmful = true,
        showWhenHelpful = false,
        showWithoutDispelType = false,
        customDispelColorMap = Theme.GetDispelColorMap() or element.__owner.colors.dispel,
      })
    end
  end

  ApplyMouseSettings(button, appearance)
end

function AuraButtons.CreateButton(element, options, button)
  local look = options.__puiAuraLook
  local appearance = options.__puiAuraAppearance
  local width, height = options.width, options.height
  local coversFrame = look.showAs == "GLOW" or look.showAs == "HEALTH"

  if coversFrame then
    BuildCoverButton(button, look)
  else
    if look.showAs == "BAR" then
      BuildBarButton(button, look, appearance)
    else
      BuildIconButton(element, options, button, appearance)
    end
    AuraButtons.ApplyButtonAppearance(button, appearance, width, height)
  end

  if look.glowStyle then
    Glow.Create(button, width, height, look.glowStyle, look.glowColor, look.glowDesign)
  end

  if not coversFrame and appearance.refreshGlow == true then
    Glow.ConfigureRefresh(
      nil,
      button,
      width,
      height,
      appearance.refreshGlowStyle or AuraButtons.DEFAULT_REFRESH_GLOW_STYLE,
      appearance.refreshGlowColor,
      appearance.refreshGlowDesign
    )
  end
end

P = ns.Pleebug:DropIn(AuraButtons, { name = "UnitFrames.AuraButtons" })
ApplyAuraTextFont = P:Def("AuraButtons.ApplyAuraTextFont", ApplyAuraTextFont)
ApplyAuraTextPoint = P:Def("AuraButtons.ApplyAuraTextPoint", ApplyAuraTextPoint)
GetColorSignature = P:Def("AuraButtons.GetColorSignature", GetColorSignature)
AuraButtons.BuildAppearanceSignature = P:Def("AuraButtons.BuildAppearanceSignature", AuraButtons.BuildAppearanceSignature)
AuraButtons.BuildLookSignature = P:Def("AuraButtons.BuildLookSignature", AuraButtons.BuildLookSignature)
AuraButtons.CreateBarButtonParts = P:Def("AuraButtons.CreateBarButtonParts", AuraButtons.CreateBarButtonParts)
AuraButtons.ApplyPreviewLook = P:Def("AuraButtons.ApplyPreviewLook", AuraButtons.ApplyPreviewLook)
AuraButtons.ConfigureBar = P:Def("AuraButtons.ConfigureBar", AuraButtons.ConfigureBar)
AuraButtons.ConfigureHealthColor = P:Def("AuraButtons.ConfigureHealthColor", AuraButtons.ConfigureHealthColor)
BuildCoverButton = P:Def("AuraButtons.BuildCoverButton", BuildCoverButton)
BuildBarButton = P:Def("AuraButtons.BuildBarButton", BuildBarButton)
BuildIconButton = P:Def("AuraButtons.BuildIconButton", BuildIconButton)
CreateIconButtonParts = P:Def("AuraButtons.CreateIconButtonParts", CreateIconButtonParts)
AuraButtons.ApplyButtonAppearance = P:Def("AuraButtons.ApplyButtonAppearance", AuraButtons.ApplyButtonAppearance)
AuraButtons.ApplyPreviewDispelBorder = P:Def("AuraButtons.ApplyPreviewDispelBorder", AuraButtons.ApplyPreviewDispelBorder)
AuraButtons.CreateButton = P:Def("AuraButtons.CreateButton", AuraButtons.CreateButton)
GetColorChannels = P:Def("AuraButtons.GetColorChannels", GetColorChannels)
CreateBorderTexture = P:Def("AuraButtons.CreateBorderTexture", CreateBorderTexture)
EnsureStaticBorder = P:Def("AuraButtons.EnsureStaticBorder", EnsureStaticBorder)
ApplyStaticBorderLayout = P:Def("AuraButtons.ApplyStaticBorderLayout", ApplyStaticBorderLayout)
ConfigureDispelBorder = P:Def("AuraButtons.ConfigureDispelBorder", ConfigureDispelBorder)
GetRefreshGlowSignature = P:Def("AuraButtons.GetRefreshGlowSignature", GetRefreshGlowSignature)
ApplyStaticBorder = P:Def("AuraButtons.ApplyStaticBorder", ApplyStaticBorder)
ApplyMouseSettings = P:Def("AuraButtons.ApplyMouseSettings", ApplyMouseSettings)
