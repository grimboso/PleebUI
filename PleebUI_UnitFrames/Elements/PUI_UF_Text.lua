-- Shared UnitFrames text sizing, font resolution, and text layout helpers.


local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace


local Text = {}
ns.UFText = Text
local Pixel = ns.Pixel
local PIXEL_ROUNDING_TOLERANCE = 1e-6

local _G = _G
local CreateFrame = _G.CreateFrame
local GetTime = _G.GetTime
local math_abs = _G.math.abs
local math_ceil = _G.math.ceil
local math_floor = _G.math.floor
local math_max = _G.math.max
local math_min = _G.math.min
local type = _G.type
local setmetatable = _G.setmetatable
local tostring = _G.tostring

local Theme = ns.Theme
local OptionsUtil = ns.OptionsUtil


local P = select(1, ns.Pleebug:DropIn(Text, { name = "UnitFrames.Text" }))


local Round = Pixel.Round

local function GetAnchorRow(anchor)
  if anchor == "TOP" or anchor == "TOPLEFT" or anchor == "TOPRIGHT" then
    return "TOP"
  elseif anchor == "BOTTOM" or anchor == "BOTTOMLEFT" or anchor == "BOTTOMRIGHT" then
    return "BOTTOM"
  end

  return "MIDDLE"
end

local function GetAnchorEdgePoint(anchor, edge)
  local row = GetAnchorRow(anchor)
  return row == "MIDDLE" and edge or (row .. edge)
end

local function ResolveHorizontalJustification(anchor, defaultHorizontal)
  if anchor == "LEFT" or anchor == "TOPLEFT" or anchor == "BOTTOMLEFT" then
    return "LEFT"
  elseif anchor == "RIGHT" or anchor == "TOPRIGHT" or anchor == "BOTTOMRIGHT" then
    return "RIGHT"
  elseif anchor == "TOP" or anchor == "BOTTOM" or anchor == "CENTER" then
    return "CENTER"
  end

  return defaultHorizontal
end

local HEALTH_TAGS = {
  HIDE = "",
  PERCENT = "[perhp<$%]",
  CUR_PERCENT = "[curhp] - [perhp<$%]",
  CUR = "[curhp]",
}
local DEFAULT_HEALTH_TAG = "[curhp]/[maxhp]"

local SHORT_HEALTH_TAGS = {
  HIDE = "",
  PERCENT = "[perhp<$%]",
  CUR_PERCENT = "[pui:curhp] - [perhp<$%]",
  CUR = "[pui:curhp]",
}
local SHORT_DEFAULT_HEALTH_TAG = "[pui:curhp]/[maxhp]"

local function BuildPartyHealthTags(currentTag)
  local current = "[pui:health:dead][pui:partyhp(" .. currentTag .. ")]"
  return {
    HIDE = "",
    PERCENT = "[pui:health:dead][pui:partyhp<$%(perhp)]",
    CUR_PERCENT = current .. "[ - $>pui:partyhp<$%(perhp)]",
    CUR = current,
    CUR_MAX = current .. "[/$>pui:partyhp(maxhp)]",
  }
end

local PARTY_HEALTH_TAGS = BuildPartyHealthTags("curhp")
local SHORT_PARTY_HEALTH_TAGS = BuildPartyHealthTags("pui:curhp")

local NAME_TAGS = {
  first = "[pui:name(first)]",
  last = "[pui:name(last)]",
  full = "[pui:name(full)]",
}

local POWER_TAGS = {
  HIDE = "",
  PERCENT = "[perpp<$%]",
  CUR_PERCENT = "[curpp] - [perpp<$%]",
  CUR = "[curpp]",
}
local DEFAULT_POWER_TAG = "[curpp]/[maxpp]"

local SHORT_POWER_TAGS = {
  HIDE = "",
  PERCENT = "[perpp<$%]",
  CUR_PERCENT = "[pui:curpp] - [perpp<$%]",
  CUR = "[pui:curpp]",
}
local SHORT_DEFAULT_POWER_TAG = "[pui:curpp]/[pui:maxpp]"

local function ShouldShortenValues(textCfg, ufDB)
  return ufDB.text.shortenValues == true or textCfg.shortenValues == true
end

local TextConfigKeyCache = setmetatable({}, { __mode = "k" })
local EMPTY_TEXT_CONFIG = {}
local DEFAULT_TEXT_COLOR = { 1, 1, 1, 1 }

function Text.GetUnitTextConfig(unit)
  local unitFrames = ns.UnitFrames
  local unitConfig = unitFrames:ResolveUnitConfig(unit)
  return unitFrames.db.profile.text, unitConfig and unitConfig.text or EMPTY_TEXT_CONFIG
end

local function PickTextValue(global, per, useOverride, globalKey, perKey)
  if useOverride and per[perKey] ~= nil then
    return per[perKey]
  end

  return global[globalKey]
end

function Text.ResolveFontForText(unit, kind, cfg, useConfigText)
  local sizeKey
  local fontConfigKey
  local useGlobalFontKey
  local outlineKey
  local anchorKey
  local customTypographyKey
  local customPositionKey

  if kind == "name" then
    sizeKey = "sizeName"
    fontConfigKey = "nameFont"
    useGlobalFontKey = "nameUseGlobalFont"
    outlineKey = "nameOutline"
    anchorKey = "anchorName"
    customTypographyKey = "nameUseCustomTypography"
    customPositionKey = "nameUseCustomPosition"
  elseif kind == "health" then
    sizeKey = "sizeHealth"
    fontConfigKey = "healthFont"
    useGlobalFontKey = "healthUseGlobalFont"
    outlineKey = "healthOutline"
    anchorKey = "anchorHealth"
    customTypographyKey = "healthUseCustomTypography"
    customPositionKey = "healthUseCustomPosition"
  else
    sizeKey = "sizePower"
    fontConfigKey = "powerFont"
    useGlobalFontKey = "powerUseGlobalFont"
    outlineKey = "powerOutline"
    anchorKey = "anchorPower"
    customTypographyKey = "powerUseCustomTypography"
    customPositionKey = "powerUseCustomPosition"
  end

  if useConfigText then
    local groupedText = cfg.text
    local fontKey = groupedText[fontConfigKey] or groupedText.font
    local outline = Theme.ReadOutline(groupedText, outlineKey) or Theme.ReadOutline(groupedText, "outline")

    if ns.OptionsUtil.IsUsingGlobalFont(fontKey, groupedText[useGlobalFontKey]) then
      fontKey = nil
    end

    local offsetXKey, offsetYKey
    if kind == "name" then
      offsetXKey, offsetYKey = "offsetNameX", "offsetNameY"
    elseif kind == "health" then
      offsetXKey, offsetYKey = "offsetHealthX", "offsetHealthY"
    else
      offsetXKey, offsetYKey = "offsetPowerX", "offsetPowerY"
    end

    return fontKey, groupedText[sizeKey], outline, groupedText[anchorKey], groupedText[offsetXKey], groupedText[offsetYKey]
  end

  local global, per = Text.GetUnitTextConfig(unit)
  local useCustomTypography = per[customTypographyKey] == true
  local useCustomPosition = per[customPositionKey] == true
  local fontKey

  if useCustomTypography then
    fontKey = per[fontConfigKey]
  elseif not ns.OptionsUtil.IsUsingGlobalFont(global.font, global.useGlobalFont) then
    fontKey = global.font
  end

  local size = PickTextValue(global, per, useCustomTypography, sizeKey, sizeKey)
  local outline = useCustomTypography and Theme.ReadOutline(per, outlineKey) or Theme.ReadOutline(global, "outline")
  local anchor = PickTextValue(global, per, useCustomPosition, anchorKey, anchorKey)

  local offsetXKey
  local offsetYKey

  if kind == "name" then
    offsetXKey, offsetYKey = "offsetNameX", "offsetNameY"
  elseif kind == "health" then
    offsetXKey, offsetYKey = "offsetHealthX", "offsetHealthY"
  else
    offsetXKey, offsetYKey = "offsetPowerX", "offsetPowerY"
  end

  local dx = PickTextValue(global, per, useCustomPosition, offsetXKey, offsetXKey)
  local dy = PickTextValue(global, per, useCustomPosition, offsetYKey, offsetYKey)

  return fontKey, size, outline, anchor, dx, dy
