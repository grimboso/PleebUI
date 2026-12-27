local _, ns = ...
local _G              = _G
local CreateFrame     = _G.CreateFrame
local C_Timer         = _G.C_Timer
local hooksecurefunc  = _G.hooksecurefunc
local Menu            = _G.Menu
local MenuUtil        = _G.MenuUtil
local issecretvalue = _G.issecretvalue
local pairs           = _G.pairs
local ipairs          = _G.ipairs
local P = ns.Pleebug:DropIn({})
local Shared = ns.CharacterSheetShared
local CS_RefreshPlayerItemStatPresence = Shared.RefreshPlayerItemStatPresence
local CS_INSPECT_PENDING_ITEM_IDS = Shared.INSPECT_PENDING_ITEM_IDS
local CS_ClearSlotInfoCache = Shared.ClearSlotInfoCache
local CS_ClearSlotInfoCacheForGUID = Shared.ClearSlotInfoCacheForGUID
local CS_ResetInspectItemDataRequests = Shared.ResetInspectItemDataRequests
local CS_GetShowEnchants = Shared.GetShowEnchants
local CS_SetShowEnchants = Shared.SetShowEnchants
local CS_GetShowSocketIcons = Shared.GetShowSocketIcons
local CS_SetShowSocketIcons = Shared.SetShowSocketIcons
local GetTextColor = Shared.GetTextColor
local CS_BG = Shared.BG
local CS_CONTROL = Shared.CONTROL
local CS_ACCENT = Shared.ACCENT
local CS_ForEachSlotButton = Shared.ForEachSlotButton
local CS_GetShowBagItemLevel = Shared.GetShowBagItemLevel
local CS_GetShowStatRatings = Shared.GetShowStatRatings
local CS_GetHighlightStatGear = Shared.GetHighlightStatGear
local CS_GetShowMaxHealth = Shared.GetShowMaxHealth
local CS_RefreshMaxHealthEvents = Shared.RefreshMaxHealthEvents
local CS_GetUsePleebUIFont = Shared.GetUsePleebUIFont
local CS_RefreshCharacterStatFonts = Shared.RefreshCharacterStatFonts
local UpdateCharacterAverageItemLevelText = Shared.UpdateCharacterAverageItemLevelText
local CS_RefreshSecondaryStatRatingTexts = Shared.RefreshSecondaryStatRatingTexts
local CS_UpdateMaxHealthValue = Shared.UpdateMaxHealthValue
local CS_LayoutMaxHealthRow = Shared.LayoutMaxHealthRow
local CS_RefreshStatCategory = Shared.RefreshStatCategory
local CS_LayoutStatGroups = Shared.LayoutStatGroups
local CS_ClearItemStatHighlights = Shared.ClearItemStatHighlights
local CS_SetupPaperDollValueHooks = Shared.SetupPaperDollValueHooks
local CS_SetShowBagItemLevel = Shared.SetShowBagItemLevel
local CS_SetShowStatRatings = Shared.SetShowStatRatings
local CS_SetHighlightStatGear = Shared.SetHighlightStatGear
local CS_SetShowMaxHealth = Shared.SetShowMaxHealth
local CS_SetUsePleebUIFont = Shared.SetUsePleebUIFont
local CS_ClearInspectAverageItemLevelText = Shared.ClearInspectAverageItemLevelText
local CS_ForEachInspectSlotButton = Shared.ForEachInspectSlotButton
local CS_ClearInspectSlotOverlays = Shared.ClearInspectSlotOverlays
local CS_IsInspectReady = Shared.IsInspectReady
local CS_RefreshInspectSlotButtons = Shared.RefreshInspectSlotButtons
local CS_RefreshInspectData = Shared.RefreshInspectData
local CS_ApplyBackdrop = Shared.ApplyBackdrop
local CS_SkinButton = Shared.SkinButton
local CS_SkinCloseButton = Shared.SkinCloseButton
local CS_SkinTextureIcon = Shared.SkinTextureIcon
local CS_SkinModelControlButtons = Shared.SkinModelControlButtons
local CS_SkinEquipmentManagerPane = Shared.SkinEquipmentManagerPane
local CS_EnsureEquipmentFlyoutPagingControls = Shared.EnsureEquipmentFlyoutPagingControls
local CS_SkinEquipmentFlyout = Shared.SkinEquipmentFlyout
local RefreshItemSlotOverlayTheme = Shared.RefreshItemSlotOverlayTheme
local CS_RefreshPlayerSlots = Shared.RefreshPlayerSlots
local CharacterSheet = ns.Registry.CharacterSheet

