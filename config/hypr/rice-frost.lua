-- Frosted-ice frame and bar. Loads after the toggles so it wins over the
-- Glassy bar's lighter blur. Delete the require line in hyprland.lua to undo.
hl.config({
  decoration = {
    blur = {
      enabled = true,
      size = 9,
      passes = 3,
      noise = 0.03,        -- frosted grain
      contrast = 0.95,
      brightness = 0.9,
      vibrancy = 0.3,
      vibrancy_darkness = 0.2,
      new_optimizations = true,
      xray = false,
      popups = true,
      special = true,
    },
  },
})

-- Blur behind the bar strip and the screen frame (the hole stays clear).
hl.layer_rule({ match = { namespace = "^omarchy-bar(-frame)?$" }, blur = true, ignore_alpha = 0.2 })
