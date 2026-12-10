local _, ns = ...
local Skins = ns.BlizzardSkins

Skins.Register("Blizzard_WeeklyRewards", "WeeklyRewardExpirationWarningDialog", {
  shell = Skins.Panel,
  install = function(frame)
    ns.Theme.ApplyFont(frame.Description, "body")
  end,
})
