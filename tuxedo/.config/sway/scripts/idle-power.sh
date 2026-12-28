#!/usr/bin/env bash
# Usage: idle-power.sh dim | idle | active | woke
# Called by swayidle (see the end of the Sway config):
#   dim     short idle time reached: screens off, on battery only
#   idle    long idle time reached: screens off; suspend once on battery
#   active  input again: screens on, cancel the suspend
#   woke    back from suspend: screens on, count the idle time again
set -euo pipefail

regrace=900 # seconds without input after waking up before going idle again
# Exists while idle. Its content tells which background copy is the current one.
marker="$SWAYSOCK.idle"

screens() { swaymsg -q "output * power $1"; }
current() { [[ "$(cat -- "$marker" 2> /dev/null)" == "$BASHPID" ]]; }

# wait_idle <delay>: after the delay, turn the screens off and suspend as soon
# as the laptop is on battery, even if it is unplugged much later.
wait_idle() {
    echo "$BASHPID" > "$marker"
    sleep "$1"
    current || return 0
    screens off
    # swaymsg fails once this Sway session has ended
    while current && swaymsg -q -t get_version > /dev/null 2>&1; do
        if ! systemd-ac-power && systemctl suspend; then
            return 0
        fi
        sleep 10
    done
}

case "${1:-}" in
    dim) systemd-ac-power || screens off ;;
    idle) wait_idle 0 > /dev/null 2>&1 & ;;
    active)
        rm -f -- "$marker"
        screens on
        ;;
    woke)
        screens on
        # Without input since before the suspend, swayidle does not start its
        # timers again, so an accidental wake-up would drain the battery.
        if [[ -e "$marker" ]]; then
            wait_idle "$regrace" > /dev/null 2>&1 &
        fi
        ;;
    *)
        echo "Usage: idle-power.sh dim | idle | active | woke" >&2
        exit 2
        ;;
esac
