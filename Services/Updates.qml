pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Pending Arch updates. SPEC §4.1 lists this as a real gap once DMS is gone --
// nothing else on this machine surfaces it.
//
// `checkupdates` from pacman-contrib, which is the only correct way to ask: it
// syncs into a private database copy rather than touching /var/lib/pacman/sync, so
// it needs no root and cannot leave the system in the partial-upgrade state a bare
// `pacman -Sy` would. It is not installed yet, so the pill says so with the fix
// rather than going quietly dead.
//
// Polled on a long interval and *not* while on battery unless the user asks: this
// spawns a network sync, which is precisely the kind of background wakeup Laptop
// Mode exists to avoid. Every half hour on AC, never automatically on battery.
Singleton {
    id: root

    property bool available: false
    property var packages: []
    property bool checking: false
    property double lastChecked: 0

    readonly property int count: root.packages.length

    readonly property string status: {
        if (!root.available)
            return "Needs pacman-contrib";
        if (root.checking && root.lastChecked === 0)
            return "Checking…";
        if (root.count === 0)
            return "Up to date";
        return root.count + (root.count === 1 ? " update" : " updates");
    }

    Process {
        running: true
        command: ["bash", "-lc", "command -v checkupdates"]
        stdout: StdioCollector {
            onStreamFinished: root.available = String(text).trim().length > 0
        }
    }

    Process {
        id: proc
        command: ["bash", "-lc", "checkupdates 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                // checkupdates prints "name old -> new" per line and exits 2 with
                // no output when there is nothing pending, which is not an error.
                const rows = [];
                for (const line of String(text).trim().split("\n")) {
                    const m = line.match(/^(\S+)\s+(\S+)\s+->\s+(\S+)/);
                    if (m)
                        rows.push({
                            name: m[1],
                            from: m[2],
                            to: m[3]
                        });
                }
                root.packages = rows;
                root.lastChecked = Date.now();
            }
        }
        onExited: root.checking = false
    }

    function check() {
        if (!root.available || root.checking)
            return;
        root.checking = true;
        proc.running = true;
    }

    Timer {
        interval: 1800000                     // 30 minutes
        repeat: true
        running: root.available && Mode.onAc
        triggeredOnStart: true
        onTriggered: root.check()
    }
}
