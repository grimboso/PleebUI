local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
if not ns.Client.IsForever then return end

local PlayerBuffs = ns.Modules.PlayerBuffs
local Theme = ns.Theme
local HUD = ns.BlizzardHUD
local ICON_CROP = 0.07

local P = ns.Pleebug:DropIn(PlayerBuffs, { name = "Modules.PlayerBuffs" })

local auraButtons
local debuffDisplay = AuraUtil.GetDebuffDisplayInfoTable()
local debuffBorderColors = {}
for _, info in pairs(debuffDisplay) do
  debuffBorderColors[info.basicAtlas] = info.color
  if info.dispelAtlas then debuffBorderColors[info.dispelAtlas] = info.color end
end
local defaultDebuffColor = debuffDisplay.None.color

local function TintDebuffBorder(appearance, atlas)
  local edges = appearance.borderEdges
  if not edges then return end

  local color = defaultDebuffColor
  if not issecretvalue(atlas) then color = debuffBorderColors[atlas] or color end
  if appearance.borderColor == color then return end
  appearance.borderColor = color

  local r, g, b = color:GetRGB()
  for _, edge in pairs(edges) do edge:SetVertexColor(r, g, b) end
end

local function CaptureAuraButtons(frame, kind)
  local font = PlayerBuffs.fonts[kind]
  for _, button in ipairs(frame.auraFrames) do
    if button.Count then
      local duration = button.Duration
      local appearance = {
        button = button,
        kind = kind,
      }
      auraButtons[#auraButtons + 1] = appearance

      if kind == "debuffs" then
        hooksecurefunc(button.DebuffBorder, "SetAtlas", function(_, atlas)
          TintDebuffBorder(appearance, atlas)
        end)
      end

      -- Blizzard reapplies the duration font when creating Edit Mode samples.
      hooksecurefunc(duration, "SetFontObject", function(region, newFont)
        if PlayerBuffs.skinEnabled and not issecretvalue(newFont) and newFont ~= font then
          appearance.durationFont = newFont
          region:SetFontObject(font)
        end
      end)
    end
  end
end

function PlayerBuffs:ApplyRuntimeSettings()
  local enabled = self:IsEnabled() and self:GetSettings().enabled ~= false
  if not enabled and not self.skinEnabled then return end

  if InCombatLockdown() then
    ns.JobQueue:AfterCombat("PlayerBuffs", function() self:ApplyRuntimeSettings() end)
    return
  end

  local wasEnabled = self.skinEnabled
  self.skinEnabled = enabled

  if not enabled then
    for _, appearance in ipairs(auraButtons) do
      local button = appearance.button
      button.Icon:SetTexCoord(0, 1, 0, 1)
      button.Count:SetFontObject(appearance.countFont)
      button.Duration:SetFontObject(appearance.durationFont)
      if appearance.kind == "debuffs" then
        appearance.borderEdges = nil
        button.DebuffBorder:SetAlpha(1)
      end
      ns.IconSkin.ApplySimpleBorder(button.Icon, 0)
    end
    return
  end

  if not auraButtons then
    auraButtons = {}
    CaptureAuraButtons(BuffFrame, "buffs")
    CaptureAuraButtons(BuffFrame.ConsolidatedBuffs.Tooltip.Auras, "buffs")
    CaptureAuraButtons(DebuffFrame, "debuffs")
  end

  self:ApplyFont("buffs")
  self:ApplyFont("debuffs")
  local buffBorder = self:GetBorderThickness("buffs")
  local debuffBorder = self:GetBorderThickness("debuffs")
  local border = Theme.GetColors().border
  for _, appearance in ipairs(auraButtons) do
    local button = appearance.button
    local font = self.fonts[appearance.kind]
    if not wasEnabled then
      appearance.countFont = button.Count:GetFontObject()
      appearance.durationFont = button.Duration:GetFontObject()
    end
    button.Icon:SetTexCoord(ICON_CROP, 1 - ICON_CROP, ICON_CROP, 1 - ICON_CROP)
    button.Count:SetFontObject(font)
    button.Duration:SetFontObject(font)
    if appearance.kind == "debuffs" then
      -- Blizzard's atlas selection supplies the color without reading aura data.
      button.DebuffBorder:SetAlpha(0)
      appearance.borderEdges = ns.IconSkin.ApplySimpleBorder(button.Icon, debuffBorder)
      appearance.borderColor = nil
      TintDebuffBorder(appearance, button.DebuffBorder:GetAtlas())
    else
      ns.IconSkin.ApplySimpleBorder(button.Icon, buffBorder, border)
    end
  end
end

function PlayerBuffs:PreviewTextSize(kind, value)
  if self.skinEnabled and not InCombatLockdown() then self:ApplyFont(kind, value) end
end

function PlayerBuffs.BuildSizeOption(kind, _, option)
  local moverKey = kind == "debuffs" and "PlayerDebuffs" or "PlayerBuffs"
  option.type, option.name = "range", "Frame size (%)"
  option.min, option.max, option.step = 75, HUD.GetMaxScalePercent(moverKey), 5
  option.get = function() return HUD.GetScale(moverKey) * 100 end
  option.set = function(_, value) HUD.SetScale(moverKey, value / 100) end
  return option
end

TintDebuffBorder = P:Def("TintDebuffBorder", TintDebuffBorder)
CaptureAuraButtons = P:Def("CaptureAuraButtons", CaptureAuraButtons)
PlayerBuffs.PreviewTextSize = P:Def("PlayerBuffs.PreviewTextSize", PlayerBuffs.PreviewTextSize)
PlayerBuffs.ApplyRuntimeSettings = P:Def("PlayerBuffs.ApplyRuntimeSettings", PlayerBuffs.ApplyRuntimeSettings)
