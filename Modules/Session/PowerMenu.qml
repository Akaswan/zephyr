import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.Config
import qs.Services
import qs.Widgets

// The standalone power menu, for a keybind. SPEC §4.8.
//
// The same actions the Hub's header unfolds -- Services/Session.qml owns the list, so there is
// one place that knows how to log out and one place that knows it needs confirming. This is a
// second *surface* for it, not a second implementation, and it exists because reaching a power
// menu should not require opening a control panel first.
PanelWindow {
    id: win

    visible: Panels.powerMenuOpen

    WlrLayershell.namespace: "zephyr-power"
    WlrLayershell.layer: WlrLayer.Overlay

    // Exclusive, so Escape closes it. A power menu that cannot be dismissed from the keyboard is
    // a power menu you have to click your way out of while it offers to shut the machine down.
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    // Follows whichever output the shell was last used on rather than letting the compositor
    // pick: a launcher that opens on the other monitor is a launcher you have to go and find.
    screen: Panels.screen

    color: "transparent"
    exclusionMode: ExclusionMode.Ignore

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    MouseArea {
        anchors.fill: parent
        onPressed: Panels.powerMenuOpen = false
    }

    Item {
        id: shell

        anchors.centerIn: parent
        width: 480
        height: body.implicitHeight + Theme.padPanel * 2

        opacity: Panels.powerMenuOpen ? 1 : 0
        scale: Panels.powerMenuOpen ? 1 : 0.97

        Behavior on opacity {
            NumberAnimation {
                duration: Math.min(220, Style.t.animEnter)
                easing.type: Easing.OutCubic
            }
        }
        Behavior on scale {
            NumberAnimation {
                duration: Math.min(220, Style.t.animEnter)
                easing.type: Easing.OutCubic
            }
        }

        focus: Panels.powerMenuOpen
        Keys.onEscapePressed: Panels.powerMenuOpen = false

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
            spacing: Theme.spaceCard

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.gapTight

                GroupLabel {
                    Layout.fillWidth: false
                    text: "Session"
                }

                Item {
                    Layout.fillWidth: true
                }

                Text {
                    text: Mode.isDesktop ? "Desktop Mode" : "Laptop Mode"
                    color: Theme.fgDim
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.textMeta
                }
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 4
                columnSpacing: Theme.gapGroup
                rowSpacing: Theme.gapGroup

                Repeater {
                    model: Session.actions

                    delegate: PushButton {
                        id: btn
                        required property var modelData

                        Layout.preferredWidth: 1

                        icon: btn.modelData.icon
                        label: btn.armed ? "Confirm?" : btn.modelData.label
                        danger: btn.modelData.danger === true

                        Timer {
                            id: armTimer
                            interval: 3000
                            onTriggered: btn.armed = false
                        }

                        onClicked: {
                            if (btn.modelData.confirm !== true) {
                                Session.run(btn.modelData);
                                Panels.powerMenuOpen = false;
                                return;
                            }
                            if (btn.armed) {
                                armTimer.stop();
                                btn.armed = false;
                                Session.run(btn.modelData);
                                Panels.powerMenuOpen = false;
                            } else {
                                btn.armed = true;
                                armTimer.restart();
                            }
                        }
                    }
                }
            }

            Note {
                text: "Suspend locks first in Laptop Mode. Esc closes."
            }
        }
    }
}
