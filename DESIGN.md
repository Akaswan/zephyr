# Zephyr — visual design

Companion to `SPEC.md`. That document decides **what surfaces exist and what
goes in them**; this one decides **what they look like and how they move**.
Nothing here names a card, a toggle, or a panel's contents — if you find
yourself writing "the battery card shows…", it belongs in SPEC.md instead.

Zephyr ships **three visual styles**, switchable at runtime. They are not
themes (colour is a separate axis, owned by the theme engine in SPEC §4.13)
and they are not layouts. Every style renders the *same* widget tree at the
*same* geometry; what changes is how a surface is filled, edged, lit and
animated.

| | Style | Character | Cost |
|---|---|---|---|
| 1 | **Atmospheric** | diffused light, no edges, glow carries state | highest |
| 2 | **Vitreous** | frosted glass, soft rim, filled accents | middle |
| 3 | **Architectural** | flat structure, hairlines, bordered accents | lowest |

That ordering is deliberate and load-bearing: it is the axis the shell
degrades along. Architectural is the floor and must always be usable; each
step up buys visual richness with GPU time.

---

## 1. One skeleton, three skins

The single most important structural decision in this document:

> **Styles live in the surface primitives and the token set. No widget knows
> which style is active.**

A widget declares *what kind of thing it is* — a panel, a card, a pressable
control, a groove you drag in — and the style decides how that reads. A
`Segmented` control is one file, not three. Adding a fourth style later means
adding one token set and one branch in `Surface.qml`, not editing forty call
sites.

This is also what makes the three comparable: because geometry, spacing, type
scale and behaviour are identical across all three, switching styles changes
only the finish. If a style needs a different *layout* to work, the style is
wrong, not the layout.

### The five surface roles

Every visible rectangle in the shell is exactly one of these. The role is the
contract; the style is the rendering.

| Role | Means | Can it be pressed? |
|---|---|---|
| `Panel` | a surface that drops out of the bar, or the bar itself | no |
| `Card` | one section inside a panel | no |
| `Control` | a tile, toggle, button, chip, pill | **yes** |
| `Well` | a groove, track, readout, input, container for rows | no — you read it or drag inside it |
| `Row` | one item in a list | usually |

`Control` and `Well` are the pair that carries the most meaning: a control is
something that comes toward you and takes a press, a well is something recessed
that holds a value. Every style must keep that distinction legible, and each
does it differently — see §4–6.

Never invent a sixth role. If something needs to stand out more, that is what
the accent is for.

---

## 2. Rules that do not vary

### 2.1 The background is not ours

**No shell surface may modify a pixel outside its own bounds.** No wallpaper
scrim, no full-screen dim, no vignette, no bloom layer floating over the
desktop, no darkening the wallpaper to make a panel readable.

This is a hard rule, not a preference. The wallpaper is the user's, the shell
is a guest on top of it, and a shell that quietly dims the desktop to flatter
itself is doing the wrong job. It also keeps every style honest: legibility has
to be solved *inside* the surface, with its own fill, which is a real
constraint that shows up in the alpha values each style is allowed (§4–6).

Consequence worth stating plainly: styles cannot lean on a dark backdrop. A
surface must be readable sitting on the brightest part of any wallpaper.

### 2.2 Everything comes from tokens

No widget hardcodes a colour, alpha, radius, duration, easing or font size.
Colour roles come from the theme engine (SPEC §4.13); everything else comes
from `Config/Theme.qml` and `Config/Style.qml`.

If a value you need doesn't exist, add it **as a meaning** — `pressDepthChip`,
not `0.92` — and comment why. A number added as a number gets copied; a number
added as a meaning gets reused.

### 2.3 Geometry is style-invariant

Radius derives from niri's own `corner-radius` so the shell agrees with the
windows around it. Sizes and spacing are fixed across styles:

| Token | px | Between |
|---|---|---|
| `padPanel` | 12 | panel edge → cards; card edge → content |
| `spaceCard` | 10 | cards, and blocks inside a card |
| `padControl` | 9 | a control's edge → its own content |
| `gapGroup` | 8 | controls packed into one group |
| `gapTight` | 6 | items inside a header or a chip |

Radius by **size class**, not nesting depth:

| Token | Derivation | For |
|---|---|---|
| `radiusPanel` | niri `corner-radius` | panels, bar |
| `radiusCard` | `radiusPanel - 2` | cards |
| `radiusControl` | `radiusPanel - 5` | tiles, buttons, stats, wells, tracks |
| `radiusRow` | `radiusPanel - 8` | list rows |
| — | `height / 2` | chips, badges, pills, switches, groove tracks |

Styles may *scale* the radius set by a single multiplier (`Style.radiusScale`)
— Atmospheric runs softer, Architectural runs tighter — but they may not
reorder it or special-case one widget.

### 2.4 Type

Five steps, picked by name. Values use the mono family so digits don't reflow
as they tick.

| Token | px | Used for |
|---|---|---|
| `textLarge` | 14 | a headline value in a readout |
| `textBody` | 12 | a control's own title |
| `textLabel` | 11 | card titles, tile labels, row labels |
| `textMeta` | 10 | values, subtitles, notes |
| `textMicro` | 9 | captions, in-well group headers |

Uppercase group headers are DemiBold with `letterSpacing: capsTracking`. Styles
may set `capsTracking` differently (Architectural runs wider) but may not
introduce a sixth step.

### 2.5 Input

- **Every interactive widget takes its press with a `MouseArea`.** Controls
  nest — a chip inside a row inside a card — and a `MouseArea` takes the press
  grab so the surface underneath never also fires.
- A widget that can be inert exposes `available`, never `enabled`. Redeclaring
  `enabled` shadows the base-type property that governs input delivery for the
  entire subtree. Clearing `available` must also disable the `MouseArea`, so a
  dead control stops swallowing clicks meant for what's under it.
- **Hit targets are style-invariant.** A style may shrink a control's *visible*
  fill but never its `MouseArea`.

### 2.6 State, in every style

Six states, and every style must express all six distinguishably:

`rest` · `hover` · `press` · `on` · `focus` · `unavailable`

The rule that keeps a panel from turning into a wall of colour: **`on` tints,
it doesn't slab.** Solid accent is spent in four places only — a badge that is
on, a switch track that is on, a segmented fill, and a slider fill. Everything
else that is on gets a tint, a border, or a glow depending on style.

`unavailable` is opacity plus a dead `MouseArea`, identically in all three
styles. Never grey out by desaturating the accent — it reads as a rendering
bug on a coloured theme.

---

## 3. The switch

### 3.1 The singleton

```qml
// Config/Style.qml
pragma Singleton
import QtQuick

QtObject {
    id: root

    enum Variant { Architectural, Vitreous, Atmospheric }

    // Persisted by Settings; see SPEC §4.17
    property int variant: Style.Variant.Vitreous

    readonly property bool isArchitectural: variant === Style.Variant.Architectural
    readonly property bool isVitreous:      variant === Style.Variant.Vitreous
    readonly property bool isAtmospheric:   variant === Style.Variant.Atmospheric

    // ---- per-variant token sets -------------------------------------
    readonly property QtObject t: [architectural, vitreous, atmospheric][variant]

    readonly property QtObject architectural: QtObject {
        readonly property real panelAlpha:   0.96
        readonly property real cardAlpha:    0.94
        readonly property real controlAlpha: 0.00   // no fill; the hairline is the control
        readonly property real wellAlpha:    0.30
        readonly property real rimAlpha:     1.00   // solid outline hairline
        readonly property real radiusScale:  0.75
        readonly property bool frost:        false
        readonly property bool glow:         false
        readonly property int  animEnter:    140
        readonly property int  animState:    120
    }

    readonly property QtObject vitreous: QtObject {
        readonly property real panelAlpha:   0.62
        readonly property real cardAlpha:    0.46
        readonly property real controlAlpha: 0.55
        readonly property real wellAlpha:    0.62
        readonly property real rimAlpha:     0.35   // Settings: blurBorderOpacity
        readonly property real radiusScale:  1.00
        readonly property bool frost:        true
        readonly property bool glow:         false
        readonly property int  animEnter:    560
        readonly property int  animState:    200
    }

    readonly property QtObject atmospheric: QtObject {
        readonly property real panelAlpha:   0.86
        readonly property real cardAlpha:    0.70
        readonly property real controlAlpha: 0.62
        readonly property real wellAlpha:    0.74
        readonly property real rimAlpha:     0.00   // no borders anywhere
        readonly property real radiusScale:  1.35
        readonly property bool frost:        true
        readonly property bool glow:         true
        readonly property int  animEnter:    950
        readonly property int  animState:    320
    }

    // ---- the degrade path (§9) --------------------------------------
    property bool degradeOnBattery: true
    readonly property int effective: (degradeOnBattery && Mode.current === "laptop"
                                      && variant === Style.Variant.Atmospheric)
                                     ? Style.Variant.Vitreous : variant
}
```