local CS_SHELL_BOTTOM_EXTENSION = 40
local CS_CONFIG_TEXTURE = [[Interface\AddOns\PleebUI\Media\Textures\Config.png]]
local CS_EventDriver

-- CharacterFrame shell background

local function EnsureShellHost()
  local host = CharacterSheet._shellHost

  if not host then
    host = CreateFrame("Frame", "PUI_CharacterShellHost", CharacterFrame)
    CharacterSheet._shellHost = host

    -- Never eat mouse input (let Blizzard frame handle all clicks).
    host:EnableMouse(false)
  end

  host:ClearAllPoints()

  if CharacterSheet._shellExtended then
    host:SetPoint("TOPLEFT",     CharacterFrame, "TOPLEFT",     0,           0)
    -- Extend down to cover Character/Reputation/Currency tabs.
    host:SetPoint("BOTTOMRIGHT", CharacterFrame, "BOTTOMRIGHT", 0,          -CS_SHELL_BOTTOM_EXTENSION)
  else
    host:SetAllPoints(CharacterFrame)
  end

  ns.Theme.WidgetSkins.Frame(host)
end

function CharacterSheet:SetShellExtended(extended)
  extended = not not extended

  if CharacterSheet._shellHost and CharacterSheet._shellExtended == extended then
    return
  end

  CharacterSheet._shellExtended = extended
  EnsureShellHost()
end

local function CS_SkinSidebarTabs()
  for index = 1, 3 do
    local tab = _G["PaperDollSidebarTab" .. index]
    local selected = _G.GetPaperDollSideBarFrame(index):IsShown()
    local r, g, b = CS_ACCENT()
    local background = CS_ApplyBackdrop(tab, CS_CONTROL)
    if selected then
      background:SetBackdropBorderColor(r, g, b, 0.85)
    end

    if not tab._puiCharUnderline then
      tab.TabBg:SetAlpha(0)
      tab.Hider:SetAlpha(0)
      tab.Highlight:SetAlpha(0)

      tab._puiCharUnderline = tab:CreateTexture(nil, "OVERLAY")
      tab._puiCharUnderline:SetHeight(2)
      tab._puiCharUnderline:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", 2, 1)
      tab._puiCharUnderline:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -2, 1)
    end

    if index == 1 then
      tab.Icon:SetTexCoord(0, 1, 0, 1)
    else
      local coords = _G.PAPERDOLL_SIDEBARS[index].texCoords
      tab.Icon:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
    end
    tab.Icon:ClearAllPoints()
    tab.Icon:SetPoint("CENTER", tab, "CENTER", 0, 0)
    tab.Icon:SetSize(29, 29)
    if selected then
      tab.Icon:SetVertexColor(1, 1, 1, 1)
    else
      tab.Icon:SetVertexColor(0.78, 0.78, 0.78, tab:IsEnabled() and 0.85 or 0.35)
    end

    tab._puiCharUnderline:SetColorTexture(r, g, b, 1)
    tab._puiCharUnderline:SetShown(selected)
  end
end

