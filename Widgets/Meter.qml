import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import qs.Config

// A read-only bar. Not a Groove: there is nothing to drag, so it takes the flat
// gauge scrim rather than the Well plane.
//
// The distinction is the reason Theme.gauge exists separately from the Well tone: a
// meter is a hairline drawn *inside* a surface that is itself often recessed, so it
// needs a scrim that darkens whatever it lands on. A tone that matches its own
// ground would simply disappear.
//
// `ratio: -1` means "no reading", which is a real state on this machine -- a sleeping
// dGPU reports no temperature, and an invented zero would read as cold rather than as
// absent.
Item {
    id: root

    property real ratio: 0
    property color barColor: Theme.accent
    property int thickness: 3

    readonly property bool hasValue: root.ratio >= 0

    Layout.fillWidth: true
    implicitHeight: root.thickness

    ClippingRectangle {
        anchors.fill: parent
        radius: height / 2
        color: Theme.gauge
        antialiasing: true
        visible: root.hasValue

        Rectangle {
            height: parent.height
            width: parent.width * Math.max(0, Math.min(1, root.ratio))
            radius: height / 2
            color: root.barColor
            antialiasing: true

            Behavior on width {
                NumberAnimation {
                    duration: Theme.animMeter
                    easing.type: Easing.OutCubic
                }
            }

            Behavior on color {
                ColorAnimation {
                    duration: Theme.animState
                }
            }
        }
    }
}
