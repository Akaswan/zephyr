import QtQuick
import QtQuick.Layouts
import Quickshell.Networking
import qs.Config
import qs.Services
import qs.Widgets

// Every network the last scan found, connected-first then known-first then by signal.
// Tapping Connect on an unknown secured network drops down a password field rather than
// connecting blind.
//
// Three things had to be true before this was usable at all, and none of them were:
//
// 1. The list has to hold still while you type in it. `networks` is a JS array, and a
//    Repeater rebuilds *every* delegate when the array instance changes -- so a signal
//    strength update (they arrive constantly, and continuously while scanning) destroyed
//    the password field mid-word, along with whatever had been typed into it. The list is
//    frozen while a password row is open, which is the entire fix; see `displayed`.
// 2. The surface has to actually hold the keyboard. OnDemand is what a layer surface
//    normally wants, but niri hands an on-demand surface keyboard focus when it *maps* --
//    switching a mapped surface to OnDemand does not retroactively focus it, so keys kept
//    going to the window underneath. The claim now asks for Exclusive (see
//    Widgets/DropPanel.qml), which is unconditional, and the click that opened the field
//    has already happened so it costs nothing on the way in.
// 3. A wrong password has to say so. NetworkManager asks a *secret agent* for credentials
//    when a connection has none, and DMS was running one -- which is why "Connect" used to
//    put a foreign dialog on screen. With that gone, nothing else would have reported a
//    failure at all.
ColumnLayout {
    id: root

    required property var wifiDevice

    Layout.fillWidth: true
    spacing: 4

    // Which network (by SSID) currently has its password field open.
    property string pendingSsid: ""

    // Why the last attempt failed, by SSID, so the row that failed is the row that says
    // so. Cleared when that row is reopened.
    property var failures: ({})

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

    // The model the Repeater actually gets. Held at whatever it was the moment a password
    // row opened: re-sorting under an open field rebuilds the delegate that owns it.
    property var frozen: null

    onPendingSsidChanged: root.frozen = root.pendingSsid === "" ? null : root.networks

    readonly property var displayed: root.frozen ?? root.networks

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
        if (root.failures[net.name])
            return root.failures[net.name];
        if (net.known)
            return "Saved";
        return root.isSecure(net) ? "Secured" : "Open";
    }

    function describeFailure(reason): string {
        switch (reason) {
        case ConnectionFailReason.NoSecrets:
            return "Wrong password";
        case ConnectionFailReason.WifiAuthTimeout:
            return "Authentication timed out";
        case ConnectionFailReason.WifiNetworkLost:
            return "Network went away";
        case ConnectionFailReason.WifiClientDisconnected:
            return "Disconnected";
        }
        return "Could not connect";
    }

    function noteFailure(ssid: string, reason) {
        const next = Object.assign({}, root.failures);
        next[ssid] = root.describeFailure(reason);
        root.failures = next;
    }

    function clearFailure(ssid: string) {
        if (root.failures[ssid] === undefined)
            return;
        const next = Object.assign({}, root.failures);
        delete next[ssid];
        root.failures = next;
    }

    // Opening a password row also stops the scan. Not only to hold the list still -- the
    // freeze above does that -- but because a scan is a radio sweep, and re-associating
    // while one is in flight is how an authentication attempt times out for no reason.
    function askFor(net) {
        Net.setScanning(false);
        root.clearFailure(net.name);
        root.pendingSsid = net.name;
    }

    // The scanner is NetworkManager's state, not ours: nothing about this section going
    // away turns it off, so a single tap on Scan would leave the radio sweeping for the
    // rest of the session. Stopped on every way out -- collapsing the tile, closing the
    // panel -- and the half-typed password goes with it.
    function stopScan() {
        Net.setScanning(false);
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
            visible: Net.wifiEnabled
            primary: true
            icon: Net.scanning ? "wifi_find" : "sync"
            label: Net.scanning ? "Scanning" : "Scan"
            onClicked: Net.setScanning(!Net.scanning)
        }

        Toggle {
            checked: Net.wifiEnabled
            onToggled: Net.toggleWifi()
        }
    }

    Repeater {
        model: Net.wifiEnabled ? root.displayed : []

        delegate: ColumnLayout {
            id: netCol
            required property var modelData
            required property int index

            readonly property bool expanded: root.pendingSsid === netCol.modelData.name
            readonly property bool busy: netCol.modelData.stateChanging

            Layout.fillWidth: true
            spacing: 4

            // The only place a failed attempt is reported now that no secret agent is
            // running to do it. Bound per delegate rather than per section because the
            // signal is on the network object.
            Connections {
                target: netCol.modelData

                function onConnectionFailed(reason) {
                    root.noteFailure(netCol.modelData.name, reason);
                    // Straight back to the field with the wrong password in it, which is
                    // the only useful next step and saves a second tap on Connect.
                    if (reason === ConnectionFailReason.NoSecrets && root.isSecure(netCol.modelData))
                        root.pendingSsid = netCol.modelData.name;
                }
            }

            ListRow {
                icon: root.signalIcon(netCol.modelData)
                label: netCol.modelData.name
                sub: root.statusOf(netCol.modelData)
                on: netCol.modelData.connected
                interactive: false
                last: netCol.index === root.displayed.length - 1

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
                                if (netCol.expanded)
                                    root.pendingSsid = "";
                                else
                                    root.askFor(netCol.modelData);
                                return;
                            }
                            root.clearFailure(netCol.modelData.name);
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
                onVisibleChanged: {
                    Panels.wantKeyboard(pwRow, pwRow.visible);
                    // `inputFocus: true` alone sets the item's focus flag; the window has
                    // only just been given keyboard focus, so the focus object has to be
                    // claimed explicitly or the first keystrokes go nowhere.
                    if (pwRow.visible)
                        Qt.callLater(() => pwField.input.forceActiveFocus());
                }
                Component.onDestruction: Panels.wantKeyboard(pwRow, false)

                function submit() {
                    if (pwField.text.length === 0)
                        return;
                    root.clearFailure(netCol.modelData.name);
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
        visible: !Net.wifiEnabled || root.displayed.length === 0
        text: !Net.wifiEnabled ? "Wi-Fi is off" : (Net.scanning ? "Scanning…" : "No networks found — tap Scan")
    }
}