local function CS_RefreshSlotDisplaySettings()
  CS_RefreshPlayerSlots()

  if not (InspectFrame and InspectFrame:IsShown()) then
    return
  end

  local unit = InspectFrame.unit
  if unit and CS_IsInspectReady(unit) then
    CS_RefreshInspectData()
  else
    CS_ClearInspectSlotOverlays()
    CS_ClearInspectAverageItemLevelText()
  end
end

local function CS_SettingsButtonHandlesGlobalMouseEvent(button, buttonName, event)
  if event ~= "GLOBAL_MOUSE_DOWN" or buttonName ~= "LeftButton" then
    return false
  end

  local openMenu = Menu.GetManager():GetOpenMenu()
  return openMenu ~= nil and openMenu.ownerRegion == button
end

local function CS_ToggleCharacterSettingsMenu()
  local button = CharacterFrame._puiSettingsButton
  local menuManager = Menu.GetManager()
  local openMenu = menuManager:GetOpenMenu()
  if openMenu and openMenu.ownerRegion == button then
    menuManager:CloseMenu(openMenu)
    return
  end

  MenuUtil.CreateContextMenu(button, function(_, rootDescription)
    rootDescription:CreateCheckbox(
      "Show Enchant Icons",
      CS_GetShowEnchants,
      function()
        CS_SetShowEnchants(not CS_GetShowEnchants())
        CS_RefreshSlotDisplaySettings()
      end
    )
    rootDescription:CreateCheckbox(
      "Show Socket Icons",
      CS_GetShowSocketIcons,
      function()
        CS_SetShowSocketIcons(not CS_GetShowSocketIcons())
        CS_RefreshSlotDisplaySettings()
      end
    )
    rootDescription:CreateCheckbox(
      "Show socket strip",
      function() return CharacterSheet:GetShowSocketStrip() end,
      function()
        CharacterSheet:SetShowSocketStrip(not CharacterSheet:GetShowSocketStrip())
      end
    )
    rootDescription:CreateCheckbox(
      "Show Bag Item Level",
      CS_GetShowBagItemLevel,
      function()
        CS_SetShowBagItemLevel(not CS_GetShowBagItemLevel())
      end
    )
    rootDescription:CreateCheckbox(
      "Show Stat Values",
      CS_GetShowStatRatings,
      function()
        CS_SetShowStatRatings(not CS_GetShowStatRatings())
      end
    )
    rootDescription:CreateCheckbox(
      "Show Max Health",
      CS_GetShowMaxHealth,
      function()
        CS_SetShowMaxHealth(not CS_GetShowMaxHealth())
      end
    )
    rootDescription:CreateCheckbox(
      "Highlight gear on stat hover",
      CS_GetHighlightStatGear,
      function()
        CS_SetHighlightStatGear(not CS_GetHighlightStatGear())
      end
    )
    rootDescription:CreateCheckbox(
      "Use PleebUI font",
      CS_GetUsePleebUIFont,
      function()
        CS_SetUsePleebUIFont(not CS_GetUsePleebUIFont())
      end
    )
  end)
end

local function CS_UpdateCharacterSettingsButtonVisibility()
  CharacterFrame._puiSettingsButton:SetShown(PaperDollFrame:IsShown())
end

local function CS_AfterCharacterSubFrameShown(_, frameName)
  CharacterSheet:SetShellExtended(true)
  CS_UpdateCharacterSettingsButtonVisibility()
  CharacterSheet:SetSocketStripActive(frameName == "PaperDollFrame")

  if frameName == "PaperDollFrame" then
    UpdateCharacterAverageItemLevelText()
    CS_LayoutMaxHealthRow()
    CS_RefreshPlayerSlots(true)
  end
end

-- Title manager pane
local function SkinTitleEntry(button)
  if not button._puiCharSkinned then
    ns.Theme.StripTextures(button, button.SelectedBar)
    button._puiCharSkinned = true
  end

  CS_ApplyBackdrop(button, CS_CONTROL)

  local ar, ag, ab, aa = CS_ACCENT()
  button.Check:SetVertexColor(ar, ag, ab, aa)
  button.SelectedBar:SetColorTexture(ar, ag, ab, aa * 0.3)
