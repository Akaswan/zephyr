import QtQuick
import qs.Config

// A colour chip you pick: a keyboard backlight colour, a manual theme accent.
//
// The one widget in the shell that deliberately does *not* take its fill from the
// palette, because the fill is the value. Selection therefore cannot be shown by
// tinting -- it would be invisible on a swatch of the accent colour and unreadable on
// any other -- so it is shown by a ring drawn outside the chip.
//
// Which is also why this is the one place a ring appears in Atmospheric: the style
// bans borders as an *edge* treatment, and this is a selection marker on a surface
// whose colour is not ours to change.
Item {
    id: root

    property color swatch: "#ffffff"
    property bool selected: false
    property int size: 22

    // A colour you can only look at: the sample of what an algorithm would produce,
    // or of what is in use. Same name as ListRow's, and for the same reason -- the
    // thing is fine, it just isn't a control -- and it matters here because these
    // sit *inside* a larger pressable tile, where a swatch that took the click
    // would eat the press meant for the tile.
    property bool interactive: true

    signal clicked

    implicitWidth: root.size
    implicitHeight: root.size

    Rectangle {
        anchors.centerIn: parent
        width: root.size
        height: root.size
        radius: width / 2
        color: "transparent"
        antialiasing: true

        border.width: root.selected ? 2 : 0
        border.color: Theme.fg

        Behavior on border.width {
            NumberAnimation {
                duration: Theme.animState
            }
        }
    }

    Rectangle {
        anchors.centerIn: parent
        // Both diameters are an EVEN number smaller than the ring's, so the
        // centring offset is a whole pixel. Anchor centring rounds a half-pixel
        // offset down, and an odd difference (the old `size - 7`) therefore put the
        // chip half a pixel up and to the left -- plainly off-centre inside a 2px ring.
        width: root.selected ? root.size - 8 : root.size - 2
        height: width
        radius: width / 2
        color: root.swatch
        antialiasing: true

        scale: ma.pressed ? Theme.pressDepthChip : 1

        Behavior on width {
            NumberAnimation {
                duration: Theme.animState
                easing.type: Easing.OutCubic
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: Theme.animPress
                easing.type: Easing.OutCubic
            }
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        enabled: root.interactive
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
