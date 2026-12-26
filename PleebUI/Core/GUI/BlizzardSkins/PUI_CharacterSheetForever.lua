local _, ns = ...
if not ns.Client.IsForever then return end

local Skins, Theme, IconSkin = ns.BlizzardSkins, ns.Theme, ns.IconSkin
local CharacterSheet = ns.Registry.CharacterSheet
local gearSlots = {}
local function PlainEnchantText(text)
  text = text:gsub("|cn[^:]+:", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  return text:gsub("|A:[^|]+|a", ""):match("^%s*(.-)%s*$")
end

local enchantPattern
if ENCHANTED_TOOLTIP_LINE then
  local prefix, suffix = PlainEnchantText(ENCHANTED_TOOLTIP_LINE):match("^(.-)%%s(.*)$")
  if prefix and (prefix ~= "" or suffix ~= "") then
    prefix = prefix:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
    suffix = suffix:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
    enchantPattern = "^" .. prefix .. "(.+)" .. suffix .. "$"
  end
end

local function HideAtlas(frame, atlas)
  for _, region in ipairs({ frame:GetRegions() }) do
    if region:IsObjectType("Texture") and region:GetAtlas() == atlas then
      Skins.Hide(region)
    end
  end
end

local function GetGearEnchantText(tooltipData)
  local text = CharacterSheet.GetPermanentEnchantText(tooltipData)
  if text then
    text = PlainEnchantText(text)
    if text ~= "" then
      return enchantPattern and text:match(enchantPattern) or text
    end
  end

  if not enchantPattern or issecretvalue(tooltipData) or not tooltipData then return end
  local lines = tooltipData.lines
  if issecretvalue(lines) or not lines then return end
  for _, line in ipairs(lines) do
    if not issecretvalue(line) then
      local lineType = line.type
      if not issecretvalue(lineType) and lineType == Enum.TooltipDataLineType.None then
        local leftText = line.leftText
        if not issecretvalue(leftText) and leftText then
          local name = PlainEnchantText(leftText):match(enchantPattern)
          if name then return name end
        end
      end
    end
  end
end

local function RefreshGearLabels(slot, gear)
  if not gear.item or not slot:IsVisible() then return end

  local slotID = slot:GetID()
  local link = GetInventoryItemLink("player", slotID)
  local enchant = gear.enchant
  local itemLevel = gear.itemLevel
  if issecretvalue(link) then
    enchant:Hide()
    itemLevel:Hide()
    return
  end

  if gear.link ~= link then
    gear.link = link
    gear.enchantText = nil
    gear.requested = nil
    enchant:Hide()
    itemLevel:Hide()
  end
  if not link then return end

  if not gear.item:IsItemDataCached() then
    if not gear.requested then
      gear.requested = true
      gear.item:ContinueOnItemLoad(function()
        if gear.link == link then RefreshGearLabels(slot, gear) end
      end)
    end
    return
  end

  local level = gear.item:GetCurrentItemLevel()
  local showLevel = not issecretvalue(level) and level ~= nil and level > 0
  if showLevel then itemLevel:SetFormattedText("%d", level) end
  itemLevel:SetShown(showLevel)

  if not CharacterSheet.GetShowEnchants() then
    enchant:Hide()
    return
  end

  if not gear.enchantText then
    local enchantID = link:match("item:%d+:(%d+)")
    if not enchantID or enchantID == "0" then return end
    local text = GetGearEnchantText(C_TooltipInfo.GetInventoryItem("player", slotID))
    if not text then return end
    gear.enchantText = text
    enchant:SetText(text)
  end
  enchant:Show()
end

local function PaintGearSlot(slot)
  local gear = gearSlots[slot]
  if not gear then return end
  Skins.Hide(slot.IconBorder)
  local color = Theme.GetColors().border
  local quality = GetInventoryItemQuality("player", slot:GetID())
  if not issecretvalue(quality) and quality and quality > Enum.ItemQuality.Common then
    local r, g, b = C_Item.GetItemQualityColor(quality)
    color = { r, g, b, 1 }
  end
  local link = GetInventoryItemLink("player", slot:GetID())
  if not issecretvalue(link) and link and CharacterSheet.IsEnchantMissing("player", slot:GetID(), link) then
    color = { 1, 0.2, 0.2, 1 }
  end
  IconSkin.ApplySimpleBorder(slot, Theme.GetEdgeSize(), color)
  RefreshGearLabels(slot, gear)
end

local function InstallWeaponEnchantLayout(slot, label)
  if slot == CharacterSecondaryHandSlot then
    label:SetWidth(150)
    label:SetPoint("TOP", slot, "BOTTOM", 0, -3)
    label:SetJustifyH("CENTER")
    return
  end

  local pane = CharacterFrame.LeftPaneHost
  local inset, gap = 6, 8
  local mainHand = slot == CharacterMainHandSlot
  label:SetJustifyH(mainHand and "RIGHT" or "LEFT")

  local function PlaceWeaponEnchant()
    if not slot:IsVisible() then return end

    local anchor, left, right
    if mainHand then
      anchor = slot
      left, right = pane:GetLeft(), slot:GetLeft()
    else
      anchor = CharacterAmmoSlot:IsShown() and CharacterAmmoSlot or slot
      left, right = anchor:GetRight(), pane:GetRight()
    end
    if not left or not right then return end

    label:ClearAllPoints()
    label:SetWidth(math.max(1, right - left - inset - gap))
    if mainHand then
      label:SetPoint("RIGHT", anchor, "LEFT", -gap, 0)
    else
      label:SetPoint("LEFT", anchor, "RIGHT", gap, 0)
    end
  end

  slot:HookScript("OnShow", PlaceWeaponEnchant)
  if not mainHand then
    CharacterAmmoSlot:HookScript("OnShow", PlaceWeaponEnchant)
    CharacterAmmoSlot:HookScript("OnHide", PlaceWeaponEnchant)
  end
  PlaceWeaponEnchant()
end

local function InstallGearSlot(slot)
  local icon = GetItemButtonIconTexture(slot)
  local gear = {}
  gearSlots[slot] = gear
  if slot ~= CharacterAmmoSlot then
    gear.item = Item:CreateFromEquipmentSlot(slot:GetID())
    local itemLevel = slot:CreateFontString(nil, "OVERLAY")
    Skins.Font(itemLevel, "tiny")
    itemLevel:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -1, 1)
    itemLevel:Hide()
    gear.itemLevel = itemLevel

    local label = slot:CreateFontString(nil, "OVERLAY")
    Skins.Font(label, "tiny")
    label:SetWordWrap(false)
    label:SetMaxLines(1)
    if slot.IsLeftSide == nil then
      InstallWeaponEnchantLayout(slot, label)
    elseif slot.IsLeftSide then
      label:SetWidth(100)
      label:SetPoint("LEFT", slot, "RIGHT", 8, 0)
      label:SetJustifyH("LEFT")
    else
      label:SetWidth(100)
      label:SetPoint("RIGHT", slot, "LEFT", -8, 0)
      label:SetJustifyH("RIGHT")
    end
    label:Hide()
    gear.enchant = label
  end
  Skins.Hide(slot.BorderFrame)
  local normal = slot:GetNormalTexture()
  if normal then normal:Hide() end
  IconSkin.StripIconMasks(icon, slot)
