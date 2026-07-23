#!/usr/bin/env bash
#
# tap_loop.sh - Continuously register touch (tap) events on an Android device via ADB.
#
# Two ways to target:
#   1. Center + radius:  -x -y [-r]     (square jitter around a point)
#   2. Button rectangle: -b x1,y1,x2,y2 (uniform random point inside the box)
#
# Usage:
#   ./tap_loop.sh -x <X> -y <Y> [-r <radius>] [options]
#   ./tap_loop.sh -b <x1,y1,x2,y2> [options]
#
#   -x  X coordinate (pixels), center of the button    (required unless -b)
#   -y  Y coordinate (pixels), center of the button    (required unless -b)
#   -r  Jitter radius in pixels; each tap lands at a    (default: 0)
#       random point within +/- r of (x, y).
#   -b  Button box "x1,y1,x2,y2" (top-left, bottom-     (overrides -x/-y/-r)
#       right). Each tap is a random point strictly
#       inside this rectangle -> always within the button.
#   -m  Inset margin in px kept away from the box edges  (default: 20)
#       (only used with -b; avoids rounded corners).
#   -i  Interval between taps in seconds                (default: 1)
#   -n  Number of taps; 0 or omitted = infinite         (default: 0)
#   -d  Hold duration in ms. 0 = instant `input tap`.   (default: 0)
#       >0 uses `input swipe` in place to make a *held*
#       press, which some canvas/HTML5 games require.
#   -s  ADB device serial (for multiple devices)        (optional)
#
# Examples:
#   # START NOW button (measured box), jittered inside it, fast, 50 taps:
#   ./tap_loop.sh -b 190,1994,888,2182 -i 0.15 -n 50
#   # Same but with 80ms held presses:
#   ./tap_loop.sh -b 190,1994,888,2182 -d 80 -i 0.15 -n 50
#   # Center + radius style:
#   ./tap_loop.sh -x 540 -y 2088 -r 60 -i 0.15 -n 50
#
# Stop an infinite loop with Ctrl+C.

set -euo pipefail

X=""
Y=""
RADIUS=0
BOX=""
MARGIN=20
INTERVAL=1
COUNT=0
DURATION=0
SERIAL=""

while getopts "x:y:r:b:m:i:n:d:s:h" opt; do
  case "$opt" in
    x) X="$OPTARG" ;;
    y) Y="$OPTARG" ;;
    r) RADIUS="$OPTARG" ;;
    b) BOX="$OPTARG" ;;
    m) MARGIN="$OPTARG" ;;
    i) INTERVAL="$OPTARG" ;;
    n) COUNT="$OPTARG" ;;
    d) DURATION="$OPTARG" ;;
    s) SERIAL="$OPTARG" ;;
    h) grep '^#' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Invalid option. Use -h for help." >&2; exit 1 ;;
  esac
done

# Box mode: parse "x1,y1,x2,y2" into inset bounds
BX1=""; BY1=""; BX2=""; BY2=""
if [[ -n "$BOX" ]]; then
  IFS=',' read -r bx1 by1 bx2 by2 <<< "$BOX"
  if [[ -z "$bx1" || -z "$by1" || -z "$bx2" || -z "$by2" ]]; then
    echo "Error: -b needs 'x1,y1,x2,y2'. Use -h for help." >&2
    exit 1
  fi
  # Normalize so 1 = top-left, 2 = bottom-right, then apply the inset margin.
  (( bx1 > bx2 )) && { t=$bx1; bx1=$bx2; bx2=$t; }
  (( by1 > by2 )) && { t=$by1; by1=$by2; by2=$t; }
  BX1=$(( bx1 + MARGIN )); BX2=$(( bx2 - MARGIN ))
  BY1=$(( by1 + MARGIN )); BY2=$(( by2 - MARGIN ))
  # If the margin collapsed the box, fall back to the raw edges.
  (( BX1 > BX2 )) && { BX1=$bx1; BX2=$bx2; }
  (( BY1 > BY2 )) && { BY1=$by1; BY2=$by2; }
elif [[ -z "$X" || -z "$Y" ]]; then
  echo "Error: provide either -b x1,y1,x2,y2  OR  -x X -y Y. Use -h for help." >&2
  exit 1
fi

# Build the adb command prefix (with optional serial)
ADB=(adb)
if [[ -n "$SERIAL" ]]; then
  ADB+=(-s "$SERIAL")
fi

# Verify a device is connected
if ! "${ADB[@]}" get-state >/dev/null 2>&1; then
  echo "Error: no ADB device connected/authorized." >&2
  echo "Run 'adb devices' to check." >&2
  exit 1
fi

# Return a random integer in [-RADIUS, +RADIUS]
jitter() {
  if [[ "$RADIUS" -le 0 ]]; then
    echo 0
  else
    echo $(( (RANDOM % (2 * RADIUS + 1)) - RADIUS ))
  fi
}

# Return a random integer in [$1, $2] inclusive
rand_between() {
  local lo=$1 hi=$2
  echo $(( lo + RANDOM % (hi - lo + 1) ))
}

if [[ -n "$BOX" ]]; then
  echo "Tapping inside box x[$BX1-$BX2] y[$BY1-$BY2] every ${INTERVAL}s, hold=${DURATION}ms ${SERIAL:+on $SERIAL}"
else
  echo "Tapping ($X, $Y) +/-${RADIUS}px every ${INTERVAL}s, hold=${DURATION}ms ${SERIAL:+on $SERIAL}"
fi
if [[ "$COUNT" -gt 0 ]]; then
  echo "Total taps: $COUNT"
else
  echo "Running infinitely — press Ctrl+C to stop."
fi

i=0
while true; do
  if [[ -n "$BOX" ]]; then
    tx=$(rand_between "$BX1" "$BX2")
    ty=$(rand_between "$BY1" "$BY2")
  else
    tx=$(( X + $(jitter) ))
    ty=$(( Y + $(jitter) ))
  fi

  if [[ "$DURATION" -gt 0 ]]; then
    # Held press: swipe from the point to itself over DURATION ms.
    "${ADB[@]}" shell input swipe "$tx" "$ty" "$tx" "$ty" "$DURATION"
  else
    "${ADB[@]}" shell input tap "$tx" "$ty"
  fi

  i=$((i + 1))
  echo "tap #$i at ($tx, $ty)"

  if [[ "$COUNT" -gt 0 && "$i" -ge "$COUNT" ]]; then
    echo "Done — $i taps sent."
    break
  fi

  sleep "$INTERVAL"
done
