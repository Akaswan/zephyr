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

    // Move a colour one step along the elevation ladder, keeping its alpha. Positive
    // `k` is *raised* (nearer the viewer), negative is *recessed* -- which means
    // lighter/darker in dark mode and the reverse in light mode, matching how
    // Material's own container ladder inverts.
    //
    // This exists because the palette cannot be trusted to supply a ladder. A
    // generated palette routinely emits `surface`, `surface_dim` and `background` as
    // the *same* colour and `surface_container_high` equal to `surface_container`,
    // and `surface_variant` is often absent entirely (Colors.qml aliases it to
    // container-high). A recipe that separates Panel from Card by naming two
    // different palette roles then separates them by nothing at all: alpha-compositing
    // one over the other with the same source colour returns the colour underneath.
    // Deriving the steps arithmetically off one base guarantees the separation
    // regardless of how flat the palette is.
    function shade(c: color, k: real): color {
        const toward = ((k >= 0) === Colors.dark) ? 1.0 : 0.0;
        const m = Math.max(0, Math.min(1, Math.abs(k)));
        return Qt.rgba(c.r + (toward - c.r) * m, c.g + (toward - c.g) * m, c.b + (toward - c.b) * m, c.a);
    }

    // Scale a colour down until it is dark enough to build a ladder on top of, and the
    // companion to `shade` above: that one guarantees the steps exist, this one
    // guarantees there is room above the bottom rung for them.
    //
    // palette-gen derives the container roles from the wallpaper, and a bright wallpaper
    // produces a *dark-mode* container that is not dark. This machine's is `#444d5d` --
    // roughly twice the luminance of the first-run fallback `#242739`. A style whose
    // roles all step upward from that anchor lands its raised ones in mid-grey, and a bar
    // pill is the worst case of it: a Control alpha-composited straight onto the
    // wallpaper with no panel behind it, ending up *lighter* than the wallpaper it sits
    // on and holding `#d7dbe3` text at 3.7:1.
    //
    // Hue is preserved -- this scales the channels rather than mixing toward black, so a
    // wallpaper-tinted palette stays tinted. `darkness` is a continuous user-facing amount:
    // 0 leaves the palette untouched and 1 makes its ground black. Unlike the old luminance
    // ceiling, every value has an effect even when a generated palette starts out very dark.
    // Light mode is left alone entirely: its light palette is the intended ground.
    function ground(c: color, darkness: real): color {
        if (!Colors.dark)
            return c;
        return root.shade(c, -Math.max(0, Math.min(1, darkness)));
    }

    // `darkness` was the first version of the control, where it represented a luminance
    // ceiling. Keep it as a fallback so a setting saved before the continuous slider existed
    // does not turn almost black after an update. New changes write `darkTint`; Reset clears
    // both keys with the rest of the selected style's tweaks.
    function darkTint(style: string): real {
        const oldValue = Settings.tweak(style, "darkness", 0.88);
        const value = Settings.tweak(style, "darkTint", oldValue * (0.60 / 0.88));
        return Math.max(0, Math.min(1, value));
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
    // and the two ground values below read this, and they have to: the tweak sliders
    // edit the style you picked, not the one Laptop Mode swapped you down to, or
    // unplugging the charger would silently repoint every control on the page at a
    // different style's values.
    readonly property QtObject selected: [root.architectural, root.vitreous, root.atmospheric][root.variant]

    // ---- the dark tint, on its way out of the shell ----------------------
    // `darkTint` used to stop here, and that is what made the desktop come apart when
    // it moved: the shell darkened and every application stayed exactly where it was.
    // Services/Theming.qml hands these two to bin/zephyr-theme, which applies the same
    // transform to the palette the templates see (never to the palette on disk -- the
    // shell reads that one and would tint it twice).
    //
    // `groundLift` is the half that keeps this honest. A tint of 0.62 puts the shell's
    // *ground* near black, but its surfaces are translucent, so what is actually on
    // screen is well above that; an application window is opaque and would land on the
    // ground itself, ending up far darker than the shell it is supposed to match. The
    // lift is per style, because how far a style's cards sit above their ground is a
    // property of that style and of nothing else.
    //
    // Read off `selected`, not `effective`: a battery-triggered degrade is instant and
    // reversible, and re-rendering every application's theme on a power event is not.
    readonly property real groundTint: root.darkTint(root.variantKeys[root.variant])
    readonly property real groundLift: root.selected.groundLift ?? 0

    // `groundLift` is a guess, and it was measurably the wrong one -- it moved the whole
    // ladder by one flat amount, and it moved it with a transform that amplifies chroma
    // where `shade` compresses it, so applications came out navy and flat next to a shell
    // that reads neutral and layered. So hand over the real thing instead: the four fills
    // Widgets/Surface.qml composites, alpha and all, plus the frost dim that says what is
    // behind the panel. bin/zephyr-theme stacks them exactly as the scene graph does and
    // builds every application's ground out of the result. The lift stays for a bare CLI
    // run, where there is no shell to ask.
    //
    // `selected`, not `effective`, for the same reason as the two above.
    readonly property var groundFills: [root.hex(root.selected.panelTop), root.hex(root.selected.cardTop), root.hex(root.selected.wellFill), root.hex(root.selected.controlTop)]

    // Negative means "this style draws no frost", which is Architectural -- its panels are
    // all but opaque and sit on the palette's own ground rather than on blurred wallpaper.
    readonly property real groundFrost: root.selected.frost ? (root.selected.frostDim ?? 0.12) : -1

    // #aarrggbb, which is what a QML colour with an alpha stringifies to anyway -- spelled
    // out because `toString()` drops the alpha pair on an opaque colour and the receiving
    // end would then have to guess which of the two shapes it was handed.
    function hex(c: color): string {
        const pair = v => Math.round(Math.max(0, Math.min(1, v)) * 255).toString(16).padStart(2, "0");
        return "#" + pair(c.a) + pair(c.r) + pair(c.g) + pair(c.b);
    }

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

        // In dark mode, palette-generated surfaces are darkened by this amount before their
        // alpha is applied. This is deliberately independent from density: a darker tint
        // improves the ground beneath text without making the surface more opaque.
        readonly property real darkK: root.darkTint("architectural")
        readonly property color panelGround: root.ground(Colors.surfaceVariant, darkK)
        readonly property color cardGround: root.ground(Colors.surface, darkK)

        // See root.groundLift. Architectural's surfaces are all but opaque (0.96 panel,
        // 0.94 card), so what an application matches is the ground colour itself.
        readonly property real groundLift: 0.00

        // Fill, per role. `*Bottom` is only read when `graded` is true, but
        // every style declares it -- DESIGN.md §10: a property one style needs
        // gets a neutral default in all of them.
        //
        // The three `transparent` tokens stay literal rather than going through
        // `ad`: re-alphaing transparent yields transparent *black*, so a density
        // slider applied to them would paint in a fill that is meant not to exist.
        readonly property color panelTop: root.ad(panelGround, 0.96, dens)
        readonly property color panelBottom: panelTop
        readonly property color cardTop: root.ad(cardGround, 0.94, dens)
        readonly property color cardBottom: cardTop
        readonly property color controlTop: "transparent"      // the border *is* the control
        readonly property color controlBottom: "transparent"
        readonly property color wellFill: root.ad(panelGround, 0.30, dens)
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

        // See Architectural's darkK. Glass still shows the wallpaper through its alpha;
        // this only gives that glass a darker palette-tinted ground to start from.
        readonly property real darkK: root.darkTint("vitreous")
        readonly property color panelGround: root.ground(Colors.surfaceContainer, darkK)
        readonly property color cardGround: root.ground(Colors.surfaceVariant, darkK)
        readonly property color controlGround: root.ground(Colors.surfaceContainerHigh, darkK)

        // See root.groundLift. A 0.46 card shows more wallpaper than it hides, so the
        // colour this style reads as sits well above the ground the tint produced.
        readonly property real groundLift: 0.07

        // Read by Widgets/Frost.qml. blur is the MultiEffect's blurMax in px; dim is
        // fed to its brightness as a negative, since frost darkens and a "dim" that
        // brightened at higher numbers would be a slider that lies.
        readonly property int frostBlur: Settings.tweak("vitreous", "frostBlur", 32)
        readonly property real frostDim: Settings.tweak("vitreous", "frostDim", 0.12)

        readonly property color panelTop: root.ad(panelGround, 0.62, dens)
        readonly property color panelBottom: panelTop
        readonly property color cardTop: root.ad(cardGround, 0.46, dens)
        readonly property color cardBottom: cardTop
        readonly property color controlTop: root.ad(controlGround, 0.55, dens)
        readonly property color controlBottom: controlTop
        readonly property color wellFill: root.ad(cardGround, 0.62, dens)
        readonly property color rowFill: root.ad(controlGround, 0.28, dens)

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

        // Same dark-mode grounding as the other styles. The default is a 60% channel
        // reduction, close to the prior ground on the bright palette this was built against.
        readonly property real darkK: root.darkTint("atmospheric")

        // How much of the top-to-bottom alpha falloff to keep. 1.0 is the design's
        // own drop; 0 flattens every gradient to its top stop, which is the closest
        // this style comes to Vitreous without leaving it. Not a rim substitute --
        // at 0 the surfaces still have no border, they just stop being lit from
        // above.
        readonly property real gradeK: Settings.tweak("atmospheric", "grade", 1.00)

        // How far apart the five roles sit on the elevation ladder below. The one
        // number that answers "I cannot tell a card from the panel it is in": at 0
        // every role collapses onto the same base colour and only the grade and the
        // glow are left to separate anything, which is what the style looked like
        // when it named palette roles instead of deriving them. Scales all four
        // steps together, for the same reason the motion and glow multipliers do --
        // panel < card < control and well below all three is the ordering the style
        // is read by, and per-role separation sliders let one drag invert it.
        readonly property real sepK: Settings.tweak("atmospheric", "separation", 1.00)

        // Read by Widgets/Frost.qml -- see the vitreous block.
        readonly property int frostBlur: Settings.tweak("atmospheric", "frostBlur", 32)
        readonly property real frostDim: Settings.tweak("atmospheric", "frostDim", 0.12)

        // One base colour, four derived steps -- see root.shade for why this is not
        // four palette roles. Alpha still carries the density and the grade; the
        // ladder carries the separation. Those two jobs were conflated before, and
        // "denser" cannot separate a surface from a surface of its own colour.
        //
        // Because the step now does the separating, these alphas sit BELOW where the
        // style started rather than above: the first pass at this bought its contrast
        // by driving every surface toward opaque, which is exactly the frosted-glass
        // translucency this style is for. Separation and translucency are only in
        // tension while separation is being paid for in alpha. They still stay denser
        // than Vitreous' (DESIGN.md §6, and the reason is still that there is no rim),
        // and the well is still the densest of them.
        // Through `root.ground` rather than straight off the palette -- see that function
        // for the whole reason, which is that a bright wallpaper hands back a dark-mode
        // container light enough that everything stepping up from it lands in mid-grey.
        // The darkness setting changes the ground rather than its alpha, so the frosted-glass
        // translucency is untouched. That
        // matters: the fix for "I cannot read the bar" is a darker fill, never a denser
        // one, and the two get confused every time.
        readonly property color base: root.ground(Colors.surfaceContainer, darkK)

        // See root.groundLift: the card's own step off `base` (below), plus roughly what
        // a 0.58 alpha lets back through. Tracks `sepK`, because a user who spreads this
        // style's ladder moves its cards up with it and the applications have to follow.
        readonly property real groundLift: 0.10 * sepK + 0.04

        readonly property color panelTop: root.ad(root.shade(base, -0.05 * sepK), 0.76, dens)
        readonly property color panelBottom: root.ad(root.shade(base, -0.12 * sepK), 0.76 - 0.14 * gradeK, dens)
        readonly property color cardTop: root.ad(root.shade(base, 0.10 * sepK), 0.58, dens)
        readonly property color cardBottom: root.ad(root.shade(base, 0.10 * sepK), 0.58 - 0.13 * gradeK, dens)

        // 0.20, not the 0.30 this started at. A step is a fraction of the headroom
        // *above* the ground, so lowering the ground already widens every step in
        // absolute terms -- keeping 0.30 on top of that put the raised role right back
        // where it was. Control still takes the biggest step of the four and so still
        // reads as the thing nearest you.
        readonly property color controlTop: root.ad(root.shade(base, 0.20 * sepK), 0.58, dens)
        readonly property color controlBottom: root.ad(root.shade(base, 0.20 * sepK), 0.58 - 0.13 * gradeK, dens)

        // A well is flat and denser than the control next to it, and it goes UP the
        // ladder like everything else -- recessed here does not mean darker.
        //
        // This is the one that took three tries. Separating a well by density alone
        // left a groove's unfilled track at the colour of the card holding it, so the
        // accent fill was the only visible part of a slider. Separating it downward
        // fixed that and produced the opposite complaint, correctly: in a dark glass
        // style every layer stacks by *adding* light, so a surface that subtracts it
        // reads as a smudge or a hole punched through the glass rather than as an
        // inset -- and the Hub's System card puts six of them side by side, which is
        // where it looks worst.
        //
        // So the §6 control/well pair separates on the two channels §6 actually names
        // for it -- the well is flat where the control has a falloff, and denser --
        // plus a shallower step up. The control keeps the biggest step of the four, so
        // it still reads as the thing nearest you. The grade multiplier does not reach
        // this token: flat is the design, not a falloff of zero.
        readonly property color wellFill: root.ad(root.shade(base, 0.15 * sepK), 0.66, dens)
        readonly property color rowFill: root.ad(Colors.surfaceText, 0.07, dens)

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
