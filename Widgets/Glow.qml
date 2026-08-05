import QtQuick
import QtQuick.Effects
import qs.Config

// A glow, for the style that carries state with light instead of with a border.
//
// Qt 6 has no box-shadow and no Glow element, so a glow is a blurred duplicate
// sitting underneath the thing it lights. That is the whole implementation
// (DESIGN.md §9).
//
// What keeps Atmospheric affordable is that an unlit glow costs *nothing*: no blur
// pass, and no offscreen buffer for the source either. A panel with twelve controls
// must never hold twelve live blur layers for the eleven that are off, and a layer
// left enabled is a permanent offscreen buffer being recomposited forever
// (DESIGN.md §8 rule 3). Both are released the frame the glow reaches zero.
//
// The release is bound to the *animated* opacity rather than to the requested
// strength, which matters: binding it to `strength` would kill the effect the
// instant a control turned off and the fade-out would never be seen.
Item {
    id: glow

    property real radius: 0
    property color tint: Theme.accent

    // Strength rather than a bool, because a glow means three different things at
    // three intensities in this style: hover is a hint, `on` is state, focus has to
    // win against `on`. Zero is off, and off is free.
    property real strength: 0

    // How far the halo travels past the surface. Scaled down for a small control rather
    // than fixed: a halo wider than the gap between two controls stops saying "this
    // control", and three lit tiles in a row read as one blurry block instead of three
    // states. The cap is what keeps a bar pill's glow from swallowing its neighbours.
    property int spread: Math.max(5, Math.min(Style.t.glowSpread ?? 12, Math.round(Math.min(glow.width, glow.height) * 0.18)))
    property int blurMax: Style.t.glowBlurMax ?? 24

    readonly property int reach: Math.min(glow.blurMax, glow.spread * 2)

    // Transparent slack around the lit shape, inside the texture the blur reads from. The
    // blur clamps at the texture's edge, so whatever the shape's falloff has not finished
    // doing by then comes out as a hard line -- this is what it dissolves into instead.
    // Twice the reach, because the visible tail runs well past the nominal blur radius and
    // padding sized to the radius alone still clips it.
    readonly property int pad: glow.reach * 2

    // Lighting that belongs under its surface: never takes input, never sits over
    // content.
    enabled: false

    // The blur's input, never drawn directly. MultiEffect needs its source to be a
    // texture provider, which is what layer.enabled makes it -- so this follows the
    // effect's own liveness rather than staying on.
    //
    // The padding has to live in here rather than on the effect, because MultiEffect does
    // not *position* its source: it stretches the texture across whatever geometry the
    // effect has. Widening the effect with a negative margin to "make room for the blur"
    // therefore just scales the lit shape up to match, putting its edges back on the
    // texture border -- which is the hard-edged halo, not a fix for it. Source and effect
    // must describe the same rect, and the slack must be inside the source.
    Item {
        id: source

        anchors.fill: parent
        anchors.margins: -glow.pad

        // Zero opacity rather than `visible: false`, which is the usual way to keep a
        // layered source from also being drawn directly. Invisibility propagates to
        // children and a wrapper's content *is* its children, so hiding it that way
        // captures an empty texture and the glow vanishes altogether. Opacity applies to
        // the layer's output and leaves what feeds it alone.
        opacity: 0
        layer.enabled: fx.rendering

        Rectangle {
            anchors.fill: parent
            anchors.margins: glow.pad
            radius: glow.radius
            color: glow.tint
            antialiasing: true
        }
    }

    MultiEffect {
        id: fx

        anchors.fill: source
        source: source
        blurMax: glow.reach
        blur: 1.0

        // The source already carries its own padding, so the effect draws exactly within
        // its own rect and the geometry stays predictable.
        autoPaddingEnabled: false

        opacity: glow.strength

        // Reading its own animated opacity is what makes the release land one frame
        // after the fade finishes rather than one frame after the state changed.
        readonly property bool rendering: fx.opacity > 0.002

        blurEnabled: fx.rendering
        visible: fx.rendering

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.animState
                easing.type: Easing.InOutQuad
            }
        }
    }
}
