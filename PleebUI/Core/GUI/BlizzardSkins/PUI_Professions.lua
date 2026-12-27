local _, ns = ...
local Skins = ns.BlizzardSkins
local Templates = {}
ns.ProfessionSkins = Templates
local items = setmetatable({}, { __mode = "k" })
local slots = setmetatable({}, { __mode = "k" })
local tabs = setmetatable({}, { __mode = "k" })
local forms = setmetatable({}, { __mode = "k" })
local flyouts = setmetatable({}, { __mode = "k" })
local activeFlyout
local flyoutHooked = false

function Templates.Fonts(frame)
  for _, region in ipairs({ frame:GetRegions() }) do
    if region:IsObjectType("FontString") then ns.Theme.ApplyFont(region, "body") end
  end
end

function Templates.Item(button)
  if not button or items[button] then return end
  items[button] = true
  Skins.Surface(button, true, true)
  Skins.Hide(button.SlotBackground)
  Skins.Icon(button.Icon)
  Templates.Fonts(button)
  -- Normal/pushed slots can hold an add-reagent symbol; quality/lock state stays native.
end

function Templates.Spinner(edit)
  Skins.EditBox(edit)
  for _, region in ipairs({ edit:GetRegions() }) do
    if region:IsObjectType("Texture") then Skins.Hide(region) end
  end
  Skins.Arrow(edit.DecrementButton, "<")
  Skins.Arrow(edit.IncrementButton, ">")
end

function Templates.Note(note)
  Skins.Hide(note.Border)
  Skins.Surface(note, true, true)
  Templates.Fonts(note.TitleBox)
  local edit = note.ScrollingEditBox.ScrollBox.EditBox
  ns.Theme.ApplyFont(edit, "body")
  Skins.Hook(edit, "SetFontObject", function(text)
    ns.Theme.ApplyFont(text, "body")
  end)
end

function Templates.Tabs(system)
  for _, tab in ipairs({ system:GetChildren() }) do
    if tab:IsObjectType("Button") and not tabs[tab] then
      tabs[tab] = true
      Skins.Tab(tab)
    end
  end
end

function Templates.Rank(bar)
  Skins.Hide(bar.Border)
  Skins.Hide(bar.Background)
  if ns.Client.IsForever then
    local track = Skins.Surface(bar)
    track:ClearAllPoints()
    track:SetAllPoints(bar.Background)
  else
    Skins.Surface(bar, true, true)
  end
  ns.Theme.ApplyFont(bar.Rank.Text, "tiny")
  bar.Rank.Text:SetHeight(0)
  Skins.DropdownArrow(bar.ExpansionDropdownButton)
  -- Fill, mask and flare are owned by the native profession/rank animation.
end

local function RepaintRecipeRow(row)
  if row.Label then
    ns.Theme.ApplyFont(row.Label, "body")
    row.Label:SetHeight(0)
  end
  if row.Count then
    ns.Theme.ApplyFont(row.Count, "body")
    row.Count:SetHeight(0)
  end
end

local function InstallRecipeRow(row)
  RepaintRecipeRow(row)
  if row.LeftPiece then
    Skins.Hide(row.LeftPiece)
    Skins.Hide(row.CenterPiece)
    Skins.Hide(row.RightPiece)
    Skins.Surface(row, true, true)
    for _, border in ipairs({ row.RankBar.BorderLeft, row.RankBar.BorderMid, row.RankBar.BorderRight }) do Skins.Hide(border) end
    ns.Theme.ApplyFont(row.RankBar.Rank, "tiny")
    Skins.Hook(row.Label, "SetFontObject", function() RepaintRecipeRow(row) end)
  end
  if row.SelectedOverlay then
    row.SelectedOverlay:SetDrawLayer("BACKGROUND", 1)
    row.SelectedOverlay:SetAllPoints(row)
    Skins.Selection(row.SelectedOverlay, 0.07)
    row.HighlightOverlay:SetDrawLayer("HIGHLIGHT")
    row.HighlightOverlay:SetAllPoints(row)
    row.HighlightOverlay:SetColorTexture(1, 1, 1, 0.06)
    ns.Theme.ApplyFont(row.SkillUps.Text, "tiny")
  end
