#!/usr/bin/env bash
# Usage: volume.sh up|down|mute
# Changes the output volume, shows the level in a popup and plays a short
# sound at the new level. Used by the volume keys and by Waybar.
set -euo pipefail

sink=@DEFAULT_AUDIO_SINK@
# Plasma's sound where it is installed, otherwise the freedesktop one
sound=/usr/share/sounds/ocean/stereo/audio-volume-change.oga
[[ -f "$sound" ]] || sound=/usr/share/sounds/freedesktop/stereo/audio-volume-change.oga

# One at a time, so fast scrolling cannot show an old level last
exec 9> "${XDG_RUNTIME_DIR:?}/sway-volume.lock"
flock 9

case "${1:-}" in
    up) wpctl set-volume -l 1 "$sink" 5%+ ;;
    down) wpctl set-volume "$sink" 5%- ;;
    mute) wpctl set-mute "$sink" toggle ;;
    *)
        echo "Usage: $0 up|down|mute" >&2
        exit 2
        ;;
esac

# Prints "Volume: 0.45" or "Volume: 0.45 [MUTED]"
state="$(wpctl get-volume "$sink")"
percent="$(awk '{ printf "%.0f", $2 * 100 }' <<< "$state")"
text="Volume $percent%"
[[ "$state" == *MUTED* ]] && text="Volume muted ($percent%)"

# The synchronous hint replaces the previous popup, the value hint draws a bar.
# A failed popup must not stop the sound.
notify-send -a volume -h string:x-canonical-private-synchronous:volume \
    -h "int:value:$percent" "$text" || true

# Only the latest sound matters, so stop the one still playing
pkill -u "$UID" -f "^paplay $sound" || true
[[ "$state" == *MUTED* ]] && exit 0
# Not pw-play: it cuts short sounds off
paplay "$sound" 9>&- &
