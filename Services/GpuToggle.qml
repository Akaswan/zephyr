pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The dGPU free/restore offer. Carried over unchanged in behaviour from the
// earlier build, because it is the pattern the rest of the shell copies (SPEC §2:
// "offers, never silently does").
//
// Watches the already-polled dGPU and battery state for the two edges that
// matter -- "nothing needs the dGPU and we're on battery" newly becoming true, and
// "a monitor got reconnected while the dGPU is ignored" newly becoming true -- and
// offers the niri restart that actually frees or restores it. It never acts on its
// own, because the action costs the user their session.
//
// "Ignoring" is derived by reading the generated KDL's own content rather than
// tracked as separate state: non-empty means a debug { ignore-drm-device } block
// is active, empty means the dGPU is in normal use. One source of truth, and it is
// the same one niri reads.
//
// Its own file rather than a block inside zephyr.kdl, and deliberately so: this
// one has to survive being written while the shell is mid-restart, and mixing it
// into the file Settings regenerates on every slider drag would mean a stray write
// could restore the dGPU behind the user's back.
Singleton {
    id: root

    // The file this service owns is whichever gpu kdl config.kdl actually
    // includes -- not the one this build would prefer to write. Those drifted
    // apart once already: the file was called ari-gpu.kdl under the previous
    // shell, this build renamed it to zephyr-gpu.kdl, and the user's include
    // stayed behind. Every free and restore then wrote a file niri never read,
    // restarted the session, and changed nothing -- while `ignoring` went on
    // reporting the contents of the orphaned file, so the panel offered to
    // "Restore" a dGPU that had never left.
    //
    // Preference order, first one included wins; falls back to the current name
    // so a fresh install still has a path to write once the include lands.
    readonly property var kdlNames: ["zephyr-gpu.kdl", "ari-gpu.kdl"]
    readonly property string kdlName: {
        for (const name of root.kdlNames)
            if (NiriConfig.includes.indexOf(name) >= 0)
                return name;
        return root.kdlNames[0];
    }

    readonly property string kdlPath: NiriConfig.dir + "/" + root.kdlName

    // No include, no control: the writes would land somewhere niri does not look.
    readonly property bool wired: NiriConfig.includes.indexOf(root.kdlName) >= 0

    // The GA403UV's RTX 4060 is at PCI 0000:01:00.0.  Do not use a numbered
    // render node here: renderD128 is the AMD iGPU on this machine, while the
    // NVIDIA dGPU is currently renderD129.  Numbering is assigned by device
    // discovery and can change across boots; the udev by-path link follows the
    // actual PCI device instead.  niri 26.04 accepts these stable symlinks for
    // ignore-drm-device.
    readonly property string renderNode: "/dev/dri/by-path/pci-0000:01:00.0-render"

    // Gated on `wired` as well as content, so an orphaned file left behind by an
    // earlier include cannot make the shell believe the dGPU is freed.
    readonly property bool ignoring: root.wired && (kdlFile.text() ?? "").trim().length > 0

    property bool _wasEligibleToFree: false
    property bool _wasEligibleToRestore: false

    FileView {
        id: kdlFile
        path: root.kdlPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }

    function _evaluate() {
        // Offering a session restart that provably cannot free anything is worse
        // than staying quiet; the machine card carries the reason instead.
        if (!root.wired)
            return;

        const drivingDisplay = G14.dgpu.driving_display === true;
        const onBattery = G14.battery.on_ac === false;

        const eligibleToFree = !drivingDisplay && onBattery && !root.ignoring;
        const eligibleToRestore = drivingDisplay && root.ignoring;

        if (eligibleToFree && !root._wasEligibleToFree)
            root._offer("free");
        if (eligibleToRestore && !root._wasEligibleToRestore)
            root._offer("restore");

        root._wasEligibleToFree = eligibleToFree;
        root._wasEligibleToRestore = eligibleToRestore;
    }

    // Goes through the shared toast primitive rather than carrying its own
    // overlay. SPEC §4.6: one toast mechanism, several triggers -- this was the
    // trigger that existed first, so it is the one that had to give up its
    // bespoke window.
    function _offer(direction: string) {
        if (direction === "free") {
            Toasts.prompt({
                icon: "developer_board_off",
                title: "Free the dGPU?",
                body: "Nothing needs it. Restarts the session.",
                tag: "gpu",
                actions: [
                    {
                        label: "Free it",
                        fn: () => root.confirmFree()
                    },
                    {
                        label: "Leave it"
                    }
                ]
            });
            return;
        }

        Toasts.prompt({
            icon: "developer_board",
            title: "Restore the dGPU?",
            body: "A display needs it. Restarts the session.",
            tag: "gpu",
            actions: [
                {
                    label: "Restore it",
                    fn: () => root.confirmRestore()
                },
                {
                    label: "Not now"
                }
            ]
        });
    }

    Connections {
        target: G14
        function onSensorsChanged() {
            root._evaluate();
        }
    }

    function confirmFree() {
        kdlFile.setText(`// Generated by Zephyr. Frees the dGPU by hiding it from niri.\ndebug {\n    ignore-drm-device "${root.renderNode}"\n}\n`);
        Toasts.dismissTag("gpu");
        Session.restartSession();
    }

    function confirmRestore() {
        kdlFile.setText("");
        Toasts.dismissTag("gpu");
        Session.restartSession();
    }

    // The manual versions, for the G14 panel's own control -- same writes, no
    // edge detection, because the user asked directly.
    function toggle() {
        if (!root.wired)
            return;
        if (root.ignoring)
            root.confirmRestore();
        else
            root.confirmFree();
    }

    // Names the broken setup rather than dropping the state line, matching how the
    // Settings sidebar reports a missing include instead of failing silently. "Freed" is
    // the whole of what a freed dGPU needs to say -- how it is hidden is not the reader's
    // problem, and the chip beside this already offers to put it back.
    readonly property string status: !root.wired ? Mode.dgpuState + " · no niri include" : root.ignoring ? "Freed" : Mode.dgpuState
}