end

local function AnchorTabIndicator(texture, icon)
  texture:ClearAllPoints()
  texture:SetPoint("BOTTOMLEFT", icon, "BOTTOMLEFT", 0, 1)
  texture:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 0, 1)
  texture:SetHeight(2)
end

local function InstallTabs(frame)
  for _, tab in ipairs(frame.ModeTabs.Tabs) do
    Skins.Hide(tab.Background)
    tab.Icon:RemoveMaskTexture(tab.Mask)
    AnchorTabIndicator(tab.SelectedTexture, tab.Icon)
    tab.HighlightTexture:ClearAllPoints()
    tab.HighlightTexture:SetAllPoints(tab.Icon)
    tab.TabGlow:ClearAllPoints()
    tab.TabGlow:SetAllPoints(tab.Icon)
  end
  for _, tab in ipairs(PaperDollSidebarTabs.Tabs) do
    HideAtlas(tab, "UI-Character-Info-StatTab")
    AnchorTabIndicator(tab:GetCheckedTexture(), tab.Icon)
  end
end

local function FadeModelBackdrop(scene)
  scene.BackgroundOverlay:Hide()

  local mask = scene:CreateMaskTexture()
  mask:SetAllPoints(scene)
  mask:SetTexture([[Interface\AddOns\PleebUI\Media\Textures\CharacterBackdropMask.tga]], "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  mask:SetTexelSnappingBias(0)
  mask:SetSnapToPixelGrid(false)
  scene.BackgroundTopLeft:AddMaskTexture(mask)
  scene.BackgroundTopRight:AddMaskTexture(mask)
  scene.BackgroundBotLeft:AddMaskTexture(mask)
  scene.BackgroundBotRight:AddMaskTexture(mask)
end

local function PaintCharacterSheet(frame)
  local colors = Theme.GetColors()
  local border, accent = colors.controlBorder, colors.accent
  for _, tab in ipairs(frame.ModeTabs.Tabs) do
    IconSkin.ApplySimpleBorder(tab.Icon, Theme.GetEdgeSize(), border)
    tab.SelectedTexture:SetColorTexture(accent[1], accent[2], accent[3], 1)
    tab.HighlightTexture:SetColorTexture(accent[1], accent[2], accent[3], 0.15)
    tab.TabGlow:SetColorTexture(accent[1], accent[2], accent[3], 0.2)
  end
  for _, tab in ipairs(PaperDollSidebarTabs.Tabs) do
    IconSkin.ApplySimpleBorder(tab.Icon, Theme.GetEdgeSize(), border)
    tab:GetCheckedTexture():SetColorTexture(accent[1], accent[2], accent[3], 1)
  end
  for slot in pairs(gearSlots) do PaintGearSlot(slot) end
end

local function SkinStatRow(row)
  Skins.Hide(row.Background)
  Skins.Font(row.Title, "nav")
  -- The game colors some stat values to convey their state.
  if row.Label then Theme.ApplyFont(row.Label, "body") end
  if row.Value then Theme.ApplyFont(row.Value, "body") end
end

local function InstallAverageItemLevel(statsPane)
  local headerHeight = 26
  local listTop = -8
  local header = CreateFrame("Frame", nil, statsPane)
  header:SetSize(100, headerHeight)
  header:SetPoint("TOP", statsPane, "TOP", 0, listTop)
  header:Hide()

  local value = header:CreateFontString(nil, "OVERLAY")
  value:SetPoint("CENTER")
  Skins.Font(value, "title")

  header:EnableMouse(true)
  header:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(STAT_AVERAGE_ITEM_LEVEL)
    GameTooltip:Show()
  end)
  local function HideItemLevelTooltip(self)
    if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
  end
  header:SetScript("OnLeave", HideItemLevelTooltip)
  header:SetScript("OnHide", HideItemLevelTooltip)

  local function RefreshAverageItemLevel()
    local _, equipped = GetAverageItemLevel()
    local available = not issecretvalue(equipped) and type(equipped) == "number" and equipped > 0
    if available then value:SetFormattedText("%.2f", equipped) end
    if header:IsShown() ~= available then
      statsPane.ScrollBox:SetPoint("TOPLEFT", statsPane, "TOPLEFT", 10, available and listTop - headerHeight or listTop)
      header:SetShown(available)
    end
  end

  local function WatchAverageItemLevel()
    header:RegisterEvent("PLAYER_AVG_ITEM_LEVEL_UPDATE")
    RefreshAverageItemLevel()
  end
  header:SetScript("OnEvent", RefreshAverageItemLevel)
  statsPane:HookScript("OnShow", WatchAverageItemLevel)
  statsPane:HookScript("OnHide", function()
    header:UnregisterEvent("PLAYER_AVG_ITEM_LEVEL_UPDATE")
  end)
  if statsPane:IsVisible() then WatchAverageItemLevel() end
