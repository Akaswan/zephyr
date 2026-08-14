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

`Assets/templates/gtk-apps.css` is appended to DMS's `gtk-colors.css` by `bin/zephyr-theme`
and renders to **both** `~/.config/gtk-3.0/gtk.css` and `~/.config/gtk-4.0/gtk.css`. Two
things about it are non-obvious and were the whole of "GTK dialogs aren't themed":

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
