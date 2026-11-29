local _, ns = ...
local Controls = {}
ns.BlizzardWindowControls = Controls

local windows = setmetatable({}, { __mode = "k" })
local controlFrames = setmetatable({}, { __mode = "k" })
local pendingControls = setmetatable({}, { __mode = "k" })
local bagWindows = setmetatable({}, { __mode = "k" })
local embedded = {
  -- Loot's Edit Mode and loot-under-mouse paths own its anchors and scale.
  LootFrame = true,
  -- Hover/item anchoring, alert stacking and native history resizing retain ownership.
  QueueStatusFrame = true,
  StackSplitFrame = true,
  GroupLootFrame1 = true,
  GroupLootFrame2 = true,
  GroupLootFrame3 = true,
  GroupLootFrame4 = true,
  -- These previews and warnings follow a native owner rather than an independent window.
  SideDressUpFrame = true,
  ChallengesFrame = true,
  PVPQueueFrame = true,
  QuestMapFrame = true,
  ["PlayerSpellsFrame.TalentsFrame"] = true,
  ["ProfessionsFrame.SpecPage"] = true,
  ["ProfessionsFrame.OrdersPage"] = true,
  ["ProfessionsCustomerOrdersFrame.Form"] = true,
  ["AuctionHouseFrame.BrowseResultsFrame"] = true,
  ["AuctionHouseFrame.ItemBuyFrame"] = true,
  ["AuctionHouseFrame.CommoditiesBuyFrame"] = true,
  ["AuctionHouseFrame.ItemSellFrame"] = true,
  ["AuctionHouseFrame.ItemSellList"] = true,
  ["AuctionHouseFrame.CommoditiesSellFrame"] = true,
  ["AuctionHouseFrame.CommoditiesSellList"] = true,
  ["AuctionHouseFrame.AuctionsFrame"] = true,
  ["AuctionHouseFrame.WoWTokenResults"] = true,
  ["AuctionHouseFrame.WoWTokenSellFrame"] = true,
  -- The native bottom-managed progress display is a HUD surface.
  AuctionHouseMultisellProgressFrame = true,
  ["CommunitiesFrame.GuildFinderFrame"] = true,
  ["CommunitiesFrame.CommunityFinderFrame"] = true,
}
local enabled = true
local exteriorGrips = {
  AddonList = true,
  ItemInteractionFrame = true,
  ItemSocketingFrame = true,
  DressUpFrame = true,
  TransmogFrame = true,
  ["AuctionHouseFrame.BuyDialog"] = true,
  ["ProfessionsFrame.CraftingPage.SchematicForm.QualityDialog"] = true,
  ["ProfessionsFrame.OrdersPage.OrderView.OrderDetails.SchematicForm.QualityDialog"] = true,
  ["InspectRecipeFrame.SchematicForm.QualityDialog"] = true,
  ["ProfessionsCustomerOrdersFrame.Form.QualityDialog"] = true,
  ["ProfessionsFrame.CraftingPage.CraftingOutputLog"] = true,
  ["ProfessionsFrame.OrdersPage.OrderView.CraftingOutputLog"] = true,
  ["ProfessionsFrame.CraftingPage.MinimizedSearchResults"] = true,
  ["ProfessionsFrame.CraftingPage.GuildFrame"] = true,
}
local active
local driver = CreateFrame("Frame")
local positioner = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
local pendingLayout = {}

function Controls.SetScale(frame, scale, secure)
  if InCombatLockdown() or frame:IsForbidden() then return end
  local current, protected = frame:GetScale(), frame:IsProtected()
  if issecretvalue(current) or issecretvalue(protected) then return end
  if current == scale then return true end
  if secure or protected then
    positioner:SetFrameRef("window", frame)
    positioner:SetAttribute("scale", scale)
    positioner:Execute([[
      local target = self:GetFrameRef("window")
      target:SetScale(self:GetAttribute("scale"))
    ]])
  else
    frame:SetScale(scale)
  end
  return true
end

local function StopInteraction()
  if active then
    active.control:SetScript("OnUpdate", nil)
    active = nil
  end
  driver:UnregisterEvent("PLAYER_REGEN_DISABLED")
end

