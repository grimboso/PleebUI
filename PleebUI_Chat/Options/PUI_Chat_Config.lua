local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local Addon = ns.Addon
local OptionsUtil = ns.OptionsUtil
local P = ns.Pleebug:DropIn({})
local Shared = ns.ChatShared
local ClampInt = Shared.ClampInt
local IsLocked = Shared.GetLockingAddon
local ChatLinks = ns.Modules.ChatLinks
local InlineGroup = OptionsUtil.InlineGroup
local STANDARD_OUTLINE_KEY = ns.Theme.STANDARD_OUTLINE_KEY

local function LockedOr(condition)
  return function(settings) return IsLocked() or condition(settings) end
end

-- section is the name of a settings table in the chat profile, or nil for the profile itself.
local function NewBuilder(section, Changed)
  return OptionsUtil.NewBuilder({
    Get = function()
      local db = ChatLinks.db.profile
      return section and db[section] or db
    end,
    Changed = Changed,
    IsBlocked = IsLocked,
  })
end

local function BuildFeatureOptions()
  local features = NewBuilder(nil, function() ChatLinks:RefreshTheme() end)
  local formatting = NewBuilder("chatFormat", function() ChatLinks:ApplyChatFormatting() end)
  local tweaks = NewBuilder("chatTweaks", function() end)

  return {
    lockedNote = {
      type = "description", order = 0,
      hidden = function() return not IsLocked() end,
      name = function()
        local name = IsLocked()
        return name and ("|cffff8888" .. name .. " is currently enabled.|r\nDisable " .. name
          .. " in the AddOns list to use PleebUI Chat.") or ""
      end,
    },
    enabled = {
      type = "toggle", name = "Enable PleebUI Chat", order = 1, disabled = IsLocked,
      get = function() return not ChatLinks.db.profile.manualDisabled end,
      set = function(_, value)
        local db = ChatLinks.db.profile
        db.enabled, db.manualDisabled = value, not value
        if not value then
          ChatLinks:OnDisable()
        elseif not Shared.AskAboutConflict() then
          ChatLinks:OnEnable()
        end
      end,
    },
    clickableUrls = {
      type = "toggle", name = "Clickable URLs", order = 2, disabled = IsLocked,
      get = function() return ChatLinks.db.profile.enableUrlCopy end,
      set = function(_, value)
        ChatLinks.db.profile.enableUrlCopy = value
        ChatLinks:SetUrlFiltersEnabled(value and ChatLinks._puiRuntimeEnabled == true)
      end,
    },
    copyWindow = features:Toggle("enableCopyFrame", { name = "Copy button and window", order = 3, disabled = IsLocked }),
    chatTools = features:Toggle("enableChatTools", { name = "Compact chat tools", order = 4, disabled = IsLocked }),
    timestamps = formatting:Toggle("timestamps", { name = "Timestamps", order = 50, disabled = IsLocked }),
    tsPreset = formatting:Select("tsPreset", {
      name = "Timestamp format", order = 60,
      disabled = LockedOr(function(format) return not format.timestamps end),
      values = {
        HM24 = date("%H:%M") .. " (default)",
        HMS24 = date("%H:%M:%S"),
        HM12 = date("%I:%M %p"),
        HMS12 = date("%I:%M:%S %p"),
      },
    }),
    scrollMessages = tweaks:Range("scrollMessages", {
      name = "Mouse wheel lines", order = 70, min = 1, max = 12, disabled = IsLocked,
    }),
  }
end