### 3.2 How a widget consumes it

It doesn't — it declares a role and lets `Surface` resolve it:

```qml
// Widgets/Surface.qml  — the only file that branches on style
import QtQuick
import QtQuick.Effects
import "../Config"

Item {
    id: surf

    enum Role { Panel, Card, Control, Well, Row }
    property int role: Surface.Role.Card
    property bool on: false
    property bool hovered: false
    property bool pressed: false

    readonly property QtObject t: Style.t
    readonly property real alpha: [t.panelAlpha, t.cardAlpha,
                                   t.controlAlpha, t.wellAlpha, t.cardAlpha][role]
    readonly property real radius: Theme.radiusFor(role) * t.radiusScale

    // 1 — the frost sample, only if the style asks for it
    Frost {
        anchors.fill: parent
        radius: surf.radius
        visible: t.frost
    }

    // 2 — the fill
    Rectangle {
        anchors.fill: parent
        radius: surf.radius
        color: Qt.alpha(surf.on ? Theme.primary : Theme.surfaceContainer,
                        surf.on ? 0.26 : surf.alpha)
        border.width: t.rimAlpha > 0 ? 1 : 0
        border.color: Qt.alpha(surf.on ? Theme.primary : Theme.outline, t.rimAlpha)

        Behavior on color       { ColorAnimation { duration: t.animState } }
        Behavior on border.color { ColorAnimation { duration: t.animState } }
    }

    // 3 — the glow, only if the style asks for it
    Glow {
        anchors.fill: parent
        radius: surf.radius
        active: surf.on
        visible: t.glow
    }

    Behavior on scale { NumberAnimation { duration: Theme.animPress; easing.type: Easing.OutCubic } }
    scale: pressed ? Theme.pressDepth : 1.0
}
```

Everything downstream is then style-agnostic:

```qml
Surface {
    role: Surface.Role.Control
    on: Audio.muted
    // ...content
}
```

### 3.3 Where the user changes it

Settings (SPEC §4.17), as a live preview — the switch has to apply
instantly, without a shell restart, because the only way to choose between
these is to look at them. Changing style must never move anything: if a
control shifts position when you switch, a geometry value leaked into a style
token.

---

## 4. Architectural

**Structure carries the design.** Nothing is soft, nothing glows, nothing
blurs. Surfaces are near-opaque and the shell reads as a set of precisely
assembled panes sitting on the desktop — closer to a schematic than to glass.

This is the floor style. It is the only one that costs nothing, it is the only
one guaranteed legible over any wallpaper without help, and it is the correct
default for Laptop Mode.

### Surface recipe

| Role | Fill | Edge | Notes |
|---|---|---|---|
| Panel | `surfaceVariant` @ 0.96 | 1px `outline` | radius ×0.75 |
| Card | `surface` @ 0.94 | 1px `outline` | groups separated by hairlines, not gaps |
| Control | **no fill** at rest | 1px `outline` | the border *is* the control |
| Well | `surfaceVariant` @ 0.30 | 1px `outline` @ 55% | recessed by tone alone |
| Row | none | 1px hairline between rows | full-bleed to the card edge |

### State

| State | Rendering |
|---|---|
| hover | fill → `outline` @ 12% |
| press | fill → `outline` @ 20%, no scale change |
| **on** | 1px `primary` border + `primary` @ 14% fill + `primary` label |
| focus | 2px `primary` border, inset |
| unavailable | opacity 0.38 |

Note the `on` treatment: a bordered accent, not a filled pill. That is what
keeps a panel full of enabled toggles from turning into a colour field, and it
is the one place Architectural deliberately diverges from the other two.

### Signature detail — the spine

