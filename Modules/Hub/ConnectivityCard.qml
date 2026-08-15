import QtQuick
import QtQuick.Layouts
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

    // The card holds Bluetooth as well as the two network links, so it is named for what
    // they have in common rather than for one of them. The glyph is deliberately generic
    // for the same reason: a `wifi` glyph over a card whose third tile is a headset says
    // the card is about Wi-Fi, and the transport that is actually carrying traffic is
    // already named by the Wi-Fi and Ethernet tiles below.
    icon: "hub"
    title: "CONNECTIVITY"

    // "" | "wifi" | "ethernet" | "bluetooth" | "vpn"
    property string open: ""

    function toggleSection(name: string) {
        root.open = root.open === name ? "" : name;
    }

    readonly property var wifiDevice: Net.wifiDevice
    readonly property var ethernetDevice: Net.wiredDevice
    readonly property var activeWifi: Net.activeWifi

    // The header summarises the whole card, not the network half of it: the internet
    // verdict, then -- only when something is actually connected -- a Bluetooth glyph and
    // how many devices are on it. A bare "Online" under a title that also covers
    // Bluetooth reads as the Wi-Fi's status, which is the discrepancy this removes.
    //
    // Count rather than name: Bt.status already spells the single device's name on the
    // tile below, and a header is a glance, not a second copy of it.
    headerContent: [
        Text {
            // Four states, not two. "Limited" as the catch-all read as a fault whenever
            // NetworkManager simply had no verdict yet.
            anchors.verticalCenter: parent.verticalCenter
            text: Net.status
            color: Net.online ? Theme.fgDim : Theme.warn
            font.family: Theme.fontFamily
            font.pixelSize: Theme.textMeta
        },
        Dot {
            anchors.verticalCenter: parent.verticalCenter
            visible: Bt.connected
            tint: Theme.fgDim
        },
        MaterialIcon {
            anchors.verticalCenter: parent.verticalCenter
            visible: Bt.connected
            name: "bluetooth_connected"
            size: 13
            color: Theme.fgDim
        },
        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: Bt.connected
            text: Bt.connectedDevices.length
            color: Theme.fgDim
            font.family: Theme.fontFamily
            font.pixelSize: Theme.textMeta
        }
    ]

    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.gapGroup

        Tile {
            Layout.preferredWidth: 1
            icon: Net.wifiEnabled ? "wifi" : "wifi_off"
            label: "Wi-Fi"
            value: {
                if (!Net.wifiEnabled)
                    return "Off";
                return root.activeWifi?.name ?? "Not connected";
            }
            on: root.activeWifi !== null
            available: root.wifiDevice !== null
            expandable: true
            expanded: root.open === "wifi"

            onClicked: Net.toggleWifi()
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
