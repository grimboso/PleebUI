local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local ChatLinks = ns.Modules.ChatLinks
local Tabs = {}
local P = ns.Pleebug:DropIn(Tabs, { name = "Modules.Chat.Tabs" })
local TabOwners = setmetatable({}, { __mode = "k" })
local Enabled = false

local function SetTabTextShown(tab, shown)
  tab.Text:SetShown(shown)
  if tab.conversationIcon then tab.conversationIcon:SetShown(shown) end
end

local function RefreshTabText(tab)
  if not Enabled then return end
  local owner = TabOwners[tab]
  SetTabTextShown(tab, not owner.fadeText or owner.tabHovered or owner.frameHovered)
end

local function QueueTabLayout()
  if Enabled then ChatLinks:QueueChatVisualRefresh() end
end

hooksecurefunc("FCF_StopDragging", QueueTabLayout)

function ChatLinks:PositionChatTabArtwork(tab, fill)
  local baseline, leftInset = tab, 0
  local dock = GeneralDockManager
  local scrollChild = dock.scrollFrame:GetScrollChild()
  local parent = tab:GetParent()
  if canaccessvalue(parent) then
    if parent == dock or parent == scrollChild then baseline = ChatFrame1Tab end
    if parent == scrollChild then
      local _, relativeTo = tab:GetPoint(1)
      -- The first scrolling tab has no native gap before it.
      if canaccessvalue(relativeTo) and relativeTo == scrollChild then leftInset = 1 end
    end
  end

  fill:ClearAllPoints()
  fill:SetPoint("LEFT", tab, "LEFT", leftInset, 0)
  fill:SetPoint("RIGHT", tab, "RIGHT", 0, 0)
  fill:SetPoint("BOTTOM", baseline, "BOTTOM", 0, 0)
  fill:SetHeight(22)
  fill:Show()
end

function ChatLinks:ApplyChatWindowFading(frame)
  local db = self.db.profile.chatFade
  frame:SetTimeVisible(db.idleDelay)
  frame:SetFading(db.enabled)
end

function ChatLinks:UpdateChatFading()
  if not Enabled then return end
  if self:IsChatLockedDown() then
    self:QueueChatVisualRefresh()
    return
  end
  for _, name in ipairs(CHAT_FRAMES) do
    local frame = _G[name]
    if canaccessvalue(frame) and frame then self:ApplyChatWindowFading(frame) end
  end
end

function ChatLinks:AttachChatTabVisuals(frame)
  local tab = _G[frame:GetName() .. "Tab"]
  local owner = TabOwners[tab]
  if not owner then
    owner = { tabHovered = false, frameHovered = false }
    TabOwners[tab] = owner
    tab:HookScript("OnEnter", function()
      if Enabled then owner.tabHovered = true; RefreshTabText(tab) end
    end)
    tab:HookScript("OnLeave", function()
      if Enabled then owner.tabHovered = false; RefreshTabText(tab) end
    end)
    tab:HookScript("OnHide", QueueTabLayout)
    frame:HookScript("OnEnter", function()
      if Enabled then owner.frameHovered = true; RefreshTabText(tab) end
    end)
    frame:HookScript("OnLeave", function()
      if Enabled then owner.frameHovered = false; RefreshTabText(tab) end
    end)
  end
  local db = self.db.profile
  local docked = frame.isDocked
  owner.fadeText = canaccessvalue(docked) and ((docked and db.chatFade.fadeTabsNoBackdrop and db.chatWindowStyle.bg[4] == 0)
    or (not docked and db.chatFade.fadeUndockedTabs))
  RefreshTabText(tab)
end

function ChatLinks:StartChatTabs()
  Enabled = true
end

function ChatLinks:StopChatTabs()
  Enabled = false
  for tab, owner in pairs(TabOwners) do
    SetTabTextShown(tab, true)
    owner.fadeText, owner.tabHovered, owner.frameHovered = false, false, false
  end
end

RefreshTabText = P:Def("RefreshTabText", RefreshTabText)
