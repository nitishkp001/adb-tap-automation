#!/usr/bin/env bash
#
# getcoord.sh - Read the exact display coordinates of your next physical tap.
#
# Reads the real touchscreen (event8, "chipone-tddi") via getevent and converts
# the raw digitizer value to display pixels. On this device the digitizer is 4x
# the 1080x2400 screen, so display = raw / 4.  (No root needed; getevent read only.)
#
# Usage:
#   ./getcoord.sh [-d <device>] [-t <timeout_sec>] [-s <serial>]
#
#   -d  Input device node      (default: /dev/input/event8)
#   -t  Seconds to wait for a tap (default: 12)
#   -s  ADB device serial      (optional)
#
# Then physically TAP the point you want. It prints the down-point in
# display pixels, ready to paste into tap_loop.sh / mash.sh.

set -euo pipefail

DEV=/dev/input/event8
TIMEOUT=12
SERIAL=""
# Digitizer -> display scale (raw max / screen px). 4320/1080 = 9600/2400 = 4.
SCALE_X=4
SCALE_Y=4

while getopts "d:t:s:h" opt; do
  case "$opt" in
    d) DEV="$OPTARG" ;;
    t) TIMEOUT="$OPTARG" ;;
    s) SERIAL="$OPTARG" ;;
    h) grep '^#' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Invalid option. Use -h for help." >&2; exit 1 ;;
  esac
done

ADB=(adb)
[[ -n "$SERIAL" ]] && ADB+=(-s "$SERIAL")

TMP=$(mktemp)
trap 'rm -f "$TMP"' EXIT

echo ">>> TAP the screen ONCE on your target now (waiting ${TIMEOUT}s) <<<"
timeout "$TIMEOUT" "${ADB[@]}" shell getevent -lt "$DEV" > "$TMP" 2>&1 || true

# Grab the FIRST X and Y position values from the capture (the touch-down point).
rawx_hex=$(grep -m1 "ABS_MT_POSITION_X" "$TMP" | awk '{print $NF}')
rawy_hex=$(grep -m1 "ABS_MT_POSITION_Y" "$TMP" | awk '{print $NF}')

if [[ -z "$rawx_hex" || -z "$rawy_hex" ]]; then
  echo "No touch captured. Try again and tap firmly within the window." >&2
  exit 1
fi

rawx=$((16#$rawx_hex))
rawy=$((16#$rawy_hex))
dispx=$(( rawx / SCALE_X ))
dispy=$(( rawy / SCALE_Y ))

echo "raw:     ($rawx, $rawy)"
echo "display: ($dispx, $dispy)"
echo
echo "Use with:  ./mash.sh -x $dispx -y $dispy -t 11 -p 6"
