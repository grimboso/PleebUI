local _, ns = ...
local Skins = ns.BlizzardSkins

local itemButtons = setmetatable({}, { __mode = "k" })
local bankTabs = setmetatable({}, { __mode = "k" })

function Skins.BankItemButton(button)
  if itemButtons[button] then return end
  Skins.Hide(button:GetNormalTexture())
  Skins.Hide(button.Background)
  Skins.Surface(button)
  Skins.Icon(button.icon)
  Skins.Font(button.Count, "tiny")
  itemButtons[button] = true
end

local function SkinBankItems(panel)
  for button in panel.itemButtonPool:EnumerateActive() do
    Skins.BankItemButton(button)
  end
end

local function SkinBankTab(button)
  if bankTabs[button] then return end
  Skins.Button(button)
  Skins.Icon(button.Icon)
  Skins.Selection(button.SelectedTexture, 0.25)
  bankTabs[button] = true
end

local function SkinBankTabs(panel)
  for button in panel.bankTabPool:EnumerateActive() do SkinBankTab(button) end
  SkinBankTab(panel.PurchaseTab)
end

local function SkinForeverBankPageTabs(frame)
  for tab in frame.bankPageTabPool:EnumerateActive() do
    if not bankTabs[tab] then
      bankTabs[tab] = true
      Skins.Hide(tab.Background)
      Skins.Surface(tab, true)
      tab.Icon:RemoveMaskTexture(tab.Mask)
      for _, texture in ipairs({ tab.SelectedTexture, tab.HighlightTexture, tab.TabGlow }) do
        texture:ClearAllPoints()
        texture:SetAllPoints(tab.Icon)
        Skins.Selection(texture, 0.25)
      end
    end
  end
end

local function SkinForeverBankBags(frame)
  for button in frame.itemButtonBagPool:EnumerateActive() do
    Skins.BankItemButton(button)
  end
end

-- Forever 1.60.2 replaced the bank tabs and item pool with one paged grid.
local function SkinForeverGridButtons(grid)
  for button in grid:EnumerateValidEntries() do
    Skins.BankItemButton(button)
    -- Each refresh sets the vertex color, which can restore the texture's alpha.
    button.Background:Hide()
  end
  for button in grid:EnumerateValidHeaders() do
    Skins.BankItemButton(button)
  end
end

local function InstallForeverGrid(panel)
  local grid = panel.PaginatedContainerGrid
  Skins.Hide(panel.TopBackgroundStripHost)
  Skins.Hide(panel.EdgeShadows)
  Skins.EditBox(panel.BankItemSearchBox)
  Skins.Surface(panel.AutoSortButton, true)
  Skins.Button(panel.PurchaseButton)
  Skins.Font(panel.BagText)
  Skins.Font(panel.BagCost)
  Skins.Paging(grid.PagingControls)
  Skins.Hook(grid, "PostCurrentPageDisplay", SkinForeverGridButtons)
  SkinForeverGridButtons(grid)
end

local function SkinBankCheckbox(checkbox)
  Skins.CheckBox(checkbox)
  Skins.Hook(checkbox, "Init", function(control) Skins.Font(control.Text) end)
end

