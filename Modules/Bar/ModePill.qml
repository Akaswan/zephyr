import QtQuick
import qs.Config
import qs.Services
import qs.Widgets

// Which of the two modes is live, and why. SPEC §4.1 asks for exactly this and is
// specific about the "why": "on battery, dGPU asleep" reads differently from "on battery,
// dGPU awake because you're still docked to power only", and the whole shell organises
// around that distinction.
//
// A readout, so it is a Well -- there is nothing to press, because Mode is derived from
// the hardware rather than chosen. Clicking opens the G14 panel, which is where the things
// that *do* change it live.
BarItem {
    id: root

    required property var screen

    interactive: true
    on: Mode.dgpuWasting

    onClicked: Panels.toggle("g14", root.screen)

    MaterialIcon {
        anchors.verticalCenter: parent.verticalCenter
        size: Theme.iconSize
        name: Mode.isDesktop ? "desktop_windows" : "laptop_chromebook"
        filled: Mode.isDesktop

        // The one dGPU state worth colouring: awake, driving nothing, on battery. Awake
        // while it drives a display is just what a laptop does, and colouring that would
        // train you to ignore the colour.
        color: Mode.dgpuWasting ? Theme.bad : root.contentColor
    }

    Text {
        anchors.verticalCenter: parent.verticalCenter
        text: Mode.isDesktop ? "Desktop" : "Laptop"
        color: Mode.dgpuWasting ? Theme.bad : root.contentColor
        font.family: Theme.fontFamily
        font.pixelSize: Theme.textMeta
        font.weight: Font.DemiBold
    }

    // A dot rather than the whole sentence: the detail belongs in the G14 panel, and a
    // pill that spelled out "On battery, internal panel only · dGPU asleep" would be
    // wider than everything else in the bar put together.
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: 4
        height: 4
        radius: 2
        // Awake and asleep separate by weight rather than by hue, for the same reason
        // the icon above does: a green dot that is green almost all day is one more
        // colour in the row and no information. Red still means the state the pill
        // exists to warn about.
        color: {
            if (Mode.dgpuWasting)
                return Theme.bad;
            return Theme.alpha(root.contentColor, G14.dgpu.state === "active" ? 1.0 : 0.35);
        }

        Behavior on color {
            ColorAnimation {
                duration: Theme.animState
            }
        }
    }
}
