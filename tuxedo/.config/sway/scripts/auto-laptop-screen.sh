#!/usr/bin/env bash
# Usage: auto-laptop-screen.sh [laptop output, default eDP-1]
# Runs in the background: turns the laptop screen off while an external monitor
# is in use, and back on when there is none.
set -euo pipefail

laptop="${1:-eDP-1}"

# Keep only one copy per session, even if started again by hand. The lock is
# not passed on to swaymsg and jq (9>&-), which can outlive a killed script.
exec 9> "$SWAYSOCK.auto-laptop-screen.lock"
flock -n 9 || exit 0

# Seconds to wait before turning the laptop screen off. Sway 1.9 must first notice
# that the windows moved to the monitor, or they keep the laptop's scale and look
# distorted, mostly after a suspend: https://github.com/swaywm/sway/issues/8190
settle=1

# Prints "enable" or "disable" if the laptop screen is in the wrong state.
# Our own change also causes an event, so there is often nothing to do.
needed_action() {
    swaymsg -t get_outputs -r | jq -r --arg laptop "$laptop" '
        (map(select(.name != $laptop and .active)) | length > 0) as $external
        | .[] | select(.name == $laptop)
        | if $external and .active then "disable"
          elif ($external or .active) | not then "enable"
          else empty end'
}

update() {
    local action
    action="$(needed_action)" || return 0
    if [[ "$action" == disable ]]; then
        sleep "$settle"
        # The monitor may be gone again
        action="$(needed_action)" || return 0
    fi
    [[ -z "$action" ]] || swaymsg -q "output $laptop $action" || true
}

# Workspace events are only needed for "reload", which resets the outputs.
{
    echo start
    swaymsg -m -t subscribe '["output", "workspace"]' 9>&- |
        jq --unbuffered -r 'select(.change == "unspecified" or .change == "reload") | .change' 9>&-
} | while read -r _; do update; done