end

function Templates.RecipeList(list)
  Skins.Chrome(list)
  Skins.Hide(list.BackgroundNineSlice)
  Skins.EditBox(list.SearchBox)
  Skins.Dropdown(list.FilterDropdown)
  Skins.ScrollBar(list.ScrollBar)
  Skins.Font(list.NoResultsText)
  Skins.ScrollRows(list.ScrollBox, InstallRecipeRow, RepaintRecipeRow)
end

function Templates.RecipeRows(list)
  Skins.ScrollRows(list.ScrollBox, InstallRecipeRow, RepaintRecipeRow)
end

local function RepaintTableRow(row)
  for _, cell in ipairs({ row:GetChildren() }) do Templates.Fonts(cell) end
end

local function InstallTableRow(row)
  row.HighlightTexture:SetColorTexture(1, 1, 1, 0.08)
  row.HighlightTexture:SetDrawLayer("BACKGROUND", 1)
  RepaintTableRow(row)
end

function Templates.TableRows(list)
  Skins.ScrollRows(list.ScrollBox, InstallTableRow, RepaintTableRow)
  for _, header in ipairs({ list.HeaderContainer:GetChildren() }) do Templates.Fonts(header) end
end

function Templates.TableList(list)
  Skins.Chrome(list)
  Skins.ScrollBar(list.ScrollBar)
  Skins.Font(list.ResultsText)
  Templates.TableRows(list)
end

local function SkinReagentSlot(slot)
  if not slots[slot] then
    slots[slot] = true
    Templates.Item(slot.Button)
    Skins.CheckBox(slot.Checkbox)
    ns.Theme.ApplyFont(slot.Name, "body")
  end
end

local function RepaintFlyoutRow(button)
  Templates.Fonts(button)
end

local function RefreshFlyout()
  if not activeFlyout then return end
  local shown = activeFlyout:IsVisible()
  if issecretvalue(shown) or not shown then return end
  local frame = activeFlyout
  if not flyouts[frame] then
    flyouts[frame] = true
    frame.__puiUseTextureBackdrop = true
    Skins.Panel(frame)
    Skins.ScrollBar(frame.ScrollBar)
    Skins.CheckBox(frame.HideUnownedCheckbox)
    Templates.Item(frame.UndoItem)
    Templates.Fonts(frame)
    Skins.Hook(frame, "InitializeContents", RefreshFlyout)
  end
  Skins.ScrollRows(frame.ScrollBox, Templates.Item, RepaintFlyoutRow)
end

function Templates.ObserveFlyouts()
  if flyoutHooked then return end
  flyoutHooked = true
  Skins.Hook(_G, "OpenProfessionsItemFlyout", function(_, _, behavior)
    activeFlyout = behavior.flyout
    RefreshFlyout()
  end)
end

function Templates.RefreshForm(form)
  for slot in form.reagentSlotPool:EnumerateActive() do SkinReagentSlot(slot) end
  for _, key in ipairs({ "salvageSlot", "enchantSlot" }) do
    local slot = form[key]
    if slot then
      Templates.Item(slot.Button)
      ns.Theme.ApplyFont(slot.Name, "body")
    end
  end
  RefreshFlyout()
end

function Templates.Schematic(form)
  if not forms[form] then
    forms[form] = true
    Skins.Chrome(form)
    Skins.Hide(form.MinimalBackground)
    Templates.Fonts(form)
    Templates.Fonts(form.Details)
    for _, container in ipairs({ form.Reagents, form.OptionalReagents, form.FinishingReagents, form.Concentrate }) do Templates.Fonts(container) end
    Templates.Fonts(form.FirstCraftBonus)
    ns.Theme.ApplyFont(form.RecipeSourceButton.Text, "body")
    ns.Theme.ApplyFont(form.OutputIcon.Count, "body")
    Skins.CheckBox(form.TrackRecipeCheckbox)
    Skins.CheckBox(form.AllocateBestQualityCheckbox)
    Skins.Dropdown(form.RecipeLevelDropdown)
    Skins.Hook(form, "Init", Templates.RefreshForm)
    Templates.ObserveFlyouts()
  end
  Templates.RefreshForm(form)
