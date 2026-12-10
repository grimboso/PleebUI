local _, ns = ...
local Skins = ns.BlizzardSkins

Skins.Register("Blizzard_PVPUI", "PVPQueueFrame.NewSeasonPopup", {
  repaint = function(popup)
    Skins.StripRegions(popup)
    Skins.Texts(popup)
    Skins.Button(popup.Leave)
  end,
})