function Controls.SetAnchor(frame, point, relativeTo, relativePoint, x, y, secure, append)
  if InCombatLockdown() or frame:IsForbidden() then return end
  local restricted, protected = frame:IsAnchoringRestricted(), frame:IsProtected()
  if issecretvalue(restricted) or restricted or issecretvalue(protected) then return end
  if secure or protected then
    positioner:SetFrameRef("window", frame)
    if relativeTo and relativeTo:IsForbidden() then return end
    if relativeTo then positioner:SetFrameRef("relative", relativeTo) end
    positioner:SetAttribute("point", point)
    positioner:SetAttribute("append", append)
    positioner:SetAttribute("relativePoint", relativePoint)
    positioner:SetAttribute("x", x)
    positioner:SetAttribute("y", y)
    -- Use the frame methods directly, outside the Edit Mode snapping callbacks.
    positioner:Execute([[
      local target = self:GetFrameRef("window")
      local relative = self:GetFrameRef("relative")
      local point = self:GetAttribute("point")
      if not target or (point and not relative) then return end
      if not self:GetAttribute("append") then target:ClearAllPoints() end
      if point then
        target:SetPoint(point, relative, self:GetAttribute("relativePoint"), self:GetAttribute("x"), self:GetAttribute("y"))
      end
    ]])
  else
    if not append then frame:ClearAllPoints() end
    if point then frame:SetPoint(point, relativeTo, relativePoint, x, y) end
  end
  return true
end

local function SetTopLeft(frame, left, top, secure)
  local scale = frame:GetEffectiveScale()
  if issecretvalue(scale) or scale <= 0 then return end
  Controls.SetAnchor(frame, "TOPLEFT", UIParent, "BOTTOMLEFT", left / scale, top / scale, secure)
end

local function CanMoveWindow(frame, state)
  if (state.isBag or ns.Client.IsForever) and InputUtil.IsGamepadUIEnabled() then return false end
  if state.isWorldMap then
    local maximized = frame:IsMaximized()
    if issecretvalue(maximized) then return end
    return not maximized
  end
  if not state.isBag then return true end
  local parent = frame:GetParent()
  if issecretvalue(parent) then return end
  return parent == UIParent or parent == ContainerFrameContainer
end

local function ApplyWindow(frame)
  local state = windows[frame]
  if state.applying or frame:IsForbidden() or (not enabled and not state.windowedScaleApplied) then return end
  if InCombatLockdown() then
    driver:RegisterEvent("PLAYER_REGEN_ENABLED")
    return
  end

  local canMove = CanMoveWindow(frame, state)
  if canMove == nil then return end
  state.drag:SetShown(enabled and canMove)
  state.grip:SetShown(enabled and canMove)
  state.applying = true
  if enabled and canMove and state.left then
    local restricted = frame:IsAnchoringRestricted()
    if not issecretvalue(restricted) and not restricted then
      if state.scale and Controls.SetScale(frame, state.scale, state.secureLayout) and state.isWorldMap then
        state.windowedScaleApplied = true
      end
      SetTopLeft(frame, state.left, state.top, state.secureLayout)
    end
  elseif not canMove and state.windowedScaleApplied and Controls.SetScale(frame, state.baseScale, true) then
    state.windowedScaleApplied = nil
  end
  state.applying = false
end

local function QueueWindowLayout(frame, refreshControls)
  local state = windows[frame]
  if state.applying or pendingLayout[frame] or (not state.left and refreshControls ~= true) then return end
  pendingLayout[frame] = true
  C_Timer.After(0, function()
    pendingLayout[frame] = nil
    local shown = frame:IsShown()
    if issecretvalue(shown) then return end
    if state.detachedControls then state.detachedControls:SetShown(shown) end
    if shown then ApplyWindow(frame) end
  end)
end

local function UpdateInteraction()
  if InCombatLockdown() then
    StopInteraction()
    return
  end
  local interaction = active
  local frame = interaction.frame
  local state = windows[frame]
  if not CanMoveWindow(frame, state) then
    StopInteraction()
    return
  end
  local x, y = GetCursorPosition()
  if issecretvalue(x) or issecretvalue(y) then return end
  local dx, dy = x - interaction.x, y - interaction.y
  if interaction.resize then
    local width, height = interaction.width, interaction.height
    local ratio = 1 + (dx * width - dy * height) / (width * width + height * height)
    state.scale = math.max(state.baseScale * 0.75, math.min(state.baseScale * 1.5, interaction.scale * ratio))
    state.left, state.top = interaction.left, interaction.top
  else
    state.left, state.top = interaction.left + dx, interaction.top + dy
  end
  ApplyWindow(frame)
  -- Clamping may adjust the requested anchor at a screen edge.
  local left, bottom, _, height = frame:GetScaledRect()
  if issecretvalue(left) or issecretvalue(bottom) or issecretvalue(height) then return end
  if left and bottom and height then
    state.left, state.top = left, bottom + height
  end
end

