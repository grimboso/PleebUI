local _, ns = ...
local CharacterSheet = ns.Registry.CharacterSheet
local Shared = CharacterSheet.InspectSkinHelpers
local GetTextColor = Shared.GetTextColor
local CS_BG = Shared.CS_BG
local CS_CONTROL = Shared.CS_CONTROL
local CS_ApplyBackdrop = Shared.CS_ApplyBackdrop
local CS_SkinButton = Shared.CS_SkinButton
local CS_SkinCloseButton = Shared.CS_SkinCloseButton
local CS_SkinTextureIcon = Shared.CS_SkinTextureIcon
local CS_IsInspectReady = Shared.CS_IsInspectReady
local CS_RefreshInspectData = Shared.CS_RefreshInspectData
local CS_ClearInspectSlotOverlays = Shared.CS_ClearInspectSlotOverlays
local CS_ClearInspectAverageItemLevelText = Shared.CS_ClearInspectAverageItemLevelText
local CS_RefreshInspectSlotButtons = Shared.CS_RefreshInspectSlotButtons
local CS_ResetInspectItemDataRequests = Shared.CS_ResetInspectItemDataRequests
local CS_ForEachInspectSlotButton = Shared.CS_ForEachInspectSlotButton
local RefreshItemSlotOverlayTheme = Shared.RefreshItemSlotOverlayTheme

local function CS_SkinInspectPvPFrame()
  local pvp = InspectPVPFrame

  if ns.Client.IsForever then
    ns.BlizzardSkins.Texts(pvp.MainInfoFrame)
    ns.BlizzardSkins.Font(pvp.SeasonTimerField)
    return
  end

  pvp.BG:SetAlpha(0)
  pvp.SmallWreath:ClearAllPoints()
  pvp.SmallWreath:SetPoint("TOPLEFT", pvp, "TOPLEFT", -2, -25)

  for _, slot in ipairs(pvp.Slots) do
    ns.Theme.StripTextures(slot, slot.Texture)

    CS_ApplyBackdrop(slot, CS_CONTROL)
    slot.Border:Hide()
    slot.Texture:ClearAllPoints()
    slot.Texture:SetPoint("TOPLEFT", slot, "TOPLEFT", 1, -1)
    slot.Texture:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -1, 1)
    CS_SkinTextureIcon(slot.Texture)
  end
end

-- InspectFrame (identical behavior, no durability)
local function EnsureInspectShellHost()
  local host = CharacterSheet._inspectHost
  if not host then
    host = CreateFrame("Frame", "PUI_InspectShellHost", InspectFrame)
    CharacterSheet._inspectHost = host
    host:EnableMouse(false)
  end

  host:ClearAllPoints()
  host:SetPoint("TOPLEFT", InspectFrame, "TOPLEFT", 0, 0)
  host:SetPoint("BOTTOMRIGHT", InspectFrame, "BOTTOMRIGHT", 0, ns.Client.IsForever and 0 or -40)

  ns.Theme.WidgetSkins.Frame(host)
end