end

local function SkinTitleManagerPane()
  local pane = PaperDollFrame.TitleManagerPane
  CS_ApplyBackdrop(pane, CS_BG)

  if not pane.ScrollBox._puiCharHooked then
    hooksecurefunc(pane.ScrollBox, "Update", function(scrollBox)
      scrollBox:ForEachFrame(SkinTitleEntry)
    end)
    pane.ScrollBox._puiCharHooked = true
  end

  pane.ScrollBox:ForEachFrame(SkinTitleEntry)

  ns.BlizzardSkins.ScrollBar(pane.ScrollBar)
end

local function CS_SuppressCoreBlizzardArt()
  CharacterFrame.NineSlice:Hide()
  CharacterFrame.Background:SetAlpha(0)
  CharacterFrameBg:SetAlpha(0)
  CharacterFramePortrait:SetAlpha(0)

  for _, inset in ipairs({ CharacterFrame.Inset, CharacterFrame.InsetRight }) do
    inset.NineSlice:Hide()
    inset.Bg:SetAlpha(0)
  end
end

-- Core CharacterFrame skin setup
local function SetupCharacterFrameSkinning(frame)
  frame:SetFrameStrata("DIALOG")

  CharacterSheet._initialized = true
  CharacterSheet._shellExtended = true
  EnsureShellHost()
  CS_SetupPaperDollValueHooks()

  CS_SuppressCoreBlizzardArt()
  ns.BlizzardSkins.WindowTitle(CharacterFrame, nil, CharacterSheet._shellHost._puiBg)

  -- Blizzard fills the race background again each time the sheet opens.
  local scene = CharacterModelScene
  ns.Theme.StripTextures(scene, scene.BackgroundTopLeft, scene.BackgroundTopRight,
    scene.BackgroundBotLeft, scene.BackgroundBotRight)

  for _, artFrame in ipairs({
    CharacterStatsPane,
    CharacterStatsPane.ItemLevelFrame,
    PaperDollFrame,
    PaperDollItemsFrame,
    CharacterFrame.Inset,
    CharacterFrame.InsetRight,
    PaperDollSidebarTabs,
  }) do
    ns.Theme.StripTextures(artFrame)
  end

  ns.BlizzardSkins.Panel(CharacterStatsPane)
  CharacterStatsPane.ItemLevelFrame:SetHeight(15)
  CS_RefreshStatCategory(CharacterStatsPane.ItemLevelCategory)
  CS_RefreshStatCategory(CharacterStatsPane.AttributesCategory)
  CS_RefreshStatCategory(CharacterStatsPane.EnhancementsCategory)

  ns.Theme.WidgetSkins.CloseButton(CharacterFrameCloseButton)

  -- Blizzard can show these regions again in both paths.
  if not CharacterFrame._puiCharCoreDecorHooked then
    hooksecurefunc(CharacterFrame, "RefreshDisplay", CS_SuppressCoreBlizzardArt)
    hooksecurefunc(CharacterFrame, "UpdateSize", CS_SuppressCoreBlizzardArt)
    CharacterFrame._puiCharCoreDecorHooked = true
  end

  ns.BlizzardSkins.WindowTabs(CharacterFrame, {
    CharacterFrameTab1,
    CharacterFrameTab2,
    CharacterFrameTab3,
  })

  UpdateCharacterAverageItemLevelText()
  CS_LayoutMaxHealthRow()

  if not CharacterFrame._puiSettingsButton then
    local button = CreateFrame("Button", "PUI_CharacterFrameSettings", CharacterFrame)
    CharacterFrame._puiSettingsButton = button

    button:SetParent(CharacterFrame)
    button:SetFrameStrata("DIALOG")
    button:SetFrameLevel(CharacterFrame:GetFrameLevel() + 100)
    button:RegisterForClicks("LeftButtonUp")
    button:SetSize(22, 22)
    button:ClearAllPoints()
    button:SetPoint("BOTTOMRIGHT", CharacterFrame, "BOTTOMRIGHT", -12, 12)
    button.HandlesGlobalMouseEvent = CS_SettingsButtonHandlesGlobalMouseEvent

    button.__puiIconAlpha = 0.78
    button.__puiIconInsetX = 3
    button.__puiIconInsetY = 1

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", button, "TOPLEFT", button.__puiIconInsetX, -button.__puiIconInsetY)
    icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -button.__puiIconInsetX, button.__puiIconInsetY)
    icon:SetTexture(CS_CONFIG_TEXTURE)
    icon:SetTexCoord(0.30, 0.70, 0.20, 0.80)
    icon:SetAlpha(button.__puiIconAlpha)
    button.icon = icon

    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints(button)
    highlight:SetColorTexture(1, 1, 1, 0.10)

    button:SetScript("OnEnter", function(self)
      self.icon:SetAlpha(1)
    end)
    button:SetScript("OnLeave", function(self)
      self.icon:SetAlpha(self.__puiIconAlpha)
    end)
    button:SetScript("OnClick", CS_ToggleCharacterSettingsMenu)
  end

  CS_UpdateCharacterSettingsButtonVisibility()

  PaperDollFrame:HookScript("OnShow", function()
    CS_RefreshMaxHealthEvents()
    CharacterSheet:SetSocketStripActive(true)
  end)
  PaperDollFrame:HookScript("OnHide", function()
    CS_EventDriver:UnregisterEvent("UNIT_MAXHEALTH")
    CharacterSheet:SetSocketStripActive(false)
  end)
  CS_RefreshMaxHealthEvents()
  CharacterFrame:HookScript("OnHide", function()
    CharacterSheet:SetSocketStripActive(false)
  end)

  if not CharacterFrame._puiSubFrameHooked then
    hooksecurefunc(CharacterFrame, "ShowSubFrame", CS_AfterCharacterSubFrameShown)
    CharacterFrame._puiSubFrameHooked = true
  end

  if CharacterFrame.activeSubframe then
    CS_AfterCharacterSubFrameShown(CharacterFrame, CharacterFrame.activeSubframe)
  end

  CS_SkinModelControlButtons(CharacterModelScene.ControlFrame)
  CS_SkinSidebarTabs()
  CS_SkinEquipmentFlyout()

  for pane, skin in pairs({
    [PaperDollFrame.TitleManagerPane] = SkinTitleManagerPane,
    [PaperDollFrame.EquipmentManagerPane] = CS_SkinEquipmentManagerPane,
  }) do
    if not pane._puiCharShowHooked then
      pane:HookScript("OnShow", skin)
      pane._puiCharShowHooked = true
    end

    if pane:IsShown() then
      skin()
    end
  end

  if not CharacterSheet._sidebarTabsHooked then
    hooksecurefunc("PaperDollFrame_UpdateSidebarTabs", CS_SkinSidebarTabs)
    CharacterSheet._sidebarTabsHooked = true
  end

