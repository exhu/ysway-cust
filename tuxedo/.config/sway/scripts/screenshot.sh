#!/usr/bin/env bash
# Usage: screenshot.sh full|area|window
# Saves a PNG to <Pictures>/Screenshots and copies it to the clipboard.
set -euo pipefail

mode="${1:-full}"
pictures="$(xdg-user-dir PICTURES 2>/dev/null || true)"
dir="${pictures:-$HOME/Pictures}/Screenshots"
file="$dir/$(date +%Y-%m-%d_%H-%M-%S).png"
grim_args=()

case "$mode" in
    full) ;;
    area)
        # slurp fails when the selection is cancelled with Escape
        region="$(slurp)" || exit 0
        grim_args=(-g "$region")
        ;;
    window)
        region="$(swaymsg -t get_tree | jq -r '
            [.. | objects | select(.focused? == true and .pid? != null)][0]
            | select(. != null)
            | (.rect.x + .window_rect.x | tostring) + ","
              + (.rect.y + .window_rect.y | tostring) + " "
              + (.window_rect.width | tostring) + "x"
              + (.window_rect.height | tostring)')"
        if [[ -z "$region" ]]; then
            notify-send "Screenshot" "No focused window"
            exit 0
        fi
        grim_args=(-g "$region")
        ;;
    *)
        echo "Usage: $0 full|area|window" >&2
        exit 2
        ;;
esac

mkdir -p -- "$dir"
grim "${grim_args[@]}" "$file"
wl-copy --type image/png < "$file"
notify-send -i "$file" "Screenshot saved" "$file"
