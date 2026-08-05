pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Screen colour temperature, driven by wlsunset.
//
// Deliberately not routed through DankMaterialShell's gamma backend even
// though it is running: everything in this shell has to keep working with DMS
// gone, and two shells fighting over the same gamma control would leave the
// screen wherever the loser stopped. wlsunset talks wlr-gamma-control
// directly and is a 32KB package.
Singleton {
    id: root

    // Set once at startup. Nothing here shells out if wlsunset is missing --
    // the tile just says so instead of failing silently.
    property bool available: false

    property bool enabled: false
    property int temperature: 4000

    readonly property int minTemp: 1000
    readonly property int maxTemp: 4000

    readonly property string status: {
        if (!root.available)
            return "Needs wlsunset";
        return root.enabled ? root.temperature + "K" : "Off";
    }

    Process {
        running: true
        command: ["bash", "-lc", "command -v wlsunset"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.available = String(text).trim().length > 0;
                if (!root.available)
                    root.enabled = false;
            }
        }
    }

    // wlsunset has no "just hold this temperature" mode -- it interpolates
    // between a day and a night value across a sunrise/sunset pair. Pinning
    // those one minute apart makes effectively the whole day "night", so the
    // night temperature is simply what the screen sits at. -T must stay
    // strictly above -t or wlsunset refuses to start, hence the +1.
    Process {
        id: proc
        command: ["wlsunset", "-t", String(root.temperature), "-T", String(root.temperature + 1), "-S", "00:00", "-s", "00:01", "-d", "1"]
    }

    // command: is only read when the process starts, so a temperature change
    // means stop, then start again on the next tick -- doing both in one go
    // races the old process's teardown and the new one bails out because the
    // gamma control is still held.
    Timer {
        id: restart
        interval: 120
        onTriggered: if (root.available && root.enabled)
            proc.running = true
    }

    function apply() {
        proc.running = false;
        restart.restart();
    }

    onEnabledChanged: root.apply()

    // Dragging the temperature slider fires continuously; HubSlider already
    // rate-limits the signal, and this only reacts to the settled value.
    function commit(temp) {
        root.temperature = Math.round(temp);
        if (root.enabled)
            root.apply();
    }

    function toggle() {
        if (!root.available)
            return;
        root.enabled = !root.enabled;
    }
}
