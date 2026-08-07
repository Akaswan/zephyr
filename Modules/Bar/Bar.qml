import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Config
import qs.Services
import qs.Widgets

// The bar. The window itself draws nothing: every visible thing is a pill floating on
// the wallpaper, which is why there is no background and no border here.
//
// That is not only a look. A bar with its own full-width surface would be a Panel role
// spanning the screen, and in Atmospheric that means a full-width gradient and a
// full-width frost sample being composited on every output forever. Pills cost what
// pills cost.
PanelWindow {
    id: bar

    // Supplied by the Variants in shell.qml -- one Bar per screen.
    required property var modelData

    readonly property bool atTop: Theme.barPosition === "top"

    screen: bar.modelData
    color: "transparent"
    implicitHeight: Theme.barHeight

    WlrLayershell.namespace: "zephyr-bar"
    WlrLayershell.layer: WlrLayer.Top

    // The surface runs past the zone it reserves so a pressed pill is not clipped and
    // Atmospheric's glow has somewhere to bleed. Those extra pixels sit over the window
    // below, so input is masked back to the reserved region and clicks pass through.
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: Theme.barExclusive

    mask: Region {
        x: 0
        y: bar.atTop ? 0 : bar.height - Theme.barExclusive
        width: bar.width
        height: Theme.barExclusive
    }

    anchors {
        left: true
        right: true
        top: bar.atTop
        bottom: !bar.atTop
    }

    Item {
        id: content

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: Theme.barSideInset
        anchors.rightMargin: Theme.barSideInset

        height: Theme.barItemHeight

        // Slides out of the way for niri's overview (Mod+Tab, hot corner, four-finger
        // swipe) and back once it closes. The bar leaving and returning is the same
        // kind of change as a panel entrance, so it takes that duration rather than one
        // of its own.
        readonly property int restingY: bar.atTop ? Theme.barGap : bar.height - Theme.barGap - height
        readonly property int hiddenDistance: height + Theme.barGap + 20

        y: Niri.overviewOpen ? (bar.atTop ? restingY - hiddenDistance : restingY + hiddenDistance) : restingY

        Behavior on y {
            NumberAnimation {
                duration: Theme.animEnter
                easing.type: Style.t.easing
                easing.bezierCurve: Style.t.easingCurve
            }
        }

        // ---- left ----
        Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter

            // Zero, because MediaPill supplies its own leading gap as `leadGap` and
            // closes it as it collapses. A spacing here would leave a hole behind when
            // nothing is playing.
            spacing: 0

            Workspaces {
                visible: Settings.barModules.workspaces !== false
                screenName: bar.screen.name
            }

            MediaPill {
                visible: Settings.barModules.media !== false
                leadGap: Theme.gapGroup
                screen: bar.screen
            }
        }

        // ---- centre ----
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.gapGroup

            Clock {
                visible: Settings.barModules.clock !== false
                screen: bar.screen
            }
        }

        // ---- right ----
        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.gapGroup

            TrayPill {
                visible: Settings.barModules.tray !== false
            }

            UpdatesPill {
                visible: Settings.barModules.updates !== false && Updates.count > 0
                screen: bar.screen
            }

            NotifPill {
                visible: Settings.barModules.notifications !== false
                screen: bar.screen
            }

            ModePill {
                visible: Settings.barModules.mode !== false
                screen: bar.screen
            }

            PeripheralsPill {
                visible: Settings.barModules.peripherals !== false
            }

            G14Pill {
                visible: Settings.barModules.g14 !== false
                screen: bar.screen
            }

            StatusPill {
                visible: Settings.barModules.status !== false
                screen: bar.screen
            }
        }
    }
}
