local _, ns = ...
local PUI_OptionsProfiler = ns.Pleebug:DropIn({})
local Addon = ns.Addon
local ThemeShared = ns.ThemeShared
local RefreshThemeColors = ThemeShared.RefreshThemeColors
local RefreshOptionsTypography = ThemeShared.RefreshOptionsTypography
local COLOR_PRESET_PREVIEW_KEYS = ThemeShared.COLOR_PRESET_PREVIEW_KEYS
local _PUI_ThemeRegistry_SetColorOverride = ThemeShared.ThemeRegistry_SetColorOverride
local Theme = ns.Theme
local CustomRows = ns.OptionsUtil.CustomRows

local function OptionsFontGroup(role, order)
  local defaults = Theme.OptionsFontRoles[role]
  return {
    type = "group", name = "Options text: " .. defaults.name, order = order, inline = true,
    arg = { puiExplicit = true },
    args = {
      defaults = CustomRows:Toggle("defaults", {
        name = "Use defaults",
        order = 1,
        desc = "Restore the curated font, base size, outline, shadow, and rendering for this category. Editing a setting turns this off.",
        read = function() return not (Addon:GetOptionsDB().optionsFonts and Addon:GetOptionsDB().optionsFonts[role]) end,
        write = function(_, value) Theme.SetOptionsFontDefaults(role, value) end,
      }),
      font = CustomRows:Select("font", {
        name = "Font",
        order = 2,
        dialogControl = "LSM30_Font",
        values = Theme.BuildGlobalFontList,
        read = function() return Theme.GetOptionsFontSettings(role).font end,
        write = function(_, value) Theme.SetOptionsFontSetting(role, "font", value) end,
      }),
      size = CustomRows:Range("size", {
        name = "Base size",
        order = 3,
        min = 8,
        max = 32,
        desc = "The overall text size adjustment and any enabled global font size adjustment also apply.",
        arg = { puiRefreshOnRelease = true },
        read = function() return Theme.GetOptionsFontSettings(role).size end,
        write = function(_, value) Theme.SetOptionsFontSetting(role, "size", value) end,
      }),
      outline = CustomRows:Select("outline", {
        name = "Outline",
        order = 4,
        values = { [""] = "None", OUTLINE = "Outline", THICKOUTLINE = "Thick outline" },
        read = function() return Theme.GetOptionsFontSettings(role).outline end,
        write = function(_, value) Theme.SetOptionsFontSetting(role, "outline", value) end,
      }),
      fontSlug = CustomRows:Toggle("fontSlug", {
        name = "SLUG rendering",
        order = 5,
        desc = "Use SLUG rendering for this text category. The all-options toggle takes precedence while enabled.",
        disabled = function() return Addon:GetOptionsDB().optionsFontSlug == true end,
        arg = { puiDisabledReason = "SLUG is enabled for all options text." },
        read = function() return Addon:GetOptionsDB().optionsFontSlug == true or Theme.GetOptionsFontSettings(role).fontSlug == true end,
        write = function(_, value) Theme.SetOptionsFontSetting(role, "fontSlug", value == true) end,
      }),
      shadow = CustomRows:Toggle("shadow", {
        name = "Shadow",
        order = 6,
        read = function() return Theme.GetOptionsFontSettings(role).shadow end,
        write = function(_, value) Theme.SetOptionsFontSetting(role, "shadow", value) end,
      }),
    },
  }
end
OptionsFontGroup = PUI_OptionsProfiler:Def("OptionsFontGroup", OptionsFontGroup)

local _PUI_ThemeRegistry_ResolutionScalePresets = {
  { key = "1080p", value = Addon.FrameScale:GetResolutionScalePreset("1080p"), label = "1080p" },
  { key = "1440p", value = Addon.FrameScale:GetResolutionScalePreset("1440p"), label = "1440p" },
  { key = "4K", value = Addon.FrameScale:GetResolutionScalePreset("4K"), label = "4K" },
}

local function _PUI_ThemeRegistry_GetUIScaleValue()
  return Addon.FrameScale:GetUIScale()
end
_PUI_ThemeRegistry_GetUIScaleValue = PUI_OptionsProfiler:Def("_PUI_ThemeRegistry_GetUIScaleValue", _PUI_ThemeRegistry_GetUIScaleValue)

local function _PUI_ThemeRegistry_FindResolutionScalePresetKey(targetScale)
  for i = 1, #_PUI_ThemeRegistry_ResolutionScalePresets do
    local preset = _PUI_ThemeRegistry_ResolutionScalePresets[i]
    local diff = targetScale - preset.value
    if diff < 0 then
      diff = -diff
    end

    if diff < 0.001 then
      return preset.key, preset.label
    end
  end

  return nil, nil
end
_PUI_ThemeRegistry_FindResolutionScalePresetKey = PUI_OptionsProfiler:Def("_PUI_ThemeRegistry_FindResolutionScalePresetKey", _PUI_ThemeRegistry_FindResolutionScalePresetKey)

