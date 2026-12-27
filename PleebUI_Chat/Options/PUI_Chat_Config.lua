local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local Addon    = ns.Addon
local OptionsUtil = ns.OptionsUtil
local P = ns.Pleebug:DropIn({})
local Shared = ns.ChatShared
local ClampInt = Shared.ClampInt
local _PUI_IsChattynatorLoaded = Shared.IsChattynatorLoaded
local _PUI_IsPratLoaded = Shared.IsPratLoaded
local _PUI_GetChatConflictDB = Shared.GetChatConflictDB
local _PUI_ShowChattynatorChoicePopup = Shared.ShowChattynatorChoicePopup
local _PUI_ShowPratChoicePopup = Shared.ShowPratChoicePopup
local _PUI_RefreshChatRuntimeState = Shared.RefreshChatRuntimeState
local ChatLinks = ns.Modules.ChatLinks

local function ChatProvider(AddonObj)
  local provider = {}

  local _puiCopyStyleQueued = false
  local function _ApplyCopyStyleLive()
    if _puiCopyStyleQueued then
      return
    end
    _puiCopyStyleQueued = true

    C_Timer.After(0, function()
      _puiCopyStyleQueued = false
      ChatLinks:ApplyCopyWindowStyle()
    end)
  end

  function provider:GetOptions()
    local db = ChatLinks.db.profile
    local typography = db.chatTypography
    local t = db.chatTweaks
    local f = db.chatFormat

    local function IsLocked()
      local cdb = _PUI_GetChatConflictDB()

      local chattyChoice = cdb.chattynator
      local chattyLoaded = _PUI_IsChattynatorLoaded()
      local lockedForChatty = chattyLoaded and (chattyChoice == "chattynator")

      local pratChoice = cdb.prat
      local pratLoaded = _PUI_IsPratLoaded()
      local lockedForPrat = pratLoaded and (pratChoice == "prat")

      return lockedForChatty or lockedForPrat
    end

    local function GetLockedAddonName()
      local cdb = _PUI_GetChatConflictDB()

      local chattyChoice = cdb.chattynator
      local chattyLoaded = _PUI_IsChattynatorLoaded()
      if chattyLoaded and chattyChoice == "chattynator" then
        return "Chattynator"
      end

      local pratChoice = cdb.prat
      local pratLoaded = _PUI_IsPratLoaded()
      if pratLoaded and pratChoice == "prat" then
        return "Prat"
      end

      return nil
    end

    local function TsPreview(preset)
      if preset == "HMS24" then
        return date("%H:%M:%S")
      elseif preset == "HM12" then
        return date("%I:%M %p")
      elseif preset == "HMS12" then
        return date("%I:%M:%S %p")
      else
        return date("%H:%M")
      end
    end

    local function ApplyTypographyNow()
      ChatLinks:ApplyChatTypography()
    end

    local function BuildTypographyControls(areaKey)
      local area = typography[areaKey]
      return {
        useGlobalFont = {
          type = "toggle",
          name = "Use global font",
          order = 1,
          disabled = IsLocked,
          get = function()
            return area.useGlobalFont == true
          end,
          set = function(_, value)
            area.useGlobalFont = value == true
            ApplyTypographyNow()
          end,
        },
        font = {
          type = "select",
          name = "Font",
          order = 2,
          dialogControl = "LSM30_Font",
          values = function()
            return OptionsUtil.BuildFontValues(false)
          end,
          disabled = function()
            return IsLocked() or area.useGlobalFont == true
          end,
          get = function()
            return OptionsUtil.ResolveFontKey(area.font, false)
          end,
          set = function(_, value)
            area.font = value
            ApplyTypographyNow()
          end,
        },
        outline = {
          type = "select",
          name = "Outline",
          order = 3,
          values = function()
            return OptionsUtil.BuildOutlineValues(true, "Use global outline", ns.Theme.STANDARD_OUTLINE_KEY)
          end,
          disabled = IsLocked,
          get = function()
            return OptionsUtil.GetStoredOutlineValue(area.outline, ns.Theme.STANDARD_OUTLINE_KEY)
          end,
          set = function(_, value)
            area.outline = OptionsUtil.SetStoredOutlineValue(value, ns.Theme.STANDARD_OUTLINE_KEY)
            ApplyTypographyNow()
          end,
        },
      }
    end

    local options = {
      type = "group",
      name = "Chat",
      args = {
        status = {
          type = "group",
          name = "Status",
          order = 1,
          args = {
            lockedNote = {
              type = "description",
              order = 1,
              hidden = function()
                return not IsLocked()
              end,
              name = function()
                local name = GetLockedAddonName() or "Another addon"
                return "|cffff8888" .. name .. " is currently enabled.|r\nDisable " .. name .. " in the AddOns list to use PleebUI Chat."
              end,
            },
          },
        },

        features = {
          type = "group",
          name = "Features",
          order = 2,
          args = {
            enabled = {
              type = "toggle",
              name = "Enable PleebUI Chat",
              order = 1,

              disabled = function()
                return IsLocked()
              end,
              get = function()
                return not db.manualDisabled
              end,
              set = function(_, v)
                v = not not v
                db.manualDisabled = not v
                db.enabled = v

                if v and _PUI_IsChattynatorLoaded() then
                  _PUI_GetChatConflictDB().chattynator = "ask"
                  _PUI_RefreshChatRuntimeState()
                  _PUI_ShowChattynatorChoicePopup(ChatLinks)
                  return
                end

                if v and _PUI_IsPratLoaded() then
                  _PUI_GetChatConflictDB().prat = "ask"
                  _PUI_RefreshChatRuntimeState()
                  _PUI_ShowPratChoicePopup(ChatLinks)
                  return
                end

                if v then
                  ChatLinks:OnEnable()
                else
                  ChatLinks:OnDisable()
                end

              end,
            },

            clickableUrls = {
              type = "toggle",
              name = "Clickable URLs",
              order = 2,

              disabled = function()
                return IsLocked()
              end,
              get = function()
                return not not db.enableUrlCopy
              end,
              set = function(_, v)
                db.enableUrlCopy = not not v
                ChatLinks:SetUrlFiltersEnabled(db.enableUrlCopy and ChatLinks._puiRuntimeEnabled == true)
              end,
            },

            copyWindow = {
              type = "toggle",
              name = "Copy button and window",
              order = 3,

              disabled = function()
                return IsLocked()
              end,
              get = function()
                return not not db.enableCopyFrame
              end,
              set = function(_, v)
                db.enableCopyFrame = not not v
                ChatLinks:RefreshTheme()
              end,
            },

            chatTools = {
              type = "toggle",
              name = "Compact chat tools",
              order = 4,
              disabled = function()
                return IsLocked()
              end,
              get = function()
                return db.enableChatTools == true
              end,
              set = function(_, value)
                db.enableChatTools = value == true
                ChatLinks:RefreshTheme()
              end,
            },
          },
        },

        copyStyle = {
          type = "group",
          name = "Copy window",
          order = 3,
          args = {
            copyHint = {
              type = "description",
              name = "Open chat text ready to copy with Ctrl+C. Colors, icons, and link codes are removed while keeping readable names.",
              order = 1,
            },
            appearance = {
              type = "group",
              name = "Appearance",
              inline = true,
              order = 2,
              args = {
                bg = {
                  type = "color",
                  name = "Background color",
                  order = 1,
                  hasAlpha = true,
                  disabled = function()
                    return IsLocked()
                  end,
                  get = function()
                    return unpack(db.copyWindowStyle.bg)
                  end,
                  set = function(_, r, g, b, a)
                    db.copyWindowStyle.bg = { r, g, b, a }
                    _ApplyCopyStyleLive()
                  end,
                },

                border = {
                  type = "color",
                  name = "Border color",
                  order = 2,
                  hasAlpha = true,
                  disabled = function()
                    return IsLocked()
                  end,
                  get = function()
                    return unpack(db.copyWindowStyle.border)
                  end,
                  set = function(_, r, g, b, a)
                    db.copyWindowStyle.border = { r, g, b, a }
                    _ApplyCopyStyleLive()
                  end,
                },

                borderSize = {
                  type = "range",
                  name = "Border size",
                  order = 3,
                  min = 0,
                  max = 8,
                  step = 1,
                  disabled = function()
                    return IsLocked()
                  end,
                  get = function()
                    return db.copyWindowStyle.borderSize
                  end,
                  set = function(_, val)
                    db.copyWindowStyle.borderSize = val
                    _ApplyCopyStyleLive()
                  end,
                },
              },
            },
            size = {
              type = "group",
              name = "Size",
              inline = true,
              order = 3,
              args = {
                width = {
                  type = "range",
                  name = "Width",
                  order = 4,
                  min = 320,
                  max = 1200,
                  step = 10,
                  disabled = function()
                    return IsLocked()
                  end,
                  get = function()
                    return db.copyFrame.w
                  end,
                  set = function(_, val)
                    db.copyFrame.w = ClampInt(val, 320, 1200)
                    if Shared.CopyFrame then
                      local _, h = Shared.CopyFrame:GetSize()
                      Shared.CopyFrame:SetSize(db.copyFrame.w, h)
                    end
                  end,
                },

                height = {
                  type = "range",
                  name = "Height",
                  order = 5,
                  min = 180,
                  max = 900,
                  step = 10,
                  disabled = function()
                    return IsLocked()
                  end,
                  get = function()
                    return db.copyFrame.h
                  end,
                  set = function(_, val)
                    db.copyFrame.h = ClampInt(val, 180, 900)
                    if Shared.CopyFrame then
                      local w = Shared.CopyFrame:GetWidth()
                      Shared.CopyFrame:SetSize(w, db.copyFrame.h)
                    end
                  end,
                },
              },
            },
          },
        },

        chatStyle = {
          type = "group",
          name = "Chat window",
          order = 4,
          args = {
            bg = {
              type = "color",
              name = "Chat background",
              order = 1,
              hasAlpha = true,
              disabled = function()
                return IsLocked()
              end,
              get = function()
                return unpack(db.chatWindowStyle.bg)
              end,
              set = function(_, r, g, b, a)
                db.chatWindowStyle.bg = { r, g, b, a }
                ChatLinks:ApplyChatWindowStyle()
              end,
            },

            border = {
              type = "color",
              name = "Chat border",
              order = 2,
              hasAlpha = true,
              disabled = function()
                return IsLocked()
              end,
              get = function()
                return unpack(db.chatWindowStyle.border)
              end,
              set = function(_, r, g, b, a)
                db.chatWindowStyle.border = { r, g, b, a }
                ChatLinks:ApplyChatWindowStyle()
              end,
            },

            borderSize = {
              type = "range",
              name = "Chat border size",
              order = 3,
              min = 0,
              max = 8,
              step = 1,
              disabled = function()
                return IsLocked()
              end,
              get = function()
                return db.chatWindowStyle.borderSize
              end,
              set = function(_, val)
                db.chatWindowStyle.borderSize = val
                ChatLinks:ApplyChatWindowStyle()
              end,
            },
          },
        },

        formatting = {
          type = "group",
          name = "Formatting",
          order = 5,
          args = {
            timestamps = {
              type = "toggle",
              name = "Timestamps",
              order = 1,

              disabled = function()
                return IsLocked()
              end,
              get = function()
                return not not f.timestamps
              end,
              set = function(_, v)
                f.timestamps = not not v
                ChatLinks:ApplyChatFormatting()
              end,
            },

            tsPreset = {
              type = "select",
              name = "Timestamp format",
              order = 2,
              disabled = function()
                return IsLocked() or f.timestamps == false
              end,
              values = {
                HM24 = TsPreview("HM24") .. " (default)",
                HMS24 = TsPreview("HMS24"),
                HM12 = TsPreview("HM12"),
                HMS12 = TsPreview("HMS12"),
              },
              get = function()
                return f.tsPreset
              end,
              set = function(_, key)
                f.tsPreset = key
                ChatLinks:ApplyChatFormatting()
              end,
            },
          },
        },

        typography = {
          type = "group",
          name = "Typography",
          order = 6,
          args = {
            message = {
              type = "group",
              name = "Chat text",
              inline = true,
              order = 1,
              args = BuildTypographyControls("message"),
            },
            tab = {
              type = "group",
              name = "Tabs",
              inline = true,
              order = 2,
              args = BuildTypographyControls("tab"),
            },
            input = {
              type = "group",
              name = "Input",
              inline = true,
              order = 3,
              args = BuildTypographyControls("input"),
            },
          },
        },

        fade = {
          type = "group",
          name = "Fade",
          order = 7,
          args = {
            fadeWindow = {
              type = "toggle",
              name = "Fade chat window",
              desc = "Fade the entire chat window when you are not typing or hovering over it.",
              order = 5,
              disabled = IsLocked,
              get = function() return db.chatFade.fadeWindow end,
              set = function(_, value)
                db.chatFade.fadeWindow = value
                ChatLinks:UpdateChatFocusFading(ns.Flags.IsEditing)
              end,
            },
            windowDelay = {
              type = "range",
              name = "Fade-out delay",
              desc = "Seconds to wait after a new message, leaving the chat window, or finishing typing.",
              order = 6,
              min = 0,
              max = 30,
              step = 0.5,
              disabled = function() return IsLocked() or not db.chatFade.fadeWindow end,
              get = function() return db.chatFade.windowDelay end,
              set = function(_, value)
                db.chatFade.windowDelay = value
                ChatLinks:UpdateChatFocusFading(ns.Flags.IsEditing)
              end,
            },
            windowFadeInAlpha = {
              type = "range",
              name = "Fade-in opacity",
              desc = "Chat opacity while typing, hovering, or reading a new message.",
              order = 7,
              min = 0,
              max = 1,
              step = 0.05,
              isPercent = true,
              disabled = function() return IsLocked() or not db.chatFade.fadeWindow end,
              get = function() return db.chatFade.windowFadeInAlpha end,
              set = function(_, value)
                db.chatFade.windowFadeInAlpha = value
                ChatLinks:UpdateChatFocusFading(ns.Flags.IsEditing)
              end,
            },
            windowFadeOutAlpha = {
              type = "range",
              name = "Fade-out opacity",
              desc = "Chat opacity after the fade-out delay.",
              order = 8,
              min = 0,
              max = 1,
              step = 0.05,
              isPercent = true,
              disabled = function() return IsLocked() or not db.chatFade.fadeWindow end,
              get = function() return db.chatFade.windowFadeOutAlpha end,
              set = function(_, value)
                db.chatFade.windowFadeOutAlpha = value
                ChatLinks:UpdateChatFocusFading(ns.Flags.IsEditing)
              end,
            },
            windowFadeInDuration = {
              type = "range",
              name = "Fade-in duration",
              desc = "Seconds for the chat to reach its fade-in opacity. Zero changes it instantly.",
              order = 9,
              min = 0,
              max = 5,
              step = 0.05,
              disabled = function() return IsLocked() or not db.chatFade.fadeWindow end,
              get = function() return db.chatFade.windowFadeInDuration end,
              set = function(_, value)
                db.chatFade.windowFadeInDuration = value
                ChatLinks:UpdateChatFocusFading(ns.Flags.IsEditing)
              end,
            },
            windowFadeOutDuration = {
              type = "range",
              name = "Fade-out duration",
              desc = "Seconds for the chat to reach its fade-out opacity. Zero changes it instantly.",
              order = 10,
              min = 0,
              max = 5,
              step = 0.05,
              disabled = function() return IsLocked() or not db.chatFade.fadeWindow end,
              get = function() return db.chatFade.windowFadeOutDuration end,
              set = function(_, value)
                db.chatFade.windowFadeOutDuration = value
                ChatLinks:UpdateChatFocusFading(ns.Flags.IsEditing)
              end,
            },
            enabled = {
              type = "toggle",
              name = "Fade chat text",
              desc = "Fade older messages after a period of inactivity.",
              order = 1,
              disabled = IsLocked,
              get = function() return db.chatFade.enabled end,
              set = function(_, value)
                db.chatFade.enabled = value
                ChatLinks:UpdateChatFading()
              end,
            },
            idleDelay = {
              type = "range",
              name = "Inactivity timer",
              order = 2,
              min = 5,
              max = 600,
              softMax = 120,
              step = 1,
              disabled = function() return IsLocked() or not db.chatFade.enabled end,
              get = function() return db.chatFade.idleDelay end,
              set = function(_, value)
                db.chatFade.idleDelay = value
                ChatLinks:UpdateChatFading()
              end,
            },
            fadeUndockedTabs = {
              type = "toggle",
              name = "Fade undocked tabs",
              desc = "Show undocked tab text while hovering over the tab or chat window.",
              order = 3,
              disabled = IsLocked,
              get = function() return db.chatFade.fadeUndockedTabs end,
              set = function(_, value)
                db.chatFade.fadeUndockedTabs = value
                ChatLinks:RefreshChatTabs()
              end,
            },
            fadeTabsNoBackdrop = {
              type = "toggle",
              name = "Fade tabs without a background",
              desc = "Show docked tab text on hover when the chat background is transparent.",
              order = 4,
              disabled = IsLocked,
              get = function() return db.chatFade.fadeTabsNoBackdrop end,
              set = function(_, value)
                db.chatFade.fadeTabsNoBackdrop = value
                ChatLinks:RefreshChatTabs()
              end,
            },
          },
        },

        tweaks = {
          type = "group",
          name = "Chat tweaks",
          order = 8,
          args = {
            persistHistory = {
              type = "toggle",
              name = "Persistent chat history",
              order = 1,
              disabled = function()
                return IsLocked()
              end,
              get = function()
                return not not t.persistHistory
              end,
              set = function(_, v)
                t.persistHistory = not not v
                if t.persistHistory then
                  ChatLinks:StartChatHistory()
                else
                  ChatLinks:StopChatHistory()
                end
              end,
            },

            savedLines = {
              type = "range",
              name = "History lines per tab",
              desc = "Maximum saved messages per tab and per whisper conversation. Trade and Services are never saved.",
              order = 3,
              min = 10,
              max = 5000,
              step = 1,
              disabled = function()
                return IsLocked() or t.persistHistory == false
              end,
              get = function()
                return ClampInt(t.savedLines, 10, 5000)
              end,
              set = function(_, value)
                t.savedLines = ClampInt(value, 10, 5000)
                ChatLinks:StartChatHistory()
                ChatLinks:QueueChatVisualRefresh()
              end,
            },

            historyTypes = {
              type = "multiselect",
              name = "History types",
              desc = "Save and restore these chat types. Channels exclude Trade and Services.",
              order = 4,
              values = ChatLinks.ChatHistoryTypes,
              disabled = function()
                return IsLocked() or t.persistHistory == false
              end,
              get = function(_, category)
                return t.historyTypes[category]
              end,
              set = function(_, category, enabled)
                t.historyTypes[category] = enabled
              end,
            },

            scrollMessages = {
              type = "range",
              name = "Mouse wheel lines",
              order = 5,
              min = 1,
              max = 12,
              step = 1,
              disabled = IsLocked,
              get = function()
                return ClampInt(t.scrollMessages, 1, 12)
              end,
              set = function(_, value)
                t.scrollMessages = ClampInt(value, 1, 12)
              end,
            },

            clearHistory = {
              type = "execute",
              name = "Clear saved history",
              order = 6,
              disabled = function()
                return IsLocked() or t.persistHistory == false
              end,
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
          },
        },
      },
    }

    local sections = options.args
    local featureArgs = sections.features.args
    featureArgs.lockedNote = sections.status.args.lockedNote
    featureArgs.lockedNote.order = 0
    featureArgs.timestamps = sections.formatting.args.timestamps
    featureArgs.tsPreset = sections.formatting.args.tsPreset
    featureArgs.timestamps.order, featureArgs.tsPreset.order = 50, 60
    featureArgs.scrollMessages = sections.tweaks.args.scrollMessages
    featureArgs.scrollMessages.order = 70
    sections.tweaks.args.scrollMessages = nil
    sections.tweaks.name, sections.tweaks.inline = "Saved chat history", true
    local style = sections.chatStyle
    style.inline, style.order = true, 10
    style.args.bg.name, style.args.border.name = "Background color", "Border color"
    style.args.borderSize.name = "Border thickness"
    local typography = sections.typography.args
    typography.message.order, typography.tab.order, typography.input.order = 20, 30, 40
    local copy = sections.copyStyle
    local copyArgs = copy.args.appearance.args
    copyArgs.width, copyArgs.height = copy.args.size.args.width, copy.args.size.args.height
    copyArgs.copyHint = copy.args.copyHint
    copyArgs.copyHint.order = 0
    copyArgs.borderSize.name = "Border thickness"
    copy.args, copy.inline, copy.order = copyArgs, true, 10
    local fade = sections.fade.args
    fade.windowDelay.name = "Fade-out delay (seconds)"
    fade.windowFadeInDuration.name = "Fade-in time (seconds)"
    fade.windowFadeOutDuration.name = "Fade-out time (seconds)"
    fade.idleDelay.name = "Inactivity time (seconds)"
    options.childGroups = "tree"
    options.arg = { puiExplicit = true }
    options.args = {
      general = { type = "group", name = "General", order = 10, args = {
        addon = Addon:GetChildAddonControl("PleebUI_Chat"),
        features = { type = "group", name = "Features and formatting", inline = true, order = 10, args = featureArgs },
        history = sections.tweaks,
      } },
      appearance = { type = "group", name = "Appearance", order = 20, args = {
        window = style, message = typography.message, tab = typography.tab, input = typography.input,
      } },
      tools = { type = "group", name = "Copying and fading", order = 30, args = {
        copy = copy,
        windowFade = { type = "group", name = "Window fading", inline = true, order = 20, args = {
          fadeWindow = fade.fadeWindow, windowDelay = fade.windowDelay,
          windowFadeInAlpha = fade.windowFadeInAlpha, windowFadeOutAlpha = fade.windowFadeOutAlpha,
          windowFadeInDuration = fade.windowFadeInDuration, windowFadeOutDuration = fade.windowFadeOutDuration,
        } },
        textFade = { type = "group", name = "Text and tab fading", inline = true, order = 30, args = {
          enabled = fade.enabled, idleDelay = fade.idleDelay,
          fadeUndockedTabs = fade.fadeUndockedTabs, fadeTabsNoBackdrop = fade.fadeTabsNoBackdrop,
        } },
      } },
    }

    return options
  end

  return provider
end

Addon:RegisterOptionsSection("Chat", ChatProvider, 60, "Chat", nil, {
  preview = false,
})
ChatProvider = P:Def("ChatProvider", ChatProvider)
