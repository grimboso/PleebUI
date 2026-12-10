local _, ns = ...
local Motion = {}
ns.BlizzardWindowMotion = Motion

local windows = setmetatable({}, { __mode = "k" })
local pages = setmetatable({}, { __mode = "k" })
local modelGrids = setmetatable({}, { __mode = "k" })
local legacyMenus = setmetatable({}, { __mode = "k" })
local fades = {}
local loading = false
local resumeAt = 0
local lastStartTime, startsThisFrame = 0, 0
local START_LIMIT = 8
local windowFadeTimes = { slow = 0.5, normal = 0.375, fast = 0.25 }
local menuFadeTimes = { slow = 0.24, normal = 0.16, fast = 0.104 }
local driver = CreateFrame("Frame")
driver:Hide()

local gameplayFrames = {
  AuctionHouseMultisellProgressFrame = true,
  DelvesToastFrame = true,
  ExternalDefensivesFrame = true,
  LFGDungeonReadyDialog = true,
  LFGDungeonReadyStatus = true,
  LFGInvitePopup = true,
  LFGListInviteDialog = true,
  LFGReadyCheckPopup = true,
  LFDRoleCheckPopup = true,
  LootFrame = true,
  GroupLootHistoryFrame = true,
  MirrorTimerContainer = true,
  ObjectiveTrackerFrame = true,
  PlayerChoiceFrame = true,
  PVPReadyDialog = true,
  QueueStatusFrame = true,
  ReadyCheckListenerFrame = true,
  StackSplitFrame = true,
  StaticPopups = true,
  StopwatchFrame = true,
}

function Motion.IsWindow(addon, name)
  return (not addon or addon:sub(1, 9) == "Blizzard_")
    and not gameplayFrames[name] and not name:match("^GroupLootFrame%d+$")
end

function Motion.IsEnabled()
  return ns.Addon:GetOptionsDB().animateBlizzardWindows ~= false
end

local restrictionTypes = Enum.AddOnRestrictionType
local unrestricted = Enum.AddOnRestrictionState.Inactive
local restrictions = {
  restrictionTypes.Combat, restrictionTypes.Encounter, restrictionTypes.ChallengeMode,
  restrictionTypes.PvPMatch, restrictionTypes.Map, restrictionTypes.Chat,
}

local function CanAnimate()
  if not Motion.IsEnabled() or loading or GetTime() < resumeAt or InCombatLockdown()
    or ns.Addon:IsEditMode() or ns.Flags.__puiBlizzardEditModeActive
  then
    return false
  end
  if ns.Client.IsForever then
    local gamepad = InputUtil.IsGamepadUIEnabled()
    if issecretvalue(gamepad) or gamepad then return false end
  end
  for _, restriction in ipairs(restrictions) do
    -- The boolean query reads false during the restriction-change event.
    local state = C_RestrictedActions.GetAddOnRestrictionState(restriction)
    if issecretvalue(state) or state ~= unrestricted then return false end
  end
  return true
end

local function ReadAlpha(frame)
  if frame:IsForbidden() then return end
  local alpha = frame:GetAlpha()
  if not issecretvalue(alpha) and type(alpha) == "number" and alpha >= 0 and alpha <= 1 then
    return alpha
  end
end

local function Finish(frame)
  local fade = fades[frame]
  if not fade then return end
  fades[frame] = nil
  local alpha = ReadAlpha(frame)
  if alpha and math.abs(alpha - fade.alpha) < 0.006 then frame:SetAlpha(fade.target) end
  if not next(fades) then driver:Hide() end
end

local function FinishAll()
  for frame in pairs(fades) do Finish(frame) end
end

local function ModelsReady(frame)
  local grid = modelGrids[frame]
  if issecretvalue(grid) or not grid or grid:IsForbidden() then return true end
  local visible, pending = grid:IsVisible(), grid.geoDirty
  if issecretvalue(visible) or issecretvalue(pending) then return true end
  return not (visible and pending)
end

local function Update()
  if not CanAnimate() then FinishAll(); return end
  local now = GetTime()
  for frame, fade in pairs(fades) do
    -- Let the native animation keep ownership if it changes the frame's alpha.
    local alpha = ReadAlpha(frame)
    if not alpha or math.abs(alpha - fade.alpha) >= 0.006 then
      fades[frame] = nil
    elseif fade.waitUntil then
      -- The appearance grid refreshes again when Blizzard's model geometry is ready.
      if now >= fade.waitUntil or ModelsReady(frame) then
        fade.waitUntil, fade.startTime = nil, now
      end
    else
      local progress = math.min((now - fade.startTime) / fade.duration, 1)
      fade.alpha = fade.target - fade.range * (1 - progress) ^ 3
      frame:SetAlpha(fade.alpha)
      if progress == 1 then fades[frame] = nil end
    end
  end
  if not next(fades) then driver:Hide() end
end

local motionEvents = {
  "PLAYER_REGEN_DISABLED", "ADDON_RESTRICTION_STATE_CHANGED",
  "PLAYER_LEAVING_WORLD", "LOADING_SCREEN_ENABLED", "LOADING_SCREEN_DISABLED", "PLAYER_ENTERING_WORLD",
}

