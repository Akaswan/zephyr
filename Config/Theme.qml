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

    // A glyph and its value are one compact readout, tighter than the spacing
    // between independent bar indicators.
    readonly property int barReadoutGap: 2

    // The separator between two readouts that share one pill or one glance line --
    // date · time, profile · vitals, hostname · uptime. Punctuation, so it is dimmer
    // than the text on either side of it; a dot at full strength reads as a bullet
    // list. Drawn by Widgets/Dot.qml and sized only here.
    readonly property int dotSize: 3
    readonly property real dotAlpha: 0.55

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

    // The media panel is the one that opts out of the shared width, as it already
    // opts out of the shared height by sizing to its content. It holds a single
    // track: at 680 the title, the scrubber and the volume groove were all short
    // runs of content stretched across a sheet built for two columns of cards, and
    // a sheet that is mostly empty reads as a panel that failed to load rather
    // than as a compact one.
    readonly property int mediaPanelWidth: 440

    // Settings is a destination rather than a glance surface, so it is the one
    // window that does not share the drop-panel geometry.
    readonly property int settingsWidth: 940
    readonly property int settingsHeight: 660

    // Tasks is the other destination window, and it deliberately does not share
    // Settings' geometry the way the drop-panels share each other's. Settings is a
    // nav column beside one page; this is a table, and a table is read across --
    // wider and slightly shorter, so the command line beside a process name has
    // somewhere to go before it elides.
    // Taller than Settings as well as wider, and that is the table again rather than
    // a preference: the readouts and the action strip are fixed furniture, so every
    // pixel the window gives up comes out of the row count -- and a process table
    // that shows six rows is a list you scroll to use rather than one you scan.
    readonly property int tasksWidth: 980
    readonly property int tasksHeight: 720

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

    // The fan history traces in the G14 panel. Chart geometry, not a style treatment:
    // all three visual styles draw the same trace at the same size.
    readonly property int fanRowMinimumHeight: 54   // one fan: its readout beside its trace
    readonly property int fanTraceMinimumHeight: 30 // the trace alone, inside that row
    readonly property int fanReadoutWidth: 76       // label/value column, so all three traces start on one line
    readonly property int fanTraceThickness: 2      // a data line, same weight as the fan curve's
    readonly property int fanTraceDotSize: 5        // the marker on the newest sample

    // The area under a trace. A wash rather than a fill: it tells the eye which side of
    // the line is "amount" without competing with the line for attention.
    readonly property real fanTraceWashTop: 0.17
    readonly property real fanTraceWashBottom: 0.02

    // The audio spectrum in the media panel. Chart geometry for the same reason the fan
    // traces are: what a spectrum looks like is not a style decision, and a band that
    // changed its bar width per style would read as three different instruments.
    readonly property int spectrumHeight: 42        // the band inside its own well
    readonly property int spectrumBarGap: 3         // between adjacent bars
    readonly property int spectrumBarMinimum: 2     // silence still draws a floor, not nothing

    // Each bar is lighter at its foot than at its cap, so a wall of full-height bars still
    // reads as a row of bars rather than as one filled block.
    readonly property real spectrumFootAlpha: 0.45

    // The process table in the Tasks window. Column widths rather than a layout's
    // leftover space, because a header cell and the row cells under it are in two
    // different files -- the only thing that keeps them lined up is that both read
    // the same number. Geometry, not style: a table that changed its column widths
    // per visual style would stop reading as one table.
    readonly property int taskRowHeight: 28
    readonly property int taskIconSize: 17
    readonly property int taskCpuColumn: 62
    readonly property int taskMemColumn: 74
    readonly property int taskPidColumn: 60

    // The gutter the table's scroll indicator lives in, kept clear of the last
    // column so a thumb never crosses a number.
    readonly property int taskScrollGutter: 7

    // The share-of-CPU wash behind a row. Data, not state -- so it is deliberately
    // fainter than any `on` tint a row could be carrying at the same time, and the
    // two stay distinguishable when the busiest process is also the selected one.
    readonly property real taskLoadWash: 0.13

    // The wallpaper preview strip at the top of Settings > Theme. Here for the same
    // reason the chart geometry above is: a thumbnail's size and aspect are a
    // property of the thing being previewed -- a screen -- not of the visual style,
    // and a preview that changed shape per style would stop reading as a screen.
    // 16:10, because the panel this shell was built on is.
    readonly property int wallpaperTileWidth: 132
    readonly property int wallpaperTileHeight: 82

    // The frame the tile's own Surface shows around its preview: what carries hover,
    // selection and (in Atmospheric) the glow, without tinting the photograph.
    readonly property int wallpaperTileInset: 3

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
    // The resting step of live thermal readouts. Surface text feels quiet and
    // native to the pill, leaving colour for heat instead of adding a cold hue.
    readonly property color cool: fg
    readonly property color warn: Colors.ansi(3, "#eed49f")
    readonly property color warm: Colors.ansi(11, "#f5a97f")
    readonly property color bad: Colors.error

    // Charge is reassuring above half, worth watching below it, and urgent below
    // one fifth. Keep this rule here so every battery reads identically, whether it
    // belongs to the laptop or a connected Bluetooth device.
    readonly property int batteryGoodAt: 50
    readonly property int batteryWarnAt: 20

    function batteryColor(percent: real): color {
        if (percent >= batteryGoodAt)
            return good;
        if (percent >= batteryWarnAt)
            return warn;
        return bad;
    }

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

    // CPU temperature is worth one more step than a general heat reading: white
    // is cool, then yellow is warm, orange needs attention, and red is hot.
    readonly property int cpuWarnAt: 70
    readonly property int cpuHotAt: 80
    readonly property int cpuCriticalAt: 85

    function cpuTemperatureColor(celsius: real): color {
        if (celsius >= cpuCriticalAt)
            return bad;
        if (celsius >= cpuHotAt)
            return warm;
        if (celsius >= cpuWarnAt)
            return warn;
        return cool;
    }

    // A fan's ladder in absolute rpm, for the one place that has no ceiling to
    // compare against. Inside the G14 panel a fan is judged against its own
    // session peak (Theme.heat of rpm/peak), which is the better measure when the
    // chart beside it shows that peak -- but the bar has one number and no
    // context, so it needs thresholds in the unit the reader sees. Four steps,
    // so the fan and the thermometer next to it share the same white-to-red
    // rhythm rather than looking like two different kinds of reading.
    //
    // The steps are what the fans sound like on this machine, not a fraction of
    // some maximum: inaudible under 3k, audible from there, loud past 4.5k, and
    // 6k is roughly the top of what the G14 will do.
    readonly property int fanAudibleAt: 3000
    readonly property int fanLoudAt: 4500
    readonly property int fanMaxAt: 6000

    function fanColor(rpm: real): color {
        if (rpm >= fanMaxAt)
            return bad;
        if (rpm >= fanLoudAt)
            return warm;
        if (rpm >= fanAudibleAt)
            return warn;
        return cool;
    }

    // The bar's version of the battery ladder, and the reason it needs its own: a
    // green battery at 85% is the answer to a question nobody asked, and it put a
    // fourth unrelated hue in the row. Charge in the bar therefore stays neutral
    // while it is fine and only climbs the ladder once it is not. Battery cards
    // keep the full ladder -- a readout you went looking for should answer in
    // colour.
    //
    // Temperature and fan speed deliberately do *not* have a version of this any
    // more. They are the two values in the bar that move on their own all day, and
    // watching them travel white -> yellow -> orange -> red is the point of having
    // them there; a thermometer that is neutral until 70 C tells you nothing about
    // the ten degrees it just climbed.
    function batteryAlert(percent: real, normal: color): color {
        return percent >= batteryGoodAt ? normal : batteryColor(percent);
    }

    // The unfilled part of a read-only gauge -- a stat's ratio bar, a Meter.
    // Deliberately not the Well tone even though a gauge is recessed: these are
    // hairlines drawn *inside* surfaces that are themselves recessed, so they
    // need a scrim that darkens whatever it lands on rather than a tone that
    // matches its own ground and disappears.
    readonly property color gauge: alpha(fgDim, 0.20)

    // A plot's gridlines, one step below the gauge scrim on purpose: a grid is a
    // reference the eye should find when it goes looking for it, not a value being
    // displayed. The baseline of a plot is the gauge tone; the lines above it are these.
    readonly property color gridline: alpha(fgDim, 0.13)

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
