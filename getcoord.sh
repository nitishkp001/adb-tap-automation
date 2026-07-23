#!/usr/bin/env bash
#
# getcoord.sh - Read the exact display coordinates of your next physical tap.
#
# Auto-detects the touchscreen input node and the digitizer-to-display scale,
# so it works across devices with different resolutions. Reads getevent (no root
# needed) and converts the raw digitizer value to display pixels.
#
# Usage:
#   ./getcoord.sh [-d <device>] [-t <timeout_sec>] [-s <serial>]
#
#   -d  Force input device node (skip auto-detect), e.g. /dev/input/event0
#   -t  Seconds to wait for a tap (default: 15)
#   -s  ADB device serial (optional)
#
# Then physically TAP the point you want. It prints the down-point in
# display pixels, ready to paste into tap_loop.sh / mash.sh.

set -euo pipefail

DEV=""
TIMEOUT=15
SERIAL=""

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

if ! "${ADB[@]}" get-state >/dev/null 2>&1; then
  echo "Error: no ADB device connected/authorized." >&2
  exit 1
fi

# --- Display resolution (prefer Override size if set) ---
size_line=$("${ADB[@]}" shell wm size 2>/dev/null | tr -d '\r')
SCREEN=$(echo "$size_line" | grep -i "Override size" | grep -oE "[0-9]+x[0-9]+" | head -1 || true)
[[ -z "$SCREEN" ]] && SCREEN=$(echo "$size_line" | grep -oE "[0-9]+x[0-9]+" | head -1 || true)
SCREEN_W=${SCREEN%x*}
SCREEN_H=${SCREEN#*x}

# --- Probe input devices; find the touch node + its X/Y max ---
PROBE=$("${ADB[@]}" shell getevent -lp 2>/dev/null | tr -d '\r')

# Parse the "add device N: /dev/input/eventX" blocks, capturing the node that
# has ABS_MT_POSITION_X, plus that block's X and Y maxima.
read -r DET_DEV MAXX MAXY < <(echo "$PROBE" | awk '
  /add device/          { dev=$NF; hasx=0; mx=""; my="" }
  /ABS_MT_POSITION_X/   { for(i=1;i<=NF;i++) if($i=="max"){ gsub(",","",$(i+1)); mx=$(i+1) } hasx=1 }
  /ABS_MT_POSITION_Y/   { for(i=1;i<=NF;i++) if($i=="max"){ gsub(",","",$(i+1)); my=$(i+1) }
                          if(hasx && mx!="" && my!=""){ print dev, mx, my; exit } }
') || true

[[ -z "$DEV" ]] && DEV="$DET_DEV"

if [[ -z "$DEV" || -z "${MAXX:-}" || -z "${MAXY:-}" ]]; then
  echo "Could not auto-detect the touchscreen. Devices seen:" >&2
  echo "$PROBE" | grep -iE "add device|name" >&2
  echo "Re-run with -d /dev/input/eventN (the one named like *touch*)." >&2
  exit 1
fi

echo "Device node : $DEV"
echo "Display     : ${SCREEN_W}x${SCREEN_H}"
echo "Digitizer   : $((MAXX+1))x$((MAXY+1))  (raw range 0..$MAXX / 0..$MAXY)"
printf "Scale       : x=%.3f  y=%.3f\n" \
  "$(awk "BEGIN{print ($MAXX+1)/$SCREEN_W}")" "$(awk "BEGIN{print ($MAXY+1)/$SCREEN_H}")"
echo

TMP=$(mktemp); trap 'rm -f "$TMP"' EXIT
echo ">>> TAP the screen ONCE on your target now (waiting ${TIMEOUT}s) <<<"
timeout "$TIMEOUT" "${ADB[@]}" shell getevent -lt "$DEV" > "$TMP" 2>&1 || true

rawx_hex=$(grep -m1 "ABS_MT_POSITION_X" "$TMP" | awk '{print $NF}')
rawy_hex=$(grep -m1 "ABS_MT_POSITION_Y" "$TMP" | awk '{print $NF}')

if [[ -z "$rawx_hex" || -z "$rawy_hex" ]]; then
  echo "No touch captured. Tap firmly within the window and try again." >&2
  echo "(If it keeps failing, confirm the node with: adb shell getevent -lp | grep -i touch)" >&2
  exit 1
fi

rawx=$((16#$rawx_hex)); rawy=$((16#$rawy_hex))
# display = raw * screen / (max+1)
dispx=$(awk "BEGIN{printf \"%d\", $rawx * $SCREEN_W / ($MAXX+1) + 0.5}")
dispy=$(awk "BEGIN{printf \"%d\", $rawy * $SCREEN_H / ($MAXY+1) + 0.5}")

echo "raw:     ($rawx, $rawy)"
echo "display: ($dispx, $dispy)"
echo
echo "Use with:  ./mash.sh -x $dispx -y $dispy -t 11 -p 6"
