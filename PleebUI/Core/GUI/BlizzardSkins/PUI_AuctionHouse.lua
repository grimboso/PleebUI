local _, ns = ...
local Skins = ns.BlizzardSkins
local Theme = ns.Theme
local Templates = {}
ns.AuctionSkins = Templates
local texts = setmetatable({}, { __mode = "k" })
local headers = setmetatable({}, { __mode = "k" })

local function ApplyNativeFont(text)
  Theme.ApplyFont(text, "body")
end

function Templates.Fonts(frame)
  if frame:IsForbidden() then return end
  for _, region in ipairs({ frame:GetRegions() }) do
    if region:IsObjectType("FontString") and not texts[region] then
      texts[region] = true
      -- Native quality, sold, outbid and disabled colors retain their meaning.
      Theme.ApplyFont(region, "body")
      Skins.Hook(region, "SetFontObject", ApplyNativeFont)
    end
  end
  for _, child in ipairs({ frame:GetChildren() }) do
    if not ns.BlizzardWindowControls.IsControl(child) then Templates.Fonts(child) end
  end
end

local function DiscoverHeaders(list)
  for _, header in ipairs({ list.HeaderContainer:GetChildren() }) do
    if header:IsObjectType("Button") and not headers[header] then
      headers[header] = true
      Skins.Button(header, true)
      -- Arrow is a separate sort indicator, not the button's decorative artwork.
    end
  end
end

function Templates.ListRows(list)
  Skins.ScrollRows(list.ScrollBox, Templates.Fonts, Templates.Fonts)
  DiscoverHeaders(list)
end

function Templates.List(list)
  Skins.Chrome(list)
  Skins.Surface(list.ScrollBox, true, true)
  Skins.ScrollBar(list.ScrollBar)
  list.ScrollBar:ClearAllPoints()
  list.ScrollBar:SetPoint("TOPLEFT", list.ScrollBox, "TOPRIGHT", 6, 0)
  list.ScrollBar:SetPoint("BOTTOMLEFT", list.ScrollBox, "BOTTOMRIGHT", 6, 4)
  Templates.Fonts(list.RefreshFrame)
  Skins.Font(list.ResultsText)
  Skins.Font(list.LoadingSpinner.SearchingText)
  -- Refresh glyph, striped rows, favorites and selection visibility stay native.
  Skins.Hook(list, "UpdateTableBuilderLayout", Templates.ListRows)
  Skins.Hook(list, "RefreshScrollFrame", Templates.ListRows)
  Templates.ListRows(list)
end

function Templates.ItemDisplay(display)
  Skins.Chrome(display)
  for _, region in ipairs({ display:GetRegions() }) do
    if region:IsObjectType("Texture") then
      local atlas = region:GetAtlas()
      if not issecretvalue(atlas) and atlas == "auctionhouse-itemheaderframe" then Skins.Hide(region) end
    end
  end
  Templates.Fonts(display)
  -- ItemButton masks, quality borders, empty-slot and favorite icons are content.
end

function Templates.MoneyInputs(frame)
  for _, edit in ipairs({ frame:GetChildren() }) do
    if edit:IsObjectType("EditBox") then
      Skins.EditBox(edit)
      local name = edit:GetName()
      if name then Skins.Hide(_G[name .. "Middle"]) end
      Templates.Fonts(edit)
    end
  end
end

function Templates.Quantity(frame)
  Skins.EditBox(frame.InputBox)
  Skins.Button(frame.MaxButton, true)
  Templates.Fonts(frame)
end

local preference
local categoryText

local function RefreshPreference()
  preference:SetChecked(ns.Modules.Quality:GetQuickSetupValue("auctionHouseCurrentExpansionOnly"))
end

local function PaintCategory(button)
  Skins.Hide(button.NormalTexture)
  Skins.Surface(button, false, true)
  button.SelectedTexture:SetDrawLayer("BACKGROUND", 1)
  button.SelectedTexture:SetAllPoints(button)
  button.SelectedTexture:SetBlendMode("BLEND")
  Skins.Selection(button.SelectedTexture, 0.18)
  button.HighlightTexture:SetDrawLayer("BACKGROUND", 2)
  button.HighlightTexture:SetAllPoints(button)
  button.HighlightTexture:SetBlendMode("BLEND")
  button.HighlightTexture:SetColorTexture(1, 1, 1, 0.10)
  ns.Theme.ApplyFont(button.Text, "body")
  button.Text:SetHeight(0)
  button.Text:SetDrawLayer("OVERLAY")
