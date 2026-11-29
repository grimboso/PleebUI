local _, ns = ...
local Skins = ns.BlizzardSkins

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
