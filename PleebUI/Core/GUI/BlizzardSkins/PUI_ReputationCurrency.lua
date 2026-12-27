local _, ns = ...
local Skins = ns.BlizzardSkins
local Theme = ns.Theme

local bars = setmetatable({}, { __mode = "k" })

local function PaintBar(bar)
  local color = Theme.GetColors().accent
  bar:SetStatusBarColor(color[1] * 0.7, color[2] * 0.7, color[3] * 0.7, color[4])
end

local function RefreshBarTheme()
  for bar in pairs(bars) do
    bar:SetStatusBarTexture(Theme.GetBarTexture())
    PaintBar(bar)
  end
end

local function RefreshHeader(row)
  local collapsed = row:IsCollapsed()
  if issecretvalue(collapsed) then return end
  if ns.Client.IsForever then
    Theme.ApplyExpandCollapseTexture(row.StateIcon, not collapsed)
    return
  end
  Theme.ApplyExpandCollapseTexture(row.Right, not collapsed)
  Theme.ApplyExpandCollapseTexture(row.HighlightRight, not collapsed)
end

local function RefreshToggle(toggle)
  local collapsed = toggle:GetHeader():IsCollapsed()
  if not issecretvalue(collapsed) then Theme.ApplyExpandCollapseButton(toggle, not collapsed) end
end

local function InstallReputationRow(row)
  local surface = Skins.Surface(row, true)
  -- Native selection/at-war artwork sits one level below the row.
  surface:SetFrameLevel(math.max(0, row:GetFrameLevel() - 2))
  if row.Right then
    for _, key in ipairs({ "Left", "Middle", "HighlightLeft", "HighlightMiddle" }) do Skins.Hide(row[key]) end
    Skins.Font(row.Name, "nav")
    Skins.Hook(row, "Initialize", RefreshHeader)
    RefreshHeader(row)
    return
  end

  Skins.Font(row.Content.Name)
  local bar = row.Content.ReputationBar
  Skins.Hide(bar.LeftTexture)
  Skins.Hide(bar.RightTexture)
  bar.Background:SetColorTexture(0, 0, 0, 0.6)
  Skins.Bar(bar)
  Skins.Font(bar.BarText, "tiny")
  bars[bar] = true
  Skins.Hook(bar, "UpdateBarColor", PaintBar)
  PaintBar(bar)
  if row.ToggleCollapseButton then
    Skins.Hook(row.ToggleCollapseButton, "RefreshIcon", RefreshToggle)
    RefreshToggle(row.ToggleCollapseButton)
  end
  -- Account-wide, bonus, paragon reward and at-war indicators remain native.
end

local function RefreshRow(row)
  if row.Right then
    RefreshHeader(row)
  elseif row.ToggleCollapseButton then
    RefreshToggle(row.ToggleCollapseButton)
  end
end

local function InstallForeverRow(row)
  if row.Content then
    Skins.Font(row.Content.Name)
    Skins.ColoredProgressBar(row.Content.ReputationBar)
    if row.ToggleCollapseButton then
      Skins.Hook(row.ToggleCollapseButton, "RefreshIcon", RefreshToggle)
      RefreshToggle(row.ToggleCollapseButton)
    end
  else
    for _, region in ipairs({ row:GetRegions() }) do
      if region:IsObjectType("Texture") and region:GetAtlas() == "common-button-list-collapseExpand" then
        Skins.Hide(region)
      end
    end
    Skins.Surface(row, true)
    Skins.Font(row.Name, "nav")
    Skins.Hook(row, "Initialize", RefreshHeader)
    RefreshHeader(row)
  end
end

local function RefreshRows(frame)
  if ns.Client.IsForever then
    Skins.ScrollRows(frame.ScrollBox, InstallForeverRow, false)
    return
  end
  Skins.ScrollRows(frame.ScrollBox, InstallReputationRow, RefreshRow)
  RefreshBarTheme()
end

Skins.Register("Blizzard_UIPanels_Game", "ReputationFrame", {
  install = function(frame)
    Skins.Dropdown(frame.filterDropdown)
    Skins.ScrollBar(frame.ScrollBar)
  end,
  onShow = RefreshRows,
  onTheme = RefreshBarTheme,
  manageControls = false,
})

if ns.Client.IsForever then
  Skins.Register("Blizzard_UIPanels_Game", "ReputationFrame.ReputationDetailFrame", {
    install = function(frame)
      Skins.ColoredProgressBar(frame.StandingBar)
    end,
    manageControls = false,
  })
end

if ns.Client.IsForever then return end
local Skins = ns.BlizzardSkins

Skins.Register("Blizzard_UIPanels_Game", "ReputationFrame.ReputationDetailFrame", {
  shell = Skins.StripRegions,
  install = function(frame)
    ns.Theme.WidgetSkins.CloseButton(frame.CloseButton)
    Skins.Font(frame.Title, "header")
    for _, check in ipairs({ frame.AtWarCheckbox, frame.MakeInactiveCheckbox, frame.WatchFactionCheckbox }) do
      Skins.CheckBox(check)
      ns.Theme.ApplyFont(check.Label, "body")
    end
    Skins.Button(frame.ViewRenownButton)
    Skins.ScrollBar(frame.ScrollingDescriptionScrollBar)
  end,
  manageControls = false,
})

Skins.Register("Blizzard_TokenUI", "TokenFrame", {
  install = function(frame)
    Skins.Dropdown(frame.filterDropdown)
    Skins.ScrollBar(frame.ScrollBar)
  end,
  manageControls = false,
})

Skins.Register("Blizzard_TokenUI", "TokenFramePopup", {
  shell = Skins.Shell,
  install = function(frame)
    Skins.Font(frame.Title, "header")
    Skins.CheckBox(frame.InactiveCheckbox)
    Skins.CheckBox(frame.BackpackCheckbox)
  end,
})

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

local function InstallTransferRow(row)
  Skins.Icon(row.CurrencyIcon)
  for _, text in ipairs({ row.SourceName, row.DestinationName, row.CurrencyQuantity }) do
    ns.Theme.ApplyFont(text, "body")
  end
end

Skins.Register("Blizzard_TokenUI", "CurrencyTransferLog", {
  shell = Skins.Shell,
  install = function(frame)
    Skins.Font(frame.EmptyLogMessage)
    Skins.ScrollBar(frame.ScrollBar)
  end,
  onShow = function(frame) Skins.ScrollRows(frame.ScrollBox, InstallTransferRow, false) end,
})