end

function Text.GetConfigTextKey(cfg)
  local text = cfg.text

  local nameUseCustomTypography = text.nameUseCustomTypography
  local healthUseCustomTypography = text.healthUseCustomTypography
  local powerUseCustomTypography = text.powerUseCustomTypography
  local nameUseCustomPosition = text.nameUseCustomPosition
  local healthUseCustomPosition = text.healthUseCustomPosition
  local powerUseCustomPosition = text.powerUseCustomPosition
  local font = text.font or ""
  local useGlobalFont = text.useGlobalFont
  local nameFont = text.nameFont or ""
  local nameUseGlobalFont = text.nameUseGlobalFont
  local healthFont = text.healthFont or ""
  local healthUseGlobalFont = text.healthUseGlobalFont
  local powerFont = text.powerFont or ""
  local powerUseGlobalFont = text.powerUseGlobalFont
  local outline = Theme.ReadOutline(text, "outline")
  local nameOutline = Theme.ReadOutline(text, "nameOutline")
  local healthOutline = Theme.ReadOutline(text, "healthOutline")
  local powerOutline = Theme.ReadOutline(text, "powerOutline")
  local nameSize = text.sizeName or ""
  local healthSize = text.sizeHealth or ""
  local powerSize = text.sizePower or ""
  local anchorName = text.anchorName or ""
  local anchorHealth = text.anchorHealth or ""
  local anchorPower = text.anchorPower or ""
  local offsetNameX = text.offsetNameX or ""
  local offsetNameY = text.offsetNameY or ""
  local offsetHealthX = text.offsetHealthX or ""
  local offsetHealthY = text.offsetHealthY or ""
  local offsetPowerX = text.offsetPowerX or ""
  local offsetPowerY = text.offsetPowerY or ""
  local ufDB = ns.UnitFrames.db.profile
  local shortenValues = ShouldShortenValues(text, ufDB)
  local fontSlug = ufDB.text.fontSlug == true

  local cache = TextConfigKeyCache[text]
  if cache
    and cache.shortenValues == shortenValues
    and cache.fontSlug == fontSlug
    and cache.nameUseCustomTypography == nameUseCustomTypography
    and cache.healthUseCustomTypography == healthUseCustomTypography
    and cache.powerUseCustomTypography == powerUseCustomTypography
    and cache.nameUseCustomPosition == nameUseCustomPosition
    and cache.healthUseCustomPosition == healthUseCustomPosition
    and cache.powerUseCustomPosition == powerUseCustomPosition
    and cache.font == font
    and cache.useGlobalFont == useGlobalFont
    and cache.nameFont == nameFont
    and cache.nameUseGlobalFont == nameUseGlobalFont
    and cache.healthFont == healthFont
    and cache.healthUseGlobalFont == healthUseGlobalFont
    and cache.powerFont == powerFont
    and cache.powerUseGlobalFont == powerUseGlobalFont
    and cache.outline == outline
    and cache.nameOutline == nameOutline
    and cache.healthOutline == healthOutline
    and cache.powerOutline == powerOutline
    and cache.nameSize == nameSize
    and cache.healthSize == healthSize
    and cache.powerSize == powerSize
    and cache.anchorName == anchorName
    and cache.anchorHealth == anchorHealth
    and cache.anchorPower == anchorPower
    and cache.offsetNameX == offsetNameX
    and cache.offsetNameY == offsetNameY
    and cache.offsetHealthX == offsetHealthX
    and cache.offsetHealthY == offsetHealthY
    and cache.offsetPowerX == offsetPowerX
    and cache.offsetPowerY == offsetPowerY
  then
    return cache.key
  end

  local key = tostring(fontSlug)
    .. "|" .. tostring(shortenValues)
    .. "|" .. tostring(nameUseCustomTypography)
    .. "|" .. tostring(healthUseCustomTypography)
    .. "|" .. tostring(powerUseCustomTypography)
    .. "|" .. tostring(nameUseCustomPosition)
    .. "|" .. tostring(healthUseCustomPosition)
    .. "|" .. tostring(powerUseCustomPosition)
    .. "|" .. tostring(font)
    .. "|" .. tostring(useGlobalFont)
    .. "|" .. tostring(nameFont)
    .. "|" .. tostring(nameUseGlobalFont)
    .. "|" .. tostring(healthFont)
    .. "|" .. tostring(healthUseGlobalFont)
    .. "|" .. tostring(powerFont)
    .. "|" .. tostring(powerUseGlobalFont)
    .. "|" .. tostring(outline)
    .. "|" .. tostring(nameOutline)
    .. "|" .. tostring(healthOutline)
    .. "|" .. tostring(powerOutline)
    .. "|" .. tostring(nameSize)
    .. "|" .. tostring(healthSize)
    .. "|" .. tostring(powerSize)
    .. "|" .. tostring(anchorName)
    .. "|" .. tostring(anchorHealth)
    .. "|" .. tostring(anchorPower)
    .. "|" .. tostring(offsetNameX)
    .. "|" .. tostring(offsetNameY)
    .. "|" .. tostring(offsetHealthX)
    .. "|" .. tostring(offsetHealthY)
    .. "|" .. tostring(offsetPowerX)
    .. "|" .. tostring(offsetPowerY)

  TextConfigKeyCache[text] = {
    shortenValues = shortenValues,
    fontSlug = fontSlug,
    nameUseCustomTypography = nameUseCustomTypography,
    healthUseCustomTypography = healthUseCustomTypography,
    powerUseCustomTypography = powerUseCustomTypography,
    nameUseCustomPosition = nameUseCustomPosition,
    healthUseCustomPosition = healthUseCustomPosition,
    powerUseCustomPosition = powerUseCustomPosition,
    font = font,
    useGlobalFont = useGlobalFont,
    nameFont = nameFont,
    nameUseGlobalFont = nameUseGlobalFont,
    healthFont = healthFont,
    healthUseGlobalFont = healthUseGlobalFont,
    powerFont = powerFont,
    powerUseGlobalFont = powerUseGlobalFont,
    outline = outline,
    nameOutline = nameOutline,
    healthOutline = healthOutline,
    powerOutline = powerOutline,
    nameSize = nameSize,
    healthSize = healthSize,
    powerSize = powerSize,
    anchorName = anchorName,
    anchorHealth = anchorHealth,
    anchorPower = anchorPower,
    offsetNameX = offsetNameX,
    offsetNameY = offsetNameY,
    offsetHealthX = offsetHealthX,
    offsetHealthY = offsetHealthY,
    offsetPowerX = offsetPowerX,
    offsetPowerY = offsetPowerY,
    key = key,
  }

  return key
