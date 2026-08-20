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
Services/*.qml             SINGLETONS, one per concern (26 of them)
Widgets/*.qml              the primitive vocabulary (31 files, listed below)
Modules/Bar/               Bar.qml + one file per pill
Modules/Hub/               HubPanel.qml + its cards
Modules/Calendar/          CalendarPanel.qml + TimeCard/MonthCard/WeatherCard
Modules/Media/             MediaPanel.qml + NowPlayingCard
Modules/Settings/          SettingsWindow.qml + one *Page.qml per nav entry
Modules/Notifications/     NotifPanel.qml  (the ONLY Flickable in the shell)
Modules/G14/, Launcher/, Osd/, Session/, Toast/, Lock/
bin/                       the helper scripts (see "The helpers are first-party now")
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
`Dot` (the `·` between two readouts), `MaterialIcon` (ligature names from the
vendored Material Symbols Rounded), `BarItem`, `DropPanel`, `Poll`.

Names avoid QtQuick.Controls collisions on purpose: `GroupLabel` not Label, `Toggle`
not Switch, `PushButton` not Button, `ListRow` not Row.

## Quirks that will cost you an hour each

1. **Most Settings pages do not scroll.** `NotifPanel.qml` holds the shell's only Flickable
   outside the two explicitly scrollable pages below.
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
8. **Array-model delegates must declare their role.** A `ListView` delegate that passes
   `modelData` into a reusable component must first declare
   `required property var modelData`; otherwise Qt leaves the binding undefined and the
   delegate renders blank. `Modules/Notifications/NotifPanel.qml` follows this pattern.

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
`grim` is not installed. Two outputs: `eDP-1` (2880x1800, laptop) and `DP-1`
(2560x1440); drop-panels open on `Panels.screen`, which is the last-used output —
check `niri msg layers` before screenshotting the wrong one. Launcher and Settings
instead snapshot niri's currently focused output when opened.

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

## Bar and Keybinds page scrolling (NEEDS_CHANGING — completed)

Do not search for these pages: `Modules/Settings/SettingsWindow.qml` maps the `bar`
and `keybinds` navigation ids directly to `Modules/Settings/BarPage.qml` and
`Modules/Settings/KeybindsPage.qml`. The settings loader is already bounded by the
right-hand `Well`; no `SettingsWindow.qml` change was needed or made.

- The inspected settings plumbing is `Modules/Settings/SettingsWindow.qml` (page-id
  mapping and bounded loader) and `Widgets/Well.qml` (the top-anchored, content-sized
  inner layout). Only `Modules/Settings/BarPage.qml` and
  `Modules/Settings/KeybindsPage.qml` were modified.
- Both pages now use a root `Flickable` with `Layout.fillWidth`/`Layout.fillHeight`,
  `implicitHeight: Math.min(contentHeight, Theme.settingsHeight - Theme.padPanel * 4)`,
  `contentWidth: width`, `contentHeight: layout.implicitHeight`, and `clip: true`.
  Their sole content child is `ColumnLayout { id: layout; width: root.width }`, so its
  natural height sets the scroll extent while its rows retain the page width. The
  implicit-height cap is essential: `Well.qml` otherwise lets the loader expand to
  its content height, leaving a `Flickable` with no overflow to scroll.
- The shared interaction pattern is `flickableDirection: Flickable.VerticalFlick`,
  `boundsBehavior: Flickable.StopAtBounds`, and `acceptedButtons: Qt.LeftButton`.
  This preserves list-row clicks while allowing wheel scrolling and left-button
  drag/touch flicking for content taller than the settings well.
- `BarPage.qml` keeps its module metadata (`root.modules`) on the Flickable; the
  position selector, module `Repeater`, spacer, and ordering note live in `layout`.
  `KeybindsPage.qml` likewise keeps `FileView`, parsed `root.binds`, and
  `root.shellCalls` on the Flickable; its shell actions and niri-binds rows are in
  `layout`. Do not move those root properties into the layout without updating their
  existing `root.*` references.

## Focused-monitor modal placement (NEEDS_CHANGING — completed)

`Services/Niri.qml` derives `focusedWorkspace`, `focusedOutput`, and `focusedScreen`
from the existing niri event stream. `WorkspaceActivated` already updates every
workspace's `is_focused` flag, so it provides the normal focused-output fallback.

`Services/Panels.qml` keeps `launcherScreen` and `settingsScreen` separate from the
last-used `screen` for drop-panels. `showLauncher()` and `openSettings()` snapshot a
one-shot `niri msg -j focused-output` result before mapping their surfaces; the event
stream state is the fallback if that command fails. This avoids the race when a
keybind immediately follows an output-focus change. `Services/Launcher.qml` calls
`showLauncher()`, while the Settings IPC already uses `openSettings()`. The window
files bind to their respective snapshots; an open modal therefore stays put if focus
changes underneath it.

## Panel close lifecycle (NEEDS_CHANGING — completed)

Hub/G14/Notifications use `Widgets/DropPanel.qml`'s `rendered` flag, while Settings
and Launcher define the same flag locally. `visible` remains true until a timer for
the style's exit duration retires the layer surface, allowing the exit motion to
paint. The timer checks `shouldShow` again, so reopening during an exit reverses the
animation rather than hiding the newly reopened surface.

Do not put that retire action in an opacity `Behavior`'s `SequentialAnimation`.
That coupling can restart Hub and G14 at full opacity while closing. Behaviors should
only animate visual properties; the separate timer owns the window lifecycle.

## G14 fan history (NEEDS_CHANGING — completed)

`Services/G14.qml` records the existing three-second `g14-sensors` fan readings in
`fanHistory`: three arrays, one per physical fan, capped at `fanHistoryLimit` (60
samples / three minutes). Reassign the history object after sampling; mutating an
array in place will not notify the `FanCard.qml` trace bindings. Missing fan data is
not recorded as zero, so a failed sensor field cannot impersonate a stopped fan.

`Modules/G14/FanCard.qml` renders the samples as adjacent vertical bars inside each
fan's own `Surface.Role.Well`; time advances left to right and RPM rises upward. The
charts share the same per-fan, session-relative RPM ceiling as their readouts (with
the existing 7000 RPM floor), since sysfs exposes no absolute fan maximum. They are
intentionally effect-free: updating only with the three-second sensor poll and never
adding a live blur or glow layer.

## Launcher desktop-icon fallback

`Modules/Launcher/ResultRow.qml` must never pass a desktop entry's `Icon=` value
to `MaterialIcon`: freedesktop names such as `network-wired` are not Material
Symbol ligatures and otherwise render as literal overflowing text. Resolve app
icons with `Quickshell.iconPath()` and, if that has no result, use the known
`apps` Material glyph. Calculator and clipboard results own Material icon names,
so they retain their individual fallback glyphs.

## Hub tile and clipboard sizing

`Widgets/Tile.qml` derives a tile's height from its icon/label/value stack plus
two `Theme.padControl` insets. Do not replace this with a fixed height: it keeps
the top and bottom padding equal as font metrics change.

`Modules/Hub/HubPanel.qml` deliberately has no `Layout.fillHeight` cards. `DropPanel`
grows from the Hub's natural implicit height when a card expands, so opening an accordion
does not squeeze a neighboring card or stretch the other column. `ClipboardCard` keeps a
two-row compact list; its expanded history replaces that list with filter and remove
controls. Each column ends with a flexible empty `Item`, which pins cards to the top while
keeping the two column containers the same height. Hub sets `panelHeight: 0`, so
`DropPanel` sizes it to the natural content height plus `Theme.padPanel` on every side;
this prevents a taller fixed panel floor from leaving a bottom "chin". Its column row also
uses its natural height rather than `Layout.fillHeight`, so it cannot add slack of its own.
`DropPanel` also honors an optional root `panelContentHeight`; Hub supplies its visible card
bottom rather than `ColumnLayout.implicitHeight`, which excludes its balancing spacers from
the panel height calculation.

## Drop-panel application-edge alignment (NEEDS_CHANGING — completed)

`Widgets/DropPanel.qml` is the shared placement surface for Hub, G14, and Notifications.
Its `PanelWindow` usable area already begins below the top bar's exclusive zone, so its
panel `topMargin` is only `Theme.barGap`. Adding the bar's height there applies that reserved
space twice and makes the panel sit below the top edge of application windows. Keep this as a
gap-only offset so all shared drop-panels remain aligned with Niri's application area.

## Battery charge colour

`Theme.batteryColor(percent)` is the single charge-level rule: green at 50% or above,
yellow from 20% through 49%, and red below 20%. Apply it only to a battery glyph; associated
text and meters keep their ordinary colours. `ListRow` exposes `badgeIcon`/`badgeIconColor`
for an overlay at the lower-right of a device icon, which the Bluetooth rows use for charge.
Do not repurpose the rule for battery health or charge-limit settings, which describe different
concepts. The consumers are the Battery card, the lock screen, and the Bluetooth rows.
The **bar** does not use it directly — see "Colour in the bar" below.

## G14 pill temperature

`Modules/Bar/G14Pill.qml` presents CPU temperature as a compact `thermostat` glyph and
reading. The ladder is `Theme.cpuTemperatureColor()`: yellow at 70°C, orange at 80°C,
and red at 85°C — but the pill reaches it through `Theme.cpuTemperatureAlert()`, which is
neutral below 70. The shared `Theme.barReadoutGap` keeps this and the battery glyph/value
pair tight without reducing the spacing between independent bar indicators.

## Clock and media panels, and weather (NEEDS_CHANGING — completed)

Five drop-panels now, not three. `Modules/Calendar/CalendarPanel.qml` (`panelId:
"calendar"`, `align: "center"`) hangs under the clock pill; `Modules/Media/MediaPanel.qml`
(`panelId: "media"`, `align: "left"`) under the media pill. Both set `panelHeight: 0` and
report a `panelContentHeight`, exactly as the Hub does — a month grid and one track are
short, and the 550px floor would leave a chin. `Services/Panels.qml` needed no code change
beyond its comment; `Modules/Session/ShellIpc.qml` gained `calendar` and `media` toggles.

- **`Widgets/BarItem.qml`'s MouseArea now sits *under* the pill content**, not over it.
  This is what lets a pill be pressable and still hold controls: the media pill opens its
  panel while its transport buttons keep working. Do not move it back above the Surface —
  the outer grab would take every press first, and DESIGN.md §2.5 says the inner
  MouseArea wins. Nothing that is not a nested control accepts mouse events, so
  everything else still falls through.
- `Modules/Bar/MediaPill.qml` is therefore a **Control**, not a Well, and takes a
  `required property var screen` from `Bar.qml`. Its label and spectrum read
  `root.contentColor` rather than fixed colours: with the panel open the pill is `on`,
  which in Vitreous is a solid accent fill that accent bars would vanish into.
- `Modules/Bar/Clock.qml` deliberately has **no `on:` binding** even though it now owns a
  panel. Item 10 of the task queue was the clock turning accent-coloured; giving it a
  panel is not licence to put that back.
- `Modules/Media/NowPlayingCard.qml` holds the chosen player as a **dbus name**, not an
  object — Mpris hands out fresh wrappers when a client restarts. Its scrubber and volume
  Groove both use the `onLivePositionChanged`/`onLiveVolumeChanged` push-in pattern,
  because `Groove` breaks its own `value` binding on first drag (quirk 2 above).
  Quickshell only updates `position` when something emits `positionChanged`, so the card
  pokes it once a second while playing and not at all otherwise.

`Services/Weather.qml` shells `curl` at `wttr.in/<location>?format=j1` every 30 minutes.
One request carries geolocation, the place name, current conditions, three days of
forecast and the sun times — which is why it is not Open-Meteo, which would be three
calls. Both temperature scales are in every payload, so switching units re-reads rather
than re-fetches and **only the location invalidates what is held**. It does not stop on
battery, unlike `Updates`: that one spawns a database sync, this is one small request, and
weather that is only correct on AC is a broken readout. A failed refresh keeps the last
payload on screen. Settings: `weatherEnabled` / `weatherLocation` / `weatherUnits`, edited
at the bottom of `Modules/Settings/BarPage.qml` (weather belongs to the clock pill, so it
is not its own page). `Weather.hasData` is gated on `enabled`, which is what empties the
pill and the card together.

`Weather.iconFor(code, day)` maps World Weather Online condition codes onto Material
Symbols, grouped by what the sky is doing rather than one arm per code. **Verify any new
ligature against the font before using it** — `Assets/fonts/MaterialSymbolsRounded.ttf`
carries them as GSUB ligatures over the uppercase ASCII cmap, and a name the font lacks
renders as literal text with no warning.

## The media panel's spectrum, and cava's two streams

`Widgets/Spectrum.qml` is the wide audio band in `Modules/Media/NowPlayingCard.qml`, sitting
between the track block and the scrubber. It is a `Surface.Role.Well` with 32 bars rising
from the baseline, effect-free (DESIGN.md §8 rule 4 — this updates per frame, so it never
goes inside a live blur or glow). It claims its own cava stream from
`Component.onCompleted`/`onDestruction`, which is correct precisely because `DropPanel`
destroys panel content on close; `active: root.hasPlayer` parks the stream when the panel
is open with nothing playing.

`Services/Cava.qml` now runs **two** independent, separately refcounted streams, because
cava emits one bar count per process:

- `bars` / `barCount` (6) / `want()` — the bar pill's, unchanged in every respect.
- `wideBars` / `wideBarCount` (32) / `wideBarMax` (1000) / `wantWide()` — the panel's.

Do not try to serve both from one process by folding 32 bars down to 6. It was tried; it
changes the pill, and the pill is deliberately frozen.

Two things about cava's config that cost an hour:

- **`channels` is an `[output]` key, not an `[input]` one.** The pill's config sets it under
  `[input]`, where cava ignores it, so that stream is really cava's default *stereo* output:
  the left channel reversed followed by the right. Six bars therefore means three bands and
  their mirror image. That is left exactly as it is on purpose. The wide stream spells
  `channels = mono` + `mono_option = average` under `[output]`, because 32 bars whose right
  half mirrors the left is obvious at panel width.
- `ascii_max_range` is the amplitude resolution. The pill's 7 is a visible staircase on a
  band taller than ~30px; the wide stream asks for 1000 and divides by `wideBarMax`.

Geometry lives in `Config/Theme.qml` (`spectrumHeight`, `spectrumBarGap`,
`spectrumBarMinimum`, `spectrumFootAlpha`) next to the fan-trace tokens, for the same
reason: what a chart looks like is not a style decision.

`Theme.mediaPanelWidth` (440) is the one sanctioned exception to the shared drop-panel
width — the media panel already sizes its height to its content, and one track stretched
across 680px read as a panel that had failed to load. `NowPlayingCard` also uses
`spacing: Theme.gapGroup` rather than the card default, with 60px art and a 34/28/24
transport ladder.

Verifying this on the live shell: `qs ipc call shell media` does **not** toggle the panel
shut — `ShellIpc` passes `Quickshell.screens[0]`, whose identity never matches
`Panels.screen`, so `Panels.toggle` re-opens (and rebuilds) it instead. Use
`qs ipc call shell open media` and `qs ipc call shell closePanel`. Also note that niri does
not composite layer surfaces over a **fullscreen** window, so a panel on an output holding a
fullscreen video is in `niri msg layers` but not in a screenshot, and
`niri msg action screenshot-screen` writes its file *after* the command returns — crop it in
a later shell call, not the same one.

## Atmospheric surface separation (NEEDS_CHANGING — completed)

The palette cannot be trusted to contain an elevation ladder, and Atmospheric was the
style that depended on one. `palette-gen` currently emits `background`, `surface` and
`surface_dim` as the **same** colour, `surface_container_high` equal to
`surface_container`, and no `surface_variant` at all (`Colors.qml` aliases that to
container-high). Atmospheric's recipe named a different one of those per role, so a
card composited over a panel of its own source colour returned the panel's colour: no
card/panel step, and a groove's unfilled track was the colour of the card holding it.
That is the whole of the "nothing has contrast in atmospheric" report.

- `Style.shade(c, k)` is the fix and the thing to reuse. Signed step along the
  elevation ladder, alpha preserved: positive `k` is raised, negative is recessed,
  which means lighter/darker in dark mode and the reverse in light mode (matching how
  Material's container ladder inverts). Do **not** go back to naming palette roles
  per level — derive them.
- Atmospheric's fills are now one `base` (`Colors.surfaceContainer`) plus a step per
  role: panel −0.05/−0.12, card +0.10, well +0.15, control +0.30. Alpha still carries
  only the user density (`dens`) and the grade falloff (`gradeK`); the step carries the
  separation. Those two jobs were conflated before, and density cannot separate a
  surface from a surface of its own colour.
- **Every role steps UP. Recessed does not mean darker in this style**, and this is the
  part that took three attempts. A well stepped *down* separates fine on paper and reads
  as a smudge or a hole punched through the glass — in a dark glass style every layer
  stacks by adding light. The Hub's System card (six wells side by side) is where that
  looks worst and the first place to check after touching any of this. Ordering, darkest
  to lightest: **panel, card, well, control.** The §6 control/well pair separates on the
  two channels §6 names for it — the well is flat where the control has a falloff, and
  denser (0.66 vs 0.58) — plus a smaller step.
- **The alphas are deliberately lower than the pre-derivation ones** (panel 0.76, card
  0.58, well 0.66, control 0.58, against 0.86/0.70/0.74/0.62 before). The first pass at
  this raised them instead — 0.88/0.84/0.90/0.82 — which read as contrasty and killed
  the frosted-glass translucency that is the whole point of the style; that was the
  user's next report. Do not buy contrast in alpha here. The step is free; alpha is not.
- All four steps scale with one `atmospheric.separation` tweak (default 1.0, first
  slider in StylePage's Atmospheric block). Per-role separation sliders are not on
  offer, for the reason the other multipliers are not: the ordering above is what the
  style is read by, and one drag should not be able to invert it.
- Measured on the live shell, dark, default tweaks, over one wallpaper: panel `#3e4c58`
  → card `#4e5864` → well `#5a606d` → control `#636c77`. Adjacent pairs are 8-16 levels
  per channel apart, which is enough here and is all that is needed. Stat tiles are
  Wells and read as lit glass panes; `Tile` is a Control and comes toward you.
- Only `Widgets/Surface.qml` reads these tokens (`baseTop`/`baseBottom`), so nothing
  else needed touching. `Theme.gauge` (a Meter's unfilled track) is a light scrim and
  stays one — it is style-invariant on purpose. Watch it, though: it now lands on a
  *lighter* well than it was designed against, so its contrast is the thinnest it has
  been. Its own token is the place to fix that if it ever needs it, not the well.
- Light mode is untested and is where this is most likely to be wrong: `shade` inverts
  there, so the control's +0.30 becomes 30% *toward black* — a mid-grey slab on a
  near-white card, which is not what a raised surface should look like. If light mode
  ever matters, compress the step magnitudes inside `shade` (there is less headroom
  above white, and the eye needs smaller steps on light grounds anyway) rather than
  adding a light-mode branch to every token.

## Three power sources, and the axis that owns the profile

The machine can be powered three ways and the shell now knows which: **barrel**,
**USB-C**, or **battery**. `Services/PowerSource.qml` owns the axis, and it remembers
the platform profile and the internal panel's refresh rate per source, learned as you
go.

**The detection is ordered, and the order is the whole trick.** `bin/g14-sensors`
`power_source()` tests USB-C *first and positively*, off the UCSI connector supplies
(`/sys/class/power_supply/ucsi-source-psy-*/online`), and only then falls back to
`ACAD/online` for barrel. That matters because this machine does not answer the
question you would otherwise need answered — whether `ACAD`, the generic ACPI adapter,
is raised by a Type-C charger or only by the barrel jack. Both readings give the same
three answers under this ordering, so the ambiguity never has to be resolved. Do not
"simplify" it to test `ACAD` first. Barrel *and* USB-C attached at once reports as
`usbc`; nothing distinguishes them at that point and it is the lower power budget.

**The profile had three writers and now has one.** This is the part that will bite:

- **asusd's own rule.** `/etc/asusd/asusd.ron` ships
  `change_platform_profile_on_ac: true` / `change_platform_profile_on_battery: true`,
  which slams Performance the instant any adapter appears and Quiet when it leaves.
  It has no barrel/USB-C concept. Both flags must be **false** for this feature to
  work, followed by `systemctl restart asusd`. If profiles start snapping back to
  Performance on their own, check that file first — nothing in this repo can stop it.
- **`Services/Mode.qml` gave the profile up.** It used to apply `settings.powerProfile`
  on every Laptop/Desktop transition; `powerProfile` is gone from `Settings.defaultLaptop`
  and `defaultDesktop` entirely. Mode keeps what is genuinely about being docked — idle
  timeouts, lid policy, lighting. Do not put a profile write back into it.
- The G14 panel's own control stays, and now also calls `PowerSource.remember()`.

Why two axes rather than folding this into Mode: Mode asks "am I set up at a desk"
(AC **and** an external display), this asks "how much power can the machine draw". A
100W USB-C brick and the 240W barrel are the same thing to Mode and are not the same
thing to a Performance profile. One attribute, one axis.

Things that will cost an hour:

- **Capture is disarmed across a transition**, and that is not optional. The profile
  arrives up to a poll after `asusctl` is called, so a capture running in that window
  writes the *previous* source's values into the bucket for the one just entered — and
  the memory converges on one value for all three. `enter()` clears `capturing`,
  `settleTimer` (8s) re-arms it. If the hardware never adopted what was asked for,
  capture records what actually happened: the memory holds reality, not intent.
- **`onCapturingChanged` captures once on re-arm**, not just on the next change.
  Without it a state whose values are already correct is never recorded and the bucket
  stays empty forever — "last used" has to include "what it already was".
- `remember()` forces `capturing` true, because a value set by hand inside the settling
  window is unambiguous and is exactly when someone is most likely to change it.
- **The refresh rate is stored as rounded Hz, never as niri's mode string.** niri
  reports 60001 mHz and wants its own exact string back, so `applyHz()` looks the
  string up from the live mode list at apply time. A stored string goes stale the
  moment the panel runs at another resolution. Same reason `DisplayCard` carries the
  string through rather than rebuilding it.
- **`refreshHz` is deliberately absent from the seeds** in `Settings.defaultPowerSources`
  (which otherwise reproduce asusd's old rule: Performance / Balanced / Quiet, so
  taking the rule over changes nothing). An unasked-for drop to 60Hz on first unplug is
  a worse surprise than doing nothing; the memory fills it in the moment a rate is set
  by hand in that state. "Leave alone" is a real value in the HardwarePage selector.
- `Settings.powerSources` merges the seeds **per source**, not with one top-level
  `Object.assign` — a stored block naming only `refreshHz` must not drop the profile
  beside it.
- `PowerSource.arm()` is called from `shell.qml`, for the usual reason: it is read only
  from the G14 panel and HardwarePage, both destroyed on close, so on a session where
  neither was opened nothing would notice the barrel coming out.
- `Modules/Settings/HardwarePage.qml` now carries **two** selectors — Power source and
  Mode — and scrolls (quirk 1). `Mode.displayReason` exists so the G14 glance line can
  show the power source without also repeating "on AC".

## The helpers are first-party now

`g14-sensors`, `g14-asusd` and `palette-gen` used to live in `~/.local/bin` and were
reached by absolute path (`bash -lc "$HOME/.local/bin/g14-sensors"`,
`PALETTE_GEN = HOME / ".local/bin/palette-gen"`). They are in `bin/` and are resolved
relative to the loaded shell now, like every other helper here:
`Services/G14.qml`'s `sensorsHelper`/`asusdHelper` are `Quickshell.shellDir + "/bin/…"`,
and `bin/zephyr-theme`'s `PALETTE_GEN` is `Path(__file__).resolve().parent /
"palette-gen"`. So a moved or duplicated checkout runs its own copies rather than
whichever version is on PATH.

- **`~/.local/bin/g14-sensors`, `g14-asusd` and `palette-gen` are symlinks into `bin/`**,
  kept so they are still typeable at a prompt. Nothing else on the machine referenced
  them (checked), so they exist for convenience — but a `git mv` inside `bin/` breaks
  them and they must be repointed by hand. `palette-gen`'s three
  `.pre-*-20260808` backups are untouched and are still real files in `~/.local/bin`.
- `Path(__file__).resolve()` in `zephyr-theme` follows the symlink back to the checkout,
  so running it as `zephyr-theme` from PATH resolves the same `palette-gen`.
- The `bash -lc` wrapper G14 used is gone. It was only there to expand `$HOME`; the
  scripts are `#!/usr/bin/env python3` and exec directly, which is one less process
  every three seconds.
