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

    // No plate at all, for an expander that unfolds a group of *controls* rather than a
    // value: the Hub's session grid is eight buttons, and a plate behind them is a fill
    // layer nothing else on that card has. Panel -> Card -> Well -> Control is one step
    // denser than the Panel -> Card -> Control every tile beside it stacks, which reads as
    // that one region being greyer and less translucent than the rest of the panel. With
    // it off the buttons sit on the card exactly as the tiles do, so the pad goes too --
    // the card's own spacing is the gap.
    property bool plate: true
    property int pad: root.plate ? Theme.padWell : 0

    // A Well is right for nearly every expander in the shell, because nearly every one of
    // them sits inside a Card and holds a value: a volume list, a lighting effect, a fan
    // trace. It is wrong for the one that holds a *form*. A Field is itself a Well, and a
    // Well on a Well is the same fill twice -- in Atmospheric that is literally the same
    // colour, so the field's pill disappears and the placeholder floats on nothing. Such
    // an expander asks for Card instead and gets the §6 relationship back.
    property int role: Surface.Role.Well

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
        role: root.role
        visible: root.plate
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
