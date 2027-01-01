local _, ns = ...

local Addon = ns.Addon
local Theme = ns.Theme
local CreateFrame = _G.CreateFrame
local UIParent = _G.UIParent
local math_max = _G.math.max
local InCombatLockdown = _G.InCombatLockdown
local AceGUI = LibStub("AceGUI-3.0")

local CURRENT_RELEASE_VERSION = _G.C_AddOns.GetAddOnMetadata(ns.Name, "Version")
if CURRENT_RELEASE_VERSION == "@project-version@" then
  CURRENT_RELEASE_VERSION = "2.2"
end

local RELEASE_1_4 = {
  version = "1.4.4",
  intro = "This release brings together the current feature set with additional usability improvements, fixes, cleanup, and Midnight 12.1 stability work.",
  items = {
    {
      title = "Consumable Tracker",
      description = "Added a movable combat tracker for health potions, combat resurrection items, Healthstones, equipped trinkets, racial abilities, and other supported consumables. It includes counts, item quality, keybinds, tooltips, on-use trinket filtering, duration swipes and glows, and combat-only visibility.",
      location = "PleebUI > Cooldown Manager > Consumable Tracker",
    },
    {
      title = "Vertical and configurable Buff Bars",
      description = "Cooldown Manager Buff Bars can now be horizontal or vertical, place their icon on either side or end of the bar or hide it completely, choose the drain direction, and grow in the direction that fits your layout.",
      location = "PleebUI > Cooldown Manager > Buff Bars",
    },
    {
      title = "Per-icon Cooldown Manager settings",
      description = "Essential, Utility, and Buff Icon viewers now support dedicated per-icon override pages. Their previews also represent the selected viewer directly, and clicking a preview icon can take you to that icon's settings.",
      location = "PleebUI > Cooldown Manager > Essential / Utility / Buff Icons > Icon overrides",
    },
    {
      title = "Flexible cooldown groups",
      description = "Cooldowns and tracked buffs now start in four familiar groups but can be reordered, moved between groups, or dropped into empty space as standalone groups while PleebUI Edit Mode is open.",
      location = "PleebUI Edit Mode (/pe) / PleebUI > Pleeb Cooldown Manager",
    },
    {
      title = "Smarter Cooldown Manager keybinds",
      description = "Cooldown Manager keybind text now resolves live Action Bar bindings for spells, items, equipped trinkets, and supported macros, with compact key labels and event-driven updates when bindings or Action Bar assignments change.",
      location = "PleebUI > Cooldown Manager > Texts and Fonts / Consumable Tracker > Show keybinds",
    },
    {
      title = "Dedicated Party and Raid dispel controls",
      description = "Party and Raid frames now have their own Dispels page with independent health-bar coloring, border highlighting, and a high-resolution Blizzard-style dispel icon. The icon has its own size, anchor, and X/Y positioning controls with a dedicated preview.",
      location = "PleebUI > Unit Frames > Party / Raid > Dispels",
    },
    {
      title = "Shortened Unit Frame values",
      description = "Added a Shorten values option for health and resource text using compact values such as 12.3k and 1.2m while leaving percent-only displays unchanged.",
      location = "PleebUI > Unit Frames > General settings",
    },
    {
      title = "Character Sheet stat inspection",
      description = "The Character Sheet can now show Max Health and highlight equipped items that contribute to the stat you are inspecting, including Crit, Haste, Mastery, Versatility, Leech, Avoidance, Speed, and matching permanent enchant contributions.",
      location = "Character panel > settings button in the lower-right corner",
    },
    {
      title = "Hunter Emergency Salve warning",
      description = "Added a movable FEIGN warning for Hunters using Emergency Salve when a supported Poison or Disease is present, with configurable warning size and color plus an Edit Mode preview.",
      location = "PleebUI > Combat Tools > Warnings > Emergency Salve / PleebUI Edit Mode (/pe)",
    },
    {
      title = "Native Action Bar keybindings",
      description = "PleebUI Action Bars 1-8 now use Blizzard's native Action Bar binding actions, so their bindings stay part of the normal WoW keybinding system. PleebUI's additional Action Bars 9-12 keep their own dedicated bindings.",
      location = "Blizzard Key Bindings / PleebUI Action Bars binding mode",
    },
    {
      title = "Up to 10 Damage Meter windows",
      description = "Damage Meters can now create and manage up to 10 independent windows, with New window, Hide window, and Delete window controls while each window keeps its own meter and segment selection.",
      location = "PleebUI Damage Meters > window menu",
    },
    {
      title = "Back and forward settings navigation",
      description = "PleebUI options now keep navigation history so you can move back and forward between pages, including using the standard mouse Back and Forward buttons. Major sections also remember their last opened page.",
      location = "PleebUI options",
    },
    {
      title = "Faster settings search",
      description = "Settings search now looks deeper into option names and descriptions from two characters, and pressing Enter opens the first matching result for faster keyboard navigation.",
      location = "PleebUI options > Search",
    },
    {
      title = "Improved What's New controls",
      description = "What's New now separates closing the window from dismissing a release. Close or the X keeps the release available next login, Hide until next release dismisses only the current release, and Don't show again disables automatic release notes.",
      location = "PleebUI What's New",
    },
    {
      title = "Release fixes and polish",
      description = "This release also includes fixes and cleanup across Action Bars, Unit Frames, the Character Sheet, the Consumable Tracker, Cooldown Manager, settings navigation, and other Midnight-sensitive lifecycle and restricted-execution paths.",
      location = "Applies automatically",
    },
  },
}

