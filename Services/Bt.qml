pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Bluetooth

// Bluetooth, over Quickshell's own BlueZ binding rather than by polling `bluetoothctl`
// and `rfkill` the way the earlier build did. Three subprocesses every four seconds to
// learn something already sitting on D-Bus is exactly the kind of wakeup SPEC §3 rules
// out, and it was also why the bar's Bluetooth glyph lagged a connection by a few
// seconds.
//
// Named Bt, not Bluetooth: the module already exports a `Bluetooth` singleton, and a
// same-named local one is silently shadowed with every read coming back undefined.
Singleton {
    id: root

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool available: root.adapter !== null

    readonly property bool enabled: root.adapter?.enabled ?? false
    readonly property bool discovering: root.adapter?.discovering ?? false

    readonly property var devices: (root.adapter?.devices?.values ?? []).filter(d => d)

    // Connected first, then paired, then whatever the scan turned up -- sorted by name
    // within each group so the list does not reshuffle as signal strengths move.
    readonly property var sorted: root.devices.slice().sort((a, b) => {
        if (a.connected !== b.connected)
            return a.connected ? -1 : 1;
        if (a.paired !== b.paired)
            return a.paired ? -1 : 1;
        return String(a.name ?? "").localeCompare(String(b.name ?? ""));
    })

    readonly property var connectedDevices: root.devices.filter(d => d.connected)
    readonly property bool connected: root.connectedDevices.length > 0

    readonly property string status: {
        if (!root.available)
            return "No adapter";
        if (!root.enabled)
            return "Off";
        if (root.connected) {
            const names = root.connectedDevices.map(d => d.deviceName || d.name).filter(n => n);
            return names.length === 1 ? names[0] : names.length + " connected";
        }
        return root.discovering ? "Scanning…" : "On";
    }

    // The battery of whatever is connected and reports one -- which on this machine is
    // the thing you actually want to know about a headset, and the reason the earlier
    // build's Bluetooth row felt thin.
    readonly property var batteryDevice: root.connectedDevices.find(d => d.batteryAvailable) ?? null

    function toggle() {
        if (root.adapter)
            root.adapter.enabled = !root.adapter.enabled;
    }

    // Discovery is the adapter's state, not ours: nothing about a panel closing turns it
    // off, so a single tap on Scan would otherwise leave the radio sweeping for the rest
    // of the session.
    function setDiscovering(on: bool) {
        if (root.adapter)
            root.adapter.discovering = on;
    }

    function iconFor(device): string {
        const icon = String(device?.icon ?? "");
        if (icon.indexOf("headset") >= 0 || icon.indexOf("headphone") >= 0)
            return "headphones";
        if (icon.indexOf("audio") >= 0 || icon.indexOf("speaker") >= 0)
            return "speaker";
        if (icon.indexOf("mouse") >= 0)
            return "mouse";
        if (icon.indexOf("keyboard") >= 0)
            return "keyboard";
        if (icon.indexOf("phone") >= 0)
            return "smartphone";
        if (icon.indexOf("watch") >= 0)
            return "watch";
        return "bluetooth";
    }
}
