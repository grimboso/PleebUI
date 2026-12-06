local _, ns = ...
local Skins = ns.BlizzardSkins

Skins.Register("Blizzard_BuffFrame", "ExternalDefensivesFrame", {
  label = "External defensives",
  category = "Windows",
  manageControls = false,
  installOnLoad = true,
  install = function(frame)
    for _, button in ipairs(frame.auraFrames) do
      local icon = button.Icon
      -- Aura dimensions can become secret in combat; avoid BackdropTemplate sizing.
      Skins.UseTextureBackdrop(button)
      local surface = Skins.Surface(button)
      surface:ClearAllPoints()
      surface:SetPoint("TOPLEFT", icon, "TOPLEFT", -1, 1)
      surface:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 1, -1)
      Skins.Icon(icon)
      Skins.Font(button.Count, "tiny")
    end
  end,
})
