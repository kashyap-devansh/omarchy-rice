# Catppuccin rice for Omarchy

My Catppuccin Mocha setup for [Omarchy](https://omarchy.org) (Hyprland). It includes a floating "dynamic island" bar, frosted glass, desktop TUI widgets, a custom lock screen and a translucent kitty with fish.

> Built on **Omarchy** (Hyprland, Lua config). It won't work as-is on plain Arch/Hyprland, because the bar, lock screen and theme are Omarchy shell plugins.

## What's inside

| Part | Files |
|------|-------|
| **Theme**: stock Catppuccin plus a mauve → blue gradient border, and shell colors | `config/omarchy/themes/catppuccin/` |
| **Wallpapers**, including an animated intro for the cherry-tree one | `config/omarchy/backgrounds/catppuccin/` |
| **Pill bar**: dynamic-island style bar | `config/omarchy/plugins/kashyap-devansh.pillbar/` |
| **Workspaces, stats and AI-agent usage** bar widgets | `config/omarchy/plugins/kashyap-devansh.{workspaces,stats,agents}/` |
| **Lock screen** with a music visualizer | `config/omarchy/plugins/kashyap-devansh.lock/`, `config/omarchy/lock/` |
| Bar layout | `config/omarchy/shell.json`, `config/omarchy/shell.toml` |
| **Hyprland**: gaps, shadows, frosted blur, sharp windows, slide animation | `config/hypr/rice*.lua` |
| **Desktop widgets**: clock, calendar, sysmon, fetch, visualizer, music, quote | `config/rice-widgets/`, `local/bin/rice-widgets` |
| **Terminal**: kitty (60% opacity), fish, starship | `config/kitty/`, `config/fish/`, `config/starship.toml` |
| fastfetch and cava, recolored on every theme change | `config/fastfetch/`, `config/cava/`, `config/omarchy/hooks/theme-set.d/` |
| Instant terminals (a pre-warmed kitty) | `local/bin/kitty-fast` |
| Wallpaper + theme picker | `local/bin/wallpaper-theme-picker` |

## Install

```bash
git clone https://github.com/kashyap-devansh/omarchy-catppuccin-rice
cd omarchy-catppuccin-rice
./install.sh
```

Options:

- `--no-fish`: keep bash (or your current shell) inside kitty
- `--no-deps`: don't install packages (kitty, cava, fish, starship, eza, zoxide, fzf, bat, socat, imagemagick, iw)

The installer:

1. Copies everything into `~/.config` and `~/.local/bin`. **Any file it replaces is backed up first** to `~/.config/catppuccin-rice-backup-<date>/`.
2. Adds four `require("hypr.rice…")` lines to `~/.config/hypr/hyprland.lua`. Your own bindings, monitors and input files are left alone.
3. Applies the Catppuccin theme and wallpaper, then reloads Hyprland and the shell.

Log out and back in once so the kitty daemon and the widgets start automatically.

## Keybindings added

| Keys | Action |
|------|--------|
| `Super + Return` | Terminal (instant kitty) |
| `Super + Alt + W` | Wallpaper & theme picker |
| `Super + I` / `Super + Shift + I` | Island overview / auto-expand toggle |
| `Super + Shift + Ctrl + W` | Widgets: edit mode (drag with `Super + LMB`, resize with `Super + RMB`), press again to save |
| `Super + Shift + Ctrl + H` | Widgets: hide / show |

## Customizing

- **Widgets** are positioned for **1920×1080**. Rearrange them with `Super + Shift + Ctrl + W`, or try a preset: `rice-layout` lists them, and `rice-layout B` applies one. Turn widgets on or off with `rice-widgets enable bonsai` or `rice-widgets disable quote`.
- **Lock screen**: replace `~/.config/omarchy/lock/background.png`, and add a profile picture at `~/.config/omarchy/lock/avatar.jpg`.
- **Weather / world clock** cities live in `~/.config/omarchy/shell.json` (`omarchy.elsewhen`).
- **Wallpaper intro animation**: `omarchy theme bg intro enable`.
- **Undo**: delete the `require("hypr.rice…")` lines from `hyprland.lua`, then copy your files back from the backup folder.

## Credits

- [Omarchy](https://omarchy.org) by DHH and contributors, and the [Catppuccin](https://catppuccin.com) palette.
- Wallpapers belong to their original artists. They're included here for convenience only.
