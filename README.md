# ADB Tap Automation Toolkit

A small set of Bash + ADB utilities for **automating touch events on an Android
device** — finding exact screen coordinates, tapping a spot on a loop, and
mashing a button as fast as possible for rapid-tap games or UI stress tests.

Built and verified against a real device (1080×2400 display) while automating a
tap-based mini-game. It works for any app: UI testing, idle/tap games,
repetitive form flows, or measuring how your own app handles rapid input.

> ⚠️ **Use responsibly.** Automating taps against apps you don't own may violate
> their Terms of Service, and many apps actively detect automation. Use this on
> your **own** apps, for testing, or where you have permission. You are
> responsible for how you use it.

---

## Demo

A short screen recording of the toolkit driving a rapid-tap flow end to end:

https://github.com/nitishkp001/adb-tap-automation/raw/main/demo.mp4

(See [`demo.mp4`](demo.mp4) in the repo.)

---

## Contents

| Script | What it does |
|--------|--------------|
| [`getcoord.sh`](getcoord.sh) | Reads the **exact display coordinates** of your next physical tap. |
| [`tap_loop.sh`](tap_loop.sh) | Taps a point (or randomly inside a button box) on a repeating loop. |
| [`mash.sh`](mash.sh) | Hammers one button **as fast as possible** for a fixed duration (parallel workers). |

---

## Requirements

- **ADB** (Android Platform Tools) installed and on your `PATH`
  - Linux: `sudo apt install adb` · macOS: `brew install android-platform-tools`
- An Android device with **USB debugging** enabled
  - Settings → About phone → tap *Build number* 7× to unlock Developer Options
  - Developer Options → enable **USB debugging**
- **Bash** (Linux/macOS/WSL/Git Bash)
- No root required — all three scripts use only standard, non-root ADB features.

### First-time setup

```bash
# 1. Plug in the device over USB, then authorize the RSA prompt on the phone
adb devices          # should list your device as "device" (not "unauthorized")

# 2. Make the scripts executable
chmod +x getcoord.sh tap_loop.sh mash.sh
```

If `adb devices` shows `unauthorized`, unlock the phone and accept the
**"Allow USB debugging?"** dialog (tick "Always allow from this computer").

---

## 1. Find coordinates — `getcoord.sh`

Coordinates differ per device and per screen, so start here. The script reads
the raw touchscreen via `getevent` and converts it to display pixels.

```bash
./getcoord.sh
```

Then **physically tap** the point you care about. Example output:

```
>>> TAP the screen ONCE on your target now (waiting 12s) <<<
raw:     (2160, 8304)
display: (540, 2076)

Use with:  ./mash.sh -x 540 -y 2076 -t 11 -p 6
```

**Options**

| Flag | Meaning | Default |
|------|---------|---------|
| `-d` | Force input device node (skip auto-detect) | auto |
| `-t` | Seconds to wait for a tap | `15` |
| `-s` | ADB serial (multi-device) | — |

> **Auto-detection.** The script inspects `getevent -lp` and `wm size` to find
> the touchscreen node, its raw range, and the digitizer-to-display scale by
> itself, so it works across devices (e.g. a 1080×2400 phone with a 4× digitizer
> on `event8`, or a 720×1600 device with a 1:1 digitizer on `event0`). It prints
> what it detected before waiting for your tap. If detection ever picks the
> wrong node, force it with `-d /dev/input/eventN` (the one named like
> `*touch*`).
>
> Alternative: enable **Developer Options → Pointer location** for a live X/Y
> overlay as you touch the screen.

---

## 2. Tap on a loop — `tap_loop.sh`

Repeatedly taps a point, or a random point inside a button's rectangle.

```bash
# Tap a point once per second, forever (Ctrl+C to stop)
./tap_loop.sh -x 540 -y 2076

# 100 taps, every 0.5s
./tap_loop.sh -x 540 -y 2076 -i 0.5 -n 100

# Random point INSIDE a button box (x1,y1 top-left → x2,y2 bottom-right),
# so you don't hit the identical pixel each time
./tap_loop.sh -b 190,1994,888,2182 -i 0.15 -n 50

# Held presses (80 ms) instead of instant taps — some canvas/HTML5 games need this
./tap_loop.sh -b 190,1994,888,2182 -d 80 -i 0.15 -n 50
```

**Options**

| Flag | Meaning | Default |
|------|---------|---------|
| `-x` / `-y` | Button center (pixels) | required (unless `-b`) |
| `-r` | Jitter radius around the point | `0` |
| `-b` | Button box `x1,y1,x2,y2` (random point inside) | — |
| `-m` | Inset margin from box edges | `20` |
| `-i` | Interval between taps (seconds) | `1` |
| `-n` | Number of taps (`0` = infinite) | `0` |
| `-d` | Hold duration in ms (`0` = instant tap) | `0` |
| `-s` | ADB serial | — |

---

## 3. Mash a button — `mash.sh`

For **rapid-tap games** where you must tap a button as many times as possible
within a time limit. A naive `for` loop of `adb shell input tap` is slow because
each call pays connection + JVM startup cost. This script runs the loop
**on-device** in a single ADB session with **parallel workers** to maximize the
tap rate.

```bash
# Mash the button at (540,2076) for 11 seconds with 6 parallel workers
./mash.sh -x 540 -y 2076 -t 11 -p 6
```

**Options**

| Flag | Meaning | Default |
|------|---------|---------|
| `-x` / `-y` | Button center (pixels) | required |
| `-t` | Duration to mash (seconds) | `11` |
| `-p` | Parallel on-device workers (higher = faster) | `6` |
| `-r` | Jitter radius around the point | `25` |
| `-s` | ADB serial | — |

If the target bar/counter isn't filling fast enough, **raise `-p`** (e.g. `-p 10`).

---

## How it works (and what it can't do)

- **`input tap` injects at Android's InputDispatcher level**, above the physical
  digitizer. It reliably reaches apps and WebViews — no root needed. You can
  confirm it produces *no* `/dev/input` events with
  `adb shell getevent -lt <device>` during a tap.
- **Raw hardware injection (`sendevent`) requires root.** On non-rooted /
  production builds, writing to `/dev/input/*` is blocked by permissions and
  SELinux, and `adb root` is refused. These scripts therefore stay on the
  `input` command, which is enough for taps, held presses, and swipes.
- **Reading (`getevent`) is allowed without root**, which is how `getcoord.sh`
  captures your real tap coordinates.
- **Multitouch** replication needs root for the same reason. Single-finger
  automation (tap/hold/swipe) works fine without it.

---

## Troubleshooting

| Symptom | Fix |
|---------|-----|
| `adb: no devices/emulators found` | Check the cable; run `adb devices`; re-authorize the phone. |
| Device shows `unauthorized` | Accept the USB-debugging prompt on the phone. |
| Taps land in the wrong place | Coordinates are per-screen. Re-run `getcoord.sh` for the *current* screen. |
| `getcoord.sh` captures nothing | Tap firmly within the timeout; verify the device node with `adb shell getevent -lp`. |
| `sendevent: Permission denied` | Expected without root — use the `input`-based scripts here instead. |
| Button not responding to a burst | It may need *sustained* tapping (use `mash.sh`) or a *held* press (`tap_loop.sh -d 80`). |
| Rate too low in `mash.sh` | Increase `-p` (parallel workers). |

---

## License

MIT — see [`LICENSE`](LICENSE). Provided as-is, for lawful testing and
automation of software you are authorized to use.