end

function Text.ApplyUnitTextFont(fontString, unit, kind, cfg, useConfigText)
  local fontKey, size, outline = Text.ResolveFontForText(unit, kind, cfg, useConfigText)

  size = math_floor(size + 0.5)

  outline = Theme.ResolveOutline(outline)

  if ns.UnitFrames.db.profile.text.fontSlug == true and outline == "OUTLINE" then
    outline = "OUTLINE, SLUG"
  end

  ns.Theme.SetRuntimeFont(
    fontString,
    OptionsUtil.FetchFontPath(fontKey),
    Theme.ResolveFontSize(size, "unitFrames"),
    outline
  )
end

local ConfigureCreatureText
if ns.Client.IsForever then
  local function UpdateCreatureText(frame, event, unit)
    if event == "UNIT_NAME_UPDATE" and unit ~= frame.__unit then return end
    unit = frame.__unit
    local label = frame.CreatureText
    if not unit then
      label:SetText("")
      return
    end

    ns.BossTypes.SetCreatureText(label, unit, "")
  end

  local function EnableCreatureText(frame)
    if not frame.__puiCreatureSize then return end
    frame:RegisterEvent("UNIT_NAME_UPDATE", UpdateCreatureText)
    frame:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED", UpdateCreatureText, true)
    frame.CreatureText:Show()
    return true
  end

  local function DisableCreatureText(frame)
    frame:UnregisterEvent("UNIT_NAME_UPDATE", UpdateCreatureText)
    frame:UnregisterEvent("ADDON_RESTRICTION_STATE_CHANGED", UpdateCreatureText)
    frame.CreatureText:Hide()
    frame.CreatureText:SetText("")
  end

  UpdateCreatureText = P:Def("UpdateCreatureText", UpdateCreatureText)
  EnableCreatureText = P:Def("EnableCreatureText", EnableCreatureText)
  DisableCreatureText = P:Def("DisableCreatureText", DisableCreatureText)
  ns.oUF:AddElement("PUICreatureText", UpdateCreatureText, EnableCreatureText, DisableCreatureText)

  ConfigureCreatureText = function(frame, unit, size)
    frame.__puiCreatureSize = size
    local label = frame.CreatureText
    if not size then
      if frame.__puiPresentationFrame then
        if label then label:Hide() end
      else
        frame:DisableElement("PUICreatureText")
      end
      return
    end

    if not label then
      label = frame.TextParent:CreateFontString(nil, "OVERLAY", "PleebUI_UnitFrameTextTemplate")
      label:SetWordWrap(false)
      label:SetMaxLines(1)
      label:SetJustifyH("CENTER")
      label:SetPoint("BOTTOM", frame, "BOTTOM", 0, 1)
      frame.CreatureText = label
    end
    local font, _, flags = Theme.GetRuntimeFont(frame.NameText)
    Theme.SetRuntimeFont(label, font, Theme.ResolveFontSize(size, "unitFrames"), flags)
    if frame.__puiPresentationFrame then
      label:SetText(unit == "target" and "Humanoid · Orc" or "Elemental")
      label:Show()
    else
      frame:EnableElement("PUICreatureText")
      UpdateCreatureText(frame)
    end
  end
  ConfigureCreatureText = P:Def("ConfigureCreatureText", ConfigureCreatureText)
end

local function ConfigureRaidLabelBox(fontString, row, healthBar, isRaid, isPreview)
  if not isRaid then
    if isPreview then
      fontString:SetHeight(0)
      fontString:SetJustifyV("MIDDLE")
    end
    return
  end

  local onePixel = PixelUtil.GetNearestPixelSize(1, fontString:GetEffectiveScale(), 1)
  local heightPixels = math_ceil(fontString:GetLineHeight() / onePixel - PIXEL_ROUNDING_TOLERANCE)
  if row == "MIDDLE" then
    -- Match the bar's height parity so a centred box has whole-pixel edges.
    local healthPixels = math_floor(healthBar:GetHeight() / onePixel + 0.5)
    heightPixels = heightPixels + (healthPixels - heightPixels) % 2
  end
  fontString:SetHeight(heightPixels * onePixel)
  fontString:SetJustifyV(row)
end