Every panel carries a 2px `primary` bar down its leading edge. It is the only
piece of solid accent in a resting panel and it is what identifies the style
at a glance.

```qml
Rectangle {
    anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
    width: 2
    color: Theme.primary
}
```

A child `Rectangle` — not an inset shadow, which Qt 6 has no cheap equivalent
for.

### Motion

Short and mechanical. Nothing overshoots, nothing settles.

| Change | ms | Easing |
|---|---|---|
| panel enter | 140 | `Easing.Bezier [0.2, 0, 0, 1, 1, 1]` |
| press / release | 90 | `Easing.OutQuad` |
| fill & border cross-fade | 120 | linear |
| expand / collapse | 160 | `Easing.Bezier [0.2, 0, 0, 1, 1, 1]` |
| meter settling | 240 | `Easing.OutCubic` |

Panels slide along one axis only, 8–10px, and stop. No scale, no fade-and-float
— the motion should read as a thing snapping into a slot.

---

## 5. Vitreous

**Frosted glass.** Surfaces are translucent and softly rimmed, accents are
filled pills, and the wallpaper's colour comes through the panel without its
detail. It is the style that makes the shell feel like part of the desktop
rather than on top of it.

### The blur problem, stated honestly

**niri does not blur what is behind a layer surface.** There is no compositor
frosting to sit on. Vitreous therefore has to *simulate* frost, and the only
reason it can is that Zephyr draws the wallpaper itself (SPEC §4.10): the shell
already owns the image, so it can render its own blurred copy, offset so the
sample lines up with where the panel sits on screen.

```qml
// Widgets/Frost.qml
import QtQuick
import QtQuick.Effects
import "../Config"

Item {
    id: frost
    property real radius: 0
    clip: true

    // One blurred wallpaper per screen, produced once — see Services/Wallpaper
    ShaderEffectSource {
        id: sample
        anchors.fill: parent
        sourceItem: Wallpaper.blurredFor(frost.Window.window.screen)
        live: false                      // re-render on wallpaper/output change only
        sourceRect: Qt.rect(frost.mapToGlobal(0, 0).x,
                            frost.mapToGlobal(0, 0).y,
                            frost.width, frost.height)
        layer.enabled: true
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: Rectangle {
                width: frost.width; height: frost.height; radius: frost.radius
            }
        }
    }
}
```

`Wallpaper.blurredFor()` returns a single `MultiEffect { blurEnabled: true;
blurMax: 64; blur: 1.0; saturation: 0.4 }` per output, produced once at
wallpaper-set time. **One blur for the whole shell, sampled by every surface** —
not one blur per panel. This is the difference between Vitreous being free at
rest and Vitreous being the reason the fans spin.

**The one lie, and the mitigation.** The sample is of the wallpaper, so a panel
sitting over an application window shows blurred *wallpaper*, not a blurred
window. Mitigation: keep `controlAlpha` and `panelAlpha` high enough (≥0.55)
that the frost reads as texture *inside* the glass rather than as a claim about
what is underneath. At those alphas the mismatch is subtle; below them it is
obvious and wrong. Do not lower them for a screenshot.

### Surface recipe

| Role | Fill | Edge |
|---|---|---|
| Panel | `surfaceContainer` @ 0.62 + frost | 1px `outline` @ 0.35 |
| Card | `surfaceVariant` @ 0.46 | 1px `outline` @ 0.28 |
| Control | `containerHigh` @ 0.55 | none at rest |
| Well | `surfaceVariant` @ 0.62 | none |
| Row | `containerHigh` @ 0.28 | none |

Alpha composites upward: panel → card → control lands each layer denser than
the one under it, so body text always sits on accumulated paint even though
every individual layer is see-through.

The rim alpha is `blurBorderOpacity` — a real setting, exposed in Settings, not
a constant. In light mode the rim switches from `outline` to white at ~0.55; an
outline-coloured hairline vanishes against a light surface.

### State

| State | Rendering |
|---|---|
| hover | fill +8% alpha |
| press | scale 0.97 (0.92 for chips) |
| **on** | solid `primary` fill, `primaryText` label |
| focus | 1.5px `primary` rim |
| unavailable | opacity 0.34 |

### Motion

Soft, with a settle. This is the style where motion is allowed to be felt.

