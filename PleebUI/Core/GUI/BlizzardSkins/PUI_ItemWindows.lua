local _, ns = ...
local Skins = ns.BlizzardSkins

Skins.Register("Blizzard_FrameXML", "StackSplitFrame", {
  shell = Skins.Panel,
  install = function(frame)
    Skins.Hide(frame.SingleItemSplitBackground)
    Skins.Hide(frame.MultiItemSplitBackground)
    Skins.Font(frame.StackSplitText)
    Skins.Font(frame.StackItemCountText)
    Skins.Arrow(frame.LeftButton, "<")
    Skins.Arrow(frame.RightButton, ">")
    Skins.Button(frame.OkayButton, true)
    Skins.Button(frame.CancelButton, true)
    -- ChooseFrameType retains native size, text, keyboard and item-owner behavior.
  end,
})

Skins.Register("Blizzard_ItemUpgradeUI", "ItemUpgradeFrame", {
  shell = Skins.Shell,
  install = function(frame)
    for _, key in ipairs({ "BottomBG", "BottomBGShadow", "TopBG", "IdleGlow", "MicaFleckSheen" }) do
      Skins.Hide(frame[key])
    end
    Skins.Hide(frame.UpgradeCostFrame.BGTex)
    Skins.Hide(frame.PlayerCurrenciesBorder)
    Skins.Hide(frame.UpgradeItemButton.ButtonFrame)
    Skins.Surface(frame.UpgradeItemButton, true)
    Skins.Icon(frame.UpgradeItemButton.icon)
    Skins.Dropdown(frame.ItemInfo.Dropdown)
    Skins.Button(frame.UpgradeButton)
    Skins.Hide(frame.UpgradeButton.Glow)
    -- Comparison tooltips, quality borders, empty-slot cues and upgrade effects stay native.
    for _, text in ipairs({ frame.MissingDescription, frame.FrameErrorText,
      frame.LeftPreviewBigText, frame.RightPreviewBigText, frame.ItemInfo.MissingItemText,
      frame.ItemInfo.ItemName, frame.ItemInfo.UpgradeProgress, frame.ItemInfo.UpgradeTo }) do
      ns.Theme.ApplyFont(text, "body")
    end
  end,
})

local function RepaintInteraction(frame)
  Skins.Hide(frame.Background)
  Skins.Hide(frame.ItemConversionFrame.ItemConversionInputSlot.ButtonFrame)
  Skins.Hide(frame.ItemConversionFrame.ItemConversionOutputSlot.ButtonFrame)
end

Skins.Register("Blizzard_ItemInteractionUI", "ItemInteractionFrame", {
  shell = Skins.Shell,
  install = function(frame)
    local footer = frame.ButtonFrame
    Skins.Hide(footer.ButtonBorder)
    Skins.Hide(footer.ButtonBottomBorder)
    Skins.Hide(footer.BlackBorder)
    Skins.Hide(footer.MoneyFrameEdge)
    Skins.Button(footer.ActionButton)
    Skins.Surface(frame.ItemSlot, true)
    Skins.Icon(frame.ItemSlot.Icon)
    for _, slot in ipairs({ frame.ItemConversionFrame.ItemConversionInputSlot,
      frame.ItemConversionFrame.ItemConversionOutputSlot }) do
      Skins.Surface(slot, true)
      Skins.Icon(slot.icon)
    end
    -- Native description and charge colors communicate missing items and insufficient costs.
    ns.Theme.ApplyFont(frame.Description, "body")
    ns.Theme.ApplyFont(frame.CurrencyCost.Costs, "body")
    ns.Theme.ApplyFont(frame.CurrencyCost.Currency.Count, "body")
    ns.Theme.ApplyFont(footer.Currency.Count, "body")
    Skins.Hook(frame, "LoadInteractionFrameData", RepaintInteraction)
    RepaintInteraction(frame)
  end,
  onShow = RepaintInteraction,
})

Skins.Register("Blizzard_ItemSocketingUI", "ItemSocketingFrame", {
  shell = Skins.Shell,
  install = function(frame)
    -- All direct root textures in ItemSocketingFrame.xml are parchment, gold edges and nubs.
    for _, region in ipairs({ frame:GetRegions() }) do
      if region:IsObjectType("Texture") then
        Skins.Hide(region)
      elseif region:IsObjectType("FontString") then
        Skins.Font(region, "title")
      end
    end
    Skins.ScrollBar(frame.ScrollFrame.ScrollBar)
    Skins.Button(frame.SocketingContainer.ApplySocketsButton)
    for _, socket in ipairs(frame.SocketingContainer.SocketFrames) do
      Skins.Hide(socket.LeftFiligree)
      Skins.Hide(socket.RightFiligree)
      Skins.Icon(socket.Icon)
      ns.Theme.ApplyFont(socket.BracketFrame.ColorText, "body")
    end
    -- Gem-type backgrounds, open/closed brackets, match shine and the item tooltip remain native.
  end,
})