local function _PUI_ThemeRegistry_GetUIScaleStatusText()
  local current = _PUI_ThemeRegistry_GetUIScaleValue()
  local recommended = Addon.FrameScale:PixelBestSize()
  local _, presetLabel = _PUI_ThemeRegistry_FindResolutionScalePresetKey(current)

  if presetLabel then
    return string.format("UI scale: %.1f%% (%s)\nRecommended: %.1f%%", current * 100, presetLabel, recommended * 100)
  end

  return string.format("UI scale: %.1f%% (custom)\nRecommended: %.1f%%", current * 100, recommended * 100)
end
_PUI_ThemeRegistry_GetUIScaleStatusText = PUI_OptionsProfiler:Def("_PUI_ThemeRegistry_GetUIScaleStatusText", _PUI_ThemeRegistry_GetUIScaleStatusText)

local function _PUI_ThemeRegistry_KeepUIScale()
  Addon.FrameScale:KeepPreviewUIScale()
  LibStub("AceConfigRegistry-3.0"):NotifyChange("PleebUI")
end
_PUI_ThemeRegistry_KeepUIScale = PUI_OptionsProfiler:Def("_PUI_ThemeRegistry_KeepUIScale", _PUI_ThemeRegistry_KeepUIScale)

local function _PUI_ThemeRegistry_RevertUIScale()
  Addon.FrameScale:CancelPreviewUIScale()
  LibStub("AceConfigRegistry-3.0"):NotifyChange("PleebUI")
end
_PUI_ThemeRegistry_RevertUIScale = PUI_OptionsProfiler:Def("_PUI_ThemeRegistry_RevertUIScale", _PUI_ThemeRegistry_RevertUIScale)

local function _PUI_ThemeRegistry_TryUIScale(scale)
  if InCombatLockdown() then
    Addon:Print("UI scale can't be changed during combat.")
    LibStub("AceConfigRegistry-3.0"):NotifyChange("PleebUI")
    return
  end

  if math.abs(scale - _PUI_ThemeRegistry_GetUIScaleValue()) < 0.0001 then
    return
  end

  Addon.FrameScale:PreviewUIScale(scale)
  Addon:PUI_ConfirmAction({
    title = "Keep this size?",
    text = "The game interface now uses the new UI scale.",
    timeout = 15,
    timeoutText = "Going back to the previous size in %d seconds.",
    yesText = "Keep",
    noText = "Go back",
    onYes = _PUI_ThemeRegistry_KeepUIScale,
    onNo = _PUI_ThemeRegistry_RevertUIScale,
  })
  LibStub("AceConfigRegistry-3.0"):NotifyChange("PleebUI")
end
_PUI_ThemeRegistry_TryUIScale = PUI_OptionsProfiler:Def("_PUI_ThemeRegistry_TryUIScale", _PUI_ThemeRegistry_TryUIScale)

local ThemeColorsProvider
local ThemeFontsProvider
local UIScaleProvider

local function OptionsWindowScaleOption()
  return CustomRows:Range("optionsUIScale", {
    name = "Options window scale",
    desc = "Resizes only the PleebUI options window.",
    order = 1,
    min = Theme.OptionsUIScaleRange.min,
    max = Theme.OptionsUIScaleRange.max,
    step = Theme.OptionsUIScaleRange.step,
    isPercent = true,
    arg = { puiRefreshOnRelease = true },
    read = function() return Theme.GetOptionsUIScale() end,
    write = function(_, value)
      Theme.SetOptionsUIScale(value)
    end,
  })
end
OptionsWindowScaleOption = PUI_OptionsProfiler:Def("OptionsWindowScaleOption", OptionsWindowScaleOption)

local function _PUI_ThemeRegistry_CopyArgsWithoutHeader(args)
  local out = {}

  for key, value in pairs(args) do
    if key ~= "header" then
      out[key] = value
    end
  end

  return out
end
_PUI_ThemeRegistry_CopyArgsWithoutHeader = PUI_OptionsProfiler:Def("_PUI_ThemeRegistry_CopyArgsWithoutHeader", _PUI_ThemeRegistry_CopyArgsWithoutHeader)

local selectedAccessibilityPreset = "default"

local function PresetLuminance(color)
  local function LinearChannel(value)
    if value <= 0.04045 then
      return value / 12.92
    end

    return ((value + 0.055) / 1.055) ^ 2.4
  end
  LinearChannel = PUI_OptionsProfiler:DefCallback("PresetLuminance > LinearChannel", LinearChannel)

  return 0.2126 * LinearChannel(color[1])
    + 0.7152 * LinearChannel(color[2])
    + 0.0722 * LinearChannel(color[3])
end
PresetLuminance = PUI_OptionsProfiler:Def("PresetLuminance", PresetLuminance)

local function PresetTextContrast(preview)
  local text = PresetLuminance(preview.text)
  local background = PresetLuminance(preview.background)

  return (math.max(text, background) + 0.05)
    / (math.min(text, background) + 0.05)
end
PresetTextContrast = PUI_OptionsProfiler:Def("PresetTextContrast", PresetTextContrast)

local function OfferReload(text)
  Addon:PUI_ConfirmAction({
    title = "Reload required",
    text = text .. "\n\nReload the UI now?",
    yesText = "Reload",
    noText = "Later",
    reloadUI = true,
  })
end
OfferReload = PUI_OptionsProfiler:Def("OfferReload", OfferReload)

