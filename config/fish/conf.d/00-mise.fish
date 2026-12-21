# mise in shims mode, as in the bash setup: skip the per-shell `mise activate`
# (~95 ms). The shims are put on PATH in config.fish.
set -gx MISE_FISH_AUTO_ACTIVATE 0
