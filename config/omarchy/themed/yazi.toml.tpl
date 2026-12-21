# Yazi colors from the current Omarchy theme (rendered on every theme change).
# Template: ~/.config/omarchy/themed/yazi.toml.tpl
# ~/.config/yazi/theme.toml links to the rendered copy.

[mgr]
cwd = { fg = "{{ magenta }}", bold = true }
hovered         = { fg = "{{ mix foreground background 15% }}" }
preview_hovered = {}
find_keyword  = { fg = "{{ yellow }}", italic = true }
find_position = { fg = "{{ magenta }}", bg = "reset", italic = true }
marker_copied   = { fg = "{{ green }}", bg = "{{ green }}" }
marker_cut      = { fg = "{{ red }}", bg = "{{ red }}" }
marker_marked   = { fg = "{{ cyan }}", bg = "{{ cyan }}" }
marker_selected = { fg = "{{ yellow }}", bg = "{{ yellow }}" }
count_copied   = { fg = "{{ background }}", bg = "{{ green }}" }
count_cut      = { fg = "{{ background }}", bg = "{{ red }}" }
count_selected = { fg = "{{ background }}", bg = "{{ yellow }}" }
border_symbol = "│"
border_style  = { fg = "{{ mix foreground background 15% }}" }

# spf look: no highlight bar or underline, the hovered file gets a chevron instead.
[indicator]
parent  = {}
current = {}
preview = {}
padding = { open = "", close = "" }

[tabs]
active   = { fg = "{{ background }}", bg = "{{ magenta }}", bold = true }
inactive = { fg = "{{ magenta }}", bg = "{{ lighter_background }}" }

[mode]
normal_main = { fg = "{{ background }}", bg = "{{ mix foreground background 15% }}", bold = true }
normal_alt  = { fg = "{{ mix foreground background 15% }}", bg = "{{ lighter_background }}" }
select_main = { fg = "{{ background }}", bg = "{{ green }}", bold = true }
select_alt  = { fg = "{{ green }}", bg = "{{ lighter_background }}" }
unset_main  = { fg = "{{ background }}", bg = "{{ red }}", bold = true }
unset_alt   = { fg = "{{ red }}", bg = "{{ lighter_background }}" }

[status]
perm_type  = { fg = "{{ mix foreground background 15% }}" }
perm_read  = { fg = "{{ yellow }}" }
perm_write = { fg = "{{ red }}" }
perm_exec  = { fg = "{{ green }}" }
perm_sep   = { fg = "{{ dark_foreground }}" }
progress_label  = { fg = "{{ mix foreground background 15% }}", bold = true }
progress_normal = { fg = "{{ mix foreground background 15% }}", bg = "{{ selection }}" }
progress_error  = { fg = "{{ red }}", bg = "{{ selection }}" }

[input]
border   = { fg = "{{ mix foreground background 15% }}" }
title    = {}
value    = {}
selected = { reversed = true }

[confirm]
border = { fg = "{{ mix foreground background 15% }}" }
title  = { fg = "{{ mix foreground background 15% }}" }

[pick]
border   = { fg = "{{ mix foreground background 15% }}" }
active   = { fg = "{{ magenta }}" }
inactive = {}

[cmp]
border = { fg = "{{ mix foreground background 15% }}" }

[tasks]
border  = { fg = "{{ mix foreground background 15% }}" }
title   = {}
hovered = { underline = true }

[which]
mask            = { bg = "{{ lighter_background }}" }
cand            = { fg = "{{ cyan }}" }
rest            = { fg = "{{ dark_foreground }}" }
desc            = { fg = "{{ magenta }}" }
separator       = "  "
separator_style = { fg = "{{ muted }}" }

[help]
on      = { fg = "{{ cyan }}" }
run     = { fg = "{{ magenta }}" }
hovered = { reversed = true, bold = true }
footer  = { fg = "{{ lighter_background }}", bg = "{{ mix foreground background 15% }}" }

# Git status signs (git plugin).
[git]
untracked = { fg = "{{ cyan }}" }
unstaged  = { fg = "{{ yellow }}" }
staged    = { fg = "{{ green }}" }
added     = { fg = "{{ green }}", bold = true }
deleted   = { fg = "{{ red }}", bold = true }
updated   = { fg = "{{ orange }}" }
ignored   = { fg = "{{ muted }}" }

[filetype]
rules = [
	{ mime = "image/*", fg = "{{ cyan }}" },
	{ mime = "{audio,video}/*", fg = "{{ yellow }}" },
	{ mime = "application/{zip,rar,7z*,tar,gzip,xz,zstd,bzip*,lzma,compress,archive,cpio,arj,xar,ms-cab*}", fg = "{{ magenta }}" },
	{ mime = "application/{pdf,doc,rtf}", fg = "{{ green }}" },
	{ url = "*", is = "orphan", fg = "{{ red }}" },
	{ url = "*", is = "exec", fg = "{{ green }}" },
	{ url = "*/", fg = "{{ mix foreground background 15% }}" },
	{ url = "*", fg = "{{ mix foreground background 15% }}" },
]

# Plain folder icons in lavender (half the theme's blue, half its pink) (named folders keep their own icons).
[icon]
prepend_conds = [
	{ if = "dir", text = "", fg = "{{ mix blue magenta 50% }}" },
]

# Colors for the spf-look plugin (sidebar icons, panel text).
[spf]
text    = { fg = "{{ mix foreground background 15% }}" }
grey    = { fg = "{{ mix foreground background 45% }}" }
red     = { fg = "{{ red }}" }
green   = { fg = "{{ green }}" }
yellow  = { fg = "{{ yellow }}" }
blue    = { fg = "{{ blue }}" }
magenta = { fg = "{{ magenta }}" }
cyan    = { fg = "{{ cyan }}" }
orange  = { fg = "{{ orange }}" }
folder  = { fg = "{{ mix blue magenta 50% }}" }