end

local function RefreshCategoryLayout(frame)
  ns.Theme.ApplyFont(categoryText, "body")
  frame.CategoriesList.ScrollBox:FullUpdate(ScrollBoxConstants.UpdateImmediately)
  Skins.ScrollRows(frame.CategoriesList.ScrollBox, PaintCategory, PaintCategory)
end

Skins.Register("Blizzard_AuctionHouseUI", "AuctionHouseFrame", {
  shell = Skins.Shell,
  install = function(frame)
    Skins.Chrome(frame.MoneyFrameInset)
    Skins.Chrome(frame.MoneyFrameBorder)
    -- ThinGoldEdgeTemplate's direct textures are only the money surround.
    for _, region in ipairs({ frame.MoneyFrameBorder:GetRegions() }) do
      if region:IsObjectType("Texture") then Skins.Hide(region) end
    end
    Templates.Fonts(frame.MoneyFrameBorder.MoneyFrame)
    local previous
    for _, tab in ipairs({ frame.BuyTab, frame.SellTab, frame.AuctionsTab }) do
      Skins.Tab(tab)
      if previous then
        tab:ClearAllPoints()
        tab:SetPoint("LEFT", previous, "RIGHT", 4, 0)
      end
      previous = tab
    end
    local search = frame.SearchBar
    Skins.EditBox(search.SearchBox)
    Skins.Dropdown(search.FilterButton)
    Skins.Button(search.SearchButton, true)
    -- Favorites star and filter-clear X retain their native action glyphs.
    Skins.Chrome(frame.CategoriesList)
    Skins.Surface(frame.CategoriesList.ScrollBox, true, true)
    Skins.ScrollBar(frame.CategoriesList.ScrollBar)
    local scrollBox = frame.CategoriesList.ScrollBox
    local scrollBar = frame.CategoriesList.ScrollBar
    scrollBar:ClearAllPoints()
    scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 4, 0)
    scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 4, 4)
    local categoryScrollOffset
    -- Selection rebuilds the tree before the click handler forces its top alignment.
    Skins.Hook(frame.CategoriesList, "SetSelectedCategory", function()
      categoryScrollOffset = scrollBox:GetDerivedScrollOffset()
    end)
    Skins.Hook(frame.CategoriesList, "OnFilterClicked", function()
      scrollBox:ScrollToOffset(categoryScrollOffset, ScrollBoxConstants.NoScrollInterpolation)
    end)
    categoryText = frame.CategoriesList:CreateFontString(nil, "OVERLAY")
    categoryText:SetHeight(0)
    categoryText:Hide()
    local view = scrollBox:GetView()
    view:SetPadding(3, 3, 3, 3, 4)
    view:SetElementExtentCalculator(function(_, elementData)
      local inset = elementData.type == "category" and 8 or elementData.type == "subCategory" and 18 or 26
      categoryText:SetWidth(scrollBox:GetWidth() - 6 - inset - 4)
      categoryText:SetText(elementData.name)
      return math.max(21, math.ceil(categoryText:GetStringHeight()) + 8)
    end)
    Skins.Hook(_G, "AuctionHouseFilterButton_SetUp", PaintCategory)
    RefreshCategoryLayout(frame)
    if not ns.Client.IsForever then
      preference = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
      preference:SetSize(20, 20)
      preference:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 184, 5)
      preference.Text:SetText("Always use current expansion")
      Skins.CheckBox(preference)
      preference:SetScript("OnClick", function(button)
        ns.Modules.Quality:SetQuickSetupValue("auctionHouseCurrentExpansionOnly", button:GetChecked())
      end)
      preference:SetScript("OnEnter", function(button)
        GameTooltip:SetOwner(button, "ANCHOR_TOP")
        GameTooltip:SetText("Always use current expansion")
        GameTooltip:AddLine("Apply the current-expansion filter when opening the Auction House. This is the same setting as Convenience > Items and loot.", 1, 1, 1, true)
        GameTooltip:Show()
      end)
      preference:SetScript("OnLeave", GameTooltip_Hide)
      Skins.Hook(ns.Modules.Quality, "RefreshAuctionHousePreference", RefreshPreference)
    end
  end,
  onShow = function(frame)
    if not ns.Client.IsForever then RefreshPreference() end
    Skins.ScrollRows(frame.CategoriesList.ScrollBox, PaintCategory, PaintCategory)
  end,
  onTheme = RefreshCategoryLayout,
})

