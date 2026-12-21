-- Rice extras: window rules, animation, terminal and bar bindings.
-- Loaded from hyprland.lua right after hypr.rice. Delete the require line to disable.

local HOME = os.getenv("HOME")

hl.config({
  windowrule = {
    -- Translucent terminals and Zen get their background blurred.
    { name = "blur-terminals", match = { class = "^(kitty|Alacritty|com\\.mitchellh\\.ghostty|foot)$" }, blur = true },
    { name = "blur-zen", match = { class = "^(zen)$" }, blur = true },
  },
  general = {
    -- Easier edge resizing on a touchpad: grab a window edge from up to 20 px away.
    resize_on_border = true,
    extend_border_grab_area = 20,
  },
})

-- Workspace switch: 350ms slide with a long ease-out.
hl.curve("workspaceSlide", { type = "bezier", points = { { 0.22, 1 }, { 0.36, 1 } } })
hl.animation({ leaf = "workspaces", enabled = true, speed = 3.5, bezier = "workspaceSlide", style = "slide" })

-- The lock's unlock reveal animates itself; a compositor fade would double it.
hl.layer_rule({ match = { namespace = "omarchy-lock-reveal" }, no_anim = true, animation = "none" })

-- Sharp corners on app windows only; shell menus and popups stay rounded.
o.window(".*", { rounding = 0 })

-- Hidden kitty instance so new terminals open instantly (see ~/.local/bin/kitty-fast).
o.launch_on_start(HOME .. "/.local/bin/kitty-fast --daemon")
o.window("kitty-daemon", { workspace = "special:kittyd silent" })
o.rebind("SUPER + RETURN", "Terminal", HOME .. "/.local/bin/kitty-fast")

-- Pick a wallpaper from any installed theme (applies that theme too).
o.bind("SUPER + ALT + W", "Wallpaper & theme picker", HOME .. "/.local/bin/wallpaper-theme-picker")

-- Dynamic-island bar: overview and auto-expand toggle.
o.bind("SUPER + I", "Toggle island overview", "omarchy-shell -q omarchy.bar toggleOverview")
o.bind("SUPER + SHIFT + I", "Toggle island auto-expand", "omarchy-shell -q omarchy.bar toggleAutoExpand")