function Text.ApplyUnitTextLayout(frame, unit, cfg, useConfigText, groupKind)
  local healthBar = frame.Health
  local isRaid = groupKind == "raid"
  local isPreview = frame.__puiPresentationFrame == true
  local textCfg = cfg.text
  local _, _, _, healthAnchor, healthDX, healthDY = Text.ResolveFontForText(unit, "health", cfg, useConfigText)

  local _, _, _, nameAnchor, nameDX, nameDY = Text.ResolveFontForText(unit, "name", cfg, useConfigText)
  frame.__puiNameAnchor = nameAnchor
  local nameJustifyH = ResolveHorizontalJustification(nameAnchor, "LEFT")
  local nameRow = GetAnchorRow(nameAnchor)

  frame.NameText:ClearAllPoints()
  frame.NameText:SetJustifyH(nameJustifyH)
  frame.NameText:SetWidth(0)
  ConfigureRaidLabelBox(frame.NameText, nameRow, healthBar, isRaid, isPreview)

  local leftPoint = GetAnchorEdgePoint(nameAnchor, "LEFT")
  local rightPoint = GetAnchorEdgePoint(nameAnchor, "RIGHT")
  local maxInset = math_max(0, healthBar:GetWidth() - Round(1))
  if isRaid and nameJustifyH == "LEFT" then
    local rightOffset = nameDX - math_min(math_abs(nameDX), maxInset)
    frame.NameText:SetPoint(leftPoint, healthBar, leftPoint, nameDX, nameDY)
    frame.NameText:SetPoint(rightPoint, healthBar, rightPoint, rightOffset, nameDY)
  else
    local leftInset = math_min(math_max(nameDX, 0), maxInset)
    local rightInset = -math_min(math_max(-nameDX, 0), maxInset)
    local sameRow = not isRaid
      and nameRow == GetAnchorRow(healthAnchor)
      and textCfg.hideHealthText ~= true
      and textCfg.healthMode ~= "HIDE"

    if sameRow then
      local healthSide = ResolveHorizontalJustification(healthAnchor, "RIGHT")
      local verticalOffset = nameDY - healthDY
      local spacing = Round(3)

      if healthSide == "LEFT" or (healthSide == "CENTER" and nameJustifyH == "RIGHT") then
        frame.NameText:SetPoint(leftPoint, frame.HealthText, GetAnchorEdgePoint(healthAnchor, "RIGHT"), spacing, verticalOffset)
        frame.NameText:SetPoint(rightPoint, healthBar, rightPoint, rightInset, nameDY)
      else
        frame.NameText:SetPoint(leftPoint, healthBar, leftPoint, leftInset, nameDY)
        frame.NameText:SetPoint(rightPoint, frame.HealthText, GetAnchorEdgePoint(healthAnchor, "LEFT"), -spacing, verticalOffset)
      end
    else
      frame.NameText:SetPoint(leftPoint, healthBar, leftPoint, leftInset, nameDY)
      frame.NameText:SetPoint(rightPoint, healthBar, rightPoint, rightInset, nameDY)
    end
  end

  frame.NameText:SetMaxLines(1)
  frame.NameText:SetWordWrap(false)

  frame.__puiHealthAnchor = healthAnchor
  frame.HealthText:ClearAllPoints()
  frame.HealthText:SetJustifyH(ResolveHorizontalJustification(healthAnchor, "RIGHT"))
  local healthRow = GetAnchorRow(healthAnchor)
  if isRaid and textCfg.healthMode == "PERCENT" then
    frame.HealthText:SetWidth(healthBar:GetWidth())
    frame.HealthText:SetHeight(0)
    frame.HealthText:SetJustifyV(healthRow)
  else
    ConfigureRaidLabelBox(frame.HealthText, healthRow, healthBar, isRaid, isPreview)
    if isRaid then
      frame.HealthText:SetWidth(0)
    end
  end

  frame.HealthText:SetPoint(healthAnchor, healthBar, healthAnchor, healthDX, healthDY)

  local _, _, _, powerAnchor, powerDX, powerDY = Text.ResolveFontForText(unit, "power", cfg, useConfigText)
  frame.PowerText:ClearAllPoints()
  frame.PowerText:SetJustifyH(ResolveHorizontalJustification(powerAnchor, "RIGHT"))
  frame.PowerText:SetPoint(powerAnchor, frame.Power, powerAnchor, powerDX, powerDY)
end

function Text.RefreshTextForFrame(frame, fontRev)
  local unit = frame.__puiConfigUnit
  if not unit or frame.__puiElementsPaused == true then
    return
  end

  local ufDB = ns.UnitFrames.db.profile
  local cfg = frame.config

  Text.ApplyFrame(frame, unit, cfg, fontRev, {
    forceNoPower = frame.__puiForceNoPower == true,
    groupKind = frame.__puiGroupKind,
    useConfigText = frame.__puiUseConfigText == true,
    colors = cfg.colors or ufDB.colors,
  })
end

function Text.TagOrClearFrame(frame, fontString, tagString)
  if tagString == "" then
    fontString:Hide()

    if fontString.__puiTagString then
      frame:Untag(fontString)
      fontString.__puiTagString = nil
    end

    fontString:SetText("")
    return
  end

  if fontString.__puiTagString ~= tagString and not frame.__puiPresentationFrame then
    if fontString.__puiTagString then
      frame:Untag(fontString)
    end

    frame:Tag(fontString, tagString)
    fontString.__puiTagString = tagString
    fontString:UpdateTag()
  end

  fontString:Show()
end

local function CreateTextRegions(frame)
  local parent = CreateFrame("Frame", nil, frame.RaisedElementParent)
  parent:SetAllPoints(frame.RaisedElementParent)
  parent:EnableMouse(false)
  frame.TextParent = parent

  frame.NameText = parent:CreateFontString(nil, "OVERLAY", "PleebUI_UnitFrameTextTemplate")
  frame.HealthText = parent:CreateFontString(nil, "OVERLAY", "PleebUI_UnitFrameTextTemplate")
  frame.PowerText = parent:CreateFontString(nil, "OVERLAY", "PleebUI_UnitFrameTextTemplate")
end

local function ApplyTextFonts(frame, unit, cfg, useConfigText)
  Text.ApplyUnitTextFont(frame.NameText, unit, "name", cfg, useConfigText)
  Text.ApplyUnitTextFont(frame.HealthText, unit, "health", cfg, useConfigText)
  Text.ApplyUnitTextFont(frame.PowerText, unit, "power", cfg, useConfigText)
end

function Text.Construct(frame, unit, cfg, deferLayout)
  if not frame.TextParent then
    CreateTextRegions(frame)
  end

  local useConfigText = frame.__puiUseConfigText == true
  ApplyTextFonts(frame, unit, cfg, useConfigText)

  if deferLayout ~= true then
    Text.ApplyUnitTextLayout(frame, unit, cfg, useConfigText, frame.__puiGroupKind)
  end

  frame.__puiTextConstructedUnit = unit
end

local CLASSIFICATION_ATLAS = {
  elite = "nameplates-icon-elite-gold",
  worldboss = "nameplates-icon-elite-gold",
  rareelite = "nameplates-icon-elite-silver",
  rare = "nameplates-icon-rareelite",
}
local FRIENDLY_LEVEL_COLOR = { r = 1, g = 0.82, b = 0 }

local function ApplyHealthDifficultyColor(frame, color)
  frame.__puiHealthDifficultyColor = color
  frame.HealthText:SetTextColor(
    color and color.r or frame.__puiHealthTextColorR or 1,
    color and color.g or frame.__puiHealthTextColorG or 1,
    color and color.b or frame.__puiHealthTextColorB or 1,
    frame.__puiHealthTextColorA or 1
  )
end

local function ApplyClassificationBadge(frame, atlas)
  local badge = frame.ClassificationBadge
  if atlas then
    badge:SetAtlas(atlas)
    badge:Show()
  elseif badge then
    badge:Hide()
  end
