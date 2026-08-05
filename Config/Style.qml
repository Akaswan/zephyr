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

    // The same three, as the keys Settings.styleTweaks is namespaced by. Indexed by
    // variant, so the Style page can name the style it is editing without a lookup
    // table of its own.
    readonly property var variantKeys: ["architectural", "vitreous", "atmospheric"]

    // Re-alpha a palette colour. Theme has the same helper, but Style cannot
    // import Theme -- Theme imports Style -- and every token set below needs it
    // on nearly every line.
    function a(c: color, v: real): color {
        return Qt.rgba(c.r, c.g, c.b, v);
    }

    // The same, with the style's user density multiplier folded in. Every fill token
    // that is not literally `transparent` goes through this, which is what lets the
    // Style page's one opacity slider reach all of them at once. Clamped: 1.0 is the
    // legal ceiling for an alpha, and a floor keeps a slider at its minimum from
    // producing a surface that is not there.
    function ad(c: color, v: real, k: real): color {
        return root.a(c, Math.max(0.02, Math.min(1, v * k)));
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

    // The token set for the *selected* variant, degrade ignored. Only the Style page
    // reads this, and it has to: the tweak sliders edit the style you picked, not the
    // one Laptop Mode swapped you down to, or unplugging the charger would silently
    // repoint every control on the page at a different style's values.
    readonly property QtObject selected: [root.architectural, root.vitreous, root.atmospheric][root.variant]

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

        // ---- user tweaks (Settings -> Style page) ------------------------
        // Every one of these reads through Settings.tweak with the design's own
        // number as the fallback, which means two things: an untouched install
        // renders exactly what DESIGN.md specifies, and the Style page can put its
        // sliders in the right place by reading these tokens back rather than by
        // keeping a second copy of the defaults.
        //
        // These are multipliers, not replacements. A tweak scales the whole set at
        // once so the *relationships* the style is built on survive -- a card stays
        // lighter than its panel at any density, which a per-role opacity slider
        // would let the user break in one drag.
        readonly property real dens: Settings.tweak("architectural", "opacity", 1.00)
        readonly property real hairK: Settings.tweak("architectural", "rim", 1.00)
        readonly property real motionK: Settings.tweak("architectural", "motion", 1.00)
        readonly property real hoverK: Settings.tweak("architectural", "hover", 1.00)

        // Fill, per role. `*Bottom` is only read when `graded` is true, but
        // every style declares it -- DESIGN.md §10: a property one style needs
        // gets a neutral default in all of them.
        //
        // The three `transparent` tokens stay literal rather than going through
        // `ad`: re-alphaing transparent yields transparent *black*, so a density
        // slider applied to them would paint in a fill that is meant not to exist.
        readonly property color panelTop: root.ad(Colors.surfaceVariant, 0.96, dens)
        readonly property color panelBottom: panelTop
        readonly property color cardTop: root.ad(Colors.surface, 0.94, dens)
        readonly property color cardBottom: cardTop
        readonly property color controlTop: "transparent"      // the border *is* the control
        readonly property color controlBottom: "transparent"
        readonly property color wellFill: root.ad(Colors.surfaceVariant, 0.30, dens)
        readonly property color rowFill: "transparent"

        // Edges. A rim alpha of 0 means the style draws no border at all -- which is
        // why the Style page's hairline slider has a floor and cannot reach it: in
        // this style the border *is* the control, and at zero the controls are gone.
        readonly property real rimPanel: Math.min(1, 1.00 * hairK)
        readonly property real rimCard: Math.min(1, 1.00 * hairK)
        readonly property real rimControl: Math.min(1, 1.00 * hairK)
        readonly property real rimWell: Math.min(1, 0.55 * hairK)
        readonly property real rimRow: 0.00                    // hairline *between* rows instead

        readonly property bool graded: false
        readonly property bool frost: false
        readonly property bool glow: false
        readonly property bool spine: Settings.tweak("architectural", "spine", true)          // the signature: DESIGN.md §4
        readonly property bool rowHairline: Settings.tweak("architectural", "rowHairline", true)

        readonly property real radiusScale: Settings.tweak("architectural", "radius", 0.75)
        readonly property real capsTracking: 0.9               // runs wider

        // State
        readonly property real hoverFill: 0.12 * hoverK        // outline @ 12%
        readonly property real pressFill: 0.20                 // outline @ 20%
        readonly property real pressDepth: 1.00                // no scale change
        readonly property real pressDepthChip: 1.00
        readonly property real onFill: 0.14                    // primary @ 14% + a 1px primary border
        readonly property bool onIsSolid: false
        readonly property bool onLabelAccent: true             // DESIGN.md §4: "+ primary label"
        readonly property real onRim: 1.00
        readonly property real focusRim: Settings.tweak("architectural", "focus", 2.00)       // 2px primary, inset
        readonly property real unavailable: 0.38

        // Motion: short and mechanical. Nothing overshoots, nothing settles.
        // Scaled by one multiplier rather than exposed individually -- the ratios
        // between enter, exit and state are the style's character, and a page that
        // let you set six durations would mostly let you destroy it.
        readonly property int animEnter: Math.round(140 * motionK)
        readonly property int animExit: Math.round(120 * motionK)
        readonly property int animState: Math.round(120 * motionK)
        readonly property int animPress: Math.round(90 * motionK)
        readonly property int animExpand: Math.round(160 * motionK)
        readonly property int animMeter: Math.round(240 * motionK)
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

        // See the architectural block for what these are and why they are
        // multipliers. Frost is tweakable here and in Atmospheric only, because
        // those are the two styles that ask for a frost sample at all.
        readonly property real dens: Settings.tweak("vitreous", "opacity", 1.00)
        readonly property real motionK: Settings.tweak("vitreous", "motion", 1.00)
        readonly property real hoverK: Settings.tweak("vitreous", "hover", 1.00)

        // Read by Widgets/Frost.qml. blur is the MultiEffect's blurMax in px; dim is
        // fed to its brightness as a negative, since frost darkens and a "dim" that
        // brightened at higher numbers would be a slider that lies.
        readonly property int frostBlur: Settings.tweak("vitreous", "frostBlur", 32)
        readonly property real frostDim: Settings.tweak("vitreous", "frostDim", 0.12)

        readonly property color panelTop: root.ad(Colors.surfaceContainer, 0.62, dens)
        readonly property color panelBottom: panelTop
        readonly property color cardTop: root.ad(Colors.surfaceVariant, 0.46, dens)
        readonly property color cardBottom: cardTop
        readonly property color controlTop: root.ad(Colors.surfaceContainerHigh, 0.55, dens)
        readonly property color controlBottom: controlTop
        readonly property color wellFill: root.ad(Colors.surfaceVariant, 0.62, dens)
        readonly property color rowFill: root.ad(Colors.surfaceContainerHigh, 0.28, dens)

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

        readonly property real radiusScale: Settings.tweak("vitreous", "radius", 1.00)
        readonly property real capsTracking: 0.6

        readonly property real hoverFill: 0.08 * hoverK        // +8% own alpha
        readonly property real pressFill: 0.00
        readonly property real pressDepth: 0.97
        readonly property real pressDepthChip: 0.92
        readonly property real onFill: 1.00                    // solid primary pill
        readonly property bool onIsSolid: true
        readonly property bool onLabelAccent: false            // inverted instead -- see onIsSolid
        readonly property real onRim: 0.00
        readonly property real focusRim: Settings.tweak("vitreous", "focus", 1.50)
        readonly property real unavailable: 0.34

        // Soft, with a settle. The style where motion is allowed to be felt.
        readonly property int animEnter: Math.round(560 * motionK)
        readonly property int animExit: Math.round(240 * motionK)
        readonly property int animState: Math.round(200 * motionK)
        readonly property int animPress: Math.round(120 * motionK)
        readonly property int animExpand: Math.round(220 * motionK)
        readonly property int animMeter: Math.round(300 * motionK)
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

        // See the architectural block for what these are and why they are
        // multipliers.
        readonly property real dens: Settings.tweak("atmospheric", "opacity", 1.00)
        readonly property real motionK: Settings.tweak("atmospheric", "motion", 1.00)
        readonly property real hoverK: Settings.tweak("atmospheric", "hover", 1.00)
        readonly property real glowK: Settings.tweak("atmospheric", "glow", 1.00)

        // How much of the top-to-bottom alpha falloff to keep. 1.0 is the design's
        // own drop; 0 flattens every gradient to its top stop, which is the closest
        // this style comes to Vitreous without leaving it. Not a rim substitute --
        // at 0 the surfaces still have no border, they just stop being lit from
        // above.
        readonly property real gradeK: Settings.tweak("atmospheric", "grade", 1.00)

        // Read by Widgets/Frost.qml -- see the vitreous block.
        readonly property int frostBlur: Settings.tweak("atmospheric", "frostBlur", 32)
        readonly property real frostDim: Settings.tweak("atmospheric", "frostDim", 0.12)

        readonly property color panelTop: root.ad(Colors.surfaceContainer, 0.86, dens)
        readonly property color panelBottom: root.ad(Colors.surfaceVariant, 0.86 - 0.16 * gradeK, dens)
        readonly property color cardTop: root.ad(Colors.surfaceContainer, 0.70, dens)
        readonly property color cardBottom: root.ad(Colors.surfaceContainer, 0.70 - 0.18 * gradeK, dens)
        readonly property color controlTop: root.ad(Colors.surfaceContainerHigh, 0.62, dens)
        readonly property color controlBottom: root.ad(Colors.surfaceContainerHigh, 0.62 - 0.18 * gradeK, dens)

        // A well is flat and slightly denser than the control next to it. Get
        // this backwards -- a lit well, a flat control -- and the whole panel
        // reads as inert (DESIGN.md §6, "Affordance without edges"). Which is why
        // the grade multiplier does not reach these two: a well being flat is the
        // design, not a falloff of zero.
        readonly property color wellFill: root.ad(Colors.surfaceVariant, 0.74, dens)
        readonly property color rowFill: root.ad(Colors.surfaceText, 0.05, dens)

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

        readonly property real radiusScale: Settings.tweak("atmospheric", "radius", 1.35)
        readonly property real capsTracking: 0.5

        // DESIGN.md fixes `on` and `press` for this style and leaves hover and
        // focus open. Filled in here as the only answers consistent with §2.6
        // (all six states distinguishable) and §6 (no borders): hover lifts the
        // fill the way Vitreous does, focus is the glow at full strength with a
        // faint accent tint under it.
        readonly property real hoverFill: 0.08 * hoverK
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
        // One multiplier over all three, for the reason the motion durations get one:
        // hover-hint < state < focus is the ordering the style reads by, and three
        // independent sliders would let it invert for no gain.
        readonly property real glowOn: Math.min(1, 0.50 * glowK)
        readonly property real glowHover: Math.min(1, 0.10 * glowK)
        readonly property real glowFocus: Math.min(1, 0.45 * glowK)

        // Reach, in px. blurMax is the ceiling; spread is what a small control gets
        // instead, so a bar pill's halo stays inside the gap to its neighbour
        // (Widgets/Glow.qml). One tweak drives both: they are the same distance
        // described twice, and Glow already takes the min of them.
        readonly property int glowSpread: Settings.tweak("atmospheric", "glowReach", 20)
        readonly property int glowBlurMax: glowSpread

        // Dissolves rather than travels, but snappy -- not glacial.
        readonly property int animEnter: Math.round(380 * motionK)
        readonly property int animExit: Math.round(170 * motionK)
        readonly property int animState: Math.round(120 * motionK)
        readonly property int animPress: Math.round(90 * motionK)
        readonly property int animExpand: Math.round(140 * motionK)
        readonly property int animMeter: Math.round(170 * motionK)
        readonly property string enterMode: "dissolve"         // blur 16->0 + scale 1.03->1 + fade
        readonly property int enterSlide: 0
        readonly property real enterScale: 1.03
        readonly property int easing: Easing.InOutQuad
        readonly property var easingCurve: []
    }

}
