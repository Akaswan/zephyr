pragma Singleton

import QtQuick
import Quickshell
import qs.Services

// Everything that does NOT vary by visual style: geometry, spacing, the type
// scale, colour roles, and the base durations. See DESIGN.md §2.
//
// The split from Style.qml is the whole point of the architecture. If a value
// belongs here, changing the style must not move it; if changing the style has
// to move it, it belongs in Style.qml. A geometry value that leaked into a
// style token shows up immediately as a control that shifts position when you
// switch styles (DESIGN.md §3.3).
//
// Nothing here is a literal colour. Colour comes from the theme engine
// (Services/Colors.qml), geometry from niri's own config, so editing either
// restyles the shell in place with no restart.
Singleton {
    id: root

    // ---- bar shell ------------------------------------------------------
    readonly property string barPosition: Settings.barPosition

    readonly property int barItemHeight: 28
    readonly property int barGap: NiriConfig.gaps
    readonly property int barSideInset: NiriConfig.gaps

    // niri lays windows out below the exclusive zone and then adds its own
    // `gaps` on top. Stopping the zone one gap short of the bar's bottom edge
    // is what makes the space above and below it come out equal.
    readonly property int barExclusive: barGap + barItemHeight

    // A few px of surface past the reserved zone so a pressed item is not
    // clipped, and so Atmospheric's glow has somewhere to bleed. Input is
    // masked back to barExclusive in Bar.qml, so those pixels stay
    // click-through.
    readonly property int barSlack: 10
    readonly property int barHeight: barExclusive + barSlack

    // ---- panel geometry -------------------------------------------------
    // Every panel that drops out of the bar opens at the same size, so moving
    // between the Hub, the G14 panel and Notifications doesn't slide the sheet
    // around under the cursor -- only its contents change. DESIGN.md §8: a
    // difference in panel size reads as broken.
    //
    // hubHeight is a floor, not a fixed height: an accordion inside is still
    // allowed to push past it, and a panel whose content falls short hands the
    // slack to whichever card takes fillHeight, where it reads as padding.
    readonly property int panelWidth: 680
    readonly property int panelHeight: 550

    // Settings is a destination rather than a glance surface, so it is the one
    // window that does not share the drop-panel geometry.
    readonly property int settingsWidth: 940
    readonly property int settingsHeight: 660

    readonly property int launcherWidth: 620
    readonly property int launcherMaxHeight: 480

    readonly property int toastWidth: 380

    // ---- spacing (DESIGN.md §2.3) ---------------------------------------
    readonly property int padPanel: 12      // panel edge -> cards; card edge -> content
    readonly property int spaceCard: 10     // between cards, and between blocks in a card
    readonly property int padControl: 9     // a control's edge -> its own content
    readonly property int padWell: 8        // a well's edge -> its own content
    readonly property int gapGroup: 8       // controls packed into one group
    readonly property int gapTight: 6       // items inside a header or a chip

    // ---- radius, by size class not nesting depth ------------------------
    // Derived from niri's own corner-radius so the shell agrees with the
    // windows around it. Styles scale this set by a single multiplier
    // (Style.t.radiusScale); they may not reorder it or special-case a widget.
    readonly property int radiusPanel: NiriConfig.cornerRadius
    readonly property int radiusCard: Math.max(4, radiusPanel - 2)
    readonly property int radiusControl: Math.max(4, radiusPanel - 5)
    readonly property int radiusRow: Math.max(3, radiusPanel - 8)

    // Surface resolves this against a role index; kept here rather than in
    // Surface so the ladder lives with the rest of the geometry.
    // Order matches Surface.Role: Panel, Card, Control, Well, Row.
    function radiusFor(role: int): int {
        return [radiusPanel, radiusCard, radiusControl, radiusControl, radiusRow][role] ?? radiusCard;
    }

    // ---- type (DESIGN.md §2.4) ------------------------------------------
    // Five steps, picked by name. Five, and never a sixth -- the arithmetic
    // that used to be inlined at forty call sites is why three different sizes
    // were all being used for "a subtitle".
    readonly property string fontFamily: "JetBrainsMono Nerd Font Mono"
    readonly property string monoFamily: "JetBrainsMono Nerd Font"

    readonly property int textLarge: 14     // a headline value in a readout
    readonly property int textBody: 12      // a control's own title
    readonly property int textLabel: 11     // card titles, tile labels, row labels
    readonly property int textMeta: 10      // values, subtitles, notes
    readonly property int textMicro: 9      // captions, in-well group headers

    readonly property int iconSize: 13

    // ---- colour roles ---------------------------------------------------
    // Passthrough with intent-carrying names. Widgets read these rather than
    // Colors directly, so the palette source can change (SPEC §4.13's three
    // theme sources) without touching a widget.
    readonly property color fg: Colors.surfaceText
    readonly property color fgDim: Colors.secondary

    // niri's focus ring is the accent everywhere else on the desktop, so it is
    // the accent here too -- read back out of the config rather than taken from
    // the palette directly, so the shell can never disagree with the window
    // borders next to it. Falls through to the palette on a first run, before
    // NiriWrite has produced zephyr.kdl.
    readonly property color accent: NiriConfig.hasAccent ? NiriConfig.accent : Colors.primary
    readonly property color onAccent: Colors.primaryText

    readonly property color primary: Colors.primary
    readonly property color primaryText: Colors.primaryText
    readonly property color outline: Colors.outline

    readonly property color good: Colors.ansi(2, "#a6da95")
    readonly property color warn: Colors.ansi(3, "#eed49f")
    readonly property color bad: Colors.error

    // Re-alpha a palette colour without hardcoding its channels at the call
    // site. Reading the argument inside the binding is what keeps derived
    // tokens live when the palette changes underneath them.
    function alpha(c: color, a: real): color {
        return Qt.rgba(c.r, c.g, c.b, a);
    }

    // Warm, then hot, for any reading with a comfortable range and an
    // uncomfortable one -- a temperature, a fill percentage, a fan against its
    // ceiling. One implementation on purpose: a CPU temperature that reads
    // orange in the system card and plain in the G14 panel makes the reader
    // stop and check whether the two figures disagree.
    function heat(value: real, warnAt: real, badAt: real): color {
        if (value >= badAt)
            return bad;
        if (value >= warnAt)
            return warn;
        return accent;
    }

    // The unfilled part of a read-only gauge -- a stat's ratio bar, a Meter.
    // Deliberately not the Well tone even though a gauge is recessed: these are
    // hairlines drawn *inside* surfaces that are themselves recessed, so they
    // need a scrim that darkens whatever it lands on rather than a tone that
    // matches its own ground and disappears.
    readonly property color gauge: alpha(fgDim, 0.20)

    // One idle fill for every round chip in the shell -- badges, icon buttons,
    // secondary pills -- so an "off" chip looks identical at 20px and at 40px.
    readonly property color badgeIdle: alpha(fgDim, 0.16)

    // ---- press depth by size class --------------------------------------
    // A full-width row is deliberately absent: scaling something that wide
    // reads as a rendering glitch, so rows signal a press by fill instead.
    // The actual values are per-style (Style.t.pressDepth*); these name the
    // size classes that pick between them.
    readonly property real pressDepth: Style.t.pressDepth
    readonly property real pressDepthChip: Style.t.pressDepthChip

    // ---- motion ---------------------------------------------------------
    // Duration carries meaning, so each maps to a kind of change rather than
    // to a widget. Style scales the character (Architectural is short and
    // mechanical, Atmospheric slow and dissolving); these are the names.
    readonly property int animPress: Style.t.animPress
    readonly property int animState: Style.t.animState
    readonly property int animEnter: Style.t.animEnter
    readonly property int animExit: Style.t.animExit
    readonly property int animExpand: Style.t.animExpand
    readonly property int animMeter: Style.t.animMeter

    // Tracking for the uppercase group headers. One value; a card title and a
    // section label inside a well are the same device at two sizes.
    readonly property real capsTracking: Style.t.capsTracking
}
