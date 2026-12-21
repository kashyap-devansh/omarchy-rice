-- Desktop TUI widgets (see ~/.local/bin/rice-widgets). Delete the require line
-- in hyprland.lua to turn them off.
o.launch_on_start(os.getenv("HOME") .. "/.local/bin/rice-widgets start")

-- Edit mode: drag with Super + left mouse, resize with Super + right mouse.
o.bind("SUPER + SHIFT + CTRL + W", "Widgets: edit / save layout", os.getenv("HOME") .. "/.local/bin/rice-widgets toggle")

-- Frosted glass behind the widgets.
hl.layer_rule({ match = { namespace = "^rice-widget-.*$" }, blur = true, ignore_alpha = 0.1 })
o.window({ class = "^rice-widget-edit$" }, { float = true })

-- Hide / show all widgets.
o.bind("SUPER + SHIFT + CTRL + H", "Widgets: hide / show", os.getenv("HOME") .. "/.local/bin/rice-widgets visibility")