- **`bin/` is not in `bin/zephyr-greeter`'s `COPY` list**, so the greeter's tree has no
  `bin/`. That is fine and was already true of `Theming`/`GpuClock`/`BtAgent` — none of
  those singletons, and not `G14`, is reached from `greeter.qml`. A greeter feature that
  needs a helper has to add `"bin"` to `COPY`.
- `__pycache__/` is gitignored now. `zephyr-theme` imports `palette-gen` via
  `SourceFileLoader`, so it writes `bin/__pycache__/palette-gencpython-*.pyc` on every
  run, and one stale `.pyc` was already tracked.

## Checking an icon name before you use it

`bin/glyph-check apps monitor usb usb_c` answers the question CLAUDE.md used to only
warn about. `MaterialIcon` renders a ligature name, and a name
`Assets/fonts/MaterialSymbolsRounded.ttf` lacks comes out as literal overflowing
**text** — no Qt warning, nothing in `qs log`, invisible until someone looks at the
panel. It is a pure-stdlib TTF parse (cmap → GSUB lookup type 4); fontTools, harfbuzz
and `ttx` are all absent on this machine, which is why it is hand-rolled. Exits
non-zero if any name is missing, so it can gate a change rather than only inform one.
Verified: `usb`, `power`, `charger`, `battery_full` exist; `usb_c` does not.

## Words in the shell (NEEDS_CHANGING — completed)

"There are many unnecessary notes… this is too verbose, and really doesn't convey the
right message either" — the example given was the G14 glance line, which read
`▣ Freed (hidden from niri)`: a glyph, a state, and a parenthetical explaining an
implementation detail nobody had asked about. It was not one bad string. Roughly forty
of them across the shell were doing the same three things, so the fix is a rule rather
than a list.

**A label names the thing. It does not explain it, justify it, or repeat itself.** The
three failures, each with the shape to look for:

- **The parenthetical.** `Freed (hidden from niri)`, `DGPU (ASLEEP)`, `dGPU awake, idle`,
  `50% brightness`. A qualifier bolted onto a state, saying either how the state was
  achieved or something the value beside it already says. `Services/Mode.qml`'s
  `dgpuState` is now `No dGPU` / `Asleep` / `Awake` / `Driving display` — it is read
  beside a `developer_board` glyph in all three places it appears, so it does not carry
  the word "dGPU" either. `HardwarePage.qml` is the one site that wants the word and
  composes it there.
- **The subtitle that restates its label.** `ListRow.sub` was the worst offender:
  "Apps — Installed launchable applications", "Natural scrolling — Content follows your
  fingers", "Slash ledbar — The lid light strip". A `sub` earns its place only when it
  carries a *value* (an address, a battery percentage, `sudo pacman -S wlsunset`) or a
  state the label cannot (`On battery`). `ListRow` already hides an empty `sub`, so
  deleting the line is the whole edit.
- **The `Note` that is documentation.** "Tweaks are saved per style — each one keeps its
  own set, and Reset only clears this one." A Note is a footnote, not a paragraph: it
  survives if it tells you something you cannot see and would otherwise get wrong
  ("Switching profile rewrites these.", "Comma-separated. Enter to apply."). It goes if
  it explains why the shell is built the way it is — that belongs in a code comment, and
  in several cases the comment is where it went.

Empty states got the same treatment: `No networks found — tap Scan` → `No networks`
(the Scan button is right there), `Nothing is hidden. Search for an app above to add
it.` → `Nothing hidden`.

`Widgets/Note.qml` now defaults to `visible: root.text !== ""`, because culling a note
otherwise leaves a blank line where it used to be, and several are conditional. **A call
site that sets `visible` itself replaces that default** — so a Note with an explicit
`visible` must never resolve to empty text. Two in `ThemePage.qml` did after this pass;
one was deleted, and the other was a `Layout.fillWidth` Note acting as the spacer before
the Regenerate chip, so it gave up `fillWidth` to a real `Item` spacer beside it.