local function SetupInspectFrameSkinning()
  if CharacterSheet._inspectInit then return end

  CharacterSheet._inspectInit = true
  EnsureInspectShellHost()

  InspectFrame.NineSlice:Hide()
  InspectFrame.Inset.NineSlice:Hide()
  InspectFrame.Inset.Bg:SetAlpha(0)
  InspectFrame.Bg:SetAlpha(0)
  InspectFrame.PortraitContainer.portrait:SetAlpha(0)
  ns.BlizzardSkins.WindowTitle(InspectFrame, nil, CharacterSheet._inspectHost._puiBg)

  ns.Theme.StripTextures(InspectPaperDollFrame)
  ns.Theme.StripTextures(InspectPaperDollItemsFrame)
  ns.Theme.StripTextures(InspectFrame.Inset)
  ns.Theme.WidgetSkins.CloseButton(InspectFrame.CloseButton)

  local viewButton = InspectPaperDollFrame.ViewButton
  ns.Theme.StripTextures(viewButton)
  ns.Theme.WidgetSkins.Button(viewButton)

  if not ns.Client.IsForever then
    local talentsButton = InspectPaperDollItemsFrame.InspectTalents
    ns.Theme.StripTextures(talentsButton)
    ns.Theme.WidgetSkins.Button(talentsButton)
    talentsButton:ClearAllPoints()
    talentsButton:SetPoint("TOPRIGHT", InspectFrame, "BOTTOMRIGHT", 0, -1)
  end

  CS_SkinInspectPvPFrame()

  -- Blizzard fills the race background and sets the overlay alpha for each inspected unit.
  local model = InspectModelFrame
  ns.Theme.StripTextures(model, model.BackgroundTopLeft, model.BackgroundTopRight,
    model.BackgroundBotLeft, model.BackgroundBotRight, model.BackgroundOverlay)
  CS_ApplyBackdrop(InspectModelFrame, CS_BG)
  InspectModelFrame.BackgroundOverlay:SetColorTexture(0, 0, 0, 1)

  if ns.Client.IsForever then
    for _, tab in ipairs(InspectFrame.ModeTabs.Tabs) do
      ns.BlizzardSkins.SideTab(tab)
    end
  else
    ns.BlizzardSkins.WindowTabs(InspectFrame, {
      InspectFrameTab1,
      InspectFrameTab2,
      InspectFrameTab3,
    })
  end

  local function UpdateInspectPaperDollVisibility()
    local unit = InspectFrame.unit

    if InspectPaperDollFrame:IsShown() and unit and CS_IsInspectReady(unit) then
      CS_RefreshInspectData()
    else
      CS_ClearInspectSlotOverlays()
      CS_ClearInspectAverageItemLevelText()
    end
  end

  UpdateInspectPaperDollVisibility()

  if not InspectFrame._puiPaperDollVisibilityHooked then
    InspectPaperDollFrame:HookScript("OnShow", UpdateInspectPaperDollVisibility)
    InspectPaperDollFrame:HookScript("OnHide", UpdateInspectPaperDollVisibility)
    InspectFrame._puiPaperDollVisibilityHooked = true
  end

  if not CharacterSheet._inspectSlotHook then
    hooksecurefunc(InspectPaperDollFrame, "UpdateButtons", function()
      local unit = InspectFrame.unit
      if not unit then
        return
      end

      if CS_IsInspectReady(unit) then
        CS_RefreshInspectData()
      else
        CS_RefreshInspectSlotButtons(unit)
      end
    end)
    CharacterSheet._inspectSlotHook = true
  end

  if not InspectFrame._puiCharacterSheetLifecycleHooked then
    InspectFrame:HookScript("OnHide", function()
      CharacterSheet._inspectReadyGUID = nil
      CS_ResetInspectItemDataRequests()
      CS_ClearInspectSlotOverlays()
      CS_ClearInspectAverageItemLevelText()
    end)
    InspectFrame._puiCharacterSheetLifecycleHooked = true
  end
end


local function RefreshInspectTheme()
  if CharacterSheet._inspectInit then
    ns.Theme.WidgetSkins.Frame(CharacterSheet._inspectHost)

    local tr, tg, tb, ta = GetTextColor()
    ns.BlizzardSkins.WindowTitle(InspectFrame, nil, CharacterSheet._inspectHost._puiBg)

    CS_ApplyBackdrop(InspectModelFrame, CS_BG)
    CS_SkinCloseButton(InspectFrame.CloseButton)
    CS_SkinButton(InspectPaperDollFrame.ViewButton)
    if ns.Client.IsForever then
      CS_SkinInspectPvPFrame()
    else
      CS_SkinButton(InspectPaperDollItemsFrame.InspectTalents)
      for _, slot in ipairs(InspectPVPFrame.Slots) do CS_ApplyBackdrop(slot, CS_CONTROL) end
    end

    if InspectFrame._puiAvgItemLevelText then
      ns.Theme.ApplyFont(InspectFrame._puiAvgItemLevelText, "body")
      InspectFrame._puiAvgItemLevelText:SetTextColor(tr, tg, tb, ta)
    end

    CS_ForEachInspectSlotButton(RefreshItemSlotOverlayTheme)
  end
end

ns.BlizzardSkins.Register("Blizzard_InspectUI", "InspectFrame", {
  install = function()
    SetupInspectFrameSkinning()
    RefreshInspectTheme()
  end,
  onTheme = RefreshInspectTheme,
  controlsRoot = function() return CharacterSheet._inspectHost end,
})
