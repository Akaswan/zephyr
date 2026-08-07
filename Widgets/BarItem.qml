import QtQuick
import QtQuick.Layouts
import qs.Config

// One pill in the bar. Carries the whole bar interaction language so a new bar
// widget gets it for free.
//
// Every pill is a Control, including the ones that only read something out. The bar is
// a single row of objects at one elevation, and the Control/Well distinction -- correct
// as it is inside a panel -- put the peripherals pill on a visibly different tone from
// the seven around it, which read as a rendering fault rather than as "this one is not
// pressable". `interactive: false` still governs the cursor, the hover and press
// channels, and the MouseArea; it just no longer changes the surface.
//
// `collapsible` is here rather than in the widgets that need it because collapsing has
// to close the gap to its neighbour as well as its own width, and a pill that
// animated only its own width would leave a hole in the row where it used to be.
Item {
    id: root

    property bool interactive: true
    property bool on: false
    property bool available: true

    // Urgent rather than destructive: a bar item can carry a destructive state without
    // becoming a separate visual language from active controls.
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

    // Declared before the Surface, so it sits *under* the pill's content rather than over
    // it. That ordering is the whole reason a pill can be pressable and still hold
    // controls of its own: DESIGN.md §2.5 says the inner MouseArea takes the grab, and an
    // outer one stacked on top takes it first instead -- which is how the media pill's
    // transport buttons would stop responding the moment the pill itself became clickable.
    // Items that do not accept mouse events are transparent to them, so everything that is
    // not a nested control still falls through to here.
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

    Surface {
        id: surface

        anchors {
            left: parent.left
            leftMargin: root.leadGap
            right: parent.right
            top: parent.top
            bottom: parent.bottom
        }

        role: Surface.Role.Control
        pill: true

        // The bar has no background of its own (Modules/Bar/Bar.qml), so this Control is
        // composited straight onto the desktop and has to supply the ground a Control
        // inside a panel gets for free. See Widgets/Surface.qml's `floating`.
        floating: true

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

    // What the content should be coloured. Exposed so a bar widget's glyphs follow
    // the pill's own state without each one re-deriving it.
    readonly property color contentColor: surface.contentColor
    readonly property bool hovered: ma.containsMouse
}