local RELEASE_1_5 = {
  version = "1.5",
  intro = "Version 1.5 adds a rebuilt Edit Mode workflow, keyboard navigation, accessibility controls, expanded previews, and more combat display options.",
  items = {
    {
      title = "Reorganized settings and quick settings",
      description = "Related controls now share clearer sections, with consistent layout, appearance, visibility, and text settings. Mover quick settings include useful shortcuts, explanations for unavailable controls, and direct links to full module options. Chat and Damage Meter pages also use tree navigation.",
      location = "PleebUI Edit Mode (/pe) / PleebUI options",
    },
    {
      title = "Searchable Edit Mode mover list",
      description = "Find movers in a searchable tree grouped by module. Saved visibility presets and group-context filters help you focus on the frames you want to arrange, including supported external addon movers. Hidden samples pause their preview updates.",
      location = "PleebUI Edit Mode (/pe) > mover list",
    },
    {
      title = "Resizable Edit Mode controls",
      description = "Edit Mode now uses a resizable panel with collapsible sections. Quick settings retain their scroll position, and width, height, and position controls let you arrange the panel without dragging it.",
      location = "PleebUI Edit Mode (/pe) > toolbar",
    },
    {
      title = "Edit Mode Undo and Redo",
      description = "Undo and redo mover positions, supported quick-setting changes, and linked group moves during your editing session. Buttons and Ctrl+Z / Ctrl+Y include descriptions of the change. History clears when you leave Edit Mode or switch profiles.",
      location = "PleebUI Edit Mode (/pe) > Undo / Redo",
    },
    {
      title = "Easier mover selection and alignment",
      description = "Snap guides show nearby frame edges, and Compact movers can soften idle labels and borders. Small and selected movers are easier to reach when frames overlap, with an Overlaps selector for choosing the intended frame.",
      location = "PleebUI Edit Mode (/pe) > mover controls / Overlaps",
    },
    {
      title = "Keyboard navigation and movement",
      description = "Navigate options, dialogs, dropdowns, colors, and supported previews with Tab, arrow keys, Enter, and Space. F1 opens contextual help. Save a mouse or keyboard Edit Mode preference, use /pek for one keyboard session, and press F6 to switch between movers and toolbar controls. Mouse interaction clears keyboard focus.",
      location = "PleebUI > General > Accessibility > Controls and motion / PleebUI Edit Mode (/pek)",
    },
    {
      title = "Action Bar previews and simpler setup",
      description = "Shared settings and individual bars are easier to navigate, with previews that show actual icons, cooldowns, counts, keybinds, and macro names. Dedicated pages cover Bars 1-12, Pet, and Stance. Inherited sizes and backdrop spacing now match the live bars more closely.",
      location = "PleebUI > Action Bars",
    },
    {
      title = "Unit Frame positions by group context",
      description = "Keep separate positions for supported Unit Frames in Solo, Party, and Raid layouts, or use Shared positions. Choose how group-context changes select a layout, and configure each context without replacing the rest of your frame settings.",
      location = "PleebUI Edit Mode (/pe) > Unit Frame quick settings > More: group positions",
    },
    {
      title = "Unit Frame options and previews",
      description = "Unit Frame settings are organized by purpose, with clearer layout, text, aura, and indicator controls. Improved castbar and aura previews make it easier to see changes, and section resets help without resetting the whole profile.",
      location = "PleebUI > Unit Frames",
    },
    {
      title = "More Cast Bar text control",
      description = "Place cast target text independently, limit spell-name width, choose cast-time display modes, and set a separate border color. Spell names stay on one line, and instant casts clear stale target text. Instant Cast and Evoker Empower controls have dedicated pages with castbar previews.",
      location = "PleebUI > Unit Frames > select a frame > Cast Bar / Instant / Empower",
    },
    {
      title = "Clearer Resource Display setup",
      description = "The Resource Display opens on Health and uses compact pages named for your class resources and tracked effects. Individual bar previews and direct preview navigation make setup easier. Turning off a glow cue preserves its selected buff.",
      location = "PleebUI > Personal Resource Display",
    },
    {
      title = "Soul Fragment display choices",
      description = "Choose whether Vengeance Soul Fragments appear on the Soul Cleave and Spirit Bomb cooldown icons, the Personal Resource Display bar, both, or neither. Both settings pages share the same choice, and previews follow it.",
      location = "PleebUI > Personal Resource Display > Soul Fragments / Cooldown Manager > icon settings",
    },
    {
      title = "Spell use counts on cooldown icons",
      description = "Cooldown icons can show Blizzard's spell use counts as well as supported charge counts, with per-icon appearance settings.",
      location = "PleebUI > Cooldown Manager > Essential / Utility > count settings",
    },
    {
      title = "Growing or fixed Buff Bar groups",
      description = "Cooldown Manager Buff Bars can keep fixed slots or pack active bars together, growing in your chosen direction instead of leaving gaps when buffs disappear.",
      location = "PleebUI > Cooldown Manager > Buff Bars",
    },
    {
      title = "Cooldown tracking after loading screens",
      description = "Cooldown viewers and custom trackers refresh after zoning and loading transitions. Charge notifications, aura widgets, and totem bar durations reconnect to the current Blizzard state instead of retaining stale widgets or durations.",
      location = "Applies automatically",
    },
    {
      title = "Quality of Life settings, organized",
      description = "Combat Tools has its own pages for warnings, timers, cursor displays, and group tools. Everyday helpers are under Convenience. Missing or dead pet, idle pet, and low-health warnings have independent appearance controls. Combat samples and movement reminders can be previewed together, and Emergency Salve is grouped with Hunter tools.",
      location = "PleebUI > Combat Tools / Convenience",
    },
    {
      title = "Independent movement reminders",
      description = "Configure supported movement reminders separately, including their selected spell, display type, size, colors, and visibility. The options preview shows reminders side by side and follows the selected display settings.",
      location = "PleebUI > Combat Tools > Movement Reminder",
    },
    {
      title = "Auto loot setting",
      description = "Enable Blizzard auto loot from PleebUI's Convenience page, alongside Faster looting and the existing everyday conveniences.",
      location = "PleebUI > Convenience > Items and loot",
    },
    {
      title = "Separate buff and debuff appearance",
      description = "Player buffs and debuffs have independent icon sizes, border thickness, fonts, outlines, and text colors. Debuff borders use Blizzard's debuff-type colors, while text can follow the UI theme or use a custom color.",
      location = "PleebUI > General > Player Buffs",
    },
    {
      title = "Character Sheet sockets and icon search",
      description = "An optional socket strip shows equipped gems and empty sockets, with paging, tooltips, and clicks to open socketing outside combat. The icon selector supports searches by name or ID. More compact stat rows leave room for tank defenses above the settings button.",
      location = "Character panel > settings button > Show socket strip / icon selector",
    },
    {
      title = "Minimap controls in one place",
      description = "Minimap settings now expose Blizzard border, tracking, calendar, clock, top-panel, and launcher visibility controls together. Hiding the PleebUI launcher is respected when addon buttons are arranged.",
      location = "PleebUI > General > Minimap",
    },
    {
      title = "Damage Meter setup and refresh controls",
      description = "Damage Meter settings use consistent sections and tree navigation, with combat refresh rates up to 20 Hz. Deleting a saved meter window asks for confirmation, and unavailable history controls explain their dependencies.",
      location = "PleebUI > General > Damage Meters",
    },
    {
      title = "Accessibility presets with Undo",
      description = "A dedicated Accessibility category brings together color presets, an interactive palette preview, and combat readability settings. Combat readability includes a session Undo that restores values you have not subsequently edited. Larger pointer targets make controls easier to reach.",
      location = "PleebUI > General > Accessibility",
    },
    {
      title = "Responsive settings and preview polish",
      description = "Options columns adapt to available space, and controls, headings, tabs, and navigation rows scale with their fonts. Unit Frame, aura, and bar previews scale more consistently, with keyboard access to supported preview controls and zoom.",
      location = "PleebUI options",
    },
    {
      title = "Saved options window size and position",
      description = "The options window remembers its geometry across sessions. Width, height, horizontal position, vertical position, and Center window controls provide another way to arrange it, with sizing kept inside the scaled screen.",
      location = "PleebUI > General > UI Settings > Layout and appearance",
    },
    {
      title = "More options text and font controls",
      description = "Set fonts, sizes, outlines, shadows, and SLUG rendering separately for options text categories, with curated defaults and resets. Font selectors preview the font itself. Separate SLUG settings apply to options text and supported runtime text.",
      location = "PleebUI > General > UI Settings > Text",
    },
    {
      title = "Color tools and clearer controls",
      description = "Color controls now include numeric editing, opacity, copy and paste, recent colors, favorites, and saved palettes. Thin control borders, clearer hover and focus states, larger navigation targets, and opaque tooltips improve readability. Disabled controls retain explanations.",
      location = "PleebUI options > color controls / PleebUI > General > UI Settings",
    },
    {
      title = "More precise slider editing",
      description = "Slider step buttons and validated numeric inputs make precise changes easier. Wheel adjustment is deliberate, and invalid values remain visible until corrected or cancelled. Reset and delete prompts describe the affected settings.",
      location = "PleebUI options",
    },
    {
      title = "Optional settings animations",
      description = "Options pages and navigation highlights use smoother transitions. Turn Animate options off from Accessibility if you prefer immediate changes. Page construction, font choices, dropdown layouts, and window resizing also avoid repeated layout work.",
      location = "PleebUI > General > Accessibility > Controls and motion",
    },
  },
}