end

local function UpdateUnitDifficulty(frame, event, unit)
  if (event == "UNIT_LEVEL" or event == "UNIT_FACTION" or event == "UNIT_CLASSIFICATION_CHANGED")
    and unit ~= frame.__unit then return end
  unit = frame.__unit

  local color, atlas
  local exists = unit and UnitExists(unit)
  if not issecretvalue(exists) and exists then
    if frame.__puiColorHealthByDifficulty then
      local attackable = UnitCanAttack("player", unit)
      if not issecretvalue(attackable) then
        if attackable then
          local difficulty = C_PlayerInfo.GetContentDifficultyCreatureForPlayer(unit)
          if not issecretvalue(difficulty) then
            color = GetDifficultyColor(difficulty)
          end
        else
          color = FRIENDLY_LEVEL_COLOR
        end
      end
    end

    if frame.__puiShowClassification and (frame.__puiClassificationInInstances or not IsInInstance()) then
      local classification = UnitClassification(unit)
      if not issecretvalue(classification) then
        atlas = CLASSIFICATION_ATLAS[classification]
      end
    end
  end

  if frame.__puiColorHealthByDifficulty then
    ApplyHealthDifficultyColor(frame, color)
  end
  ApplyClassificationBadge(frame, atlas)
end

local function EnableUnitDifficulty(frame)
  if not frame.__puiColorHealthByDifficulty and not frame.__puiShowClassification then return end

  frame:RegisterEvent("UNIT_LEVEL", UpdateUnitDifficulty)
  frame:RegisterEvent("UNIT_FACTION", UpdateUnitDifficulty)
  frame:RegisterEvent("UNIT_CLASSIFICATION_CHANGED", UpdateUnitDifficulty)
  frame:RegisterEvent("PLAYER_LEVEL_UP", UpdateUnitDifficulty, true)
  frame:RegisterEvent("ZONE_CHANGED_NEW_AREA", UpdateUnitDifficulty, true)
  return true
end

local function DisableUnitDifficulty(frame)
  frame:UnregisterEvent("UNIT_LEVEL", UpdateUnitDifficulty)
  frame:UnregisterEvent("UNIT_FACTION", UpdateUnitDifficulty)
  frame:UnregisterEvent("UNIT_CLASSIFICATION_CHANGED", UpdateUnitDifficulty)
  frame:UnregisterEvent("PLAYER_LEVEL_UP", UpdateUnitDifficulty)
  frame:UnregisterEvent("ZONE_CHANGED_NEW_AREA", UpdateUnitDifficulty)
  ApplyHealthDifficultyColor(frame, nil)
  ApplyClassificationBadge(frame, nil)
end

ns.oUF:AddElement("PUIUnitDifficulty", UpdateUnitDifficulty, EnableUnitDifficulty, DisableUnitDifficulty)

local function ConfigureUnitDifficulty(frame, unit, cfg, textCfg, hpMode)
  local target = unit == "target"
  local boss = unit:match("^boss%d+$") ~= nil
  if not target and not boss then return end

  local colorHealth = hpMode ~= "HIDE" and textCfg.colorHealthByDifficulty == true
  local showBadge = target and cfg.showClassification == true
  if showBadge and not frame.ClassificationBadge then
    local badge = frame.TextParent:CreateTexture(nil, "OVERLAY")
    Pixel.Size(badge, 16, 16)
    Pixel.Point(badge, "LEFT", frame.Health, "RIGHT", 2, 0)
    frame.ClassificationBadge = badge
  end

  if frame.__puiColorHealthByDifficulty and not colorHealth then
    ApplyHealthDifficultyColor(frame, nil)
  end
  frame.__puiColorHealthByDifficulty = colorHealth
  frame.__puiShowClassification = showBadge
  frame.__puiClassificationInInstances = cfg.classificationInInstances == true

  if frame.__puiPresentationFrame then
    ApplyHealthDifficultyColor(frame, colorHealth and GetDifficultyColor(Enum.RelativeContentDifficulty.Difficult) or nil)
    ApplyClassificationBadge(frame, showBadge and CLASSIFICATION_ATLAS.rareelite or nil)
  elseif colorHealth or showBadge then
    frame:EnableElement("PUIUnitDifficulty")
    UpdateUnitDifficulty(frame)
  else
    frame:DisableElement("PUIUnitDifficulty")
  end
end

function Text.ApplyTextColors(frame, colors)
  -- A unit with its own bar color has no text colors saved.
  local nameColor = colors.nameText or DEFAULT_TEXT_COLOR

  local function Apply(fontString, cachePrefix, color)
    local r, g, b, a = color[1], color[2], color[3], color[4] or 1

    if frame[cachePrefix .. "R"] == r
      and frame[cachePrefix .. "G"] == g
      and frame[cachePrefix .. "B"] == b
      and frame[cachePrefix .. "A"] == a
    then
      return
    end

    frame[cachePrefix .. "R"] = r
    frame[cachePrefix .. "G"] = g
    frame[cachePrefix .. "B"] = b
    frame[cachePrefix .. "A"] = a
    local difficultyColor = fontString == frame.HealthText and frame.__puiHealthDifficultyColor
    if difficultyColor then
      fontString:SetTextColor(difficultyColor.r, difficultyColor.g, difficultyColor.b, a)
    else
      fontString:SetTextColor(r, g, b, a)
    end
  end

  Apply(frame.NameText, "__puiNameTextColor", nameColor)
  Apply(frame.HealthText, "__puiHealthTextColor", colors.healthText or nameColor)
  Apply(frame.PowerText, "__puiPowerTextColor", colors.powerText or nameColor)
end

local HEALTH_TEXT_INTERVAL = 0.1
local HEALTH_TEXTS_PER_FRAME = 8
local healthTextQueue = {}
local healthTextHead = 1
local healthTextTail = 0
local healthTextBatchEnd = 0
local nextHealthTextBatch = 0
local healthTextFrame = CreateFrame("Frame")
healthTextFrame:Hide()

local function QueueHealthText(frame)
  local text = frame.HealthText
  if text.__puiHealthTextQueued then return end

  text.__puiHealthTextQueued = true
  healthTextTail = healthTextTail + 1
  healthTextQueue[healthTextTail] = text
  healthTextFrame:Show()
end

local function FlushHealthTexts()
  if healthTextHead > healthTextBatchEnd then
    local now = GetTime()
    if now < nextHealthTextBatch then return end

    nextHealthTextBatch = now + HEALTH_TEXT_INTERVAL
    healthTextBatchEnd = healthTextTail
  end

  local last = math_min(healthTextHead + HEALTH_TEXTS_PER_FRAME - 1, healthTextBatchEnd)
  for index = healthTextHead, last do
    local text = healthTextQueue[index]
    healthTextQueue[index] = nil
    text.__puiHealthTextQueued = nil
    if text.UpdateTag and text:IsVisible() then
      text:UpdateTag()
    end
  end
  healthTextHead = last + 1

  if healthTextHead > healthTextTail then
    healthTextHead = 1
    healthTextTail = 0
    healthTextBatchEnd = 0
    healthTextFrame:Hide()
  end
