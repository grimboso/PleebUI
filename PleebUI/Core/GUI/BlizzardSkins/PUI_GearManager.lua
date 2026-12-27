local _, ns = ...
local _G              = _G
local CreateFrame     = _G.CreateFrame
local hooksecurefunc  = _G.hooksecurefunc
local issecretvalue = _G.issecretvalue
local ipairs          = _G.ipairs
local tonumber        = _G.tonumber
local tostring        = _G.tostring
local type            = _G.type
local P = ns.Pleebug:DropIn({})
local Shared = ns.CharacterSheetShared
local CS_BG = Shared.BG
local CS_CONTROL = Shared.CONTROL
local CS_ACCENT = Shared.ACCENT
local CS_ApplyBackdrop = Shared.ApplyBackdrop
local CS_SkinButton = Shared.SkinButton
local CS_SkinTextureIcon = Shared.SkinTextureIcon
local CharacterSheet = ns.Registry.CharacterSheet

local gearIconTooltips = setmetatable({}, { __mode = "k" })
local gearPopupSearch = setmetatable({}, { __mode = "k" })

function CharacterSheet:InstallGearManagerIconTooltip(button)
  if gearIconTooltips[button] then return end
  button:HookScript("OnEnter", function(self)
    local icon = self:GetIconTexture()
    if issecretvalue(icon) or icon == nil then
      return
    end

    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local popup = _G.GearManagerPopupFrame
    local name = popup._puiCharSearchNames and popup._puiCharSearchNames[icon]
    if name then
      GameTooltip:SetText(name)
    elseif type(icon) == "string" then
      GameTooltip:SetText(icon:match("[^/\\]+$") or icon)
    else
      GameTooltip:SetText("Icon")
    end
    if type(icon) == "number" then
      GameTooltip:AddLine("Icon ID: " .. tostring(icon), 0.75, 0.75, 0.75)
    elseif type(icon) == "string" then
      GameTooltip:AddLine(icon, 0.75, 0.75, 0.75)
    end
    GameTooltip:Show()
  end)
  button:HookScript("OnLeave", function(self)
    if GameTooltip:IsOwned(self) then
      GameTooltip:Hide()
    end
  end)
  gearIconTooltips[button] = true
end