Skins.Register("Blizzard_AuctionHouseUI", "AuctionHouseFrame.BrowseResultsFrame", {
  install = function(frame) Templates.List(frame.ItemList) end,
  onShow = function(frame) Templates.ListRows(frame.ItemList) end,
})

Skins.Register("Blizzard_AuctionHouseUI", "AuctionHouseFrame.ItemBuyFrame", {
  install = function(frame)
    Skins.Button(frame.BackButton, true)
    Templates.ItemDisplay(frame.ItemDisplay)
    Skins.Button(frame.BuyoutFrame.BuyoutButton, true)
    Skins.Button(frame.BidFrame.BidButton, true)
    Templates.MoneyInputs(frame.BidFrame.BidAmount)
    Templates.List(frame.ItemList)
  end,
  onShow = function(frame) Templates.ListRows(frame.ItemList) end,
})

Skins.Register("Blizzard_AuctionHouseUI", "AuctionHouseFrame.CommoditiesBuyFrame", {
  install = function(frame)
    Skins.Button(frame.BackButton, true)
    local display = frame.BuyDisplay
    Skins.Chrome(display)
    Templates.ItemDisplay(display.ItemDisplay)
    Templates.Quantity(display.QuantityInput)
    Skins.Button(display.BuyButton, true)
    Templates.Fonts(display.UnitPrice)
    Templates.Fonts(display.TotalPrice)
    Templates.List(frame.ItemList)
  end,
  onShow = function(frame) Templates.ListRows(frame.ItemList) end,
})

Skins.Register("Blizzard_AuctionHouseUI", "AuctionHouseFrame.ItemSellFrame", {
  install = function(frame)
    Skins.Chrome(frame)
    Skins.Hide(frame.CreateAuctionTabLeft)
    Skins.Hide(frame.CreateAuctionTabMiddle)
    Skins.Hide(frame.CreateAuctionTabRight)
    Templates.ItemDisplay(frame.ItemDisplay)
    Templates.Quantity(frame.QuantityInput)
    Templates.MoneyInputs(frame.PriceInput.MoneyInputFrame)
    Templates.MoneyInputs(frame.SecondaryPriceInput.MoneyInputFrame)
    Skins.Dropdown(frame.Duration.Dropdown)
    Skins.CheckBox(frame.BuyoutModeCheckButton)
    Skins.Button(frame.PostButton, true)
    Templates.Fonts(frame)
  end,
})

Skins.Register("Blizzard_AuctionHouseUI", "AuctionHouseFrame.ItemSellList", {
  install = Templates.List,
  onShow = Templates.ListRows,
})

Skins.Register("Blizzard_AuctionHouseUI", "AuctionHouseFrame.CommoditiesSellFrame", {
  install = function(frame)
    Skins.Chrome(frame)
    Skins.Hide(frame.CreateAuctionTabLeft)
    Skins.Hide(frame.CreateAuctionTabMiddle)
    Skins.Hide(frame.CreateAuctionTabRight)
    Templates.ItemDisplay(frame.ItemDisplay)
    Templates.Quantity(frame.QuantityInput)
    Templates.MoneyInputs(frame.PriceInput.MoneyInputFrame)
    Skins.Dropdown(frame.Duration.Dropdown)
    Skins.Button(frame.PostButton, true)
    Templates.Fonts(frame)
  end,
})

Skins.Register("Blizzard_AuctionHouseUI", "AuctionHouseFrame.CommoditiesSellList", {
  install = Templates.List,
  onShow = Templates.ListRows,
})

