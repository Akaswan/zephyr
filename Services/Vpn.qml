pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Tailscale, which is running on this machine and was invisible in the earlier
// build. SPEC §4.4 -- the connectivity card should say what tailnet you are on and
// whether you are behind an exit node, because "why is this route weird" is
// exactly the question the connectivity card exists to answer.
//
// `tailscale status --json` rather than the human output: the peer list, the exit
// node and the tailnet name are all in there, and parsing the pretty version would
// break on the next release.
Singleton {
    id: root

    property bool available: false
    property var state: ({})
    property bool busy: false

    readonly property string backendState: root.state.BackendState ?? ""
    readonly property bool up: root.backendState === "Running"
    readonly property string tailnet: root.state.CurrentTailnet?.Name ?? ""
    readonly property var self: root.state.Self ?? ({})
    readonly property string address: (root.self.TailscaleIPs ?? [])[0] ?? ""
    readonly property string hostname: root.self.HostName ?? ""

    // The exit node is a peer with ExitNode true, not a field on Self -- so it has
    // to be found rather than read.
    readonly property var exitNode: {
        const peers = root.state.Peer ?? ({});
        for (const key of Object.keys(peers))
            if (peers[key]?.ExitNode === true)
                return peers[key];
        return null;
    }

    readonly property string exitNodeName: root.exitNode ? (root.exitNode.DNSName ?? "").split(".")[0] : ""

    readonly property string status: {
        if (!root.available)
            return "Not installed";
        if (!root.up)
            return root.backendState === "NeedsLogin" ? "Signed out" : "Off";
        if (root.exitNodeName)
            return "Via " + root.exitNodeName;
        return root.tailnet || "Connected";
    }

    Process {
        running: true
        command: ["bash", "-lc", "command -v tailscale"]
        stdout: StdioCollector {
            onStreamFinished: root.available = String(text).trim().length > 0
        }
    }

    Process {
        id: proc
        command: ["tailscale", "status", "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.state = JSON.parse(text) ?? ({});
                } catch (e) {}
            }
        }
        onExited: root.busy = false
    }

    function refresh() {
        if (!root.available || root.busy)
            return;
        root.busy = true;
        proc.running = true;
    }

    // Only while something is looking at it, same rule as every other sensor here
    // (SPEC §3). A VPN's state does not change on its own often enough to be worth
    // a background poll.
    Timer {
        interval: 5000
        repeat: true
        running: root.available && Panels.isOpen("hub")
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    // One slow poll while nothing is open, so the bar's status icon is not stale
    // for however long the panel stayed shut.
    Timer {
        interval: 120000
        repeat: true
        running: root.available && !Panels.isOpen("hub")
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    function toggle() {
        if (!root.available)
            return;
        Quickshell.execDetached(["tailscale", root.up ? "down" : "up"]);
        settle.restart();
    }

    Timer {
        id: settle
        interval: 1500
        onTriggered: root.refresh()
    }
}
