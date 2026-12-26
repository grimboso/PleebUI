local _, ns = ...

ns.ChatDefaults = {
    profile = {
      enabled         = true,   -- last runtime state (auto-managed)
      manualDisabled  = false,  -- user explicitly turned PleebUI Chat off
      enableUrlCopy   = true,   -- clickable URLs
      enableCopyFrame = true,   -- chat copy button + window
      enableChatTools = true,

      -- Chat tweaks
      chatTweaks = {
        persistHistory = true,   -- persist chat history between sessions
        savedLines     = 256,
        historyTypes = {
          WHISPER = true, GUILD = true, PARTY = true, RAID = true, INSTANCE = true,
          CHANNEL = true, SAY = true, YELL = true, EMOTE = true,
        },
        scrollMessages = 3,
      },

      -- Chat formatting
      chatFormat = {
        timestamps = true,          -- use Blizzard timestamp prefix (before name)
        tsPreset   = "HM24",        -- "HM24","HMS24","HM12","HMS12"
        channelNumsOnly = false,    -- (disabled)
      },

      -- Edit Mode anchor for the Copy Chat window
      copyFrame = {
        point         = "CENTER",
        relativeTo    = "UIParent",
        relativePoint = "CENTER",
        x             = 0,
        y             = 0,

        -- Copy window size (persisted)
        w             = 600,
        h             = 350,
      },

      -- Copy window custom style (independent of Theme background/border colors)
      copyWindowStyle = {
        bg = { 0.05, 0.05, 0.05, 0.92 },     -- r,g,b,a
        border = { 0.20, 0.20, 0.20, 1.00 }, -- r,g,b,a
        borderSize = 1,                      -- pixels
      },

      -- Chat window shell style (independent of Theme preset colors)
      chatWindowStyle = {
        bg = { 0.05, 0.05, 0.05, 1.00 },     -- r,g,b,a (opaque like your current shell)
        border = { 0.20, 0.20, 0.20, 1.00 }, -- r,g,b,a
        borderSize = 1,                      -- pixels
      },

      chatTypography = {
        message = {
          useGlobalFont = true,
        },
        tab = {
          useGlobalFont = true,
        },
        input = {
          useGlobalFont = true,
        },
      },

      -- Edit Mode layout for the addon-owned primary chat holder.
      chatFrame1 = {
        point         = "BOTTOMLEFT",
        relativeTo    = "UIParent",
        relativePoint = "BOTTOMLEFT",
        x             = 32,
        y             = 32,
        width         = 430,
        height        = 180,
      },

      chatFade = {
        fadeWindow = true,
        windowDelay = 2,
        windowFadeInAlpha = 1,
        windowFadeOutAlpha = 0,
        windowFadeInDuration = 0.3,
        windowFadeOutDuration = 0.3,
        enabled = true,
        idleDelay = 100,
        fadeUndockedTabs = false,
        fadeTabsNoBackdrop = true,
      },
    },
  }