What was deliberately kept: the three style blurbs on StylePage (three-word lists, and
they are how you pick a style you have not seen), toast prompt bodies (a prompt has to
state its consequence — but "Nothing needs it and you're on battery. This restarts the
session." is now "Nothing needs it. Restarts the session."), and anything naming a fix
you can act on.

`Mode.reason` and `Mode.detail` are **gone**, not shortened. Both spelled out the AC half
of the answer that `PowerSource.label` now gives better — barrel and USB-C are two answers
where "on AC" was one — so every consumer was repeating itself. `Mode.displayReason` is
what is left.

## The separator dot

`Widgets/Dot.qml` is the `·` between two readouts — date · time in the clock pill,
profile · vitals in the G14 pill, hostname · uptime in the Hub header. All three used to
draw their own Rectangle and all three had drifted: two spelled a 2px box with `radius: 2`
(Qt clamps that to width/2, so it was a rounded square, not a circle) and one used 3px at
half strength. Size and alpha are `Theme.dotSize` / `Theme.dotAlpha` and live nowhere else.
The widget carries **no anchors of its own** — it lands in a Row in the bar and a RowLayout
in the Hub, and a layout-managed item with anchors warns once per instance, so centring
stays at the call site.

## Hub pill Internet status

`Modules/Bar/StatusPill.qml` uses `Networking.connectivity`, not a device's `connected`
link state, for its Internet indication. `Full` shows the active transport glyph in the
pill's own content colour; `Portal` and `Limited` show the warning-coloured
`signal_wifi_bad` glyph; `None` shows a dim `wifi_off`. Keep this distinction:
association with a Wi-Fi AP or an Ethernet carrier alone does not establish usable
Internet access.

## The dGPU toggle writes the file niri includes

`Services/GpuToggle.qml` does not own a fixed filename. The generated block lived in
`ari-gpu.kdl` under the previous shell and this build renamed it to `zephyr-gpu.kdl`,
but the user's `config.kdl` kept the old include — so every free and restore wrote a
file niri never read, restarted the session, and changed nothing, while `ignoring`
went on reporting the orphaned file's contents and the panel offered to "Restore" a
dGPU that had never left. That is the failure mode this now prevents:

- `NiriConfig.includes` parses `include "…"` out of `config.kdl` (skipping commented
  ones — DMS's are kept as documentation). It exists for this consumer.
- `GpuToggle.kdlName` picks the first of `["zephyr-gpu.kdl", "ari-gpu.kdl"]` that is
  included, falling back to the first so a fresh install still has somewhere to write.
  `wired` is false when neither is; `ignoring` is **gated on `wired`**, which is what
  stops an orphaned file from claiming the dGPU is freed.
- Not wired means: no automatic offer, `toggle()` returns, `MachineCard`'s chip is
  unavailable, and `status` appends `· niri include missing`.
- `renderNode` is still hardcoded to `/dev/dri/renderD128`. That is the nvidia card on
  this machine (`/dev/dri/by-path/pci-0000:01:00.0-render`; amdgpu is at `65:00.0` →
  `renderD129`), but DRM node numbering is probe order, not identity. If it ever
  flips, "Free dGPU" hides the **iGPU** and the session does not come back — resolve
  the node from `/sys/class/drm/renderD*/device/driver` before trusting it further.

## Colour in the bar (NEEDS_CHANGING — completed)

The bar was a row of unrelated hues: an orange bell, an orange wifi glyph, an orange VPN
key, a blue bluetooth glyph, a green battery, an orange thermometer at 51°C, a grey fan.
Every one of them was colouring a state that is *normal*, so the row read as decoration
and the eye stopped finding the one colour that meant something.

**The rule now: colour in the bar means "look at this."** A pill's glyphs and readouts
take `root.contentColor` (the `BarItem`'s, which already follows its `on`/hover/press
state) and only leave it when a value is outside its ordinary range. `Theme.fgDim` is
still allowed for *off* — muted audio, bluetooth disabled, no connectivity — because that
is a weight, not a hue.

- `Theme.batteryAlert(percent, normal)` and `Theme.cpuTemperatureAlert(celsius, normal)`
  in `Config/Theme.qml` are the bar's ladders: `normal` until the value crosses the first
  threshold, then the full `batteryColor` / `cpuTemperatureColor` ladder. The panels keep
  the plain ladders — a battery card is a readout you went looking for, and green there is
  the answer to the question you asked. `Theme.cpuWarnAt/cpuHotAt/cpuCriticalAt` name the
  thresholds so the two functions cannot drift apart.
- What is still allowed to be coloured in the bar: `Theme.bad` for `Mode.dgpuWasting`, for
  a peripheral at ≤15%, and for an urgent workspace; `Theme.warn` for DND and for limited
  or captive-portal connectivity; the ladders above once they fire; and the solid accent on
  the active workspace (DESIGN.md §2.6's segmented fill).
- What was deliberately **de**-coloured, with the reasoning in the file comments: the
  notification bell and its unread count (the filled glyph plus the number already say it),
  the VPN glyph (it is absent when the VPN is down — its presence is the signal), the
  bluetooth and wifi glyphs when things are working, the G14 profile glyph (moon / scale /
  flame already distinguish themselves), and `ModePill`'s dGPU dot, which now separates
  awake from asleep by alpha (1.0 vs 0.35) instead of green versus yellow.

Do not reintroduce accent-on-normal here. If something new needs to stand out in the bar,
it needs to earn it by being abnormal.

## A tile's two targets, and why the chip has its own ring

"It's difficult to tell whether clicking a card will drop it down or enable/disable it"
is `Widgets/Tile.qml`, and only that file — the six expandable tiles (Wi-Fi, Bluetooth,
Ethernet, Night Light, Keep Awake, Slash ledbar). The split itself is right and is not
what to change: **the body is the switch, the chevron is the disclosure.** What was
missing is that neither half was drawn.

- **Hover did not discriminate.** The chevron's MouseArea is a *child* of the body's, so
  `body.containsMouse` stays true over it and the whole tile lit identically either way.
  `hovered`/`pressed` are now scoped (`&& !chev.containsMouse`), so the pointer visibly
  hands off between the two. This binding is correct whichever way Qt routes the hover —
  don't "simplify" it back on the theory that the child already blocks the parent.
- **The chevron is a chip now**, matching every other disclosure in the shell (they are
  all `IconButton`). It cannot literally *be* an IconButton: the body's MouseArea is
  declared over the whole surface and takes the chip's hover and press first. So the chip
  is drawn inside the layout and driven by the nested MouseArea.
- **A `Surface.Role.Control` chip on a Control tile is invisible at rest**, which is the
  trap. Same fill as the tile under it, and `rimControl` is `0.00` in both frosted styles
  — so the chip only appeared once you found it with the pointer, which was the original
  complaint verbatim. It needs a mark of its own.
- **That mark is a scrim, not a ring**, and the first pass got it wrong. An outlined
  circle (the `DisplaysPage` monitor-silhouette answer) is a hard edge on a surface that
  has none, and it read as something dropped onto the tile rather than part of it — "the
  circle and icon look out of place" was that. A soft disc separates just as well and
  belongs to what it sits on. It is mixed from the **tile's own `contentColor`**, not from
  `outline`: on an accent-filled tile a neutral grey disc goes muddy, and this one cannot.
- Open is the rotation plus the glyph coming up to full weight, with the detail unfolding
  right underneath. **No accent on the chip** — a disclosure is not one of the four things
  solid accent is spent on (§2.6), and an accent glyph would vanish on a tile that is
  already accent-filled because it is on.
- `Tile.discloseSize` (22) is reserved on the icon row of **every** tile, expandable or
  not, or a row that mixes the two comes out ragged. The Hub's Screen card is that row:
  Night Light, Appearance (no chevron), Keep Awake.

One deliberate inconsistency left: `ConnectivityCard.qml`'s Ethernet tile expands from its
body as well as its chip. There is nothing to toggle there, so no press can surprise you —
the rule only has to hold where both meanings exist.

## The workspace switch

`Modules/Bar/Workspaces.qml`'s track is a `Surface.Role.Control` (`scalesOnPress: false`,
no reactive state), **not** a Well — it sits in the same plane as the pills beside it, so
the group reads as a switch lying on the wallpaper rather than a groove cut into it. Each
slot then carries its own `Surface.Role.Well` spot inside that track, which is what makes
it read as a switch with several positions instead of a strip of numbers with one lit.

That Well-inside-Control is the same relationship a `Groove` has inside a `Card`, and it
was checked in all three styles: Architectural draws a hairline per spot inside the track
hairline, Vitreous a soft denser fill, Atmospheric a distinct step. It is the one place a
Well is nested in a Control, and the CLAUDE.md warning about Atmospheric wells reading as
holes is about the global panel/card/well/control ladder, not this local nesting.

The spot is declared **inside the delegate**, so it paints over the sliding hover and
selection surfaces, and it fades to zero opacity whenever `slot.active` or
`root.hoveredIndex === slot.index`. That is what keeps it from covering them; do not move
it above `wsRow` and do not switch it to `visible:`, which would kill the crossfade.

## Trackpad scroll speed, and why config.kdl's input block is a trap

`config.kdl` has its own `input { touchpad { … } }` and it is **dead**. `zephyr.kdl` is
included last, declares a second `input` block, and niri takes the later one whole —
so every key in config.kdl's touchpad block is discarded, not merged. Worse, `zephyr.kdl`
is `NiriWrite`'s generated file, rewritten in full on any watched change: a hand-added
line there survives until the next theme change and then silently vanishes. Anything
niri-input-shaped therefore has to go through `Settings` → `NiriWrite.watched` →
`_emit()`, never into either file by hand. A comment marking the dead block is in
config.kdl.

`Settings.touchpadScrollFactor` / `Settings.mouseScrollFactor` (default 1.0) emit
niri's `scroll-factor`, edited by the two "Scroll speed" grooves in
`Modules/Settings/InputPage.qml`. This is a **separate knob from `accel-speed`** and the
distinction is the thing to keep straight: libinput's pointer acceleration does not
touch scroll deltas at all, so no value of the Speed slider will ever change how far a
two-finger flick travels. That is why they are adjacent sliders with the scroll one
labelled in `×`.

`InputPage.qml` scrolls now (the BarPage/KeybindsPage `Flickable` shape — see quirk 1);
the two extra grooves put it past the settings well's ~612px.

`Settings.touchpadDisableWhileTyping` (default **true**) emits niri's `dwt` presence
flag next to `tap` — "Ignore while typing" on InputPage. Not the same knob as libinput's
palm detection, which is automatic and size-based: `dwt` suppresses the pad for a moment
after each keystroke, which is the one that stops a thumb from moving the caret
mid-sentence. It is a presence flag, so there is no `dwt false` to write.

`Widgets/WheelBoost.qml` is the other half of that setting. A low `scroll-factor` scales
the axis deltas every client receives, and a Qt `Flickable` spends them linearly — one
scrolled pixel per delivered pixel — where GTK and the browsers run kinetic acceleration
on top and quietly hide the same factor. At 0.10 the shell's panels were unusable while
Firefox still felt fine. So every Flickable in the shell (the five settings pages and
`NotifPanel`'s history ListView) declares `WheelBoost { flick: <the flickable> }`, which
divides the factor back out, clamped to `[1, 10]`. It must be handed its Flickable
explicitly: Flickable's default property reparents what it is given onto `contentItem`,
so `parent` inside it is the moving content, not the viewport that owns `contentY`. It
handles only the continuous `pixelDelta` path and hands a discrete mouse wheel back
unaccepted, so notch feel stays as Qt tuned it.

## The dark tint leaves the shell, and three targets that were never arriving

"Not all of my apps follow the theme, and they especially don't match when the dark tint
is changed" was four independent faults, only one of which was the tint. Worth reading
all four before touching `bin/zephyr-theme`, because three of them were **silent** — the
target reported itself applied on every theme change and the file it wrote was inert.

**1. `render()` leaves an unknown role as its literal placeholder, and two roles are
always unknown.** `palette-gen` emits no `surface_container_low` and no `surface_variant`,
and every installed template asks for both. In a config file that tolerates junk that is
merely invisible; in VS Code's theme JSON it was not — ten chrome keys (sidebar, panel,
active tab, inputs, dropdowns, quick input, notifications, sticky scroll) were the *string*
`"{{colors.surface_container_low.dark.hex}}"`, which VS Code drops in favour of its own
defaults. qt5ct/qt6ct had the same holes. `derive_missing_roles()` now fills them before
rendering: `surface_variant` = `surface_container_high` (**matching the alias
`Services/Colors.qml` already applies** — a role that means one thing in the shell and
another in GTK is worse than a missing one), `surface_container_low` halfway between
`surface` and `surface_container`. Leaving the placeholder visible is still right for a
role nobody has derived; do not change that behaviour, add the derivation.

**2. The `nvim` target wrote a file nvim cannot load.** DMS's `neovim-colors.lua` is not a
colourscheme — it is a shim that `require`s the `AvengeMedia/base46` plugin and reads
DMS's own `settings.json` to pick a base theme to harmonise. Neither is on this machine,
and it landed in `lua/` rather than `colors/`, so it had no name to `:colorscheme` and
nothing ever sourced it. Replaced by first-party `Assets/templates/nvim-zephyr.lua` →
`~/.config/nvim/colors/zephyr.lua`, with `lua/plugins/colorscheme.lua` pointing LazyVim at
it (the old hand-written `slate-alpenglow` is still in `colors/`). Its chrome comes from
the Material roles and its syntax from the dank16 ANSI set, so a buffer and the terminal
beside it agree about what a string is. It re-arms its own `fs_event` on every reload:
libuv drops the watch when a file is *replaced* rather than edited, which is exactly what
rendering a template does.

`find_template()` resolves `Assets/templates` **before** `/usr/share/quickshell/dms/…`, so
any DMS template that is wrong for this machine can be replaced by name without editing a
system-owned directory. That is how the nvim swap is done.

**3. VS Code cannot see an extension directory it did not install.** This is the one that
looks fixed when it is not, so check the registry rather than the disk. `workbench.colorTheme`
was `"Slate Alpenglow"` — but setting it to `"Zephyr"` did nothing and VS Code silently wrote
it back on the next launch, because no extension contributed a theme by that name.

Since ~1.75, `~/.vscode/extensions/extensions.json` **is** the extension list. VS Code does
not scan the directory for folders; the installer rebuilds that file and nothing else does.
The old `dank-theme/` directory was in neither the registry nor the naming convention
(`publisher.name-version`), so it did not exist as far as the theme picker was concerned.
`ari.slate-alpenglow-1.0.0` beside it works because it was installed properly — its entry
reads `"source": "vsix"`, and that is the shape to reproduce.

`ensure_vscode_extension()` therefore builds a `.vsix` in a temp dir and runs
`code --install-extension --force`. A `.vsix` is just a zip — `extension/` holding what gets
installed, plus `extension.vsixmanifest` and `[Content_Types].xml` at the root — so this needs
no vsce and no npm. It is gated on `vscode_registered()` and so runs **once**: afterwards the
theme JSON and `package.json` inside the installed directory are rewritten in place, which VS
Code picks up on its own. Re-running the installer per wallpaper change would be a subprocess
and a "reload to apply" prompt for nothing.

Two things that follow from this and will waste time otherwise:

- **The identity is fixed** (`VSCODE_PUBLISHER`/`_NAME`/`_VERSION` at the top of the file).
  Bumping the version on a render would strand the previous install and leave the user's
  `workbench.colorTheme` naming a theme nobody contributes.
- **`.obsolete` in the extensions directory is a tombstone list.** An id in there is deleted
  on next launch, so a stale entry makes a correctly-installed extension vanish once and look
  like the install failed. `--force` clears it; check that file before re-diagnosing.

The extension's `package.json` is also rendered and rewritten every time (`sidecar_render`)
rather than written once, because `uiTheme` has to follow the mode — it is the base VS Code
falls back to for every token the colour theme does not name.

**VS Code caches the parsed theme and a re-render does not reach a running window.** Verified,
because it wastes a lot of time otherwise: re-rendering the theme JSON, re-selecting the theme
in `settings.json`, and re-selecting it via a different theme and back all leave the editor on
the colours it started with — measured `#2E2E31` on screen against `#2b2b38` in the file. Only
a window reload re-reads it. So when checking a change here, **read the generated file, don't
screenshot VS Code**, and expect the user to need `Developer: Reload Window` once. The other
four targets have no such cache: nvim re-applies through its own `fs_event`, GTK re-reads on
the `settings.ini` mtime touch, kitty and Qt pick up on next launch.

**4. `Style.darkTint` stopped at the shell.** That is the whole of "they especially don't
match when the tint is changed": the shell darkened and every application stayed exactly
where it was. `Config/Style.qml` now exposes `groundTint` and `groundLift`;
`Services/Theming.qml` passes them to `render`/`apply` as `--dark-tint` / `--dark-lift`.

- They go to `render`/`apply` and **never** to `palette`. `Services/Colors.qml` watches the
  file on disk and the shell applies its own tint on top of it — tinting what it reads
  would darken the shell twice. `apply` writes the untinted palette and renders the tinted
  one; keep those two apart.
- `groundLift` is the half that keeps it honest and is **not optional**. A tint of 0.62
  puts the shell's *ground* near black, but its surfaces are translucent, so what is on
  screen is well above that. An application window is opaque and would land on the ground
  itself — far darker than the shell it is meant to match. The lift is per style because
  how far a style's cards sit above their ground is a property of that style: 0.00
  Architectural (0.94 card, effectively opaque), 0.07 Vitreous (0.46 card), `0.10 * sepK +
  0.04` Atmospheric (its card step off `base`, plus what a 0.58 alpha lets back through).
- **The lift must not be a step toward white, and this is the mistake to not repeat.**
  `shade(c, +lift)` adds the *same* amount to all three channels, which flattens the ratio
  between them — and on a near-neutral surface that ratio is the only thing carrying the
  palette's hue. Measured: `background` is `35,35,46` (11 levels of blue); lifting it that
  way gave `46,46,49`, three levels, and VS Code came out flat grey next to a shell that
  had kept its cast. The right level with the wrong hue reads as a different theme, which
  is exactly what got reported. `_relight()` is the fix: compute the target *brightness*
  with the step maths below, then scale the original colour's channels to hit it. Hue and
  saturation survive untouched; at tint 0 it is still the identity. Now `43,43,56`.
- **Tint the ladder as steps, not role by role.** `shade(c, -tint)` multiplies every
  channel by `(1 - tint)`, which preserves the ladder's *ratios* and destroys its absolute
  spread: at tint 0.9 a 16-level gap between `background` and `surface_container_high`
  becomes 2, and every application goes flat — the same failure, from the same cause, that
  "Atmospheric surface separation" above records for the shell. So `apply_dark_tint()`
  measures each role as the `shade` step that reaches it from `surface_container`, darkens
  the base, and re-applies the steps. A perceptual step survives the tint; an absolute
  delta does not. At tint 0 it is the identity, which is the property to preserve if this
  is ever rewritten.
- The hue-carrying `*_container` roles take the tint straight, per channel — rebuilding
  them off the neutral base would flatten the accent out of them.
- Measured, dark, default tweaks, tint 0.62: `window_bg_color` / `editor.background` /
  kitty `background` / nvim `Normal` all land on `#2e2e31`; at 0.85 all four move together
  to `#272728`. That is the check to repeat — one grep across the four files, not a
  screenshot.

**`--dark-lift` is superseded, and the two rows above it are the reason.** The lift was a
per-style constant standing in for "how far a translucent surface sits above its ground",
and both halves of it were measurably wrong; "the vscode theme is off, I want it to look
more like the settings" was those two faults, not a taste disagreement.

- `_relight` *preserves* a colour's channel ratio, so brightening it **amplifies** chroma.
  `Config/Style.qml`'s `shade` does the opposite: a step toward white compresses chroma in
  proportion to the step. So the shell's own surfaces come out neutral where the same
  palette relit for an application comes out saturated. Measured, dark, tint 0.62: VS
  Code's editor was `43,43,56` (B−R = 13, a navy slab); the shell's card composites to
  `39,39,45` (B−R = 6, steel). Same brightness, different colour — and the colour is what
  got reported. Both `_relight` notes above stay true; the error was using it on the
  neutral ramp, where nothing is carrying hue that a `shade` step would not carry too.
- One flat lift moves the whole ladder without spreading it. VS Code's chrome spanned five
  levels of brightness where the settings window spans twenty.

So the shell now hands over what it actually paints instead of a constant.
`Config/Style.qml` exposes `groundFills` (the four fills `Widgets/Surface.qml` composites
— panel, card, well, control — as `#aarrggbb`, via `Style.hex()`) and `groundFrost` (the
style's `frostDim`, or **negative** for a style that draws no frost, which is
Architectural). `Services/Theming.qml` passes them as `--ground-fills` / `--ground-frost`,
plus `--image` **on `render` as well as `apply`** — the frost the applications are being
matched to is made of that image, so a plain re-render has to be able to read it.

`bin/zephyr-theme`'s `ground_rungs()` then rebuilds the stack the eye is looking at:
`panel = panelFill over frost`, `card = cardFill over panel`, and well and control each
`over card` — they sit *in* a card, not on each other. `frost_ground()` is the wallpaper's
mean pixel put through `Widgets/Frost.qml`'s own transform (desaturate 0.3, multiply by
`1 − frostDim`); a blur does not move a mean, so a mean stands in for it honestly.
`apply_ground_ladder()` lays each palette ground role onto that ramp at its own normalised
position, so the darkest rung stays the darkest rung and every ground an application
receives is a colour the shell paints. `apply_dark_tint()` is still there and still
correct — it is what a bare CLI run gets, where there is no shell to ask.

- **A global wallpaper mean is the only stationary answer, and it is also the limit of
  this.** A panel frosts whatever it happens to be over; an application window does not
  move. Drag the settings window onto the sky and it will read lighter than any opaque
  app. Measured on this wallpaper: the frost under the centred settings window solves to
  `105,122,154` against a global mean of `79,82,90`. If someone reports the shell looking
  lighter than their editor, that is this, and it is not a bug to fix in the ladder.
- Measured, dark, Atmospheric, tint 0.62 / sep 0.95: the rungs are panel `#212229`, card
  `#26272d`, well `#303036`, control `#36363c`. `window_bg_color` / `editor.background`
  land on `#25262c`, kitty `background` / nvim `Normal` on `#212229` (a terminal is all
  frame and no content field, so it is a panel; VS Code has both). Same one-grep check as
  above.

**VS Code has its own template now**: `Assets/templates/vscode-color-theme-dark.json`,
which shadows the DMS one by name (`find_template` resolves `Assets/templates` first).
The DMS mapping put every VS Code surface on two adjacent rungs, which is the other half
of why the window read flat. It uses the shell's role vocabulary, and the mapping is the
part to keep: `background` = Panel (title bar, activity bar, side bar, bottom panel,
status bar), `surface` = Card (editor, terminal, active tab), `surface_container` = the
tab strip and section headers, `surface_container_high` = Well (inputs, menus, widgets,
hovered rows), `surface_container_highest` = Control (focused rows, badges, keybinding
chips). **A Panel is darker than the Card on it** — that is the shell's ordering, not VS
Code's usual editor-is-darkest convention, and it is deliberate: VS Code has the same
layout as `SettingsWindow.qml`, a dark rail beside a lighter content field, so it gets the
same ladder. There is no light counterpart; `light_template` still resolves to the DMS one
and the ground ladder is dark-mode only.

## An application's content field is a Well, not a Card

"Although they may be the right shade in theory, the colour scheme isn't sampling how it
would look combined with the background… so it looks grayed out." The reading that
suggests — that the app palette never gets composited with the wallpaper — is not what was
wrong; measure it before changing it, because the composite is right and the *mapping*
was not.

**What is right, and do not go looking for a bug in it.** `frost_ground` + `ground_rungs`
reproduce the live shell to within a few levels. Checked at five points on one screenshot
by blurring the displayed wallpaper (`magick wp -resize <output>^ -gravity center -extent
<output> -blur 0x24`), sampling it under each surface and compositing by hand: the Hub's
panel gutter predicted 35 and measured 35, its card 42/41, a stat Well 50/50. Nor is the
global wallpaper mean the culprit for the *level* — per-tile card rungs over the whole
image run 35–45 with a mean of 40.7, which is where a single mean puts it. Chroma is the
one thing a global mean genuinely loses (its own chroma is 3.8 where a typical local
sample's is 8.9, i.e. it *is* greyer) but the wallpaper is only 24% of a panel and 10% of
a card, so restoring it moves an application's ground by one or two levels. It is not the
complaint and it is not worth the code.

**What was wrong is which rung the largest surface in a window landed on.** Take the
median level of every pixel in a window — that is the colour the window reads as:

| | median | p25 | p75 |
| --- | --- | --- | --- |
| the shell's own Settings window | 49 | 46 | 52 |
| Thunar | 40 | 40 | 40 |

Same size, same place on screen. `SettingsWindow.qml:247` puts the page in a **`Well`**;
Thunar's file view was on `surface`, which the ladder placed at 39 — a whisker off the
Card rung. So every application window came out nine levels below the shell's *and* flat
besides: Thunar's p25 and p75 are the same number where the shell's window spans 36 to 58.

The cause was `apply_ground_ladder` **interpolating**: it sorted the palette's ground
roles by brightness, normalised, and read the rung ramp by position. `surface` sits a
quarter of the way up *this* palette's spread, so it landed just under the Card — by
arithmetic accident, not because anything decided a content field was a Card. The
templates documented `surface` = Card and the ladder honoured that; the mapping itself
was the error.

- `GROUND_RUNGS` is the fix: an explicit role → rung table, nothing interpolated. An
  application's content field is a **Well** — it is what the window is *for* (an editor
  canvas, a file list, a dialog body), which is DESIGN.md §1.1's Well, and it is what the
  shell puts its own page content in.
- `ground_rungs` returns five now, not four, and the fifth is a real stack: `control_well`
  is a control one layer in (`controlFill over well` — a chip in a Hub stat tile, the
  Segmented row in the settings well). Buttons need to clear the entries beside them by
  more than the 3 levels that `control over card` leaves, and DESIGN.md §6 says so.
- The rungs, dark / Atmospheric / tint 0.62 / sep 0.95, this wallpaper: panel `#212229`
  (36) → card `#26272d` (41) → well `#303136` (50) → control `#35363b` (55) →
  control_well `#393a3f` (59). Measured on a live Thunar afterwards: sidebar and status
  bar `#212229`, file view `#303136`, column header `#35363b`, buttons `#393a3f`, and the
  window's median went 40 → 50 against a Settings window measuring 46–50 depending on
  what wallpaper it is over.
- **The table is monotonic in the role names and has to stay that way.** The templates
  this repo does not own (qtct, kcolorscheme, zed, firefox) assume Material's ladder rises
  with the name, and an inverted pair there is a window whose buttons are darker than the
  field beside them. `background` below `surface_dim` is the one deliberate exception and
  it predates this: `background` is what every template uses for the window's *frame*.
- `surface_dim` is the card rung, which is what gives the first-party templates a step
  between the frame and the content field (a tab strip, an inactive tab, a column header,
  a disabled fill). `derive_missing_roles` now fills it and `surface_bright`, because a
  role a template names and the palette omits renders as the literal placeholder.
- `ground_window()` (was `ground_card()`) returns the **well**, and it is what the accent
  containers are relit against. A selection background is read against the field it is
  drawn in, so it follows the largest surface in the window rather than its ground.
- The three first-party templates moved with it. `surface` is now their Well: in
  `gtk-apps.css` the **entries** joined the file view on it, split out of the popover rule
  they used to share, so a toolbar's buttons (`surface_container_highest`) clear the entry
  between them by 9 levels instead of 3. Disabled fills went to `surface_dim` — with
  `surface_container` now *above* the content field, a raised disabled control reads as an
  enabled one. In the VS Code template the tab strip, inactive tabs, sticky-scroll headers
  and a peeked editor went to `surface_dim`; what is drawn *on* the editor (line highlight,
  folded ranges, indent guides) stayed on `surface_container`.
- kitty and nvim were deliberately left on `background`, so a terminal is still the panel
  rung and nvim's buffer still agrees with the terminal around it.
- Re-checking this is one grep, not a screenshot — and **VS Code needs
  `Developer: Reload Window`** once, for the caching reason recorded above:

```bash
grep -E "window_bg_color|view_bg_color" ~/.config/gtk-3.0/gtk.css
grep -E '"editor.background"|"sideBar.background"' \
  ~/.vscode/extensions/zephyr.zephyr-theme-1.0.0/themes/zephyr-color-theme.json
```

### …and it has to keep its saturation on the way up

Putting the content field on the right rung fixed its *level* and left it grey: "I'm
looking specifically at vscode rn, and it's like really gray." Measured, dark,
Atmospheric, tint 0.62, on the two windows above — Lab chroma over lightness, which is
what the eye is reading:

| | the shell | VS Code | verdict |
| --- | --- | --- | --- |
| panel / chrome | 0.39–0.75 | 0.375 | matches |
| card / tab strip | 0.18–0.29 | 0.269 | matches |
| **well / editor** | **0.22–0.30** | **0.167** | 45% short — and it is 77% of the window |

**Only the well was wrong, and it is the rung the eye spends its time on.** `shade` steps
toward white by adding the same amount to all three channels, which flattens the ratio
that carries the palette's hue — so each fill is less saturated than the one below it
(C/L: panelFill 0.63 → cardFill 0.21 → wellFill 0.14 → controlFill 0.11). The shell gets
away with it because its surfaces are translucent and the frosted wallpaper under them
keeps putting colour back, and because a Well there is a small inset rather than a whole
window. An opaque window inherits the bleach at full strength across its largest surface.

- **The frost is not the lever, and this is worth not re-deriving.** The wallpaper is 10%
  of a card and 3.4% of a well, so even tripling the frost's chroma only moves the well
  from 0.169 to 0.186 (checked at 1.0/1.5/2.0/2.5/3.0×). The global wallpaper mean *is*
  greyer than any local region — its own chroma is 3.8 where a typical local sample's is
  8.9 — but it cannot reach the rung that needs it. The bleach is in the fill.
- `resaturate_rungs()` holds the **panel rung's** saturation all the way up. The panel is
  the right anchor for two reasons: it is the one rung the shell and an application
  already agree on exactly, and holding it is precisely the inverse of `shade`'s defect.
  It lands where the shell measures — the well comes out at 0.19 on `_spread`'s measure
  against the shell's own wells at 0.13–0.24 (mean 0.17).
- `_spread(rgb)` is `(max − min) / mean`, standing in for Lab chroma/L. Checked against
  the real thing first: over the ladder's range the two agree to within 2% (panel 0.306
  Lab / 0.194 spread, well 0.169 / 0.108 — both ratios 1.8). That keeps a colour-space
  conversion out of a file that needs one nowhere else.
