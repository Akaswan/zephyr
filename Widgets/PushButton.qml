import QtQuick
import QtQuick.Layouts
import qs.Config

// A full-size button with a glyph over a label: the power menu's grid, Settings'
// actions.
//
// `armed` is a two-tap confirm rather than a modal. A dialog for "are you sure you
// want to reboot" is a second surface to design, dismiss and get the focus right on;
// a button that says "Confirm?" for three seconds and then goes back to itself
// costs nothing and cannot trap you.
//
// Named PushButton, not Button: `Button` is a QtQuick.Controls type, and a widget
// that collides with a built-in gets silently shadowed the first time someone adds
// that import downstream.
Item {
    id: root

    property string icon: ""
    property string label: ""
    property bool danger: false
    property bool available: true
    property bool on: false

    // Set by the caller; this widget only renders it. Whether an action needs
    // confirming is the caller's knowledge, not the button's.
    property bool armed: false

    signal clicked

    Layout.fillWidth: true
    implicitHeight: 62

    Surface {
        id: surface

        anchors.fill: parent
        role: Surface.Role.Control

        on: root.on || root.armed
        danger: root.danger || root.armed
        available: root.available
        hovered: ma.containsMouse
        pressed: ma.pressed

        Column {
            anchors.centerIn: parent
            spacing: 5

            MaterialIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                name: root.icon
                size: 19
                filled: root.armed
                color: surface.contentColor
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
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