local RELEASE_1_5_1 = {
  version = "1.5.1",
  intro = "Version 1.5.1 adds an interactive Edit Mode guide, rune recharge improvements, queue countdowns, and optional group conveniences.",
  items = {
    {
      title = "Interactive Edit Mode guide",
      description = "Choose Mouse, Keyboard, or Both and practice settings navigation, mover selection, group movement, and Undo / Redo with sample controls. The practice area keeps its own layout and history, so your real settings stay untouched. Replay the guide whenever you need it.",
      location = "PleebUI > General > Edit Mode > Getting started > Edit Mode guide / Accessibility > Controls and motion",
    },
    {
      title = "Dedicated Edit Mode settings page",
      description = "Set your preferred input, keyboard nudge step, frame snapping, Smart Snap, snap distance, grid, compact movers, and screen dimming from the main options. These controls share the toolbar's saved settings.",
      location = "PleebUI > General > Edit Mode > Settings",
    },
    {
      title = "Accessibility text and size shortcuts",
      description = "Accessibility now includes options text size, window scale, and global text controls. Changes use the same profile settings as UI Theme, so either page updates the same appearance.",
      location = "PleebUI > General > Accessibility > Text and size",
    },
    {
      title = "Death Knight rune recharge",
      description = "Rune segments now animate their recharge with selectable direction, optional recharge time, ready glow, and completion effects. Ready runes return to full opacity, countdowns appear only after recharge starts, and recharging runes do not retain ready glows. Rune artwork and resource colors follow Blood, Frost, or Unholy in both live frames and previews.",
      location = "PleebUI > Personal Resource Display > Runes",
    },
    {
      title = "Dungeon and PvP entry countdowns",
      description = "Show the remaining acceptance time on supported dungeon and PvP queue prompts. The dungeon countdown uses a 40-second estimate.",
      location = "PleebUI > Convenience > Group and social > Show entry countdown bar",
    },
    {
      title = "Optional summon and resurrection acceptance",
      description = "Opt in to accept ordinary summons and resurrection outside combat. Special summon warnings, resurrection sickness, and recovery timers still require confirmation.",
      location = "PleebUI > Convenience > Group and social > Summons and resurrection",
    },
    {
      title = "Whisper keyword invites",
      description = "Invite trusted friends, Battle.net friends, or guild members when they whisper one of your chosen keywords. Enter multiple keywords separated by commas, such as invite, inv, +. Matching ignores case and surrounding spaces; invites require permission to invite and stop during combat or restricted chat.",
      location = "PleebUI > Convenience > Group and social > Whisper invites",
    },
    {
      title = "Screen effects and weather controls",
      description = "Disable screen glow, disable supported death and special screen effects, or choose weather density for regular and raid graphics. Turning these controls off restores their previous settings.",
      location = "PleebUI > General > Accessibility > Screen effects",
    },
    {
      title = "Larger combat timer and Edit Mode preview",
      description = "The combat timer supports font sizes up to 72 and has an Edit Mode sample. Its mover resizes to fit the displayed text.",
      location = "PleebUI > Combat Tools > Timer and messages > Time in combat / PleebUI Edit Mode (/pe)",
    },
    {
      title = "Repair summaries and profile refresh fixes",
      description = "Repair summaries print through the normal chat window after repairs complete, with guild-first repair and personal-funds fallback. Movement reminder settings and castbar configuration refresh when profiles change, and missing reminder color components are restored.",
      location = "PleebUI > Convenience > Items and loot > Items and merchants / applies automatically",
    },
    {
      title = "Cooldown count layering",
      description = "Cooldown counts remain above active-aura duration icons, keeping the count readable when both displays are present.",
      location = "PleebUI > Cooldown Manager",
    },
  },
}

local RELEASE_1_3 = {
  version = "1.3",
  intro = "This release rebuilds PleebUI's combat layout and tracking workflow, with major Resource Display, custom tracker, Damage Meter, usability, performance, and Midnight 12.1 improvements.",
  items = {
    {
      title = "Smart Snap and synced movers",
      description = "Compatible movers can now snap into persistent groups, move together, keep edge alignment, and optionally sync width or size and visuals. Shift-drag detaches a mover and disables snapping for that drag.",
      location = "PleebUI Edit Mode (/pe) > select a compatible mover > Quick settings > Smart Snap",
    },
    {
      title = "Cooldown and Resource HUD",
      description = "Cooldown Manager elements, the Resource Display, Player Cast Bar, Player Unit Frame, custom bars, and other compatible combat frames can now be arranged as one flexible HUD instead of relying on a fixed stack.",
      location = "PleebUI Edit Mode (/pe) > move compatible combat frames",
    },
    {
      title = "Personal Resource Display rebuild",
      description = "The Resource Display and Secondary resources were rebuilt around specialization-relevant class resources and tracked effects, with shared or per-resource appearance, visibility, spacing, text, width, detach, and positioning controls.",
      location = "PleebUI > Personal Resource Display > Secondary",
    },
    {
      title = "Player Unit Frame in the Resource Display",
      description = "The Player Unit Frame can now replace the Resource Display health bar and join the same HUD layout while keeping its normal Unit Frame appearance and settings.",
      location = "PleebUI Edit Mode (/pe) > Player / Personal Resource Display > Quick settings",
    },
    {
      title = "Stack color shifts",
      description = "PRD tracked effects and PCM stack trackers can now change the full bar color at any number of configured stack thresholds instead of being limited to a fixed set of colors.",
      location = "PleebUI > Personal Resource Display / Cooldown Manager > Stack color shifts",
    },
    {
      title = "Guided custom tracker creation",
      description = "Added a guided custom tracker setup with a live preview for creating custom buttons and bars without building every setting manually first.",
      location = "PleebUI > Cooldown Manager > Custom trackers > Create custom tracker",
    },
    {
      title = "Expanded PCM custom trackers",
      description = "Custom trackers now have a more unified editor and runtime, Smart Snap alignment, richer state visibility and opacity controls, active-aura behavior, glow controls, bar direction and total-width settings, and cleaner per-tracker layout handling.",
      location = "PleebUI > Cooldown Manager > Custom trackers",
    },
    {
      title = "Unit Frame aura system rework",
      description = "Unit Frame aura displays were reworked around Midnight 12.1 AuraContainers, with separate default buffs, defensives and externals, important buffs, and debuffs while keeping custom Aura Groups and Aura Slots in the Aura Manager.",
      location = "PleebUI > Unit Frames > select a frame > Auras",
    },
    {
      title = "Action Bar controls",
      description = "Added Hide unused action buttons and expanded Pet, Stance, and Possess bar controls with their own layout, backdrop, alpha, and mouseover fade settings.",
      location = "PleebUI > Action bars",
    },
    {
      title = "Damage Meter history",
      description = "Damage Meters now keep configurable boss kills and completed Mythic+ Overall runs alongside Blizzard's live and recent sessions.",
      location = "PleebUI Damage Meters > Bosses / Completed keystones / Recent segments",
    },
    {
      title = "Historical Damage Meter breakdowns",
      description = "Saved encounters now retain the player spell and target breakdown data needed for historical analysis, with a dedicated segment browser and an Always show me option for keeping your own row visible.",
      location = "PleebUI Damage Meters > segment picker / PleebUI > General > Damage Meters > Window settings",
    },
    {
      title = "Character Sheet display menu",
      description = "Added a Character Sheet settings button for toggling enchant icons, socket icons, bag item level, and stat values directly from the character panel.",
      location = "Character panel > settings button in the lower-right corner",
    },
    {
      title = "Faster settings workflow and accessibility",
      description = "Added settings search, a direct All settings path from mover Quick Settings, a Combat readability preset, and an optional stripe pattern so dispel highlights do not rely on color alone.",
      location = "PleebUI options / PleebUI > General > UI Settings > Combat readability / PleebUI Edit Mode (/pe)",
    },
    {
      title = "Chat compatibility and skinning rework",
      description = "PleebUI Chat now leaves Blizzard in control of message routing, whispers, temporary windows, and tab behavior while keeping PleebUI visuals, history, URL, and copy tools with safer combat-lockdown handling.",
      location = "PleebUI > General > Chat",
    },
    {
      title = "Performance and Midnight 12.1 stability",
      description = "Moved more combat updates to targeted, event-driven paths and removed duplicate or delayed refresh work across PCM, Unit Frames, Action Bars, Damage Meters, movers, and aura handling, with additional secret-value and combat-lockdown fixes.",
      location = "Applies automatically",
    },
  },
}

