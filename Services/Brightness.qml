pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The internal panel's backlight.
//
// Two things about this machine make it more specific than a generic backlight
// service. The panel is driven off the *iGPU*, so the device is one of amdgpu's
// and not anything nvidia-shaped; and `max_brightness` is a raw driver scale in
// the hundreds of thousands rather than 0-100, so a percentage has to be rescaled
// by max before it is written or the slider barely does anything.
//
// The device is *discovered*, not named. It used to be the literal string
// "amdgpu_bl2", and the kernel on this machine calls the same panel `amdgpu_bl1`
// -- so every read failed silently, `ready` never went true, and the Hub's
// brightness groove sat there permanently unavailable. A backlight node's index
// is enumeration order, not identity: it moves with a kernel or firmware update,
// exactly as GpuToggle's renderNode note warns about DRM render nodes.
//
// Writes go through logind's SetBrightness rather than to sysfs directly: the
// backlight node is root-owned, and SetBrightness on the session object is the
// sanctioned unprivileged path -- no polkit prompt, no root, which is the same
// bar everything asusd-side clears (SPEC §3).
Singleton {
    id: root

    // Empty until the enumeration below answers. Every read and write is gated on
    // it, so nothing has to care that it starts out unknown.
    property string device: ""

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

    // ---- which backlight -------------------------------------------------
    // One listing, ranked in QML rather than in the shell one-liner, because the
    // ranking is the interesting part and it belongs somewhere readable.
    //
    // The panel's own backlight is the one whose sysfs device sits under a DRM
    // connector -- `.../drm/card1/card1-eDP-1/amdgpu_bl1`. `nvidia_0` is also a
    // backlight class device on this machine and it drives nothing: writing to it
    // changes no pixels, which is worse than having no slider at all.
    Process {
        id: enumerate
        running: true
        command: ["bash", "-lc", "for d in /sys/class/backlight/*; do [ -e \"$d\" ] || continue; echo \"$(basename \"$d\") $(readlink -f \"$d\")\"; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                const rows = String(text).trim().split("\n").filter(l => l.length).map(line => {
                    const parts = line.split(" ");
                    return {
                        name: parts[0],
                        path: parts.slice(1).join(" ")
                    };
                });
                if (!rows.length)
                    return;

                function score(row) {
                    // A connector in the path is the strongest signal there is: it
                    // means the kernel tied this backlight to a physical panel.
                    if (/\/drm\/card\d+\/card\d+-eDP/.test(row.path))
                        return 3;
                    if (row.path.indexOf("/drm/") >= 0)
                        return 2;
                    // Named-but-unattached. Ahead of nvidia only because nvidia's
                    // backlight class device is known to be inert here.
                    if (row.name.indexOf("nvidia") === 0)
                        return 0;
                    return 1;
                }

                const best = rows.slice().sort((a, b) => score(b) - score(a))[0];
                root.device = best.name;
                // Deferred so `read.command` -- which is bound to `device` -- has
                // certainly been re-evaluated before the process starts. Starting
                // it in this same statement would race the binding.
                Qt.callLater(() => read.running = true);
            }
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
        onTriggered: if (root.device !== "" && !read.running)
            read.running = true
    }

    function setRaw(value: real) {
        if (!root.ready || !root._sessionPath || root.device === "")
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
