import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.Config
import qs.Services
import qs.Widgets

// The on-screen display: volume, brightness, mic, caps lock, power profile. SPEC §4.6.
//
// One window, one record. Services/Osd.qml decides what is being shown and clears itself; this
// only renders it, which is why adding a sixth trigger is a line there and nothing here.
//
// Bottom-centre rather than top, because the top of the screen is where the bar and the toasts
// already are -- and an OSD that appears in the same place as a notification is an OSD you
// mistake for one.
PanelWindow {
    id: win

    required property var modelData

    screen: win.modelData
    color: "transparent"

    // Only the screen you are looking at. On a docked laptop that is usually the external one,
    // so it follows niri's focus rather than assuming the internal panel.
    readonly property bool primary: {
        const focused = Niri.focusedWindow;
        if (!focused)
            return win.screen?.name === "eDP-1" || Quickshell.screens.length === 1;
        return true;
    }

    visible: Osd.visible && win.showHere

    // Focus-following would flicker the OSD between screens as windows change; picking the
    // internal panel unless it is the only one is stable and right in every real case here.
    readonly property bool showHere: Quickshell.screens.length === 1 || win.screen?.name === "eDP-1"

    WlrLayershell.namespace: "zephyr-osd"
    WlrLayershell.layer: WlrLayer.Overlay

    // Never. An OSD that took focus would swallow the next keypress, which on a volume keybind
    // means the second press does nothing.
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    exclusionMode: ExclusionMode.Ignore

    // Full-screen with masked input, for the same reason the toast layer is: Frost positions the
    // wallpaper it samples by this item's offset within its window, which only lines up with the
    // output if the window covers it.
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    mask: Region {
        x: shell.x
        y: shell.y
        width: shell.width
        height: shell.height
    }

    Item {
        id: shell

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 24

        width: 260
        height: body.implicitHeight + Theme.padPanel * 2

        opacity: Osd.visible ? 1 : 0
        scale: Osd.visible ? 1 : (Style.t.enterMode === "dissolve" ? 0.96 : 1)

        Behavior on opacity {
            NumberAnimation {
                duration: Osd.visible ? Theme.animState : Theme.animExit
                easing.type: Style.t.easing
                easing.bezierCurve: Style.t.easingCurve
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: Theme.animState
                easing.type: Style.t.easing
                easing.bezierCurve: Style.t.easingCurve
            }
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

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.gapGroup

                MaterialIcon {
                    Layout.alignment: Qt.AlignVCenter
                    name: Osd.icon
                    size: 22
                    filled: true
                    color: Theme.accent
                }

                Text {
                    Layout.fillWidth: true
                    text: Osd.label
                    color: Theme.fg
                    font.family: Theme.monoFamily
                    font.pixelSize: Theme.textBody
                    font.weight: Font.DemiBold
                }
            }

            // Only the kinds that have a level. A caps-lock or profile OSD showing an empty
            // bar would be claiming to report a value it does not have -- the same reason
            // Meter treats -1 as "no reading" rather than as zero.
            Meter {
                visible: Osd.value >= 0
                thickness: 5
                ratio: Osd.value
                barColor: Theme.accent
            }
        }
    }
}
