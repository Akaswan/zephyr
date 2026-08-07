import QtQuick
import QtQuick.Layouts
import qs.Config

// One readout: a glyph, a caption, a big number with a unit, and optionally a bar
// under it.
//
// A Well, not a Control, and that is the whole design of this widget. A stat is
// something you read, so it has to look inert before you try clicking it -- which is
// exactly the Control/Well distinction from DESIGN.md §1.1. A grid of these next to a
// row of tiles is where the two planes are compared side by side, so getting the
// depth cue backwards here is immediately visible.
Item {
    id: root

    property string icon: ""
    property string label: ""
    property string value: "--"
    property string suffix: ""

    // -1 means no bar at all, which is different from 0.
    property real ratio: -1
    property color barColor: Theme.accent
    property color iconColor: Theme.fgDim
    property color valueColor: Theme.fg

    Layout.fillWidth: true
    implicitHeight: col.implicitHeight + Theme.padControl * 2

    Surface {
        anchors.fill: parent
        role: Surface.Role.Well
    }

    ColumnLayout {
        id: col

        anchors.fill: parent
        anchors.margins: Theme.padControl
        spacing: 4

        RowLayout {
            Layout.fillWidth: true
            spacing: 5

            MaterialIcon {
                Layout.alignment: Qt.AlignVCenter
                visible: root.icon !== ""
                name: root.icon
                size: 11
                color: root.iconColor
            }

            GroupLabel {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                micro: true
                text: root.label
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 3

            Text {
                Layout.alignment: Qt.AlignBottom
                text: root.value
                color: root.valueColor
                font.family: Theme.monoFamily
                font.pixelSize: Theme.textLarge
                font.weight: Font.DemiBold

                Behavior on color {
                    ColorAnimation {
                        duration: Theme.animState
                    }
                }
            }

            Text {
                Layout.alignment: Qt.AlignBottom
                Layout.bottomMargin: 1
                visible: root.suffix !== ""
                text: root.suffix
                color: Theme.fgDim
                font.family: Theme.monoFamily
                font.pixelSize: Theme.textMeta
            }

            Item {
                Layout.fillWidth: true
            }
        }

        Meter {
            Layout.fillWidth: true
            Layout.topMargin: 1
            visible: root.ratio >= 0
            ratio: root.ratio
            barColor: root.barColor
        }
    }
}
