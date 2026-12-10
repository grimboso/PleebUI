local _, ns = ...
local Skins = ns.BlizzardSkins
local GroupLoot = {}
ns.GroupLootSkins = GroupLoot
local scales = setmetatable({}, { __mode = "k" })
local skinnedRolls = setmetatable({}, { __mode = "k" })

local function ScaleRollFrame(frame, factor)
  local base = scales[frame] or frame:GetScale()
  if issecretvalue(base) then return end
  scales[frame] = base
  ns.BlizzardWindowControls.SetScale(frame, base * factor)
end

function GroupLoot.SetScale(factor)
  if not GroupLootContainer then return end
  if ns.Client.IsForever and InputUtil.IsGamepadUIEnabled() then return end
  if factor == 1 and not scales[GroupLootContainer] then return end
  ScaleRollFrame(GroupLootContainer, factor)
  for index = 1, 4 do
    ScaleRollFrame(_G["GroupLootFrame" .. index], factor)
  end
end

local function RaiseRollTimer(frame)
  if not skinnedRolls[frame] then return end
  local level = frame:GetFrameLevel()
  if not issecretvalue(level) then frame.Timer:SetFrameLevel(level + 1) end
end

local function RefreshRollColors(frame)
  local accent = ns.Theme.GetColors().accent
  frame.Timer:SetStatusBarColor(accent[1], accent[2], accent[3], accent[4])
end

local rollAnchor
local nativeParent
local nativeIgnoreFramePositionManager
local activeDrag

local function CanAnchorRolls(container)
  if not container or container:IsForbidden() or InCombatLockdown() then return false end
  local restricted, protected = container:IsAnchoringRestricted(), container:IsProtected()
  return not issecretvalue(restricted) and not restricted
    and not issecretvalue(protected) and not protected
end

local function PlaceRolls(container, position)
  if not rollAnchor then
    rollAnchor = CreateFrame("Frame", nil, UIParent)
    rollAnchor:SetSize(1, 1)
    rollAnchor:SetMovable(true)
    rollAnchor:SetClampedToScreen(true)
    rollAnchor:SetDontSavePosition(true)
  end

  if not nativeParent then
    local parent = container:GetParent()
    if issecretvalue(parent) then return end
    nativeParent = parent
    nativeIgnoreFramePositionManager = container.ignoreFramePositionManager

    -- Move the stack origin while Blizzard continues to arrange the roll slots.
    container.ignoreFramePositionManager = true
    container.layoutParent:RemoveManagedFrame(container)
    container:SetParent(UIParent)
    container:ClearAllPoints()
    container:SetPoint("BOTTOM", rollAnchor, "BOTTOM", 0, 0)
  end
  rollAnchor:ClearAllPoints()
  rollAnchor:SetPoint("BOTTOM", UIParent, "BOTTOM", position.x, position.y)
  return true
end

local function StopRollDragging(control)
  if activeDrag ~= control then return end
  rollAnchor:StopMovingOrSizing()
  ns.BlizzardHUD.SavePosition("GroupLootContainer", rollAnchor, "BOTTOM")
  control:UnregisterEvent("PLAYER_REGEN_DISABLED")
  activeDrag = nil
end

function GroupLoot.ApplyPosition(position)
  if not position and not nativeParent then return end
  local container = GroupLootContainer
  if not CanAnchorRolls(container) then return end

  if ns.Client.IsForever and InputUtil.IsGamepadUIEnabled() then
    position = nil
  end
  if position then
    if not activeDrag then PlaceRolls(container, position) end
  elseif nativeParent then
    if activeDrag then StopRollDragging(activeDrag) end
    container:ClearAllPoints()
    container:SetParent(nativeParent)
    container.ignoreFramePositionManager = nativeIgnoreFramePositionManager
    nativeParent = nil
    container.layoutParent:AddManagedFrame(container)
  end
end

local function InstallRollDragging(frame)
  local drag = CreateFrame("Frame", nil, frame)
  drag:SetAllPoints(frame.Name)
  local level = frame:GetFrameLevel()
  if not issecretvalue(level) then drag:SetFrameLevel(level + 5) end
  drag:EnableMouse(true)
  drag:RegisterForDrag("LeftButton")
  drag:SetScript("OnDragStart", function(control)
    local container = GroupLootContainer
    if not CanAnchorRolls(container) or ns.Flags.IsEditing or ns.Addon:IsBlizzardEditModeActive()
      or (ns.Client.IsForever and InputUtil.IsGamepadUIEnabled()) then return end
    if activeDrag then StopRollDragging(activeDrag) end

    local x, y = ns.BlizzardHUD.GetOffsets(container, "BOTTOM")
    if not x or not PlaceRolls(container, { x = x, y = y }) then return end
    activeDrag = control
    control:RegisterEvent("PLAYER_REGEN_DISABLED")
    rollAnchor:StartMoving()
  end)
  drag:SetScript("OnDragStop", StopRollDragging)
  drag:SetScript("OnMouseUp", StopRollDragging)
  drag:SetScript("OnHide", StopRollDragging)
  drag:SetScript("OnEvent", StopRollDragging)
end

local function InstallRoll(frame)
  Skins.Icon(frame.IconFrame.Icon)
  ns.Theme.ApplyFont(frame.Name, "body")
  ns.Theme.ApplyFont(frame.IconFrame.Count, "tiny")
  local timer = frame.Timer
  -- Keep the native fill bound to the timer and above its black track.
  ns.Pixel.SetTexture(timer.Bar, ns.Theme.GetBarTexture())
  timer.Bar:SetDrawLayer("ARTWORK")
  ns.Theme.ApplyStatusBarBorder(timer, ns.Theme.statusBarRoles.primary.border)
  skinnedRolls[frame] = true
  -- Item setup lowers the timer, which can put its fill behind the popup shell.
  Skins.Hook(_G, "GroupLootFrame_SetupItemDisplay", RaiseRollTimer)
  RaiseRollTimer(frame)
  RefreshRollColors(frame)
  InstallRollDragging(frame)
  -- Need/Greed/Transmog/Pass glyphs, eligibility and roll animations stay native.
end

for index = 1, 4 do
  Skins.Register("Blizzard_UIPanels_Game", "GroupLootFrame" .. index, {
    shell = Skins.Panel,
    install = InstallRoll,
    manageControls = false,
    onTheme = RefreshRollColors,
  })
end
