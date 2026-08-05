import QtQuick
import QtQuick.Layouts
import qs.Config

// A plain recessed container that sizes to its content: a group of rows, a readout
// block, a form section.
//
// Distinct from Expander, which animates. A Well that is always open needs no Loader,
// no height animation and no clip, and giving it them means paying for three
// mechanisms that never fire.
//
// The `chrome` wrapper is the pattern explained in Surface.qml: a default property
// alias would otherwise swallow this file's own children.
Item {
    id: root

    property int pad: Theme.padWell
    property alias spacing: col.spacing

    default property alias items: col.data

    Layout.fillWidth: true
    implicitHeight: col.implicitHeight + root.pad * 2

    readonly property Item chrome: Item {
        parent: root
        x: 0
        y: 0
        width: root.width
        height: root.height

        Surface {
            anchors.fill: parent
            role: Surface.Role.Well
        }

        ColumnLayout {
            id: col

            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                margins: root.pad
            }
            spacing: Theme.gapTight
        }
    }
}
