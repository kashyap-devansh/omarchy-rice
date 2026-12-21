#!/bin/bash
# Install this rice on top of an existing Omarchy setup.
#
#   ./install.sh            install everything (backs up anything it replaces)
#   ./install.sh --no-fish  keep your current interactive shell in kitty
#   ./install.sh --no-deps  skip installing packages
#
# Every file this script replaces is copied to ~/.config/rice-backup-<time>/ first.

set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP="$HOME/.config/rice-backup-$(date +%Y%m%d-%H%M%S)"
WITH_FISH=1 WITH_DEPS=1
for arg in "$@"; do
  case $arg in
    --no-fish) WITH_FISH=0 ;;
    --no-deps) WITH_DEPS=0 ;;
    -h|--help) sed -n '2,9p' "$0"; exit 0 ;;
    *) echo "Unknown option: $arg"; exit 1 ;;
  esac
done

say() { printf '\033[1;35m::\033[0m %s\n' "$*"; }

command -v omarchy >/dev/null || { echo "This rice needs Omarchy (https://omarchy.org)."; exit 1; }

# ------------------------------------------------------------------ packages
if (( WITH_DEPS )); then
  pkgs=(kitty cava starship eza zoxide fzf bat socat imagemagick iw python yazi)
  (( WITH_FISH )) && pkgs+=(fish)
  say "Installing missing packages: ${pkgs[*]}"
  omarchy pkg add "${pkgs[@]}"
fi

# ------------------------------------------------------------------ copy files
# install_tree <src dir in repo> <destination dir>
install_tree() {
  local src=$1 dst=$2 rel
  while IFS= read -r -d '' f; do
    rel=${f#"$src"/}
    if [[ -e $dst/$rel ]]; then
      mkdir -p "$BACKUP/$(dirname "${dst#"$HOME"/}/$rel")"
      cp -a "$dst/$rel" "$BACKUP/${dst#"$HOME"/}/$rel"
    fi
    mkdir -p "$(dirname "$dst/$rel")"
    cp -a "$f" "$dst/$rel"
  done < <(find "$src" -type f -print0)
}

say "Copying configs into ~/.config (backup: $BACKUP)"
install_tree "$REPO/config" "$HOME/.config"
install_tree "$REPO/local/bin" "$HOME/.local/bin"
chmod +x "$HOME"/.local/bin/{rice-widgets,rice-layout,rice-fastfetch-colors,kitty-fast,wallpaper-theme-picker,gfetch}
chmod +x "$HOME"/.config/omarchy/hooks/theme-set.d/* "$HOME"/.config/rice-widgets/bin/widget.py

# Cava reads its colors from the theme Omarchy renders from cava.theme.tpl.
ln -sfn "$HOME/.local/state/omarchy/current/theme/cava.theme" "$HOME/.config/cava/themes/omarchy"

# Yazi reads its colors from the theme Omarchy renders from yazi.toml.tpl.
YAZI_THEME="$HOME/.config/yazi/theme.toml"
if [[ -e $YAZI_THEME && ! -L $YAZI_THEME ]]; then
  mkdir -p "$BACKUP/.config/yazi" && cp -a "$YAZI_THEME" "$BACKUP/.config/yazi/"
fi
ln -sfn "$HOME/.local/state/omarchy/current/theme/yazi.toml" "$YAZI_THEME"
# Git status plugin for yazi (pinned in package.toml).
command -v ya >/dev/null && ya pkg install >/dev/null 2>&1 || echo "warning: run 'ya pkg install' to fetch yazi's git plugin."

if (( ! WITH_FISH )); then
  sed -i 's|^shell /usr/bin/fish|# shell /usr/bin/fish|' "$HOME/.config/kitty/kitty.conf"
fi

# ------------------------------------------------------------------ hyprland
HYPR="$HOME/.config/hypr/hyprland.lua"
if [[ -f $HYPR ]]; then
  mkdir -p "$BACKUP/.config/hypr" && cp -a "$HYPR" "$BACKUP/.config/hypr/"
  add_before_toggles() {
    grep -qF "$1" "$HYPR" && return
    sed -i "s|^require(\"default.hypr.toggles\")|$1\n&|" "$HYPR"
  }
  add_at_end() { grep -qF "$1" "$HYPR" || printf '%s\n' "$1" >>"$HYPR"; }
  add_before_toggles 'require("hypr.rice") -- minimal rice (delete this line to disable)'
  add_before_toggles 'require("hypr.rice-extras") -- rice rules and bindings (delete to disable)'
  add_at_end 'require("hypr.rice-frost") -- frosted frame/bar (delete to disable)'
  add_at_end 'require("hypr.rice-widgets") -- desktop TUI widgets (delete to disable)'
else
  echo "warning: $HYPR not found; add the hypr.rice* requires yourself (see README)."
fi

# ------------------------------------------------------------------ apply
say "Applying the theme"
omarchy theme set catppuccin || true
omarchy theme bg set "$HOME/.config/omarchy/backgrounds/catppuccin/anime-e83jg8.jpg" 2>/dev/null || true

if [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]]; then
  hyprctl reload >/dev/null
  errors=$(hyprctl configerrors 2>/dev/null || true)
  [[ -z $errors || $errors == "no errors"* ]] || { echo "Hyprland config errors:"; echo "$errors"; }
  omarchy restart shell >/dev/null 2>&1 || true
  "$HOME/.local/bin/rice-widgets" start || true
fi

say "Done. Log out and back in once so kitty-fast and the widgets autostart."
echo "   Backup of replaced files: $BACKUP"
echo "   Widgets are placed for 1920x1080: Super+Shift+Ctrl+W to rearrange."