local function AccessibilityOptionsProvider()
  local provider = {}

  function provider:GetOptions()
    local presetValues = {}
    for i = 1, #Theme.ColorPresetOrder do
      local key = Theme.ColorPresetOrder[i]
      presetValues[key] = Theme.GetColorPresetLabel(key)
    end

    local fonts = ThemeFontsProvider():GetOptions().args
    fonts.puiOptionsFontSize.name = "Options text size"
    fonts.puiOptionsFontSize.desc = "Adjust all options text categories together. At 14, each category uses its configured base size."
    fonts.puiOptionsFontSize.order = 1
    local windowScale = OptionsWindowScaleOption()
    windowScale.order = 2

    local options = {
      type = "group", name = "Accessibility", childGroups = "tab", order = 16,
      args = {
        textSize = {
          type = "group", name = "Text and size", order = 1,
          args = {
            description = {
              type = "description", order = 1,
              name = "These settings are also available in UI Settings. Changes in either page apply to the same current profile settings.",
            },
            optionsWindow = {
              type = "group", name = "Options window", order = 2,
              inline = true, arg = { puiExplicit = true },
              args = {
                textSize = fonts.puiOptionsFontSize,
                scale = windowScale,
              },
            },
            globalText = {
              type = "group", name = "Global text", order = 3,
              inline = true, arg = { puiExplicit = true },
              args = {
                font = fonts.iconTextGlobalFont,
                outline = fonts.iconTextGlobalFlags,
                sizeAdjustment = fonts.fontSizeOffset,
                applyTo = fonts.fontSizeScopes,
              },
            },
          },
        },
        combatReadability = {
          type = "group",
          name = "Combat readability",
          order = 3,
          args = {
            description = {
              type = "description",
              name = "Applies these changes to the current profile:\n\n"
                .. "Unit Frames\n"
                .. "- Larger name, health, and power text\n"
                .. "- Thicker text outlines\n"
                .. "- Shortened health values\n\n"
                .. "Party and Raid\n"
                .. "- Larger unit text\n"
                .. "- Larger buff and debuff icons\n\n"
                .. "Resource Display\n"
                .. "- Larger resource text\n"
                .. "- Stronger borders and backgrounds\n"
                .. "- Thicker text outlines\n\n"
                .. "Custom trackers\n"
                .. "- Larger cooldown, charge, and stack text\n"
                .. "- Thicker text outlines\n\n"
                .. "Undo restores the preset's changes unless you have edited "
                .. "those values afterward. It stays available after a reload.",
              order = 1,
              width = "full",
            },
            apply = {
              type = "execute",
              name = "Apply combat readability",
              order = 2,
              disabled = PUI_OptionsProfiler:DefCallback("AccessibilityOptionsProvider > provider.GetOptions > disabled", function()
                return _G.InCombatLockdown()
              end),
              func = PUI_OptionsProfiler:DefCallback("AccessibilityOptionsProvider > provider.GetOptions > func", function()
                Addon:ApplyCombatReadabilityPreset()
                ns.OptionsLifecycle.RefreshModel({ "Accessibility" })
              end),
            },
            undo = {
              type = "execute",
              name = "Undo combat readability",
              order = 3,
              disabled = PUI_OptionsProfiler:DefCallback("AccessibilityOptionsProvider > provider.GetOptions > disabled #2", function()
                return _G.InCombatLockdown()
                  or not Addon:CanUndoCombatReadabilityPreset()
              end),
              func = PUI_OptionsProfiler:DefCallback("AccessibilityOptionsProvider > provider.GetOptions > func #2", function()
                Addon:UndoCombatReadabilityPreset()
              end),
            },
          },
        },
        controls = {
          type = "group", name = "Controls and motion", order = 4,
          args = {
            keyboardNavigation = CustomRows:Toggle("keyboardNavigation", {
              name = "Keyboard navigation",
              order = 1,
              desc = "Use Tab, arrow keys, and Enter to navigate options and dialogs. Mouse clicks clear navigation focus. Keyboard Edit Mode keeps its own preference.",
              read = ns.KeyboardNavigation.IsEnabled,
              write = function(_, enabled) ns.KeyboardNavigation.SetEnabled(enabled) end,
            }),
            keyboardMovement = CustomRows:Toggle("keyboardMovement", {
              name = "Keyboard movement in Edit Mode",
              order = 2,
              desc = "Prefer keyboard movement when opening Edit Mode with /pe. Use /pek to open keyboard Edit Mode for one session.",
              read = function() return ns.FrameUtil._GetEditModeDB().keyboardMoveEnabled == true end,
              write = function(_, enabled) ns.FrameUtil.SetKeyboardMovementEnabled(enabled) end,
            }),
            help = {
              type = "execute", name = "Keyboard help", order = 3,
              func = PUI_OptionsProfiler:DefCallback("AccessibilityOptionsProvider > provider.GetOptions > func #3", function() ns.KeyboardNavigation.ToggleHelp(Addon._OptionsWindow) end),
            },
            editModeGuide = {
              type = "execute", name = "Edit Mode guide", order = 4,
              desc = "Learn mouse or keyboard controls for /pui and /pe.",
              disabled = InCombatLockdown,
              func = PUI_OptionsProfiler:DefCallback("AccessibilityOptionsProvider > provider.GetOptions > func #4", function() Addon:ShowEditModeGuide() end),
            },
          },
        },
      },
    }
    options.args.colors = {
      type = "group",
      name = "Color presets",
      order = 2,
      args = {
        description = {
          type = "description",
          name = "Preview a color palette, then apply it. The selected colors affect the current profile.",
          order = 1,
          width = "full",
        },
        selected = CustomRows:Select("selected", {
          name = "Color preset",
          order = 2,
          values = presetValues,
          read = function() return selectedAccessibilityPreset end,
          write = function(_, key)
            selectedAccessibilityPreset = key
            ns.OptionsLifecycle.RefreshModel({ "Accessibility" })
          end,
        }),
        sample = {
          type = "description",
          dialogControl = "PUI_PalettePreview",
          name = PUI_OptionsProfiler:DefCallback("AccessibilityOptionsProvider > provider.GetOptions > name", function() return selectedAccessibilityPreset end),
          order = 3,
          width = "full",
        },
        contrast = {
          type = "description",
          name = PUI_OptionsProfiler:DefCallback("AccessibilityOptionsProvider > provider.GetOptions > name #2", function()
            local definition = Theme.GetColorPresetDefinition(selectedAccessibilityPreset)
            local preview = Theme.GetColorPresetPreviewColors(selectedAccessibilityPreset)
            return string.format("%s. Text/background contrast: %.2f:1",
              definition.description, PresetTextContrast(preview))
          end),
          order = 4,
          width = "full",
        },
        apply = {
          type = "execute",
          name = "Apply selected preset",
          order = 7,
          func = PUI_OptionsProfiler:DefCallback("AccessibilityOptionsProvider > provider.GetOptions > func #5", function()
            Theme.ApplyColorPreset(selectedAccessibilityPreset)
            ns.OptionsLifecycle.RefreshModel({ "Accessibility" })
          end),
        },
        undo = {
          type = "execute",
          name = "Undo color preset",
          desc = "Brings back the colors you had before the preset. Colors you changed afterward stay.",
          order = 7.5,
          disabled = PUI_OptionsProfiler:DefCallback("AccessibilityOptionsProvider > provider.GetOptions > disabled #3", function()
            return not Theme.CanUndoColorPreset()
          end),
          func = PUI_OptionsProfiler:DefCallback("AccessibilityOptionsProvider > provider.GetOptions > func #6", function()
            Theme.UndoColorPreset()
            ns.OptionsLifecycle.RefreshModel({ "Accessibility" })
          end),
        },
        guidance = {
          type = "description",
          name = "WCAG AA uses 4.5:1 for normal text and 3:1 for large text. The displayed ratio measures the preset text and background colors only; inspect the actual controls as well.",
          order = 8,
          width = "full",
        },
        colorblindDispelColors = CustomRows:Toggle("colorblindDispelColors", {
          name = "Colorblind-friendly dispel colors",
          order = 9,
          desc = "Use magic, curse, disease, poison, and bleed colors that are easier to tell apart on unit frames and your own debuffs. Works with any color preset. Changes after a reload.",
          read = function() return Addon:GetOptionsDB().colorblindDispelColors == true end,
          write = function(_, enabled)
            Addon:GetOptionsDB().colorblindDispelColors = enabled == true
            OfferReload("Dispel colors change after a reload.")
          end,
        }),
      },
    }

    options.args.screenEffects = {
      type = "group", name = "Screen effects", order = 5,
      args = { effects = ns.QualityAPI.BuildScreenEffectsOptions() },
    }

    local controls = options.args.controls.args
    controls.largerPointerTargets = CustomRows:Toggle("largerPointerTargets", {
      name = "Larger pointer targets",
      order = 5,
      desc = "Make small options controls easier to click. Expands controls and spacing while keeping small icons compact.",
      read = function() return Addon:GetOptionsDB().largerPointerTargets == true end,
      write = function(_, enabled)
        Addon:GetOptionsDB().largerPointerTargets = enabled == true
        Addon:RefreshOptionsTheme()
        ns.OptionsLifecycle.RefreshModel()
      end,
    })

    controls.animateOptions = CustomRows:Toggle("animateOptions", {
      name = "Animate options",
      order = 6,
      desc = "Fade in the options window, pages, and dropdowns, and soften navigation highlights.",
      read = ns.OptionsMotion.IsEnabled,
      write = function(_, enabled) ns.OptionsMotion.SetEnabled(enabled) end,
    })

    controls.calmGlows = CustomRows:Toggle("calmGlows", {
      name = "Calmer glows",
      order = 7,
      desc = "Show PleebUI's glows without pulsing or movement. They still appear at the same moments. Changes after a reload.",
      read = function() return Addon:GetOptionsDB().calmGlows == true end,
      write = function(_, enabled)
        Addon:GetOptionsDB().calmGlows = enabled == true
        OfferReload("Glows change after a reload.")
      end,
    })

    return options
  end
  provider.GetOptions = PUI_OptionsProfiler:DefCallback("AccessibilityOptionsProvider > provider.GetOptions", provider.GetOptions)

  return provider
