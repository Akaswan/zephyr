import QtQuick
import Quickshell.Networking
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

    // Networking's own device list rather than an nmcli poll: the backend is already
    // watching NetworkManager over D-Bus, and shelling out every four seconds to learn
    // something the shell has in memory is a wakeup for nothing.
    readonly property var wifiDevice: (Networking.devices?.values ?? []).find(d => d && d.type === DeviceType.Wifi) ?? null
    readonly property var ethernetDevice: (Networking.devices?.values ?? []).find(d => d && d.type === DeviceType.Ethernet) ?? null

    readonly property bool ethernetUp: root.ethernetDevice?.connected ?? false
    readonly property bool wifiUp: root.wifiDevice?.connected ?? false

    readonly property string netIcon: {
        if (root.ethernetUp)
            return "lan";
        if (root.wifiUp)
            return "wifi";
        return Networking.wifiEnabled ? "wifi_off" : "wifi_off";
    }

    MaterialIcon {
        anchors.verticalCenter: parent.verticalCenter
        size: Theme.iconSize
        name: root.netIcon
        color: (root.ethernetUp || root.wifiUp) ? Theme.accent : Theme.fgDim
    }

    // Only when it is doing something. A VPN glyph that is always present is a glyph you
    // stop reading, and the whole point of surfacing Tailscale (SPEC §4.4) is that an
    // exit node changes where your traffic goes.
    MaterialIcon {
        anchors.verticalCenter: parent.verticalCenter
        visible: Vpn.up
        size: Theme.iconSize
        name: Vpn.exitNodeName ? "vpn_lock" : "vpn_key"
        color: Theme.accent
    }

    MaterialIcon {
        anchors.verticalCenter: parent.verticalCenter
        size: Theme.iconSize
        name: {
            if (!Bt.enabled)
                return "bluetooth_disabled";
            return Bt.connected ? "bluetooth_connected" : "bluetooth";
        }
        color: {
            if (!Bt.enabled)
                return Theme.fgDim;
            return Bt.connected ? Theme.accent : Theme.fg;
        }
    }

    MaterialIcon {
        anchors.verticalCenter: parent.verticalCenter
        size: Theme.iconSize
        name: Audio.icon
        color: Audio.muted ? Theme.fgDim : Theme.fg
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
