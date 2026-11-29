local _, ns = ...
local Skins = ns.BlizzardSkins
local Theme = ns.Theme

local function ApplyTimerFill(timer, timerType)
  local bar = timer.StatusBar
  bar:SetStatusBarTexture(Theme.GetBarTexture())
  if timerType == "BREATH" then
    bar:SetStatusBarColor(0.22, 0.72, 0.88)
  elseif timerType == "FEIGNDEATH" then
    bar:SetStatusBarColor(0.64, 0.48, 0.87)
  else
    bar:SetStatusBarColor(0.95, 0.69, 0.26)
  end
end

Skins.Register("Blizzard_MirrorTimer", "MirrorTimerContainer", {
  label = "Timer bars",
  category = "Windows",
  manageControls = false,
  installOnLoad = true,
  install = function(container)
    for _, timer in ipairs(container.mirrorTimers) do
      for _, region in ipairs({ timer:GetRegions() }) do
        if region:IsObjectType("Texture") and region:GetAtlas() == "ui-castingbar-background" then
          Skins.Hide(region)
        end
      end
      Skins.Hide(timer.Border)
      Skins.Hide(timer.TextBorder)

      local surface = Skins.Surface(timer)
      surface:ClearAllPoints()
      surface:SetPoint("TOPLEFT", timer.StatusBar, "TOPLEFT", -1, 1)
      surface:SetPoint("BOTTOMRIGHT", timer.TextBorder, "BOTTOMRIGHT", 1, 0)
      Skins.Font(timer.Text, "tiny")

      -- Blizzard assigns a fresh fill atlas each time it sets up a timer.
      Skins.Hook(timer, "Setup", ApplyTimerFill)
      ApplyTimerFill(timer, timer.timer)
    end
  end,
  onTheme = function(container)
    for _, timer in ipairs(container.mirrorTimers) do
      ApplyTimerFill(timer, timer.timer)
    end
  end,
})
