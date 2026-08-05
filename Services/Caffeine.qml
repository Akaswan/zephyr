pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Keeps the session awake by holding a logind inhibitor open for as long as
// the process lives -- no daemon, no config file, and it dies with the shell,
// so a crashed shell can never leave the machine permanently awake.
//
// idle:sleep in block mode is the pair that actually matters: idle alone still
// lets a timed suspend through, and sleep alone still lets the screen blank.
Singleton {
    id: root

    property bool active: false

    // 0 means indefinite. Anything else is minutes, and the timer below flips
    // `active` back off when it runs out.
    property int minutes: 0

    property double expiresAt: 0
    property int remainingSeconds: 0

    readonly property var durations: [
        {
            label: "30m",
            minutes: 30
        },
        {
            label: "1h",
            minutes: 60
        },
        {
            label: "2h",
            minutes: 120
        },
        {
            label: "Until off",
            minutes: 0
        }
    ]

    readonly property string status: {
        if (!root.active)
            return "Off";
        if (root.minutes === 0)
            return "Indefinite";
        const m = Math.floor(root.remainingSeconds / 60);
        const s = root.remainingSeconds % 60;
        if (m >= 60)
            return Math.floor(m / 60) + "h " + (m % 60) + "m left";
        return m + "m " + (s < 10 ? "0" : "") + s + "s left";
    }

    Process {
        running: root.active
        command: ["systemd-inhibit", "--what=idle:sleep", "--who=zephyr", "--why=Keep awake", "--mode=block", "sleep", "infinity"]
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.active && root.minutes > 0
        onTriggered: {
            root.remainingSeconds = Math.max(0, Math.round((root.expiresAt - Date.now()) / 1000));
            if (root.remainingSeconds <= 0)
                root.stop();
        }
    }

    function start(mins) {
        root.minutes = mins;
        root.expiresAt = mins > 0 ? Date.now() + mins * 60000 : 0;
        root.remainingSeconds = mins * 60;
        root.active = true;
    }

    function stop() {
        root.active = false;
        root.minutes = 0;
        root.expiresAt = 0;
        root.remainingSeconds = 0;
    }

    // The tile's plain tap: on means indefinite unless a duration was picked
    // from the expanded row.
    function toggle() {
        if (root.active)
            root.stop();
        else
            root.start(0);
    }
}