end

local isForever = ns.Client.IsForever

local function SkinSideTab(tab)
  Skins.Hide(tab.Background)
  Skins.Surface(tab, true)
  tab.Icon:RemoveMaskTexture(tab.Mask)
  Skins.Icon(tab.Icon)
  Skins.Hook(tab, "UpdateIconInterior", function() Skins.Icon(tab.Icon) end)

  local selected = tab.SelectedTexture
  selected:ClearAllPoints()
  selected:SetPoint("BOTTOMLEFT", tab.Icon, "BOTTOMLEFT", 0, 1)
  selected:SetPoint("BOTTOMRIGHT", tab.Icon, "BOTTOMRIGHT", 0, 1)
  selected:SetHeight(2)
  Skins.Selection(selected, 1)

  tab.HighlightTexture:ClearAllPoints()
  tab.HighlightTexture:SetAllPoints(tab.Icon)
  Skins.Selection(tab.HighlightTexture, 0.15)
  tab.TabGlow:ClearAllPoints()
  tab.TabGlow:SetAllPoints(tab.Icon)
  Skins.Selection(tab.TabGlow, 0.25)
end

local function SkinOverview(page)
  local content = page.ProfessionsContentFrame
  for _, entry in ipairs({
    content.PrimaryProfession1, content.PrimaryProfession2,
    content.SecondaryProfession1, content.SecondaryProfession2, content.SecondaryProfession3,
  }) do
    Skins.Hide(entry.Background)
    Skins.Surface(entry, true)
    Skins.Font(entry.ProfessionName, "header")
    Skins.Font(entry.missingHeader, "header")
    Skins.Font(entry.missingText)
    Skins.Font(entry.specialization)
    Templates.Rank(entry.StatusBar)
    for _, button in ipairs(entry.spellButtons) do
      Skins.Hide(button.IconBorder)
      Skins.Hide(button.IconTextureOverlay)
      Skins.Icon(button.IconTexture)
      ns.Theme.ApplyFont(button.spellString, "body")
      ns.Theme.ApplyFont(button.subSpellString, "tiny")
    end
  end
end

local function RefreshProfessions(frame)
  if not isForever then Templates.Tabs(frame.TabSystem) end
  Templates.RecipeRows(frame.CraftingPage.RecipeList)
  Templates.RefreshForm(frame.CraftingPage.SchematicForm)
end

Skins.Register("Blizzard_Professions", "ProfessionsFrame", {
  prepareOnLoad = true,
  motionPages = function(frame, watchPage)
    watchPage(frame, frame.CraftingPage)
    watchPage(frame, frame.SpecPage)
    watchPage(frame, frame.OrdersPage)
    if isForever then watchPage(frame, frame.BookPage) end
  end,
  shell = Skins.Shell,
  install = function(frame)
    local page = frame.CraftingPage
    if isForever then
      SkinSideTab(frame.ProfessionsOverviewTab)
      for _, tab in ipairs(frame.rightProfessionTabs) do SkinSideTab(tab) end
      SkinOverview(frame.BookPage)
      for _, region in ipairs({ page:GetRegions() }) do
        if region:IsObjectType("Texture") and region:GetAtlas() == "Profession-Background-Template2" then
          Skins.Hide(region)
        end
      end
    else
      Templates.Tabs(frame.TabSystem)
      Skins.Hook(frame, "UpdateTabs", function() Templates.Tabs(frame.TabSystem) end)
    end

    for _, button in ipairs({ page.CreateButton, page.CreateAllButton, page.ViewGuildCraftersButton }) do Skins.Button(button, true) end
    Templates.Spinner(page.CreateMultipleInputBox)
    Skins.EditBox(page.MinimizedSearchBox)
    Templates.RecipeList(page.RecipeList)
    Templates.Schematic(page.SchematicForm)
    Templates.Rank(page.RankBar)
    Templates.Fonts(page.ConcentrationDisplay)
    for _, button in ipairs(page.InventorySlots) do
      Skins.Surface(button, true, true)
      Skins.Icon(button.icon)
    end
    -- Native help, profession-link, maximize/minimize and cast-bar handlers stay intact.
  end,
  onShow = RefreshProfessions,
})

