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
    // `DeviceType.Wired`, not `Ethernet`: the enum is None | Wifi | Wired, so the old
    // spelling resolved to undefined and no device ever matched -- which is why a plugged
    // dongle still showed the Wi-Fi glyph here and no Ethernet tile in the Hub at all.
    readonly property var wifiDevice: (Networking.devices?.values ?? []).find(d => d && d.type === DeviceType.Wifi) ?? null
    readonly property var ethernetDevice: (Networking.devices?.values ?? []).find(d => d && d.type === DeviceType.Wired) ?? null

    readonly property bool ethernetUp: root.ethernetDevice?.connected ?? false
    readonly property bool wifiUp: root.wifiDevice?.connected ?? false
    readonly property bool internetLimited: Networking.connectivity === NetworkConnectivity.Portal
                                        || Networking.connectivity === NetworkConnectivity.Limited
    readonly property bool internetOffline: Networking.connectivity === NetworkConnectivity.None

    readonly property string netIcon: {
        // The glyph says how this machine is connected, not whether that route happens
        // to reach the Internet. Keeping that identity when a route is limited means a
        // USB ethernet connection stays recognisable as ethernet rather than turning
        // into a misleading Wi-Fi warning glyph.
        if (root.ethernetUp)
            return "lan";
        if (root.wifiUp)
            return "wifi";
        return "wifi_off";
    }

    // The connection that carries the machine is a useful, persistent status marker,
    // so it gets the primary colour. The fault ladder still wins: a connected-but-
    // limited route is amber, and no active link is dimmed.
    readonly property color netColor: {
        if (root.internetLimited)
            return Theme.warn;
        if (root.internetOffline)
            return Theme.fgDim;
        if (!root.ethernetUp && !root.wifiUp)
            return Theme.fgDim;
        return Theme.accent;
    }

    MaterialIcon {
        anchors.verticalCenter: parent.verticalCenter
        size: Theme.iconSize
        name: root.netIcon
        color: root.netColor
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