end
AccessibilityOptionsProvider = PUI_OptionsProfiler:Def("AccessibilityOptionsProvider", AccessibilityOptionsProvider)

local function UIThemeOptionsProvider()
  local provider = {}

  function provider:GetOptions()
    local colorOptions = ThemeColorsProvider():GetOptions()
    local fontOptions = ThemeFontsProvider():GetOptions()

    local options = {
      type = "group",
      name = "UI Settings",
      order = 15,
      args = {
        themeColors = {
          type = "group",
          name = colorOptions.name,
          order = 1,
          inline = true,
          args = _PUI_ThemeRegistry_CopyArgsWithoutHeader(colorOptions.args),
        },
        fonts = {
          type = "group",
          name = fontOptions.name,
          order = 2,
          inline = true,
          args = _PUI_ThemeRegistry_CopyArgsWithoutHeader(fontOptions.args),
        },
        optionsLayout = {
          type = "group",
          name = "Options layout",
          order = 4,
          inline = true,
          args = {
            optionsUIScale = OptionsWindowScaleOption(),
            optionsWidgetColumns = CustomRows:Select("optionsWidgetColumns", {
              name = "Columns",
              order = 3,
              desc = "How many settings to show side by side. Automatic picks what fits. A narrow page shows fewer than you choose, so sliders stay usable.",
              arg = { puiShowsColumnFit = true },
              values = function()
                local values = { auto = "Automatic" }
                local fitting = ns.OptionsUI.State.fittingColumns or 5
                for columns = 1, 5 do
                  local label = columns == 1 and "1 column" or columns .. " columns"
                  if columns > fitting then
                    label = label .. (fitting == 1 and " (1 fits here)" or " (" .. fitting .. " fit here)")
                  end
                  values[columns] = label
                end
                return values
              end,
              read = function() return Theme.GetConfiguredOptionsWidgetColumns() end,
              write = function(_, value)
                Theme.SetOptionsWidgetColumns(value)

                local activePath = ns._PUIActiveOptionsPath
                local activeRoot = type(activePath) == "table" and activePath[1] or nil
                Addon:NotifyOptionsTreeChanged(activeRoot, activePath)
              end,
            }),
            widgetRowBackgrounds = CustomRows:Toggle("widgetRowBackgrounds", {
              name = "Show widget backgrounds",
              desc = "Show alternating shaded boxes behind option controls.",
              order = 3,
              read = function() return Theme.GetWidgetRowBackgroundsEnabled() end,
              write = function(_, value)
                Theme.SetWidgetRowBackgroundsEnabled(value)
              end,
            }),
          },
        },
      },
    }

    local layout = options.args.optionsLayout
    local layoutArgs = layout.args
    local fonts = options.args.fonts.args

    layout.name = "Options appearance (current profile)"
    layout.order = 5

    layoutArgs.puiOptionsFontSize = fonts.puiOptionsFontSize
    layoutArgs.puiOptionsFontSize.name = "Options font size"
    layoutArgs.puiOptionsFontSize.order = 2
    layoutArgs.puiOptionsFontSize.desc =
      "Changes text in the PleebUI options window, not text across the game."
    fonts.puiOptionsFontSize = nil

    layoutArgs.optionsUIScale.name = "Options window scale"
    layoutArgs.optionsUIScale.desc =
      "Resizes only the PleebUI options window."
    layoutArgs.widgetRowBackgrounds.name = "Shaded backgrounds"
    layoutArgs.widgetRowBackgrounds.order = 4
    options.args.themeColors.order = 2
    options.args.fonts.name = "Fonts and global text (current profile)"
    options.args.fonts.order = 3

    local sections = options.args
    local fonts = sections.fonts.args
    local optionsText = sections.optionsLayout.args.puiOptionsFontSize
    sections.optionsLayout.args.puiOptionsFontSize = nil
    optionsText.name = "Font size"
    sections.fonts.args = {
      font = fonts.iconTextGlobalFont,
      outline = fonts.iconTextGlobalFlags,
      fontSlug = CustomRows:Toggle("fontSlug", {
        name = "SLUG rendering: runtime text",
        order = 30,
        desc = "Use SLUG for all text styled by PleebUI outside options, including custom fonts. Turning this off preserves individual SLUG settings.",
        read = function() return Addon:GetMediaDB().runtimeFontSlug == true end,
        write = function(_, enabled)
          Addon:GetMediaDB().runtimeFontSlug = enabled == true
          Addon:RefreshIconFonts()
        end,
      }),
      fontSizeOffset = fonts.fontSizeOffset,
      applyTo = fonts.fontSizeScopes,
    }
    sections.fonts.args.font.name, sections.fonts.args.font.order = "Font", 10
    sections.fonts.args.outline.name, sections.fonts.args.outline.order = "Outline", 20
    sections.fonts.args.fontSizeOffset.name, sections.fonts.args.fontSizeOffset.order = "Font size adjustment", 70
    sections.fonts.args.applyTo.order = 80
    sections.optionsLayout.name = "Layout and appearance"
    sections.optionsLayout.order = 20
    local window = sections.optionsLayout.args
    local scaleOptions = UIScaleProvider():GetOptions()
    sections.optionsLayout.args = {
      uiScale = {
        type = "group", name = scaleOptions.name, order = 1, inline = true,
        arg = { puiExplicit = true },
        args = _PUI_ThemeRegistry_CopyArgsWithoutHeader(scaleOptions.args),
      },
      setup = {
        type = "group",
        name = "Getting started",
        order = 30,
        inline = true,
        args = {
          description = {
            type = "description",
            name = "Run the setup wizard again.",
            order = 1,
          },
          run = {
            type = "execute",
            name = "Run setup wizard",
            order = 2,
            func = PUI_OptionsProfiler:DefCallback("UIThemeOptionsProvider > provider.GetOptions > func", function()
              Addon:ShowInstallWizard(true)
            end),
          },
        },
      },
      window = { type = "group", name = "Options window", order = 10, inline = true, arg = { puiExplicit = true }, args = window },
      colors = sections.themeColors,
    }
    local minWidth, minHeight, maxWidth, maxHeight = Addon:GetOptionsWindowResizeBounds()
    local _, _, _, _, maxX, maxY = Addon:GetOptionsWindowGeometry()
    sections.optionsLayout.args.windowGeometry = {
      type = "group", name = "Window size and position (all profiles)", order = 15, inline = true,
      arg = { puiExplicit = true },
      args = {
        width = CustomRows:Range("width", {
          name = "Width",
          order = 1,
          min = minWidth,
          max = maxWidth,
          arg = { puiRefreshOnRelease = true, puiStableDrag = true, puiLivePreview = PUI_OptionsProfiler:DefCallback("UIThemeOptionsProvider > provider.GetOptions > puiLivePreview", function(value)
            if value ~= nil then Addon:PreviewOptionsWindowSize(value) end
          end) },
          read = function() return Addon:GetOptionsWindowGeometry() end,
          write = function(_, value) Addon:SetOptionsWindowGeometry(value) end,
        }),
        height = CustomRows:Range("height", {
          name = "Height",
          order = 2,
          min = minHeight,
          max = maxHeight,
          arg = { puiRefreshOnRelease = true, puiStableDrag = true, puiLivePreview = PUI_OptionsProfiler:DefCallback("UIThemeOptionsProvider > provider.GetOptions > puiLivePreview #2", function(value)
            if value ~= nil then Addon:PreviewOptionsWindowSize(nil, value) end
          end) },
          read = function() local _, height = Addon:GetOptionsWindowGeometry(); return height end,
          write = function(_, value) Addon:SetOptionsWindowGeometry(nil, value) end,
        }),
        x = CustomRows:Range("x", {
          name = "Horizontal position",
          order = 3,
          min = -maxX,
          max = maxX,
          desc = "Offset from the screen center. Positive values move right.",
          arg = { puiRefreshOnRelease = true },
          read = function() local _, _, x = Addon:GetOptionsWindowGeometry(); return x end,
          write = function(_, value) Addon:SetOptionsWindowGeometry(nil, nil, value) end,
        }),
        y = CustomRows:Range("y", {
          name = "Vertical position",
          order = 4,
          min = -maxY,
          max = maxY,
          desc = "Offset from the screen center. Positive values move up.",
          arg = { puiRefreshOnRelease = true },
          read = function() local _, _, _, y = Addon:GetOptionsWindowGeometry(); return y end,
          write = function(_, value) Addon:SetOptionsWindowGeometry(nil, nil, nil, value) end,
        }),
        center = {
          type = "execute", name = "Center window", order = 5,
          func = PUI_OptionsProfiler:DefCallback("UIThemeOptionsProvider > provider.GetOptions > func #2", function() Addon:SetOptionsWindowGeometry(nil, nil, 0, 0) end),
        },
      },
    }
    optionsText.name = "Overall text size"
    optionsText.desc = "Scale all options text categories together. At 14, each category uses its configured base size."
    window.optionsUIScale.name = "Scale"
    sections.themeColors.name, sections.themeColors.order = "Colors", 20
    sections.fonts.name, sections.fonts.order = "Global text", 30
    options.childGroups = "tab"
    options.args = {
      layout = sections.optionsLayout,
      text = { type = "group", name = "Text", order = 30, args = {
        global = sections.fonts,
        options = { type = "group", name = "Options text", order = 35, inline = true,
          arg = { puiExplicit = true }, args = {
            size = optionsText,
            fontSlug = CustomRows:Toggle("fontSlug", {
              name = "SLUG rendering: all options text",
              order = 20,
              desc = "Use SLUG for every options text category. Turning this off restores each category's rendering setting.",
              read = function() return Addon:GetOptionsDB().optionsFontSlug == true end,
              write = function(_, enabled)
                Addon:GetOptionsDB().optionsFontSlug = enabled == true
                RefreshOptionsTypography()
              end,
            }),
          },
        },
      } },
    }
    options.args.layout.inline = nil
    for index, role in ipairs(Theme.OptionsFontRoleOrder) do
      options.args.text.args["font_" .. role] = OptionsFontGroup(role, 40 + index)
    end
    options.args.text.args.resetOptionsFonts = {
      type = "execute", name = "Reset all options text", order = 50,
      func = PUI_OptionsProfiler:DefCallback("UIThemeOptionsProvider > provider.GetOptions > func #3", function()
        local optionsDB = Addon:GetOptionsDB()
        optionsDB.optionsFonts = nil
        optionsDB.optionsFontSlug = false
        optionsDB.puiOptionsFontSize = 14
        RefreshOptionsTypography()
      end),
    }
    return options
  end
  provider.GetOptions = PUI_OptionsProfiler:DefCallback("UIThemeOptionsProvider > provider.GetOptions", provider.GetOptions)

  return provider
