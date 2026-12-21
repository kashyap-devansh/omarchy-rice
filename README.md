# omarchy-rice

My [Omarchy](https://omarchy.org) (Hyprland) setup. It has a floating "dynamic island" bar, frosted glass, desktop TUI widgets, a custom lock screen and a translucent kitty with fish.

![desktop](screenshots/desktop.png)
![terminal](screenshots/terminal.png)
![tiled](screenshots/tiled.png)
![yazi](screenshots/yazi.png)

> Built on **Omarchy** (Hyprland, Lua config). It won't work as-is on plain Arch/Hyprland, because the bar, lock screen and theme are Omarchy shell plugins.

## What's inside

| Part | Files |
|------|-------|
| **Theme**: colors with a mauve → blue gradient window border, plus shell colors | `config/omarchy/themes/` |
| **Wallpapers**, including an animated intro for the cherry-tree one | `config/omarchy/backgrounds/` |
| **Pill bar**: dynamic-island style bar | `config/omarchy/plugins/kashyap-devansh.pillbar/` |
| **Workspaces, stats and AI-agent usage** bar widgets | `config/omarchy/plugins/kashyap-devansh.{workspaces,stats,agents}/` |
| **Lock screen** with a music visualizer | `config/omarchy/plugins/kashyap-devansh.lock/`, `config/omarchy/lock/` |
| Bar layout | `config/omarchy/shell.json`, `config/omarchy/shell.toml` |
| **Hyprland**: gaps, shadows, frosted blur, sharp windows, slide animation | `config/hypr/rice*.lua` |
| **Desktop widgets**: clock, calendar, sysmon, fetch, visualizer, music, quote | `config/rice-widgets/`, `local/bin/rice-widgets` |
| **Terminal**: kitty (60% opacity), fish, starship | `config/kitty/`, `config/fish/`, `config/starship.toml` |
| fastfetch and cava, recolored on every theme change | `config/fastfetch/`, `config/cava/`, `config/omarchy/hooks/theme-set.d/` |
| **Yazi** in a superfile-style layout (sidebar, boxed file panel, Processes / Metadata / Clipboard panels), git status, colors that follow the theme | `config/yazi/`, `config/omarchy/themed/yazi.toml.tpl` |
| Instant terminals (a pre-warmed kitty) | `local/bin/kitty-fast` |
| Wallpaper + theme picker | `local/bin/wallpaper-theme-picker` |

## Install

```bash
git clone https://github.com/kashyap-devansh/omarchy-rice
cd omarchy-rice
./install.sh
```

Options:

- `--no-fish`: keep bash (or your current shell) inside kitty
- `--no-deps`: don't install packages (kitty, cava, fish, starship, eza, zoxide, fzf, bat, socat, imagemagick, iw, yazi)

The installer:

1. Copies everything into `~/.config` and `~/.local/bin`. **Any file it replaces is backed up first** to `~/.config/rice-backup-<date>/`.
2. Adds four `require("hypr.rice…")` lines to `~/.config/hypr/hyprland.lua`. Your own bindings, monitors and input files are left alone.
3. Applies the theme and wallpaper, then reloads Hyprland and the shell.

Log out and back in once so the kitty daemon and the widgets start automatically.

## Keybindings added

| Keys | Action |
|------|--------|
| `Super + Return` | Terminal (instant kitty) |
| `Super + Alt + W` | Wallpaper & theme picker |
| `Super + Shift + Ctrl + W` | Widgets: edit mode (drag with `Super + LMB`, resize with `Super + RMB`), press again to save |
| `Super + Shift + Ctrl + H` | Widgets: hide / show |

### Yazi

Yazi keeps its own keys, with superfile-style arrows on top:

| Keys | Action |
|------|--------|
| `↑` `↓` / `j` `k` | Move (in the sidebar too, while it has focus) |
| `←` | Parent folder |
| `→` / `Enter` | Enter a folder, or open a file in its app. Text and code files stay put |
| `e` | Open in your editor |
| `g` `s` | Focus the sidebar: `j` `k` or arrows move, `l` / `Enter` jumps there, `h` / `Esc` goes back |
| `g` `p` | Pin / unpin the current folder |
| `Esc` | Cancel a selection / search / filter; quit when there's nothing to cancel |
| `~` or `F1` | Every yazi key |

## Customizing

- **Widgets** are positioned for **1920×1080**. Rearrange them with `Super + Shift + Ctrl + W`, or try a preset: `rice-layout` lists them, and `rice-layout B` applies one. Turn widgets on or off with `rice-widgets enable bonsai` or `rice-widgets disable quote`.
- **Lock screen**: replace `~/.config/omarchy/lock/background.png`, and add a profile picture at `~/.config/omarchy/lock/avatar.jpg`.
- **Weather / world clock** cities live in `~/.config/omarchy/shell.json` (`omarchy.elsewhen`).
- **Wallpaper intro animation**: `omarchy theme bg intro enable`.
- **Undo**: delete the `require("hypr.rice…")` lines from `hyprland.lua`, then copy your files back from the backup folder.

## Credits

- [Omarchy](https://omarchy.org) by DHH and contributors.
- Wallpapers belong to their original artists. They're included here for convenience only.