end

function CharacterSheet:RefreshTheme()
  if self._initialized then
    EnsureShellHost()
    ns.BlizzardWindowControls.Install(CharacterFrame, CharacterSheet._shellHost)
    UpdateCharacterAverageItemLevelText()
    CS_LayoutMaxHealthRow()
    CS_RefreshMaxHealthEvents()
    CS_RefreshCharacterStatFonts()
    CS_LayoutStatGroups()
    CS_RefreshSlotDisplaySettings()

    ns.BlizzardSkins.WindowTitle(CharacterFrame, nil, CharacterSheet._shellHost._puiBg)

    ns.BlizzardSkins.Panel(CharacterStatsPane)

    CS_RefreshStatCategory(CharacterStatsPane.ItemLevelCategory)
    CS_RefreshStatCategory(CharacterStatsPane.AttributesCategory)
    CS_RefreshStatCategory(CharacterStatsPane.EnhancementsCategory)
    CharacterSheet:RefreshSocketStrip()

    CS_SkinCloseButton(CharacterFrameCloseButton)
    CS_SkinModelControlButtons(CharacterModelScene.ControlFrame)
    CS_SkinSidebarTabs()
    SkinTitleManagerPane()
    CS_SkinEquipmentManagerPane()
    CS_SkinEquipmentFlyout()
    CS_ForEachSlotButton(PaperDollItemsFrame, RefreshItemSlotOverlayTheme)
  end