Skins.Register("Blizzard_ProfessionsBook", "ProfessionsBookFrame", {
  prepareOnLoad = true,
  shell = Skins.Shell,
  install = function(frame)
    Skins.Hide(ProfessionsBookPage1)
    Skins.Hide(ProfessionsBookPage2)
    for _, entry in ipairs({ PrimaryProfession1, PrimaryProfession2, SecondaryProfession1, SecondaryProfession2, SecondaryProfession3 }) do
      Skins.Font(entry.professionName, "header")
      Skins.Font(entry.missingHeader, "header")
      Skins.Font(entry.missingText)
      Skins.Font(entry.rank)
      for _, button in ipairs({ entry.SpellButton1, entry.SpellButton2 }) do
        Skins.Surface(button, true, true)
        Skins.Icon(button.IconTexture)
        ns.Theme.ApplyFont(button.spellString, "body")
        ns.Theme.ApplyFont(button.subSpellString, "tiny")
        Skins.Hide(_G[button:GetName() .. "NameFrame"])
      end
      Skins.Bar(entry.statusBar)
      ns.Theme.ApplyFont(entry.statusBar.rankText, "tiny")
      for _, suffix in ipairs({ "Left", "Right", "BGLeft", "BGRight", "BGMiddle" }) do Skins.Hide(_G[entry.statusBar:GetName() .. suffix]) end
    end
    -- Secure spell/flyout attributes, cooldowns, checked state and unlearning stay native.
  end,
})

Skins.Register("Blizzard_Professions", "InspectRecipeFrame", {
  shell = Skins.Shell,
  install = function(frame)
    Templates.Schematic(frame.SchematicForm)
  end,
  onShow = function(frame) Templates.RefreshForm(frame.SchematicForm) end,
})

local specializationTabs = setmetatable({}, { __mode = "k" })

local function RefreshSpecTabs(page)
  for tab in page.tabsPool:EnumerateActive() do
    if not specializationTabs[tab] then
      specializationTabs[tab] = true
      Skins.Tab(tab)
    end
  end
end

Skins.Register("Blizzard_Professions", "ProfessionsFrame.SpecPage", {
  install = function(page)
    for _, button in ipairs({ page.ApplyButton, page.UnlockTabButton, page.ViewTreeButton,
      page.ViewPreviewButton, page.BackToFullTreeButton, page.BackToPreviewButton,
      page.DetailedView.UnlockPathButton, page.DetailedView.SpendPointsButton }) do Skins.Button(button, true) end
    for _, region in ipairs({ page.PanelFooter:GetRegions() }) do
      if region:IsObjectType("Texture") then Skins.Hide(region) end
    end
    Skins.Hide(page.TopDivider)
    Skins.Hide(page.VerticalDivider)
    Templates.Fonts(page.TreeView)
    Templates.Fonts(page.DetailedView)
    Templates.Fonts(page.DetailedView.UnspentPoints)
    Templates.Fonts(page.TreePreview)
    RefreshSpecTabs(page)
    Skins.Hook(page, "UpdateTabs", RefreshSpecTabs)
    -- Tree paths, dials, unlock states and knowledge animations remain native.
  end,
  onShow = RefreshSpecTabs,
})

local function RefreshOrders(page)
  Templates.RecipeRows(page.BrowseFrame.RecipeList)
  Templates.RefreshForm(page.OrderView.OrderDetails.SchematicForm)
  Templates.TableRows(page.BrowseFrame.OrderList)
end