| Change | ms | Easing |
|---|---|---|
| panel enter | 560, fade + 14px float | `Easing.OutCubic` |
| press / release | 120 | `Easing.OutCubic` |
| fill & border cross-fade | 200 | `Easing.OutCubic` |
| segmented pill slide | 200 | `Easing.OutCubic` |
| meter settling | 300 | `Easing.OutCubic` |

```qml
ParallelAnimation {
    NumberAnimation { target: panel; property: "opacity"; from: 0; to: 1 }
    NumberAnimation { target: panel; property: "y"; from: panel.y + 14; to: panel.y }
    duration: Style.t.animEnter
    easing.type: Easing.OutCubic
}
```

---

## 6. Atmospheric

**Diffused light.** No borders exist anywhere in this style. Edges are gradient
falloffs, state is carried by glow rather than by fill, and transitions
dissolve rather than move. It is the most expensive and the most distinctive,
and it is the one that needs the most discipline to stay usable.

### No borders means the fill has to work harder

Because the background is off-limits (§2.1) and there is no rim to define an
edge, Atmospheric surfaces are **denser than Vitreous, not lighter** — the
opposite of the instinct. A surface is a vertical gradient that fades toward
its own bottom edge; that falloff is the edge.

```qml
Rectangle {
    radius: Theme.radiusCard * Style.t.radiusScale
    border.width: 0
    gradient: Gradient {
        GradientStop { position: 0.0; color: Qt.alpha(Style.shade(base, 0.09), 0.84) }
        GradientStop { position: 1.0; color: Qt.alpha(Style.shade(base, 0.09), 0.66) }
    }
}
```

### Surface recipe

Density is not separation. The first version of this table named a different
palette role per level — `surfaceContainer` for a card, `containerHigh` for a
control, `surfaceVariant` for a well — and that failed in practice, because the
palette does not reliably contain those levels. A generated palette routinely
emits `background`, `surface` and `surfaceDim` as the same colour and
`containerHigh` equal to `surfaceContainer`, and `surfaceVariant` frequently
does not exist at all (`Colors.qml` aliases it to container-high). Compositing a
70%-alpha card over a panel *of the same source colour* returns the panel's
colour, so a hub full of cards read as one flat sheet and a groove's unfilled
track was invisible against the card holding it.

So the levels are **derived, not named**: one base colour (`surfaceContainer`)
and a signed step per role through `Style.shade()`, which moves a colour along
the elevation ladder — lighter in dark mode, darker in light mode, the way
Material's own container ladder inverts. Alpha keeps its two existing jobs, the
user density and the grade falloff; the step carries the separation. The whole
ladder scales with the Style page's **Separation** tweak
(`atmospheric.separation`, default 1.0).

| Role | Step | Fill | Edge |
|---|---|---|---|
| Panel | −0.05 → −0.12 | 0.76 → 0.62, + frost | none |
| Card | +0.10 | 0.58 → 0.45 | none |
| Well | +0.15 | 0.66, flat | none |
| Control | +0.30 | 0.58 → 0.45 | none |
| Row | — | `surfaceText` @ 7%, flat | none |

Those alphas are **lower** than the ones this style shipped with before the steps
existed, and that is the point. The first attempt at fixing the contrast kept
separating by palette role and compensated by driving every surface toward opaque
— which bought legible cards at the cost of the frosted translucency the style
exists for. Separation and translucency are only in tension while the separation
is being paid for in alpha. They still sit above Vitreous' (there is still no
rim), and the well is still the densest of them.

**Every role steps up. Recessed does not mean darker here.** The well is the
surface that establishes this, and it took three attempts. Separating it by
density alone left a groove's unfilled track at the colour of the card holding it
— the flat-palette failure above. Separating it *downward* fixed the groove and
broke something more basic: in a dark glass style every layer stacks by adding
light, so a surface that subtracts it reads as a smudge or a hole punched through
the glass rather than as an inset. The Hub's System card, six wells side by side,
is where that looks worst and is the thing to check first after touching any of
this.

So the control/well pair separates on the two channels this section already names
for it — the well is **flat** where the control has a falloff, and **denser**
(0.66 against 0.58) — plus a shallower step. The control keeps the largest step
of the four, which is what keeps it reading as the surface nearest you. Ordering,
darkest to lightest: panel, card, well, control.

