#!/usr/bin/env bash
# Usage: brightness.sh up|down
# Changes the screen brightness by 5%, never below about 1%, so the screen
# never goes fully dark. Used by the brightness keys and by Waybar.
set -euo pipefail

# The range differs between screens. Fails on computers without a backlight.
max="$(brightnessctl -c backlight max 2> /dev/null)" || exit 0
min=$((max / 100))
((min > 0)) || min=1

case "${1:-}" in
    up) brightnessctl -q -c backlight set 5%+ ;;
    down) brightnessctl -q -c backlight --min-value="$min" set 5%- ;;
    *)
        echo "Usage: $0 up|down" >&2
        exit 2
        ;;
esac
