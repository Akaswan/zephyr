import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Services
import qs.Widgets

// Paired and nearby Bluetooth devices.
//
// The battery of a connected device is shown inline rather than hidden a level down,
// because on this machine the thing you connect is a headset and "how much charge is left
// in it" is the only question you have about it after the first time.
ColumnLayout {
    id: root

    Layout.fillWidth: true
    spacing: 4

    // Discovery is the adapter's state, not this section's, so it has to be switched off
    // on every way out or a single tap on Scan leaves the radio sweeping for the session.
    function stopScan() {
        Bt.setDiscovering(false);
    }

    onVisibleChanged: if (!root.visible)
        root.stopScan()

    Component.onDestruction: root.stopScan()

    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.gapGroup

        GroupLabel {
            Layout.fillWidth: false
            text: "Bluetooth"
        }

        Item {
            Layout.fillWidth: true
        }

        Chip {
            visible: Bt.enabled
            primary: true
            icon: Bt.discovering ? "bluetooth_searching" : "sync"
            label: Bt.discovering ? "Scanning" : "Scan"
            onClicked: Bt.setDiscovering(!Bt.discovering)
        }

        Toggle {
            checked: Bt.enabled
            available: Bt.available
            onToggled: Bt.toggle()
        }
    }

    Repeater {
        model: Bt.enabled ? Bt.sorted : []

        delegate: ListRow {
            id: dev
            required property var modelData
            required property int index

            icon: Bt.iconFor(dev.modelData)
            label: dev.modelData.deviceName || dev.modelData.name || dev.modelData.address
            sub: {
                if (dev.modelData.pairing)
                    return "Pairing…";
                if (dev.modelData.connected)
                    return dev.modelData.batteryAvailable ? Math.round(dev.modelData.battery * 100) + "%" : "Connected";
                return dev.modelData.paired ? "Paired" : "Available";
            }
            badgeIcon: dev.modelData.connected && dev.modelData.batteryAvailable ? "battery_full" : ""
            badgeIconColor: Theme.batteryColor(dev.modelData.battery * 100)
            on: dev.modelData.connected
            interactive: false
            last: dev.index === Bt.sorted.length - 1

            trailing: [
                Chip {
                    visible: !dev.modelData.pairing
                    primary: !dev.modelData.connected
                    label: {
                        if (dev.modelData.connected)
                            return "Disconnect";
                        return dev.modelData.paired ? "Connect" : "Pair";
                    }
                    onClicked: {
                        if (dev.modelData.connected) {
                            dev.modelData.disconnect();
                        } else {
                            // Trusted so the device can reconnect on its own later without
                            // the agent having to authorize its profiles again -- including
                            // on a session where the shell (and so Services/BtAgent) is not
                            // running. It is not what makes pairing work: that is the agent.
                            dev.modelData.trusted = true;
                            if (dev.modelData.paired)
                                dev.modelData.connect();
                            else
                                dev.modelData.pair();
                        }
                    }
                },
                IconButton {
                    visible: dev.modelData.paired && !dev.modelData.connected
                    size: 22
                    icon: "delete"
                    danger: true
                    onClicked: dev.modelData.forget()
                }
            ]
        }
    }

    Note {
        Layout.bottomMargin: 2
        centered: true
        visible: !Bt.enabled || Bt.sorted.length === 0
        text: {
            if (!Bt.available)
                return "No Bluetooth adapter";
            if (!Bt.enabled)
                return "Bluetooth is off";
            return Bt.discovering ? "Scanning…" : "Nothing paired";
        }
    }
}
