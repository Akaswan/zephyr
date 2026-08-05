pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// A live audio spectrum, courtesy of cava.
//
// Gated on demand, which is a change from the earlier build and the right one for this
// shell: cava is a process producing a frame sixty times a second, and each frame drives
// a QML animation. Running it while nothing is playing is the single most expensive idle
// thing the old bar did, and SPEC §3 makes "poll only what's on screen" the default
// rather than a trick one service uses.
//
// So `enabled` is refcounted by whoever wants bars, and the process exits when the last
// one stops asking. On battery it is off entirely: a spectrum analyser is decoration, and
// Laptop Mode's whole premise is that decoration does not get to spin the fans.
Singleton {
    id: root

    readonly property int barCount: 6
    property var bars: Array(root.barCount).fill(0)

    property bool available: false

    // Whoever wants a spectrum adds itself here. A list rather than a bool because the
    // bar and the lock screen can both want one, and whichever stops asking second is the
    // one that should shut cava down.
    property var claimants: []

    readonly property bool wanted: root.claimants.length > 0

    // Desktop Mode only, unless the machine is plugged in. Not a hard rule anyone will
    // miss -- the bars are the first thing you would turn off yourself.
    readonly property bool allowed: root.available && Mode.onAc

    readonly property bool enabled: root.wanted && root.allowed

    function want(who, on: bool) {
        if (!who)
            return;
        const held = root.claimants.indexOf(who) >= 0;
        if (on === held)
            return;
        root.claimants = on ? root.claimants.concat([who]) : root.claimants.filter(c => c !== who);
    }

    Process {
        running: true
        command: ["bash", "-lc", "command -v cava"]
        stdout: StdioCollector {
            onStreamFinished: root.available = String(text).trim().length > 0
        }
    }

    Process {
        id: proc

        running: root.enabled

        // The monitor source is resolved at start time, so switching output devices
        // mid-session does not follow along until this restarts -- which the
        // `defaultSink` watcher below arranges.
        command: ["bash", "-c", `
            SRC="$(pactl get-default-sink).monitor"
            CONF=$(mktemp)
            cat > "$CONF" <<EOF
[general]
bars = ${root.barCount}

[input]
method = pulse
source = $SRC
channels = mono

[output]
method = raw
raw_target = /dev/stdout
data_format = ascii
ascii_max_range = 7
bar_delimiter = 59
frame_delimiter = 10
EOF
            exec cava -p "$CONF"
        `]

        stdout: SplitParser {
            onRead: line => {
                const parts = line.split(";").filter(p => p.length > 0).map(Number);
                if (parts.length === root.barCount)
                    root.bars = parts;
            }
        }

        // Flat bars the moment it stops, rather than leaving the last frame frozen
        // mid-spectrum, which reads as a hung visualiser rather than as a stopped one.
        onExited: root.bars = Array(root.barCount).fill(0)
    }

    // A sink change means the monitor cava is reading no longer exists. Restarting is the
    // only way to follow it, so it is done deliberately rather than left broken -- on
    // this machine the default sink swaps to a Bluetooth headset routinely.
    readonly property var defaultSink: Audio.sink
    onDefaultSinkChanged: if (root.enabled)
        restart.restart()

    Timer {
        id: restart
        interval: 400
        onTriggered: {
            proc.running = false;
            proc.running = Qt.binding(() => root.enabled);
        }
    }
}
