# Zephyr — notes for the next session

A Quickshell (Qt6 QML) shell for niri. Read `DESIGN.md` (visual system) and `SPEC.md`
(feature contract) before changing anything visual — both are long and are the
authority; the code cites their section numbers in comments.

`NEEDS_CHANGING.md` is the user's task queue, roughly ordered. Item 1 is done (see
below). Work one item per session.

## Map of the tree (don't `find` for these)

```
shell.qml                  root: Bar per screen, panels, toasts, IPC
Config/Theme.qml           SINGLETON. Everything that does NOT vary by style
Config/Style.qml           SINGLETON. The 3 style token sets + the tweak plumbing
Config/Glyph.qml           icon name constants
Services/*.qml             SINGLETONS, one per concern (25 of them)
Widgets/*.qml              the primitive vocabulary (30 files, listed below)
Modules/Bar/               Bar.qml + one file per pill
Modules/Hub/               HubPanel.qml + its cards
Modules/Settings/          SettingsWindow.qml + one *Page.qml per nav entry
Modules/Notifications/     NotifPanel.qml  (the ONLY Flickable in the shell)
Modules/G14/, Launcher/, Osd/, Session/, Toast/, Lock/
```

Imports are `qs.Config`, `qs.Services`, `qs.Widgets` — resolved from the shell root,
so `qmllint` cannot resolve them (see "Verifying" below).

## The style engine — how it actually works

Three visual styles, switchable live, no restart. The contract (DESIGN.md §1):

- A widget declares a **role**; it never branches on style.
- `Widgets/Surface.qml` is the **only** file allowed to branch on style. Every visible
  rectangle in the shell is a `Surface`.
- Roles: `Surface.Role.Panel | Card | Control | Well | Row`. Control = pressable and
  comes toward you; Well = recessed, holds a value. Never invent a sixth.
- Style differences live in tokens in `Config/Style.qml`, not at call sites.

### Config/Style.qml

| name | what it is |
| --- | --- |
| `architecturalVariant`/`vitreousVariant`/`atmosphericVariant` | `0`/`1`/`2`, persisted as ints |
| `variantNames` | `["Architectural","Vitreous","Atmospheric"]`, indexed by variant |
| `variantKeys` | `["architectural","vitreous","atmospheric"]` — the `Settings.styleTweaks` namespace |
| `variant` | `Settings.styleVariant` (what the user picked) |
| `effective` | `variant`, stepped down to Vitreous by `degradeOnBattery` + Laptop Mode |
| `t` | token set for `effective` — **what every widget reads** |
| `selected` | token set for `variant`, degrade ignored — **only StylePage reads this** |
| `a(c, v)` | re-alpha a colour |
| `ad(c, v, k)` | re-alpha with a density multiplier, clamped to `[0.02, 1]` |
| `architectural` / `vitreous` / `atmospheric` | the three `QtObject` token sets |

Token names (all three sets declare all of these unless noted): `panelTop/panelBottom`,
`cardTop/cardBottom`, `controlTop/controlBottom`, `wellFill`, `rowFill`,
`rimPanel/rimCard/rimControl/rimWell/rimRow`, `graded`, `frost`, `glow`, `spine`,
`rowHairline`, `radiusScale`, `capsTracking`, `hoverFill`, `pressFill`, `pressDepth`,
`pressDepthChip`, `onFill`, `onIsSolid`, `onLabelAccent`, `onRim`, `focusRim`,
`unavailable`, `animEnter/animExit/animState/animPress/animExpand/animMeter`,
`enterMode`, `enterSlide`, `enterScale`, `easing`, `easingCurve`.
Atmospheric-only: `focusFill`, `glowOn/glowHover/glowFocus`, `glowSpread`,
`glowBlurMax`. Frosted styles only (Vitreous, Atmospheric): `frostBlur`, `frostDim`.
Read the optional ones with `?? default` at the call site — that is the existing
convention (`Style.t.glowSpread ?? 12`), not a neutral declaration in all three.

