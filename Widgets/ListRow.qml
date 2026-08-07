import QtQuick
import QtQuick.Layouts
import qs.Config

// One item in a list: a network, an audio device, a lighting effect, a notification.
//
// Rows never scale on press. Scaling something full-width reads as a rendering
// glitch, so a row signals a press by fill -- which is why Surface has
// `scalesOnPress` at all (DESIGN.md, press-depth-by-size-class).
//
// Architectural separates rows with a hairline rather than a gap and gives them no
// fill of their own; the other two give them a faint fill and no line. Both come out
// of the token set, so this file has one layout.
//
// Named ListRow, not Row: `Row` is a QtQuick positioner, and shadowing it would
// break every file that lays anything out horizontally.
Item {
    id: root

    property string icon: ""
    property string label: ""
    property string sub: ""

    // A small status glyph layered over the lower-right of the row's identifying
    // icon -- for example, a Bluetooth device's battery without tinting its label.
    property string badgeIcon: ""
    property color badgeIconColor: Theme.fgDim

    property bool on: false
    property bool danger: false
    property bool available: true

    // A row that is purely informational -- the "needs wlsunset" line, a readout.
    // Not the same as unavailable: this one is fine, it just isn't a control.
    property bool interactive: true

    // Whether to draw the row's own fill. Off for rows that sit directly on a card
    // rather than inside a well, where at row strength the fill reads as a smudge.
    property bool filled: true

    // Trailing content: a chip, a switch, a check. A list so a row can carry more
    // than one without the caller wrapping them in a RowLayout of its own.
    property list<Item> trailing

    // Whether this is the last row in its group, for the hairline styles -- a line
    // under the final row draws a border the group already has.
    property bool last: false

    signal clicked

    // A row spans its container. Without this a ColumnLayout gives it its
    // implicitWidth -- zero for a plain Item -- and the content collapses to x=0.
    Layout.fillWidth: true

    implicitHeight: Math.max(30, content.implicitHeight + Theme.padWell * 2)

    Surface {
        id: surface

        anchors.fill: parent
        role: Surface.Role.Row

        on: root.on
        danger: root.danger
        available: root.available
        hovered: root.interactive && ma.containsMouse
        pressed: root.interactive && ma.pressed
        scalesOnPress: false

        visible: root.filled || root.on || surface.hovered
    }

    // Architectural's separator. Full-bleed to the card edge, which is what makes a
    // hairline read as structure rather than as an underline.
    Rectangle {
        visible: Style.t.rowHairline && !root.last
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        height: 1
        color: Theme.alpha(Theme.outline, 0.45)
    }

    RowLayout {
        id: content

        anchors.fill: parent
        anchors.leftMargin: Theme.padWell
        anchors.rightMargin: Theme.padWell
        spacing: Theme.gapGroup

        Item {
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: root.icon !== "" ? 15 : 0
            Layout.preferredHeight: 15
            visible: root.icon !== ""

            MaterialIcon {
                anchors.centerIn: parent
                name: root.icon
                size: 15
                filled: root.on
                color: root.on ? surface.contentColor : Theme.fgDim
            }

            MaterialIcon {
                anchors {
                    right: parent.right
                    bottom: parent.bottom
                }
                visible: root.badgeIcon !== ""
                name: root.badgeIcon
                size: 8
                color: root.badgeIconColor
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 1

            Text {
                Layout.fillWidth: true
                text: root.label
                color: root.available ? surface.contentColor : Theme.fgDim
                font.family: Theme.fontFamily
                font.pixelSize: Theme.textLabel
                font.weight: root.on ? Font.DemiBold : Font.Normal
                elide: Text.ElideRight

                Behavior on color {
                    ColorAnimation {
                        duration: Theme.animState
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                visible: root.sub !== ""
                text: root.sub
                color: Theme.fgDim
                font.family: Theme.fontFamily
                font.pixelSize: Theme.textMeta
                elide: Text.ElideRight
            }
        }

        // The trailing items, laid out here rather than by the caller so every row
        // in the shell spaces them the same way.
        Row {
            Layout.alignment: Qt.AlignVCenter
            spacing: Theme.gapTight

            children: root.trailing
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        enabled: root.available && root.interactive
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
