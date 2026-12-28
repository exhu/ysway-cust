#!/usr/bin/env bash
# Usage: auto-laptop-screen.sh [laptop output, default eDP-1]
# Runs in the background: turns the laptop screen off while an external monitor
# is in use, and back on when there is none.
set -euo pipefail

laptop="${1:-eDP-1}"

# Sway starts this on every reload; keep only one copy per session. The lock is
# not passed on to swaymsg and jq (9>&-), which can outlive a killed script.
exec 9> "$SWAYSOCK.auto-laptop-screen.lock"
flock -n 9 || exit 0

update() {
    local action
    # Only act when the state is wrong: our own change also causes an event.
    action="$(swaymsg -t get_outputs -r | jq -r --arg laptop "$laptop" '
        (map(select(.name != $laptop and .active)) | length > 0) as $external
        | .[] | select(.name == $laptop)
        | if $external and .active then "disable"
          elif ($external or .active) | not then "enable"
          else empty end')" || return 0
    [[ -z "$action" ]] || swaymsg -q "output $laptop $action" || true
}

# Workspace events are only needed for "reload", which resets the outputs.
{
    echo start
    swaymsg -m -t subscribe '["output", "workspace"]' 9>&- |
        jq --unbuffered -r 'select(.change == "unspecified" or .change == "reload") | .change' 9>&-
} | while read -r _; do update; done
