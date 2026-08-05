pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The internal panel's backlight.
//
// Two things about this machine make it more specific than a generic backlight
// service. The panel is driven off the *iGPU*, so the device is `amdgpu_bl2` and
// not anything nvidia-shaped; and `max_brightness` is a raw driver scale in the
// hundreds of thousands rather than 0-100, so a percentage has to be rescaled by
// max before it is written or the slider barely does anything.
//
// Writes go through logind's SetBrightness rather than to sysfs directly: the
// backlight node is root-owned, and SetBrightness on the session object is the
// sanctioned unprivileged path -- no polkit prompt, no root, which is the same
// bar everything asusd-side clears (SPEC §3).
Singleton {
    id: root

    readonly property string device: "amdgpu_bl2"

    property real raw: 0
    property real maxRaw: 0
    property bool ready: false

    readonly property real ratio: root.maxRaw > 0 ? Math.max(0, Math.min(1, root.raw / root.maxRaw)) : 0
    readonly property int percent: Math.round(root.ratio * 100)

    // Never zero. A backlight at 0 on this panel is indistinguishable from a
    // dead screen, and there is no on-screen way back from it.
    readonly property int minPercent: 2

    // The session path is resolved once and cached: it is three subprocesses to
    // work out and it does not change for the life of the session.
    property string _sessionPath: ""

    Process {
        id: resolve
        running: true
        command: ["bash", "-lc", "SID=$(loginctl show-user \"$(id -un)\" -p Display --value); " + "busctl --system call org.freedesktop.login1 /org/freedesktop/login1 " + "org.freedesktop.login1.Manager GetSession s \"$SID\" | cut -d'\"' -f2"]
        stdout: StdioCollector {
            onStreamFinished: root._sessionPath = String(text).trim()
        }
    }

    Process {
        id: read
        command: ["bash", "-lc", `cat /sys/class/backlight/${root.device}/brightness /sys/class/backlight/${root.device}/max_brightness 2>/dev/null`]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = String(text).trim().split("\n");
                if (lines.length < 2)
                    return;
                const cur = Number(lines[0]);
                const max = Number(lines[1]);
                if (!(max > 0))
                    return;
                root.maxRaw = max;
                root.raw = cur;
                root.ready = true;
            }
        }
    }

    // Polled slowly and only to catch changes made outside the shell (the
    // firmware's own Fn keys write sysfs directly). Every change made *through*
    // this service updates `raw` optimistically below, so the poll is a
    // correction, not the source of truth -- which is what keeps a slider from
    // snapping backwards for a second after every drag.
    Timer {
        interval: 5000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!read.running)
            read.running = true
    }

    function setRaw(value: real) {
        if (!root.ready || !root._sessionPath)
            return;
        const v = Math.round(Math.max(root.maxRaw * root.minPercent / 100, Math.min(root.maxRaw, value)));
        root.raw = v;
        Quickshell.execDetached(["busctl", "--system", "call", "org.freedesktop.login1", root._sessionPath, "org.freedesktop.login1.Session", "SetBrightness", "ssu", "backlight", root.device, String(v)]);
    }

    function setPercent(pct: real) {
        root.setRaw(root.maxRaw * Math.max(root.minPercent, Math.min(100, pct)) / 100);
    }

    // For a keybind. Steps by percent rather than by raw units so the step feels
    // the same at the bottom of the range as at the top.
    function step(deltaPercent: real) {
        root.setPercent(root.percent + deltaPercent);
    }
}