end

local function EnableGroupHealthText(frame)
  if not frame.__puiGroupHealthText then return end

  frame:RegisterEvent("UNIT_HEALTH", QueueHealthText)
  frame:RegisterEvent("UNIT_MAXHEALTH", QueueHealthText)
  frame:RegisterEvent("UNIT_CONNECTION", QueueHealthText)
  frame:RegisterEvent("PLAYER_FLAGS_CHANGED", QueueHealthText)
  return true
end

local function DisableGroupHealthText(frame)
  frame:UnregisterEvent("UNIT_HEALTH", QueueHealthText)
  frame:UnregisterEvent("UNIT_MAXHEALTH", QueueHealthText)
  frame:UnregisterEvent("UNIT_CONNECTION", QueueHealthText)
  frame:UnregisterEvent("PLAYER_FLAGS_CHANGED", QueueHealthText)
end

FlushHealthTexts = P:Def("FlushHealthTexts", FlushHealthTexts)
EnableGroupHealthText = P:Def("EnableGroupHealthText", EnableGroupHealthText)
DisableGroupHealthText = P:Def("DisableGroupHealthText", DisableGroupHealthText)
healthTextFrame:SetScript("OnUpdate", FlushHealthTexts)
ns.oUF:AddElement("PUIGroupHealthText", nil, EnableGroupHealthText, DisableGroupHealthText)

local function ConfigureGroupHealthText(frame, showText)
  frame.__puiGroupHealthText = showText
  if frame.__puiUF_oUFInitialized ~= true then return end

  if showText then
    frame:EnableElement("PUIGroupHealthText")
  else
    frame:DisableElement("PUIGroupHealthText")
  end
end

function Text.ApplyFrame(frame, unit, cfg, fontRev, opts)
  local groupKind = opts.groupKind or frame.__puiGroupKind

  local useConfigText = opts.useConfigText == true or frame.__puiUseConfigText == true
  frame.__puiUseConfigText = useConfigText

  if frame.__puiTextConstructedUnit ~= unit then
    Text.Construct(frame, unit, cfg)
    frame.__puiTextApplyUnit = nil
    frame.__puiTextLayoutUnit = nil
  end

  local textCfg = cfg.text
  local hideNameText = textCfg.hideNameText == true
  local hideHealthText = textCfg.hideHealthText == true
  local showHealth = not hideHealthText
  local hpMode = showHealth and textCfg.healthMode or "HIDE"
  local ufDB = ns.UnitFrames.db.profile
  local ppMode = textCfg.powerMode or ufDB.text.powerMode
  local shortenValues = ShouldShortenValues(textCfg, ufDB)
  local healthTags = shortenValues and SHORT_HEALTH_TAGS or HEALTH_TAGS
  local defaultHealthTag = shortenValues and SHORT_DEFAULT_HEALTH_TAG or DEFAULT_HEALTH_TAG
  local powerTags = shortenValues and SHORT_POWER_TAGS or POWER_TAGS
  local defaultPowerTag = shortenValues and SHORT_DEFAULT_POWER_TAG or DEFAULT_POWER_TAG
  local globalPowerText = ufDB.powerText
  local powerBar = frame.Power
  local showPower = cfg.showPower ~= false and opts.forceNoPower ~= true and powerBar:IsShown()

  if not useConfigText and globalPowerText.enabled == false then
    ppMode = "HIDE"
    showPower = false
  end

  local textKey = Text.GetConfigTextKey(cfg)
  local classColoredNames = opts.colors.useClassForNames == true
  local showLevel = textCfg.showLevel == true
  local creatureSize
  if ns.Client.IsForever and textCfg.showCreatureType and (unit == "target" or unit:match("^boss%d+$")) then
    creatureSize = textCfg.creatureFontSize
  end
  local nameTag = "[pui:name]"
  if ns.Client.IsForever then
    nameTag = NAME_TAGS[textCfg.nameFormat] or NAME_TAGS.full
  end

  if frame.__puiTextApplyUnit ~= unit
    or frame.__puiTextApplyUseConfigText ~= useConfigText
    or frame.__puiTextApplyFontRev ~= fontRev
    or frame.__puiTextApplyHealthMode ~= hpMode
    or frame.__puiTextApplyPowerMode ~= ppMode
    or frame.__puiTextApplyShortenValues ~= shortenValues
    or frame.__puiTextApplyHideNameText ~= hideNameText
    or frame.__puiTextApplyShowLevel ~= showLevel
    or frame.__puiCreatureSize ~= creatureSize
    or frame.__puiTextApplyNameTag ~= nameTag
    or frame.__puiTextApplyShowHealth ~= showHealth
    or frame.__puiTextApplyShowPower ~= showPower
    or frame.__puiTextApplyConfigKey ~= textKey
    or frame.__puiTextApplyClassColoredNames ~= classColoredNames
  then
    if frame.__puiFontRev ~= fontRev or frame.__puiTextConfigKey ~= textKey then
      ApplyTextFonts(frame, unit, cfg, useConfigText)
      frame.__puiFontRev = fontRev
      frame.__puiTextConfigKey = textKey
    end

    if ns.Client.IsForever and (creatureSize or frame.CreatureText) then
      ConfigureCreatureText(frame, unit, creatureSize)
    end

    frame.__puiTextApplyUnit = unit
    frame.__puiTextApplyUseConfigText = useConfigText
    frame.__puiTextApplyFontRev = fontRev
    frame.__puiTextApplyHealthMode = hpMode
    frame.__puiTextApplyPowerMode = ppMode
    frame.__puiTextApplyShortenValues = shortenValues
    frame.__puiTextApplyHideNameText = hideNameText
    frame.__puiTextApplyShowLevel = showLevel
    frame.__puiTextApplyNameTag = nameTag
    frame.__puiTextApplyShowHealth = showHealth
    frame.__puiTextApplyShowPower = showPower
    frame.__puiTextApplyConfigKey = textKey
    frame.__puiTextApplyClassColoredNames = classColoredNames

    if hideNameText then
      Text.TagOrClearFrame(frame, frame.NameText, "")
    else
      Text.TagOrClearFrame(
        frame,
        frame.NameText,
        (showLevel and "[pui:level] " or "") .. (classColoredNames and "[raidcolor]" .. nameTag .. "|r" or nameTag)
      )
    end

    if ns.Client.IsForever and groupKind == "party" and not frame.isChild then
      local partyHealthTags = shortenValues and SHORT_PARTY_HEALTH_TAGS or PARTY_HEALTH_TAGS
      Text.TagOrClearFrame(frame, frame.HealthText, partyHealthTags[hpMode] or partyHealthTags.CUR_MAX)
    else
      local healthTag = healthTags[hpMode] or defaultHealthTag
      if groupKind then
        healthTag = healthTag:gsub("%[([%w:]+)", "[pui:health:%1")
      end
      Text.TagOrClearFrame(frame, frame.HealthText, healthTag)
    end
    if groupKind and not frame.__puiPresentationFrame then
      ConfigureGroupHealthText(frame, hpMode ~= "HIDE")
    end

    if showPower then
      local powerTag = powerTags[ppMode] or defaultPowerTag
      if powerBar.frequentUpdates then
        powerTag = powerTag:gsub("%[([%w:]+)", "[pui:power:%1")
      end
      Text.TagOrClearFrame(frame, frame.PowerText, powerTag)
    else
      Text.TagOrClearFrame(frame, frame.PowerText, "")
    end
  end

  local healthBar = frame.Health
  local healthWidth = Round(healthBar:GetWidth())
  local healthHeight = Round(healthBar:GetHeight())
  local powerWidth = Round(powerBar:GetWidth())
  local powerHeight = Round(powerBar:GetHeight())

  if frame.__puiTextLayoutFontRev ~= fontRev
    or frame.__puiTextLayoutUnit ~= unit
    or frame.__puiTextLayoutGroupKind ~= groupKind
    or frame.__puiTextLayoutUseConfigText ~= useConfigText
    or frame.__puiTextLayoutConfigKey ~= textKey
    or frame.__puiTextLayoutHealthMode ~= hpMode
    or frame.__puiTextLayoutPowerMode ~= ppMode
    or frame.__puiTextLayoutHideNameText ~= hideNameText
    or frame.__puiTextLayoutCreatureSize ~= creatureSize
    or frame.__puiTextLayoutShowHealth ~= showHealth
    or frame.__puiTextLayoutShowPower ~= showPower
    or frame.__puiTextLayoutHealthWidth ~= healthWidth
    or frame.__puiTextLayoutHealthHeight ~= healthHeight
    or frame.__puiTextLayoutPowerWidth ~= powerWidth
    or frame.__puiTextLayoutPowerHeight ~= powerHeight
  then
    frame.__puiTextLayoutFontRev = fontRev
    frame.__puiTextLayoutUnit = unit
    frame.__puiTextLayoutGroupKind = groupKind
    frame.__puiTextLayoutUseConfigText = useConfigText
    frame.__puiTextLayoutConfigKey = textKey
    frame.__puiTextLayoutHealthMode = hpMode
    frame.__puiTextLayoutPowerMode = ppMode
    frame.__puiTextLayoutHideNameText = hideNameText
    frame.__puiTextLayoutCreatureSize = creatureSize
    frame.__puiTextLayoutShowHealth = showHealth
    frame.__puiTextLayoutShowPower = showPower
    frame.__puiTextLayoutHealthWidth = healthWidth
    frame.__puiTextLayoutHealthHeight = healthHeight
    frame.__puiTextLayoutPowerWidth = powerWidth
    frame.__puiTextLayoutPowerHeight = powerHeight

    if ns.Client.IsForever and creatureSize then
      local reserveSides = showPower and ppMode ~= "HIDE"
      frame.CreatureText:SetWidth(Round(cfg.width * (reserveSides and 0.6 or 1)))
    end
    Text.ApplyUnitTextLayout(frame, unit, cfg, useConfigText, groupKind)
  end

  Text.ApplyTextColors(frame, opts.colors)
  ConfigureUnitDifficulty(frame, unit, cfg, textCfg, hpMode)
