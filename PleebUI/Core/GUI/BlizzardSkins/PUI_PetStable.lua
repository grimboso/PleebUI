local _, ns = ...
local Skins = ns.BlizzardSkins

if not ns.Client.IsForever then
  local layout = {
    Hide = { "StabledPetList.Backgroud", "StabledPetList.FilterBar.Background",
      "ActivePetList.ActivePetListBG", "ActivePetList.ActivePetListBGBar", "Topper" },
    Panel = { "StabledPetList" },
    Button = { "StableTogglePetButton", "ReleasePetButton" },
    EditBox = { "StabledPetList.FilterBar.SearchBox" },
    Dropdown = { "StabledPetList.FilterBar.FilterDropdown", "PetInfo.Specialization" },
    ScrollBar = { "StabledPetList.ScrollBar" },
    Font = { "PetInfo.NameBox.Name", "PetInfo.Type", "PetInfo.Exotic", "PetInfo.AbilitiesList.ListHeader",
      "StabledPetList.ListName", "StabledPetList.ListCounter.Count", "ActivePetList.ListName" },
  }

  local function SkinStabledPetRow(row)
    if row.Portrait then
      Skins.Hide(row.Background)
      Skins.Selection(row.Selected)
      Skins.Font(row.Name)
      Skins.Font(row.Type, "tiny")
    else
      Skins.Hide(row.LeftPiece)
      Skins.Hide(row.CenterPiece)
      Skins.Hide(row.RightPiece)
      Skins.Surface(row, true)
      Skins.Font(row.Label)
    end
  end

  Skins.Register("Blizzard_StableUI", "StableFrame", {
    label = "Pet stable", category = "Windows",
    install = function(frame)
      Skins.Shell(frame)
      Skins.Apply(frame, layout)
      Skins.ScrollRows(frame.StabledPetList.ScrollBox, SkinStabledPetRow, false)
    end,
  })
  return
end

local layout = {
  Hide = { "BottomBackground", "TopBackground", "PetStableMoneyFrame.Border", "PetStableFrame.insideFrameBottom",
    "PetStableFrame.TopDividerFrame.horzDivider", "PetStableFrame.BottomDividerFrame.horzDivider",
    "PetStableFrame.modelScene.Background" },
  Panel = { "PetStableFrame.modelScene" },
  Button = { "PetStableFrame.purchaseButton" },
  Font = { "PetStableLevelText", "PetStableLoyaltyText", "PetStableSlotText", "PetStableCostLabel", "PetStableFrame.GamepadSlotCostText" },
}

local function PaintStable(frame)
  Skins.Shell(frame)
  Skins.Apply(_G, layout)
  for _, slot in ipairs({ PetStableCurrentPet, PetStableStabledPet1, PetStableStabledPet2 }) do
    Skins.Hide(slot.currentGlow)
    Skins.Hide(slot.unlockedBackground)
    Skins.Hide(slot.currentBackground)
    Skins.Hide(slot.lockedBackground)
    Skins.IconButton(slot, _G[slot:GetName() .. "IconTexture"])
    Skins.Selection(slot:GetCheckedTexture())
    Skins.Font(slot.Text)
  end
end

Skins.Register("Blizzard_StableUI", "PetStableFrame", {
  label = "Pet stable", category = "Windows",
  install = function(frame)
    PaintStable(frame)
    Skins.ColoredProgressBar(frame.expBar)
  end,
  onTheme = PaintStable,
})