end

local ApplyCharacterSkin

-- Module lifecycle
do
  -- Standalone event driver; independent of Ace module state.
  local driver = CreateFrame("Frame")
  CS_EventDriver = driver
  driver:RegisterEvent("PLAYER_LOGIN")

  driver:SetScript("OnEvent", function(self, event, arg1)
    if event == "PLAYER_LOGIN" then
      if not ns.Client.IsForever then CS_EnsureEquipmentFlyoutPagingControls() end
      local character = not ns.Client.IsForever and ns.BlizzardSkinOptions.IsEnabled("CharacterFrame")
      local inspect = ns.BlizzardSkinOptions.IsEnabled("InspectFrame")
      if character then
        self:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
        self:RegisterEvent("PLAYER_LEVEL_UP")
        self:RegisterEvent("UPDATE_INVENTORY_DURABILITY")
        self:RegisterEvent("PLAYER_REGEN_DISABLED")
        C_Timer.After(0.1, function() ApplyCharacterSkin(CharacterFrame) end)
      end
      if inspect then self:RegisterEvent("INSPECT_READY") end
      if character or inspect then self:RegisterEvent("PLAYER_REGEN_ENABLED") end
      self:UnregisterEvent("PLAYER_LOGIN")
      return
    end

    if event == "PLAYER_EQUIPMENT_CHANGED" then
      CS_ClearSlotInfoCache()
      CS_RefreshPlayerSlots()
      CharacterSheet:RefreshSocketStrip()
      return
    end

    if event == "PLAYER_LEVEL_UP" then
      CS_ClearSlotInfoCache()
      CS_RefreshPlayerSlots()
      return
    end

    if event == "UPDATE_INVENTORY_DURABILITY" then
      CS_RefreshPlayerSlots()
      return
    end

    if event == "PLAYER_REGEN_DISABLED" then
      CS_ClearItemStatHighlights(true)
      return
    end

    if event == "PLAYER_REGEN_ENABLED" then
      if not ns.Client.IsForever and ns.BlizzardSkinOptions.IsEnabled("CharacterFrame") then
        CS_RefreshPlayerItemStatPresence()
        CS_RefreshSecondaryStatRatingTexts()
        if _G.GearManagerPopupFrame:IsVisible() then
          CharacterSheet:ConfigureGearManagerPopup()
        end
      end
      return
    end

    if event == "UNIT_MAXHEALTH" then
      CS_UpdateMaxHealthValue()
      return
    end

    if event == "INSPECT_READY" then
      CS_ResetInspectItemDataRequests()
      if issecretvalue(arg1) then
        CharacterSheet._inspectReadyGUID = nil
        CS_ClearInspectSlotOverlays()
        CS_ClearInspectAverageItemLevelText()
        return
      end
      CS_ClearSlotInfoCacheForGUID(arg1)
      CharacterSheet._inspectReadyGUID = arg1
      CS_RefreshInspectData(arg1)
      return
    end

    if event == "ITEM_DATA_LOAD_RESULT" then
      local inspectGUID = CS_INSPECT_PENDING_ITEM_IDS[arg1]
      if not inspectGUID then
        return
      end

      CS_INSPECT_PENDING_ITEM_IDS[arg1] = nil

      if next(CS_INSPECT_PENDING_ITEM_IDS) then
        return
      end

      self:UnregisterEvent("ITEM_DATA_LOAD_RESULT")

      if Shared.InspectRefreshInProgress then
        Shared.InspectItemDataRefreshGUID = inspectGUID
        return
      end

      Shared.InspectItemDataRefreshGUID = nil
      CS_ClearSlotInfoCacheForGUID(inspectGUID)
      CS_RefreshInspectData(inspectGUID)
      return
    end
  end)
