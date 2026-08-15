import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.Config
import qs.Services
import qs.Widgets

// Tasks. The process table, on Mod+M.
//
// Its own window rather than a Hub card or a drop-panel, for the reason SPEC §4.17
// gives Settings its own: this is a destination you open when something is wrong,
// work in, and close -- not a surface you glance at. It is also the only one in the
// shell whose content is a table, which is what a glance surface cannot hold.
//
// Built once and kept, like the launcher rather than like the drop panels. The cost
// is one hidden window with nothing running in it (Services/Tasks.qml samples nothing
// while `Panels.tasksOpen` is false), and the gain is that the surface you open
// because the machine is already struggling does not have to construct itself first.
PanelWindow {
    id: win

    // Hold the layer surface until the exit motion has painted. Without this the
    // close action unmaps the window before opacity can animate.
    readonly property bool shouldShow: Panels.tasksOpen
    property bool rendered: false

    visible: win.shouldShow || win.rendered

    onShouldShowChanged: {
        if (win.shouldShow) {
            win.rendered = true;
            retire.stop();
        } else if (win.rendered) {
            retire.restart();
        }
    }

    Timer {
        id: retire

        interval: shell.exitMs
        repeat: false
        onTriggered: {
            if (!win.shouldShow)
                win.rendered = false;
        }
    }

    WlrLayershell.namespace: "zephyr-tasks"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    // The open action snapshots niri's focused output, rather than inheriting the
    // last drop-panel's screen.
    screen: Panels.tasksScreen

    color: "transparent"
    exclusionMode: ExclusionMode.Ignore

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    // No scrim (DESIGN.md §2.1). Clicking outside dismisses.
    MouseArea {
        anchors.fill: parent
        onPressed: Panels.tasksOpen = false
    }

    Item {
        id: shell

        anchors.centerIn: parent
        width: Theme.tasksWidth
        height: Theme.tasksHeight

        opacity: win.shouldShow ? 1 : 0
        scale: win.shouldShow ? 1 : 0.98

        // Short even in Atmospheric, exactly as Settings is: the style's slow
        // dissolve is its signature on a surface you glance at, and a wait on one you
        // opened because something is already going wrong.
        readonly property int enterMs: Math.min(240, Style.t.animEnter)
        readonly property int exitMs: Math.min(220, Style.t.animExit)

        Behavior on opacity {
            NumberAnimation {
                duration: win.shouldShow ? shell.enterMs : shell.exitMs
                easing.type: Easing.OutCubic
            }
        }
        Behavior on scale {
            NumberAnimation {
                duration: win.shouldShow ? shell.enterMs : shell.exitMs
                easing.type: Easing.OutCubic
            }
        }

        focus: win.shouldShow
        Keys.onEscapePressed: Panels.tasksOpen = false

        MouseArea {
            anchors.fill: parent
            onPressed: mouse => mouse.accepted = true
        }

        Surface {
            anchors.fill: parent
            role: Surface.Role.Panel
            screen: win.screen
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Theme.padPanel
            spacing: Theme.spaceCard

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.gapTight

                // Not `monitor_heart`: that is a vitals glyph, and the readouts are
                // no longer what this window is. `stack` is the table.
                MaterialIcon {
                    Layout.alignment: Qt.AlignVCenter
                    name: "stack"
                    size: 15
                    color: Theme.fgDim
                }

                GroupLabel {
                    Layout.alignment: Qt.AlignVCenter
                    Layout.fillWidth: false
                    text: "Tasks"
                }

                Item {
                    Layout.fillWidth: true
                }

                IconButton {
                    Layout.alignment: Qt.AlignVCenter
                    Layout.leftMargin: Theme.gapTight
                    size: 22
                    icon: "close"
                    onClicked: Panels.tasksOpen = false
                }
            }

            // A caption, then the whole rest of the window. The order is the point:
            // this is a task killer with a system readout on it, not a system monitor
            // with a process list under it.
            SystemStrip {}

            ProcessCard {
                Layout.fillHeight: true
            }
        }
    }
}
