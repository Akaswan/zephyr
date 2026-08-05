import QtQuick
import QtQuick.Layouts
import qs.Config

// A round pressable chip with nothing but a glyph in it: a card header's disclosure,
// a slider's mute button, a row's delete.
//
// `interactive` exists separately from `available` and the difference is real: an
// inert icon button is *labelling* something (a slider's leading glyph when there is
// nothing to mute), while an unavailable one is a control that would work but can't
// right now. The first should not look broken; the second should.
Item {
    id: root

    property int size: 26
    property string icon: ""
    property bool on: false
    property bool danger: false
    property bool available: true
    property bool interactive: true
    property bool filled: false

    signal clicked

    implicitWidth: root.size
    implicitHeight: root.size

    Surface {
        id: surface

        anchors.fill: parent
        role: Surface.Role.Control
        pill: true
        chip: true

        on: root.on
        danger: root.danger
        available: root.available
        hovered: root.interactive && ma.containsMouse
        pressed: root.interactive && ma.pressed

        MaterialIcon {
            anchors.centerIn: parent
            name: root.icon
            size: Math.round(root.size * 0.52)
            filled: root.filled || root.on
            color: surface.contentColor
        }
    }

    // A MouseArea, not a TapHandler. Controls nest -- a chip inside a row inside a
    // card -- and a MouseArea takes the press grab so the surface underneath never
    // also fires. Two sibling TapHandlers do not give that guarantee.
    MouseArea {
        id: ma

        anchors.fill: parent

        // Clearing `available` has to disable the input too, or a dead control goes
        // on swallowing clicks meant for what is under it (DESIGN.md §2.5).
        enabled: root.available && root.interactive

        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
