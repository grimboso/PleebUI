
local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local Addon  = ns.Addon
local Core = ns.ActionBarsCore
local OptionsUtil = ns.OptionsUtil
local InCombatLockdown = InCombatLockdown
local UnitHasVehicleUI = UnitHasVehicleUI

local ActionBarsConfigDebug = {}
local P = select(1, ns.Pleebug:DropIn(ActionBarsConfigDebug))

local FLYOUT_DIRECTION_VALUES = {
  UP = "Up",
  DOWN = "Down",
  LEFT = "Left",
  RIGHT = "Right",
}

local TOOLTIP_MODE_VALUES = {
  enabled = "Always",
  nocombat = "Out of combat",
  disabled = "Never",
}

local SKIN_OPTION_METHODS = { toggle = "Toggle", range = "Range", color = "Color" }

local function ActionBarsOptionsProvider(Addon)
  local provider = {}

  -- A scope is the shared page or one bar. Every appearance setting on its pages is built from Core.SKIN_FIELDS.
  local function CreateScope(db, barKey)
    if not barKey then
      return { skin = db.skin, skinKey = "shared" }
    end

    db.overrides[barKey] = db.overrides[barKey] or {}
    local override = db.overrides[barKey]
    override.skin = override.skin or {}
    return {
      barKey = barKey,
      skinKey = barKey,
      skin = override.skin,
      override = override,
      disabled = function() return override.useCustom ~= true end,
    }
  end

  local function MarkDirty(scope, flags)
    if scope.barKey then
      flags = { bars = { [scope.barKey] = flags } }
    end
    Core:InvalidateCaches(flags)
    if flags.bars then
      for barKey, barFlags in pairs(flags.bars) do
        Core:InvalidateBarCache(barKey, barFlags)
      end
    end
    Addon:ApplyOptionsChange("ActionBars", flags)
  end

  -- Options for one table of saved settings. Their refresh field holds the flags for MarkDirty.
  local function NewRows(scope, settings)
    return OptionsUtil.NewBuilder({
      Get = function() return settings end,
      Changed = function(flags) MarkDirty(scope, flags) end,
    })
  end

  local function BuildSkinOption(scope, field, order, disabled)
    local definition = Core.SKIN_FIELDS[field]
    local minimum, maximum = Core:GetSkinFieldRange(field, scope.barKey)
    local rows = NewRows(scope, scope.skin)
    return rows[SKIN_OPTION_METHODS[definition.type]](rows, field, {
      name = definition.name,
      desc = not scope.barKey and definition.sharedDesc or definition.desc,
      min = minimum,
      max = maximum,
      step = definition.step,
      isPercent = definition.isPercent,
      order = order,
      disabled = disabled or scope.disabled,
      refresh = false,
      read = function() return Core:GetBarSkin(scope.skinKey)[field] end,
      write = function(skin, value)
        skin[field] = value
        local flags = CopyTable(definition.flags)
        if field == "showCooldownText" and not scope.barKey then
          Core:GetDB().countdownForCooldowns = value
          flags.countdown = true
        end
        MarkDirty(scope, flags)
      end,
    })
  end

  local function BuildTextGroup(scope, role, name, order)
    local faceField = role .. "FontFace"
    local globalField = role .. "UseGlobalFont"
    local outlineField = role .. "FontOutline"
    local colorField = role .. "FontColor"
    local visibleField = Core.TEXT_VISIBILITY_FIELDS[role]
    local skin = scope.skin
    local base = Core:GetDB().skin

    -- Unset fonts, outlines and colors have a meaning of their own, so these read the saved values.
    local function GetSaved(field)
      if not scope.override or scope.override.useCustom == true then
        local value = skin[field]
        if value ~= nil then
          return value
        end
      end
      return base[field]
    end

    local function GetSavedOutline()
      local usesOwnSkin = not scope.override or scope.override.useCustom == true
      return usesOwnSkin and ns.Theme.ReadOutline(skin, outlineField) or ns.Theme.ReadOutline(base, outlineField)
    end

    local function StyleDisabled()
      return scope.disabled and scope.disabled() or GetSaved(visibleField) == false
    end

    local fontFlags = { text = { [role] = { font = true } } }
    local rows = NewRows(scope, skin)
    local font = rows:FontRows({ font = faceField, global = globalField, outline = outlineField }, {
      order = 10, disabled = StyleDisabled, refresh = fontFlags,
      Read = function(_, field) return GetSaved(field) end,
      ReadOutline = GetSavedOutline,
    })
    font.outline.order = 30

    local showText = BuildSkinOption(scope, visibleField, 5)
    if role == "cooldown" and not scope.barKey then
      showText.desc = "Show cooldown numbers on action buttons and turn on WoW's cooldown numbers."
    end

    return {
      type = "group",
      name = name,
      inline = true,
      order = order,
      disabled = scope.disabled,
      args = {
        showText = showText,
        useGlobalFont = font.useGlobalFont,
        fontFace = font.font,
        fontSize = BuildSkinOption(scope, role .. "FontSize", 20, StyleDisabled),
        fontOutline = font.outline,
        fontColor = rows:Color(colorField, {
          name = "Text color",
          order = 40,
          disabled = StyleDisabled,
          refresh = fontFlags,
          read = function() return GetSaved(colorField) or base.fontColor end,
        }),
      },
    }
  end

  local function BuildPendingCombatStatus()
    return {
      type = "description",
      name = "Applies after combat — action-bar changes are waiting for combat to end.",
      order = 1,
      hidden = function()
        return not (
          InCombatLockdown()
          and Core.combatFlushRegistered == true
          and next(Core.pendingRefreshFlags) ~= nil
        )
      end,
    }
  end

  local function BuildLayoutPage(scope)
    local isStandard = scope.barKey ~= "pet" and scope.barKey ~= "stance"
    local buttons = {
      pendingCombatStatus = BuildPendingCombatStatus(),
      iconSize = BuildSkinOption(scope, "iconSize", 10),
      iconSpacing = BuildSkinOption(scope, "iconSpacing", 20),
    }
    if scope.barKey ~= "stance" then
      buttons.iconsPerRow = BuildSkinOption(scope, "iconsPerRow", 30)
    end
    if isStandard then
      buttons.iconsPerBar = BuildSkinOption(scope, "iconsPerBar", 40)
    end

    local function BackdropDisabled()
      return scope.disabled and scope.disabled()
        or not Core:GetBarSkin(scope.skinKey).showBarBackground
    end

    return {
      type = "group",
      name = "Layout and appearance",
      order = 20,
      arg = { puiExplicit = true },
      args = {
        arrangement = {
          type = "group",
          name = "Buttons",
          inline = true,
          order = 10,
          args = buttons,
        },
        buttonAppearance = {
          type = "group",
          name = "Button border",
          inline = true,
          order = 20,
          args = {
            borderSize = BuildSkinOption(scope, "borderSize", 10),
            borderColor = BuildSkinOption(scope, "borderColor", 20),
          },
        },
        barBackdrop = {
          type = "group",
          name = "Bar backdrop",
          inline = true,
          order = 30,
          args = {
            showBarBackground = BuildSkinOption(scope, "showBarBackground", 10),
            frameBgColor = BuildSkinOption(scope, "frameBgColor", 20, BackdropDisabled),
            frameBorderSize = BuildSkinOption(scope, "frameBorderSize", 30, BackdropDisabled),
            frameBorderColor = BuildSkinOption(scope, "frameBorderColor", 40, BackdropDisabled),
          },
        },
      },
    }
  end

  local function BuildFadeArgs(scope)
    local function FadeDisabled()
      return scope.disabled and scope.disabled()
        or not Core:GetBarSkin(scope.skinKey).fadeOutEnabled
    end

    return {
      alpha = BuildSkinOption(scope, "alpha", 10),
      fadeOutEnabled = BuildSkinOption(scope, "fadeOutEnabled", 20),
      fadeOutAlpha = BuildSkinOption(scope, "fadeOutAlpha", 30, FadeDisabled),
      fadeOutDuration = BuildSkinOption(scope, "fadeOutDuration", 40, FadeDisabled),
    }
  end

  local function BuildTextPage(scope, order)
    local args = {
      pendingCombatStatus = BuildPendingCombatStatus(),
      hotkey = BuildTextGroup(scope, "hotkey", "Keybinds", 10),
      cooldown = BuildTextGroup(scope, "cooldown", "Countdown", 40),
    }
    if scope.barKey ~= "pet" and scope.barKey ~= "stance" then
      args.macro = BuildTextGroup(scope, "macro", "Macro name", 20)
      args.charge = BuildTextGroup(scope, "charge", "Counts", 30)
    end
    return { type = "group", name = "Text", order = order, args = args }
  end

  local function BuildCommonSettings(layoutPage)
    return ns.OptionsSchema.BuildCommonSettings(layoutPage, {
      { path = { "arrangement", "iconSize" }, label = "Button size" },
      { path = { "arrangement", "iconSpacing" }, label = "Button spacing" },
    })
  end

  local function AddCustomizationControls(args, scope)
    local override = scope.override

    args.useCustom = NewRows(scope, override):Toggle("useCustom", {
      name = "Customize this bar",
      order = 10,
      refresh = { skin = true, layout = true, alpha = true },
    })

    args.sharedStatus = {
      type = "description",
      name = function()
        if override.useCustom == true then
          return "Using custom settings for this bar."
        end
        return "Using Action Bars / Shared settings. Enable Customize this bar to change this bar separately."
      end,
      order = 15,
    }

    args.resetShared = {
      type = "execute",
      name = "Reset bar overrides",
      confirm = true,
      confirmText = "Clear this bar's layout, appearance, text, opacity and fade overrides and use Shared settings? Actions, keybinds, position and show/hide conditions stay unchanged.",
      desc = "Clears this bar's layout, appearance, text, opacity and fade overrides and uses Shared settings. Actions, keybinds, position and show/hide conditions stay unchanged.",
      order = 16,
      disabled = function()
        return override.useCustom ~= true and next(scope.skin) == nil
      end,
      func = function()
        wipe(scope.skin)
        override.useCustom = false
        MarkDirty(scope, { skin = true, layout = true, alpha = true })
      end,
    }
  end

  local function IsVehicleUILocked()
    return InCombatLockdown() or UnitHasVehicleUI("player")
  end

  local function BuildSharedPage(db)
    local scope = CreateScope(db)
    local rows = NewRows(scope, db)
    local layout = BuildLayoutPage(scope)

    local visibility = BuildFadeArgs(scope)
    visibility.spellUIForceAlpha = rows:Toggle("spellUIForceAlpha", {
      name = "Keep visible in Spellbook and talents",
      desc = "Show the bars at full alpha while the Spellbook or talents are open.",
      order = 50,
      refresh = { spellUI = true },
    })

    local addonControl = Addon:GetChildAddonControl("PleebUI_ActionBars")
    addonControl.order = 0
    if ns.Client.IsForever then
      addonControl.args.upgradeSpellRanks = rows:Toggle("upgradeSpellRanks", {
        name = "Upgrade spell ranks",
        desc = "Replace lower-rank spells on your action bars when a higher rank is learned.",
        order = 20,
        refresh = false,
        write = function(settings, enabled)
          settings.upgradeSpellRanks = enabled
          Core:ApplySpellRankUpgrades(enabled)
        end,
      })
    end

    return {
      type = "group",
      name = "Shared settings",
      order = 10,
      childGroups = "tree",
      args = {
        general = {
          type = "group",
          name = "General",
          order = 10,
          args = {
            pendingCombatStatus = BuildPendingCombatStatus(),
            addon = addonControl,
            commonSettings = BuildCommonSettings(layout),
            globalBehavior = {
              type = "group",
              name = "Button behaviour",
              inline = true,
              order = 10,
              args = {
                lockActionBars = rows:Toggle("lockActionBars", {
                  name = "Lock action bars", order = 10, refresh = { buttonLock = true },
                }),
                castOnKeyDown = rows:Toggle("castOnKeyDown", {
                  name = "Cast on key down", order = 20, refresh = { keyDown = true },
                }),
                hideUnusedButtons = rows:Toggle("alwaysShowGrid", {
                  name = "Hide unused action buttons",
                  desc = "Makes empty action-button slots invisible without changing bar layout.",
                  order = 30,
                  refresh = { grid = true },
                  read = function(settings) return settings.alwaysShowGrid == false end,
                  write = function(settings, enabled) settings.alwaysShowGrid = not enabled end,
                }),
                procGlowOnCooldown = rows:Toggle("procGlowOnCooldown", {
                  name = "Allow proc glow while spell is on cooldown",
                  desc = "When off, the glow stays hidden until the spell is ready. The global cooldown does not count.",
                  order = 40,
                  refresh = { procGlow = true },
                }),
                tooltipMode = rows:Select("tooltipMode", {
                  name = "Action button tooltips",
                  values = TOOLTIP_MODE_VALUES,
                  order = 50,
                  refresh = { tooltips = true },
                }),
                useBlizzardVehicleUI = rows:Toggle("useBlizzardVehicleUI", {
                  name = "Use Blizzard Vehicle UI",
                  desc = "Use Blizzard's vehicle and override bar instead of showing those actions on the primary PleebUI bar. This cannot be changed during combat or while a vehicle UI is active.",
                  order = 60,
                  disabled = IsVehicleUILocked,
                  refresh = false,
                  write = function(settings, enabled)
                    if IsVehicleUILocked() then return end
                    settings.useBlizzardVehicleUI = enabled
                    MarkDirty(scope, { full = true })
                  end,
                }),
              },
            },
          },
        },
        layout = layout,
        visibility = {
          type = "group",
          name = "Visibility",
          order = 40,
          args = {
            pendingCombatStatus = BuildPendingCombatStatus(),
            visibilityGroup = {
              type = "group",
              name = "Shared visibility",
              inline = true,
              order = 10,
              args = visibility,
            },
          },
        },
        fonts = BuildTextPage(scope, 50),
      },
    }
  end

  local function BuildHideCondition(rows, field, name, desc, order)
    return rows:Toggle(field, {
      name = name,
      desc = desc,
      order = order,
      disabled = function(visibility) return visibility.alwaysHidden == true end,
      refresh = { visibilityDriver = true },
    })
  end

  local function BuildStandardBarPage(db, index)
    local barKey = tostring(index)
    local barDB = db.bars[barKey]
    local scope = CreateScope(db, barKey)
    local rows = NewRows(scope, barDB)
    local visibilityRows = NewRows(scope, barDB.visibility)
    local layout = BuildLayoutPage(scope)

    local settings = {
      enableBar = rows:Toggle("enabled", {
        name = "Enable bar",
        desc = index == 1
          and "Bar 1 is required for the main action bar and cannot be disabled. Use Visibility to hide it while keeping its actions and keybinds."
          or "Disable this action bar and its actions. To keep its keybinds active while hiding it, choose Never under Visibility instead.",
        order = 5,
        disabled = index == 1,
        refresh = { visibility = true },
        read = function(settings) return index == 1 or settings.enabled end,
      }),
      flyoutDirection = rows:Select("flyoutDirection", {
        name = "Flyout direction",
        values = FLYOUT_DIRECTION_VALUES,
        order = 50,
        refresh = { flyouts = true },
      }),
    }
    AddCustomizationControls(settings, scope)

    local hideWithPossess = BuildHideCondition(visibilityRows, "hideWithPossess", "Hide while possessing",
      index == 1 and "The primary bar always switches to possess and temporary shapeshift actions." or nil, 90)
    if index == 1 then
      hideWithPossess.disabled = true
      hideWithPossess.get = function() return false end
    end

    return {
      type = "group",
      name = "Bar " .. barKey,
      order = 10 + index,
      childGroups = "tree",
      args = {
        general = {
          type = "group",
          name = "General",
          order = 10,
          args = {
            pendingCombatStatus = BuildPendingCombatStatus(),
            group = {
              type = "group",
              name = "Bar settings",
              inline = true,
              order = 10,
              args = settings,
            },
            commonSettings = BuildCommonSettings(layout),
            actionSlots = {
              type = "group",
              name = "Action slots",
              inline = true,
              order = 100,
              args = {
                explanation = {
                  type = "description",
                  name = "Slot offset changes which action slots each button uses. This changes actions, not just their appearance.",
                  order = 5,
                },
                buttonOffset = rows:Range("buttonOffset", {
                  name = "Slot offset",
                  desc = "Shift the action slots shown by this bar. An offset of 0 starts with slot 1; an offset of 6 starts with slot 7.",
                  min = 0, max = 11,
                  order = 60,
                  refresh = { actions = true },
                }),
                slotOrder = {
                  type = "description",
                  name = function()
                    local offsetValue = barDB.buttonOffset
                    local slots = {}

                    for buttonIndex = 1, 12 do
                      slots[buttonIndex] = tostring(((buttonIndex + offsetValue - 1) % 12) + 1)
                    end

                    return "Button 1 to 12 use slots:\n" .. table.concat(slots, "  →  ")
                  end,
                  order = 70,
                },
              },
            },
          },
        },
        layout = layout,
        text = BuildTextPage(scope, 30),
        visibility = {
          type = "group",
          name = "Visibility",
          order = 40,
          args = {
            pendingCombatStatus = BuildPendingCombatStatus(),
            conditions = {
              type = "group",
              name = "Show and hide conditions",
              inline = true,
              order = 10,
              args = {
                combatVisibility = visibilityRows:Select("combatVisibility", {
                  name = "Show bar",
                  desc = "Choose when this bar appears. Hidden bars retain active keybinds.",
                  order = 10,
                  values = {
                    always = "Always",
                    combat = "In combat",
                    nocombat = "Out of combat",
                    never = "Never",
                  },
                  sorting = { "always", "combat", "nocombat", "never" },
                  refresh = { visibilityDriver = true },
                  read = function(visibility)
                    if visibility.alwaysHidden or (visibility.hideInCombat and visibility.hideOutOfCombat) then
                      return "never"
                    end
                    if visibility.hideOutOfCombat then
                      return "combat"
                    end
                    return visibility.hideInCombat and "nocombat" or "always"
                  end,
                  write = function(visibility, value)
                    visibility.alwaysHidden = value == "never"
                    visibility.hideInCombat = value == "nocombat"
                    visibility.hideOutOfCombat = value == "combat"
                  end,
                }),
                hideWithPet = BuildHideCondition(visibilityRows, "hideWithPet", "Hide with pet", nil, 40),
                hideWithoutPet = BuildHideCondition(visibilityRows, "hideWithoutPet", "Hide without pet", nil, 50),
                hideWithVehicle = BuildHideCondition(visibilityRows, "hideWithVehicle", "Hide with vehicle",
                  "Hide while a vehicle unit exists. This is separate from the vehicle action UI.", 60),
                hideWithVehicleUI = BuildHideCondition(visibilityRows, "hideWithVehicleUI", "Hide with vehicle UI",
                  "Hide when the vehicle action interface is active.", 70),
                hideWithOverride = BuildHideCondition(visibilityRows, "hideWithOverride", "Hide with override bar",
                  "Hide when a temporary override action bar is active.", 80),
                hideWithPossess = hideWithPossess,
              },
            },
            group = {
              type = "group",
              name = "Opacity and fade",
              inline = true,
              order = 20,
              args = BuildFadeArgs(scope),
            },
          },
        },
      },
    }
  end

  local function BuildAuxiliaryBarPage(db, barKey, name, order)
    local scope = CreateScope(db, barKey)
    local layout = BuildLayoutPage(scope)

    local general = {
      pendingCombatStatus = BuildPendingCombatStatus(),
      commonSettings = BuildCommonSettings(layout),
    }
    AddCustomizationControls(general, scope)

    if barKey == "pet" then
      local rows = NewRows(scope, db.bars.pet)
      general.showCooldowns = rows:Toggle("showCooldowns", {
        name = "Show cooldown swipes", order = 30, refresh = { petCooldowns = true },
      })
      layout.args.arrangement.args.buttonCount = rows:Range("buttonCount", {
        field = Core.PET_BUTTON_COUNT,
        order = 40,
        refresh = { full = true },
      })
    end

    local visibility = BuildFadeArgs(scope)
    visibility.pendingCombatStatus = BuildPendingCombatStatus()

    return {
      type = "group",
      name = name,
      order = order,
      args = {
        general = { type = "group", name = "General", order = 10, args = general },
        layout = layout,
        text = BuildTextPage(scope, 30),
        visibility = { type = "group", name = "Visibility", order = 40, args = visibility },
      },
    }
  end

  CreateScope = P:Def("CreateScope", CreateScope)
  MarkDirty = P:Def("MarkDirty", MarkDirty)
  BuildSkinOption = P:Def("BuildSkinOption", BuildSkinOption)
  BuildTextGroup = P:Def("BuildTextGroup", BuildTextGroup)
  BuildSharedPage = P:Def("BuildSharedPage", BuildSharedPage)
  BuildStandardBarPage = P:Def("BuildStandardBarPage", BuildStandardBarPage)
  BuildAuxiliaryBarPage = P:Def("BuildAuxiliaryBarPage", BuildAuxiliaryBarPage)

  function provider:GetOptions()
    local db = Core:GetDB()
    local tabs = {
      general = BuildSharedPage(db),
      special = {
        type = "group",
        name = "Special bars",
        order = 99,
        childGroups = "tree",
        args = {
          pet = BuildAuxiliaryBarPage(db, "pet", "Pet bar", 10),
          stance = BuildAuxiliaryBarPage(db, "stance", "Stance bar", 20),
        },
      },
    }
    for index = 1, 12 do
      tabs[tostring(index)] = BuildStandardBarPage(db, index)
    end

    local function ExperienceDisabled()
      return not ns.ActionStatusBars:IsEnabled()
    end

    local experience = OptionsUtil.NewBuilder({
      Get = function() return db.experienceBar end,
      Changed = function() ns.ActionStatusBars:Update() end,
    })

    tabs.experienceBar = {
      type = "group",
      name = "Status Tracking Bars",
      order = 200,
      args = {
        enabled = experience:Toggle("enabled", {
          name = "Enable",
          desc = "Style the experience bar and move it in PleebUI Edit Mode. It only shows while you can gain experience.",
          order = 10,
          read = function() return ns.ActionStatusBars:IsEnabled() end,
        }),
        otherBars = experience:Toggle("otherBars", {
          name = ns.Client.IsForever and "Include honor and reputation" or "Include reputation",
          desc = ns.Client.IsForever
            and "Style the honor and reputation bars and move them in PleebUI Edit Mode."
            or "Style the reputation bar and move it in PleebUI Edit Mode.",
          order = 15,
          disabled = ExperienceDisabled,
          read = function() return ns.ActionStatusBars:AreOtherBarsEnabled() end,
        }),
        width = experience:Range("width", {
          name = "Width", order = 20, min = 100, max = 1200, disabled = ExperienceDisabled,
        }),
        height = experience:Range("height", {
          name = "Height", order = 30, min = 6, max = 48, disabled = ExperienceDisabled,
        }),
        fillColor = experience:Color("fillColor", { name = "Fill color", order = 40, disabled = ExperienceDisabled }),
        restedColor = experience:Color("restedColor", {
          name = "Rested color", order = 50, disabled = ExperienceDisabled,
        }),
        showTicks = experience:Toggle("showTicks", {
          name = "Show bar ticks", order = 55, disabled = ExperienceDisabled,
        }),
        text = experience:Select("text", {
          name = "Bar text",
          order = 60,
          values = { blizzard = "Blizzard setting", always = "Always show", hidden = "Hide" },
          disabled = ExperienceDisabled,
        }),
      },
    }

    return {
      type = "group",
      name = "Action bars",
      arg = { puiExplicit = true },
      childGroups = "tab",
      args = tabs,
    }
  end

  provider.GetOptions = P:Def("provider:GetOptions", provider.GetOptions)

  return provider
end

ActionBarsOptionsProvider = P:Def("ActionBarsOptionsProvider", ActionBarsOptionsProvider)

Addon:RegisterOptionsSection("ACTIONBARS", ActionBarsOptionsProvider, 30, "Action bars", nil, {
  page = {
    previewWidth = 360,
    previewHeight = 185,
    buildPreview = ns.ActionBarsPreview.Build,
  },
})
