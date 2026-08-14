#!/usr/bin/env python3
"""
Work out the gain curve actually in effect, from measure.c's CSV.

Gain is |accelerated delta| / |raw delta| per event, binned by raw speed. That
is a direct observation, so it settles by measurement what the libinput header
leaves ambiguous:

  * If the custom profile's y-axis is an OUTPUT SPEED, then a curve file
    holding f(v) has real gain f(v)/v.
  * If it is a GAIN FACTOR, real gain is f(v) itself.

Point this at a measurement plus the curve file that was installed during it and
it reports which of the two reproduces what was measured.

    ./analyze.py /tmp/accel-measure.csv --curve ~/.config/niri/pointer-accel.conf
"""

import argparse
import csv
import math
import sys


def load_measurement(path):
    """Return [(speed, gain)] per event. Speed is raw units per millisecond."""
    rows = []
    with open(path) as f:
        for r in csv.DictReader(f):
            try:
                rows.append((
                    int(r["time_us"]),
                    float(r["dx_raw"]), float(r["dy_raw"]),
                    float(r["dx_acc"]), float(r["dy_acc"]),
                ))
            except (ValueError, KeyError, TypeError):
                continue

    out = []
    for i in range(1, len(rows)):
        t, rx, ry, ax, ay = rows[i]
        dt_ms = (t - rows[i - 1][0]) / 1000.0

        # A gap means the finger was lifted; the delta spans the pause and its
        # implied speed is meaningless.
        if dt_ms <= 0 or dt_ms > 50:
            continue

        raw = math.hypot(rx, ry)
        acc = math.hypot(ax, ay)
        if raw <= 1e-9:
            continue

        out.append((raw / dt_ms, acc / raw))
    return out


def load_curve(path):
    """Return (step, [y values]) from a pointer-accel.conf motion line."""
    with open(path) as f:
        for line in f:
            line = line.strip()
            if not line.startswith("motion="):
                continue
            body = line[len("motion="):]
            step_s, _, pts_s = body.partition(":")
            return float(step_s), [float(v) for v in pts_s.split(",") if v.strip()]
    return None, None


def curve_at(step, pts, v):
    """Linear interpolation, clamped at both ends the way libinput samples it."""
    if not pts:
        return None
    x = v / step
    i = int(math.floor(x))
    if i < 0:
        return pts[0]
    if i >= len(pts) - 1:
        return pts[-1]
    frac = x - i
    return pts[i] * (1 - frac) + pts[i + 1] * frac


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("csv")
    ap.add_argument("--curve", help="the pointer-accel.conf that was installed")
    ap.add_argument("--bins", type=int, default=14)
    ap.add_argument("--res", type=float, default=31.0, help="units/mm, for display")
    args = ap.parse_args()

    data = load_measurement(args.csv)
    if len(data) < 50:
        print(f"only {len(data)} usable events -- measure again, longer", file=sys.stderr)
        return 1

    speeds = [s for s, _ in data]
    lo, hi = min(speeds), max(speeds)
    print(f"{len(data)} events, raw speed {lo:.3f} .. {hi:.3f} units/ms "
          f"({lo*1000/args.res:.0f} .. {hi*1000/args.res:.0f} mm/s)\n")

    # Logarithmic bins: the interesting structure is at the low end, and linear
    # bins put nearly every sample in the first two.
    lo = max(lo, 1e-3)
    edges = [lo * (hi / lo) ** (i / args.bins) for i in range(args.bins + 1)]

    step = pts = None
    if args.curve:
        step, pts = load_curve(args.curve)
        if pts:
            print(f"curve file: step={step}, {len(pts)} points, "
                  f"covering 0 .. {step*(len(pts)-1):g} units/ms\n")

    hdr = f"{'speed u/ms':>12} {'mm/s':>7} {'n':>6} {'measured':>9}"
    if pts:
        hdr += f" {'if y=speed':>11} {'if y=gain':>10}"
    print(hdr)
    print("-" * len(hdr))

    err_speed = err_gain = 0.0
    err_n = 0

    for i in range(args.bins):
        a, b = edges[i], edges[i + 1]
        vals = [g for s, g in data if a <= s < b]
        if len(vals) < 5:
            continue
        vals.sort()
        mid = (a + b) / 2
        measured = vals[len(vals) // 2]  # median: robust to the odd stray event

        line = f"{mid:12.3f} {mid*1000/args.res:7.0f} {len(vals):6d} {measured:8.2f}x"

        if pts:
            f_v = curve_at(step, pts, mid)
            as_speed = f_v / mid if mid > 0 else float("nan")
            as_gain = f_v
            line += f" {as_speed:10.2f}x {as_gain:9.2f}x"
            if math.isfinite(as_speed):
                err_speed += (math.log(max(measured, 1e-6)) - math.log(max(as_speed, 1e-6))) ** 2
                err_gain += (math.log(max(measured, 1e-6)) - math.log(max(as_gain, 1e-6))) ** 2
                err_n += 1

        print(line)

    # Before comparing interpretations, check the curve is doing ANYTHING. A
    # flat 1.00x across the whole range means libinput accepted the config and
    # then never consulted it -- which is a different problem from picking the
    # wrong y-semantics, and reporting it as "gain factor, roughly" (the less
    # wrong of two bad fits) actively misleads. This happened.
    gains = [g for _, g in data]
    gains.sort()
    lo_g, hi_g = gains[len(gains) // 20], gains[-len(gains) // 20 - 1]
    if abs(lo_g - 1.0) < 0.01 and abs(hi_g - 1.0) < 0.01:
        print("\n=> NO ACCELERATION IS BEING APPLIED. Gain is 1.00x at every\n"
              "   speed, i.e. libinput is handing back the raw delta untouched.\n"
              "   The curve is not in effect, whatever the profile reports.\n"
              "   Check that the accel TYPE the device actually uses is defined\n"
              "   (see --types in curve.py; MOTION alone is not enough here).")
        return 0

    if pts and err_n:
        rs = math.sqrt(err_speed / err_n)
        rg = math.sqrt(err_gain / err_n)
        print(f"\nfit (log-RMS, lower is better):  y=speed {rs:.3f}   y=gain {rg:.3f}")

        # An absolute bar as well as a relative one: 0.15 in log space is ~16%
        # average error, which is about as loose as a real fit ever gets here.
        best, name, mode = min((rs, "OUTPUT SPEED", "speed"), (rg, "GAIN FACTOR", "gain"))
        if best > 0.15:
            print("\n=> Inconclusive -- neither reading fits (best is "
                  f"{best:.3f}, want < 0.15).\n"
                  "   Most likely the x-axis units differ from the raw deltas\n"
                  "   measured here. Look for a constant ratio in the speed axis.")
        elif abs(rs - rg) < 0.3 * best:
            print("\n=> Both readings fit comparably; the curve is too flat to\n"
                  "   tell them apart. Re-measure with a steeper --gmax.")
        else:
            print(f"\n=> The y-axis is a {name}. Generate with --y-mode {mode}.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