local function BuildHistoryOptions()
  local historyOff = LockedOr(function(tweaks) return tweaks.persistHistory == false end)
  local options = NewBuilder("chatTweaks", function(refresh, tweaks)
    if tweaks.persistHistory then
      ChatLinks:StartChatHistory()
    else
      ChatLinks:StopChatHistory()
    end
    if refresh == "lines" then ChatLinks:QueueChatVisualRefresh() end
  end)

  return {
    persistHistory = options:Toggle("persistHistory", { name = "Persistent chat history", order = 1, disabled = IsLocked }),
    savedLines = options:Range("savedLines", {
      name = "History lines per tab", order = 3, min = 10, max = 5000, refresh = "lines", disabled = historyOff,
      desc = "Maximum saved messages per tab and per whisper conversation. The 50 most recent conversations are kept. Trade and Services are never saved.",
    }),
    historyTypes = {
      type = "multiselect", name = "History types", order = 4,
      desc = "Save and restore these chat types. Channels exclude Trade and Services.",
      values = ChatLinks.ChatHistoryTypes,
      disabled = options:Condition(historyOff),
      get = function(_, category) return ChatLinks.db.profile.chatTweaks.historyTypes[category] end,
      set = function(_, category, enabled) ChatLinks.db.profile.chatTweaks.historyTypes[category] = enabled end,
    },
    clearHistory = {
      type = "execute", name = "Clear saved history", order = 6,
      disabled = options:Condition(historyOff),
      func = function()
        Addon:PUI_ConfirmAction({
          title = "Clear saved chat history?",
          text = "This permanently removes PleebUI's saved chat history.",
          yesText = "Clear",
          noText = CANCEL,
          onYes = function()
            ChatLinks:ClearChatHistory()
            ChatLinks:RefreshCopyWindow()
          end,
        })
      end,
    },
  }
end

local function BuildStyleOptions(options)
  return {
    bg = options:Color("bg", { name = "Background color", order = 1, disabled = IsLocked }),
    border = options:Color("border", { name = "Border color", order = 2, disabled = IsLocked }),
    borderSize = options:Range("borderSize", {
      name = "Border thickness", order = 3, min = 0, max = 8, disabled = IsLocked,
    }),
  }
end

local function BuildTypographyOptions(areaKey)
  local options = OptionsUtil.NewBuilder({
    Get = function() return ChatLinks.db.profile.chatTypography[areaKey] end,
    Changed = function() ChatLinks:ApplyChatTypography() end,
    IsBlocked = IsLocked,
  })
  return {
    useGlobalFont = options:Toggle("useGlobalFont", { name = "Use global font", order = 1, disabled = IsLocked }),
    font = options:Font("font", {
      name = "Font", order = 2, disabled = LockedOr(function(area) return area.useGlobalFont end),
    }),
    outline = options:Select("outline", {
      name = "Outline", order = 3, disabled = IsLocked,
      values = function() return OptionsUtil.BuildOutlineValues(true, "Use global outline", STANDARD_OUTLINE_KEY) end,
      read = function(area) return OptionsUtil.GetStoredOutlineValue(area.outline, STANDARD_OUTLINE_KEY) end,
      write = function(area, value)
        area.outline = OptionsUtil.SetStoredOutlineValue(value, STANDARD_OUTLINE_KEY)
      end,
    }),
  }
end

local function BuildCopyOptions()
  local args = BuildStyleOptions(NewBuilder("copyWindowStyle", function() ChatLinks:ApplyCopyWindowStyle() end))
  local size = NewBuilder("copyFrame", function(_, copyFrame)
    if Shared.CopyFrame then Shared.CopyFrame:SetSize(copyFrame.w, copyFrame.h) end
  end)
  args.copyHint = {
    type = "description", order = 0,
    name = "Open chat text ready to copy with Ctrl+C. Colors, icons, and link codes are removed while keeping readable names.",
  }
  args.width = size:Range("w", {
    name = "Width", order = 4, min = 320, max = 1200, step = 10, disabled = IsLocked,
    write = function(copyFrame, value) copyFrame.w = ClampInt(value, 320, 1200) end,
  })
  args.height = size:Range("h", {
    name = "Height", order = 5, min = 180, max = 900, step = 10, disabled = IsLocked,
    write = function(copyFrame, value) copyFrame.h = ClampInt(value, 180, 900) end,
  })
  return args
end

