local _, ns = ...

local MenuBars = {}
ns.MenuBars = MenuBars

local P = ns.Pleebug:DropIn(MenuBars)
local FrameUtil = ns.FrameUtil
local backdrops = {}
local styled

local function ApplyBackdropColors(backdrop)
  local colors = ns.Theme.GetColors()
  ns.Theme.SetSquareBackdrop(backdrop, { bg = colors.background, border = colors.border }, 1)
end

local function CreateBarBackdrop(frame, inset)
  local backdrop = CreateFrame("Frame", nil, frame, "BackdropTemplate")
  backdrop.ignoreInLayout = true
  backdrop.__puiIsBackdropFrame = true
  backdrop:SetFrameLevel(math.max(0, frame:GetFrameLevel() - 1))
  backdrop:SetPoint("TOPLEFT", frame, "TOPLEFT", inset, -inset)
  backdrop:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -inset, inset)
  ApplyBackdropColors(backdrop)
  backdrops[#backdrops + 1] = backdrop
end

local function SkinBar(bar)
  if bar.BorderArt then
    bar.BorderArt:SetAlpha(0)
  end
  if bar.BackgroundArt then
    bar.BackgroundArt:SetAlpha(0)
  end

  CreateBarBackdrop(bar, 0)
end

local function SkinBagButtons(bar)
  if bar.useDividers then
    bar.useDividers = false
    if bar.HorizontalDividersPool then
      bar.HorizontalDividersPool:ReleaseAll()
      bar.VerticalDividersPool:ReleaseAll()
    end
  end

  for _, button in MainMenuBarBagManager:EnumerateBagButtons() do
    if button == MainMenuBarBackpackButton and not ns.Client.IsForever then
      CreateBarBackdrop(button, -1)
    else
      button:GetNormalTexture():SetAlpha(0)
      button:GetPushedTexture():SetAlpha(0)
      if ns.Client.IsForever and button == KeyRingButton then
        local atlas = "bags-item-slot-keychain"
        if C_Texture.GetAtlasInfo(atlas) then
          local icon = button:CreateTexture(nil, "ARTWORK")
          icon:SetAllPoints(button.icon)
          icon:SetAtlas(atlas)
          button.icon:SetAlpha(0)
        end
      else
        -- Blizzard uses this texture when an equipment bag slot is empty.
        button.backgroundTextureName = nil
        CreateBarBackdrop(button, 1)
      end
    end
  end
end

local function SkinMicroButtons()
  for _, button in ipairs({ MicroMenu:GetChildren() }) do
    if button.Background and button.PushedBackground then
      button.Background:SetAlpha(0)
      button.PushedBackground:SetAlpha(0)
      if button.IconBorder then
        button.IconBorder:SetAlpha(0)
      end
      CreateBarBackdrop(button, 3)
    end
  end
end

local function RegisterBarMover(key, label, bar, artwork)
  local manager = EditModeManagerFrame

  local function IsAvailable()
    return manager:IsInitialized() and artwork:IsVisible()
      and (artwork == bar or artwork:GetParent() == bar)
  end

  FrameUtil:EnsureGhostMover(key, {
    label = label,
    moduleKey = "menuBars",
    moduleLabel = "Menu Bars",
    liveFrame = bar,
    isAvailable = IsAvailable,
    shouldShow = function()
      return ns.Flags.IsEditing and IsAvailable()
    end,
    getSize = function(_, liveFrame)
      local scale = liveFrame:GetEffectiveScale() / UIParent:GetEffectiveScale()
      return liveFrame:GetWidth() * scale, liveFrame:GetHeight() * scale
    end,
    getPoint = function(_, liveFrame)
      local right, top = liveFrame:GetRight(), liveFrame:GetTop()
      if right and top then
        local scale = liveFrame:GetEffectiveScale() / UIParent:GetEffectiveScale()
        return "TOPRIGHT", UIParent, "TOPRIGHT", right * scale - UIParent:GetRight(), top * scale - UIParent:GetTop()
      end
    end,
    savePosition = function(mover)
      if InCombatLockdown() or not IsAvailable() then
        return
      end

      local scale = UIParent:GetEffectiveScale() / bar:GetEffectiveScale()
      local x = (mover:GetRight() - UIParent:GetRight()) * scale
      local y = (mover:GetTop() - UIParent:GetTop()) * scale
      bar:ClearFrameSnap()
      bar:ClearAllPoints()
      bar:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", x, y)
      bar:OnSystemPositionChange()
      if ns.Client.IsForever and artwork ~= bar and QueueStatusButton then
        QueueStatusButton:UpdateDefaultAnchor()
      end
      manager:SaveLayoutChanges()
    end,
    onDragStop = function()
      FrameUtil:RefreshGhostMover(key)
    end,
  })
end

function MenuBars.IsAvailable()
  return not C_AddOns.IsAddOnLoaded("PleeBar")
end

function MenuBars.IsStyled()
  return styled == true
end

function MenuBars.RefreshTheme()
  for index = 1, #backdrops do ApplyBackdropColors(backdrops[index]) end
end
MenuBars.RefreshTheme = P:Def("MenuBars.RefreshTheme", MenuBars.RefreshTheme)

-- Blizzard's original art can't be put back on the live buttons, so turning this off needs a reload.
function MenuBars.Apply()
  if styled or not IsLoggedIn() or not MenuBars.IsAvailable() or not ns.QualityAPI.GetDB().styleMenuBars then return end
  styled = true

  if BagsBar then
    SkinBar(BagsBar)
    SkinBagButtons(BagsBar)
    RegisterBarMover("BagsBar", "Bags", BagsBar, BagsBar)
  end
  if MicroMenuContainer and MicroMenu then
    SkinBar(MicroMenu)
    SkinMicroButtons()
    RegisterBarMover("MicroMenu", "Micro Menu", MicroMenuContainer, MicroMenu)
  end
end
MenuBars.Apply = P:Def("MenuBars.Apply", MenuBars.Apply)

local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_LOGIN")
login:SetScript("OnEvent", function(self)
  self:UnregisterEvent("PLAYER_LOGIN")
  MenuBars.Apply()
end)