local function BeginInteraction(frame, control, resize)
  if not enabled or InCombatLockdown() or frame:IsForbidden() then return end
  local restricted = frame:IsAnchoringRestricted()
  if issecretvalue(restricted) or restricted then return end
  local state = windows[frame]
  if not CanMoveWindow(frame, state) then return end
  StopInteraction()
  local left, bottom, width, height = frame:GetScaledRect()
  if issecretvalue(left) or issecretvalue(bottom) or issecretvalue(width) or issecretvalue(height) then return end
  if not left or not bottom or not width or not height or width <= 0 or height <= 0 then return end
  local scale, visualWidth, visualHeight, effectiveScale
  if resize then
    scale = frame:GetScale()
    if issecretvalue(scale) then return end
    visualWidth, visualHeight = state.visualRoot:GetSize()
    effectiveScale = state.visualRoot:GetEffectiveScale()
    if issecretvalue(visualWidth) or issecretvalue(visualHeight) or issecretvalue(effectiveScale) then return end
    if visualWidth <= 0 or visualHeight <= 0 or effectiveScale <= 0 then return end
    state.baseScale = state.baseScale or scale
  end
  local x, y = GetCursorPosition()
  if issecretvalue(x) or issecretvalue(y) then return end
  active = {
    frame = frame, control = control, resize = resize,
    left = left, top = bottom + height, scale = scale,
    width = resize and visualWidth * effectiveScale, height = resize and visualHeight * effectiveScale,
    x = x, y = y,
  }
  control:SetScript("OnUpdate", UpdateInteraction)
  driver:RegisterEvent("PLAYER_REGEN_DISABLED")
end

function Controls.IsControl(frame)
  return controlFrames[frame] == true
end

