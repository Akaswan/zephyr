import QtQuick
import QtQuick.Layouts
import qs.Config

// A small pressable pill with an optional glyph and a label: Connect / Disconnect,
// Scan, a filter tag, a toast's action.
//
// `primary` is the one that suggests what to do next. Deliberately not "the accent
// one": in Vitreous a primary chip is a solid accent pill, in Atmospheric it is a
// tint plus a glow, in Architectural it is a bordered accent -- the chip asks for
// emphasis and the style decides what emphasis looks like.
Item {
    id: root

    property string icon: ""
    property string label: ""
    property bool primary: false
    property bool danger: false
    property bool available: true

    signal clicked

    implicitWidth: row.implicitWidth + Theme.padControl * 2
    implicitHeight: 22

    Surface {
        id: surface

        anchors.fill: parent
        role: Surface.Role.Control
        pill: true
        chip: true

        on: root.primary
        solidAccent: root.primary && surface.t.onIsSolid
        danger: root.danger
        available: root.available
        hovered: ma.containsMouse
        pressed: ma.pressed

        Row {
            id: row

            anchors.centerIn: parent
            spacing: Theme.gapTight

            MaterialIcon {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.icon !== ""
                name: root.icon
                size: 12
                color: surface.contentColor
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.label !== ""
                text: root.label
                color: surface.contentColor
                font.family: Theme.fontFamily
                font.pixelSize: Theme.textMeta
                font.weight: Font.DemiBold

                Behavior on color {
                    ColorAnimation {
                        duration: Theme.animState
                    }
                }
            }
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        enabled: root.available
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