- **The failure this must not reproduce is two sections up.** `_relight` preserved a
  colour's channel *ratio*, so it amplified chroma in proportion to level and VS Code came
  out a navy slab — B−R 13 on a level-43 ground, 0.30 on `_spread`'s measure. Anchoring on
  the panel gives 0.19, the shell's own figure, and by construction never exceeds it. Do
  not anchor on `base` or on the palette: `base` is 0.63 and would put the well at 0.63.
- Only the rungs are re-saturated, so `background` — and therefore kitty and nvim — does
  not move. Contrast was re-checked after: `on_surface` on the new content field is
  7.5:1, `outline` (disabled text) 3.4:1.
- Rungs after both fixes: panel `#212229` → card `#25272e` → well `#2e3039` → control
  `#33353f` → control_well `#363843`, each at C/L ≈ 0.31.
- **To preview a rung change without waiting for VS Code to reload**, substitute the flat
  triples in a screenshot — the grounds are exact and unique, so this is faithful:

```bash
magick shot.png -fuzz 0 -fill '#2e3039' -opaque '#303136' preview.png
```

## The sixteen syntax colours

`palette-gen` hangs Everforest's soft red/green/yellow/purple off the wallpaper — and
then puts the wallpaper's **primary** hue in the ANSI *blue* slot and its secondary in
*cyan*. On this machine that made ANSI blue `#bb907f`, an orange. Two consequences:

- A terminal renders ANSI blue as orange. `ls` paints directories tan.
- In an editor, blue carries types, numbers *and* properties — so those three plus the
  UI accent were all the same tan. "I don't think I like some of these combos."

Three more faults in the same set: `color8` (comments) was built at `hn − 92`, 92° off
the palette's neutral — a green-grey `#78847d` on a blue-grey buffer, a hue that appears
nowhere else in the theme, at 3.4:1. `color15` (variables) was *brighter* than plain
text, so a bare identifier shouted while the punctuation around it receded. And the set
was even in neither lightness nor chroma, so which token shouted was decided by which hue
it happened to have rather than by what it meant.

`rebuild_dank16()` in `bin/zephyr-theme` replaces it, the same way `derive_missing_roles`
repairs the Material roles: palette-gen stays the upstream, this file owns what is wrong
with its output.

- **One lightness, one chroma, six hues.** A syntax colour's job is to say what a token
  *is*, so weight is constant and hue is the only thing that varies.
- **In OKLCh, not CIE LCh, and that is not pedantry.** At equal CIE chroma the cyan came
  out visibly hotter than everything beside it — rendered and compared, because CIE Lab's
  hue non-uniformity around cyan/blue is exactly what OKLab was built to fix. At equal
  OKLCh chroma the six read as one family.
- **Hues are fixed and do not follow the wallpaper** (`SYNTAX_HUES`: 25 / 90 / 145 / 195 /
  260 / 330). The chrome carries the image; a syntax colour carries meaning, and meaning
  must not drift wallpaper to wallpaper — nor may ANSI blue stop being blue. What the
  palette *does* set is the family's chroma: `primary`'s × 0.85, clamped to
  `[0.060, 0.105]`, so syntax never out-shouts the one colour the UI spends deliberately.
- Lightness is solved per hue for `SYNTAX_CONTRAST` (6.0:1) against the ground and then
  **averaged**, so the family is even *and* sits where it was asked to. The bright half is
  the same hue at L+0.07 and 0.85× the chroma — a highlight of the colour below it, not a
  seventh hue. Measured: base 5.8–6.25:1, bright 7.4–7.9:1.
- The neutrals do follow the palette, because they are text: `color7` = `on_surface`,
  `color8` = `on_surface` mixed toward the ground to `COMMENT_CONTRAST` (4.2:1),
  `color15` = a hair lighter than plain text and no more. `color0` is deliberately
  **absent** here — ANSI black is a terminal's own frame and `apply_ground_ladder` puts it
  on the panel rung.
- It is called from **both** `palette_for_targets` (solved against the editor's own rung,
  after the ground ladder) **and** `build()` (solved against the palette's own `surface`,
  because the file on disk is deliberately untinted). Both are needed:
  `Services/Colors.qml`'s `ansi()` reads the on-disk set — `Theme.good` / `warn` / `warm`
  are ANSI 2, 3 and 11 — so repairing only the template path would give the shell one
  green and every application another.

**Which meaning gets which hue** is the conventional table, and it is duplicated in the
VS Code template's `tokenColors` + `semanticTokenColors` and in `nvim-zephyr.lua`. The two
must agree, or the same file looks different in two editors:

| | |
| --- | --- |
| magenta `color5` | keywords, storage — the words that are the language itself |
| green `color2` | strings |
| yellow `color3` | numbers, booleans, the other literals |
| blue `color4` | things you call |
| cyan `color6` | things you name a shape with: types, classes, interfaces, tags |
| cyan+ `color14` | members reached through a value — a lighter note of the type hue |
| plain `color7` | variables **and** parameters. A bare identifier is not a highlight |
| grey `color8` | comments, and anything dimmed |
| red `color1` | only what is wrong |

`nvim-zephyr.lua` needed the same repointing: its keywords were on `primary`, i.e. the UI
accent, which "Colour in the bar" forbids spending on something that ordinary; its
constants were magenta and its types yellow. Its `fg_dim` is now `color8` rather than
`outline`, which fixes the comment *and* every inlay hint and delimiter that shared it.

**Iterating on this is a pango render, not a VS Code reload.** `magick pango:` draws a
real snippet with per-token colours in a second, where VS Code caches its theme and needs
`Developer: Reload Window` every time. One trap: ImageMagick decodes XML entities *before*
handing the markup to pango, so `&lt;` arrives as a literal `<` and pango then parses
`<b>` as a tag — double-escape (`&amp;lt;`) or every generic in the sample kills the render.

**A Quickshell singleton nobody reads is never built**, and `Theming` was one. It is
referenced only from `Modules/Settings/ThemePage.qml` and from inside a function in
`Services/Wallpaper.qml`, so on a session where neither happened the object did not exist
— and neither did its two standing watches. `onDarkChanged: rerender()` had been dead the
same way for as long as it has existed. `shell.qml` now calls `Theming.arm()` (an empty
function, exactly like `GreeterSync.arm()` beside it). If you add a singleton whose whole
job is to react to a change rather than to answer a question, arm it there too.

`Services/Theming.qml`'s `rerender()` also no longer drops a request that arrives while one
is running: the thing asking is usually a slider, and the last position is the one that has
to reach disk. Retried from `onExited` via `renderWanted`, the same shape `requestPreview`
already used.

## GTK dialogs: two vocabularies, and Adwaita's gradients

`Assets/templates/gtk-apps.css` is appended to `gtk-colors.css` by `bin/zephyr-theme`
and renders to **both** `~/.config/gtk-3.0/gtk.css` and `~/.config/gtk-4.0/gtk.css`. Two
things about it are non-obvious and were the whole of "GTK dialogs aren't themed":

**Both files now carry the shell's role ladder**, and `gtk-colors.css` is **first-party**
too — `Assets/templates/gtk-colors.css` shadows the DMS one by name, the same way the VS
Code template does. (`gtk-light-colors.css` is still DMS's; the ground ladder is dark-mode
only.) The DMS mapping had window, view, headerbar and dialog on the *same* role with the
sidebar one rung above, so once the ground ladder started handing over real elevation,
GTK was the last thing still landing inside a four-level band — a Thunar window was one
colour from the shortcuts pane to the far edge of the file list. The mapping, identical in
both files and matching the VS Code template:

| role | shell | GTK |
| --- | --- | --- |
| `background` | Panel | window ground, headerbar/toolbar, places sidebar, status bar, a dialog's action strip |
| `surface` | Card | file views, lists, treeviews, dialog bodies, cards |
| `surface_container` | — | column headers, disabled controls, secondary sidebars |
| `surface_container_high` | Well | entries, popovers, menus, hovered rows, **every hairline** |
| `surface_container_highest` | Control | buttons, checks/radios, popover borders |

Two things that follow and are easy to undo by accident: **a Panel is darker than the Card
on it**, and **a button must not share a fill with the entry beside it** (DESIGN.md §6 —
the control/well pair separates on fill). Measured on a live Thunar: sidebar and status bar
`#212229`, file view `#25262c`, path entry `#2e2f35`, buttons `#35363b`.

**Specificity is what actually decides the sidebar**, and it cost a round trip. Thunar's
shortcuts pane is a `GtkTreeView`, so `treeview.view` in the content block (0,1,1) outranks
`.shortcuts-pane` (0,1,0) and the pane took the file view's rung no matter what the sidebar
rule said. The fix is a descendant selector (`.sidebar treeview.view`, `.shortcuts-pane
.view`, …) setting `background-color: transparent` so the pane's own Panel shows through —
and the same one rung up for `list row`, which is an element selector and therefore matches
places rows too. Transparent rather than a second copy of the colour, so the hover and
selection rules still win.

- **The base template defines only the libadwaita colour names** (`window_bg_color`,
  `view_bg_color`, `headerbar_bg_color`, …). GTK4/libadwaita apps read those, and so does
  the `adw-gtk3` theme — which is **not installed on this machine**, despite gsettings
  naming `adw-gtk3-dark` and `~/.config/gtk-3.0/settings.ini` naming `Arc-Dark`.
  `/usr/share/themes` holds only `Default` and `Emacs`, so GTK3 falls back to stock
  Adwaita, which reads *none* of those names — it has its own set (`theme_bg_color`,
  `theme_base_color`, `borders`, `insensitive_*`). `gtk-apps.css` now defines that second
  set too. Keep both: one theme reads each, and dropping either silently un-themes half
  the GTK3 apps on the system. A user stylesheet outranks the theme's provider, so
  redefining them also fixes every `shade()`-derived state Adwaita computes — backdrop
  and insensitive included — which no list of selectors would reach.
- **Stock Adwaita paints headerbars, buttons, entries and progress bars with a
  `background-image` linear-gradient**, which composites *over* `background-color`.
  Setting only the colour changes nothing visible. Every rule in `gtk-apps.css` that sets
  a background colour therefore also sets `background-image: none`. That was the cream
  titlebar and the washed-out dialog buttons. It is safe on `check`/`radio`: Adwaita draws
  the tick through `-gtk-icon-source`, not the background.

Four more traps in that file, each of which produced a visible complaint:

- **`outline` is a hue-tinted role and is the wrong colour for a hairline.** On the
  current palette it is `#78847d`, a green-grey, against blue-grey `#2d2e3b` surfaces —
  a border drawn in it reads as a coloured line rather than an edge, and a treeview
  header row (one box per column) makes that obvious. Borders, separators and the
  scrollbar slider come off the elevation ladder (`surface_container_high`, or a dimmed
  `on_surface`) instead. Same principle as "Colour in the bar" above: an edge has to
  earn its hue.
- **Never write a bare `headerbar label`.** A label inside a headerbar *button* is also
  a headerbar label, and a direct match on the label node beats the colour it would
  otherwise inherit from the button — that rule is what put a white label on the accent
  Select button. Match the title by class (`.title` / `.subtitle`), and name
  `button.suggested-action label` explicitly, because Adwaita hard-codes `color: white`
  on it.
