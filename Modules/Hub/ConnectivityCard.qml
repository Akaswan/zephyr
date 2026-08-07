import QtQuick
import QtQuick.Layouts
import Quickshell.Networking
import qs.Config
import qs.Services
import qs.Widgets

// Everything about how this machine is reaching the network: Wi-Fi, the USB-C ethernet
// dongle when it is plugged in, Bluetooth, and Tailscale.
//
// Four tiles at rest and one well underneath, rather than four expanding sections. The
// tile row is the glance -- "am I on Wi-Fi, is the VPN up" -- and only one detail panel is
// open at a time, which is what keeps the card from becoming the whole column.
//
// The ethernet tile is absent rather than disabled when no dongle is attached. SPEC §5 is
// explicit that this machine has no built-in NIC and the interface should be treated as it
// actually behaves: absent until something is plugged in, not a fixed always-there device
// showing "unplugged" forever.
Card {
    id: root

    // The card header names whichever link is actually carrying traffic, the same
    // ethernet-over-wifi priority StatusPill.qml uses in the bar.
    icon: root.ethernetDevice?.connected ? "lan" : "wifi"
    title: "NETWORK"

    // "" | "wifi" | "ethernet" | "bluetooth" | "vpn"
    property string open: ""

    function toggleSection(name: string) {
        root.open = root.open === name ? "" : name;
    }

    readonly property var devices: (Networking.devices?.values ?? []).filter(d => d)
    readonly property var wifiDevice: root.devices.find(d => d.type === DeviceType.Wifi) ?? null
    // `Wired`, not `Ethernet` -- see the same note in Modules/Bar/StatusPill.qml. With the
    // wrong spelling this tile was permanently invisible.
    readonly property var ethernetDevice: root.devices.find(d => d.type === DeviceType.Wired) ?? null

    readonly property var activeWifi: (root.wifiDevice?.networks?.values ?? []).find(n => n && n.connected) ?? null

    headerContent: Text {
        text: Networking.connectivity === NetworkConnectivity.Full ? "Online" : "Limited"
        color: Networking.connectivity === NetworkConnectivity.Full ? Theme.fgDim : Theme.warn
        font.family: Theme.fontFamily
        font.pixelSize: Theme.textMeta
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.gapGroup

        Tile {
            Layout.preferredWidth: 1
            icon: Networking.wifiEnabled ? "wifi" : "wifi_off"
            label: "Wi-Fi"
            value: {
                if (!Networking.wifiEnabled)
                    return "Off";
                return root.activeWifi?.name ?? "Not connected";
            }
            on: root.activeWifi !== null
            available: root.wifiDevice !== null
            expandable: true
            expanded: root.open === "wifi"

            onClicked: Networking.wifiEnabled = !Networking.wifiEnabled
            onExpandToggled: root.toggleSection("wifi")
        }

        Tile {
            Layout.preferredWidth: 1
            visible: root.ethernetDevice !== null
            icon: "lan"
            label: "Ethernet"
            value: root.ethernetDevice?.connected ? (root.ethernetDevice?.address ?? "Connected") : "Unplugged"
            on: root.ethernetDevice?.connected ?? false
            expandable: true
            expanded: root.open === "ethernet"

            onClicked: root.toggleSection("ethernet")
            onExpandToggled: root.toggleSection("ethernet")
        }

        Tile {
            Layout.preferredWidth: 1
            icon: Bt.enabled ? (Bt.connected ? "bluetooth_connected" : "bluetooth") : "bluetooth_disabled"
            label: "Bluetooth"
            value: Bt.status
            on: Bt.connected
            available: Bt.available
            expandable: Bt.available
            expanded: root.open === "bluetooth"

            onClicked: Bt.toggle()
            onExpandToggled: root.toggleSection("bluetooth")
        }
    }

    Expander {
        expanded: root.open === "wifi"
        sourceComponent: WifiSection {
            wifiDevice: root.wifiDevice
        }
    }

    Expander {
        expanded: root.open === "ethernet"
        sourceComponent: EthernetSection {
            device: root.ethernetDevice
        }
    }

    Expander {
        expanded: root.open === "bluetooth"
        sourceComponent: BluetoothSection {}
    }

    Expander {
        expanded: root.open === "vpn"
        sourceComponent: VpnSection {}
    }
}
