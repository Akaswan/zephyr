import QtQuick
import QtQuick.Layouts
import qs.Config

// The one accordion primitive. A recessed well that animates its own height and
// tears its content down when it closes.
//
// A Loader rather than an always-alive child, for the reason the earlier build found
// the hard way: collapsing has to destroy the content immediately, or a
// still-relayouting ColumnLayout keeps fighting the height animation from behind the
// clip and shows a one-frame jump on close.
//
// Dropping out of the layout entirely once closed (`visible`) is the other half: a
// collapsed expander that is merely zero-height still leaves its parent's spacing
// behind as a visible gap.
Item {
    id: root

    property bool expanded: false
    property Component sourceComponent: null
    property int pad: Theme.padWell

    Layout.fillWidth: true
    Layout.preferredHeight: root.expanded ? loader.implicitHeight + root.pad * 2 : 0

    visible: root.Layout.preferredHeight > 0
    opacity: root.expanded ? 1 : 0
    clip: true

    Behavior on Layout.preferredHeight {
        NumberAnimation {
            duration: Theme.animExpand
            easing.type: Easing.OutCubic
        }
    }

    Behavior on opacity {
        NumberAnimation {
            duration: Theme.animState
        }
    }

    Surface {
        anchors.fill: parent
        role: Surface.Role.Well
    }

    Loader {
        id: loader

        active: root.expanded
        sourceComponent: root.sourceComponent

        // Three sides, not four: the content sizes itself vertically and the well
        // follows it. Anchoring the bottom too would stretch the content to whatever
        // the animation happens to be passing through.
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: root.pad
        }
    }
}
