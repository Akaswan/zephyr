# pointer-accel — a tunable touchpad acceleration curve for niri

niri 26.04 accepts only `accel-profile "adaptive"` or `"flat"`; its own parser
says so (`invalid accel profile, can be "adaptive" or "flat"`). libinput 1.31.3
also implements `LIBINPUT_CONFIG_ACCEL_PROFILE_CUSTOM`, an arbitrary speed →
speed lookup table, but niri exposes no config node that reaches it.

`accelshim.so` is an `LD_PRELOAD` shim that interposes the libinput calls niri
makes when it configures a pointer device, and substitutes a custom curve read
from a text file. Editing that file re-applies the curve within a second, in the
live session, with no rebuild and no restart — which is the entire point. This
is apparatus for tuning a curve by feel, not a finished feature.

Chosen over patching niri because a patch means rebuilding an `extra` package,
carrying a fork across updates, and a full Rust rebuild per curve tweak.

## Files

| file | what it is |
| --- | --- |
| `accelshim.c` | the shim; hooks `accel_set_profile`, `accel_set_speed`, `dispatch` |
| `curve.py` | generates a curve file from a named shape plus knobs |
| `selftest.c` | offline test of the config parser (run by `build.sh`) |
| `niri-accelshim.conf` | the systemd drop-in that installs the shim |

## Build

```bash
./build.sh          # builds accelshim.so, runs the parser tests, load-tests the .so
```

No root. The load test (`LD_PRELOAD=./accelshim.so /bin/true`) catches the
failure mode that matters most — a shim that aborts on load would take the
compositor down with it.

## Preflight — do this before every install

**`build.sh`'s load test is not sufficient on its own.** It proves the `.so`
loads; it cannot prove the hooks survive being called, because they are only
called once a real device is configured. The first version of this shim passed
the load test and then killed the session on contact with the touchpad — see
"The recursion" below.

```bash
sudo LD_PRELOAD=$PWD/accelshim.so \
     NIRI_ACCEL_CONF=$HOME/.config/niri/pointer-accel.conf \
     NIRI_ACCEL_DEBUG=1 ./devtest /dev/input/event8
```

This does exactly what niri does — open the device, set the profile, set the
speed, dispatch — in a process you can afford to lose. It must print
`PASS -- survived, and the custom curve is installed.` before the drop-in goes
anywhere near `niri.service`. It also reports the axis resolution for
`curve.py --res`.

### The recursion

`apply_curve()` called `libinput_device_config_accel_apply()`, and libinput
internally calls `libinput_device_config_accel_set_profile()` — which resolves
to the shim's symbol, not libinput's own, because `LD_PRELOAD` wins symbol
lookup even for a library's internal calls. The hook re-entered itself until the
stack ran out: three `SIGABRT` coredumps from `/usr/bin/niri`.

Two things keep it from coming back. A thread-local `g_inside` guard makes every
hook a pass-through while we are inside a libinput call. And no curve is applied
from the config hooks at all any more — application happens only in
`libinput_dispatch()`, which libinput never calls internally, so there is no
cycle available to fall into.

The general rule, if this file grows more hooks: **an interposed symbol must
never call, directly or transitively, into the library it interposes** without a
guard. Assume every libinput entry point can re-enter you.

## Install

```bash
mkdir -p ~/.config/systemd/user/niri.service.d
cp niri-accelshim.conf ~/.config/systemd/user/niri.service.d/
systemctl --user daemon-reload
```

Takes effect on the next niri start, i.e. next login.

### Rollback, including from a broken session

```bash
rm ~/.config/systemd/user/niri.service.d/niri-accelshim.conf
systemctl --user daemon-reload
```

If niri ever fails to come up with the shim installed, switch to a TTY
(`Ctrl+Alt+F2`), log in, run those two lines, and log back in. Nothing else on
the system is modified — no packages, no niri config, no `zephyr.kdl`.

**Removing the drop-in does not unload the shim from a niri that is already
running.** Restart it too, and check the new process is clean before switching
back to the graphical VT:

```bash
systemctl --user restart niri.service
grep -c accelshim /proc/$(systemctl --user show niri.service -p MainPID --value)/maps
```

That must print `0`. This matters more than it sounds: a niri started while its
seat is inactive (i.e. while you are on another VT) has not yet added its input
devices, so a fatally broken shim looks perfectly healthy in the journal right
up until you switch back and it configures the touchpad.

## Two open questions the first run settles

The libinput header documents the y-axis as "the pointer-speed" and the x-axis
as "device speed in device units per millisecond", but leaves two things
genuinely ambiguous. Rather than guess, settle them empirically:

**1. Is y an output speed or a gain factor?** If it is an output speed, the gain
you feel is `f(v)/v` and the identity function `f(v) = v` means 1:1. If it is a
gain factor, `f(v) = v` means gain climbing linearly with speed — violently
accelerating, and unmistakable. Generate the identity curve and move the pointer:

```bash
./curve.py --shape identity --y-mode speed -o ~/.config/niri/pointer-accel.conf
```

Steady, uniform tracking → y is output speed, `--y-mode speed` is correct, done.
Runaway acceleration → y is a gain factor, use `--y-mode gain` from here on.

**2. Are x units raw device units or libinput's DPI-normalised ones?** This only
affects whether the printed mm/s column is truthful; the curve is tuned by feel
either way. Get the device resolution with

```bash
sudo evtest --info /dev/input/event8 | grep -A3 ABS_MT_POSITION_X
```

and pass the `Resolution` value (units/mm) as `--res`. If the speeds in the
printed table look implausible for a human finger, x is normalised and the mm/s
column is off by the ratio.

## Iterating

```bash
./curve.py --shape natural --g0 1.0 --gmax 3.0 --k 0.9 --res 31 \
           -o ~/.config/niri/pointer-accel.conf
```

Save, wait a beat, move the pointer. Change numbers, save again. The shim
re-stats the file at most twice a second from inside `libinput_dispatch`.

The knobs, in the order worth touching:

- `--g0` — gain at a crawl. This is fine-aiming feel. Windows sits near 1.0;
  libinput's adaptive profile goes *below* 1.0 at low speed, which is the
  "pointer resists me when I aim at something small" complaint.
- `--gmax` — the ceiling on a fast flick. Raise until a corner-to-corner sweep
  takes one comfortable motion.
- `--k` — how quickly gain climbs between those. The one that decides whether
  the pad feels eager or lazy; expect to spend most of your time here.

Shapes: `natural` (bounded exponential — smooth, no knee, closest to how a
Windows precision touchpad reads) is the place to start. `power` is more
aggressive through the mid range; try it if `natural` gives up too early.
`linear` reproduces libinput's own piecewise shape and is mostly there as the
baseline you are trying to beat. `identity` and `flat` are for calibration.

Debug output, including which device matched and whether the curve applied,
goes to the niri journal:

```bash
systemctl --user set-environment NIRI_ACCEL_DEBUG=1   # before next login
journalctl --user -u niri.service -f | grep accelshim
```

## Scope

The device match is a substring of the libinput device name (`match=Touchpad`
hits `ASUP1208:00 093A:3011 Touchpad`). Multiple `match=` blocks are supported,
so a mouse can get its own curve — though the mouse is on `flat` deliberately
and should probably stay there.

`motion=` is the pointer curve. `scroll=` and `fallback=` are accepted and
plumbed through, but untested — scroll speed is already handled by
`Settings.touchpadScrollFactor` and `Widgets/WheelBoost.qml`, and mixing the two
mechanisms would be confusing.