end

  GetAnchorRow = P:Def("Text.GetAnchorRow", GetAnchorRow)
  GetAnchorEdgePoint = P:Def("Text.GetAnchorEdgePoint", GetAnchorEdgePoint)
  ResolveHorizontalJustification = P:Def("Text.ResolveHorizontalJustification", ResolveHorizontalJustification)
  ShouldShortenValues = P:Def("Text.ShouldShortenValues", ShouldShortenValues)
  Text.GetUnitTextConfig = P:Def("Text.GetUnitTextConfig", Text.GetUnitTextConfig)
  PickTextValue = P:Def("PickTextValue", PickTextValue)
  Text.ResolveFontForText = P:Def("Text.ResolveFontForText", Text.ResolveFontForText)
  Text.ApplyUnitTextFont = P:Def("Text.ApplyUnitTextFont", Text.ApplyUnitTextFont)
  Text.ApplyUnitTextLayout = P:Def("Text.ApplyUnitTextLayout", Text.ApplyUnitTextLayout)
  Text.RefreshTextForFrame = P:Def("Text.RefreshTextForFrame", Text.RefreshTextForFrame)
  Text.TagOrClearFrame = P:Def("Text.TagOrClearFrame", Text.TagOrClearFrame)
  CreateTextRegions = P:Def("Text.CreateTextRegions", CreateTextRegions)
  ApplyTextFonts = P:Def("Text.ApplyTextFonts", ApplyTextFonts)
  Text.Construct = P:Def("Text.Construct", Text.Construct)
  Text.ApplyTextColors = P:Def("Text.ApplyTextColors", Text.ApplyTextColors)
  ConfigureGroupHealthText = P:Def("ConfigureGroupHealthText", ConfigureGroupHealthText)
  Text.ApplyFrame = P:Def("Text.ApplyFrame", Text.ApplyFrame)
  Text.GetConfigTextKey = P:Def("Text.GetConfigTextKey", Text.GetConfigTextKey)

-- Shared oUF tag registration and nickname tag runtime helpers.

local Tags = {}
ns.UFTags = Tags

local UnitExists = _G.UnitExists
local UnitName = _G.UnitName
local UnitHealth = _G.UnitHealth
local UnitPower = _G.UnitPower
local UnitPowerMax = _G.UnitPowerMax
local issecretvalue = _G.issecretvalue
local AbbreviateLargeNumbers = _G.AbbreviateLargeNumbers
local UseNSRTNicknames = false
local NSRT_NICKNAME_EVENT = "NSRT_NICKNAME_UPDATED"
P = ns.Pleebug:DropIn(Tags, { name = "UnitFrames.Tags" })

local function RefreshNicknameSetting()
  UseNSRTNicknames = ns.UnitFrames.db.profile.text.useNSRTNicknames == true
end

local nameConstants = Constants and Constants.CharacterNameSeparatorConsts
local SURNAME_SEPARATOR = nameConstants and nameConstants.CHARACTERNAME_SURNAME_SEPARATOR or " "