local function RefreshLists(frame)
  for _, list in ipairs({ frame.AllAuctionsList, frame.BidsList, frame.ItemList, frame.CommoditiesList }) do Templates.ListRows(list) end
  Skins.ScrollRows(frame.SummaryList.ScrollBox, Templates.Fonts, Templates.Fonts)
end

Skins.Register("Blizzard_AuctionHouseUI", "AuctionHouseFrame.AuctionsFrame", {
  install = function(frame)
    Skins.Tab(frame.AuctionsTab)
    Skins.Tab(frame.BidsTab)
    frame.BidsTab:ClearAllPoints()
    frame.BidsTab:SetPoint("LEFT", frame.AuctionsTab, "RIGHT", 4, 0)
    Templates.ItemDisplay(frame.ItemDisplay)
    Skins.Button(frame.CancelAuctionButton, true)
    Skins.Button(frame.BuyoutFrame.BuyoutButton, true)
    Skins.Button(frame.BidFrame.BidButton, true)
    Templates.MoneyInputs(frame.BidFrame.BidAmount)
    Skins.Chrome(frame.SummaryList)
    Skins.Surface(frame.SummaryList.ScrollBox, true, true)
    Skins.ScrollBar(frame.SummaryList.ScrollBar)
    for _, list in ipairs({ frame.AllAuctionsList, frame.BidsList, frame.ItemList, frame.CommoditiesList }) do Templates.List(list) end
  end,
  onShow = RefreshLists,
})

Skins.Register("Blizzard_AuctionHouseUI", "AuctionHouseFrame.BuyDialog", {
  shell = Skins.Panel,
  install = function(frame)
    for _, button in ipairs({ frame.BuyNowButton, frame.CancelButton, frame.OkayButton }) do Skins.Button(button, true) end
    Templates.Fonts(frame)
    -- Notification, expiry text, spinner and transaction-blocking overlays remain native.
  end,
})

Skins.Register("Blizzard_AuctionHouseUI", "AuctionHouseFrame.WoWTokenResults", {
  install = function(frame)
    Skins.Chrome(frame)
    Templates.ItemDisplay(frame.TokenDisplay)
    Skins.Button(frame.Buyout, true)
    Skins.ScrollBar(frame.DummyScrollBar)
    Templates.Fonts(frame)
  end,
})

Skins.Register("Blizzard_AuctionHouseUI", "AuctionHouseFrame.WoWTokenSellFrame", {
  install = function(frame)
    Skins.Chrome(frame)
    Skins.Hide(frame.CreateAuctionTabLeft)
    Skins.Hide(frame.CreateAuctionTabMiddle)
    Skins.Hide(frame.CreateAuctionTabRight)
    Templates.ItemDisplay(frame.ItemDisplay)
    Skins.Button(frame.PostButton, true)
    Skins.Chrome(frame.DummyItemList)
    Skins.ScrollBar(frame.DummyItemList.DummyScrollBar)
    Templates.Fonts(frame)
  end,
})

Skins.Register("Blizzard_AuctionHouseUI", "AuctionHouseFrame.WoWTokenResults.GameTimeTutorial", {
  shell = Skins.Shell,
  install = function(frame)
    -- The illustrated instructions require their original background and contrast.
    for _, display in ipairs({ frame.LeftDisplay, frame.RightDisplay }) do
      for _, region in ipairs({ display:GetRegions() }) do
        if region:IsObjectType("FontString") then ns.Theme.ApplyFont(region, "body") end
      end
    end
    Skins.Button(frame.RightDisplay.StoreButton, true)
  end,
})

Skins.Register("Blizzard_AuctionHouseUI", "AuctionHouseMultisellProgressFrame", {
  installOnLoad = true,
  install = function(frame)
    for _, key in ipairs({ "Fill", "Left", "Middle", "Right" }) do Skins.Hide(frame[key]) end
    Skins.Surface(frame)
    Skins.Bar(frame.ProgressBar)
    Skins.Hide(frame.ProgressBar.TextBorder)
    Skins.Font(frame.ProgressBar.Text)
    ns.BlizzardHUD.RegisterProgressMover(frame)
    -- Native progress values, item icon and cancel glyph remain unchanged.
  end,
})