end
UIThemeOptionsProvider = PUI_OptionsProfiler:Def("UIThemeOptionsProvider", UIThemeOptionsProvider)

local PUI_THEME_COLOR_OPTIONS = {
  {
    key = "backgroundColor",
    name = "Background",
    desc = "Main color for PleebUI windows, panels, cards, and preview surfaces.\n\nAffects: the /pui window, page sections and headers, preview areas, dialogs, onboarding, Test Mode panels, Character and Inspect panels, Unit Frame preview and quick-settings panels, Cooldown Manager previews, PRD themed backgrounds, and Damage Meter windows.",
  },
  {
    key = "controlBgColor",
    name = "Control background",
    desc = "Background for interactive controls.\n\nAffects: navigation buttons, tabs, tree entries, buttons, checkboxes, dropdowns, text boxes, sliders, scrollbars, chat input, preview controls, and similar clickable elements.",
  },
  {
    key = "accentColor",
    name = "Accent",
    desc = "Highlight for active and interactive states.\n\nAffects: selected and hovered navigation, tabs and tree entries, checked boxes, slider thumbs, dropdown arrows, drag and resize handles, preview selections, progress indicators, Character and Inspect highlights, Damage Meter selections, and other active-state highlights.",
  },
  {
    key = "borderColor",
    name = "Border",
    desc = "Decorative outline color for windows, panels, tabs, tree entries, dialogs, previews, and icon borders. Interactive controls use Control border.",
  },
  {
    key = "controlBorderColor",
    name = "Control border",
    desc = "Border color for inputs, dropdowns, sliders, buttons, and scrollbars. Separate from decorative window borders.",
  },
  {
    key = "textColor",
    name = "Text",
    desc = "Default color for PleebUI interface text.\n\nAffects: labels, navigation, tabs, trees, controls, descriptions, dialogs, Character and Inspect text, Test Mode, previews, Damage Meter text, Player Buff stack and duration text, and other themed UI text.",
  },
}