driver:SetScript("OnUpdate", Update)
driver:SetScript("OnEvent", function(_, event, _, restrictionState)
  if event == "PLAYER_LEAVING_WORLD" or event == "LOADING_SCREEN_ENABLED" then
    loading = true
  elseif event == "LOADING_SCREEN_DISABLED" or event == "PLAYER_ENTERING_WORLD" then
    loading = false
    resumeAt = GetTime() + 2
  elseif event == "ADDON_RESTRICTION_STATE_CHANGED" then
    if not issecretvalue(restrictionState) and restrictionState == unrestricted then return end
  end
  FinishAll()
end)

local function FadeIn(frame, start, fadeTimes, isMenu)
  if issecretvalue(frame) or not frame or fades[frame] or not CanAnimate() then return end
  if isMenu and not frame:IsForbidden() then
    local protected = frame:IsProtected()
    if issecretvalue(protected) or protected then return end
  end
  local target = ReadAlpha(frame)
  if not target or target == 0 then return end
  local visible = frame:IsVisible()
  if issecretvalue(visible) or not visible then return end

  local now = GetTime()
  if lastStartTime ~= now then
    lastStartTime, startsThisFrame = now, 0
  end
  if startsThisFrame >= START_LIMIT then return end
  startsThisFrame = startsThisFrame + 1

  -- Writing frame alpha directly lets Blizzard continue updating its children.
  local alpha = target * start
  local duration = fadeTimes[ns.Addon:GetOptionsDB().blizzardWindowFadeSpeed] or fadeTimes.normal
  fades[frame] = { target = target, alpha = alpha, range = target - alpha, startTime = now, duration = duration }
  if not ModelsReady(frame) then fades[frame].waitUntil = now + duration end
  frame:SetAlpha(alpha)
  driver:Show()
  return true
end

local function OwnsMenu(owner)
  while not issecretvalue(owner) and owner and not owner:IsForbidden() do
    if windows[owner] then return true end
    owner = owner:GetParent()
  end
  return false
end

local function ShowMenu(_, menu)
  if not next(windows) or issecretvalue(menu) or not menu or not CanAnimate() or menu:IsForbidden() then return end
  local owner = menu:GetOwnerRegion()
  if issecretvalue(owner) then return end
  if not owner then
    local root = Menu.GetManager():GetOpenMenu()
    if issecretvalue(root) or not root or root:IsForbidden() then return end
    owner = root:GetOwnerRegion()
  end
  if OwnsMenu(owner) then FadeIn(menu, 0.35, menuFadeTimes, true) end
end

local function ShowLegacyMenu(level)
  if not CanAnimate() or issecretvalue(level) or not OwnsMenu(UIDROPDOWNMENU_OPEN_MENU) then return end
  local list = _G["DropDownList" .. (level or 1)]
  if not list or list:IsForbidden() then return end
  if not legacyMenus[list] then
    legacyMenus[list] = true
    list:HookScript("OnHide", Finish)
  end
  FadeIn(list, 0.35, menuFadeTimes, true)
end

local eventsRegistered = false
local legacyHooked = false
function Motion.Refresh()
  local enabled = Motion.IsEnabled()
  if eventsRegistered == enabled then return end
  eventsRegistered = enabled
  if enabled then
    for _, event in ipairs(motionEvents) do driver:RegisterEvent(event) end
    EventRegistry:RegisterCallback("MenuProxy.OnShow", ShowMenu, Motion)
    EventRegistry:RegisterCallback("MenuProxy.OnHide", function(_, menu)
      if not issecretvalue(menu) then Finish(menu) end
    end, Motion)
    if not legacyHooked and ToggleDropDownMenu then
      legacyHooked = true
      hooksecurefunc("ToggleDropDownMenu", ShowLegacyMenu)
    end
  else
    FinishAll()
    driver:UnregisterAllEvents()
    loading, resumeAt = false, 0
    EventRegistry:UnregisterCallback("MenuProxy.OnShow", Motion)
    EventRegistry:UnregisterCallback("MenuProxy.OnHide", Motion)
  end
end

local function ShowWindow(frame)
  local parent = pages[frame]
  if parent and fades[parent] then return end
  if FadeIn(frame, 0, windowFadeTimes) and not parent then
    -- A page shown as part of opening its window inherits the window's fade.
    for page in pairs(fades) do
      if pages[page] == frame then Finish(page) end
    end
  end
end

function Motion.WatchPage(window, page, modelGrid)
  if issecretvalue(page) or not page or page:IsForbidden() or pages[page] then return end
  pages[page] = window
  if not issecretvalue(modelGrid) and modelGrid then
    modelGrids[window], modelGrids[page] = modelGrid, modelGrid
  end
  if windows[page] then
    windows[page] = nil
    return
  end
  page:HookScript("OnShow", ShowWindow)
  page:HookScript("OnHide", Finish)
end

function Motion.Watch(frame)
  if windows[frame] or pages[frame] then return end
  windows[frame] = true
  frame:HookScript("OnShow", ShowWindow)
  frame:HookScript("OnHide", Finish)
  Motion.Refresh()
  ShowWindow(frame)
end