local RELEASE_1_2 = {
  version = "1.2",
  intro = "This release adds new Unit Frame, Action Bar, PCM, and quality-of-life features, plus broad performance and stability improvements.",
  items = {
    {
      title = "PCM buff glow",
      description = "Added buff-triggered custom glows for PCM custom bars, with selectable buff sources, glow thickness, and color.",
      location = "PleebUI > Cooldown Manager > Custom bars > Select a bar > Buff glow",
    },
    {
      title = "2D and 3D portraits",
      description = "Added configurable portraits to Player, Target, Focus, Boss, and Party frames, with 2D or 3D styles plus side, width, and zoom controls.",
      location = "PleebUI > Unit Frames > Player / Target / Focus / Boss Frames / Party > Portrait",
    },
    {
      title = "Extra Action Bars",
      description = "Added optional Action Bars 9-12, each with 12 buttons, individual settings, movers, and keybindings.",
      location = "PleebUI > Action bars > General > Enabled bars",
    },
    {
      title = "Class colored names",
      description = "Added an option to class-color Unit Frame names independently of the health bar color.",
      location = "PleebUI > Unit Frames > General settings > Unit Frame Appearance > Class colored names",
    },
    {
      title = "PleebUI minimap button",
      description = "Added an option to anchor the PleebUI launcher directly to the minimap instead of keeping it in the addon button bucket.",
      location = "PleebUI > General > Minimap > General > Anchor PleebUI button to minimap",
    },
    {
      title = "Game Menu shortcuts",
      description = "Added PleebUI and PleebUI Test Mode buttons to the Game Menu for faster access.",
      location = "Esc > PleebUI / PleebUI Test Mode",
    },
    {
      title = "Options UI scaling",
      description = "Expanded Options UI scaling to 75-200% in 1% steps and improved slider resizing for smoother adjustments.",
      location = "PleebUI > General > UI Settings > Options layout > Options UI scale",
    },
    {
      title = "Clearer options tooltips",
      description = "PleebUI options tooltips now use a solid background so text stays readable over the options window.",
      location = "PleebUI options",
    },
    {
      title = "Performance and stability",
      description = "Improved Unit Frame and Action Bar lifecycle, layout, and update handling, including more reliable Party roster assignment and Midnight 12.1 compatibility fixes.",
      location = "Applies automatically",
    },
  },
}

local CURRENT_RELEASE = {
  version = CURRENT_RELEASE_VERSION,
  intro = "New glows, smoother bars, more aura options, easier settings, and a reworked Resource Display and custom trackers. Try a few settings right here, or read the full list below.",
  items = {
    {
      title = "Glows",
      description = "All glows now share the same styles and settings, including the new Pulse, Shine and Action button styles. Proc glows stay hidden until the spell is ready, and you can also let an icon glow while a buff you choose is active.",
      location = "PleebUI > Cooldown Manager > Groups > Glow / Action bars > General",
    },
    {
      title = "Refresh window glow",
      description = "Cooldown icons, bars, resources and unit frame auras can glow when a buff or debuff is ready to be refreshed. Off by default.",
      location = "PleebUI > Cooldown Manager / Resource Display / Unit Frames > Auras",
    },
    {
      title = "Unit frame auras",
      description = "Show a tracked aura as an icon, a bar, a frame glow or a health bar color. The new editor lists your class spells, and each aura can be limited to the specializations you pick.",
      location = "PleebUI > Unit Frames > Auras",
    },
    {
      title = "Smoother health and power bars",
      description = "Smooth bars makes health and power slide to their new value. Incoming heals are now one bar, and heals and absorbs can be turned on or off for each frame.",
      location = "PleebUI > Unit Frames > General settings > Layout and appearance",
    },
    {
      title = "Clearer enemy cast bars",
      description = "Target, focus and boss cast bars turn gray when a cast can't be interrupted, and important casts get a glow.",
      location = "PleebUI > Unit Frames > Target / Focus / Boss Frames > Cast bar",
    },
    {
      title = "Unit frame preview",
      description = "The preview is centered, can be moved, has more room and shows auras on every frame. The raid preview also works at small interface scales.",
      location = "PleebUI > Unit Frames",
    },
    {
      title = "Custom trackers",
      description = "Custom cooldown, charge, duration and stack bars were rebuilt. They have new icon, text and charge count options, rules for when to show or hide, automatic max stacks, and icons for missing buffs and debuffs. A new tracker can be created as soon as you pick a spell.",
      location = "PleebUI > Cooldown Manager > Custom trackers",
    },
    {
      title = "Trinkets, potions and racials",
      description = "Their cooldowns keep showing in combat where the game hides spell cooldowns. Trinket keybinds follow the trinket you have equipped.",
      location = "PleebUI > Cooldown Manager",
    },
    {
      title = "Copy or reset modules",
      description = "Copy single modules from another profile, or reset them to their defaults, without touching the rest of your profile.",
      location = "PleebUI > Profiles > Copy or reset modules",
    },
    {
      title = "Cooldown Manager in profiles",
      description = "Profile exports now include your Blizzard Cooldown Manager layouts and alerts.",
      location = "PleebUI > Profiles",
    },
    {
      title = "Resource Display",
      description = "The resource bars were rebuilt, and power ticks can follow what your spells cost. Blizzard's own bars return when you turn the Resource Display off.",
      location = "PleebUI > Resource Display",
    },
    {
      title = "Shadow Priest and Brewmaster",
      description = "Shadow Priests get a Void Volley bar and a Voidform timer with a countdown. Brewmasters get a Purifying Brew preview on the stagger bar.",
      location = "PleebUI > Resource Display",
      client = "retail",
    },
    {
      title = "Action bars",
      description = "Dragging and clicking action buttons was rewritten, and you can drag spells from the talent window again. Vehicle bars and several cooldown display problems were fixed, and text settings now also reach the extra action and zone ability buttons.",
      location = "PleebUI > Action bars",
    },
    {
      title = "Experience and reputation bars",
      description = "The experience bar shows while leveling, and the reputation bar can be moved and styled too.",
      location = "PleebUI > Action bars",
    },
    {
      title = "Bloodlust glow",
      description = "Pick the glow style and color of the Bloodlust icon.",
      location = "PleebUI > Combat Tools > Group tools",
    },
    {
      title = "Buff reminders",
      description = "Get warned when a weapon is missing its poison, imbue or coating, and see on a raid ready check which consumables you are missing.",
      location = "PleebUI > Combat Tools > Buff reminders",
      client = "forever",
    },
    {
      title = "Biomes and creatures",
      description = "The minimap can show the biome you are in, the target frame can show the creature type, and armor debuffs are tracked.",
      location = "PleebUI > Minimap > Zone / Unit Frames > Target",
      client = "forever",
    },
    {
      title = "Character and inspect windows",
      description = "Gear icons are no longer cropped, and inspecting a player shows gear levels.",
      location = "Character and Inspect windows",
    },
    {
      title = "Chat, player buffs and damage meters",
      description = "Chat loads its history gradually and keeps your 50 most recent whisper conversations. Player buffs turn on and off without a reload. Deleting saved fights and scrolling in the damage meters work again.",
      location = "PleebUI > Chat / Player buffs / Damage meters",
    },
    {
      title = "Settings window",
      description = "Settings were reorganized with clearer names, and the freezes while searching, scrolling or moving the window were fixed. Search also understands words like castbar, bres and HP. Every popup that asks for a reload can now do it for you.",
      location = "PleebUI options",
    },
    {
      title = "Sliders and columns",
      description = "Sliders stay wide enough to use in small windows, and you can hold - or + to keep changing a value. The Columns setting now works on every page.",
      location = "PleebUI options",
    },
    {
      title = "Accessibility",
      description = "New options for calmer glows and dispel colors that are easier to tell apart. Color presets can be undone, and the yellow high contrast preset has clearer borders.",
      location = "PleebUI > Accessibility",
    },
    {
      title = "Fonts, outlines and borders",
      description = "\"Use global outline\" is kept after a reload, \"None\" removes the outline, and the shadow outlines show their shadow. Cast bar borders change size right away. If your outline choice was lost before, pick it once more.",
      location = "PleebUI > Unit Frames / Resource Display / Action bars / Chat / Cooldown Manager",
    },
    {
      title = "Edit Mode",
      description = "The grid stays on when you open Edit Mode again, and screen dimming comes back after you set it to 0.",
      location = "Edit Mode (/pe)",
    },
    {
      title = "Installer",
      description = "The installer explains what each module does and skips the pages of modules you turn off. \"Save and exit\" now closes it for good. Use /pui install to open it again.",
      location = "/pui install",
    },
  },
}

