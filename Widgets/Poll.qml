import QtQuick
import Quickshell.Io

// Runs a shell command on an interval and exposes its parsed output. For system
// state Quickshell has no service for (rfkill, bluetoothctl's connected list, ...).
//
// `busy` is the part that matters on a battery-conscious shell: a poll whose
// command takes longer than its interval would otherwise queue a second process
// behind the first and keep going until the machine notices.
QtObject {
    id: root

    property int interval: 3000
    property var command: []
    property var parse: out => String(out ?? "").trim()
    property bool running: true
    property var value: null
    property bool busy: false

    signal updated

    function poll() {
        if (!root.running || root.busy || !command || command.length === 0)
            return;
        root.busy = true;
        proc.exec(command);
    }

    property Process proc: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                const parsed = root.parse(text);
                if (parsed !== root.value) {
                    root.value = parsed;
                    root.updated();
                }
                root.busy = false;
            }
        }
        onExited: root.busy = false
    }

    property Timer timer: Timer {
        interval: Math.max(250, root.interval)
        repeat: true
        running: root.running
        triggeredOnStart: true
        onTriggered: root.poll()
    }
}
