import QtQuick
import qs.Config
import qs.Services
import qs.Widgets

// Network, VPN, Bluetooth and volume in one pill rather than four. Click opens the Hub;
// scroll nudges the volume; the DND toggle lives here too.
//
// SPEC §4.3 is specific that do-not-disturb has to be a fast toggle in the bar and not
// buried a panel-open away, because the moment you want it is the moment before you share
// your screen. It is the right-click, so it costs no width and no second pill.
BarItem {
    id: root

    required property var screen

    onClicked: Panels.toggle("hub", root.screen)
    onRightClicked: Notifs.toggleDnd()

    on: Panels.isOpen("hub")

    onWheel: delta => Audio.step(delta > 0 ? 0.02 : -0.02)

    // Both halves of the network state come from Services/Net.qml, which is also what
    // the Hub's Network card reads. This pill used to derive it here -- and derived it
    // wrong: the glyph came from the link state alone and only the *colour* looked at
    // reachability, so a captive portal or a route to nowhere still drew a confident
    // Wi-Fi icon. The icon now changes with the state it is reporting.
    MaterialIcon {
        anchors.verticalCenter: parent.verticalCenter
        size: Theme.iconSize
        name: Net.icon
        // The bar's rule (CLAUDE.md, "Colour in the bar"): a working link is normal,
        // so it stays in the pill's own content colour. Only a fault earns a hue --
        // amber for limited or a portal -- and "off" is a weight, not a hue.
        color: {
            if (Net.limited)
                return Theme.warn;
            if (Net.offline)
                return Theme.fgDim;
            return root.contentColor;
        }
    }

    MaterialIcon {
        anchors.verticalCenter: parent.verticalCenter
        size: Theme.iconSize
        name: {
            if (!Bt.enabled)
                return "bluetooth_disabled";
            return Bt.connected ? "bluetooth_connected" : "bluetooth";
        }
        // A connected peripheral is an active transport in the same way as the network
        // link beside it. Enabled-but-idle stays neutral; disabled remains dim.
        color: !Bt.enabled ? Theme.fgDim : (Bt.connected ? Theme.accent : root.contentColor)
    }

    MaterialIcon {
        anchors.verticalCenter: parent.verticalCenter
        size: Theme.iconSize
        name: Audio.icon
        color: Audio.muted ? Theme.fgDim : root.contentColor
    }

    // DND rides in this pill rather than getting its own: it is a state you want to see
    // at a glance and change in one action, and both of those are true of the pill it is
    // in.
    MaterialIcon {
        anchors.verticalCenter: parent.verticalCenter
        visible: Notifs.dnd
        size: Theme.iconSize
        name: "notifications_paused"
        filled: true
        color: Theme.warn
    }
}
