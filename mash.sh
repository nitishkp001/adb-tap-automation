#!/usr/bin/env bash
#
# mash.sh - Hammer a single button as fast as possible for a fixed duration.
#           Built for rapid-tap games (e.g. the Blinkit "LIFT IT" set: fill the
#           bar within 10s). Taps DO register via `input tap`; the trick is rate,
#           so this runs the tap loop ON-DEVICE with parallel workers to beat the
#           per-call JVM/adb overhead.
#
# Usage:
#   ./mash.sh -x <X> -y <Y> [-t <seconds>] [-p <workers>] [-r <radius>] [-s <serial>]
#
#   -x  X coordinate (button center, pixels)   (required)
#   -y  Y coordinate (button center, pixels)   (required)
#   -t  Duration to mash, in seconds           (default: 11)
#   -p  Parallel on-device tap workers         (default: 6)
#       More workers = higher tap rate (each `input` call starts a JVM,
#       so parallelism is what raises throughput). 4-8 is a good range.
#   -r  Jitter radius in px around (x, y)       (default: 25)
#       Keeps taps inside the button but off the exact same pixel.
#   -s  ADB device serial                       (optional)
#
# Example (Blinkit TAP button, measured center 540,2076):
#   ./mash.sh -x 540 -y 2076 -t 11 -p 6
#
# Stop early with Ctrl+C.

set -euo pipefail

X=""; Y=""; DURATION=11; WORKERS=6; RADIUS=25; SERIAL=""

while getopts "x:y:t:p:r:s:h" opt; do
  case "$opt" in
    x) X="$OPTARG" ;;
    y) Y="$OPTARG" ;;
    t) DURATION="$OPTARG" ;;
    p) WORKERS="$OPTARG" ;;
    r) RADIUS="$OPTARG" ;;
    s) SERIAL="$OPTARG" ;;
    h) grep '^#' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Invalid option. Use -h for help." >&2; exit 1 ;;
  esac
done

if [[ -z "$X" || -z "$Y" ]]; then
  echo "Error: -x and -y are required. Use -h for help." >&2
  exit 1
fi

ADB=(adb)
[[ -n "$SERIAL" ]] && ADB+=(-s "$SERIAL")

if ! "${ADB[@]}" get-state >/dev/null 2>&1; then
  echo "Error: no ADB device connected/authorized." >&2
  exit 1
fi

echo "Mashing ($X, $Y) +/-${RADIUS}px with $WORKERS workers for ${DURATION}s ..."

# Build an on-device shell program:
#  - spawn $WORKERS background loops
#  - each loop taps a jittered point around (X,Y) until the deadline
#  - $RANDOM is available in the device's shell (mksh/toybox)
REMOTE='
end=$(( $(date +%s) + '"$DURATION"' ))
w='"$WORKERS"'; cx='"$X"'; cy='"$Y"'; r='"$RADIUS"'
i=0
while [ $i -lt $w ]; do
  (
    while [ $(date +%s) -lt $end ]; do
      dx=$(( RANDOM % (2*r+1) - r ))
      dy=$(( RANDOM % (2*r+1) - r ))
      input tap $((cx+dx)) $((cy+dy))
    done
  ) &
  i=$((i+1))
done
wait
'

# Run it all inside ONE adb shell (no per-tap connection overhead).
"${ADB[@]}" shell "$REMOTE"

echo "Done mashing."
