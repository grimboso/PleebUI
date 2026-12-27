local addonName = ...
local pleebug = LibStub("LibPleebug-1")
pleebug:RegisterAddon(addonName, "Chat", {
  PUI_Chat = "Chat",
  PUI_ChatLinks = "Chat Links",
  PUI_ChatCopy = "Copy Window",
  PUI_ChatLayout = "Chat Position and Size",
  PUI_ChatSkin = "Chat Skin",
  PUI_Chat_Config = "Settings",
  PUI_ChatArchive = "Chat Archive",
  PUI_ChatTabs = "Chat Tabs",
  PUI_ChatFocus = "Chat Focus",
  PUI_ChatWindows = "Chat Windows",
  PUI_ChatHistory = "Chat History",
  PUI_ChatHistoryDB = "Chat History Database",
}, 9)
