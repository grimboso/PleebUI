local _, ns = ...
local Theme = ns.Theme
local chrome

local function PaintBorder()
  Theme.SetTextureBackdrop(chrome, { bg = { 0, 0, 0, 0 }, border = Theme.GetColors().border }, Theme.GetEdgeSize())
end

ns.BlizzardSkins.Register("Blizzard_TokenUI", "CurrencyTransferMenu", {
  installOnLoad = true,
  controlsParent = function(frame)
    -- Keep transaction widgets and their callbacks native.
    chrome = CreateFrame("Frame", nil, UIParent)
    chrome:Hide()
    chrome:SetPoint("TOPLEFT", frame, "TOPLEFT", -2, 2)
    chrome:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 2, -2)
    local strata, level = frame:GetFrameStrata(), frame:GetFrameLevel()
    if not issecretvalue(strata) then chrome:SetFrameStrata(strata) end
    if not issecretvalue(level) then chrome:SetFrameLevel(level) end
    PaintBorder()
    return chrome
  end,
  onTheme = PaintBorder,
})
