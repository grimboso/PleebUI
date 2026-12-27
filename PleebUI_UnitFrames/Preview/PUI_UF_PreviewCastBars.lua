local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local P = ns.Pleebug:DropIn({})
local _G = _G
local CreateFrame = _G.CreateFrame
local RAID_CLASS_COLORS = _G.RAID_CLASS_COLORS
local math_max = _G.math.max
local math_min = _G.math.min
local pairs = _G.pairs
local Shared = ns.UFPreviewShared
local GetPreviewScale = Shared.GetPreviewScale

local CASTBAR_PREVIEW_SPELL = "An Exceptionally Long Spell Name"
local CASTBAR_PREVIEW_TARGET = "Training Target"
local CASTBAR_PREVIEW_ICON = "Interface\\Icons\\Spell_Fire_Fireball02"

local function RenderCastbarSettingsPreview(box, context)
  local path = context.optionsPath
  local nestedPet = path[2] == "player" and path[3] == "pet"
  local pageKey = nestedPet and path[4] or path[3]
  local castbarPage = pageKey == "castbar" or pageKey == "instantCast" or pageKey == "empower"
  local bars = box.__puiSettingsCastbarSamples

  if bars then
    for _, bar in pairs(bars) do
      bar:Hide()
    end
  end

  if not castbarPage then
    return false
  end

  local CastBar = ns.Modules.CastBar
  local unit = context.unitKey == "boss" and "boss1" or context.unitKey
  local cfg = CastBar:GetUnitConfig(unit)

  if CastBar.db.profile.enabled == false or cfg.enabled == false then
    return true
  end

  if not bars then
    bars = {}
    box.__puiSettingsCastbarSamples = bars
  end

  local bar = bars[unit]

  if not bar then
    local owner = CreateFrame("Frame", nil, box:GetCanvas())
    owner:SetAllPoints(box:GetCanvas())
    owner:SetFrameLevel(box:GetCanvas():GetFrameLevel() + 100)

    bar = CastBar.CreateCastBarFrame(owner, unit, { skipMover = true })
    bar.__puiTestPresentation = true
    bar.__puiTestState = {}
    bars[unit] = bar
  end

  bar.__puiTestTargetName = CASTBAR_PREVIEW_TARGET
  if cfg.useClassColor == true then
    local color = RAID_CLASS_COLORS.MAGE
    bar.__puiTestColor = { color.r, color.g, color.b, 1 }
  elseif cfg.useCustomColor == true then
    bar.__puiTestColor = cfg.customColor
  else
    bar.__puiTestColor = cfg.color
  end

  CastBar:UpdateUnitLayout(unit, cfg, bar, true)

  local width = bar:GetWidth()
  local left = -width * 0.5
  local right = width * 0.5
  local bottom = -bar:GetHeight() * 0.5
  local top = bar:GetHeight() * 0.5

  if cfg.displayTarget == true then
    local target = cfg.targetText
    local x = target.offX
    local y = target.offY
    local targetWidth = bar.targetText:GetWidth()
    local targetHeight = bar.targetText:GetHeight()

    if target.anchor == "LEFT" then
      left = math_min(left, -width * 0.5 + x - 6 - targetWidth)
      right = math_max(right, -width * 0.5 + x - 6)
      bottom = math_min(bottom, y - targetHeight * 0.5)
      top = math_max(top, y + targetHeight * 0.5)
    elseif target.anchor == "TOP" then
      left = math_min(left, x - targetWidth * 0.5)
      right = math_max(right, x + targetWidth * 0.5)
      top = math_max(top, bar:GetHeight() * 0.5 + y + 6 + targetHeight)
      bottom = math_min(bottom, bar:GetHeight() * 0.5 + y + 6)
    elseif target.anchor == "BOTTOM" then
      left = math_min(left, x - targetWidth * 0.5)
      right = math_max(right, x + targetWidth * 0.5)
      bottom = math_min(bottom, -bar:GetHeight() * 0.5 + y - 6 - targetHeight)
      top = math_max(top, -bar:GetHeight() * 0.5 + y - 6)
    else
      right = math_max(right, width * 0.5 + x + 6 + targetWidth)
      left = math_min(left, width * 0.5 + x + 6)
      bottom = math_min(bottom, y - targetHeight * 0.5)
      top = math_max(top, y + targetHeight * 0.5)
    end
  end

  local canvas = box:GetCanvas()
  local scale = math_max(0.01, math_min(
    GetPreviewScale(context.previewZoom),
    (canvas:GetWidth() - 32) / (right - left),
    (canvas:GetHeight() - 32) / (top - bottom)
  ))
  bar:SetScale(scale)
  bar:ClearAllPoints()
  bar:SetPoint("CENTER", canvas, "CENTER", -(left + right) * 0.5, -(bottom + top) * 0.5)

  bar.icon:SetTexture(CASTBAR_PREVIEW_ICON)
  bar.status:SetMinMaxValues(0, 1)
  bar.status:SetValue(0.62)

  CastBar.SetTestCastVisuals(bar, cfg, CASTBAR_PREVIEW_SPELL)
  CastBar.SetTestTimeText(bar, cfg, 1.8, 3.0)

  bar:Show()
  return true
end
RenderCastbarSettingsPreview = P:Def("RenderCastbarSettingsPreview", RenderCastbarSettingsPreview)

Shared.RenderCastbarSettingsPreview = RenderCastbarSettingsPreview