end

local function SkinTitleRow(row)
  Skins.Hide(row.Stripe)
  Skins.Surface(row, true)
  Skins.Font(row.text)
  Skins.Selection(row.SelectedBar, 0.25)
  Skins.Selection(row:GetHighlightTexture(), 0.15)
end

local function SkinEquipmentSetRow(row)
  HideAtlas(row, "UI-Character-Info-OutfitCard")
  HideAtlas(row, "UI-Character-Info-OutfitIcon-Frame")
  Skins.Surface(row, true)
  Skins.Font(row.text)
  Skins.Icon(row.icon)
  Skins.Selection(row.SelectedBar, 0.25)
  Skins.Selection(row.HighlightBar, 0.15)
end

local function InstallCharacterSheet(frame)
  Skins.Chrome(frame)
  Skins.Hide(frame:GetPortrait())
  Skins.Surface(frame)
  Theme.ApplyFont(frame.TitleContainer.TitleText, "title")
  Theme.WidgetSkins.CloseButton(frame.CloseButton)

  for _, pane in ipairs({ frame.LeftPaneHost, frame.RightPaneHost }) do
    for _, region in ipairs({ pane:GetRegions() }) do
      if region:IsObjectType("Texture") then Skins.Hide(region) end
    end
  end
  for _, child in ipairs({ frame.RightPaneHost:GetChildren() }) do
    HideAtlas(child, "common-framedivider")
  end
  local levelHeader = PaperDollFrame.TopBackgroundStripHost
  Skins.Hide(levelHeader.TopBackgroundStrip)
  Skins.Hide(levelHeader.TopBackgroundStripBottomEdge)

  local modelScene = PaperDollFrame.CharacterModelScene
  local borderInset = Theme.GetEdgeSize()
  modelScene:ClearAllPoints()
  modelScene:SetPoint("TOPLEFT", levelHeader, "BOTTOMLEFT", borderInset, 0)
  modelScene:SetPoint("BOTTOMRIGHT", frame.LeftPaneHost, "BOTTOMRIGHT", -borderInset, borderInset)
  FadeModelBackdrop(modelScene)

  InstallAverageItemLevel(CharacterStatsPaneScrollBox)
  Skins.Hide(CharacterStatsPaneScrollBox.ClassBackground)
  for _, list in ipairs({ CharacterStatsPaneScrollBox, CharacterStatsPanePetScrollBox }) do
    Skins.Hide(list.Border)
    Skins.ScrollBar(list.ScrollBar)
    Skins.ScrollRows(list.ScrollBox, SkinStatRow, false)
  end
  local titles = PaperDollFrame.TitleManagerPane
  Skins.Hide(titles.Border)
  Skins.ScrollBar(titles.ScrollBar)
  Skins.ScrollRows(titles.ScrollBox, SkinTitleRow, false)

  local equipment = PaperDollFrame.EquipmentManagerPane
  Skins.Hide(equipment.Border)
  HideAtlas(equipment, "UI-Character-Info-ScrollLine")
  Skins.ScrollBar(equipment.ScrollBar)
  Skins.ScrollRows(equipment.ScrollBox, SkinEquipmentSetRow, false)
  Skins.Button(equipment.EquipSet)
  Skins.Button(equipment.SaveSet)
  Skins.Button(equipment.NewSet)
  InstallTabs(frame)
  for _, slot in ipairs(PaperDollItemsFrame.EquipmentSlots) do InstallGearSlot(slot) end
  for _, slot in ipairs(PaperDollItemsFrame.WeaponSlots) do InstallGearSlot(slot) end
  HideAtlas(CharacterAmmoSlot, "UI-Character-Info-GearSlotSmall")
  InstallGearSlot(CharacterAmmoSlot)
  Skins.Hook(_G, "PaperDollItemSlotButton_Update", PaintGearSlot)
  PaintCharacterSheet(frame)
