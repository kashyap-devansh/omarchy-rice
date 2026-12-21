# fish: same setup as ~/.bashrc (+ Omarchy's bash defaults), plus fish's own
# highlighting, autosuggestions and completions. Colours are the terminal's
# 16 theme colours, so everything follows the active Omarchy theme.

# ---------------------------------------------------------------- environment
set -q OMARCHY_PATH; or set -gx OMARCHY_PATH /usr/share/omarchy
set -q EDITOR; or set -gx EDITOR "omarchy-launch-editor --inline"
set -gx SUDO_EDITOR $EDITOR
set -q BROWSER; or set -gx BROWSER omarchy-launch-browser
set -gx BAT_THEME ansi
set -gx MANROFFOPT -c
set -gx MANPAGER "sh -c 'col -bx | bat -l man -p'"
# mise in shims mode (same as the bash setup: no per-prompt mise cost)
fish_add_path -g $HOME/.local/share/mise/shims $HOME/.local/share/mise/command-wrappers/bin
fish_add_path -g -a $HOME/.local/bin $HOME/.spicetify

status is-interactive; or return

# ---------------------------------------------------------------- fastfetch first
# Same riced fetch as bash; the layout shrinks to fit small tiled windows.
# Inside nvim's terminal (can't show images): the small-window layout,
# no logo, unless a layout was already chosen with -c (e.g. the mini one).
function fastfetch
    if test -n "$NVIM"; and not contains -- -c $argv; and not contains -- --config $argv
        command fastfetch -c ~/.config/fastfetch/rice/compact.jsonc $argv
    else
        command fastfetch $argv
    end
end
function fetch
    set -l c $COLUMNS; set -l l $LINES; set -l d ~/.config/fastfetch
    if test $c -ge 85 -a $l -ge 21
        fastfetch $argv
    else if test $c -ge 36 -a $l -ge 15
        fastfetch -c $d/rice/compact.jsonc $argv
    else if test $c -ge 24 -a $l -ge 7
        fastfetch -c $d/rice/mini.jsonc $argv
    end
end
function fish_greeting; end
clear
fetch

# Redraw the fetch when the window is resized, until the first command runs.
function _fetch_resize --on-signal WINCH
    clear; fetch; commandline -f repaint
end
function _fetch_seen --on-event fish_preexec
    functions -e _fetch_resize _fetch_seen
end

# ---------------------------------------------------------------- colours (theme)
set -g fish_color_command blue
set -g fish_color_keyword magenta
set -g fish_color_param cyan
set -g fish_color_option cyan
set -g fish_color_quote yellow
set -g fish_color_escape cyan
set -g fish_color_operator magenta
set -g fish_color_redirection cyan --bold
set -g fish_color_end green --bold
set -g fish_color_error red --bold
set -g fish_color_comment brblack
set -g fish_color_autosuggestion brblack
set -g fish_color_valid_path --underline
set -g fish_color_cwd blue
set -g fish_color_selection --background=brblack
set -g fish_color_search_match --background=brblack
set -g fish_color_history_current --bold
set -g fish_pager_color_prefix blue --bold --underline
set -g fish_pager_color_completion normal
set -g fish_pager_color_description yellow --italics
set -g fish_pager_color_progress brblack
set -g fish_pager_color_selected_background --background=brblack

# Coloured man pages when they open in less (bat is the default pager above)
set -gx LESS_TERMCAP_md (printf '\e[1;34m')
set -gx LESS_TERMCAP_me (printf '\e[0m')
set -gx LESS_TERMCAP_us (printf '\e[3;32m')
set -gx LESS_TERMCAP_ue (printf '\e[0m')
set -gx LESS_TERMCAP_so (printf '\e[30;45m')
set -gx LESS_TERMCAP_se (printf '\e[0m')
set -gx GROFF_NO_SGR 1

# ---------------------------------------------------------------- aliases
# Files (ls as a grid; ll for the long view)
alias ls 'eza --group-directories-first --icons=auto'
alias ll 'eza -lh --group-directories-first --icons=auto'
alias lsa 'ls -a'
alias lt 'eza --tree --level=2 --long --icons --git'
alias lta 'lt -a'

