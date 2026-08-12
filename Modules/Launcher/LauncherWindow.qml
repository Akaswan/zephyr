import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.Config
import qs.Services
import qs.Widgets

// The launcher. One query box over one ranked list drawn from apps, a calculator and the
// clipboard -- SPEC §4.2's Spotlight shape rather than an app grid, and deliberately not a tab
// bar: the point is that you type and the right thing is at the top, whatever kind of thing it
// is.
//
// This is the most latency-sensitive surface in the shell, and two decisions come out of that.
// The ranking is synchronous over data already in memory (see Services/Launcher.qml). And this
// window is built once and kept, rather than loaded on open like the drop panels are -- a panel
// you open twice a day can afford to construct itself, a launcher you open forty times cannot.
// The cost of keeping it is one hidden window with no effects running; the cost of not keeping
// it is the one thing SPEC says this surface may never feel like.
PanelWindow {
    id: win

    // The launcher is kept built between uses, but its layer surface still
    // needs to remain mapped until its closing frames have painted.
    readonly property bool shouldShow: Panels.launcherOpen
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

    // Exclusive, unlike every other surface here, and this is the one place it is correct: the
    // launcher is *about* typing, it is opened deliberately, and there is nothing underneath it
    // that wants the next keystroke. The click-on-the-way-in cost that makes Exclusive wrong for
    // the drop panels does not apply to a surface nobody clicks into.
    WlrLayershell.namespace: "zephyr-launcher"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    // The open action snapshots niri's focused output. A launcher that opens on
    // the other monitor is a launcher you have to go and find.
    screen: Panels.launcherScreen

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
        onPressed: Launcher.close()
    }

    Item {
        id: shell

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top

        // A fifth of the way down rather than centred: a list that grows downward from a fixed
        // query box keeps the box under the cursor as results change, where a centred panel
        // would shift the box every time the result count did.
        anchors.topMargin: Math.round(parent.height * 0.18)

        width: Theme.launcherWidth
        height: body.implicitHeight + Theme.padPanel * 2

        opacity: win.shouldShow ? 1 : 0
        scale: win.shouldShow ? 1 : (Style.t.enterMode === "dissolve" ? Style.t.enterScale : 1)
        y: win.shouldShow ? 0 : (Style.t.enterMode === "float" ? Style.t.enterSlide : 0)

        // Deliberately shorter than a drop panel's entrance even in Atmospheric. The style's
        // 950ms dissolve is its signature on a surface you *look at*; on a surface you type into
        // it is 950ms of not being able to see what you typed.
        readonly property int enterMs: Math.min(220, Style.t.animEnter)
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
        Behavior on y {
            NumberAnimation {
                duration: win.shouldShow ? shell.enterMs : shell.exitMs
                easing.type: Easing.OutCubic
            }
        }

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
            id: body

            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                margins: Theme.padPanel
            }
            spacing: Theme.gapGroup

            Field {
                id: query

                icon: "search"
                placeholder: "Search apps, do sums, find a clipping"

                onEdited: text => Launcher.query = text
                onAccepted: Launcher.activate(Launcher.selected)
                onCancelled: Launcher.close()

                // Arrow keys and Tab move the selection. Handled on the field rather than on the
                // list because the field is what holds focus the whole time -- a list that took
                // focus to be navigable would take it away from the thing you are typing into.
                Keys.onUpPressed: Launcher.move(-1)
                Keys.onDownPressed: Launcher.move(1)
                Keys.onTabPressed: Launcher.move(1)
                Keys.onBacktabPressed: Launcher.move(-1)
            }

            // Focus has to be taken every time it opens, not once when it is built -- this window
            // is kept alive between opens, so Component.onCompleted fires exactly once and would
            // leave the second open unfocused.
            Connections {
                target: Panels
                function onLauncherOpenChanged() {
                    if (Panels.launcherOpen) {
                        query.text = "";
                        query.input.forceActiveFocus();
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Repeater {
                    model: Launcher.results

                    delegate: ResultRow {
                        required property var modelData
                        required property int index

                        result: modelData
                        selected: index === Launcher.selected
                        last: index === Launcher.results.length - 1

                        onClicked: Launcher.activate(index)
                        onHovered: Launcher.selected = index
                    }
                }
            }

            Note {
                visible: Launcher.results.length === 0
                centered: true
                text: !Launcher.query.length ? "Start typing" : (Launcher.searchingFiles ? "Searching files…" : "No match")
            }
        }
    }
}
