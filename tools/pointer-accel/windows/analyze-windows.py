#!/usr/bin/env python3
"""
Turn a WinAccelMeasure capture into curve.py knobs.

Measures gain = |cursor delta px| / |raw delta units| binned by raw finger
speed, then fits the `natural` shape to it so the result is something you can
feed straight back into curve.py.

Because it is the same physical touchpad on both operating systems, the x-axis
(device units per millisecond) is directly comparable to the Linux measurement.
The y-axis is not: Windows counts screen pixels while libinput reports its own
normalised units, so the SHAPE transfers and the absolute scale needs one
constant. --scale applies it; see README.md.

    ./analyze-windows.py win-accel.csv --res 31
"""

import argparse
import csv
import math
import sys


def load(path):
    rows, meta = [], []
    with open(path) as f:
        lines = [l for l in f]
    for l in lines:
        if l.startswith("#"):
            meta.append(l.strip())
    body = [l for l in lines if not l.startswith("#")]
    for r in csv.DictReader(body):
        try:
            rows.append((
                float(r["time_us"]),
                float(r["dx_raw"]), float(r["dy_raw"]),
                float(r["dx_cursor"]), float(r["dy_cursor"]),
            ))
        except (ValueError, KeyError, TypeError):
            continue
    return meta, rows


def samples(rows):
    """[(speed_units_per_ms, gain)] -- one per event, gaps discarded."""
    out = []
    for i in range(1, len(rows)):
        t, rx, ry, cx, cy = rows[i]
        dt_ms = (t - rows[i - 1][0]) / 1000.0
        if dt_ms <= 0 or dt_ms > 50:
            continue
        raw = math.hypot(rx, ry)
        cur = math.hypot(cx, cy)
        if raw <= 1e-9:
            continue
        out.append((raw / dt_ms, cur / raw))
    return out


def fit_natural(bins, scale):
    """Grid-search g0/gmax/k against the binned medians. Small space, and a
    coarse grid beats a gradient method on data this noisy."""
    best = None
    for g0 in [i / 100.0 for i in range(2, 121, 2)]:
        for gmax in [i / 100.0 for i in range(int(g0 * 100) + 4, 401, 4)]:
            span = gmax - g0
            for k in [i / 100.0 for i in range(4, 201, 4)]:
                err = 0.0
                for v, g in bins:
                    pred = gmax - span * math.exp(-k * v / span)
                    err += (math.log(max(g * scale, 1e-6)) -
                            math.log(max(pred, 1e-6))) ** 2
                if best is None or err < best[0]:
                    best = (err, g0, gmax, k)
    return best


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("csv")
    ap.add_argument("--res", type=float, default=31.0, help="units/mm, display only")
    ap.add_argument("--bins", type=int, default=16)
    ap.add_argument("--scale", type=float, default=None,
                    help="multiply measured gain before fitting, to convert "
                         "Windows pixels into libinput's units. Omit to fit the "
                         "shape with scale chosen so mid-range matches 1.0")
    args = ap.parse_args()

    meta, rows = load(args.csv)
    for m in meta:
        print(m)
    print()

    data = samples(rows)
    if len(data) < 100:
        print(f"only {len(data)} usable samples -- capture again, longer",
              file=sys.stderr)
        return 1

    speeds = [s for s, _ in data]
    lo, hi = max(min(speeds), 1e-3), max(speeds)
    print(f"{len(data)} samples, speed {lo:.3f} .. {hi:.3f} u/ms "
          f"({lo*1000/args.res:.0f} .. {hi*1000/args.res:.0f} mm/s)\n")

    edges = [lo * (hi / lo) ** (i / args.bins) for i in range(args.bins + 1)]
    bins = []
    print(f"{'speed u/ms':>12} {'mm/s':>7} {'n':>6} {'gain px/unit':>13}")
    print("-" * 42)
    for i in range(args.bins):
        a, b = edges[i], edges[i + 1]
        vals = sorted(g for s, g in data if a <= s < b)
        if len(vals) < 5:
            continue
        mid = (a + b) / 2
        med = vals[len(vals) // 2]
        bins.append((mid, med))
        print(f"{mid:12.3f} {mid*1000/args.res:7.0f} {len(vals):6d} {med:12.3f}")

    if not bins:
        print("\nno populated bins", file=sys.stderr)
        return 1

    flat = max(g for _, g in bins) / max(min(g for _, g in bins), 1e-9)
    print(f"\ngain range across the sweep: {flat:.2f}x")
    if flat < 1.15:
        print("\n=> Gain is essentially CONSTANT. Either 'Enhance pointer\n"
              "   precision' was off during the capture (check the header\n"
              "   above), or RAWMOUSE is already post-acceleration on this\n"
              "   touchpad -- in which case the raw signal has to come from\n"
              "   the HID digitizer instead and this approach needs redoing.")
        return 0

    scale = args.scale
    if scale is None:
        # Normalise so the curve is expressed in the same terms the Linux
        # measurement uses; the absolute level is a separate --g0 decision.
        mid_g = bins[len(bins) // 2][1]
        scale = 1.0 / mid_g if mid_g > 0 else 1.0
        print(f"(no --scale given; normalising mid-range to 1.0, scale={scale:.4f})")

    err, g0, gmax, k = fit_natural(bins, scale)
    rms = math.sqrt(err / len(bins))
    print(f"\nbest natural fit: --g0 {g0:.2f} --gmax {gmax:.2f} --k {k:.2f}"
          f"   (log-RMS {rms:.3f})")
    if rms > 0.2:
        print("  ^ poor fit; Windows' shape may not be a bounded exponential.\n"
              "    Compare the measured column against --shape power too.")

    print("\nMultiply g0/gmax by whatever overall pace you want, then:")
    print(f"  ./curve.py --shape natural --y-mode speed "
          f"--g0 {g0:.2f} --gmax {gmax:.2f} --k {k:.2f} \\")
    print(f"      -o ~/.config/niri/pointer-accel.conf")
    return 0


if __name__ == "__main__":
    sys.exit(main())
