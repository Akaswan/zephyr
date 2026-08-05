import QtQuick
import QtQuick.Layouts
import qs.Config

// One pill in the bar. Carries the whole bar interaction language so a new bar
// widget gets it for free.
//
// A Control when it does something, a Well when it is only a readout -- the same
// distinction as everywhere else in the shell, and the reason the media pill looks
// recessed while the status pill next to it looks pressable. `interactive: false` is
// what picks the Well.
//
// `collapsible` is here rather than in the widgets that need it because collapsing has
// to close the gap to its neighbour as well as its own width, and a pill that
// animated only its own width would leave a hole in the row where it used to be.
Item {
    id: root

    property bool interactive: true
    property bool on: false
    property bool available: true

    // Urgent rather than destructive, in the bar's case: the battery going critical is the only
    // unprompted colour change in a resting bar, and it tints the same way an active control
    // does rather than getting a treatment of its own.
    property bool danger: false
    property alias spacing: row.spacing

    // Padding inside the pill. A readout gets the same as a control -- they are the
    // same size class, and different insets would make the row's rhythm uneven.
    property int pad: Theme.padControl

    // Collapse-away support, for pills that come and go (now playing).
    property bool collapsible: false
    property bool expanded: true

    // The gap to the pill before this one, animated along with the width so the row
    // closes up cleanly rather than leaving a gap behind.
    property int leadGap: 0

    default property alias items: row.data

    signal clicked
    signal rightClicked
    signal wheel(real delta)

    readonly property real contentWidth: row.implicitWidth + root.pad * 2
    readonly property bool shown: !root.collapsible || root.expanded

    implicitWidth: root.shown ? root.contentWidth + root.leadGap : 0
    implicitHeight: Theme.barItemHeight

    // Clipped while collapsing so the content disappears behind the shrinking edge
    // rather than spilling out of it. Not clipped at rest, because Atmospheric's glow
    // has to bleed past the pill's bounds.
    clip: root.collapsible && root.implicitWidth < root.contentWidth + root.leadGap

    visible: root.implicitWidth > 0

    Behavior on implicitWidth {
        enabled: root.collapsible
        NumberAnimation {
            duration: Theme.animExpand
            easing.type: Easing.OutCubic
        }
    }

    Surface {
        id: surface

        anchors {
            left: parent.left
            leftMargin: root.leadGap
            right: parent.right
            top: parent.top
            bottom: parent.bottom
        }

        role: root.interactive ? Surface.Role.Control : Surface.Role.Well
        pill: true

        on: root.on
        danger: root.danger
        available: root.available
        hovered: root.interactive && ma.containsMouse
        pressed: root.interactive && ma.pressed

        // The bar sits at the screen edge with a few px of slack above it; a pill that
        // shrank on press would visibly detach from its neighbours in a tight row.
        scalesOnPress: false

        Row {
            id: row

            anchors.centerIn: parent
            spacing: Theme.gapTight
        }
    }

    MouseArea {
        id: ma

        anchors.fill: surface
        enabled: root.available && root.interactive
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor

        acceptedButtons: Qt.LeftButton | Qt.RightButton

        onClicked: mouse => {
            if (mouse.button === Qt.RightButton)
                root.rightClicked();
            else
                root.clicked();
        }

        onWheel: event => {
            root.wheel(event.angleDelta.y);
            event.accepted = true;
        }
    }

    // What the content should be coloured. Exposed so a bar widget's glyphs follow
    // the pill's own state without each one re-deriving it.
    readonly property color contentColor: surface.contentColor
    readonly property bool hovered: ma.containsMouse
}
