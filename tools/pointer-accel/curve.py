#!/usr/bin/env python3
"""
Generate a pointer-accel.conf for accelshim.

libinput's custom profile is a lookup table: y-values sampled at 0, step,
2*step, ... along an x-axis of device speed in device units per millisecond.
This turns a named curve shape plus a couple of knobs into that table, and
prints what the resulting gain looks like at real-world speeds so you can see
what you asked for before you feel it.

Everything here is expressed as GAIN -- the pointer-speed multiplier at a given
finger speed -- because that is the thing you actually perceive. The conversion
to whatever libinput wants on its y-axis happens at the end, controlled by
--y-mode (see the note in README.md about why that is still a question).

Typical use:

    ./curve.py --shape natural --g0 1.0 --gmax 3.0 --k 0.9 --res 31 -o ~/.config/niri/pointer-accel.conf
"""

import argparse
import math
import sys

SHAPES = ("identity", "flat", "linear", "natural", "power")

# libinput 1.31.3 returns LIBINPUT_CONFIG_STATUS_INVALID above this.
MAX_POINTS = 64


def gain_fn(args):
    """Return g(v): finger speed in device units/ms -> pointer speed multiplier."""
    g0, gmax, k, e = args.g0, args.gmax, args.k, args.exp

    if args.shape == "identity":
        return lambda v: 1.0

    if args.shape == "flat":
        return lambda v: g0

    if args.shape == "linear":
        # libinput's own adaptive shape, roughly: constant floor, straight ramp,
        # hard ceiling. Included mainly as the thing we are trying to beat.
        return lambda v: min(gmax, g0 + k * v)

    if args.shape == "natural":
        # Bounded exponential. Starts at g0 with slope k and eases onto gmax
        # asymptotically, so there is no knee to feel. This is the shape that
        # best matches how a Windows precision touchpad reads: unity-ish for
        # fine work, generous on a flick, and smooth in between.
        span = gmax - g0
        if span <= 0:
            return lambda v: g0
        return lambda v: gmax - span * math.exp(-k * v / span)

    if args.shape == "power":
        # Raw-accel's "classic". More aggressive in the mid range than natural;
        # try this if natural feels like it gives up too early.
        return lambda v: min(gmax, g0 + (k * v) ** e)

    raise ValueError(args.shape)