Skins.Register("Blizzard_Professions", "ProfessionsFrame.OrdersPage", {
  install = function(page)
    local browse = page.BrowseFrame
    Templates.RecipeList(browse.RecipeList)
    Templates.TableList(browse.OrderList)
    Skins.Button(browse.SearchButton, true)
    Skins.Arrow(browse.BackButton, "<")
    for _, tab in ipairs({ browse.PublicOrdersButton, browse.GuildOrdersButton, browse.NpcOrdersButton, browse.PersonalOrdersButton }) do Skins.Tab(tab) end
    Skins.Hide(browse.OrdersRemainingDisplay.Background)
    Templates.Fonts(browse.OrdersRemainingDisplay)
    local view = page.OrderView
    for _, button in ipairs({ view.CreateButton, view.CompleteOrderButton, view.StartRecraftButton, view.StopRecraftButton,
      view.OrderInfo.BackButton, view.OrderInfo.StartOrderButton, view.OrderInfo.DeclineOrderButton, view.OrderInfo.ReleaseOrderButton }) do Skins.Button(button, true) end
    Templates.Rank(view.RankBar)
    Templates.Fonts(view.ConcentrationDisplay)
    Skins.Chrome(view.OrderInfo)
    Templates.Fonts(view.OrderInfo)
    Skins.Hide(view.OrderInfo.NoteBox.Background.Border)
    Templates.Fonts(view.OrderInfo.NoteBox)
    Templates.Fonts(view.OrderInfo.OrderReagentsWarning)
    Skins.Hide(view.OrderInfo.NPCRewardsFrame.Background)
    Templates.Fonts(view.OrderInfo.NPCRewardsFrame)
    Templates.Item(view.OrderInfo.NPCRewardsFrame.RewardItem1)
    Templates.Item(view.OrderInfo.NPCRewardsFrame.RewardItem2)
    Skins.Chrome(view.OrderDetails)
    Templates.Schematic(view.OrderDetails.SchematicForm)
    Templates.Fonts(view.OrderDetails.FulfillmentForm)
    Templates.Note(view.OrderDetails.FulfillmentForm.NoteEditBox)
    -- Sorting, commissions, reagent ownership, glow alerts and completion stay native.
  end,
  onShow = RefreshOrders,
})

local function InstallQualityDialog(frame)
  Skins.Shell(frame)
  -- This template's extra direct texture is its decorative quality-window background.
  for _, region in ipairs({ frame:GetRegions() }) do
    if region:IsObjectType("Texture") then Skins.Hide(region) end
  end
  ns.Theme.WidgetSkins.CloseButton(frame.ClosePanelButton)
  Skins.Button(frame.AcceptButton)
  Skins.Button(frame.CancelButton)
  for _, container in ipairs({ frame.Container1, frame.Container2, frame.Container3 }) do
    Templates.Item(container.Button)
    Templates.Spinner(container.EditBox)
  end
end

Skins.Register("Blizzard_ProfessionsCustomerOrders", "ProfessionsCustomerOrdersFrame.Form.QualityDialog", { install = InstallQualityDialog })

for _, name in ipairs({ "ProfessionsFrame.CraftingPage.SchematicForm.QualityDialog",
  "ProfessionsFrame.OrdersPage.OrderView.OrderDetails.SchematicForm.QualityDialog",
  "InspectRecipeFrame.SchematicForm.QualityDialog" }) do
  Skins.Register("Blizzard_Professions", name, { install = InstallQualityDialog })
end

local function RepaintOutputRow(row)
  ns.Theme.ApplyFont(row.ItemContainer.Text, "body")
end

local function InstallOutputRow(row)
  local item = row.ItemContainer
  Skins.Hide(item.NameFrame)
  Skins.Hide(item.BorderFrame)
  Skins.Surface(item, true, true)
  Skins.IconButton(item.Item, item.Item.icon, true)
  ns.Theme.ApplyFont(item.CritText, "tiny")
  ns.Theme.ApplyFont(item.Item.Count, "body")
  item.HighlightNameFrame:SetColorTexture(1, 1, 1, 0.08)
  item.PushedNameFrame:SetColorTexture(1, 1, 1, 0.12)
  for _, extra in ipairs({ row.Multicraft, row.Resources, row.BonusCraft }) do
    ns.Theme.ApplyFont(extra.Text, "tiny")
  end
  RepaintOutputRow(row)
  -- CritFrame, resource icons and multicraft counts convey native results.
end

