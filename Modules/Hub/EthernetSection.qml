import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Widgets

// The USB-C ethernet dongle, when one is attached.
//
// Short on purpose. There is nothing to choose here -- a wired link either has carrier or
// it doesn't -- so this is a readout plus the one control that matters, which is being able
// to take it down without unplugging it.
ColumnLayout {
    id: root

    required property var device

    Layout.fillWidth: true
    spacing: Theme.gapTight

    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.gapGroup

        GroupLabel {
            Layout.fillWidth: false
            text: "Ethernet"
        }

        Item {
            Layout.fillWidth: true
        }

        Chip {
            visible: root.device?.connected ?? false
            label: "Disconnect"
            onClicked: root.device?.disconnect()
        }
    }

    ListRow {
        icon: root.device?.connected ? "lan" : "settings_ethernet"
        label: root.device?.name ?? "No adapter"
        sub: root.device?.connected ? (root.device?.address ?? "Connected") : "No carrier"
        on: root.device?.connected ?? false
        interactive: false
        last: true
    }

    // No built-in NIC on this machine -- whatever is here came in on the USB-C dongle. That
    // is a fact about the hardware, not something the panel has to say out loud every time.
}
