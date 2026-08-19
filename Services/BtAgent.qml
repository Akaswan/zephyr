pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The BlueZ pairing agent, held for the shell's lifetime. See bin/zephyr-bt-agent
// for what an agent is for and why nothing here can be it.
//
// The short version: Quickshell's Bluetooth binding drives BlueZ but exports no
// org.bluez.Agent1, and it cannot -- Quickshell publishes no D-Bus objects of its
// own, the same limit that makes Services/Idle.qml shell out to `gdbus monitor`
// instead of binding login1. With no agent registered anywhere, bluetoothd has
// nobody to ask about a pairing, so a device either gets refused outright
// ("Authentication Rejected") or pairs unauthenticated and comes up
// `Paired: yes, Bonded: no` -- no link key stored, so bluetoothd drops the device
// again a few seconds later. That was the "says connected for a sec then
// disconnects" report, and it is why the same device pairs fine from
// `bluetoothctl`: that tool registers an agent of its own on startup.
//
// So this is not a nicety for exotic hardware. Without it the Hub's Bluetooth
// section can only ever pair a device that needs no confirmation *and* is happy
// unauthenticated, which on this machine turned out to be nothing at all.
Singleton {
    id: root

    readonly property string helper: Quickshell.shellDir + "/bin/zephyr-bt-agent"

    // Whether bluetoothd currently has our agent. Nothing reads this yet; it is here
    // because "pairing cannot work right now" is a real state and the Hub will want to
    // be able to say so rather than offering a Pair button that cannot succeed.
    readonly property bool registered: root._registered
    property bool _registered: false

    // Built from shell.qml, like Idle/Theming/GreeterSync: a Quickshell singleton
    // nobody reads is never instantiated, and this one has no readers at all -- its
    // entire job is to hold a subprocess. Without the call it would simply not exist.
    function arm() {}

    Process {
        id: agent
        running: true
        command: [root.helper]

        // Line-at-a-time rather than a StdioCollector: this process is meant to live as
        // long as the shell does, so a collector would only report what it said after it
        // had already stopped saying anything.
        stderr: SplitParser {
            onRead: line => {
                const msg = String(line).trim();
                if (!msg)
                    return;
                if (msg.indexOf("registered as default agent") >= 0)
                    root._registered = true;
                else if (msg.indexOf("bluetoothd went away") >= 0 || msg.indexOf("released by bluetoothd") >= 0)
                    root._registered = false;
                console.log(msg);
            }
        }

        // The helper re-registers itself across a bluetoothd restart on its own, so an
        // exit here means the helper itself died -- which leaves the shell unable to pair
        // anything until it is back. Retried on a delay rather than immediately, so a
        // helper that cannot start (missing python-dbus) does not spin.
        onExited: (code, status) => {
            root._registered = false;
            console.log("zephyr-bt-agent exited (" + code + "), retrying");
            retry.restart();
        }
    }

    Timer {
        id: retry
        interval: 5000
        onTriggered: agent.running = true
    }
}