### Glow is the state channel

Since there is no border to light up and `on` still must not slab, an enabled
control gets a `primary` tint at 26% **plus** a glow. Qt 6 has no
`box-shadow`; a glow is a blurred duplicate underneath.

```qml
// Widgets/Glow.qml
import QtQuick
import QtQuick.Effects
import "../Config"

Item {
    id: glow
    property bool active: false
    property real radius: 0
    property color tint: Theme.primary

    Rectangle {
        id: source
        anchors.fill: parent
        radius: glow.radius
        color: glow.tint
        visible: false
    }

    MultiEffect {
        anchors.fill: parent
        anchors.margins: -18
        source: source
        blurEnabled: true
        blurMax: 32
        blur: 1.0
        opacity: glow.active ? 0.32 : 0.0
        layer.enabled: glow.active          // released the moment it goes idle
        Behavior on opacity { NumberAnimation { duration: Style.t.animState } }
    }
}
```

`layer.enabled` bound to `active` is not an optimisation detail — it is the
rule that keeps Atmospheric affordable. A panel with twelve controls must never
hold twelve live blur layers for the eleven that are off.

### Affordance without edges

Two things get harder without borders, and both have fixed answers:

- **A groove you can drag** has no rim to say "drag me". The fill's glow does:
  the filled portion carries a `primary` glow, the empty portion doesn't. The
  knob is deleted entirely — a knob on a borderless track reads as a floating
  dot.
- **Control vs. Well** — the pair from §1.1 — separates by gradient direction.
  A control fades *downward* (lit from above, coming toward you); a well is
  flat and slightly denser (holding something). Get this backwards and the
  whole panel reads as inert.

### Motion

Slow, and it dissolves rather than travels. This is the signature and the main
cost.

| Change | ms | Easing |
|---|---|---|
| panel enter | 380, blur 16→0 + scale 1.03→1 + fade | `Easing.InOutQuad` |
| press / release | 90 | `Easing.InOutQuad` |
| fill & glow cross-fade | 120 | `Easing.InOutQuad` |
| dismiss | 170, blur 0→14 + scale →0.96 | `Easing.InOutQuad` |
| meter settling | 170 | `Easing.InOutQuad` |

```qml
ParallelAnimation {
    NumberAnimation { target: fx;    property: "blur";    from: 1; to: 0 }
    NumberAnimation { target: panel; property: "opacity"; from: 0; to: 1 }
    NumberAnimation { target: panel; property: "scale";   from: 1.03; to: 1 }
    duration: Style.t.animEnter
    easing.type: Easing.InOutQuad
    onFinished: panel.layer.enabled = false      // stop paying for the effect
}
```

Animating `blur` re-runs the effect pipeline every frame for a full second.
Keep `blurMax` at the smallest value that still looks right (24 is enough at
panel sizes) and drop the layer on `onFinished`, every time, without exception.

---

## 7. The same component, three ways

Cross-reference for anyone implementing a widget. Same geometry, same states,
same hit targets in every column.

| | Architectural | Vitreous | Atmospheric |
|---|---|---|---|
| **Panel** | 0.96 flat + 1px outline + accent spine | 0.62 frost + 0.35 rim | 0.86→0.70 gradient, no edge |
| **Card** | hairline-separated, no gaps | translucent, softly rimmed | gradient block, gap-separated |
| **Control, rest** | border only, no fill | 0.55 fill, no border | gradient fill, no border |
| **Control, on** | 1px accent border + 14% fill | solid accent pill | 26% tint + glow |
| **Well** | 0.30 fill + 55% hairline | 0.62 fill, no border | flat 0.74, denser than its control |
| **Slider** | 4px square track, 3px accent tick | 8px rounded groove, round knob | 6px track, glowing fill, **no knob** |
| **Segmented** | boxed, 1px dividers, bordered active | rounded track, sliding filled pill | pill track, glowing active segment |
| **Toast** | bordered box, 2px accent left edge | frosted card, soft shadow | gradient block, accent glow |
| **Press** | fill shift, no scale | scale 0.97 | scale 0.98, slow |
| **Radius** | ×0.75 | ×1.00 | ×1.35 |

---

