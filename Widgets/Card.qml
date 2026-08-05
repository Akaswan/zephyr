import QtQuick
import QtQuick.Layouts
import qs.Config

// One section inside a panel: a header row, then a column of content.
//
// The header is part of the primitive rather than something each card builds, because
// every card in the shell has the same one -- a glyph, an uppercase title, optional
// trailing content -- and three cards that each spelled it out is three cards that
// spaced it differently.
//
// Architectural separates its cards with hairlines rather than gaps; the other two
// gap-separate them. That difference lives entirely in the token set: the layout here
// is one layout.
//
// The `chrome` wrapper below is the same trick Surface uses, for the same reason: a
// `default property alias` captures every child declared in the ordinary position,
// including this file's own. Left as plain children the header and the Surface would be
// re-parented into the content column -- and the column would end up inside itself.
Item {
    id: root

    property string icon: ""
    property string title: ""

    // Trailing header content: a device name, a disclosure button, a peak reading.
    property list<Item> headerContent

    property int pad: Theme.padPanel
    property alias spacing: col.spacing

    default property alias items: col.data

    Layout.fillWidth: true
    implicitHeight: body.implicitHeight + root.pad * 2

    readonly property Item chrome: Item {
        parent: root
        x: 0
        y: 0
        width: root.width
        height: root.height

        Surface {
            anchors.fill: parent
            role: Surface.Role.Card
        }

        ColumnLayout {
            id: body

            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                bottom: parent.bottom
                margins: root.pad
            }
            spacing: Theme.spaceCard

            RowLayout {
                Layout.fillWidth: true
                visible: root.title !== "" || root.headerContent.length > 0
                spacing: Theme.gapTight

                MaterialIcon {
                    Layout.alignment: Qt.AlignVCenter
                    visible: root.icon !== ""
                    name: root.icon
                    size: 13
                    color: Theme.fgDim
                }

                GroupLabel {
                    Layout.alignment: Qt.AlignVCenter
                    Layout.fillWidth: false
                    text: root.title
                }

                Item {
                    Layout.fillWidth: true
                }

                // Laid out here rather than by the caller, so a device name and a
                // disclosure button sit the same distance apart in every card.
                Row {
                    Layout.alignment: Qt.AlignVCenter
                    spacing: Theme.gapTight
                    children: root.headerContent
                }
            }

            ColumnLayout {
                id: col

                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: Theme.spaceCard
            }
        }
    }
}