local SAMPLE_TEXT = "The quick brown fox\nHealth 123,456 / 78%"

-- Settings the player can change in this window. Paths lead to the same options as the settings pages.
local SETTING_CARDS = {
  {
    title = "Which glow do you like for procs?",
    description = "The icon shows the glow your Cooldown Manager uses when a spell procs.",
    settingsPath = { "CooldownManager", "groups", "essential", "glow" },
    icon = [[Interface\Icons\Spell_Fire_FlameBolt]],
    getGlow = function()
      local glow = ns.PCM_DBExports.RefreshProcGlow()
      return glow.style, glow.color, glow.design
    end,
    controls = {
      { label = "Use my own glow", path = { "CooldownManager", "groups", "essential", "glow", "glowStyle", "glow_enabled" } },
      { label = "Glow while on cooldown", path = { "CooldownManager", "groups", "essential", "glow", "glowStyle", "glow_showOnCooldown" } },
      { label = "Glow on action buttons while on cooldown", path = { "ACTIONBARS", "general", "general", "globalBehavior", "procGlowOnCooldown" } },
      { label = "Glow style", select = true, path = { "CooldownManager", "groups", "essential", "glow", "glowStyle", "glow_type" } },
    },
  },
  {
    title = "Want sharper text?",
    description = "SLUG draws text with smooth edges, so letters stay clear at every size. Compare the two samples.",
    settingsPath = { "UITheme", "text" },
    compareText = true,
    controls = {
      { label = "SLUG for game text", path = { "UITheme", "text", "global", "fontSlug" } },
      { label = "SLUG for settings text", path = { "UITheme", "text", "options", "fontSlug" } },
    },
  },
  {
    title = "How should your unit frames look?",
    description = "Smooth bars slide to their new value instead of jumping. These settings apply to all unit frames.",
    settingsPath = { "unitframes", "general", "appearance" },
    controls = {
      { label = "Smooth bars", path = { "unitframes", "general", "appearance", "smoothBars" } },
      { label = "Show incoming heals", path = { "unitframes", "general", "appearance", "incomingHeals", "enabled" } },
      { label = "Show shields and absorbs", path = { "unitframes", "general", "appearance", "damageAbsorbs", "enabled" } },
      { label = "Show heal absorbs", path = { "unitframes", "general", "appearance", "healAbsorbs", "enabled" } },
    },
  },
  {
    title = "Want help spotting important casts?",
    description = "These settings are for the target cast bar. The focus and boss cast bars have their own.",
    settingsPath = { "unitframes", "target", "castbar" },
    icon = [[Interface\Icons\Spell_Shadow_ShadowBolt]],
    getGlow = function()
      local settings = ns.Modules.CastBar.db.profile.target
      return settings.showImportantGlow ~= false and settings.importantGlowStyle or "NONE",
        settings.importantGlowColor, settings.importantGlowDesign
    end,
    controls = {
      { label = "Gray bar when it can't be interrupted", path = { "unitframes", "target", "castbar", "uninterruptible", "gray" } },
      { label = "Glow on important casts", path = { "unitframes", "target", "castbar", "important", "showGlow" } },
      { label = "Glow style", select = true, path = { "unitframes", "target", "castbar", "important", "importantGlowStyle" } },
    },
  },
  {
    title = "Track Bloodlust and battle resurrections?",
    description = "Shows movable icons for both. The Bloodlust icon glows while Bloodlust is active.",
    settingsPath = { "CombatTools", "groupTab" },
    icon = [[Interface\Icons\Spell_Nature_BloodLust]],
    getGlow = function()
      local settings = ns.QualityAPI.GetDB()
      return settings.lustWidgetEnable and settings.lustGlowStyle or "NONE", settings.lustGlowColor, settings.lustGlowDesign
    end,
    controls = {
      { label = "Battle resurrection", path = { "CombatTools", "groupTab", "battleResLust", "bresWidgetEnable" } },
      { label = "Bloodlust", path = { "CombatTools", "groupTab", "battleResLust", "lustWidgetEnable" } },
      { label = "Bloodlust glow", select = true, path = { "CombatTools", "groupTab", "battleResLust", "lustGlowStyle" } },
    },
  },
  {
    title = "Want buff reminders?",
    description = "Weapon reminders show out of combat. Consumable reminders show on ready checks in a raid.",
    settingsPath = { "CombatTools", "buffTab" },
    client = "forever",
    controls = {
      { label = "Track weapon buffs per hand", path = { "CombatTools", "buffTab", "weaponWarnings", "enabled" } },
      { label = "Remind me on ready checks", path = { "CombatTools", "buffTab", "consumableReminder", "enabled" } },
    },
  },
  {
    title = "Want calmer glows or clearer dispel colors?",
    description = "Calmer glows don't pulse or move. The dispel colors are easier to tell apart if you are colorblind. Both change after a reload.",
    settingsPath = { "Accessibility", "controls" },
    controls = {
      { label = "Calmer glows", path = { "Accessibility", "controls", "calmGlows" } },
      { label = "Colorblind-friendly dispel colors", path = { "Accessibility", "colors", "colorblindDispelColors" } },
    },
  },
  {
    title = "Restyle the bag bar and micro menu?",
    description = "Gives them the PleebUI look and lets you move them in Edit Mode. Turning this off needs a reload.",
    settingsPath = { "Quality", "interfaceTab" },
    controls = {
      { label = "Style bags and micro menu", path = { "Quality", "interfaceTab", "interface", "styleMenuBars" } },
    },
  },
}

