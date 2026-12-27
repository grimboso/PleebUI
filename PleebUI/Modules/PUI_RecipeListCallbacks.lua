local _, ns = ...
if ns.Client.IsForever or ns.Client.IsRetail122 then return end

local REFRESH_EVENT = "ProfessionsRecipeListMixin.Event.RefreshCraftableCount"
local RecipeListCallbacks = {}

local function UnregisterRow(row)
  EventRegistry:UnregisterCallback(REFRESH_EVENT, row)
end

local function SetRowHideScript(_, row, node)
  if node:GetData().recipeInfo then row:SetScript("OnHide", UnregisterRow) end
end

-- Retail 12.1.7 registers recipe rows again when they hide, so released rows still get
-- count updates without any recipe data. Every row setup restores that script.
EventUtil.ContinueOnAddOnLoaded("Blizzard_Professions", function()
  for _, list in ipairs({ ProfessionsFrame.CraftingPage.RecipeList, ProfessionsFrame.OrdersPage.BrowseFrame.RecipeList }) do
    ScrollUtil.AddInitializedFrameCallback(list.ScrollBox, SetRowHideScript, RecipeListCallbacks)
  end
end)
