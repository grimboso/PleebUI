local _, ns = ...
local Skins = ns.BlizzardSkins
local isForever = ns.Client.IsForever

local function RefreshTalentControlSurface(control, bg, border)
  local surface = Skins.Surface(control, true)
  local level = control:GetFrameLevel()
  if not issecretvalue(level) then
    surface:SetFrameLevel(level)
  end
  ns.Theme.SetTextureBackdrop(surface, {
    bg = bg,
    border = border,
  }, ns.Theme.GetEdgeSize())
end

local function RefreshTalentColors(frame)
  local colors = ns.Theme.GetColors()
  if not isForever then
    local background = colors.background
    frame.BottomBar:SetColorTexture(background[1], background[2], background[3], background[4])
    -- The native scroll box sits above the talent tree on HIGH strata.
    ns.Theme.SetTextureBackdrop(frame.PvPTalentList.ScrollBox, {
      bg = { background[1], background[2], background[3], 1 },
      border = colors.border,
    }, ns.Theme.GetEdgeSize())
  end

  RefreshTalentControlSurface(frame.LoadSystem.Dropdown, colors.control, colors.controlBorder)
  RefreshTalentControlSurface(frame.SearchBox, colors.control, colors.controlBorder)
  RefreshTalentControlSurface(frame.SearchPreviewContainer, {
    colors.control[1] * 0.7, colors.control[2] * 0.7, colors.control[3] * 0.7, 1,
  }, colors.controlBorder)
end

local function SkinPvPTalentRow(row)
  -- Keep native selection rings, availability colors and desaturation.
  ns.Theme.ApplyFont(row.Name, "body")
  ns.Theme.ApplyFont(row.New, "body")
  local highlight = row:GetHighlightTexture()
  highlight:SetColorTexture(1, 1, 1, 0.06)
  highlight:SetAllPoints(row)
end

local function SkinTalentSearchResult(row)
  Skins.UseTextureBackdrop(row)
  Skins.Button(row, true)
  Skins.Hide(row.IconFrame)
  Skins.Icon(row.Icon)
  Skins.Font(row.Name)
  Skins.Selection(row.HighlightTexture, 0.18)
end

local skinnedSuggestedSearchButtons = setmetatable({}, { __mode = "k" })

local function SkinSuggestedTalentResults(preview)
  for button in preview.suggestedResultButtonsPool:EnumerateActive() do
    if not skinnedSuggestedSearchButtons[button] then
      skinnedSuggestedSearchButtons[button] = true
      Skins.UseTextureBackdrop(button)
      Skins.Button(button, true)
      Skins.Font(button.Text)
      Skins.Selection(button.HighlightTexture, 0.18)
    end
  end
end



local function PaintLoadoutMenu(dropdown, menu)
  if menu:IsForbidden() then return end
  local owner = menu:GetOwnerRegion()
  if issecretvalue(owner) then return end
  if not owner then
    local root = Menu.GetManager():GetOpenMenu()
    if not root then return end
    owner = root:GetOwnerRegion()
  end
  if issecretvalue(owner) or owner ~= dropdown then return end

  local color = ns.Theme.GetColors().control
  for _, region in ipairs({ menu:GetRegions() }) do
    if region:IsObjectType("Texture") then
      local atlas = region:GetAtlas()
      if not issecretvalue(atlas) and atlas == "common-dropdown-bg" then
        region:SetColorTexture(color[1] * 0.7, color[2] * 0.7, color[3] * 0.7, 1)
        region:SetAlpha(1)
        return
      end
    end
  end
end

Skins.Register("Blizzard_PlayerSpells", "PlayerSpellsFrame.TalentsFrame", {
  install = function(frame)
    if not isForever then
      Skins.Hide(frame.BlackBG)
    end
    frame.Background:SetAlpha(0.75)
    -- Native talent frames can supply secret dimensions when their layout changes.
    for _, control in ipairs({
      frame.ApplyButton, frame.InspectCopyButton, frame.LoadSystem.Dropdown, frame.SearchBox,
      frame.ResetButton, frame.UndoButton, frame.SearchPreviewContainer,
    }) do
      Skins.UseTextureBackdrop(control)
    end
    Skins.Button(frame.ApplyButton, true)
    Skins.Button(frame.InspectCopyButton, true)
    Skins.Dropdown(frame.LoadSystem.Dropdown)
    if isForever then
      -- Keep the native menu description in the talent configuration path.
      EventRegistry:RegisterCallback("MenuProxy.OnShow", PaintLoadoutMenu, frame.LoadSystem.Dropdown)
    else
      Skins.DropdownMenu(frame.LoadSystem.Dropdown)
    end
    Skins.EditBox(frame.SearchBox)
    local searchHeight = frame.SearchBox:GetHeight()
    if not issecretvalue(searchHeight) then
      frame.LoadSystem.Dropdown:SetHeight(searchHeight)
    end
    Skins.Button(frame.ResetButton, true)
    Skins.Button(frame.UndoButton, true)
    Skins.Font(frame.ClassCurrencyDisplay.CurrencyLabel, "header")
    if not isForever and frame.SpecCurrencyDisplay then
      Skins.Font(frame.SpecCurrencyDisplay.CurrencyLabel, "header")
    end
    Skins.Font(frame.HeroTalentsContainer.HeroSpecLabel, "header")
    local preview = frame.SearchPreviewContainer
    Skins.Chrome(preview)
    Skins.Hide(preview.BorderAnchor)
    Skins.Hide(preview.BotRightCorner)
    Skins.Surface(preview, true)
    Skins.ScrollRows(preview.ScrollBox, SkinTalentSearchResult, false)
    Skins.Hook(preview, "UpdateResultsDisplay", SkinSuggestedTalentResults)
    SkinSuggestedTalentResults(preview)
    if not isForever then
      local pvpTalentList = frame.PvPTalentList
      for _, key in ipairs({ "Top", "Middle", "Bottom" }) do
        Skins.Hide(pvpTalentList[key])
      end
      Skins.ScrollRows(pvpTalentList.ScrollBox, SkinPvPTalentRow, SkinPvPTalentRow)
    end
    RefreshTalentColors(frame)
  end,
  onTheme = RefreshTalentColors,
})