Style.qml deliberately does **not** import Theme (Theme imports Style). Colour comes
straight from `Services/Colors.qml`.

### The user tweak layer (added for NEEDS_CHANGING item 1)

Storage: `Services/Settings.qml`

- `styleTweaks` — one flat object, keys `"<style>.<tweak>"`, so `setIn` reaches every
  one of them one level down. No defaults live here.
- `tweak(style, key, fallback)` — untyped return on purpose (serves reals and bools).
- `setTweak(style, key, value)`, `resetTweaks(style)` (drops one style's keys only).

Defaults live at the read site in `Config/Style.qml`, and nowhere else — StylePage
reads slider positions back out of the tokens rather than keeping a copy.

Tweak keys in use, per style (`architectural.` / `vitreous.` / `atmospheric.`):

| key | token it drives | default |
| --- | --- | --- |
| `radius` | `radiusScale` | 0.75 / 1.00 / 1.35 |
| `opacity` | `dens` → every fill via `ad()` | 1.00 |
| `motion` | `motionK` → all six `anim*` | 1.00 |
| `hover` | `hoverK` → `hoverFill` | 1.00 |
| `focus` | `focusRim` | 2.00 / 1.50 / — |
| `rim` (arch) | `hairK` → all four `rim*` | 1.00 |
| `spine`, `rowHairline` (arch) | those bools | true |
| `frostBlur`, `frostDim` (vit+atmos) | read by `Widgets/Frost.qml` | 32px, 0.12 |
| `glow` (atmos) | `glowK` → glowOn/Hover/Focus | 1.00 |
| `glowReach` (atmos) | `glowSpread`, and `glowBlurMax` follows it | 20px |
| `grade` (atmos) | `gradeK` → the `*Bottom` alpha drop | 1.00 |

Vitreous' rim is the **exception**: it is the pre-existing top-level
`Settings.blurBorderOpacity`, set with `Settings.set`, not `setTweak`.

Everything is a **multiplier over the whole set**, never a per-role absolute — the
styles are built out of relationships (a card lighter than its panel, a well denser
than its control) and a per-role slider lets one drag invert them irrecoverably.

### Modules/Settings/StylePage.qml

Variant picker (3 `ListRow`s) → two-column tweak area → `Note` → degrade toggle →
reset row → `Item { Layout.fillHeight: true }`.

- Declares two **inline components**: `Tweak` (label + `Groove` + readout) and
  `TweakSwitch` (a `ListRow` + `Toggle`).
- **Inline components cannot see the enclosing file's ids** — `TweakSwitch` therefore
  resolves the style key itself via `Style.variantKeys[Settings.styleVariant]` instead
  of reading `root.styleKey`.
- Per-style blocks are `visible:`-gated `ColumnLayout`s. Layouts skip invisible items,
  so they cost no height — but they are still **instantiated**, which is why each one
  reads its own token set by name (`Style.vitreous.frostBlur`) rather than through
  `Style.selected`.
- Two columns because **no Settings page scrolls** (see quirks). A single column of
  ten grooves runs off the bottom of the 660px window.

## Widgets vocabulary (so you don't grep for a primitive that exists)

`Surface` (the one style branch), `Frost`, `Glow`, `Card` (header + content column),
`Well` (recessed container), `Expander` (animated Well), `ListRow`, `Tile`, `Stat`,
`Meter`, `Groove` (slider), `Toggle`, `Segmented`, `Chip`, `Badge`, `Swatch`,
`IconButton`, `PushButton` (62px tall — too big for a settings row), `Field`,
`GroupLabel` (uppercase header, `micro:` for the small size), `Note` (footnote),
`MaterialIcon` (ligature names from the vendored Material Symbols Rounded),
`BarItem`, `DropPanel`, `Poll`.

Names avoid QtQuick.Controls collisions on purpose: `GroupLabel` not Label, `Toggle`
not Switch, `PushButton` not Button, `ListRow` not Row.

## Quirks that will cost you an hour each

1. **Nothing in Settings scrolls.** `NotifPanel.qml` holds the shell's only Flickable.
   `SettingsWindow.qml` hosts pages in a `Well` whose inner ColumnLayout is anchored
   left/right/**top only** — so a page is bottom-unbounded and simply overflows the
   window instead of scrolling or clipping. Budget: `Theme.settingsHeight` 660 − 2×12
   panel margin − 2×12 well pad ≈ **612px of page height**. (Fixing this is
   NEEDS_CHANGING item 4.)
2. **`Groove` breaks its own `value` binding.** It assigns `root.value` while dragging
   (`Widgets/Groove.qml:setFromX`), so a `value: Settings.foo` binding dies on first
   touch and the knob then ignores external changes. `StylePage.qml`'s `Tweak` fixes
   this with `onValueChanged: groove.value = tw.value` — copy that pattern for any new
   slider that something else can move (a Reset, another page).
   `InputPage.qml` has the un-fixed version.
3. **`available`, never `enabled`** on a Surface-based widget — redeclaring `enabled`
   shadows input delivery for the whole subtree.
4. **`Card`/`Well`/`Surface` wrap their own children in a named `chrome`/`layers`
   property**, because a `default property alias` would otherwise swallow the file's
   own children into the content slot.
5. **Settings writes must reassign, not mutate.** `Settings.set` copies the object;
   writing into `data` in place fires no change signal.
6. Settings JSON lives at
   `~/.local/state/quickshell/by-shell/d3777c715d37fcbdbc50f77a6c55c922/settings.json`
   (`Quickshell.statePath`). Saves are debounced 400ms.
7. Pre-existing unrelated warning in the log:
   `ToastLayer.qml[103]: ReferenceError: NotificationUrgency is not defined`. Not yours.

## Verifying a change (no test suite)

The shell **runs live and hot-reloads on file save** — `pgrep -a qs` → `qs -c zephyr -n`.

```bash
qs log -c zephyr | tail -20              # reload result; ERROR = failed to load
qs ipc -c zephyr show                    # IPC surface (settings/hub/g14/style/...)
qs ipc -c zephyr call shell settings style   # open Settings on a page (toggles)
qs ipc -c zephyr call shell style vitreous   # switch style (persists — set it back)
niri msg layers | grep -E "^Output|Namespace"     # which surfaces are up, and where
niri msg action focus-monitor eDP-1
niri msg action screenshot-screen --path /tmp/x.png -p false -d true
```

`-d false` on `screenshot-screen` writes **nothing** even with `--path`; pass `-d true`.
`grim` is not installed. Two outputs: `eDP-1` (2880x1800, laptop) and `DP-9`
(2560x1440); panels open on `Panels.screen`, which is the last-used output — check
`niri msg layers` before screenshotting the wrong one.

`qmllint` (`/usr/lib/qt6/bin/qmllint -I . -I /usr/lib/qt6/qml <file>`) cannot resolve
`qs.*` or Quickshell types, so it is only useful as a **syntax** check — every
"was not found" and "Unqualified access" it reports is noise. The real check is
`qs log`.

## Monitor arrangement (NEEDS_CHANGING item 2 — completed)

Do not search for this feature: its UI and all of its drag logic are in
`Modules/Settings/DisplaysPage.qml`, loaded by the `displays` entry in
`Modules/Settings/SettingsWindow.qml`. Its backing settings and generated niri output
are in `Services/Settings.qml` and `Services/NiriWrite.qml`, respectively. The visual
building blocks inspected for this change are `Widgets/Surface.qml`,
`Config/Theme.qml`, and `Config/Style.qml`.

- `DisplaysPage.qml` gets live output data from `Poll` (`niri msg -j outputs`) as
  `root.outputs`; each entry's `logical` object supplies `x`, `y`, `width`, `height`,
  and `scale`.
- `root.arrangedLogical(output)` intentionally returns only niri's live `output.logical`.
  Do **not** overlay `Settings.outputs` here: niri resolves overlapping output positions,
  and showing unaccepted saved coordinates makes the map disagree with the desktop.
  `dragPreview` supplies the only temporary visual position, and `applyPosition.onExited`
  calls `outputPoll.poll()` to read the compositor's accepted position back immediately.
- The delegate reads `root.previewLogical(tile.modelData)`. During a drag,
  `MouseArea.onPositionChanged` converts `mouseX`/`mouseY` through
  `map.mapFromItem(...)` before comparing them with `pressMapX`/`pressMapY`. Do not
  use tile-local mouse coordinates directly: the MouseArea moves with its tile and
  that creates a feedback loop/jitter. The stable map delta and `pressLogical` produce
  a temporary entry in the reassigned `root.dragPreview` object. On release, it clears
  that preview and calls `Settings.setIn("outputs", outputName, {...})` with `x` and
  `y` snapped to 10 logical pixels. `Settings.setIn` is essential; mutating
  `Settings.outputs` does not notify bindings.
- `root.snappedPosition(name, logical, x, y)` docks only **on release**. The drag preview
  stays freeform (`MouseArea.onPositionChanged` writes the raw map-space location), then
  release chooses the nearest of the other output's four edges. `within()` clamps the
  perpendicular coordinate to the neighbour's usable span: a smaller monitor can slide
  anywhere vertically along a larger monitor's left/right edge (or horizontally along its
  top/bottom edge), but cannot leave a gap or diagonal detached placement. Edge values
  deliberately do not get re-rounded to 10px; they must be calculated from the output's
  true scaled dimensions rather than the rounded dimensions shown by niri.
- `niri msg outputs` rounds logical dimensions down.
  The current `eDP-1` is 2880px wide at scale 1.75, so its true width is
  `1645.714…`, not the reported 1645. A left edge beside `DP-9 x=4210` must therefore
  be rounded **outward** to `x=2564`; `x=2565` still overlaps by 0.714px and niri moves
  the output to the right. `arrangedLogical()` reconstructs exact dimensions from
  `output.current.width/height` and `logical.scale`, while `snappedPosition()` uses
  `floor` for left/above and `ceil` for right/below edges.
- `root.normalizeInvalidSavedPositions()` runs from `onOutputsChanged`. It replaces only
  a saved `{x,y}` that overlaps another *live* output with that output's accepted logical
  position. This one-time repair is needed for old state created before overlap protection;
  otherwise `NiriWrite` keeps reloading an impossible layout and niri keeps silently moving
  it somewhere else.
- `Services/NiriWrite.qml` observes `Settings.outputs` and emits the matching niri
  `output "NAME" { position x=… y=… }` block after its 350ms debounce. After writing,
  its `reloadConfig` `Quickshell.Io.Process` explicitly runs
  `niri msg action load-config-file` when `NiriWrite.included` is true. Keep this:
  output placement otherwise may save correctly without niri adopting it in the current
  session. The drag release additionally calls
  `root.applyOutputPosition(name, x, y)`, which starts the page-local `applyPosition`
  `Quickshell.Io.Process` with the exact argv
  `["niri", "msg", "output", name, "position", "set", "--", x, y]` for an immediate
  live move. The `--` is required: without it niri treats a negative logical coordinate
  as an option (`unexpected argument '-240'`). Keep this dedicated process:
  `Niri.action()` uses one shared shell process and is not reliable for concurrent output
  reconfiguration. stderr is logged as
  `Could not apply monitor arrangement: …`.
- The map's `spanW`, `spanH`, `originX`, and `originY` use effective saved geometry;
  `contentX`/`contentY` center the scaled span on both axes. Do not restore the old
  fixed `16 + …` tile origin — that was why arrangements were visibly top-left biased.
- Monitor cards use `Surface.Role.Control` plus an explicit one-pixel
  `Theme.outline` silhouette (two-pixel `Theme.accent` when selected) and pass
  `focused`/`hovered` state to `Surface`. The silhouette is intentionally style-agnostic:
  it keeps monitors separable in both Vitreous and Atmospheric without adding a style
  branch outside `Surface.qml`.

The user is usually at the machine while you work. Toggling their style or opening
panels over their screen is visible to them; put things back.