if test "$TERM" = xterm-kitty
    alias ff "fzf --preview 'case \$(file --mime-type -b {}) in image/*) kitty icat --clear --transfer-mode=memory --stdin=no --place=\${FZF_PREVIEW_COLUMNS}x\${FZF_PREVIEW_LINES}@0x0 {} ;; *) bat --style=numbers --color=always {} ;; esac'"
else
    alias ff "fzf --preview 'bat --style=numbers --color=always {}'"
end
function eff; set -l f (ff); and eval $EDITOR (string escape -- $f); end
function sff
    if test (count $argv) -eq 0; echo "Usage: sff <destination> (e.g. sff host:/tmp/)"; return 1; end
    set -l file (find . -type f -printf '%T@\t%p\n' | sort -rn | cut -f2- | ff)
    and test -n "$file"; and scp "$file" $argv[1]
end
function open; xdg-open $argv >/dev/null 2>&1 &; disown; end

# Directories
abbr -a -- .. 'cd ..'
abbr -a -- ... 'cd ../..'
abbr -a -- .... 'cd ../../..'

# Tools
alias a 'omarchy-agent --inline'
alias c 'opencode --auto'
alias cx 'printf "\033[2J\033[3J\033[H" && claude --permission-mode auto'
alias cy 'codex --approve-for-me'
alias d docker
alias r rails
alias t 'tmux attach || tmux new -s Work'
alias h herdr
alias ic 'tdl c'
alias ix 'tdl cx'
alias icx 'tdl c cx'
alias mup 'MISE_MINIMUM_RELEASE_AGE=0 mise up'
function n; if test (count $argv) -eq 0; command nvim .; else; command nvim $argv; end; end

# Git
alias g git
alias gcm 'git commit -m'
alias gcam 'git commit -a -m'
alias gcad 'git commit -a --amend'

# Colour
alias grep 'grep --color=auto'
alias diff 'diff --color=auto'
alias ip 'ip -color=auto'

# Yours
alias cls clear
alias start fetch
alias clock peaclock

# ---------------------------------------------------------------- Omarchy's bash helpers
# compress, ga/gd (worktrees), ssh (auto-reconnect), tdl/tsl (tmux), hdl/hsl
# (herdr), fip/dip/lip, iso2sd, format-drive... run in bash exactly as before;
# if one changes directory, fish follows it.
function _bash_fn
    set -l tmp (mktemp)
    bash -c 'source "$OMARCHY_PATH/default/bash/rc" >/dev/null 2>&1; "$@"; s=$?; pwd > "'$tmp'"; exit $s' _ $argv
    set -l s $status
    set -l d (cat $tmp 2>/dev/null); rm -f $tmp
    if test -n "$d" -a -d "$d" -a "$d" != "$PWD"; builtin cd $d; end
    return $s
end
for fn in (cat $OMARCHY_PATH/default/bash/fns/* | string match -rg '^([a-zA-Z][a-zA-Z0-9-]*)\(\)')
    function $fn --inherit-variable fn
        _bash_fn $fn $argv
    end
end

# ---------------------------------------------------------------- tools
# Init scripts are cached and regenerated only when the tool is updated.
function _cached_init --argument-names name
    set -l bin (command -v $name); or return
    set -l cache $HOME/.cache/fish/init-$name.fish
    if not test -f $cache; or test $bin -nt $cache
        mkdir -p (path dirname $cache)
        switch $name
            case starship; starship init fish --print-full-init >$cache
            case zoxide;   zoxide init fish >$cache
            case fzf;      fzf --fish >$cache
        end
    end
    source $cache
end
_cached_init starship
_cached_init zoxide
_cached_init fzf

# try: loaded on first use (its init starts Ruby, ~190 ms)
function try
    functions -e try
    SHELL=(command -v fish) command try init ~/Work/tries 2>/dev/null | source
    try $argv
end

# cd through zoxide, same as Omarchy's bash `zd`
function zd
    if test (count $argv) -eq 0
        builtin cd ~
    else if test -d "$argv[1]"
        builtin cd $argv[1]
    else
        z $argv; or begin; echo "Error: Directory not found"; return 1; end
        printf "\U000F17A9 "; pwd
    end
end
alias cd zd
