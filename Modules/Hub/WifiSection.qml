import QtQuick
import QtQuick.Layouts
import Quickshell.Networking
import qs.Config
import qs.Services
import qs.Widgets

// Every network the last scan found, connected-first then known-first then by signal.
// Tapping Connect on an unknown secured network drops down a password field rather than
// connecting blind.
ColumnLayout {
    id: root

    required property var wifiDevice

    Layout.fillWidth: true
    spacing: 4

    // Which network (by SSID) currently has its password field open.
    property string pendingSsid: ""

    readonly property var networks: {
        const ns = (root.wifiDevice?.networks?.values ?? []).filter(n => n);
        return ns.slice().sort((a, b) => {
            if (a.connected !== b.connected)
                return a.connected ? -1 : 1;
            if (a.known !== b.known)
                return a.known ? -1 : 1;
            return (b.signalStrength ?? 0) - (a.signalStrength ?? 0);
        });
    }

    function signalIcon(net): string {
        // Once associated, just show full bars. A network's own signalStrength can lag or
        // read low right after connecting, and "connected but showing a crossed-out wifi
        // icon" reads as broken.
        if (net.connected)
            return "wifi";
        // Some backends report 0-100, others 0.0-1.0. Normalise, or the thresholds below
        // silently fail against the wrong scale.
        const raw = net.signalStrength ?? 0;
        const pct = raw <= 1 ? raw * 100 : raw;
        if (pct >= 75)
            return "wifi";
        if (pct >= 45)
            return "wifi_2_bar";
        if (pct >= 1)
            return "wifi_1_bar";
        return "wifi_off";
    }

    function isSecure(net): bool {
        // Owe ("enhanced open") is transparent encryption -- no password prompt needed,
        // same as a plain open network.
        return net.security !== WifiSecurityType.Open && net.security !== WifiSecurityType.Owe && net.security !== WifiSecurityType.Unknown;
    }

    function statusOf(net): string {
        if (net.stateChanging)
            return "Working…";
        if (net.connected)
            return "Connected";
        if (net.known)
            return "Saved";
        return root.isSecure(net) ? "Secured" : "Open";
    }

    // The scanner is NetworkManager's state, not ours: nothing about this section going
    // away turns it off, so a single tap on Scan would leave the radio sweeping for the
    // rest of the session. Stopped on every way out -- collapsing the tile, closing the
    // panel -- and the half-typed password goes with it.
    function stopScan() {
        if (root.wifiDevice)
            root.wifiDevice.scannerEnabled = false;
        root.pendingSsid = "";
    }

    onVisibleChanged: if (!root.visible)
        root.stopScan()

    Component.onDestruction: root.stopScan()

    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.gapGroup

        GroupLabel {
            Layout.fillWidth: false
            text: "Wi-Fi"
        }

        Item {
            Layout.fillWidth: true
        }

        Chip {
            visible: Networking.wifiEnabled
            primary: true
            icon: root.wifiDevice?.scannerEnabled ? "wifi_find" : "sync"
            label: root.wifiDevice?.scannerEnabled ? "Scanning" : "Scan"
            onClicked: if (root.wifiDevice)
                root.wifiDevice.scannerEnabled = !root.wifiDevice.scannerEnabled
        }

        Toggle {
            checked: Networking.wifiEnabled
            onToggled: Networking.wifiEnabled = !Networking.wifiEnabled
        }
    }

    Repeater {
        model: Networking.wifiEnabled ? root.networks : []

        delegate: ColumnLayout {
            id: netCol
            required property var modelData
            required property int index

            readonly property bool expanded: root.pendingSsid === netCol.modelData.name
            readonly property bool busy: netCol.modelData.stateChanging

            Layout.fillWidth: true
            spacing: 4

            ListRow {
                icon: root.signalIcon(netCol.modelData)
                label: netCol.modelData.name
                sub: root.statusOf(netCol.modelData)
                on: netCol.modelData.connected
                interactive: false
                last: netCol.index === root.networks.length - 1

                trailing: [
                    MaterialIcon {
                        visible: root.isSecure(netCol.modelData)
                        name: "lock"
                        size: 12
                        color: Theme.fgDim
                    },
                    Chip {
                        visible: !netCol.busy
                        primary: !netCol.modelData.connected
                        label: netCol.modelData.connected ? "Disconnect" : "Connect"
                        onClicked: {
                            if (netCol.modelData.connected) {
                                netCol.modelData.disconnect();
                                return;
                            }
                            if (!netCol.modelData.known && root.isSecure(netCol.modelData)) {
                                root.pendingSsid = netCol.expanded ? "" : netCol.modelData.name;
                                return;
                            }
                            netCol.modelData.connect();
                        }
                    },
                    IconButton {
                        visible: netCol.modelData.known && !netCol.modelData.connected
                        size: 22
                        icon: "delete"
                        danger: true
                        onClicked: netCol.modelData.forget()
                    }
                ]
            }

            RowLayout {
                id: pwRow

                Layout.fillWidth: true
                Layout.leftMargin: 8
                Layout.rightMargin: 4
                Layout.bottomMargin: 4
                visible: netCol.expanded
                spacing: 6

                // Unlike a filter field, this row exists for every network in the list and
                // only becomes usable when its network is the expanded one -- so the
                // keyboard claim follows visibility, not lifetime.
                onVisibleChanged: Panels.wantKeyboard(pwRow, pwRow.visible)
                Component.onDestruction: Panels.wantKeyboard(pwRow, false)

                function submit() {
                    netCol.modelData.connectWithPsk(pwField.text);
                    root.pendingSsid = "";
                }

                Field {
                    id: pwField

                    icon: "lock"
                    placeholder: "Password"
                    password: true
                    inputFocus: netCol.expanded

                    onAccepted: pwRow.submit()
                    onCancelled: root.pendingSsid = ""
                }

                IconButton {
                    size: 26
                    icon: "arrow_forward"
                    onClicked: pwRow.submit()
                }
            }
        }
    }

    Note {
        Layout.bottomMargin: 2
        centered: true
        visible: !Networking.wifiEnabled || root.networks.length === 0
        text: !Networking.wifiEnabled ? "Wi-Fi is off" : ((root.wifiDevice?.scannerEnabled ?? false) ? "Scanning…" : "No networks found — tap Scan")
    }
}
