import QtQuick
import QtQuick.Layouts
import qs.Config

// A round icon chip that is not pressable: an identity badge at the top of a card,
// the glyph beside a row's label, a status dot.
//
// One of the four places DESIGN.md §2.6 allows solid accent -- "a badge that is
// on" -- so `on` here really does fill rather than tint. The other three are the
// switch track, the segmented fill and the slider fill, and nothing else in the
// shell should be reaching for it.
//
// Note the `surface.contentColor` rather than `parent.contentColor`, and this holds
// for every widget in this directory: Surface routes its children into an inner slot
// item, so `parent` inside a Surface is that slot, not the Surface. Reaching for the
// surface by id is the only thing that works, and the `parent` version fails by
// returning undefined rather than by erroring.
Item {
    id: root

    property int size: 24
    property string icon: ""
    property bool on: false
    property bool danger: false
    property bool available: true

    // The big one at the top of a card, which carries the accent as a tint rather
    // than a fill even when it is the card's subject -- a 40px solid accent circle
    // is a lot of colour to spend on a decoration.
    property bool identity: false

    implicitWidth: root.size
    implicitHeight: root.size

    Surface {
        id: surface

        anchors.fill: parent
        role: Surface.Role.Control
        pill: true
        available: root.available
        danger: root.danger
        on: root.on && !root.identity
        tinted: root.identity
        solidAccent: root.on && !root.identity
        scalesOnPress: false

        MaterialIcon {
            anchors.centerIn: parent
            name: root.icon
            size: Math.round(root.size * 0.55)
            filled: root.on
            color: surface.contentColor
        }
    }
}
