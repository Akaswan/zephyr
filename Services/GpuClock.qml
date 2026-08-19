pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The dGPU clock floor: the shell's half of `bin/zephyr-gpu-clock`.
//
// The NVIDIA card parks at mem 405MHz / SM 210MHz whenever nothing is asking it for
// frames, so the first frames of anything on a monitor wired to it render cold. A
// clock floor fixes that, and holding one needs root -- `nvidia-smi -lgc`/`-lmc` --
// which this shell has no polkit rule for (see Services/G14.qml). So the applying
// lives in a system unit and this file is the readout and the switch:
//
//   - reads `zephyr-gpu-clock status`, which is unprivileged
//   - writes the policy into Settings, which the root unit parses out of settings.json
//   - asks for a re-decision by running `zephyr-gpu-clock request`, which touches a
//     file a systemd .path unit watches -- no authorisation involved
//
// It is deliberately NOT armed from shell.qml, unlike Idle/Theming/GreeterSync. Those
// three had to be, because their whole job is to react to something with nobody
// watching. This one only ever answers a question the G14 panel asked: the floor is
// applied by udev and systemd whether or not the shell is running, and a session where
// the panel was never opened has nothing to poll for.
Singleton {
    id: root

    // Same shape as GreeterSync/Theming: the repo's own copy, found through
    // Quickshell rather than an assumed path.
    readonly property string helper: Quickshell.shellDir + "/bin/zephyr-gpu-clock"

    readonly property var cfg: Settings.gpuClockFloor
    readonly property bool enabled: root.cfg.enabled !== false

    // The last `status` payload, verbatim.
    property var state: ({})

    readonly property bool present: root.state.present === true

    // Whether the units are installed at all. False means the whole feature is
    // absent from the machine rather than off -- a different thing to say, and the
    // panel says it differently.
    readonly property bool wired: root.state.wired === true

    // Tri-state on purpose. `held` is null before the unit has run once since boot,
    // and "not yet decided" is not the same claim as "released".
    readonly property bool knownHeld: root.state.held === true || root.state.held === false
    readonly property bool held: root.state.held === true

    readonly property bool awake: root.state.awake === true
    readonly property bool drivingDisplay: root.state.driving_display === true
    readonly property bool onAc: root.state.on_ac === true

    readonly property int smFloor: root.state.sm_floor ?? root.cfg.smMhz ?? 0
    readonly property int memFloor: root.state.mem_floor ?? root.cfg.memMhz ?? 0
    readonly property int smNow: root.state.sm_now ?? 0
    readonly property int memNow: root.state.mem_now ?? 0
    readonly property string error: root.state.error ?? ""

    // True from the moment a request goes out until the chase below gives up or the
    // unit's answer lands. The unit polls for up to ten seconds looking for the
    // DisplayPort link on a resume, so without this the panel would read "released"
    // for that whole window and look like the toggle did nothing.
    readonly property bool pending: chase.running

    // Why the floor is not held, when it is not. Facts only -- the script reports
    // conditions and this composes the one that is missing, so nothing has to be
    // said twice.
    readonly property string blocker: {
        if (!root.wired)
            return "Not installed";
        if (!root.present)
            return "No dGPU";
        if (!root.enabled)
            return "Off";
        if (!root.onAc)
            return "On battery";
        if (!root.drivingDisplay)
            return "No display on the dGPU";
        if (root.error !== "")
            return root.error;
        return "";
    }

    // ---- reads ----
    // Only while something is looking. `status` shells nvidia-smi when the card is
    // already awake, which is cheap but not free, and there is nothing here that
    // needs to be known while the panel is shut.
    property int watchers: 0

    function watch() {
        root.watchers += 1;
        statusProc.running = true;
    }

    function unwatch() {
        root.watchers = Math.max(0, root.watchers - 1);
    }

    Process {
        id: statusProc

        command: [root.helper, "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.state = JSON.parse(text);
                } catch (e) {}
            }
        }
    }

    // The repo copy answers `status`; only `apply` has to be the root-installed one.
    // Reading through the repo means a change to the script is live on the next poll
    // without a reinstall, which is the half of it that gets edited.
    Timer {
        interval: 4000
        repeat: true
        running: root.watchers > 0
        triggeredOnStart: true
        onTriggered: if (!statusProc.running)
            statusProc.running = true
    }

    // ---- writes ----
    function setEnabled(on: bool) {
        Settings.set("gpuClockFloor", Object.assign({}, root.cfg, {
            enabled: on === true
        }));
        root.request();
    }

    // The delay is not cosmetic: Settings debounces its save by 400ms and the root
    // unit reads the *file*, so a request sent immediately would decide against the
    // previous policy and then never be asked again.
    function request() {
        requestDelay.restart();
    }

    Timer {
        id: requestDelay

        interval: 700
        onTriggered: {
            if (!root.wired)
                return;
            Quickshell.execDetached([root.helper, "request"]);
            // The stamp the unit last wrote, so the chase below can tell "it ran and
            // this is its answer" from "it has not run yet".
            root.askedAfter = root.state.at ?? 0;
            root.chases = 0;
            chase.restart();
        }
    }

    // The unit takes up to a second to apply and up to ten to conclude it should
    // release, so one follow-up poll is not enough. It stops on the first status
    // whose stamp has moved -- including one that reports the hardware refused,
    // which is a real answer and must not be waited through.
    property int chases: 0
    property int askedAfter: 0

    Timer {
        id: chase

        interval: 1200
        repeat: true
        onTriggered: {
            if (!statusProc.running)
                statusProc.running = true;
            root.chases += 1;
            if (root.chases >= 12 || (root.state.at ?? 0) > root.askedAfter)
                chase.stop();
        }
    }
}
