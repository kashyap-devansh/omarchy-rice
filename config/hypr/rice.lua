-- Minimal rice: small polish on top of looknfeel.lua. Close to the original
-- look (tight gaps, catppuccin), just softer and glassier.
-- Disable: delete the require("hypr.rice") line in hyprland.lua.

hl.config({
  general = {
    gaps_in = 4,
    gaps_out = { top = 6, right = 12, bottom = 12, left = 12 },
    border_size = 2,
  },

  decoration = {
    rounding = 10,
    rounding_power = 2.0,

    shadow = {
      enabled = true,
      range = 18,
      render_power = 3,
      offset = { 0, 4 },
      color = "rgba(11111b66)",
      color_inactive = "rgba(11111b33)",
    },

    -- Only windows that are actually transparent (kitty, zen) get blurred.
    blur = {
      enabled = true,
      size = 6,
      passes = 3,
      noise = 0.015,
      contrast = 1.0,
      brightness = 0.85,
      vibrancy = 0.2,
      ignore_opacity = true,
      new_optimizations = true,
      xray = false,
      popups = true,
    },
  },
})

-- Soft corners on app windows (looknfeel.lua forces 0; this wins because it loads later).
o.window(".*", { rounding = 10 })

-- Frosted menus and notifications.
hl.layer_rule({ match = { namespace = "^omarchy-(menu|notifications|osd|clipboard|emojis|reminders)$" }, blur = true, ignore_alpha = 0.5 })

-- Calm animations: quick ease-out, gentle pop-in, no bounce.
hl.curve("minimalOut", { type = "bezier", points = { { 0.16, 1 }, { 0.3, 1 } } })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 3.5, bezier = "minimalOut", style = "popin 92%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 2.5, bezier = "minimalOut", style = "popin 92%" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 3.5, bezier = "minimalOut" })
hl.animation({ leaf = "fadeIn", enabled = true, speed = 2.5, bezier = "minimalOut" })
hl.animation({ leaf = "fadeOut", enabled = true, speed = 2, bezier = "minimalOut" })
