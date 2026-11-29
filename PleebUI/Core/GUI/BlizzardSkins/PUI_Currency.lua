local _, ns = ...
local Skins = ns.BlizzardSkins

Skins.Register("Blizzard_TokenUI", "TokenFrame", {
  install = function(frame)
    Skins.Dropdown(frame.filterDropdown)
    Skins.ScrollBar(frame.ScrollBar)
  end,
  manageControls = false,
})