function Controls.Install(frame, visualRoot, name, controlsParent)
  if embedded[name] or frame:IsForbidden() then return end
  if InCombatLockdown() then
    pendingControls[frame] = { visualRoot = visualRoot, name = name, controlsParent = controlsParent }
    driver:RegisterEvent("PLAYER_REGEN_ENABLED")
    return
  end
  pendingControls[frame] = nil
  local state = windows[frame]
  if not state then
    local isBag = name == "ContainerFrameCombinedBags" or (name and name:match("^ContainerFrame%d+$") ~= nil)
    local isWorldMap = name == "WorldMapFrame"
    local secureLayout = isWorldMap or name == "CurrencyTransferMenu"
    state = {
      secureLayout = secureLayout,
      detachedControls = secureLayout and controlsParent or nil,
      visualRoot = visualRoot or frame,
      isBag = isBag,
      isWorldMap = isWorldMap,
      lines = {},
    }
    windows[frame] = state
    local protected = frame:IsProtected()
    if not secureLayout and not issecretvalue(protected) and not protected and CanMoveWindow(frame, state) then
      frame:SetClampedToScreen(true)
    end

    local drag = CreateFrame("Frame", nil, controlsParent or frame)
    state.drag = drag
    controlFrames[drag] = true
    local inset = name == "StopwatchFrame" and 4 or 60
    local right = name == "StopwatchFrame" and 26 or 80
    drag:SetPoint("TOPLEFT", frame, "TOPLEFT", inset, -4)
    drag:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -right, -4)
    drag:SetHeight(name == "StopwatchFrame" and 12 or 24)
    drag:EnableMouse(true)
    drag:RegisterForDrag("LeftButton")
    drag:SetScript("OnDragStart", function() BeginInteraction(frame, drag, false) end)
    drag:SetScript("OnDragStop", StopInteraction)
    drag:SetScript("OnMouseUp", StopInteraction)

    local grip = CreateFrame("Frame", nil, controlsParent or frame)
    state.grip = grip
    controlFrames[grip] = true
    grip:SetSize(18, 18)
    grip:EnableMouse(true)
    for i = 0, 2 do
      local length, offset = 12 - i * 4, 2 + i * 4
      local horizontal = grip:CreateTexture(nil, "OVERLAY")
      horizontal:SetSize(length, 2)
      horizontal:SetPoint("BOTTOMRIGHT", grip, "BOTTOMRIGHT", -2, offset)
      state.lines[#state.lines + 1] = horizontal
      local vertical = grip:CreateTexture(nil, "OVERLAY")
      vertical:SetSize(2, length)
      vertical:SetPoint("BOTTOMRIGHT", grip, "BOTTOMRIGHT", -offset, 2)
      state.lines[#state.lines + 1] = vertical
    end
    grip:SetScript("OnMouseDown", function(_, button)
      if button == "LeftButton" then BeginInteraction(frame, grip, true) end
    end)
    grip:SetScript("OnMouseUp", StopInteraction)
    if state.detachedControls then
      local function LayoutDetachedControls()
        QueueWindowLayout(frame, true)
      end
      if isWorldMap then
        EventRegistry:RegisterCallback("WorldMapOnShow", LayoutDetachedControls, drag)
        EventRegistry:RegisterCallback("WorldMapOnHide", LayoutDetachedControls, drag)
        EventRegistry:RegisterCallback("WorldMapMaximized", LayoutDetachedControls, drag)
        EventRegistry:RegisterCallback("WorldMapMinimized", LayoutDetachedControls, drag)
      else
        hooksecurefunc(frame, "Show", LayoutDetachedControls)
        hooksecurefunc(frame, "Hide", LayoutDetachedControls)
      end
      LayoutDetachedControls()
    else
      frame:HookScript("OnShow", QueueWindowLayout)
      frame:HookScript("OnHide", function()
        if active and active.frame == frame then StopInteraction() end
      end)
    end
    if controlsParent then
      controlsParent:HookScript("OnHide", function()
        if active and active.frame == frame then StopInteraction() end
      end)
    end
    if isBag then
      if not next(bagWindows) then
        hooksecurefunc("UpdateContainerFrameAnchors", function()
          for bag in pairs(bagWindows) do
            local shown = bag:IsShown()
            if not issecretvalue(shown) and shown then ApplyWindow(bag) end
          end
        end)
      end
      bagWindows[frame] = true
    else
      -- Blizzard reanchors dialogs after OnShow, including windows outside the UIPanel manager.
      hooksecurefunc(frame, "SetPoint", QueueWindowLayout)
      hooksecurefunc(frame, "SetScale", QueueWindowLayout)
    end
  end
  if visualRoot then state.visualRoot = visualRoot end
  local controlRoot = controlsParent or frame
  local strata, level = controlRoot:GetFrameStrata(), controlRoot:GetFrameLevel()
  if not issecretvalue(strata) then
    state.drag:SetFrameStrata(strata)
    state.grip:SetFrameStrata(strata)
  end
  if not issecretvalue(level) then
    state.drag:SetFrameLevel(level + 100)
    state.grip:SetFrameLevel(level + 100)
  end
  state.grip:ClearAllPoints()
  local rightInset = 4
  local bottomInset = 4
  -- These templates put buttons or scrollbars in the bottom-right corner.
  if state.isBag or name == "CommunitiesFrame" or name == "GroupLootHistoryFrame" or name == "StopwatchFrame" then
    bottomInset = -16
    local protected = frame:IsProtected()
    if not issecretvalue(protected) and not protected and CanMoveWindow(frame, state) then
      frame:SetClampRectInsets(0, 0, 0, bottomInset)
    end
  elseif name == "AuctionHouseFrame" then
    rightInset, bottomInset = 0, 0
  elseif exteriorGrips[name] then
    rightInset = -20
  end
  state.grip:SetPoint("BOTTOMRIGHT", state.visualRoot, "BOTTOMRIGHT", -rightInset, bottomInset)
  local accent = ns.Theme.GetColors().accent
  for _, line in ipairs(state.lines) do
    line:SetColorTexture(accent[1], accent[2], accent[3], 0.75)
  end
  state.drag:SetShown(enabled)
  state.grip:SetShown(enabled)
  ApplyWindow(frame)
end

driver:SetScript("OnEvent", function(self, event)
  if event == "PLAYER_REGEN_DISABLED" then
    StopInteraction()
  else
    self:UnregisterEvent("PLAYER_REGEN_ENABLED")
    for frame, request in pairs(pendingControls) do
      Controls.Install(frame, request.visualRoot, request.name, request.controlsParent)
    end
    for frame in pairs(windows) do
      local shown = frame:IsShown()
      if not issecretvalue(shown) and shown then ApplyWindow(frame) end
    end
  end
end)

function Controls.RefreshTheme()
  local accent = ns.Theme.GetColors().accent
  for _, state in pairs(windows) do
    for _, line in ipairs(state.lines) do
      line:SetColorTexture(accent[1], accent[2], accent[3], 0.75)
    end
  end
end

function Controls:GetOptions()
  local options = ns.BlizzardSkinOptions:GetOptions()
  options.args.moveAndResize = {
    type = "toggle", name = "Move and resize windows", order = 1, width = "full",
    desc = "Drag the title area to move a window. Drag its bottom-right corner to change its size. Position and size reset on login or reload.",
    disabled = function() return InCombatLockdown() end,
    get = function() return enabled end,
    set = function(_, value)
      if InCombatLockdown() then return end
      enabled = value
      StopInteraction()
      for frame, state in pairs(windows) do
        state.drag:SetShown(value)
        state.grip:SetShown(value)
        ApplyWindow(frame)
      end
    end,
  }
  ns.BlizzardHUD.AddOptions(options.args)
  return options
end

ns.Addon:RegisterOptionsSection("BlizzardWindows", function() return Controls end, 17, "Blizzard windows", nil, {
  preview = false, navSection = "General",
  navDescription = "Choose window skins and move or resize game windows.",
})