Skins.Register("Blizzard_UIPanels_Game", "BankFrame", {
  label = "Bank and Warband bank", category = "Bags",
  shell = Skins.Shell,
  install = function(frame)
    local panel = frame.BankPanel
    if ns.Client.IsForever and panel.PaginatedContainerGrid then
      InstallForeverGrid(panel)
      return
    end
    if not ns.Client.IsForever then Skins.TabSystem(frame.TabSystem) end
    Skins.EditBox(frame.BankItemSearchBox)
    Skins.Hide(panel.NineSlice)
    Skins.Hide(panel.EdgeShadows)
    if not ns.Client.IsForever then Skins.Font(panel.Header.Text, "header") end
    Skins.Surface(panel.AutoSortButton, true)

    local money = panel.MoneyFrame
    Skins.StripRegions(money.Border)
    Skins.Surface(money.Border, true)
    Skins.Button(money.WithdrawButton)
    Skins.Button(money.DepositButton)

    if ns.Client.IsForever then
      Skins.Font(frame.BagText)
      Skins.Font(frame.BagCost)
      Skins.Button(panel.PurchaseButton)
      Skins.Hook(frame, "RefreshPageTabs", SkinForeverBankPageTabs)
      Skins.Hook(frame, "RefreshBagButtons", SkinForeverBankBags)
      SkinForeverBankPageTabs(frame)
      SkinForeverBankBags(frame)
    else
      local deposit = panel.AutoDepositFrame
      Skins.Button(deposit.DepositButton)
      SkinBankCheckbox(deposit.IncludeReagentsCheckbox)
    end

    for _, prompt in ipairs(panel.Prompts) do
      Skins.StripRegions(prompt)
      Skins.Font(prompt.Title, "title")
      Skins.Font(prompt.PromptText)
    end
    local cost = panel.PurchasePrompt.TabCostFrame
    Skins.Font(cost.TabCost)
    Skins.Button(cost.PurchaseButton)

    local settings = panel.TabSettingsMenu.DepositSettingsMenu
    for _, region in ipairs({ settings:GetRegions() }) do
      if region:IsObjectType("Texture") then Skins.Hide(region) end
    end
    Skins.Font(settings.AssignExpansionHeader)
    Skins.Font(settings.AssignSettingsHeader)
    Skins.Font(settings.CleanUpSettingsHeader)
    Skins.Dropdown(settings.ExpansionFilterDropdown)
    Skins.DropdownMenu(settings.ExpansionFilterDropdown)
    for _, checkbox in ipairs(settings.DepositSettingsCheckboxes) do SkinBankCheckbox(checkbox) end

    -- Native pools rebuild on tab switches and purchases, not on every item update.
    Skins.Hook(panel, "GenerateItemSlotsForSelectedTab", SkinBankItems)
    SkinBankItems(panel)
    if panel.bankTabPool then
      Skins.Hook(panel, "RefreshBankTabs", SkinBankTabs)
      SkinBankTabs(panel)
    end
  end,
})

Skins.Register("Blizzard_UIPanels_Game", "BankCleanUpConfirmationPopup", {
  label = "Bank sorting confirmation", category = "Bags",
  shell = Skins.Panel,
  install = function(frame)
    Skins.Font(frame.Text)
    Skins.Font(frame.HidePopupCheckbox.Label)
    Skins.CheckBox(frame.HidePopupCheckbox.Checkbox)
    Skins.Button(frame.AcceptButton)
    Skins.Button(frame.CancelButton)
  end,
})

Skins.Register("Blizzard_GuildBankUI", "GuildBankFrame", {
  label = "Guild bank", category = "Bags",
  install = function(frame)
    Skins.StripRegions(frame, { [frame.Portrait] = true })
    Skins.Shell(frame)
    Skins.Icon(frame.Portrait)
    Skins.Hide(frame.Emblem)
    Skins.Texts(frame)
    Skins.EditBox(GuildItemSearchBox)
    Skins.Button(frame.DepositButton)
    Skins.Button(frame.WithdrawButton)
    Skins.StripRegions(frame.MoneyFrameBG)
    Skins.Font(frame.MoneyFrameBG.LimitLabel)
    Skins.Font(frame.MoneyFrameBG.UnlimitedLabel)

    for _, column in ipairs(frame.Columns) do
      Skins.Hide(column.Background)
      for _, button in ipairs(column.Buttons) do Skins.BankItemButton(button) end
    end
    for _, tab in ipairs(frame.BankTabs) do
      for _, region in ipairs({ tab:GetRegions() }) do
        if region:IsObjectType("Texture") then Skins.Hide(region) end
      end
      local button = tab.Button
      Skins.IconButton(button, button.IconTexture)
      local checked = button:GetCheckedTexture()
      checked:SetAllPoints(button)
      Skins.Selection(checked, 0.25)
    end
    Skins.WindowTabs(frame, frame.Tabs)

    Skins.Texts(frame.BuyInfo)
    Skins.Button(frame.BuyInfo.PurchaseButton)
    Skins.ScrollBar(frame.Log.ScrollBar)
    ns.Theme.ApplyFont(frame.Log.MessageFrame, "body")
    Skins.Button(frame.Info.SaveButton)
    Skins.Font(frame.Info.ScrollFrame.EditBox)
    Skins.ScrollBar(frame.Info.ScrollFrame.ScrollBar)
  end,
})
