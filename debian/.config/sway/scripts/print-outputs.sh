#!/usr/bin/env bash
# Usage: print-outputs.sh
# Prints the current monitor layout as lines for the Sway config. Use it after
# arranging monitors in wdisplays, which does not save anything itself.
set -euo pipefail

# Monitors are named by make, model and serial, because port names such as DP-6
# can change. Monitors that are off are only a comment: saving "disable" for the
# laptop screen could leave you with no picture without an external monitor.
swaymsg -t get_outputs -r | jq -r '
    .[]
    | (if .make == "Unknown" or .serial == "Unknown" then .name
       else "\"\(.make) \(.model) \(.serial)\"" end) as $id
    | if .active then
        "output \($id) mode \(.current_mode.width)x\(.current_mode.height)@\(.current_mode.refresh / 1000)Hz"
        + " position \(.rect.x) \(.rect.y) scale \(.scale) transform \(.transform)"
      else "# \($id) is off, not saved" end'
