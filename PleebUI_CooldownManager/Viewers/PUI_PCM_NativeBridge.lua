local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local NativeBridge = {}
ns.PCMNativeBridge = NativeBridge

local Hooks = ns.PCMHooks
local issecretvalue = issecretvalue

local GROUPS = {
  {
    keys = { "EssentialCooldownViewer", "UtilityCooldownViewer" },
    runtime = function() return ns.PCMAbilityRuntime end,
  },
  {
    keys = { "BuffIconCooldownViewer", "BuffBarCooldownViewer" },
    runtime = function() return ns.PCMAuraRuntime end,
  },
}

local originalAlpha = setmetatable({}, { __mode = "k" })

local function GetDevNativeViewerAlpha()
  return ns.Addon.db.char.pcmDevNativeViewerAlpha or 0
end

-- Transparent icons still open tooltips and block mouseover, and Blizzard turns their mouse back on
-- whenever it lays them out or applies its tooltip setting.
local function DisableItemMouse(viewer, itemFrame)
  if originalAlpha[viewer] ~= nil then
    itemFrame:SetMouseMotionEnabled(false)
  end
end

local function DisableViewerMouse(viewer)
  if originalAlpha[viewer] == nil then
    return
  end
  for itemFrame in viewer.itemFramePool:EnumerateActive() do
    itemFrame:SetMouseMotionEnabled(false)
  end
end

local function RestoreViewerMouse(viewer)
  for itemFrame in viewer.itemFramePool:EnumerateActive() do
    itemFrame:SetMouseMotionEnabled(viewer.tooltipsShown)
  end
end

local function HideViewer(viewer)
  if originalAlpha[viewer] == nil then
    local alpha = viewer:GetAlpha()
    originalAlpha[viewer] = issecretvalue(alpha) and 1 or alpha
    Hooks.HookMethod(viewer, "OnAcquireItemFrame", "PCM_NativeMouse", DisableItemMouse)
    Hooks.HookMethod(viewer, "SetTooltipsShown", "PCM_NativeMouse", DisableViewerMouse)
    DisableViewerMouse(viewer)
  end
  viewer:SetAlpha(GetDevNativeViewerAlpha())
end

local function RestoreViewer(viewer)
  local alpha = originalAlpha[viewer]
  if alpha == nil then
    return
  end
  viewer:SetAlpha(alpha)
  originalAlpha[viewer] = nil
  RestoreViewerMouse(viewer)
end

local function SetGroupNativeVisible(group, visible)
  for index = 1, #group.keys do
    local viewer = _G[group.keys[index]]
    if not viewer then
      return false
    end
  end

  for index = 1, #group.keys do
    local viewer = _G[group.keys[index]]
    if visible then
      RestoreViewer(viewer)
    else
      HideViewer(viewer)
    end
  end
  return true
end

function NativeBridge:Refresh()
  if not ns.PCM_IsModuleEnabledFast() then
    self:Disable()
    return false
  end

  if not ns.PCM_DBExports.IsRendererMigrationComplete() then
    self:Disable()
    return false
  end

  local nativeEnabled = C_CVar.GetCVar("cooldownViewerEnabled") == "1"
  local allReady = true
  for index = 1, #GROUPS do
    local group = GROUPS[index]
    local runtime = group.runtime()
    local ready = runtime:IsReady()
    runtime:SetPresentationActive(ready)
    if ready then
      if not SetGroupNativeVisible(group, not nativeEnabled) then
        runtime:SetPresentationActive(false)
        allReady = false
      end
    else
      SetGroupNativeVisible(group, true)
      allReady = false
    end
  end
  return allReady
end

function NativeBridge:Disable()
  ns.PCMAbilityRuntime:SetPresentationActive(false)
  ns.PCMAuraRuntime:SetPresentationActive(false)
  for viewer in pairs(originalAlpha) do
    RestoreViewer(viewer)
  end
end

function NativeBridge:GetDevNativeViewerAlpha()
  return GetDevNativeViewerAlpha()
end

function NativeBridge:SetDevNativeViewerAlpha(alpha)
  ns.Addon.db.char.pcmDevNativeViewerAlpha = alpha > 0 and alpha or nil
  self:Refresh()
end

local P = select(1, ns.Pleebug:DropIn(NativeBridge, { name = "PCM", bucket = "NativeBridge" }))
NativeBridge.Refresh = P:Def("NativeBridge:Refresh", NativeBridge.Refresh)
NativeBridge.Disable = P:Def("NativeBridge:Disable", NativeBridge.Disable)
NativeBridge.GetDevNativeViewerAlpha = P:Def("NativeBridge:GetDevNativeViewerAlpha", NativeBridge.GetDevNativeViewerAlpha)
NativeBridge.SetDevNativeViewerAlpha = P:Def("NativeBridge:SetDevNativeViewerAlpha", NativeBridge.SetDevNativeViewerAlpha)