end

Skins.Register("Blizzard_UIPanels_Game", "CharacterFrame", {
  install = InstallCharacterSheet,
  onTheme = PaintCharacterSheet,
})

local function SkinListRow(row)
  if row.Content then
    Skins.Font(row.Content.Name)
    Skins.Font(row.Content.Value)
  else
    Skins.Font(row.Name or row.Text, "nav")
  end
end

local function SkinSkillRow(row)
  SkinListRow(row)
  if row.Content then
    Skins.ColoredProgressBar(row.Content.SkillsBar)
  end
end

local function SkinList(frame)
  Skins.ScrollBar(frame.ScrollBar)
  Skins.ScrollRows(frame.ScrollBox, SkinListRow, false)
end

Skins.Register("Blizzard_UIPanels_Game", "SkillsFrame", {
  install = function(frame)
    Skins.ScrollBar(frame.ScrollBar)
    Skins.ScrollRows(frame.ScrollBox, SkinSkillRow, false)
    Skins.ColoredProgressBar(frame.SkillDetailFrame.RankBar)
  end,
  manageControls = false,
})

Skins.Register("Blizzard_UIPanels_Game", "PVPRankFrame", {
  install = function(frame)
    Skins.Font(frame.SeasonTimerField)
    Skins.Font(frame.MainInfoFrame.CurrentSeasonField, "nav")
    Skins.Font(frame.MainInfoFrame.CurrentRankField, "header")
    Skins.Font(frame.MainInfoFrame.CurrentRankProgressField)
  end,
  manageControls = false,
})

Skins.Register("Blizzard_Statistics", "StatisticsFrame", {
  install = SkinList,
  manageControls = false,
})