## 8. Performance budget

Zephyr is a shell for a laptop whose whole point is being quiet on battery
(SPEC §2). A style that looks good and costs 4% of a core at idle is a failed
style.

### Rules

1. **Nothing renders an effect while invisible.** Every blur, glow and shadow
   is bound to its surface's visibility, the same way SPEC §3 gates sensor
   polling on the panel being open. A closed panel costs zero.
2. **One wallpaper blur per output, `live: false`.** Regenerated only when the
   wallpaper or the output configuration changes. Never per-panel, never live.
3. **`layer.enabled` is released the frame an animation finishes.** A layer
   left enabled is a permanent offscreen buffer being recomposited forever.
4. **No effect on anything that updates per-frame.** A clock, a meter or a
   sensor readout must never sit inside a live blur or glow — its parent
   surface can, the ticking text cannot.
5. **Animating `blur` is a one-second budget, not a resting state.** Nothing
   loops a blur animation.

### Mode behaviour

`Style.degradeOnBattery` (default on) steps Atmospheric down to Vitreous in
Laptop Mode and restores it in Desktop Mode. Following SPEC §2's "suggest,
never silently act" line, this one *is* automatic and unprompted — it's purely
cosmetic, instantly reversible, and it does not touch hardware. It is exposed
as a single Settings switch, and the step is announced nowhere: a toast for a
visual downgrade would be noisier than the downgrade.

Architectural never degrades; it is already the floor.

### Display notes

- The internal panel is **2880×1800 OLED at scale 1.75**. Blur cost scales with
  physical pixels, so this is a large surface to be blurring — the single
  shared-source rule matters more here than it would on a 1080p machine.
- OLED means true black costs nothing and dark surfaces genuinely save power,
  which favours Atmospheric's density on the internal display.
- The external AOC panel is **driven off the dGPU**. Effects on that output
  wake nothing extra — the card is already awake driving it — so Desktop Mode
  is where the expensive style belongs.

---

## 9. QML gotchas specific to this design

Paid for already; don't rediscover them.

| Want | Do |
|---|---|
| gradient border | Two stacked `Rectangle`s — outer has the `gradient`, inner is inset by the rim width. Qt borders are solid-colour only. |
| inset shadow | A child `Rectangle`, or an inverted gradient. `InnerShadow` exists in Qt5Compat but costs a full pass. |
| drop shadow | `MultiEffect { shadowEnabled: true; shadowBlur; shadowVerticalOffset }` — Qt 6 native, no Qt5Compat import. |
| glow | Duplicated `Rectangle` + `MultiEffect` blur beneath. There is no `Glow` in Qt 6. |
| rounded clip | `layer.effect: OpacityMask`. `clip: true` does not respect `radius`. |
| angled / chamfered shape | `QtQuick.Shapes.Shape` with `Shape.preferredRendererType: Shape.CurveRenderer`. |
| `cubic-bezier(a,b,c,d)` | `easing.type: Easing.Bezier; easing.bezierCurve: [a,b,c,d,1,1]`. |
| staggered entrance | `SequentialAnimation { PauseAnimation { duration: index * step } ... }`. |
| letter spacing | `font.letterSpacing` is **pixels**, not em. |

---

## 10. Adding something new

**A new component:**

1. Decide its role from §1.1 — pressed, read, or listed. The role brings its
   fill, radius, edge and lighting with it in all three styles at once.
2. Build it with `Surface`. If you find yourself writing `if (Style.isVitreous)`
   inside a widget, stop — the branch belongs in `Surface.qml` or in a token.
3. Take every number from `Theme` / `Style`, added as a meaning.
4. Solid accent needs a reason. Tint first.
5. `MouseArea`, not `TapHandler`.

**A new style:**

1. Add a token set to `Style.qml`. If the style needs a property no other style
   has, add it to all three with a neutral default.
2. Add its branch to `Surface.qml`, `Frost.qml`, `Glow.qml`. If it needs a
   fourth primitive, it is probably a layout change wearing a style costume —
   re-read §1.
3. Place it in the cost ordering in the table at the top of this document, and
   decide what it degrades to on battery.
4. Verify it against the brightest wallpaper on the machine with no scrim
   (§2.1). If it needs the background dimmed, it isn't finished.
