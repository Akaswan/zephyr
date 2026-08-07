# Zephyr

A standalone Quickshell shell for the ASUS ROG Zephyrus G14 (GA403UV), built to
`SPEC.md` (what exists) and `DESIGN.md` (what it looks like). It replaces
DankMaterialShell outright: no DMS process, no DMS config files, no reading DMS's
generated caches, and no DMS package dependency — the Material Symbols font is
vendored into `Assets/fonts/` for exactly that reason.

```sh
qs -c zephyr          # foreground, logs to the terminal
qs -c zephyr -d       # daemonize
qs -c zephyr ipc call shell hub
```

Hot reload is on: save a `.qml` file and the shell re-evaluates in place.

## Where things are

```
shell.qml                  entry point; what is per-output and what is not
bin/zephyr-theme           the theme engine driver (palette + template rendering)
Config/Theme.qml           style-INVARIANT tokens: geometry, type, colour roles
Config/Style.qml           the three styles' token sets, and the switch
Config/Glyph.qml           Nerd Font codepoints as escapes
Services/                  one singleton per thing the shell knows about
Widgets/Surface.qml        the only file in the codebase that branches on style
Widgets/                   the primitive set every module is built from
Modules/<Surface>/         one directory per surface, one file per card
```

Directories become QML modules automatically — `Modules/Bar/Clock.qml` is
`import qs.Modules.Bar` then `Clock {}`. Any file with `pragma Singleton` is
registered automatically; no `qmldir` needed.

The module graph is a DAG and stays one: **Config imports Services, never the
reverse.** `Settings` lives in `Services/` for that reason — it is a persisted
store, not a design token set, and putting it in `Config/` would have made
`Config → Services → Config`.

## Setup this build needs

