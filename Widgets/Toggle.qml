import QtQuick
import QtQuick.Layouts
import qs.Config

// The on/off switch: a track with a knob that slides.
//
// The track is one of the four places DESIGN.md §2.6 allows solid accent, and the
// reason is worth keeping: a switch has no label of its own, so the fill *is* the
// state. Everything else that is on gets a tint.
//
// Named Toggle rather than Switch because `Switch` is a QtQuick.Controls type.
Item {
    id: root

    property bool checked: false
    property bool available: true

    signal toggled

    implicitWidth: 36
    implicitHeight: 20

    Surface {
        id: track

        anchors.fill: parent
        role: Surface.Role.Control
        pill: true
        scalesOnPress: false

        on: root.checked
        solidAccent: root.checked
        available: root.available
        hovered: ma.containsMouse

        Rectangle {
            id: knob

            width: root.height - 6
            height: width
            radius: width / 2
            antialiasing: true

            y: 3
            x: root.checked ? root.width - width - 3 : 3

            // Against a solid accent track the knob has to be the inverse, not a
            // lighter accent -- and against an unfilled track it is the foreground.
            // Reading the surface's own resolved content colour keeps that right in
            // whichever style is live, including Atmospheric where the track never
            // goes solid at all.
            color: root.checked ? track.contentColor : Theme.fgDim

            Behavior on x {
                NumberAnimation {
                    duration: Theme.animState
                    easing.type: Easing.OutCubic
                }
            }

            Behavior on color {
                ColorAnimation {
                    duration: Theme.animState
                }
            }
        }
    }

    MouseArea {
        id: ma

        anchors.fill: parent

        // The hit target is style-invariant and it is also bigger than the switch:
        // 36x20 is a small thing to hit accurately, and a switch is usually the
        // right-hand end of a row where there is nothing to steal the press from.
        anchors.margins: -6

        enabled: root.available
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggled()
    }
}
