local _, ns = ...

ns.PlayerBuffsDefaults = {
  enabled = true,
  buffs = {
    iconSize = 30,
    textSize = 12,
    fontOutline = "OUTLINE",
    borderSize = 1,
  },
  debuffs = {
    iconSize = 30,
    textSize = 12,
    fontOutline = "OUTLINE",
    borderSize = 1,
  },
}


if not ns.Client.IsForever then
  ns.PlayerBuffsDefaults.buffs.anchor = { moved = false, x = 0, y = 0 }
  ns.PlayerBuffsDefaults.debuffs.anchor = { moved = false, x = 0, y = 0 }
end