local callbacks = {
  install = function(frame)
    Skins.Shell(frame)
    ns.Theme.WidgetSkins.CloseButton(frame.ClosePanelButton)
    Skins.ScrollBar(frame.ScrollBar)
    Skins.ScrollRows(frame.ScrollBox, InstallOutputRow, RepaintOutputRow)
  end,
  onShow = function(frame) Skins.ScrollRows(frame.ScrollBox, InstallOutputRow, RepaintOutputRow) end,
}
Skins.Register("Blizzard_Professions", "ProfessionsFrame.CraftingPage.CraftingOutputLog", callbacks)
Skins.Register("Blizzard_Professions", "ProfessionsFrame.OrdersPage.OrderView.CraftingOutputLog", callbacks)

local function RepaintSearchRow(row)
  ns.Theme.ApplyFont(row.Name, "body")
end

local function InstallSearchRow(row)
  Skins.Button(row, true)
  Skins.Hide(row.IconFrame)
  Skins.Icon(row.Icon)
  RepaintSearchRow(row)
end

Skins.Register("Blizzard_Professions", "ProfessionsFrame.CraftingPage.MinimizedSearchResults", {
  shell = Skins.Shell,
  install = function(frame)
    Skins.ScrollBar(frame.ScrollBar)
    Skins.ScrollRows(frame.ScrollBox, InstallSearchRow, RepaintSearchRow)
  end,
  onShow = function(frame) Skins.ScrollRows(frame.ScrollBox, InstallSearchRow, RepaintSearchRow) end,
})

local function RepaintCrafterRow(row)
  ns.Theme.ApplyFont(row.Text, "body")
end

Skins.Register("Blizzard_Professions", "ProfessionsFrame.CraftingPage.GuildFrame", {
  shell = Skins.Panel,
  install = function(frame)
    Skins.Chrome(frame.Container)
    Skins.Font(frame.Title, "header")
    Skins.ScrollBar(frame.Container.ScrollBar)
    Skins.ScrollRows(frame.Container.ScrollBox, RepaintCrafterRow, RepaintCrafterRow)
  end,
  onShow = function(frame) Skins.ScrollRows(frame.Container.ScrollBox, RepaintCrafterRow, RepaintCrafterRow) end,
})

local categorySurfaces = setmetatable({}, { __mode = "k" })

local function PaintCategory(row)
  if row.isSpacer then
    local surface = categorySurfaces[row]
    if surface then surface:Hide() end
    return
  end

  local surface = categorySurfaces[row]
  if not surface then
    surface = Skins.Surface(row, false, true)
    categorySurfaces[row] = surface
  end
  surface:Show()
  Skins.Hide(row.NormalTexture)
  Skins.Hide(row.Lines)
  row.SelectedTexture:SetDrawLayer("BACKGROUND", 1)
  row.SelectedTexture:SetAllPoints(row)
  row.SelectedTexture:SetBlendMode("BLEND")
  Skins.Selection(row.SelectedTexture, 0.18)
  row.HighlightTexture:SetDrawLayer("BACKGROUND", 2)
  row.HighlightTexture:SetAllPoints(row)
  row.HighlightTexture:SetBlendMode("BLEND")
  row.HighlightTexture:SetColorTexture(1, 1, 1, 0.10)
  ns.Theme.ApplyFont(row.Text, "body")
  row.Text:SetHeight(0)
  row.Text:SetDrawLayer("OVERLAY")
end

local function InstallCategory(row)
  Skins.Hook(row, "Init", PaintCategory)
  PaintCategory(row)
end

local function RefreshCustomerOrders(frame)
  Templates.TableRows(frame.BrowseOrders.RecipeList)
  Templates.TableRows(frame.MyOrdersPage.OrderList)
  Skins.ScrollRows(frame.BrowseOrders.CategoryList.ScrollBox, InstallCategory, PaintCategory)
end

