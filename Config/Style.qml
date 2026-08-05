pragma Singleton

import QtQuick
import Quickshell
import qs.Services

// The visual style switch, and the only place the three styles' token sets
// live. See DESIGN.md §1 and §3.
//
// The contract: no widget branches on style. A widget declares a *role*
// (DESIGN.md §1.1) and Widgets/Surface.qml resolves that role against the
// active token set. Adding a fourth style is one token set here plus one
// branch in Surface/Frost/Glow -- not forty call sites.
//
// Deliberately does NOT import Theme. Theme reads Style (for the motion and
// press-depth names), so the dependency has to run one way only; the token sets
// below take colour straight from Colors instead.
Singleton {
    id: root

    // Plain ints rather than a QML enum: `variant` is persisted to JSON by
    // Settings, so the wire format is an int either way, and an int constant
    // cannot be shadowed by a same-named type the way an enum member can.
    readonly property int architecturalVariant: 0
    readonly property int vitreousVariant: 1
    readonly property int atmosphericVariant: 2

    readonly property var variantNames: ["Architectural", "Vitreous", "Atmospheric"]

    // Re-alpha a palette colour. Theme has the same helper, but Style cannot
    // import Theme -- Theme imports Style -- and every token set below needs it
    // on nearly every line.
    function a(c: color, v: real): color {
        return Qt.rgba(c.r, c.g, c.b, v);
    }

    // Persisted by Settings (SPEC §4.17). Atmospheric is the default for this
    // build: it is the style being designed, and DESIGN.md's cost ordering
    // makes it the one that needs looking at to be judged.
    readonly property int variant: Settings.styleVariant

    // ---- the degrade path (DESIGN.md §8) --------------------------------
    // Steps Atmospheric down to Vitreous in Laptop Mode. Unlike everything
    // hardware-facing (SPEC §2's "offers, never silently does"), this one *is*
    // automatic and unannounced: it is purely cosmetic, instantly reversible,
    // and a toast for a visual downgrade would be noisier than the downgrade.
    //
    // Default off for now, not on as DESIGN.md §8 specifies, for one reason:
    // Atmospheric is the style currently being designed, and defaulting the
    // degrade on means the machine spends most of its life showing Vitreous
    // instead. Flip it in Settings -> Style once Atmospheric is settled.
    readonly property bool degradeOnBattery: Settings.degradeOnBattery

    readonly property int effective: (root.degradeOnBattery && Mode.current === "laptop" && root.variant === root.atmosphericVariant) ? root.vitreousVariant : root.variant

    readonly property bool isArchitectural: root.effective === root.architecturalVariant
    readonly property bool isVitreous: root.effective === root.vitreousVariant
    readonly property bool isAtmospheric: root.effective === root.atmosphericVariant

    // Resolved from `effective`, not from `variant` -- the degrade has to reach
    // the tokens, or it changes nothing.
    readonly property QtObject t: [root.architectural, root.vitreous, root.atmospheric][root.effective]

    // Where a solid-accent `on` state puts its label. §2.6: `on` tints, it
    // doesn't slab, and solid accent is spent in four places only -- so only
    // Vitreous ever needs the inverted text colour.
    readonly property color onText: root.t.onIsSolid ? Colors.primaryText : Colors.primary

    // ---- Architectural --------------------------------------------------
    // Structure carries the design. Near-opaque panes, hairlines, no blur, no
    // glow. The floor style: it costs nothing, it is legible over any
    // wallpaper unaided, and it never degrades because there is nowhere below
    // it to go.
    readonly property QtObject architectural: QtObject {
        readonly property string name: "Architectural"

        // Fill, per role. `*Bottom` is only read when `graded` is true, but
        // every style declares it -- DESIGN.md §10: a property one style needs
        // gets a neutral default in all of them.
        readonly property color panelTop: root.a(Colors.surfaceVariant, 0.96)
        readonly property color panelBottom: panelTop
        readonly property color cardTop: root.a(Colors.surface, 0.94)
        readonly property color cardBottom: cardTop
        readonly property color controlTop: "transparent"      // the border *is* the control
        readonly property color controlBottom: "transparent"
        readonly property color wellFill: root.a(Colors.surfaceVariant, 0.30)
        readonly property color rowFill: "transparent"

        // Edges. A rim alpha of 0 means the style draws no border at all.
        readonly property real rimPanel: 1.00
        readonly property real rimCard: 1.00
        readonly property real rimControl: 1.00
        readonly property real rimWell: 0.55
        readonly property real rimRow: 0.00                    // hairline *between* rows instead

        readonly property bool graded: false
        readonly property bool frost: false
        readonly property bool glow: false
        readonly property bool spine: true                     // the signature: DESIGN.md §4
        readonly property bool rowHairline: true

        readonly property real radiusScale: 0.75
        readonly property real capsTracking: 0.9               // runs wider

        // State
        readonly property real hoverFill: 0.12                 // outline @ 12%
        readonly property real pressFill: 0.20                 // outline @ 20%
        readonly property real pressDepth: 1.00                // no scale change
        readonly property real pressDepthChip: 1.00
        readonly property real onFill: 0.14                    // primary @ 14% + a 1px primary border
        readonly property bool onIsSolid: false
        readonly property bool onLabelAccent: true             // DESIGN.md §4: "+ primary label"
        readonly property real onRim: 1.00
        readonly property real focusRim: 2.00                  // 2px primary, inset
        readonly property real unavailable: 0.38

        // Motion: short and mechanical. Nothing overshoots, nothing settles.
        readonly property int animEnter: 140
        readonly property int animExit: 120
        readonly property int animState: 120
        readonly property int animPress: 90
        readonly property int animExpand: 160
        readonly property int animMeter: 240
        readonly property string enterMode: "slide"            // 8-10px on one axis, then stop
        readonly property int enterSlide: 9
        readonly property real enterScale: 1.0
        readonly property int easing: Easing.Bezier
        readonly property var easingCurve: [0.2, 0, 0, 1, 1, 1]
    }

    // ---- Vitreous -------------------------------------------------------
    // Frosted glass. Translucent, softly rimmed, filled accents. Simulated
    // frost, because niri does not blur behind a layer surface -- see
    // Widgets/Frost.qml for how, and DESIGN.md §5 for why that is honest.
    readonly property QtObject vitreous: QtObject {
        readonly property string name: "Vitreous"

        readonly property color panelTop: root.a(Colors.surfaceContainer, 0.62)
        readonly property color panelBottom: panelTop
        readonly property color cardTop: root.a(Colors.surfaceVariant, 0.46)
        readonly property color cardBottom: cardTop
        readonly property color controlTop: root.a(Colors.surfaceContainerHigh, 0.55)
        readonly property color controlBottom: controlTop
        readonly property color wellFill: root.a(Colors.surfaceVariant, 0.62)
        readonly property color rowFill: root.a(Colors.surfaceContainerHigh, 0.28)

        // blurBorderOpacity, a real Settings value rather than a constant. In
        // light mode the rim switches source colour (see Colors.rim) because an
        // outline-coloured hairline vanishes against a light surface.
        readonly property real rimPanel: Settings.blurBorderOpacity
        readonly property real rimCard: Settings.blurBorderOpacity * 0.8
        readonly property real rimControl: 0.00                // none at rest
        readonly property real rimWell: 0.00
        readonly property real rimRow: 0.00

        readonly property bool graded: false
        readonly property bool frost: true
        readonly property bool glow: false
        readonly property bool spine: false
        readonly property bool rowHairline: false

        readonly property real radiusScale: 1.00
        readonly property real capsTracking: 0.6

        readonly property real hoverFill: 0.08                 // +8% own alpha
        readonly property real pressFill: 0.00
        readonly property real pressDepth: 0.97
        readonly property real pressDepthChip: 0.92
        readonly property real onFill: 1.00                    // solid primary pill
        readonly property bool onIsSolid: true
        readonly property bool onLabelAccent: false            // inverted instead -- see onIsSolid
        readonly property real onRim: 0.00
        readonly property real focusRim: 1.50
        readonly property real unavailable: 0.34

        // Soft, with a settle. The style where motion is allowed to be felt.
        readonly property int animEnter: 560
        readonly property int animExit: 240
        readonly property int animState: 200
        readonly property int animPress: 120
        readonly property int animExpand: 220
        readonly property int animMeter: 300
        readonly property string enterMode: "float"            // fade + 14px float
        readonly property int enterSlide: 14
        readonly property real enterScale: 1.0
        readonly property int easing: Easing.OutCubic
        readonly property var easingCurve: []
    }

    // ---- Atmospheric ----------------------------------------------------
    // Diffused light. No borders exist anywhere; an edge is a gradient
    // falloff, state is carried by glow, transitions dissolve rather than
    // travel. DESIGN.md §6.
    //
    // Because the background is off-limits (§2.1) and there is no rim to define
    // an edge, these fills are DENSER than Vitreous, not lighter -- the
    // opposite of the instinct, and the thing to get right first.
    readonly property QtObject atmospheric: QtObject {
        readonly property string name: "Atmospheric"

        readonly property color panelTop: root.a(Colors.surfaceContainer, 0.86)
        readonly property color panelBottom: root.a(Colors.surfaceVariant, 0.70)
        readonly property color cardTop: root.a(Colors.surfaceContainer, 0.70)
        readonly property color cardBottom: root.a(Colors.surfaceContainer, 0.52)
        readonly property color controlTop: root.a(Colors.surfaceContainerHigh, 0.62)
        readonly property color controlBottom: root.a(Colors.surfaceContainerHigh, 0.44)

        // A well is flat and slightly denser than the control next to it. Get
        // this backwards -- a lit well, a flat control -- and the whole panel
        // reads as inert (DESIGN.md §6, "Affordance without edges").
        readonly property color wellFill: root.a(Colors.surfaceVariant, 0.74)
        readonly property color rowFill: root.a(Colors.surfaceText, 0.05)

        // No borders. Anywhere. This is the style's defining constraint, not a
        // tuning value -- do not put a rim back to solve a legibility problem
        // that belongs to the fill.
        readonly property real rimPanel: 0.00
        readonly property real rimCard: 0.00
        readonly property real rimControl: 0.00
        readonly property real rimWell: 0.00
        readonly property real rimRow: 0.00

        readonly property bool graded: true
        readonly property bool frost: true
        readonly property bool glow: true
        readonly property bool spine: false
        readonly property bool rowHairline: false

        readonly property real radiusScale: 1.35
        readonly property real capsTracking: 0.5

        // DESIGN.md fixes `on` and `press` for this style and leaves hover and
        // focus open. Filled in here as the only answers consistent with §2.6
        // (all six states distinguishable) and §6 (no borders): hover lifts the
        // fill the way Vitreous does, focus is the glow at full strength with a
        // faint accent tint under it.
        readonly property real hoverFill: 0.08
        readonly property real pressFill: 0.00
        readonly property real pressDepth: 0.98
        readonly property real pressDepthChip: 0.95
        readonly property real onFill: 0.26                    // primary @ 26% + glow
        readonly property bool onIsSolid: false

        // The label stays the text colour. Accent-on-accent-tint is what an accent label lands on in
        // this style, and it measured as unreadable on the first pass -- the glow is already carrying
        // the state, so the label does not have to.
        readonly property bool onLabelAccent: false
        readonly property real onRim: 0.00
        readonly property real focusRim: 0.00                  // a glow, not a rim
        readonly property real focusFill: 0.14
        readonly property real unavailable: 0.34

        // Glow strengths, by what the glow means. These were once far lower, back when the
        // halo was clipped at the blur's texture edge and arrived as a hard-edged slab
        // rather than a falloff: a slab that size reads as three connected radios setting
        // the card on fire, so the only way to make it bearable was to make it faint. With
        // the falloff intact the halo carries its own separation -- neighbours no longer
        // merge, because the tail has gone transparent by the time it reaches them -- and
        // these can sit near DESIGN.md §6's specified 0.32 for `on`.
        readonly property real glowOn: 0.50
        readonly property real glowHover: 0.10
        readonly property real glowFocus: 0.45

        // Reach, in px. blurMax is the ceiling; spread is what a small control gets
        // instead, so a bar pill's halo stays inside the gap to its neighbour
        // (Widgets/Glow.qml).
        readonly property int glowSpread: 20
        readonly property int glowBlurMax: 20

        // Dissolves rather than travels, but snappy -- not glacial.
        readonly property int animEnter: 380
        readonly property int animExit: 170
        readonly property int animState: 120
        readonly property int animPress: 90
        readonly property int animExpand: 140
        readonly property int animMeter: 170
        readonly property string enterMode: "dissolve"         // blur 16->0 + scale 1.03->1 + fade
        readonly property int enterSlide: 0
        readonly property real enterScale: 1.03
        readonly property int easing: Easing.InOutQuad
        readonly property var easingCurve: []
    }

}
