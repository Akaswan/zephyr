pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// ROG Zephyrus G14 (GA403) sensors and asusd control, via two helper scripts in this
// repo's own bin/: g14-sensors (fast, unprivileged, sysfs-only -- CPU/fan/battery/dGPU
// state) and g14-asusd (slow, busctl/asusctl -- profiles, firmware power-limit
// attributes, keyboard/Slash lighting, stored fan curves).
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

    // The two polls' raw payloads. Nothing outside this file reads these: every consumer
    // reads `sensors`/`asusd` below, which are the same data with any in-flight write
    // laid over the top -- see "optimistic writes".
    property var sensorsRaw: ({})
    property var asusdRaw: ({})

    // Resolved from the loaded shell rather than from PATH or $HOME, for the reason
    // Theming/GpuClock/BtAgent do the same: the helpers ship with this repo, so a moved
    // or duplicated checkout runs its own copy instead of whichever one is on PATH.
    readonly property string sensorsHelper: Quickshell.shellDir + "/bin/g14-sensors"
    readonly property string asusdHelper: Quickshell.shellDir + "/bin/g14-asusd"

    readonly property var sensors: root.withClaims("sensors", root.sensorsRaw)
    readonly property var asusd: root.withClaims("asusd", root.asusdRaw)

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

    // ---- optimistic writes ----
    // Every control in the G14 panel binds to polled state, so without this a press waits
    // for the next poll to show anything -- up to three seconds for the profile and up to
    // fifteen for anything asusd owns, even though the hardware applied it instantly. The
    // control then reads as broken and gets pressed again.
    //
    // So a write *claims* the value it just asked for, keyed by its path into one of the
    // two payloads, and the claim is laid over the raw poll data until a poll comes back
    // agreeing with it. That keeps the honesty: the panel is not showing what it wishes
    // were true indefinitely -- a claim the hardware never adopts is dropped at the first
    // poll after `claimTimeout`, and the real value comes back.
    property var claims: ({})
    readonly property int claimTimeout: 10000

    function claim(key: string, value: var) {
        const next = Object.assign({}, root.claims);
        next[key] = {
            value: value,
            at: Date.now()
        };
        root.claims = next;
    }

    // Copy-on-write down the claimed path only: the objects handed out to bindings are
    // never mutated, so a claim notifies exactly like a fresh poll does.
    function patched(obj: var, path: var, value: var): var {
        if (!path.length)
            return value;
        const base = (obj !== null && typeof obj === "object") ? obj : ({});
        const copy = Array.isArray(base) ? base.slice() : Object.assign({}, base);
        copy[path[0]] = root.patched(base[path[0]], path.slice(1), value);
        return copy;
    }

    function withClaims(scope: string, data: var): var {
        const held = root.claims;
        let out = data;
        for (const key in held) {
            if (key.indexOf(scope + ".") !== 0)
                continue;
            out = root.patched(out, key.split(".").slice(1), held[key].value);
        }
        return out;
    }

    function rawValue(key: string): var {
        const path = key.split(".");
        let node = path[0] === "sensors" ? root.sensorsRaw : root.asusdRaw;
        for (let i = 1; i < path.length; i++) {
            if (node === null || node === undefined)
                return undefined;
            node = node[path[i]];
        }
        return node;
    }

    // A partial match, not an equality test: a claim names only the fields it set, and the
    // payload carries more. A fan curve point is claimed as {temp, pct} while asusd reports
    // {temp, pwm, pct} -- requiring the whole object to match would leave that claim stuck
    // until it timed out and then snap the graph.
    function settles(live: var, want: var): bool {
        if (want !== null && typeof want === "object") {
            if (live === null || typeof live !== "object")
                return false;
            if (Array.isArray(want) !== Array.isArray(live))
                return false;
            if (Array.isArray(want) && want.length !== live.length)
                return false;
            for (const k in want)
                if (!root.settles(live[k], want[k]))
                    return false;
            return true;
        }
        return live === want;
    }

    // Runs only when a poll lands, which is deliberate: the timeout is "the first poll that
    // still disagrees, this long after the write", not a wall clock that could revert the
    // panel in the gap between two polls and flip it back on the next one.
    function reconcile() {
        const now = Date.now();
        const next = {};
        let dropped = false;
        for (const key in root.claims) {
            const held = root.claims[key];
            if (root.settles(root.rawValue(key), held.value) || now - held.at > root.claimTimeout) {
                dropped = true;
                continue;
            }
            next[key] = held;
        }
        if (dropped)
            root.claims = next;
    }

    function hasClaims(scope: string): bool {
        for (const key in root.claims)
            if (key.indexOf(scope + ".") === 0)
                return true;
        return false;
    }

    // ---- reads ----
    Process {
        id: sensorsProc
        command: [root.sensorsHelper]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const reading = JSON.parse(text);
                    root.sensorsRaw = reading;
                    root.reconcile();
                    root.recordFanSample(reading.fans ?? ({}));
                } catch (e) {}
            }
        }
    }

    Process {
        id: asusdProc
        command: [root.asusdHelper]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.asusdRaw = JSON.parse(text);
                    root.reconcile();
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

    // The profile is reported by both helpers -- sysfs spells it lowercase, asusd
    // capitalised -- so both have to be claimed or the panel's own two readouts disagree
    // for a poll.
    function setProfile(name) {
        root.run(`asusctl profile set ${name}`);
        root.claim("sensors.platform.profile", String(name).toLowerCase());
        root.claim("asusd.profiles.active", name);
        root.refreshSensors();
        root.refreshAsusd();
    }

    function setChargeLimit(pct) {
        const limit = Math.round(pct);
        root.run(`asusctl battery limit ${limit}`);
        root.claim("sensors.battery.charge_limit", limit);
        root.claim("asusd.charge_limit", limit);
        root.refreshSensors();
        root.refreshAsusd();
    }

    // ---- fan curves ----
    // asusd stores an independent 8-point curve per fan PER PROFILE, so every write is
    // scoped to a profile name; `data` is asusctl's own `30c:10%,49c:20%,...` form.
    //
    // Percent rather than the raw 0-255 alternative on purpose: omitting the '%' makes
    // asusctl read the numbers as a 0-255 range instead, which is silently a quarter
    // of the fan speed you meant and the one write in this shell where getting the
    // scale wrong is audible.
    function setFanCurve(profile, fan, data, points) {
        root.run(`asusctl fan-curve --mod-profile ${profile} --fan ${fan} --data '${data}'`);
        // Claimed as {temp, pct} only -- `settles()` matches on the fields named, so this
        // clears as soon as asusd reports the same shape without having to predict the pwm
        // value it derives.
        if (points !== undefined)
            root.claim(`asusd.fan_curves.${profile}.${fan}.points`, points.map(p => ({
                        temp: Math.round(p.temp),
                        pct: Math.round(p.pct)
                    })));
        root.refreshAsusd();
    }

    function setFanCurveEnabled(profile, fan, enabled) {
        root.run(`asusctl fan-curve --mod-profile ${profile} --fan ${fan} --enable-fan-curve ${enabled ? "true" : "false"}`);
        root.claim(`asusd.fan_curves.${profile}.${fan}.enabled`, enabled === true);
        root.refreshAsusd();
    }

    // Only ever the *active* profile's curves: that is all asusctl's --default touches,
    // so offering it for an inactive profile would be a button that does nothing.
    function resetFanCurves(profile) {
        root.run(`asusctl profile set ${profile} && asusctl fan-curve --default`);
        root.refreshAsusd();
    }

    // A write is the one moment the 15-second asusd poll is too slow to be honest -- the
    // claim above covers the gap, and this is what closes it: poll again shortly, so the
    // claim is confirmed and retired in about a second rather than living for a whole poll
    // interval. Delayed rather than immediate because asusd applies the change after the
    // call returns.
    //
    // It chases up to three times because one busctl round trip is not always enough --
    // profile changes in particular land after asusctl has already exited -- and stops
    // early once nothing asusd owns is still claimed. Bounded because this poll spawns a
    // dozen processes; the claim, not the polling, is what makes the control feel instant.
    property int asusdChases: 0

    function refreshAsusd() {
        root.asusdChases = 0;
        asusdRefresh.restart();
    }

    Timer {
        id: asusdRefresh
        interval: 700
        repeat: true
        onTriggered: {
            if (!asusdProc.running)
                asusdProc.running = true;
            root.asusdChases += 1;
            if (root.asusdChases >= 3 || !root.hasClaims("asusd"))
                asusdRefresh.stop();
        }
    }

    // The sensor poll is cheap, so its follow-up is a single shot: the profile and the
    // charge limit are the only two writes it reports back on.
    function refreshSensors() {
        sensorsRefresh.restart();
    }

    Timer {
        id: sensorsRefresh
        interval: 500
        onTriggered: if (!sensorsProc.running)
            sensorsProc.running = true
    }

    // Firmware power-limit / dGPU-tuning attributes -- ppt_pl1_spl,
    // ppt_pl2_sppt, ppt_pl3_fppt, nv_temp_target, nv_dynamic_boost -- each
    // writable as a plain int32 property.
    function setArmoury(nodeId, value) {
        const node = root.armoury[nodeId];
        if (!node)
            return;
        root.run(`busctl --system set-property xyz.ljones.Asusd '${node.path}' xyz.ljones.AsusArmoury CurrentValue i ${Math.round(value)}`);
        root.claim(`asusd.armoury.${nodeId}.current`, Math.round(value));
        root.refreshAsusd();
    }

    function keyboardPath() {
        return root.lighting.keyboard?.path ?? "";
    }

    function setKeyboardBrightness(level) {
        const path = root.keyboardPath();
        if (!path)
            return;
        root.run(`busctl --system set-property xyz.ljones.Asusd '${path}' xyz.ljones.Aura Brightness u ${level}`);
        root.claim("asusd.lighting.keyboard.brightness", Math.round(level));
        root.refreshAsusd();
    }

    function setKeyboardMode(mode) {
        const path = root.keyboardPath();
        if (!path)
            return;
        root.run(`busctl --system set-property xyz.ljones.Asusd '${path}' xyz.ljones.Aura LedMode u ${mode}`);
        root.claim("asusd.lighting.keyboard.mode", Math.round(mode));
        root.refreshAsusd();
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
        root.claim("asusd.lighting.keyboard.colour", [r, g, b]);
        root.refreshAsusd();
    }

    function slashPath() {
        return root.lighting.slash?.path ?? "";
    }

    function setSlashEnabled(enabled) {
        const path = root.slashPath();
        if (!path)
            return;
        root.run(`busctl --system set-property xyz.ljones.Asusd '${path}' xyz.ljones.Slash Enabled b ${enabled ? "true" : "false"}`);
        root.claim("asusd.lighting.slash.enabled", enabled === true);
        root.refreshAsusd();
    }

    function setSlashBrightness(level) {
        const path = root.slashPath();
        if (!path)
            return;
        root.run(`busctl --system set-property xyz.ljones.Asusd '${path}' xyz.ljones.Slash Brightness y ${Math.round(level)}`);
        root.claim("asusd.lighting.slash.brightness", Math.round(level));
        root.refreshAsusd();
    }
}