local function PUI_ThemeColorOption(key, name, description, order)
  return CustomRows:Color(key, {
    name = name,
    desc = description,
    descStyle = "tooltip",
    order = order,
    read = function() return Theme.GetColors()[COLOR_PRESET_PREVIEW_KEYS[key]] end,
    write = function(_, color) _PUI_ThemeRegistry_SetColorOverride(key, unpack(color)) end,
  })
end
PUI_ThemeColorOption = PUI_OptionsProfiler:Def("PUI_ThemeColorOption", PUI_ThemeColorOption)

ThemeColorsProvider = PUI_OptionsProfiler:Def("ThemeColorsProvider", function()
  local provider = {}

  function provider:GetOptions()
    local args = {
      header = {
        type = "header",
        name = "Colors",
        order = 1,
      },
    }

    for i = 1, #PUI_THEME_COLOR_OPTIONS do
      local definition = PUI_THEME_COLOR_OPTIONS[i]
      args[definition.key] = PUI_ThemeColorOption(
        definition.key,
        definition.name,
        definition.desc,
        i + 1
      )
    end

    args.resetAllColors = {
      type = "execute",
      name = "Reset colors",
      order = #PUI_THEME_COLOR_OPTIONS + 2,
      confirm = PUI_OptionsProfiler:DefCallback("ThemeColorsProvider > provider.GetOptions > confirm", function()
        return "Reset all color overrides to default skin colors?"
      end),
      func = PUI_OptionsProfiler:DefCallback("ThemeColorsProvider > provider.GetOptions > func", function()
        local skinDB = Addon:GetOptionsDB().skin

        for i = 1, #PUI_THEME_COLOR_OPTIONS do
          skinDB[PUI_THEME_COLOR_OPTIONS[i].key] = nil
        end

        Theme.InvalidateColors()
        RefreshThemeColors()
      end),
    }

    return {
      type = "group",
      name = "Colors",
      order = 22,
      args = args,
    }
  end
  provider.GetOptions = PUI_OptionsProfiler:DefCallback("ThemeColorsProvider > provider.GetOptions", provider.GetOptions)

  return provider
end)

