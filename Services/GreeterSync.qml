pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Keeps the login screen in step with the desktop.
//
// The greeter (greeter.qml, installed by bin/zephyr-greeter) runs as an unprivileged
// system user that cannot read a home directory at mode 700, so it reads a *copy* of the
// palette, the settings and the wallpaper rather than the live files. A copy that has to
// be refreshed by hand is a copy that is wrong by the second wallpaper change -- and a
// login screen wearing last month's accent is exactly the drift that made replacing
// dms-greeter worth doing in the first place.
//
// So the shell refreshes it: `zephyr-greeter state` writes the snapshot and needs no
// privilege at all, because `install` handed those four directories to this user. Nothing
// here can touch the greeter's *code*; that is still a root install and still deliberate.
Singleton {
    id: root

    readonly property string helper: Quickshell.shellDir + "/bin/zephyr-greeter"

    // Whether the last run got as far as writing something. False also covers "the
    // greeter was never installed", which is not an error and is not reported as one.
    property bool synced: false
    property string lastError: ""

    // Referenced from shell.qml. A singleton is created on first use and nothing else
    // reads this one, so without a touch from the root it would sit here never having
    // been built -- and the palette would never be copied.
    function arm() {
        debounce.restart();
    }

    // Everything the greeter renders from, in one string. Colour roles rather than the
    // palette file's contents: a re-render that produces identical colours does not need
    // a copy, and reading the file back here to compare would be reading it twice on
    // every theme change to save a file copy that costs less than the read.
    //
    // Settings goes in whole because the greeter reads far more of it than the palette --
    // style variant, every tweak slider, corner radius, the wallpaper paths.
    readonly property string fingerprint: [
        Colors.background,
        Colors.primary,
        Colors.surfaceText,
        Colors.outline,
        Settings.loaded ? JSON.stringify(Settings.data) : ""
    ].join("|")

    onFingerprintChanged: debounce.restart()

    // Long, and not because the copy is expensive. Dragging a style slider rewrites
    // Settings on every frame of the drag, and each of those is a fingerprint change --
    // the point is to run once when the hand comes off, not sixty times on the way.
    Timer {
        id: debounce

        interval: 2500
        repeat: false
        onTriggered: {
            if (!Settings.loaded)
                return;
            sync.running = true;
        }
    }

    Process {
        id: sync

        command: [root.helper, "state"]

        // Held rather than reported as it arrives. The helper says things on stderr that
        // are notes and not faults -- "the greeter was never installed", "the cursor
        // theme needs one more sudo run" -- and a note is only worth the log when the run
        // it came from actually failed. The exit code is what decides that.
        property string notes: ""

        stderr: StdioCollector {
            onStreamFinished: sync.notes = String(this.text).trim()
        }

        onExited: code => {
            root.synced = code === 0;
            root.lastError = code === 0 ? "" : sync.notes;
            if (code !== 0)
                console.warn("GreeterSync:", sync.notes);
        }
    }
}