def main():
    p = argparse.ArgumentParser(
        description="Generate a libinput custom acceleration curve for accelshim.",
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    p.add_argument("--shape", choices=SHAPES, default="natural")
    p.add_argument("--g0", type=float, default=1.0,
                   help="gain at zero speed (fine-aiming gain). default 1.0")
    p.add_argument("--gmax", type=float, default=3.0,
                   help="gain ceiling at high speed. default 3.0")
    p.add_argument("--k", type=float, default=0.9,
                   help="how fast gain climbs. default 0.9")
    p.add_argument("--exp", type=float, default=2.0,
                   help="exponent, --shape power only. default 2.0")

    # libinput rejects more than 64 points with LIBINPUT_CONFIG_STATUS_INVALID,
    # and nothing downstream reports it: accel_apply() still succeeds and the
    # profile still reads CUSTOM, but no function is attached, so the device
    # behaves as identity. Verified directly against libinput 1.31.3 -- 64 is
    # accepted, 65 is not. Derive the step from the point budget rather than
    # letting a fine --step silently blow past it.
    p.add_argument("--points", type=int, default=MAX_POINTS,
                   help=f"number of curve points, max {MAX_POINTS} (libinput's "
                        f"limit). default {MAX_POINTS}")
    p.add_argument("--step", type=float, default=None,
                   help="x-axis spacing in device units/ms. overrides --points; "
                        "errors if it would need more than the limit")
    p.add_argument("--max-speed", type=float, default=30.0,
                   help="highest speed to tabulate, device units/ms. default 30")

    p.add_argument("--match", default="Touchpad",
                   help="substring of the libinput device name. default 'Touchpad'")
    # Setting MOTION alone measured as a flat 1.00x gain on this touchpad:
    # accepted, stored, never consulted. libinput's header says a device
    # implements only a subset of the accel types and that FALLBACK serves
    # anything without a specific type, so emit both unless told otherwise.
    p.add_argument("--types", default="fallback,motion",
                   help="accel types to define: any of fallback,motion,scroll. "
                        "default 'fallback,motion'")
    p.add_argument("--y-mode", choices=("speed", "gain"), default="speed",
                   help="what libinput wants on its y-axis. 'speed' emits g(v)*v, "
                        "'gain' emits g(v). default speed -- see README.md")
    # 31 units/mm measured off ABS_MT_POSITION_X on the ASUP1208 touchpad
    # (max=3911 over 126mm). Y is 32; the 3% difference is not worth modelling.
    p.add_argument("--res", type=float, default=31.0,
                   help="device resolution in units/mm, for the printed table only. "
                        "default 31 (this machine's touchpad)")
    p.add_argument("-o", "--out", default="-",
                   help="output file, or - for stdout. default -")
    args = p.parse_args()

    if args.max_speed <= 0:
        p.error("--max-speed must be positive")

    if args.step is not None:
        if args.step <= 0:
            p.error("--step must be positive")
        if args.max_speed <= args.step:
            p.error("--max-speed must exceed --step")
        n = int(round(args.max_speed / args.step)) + 1
        if n > MAX_POINTS:
            p.error(f"--step {args.step:g} over {args.max_speed:g} needs {n} points; "
                    f"libinput accepts at most {MAX_POINTS}. Raise --step to "
                    f"{args.max_speed / (MAX_POINTS - 1):.4g} or larger.")
        step = args.step
    else:
        if args.points < 2:
            p.error("--points must be at least 2")
        if args.points > MAX_POINTS:
            p.error(f"--points {args.points} exceeds libinput's limit of {MAX_POINTS}")
        n = args.points
        step = args.max_speed / (n - 1)

    g = gain_fn(args)

    xs = [i * step for i in range(n)]
    ys = [g(v) * v if args.y_mode == "speed" else g(v) for v in xs]

    types = [t.strip() for t in args.types.split(",") if t.strip()]
    for t in types:
        if t not in ("fallback", "motion", "scroll"):
            p.error(f"unknown accel type {t!r}")

    body = f"{step:g}:" + ",".join(f"{y:.5f}" for y in ys)
    lines = [
        "# Generated by tools/pointer-accel/curve.py -- do not hand-edit the",
        "# points; re-run the generator so the shape stays reproducible.",
        f"# shape={args.shape} g0={args.g0} gmax={args.gmax} k={args.k}"
        + (f" exp={args.exp}" if args.shape == "power" else ""),
        f"# y-mode={args.y_mode} step={step:g} points={n} max-speed={args.max_speed}",
        f"# types={','.join(types)}",
        "",
        f"match={args.match}",
    ]
    lines += [f"{t}={body}" for t in types]
    lines += [""]
    text = "\n".join(lines)

    if args.out == "-":
        sys.stdout.write(text)
    else:
        with open(args.out, "w") as f:
            f.write(text)
        print(f"wrote {args.out}  ({n} points, step {step:g}, "
              f"covering 0..{step * (n - 1):g} u/ms)", file=sys.stderr)

    # Sanity table. Speeds chosen to span "aiming at a checkbox" through
    # "flicking across a 2880px screen".
    print("\n  gain profile:", file=sys.stderr)
    if args.res:
        print("    finger speed        gain", file=sys.stderr)
        for v in (0.0, 0.5, 1.0, 2.0, 4.0, 8.0, 15.0, 25.0):
            if v > args.max_speed:
                continue
            mm_s = v * 1000.0 / args.res
            print(f"    {v:5.1f} u/ms {mm_s:7.0f} mm/s   {g(v):5.2f}x", file=sys.stderr)
    else:
        print("    finger speed   gain    (pass --res units/mm for mm/s)", file=sys.stderr)
        for v in (0.0, 0.5, 1.0, 2.0, 4.0, 8.0, 15.0, 25.0):
            if v > args.max_speed:
                continue
            print(f"    {v:5.1f} u/ms    {g(v):5.2f}x", file=sys.stderr)
    print("", file=sys.stderr)


if __name__ == "__main__":
    main()