local EARLIER_RELEASES = {
  RELEASE_1_5_1,
  RELEASE_1_5,
  RELEASE_1_4,
  RELEASE_1_3,
  RELEASE_1_2,
}

local PROFILE_EVENTS = { "OnProfileChanged", "OnProfileCopied", "OnProfileReset" }

local whatsNewFrame

local function GetWhatsNewDB()
  return Addon.db.global.whatsNew
end

local function ApplyTextColor(fontString)
  local color = Theme.GetColors().text
  fontString:SetTextColor(color[1], color[2], color[3], color[4])
end

local function CreateText(parent, role, size, justify)
  local text = parent:CreateFontString(nil, "OVERLAY")
  Theme.ApplyFont(text, role, size)
  ApplyTextColor(text)
  text:SetJustifyH(justify or "LEFT")
  text:SetJustifyV("TOP")
  return text
end

local function CreateButton(parent, label, width)
  local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
  button:SetSize(width, 32)
  button:RegisterForClicks("LeftButtonUp")

  local text = CreateText(button, "body", 12, "CENTER")
  text:SetPoint("CENTER")
  text:SetText(label)
  button.Text = text
  button:SetFontString(text)

  Theme.WidgetSkins.UIButton(button)
  return button
end

local CONTENT_WIDTH = 628
local CARD_PADDING = 12
local SAMPLE_ICON_SIZE = 40

local function IsForThisClient(entry)
  return entry.client == nil or (entry.client == "forever") == ns.Client.IsForever
end