ThemeFontsProvider = PUI_OptionsProfiler:Def("ThemeFontsProvider", function()
  local provider = {}

  function provider:GetOptions()
    local scopes = {
      all = CustomRows:Toggle("all", {
        name = "All PleebUI",
        order = 1,
        width = "full",
        read = function() return Theme.GetAllFontSizeScopes() end,
        write = function(_, value) Theme.SetAllFontSizeScopes(value) end,
      }),
    }
    for index, definition in ipairs(Theme.FontSizeScopes) do
      local scope = definition.key
      scopes[scope] = CustomRows:Toggle(scope, {
        name = definition.label,
        order = index + 1,
        width = 0.5,
        read = function() return Theme.GetFontSizeScope(scope) end,
        write = function(_, value) Theme.SetFontSizeScope(scope, value) end,
      })
    end

    return {
      type = "group",
      name = "Fonts",
      order = 23,
      args = {
        header = {
          type = "header",
          name = "Fonts",
          order = 1,
        },
        iconTextGlobalFont = CustomRows:Select("iconTextGlobalFont", {
          dialogControl = "LSM30_Font",
          name = "Global font",
          order = 2,
          values = function()
            return Theme.BuildGlobalFontList()
          end,
          read = function() return Theme.GetGlobalUIFont() end,
          write = function(_, value)
            Theme.SetGlobalUIFont(value)
          end,
        }),
        iconTextGlobalFlags = CustomRows:Select("iconTextGlobalFlags", {
          name = "Global outline",
          order = 3,
          values = function()
            return Theme.GetOutlineList()
          end,
          read = function() return Theme.GetGlobalUIOutline() end,
          write = function(_, value)
            Theme.SetGlobalUIOutline(value)
          end,
        }),
        fontSizeOffset = CustomRows:Range("fontSizeOffset", {
          name = "Global font size adjustment",
          desc = "Adds or removes text size in the selected PleebUI areas of the current profile. When Options is selected, this adjustment is added to the options text size.",
          order = 4,
          min = Theme.FontSizeOffsetRange.min,
          max = Theme.FontSizeOffsetRange.max,
          step = Theme.FontSizeOffsetRange.step,
          arg = { puiRefreshOnRelease = true },
          read = function() return Theme.GetFontSizeOffset() end,
          write = function(_, value)
            Theme.SetFontSizeOffset(value)
          end,
        }),
        fontSizeScopes = {
          type = "group",
          name = "Apply to",
          order = 5,
          inline = true,
          args = scopes,
        },
        puiOptionsFontSize = CustomRows:Range("puiOptionsFontSize", {
          name = "Options font size",
          order = 6,
          min = Theme.OptionsFontSizeRange.min,
          max = Theme.OptionsFontSizeRange.max,
          step = Theme.OptionsFontSizeRange.step,
          read = function() return Theme.GetOptionsFontSize() end,
          write = function(_, value)
            Theme.SetOptionsFontSize(value)
          end,
        }),
      },
    }
  end
  provider.GetOptions = PUI_OptionsProfiler:DefCallback("ThemeFontsProvider > provider.GetOptions", provider.GetOptions)

  return provider
end)