local function BuildWindowFadeOptions()
  local options = NewBuilder("chatFade", function() ChatLinks:UpdateChatFocusFading(ns.Flags.IsEditing) end)
  local fadeOff = LockedOr(function(fade) return not fade.fadeWindow end)
  return {
    fadeWindow = options:Toggle("fadeWindow", {
      name = "Fade chat window", order = 5, disabled = IsLocked,
      desc = "Fade the entire chat window when you are not typing or hovering over it.",
    }),
    windowDelay = options:Range("windowDelay", {
      name = "Fade-out delay (seconds)", order = 6, min = 0, max = 30, step = 0.5, disabled = fadeOff,
      desc = "Seconds to wait after a new message, leaving the chat window, or finishing typing.",
    }),
    windowFadeInAlpha = options:Range("windowFadeInAlpha", {
      name = "Fade-in opacity", order = 7, min = 0, max = 1, step = 0.05, isPercent = true, disabled = fadeOff,
      desc = "Chat opacity while typing, hovering, or reading a new message.",
    }),
    windowFadeOutAlpha = options:Range("windowFadeOutAlpha", {
      name = "Fade-out opacity", order = 8, min = 0, max = 1, step = 0.05, isPercent = true, disabled = fadeOff,
      desc = "Chat opacity after the fade-out delay.",
    }),
    windowFadeInDuration = options:Range("windowFadeInDuration", {
      name = "Fade-in time (seconds)", order = 9, min = 0, max = 5, step = 0.05, disabled = fadeOff,
      desc = "Seconds for the chat to reach its fade-in opacity. Zero changes it instantly.",
    }),
    windowFadeOutDuration = options:Range("windowFadeOutDuration", {
      name = "Fade-out time (seconds)", order = 10, min = 0, max = 5, step = 0.05, disabled = fadeOff,
      desc = "Seconds for the chat to reach its fade-out opacity. Zero changes it instantly.",
    }),
  }
end

local function BuildTextFadeOptions()
  local options = NewBuilder("chatFade", function(refresh)
    if refresh == "tabs" then
      ChatLinks:RefreshChatTabs()
    else
      ChatLinks:UpdateChatFading()
    end
  end)
  return {
    enabled = options:Toggle("enabled", {
      name = "Fade chat text", order = 1, disabled = IsLocked,
      desc = "Fade older messages after a period of inactivity.",
    }),
    idleDelay = options:Range("idleDelay", {
      name = "Inactivity time (seconds)", order = 2, min = 5, max = 600, softMax = 120,
      disabled = LockedOr(function(fade) return not fade.enabled end),
    }),
    fadeUndockedTabs = options:Toggle("fadeUndockedTabs", {
      name = "Fade undocked tabs", order = 3, refresh = "tabs", disabled = IsLocked,
      desc = "Show undocked tab text while hovering over the tab or chat window.",
    }),
    fadeTabsNoBackdrop = options:Toggle("fadeTabsNoBackdrop", {
      name = "Fade tabs without a background", order = 4, refresh = "tabs", disabled = IsLocked,
      desc = "Show docked tab text on hover when the chat background is transparent.",
    }),
  }
end

local function BuildOptions()
  local windowStyle = NewBuilder("chatWindowStyle", function() ChatLinks:ApplyChatWindowStyle() end)
  return {
    type = "group",
    name = "Chat",
    childGroups = "tree",
    arg = { puiExplicit = true },
    args = {
      general = { type = "group", name = "General", order = 10, args = {
        addon = Addon:GetChildAddonControl("PleebUI_Chat"),
        features = InlineGroup("Features and formatting", 10, BuildFeatureOptions()),
        history = InlineGroup("Saved chat history", 8, BuildHistoryOptions()),
      } },
      appearance = { type = "group", name = "Appearance", order = 20, args = {
        window = InlineGroup("Chat window", 10, BuildStyleOptions(windowStyle)),
        message = InlineGroup("Chat text", 20, BuildTypographyOptions("message")),
        tab = InlineGroup("Tabs", 30, BuildTypographyOptions("tab")),
        input = InlineGroup("Input", 40, BuildTypographyOptions("input")),
      } },
      tools = { type = "group", name = "Copying and fading", order = 30, args = {
        copy = InlineGroup("Copy window", 10, BuildCopyOptions()),
        windowFade = InlineGroup("Window fading", 20, BuildWindowFadeOptions()),
        textFade = InlineGroup("Text and tab fading", 30, BuildTextFadeOptions()),
      } },
    },
  }
end
BuildOptions = P:Def("BuildOptions", BuildOptions)

Addon:RegisterOptionsSection("Chat", function()
  return { GetOptions = BuildOptions }
end, 60, "Chat", nil, {
  preview = false,
})
