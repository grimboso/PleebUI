local _, ns = ...
local Skins = ns.BlizzardSkins

Skins.Register("Blizzard_TokenUI", "TokenFramePopup", {
  shell = Skins.Shell,
  install = function(frame)
    Skins.Font(frame.Title, "header")
    Skins.CheckBox(frame.InactiveCheckbox)
    Skins.CheckBox(frame.BackpackCheckbox)
  end,
})