UIScaleProvider = PUI_OptionsProfiler:Def("UIScaleProvider", function()
  local provider = {}

  function provider:GetOptions()
    return {
      type = "group",
      name = "UI Scale",
      order = 24,
      args = {
        header = {
          type = "header",
          name = "UI Scale",
          order = 1,
        },
        scaleInfo = {
          type = "description",
          name = PUI_OptionsProfiler:DefCallback("UIScaleProvider > provider.GetOptions > name", function()
            return _PUI_ThemeRegistry_GetUIScaleStatusText()
          end),
          order = 2,
          fontSize = "medium",
        },
        UIScale = CustomRows:Range("UIScale", {
          name = "UI scale (all characters)",
          desc = "Changes the scale of the whole game interface. This setting applies across characters, not just the current profile.",
          order = 3,
          min = 0.35,
          max = 1.15,
          bigStep = 0.01,
          step = 0.000000000000001,
          isPercent = true,
          arg = { puiRefreshOnRelease = true },
          read = function() return _PUI_ThemeRegistry_GetUIScaleValue() end,
          write = function(_, value)
            _PUI_ThemeRegistry_TryUIScale(value)
          end,
        }),
        Scale1080p = {
          type = "execute",
          name = "1080p",
          order = 4,

          func = PUI_OptionsProfiler:DefCallback("UIScaleProvider > provider.GetOptions > func", function()
            _PUI_ThemeRegistry_TryUIScale(Addon.FrameScale:GetResolutionScalePreset("1080p"))
          end),
        },
        Scale1440p = {
          type = "execute",
          name = "1440p",
          order = 5,

          func = PUI_OptionsProfiler:DefCallback("UIScaleProvider > provider.GetOptions > func #2", function()
            _PUI_ThemeRegistry_TryUIScale(Addon.FrameScale:GetResolutionScalePreset("1440p"))
          end),
        },
        Scale4K = {
          type = "execute",
          name = "4K",
          order = 6,

          func = PUI_OptionsProfiler:DefCallback("UIScaleProvider > provider.GetOptions > func #3", function()
            _PUI_ThemeRegistry_TryUIScale(Addon.FrameScale:GetResolutionScalePreset("4K"))
          end),
        },
        ScaleAuto = {
          type = "execute",
          name = "Automatic",
          order = 7,

          func = PUI_OptionsProfiler:DefCallback("UIScaleProvider > provider.GetOptions > func #4", function()
            _PUI_ThemeRegistry_TryUIScale(Addon.FrameScale:PixelBestSize())
          end),
        },
      },
    }
  end
  provider.GetOptions = PUI_OptionsProfiler:DefCallback("UIScaleProvider > provider.GetOptions", provider.GetOptions)

  return provider
end)

Addon:RegisterOptionsSection("UITheme", UIThemeOptionsProvider, 15, "UI Settings", nil, {
  preview = false,
})

Addon:RegisterOptionsSection("Accessibility", AccessibilityOptionsProvider, 16, "Accessibility", nil, {
  preview = false,
  navSection = "General",
  navDescription = "Text size, color presets, readability, screen effects, and navigation.",
  pageDescription = "Adjust text, size, colors, controls, and keyboard navigation for the current profile.",
})