Skins.Register("Blizzard_ProfessionsCustomerOrders", "ProfessionsCustomerOrdersFrame", {
  shell = Skins.Shell,
  install = function(frame)
    Skins.Tab(frame.BrowseTab)
    Skins.Tab(frame.OrdersTab)
    Skins.Chrome(frame.MoneyFrameInset)
    Skins.Chrome(frame.MoneyFrameBorder)
    for _, region in ipairs({ frame.MoneyFrameBorder:GetRegions() }) do
      if region:IsObjectType("Texture") then Skins.Hide(region) end
    end
    local browse = frame.BrowseOrders
    Skins.Chrome(browse.CategoryList)
    local categoryScrollBox = browse.CategoryList.ScrollBox
    local categoryScrollBar = browse.CategoryList.ScrollBar
    Skins.Surface(categoryScrollBox, true, true)
    Skins.ScrollBar(categoryScrollBar)
    categoryScrollBar:ClearAllPoints()
    categoryScrollBar:SetPoint("TOPLEFT", categoryScrollBox, "TOPRIGHT", 4, 0)
    categoryScrollBar:SetPoint("BOTTOMLEFT", categoryScrollBox, "BOTTOMRIGHT", 4, 4)
    Skins.EditBox(browse.SearchBar.SearchBox)
    Skins.Button(browse.SearchBar.SearchButton, true)
    Skins.Dropdown(browse.SearchBar.FilterDropdown)
    Templates.TableList(browse.RecipeList)
    Templates.TableList(frame.MyOrdersPage.OrderList)
    RefreshCustomerOrders(frame)
  end,
  onShow = RefreshCustomerOrders,
})

Skins.Register("Blizzard_ProfessionsCustomerOrders", "ProfessionsCustomerOrdersFrame.Form", {
  install = function(form)
    Skins.Hide(form.RecipeHeader)
    Skins.Chrome(form.LeftPanelBackground)
    Skins.Chrome(form.RightPanelBackground)
    Templates.Fonts(form)
    Templates.Fonts(form.ReagentContainer)
    Templates.Fonts(form.ReagentContainer.Reagents)
    Templates.Fonts(form.ReagentContainer.OptionalReagents)
    Templates.Fonts(form.MinimumQuality)
    Templates.Fonts(form.OrderRecipientDisplay)
    Skins.Button(form.BackButton, true)
    Skins.CheckBox(form.TrackRecipeCheckbox.Checkbox)
    Templates.Fonts(form.TrackRecipeCheckbox)
    Skins.CheckBox(form.AllocateBestQualityCheckbox)
    Skins.EditBox(form.OrderRecipientTarget)
    Skins.Dropdown(form.MinimumQuality.Dropdown)
    Skins.Dropdown(form.OrderRecipientDropdown)
    local payment = form.PaymentContainer
    Templates.Fonts(payment)
    for _, edit in ipairs({ payment.TipMoneyInputFrame.GoldBox, payment.TipMoneyInputFrame.SilverBox, payment.TipMoneyInputFrame.CopperBox }) do
      Skins.EditBox(edit)
      Skins.Font(edit.Text)
    end
    Templates.Fonts(payment.TimeRemainingDisplay)
    Templates.Note(payment.NoteEditBox)
    Skins.Dropdown(payment.DurationDropdown)
    Skins.Button(payment.ListOrderButton, true)
    Skins.Button(payment.CancelOrderButton, true)
    Templates.ObserveFlyouts()
    Templates.RefreshForm(form)
    Skins.Hook(form, "Init", Templates.RefreshForm)
    -- Money, native reagent warnings, recipient validation and listing actions stay native.
  end,
  onShow = Templates.RefreshForm,
})

Skins.Register("Blizzard_ProfessionsCustomerOrders", "ProfessionsCustomerOrdersFrame.Form.CurrentListings", {
  shell = Skins.Shell,
  install = function(frame)
    Templates.TableList(frame.OrderList)
  end,
  onShow = function(frame) Templates.TableRows(frame.OrderList) end,
})

Skins.Register("Blizzard_Professions", "ProfessionsFrame.OrdersPage.OrderView.DeclineOrderDialog", {
  shell = Skins.Shell,
  install = function(frame)
    Skins.Font(frame.ConfirmationText)
    Templates.Note(frame.NoteEditBox)
    Skins.Button(frame.ConfirmButton)
    Skins.Button(frame.CancelButton)
  end,
})
