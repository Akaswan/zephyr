pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// ROG Zephyrus G14 (GA403) sensors and asusd control, via two helper scripts that
// already exist on this machine: g14-sensors (fast, unprivileged, sysfs-only --
// CPU/fan/battery/dGPU state) and g14-asusd (slow, busctl/asusctl -- profiles,
// firmware power-limit attributes, keyboard/Slash lighting, stored fan curves).
//
// The split is a battery decision as much as a code-organisation one (SPEC §3): the
// cheap one runs every three seconds for the bar pill, the expensive one -- which
// spawns a dozen busctl calls -- runs every fifteen and covers state that barely
// changes.
//
// Everything asusd exposes authorises the active session, so none of the writes
// below needs a polkit prompt or root. That includes fan curves, which SPEC §4.5
// assumed would need the one polkit rule this shell otherwise avoids -- verified by
// writing one and reading it back, so the "no prompt, no root" property holds with
// no exceptions.
Singleton {
    id: root

    property var sensors: ({})
    property var asusd: ({})

    readonly property int cpuTemp: sensors.cpu_temp ?? 0
    readonly property real socWatts: sensors.soc_watts ?? 0
    readonly property var fans: sensors.fans ?? ({})

    // A small, in-memory history for the G14 panel's fan traces. The fast sensor poll
    // already runs every three seconds, so keeping one reading per poll costs no extra
    // wakeups and gives the graph a fixed three-minute horizon.
    readonly property int sensorInterval: 3000
    readonly property int fanHistoryLimit: 60

    // What the trace's horizontal axis actually spans, derived rather than written down
    // twice: the panel labels the graph with this, and a poll interval changed here has to
    // change the label with it or the graph starts lying about its own horizon.
    readonly property int fanHistorySpanMinutes: Math.max(1, Math.round(fanHistoryLimit * sensorInterval / 60000))

    property var fanHistory: ({
                                  cpu_fan: [],
                                  gpu_fan: [],
                                  mid_fan: []
                              })
    readonly property var dgpu: sensors.dgpu ?? ({})
    readonly property var battery: sensors.battery ?? ({})
    readonly property var platform: sensors.platform ?? ({})

    readonly property bool asusdAvailable: asusd.available === true
    readonly property var profiles: asusd.profiles ?? ({})
    readonly property var armoury: asusd.armoury ?? ({})
    readonly property var lighting: asusd.lighting ?? ({})

    readonly property int peakFanRpm: {
        const vals = Object.values(root.fans).map(f => f.rpm ?? 0);
        return vals.length ? Math.max(...vals) : 0;
    }

    // `fanHistory` is reassigned rather than mutated in place so the graph bindings
    // are notified for every sample. Missing fan data is not added as an invented
    // zero; a bad read should leave the last known trace intact rather than look like
    // the fan stopped.
    function recordFanSample(reading: var) {
        const next = {};
        for (const id of ["cpu_fan", "gpu_fan", "mid_fan"]) {
            const previous = root.fanHistory[id] ?? [];
            const rpm = reading[id]?.rpm;
            next[id] = rpm === undefined ? previous : previous.concat([rpm]).slice(-root.fanHistoryLimit);
        }
        root.fanHistory = next;
    }

    // ---- reads ----
    Process {
        id: sensorsProc
        command: ["bash", "-lc", "$HOME/.local/bin/g14-sensors"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const reading = JSON.parse(text);
                    root.sensors = reading;
                    root.recordFanSample(reading.fans ?? ({}));
                } catch (e) {}
            }
        }
    }

    Process {
        id: asusdProc
        command: ["bash", "-lc", "$HOME/.local/bin/g14-asusd"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.asusd = JSON.parse(text);
                } catch (e) {}
            }
        }
    }

    Timer {
        interval: root.sensorInterval
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!sensorsProc.running)
            sensorsProc.running = true
    }

    Timer {
        interval: 15000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!asusdProc.running)
            asusdProc.running = true
    }

    // ---- writes ----
    function run(cmd) {
        Quickshell.execDetached(["bash", "-lc", cmd]);
    }

    function setProfile(name) {
        root.run(`asusctl profile set ${name}`);
    }

    function setChargeLimit(pct) {
        root.run(`asusctl battery limit ${Math.round(pct)}`);
    }

    // ---- fan curves ----
    // asusd stores an independent 8-point curve per fan PER PROFILE, so every write is
    // scoped to a profile name; `data` is asusctl's own `30c:10%,49c:20%,...` form.
    //
    // Percent rather than the raw 0-255 alternative on purpose: omitting the '%' makes
    // asusctl read the numbers as a 0-255 range instead, which is silently a quarter
    // of the fan speed you meant and the one write in this shell where getting the
    // scale wrong is audible.
    function setFanCurve(profile, fan, data) {
        root.run(`asusctl fan-curve --mod-profile ${profile} --fan ${fan} --data '${data}'`);
        root.refreshAsusd();
    }

    function setFanCurveEnabled(profile, fan, enabled) {
        root.run(`asusctl fan-curve --mod-profile ${profile} --fan ${fan} --enable-fan-curve ${enabled ? "true" : "false"}`);
        root.refreshAsusd();
    }

    // Only ever the *active* profile's curves: that is all asusctl's --default touches,
    // so offering it for an inactive profile would be a button that does nothing.
    function resetFanCurves(profile) {
        root.run(`asusctl profile set ${profile} && asusctl fan-curve --default`);
        root.refreshAsusd();
    }

    // A write is the one moment the 15-second asusd poll is too slow to be honest -- the
    // panel would show the old value for up to fifteen seconds and read as a control that
    // did not take. Delayed rather than immediate because asusd applies the change after
    // the call returns.
    function refreshAsusd() {
        asusdRefresh.restart();
    }

    Timer {
        id: asusdRefresh
        interval: 700
        onTriggered: if (!asusdProc.running)
            asusdProc.running = true
    }

    // Firmware power-limit / dGPU-tuning attributes -- ppt_pl1_spl,
    // ppt_pl2_sppt, ppt_pl3_fppt, nv_temp_target, nv_dynamic_boost -- each
    // writable as a plain int32 property.
    function setArmoury(nodeId, value) {
        const node = root.armoury[nodeId];
        if (!node)
            return;
        root.run(`busctl --system set-property xyz.ljones.Asusd '${node.path}' xyz.ljones.AsusArmoury CurrentValue i ${Math.round(value)}`);
    }

    function keyboardPath() {
        return root.lighting.keyboard?.path ?? "";
    }

    function setKeyboardBrightness(level) {
        const path = root.keyboardPath();
        if (!path)
            return;
        root.run(`busctl --system set-property xyz.ljones.Asusd '${path}' xyz.ljones.Aura Brightness u ${level}`);
    }

    function setKeyboardMode(mode) {
        const path = root.keyboardPath();
        if (!path)
            return;
        root.run(`busctl --system set-property xyz.ljones.Asusd '${path}' xyz.ljones.Aura LedMode u ${mode}`);
    }

    // Writes the whole LedModeData struct rather than going through `aura
    // effect static -c`, so changing the colour doesn't force the mode back
    // to Static.
    function setKeyboardColor(r, g, b) {
        const kb = root.lighting.keyboard;
        const path = root.keyboardPath();
        if (!kb || !path)
            return;
        const c2 = kb.colour2 ?? [0, 0, 0];
        root.run(`busctl --system set-property xyz.ljones.Asusd '${path}' xyz.ljones.Aura LedModeData "(uu(yyy)(yyy)ss)" ${kb.mode} ${kb.zone} ${r} ${g} ${b} ${c2[0]} ${c2[1]} ${c2[2]} "${kb.speed}" "${kb.direction}"`);
    }

    function slashPath() {
        return root.lighting.slash?.path ?? "";
    }

    function setSlashEnabled(enabled) {
        const path = root.slashPath();
        if (!path)
            return;
        root.run(`busctl --system set-property xyz.ljones.Asusd '${path}' xyz.ljones.Slash Enabled b ${enabled ? "true" : "false"}`);
    }

    function setSlashBrightness(level) {
        const path = root.slashPath();
        if (!path)
            return;
        root.run(`busctl --system set-property xyz.ljones.Asusd '${path}' xyz.ljones.Slash Brightness y ${Math.round(level)}`);
    }
}