function Tags.FormatCharacterName(name, surname, format, hideSurname)
  if issecretvalue(name) or issecretvalue(surname) then return name end
  if type(name) ~= "string" or type(surname) ~= "string" or surname == "" then return name end

  local suffix = SURNAME_SEPARATOR .. surname
  local hasSurname = name:sub(-#suffix) == suffix
  if hideSurname or format == "first" then
    return hasSurname and name:sub(1, -#suffix - 1) or name
  elseif format == "last" then
    return surname
  end
  return hasSurname and name or name .. suffix
end

function Tags.GetDisplayName(unit, format)
  local fallback, surname = UnitName(unit)
  if ns.Client.IsForever and format and not issecretvalue(fallback) and not issecretvalue(surname) and surname and surname ~= "" then
    local hideSurname = false
    if not C_PlayerInfo.ShouldDisplaySurname() then
      local isSelf = UnitIsUnit(unit, "player")
      hideSurname = issecretvalue(isSelf) or isSelf
    end
    fallback = Tags.FormatCharacterName(fallback, surname, format, hideSurname)
  end

  if issecretvalue(fallback) then return fallback end

  if UseNSRTNicknames ~= true then
    return fallback
  end

  local api = _G.NSAPI
  if not api or type(api.GetName) ~= "function" then
    return fallback
  end

  local displayName = api:GetName(unit)
  if issecretvalue(displayName) then
    return displayName
  end

  return displayName or fallback
end

local function RegisterTag(oUF, name, events, method)
  oUF.Tags.Methods[name] = method
  oUF.Tags.Events[name] = events
  oUF.Tags:RefreshEvents(name)
  oUF.Tags:RefreshMethods(name)
end

function Tags.RegisterOUFTags()
  RefreshNicknameSetting()

  local oUF = ns.oUF

  local nameEvents = "UNIT_NAME_UPDATE PLAYER_ENTERING_WORLD"
  if ns.Client.IsForever then
    nameEvents = nameEvents .. " CVAR_UPDATE"
    oUF.Tags.SharedEvents.CVAR_UPDATE = true
  end
  RegisterTag(oUF, "pui:name", nameEvents, function(u, _, format)
    if not u then return "" end
    local exists = UnitExists(u)
    if issecretvalue(exists) or not exists then return "" end

    return Tags.GetDisplayName(u, format)
  end)

  RegisterTag(oUF, "pui:level", "UNIT_LEVEL PLAYER_LEVEL_UP", function(u)
    local exists = UnitExists(u)
    if issecretvalue(exists) or not exists then return "" end

    local level = _G.UnitEffectiveLevel(u)
    if issecretvalue(level) then return level end
    return level > 0 and level or "??"
  end)

  RegisterTag(oUF, "pui:curhp", "UNIT_HEALTH UNIT_MAXHEALTH", function(u)
    if not u or not UnitExists(u) then
      return ""
    end

    return AbbreviateLargeNumbers(UnitHealth(u))
  end)

  RegisterTag(oUF, "pui:curpp", "UNIT_DISPLAYPOWER UNIT_POWER_UPDATE UNIT_MAXPOWER", function(u)
    if not u or not UnitExists(u) then
      return ""
    end

    return AbbreviateLargeNumbers(UnitPower(u))
  end)

  RegisterTag(oUF, "pui:maxpp", "UNIT_DISPLAYPOWER UNIT_MAXPOWER", function(u)
    if not u or not UnitExists(u) then
      return ""
    end

    return AbbreviateLargeNumbers(UnitPowerMax(u))
  end)

  -- Group frames refresh these from their own unit's events instead of the shared tag events.
  for _, name in ipairs({ "curhp", "maxhp", "perhp", "pui:curhp" }) do
    RegisterTag(oUF, "pui:health:" .. name, "", oUF.Tags.Methods[name])
  end

  if ns.Client.IsForever then
    local methods = oUF.Tags.Methods
    local dead = methods.dead
    RegisterTag(oUF, "pui:health:dead", "", dead)
    RegisterTag(oUF, "pui:partyhp", "", function(unit, _, healthTag)
      if not dead(unit) then
        return methods[healthTag](unit)
      end
    end)

    -- The player power element drives these tags directly after updating the bar.
    for _, name in ipairs({ "curpp", "maxpp", "perpp", "pui:curpp", "pui:maxpp" }) do
      RegisterTag(oUF, "pui:power:" .. name, "", oUF.Tags.Methods[name])
    end
  end

  oUF.Tags.SharedEvents.PLAYER_ENTERING_WORLD = true
end

local function RefreshFrameTags(frame)
  if frame.NameText and frame.NameText.UpdateTag then
    frame.NameText:UpdateTag()
  end
end

function Tags.RefreshAllNicknameTags()
  local objects = ns.oUF.objects

  for i = 1, #objects do
    RefreshFrameTags(objects[i])
  end
end

function Tags.RefreshNicknames()
  RefreshNicknameSetting()
  Tags.RefreshAllNicknameTags()
  ns.PublicAPI:_NotifyUnitFrameDisplayNameChanged()
end

function Tags.RegisterNicknameCallback()
  local api = _G.NSAPI
  if Tags._nicknameCallbackRegistered == true
    or not api
    or type(api.RegisterCallback) ~= "function"
  then
    return
  end

  api.RegisterCallback(Tags, NSRT_NICKNAME_EVENT, Tags.RefreshNicknames)
  Tags._nicknameCallbackRegistered = true
end

function Tags.UnregisterNicknameCallback()
  if Tags._nicknameCallbackRegistered ~= true then
    return
  end

  local api = _G.NSAPI
  if api and type(api.UnregisterCallback) == "function" then
    api.UnregisterCallback(Tags, NSRT_NICKNAME_EVENT)
  end

  Tags._nicknameCallbackRegistered = nil
end

  RefreshNicknameSetting = P:Def("RefreshNicknameSetting", RefreshNicknameSetting)
  Tags.RegisterOUFTags = P:Def("Tags.RegisterOUFTags", Tags.RegisterOUFTags)
  RefreshFrameTags = P:Def("RefreshFrameTags", RefreshFrameTags)
  Tags.RefreshAllNicknameTags = P:Def("Tags.RefreshAllNicknameTags", Tags.RefreshAllNicknameTags)
  Tags.RefreshNicknames = P:Def("Tags.RefreshNicknames", Tags.RefreshNicknames)
  Tags.RegisterNicknameCallback = P:Def("Tags.RegisterNicknameCallback", Tags.RegisterNicknameCallback)
  Tags.UnregisterNicknameCallback = P:Def("Tags.UnregisterNicknameCallback", Tags.UnregisterNicknameCallback)
  Tags.GetDisplayName = P:Def("Tags.GetDisplayName", Tags.GetDisplayName)
  RegisterTag = P:Def("RegisterTag", RegisterTag)