function CharacterSheet:FilterGearManagerIcons()
  local popup = _G.GearManagerPopupFrame
  if not (popup:IsShown() and popup.iconDataProvider) then
    return
  end

  local query = popup._puiCharIconSearch:GetText():match("^%s*(.-)%s*$"):lower()
  local selector = popup.IconSelector
  local selectedIcon = popup.BorderBox.SelectedIconArea.SelectedIconButton:GetIconTexture()
  if issecretvalue(selectedIcon) then
    selectedIcon = nil
  end

  popup._puiCharSearchNames = {}
  if query == "" then
    selector:SetSelectionsDataProvider(
      function(index) return popup:GetIconByIndex(index) end,
      function() return popup:GetNumIcons() end
    )
    selector:SetSelectedIndex(selectedIcon and popup:GetIndexOfIcon(selectedIcon) or nil)
    popup._puiCharNoIcons:Hide()
    popup:SetSelectedIconText()
    return
  end

  local results = {}
  local seen = {}
  local function AddIcon(icon, name)
    if issecretvalue(icon) or (type(icon) ~= "number" and type(icon) ~= "string") or seen[icon] then
      return
    end
    seen[icon] = true
    results[#results + 1] = icon
    if name and not issecretvalue(name) then
      popup._puiCharSearchNames[icon] = name
    end
  end

  local spellID = tonumber(query:match("^spell:(%d+)$"))
  local iconID = tonumber(query:match("^icon:(%d+)$"))
  if spellID then
    local icon = C_Spell.GetSpellTexture(spellID)
    if not issecretvalue(icon) and icon then
      local name = C_Spell.GetSpellName(spellID)
      AddIcon(icon, name)
    end
  elseif iconID then
    AddIcon(iconID)
  elseif query:match("^%d+$") then
    local count = popup:GetNumIcons()
    if not issecretvalue(count) and type(count) == "number" then
      for index = 1, count do
        local icon = popup:GetIconByIndex(index)
        if not issecretvalue(icon) and type(icon) == "number"
          and tostring(icon):find(query, 1, true) then
          AddIcon(icon)
        end
      end
    end
  else
    local exactIcon = C_Spell.GetSpellTexture(query)
    if not issecretvalue(exactIcon) and exactIcon then
      local exactName = C_Spell.GetSpellName(query)
      AddIcon(exactIcon, exactName)
    end

    if popup:GetIconFilter() ~= IconSelectorPopupFrameIconFilterTypes.Item then
      local skillLineCount = C_SpellBook.GetNumSpellBookSkillLines()
      if not issecretvalue(skillLineCount) and type(skillLineCount) == "number" then
        for line = 1, skillLineCount do
          local lineInfo = C_SpellBook.GetSpellBookSkillLineInfo(line)
          if lineInfo and not issecretvalue(lineInfo) then
            local offset = lineInfo.itemIndexOffset
            local count = lineInfo.numSpellBookItems
            if not issecretvalue(offset) and not issecretvalue(count)
              and type(offset) == "number" and type(count) == "number" then
              for slot = offset + 1, offset + count do
                local spell = C_SpellBook.GetSpellBookItemInfo(slot, Enum.SpellBookSpellBank.Player)
                if spell and not issecretvalue(spell) then
                  local name = spell.name
                  local icon = spell.iconID
                  local kind = spell.itemType
                  if not issecretvalue(name) and not issecretvalue(icon) and not issecretvalue(kind)
                    and kind == Enum.SpellBookItemType.Spell and type(name) == "string"
                    and name:lower():find(query, 1, true) then
                    AddIcon(icon, name)
                  end
                end
              end
            end
          end
        end
      end
    end

    local numIcons = popup:GetNumIcons()
    if not issecretvalue(numIcons) and type(numIcons) == "number" then
      for index = 1, numIcons do
        local icon = popup:GetIconByIndex(index)
        if not issecretvalue(icon) and type(icon) == "string"
          and icon:lower():find(query, 1, true) then
          AddIcon(icon, icon:match("[^/\\]+$") or icon)
        end
      end
    end
  end

  selector:SetSelectionsArray(results)
  local selectedIndex
  for index, icon in ipairs(results) do
    if icon == selectedIcon then
      selectedIndex = index
      break
    end
  end
  selector:SetSelectedIndex(selectedIndex)
  popup._puiCharNoIcons:SetShown(#results == 0)
  popup:SetSelectedIconText()
end

function CharacterSheet:ConfigureGearManagerPopup()
  local popup = _G.GearManagerPopupFrame

  if not gearPopupSearch[popup] then
    local search = CreateFrame("EditBox", nil, popup.BorderBox, "SearchBoxTemplate")
    search:SetSize(148, 22)
    search:SetPoint("TOPLEFT", popup.BorderBox, "TOPLEFT", 165, -65)
    search:SetAutoFocus(false)
    search.instructionText = "Search name or ID"
    search.Instructions:SetText(search.instructionText)
    search:HookScript("OnEnterPressed", function(self)
      self:ClearFocus()
      CharacterSheet:FilterGearManagerIcons()
    end)
    search:HookScript("OnTextChanged", function(self)
      if self:GetText() == "" then
        CharacterSheet:FilterGearManagerIcons()
      end
    end)
    search:HookScript("OnEscapePressed", function(self)
      self:SetText("")
      self:ClearFocus()
    end)
    popup._puiCharIconSearch = search
    ns.BlizzardSkins.EditBox(search)

    popup._puiCharNoIcons = popup.IconSelector:CreateFontString(nil, "OVERLAY")
    ns.BlizzardSkins.Font(popup._puiCharNoIcons)
    popup._puiCharNoIcons:SetPoint("CENTER", popup.IconSelector, "CENTER", 0, 0)
    popup._puiCharNoIcons:SetWidth(390)
    popup._puiCharNoIcons:SetText("No matching icons or known spells")
    popup._puiCharNoIcons:Hide()

    hooksecurefunc(popup.IconSelector, "RunSetup", function(_, button)
      CharacterSheet:InstallGearManagerIconTooltip(button)
    end)
    hooksecurefunc(popup, "SetIconFilterInternal", function(frame)
      CharacterSheet:FilterGearManagerIcons()
    end)
    popup:HookScript("OnShow", function(frame)
      CharacterSheet:ConfigureGearManagerPopup()
      frame._puiCharIconSearch:SetText("")
      CharacterSheet:FilterGearManagerIcons()
    end)
    gearPopupSearch[popup] = true
  end

  popup:SetFrameStrata("FULLSCREEN_DIALOG")
  popup.IconSelector:SetFrameStrata("FULLSCREEN_DIALOG")
  popup.IconSelector:SetFrameLevel(popup.BorderBox:GetFrameLevel() + 1)

  local host = CharacterSheet._shellHost
  popup:ClearAllPoints()
  popup:SetPoint("TOPLEFT", host, "TOPRIGHT", 0, 0)
  popup:SetPoint("BOTTOMLEFT", host, "BOTTOMRIGHT", 0, 0)
  popup.IconSelector:ClearAllPoints()
  popup.IconSelector:SetPoint("TOPLEFT", popup, "TOPLEFT", 21, -97)
  popup.IconSelector:SetPoint("BOTTOMRIGHT", popup, "BOTTOMRIGHT", -10, 37)
  if popup.IconSelector.initialized then
    for button in popup.IconSelector:EnumerateButtons() do
      self:InstallGearManagerIconTooltip(button)
    end
  end
  self:InstallGearManagerIconTooltip(popup.BorderBox.SelectedIconArea.SelectedIconButton)
end

local function CS_SkinEquipmentManagerPane()
  local pane = PaperDollFrame.EquipmentManagerPane

  local function UpdateChild(child)
    child.BgTop:SetAlpha(0)
    child.BgMiddle:SetAlpha(0)
    child.BgBottom:SetAlpha(0)

    child.HighlightBar:SetColorTexture(1, 1, 1, 0.25)
    child.HighlightBar:SetDrawLayer("BACKGROUND")

    local ar, ag, ab = CS_ACCENT()
    child.SelectedBar:SetColorTexture(ar, ag, ab, 0.18)
    child.SelectedBar:SetDrawLayer("BACKGROUND")

    CS_SkinTextureIcon(child.icon)
  end

  ns.BlizzardSkins.ScrollBar(pane.ScrollBar)

  if not pane.ScrollBox._puiCharHooked then
    hooksecurefunc(pane.ScrollBox, "Update", function(scrollBox)
      scrollBox:ForEachFrame(UpdateChild)
    end)
    pane.ScrollBox._puiCharHooked = true
  end

  pane.ScrollBox:ForEachFrame(UpdateChild)

  CS_SkinButton(pane.EquipSet)
  CS_SkinButton(pane.SaveSet)

  CharacterSheet:ConfigureGearManagerPopup()
end

local function CS_EnsureEquipmentFlyoutPagingControls()
  -- 12.1.7 updates four paging controls that its stock flyout XML does not create.
  if select(4, GetBuildInfo()) ~= 120107 then return end
  local nav = EquipmentFlyoutFrame.NavigationFrame

  for _, key in ipairs({ "PageTurnIndicatorLeft", "PrevPagePrompt", "PageTurnIndicatorRight", "NextPagePrompt" }) do
    if not nav[key] then
      local button = CreateFrame("Button", nil, nav)
      button:Hide()
      nav[key] = button
    end
  end
end

local function CS_UpdateEquipmentFlyoutItems()
  local flyout = EquipmentFlyoutFrame
  flyout:SetFrameStrata("FULLSCREEN_DIALOG")
  flyout.buttonFrame:SetFrameStrata("FULLSCREEN_DIALOG")
  flyout.NavigationFrame:SetFrameStrata("FULLSCREEN_DIALOG")
  ns.Theme.StripTextures(flyout.buttonFrame)
  CS_ApplyBackdrop(flyout.buttonFrame, CS_BG)

  for _, button in ipairs(flyout.buttons) do
    ns.Theme.StripTextures(button, button.icon)

    CS_ApplyBackdrop(button, CS_CONTROL)
    button.icon:ClearAllPoints()
    button.icon:SetPoint("TOPLEFT", button, "TOPLEFT", 1, -1)
    button.icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
    CS_SkinTextureIcon(button.icon)
  end
end

local function CS_UpdateEquipmentFlyoutNavigation()
  local flyout = EquipmentFlyoutFrame
  local nav = flyout.NavigationFrame
  nav:ClearAllPoints()
  nav:SetPoint("TOPLEFT", flyout.buttonFrame, "BOTTOMLEFT", 0, -2)
  nav:SetPoint("TOPRIGHT", flyout.buttonFrame, "BOTTOMRIGHT", 0, -2)

  ns.Theme.StripTextures(nav)
  CS_ApplyBackdrop(nav, CS_BG)
  ns.BlizzardSkins.Arrow(nav.PrevButton, "<")
  ns.BlizzardSkins.Arrow(nav.NextButton, ">")
end

local function CS_SkinEquipmentFlyout()
  EquipmentFlyoutFrame.buttonFrame.bg1:SetAlpha(0)
  EquipmentFlyoutFrame.buttonFrame:DisableDrawLayer("ARTWORK")
  CS_UpdateEquipmentFlyoutItems()
  CS_UpdateEquipmentFlyoutNavigation()

  if not CharacterSheet._equipmentFlyoutHooked then
    hooksecurefunc("EquipmentFlyout_UpdateItems", CS_UpdateEquipmentFlyoutItems)
    hooksecurefunc("EquipmentFlyout_SetBackgroundTexture", CS_UpdateEquipmentFlyoutNavigation)
    CharacterSheet._equipmentFlyoutHooked = true
  end
end
CharacterSheet.InstallGearManagerIconTooltip = P:Def("CharacterSheet.InstallGearManagerIconTooltip", CharacterSheet.InstallGearManagerIconTooltip)
CharacterSheet.FilterGearManagerIcons = P:Def("CharacterSheet.FilterGearManagerIcons", CharacterSheet.FilterGearManagerIcons)
CharacterSheet.ConfigureGearManagerPopup = P:Def("CharacterSheet.ConfigureGearManagerPopup", CharacterSheet.ConfigureGearManagerPopup)
CS_SkinEquipmentManagerPane = P:Def("CS_SkinEquipmentManagerPane", CS_SkinEquipmentManagerPane)
CS_SkinEquipmentFlyout = P:Def("CS_SkinEquipmentFlyout", CS_SkinEquipmentFlyout)

Shared.SkinEquipmentManagerPane = CS_SkinEquipmentManagerPane
Shared.EnsureEquipmentFlyoutPagingControls = CS_EnsureEquipmentFlyoutPagingControls
Shared.SkinEquipmentFlyout = CS_SkinEquipmentFlyout