- **The places sidebar needs its leaf nodes named.** `.sidebar` paints the list
  background, but neither the `label` nor the `image` in a row inherits its `color` —
  both fall back to GTK's default **pure `#000000`** on a `#2d2e3b` ground, about 1.9:1.
  Name `placessidebar label` *and* `placessidebar image` (symbolic icons have the same
  problem for a second reason: they recolour to the `color` of the image node itself,
  never an ancestor's, so they also want `-gtk-icon-style: symbolic`).
  **Measure this, do not eyeball it** — at a 300% upscale the antialiased edges of black
  glyphs read as mid-grey and the labels merely look dim, which sent one pass chasing the
  icons alone. Crop the glyph box and read the histogram:
  `magick shot.png -crop WxH+X+Y txt: | grep -oE '#[0-9A-F]{6}' | sort | uniq -c | sort -rn`
  — the fallback is unambiguous as `#000000`. Sweeping the whole dialog for near-black
  pixels finds any other unstyled label in one shot (wallpaper thumbnails are the only
  legitimate source of black in that chooser).
- **`dialog button { border-radius }` reaches treeview column headers**, which Adwaita
  draws as plain buttons — a column header row becomes a strip of pills. `treeview
  header button` has to set `border-radius: 0` back.

`palette-gen` emits `on_surface_variant` **equal to** `on_surface`, so it dims nothing.
Use `outline` for disabled text.

Re-render after editing the template — the shell only re-renders on a theme change:

```bash
./bin/zephyr-theme render --palette ~/.cache/quickshell/by-shell/<id>/palette.json \
  --mode dark --targets gtk --radius 12
```

`--radius` must match `Settings.cornerRadius` (default 12); `Services/Theming.qml:141` is
the caller to copy. Rendering touches `settings.ini`'s mtime, which is what makes an
already-open Thunar or file chooser re-read the stylesheet.

To see a GTK3 chooser without going through an app, a six-line PyGObject
`Gtk.FileChooserDialog` is enough — `zenity` and `gtk3-widget-factory` are not installed.

## GTK windows are translucent, and the ladder is ink over one ground

"Thunar isn't looking very good… the padding on the buttons, the design style doesn't
fit Zephyr's. Also add transparency effects." Colour was already right (see the two
sections above); what was left was *construction* and *shape*.

**The fills are ink overlays now, not opaque rungs, and that is what makes transparency
and the elevation ladder coexist.** `Assets/templates/gtk-apps.css` paints the window
ground at `alpha(background, {{app_alpha}})` (0.82 by default) and everything on it —
sidebar, toolbar, status strip, dialog body — is `transparent` or a low-alpha
`on_surface` overlay (`@zephyr_ink_well` 0.060 → `_header` 0.055 → `_hover` 0.080 →
`_field` 0.095 → `_rim` 0.130 → `_control` 0.150 → hover 0.230 → press 0.300). This is
the same construction as `Widgets/Surface.qml`: alpha'd fills over one frosted ground.

- **Do not "simplify" this back to alpha'd rungs.** `ground_rungs()` solves each rung as
  the colour a shell surface *composites to* over the frosted wallpaper, and the whole
  ladder spans ~20 levels. Letting 18% of a wallpaper back in lifts the darkest rung by
  ~8 levels and cannot lift the lightest at all, so a translucent Panel and an opaque
  Well end up ~3 levels apart and the window reads flat — the exact failure the
  "Atmospheric surface separation" section records for the shell. An overlay has no
  ceiling: it lifts whatever it is over, so the steps survive the transparency.
- The opaque rungs are still used, and still correct, for everything that must be
  readable over *arbitrary* content: popovers, menus, tooltips, and a disabled fill.
- `{{app_alpha}}` / `{{app_alpha_field}}` come from `bin/zephyr-theme` (`APP_ALPHA`,
  `FIELD_STEP`, `--app-alpha`; `1.0` disables transparency). `app_alpha_field` is an
  *overlay* alpha over the already-translucent ground, so the two compound — which is
  why it is a constant and not a function of the ground.
- **The ink is `on_surface`, so in light mode it points the wrong way** (a raised control
  comes out recessed). The ground ladder is dark-mode only for the same reason.
- **Wayland gives every GTK3 surface an ARGB visual**, so no restart or RGBA opt-in is
  needed — a CSS reload is enough. If a window comes out *darker* instead of showing
  wallpaper, that is the alpha compositing over black, i.e. the one case where the visual
  is not ARGB.
- Hairlines went from the opaque `surface_container_high` to `@zephyr_ink_rim`: an opaque
  rung used as a line is a bright stripe once the ground under it is translucent.

**Shape is the other half.** Two new render tokens, `{{radius_control}}` and
`{{radius_row}}`, reproduce `Config/Theme.qml`'s ladder (`radiusPanel - 5` / `- 8`,
floored) because CSS cannot do the arithmetic and because a button sharing the *window's*
radius reads as a panel. Chrome controls — toolbar and headerbar buttons, and entries —
are **pills** (`border-radius: 9999px`), which is the shell's own idiom for anything small
and pressable (`Chip`, `Field`, `IconButton` are all `pill: true`) and which turns a square
icon button into the circular chip the bar is full of. Dialog and sidebar buttons take
`{{radius_control}}`; menu items take `{{radius_row}}` with a margin, so a highlight does
not run edge to edge inside a rounded menu.

- **GTK3 exposes no CSS control over a box's `spacing`**, so the gaps between toolbar
  buttons are `margin` on the buttons themselves. `.linked` strips take that back:
  `.linked > button` (0,1,1) outranks `headerbar button` (0,0,2), zeroes the side margins
  and squares the middles, so a path bar stays one object. That was already true of
  `.path-bar`; the generic `.linked` rule is what covers Thunar's toolbar groups.
- `button:hover` is a **step up, not the accent** — §2.6 does not spend solid accent on a
  pointer resting on a toolbar button. `menuitem:hover` keeps the accent, because a
  highlighted menu item is a selection.
- Row height comes from `-GtkTreeView-vertical-separator: 3`, a GtkTreeView *style
  property*, not from `padding` — padding on `treeview.view` would move the columns.
- Adwaita's dashed focus rectangle is cleared globally (`* { outline: none }`); focus is an
  accent rim, as `focusRim` is in the shell.

### Three things the first pass got wrong

- **`transparent` on a CSD titlebar leaves a hole.** GTK3 does *not* paint
  `window.background` under the titlebar area, so a `headerbar` with no fill of its own
  shows the desktop behind the window — measured on a `GtkFileChooserDialog` whose header
  was fully see-through while its body sat at 0.90. A **toolbar** is inside the window and
  correctly carries no fill; a **titlebar** takes `alpha(background, {{app_alpha}})`
  itself, in `:hover` / `:focus` / `:backdrop` as well, because Adwaita paints
  `headerbar:backdrop` from a separate rule and a pseudo-class selector from anywhere else
  must not be able to out-specify ours.
- **Adwaita's `paned > separator.wide` is a 5px node with a fill**, and Thunar's side pane
  uses it — so a rule that paints the separator draws a five-pixel band down the window
  where a hairline belongs ("this border seems to be too thick"). Both variants are
  `min-width: 1px` and unpainted now: the sidebar is the ground, the file view is a rung
  above it, and the boundary is carried by the fill step like every other edge in the
  shell. `-GtkPaned-handle-size` does the same job and is deliberately unused — GTK 3.24
  prints a deprecation warning for it into every application's stderr.
- **A bare `menuitem:hover` is the one accent fill in that file that can land on chrome**,
  so it is qualified by the menu around it (`menu menuitem:hover`, `popover menuitem`,
  `menubar > menuitem`). The scrollbar slider gave up the accent for a brighter ink at the
  same time: a hovered slider is not one of §2.6's four.

**A dialog is opaque, and its background box is not the window.** Two more corrections,
both specific to the pop-out file picker:

- Transparency belongs to a window you live in, not to one that appears over whatever you
  were reading — 18% of someone's editor coming through a file list is noise in the one
  place that has to be read fast. `dialog` / `messagedialog` (and the `window.dialog`
  spellings) take the ground **opaque**. The ink overlays inside are relative, so the
  ladder is unchanged. Note the selector: `.background` (0,1,0) beats a bare `dialog`
  (0,0,1) whichever comes last in the file and every GTK toplevel carries that class, so
  the opaque rule has to spell `dialog.background` — matching specificity, not order.
- **A radius on the toplevel rounds the body, not the window.** GTK3 gives the toplevel's
  background box the content area *below* the titlebar (the same fact that makes a
  titlebar paint itself), so `dialog { border-radius: 12px }` put two notches a titlebar's
  height down from the real corner with the desktop showing through them. `decoration`
  keeps the full radius — it draws the window's actual shape — and the toplevel keeps only
  its bottom two corners.

**Which rule painted that? Ask GTK, don't screenshot.** A `Gtk.CssProvider` at
`PRIORITY_USER` plus a real widget tree answers "what colour does this node resolve to,
in this state" exactly, in about a second, for any node in any stock GTK dialog:

```python
import gi; gi.require_version('Gtk', '3.0')
from gi.repository import Gtk, Gdk, Gio
Gtk.Settings.get_default().set_property("gtk-theme-name", "Adwaita")   # what the portal gets
Gtk.Settings.get_default().set_property("gtk-application-prefer-dark-theme", True)
prov = Gtk.CssProvider(); prov.load_from_file(Gio.File.new_for_path('/home/akaswan/.config/gtk-3.0/gtk.css'))
Gtk.StyleContext.add_provider_for_screen(Gdk.Screen.get_default(), prov, Gtk.STYLE_PROVIDER_PRIORITY_USER)
d = Gtk.FileChooserDialog(title="Open File", action=Gtk.FileChooserAction.OPEN, use_header_bar=True)
d.add_buttons("Cancel", Gtk.ResponseType.CANCEL, "Open", Gtk.ResponseType.OK); d.realize()
def walk(w):
    ctx = w.get_style_context()
    print(ctx.get_path().to_string(), ctx.get_background_color(Gtk.StateFlags.PRELIGHT).to_string())
    if isinstance(w, Gtk.Container): [walk(c) for c in w.get_children()]
walk(d)
```

`realize()` without `show()` is enough, so nothing appears on the user's screen. Two
limits: `get_background_color` is blind to `background-image` (Adwaita paints headerbars,
buttons and entries with a gradient there — hence `background-image: none` everywhere in
the template), and it cannot tell you which *rule* won, only the value. For the rule,
extract the compiled Adwaita CSS and read it: it is a minified string inside
`/usr/lib/libgtk-3.so.0.*`, findable with a printable-run scan, and worth knowing that it
uses **literals** (`#cdc7c2`, `#3584e4`) and references `@`-names essentially never — so an
unexpected accent-coloured node is coming from *this* repo's CSS, never from the theme.

**Verify this without a screenshot.** GTK reports CSS parse errors to a signal, so the
whole rendered file can be checked in a second — and a single bad declaration silently
drops one rule, which is invisible until someone opens the right dialog:

```python
import gi; gi.require_version('Gtk', '3.0')
from gi.repository import Gtk, Gio
p = Gtk.CssProvider()
p.connect('parsing-error', lambda prov, sec, err: print(sec.get_start_line() + 1, err.message))
p.load_from_file(Gio.File.new_for_path('/home/akaswan/.config/gtk-3.0/gtk.css'))
```

