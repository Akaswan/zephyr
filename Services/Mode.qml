pragma Singleton

import QtQuick
import Quickshell

// Laptop Mode vs Desktop Mode, in one place. SPEC §2 -- this is the organizing
// idea of the whole shell, not a bullet in the feature list.
//
// Laptop Mode  = on battery, no external display. Fan noise near zero, battery
//                life, dGPU asleep in D3cold whenever nothing needs it.
// Desktop Mode = AC + an external monitor. This is just a PC: full Performance
//                available, dGPU awake driving the external panel, no aggressive
//                idle timers, no lid-close suspend (the lid is usually shut).
//
// One property everything subscribes to, rather than five widgets each
// re-deriving it slightly differently -- which is what the earlier build's
// overlapping reads in G14, GpuToggle and SysInfo were on the way to becoming.
Singleton {
    id: root

    // The external AOC panel is wired to the dGPU (confirmed on this machine),
    // which is why "monitor connected" and "dGPU has a reason to be awake" are
    // the same event rather than two things to detect. Two sources, because
    // either can be the one that notices first: niri's own output list, and the
    // dGPU's DRM connector status out of g14-sensors.
    readonly property bool externalDisplay: root.niriExternal || (G14.dgpu.driving_display === true)

    readonly property var outputs: Quickshell.screens
    readonly property bool niriExternal: (root.outputs ?? []).some(s => s && s.name !== "eDP-1")

    readonly property bool onAc: G14.battery.on_ac === true

    readonly property string current: (root.onAc && root.externalDisplay) ? "desktop" : "laptop"
    readonly property bool isDesktop: root.current === "desktop"
    readonly property bool isLaptop: root.current === "laptop"

    // The per-mode settings block for whichever mode is live. Everything that
    // is "per mode" reads through here rather than branching on `current`.
    readonly property var settings: root.isDesktop ? Settings.desktop : Settings.laptop

    // ---- why, not just what ---------------------------------------------
    // SPEC §4.1 asks the bar for a signal of which mode is active *and why*. The AC half
    // of that answer is PowerSource's now, and it says it better -- barrel and USB-C are
    // different answers where "on AC" was one. So what is left here is the display half,
    // and the two are composed at the one call site that wants both.
    readonly property string displayReason: root.externalDisplay ? "External display" : "Internal panel only"

    // Read beside a dGPU glyph everywhere it is shown, so it names the state and nothing
    // else -- no "awake, idle", no parenthetical about how it was achieved.
    readonly property string dgpuState: {
        if (G14.dgpu.present !== true)
            return "No dGPU";
        if (G14.dgpu.state !== "active")
            return "Asleep";
        return G14.dgpu.driving_display === true ? "Driving display" : "Awake";
    }

    // The one dGPU state worth colouring: awake, driving nothing, on battery.
    // Awake while it drives a display is just what a laptop does.
    readonly property bool dgpuWasting: G14.dgpu.state === "active" && G14.dgpu.driving_display !== true && !root.onAc

    // ---- what happens on a transition -----------------------------------
    // SPEC §2 draws the line precisely, and it is worth restating where it is
    // enforced: the idle/lid policy switches automatically, because getting it
    // wrong costs nothing but a slightly-too-fast dim. Freeing or restoring the
    // dGPU never happens without a prompt -- that lives in GpuToggle and this
    // service deliberately does not touch it.
    //
    // The power profile used to switch here too, and no longer does. It moved to
    // `Services/PowerSource.qml`, which splits AC into barrel and USB-C -- a
    // distinction this axis cannot make and one that matters more to a profile
    // than the external display does, since a 100W charger cannot hold
    // Performance. Two axes writing one attribute is two writers fighting, so
    // this one gave it up rather than both keeping a claim on it.
    //
    // Lighting is the third category: user-set, mode-remembered. Nothing is
    // applied for a mode until the user has set it in that mode at least once,
    // so a fresh install does not start yanking the keyboard backlight around.
    property string _applied: ""

    onCurrentChanged: applyTimer.restart()

    // Debounced: docking bounces AC and output events over a second or two, and
    // applying a profile per bounce means three asusctl calls and three OSD
    // toasts for one physical action.
    Timer {
        id: applyTimer
        interval: 2500
        onTriggered: root.apply()
    }

    function apply() {
        if (root._applied === root.current)
            return;
        root._applied = root.current;

        const s = root.settings;

        // Learned state only. See above.
        if (Settings.learned[root.current] === true) {
            if (G14.lighting.keyboard)
                G14.setKeyboardBrightness(s.keyboardBrightness);
            if (G14.lighting.slash)
                G14.setSlashEnabled(s.slashEnabled);
        }
    }

    // Called by the G14 panel's controls when the user sets something by hand:
    // that is the moment the value becomes this mode's remembered state.
    function remember(key: string, value) {
        Settings.setMode(root.current, key, value);
        Settings.markLearned(root.current);
    }

    // Applied once at startup too, otherwise a shell restarted while docked
    // stays on whatever profile the last session left behind.
    Timer {
        interval: 6000
        running: true
        repeat: false
        onTriggered: root.apply()
    }
}
