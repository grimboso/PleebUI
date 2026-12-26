local _, ns = ...

local Addon = ns.Addon

local DisabledCombatTools = {}

local function IsCombatToolsAddonChangeBlocked()
  return InCombatLockdown() or not C_AddOns.DoesAddOnExist("PleebUI_CombatTools")
end

function Addon:SetCombatToolsAddonEnabled(enabled)
  if IsCombatToolsAddonChangeBlocked() then
    return
  end

  self.db.profile.childAddons.PleebUI_CombatTools = enabled == true
  self:ApplyChildAddonProfile()
end

function DisabledCombatTools:GetOptions()
  return {
    type = "group",
    name = "Combat Tools",
    arg = { puiExplicit = true },
    args = {
      disabled = {
        type = "description",
        name = "|cff808080Addon disabled|r",
        order = 1,
      },
      enableAddon = {
        type = "execute",
        name = "Enable addon and reload",
        desc = "Enable Combat Tools for this profile and reload the UI. Your settings are kept.",
        order = 2,
        disabled = IsCombatToolsAddonChangeBlocked,
        func = function()
          Addon:SetCombatToolsAddonEnabled(true)
        end,
      },
    },
  }
end

local BuildDisabledPage = Addon:CreateDisabledChildAddonPage(
  "__puiDisabledCombatTools",
  IsCombatToolsAddonChangeBlocked,
  function() Addon:SetCombatToolsAddonEnabled(true) end
)

local record = Addon:RegisterOptionsSection("CombatTools", function()
  return DisabledCombatTools
end, 80, "Combat Tools")
record.resolveOptionsPath = function()
  return { "CombatTools" }
end
record.customPage = {
  ownsHeader = true,
  build = BuildDisabledPage,
  refresh = BuildDisabledPage,
}

function Addon:GetCombatToolsAddonControl()
  return {
    type = "group", name = function() return "" end, inline = true, order = -10,
    arg = { puiExplicit = true },
    args = { disableAddon = {
      type = "execute", name = "Disable addon and reload", order = 1,
      desc = "Disable Combat Tools for this profile and reload the UI. Your settings are kept.",
      disabled = InCombatLockdown,
      func = function() Addon:SetCombatToolsAddonEnabled(false) end,
    } },
  }
end