local function AddReleaseItems(lines, release)
  local number = 0
  for _, item in ipairs(release.items) do
    if IsForThisClient(item) then
      number = number + 1
      if number > 1 then
        lines[#lines + 1] = ""
      end
      lines[#lines + 1] = number .. ". " .. item.title
      lines[#lines + 1] = item.description
      lines[#lines + 1] = "Where: " .. item.location
    end
  end
end

local function BuildCurrentReleaseText()
  local lines = {}
  AddReleaseItems(lines, CURRENT_RELEASE)
  return table.concat(lines, "\n")
end

local function BuildEarlierReleasesText()
  local lines = {}

  for releaseIndex, release in ipairs(EARLIER_RELEASES) do
    if releaseIndex > 1 then
      lines[#lines + 1] = ""
    end
    lines[#lines + 1] = "Release " .. release.version
    lines[#lines + 1] = release.intro
    lines[#lines + 1] = ""
    AddReleaseItems(lines, release)
  end

  return table.concat(lines, "\n")
end

-- Returns nil when the option does not exist, for example because its module is turned off.
local function FindOption(path, pages)
  local pageKey = table.concat(path, "/", 1, 3)
  local page = pages[pageKey]
  if not page then
    local activePath, cooldownOptionsOpen = ns._PUIActiveOptionsPath, ns.Flags.__puiPCM_OptionsOpen
    ns._PUIActiveOptionsPath = path
    page = ns.Registry.Options[path[1]].factory(Addon):GetOptions()
    ns._PUIActiveOptionsPath = activePath
    -- Building the Cooldown Manager page marks the options window as open.
    ns.Flags.__puiPCM_OptionsOpen = cooldownOptionsOpen
    pages[pageKey] = page
  end

  local option = page
  for index = 2, #path do
    option = option.args and option.args[path[index]]
    if not option then
      return nil
    end
  end
  return option
end

local function IsConditionMet(condition, path)
  if type(condition) == "function" then
    return condition(path) == true
  end
  return condition == true
end

local function RefreshSettingCards(frame, inCombat)
  for _, card in ipairs(frame.cards) do
    if card:IsShown() then
      for _, control in ipairs(card.controls) do
        local option = control.option
        if option then
          control.widget:SetValue(option.get(control.path))
          control.widget:SetDisabled(inCombat or IsConditionMet(option.disabled, control.path)
            or IsConditionMet(option.hidden, control.path))
        end
      end

      if card.glow then
        ns.Glow.Show(card.glow, card.getGlow())
      end
      if card.slugOn then
        local font = ns.OptionsUtil.FetchFontPath(nil, true)
        local size = Theme.ResolveFontSize(16, "general")
        card.slugOn:SetFont(font, size, "OUTLINE, SLUG")
        card.slugOff:SetFont(font, size, "OUTLINE")
      end
      card.openSettings:SetEnabled(not inCombat)
    end
  end

  frame.combatNotice:SetText(inCombat and "Settings can be changed again after combat." or "")
end

local function LayoutCard(card)
  local innerWidth = CONTENT_WIDTH - CARD_PADDING * 2
  local textWidth = innerWidth - (card.icon and SAMPLE_ICON_SIZE + CARD_PADDING * 2 or 0)
  card.title:SetWidth(textWidth)
  card.description:SetWidth(textWidth)
  local top = CARD_PADDING + card.title:GetStringHeight() + 4 + card.description:GetStringHeight() + 10
  if card.icon then
    top = math_max(top, CARD_PADDING * 2 + SAMPLE_ICON_SIZE)
  end

  local columnWidth = (innerWidth - 10) * 0.5
  if card.slugOn then
    card.slugOn:SetWidth(columnWidth)
    card.slugOff:SetWidth(columnWidth)
    card.slugOnTitle:SetPoint("TOPLEFT", card, "TOPLEFT", CARD_PADDING, -top)
    card.slugOffTitle:SetPoint("TOPLEFT", card, "TOPLEFT", CARD_PADDING + columnWidth + 10, -top)
    top = top + card.slugOnTitle:GetStringHeight() + 4
      + math_max(card.slugOn:GetStringHeight(), card.slugOff:GetStringHeight()) + 10
  end

  local column, rowHeight = 0, 0
  for _, control in ipairs(card.controls) do
    if control.option then
      local widget = control.widget
      widget:SetWidth(columnWidth)
      if control.select then
        widget:SetHeight(Theme.GetControlMetrics(widget).widgetBoxHeight)
      else
        widget:SetHeight(math_max(32, widget.text:GetStringHeight() + 12))
      end
      widget.frame:ClearAllPoints()
      widget.frame:SetPoint("TOPLEFT", card, "TOPLEFT", CARD_PADDING + column * (columnWidth + 10), -top)
      rowHeight = math_max(rowHeight, widget.frame:GetHeight())
      column = column + 1
      if column == 2 then
        top, column, rowHeight = top + rowHeight + 6, 0, 0
      end
    end
  end
  if column > 0 then
    top = top + rowHeight + 6
  end

  card:SetHeight(top + card.openSettings:GetHeight() + CARD_PADDING)
end

local function LayoutWhatsNew(frame)
  local top = 2
  local hasCards = false

  frame.settingsTitle:SetPoint("TOPLEFT", frame.content, "TOPLEFT", 2, -top)
  local cardTop = top + frame.settingsTitle:GetStringHeight() + 8
  for _, card in ipairs(frame.cards) do
    if card:IsShown() then
      hasCards = true
      LayoutCard(card)
      card:SetPoint("TOPLEFT", frame.content, "TOPLEFT", 2, -cardTop)
      cardTop = cardTop + card:GetHeight() + 10
    end
  end
  frame.settingsTitle:SetShown(hasCards)
  if hasCards then
    top = cardTop + 8
  end

  for _, text in ipairs({ frame.newTitle, frame.newText, frame.earlierTitle, frame.earlierText }) do
    text:SetPoint("TOPLEFT", frame.content, "TOPLEFT", 2, -top)
    top = top + text:GetStringHeight() + (text.isTitle and 8 or 18)
  end

  frame.content:SetHeight(math_max(frame.scroll:GetHeight(), top))
  frame.scroll:UpdateScrollChildRect()
end

local function RefreshSettings()
  RefreshSettingCards(whatsNewFrame, InCombatLockdown())
  LayoutWhatsNew(whatsNewFrame)
end

local function LoadSettingCards(frame)
  local pages = {}

  for _, card in ipairs(frame.cards) do
    local available = false
    if IsForThisClient(card) then
      for _, control in ipairs(card.controls) do
        local option = FindOption(control.path, pages)
        control.option = option
        control.widget.frame:SetShown(option ~= nil)
        if option then
          available = true
          if control.select then
            control.widget:SetList(option.values, option.sorting, nil, true)
          end
        end
      end
      -- The sample icon follows the glow style setting.
      if card.glow and not card.controls[#card.controls].option then
        available = false
      end
    end
    card:SetShown(available)
  end
end

local function ReleaseSettingCards(frame)
  for _, card in ipairs(frame.cards) do
    if card.glow then
      ns.Glow.Hide(card.glow)
    end
    for _, control in ipairs(card.controls) do
      control.option = nil
    end
  end
end

local function CreateControl(card, definition)
  local widget = AceGUI:Create(definition.select and "PUI_Dropdown" or "PUI_Checkbox")
  ns.AceHooks.TakeOwnership(widget)
  widget.frame:SetParent(card)
  widget.__puiWrapLabel = not definition.select
  widget:SetLabel(definition.label)

  local control = { widget = widget, path = definition.path, select = definition.select }
  widget:SetCallback("OnValueChanged", function(_, _, value)
    if not InCombatLockdown() then
      control.option.set(control.path, value)
      Addon:RequestUpdate("Options", { options = true })
    end
    RefreshSettings()
  end)
  return control
end

local function CreateSettingCard(content, definition)
  local card = CreateFrame("Frame", nil, content, "BackdropTemplate")
  card:SetWidth(CONTENT_WIDTH)
  card.client = definition.client

  card.title = CreateText(card, "header", 14, "LEFT")
  card.title:SetPoint("TOPLEFT", card, "TOPLEFT", CARD_PADDING, -CARD_PADDING)
  card.title:SetWordWrap(true)
  card.title:SetText(definition.title)

  card.description = CreateText(card, "body", 12, "LEFT")
  card.description:SetPoint("TOPLEFT", card.title, "BOTTOMLEFT", 0, -4)
  card.description:SetWordWrap(true)
  card.description:SetText(definition.description)
  card.texts = { card.title, card.description }

  if definition.icon then
    local icon = CreateFrame("Frame", nil, card)
    icon:SetSize(SAMPLE_ICON_SIZE, SAMPLE_ICON_SIZE)
    icon:SetPoint("TOPRIGHT", card, "TOPRIGHT", -CARD_PADDING - 4, -CARD_PADDING)
    local texture = icon:CreateTexture(nil, "ARTWORK")
    texture:SetAllPoints(icon)
    texture:SetTexture(definition.icon)
    texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    card.icon = icon
    card.glow = ns.Glow.Attach(icon, 5)
    card.getGlow = definition.getGlow
  end

  if definition.compareText then
    card.slugOnTitle = CreateText(card, "body", 12, "LEFT")
    card.slugOnTitle:SetText("SLUG on")
    card.slugOffTitle = CreateText(card, "body", 12, "LEFT")
    card.slugOffTitle:SetText("SLUG off")
    card.slugOn = card:CreateFontString(nil, "OVERLAY")
    card.slugOff = card:CreateFontString(nil, "OVERLAY")
    for sample, title in pairs({ [card.slugOn] = card.slugOnTitle, [card.slugOff] = card.slugOffTitle }) do
      sample:SetFont(ns.OptionsUtil.FetchFontPath(nil, true), Theme.ResolveFontSize(16, "general"), "OUTLINE")
      sample:SetJustifyH("LEFT")
      sample:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
      sample:SetText(SAMPLE_TEXT)
      card.texts[#card.texts + 1] = title
      card.texts[#card.texts + 1] = sample
    end
  end

  card.controls = {}
  for index, control in ipairs(definition.controls) do
    card.controls[index] = CreateControl(card, control)
  end

  card.openSettings = CreateButton(card, "More settings", 130)
  card.openSettings:SetHeight(26)
  card.openSettings:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -CARD_PADDING, CARD_PADDING)
  card.openSettings:SetScript("OnClick", function()
    Addon:HideWhatsNew()
    Addon:OpenOptions(definition.settingsPath, false, true)
  end)
  return card
end

local function RefreshWhatsNewTheme(frame)
  local colors = Theme.GetColors()
  local edge = math_max(Theme.GetEdgeSize(), 2)

  Theme.SetSquareBackdrop(frame, {
    bg = colors.background,
    border = colors.border,
  }, edge)

  Theme.SetSquareBackdrop(frame.scrollBorder, {
    bg = colors.control,
    border = colors.border,
  }, edge)

  for _, text in ipairs(frame.texts) do
    ApplyTextColor(text)
  end

  for _, card in ipairs(frame.cards) do
    Theme.SetSquareBackdrop(card, {
      bg = colors.background,
      border = colors.border,
    }, 1)
    for _, text in ipairs(card.texts) do
      ApplyTextColor(text)
    end
    for _, control in ipairs(card.controls) do
      control.widget:RefreshTheme()
    end
    Theme.WidgetSkins.UIButton(card.openSettings)
  end

  Theme.WidgetSkins.UIButton(frame.close)
  Theme.WidgetSkins.UIButton(frame.disable)
  Theme.WidgetSkins.UIButton(frame.closeNow)
  Theme.WidgetSkins.UIButton(frame.untilNext)
  Theme.WidgetSkins.Scrollbar(frame.scroll.ScrollBar)
end

local function EnsureWhatsNewFrame()
  if whatsNewFrame then
    return whatsNewFrame
  end

  local frame = CreateFrame("Frame", "PleebUIWhatsNewFrame", UIParent, "BackdropTemplate")
  frame:SetSize(720, 560)
  frame:SetPoint("CENTER")
  frame:SetFrameStrata("FULLSCREEN_DIALOG")
  frame:SetToplevel(true)
  frame:SetClampedToScreen(true)
  frame:EnableMouse(true)
  frame:SetMovable(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)

  local logo = frame:CreateTexture(nil, "ARTWORK")
  logo:SetTexture([[Interface\AddOns\PleebUI\Media\logo.tga]])
  logo:SetSize(42, 42)
  logo:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -16)
  frame.logo = logo

  local title = CreateText(frame, "title", 24, "LEFT")
  title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 12, -1)
  title:SetText("What's New in PleebUI")
  frame.title = title

  local version = CreateText(frame, "body", 12, "LEFT")
  version:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
  version:SetText("Release " .. CURRENT_RELEASE.version)
  frame.version = version

  local combatNotice = CreateText(frame, "body", 12, "RIGHT")
  combatNotice:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -54, -46)
  frame.combatNotice = combatNotice

  local close = CreateButton(frame, "X", 30)
  close:SetSize(30, 30)
  close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -12, -12)
  close:SetScript("OnClick", function()
    Addon:HideWhatsNew()
  end)
  frame.close = close

  local intro = CreateText(frame, "body", 13, "LEFT")
  intro:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -76)
  intro:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -18, -76)
  intro:SetHeight(36)
  intro:SetWordWrap(true)
  intro:SetText(CURRENT_RELEASE.intro)
  frame.intro = intro

  local scrollBorder = CreateFrame("Frame", nil, frame, "BackdropTemplate")
  scrollBorder:SetPoint("TOPLEFT", intro, "BOTTOMLEFT", 0, -10)
  scrollBorder:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -18, 92)
  frame.scrollBorder = scrollBorder

  local scroll = CreateFrame("ScrollFrame", nil, scrollBorder, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", scrollBorder, "TOPLEFT", 10, -10)
  scroll:SetPoint("BOTTOMRIGHT", scrollBorder, "BOTTOMRIGHT", -30, 10)
  frame.scroll = scroll

  local content = CreateFrame("Frame", nil, scroll)
  content:SetWidth(632)
  content:SetHeight(1)
  scroll:SetScrollChild(content)
  frame.content = content

  local function CreateContentText(role, size, value)
    local text = CreateText(content, role, size, "LEFT")
    text:SetWidth(CONTENT_WIDTH)
    text:SetWordWrap(true)
    text:SetNonSpaceWrap(false)
    text:SetText(value)
    text.isTitle = role == "header"
    return text
  end

  frame.settingsTitle = CreateContentText("header", 16, "Try it now")
  frame.newTitle = CreateContentText("header", 16, "Everything new")
  frame.newText = CreateContentText("body", 13, BuildCurrentReleaseText())
  frame.earlierTitle = CreateContentText("header", 16, "Earlier releases")
  frame.earlierText = CreateContentText("body", 13, BuildEarlierReleasesText())

  frame.cards = {}
  for index, definition in ipairs(SETTING_CARDS) do
    frame.cards[index] = CreateSettingCard(content, definition)
  end

  local disable = CreateButton(frame, "Don't show again", 180)
  disable:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 18, 18)
  disable:SetScript("OnClick", function()
    Addon:SetWhatsNewEnabled(false)
    Addon:HideWhatsNewUntilNextRelease()
  end)
  frame.disable = disable

  local closeNow = CreateButton(frame, "Close", 140)
  closeNow:SetPoint("BOTTOM", frame, "BOTTOM", 0, 18)
  closeNow:SetScript("OnClick", function()
    Addon:HideWhatsNew()
  end)
  frame.closeNow = closeNow

  local untilNext = CreateButton(frame, "Hide until next release", 190)
  untilNext:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -18, 18)
  untilNext:SetScript("OnClick", function()
    Addon:HideWhatsNewUntilNextRelease()
  end)
  frame.untilNext = untilNext

  local footer = CreateText(frame, "body", 11, "CENTER")
  footer:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 18, 58)
  footer:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -18, 58)
  footer:SetText("Open release notes anytime from What's new in the PleebUI footer.")
  footer:SetWordWrap(true)
  frame.footer = footer

  frame.texts = {
    title, version, combatNotice, intro, footer,
    frame.settingsTitle, frame.newTitle, frame.newText, frame.earlierTitle, frame.earlierText,
  }

  frame:Hide()
  frame:SetScript("OnShow", function(self)
    self:RegisterEvent("PLAYER_REGEN_DISABLED")
    self:RegisterEvent("PLAYER_REGEN_ENABLED")
    for _, event in ipairs(PROFILE_EVENTS) do
      Addon.db.RegisterCallback(self, event, function() Addon:HideWhatsNew() end)
    end
  end)
  frame:SetScript("OnHide", function(self)
    self:StopMovingOrSizing()
    self:UnregisterAllEvents()
    for _, event in ipairs(PROFILE_EVENTS) do
      Addon.db.UnregisterCallback(self, event)
    end
    ReleaseSettingCards(self)
  end)
  frame:SetScript("OnEvent", function(self, event)
    -- The game reports no combat lockdown yet while this event runs.
    RefreshSettingCards(self, event == "PLAYER_REGEN_DISABLED")
  end)
  ns.KeyboardNavigation.BindWindow(frame, false, function()
    Addon:HideWhatsNew()
  end)
  whatsNewFrame = frame
  return frame
