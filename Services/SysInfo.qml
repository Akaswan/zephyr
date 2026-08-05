pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Everything the system card reads, in one subprocess instead of the six the
// old header used. CPU and network are rate figures, so they need two samples
// and the delta between them -- that alone rules out independent pollers,
// which would each keep their own drifting baseline.
//
// Only polls while a panel that shows any of it is actually open. SPEC §3 makes
// this the default pattern for every sensor rather than a trick this one service
// happens to use: a shell built for a "be quiet on battery" laptop that itself
// burns wakeups polling hidden panels defeats its own purpose. Every reading here
// is instantaneous to collect on demand, so there is nothing lost by waiting.
Singleton {
    id: root

    property bool enabled: Panels.isOpen("hub")

    property real cpu: 0
    property int cpuTemp: 0
    property int gpuTemp: 0

    property real memUsed: 0
    property real memTotal: 0
    property real swapUsed: 0
    property real swapTotal: 0

    property real diskUsed: 0
    property real diskTotal: 0

    property real netDown: 0     // bytes/sec
    property real netUp: 0
    property real uptime: 0

    readonly property real memRatio: memTotal > 0 ? memUsed / memTotal : 0
    readonly property real swapRatio: swapTotal > 0 ? swapUsed / swapTotal : 0
    readonly property real diskRatio: diskTotal > 0 ? diskUsed / diskTotal : 0

    // ---- previous sample, for the rate figures ----
    property real _prevIdle: -1
    property real _prevTotal: 0
    property real _prevRx: -1
    property real _prevTx: 0
    property real _prevStamp: 0

    function fmtBytes(n) {
        if (n >= 1073741824)
            return (n / 1073741824).toFixed(1) + "G";
        if (n >= 1048576)
            return (n / 1048576).toFixed(1) + "M";
        if (n >= 1024)
            return (n / 1024).toFixed(0) + "K";
        return Math.round(n) + "B";
    }

    function fmtRate(n) {
        if (n >= 1048576)
            return (n / 1048576).toFixed(1);
        if (n >= 1024)
            return (n / 1024).toFixed(0);
        return "0";
    }

    function rateUnit(n) {
        return n >= 1048576 ? "MB/s" : "KB/s";
    }

    readonly property string uptimeText: {
        const t = root.uptime;
        const d = Math.floor(t / 86400);
        const h = Math.floor((t % 86400) / 3600);
        const m = Math.floor((t % 3600) / 60);
        if (d > 0)
            return d + "d " + h + "h";
        if (h > 0)
            return h + "h " + m + "m";
        return m + "m";
    }

    // Sections rather than inline JSON: building JSON in shell means quoting
    // process names and mount points by hand, and one stray quote silently
    // yields an unparseable blob. Splitting on markers cannot be broken by
    // the content.
    readonly property string script: "echo '#cpu'; grep '^cpu ' /proc/stat; " + "echo '#mem'; grep -E '^(MemTotal|MemAvailable|SwapTotal|SwapFree):' /proc/meminfo; " + "echo '#net'; grep -E '^[[:space:]]*(en|wl|eth|wlan|usb)' /proc/net/dev; " + "echo '#up'; cut -d' ' -f1 /proc/uptime; " + "echo '#disk'; df -B1 --output=size,used / | tail -n1; " + "echo '#temp'; for h in /sys/class/hwmon/*; do printf '%s %s\\n' \"$(cat $h/name 2>/dev/null)\" \"$(cat $h/temp1_input 2>/dev/null || echo -)\"; done"

    function parse(out) {
        const now = Date.now();
        const sections = {};
        let key = "";
        for (const line of String(out).split("\n")) {
            if (line.startsWith("#")) {
                key = line.substring(1);
                sections[key] = [];
            } else if (key && line.trim().length) {
                sections[key].push(line);
            }
        }

        // ---- cpu ----
        const cpuLine = (sections.cpu ?? [])[0];
        if (cpuLine) {
            const p = cpuLine.trim().split(/\s+/);
            const idle = Number(p[4]) + Number(p[5]);
            let total = 0;
            for (let i = 1; i < p.length; i++)
                total += Number(p[i]);
            const dt = total - root._prevTotal;
            if (root._prevIdle >= 0 && dt > 0)
                root.cpu = Math.max(0, Math.min(1, 1 - (idle - root._prevIdle) / dt));
            root._prevIdle = idle;
            root._prevTotal = total;
        }

        // ---- memory ----
        const mem = {};
        for (const line of sections.mem ?? []) {
            const m = line.match(/^(\w+):\s+(\d+)/);
            if (m)
                mem[m[1]] = Number(m[2]) * 1024;
        }
        root.memTotal = mem.MemTotal ?? 0;
        root.memUsed = (mem.MemTotal ?? 0) - (mem.MemAvailable ?? 0);
        root.swapTotal = mem.SwapTotal ?? 0;
        root.swapUsed = (mem.SwapTotal ?? 0) - (mem.SwapFree ?? 0);

        // ---- network ----
        let rx = 0, tx = 0;
        for (const line of sections.net ?? []) {
            const p = line.trim().split(/\s+/);
            rx += Number(p[1]) || 0;
            tx += Number(p[9]) || 0;
        }
        const dt = (now - root._prevStamp) / 1000;
        if (root._prevRx >= 0 && dt > 0) {
            root.netDown = Math.max(0, (rx - root._prevRx) / dt);
            root.netUp = Math.max(0, (tx - root._prevTx) / dt);
        }
        root._prevRx = rx;
        root._prevTx = tx;
        root._prevStamp = now;

        // ---- uptime ----
        root.uptime = Number((sections.up ?? [])[0]) || 0;

        // ---- disk ----
        const disk = ((sections.disk ?? [])[0] ?? "").trim().split(/\s+/);
        root.diskTotal = Number(disk[0]) || 0;
        root.diskUsed = Number(disk[1]) || 0;

        // ---- temperatures ----
        // hwmon numbering is discovery-ordered and shuffles between boots, so
        // match on the driver name rather than caching a hwmonN path.
        for (const line of sections.temp ?? []) {
            const sp = line.lastIndexOf(" ");
            if (sp < 0)
                continue;
            const name = line.substring(0, sp);
            const raw = Number(line.substring(sp + 1));
            if (!raw)
                continue;
            if (name === "k10temp" || name === "coretemp")
                root.cpuTemp = Math.round(raw / 1000);
            else if (name === "amdgpu")
                root.gpuTemp = Math.round(raw / 1000);
        }
    }

    Process {
        id: proc
        command: ["bash", "-lc", root.script]
        stdout: StdioCollector {
            onStreamFinished: root.parse(text)
        }
    }

    Timer {
        interval: 2000
        repeat: true
        running: root.enabled
        triggeredOnStart: true
        onTriggered: if (!proc.running)
            proc.running = true
    }

    // A closed hub leaves stale deltas behind; clearing the baseline means the
    // first sample after reopening is discarded rather than reported as a
    // giant spike covering however long the panel was shut.
    onEnabledChanged: {
        if (!root.enabled) {
            root._prevIdle = -1;
            root._prevRx = -1;
        }
    }

    // ---- top processes, only while that section is open ----
    property bool processesEnabled: false
    property var processes: []

    Process {
        id: psProc
        command: ["bash", "-lc", "ps -eo pid,pcpu,pmem,comm --sort=-pcpu --no-headers | head -6"]
        stdout: StdioCollector {
            onStreamFinished: {
                const rows = [];
                for (const line of String(text).trim().split("\n")) {
                    const p = line.trim().split(/\s+/);
                    if (p.length < 4)
                        continue;
                    rows.push({
                        pid: p[0],
                        cpu: p[1],
                        mem: p[2],
                        name: p.slice(3).join(" ")
                    });
                }
                root.processes = rows;
            }
        }
    }

    Timer {
        interval: 2500
        repeat: true
        running: root.enabled && root.processesEnabled
        triggeredOnStart: true
        onTriggered: if (!psProc.running)
            psProc.running = true
    }

    function kill(pid) {
        Quickshell.execDetached(["kill", String(pid)]);
    }
}