1. **Include the generated niri config.** Add to `~/.config/niri/config.kdl`:

   ```kdl
   include "zephyr.kdl"
   include "zephyr-gpu.kdl"
   ```

   `zephyr.kdl` carries layout, input, outputs and the accent, regenerated in
   full on every Settings change. `zephyr-gpu.kdl` is GpuToggle's own file. Until
   the include is there, Settings' Displays/Layout/Input pages change the shell
   but not niri — and the Settings sidebar says so rather than failing silently.

   GpuToggle writes whichever of `zephyr-gpu.kdl` or `ari-gpu.kdl` (the previous
   shell's name for the same file) `config.kdl` actually includes, preferring the
   first; with neither included it disables its own control and the machine card
   says `niri include missing` rather than restarting the session for nothing.
   Keeping *both* included is the one arrangement to avoid — it writes only the
   first, and a stale block in the other stays live.

2. **Drop DMS's includes** (`dms/colors.kdl`, `dms/layout.kdl`, …) once you're
   satisfied. `NiriConfig` deliberately reads only `config.kdl` and
   `zephyr.kdl`, so while both sets are included niri shows DMS's accent and the
   shell shows its own.

3. **Set a wallpaper.** `qs -c zephyr ipc call shell wallpaper /path/to.jpg`, or
   Settings → Theme. This is not optional decoration: the wallpaper is what
   frost samples, and without it Atmospheric's surfaces have nothing behind them
   but the desktop (see "Frost" below).

4. **Bind the keys.** The shell does not grab any. In niri's `binds`:

   ```kdl
   Mod+Space { spawn "qs" "-c" "zephyr" "ipc" "call" "shell" "launcher"; }
   XF86AudioRaiseVolume allow-when-locked=true { spawn "qs" "-c" "zephyr" "ipc" "call" "shell" "volume" "up"; }
   ```

   Settings → Keybinds lists every call. The compositor owns the keymap, and a
   layer surface only receives keys while it holds focus — which these
   deliberately do not.

Optional: `pacman-contrib` for the updates pill, `wlsunset` for night light,
`cava` for the media spectrum. Each says so in place rather than going dead.

## The style system

Three styles, switchable live, sharing one widget tree at one geometry. The
contract from `DESIGN.md` §1, restated because it is the thing to not break:

> **Styles live in the surface primitives and the token set. No widget knows
> which style is active.**

A widget declares a **role** — `Panel`, `Card`, `Control`, `Well`, `Row` — and
`Widgets/Surface.qml` resolves it against `Style.t`. If you find yourself writing
`if (Style.isAtmospheric)` in a widget, the branch belongs in `Surface.qml` or the
difference belongs in a token.

**Atmospheric is the default and the only one polished in this pass.** All three
token sets exist because the degrade path needs Vitreous to be real and because
`Architectural` is the floor, but they have not had a design pass of their own.
Switching to them will work and will not be finished.

`Style.degradeOnBattery` defaults **off**, not on as `DESIGN.md` §8 specifies.
Atmospheric is the style being designed, and defaulting the degrade on means the
machine spends most of its life showing Vitreous instead. One switch in Settings →
Style.

### Divergences from DESIGN.md

Recorded rather than absorbed. Each is a place the document specified something
that turned out not to be achievable, or not to be right on this hardware.

| § | Document says | What is here | Why |
|---|---|---|---|
| §8 r2 | one wallpaper blur per output, sampled by every surface | one blur per frosted *window* | A `ShaderEffectSource` can only sample an item in its own window's scene graph, and every panel is its own layer-shell window. Cross-window texture sharing is not something Qt offers. Mitigated: only the `Panel` role gets frost, so it is one blur per *visible* window, and each covers its own bounds rather than the screen. |
| §9 | rounded clip via `layer.effect: OpacityMask` | `ClippingRectangle` | It rounds its children directly; `OpacityMask` costs a full extra pass and drags in Qt5Compat. |
| §6 | `on` glow at 0.32, spread 18 | 0.24, spread 12 and scaled to the surface | Measured: three connected radios side by side merged into one orange field across the card — the wall-of-colour §2.6 forbids, arrived at through the glow instead of the fill. |
| §6 | (hover and focus unspecified) | hover lifts the fill +0.08; focus is the glow at 0.40 plus a 0.14 accent fill | §2.6 requires all six states distinguishable and §6 bans borders, so focus cannot be a rim. |
| §4 | `on` gives a `primary` label | only Architectural does | Accent text on a 26% accent tint measured unreadable. In Atmospheric the glow already carries the state, so the label stays the text colour (`Style.t.onLabelAccent`). |
| §2.1 | no surface modifies pixels outside its bounds | the lock screen covers the output | The exception that proves the rule: the point of a lock screen is that the desktop is not visible, so its bounds *are* the screen. It replaces the wallpaper rather than dimming it. |

### Frost, and why the wallpaper matters

Atmospheric's fills are 0.70–0.86. That is *by design* — with no rim to define
an edge and no scrim allowed, density is the only thing holding the edge — and it
means a quarter of whatever is behind a panel shows through. Frost is what makes
that a quarter of *blurred wallpaper* rather than a quarter of live terminal
output.

This was wrong in the first build and it is worth knowing how, because the
failure was invisible: `Window.window` resolves to the *backing* `QQuickWindow`,
which has no `screen` property, so the lookup returned `undefined`, the wallpaper
path came out empty, and every panel rendered plausibly-translucent with no
warning anywhere. `QsWindow.window` is the right accessor — but it is also `null`
for an item in a hidden window and does **not** notify when the window appears,
so the screen is now handed down from the window instead. Measured before: 25%
bleed-through of a text editor straight through the Hub.

## Architecture carried over from the `ari` build

These are not up for redesign — they are why that build worked.

- **Singletons in `Services/`; nothing else touches hardware.**
- **Poll only what is on screen.** `SysInfo` gates on the Hub being open,
  `Vpn` on the same, `Updates` on being on AC, `Cava` on something actually
  wanting bars, the process list and the update list on their own disclosures. A
  shell built to be quiet on battery that burns wakeups polling hidden panels
  defeats its own purpose.
- **Two helper scripts, not one.** `g14-sensors` (fast, unprivileged, sysfs) vs
  `g14-asusd` (slow, D-Bus) — a battery decision as much as an organisational one.
- **Never wake the dGPU to read it.** Temperature only when the card is already
  active.
- **Everything asusd-side is unprivileged.** No polkit prompt, no root — and that
  now holds with *no exceptions*: see "Fan curves" below.
- **niri is read over its event socket, never polled.**

## Findings worth knowing

**Fan curves need no polkit rule.** `SPEC.md` §4.5 budgeted the one polkit rule
this shell otherwise avoids, on the assumption that writing a curve needs root.
It does not — `asusctl fan-curve --mod-profile … --fan … --data …` authorises the
active session like everything else asusd exposes. Verified by writing a curve and
reading it back. The editor is built without it.

**Idle detection is native.** `SPEC.md` left open whether to use
`ext-idle-notify-v1` or a managed `swayidle`. Quickshell exposes `IdleMonitor`, so
it is native: three independent monitors, no timers, no subprocess, and a timeout
of 0 is a monitor that simply is not enabled.

**Notifications: the daemon is in-process.** Quickshell's `NotificationServer`
registers `org.freedesktop.Notifications` directly. While DMS is still running it
will hold that name and Zephyr logs a warning and waits — stop DMS and Zephyr
picks it up.

## Deliberately not done

Said here rather than left as gaps to discover.

- **Bar module *ordering*.** Visibility is in Settings; ordering is not. The bar
  is three anchored groups rather than one list, so "order" means per-group order
  *plus* which group each module is in — a drag-and-drop surface with three drop
  targets. Left out rather than half-built.
- **Brave's theme.** `SPEC.md` §4.13 defers it and it stays deferred: a Chromium
  theme is an installable extension with a `theme` block in its manifest, not a
  config file a template can drop into, so it needs new infrastructure rather
  than reusing an existing template. Everything else in the template set
  repaints.
- **The four `palette-gen` algorithm fixes** from the Palette Lab prototype
  (ambient-tint neutral ramp, hue-merge keeping the best fragment, synthesised
  khaki secondary, mud-band saturation taper). The current CLI is wired up as-is
  and Settings → Theme says so. A palette that occasionally comes out muddy is a
  smaller problem than no palette at all.
- **An editable keybind UI.** Out of scope per `SPEC.md` §4.17; the cheat sheet
  reads `config.kdl` instead. Rewriting binds would mean either parsing and
  re-emitting arbitrary hand-written KDL — the problem `NiriWrite` exists to
  avoid — or moving every bind into the generated file and out of the one you
  maintain them in.
- **Vitreous and Architectural design passes.** See above.

## QML rules that bite

Paid for already, in this build and the last.

1. **A `default property alias` captures the file's own children too.** Declare
   them inside named properties instead, or your content slot ends up inside
   itself. `Surface`, `Card` and `Well` all use the `chrome`/`slot` wrapper for
   this.
2. **Inside a `Surface`, `parent` is the content slot, not the Surface.** Reach
   for the surface by id — the `parent.contentColor` version fails by returning
   undefined rather than by erroring.
3. **An object created in a property assignment has no parent when its anchors
   are evaluated.** `anchors.fill: someItem` is silently dropped with a scene
   warning and the item comes out zero-sized. Bind `width`/`height` instead.
4. **Row-class widgets need `Layout.fillWidth`.** Without it a `ColumnLayout`
   hands them their implicit width — zero for a plain `Item` — and the whole row
   collapses to x=0. Found by looking at it, not by reading it.
5. **`QsWindow.window`, not `Window.window`** — and it does not notify. See
   "Frost" above.
6. **`mapToItem` in a binding does not re-run when an ancestor moves.** It
   re-evaluates when the properties *named in the binding* change. `Frost`
   recomputes on a short settling pass instead.
7. **Children of a `Row`/`Column` cannot use anchors.** The positioner owns their
   x/y; centre inside a wrapper `Item` instead.
8. **Never write `implicitHeight: parent.height` when the parent sizes to its
   children.** Qt silently resolves the cycle to 0 and the widget vanishes with
   no error.
9. **A property named `on` + Uppercase parses as a signal handler.**
   `property color onSurface` declares nothing and every read comes back black.
   Material's `on_*` roles are `surfaceText` / `primaryText` here.
10. **A singleton whose name collides with a type is silently shadowed.** The
    palette singleton is `Colors`, not `Palette`; the Bluetooth one is `Bt`, not
    `Bluetooth`.
11. **Never paste Nerd Font glyphs into source.** PUA characters get dropped
    silently by editors, clipboards and file writers; the `Text` renders empty
    with nothing in the log. `Config/Glyph.qml` holds them as `\uXXXX` escapes.
12. **KDL flags are presence, not booleans.** `natural-scroll false` is a parse
    error, not an "off" — emit the node or don't.