end

function Addon:SetWhatsNewEnabled(enabled)
  GetWhatsNewDB().disabled = enabled ~= true
end

function Addon:IsWhatsNewPending()
  local db = GetWhatsNewDB()
  return db.disabled ~= true and db.lastSeenRelease ~= CURRENT_RELEASE.version
end

function Addon:HideWhatsNew()
  if whatsNewFrame then
    whatsNewFrame:Hide()
  end
end

function Addon:HideWhatsNewUntilNextRelease()
  GetWhatsNewDB().lastSeenRelease = CURRENT_RELEASE.version
  self:HideWhatsNew()
end

function Addon:ShowWhatsNew(force)
  if not force and (self:IsInstallWizardPending() or not self:IsWhatsNewPending()) then
    return false
  end

  local frame = EnsureWhatsNewFrame()
  LoadSettingCards(frame)
  RefreshWhatsNewTheme(frame)
  frame:Show()
  RefreshSettings()
  frame.scroll:SetVerticalScroll(0)
  frame:Raise()
  return true
end


local loginFrame = CreateFrame("Frame")
loginFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
loginFrame:SetScript("OnEvent", function(self)
  self:UnregisterEvent("PLAYER_ENTERING_WORLD")

  local db = GetWhatsNewDB()

  if Addon.db.global.installed ~= true then
    db.lastSeenRelease = CURRENT_RELEASE.version
    return
  end

  if Addon:IsInstallWizardPending() then
    return
  end

  Addon:ShowWhatsNew(false)
end)
