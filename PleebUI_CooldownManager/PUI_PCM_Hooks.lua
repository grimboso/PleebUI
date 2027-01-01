-- File: PUI_PCM_Hooks.lua
-- Purpose:
--   - Shared helper hooks for the CooldownManager (PCM) family.
--   - Centralizes hooksecurefunc usage so PCM modules can stay lean.

local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local Hooks = {}
ns.PCMHooks = Hooks

local P = select(1, ns.Pleebug:DropIn(Hooks))

local hooksecurefunc = hooksecurefunc

local FrameData = setmetatable({}, { __mode = "k" })

local EmptyFD = {}
local function GetFrameData(frame)
  if not frame then
    return EmptyFD
  end

  local data = FrameData[frame]
  if not data then
    data = {}
    FrameData[frame] = data
  end

  return data
end

Hooks.GetFrameData = GetFrameData

local runtimeEnabled = false

local _methodHooks = setmetatable({}, { __mode = "k" })

function Hooks.HookMethod(obj, method, key, fn)
  local mt = _methodHooks[obj]
  if not mt then
    mt = {}
    _methodHooks[obj] = mt
  end

  local mm = mt[method]
  if not mm then
    mm = {}
    mt[method] = mm
  end

  if mm[key] then
    return false
  end
  mm[key] = true

  hooksecurefunc(obj, method, fn)
  return true
end

function Hooks.SetRuntimeEnabled(enabled)
  runtimeEnabled = enabled == true
end

function Hooks.HookEditMode(module)
  local initialActive = ns.Addon:IsBlizzardEditModeActive()

  if module.__puiPCM_EditHooked then
    module.__puiPCM_LastBlizzardEditModeState = initialActive
    return
  end
  module.__puiPCM_EditHooked = true

  local function FireBlizzardEditModeState(enable)
    if not runtimeEnabled then
      return
    end

    enable = (enable == true)

    if module.__puiPCM_LastBlizzardEditModeState == enable then
      return
    end
    module.__puiPCM_LastBlizzardEditModeState = enable

    module:_OnBlizzardEditModeChanged(enable)
  end

  EventRegistry:RegisterCallback("EditMode.Enter", function()
    FireBlizzardEditModeState(true)
  end, module)

  Hooks.HookMethod(EditModeManagerFrame, "ExitEditMode", "PCM_EditModeExit", function()
    FireBlizzardEditModeState(false)
  end)
  module.__puiPCM_LastBlizzardEditModeState = initialActive
end

GetFrameData = P:Def("GetFrameData", GetFrameData)
Hooks.HookMethod = P:Def("Hooks:HookMethod", Hooks.HookMethod)
Hooks.SetRuntimeEnabled = P:Def("Hooks:SetRuntimeEnabled", Hooks.SetRuntimeEnabled)
Hooks.HookEditMode = P:Def("Hooks:HookEditMode", Hooks.HookEditMode)

Hooks.GetFrameData = GetFrameData
