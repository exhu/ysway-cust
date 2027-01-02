#!/usr/bin/env bash
# What happens when you are idle or the screen is locked. The times are in
# idle.conf next to this script; swaywzd edits them.
#
# Usage: idle-power.sh start [key=value ...] | idle | active | lock | woke
#   start    (re)start swayidle with the times of idle.conf; the arguments
#            replace some of them, which is how swaywzd tries settings
#   lock     lock the screen
# swayidle, started by `start`, calls the others:
#   idle     the shortest time is reached: do what is due, and what becomes due
#   active   input again: screens on, stop waiting
#   woke     back from suspend: screens on, count the idle time again
set -euo pipefail

# Exists while idle. Its content tells which background copy is the current one.
marker="$SWAYSOCK.idle"
in_use="$SWAYSOCK.idle-conf"   # the times `start` was given
daemon="$SWAYSOCK.swayidle"    # process id of the main swayidle
watcher="$SWAYSOCK.locked-idle" # process id of the swayidle of the lock screen

# In seconds; 0 is off.
declare -A after=(
    [battery_screen_off]=600 [battery_suspend]=900
    [ac_screen_off]=900 [ac_suspend]=0
    [lock]=0 [locked_screen_off]=0
)

# set_time <key> <seconds or off>: anything else is ignored.
set_time() {
    [[ -n "$1" && -n "${after[$1]+known}" && "$2" =~ ^(off|[0-9]{1,7})$ ]] || {
        echo "idle-power.sh: ignored '$1 $2'" >&2
        return 0
    }
    if [[ "$2" == off ]]; then after[$1]=0; else after[$1]=$((10#$2)); fi
}

# read_times <file>: lines of `<key> <seconds or off>`.
read_times() {
    local key value rest
    [[ -r "$1" ]] || return 0
    while read -r key value rest || [[ -n "$key" ]]; do
        [[ -z "$key" || "$key" == \#* ]] || set_time "$key" "$value"
    done < "$1"
}

# The times `start` used, or those of idle.conf if it has not run.
load_times() {
    if [[ -r "$in_use" ]]; then
        read_times "$in_use"
    else
        read_times "$(dirname -- "$0")/idle.conf"
    fi
}

# The shortest time after which something happens without a lock; 0 if none.
first_time() {
    local key first=0
    for key in battery_screen_off battery_suspend ac_screen_off ac_suspend lock; do
        if ((after[$key] && (!first || after[$key] < first))); then
            first=${after[$key]}
        fi
    done
    echo "$first"
}

screens() { swaymsg -q "output * power $1"; }
locked() { pgrep -u "$UID" -x swaylock > /dev/null; }
current() { [[ "$(cat -- "$marker" 2> /dev/null)" == "$BASHPID" ]]; }

# stop <pid file>: end the swayidle it names and wait until it is gone.
stop() {
    local pid
    pid="$(cat -- "$1" 2> /dev/null)" || return 0
    rm -f -- "$1"
    [[ "$(cat "/proc/$pid/comm" 2> /dev/null)" == swayidle ]] || return 0
    kill "$pid" 2> /dev/null || return 0
    for _ in {1..50}; do
        kill -0 "$pid" 2> /dev/null || return 0
        sleep 0.1
    done
}

# While the screen is locked, a second swayidle turns the screens off. Its time
# counts from the last input, or from now.
watch_locked() {
    local pid
    stop "$watcher"
    ((after[locked_screen_off])) || return 0
    swayidle -w \
        timeout "${after[locked_screen_off]}" "swaymsg -q 'output * power off'" \
        resume "swaymsg -q 'output * power on'" > /dev/null 2>&1 &
    pid=$!
    echo "$pid" > "$watcher"
    # End it after unlocking.
    {
        while locked && kill -0 "$pid"; do sleep 1; done
        [[ "$(cat -- "$watcher")" != "$pid" ]] || stop "$watcher"
    } > /dev/null 2>&1 &
}

lock_screen() {
    locked && return 0
    swaylock -f
    watch_locked
}

# wait_idle <seconds idle already>: turn the screens off, lock and suspend when
# the times for the present power source are reached, even if the laptop is
# plugged in or unplugged much later. The idle time is counted from the sleeps,
# not the clock, so that time spent suspended does not count.
wait_idle() {
    local idle=$1 source key step off_done="" lock_done=""
    echo "$BASHPID" > "$marker"
    # swaymsg fails once this Sway session has ended
    while current && swaymsg -q -t get_version > /dev/null 2>&1; do
        if systemd-ac-power; then source=ac; else source=battery; fi
        if [[ -z "$lock_done" ]] && ((after[lock] && idle >= after[lock])); then
            lock_screen || true
            lock_done=1
        fi
        key=${source}_screen_off
        if [[ -z "$off_done" ]] && ((after[$key] && idle >= after[$key])); then
            screens off
            off_done=1
        fi
        key=${source}_suspend
        if ((after[$key] && idle >= after[$key])) && systemctl suspend; then
            return 0
        fi
        # Sleep until the next time, but look at the power source now and then.
        step=10
        for key in "${!after[@]}"; do
            if ((after[$key] > idle && after[$key] - idle < step)); then
                step=$((after[$key] - idle))
            fi
        done
        sleep "$step"
        idle=$((idle + step))
    done
}

case "${1:-}" in
    start)
        shift
        read_times "$(dirname -- "$0")/idle.conf"
        for arg in "$@"; do set_time "${arg%%=*}" "${arg#*=}"; done
        stop "$daemon"
        rm -f -- "$marker"
        for key in "${!after[@]}"; do echo "$key ${after[$key]}"; done > "$in_use"
        events=(before-sleep "'$0' lock" after-resume "'$0' woke")
        first="$(first_time)"
        if ((first)); then
            events+=(timeout "$first" "'$0' idle" resume "'$0' active")
        fi
        echo "$$" > "$daemon"
        exec swayidle -w "${events[@]}"
        ;;
    idle)
        load_times
        wait_idle "$(first_time)" > /dev/null 2>&1 &
        ;;
    active)
        rm -f -- "$marker"
        screens on
        ;;
    lock)
        load_times
        lock_screen
        ;;
    woke)
        load_times
        screens on
        if locked; then watch_locked; fi
        # Without input since before the suspend, swayidle does not start its
        # timers again, so an accidental wake-up would drain the battery.
        if [[ -e "$marker" ]]; then
            wait_idle 0 > /dev/null 2>&1 &
        fi
        ;;
    *)
        echo "Usage: idle-power.sh start [key=value ...] | idle | active | lock | woke" >&2
        exit 2
        ;;
esac
