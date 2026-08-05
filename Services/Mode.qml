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
    // SPEC §4.1 asks the bar for a signal of which mode is active *and why* --
    // "on battery, dGPU asleep" reads differently from "on battery, dGPU awake
    // because you're still docked to power only".
    readonly property string reason: {
        if (root.isDesktop)
            return "On AC, external display";
        if (root.onAc && !root.externalDisplay)
            return "On AC, no external display";
        if (!root.onAc && root.externalDisplay)
            return "On battery, external display attached";
        return "On battery, internal panel only";
    }

    readonly property string dgpuState: {
        if (G14.dgpu.present !== true)
            return "no dGPU";
        if (G14.dgpu.state !== "active")
            return "dGPU asleep";
        return G14.dgpu.driving_display === true ? "dGPU driving display" : "dGPU awake, idle";
    }

    readonly property string detail: root.reason + " · " + root.dgpuState

    // The one dGPU state worth colouring: awake, driving nothing, on battery.
    // Awake while it drives a display is just what a laptop does.
    readonly property bool dgpuWasting: G14.dgpu.state === "active" && G14.dgpu.driving_display !== true && !root.onAc

    // ---- what happens on a transition -----------------------------------
    // SPEC §2 draws the line precisely, and it is worth restating where it is
    // enforced: the power profile and the idle/lid policy switch automatically,
    // because getting them wrong costs nothing but a slightly-too-fast dim.
    // Freeing or restoring the dGPU never happens without a prompt -- that lives
    // in GpuToggle and this service deliberately does not touch it.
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

        if (G14.asusdAvailable && s.powerProfile)
            G14.setProfile(s.powerProfile);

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