To re-render with the *real* ground arguments (which a bare `render` does not have — see
`Services/Theming.qml`'s `groundArgs`), ask the shell rather than reconstructing them:
`qs ipc -c zephyr call shell wallpaper "$(current wallpaper path)"` regenerates from the
same image, which is deterministic, and re-renders every target. Restart the three portal
units afterwards if a file dialog is what is being judged.

## The file-picker dialog is not the file manager

`~/.config/xdg-desktop-portal/niri-portals.conf` sets
`org.freedesktop.impl.portal.FileChooser=gtk`, so file dialogs come from
xdg-desktop-portal-**gtk** rather than -**gnome** (whose GTK4 chooser is the one that
looks like Nautilus). That file **replaces** `/usr/share/xdg-desktop-portal/niri-portals.conf`
wholesale — xdg-desktop-portal takes the first match and does not merge — so all of the
packaged lines are reproduced in it. Restart with
`systemctl --user restart xdg-desktop-portal.service`.

**Restarting the frontend does not restart the backends**, and that will cost an hour on
its own. `xdg-desktop-portal-gtk.service` and `-gnome.service` are separate units with
their own lifetimes — they get D-Bus-activated once and then live for days. The dialog is
drawn by the *backend*, which loads `~/.config/gtk-3.0/gtk.css` when it starts, so a
theme re-render does not reach an already-running one and the chooser keeps coming up in
whatever palette was current when it launched (stock light Adwaita, if it started before
the shell ever rendered). Restart all three after touching either the portal config or
the GTK templates:

```bash
systemctl --user restart xdg-desktop-portal-gtk.service \
    xdg-desktop-portal-gnome.service xdg-desktop-portal.service
```

To test the real chooser rather than a local GTK dialog — they are different processes
and only one of them is the thing being complained about:

```bash
gdbus call --session --dest org.freedesktop.portal.Desktop \
  --object-path /org/freedesktop/portal/desktop \
  --method org.freedesktop.portal.FileChooser.OpenFile "" "Open File" "{}"
```

That leaves the dialog on screen after `gdbus` exits; close it with
`niri msg action close-window --id <id>` (find it in `niri msg -j windows`, app_id
`xdg-desktop-portal-gtk`).

**The chooser's height is a niri window rule, not a GTK setting.** "The select-folder
dialog is as tall as the screen" was `config.kdl`'s `open-floating` rule matching
`^xdg-desktop-portal$` — anchored at the end, so it matched nothing, because the window
is drawn by the *backend* and carries app_id `xdg-desktop-portal-gtk`. The dialog tiled,
and a tiled window is stretched to the full column height. The match is now
`^xdg-desktop-portal` (no trailing `$`), which also covers `-gnome`. Only once it floats
does `org.gtk.Settings.FileChooser window-size` mean anything — GTK **re-saves that key
every time the dialog closes**, so a single tiled appearance writes the full-height size
straight back and it looks like the gsettings change did not take. Fix the rule first,
then set the size (`880 560` here → ~607px of window). Same key for VS Code's Ctrl+O:
Electron routes it through the portal.

Unrelated to `inode/directory` in `~/.config/mimeapps.list`, which is `thunar.desktop` and
is correct. Thunar ships no portal backend and can never serve a file dialog. Nautilus is
installed only because `xdg-desktop-portal-gnome` depends on it; removing it takes that
backend with it.

## The greeter is this shell, loaded from a second root

The login screen was `dms-greeter` — the last DankMaterialShell process on the machine,
and the one surface that ignored Zephyr's palette, style and radius completely. It is now
`greeter.qml`, a **second entry point in this repo** beside `shell.qml`, drawing
`Modules/Greeter/GreeterWindow.qml` over `Services/Greeter.qml`. It imports the same
`qs.Config`, the same `qs.Widgets` and the same style engine, so the login screen is
Architectural / Vitreous / Atmospheric exactly as the desktop is, from the same tokens and
the same tweak sliders. That is the point of doing it this way rather than writing a
greeter: a lookalike drifts, a second root cannot.

`bin/zephyr-greeter` (`state` / `sync` / `install` / `status` / `restore`) is the install
side — `state` is the unprivileged snapshot refresh the running shell calls, the rest need
root — and it exists because three things have to be true before the above works:

- **Reach.** greetd runs the greeter as the unprivileged `greeter` user, which cannot read
  a home directory at mode 700. So the tree is copied to `/var/cache/zephyr-greeter/shell`.
- **State.** `Services/Colors.qml` reads `Quickshell.cachePath("palette.json")` and
  `Services/Settings.qml` reads `Quickshell.statePath("settings.json")`. Those resolve to
  `$XDG_*_HOME/quickshell/by-shell/<hash>/`, and **the hash is the md5 of the loaded QML
  file's absolute path** — verified, not guessed:
  `md5("/home/akaswan/.config/quickshell/zephyr/shell.qml")` is `d3777c71…`, the directory
  the live settings sit in. So `sync` computes the hash for the greeter's own copy and
  drops a snapshot exactly where it will be looked for. `/usr/local/bin/zephyr-greeter-session`
  points `HOME` and the four XDG variables at the greeter dir, which is what makes that
  resolve.
- **A compositor.** A QML greeter is a Wayland client. greetd's session command is the
  wrapper, which execs `niri -c /var/cache/zephyr-greeter/session.kdl`, whose only job is
  `spawn-at-startup "qs" "-p" ".../greeter.qml"`. Same arrangement dms-greeter used, minus
  the Go binary.

Things that will cost an hour:

- **The greeter holds a snapshot, not a live read — and the shell keeps it current.**
  `Services/GreeterSync.qml` fingerprints the palette roles plus the whole of
  `Settings.data`, and runs `bin/zephyr-greeter state` 2.5s after either changes. So a
  wallpaper, accent, style variant, tweak slider or radius change reaches the login
  screen on its own. That works without a password because `install` hands the **four
  snapshot directories** (`.cache/…/<hash>`, `.local/state/…/<hash>`, `wallpapers`,
  `.config/niri`) to the desktop user with group `greeter` and mode 0775 — both accounts
  write there, the greeter's own `last-session.json` included, and `replace()` unlinks
  before writing so neither is blocked by a file the other owns. The **code** under
  `shell/` stays root-installed; only `sudo ./bin/zephyr-greeter sync` updates that, and
  it is only needed when this repo changes.
  The debounce is long on purpose: dragging a style slider rewrites Settings on every
  frame, and the point is to run once when the hand comes off.
  Wallpapers are *copied* into the greeter dir and the snapshot's
  `wallpaper`/`wallpapersPerOutput` are rewritten to point at the copies — the originals
  live in a home directory the greeter cannot open, and without them both frosted styles
  have nothing to sample and the panel comes out a flat slab. Images nobody points at any
  more are deleted on each snapshot; they are 2880x1800 photographs and they accumulate.
- **The colour scheme and the cursor cannot be asked for from inside the greeter**, and
  both came out wrong on the first real login. `gsettings` needs a session bus, and the
  `greeter` account has none, so `org.gnome.desktop.interface color-scheme` reads back as
  `default` — which `Colors.qml` was testing with `includes("prefer-dark")`, so a dark
  desktop got a **light** login screen. The key has three values and `default` means "no
  preference", not "light": `Colors._applyScheme()` now moves on `prefer-dark` and
  `prefer-light` only, and seeds `dark` from `Settings.colorSchemeDark`, which the
  snapshot writes from the desktop's real answer. Same shape for the pointer:
  `adopt_cursor()` writes a `cursor.kdl` that `session.kdl` includes, **and copies the
  theme** — `Windows-10-Ari` lives in `~/.local/share/icons`, which the greeter cannot
  read, and niri silently falls back to Adwaita for a theme name it cannot resolve. The
  copy is skipped when the directory's mtime says it is current; it is 20MB and this runs
  on every wallpaper change.
- **`greeter.qml` does not hot-reload.** `Quickshell.watchFiles` is set in `shell.qml` and
  deliberately not here. Editing a file changes nothing until the process restarts.
- **KDL wants children on their own lines.** `keyboard { xkb {} }` written inline is a
  parse error (`found } expected ;`), which is why `sync` runs `niri validate -c` on the
  generated `session.kdl` and refuses to continue if it fails. That file is the only thing
  between the machine and a login prompt.
- **greetd waits on the greeter *process*, which is niri — not quickshell.** So
  `Services/Greeter.qml` calls `Greetd.launch(cmd, env, false)` (quit flag off, which would
  only exit quickshell) and `greeter.qml` handles `onLaunched` by running
  `niri msg action quit -s`. Without that, a correct password logs in and then nothing
  happens, forever.
- greetd relays PAM's prompts verbatim, and its `Password:` is suppressed at the read site
  — the field already says so. Anything else PAM says (expiry, lockout) is shown.

Previewing it without touching the real login screen — nested niri, as your own user:

```bash
H=$(printf %s "$PWD/greeter.qml" | md5sum | cut -d' ' -f1)
L=d3777c715d37fcbdbc50f77a6c55c922            # the live shell's hash
mkdir -p ~/.cache/quickshell/by-shell/$H ~/.local/state/quickshell/by-shell/$H
cp ~/.cache/quickshell/by-shell/$L/palette.json ~/.cache/quickshell/by-shell/$H/
cp ~/.local/state/quickshell/by-shell/$L/settings.json ~/.local/state/quickshell/by-shell/$H/
niri -c /path/to/a/copy/of/session.kdl        # opens as a window; screenshot it by --id
```

Without that staging step the preview comes up on default tokens and no wallpaper, which
looks like a bug in the greeter and is not one. `Greetd.available` is false there (no
`GREETD_SOCK`), so the message line reads "greetd is not running" — also expected.

If the greeter ever fails to come up: **Ctrl+Alt+F2** for a text login (logind's default
`NAutoVTs=6` provides it even though `getty@tty2` reads as disabled), then
`sudo ./bin/zephyr-greeter restore`, which copies back
`/etc/greetd/config.toml.pre-zephyr`. `install` writes that backup before it touches
anything.

The power buttons run `systemctl suspend|reboot|poweroff` as the `greeter` user. logind
should allow it from an active seat session; it has not been verified from the real
greeter, and the failure mode is a button that does nothing.

## Locking on lid close, and the singleton that was never built

"Close the lid, open it, come back locked" was two faults, and the second one is the
one to check first anywhere else in this tree.

- **`Services/Idle.qml` was never instantiated.** It is referenced only from
  `Modules/Settings/PowerPage.qml` (lazily loaded) and from *inside a function body* in
  `Modules/Session/ShellIpc.qml` — neither builds a Quickshell singleton — so on a normal
  session the whole of SPEC §4.9 was absent: no screen-off timer, no idle lock, no idle
  suspend, no lid handling. `shell.qml` now calls `Idle.arm()` beside `Theming.arm()` and
  `GreeterSync.arm()`. Same trap, third occurrence. To check whether a polling service is
  actually alive, look for its child process rather than reading the code:
  `pgrep -a -P $(pgrep -x qs)` — Idle's lid poll shows up as the `cat /proc/acpi/button/lid/*`
  line every two seconds.
- **The lid poll can never win a suspend, and this is not fixable by polling faster.**
  logind's default `HandleLidSwitch=suspend` acts on the input event; the journal reads
  `Lid closed.` / `Suspending...` in the same second (`journalctl -b -u systemd-logind`).
  The machine is down before the two-second poll runs, and it resumes with the lid already
  open — so `lidClosed` never flips and `onLidClosed()` never fires. The poll is still
  there and still correct for the `lock` and `ignore` policies, where nothing suspends.

Lock-before-sleep therefore hangs off logind's `PrepareForSleep`, which covers every route
into suspend (lid, idle timer, power menu, a terminal) rather than one of them:

- Quickshell binds no general D-Bus API, so it is `gdbus monitor --system --dest
  org.freedesktop.login1`, wrapped in **`stdbuf -oL`** — glib block-buffers stdout when it
  is a pipe, and a signal stuck in a 4KB buffer arrives after the resume it was about.
  Signal line: `/org/freedesktop/login1: org.freedesktop.login1.Manager.PrepareForSleep (true,)`.
- **A delay inhibitor must already be held when the signal arrives.** `PrepareForSleep(true)`
  is a notification, not a question: with nothing delaying it, logind suspends immediately
  and the lock surface never gets a frame to map, so the machine resumes showing the desktop
  with a lock screen fading in over it. `systemd-inhibit --what=sleep --mode=delay ... sleep
  infinity` is held from startup and re-taken in `onResumed()`; `releaseSleep` (500ms) drops
  it, and dropping it *is* the suspend, so that timer must not be made conditional.
  `--mode=delay --what=sleep` needs no privileges; `systemd-inhibit --list` shows it as
  `Zephyr`, and logind's `InhibitDelayMaxSec` (5s) is the ceiling.
- `onResumed()` also re-locks if `lockBeforeSuspend` is not false. Pure backstop, free when
  the pre-sleep lock took, and the only thing standing between a shell that restarted across
  the suspend and an unlocked session.

## Tasks — the process table on Mod+M

The fourth modal surface, beside the launcher, Settings and the power menu:
`Modules/Tasks/TasksWindow.qml` over `Services/Tasks.qml`, with `SystemStrip.qml`
(one slim row of readouts), `ProcessCard.qml` (filter, sortable table, action strip)
and `TaskRow.qml`. `Panels.tasksOpen`/`tasksScreen`/`toggleTasks()`, `shell tasks` on
the IPC surface, and `Mod+M` in `zephyr-binds.kdl` — the key DMS used, listed at the
bottom of that file until now as a surface Zephyr did not have.

**It is a task killer with a readout on it, not a system monitor with a list under
it,** and the first pass had that backwards: an `OverviewCard` of four `Stat` wells
plus two history traces took a third of the window and left fifteen rows' worth of
table showing six. `SystemStrip.qml` replaced it — one Well, four one-line readings,
34px — and everything else went to the table. If something new wants to live above
the table, it is almost certainly wrong; the strip is the budget. `End task` is the
window's one `primary` chip for the same reason, gated on there being a selection so
it lights up rather than sitting lit.

**It does not read `ps -o pcpu`, and that is the whole of why the service is 300
lines rather than 20.** `pcpu` is a process' *lifetime average* — CPU time over
elapsed time since it started — so a browser three days up at 2% average still reads
2% while it is pegging a core, which is the one moment anyone opens a task manager.
`SysInfo.qml`'s top-six list has this flaw and is left as it is; it is a glance
readout, not a diagnosis. The column here is a real delta: `utime + stime` out of
`/proc/<pid>/stat`, differenced against the previous sample.

- **The divisor is `/proc/stat`'s aggregate `cpu` line, and that is what removes
  every constant.** It sums all cores, so `delta_process / delta_total` is already a
  share of the whole machine — no `HZ`, no core count, nothing to get wrong on
  another machine. It is also the unit the CPU gauge at the top of the window is in,
  so the column adds up to the reading above it rather than disagreeing with it.
  (htop's share-of-one-core would not.)
- **`ps` still runs, for the names only.** `/proc/<pid>/stat`'s `comm` is truncated
  to fifteen characters, which is where "Isolated Web Co" comes from. One `bash -lc`
  emits both as `#`-marked sections — the shape `SysInfo.qml` uses, and for the same
  reason: building JSON in shell means quoting arbitrary argv by hand, and one
  process started with a stray quote yields an unparseable blob.
- The awk strips through the **last** `)`, not the first: a process name may legally
  contain a parenthesis. Everything after it is whitespace-separated and safe to
  split, offset by two — `utime` is /proc field 14, which is `f[12]` there.
- **CPU is smoothed (`cpuSmoothing`, 0.45) and this is not cosmetic.** A two-second
  delta is noisy and the CPU column is the default sort key; unsmoothed, the top ten
  rows swap places every tick and you cannot point at anything. Only smoothed against
  a reading *that pid* had — seeding a new process from a recycled pid's history
  would be worse than not smoothing.
- **The first two samples come 500ms apart**, then it settles to 2s. Every number is
  a delta, so the first sample is a baseline with nothing in it; at the resting
  interval the table sits at a uniform zero in a meaningless order for two seconds
  after opening. `warming` is that state, said out loud on screen.
- Everything is dropped in `onEnabledChanged` when the window closes. The deltas
  would otherwise report however long it was shut as one enormous spike, and the
  traces would draw the gap as continuous time.

Four things about the UI worth not rediscovering:

- **The table's model is a `ListModel` synced in place, never `Tasks.rows` directly,
  and that is the whole of "it scrolls back to the top every two seconds".** Handing
  a `ListView` a fresh JS array is a model *reset*, and a reset sends the view to
  `contentY: 0` — so every sample threw away wherever you had scrolled to, which on a
  four-hundred-row table means it cannot be scrolled at all. `ProcessCard.syncModel()`
  overwrites what is there with `set()`, appends what is new, drops the tail; `set()`
  on an existing index emits a change rather than a reset. Verified on the live shell
  by parking `contentY` at 240 and logging it three samples later — still 240. It also
  stops the delegates being rebuilt every tick, so app icons no longer reload and a
  re-sort reads as numbers moving instead of the list flickering. `dynamicRoles: true`
  because a row carries a `pids` **array**, which a plain ListModel would flatten into
  a nested ListModel on the way in; it has to be set before the first insert. The
  delegate takes the role by name (`required property var rowData`), not `modelData`.
- **The table is built from `Surface { role: Well }`, not from `Widgets/Well.qml`.**
  Well anchors its inner column left/right/**top** only, so it sizes to content and a
  `Layout.fillHeight` inside one is silently ignored (this is quirk 1 wearing a
  different hat). `NotifPanel` works around it with a tuned `implicitHeight`; a table
  has to take the card's leftover height, so it owns its own filling layout.
- **The column headings are in `ProcessCard.qml` and the cells are in `TaskRow.qml`.**
  The only thing keeping them lined up is that both read `Theme.taskCpuColumn` /
  `taskMemColumn` / `taskPidColumn` / `taskIconSize`, and that the heading row carries
  the row's own `padWell` inset *plus* `taskScrollGutter`. The sort arrow sits
  **before** the label, so a right-aligned heading's last character stays on the
  column edge whether or not it is the active one.
- **The row's CPU wash is a horizontal gradient, not a flat bar.** Flat, with a
  rounded right edge, it reads as a half-drawn hover — as a surface rather than as a
  quantity. It is also scaled to the busiest row (`Tasks.cpuScale`, floor 6) rather
  than to 100%: on an idle machine every absolute bar is one pixel and the column
  stops saying anything.

Selection is by key (`"g:<name>"` or `"p:<pid>"`), never by index — the list re-sorts
under the pointer every two seconds, so an index would quietly come to mean a
different process between picking one and pressing End task on it. End task sends
TERM unguarded; Force quit sends KILL and needs a second press within three seconds,
its own label having changed to "Confirm". In the Apps view a row is every process of
one program, and both act on all of them.

## Keybinds are editable now, one line at a time (NEEDS_CHANGING — completed)

The page was a read-only cheat sheet and the comment at the top of it argued at length
that it had to stay one: writing binds would mean re-emitting arbitrary hand-written KDL
(which is the problem `NiriWrite` exists to avoid) or moving every bind into a generated
file (which takes them out of the file the user maintains). Both halves of that are still
true. The conclusion was too narrow.

**A bind is one line.** `Key attrs { action; }`, every one of them, in both files —
checked before building anything on it. So a bind is addressable as *(file, line index)*
and editable as one line: replace that line, drop it, or insert one before the binds
block's closing brace. Every other byte — comments, blank lines, section headers,
whatever spacing the user chose — is untouched because it is never rewritten. That is a
much smaller claim than "Zephyr owns this file", and it is the whole reason this is safe.

`Services/Binds.qml` is the service; `Modules/Settings/KeybindsPage.qml` is the UI over
it. Two properties are load-bearing and should not be traded away:

- **A bind the parser does not recognise is invisible, and invisible is safe.** It is
  never listed, never renumbered, never rewritten. The cheat sheet's failure mode (show
  less than is there) is deliberately kept as the editor's failure mode too.
- **Nothing is written until `niri validate` accepts it.** The candidate line is
  validated *on its own*, in a `binds { … }` config in a `mktemp` file — so a typo never
  reaches the real file, niri never sees a broken config, and there is nothing to roll
  back. niri's error text is what the user is shown (`_reason()` takes the last `╰─▶`
  arm, which is the actual cause: "invalid key: Bogus"). Deleting a line is the one
  operation with nothing to validate and skips it.

Things that will cost an hour:

- **`recent-windows { binds { … } }` in config.kdl is not the binds block.** The parser
  counts braces per line and only accepts a `binds {` that opens at **top level**.
- **Comment stripping has to respect quotes.** `spawn "sh" "-c" "a // b"` is a legal
  bind, and a naive `//` strip truncates it mid-action and then silently fails to match
  it — which, per the rule above, means it quietly becomes uneditable.
- **Line numbers are only valid against the text they were parsed from.** The file stays
  the user's to hand-edit, so every write re-reads it and checks the target line still
  parses as the same key before touching it (`_stillThere`), and the page closes an open
  editor on `onBindsChanged`.
- **Duplicates are shown, not filtered.** niri takes the first bind it finds for a key,
  so a later duplicate is a line that is present and does nothing — exactly what someone
  opens this page to explain. The cheat sheet dropped them; the editor marks them
  `shadowed` and strikes the key through. `conflict()` warns before writing a new one,
  as a warning and not a block, because niri does not treat it as an error either.
- **Attributes the editor has no control for are carried through verbatim.**
  `allow-inhibiting=false` and `cooldown-ms=` are rarer than the three the form owns
  (`hotkey-overlay-title`, `allow-when-locked`, `repeat=false`), not less real.
  `extraAttrs()`/`attrsFor()` are the round trip; re-saving an unchanged bind must come
  out byte-identical, and add→edit→delete must leave the file identical to before.
- **New binds go to the included binds file, not config.kdl** (`defaultTarget`), because
  that is where nearly all of them are. The include is resolved from
  `NiriConfig.includes` (first one ending in `binds.kdl`), not hardcoded.

**Key capture works, with one limit that cannot be engineered away.** niri handles a
bound combination itself and never forwards it, so pressing an already-bound key while
the capture is listening fires *that bind* and nothing arrives — the field stays empty.
The note under the capture says so, and the key field is always typeable as the way to
reuse a combination. `Binds.comboName(qtKey, modifiers)` maps Qt to xkb names; note that
the shifted punctuation half of `_punct` maps **back to the base keysym** (`<` → `comma`),
because Shift is a modifier in niri and not a different key.

**`Widgets/Expander.qml` gained a `role`** (default `Well`, unchanged everywhere else).
The editor form asks for `Card`. A `Field` is itself a Well, and in Atmospheric a Well on
a Well is literally the same colour — the field's pill vanishes and the placeholder
floats on nothing. Every other Expander in the shell sits inside a Card and holds a
value, which is why this never came up before. `Modules/Hub/ClipboardCard.qml`'s filter
field is the other Well-in-Well and has the same problem if anyone looks at it.

`GroupLabel` sets `Layout.fillWidth: true`, so a label beside a field in a RowLayout eats
every spare pixel and the field collapses to zero — set `Layout.fillWidth: false` next to
the `Layout.preferredWidth`. Same trap `SettingsWindow.qml`'s nav column documents.

## The dGPU clock floor comes in from /usr/local/bin

`nvidia-clock-floor.sh` plus a systemd unit plus a udev rule, all hand-written, none of
them in version control and none of them visible from the shell: nothing said whether
the floor was held, and nothing could turn it off. It is `bin/zephyr-gpu-clock` +
`Services/GpuClock.qml` + `Settings.gpuClockFloor` now, with the readout and the switch
at the bottom of `Modules/G14/PowerLimits.qml` (the `tune` drawer on `MachineCard`).

What it does is unchanged and worth restating, because it is not obvious from the code:
the NVIDIA card parks at mem 405MHz / SM 210MHz whenever nothing is asking it for frames,
so the **first frames** of anything on a monitor wired to it render cold — a window
animation, a scroll, this shell's own panels. The floor is only held on AC and only while
the card has a display on it.

**The applying half is still a root systemd unit, and that is not laziness.**
`nvidia-smi -lgc` / `-lmc` need root and this shell has no polkit rule (Services/G14.qml
records that as a property worth keeping). So the split is `bin/zephyr-greeter`'s: root
installs, the session asks.

- **The session's ask is a file touch, not `systemctl start`.** `zephyr-gpu-clock.path`
  watches `/run/zephyr-gpu-clock.request`, which needs no authorisation at all, where
  `systemctl start` on a system unit from a user session needs polkit for exactly the
  same result. `/etc/tmpfiles.d/zephyr-gpu-clock.conf` recreates that file owned by the
  desktop user on every boot — /run is tmpfs and root-owned, so without it the shell has
  nothing it may write.
- **`GpuClock.request()` is delayed 700ms and must stay delayed.** The root unit parses
  `Settings.gpuClockFloor` out of settings.json, and Settings debounces its save by
  400ms; a request sent immediately decides against the *previous* policy and is never
  asked again.
- Four things trigger `apply`, which is why it recomputes the decision from scratch
  instead of tracking it: boot and every resume (the unit's `WantedBy`), AC and display
  hotplug (the udev rule), and the shell (the .path unit).
- **`install` retires the old trio** to `*.pre-zephyr` and disables its unit. Two units
  racing to set and reset the same clocks resolve differently depending on which udev
  event landed last. `restore` puts them back, and resets the clocks if there was nothing
  to put back.
- **`install` copies the script to `/usr/local/bin`.** The repo is in a mode-700 home
  directory and a moved checkout would leave an `ExecStart` that does not exist. So
  **editing `apply` means re-running `sudo ./bin/zephyr-gpu-clock install`** — but `status`
  is read through `Quickshell.shellDir`, so the half that gets edited is live on the next
  poll.

Things that will cost an hour:

- **The memory clock is discrete** — 405 / 810 / 6001 / 7001 / 8001 on this card — and
  `-lmc` silently refuses anything else. `apply` snaps the setting to the nearest
  supported value. That is also why the two frequencies are settings and not grooves: a
  slider would offer four refused values out of every five. `--query-supported-clocks=mem`
  is where the list comes from; the SM clock is continuous and only clamped to
  `clocks.max.gr`.
- **The condition is "a display on the dGPU", not "any DP connector is connected".** The
  old script globbed `/sys/class/drm/*-DP-*/status`, which was wrong at both ends: it
  counted the iGPU's eight DP-alt connectors (a USB-C monitor on the AMD card applied an
  NVIDIA floor for nothing) and it missed the dGPU's own HDMI port, which needs the floor
  just as much. `driving_display()` scans the dGPU's *own* DRM connectors, the way
  `g14-sensors` does.
- **Releasing is skipped when the state file already says released.** Not an
  optimisation: `nvidia-smi` pulls the card out of D3cold, so the old unconditional reset
  woke the dGPU on every AC and display event, including the ones where it was already
  asleep and already released. The state file is on tmpfs precisely so a stale "held"
  cannot survive a reboot the driver's own reset did.
- **`apply` polls for up to ten seconds before concluding it should release.** On a resume
  the card and the DisplayPort link both need a moment, and nothing fires again once the
  desktop is back — so a single check released the floor on every single wake. It skips
  the wait when the policy is off, because nothing could become true.
- `status` calls `nvidia-smi` **only when `power/runtime_status` is already `active`**,
  the same rule `g14-sensors` follows for the dGPU temperature (SPEC §3). A cold card has
  no clocks to report and a readout is never worth waking it for.
- **`GpuClock` is deliberately not armed from `shell.qml`**, unlike Idle/Theming/
  GreeterSync. Those three exist to react with nobody watching; this one only answers a
  question the tuning drawer asked, and the floor is applied by systemd and udev whether
  the shell is running or not. `PowerLimits.qml` calls `watch()`/`unwatch()` from
  `Component.onCompleted`/`onDestruction` — `Expander`'s Loader is `active: expanded`, so
  that is exactly the drawer's lifetime.
- `GpuClock.pending` ends on the first `status` whose `at` stamp has moved, not on a
  timeout: "the hardware refused" is a real answer and must not be waited through.
- The journal tag changed. `journalctl -t zephyr-gpu-clock`, not `-t nvidia-clock-floor`.

## Pairing needs an agent, and Quickshell cannot be one

"Says connected for a sec but then disconnects" — and, once a device had been forgotten,
could not be paired again at all. Not a Zephyr regression and not the radio: the shell
never had a **BlueZ pairing agent**, and DankMaterialShell (what this repo replaced) did,
in its own backend service. Devices bonded under the old shell kept reconnecting, because
a reconnect needs no agent. Forgetting one was what exposed it.

`bin/zephyr-bt-agent` (python, dbus-python + GLib) is the agent; `Services/BtAgent.qml`
holds it for the session and `shell.qml` calls `BtAgent.arm()`. It has to be an external
process: **Quickshell exports no D-Bus objects of its own**, the same limit that makes
`Services/Idle.qml` shell out to `gdbus monitor` rather than bind login1. `Services/Bt.qml`
drives BlueZ fine — it just has no way to *answer* it.

- **`Paired: yes` with `Bonded: no` is the whole diagnosis, and it is worth knowing on
  sight.** With no agent, bluetoothd advertises NoInputNoOutput, which forces
  unauthenticated Just Works: pairing "succeeds", no link key is persisted, and the device
  object is dropped from D-Bus seconds later — so the UI shows connected, then not, then
  cannot find it. `busctl tree org.bluez` going empty of devices is the same fact.
  Measured, same raw `busctl call … Device1.Pair` both times: no agent → `Bonded: no`, gone
  in 6s; agent → `Bonded: yes`, survives the agent being killed.
- **`bluetoothctl` registers an agent of its own on startup**, which is why pairing by hand
  always worked and made the shell look like the broken part. Its `Agent registered` line
  is right there in the session output. Do not use a successful `bluetoothctl` pair as
  evidence that the hardware or the stack is fine — it is evidence of the agent.
- **`AuthorizeService` is the half that fixes the audio profile.** Without it bluetoothd
  denies A2DP on an untrusted device:
  `profiles/audio/avdtp.c:avdtp_connect_cb() … Permission denied (13)`. That is a *second*
  failure behind the same symptom, so fixing only the bond leaves a headset that pairs and
  still will not play.
- **Capability is `KeyboardDisplay`, deliberately, not `NoInputNoOutput`.** The latter is
  precisely the unauthenticated Just Works above — registering an agent that claims it
  reproduces the original bug with more code.
- Everything is auto-accepted. A pairing request only exists because someone pressed Pair
  in the Hub a moment ago, and there is no surface to prompt on. If a confirmation UI is
  ever wanted, the agent already knows the passkey — it logs it.
- The helper re-registers on `NameOwnerChanged` for `org.bluez`, because **bluetoothd
  forgets every agent when it restarts** and nothing re-offers ours. `BtAgent.qml` restarts
  the helper on exit, on a 5s delay so a missing python-dbus does not spin.
- `BluetoothSection.qml` still sets `trusted = true` before pair/connect. That is **not**
  what makes pairing work; it is so a device can reconnect and re-authorize its profiles
  later without the agent — including on a session where the shell is not running.

Two dead ends, both of which looked plausible and cost the most time:

- **`MinEncKeySize` in `/etc/bluetooth/main.conf` does nothing on BlueZ 5.87.** It logs
  `src/main.c:check_options() Unknown key MinEncKeySize for group General` on every start.
  If that line is in the journal, the key is being ignored — read it rather than assuming
  the setting took.
- **USB autosuspend on the MT7922 (`0489:e0f6`) is not this.** Verified with
  `power/control = on` *and* a udev rule in place: the drop reproduced identically. It is a
  real bug on other machines, which is what makes it a convincing wrong answer here.

`btmon` needs root and was never actually required — the state pair above is visible to an
unprivileged `bluetoothctl info`, and the decisive experiment is a raw
`busctl call org.bluez /org/bluez/hci0/dev_<MAC> org.bluez.Device1 Pair` with and without
the agent running. That bypasses the shell and `bluetoothctl` both, so it isolates the
agent as the only variable.

**AirPods are a separate failure with a separate cause.** A row named
`AirPods Pro - Find My` is broadcasting as a Find My accessory — in the case, or connected
to a phone — and is not pairable; `qs log` reports `Failed to pair … "Page Timeout"`, which
is no answer to paging at all, not an authentication problem. Open the case and hold the
button until the LED flashes white first. The agent is still required for them once they
are: they will not bond without one.