end
EnsureShellHost = P:Def("EnsureShellHost", EnsureShellHost)
CharacterSheet.SetShellExtended = P:Def("CharacterSheet.SetShellExtended", CharacterSheet.SetShellExtended)
CS_SkinSidebarTabs = P:Def("CS_SkinSidebarTabs", CS_SkinSidebarTabs)
CS_RefreshSlotDisplaySettings = P:Def("CS_RefreshSlotDisplaySettings", CS_RefreshSlotDisplaySettings)
CS_SettingsButtonHandlesGlobalMouseEvent = P:Def("CS_SettingsButtonHandlesGlobalMouseEvent", CS_SettingsButtonHandlesGlobalMouseEvent)
CS_ToggleCharacterSettingsMenu = P:Def("CS_ToggleCharacterSettingsMenu", CS_ToggleCharacterSettingsMenu)
CS_UpdateCharacterSettingsButtonVisibility = P:Def("CS_UpdateCharacterSettingsButtonVisibility", CS_UpdateCharacterSettingsButtonVisibility)
CS_AfterCharacterSubFrameShown = P:Def("CS_AfterCharacterSubFrameShown", CS_AfterCharacterSubFrameShown)
SkinTitleEntry = P:Def("SkinTitleEntry", SkinTitleEntry)
SkinTitleManagerPane = P:Def("SkinTitleManagerPane", SkinTitleManagerPane)
CS_SuppressCoreBlizzardArt = P:Def("CS_SuppressCoreBlizzardArt", CS_SuppressCoreBlizzardArt)
SetupCharacterFrameSkinning = P:Def("SetupCharacterFrameSkinning", SetupCharacterFrameSkinning)
CharacterSheet.RefreshTheme = P:Def("CharacterSheet.RefreshTheme", CharacterSheet.RefreshTheme)

CharacterSheet.InspectSkinHelpers = {
  GetTextColor = GetTextColor,
  CS_BG = CS_BG,
  CS_CONTROL = CS_CONTROL,
  CS_ApplyBackdrop = CS_ApplyBackdrop,
  CS_SkinButton = CS_SkinButton,
  CS_SkinCloseButton = CS_SkinCloseButton,
  CS_SkinTextureIcon = CS_SkinTextureIcon,
  CS_IsInspectReady = CS_IsInspectReady,
  CS_RefreshInspectData = CS_RefreshInspectData,
  CS_ClearInspectSlotOverlays = CS_ClearInspectSlotOverlays,
  CS_ClearInspectAverageItemLevelText = CS_ClearInspectAverageItemLevelText,
  CS_RefreshInspectSlotButtons = CS_RefreshInspectSlotButtons,
  CS_ResetInspectItemDataRequests = CS_ResetInspectItemDataRequests,
  CS_ForEachInspectSlotButton = CS_ForEachInspectSlotButton,
  RefreshItemSlotOverlayTheme = RefreshItemSlotOverlayTheme,
}

if not ns.Client.IsForever then
  ApplyCharacterSkin = ns.BlizzardSkins.Register(nil, "CharacterFrame", {
    manual = true,
    install = SetupCharacterFrameSkinning,
    controlsRoot = function() return CharacterSheet._shellHost end,
  })
end

Shared.EventDriver = CS_EventDriver
