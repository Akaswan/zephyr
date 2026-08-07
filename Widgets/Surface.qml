import QtQuick
import qs.Config
import qs.Services

// Every visible rectangle in the shell is one of these, and this is the only file
// in the codebase that branches on the active visual style. DESIGN.md §1 and §3.2.
//
// A widget declares *what kind of thing it is* -- a panel, a card, a pressable
// control, a groove you drag in, a row in a list -- and the style decides how that
// reads. So `Segmented` is one file, not three, and adding a fourth style is one
// token set in Style.qml plus whatever branch it needs here.
//
// If you find yourself writing `if (Style.isAtmospheric)` inside a widget: stop.
// The branch belongs here, or the difference belongs in a token.
//
// The five roles and what they promise:
//
//   Panel    a surface that drops out of the bar, or the bar itself   not pressable
//   Card     one section inside a panel                              not pressable
//   Control  a tile, toggle, button, chip, pill                      pressable
//   Well     a groove, track, readout, input, container for rows      read or drag in
//   Row      one item in a list                                      usually pressable
//
// Control and Well carry the most meaning and every style has to keep them apart: a
// control comes toward you and takes a press, a well is recessed and holds a value.
// Never invent a sixth role -- if something needs to stand out more, that is what
// the accent is for.
Item {
    id: surf

    enum Role {
        Panel,
        Card,
        Control,
        Well,
        Row
    }

    property int role: Surface.Role.Card

    // ---- the six states (DESIGN.md §2.6) --------------------------------
    property bool on: false
    property bool hovered: false
    property bool pressed: false
    property bool focused: false

    // `available`, never `enabled`. Redeclaring `enabled` shadows the base-type
    // property that governs input delivery for the entire subtree, so a control
    // that thought it was disabled goes on swallowing clicks meant for what is
    // under it. Clearing this must also disable the caller's MouseArea (§2.5),
    // which is why it stays a plain property the caller reads rather than
    // something enforced from in here.
    property bool available: true

    // Destructive controls tint the same way active ones do, at the same
    // strengths. A solid red slab under the cursor reads as already-fired rather
    // than as hover.
    property bool danger: false

    // Press depth by size class: a chip goes deeper than a tile.
    property bool chip: false

    // A full-width row does not scale at all -- scaling something that wide reads
    // as a rendering glitch, so rows signal a press by fill instead. Also for
    // anything whose position is load-bearing, like a bar item that would collide
    // with its neighbour.
    property bool scalesOnPress: true

    // Fully round: chips, badges, pills, switches, groove tracks. Takes none of the
    // size-class radius ladder (DESIGN.md §2.3).
    property bool pill: false

    // The bar's own background is a Panel that must not carry the leading-edge
    // spine -- the spine identifies a panel that dropped *out of* the bar, and the
    // bar is not one.
    property bool spine: true

    // Which output this surface is on. Only the Panel role needs it (for frost), and only a window
    // knows the answer -- see Widgets/Frost.qml for why it cannot be discovered from inside.
    property var screen: null

    // Nothing of ours is behind this surface: it is alpha-composited straight onto the
    // desktop. Only the bar's pills are like this -- Modules/Bar/Bar.qml gives the bar
    // no background on purpose, so a pill is a Control with no panel and no card under
    // it, while the identical Control inside the Hub has both.
    //
    // That is not a small difference, it is the whole difference. A Control fill is
    // ~0.58 in Atmospheric, so a pill was showing 42% of the *raw* wallpaper where a
    // panel shows 24% of a blurred, desaturated, dimmed one. On a warm wallpaper the bar
    // came out warm and the panels came out neutral, and the bar read as a different
    // shell rather than as the top of this one.
    //
    // So a floating surface lays down the Panel fill under its own, and stacks the way
    // the same role does inside a panel. It is the missing layer, not a tint: the pill's
    // own fill, its state channel and its rim are untouched, and what shows through is
    // still the desktop -- just through the shell's own ground first.
    property bool floating: false

    // `on` tints, it doesn't slab (§2.6). Solid accent is spent in four places
    // only -- a badge that is on, a switch track that is on, a segmented fill, a
    // slider fill -- and those four ask for it explicitly rather than getting it by
    // being `on`.
    property bool solidAccent: false

    // An accent tint that is decoration rather than state: the identity badge at the top of a card is
    // accent-tinted because it is the card's subject, not because anything is switched on. It gets the
    // fill and none of the state channel -- no glow, no accent label -- because a badge that glows
    // like an enabled toggle is a badge that lies about being one.
    property bool tinted: false

    readonly property QtObject t: Style.t
    readonly property color accentColor: surf.danger ? Theme.bad : Theme.accent

    // ---- resolved geometry ----------------------------------------------
    readonly property real radius: Theme.radiusFor(surf.role) * surf.t.radiusScale
    readonly property real effectiveRadius: surf.pill ? surf.height / 2 : surf.radius

    // ---- resolved fill --------------------------------------------------
    readonly property color baseTop: [surf.t.panelTop, surf.t.cardTop, surf.t.controlTop, surf.t.wellFill, surf.t.rowFill][surf.role]
    readonly property color baseBottom: [surf.t.panelBottom, surf.t.cardBottom, surf.t.controlBottom, surf.t.wellFill, surf.t.rowFill][surf.role]
    readonly property real rimAlpha: [surf.t.rimPanel, surf.t.rimCard, surf.t.rimControl, surf.t.rimWell, surf.t.rimRow][surf.role]

    // Only Control and Row respond to hover and press. A card that lit up under the
    // cursor would be claiming to be pressable.
    readonly property bool reactive: surf.role === Surface.Role.Control || surf.role === Surface.Role.Row

    readonly property color fillTop: {
        if (surf.solidAccent)
            return surf.accentColor;
        if (surf.on || surf.tinted)
            return Theme.alpha(surf.accentColor, surf.t.onFill);
        if (surf.reactive && surf.pressed && surf.t.pressFill > 0)
            return Theme.alpha(Theme.outline, surf.t.pressFill);
        if (surf.reactive && surf.hovered && surf.t.hoverFill > 0)
            return Qt.rgba(surf.baseTop.r, surf.baseTop.g, surf.baseTop.b, Math.min(1, surf.baseTop.a + surf.t.hoverFill));
        if (surf.focused && (surf.t.focusFill ?? 0) > 0)
            return Theme.alpha(surf.accentColor, surf.t.focusFill);
        return surf.baseTop;
    }

    readonly property color fillBottom: {
        if (surf.solidAccent)
            return surf.accentColor;
        if (surf.on || surf.tinted)
            return Theme.alpha(surf.accentColor, surf.t.onFill * 0.72);
        if (surf.reactive && surf.hovered && surf.t.hoverFill > 0)
            return Qt.rgba(surf.baseBottom.r, surf.baseBottom.g, surf.baseBottom.b, Math.min(1, surf.baseBottom.a + surf.t.hoverFill));
        return surf.baseBottom;
    }

    readonly property color rimColor: {
        if (surf.focused && surf.t.focusRim > 0)
            return surf.accentColor;
        if (surf.on && surf.t.onRim > 0)
            return surf.accentColor;
        return Theme.alpha(Colors.rim, Math.min(1, surf.rimAlpha * Colors.rimBoost));
    }

    readonly property int rimWidth: {
        if (surf.focused && surf.t.focusRim > 0)
            return surf.t.focusRim;
        if (surf.on && surf.t.onRim > 0)
            return 1;
        return surf.rimAlpha > 0 ? 1 : 0;
    }

    // What a label on this surface should be. Only a solid-accent fill inverts it;
    // everything else tints, so the text stays the text colour or goes accent.
    readonly property color contentColor: {
        if (!surf.available)
            return Theme.fgDim;
        if (surf.solidAccent)
            return surf.danger ? Colors.errorText : Theme.onAccent;
        if (surf.on) {
            if (surf.t.onIsSolid)
                return surf.danger ? Colors.errorText : Theme.onAccent;
            if (surf.t.onLabelAccent)
                return surf.accentColor;
        }
        return surf.danger && surf.on ? Theme.bad : Theme.fg;
    }

    // ---- unavailable ----------------------------------------------------
    // Opacity plus a dead MouseArea, identically in all three styles. Never grey
    // out by desaturating the accent -- it reads as a rendering bug on a coloured
    // theme (§2.6).
    opacity: surf.available ? 1 : surf.t.unavailable

    Behavior on opacity {
        NumberAnimation {
            duration: Theme.animState
        }
    }

    // ---- press ----------------------------------------------------------
    // Architectural sets both depths to 1.0, so it shifts fill instead and this
    // becomes a no-op rather than a special case.
    scale: (surf.pressed && surf.available && surf.scalesOnPress) ? (surf.chip ? surf.t.pressDepthChip : surf.t.pressDepth) : 1.0

    Behavior on scale {
        NumberAnimation {
            duration: Theme.animPress
            easing.type: Easing.OutCubic
        }
    }

    // ---- the layers -----------------------------------------------------
    // Both of the items below live inside explicitly-named properties rather than
    // being declared as ordinary children, and that is not style: a `default
    // property alias` captures *every* child declared in the ordinary position,
    // including the ones this file declares itself. Left as plain children they
    // would be re-parented into the caller's content slot -- and the slot would end
    // up inside itself.
    readonly property Item layers: Item {
        parent: surf
        // Sized by binding rather than anchored. `anchors.fill` needs its target
        // to already be this item's parent, and an object created inside a
        // property assignment has no parent at the moment its anchors are
        // evaluated -- so the anchor is silently dropped with a scene warning and
        // the layer comes out zero-sized.
        x: 0
        y: 0
        width: surf.width
        height: surf.height
        z: 0

        // ---- 1: the frost sample ----------------------------------------
        // Only if the style asks for one, and only on Panel. A control sitting on a
        // frosted card would be sampling the wallpaper through two layers of paint
        // for no visible gain, at the cost of another texture read per control.
        Frost {
            anchors.fill: parent
            radius: surf.effectiveRadius
            screen: surf.screen
            visible: surf.t.frost && surf.role === Surface.Role.Panel && Wallpaper.ready && surf.screen !== null
        }

        // ---- 1b: the ground ---------------------------------------------
        // The panel that would have been under this surface if it were inside one --
        // see `floating` above. A Panel never needs it: it *is* the ground.
        //
        // Behind a Loader rather than declared flat, because every Surface in the shell
        // would otherwise carry two more idle rectangles and only the eight or so in the
        // bar are floating. The two-rectangle split inside is the same one the fill uses
        // below, and for the same reason.
        Loader {
            anchors.fill: parent
            active: surf.floating && surf.role !== Surface.Role.Panel

            sourceComponent: Item {
                Rectangle {
                    anchors.fill: parent
                    visible: !surf.t.graded
                    radius: surf.effectiveRadius
                    antialiasing: true
                    color: surf.t.panelTop
                }

                Rectangle {
                    anchors.fill: parent
                    visible: surf.t.graded
                    radius: surf.effectiveRadius
                    antialiasing: true

                    gradient: Gradient {
                        GradientStop {
                            position: 0.0
                            color: surf.t.panelTop
                        }
                        GradientStop {
                            position: 1.0
                            color: surf.t.panelBottom
                        }
                    }
                }
            }
        }

        // ---- 2: the fill ------------------------------------------------
        // Two rectangles rather than one with a conditional `gradient`: a Gradient
        // is an object, and swapping one in and out of a binding rebuilds the node
        // on every style change. Only one is ever visible, so the cost is one idle
        // item.
        Rectangle {
            anchors.fill: parent
            visible: !surf.t.graded
            radius: surf.effectiveRadius
            antialiasing: true

            color: surf.fillTop
            border.width: surf.rimWidth
            border.color: surf.rimColor

            Behavior on color {
                ColorAnimation {
                    duration: Theme.animState
                }
            }
            Behavior on border.color {
                ColorAnimation {
                    duration: Theme.animState
                }
            }
        }

        // Atmospheric's edge. There is no rim to draw one and the background is
        // off-limits (§2.1), so the edge *is* the falloff: a vertical gradient
        // fading toward the surface's own bottom.
        //
        // Direction carries meaning, and getting it backwards makes the whole panel
        // read as inert: a Control fades downward (lit from above, coming toward
        // you), a Well is flat and slightly denser (holding something). Which is
        // why Well's two stops are the same colour rather than a shallow gradient.
        Rectangle {
            anchors.fill: parent
            visible: surf.t.graded
            radius: surf.effectiveRadius
            antialiasing: true

            border.width: surf.rimWidth
            border.color: surf.rimColor

            gradient: Gradient {
                GradientStop {
                    position: 0.0
                    color: surf.fillTop

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.animState
                        }
                    }
                }
                GradientStop {
                    position: 1.0
                    color: surf.fillBottom

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.animState
                        }
                    }
                }
            }
        }

        // ---- 3: the glow ------------------------------------------------
        // Over the fill, under the content. Atmospheric's only channel for `on` and
        // focus, and a hint on hover.
        Glow {
            anchors.fill: parent
            radius: surf.effectiveRadius
            tint: surf.accentColor
            visible: surf.t.glow

            strength: {
                if (!surf.t.glow || !surf.available)
                    return 0;
                if (surf.focused)
                    return surf.t.glowFocus ?? 0.46;
                if (surf.on)
                    return surf.t.glowOn ?? 0.32;
                if (surf.reactive && surf.hovered)
                    return surf.t.glowHover ?? 0.10;
                return 0;
            }
        }

        // ---- 4: the spine -----------------------------------------------
        // Architectural's signature: a 2px accent bar down a panel's leading edge,
        // the only solid accent in a resting panel and what identifies the style at
        // a glance. A child Rectangle, because Qt 6 has no cheap inset shadow.
        Rectangle {
            visible: surf.t.spine && surf.spine && surf.role === Surface.Role.Panel
            anchors {
                left: parent.left
                top: parent.top
                bottom: parent.bottom
                topMargin: surf.effectiveRadius
                bottomMargin: surf.effectiveRadius
            }
            width: 2
            color: surf.accentColor
        }
    }

    // ---- 5: the content -------------------------------------------------
    readonly property Item slotItem: Item {
        id: slot
        parent: surf
        x: 0
        y: 0
        width: surf.width
        height: surf.height
        z: 1
    }

    default property alias content: slot.data
}
