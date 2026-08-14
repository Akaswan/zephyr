# Measuring the Windows touchpad curve

Windows never published its precision-touchpad ballistics — `SmoothMouseXCurve`
is the *mouse* curve and does not govern a PTP — so the only way to get it is to
measure it. This does that, and emits `curve.py` knobs.

It works because it is the **same physical touchpad** on both operating systems:
31 units/mm either way, so the x-axis of the measured curve transfers directly.

## Running it (on Windows)

Copy this folder to the Windows side and run:

```
run.bat 30 win-accel.csv
```

`csc.exe` ships with the .NET Framework on every Windows install, so there is
nothing to install. It compiles and starts recording.

While it records: **built-in touchpad only**, one finger, keep moving for the
whole 30 seconds, and cover the range deliberately — slow precise drags, ordinary
strokes, hard flicks. Stay away from the screen edges; the cursor clamps there and
those samples are dropped.

Before you start, confirm in Windows' mouse settings that **"Enhance pointer
precision" is ON** (Settings → Bluetooth & devices → Mouse → Additional mouse
settings → Pointer Options). That checkbox is the acceleration. With it off there
is no curve to measure and the capture will come back flat. The program records
its state and the pointer-speed slider into the CSV header either way, because
what gets measured is curve × slider and the slider is needed to normalise.

Then copy `win-accel.csv` back to Linux.

## Analysing it (on Linux)

```bash
./analyze-windows.py win-accel.csv --res 31
```

Prints measured gain per speed band and fits the `natural` shape, ending with a
ready-to-run `curve.py` command.

## What the two axes mean

- **x — comparable.** Device units per millisecond, same pad, same units as the
  Linux measurement. 1 u/ms = 32 mm/s.
- **y — not directly comparable.** Windows counts screen pixels; libinput reports
  its own normalised units. So the *shape* (`--k`, and the ratio of `gmax` to
  `g0`) transfers, while the absolute level is one constant you set by taste with
  `--g0`. Without `--scale` the analyzer normalises the mid range to 1.0 and
  fits the shape, which is the useful part.

## The two ways this can fail

**Gain comes back essentially constant.** Either EPP was off (check the header
line), or `RAWMOUSE` is already post-acceleration for a precision touchpad. Raw
Input is documented as bypassing ballistics, but a PTP's mouse input is
*synthesised* by the OS from digitizer reports and it is not documented which
side of ballistics that happens on. If it is post-accel, the raw signal has to
come from parsing the HID digitizer collection (usage page 0x0D) instead — a
significantly bigger job, and worth knowing before starting it that this cheaper
attempt was the right thing to try first.

**The fit is poor (log-RMS > 0.2).** Windows' shape is then not a bounded
exponential. It is a piecewise-linear table for the mouse, so it may well be one
for the touchpad too. Compare against `--shape power`, or read the measured
column off directly and hand-write the points — `pointer-accel.conf` takes an
arbitrary 64-point table and does not care where the numbers came from.

## Hysteresis — the thing that would sink "exactly"

If Windows smooths pointer motion with any memory of recent speed, gain is not a
function of instantaneous speed and no static curve reproduces it — including
libinput's, which is a memoryless lookup. The capture detects this for free:
plot gain against speed and compare strokes that are speeding up against strokes
slowing down through the same speed. One line means memoryless and we can match
it. An open loop means we can only approximate.
