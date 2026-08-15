pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// What the machine is actually running, for the Tasks window (Mod+M).
//
// Only samples while that window is open, which is SPEC §3's rule for every sensor in
// this shell rather than a trick this one service happens to use: a process table is
// four hundred file reads a tick, and a shell built to be quiet on battery cannot be
// paying that for a window nobody has open.
//
// ---- why this does not just read `ps -o pcpu` ----------------------------------
//
// `ps` reports CPU as the process' *lifetime average* -- total CPU time divided by
// elapsed time since it started. A browser that has been up for three days at 2%
// average still reads 2% while it is pegging a core, which is the one moment anybody
// opens a task manager. So the CPU column here is a real delta: utime+stime out of
// /proc/<pid>/stat, differenced against the previous sample, over the same interval's
// worth of total jiffies out of /proc/stat.
//
// That total is also why no HZ constant and no core count appear anywhere below. The
// aggregate `cpu` line sums every core, so `delta_process / delta_total` is already a
// share of the whole machine -- it needs neither. And a share of the whole machine is
// the right unit here rather than htop's share-of-one-core, because it is the same
// unit the CPU stat at the top of the window is in: the column adds up to the gauge
// above it instead of disagreeing with it.
//
// `ps` still runs, for the one thing /proc/<pid>/stat is bad at: `comm` is truncated
// to fifteen characters, so half the names come out as "Isolated Web Co". The full
// argv is worth the second process.
Singleton {
    id: root

    // Bound rather than armed from shell.qml (the trap CLAUDE.md records three times
    // over), because the window that reads this is built at startup and never torn
    // down -- so the singleton exists from the first frame and this is simply false
    // until it is opened.
    readonly property bool enabled: Panels.tasksOpen

    // ---- tuning ---------------------------------------------------------
    readonly property int sampleInterval: 2000

    // A CPU delta over two seconds is genuinely noisy, and the sort key is the CPU
    // column: unsmoothed, the top ten rows swap places every tick and the list is
    // unreadable while you are trying to point at something in it. Weighted toward
    // the new sample so a process that starts working still jumps to the top on the
    // next tick rather than easing there.
    readonly property real cpuSmoothing: 0.45

    // ---- machine-wide readouts ------------------------------------------
    property real cpu: 0
    property real memUsed: 0
    property real memTotal: 0
    property real swapUsed: 0
    property real swapTotal: 0
    property real load1: 0

    readonly property real memRatio: root.memTotal > 0 ? root.memUsed / root.memTotal : 0
    readonly property real swapRatio: root.swapTotal > 0 ? root.swapUsed / root.swapTotal : 0

    // One entry per live process: { pid, name, args, cpu, mem, threads, kernel }.
    property var processes: []
    property int threadCount: 0

    property int sampleCount: 0

    // The first sample can only establish a baseline -- every delta needs a previous
    // reading to subtract. Said out loud so the window can show "sampling…" rather
    // than a table of confident zeroes sorted into a meaningless order.
    readonly property bool warming: root.sampleCount < 2

    // ---- what the window is asking for ----------------------------------
    // "apps" groups every process of one program into a single row and drops kernel
    // threads; "all" is one row per process, kernel threads included. Two views of
    // the same sample rather than two samples.
    property string mode: "apps"
    property string query: ""
    property string sortKey: "cpu"     // cpu | mem | name | pid
    property bool sortDesc: true

    // Selection is by key, not by index. The list re-sorts under the pointer every
    // couple of seconds, and an index would quietly come to mean a different process
    // between selecting one and pressing End task on it.
    property string selectedKey: ""

    function sortBy(key: string): void {
        if (root.sortKey === key) {
            root.sortDesc = !root.sortDesc;
            return;
        }
        root.sortKey = key;
        // Names read naturally A→Z; every other column is a "biggest first" question.
        root.sortDesc = key !== "name";
    }

    // ---- the rows the table draws ---------------------------------------
    readonly property var rows: {
        const q = root.query.trim().toLowerCase();
        const grouped = root.mode === "apps";

        const matched = root.processes.filter(p => {
            if (grouped && p.kernel)
                return false;
            if (!q)
                return true;
            return p.name.toLowerCase().indexOf(q) >= 0 || p.args.toLowerCase().indexOf(q) >= 0 || p.pid.indexOf(q) === 0;
        });

        let out = [];
        if (grouped) {
            const byName = {};
            for (const p of matched) {
                let g = byName[p.name];
                if (!g) {
                    g = byName[p.name] = {
                        key: "g:" + p.name,
                        name: p.name,
                        detail: "",
                        args: p.args,
                        cpu: 0,
                        mem: 0,
                        threads: 0,
                        count: 0,
                        pids: [],
                        kernel: false
                    };
                    out.push(g);
                }
                g.cpu += p.cpu;
                g.mem += p.mem;
                g.threads += p.threads;
                g.count++;
                g.pids.push(p.pid);
            }
            for (const g of out)
                g.detail = g.count > 1 ? "×" + g.count : g.args;
        } else {
            out = matched.map(p => ({
                        key: "p:" + p.pid,
                        name: p.name,
                        detail: p.args,
                        args: p.args,
                        cpu: p.cpu,
                        mem: p.mem,
                        threads: p.threads,
                        count: 1,
                        pids: [p.pid],
                        kernel: p.kernel
                    }));
        }

        const dir = root.sortDesc ? -1 : 1;
        out.sort((a, b) => {
            if (root.sortKey === "name")
                return dir * a.name.localeCompare(b.name);
            if (root.sortKey === "mem")
                return dir * (a.mem - b.mem);
            if (root.sortKey === "pid")
                return dir * (Number(a.pids[0]) - Number(b.pids[0]));
            // Ties on CPU are the common case -- most of the table is at zero -- so
            // memory breaks them rather than leaving the idle half of the list in
            // whatever order /proc happened to be walked in.
            return dir * (a.cpu - b.cpu) || (b.mem - a.mem);
        });
        return out;
    }

    readonly property var selected: root.rows.find(r => r.key === root.selectedKey) ?? null
    readonly property int selectedIndex: root.rows.findIndex(r => r.key === root.selectedKey)

    // Arrow keys from the filter field, which is what holds focus the whole time --
    // a table that took focus to be navigable would take it away from the box you
    // are typing the filter into.
    function move(delta: int): void {
        const list = root.rows;
        if (!list.length)
            return;
        const at = root.selectedIndex;
        const next = at < 0 ? (delta > 0 ? 0 : list.length - 1) : Math.max(0, Math.min(list.length - 1, at + delta));
        root.selectedKey = list[next].key;
    }

    // What the CPU bars in the rows are drawn against. Relative to the busiest row
    // rather than to 100%, because on an idle machine every absolute bar is one pixel
    // and the column stops telling you anything; the floor is what stops a 0.4%
    // background process from filling its row the moment nothing else is running.
    readonly property real cpuScale: {
        let top = 0;
        for (const r of root.rows)
            top = Math.max(top, r.cpu);
        return Math.max(6, top);
    }

    // ---- naming ---------------------------------------------------------
    // A process is named by its argv, not by `comm`, so "code" is code and not
    // "code-oss" truncated. Interpreters are unwrapped one level: `python3
    // /usr/bin/foo` is foo, because a table with nine rows called "python3" in it has
    // told you nothing.
    readonly property var interpreters: ({
            python: 1,
            python2: 1,
            python3: 1,
            perl: 1,
            ruby: 1,
            node: 1,
            bash: 1,
            sh: 1,
            zsh: 1,
            dash: 1,
            fish: 1
        })

    function nameFor(args: string): string {
        if (!args)
            return "?";
        // ps brackets a kernel thread's name, since it has no argv at all.
        if (args.charAt(0) === "[")
            return args.replace(/^\[/, "").replace(/\]$/, "");

        const tokens = args.split(" ").filter(t => t.length > 0);
        if (!tokens.length)
            return "?";

        let base = tokens[0].split("/").pop();
        if (root.interpreters[base]) {
            for (let i = 1; i < tokens.length; i++) {
                if (tokens[i].charAt(0) === "-")
                    continue;
                base = tokens[i].split("/").pop();
                break;
            }
        }
        return base;
    }

    function fmtBytes(n: real): string {
        if (n >= 1073741824)
            return (n / 1073741824).toFixed(1);
        if (n >= 1048576)
            return (n / 1048576).toFixed(0);
        return (n / 1024).toFixed(0);
    }

    function byteUnit(n: real): string {
        if (n >= 1073741824)
            return "GB";
        if (n >= 1048576)
            return "MB";
        return "KB";
    }

    // ---- ending a task --------------------------------------------------
    // TERM first, always, and KILL only from the second, separately-labelled control:
    // TERM is the signal a program can save its work on, and a task manager whose
    // primary button skips it is a task manager that eats unsaved buffers.
    function endTask(row): void {
        if (!row)
            return;
        for (const pid of row.pids)
            Quickshell.execDetached(["kill", "-TERM", String(pid)]);
        settle.restart();
    }

    function forceQuit(row): void {
        if (!row)
            return;
        for (const pid of row.pids)
            Quickshell.execDetached(["kill", "-KILL", String(pid)]);
        settle.restart();
    }

    // A signalled process takes a moment to actually go, and the ordinary two-second
    // tick is long enough that the row sits there looking like the click missed.
    Timer {
        id: settle
        interval: 350
        repeat: false
        onTriggered: root.sample()
    }

    // ---- sampling -------------------------------------------------------
    // Sections rather than JSON, the same shape Services/SysInfo.qml uses and for the
    // same reason: building JSON in shell means quoting arbitrary command lines by
    // hand, and one process started with a stray quote in its argv silently yields an
    // unparseable blob. Splitting on markers cannot be broken by the content.
    //
    // The awk strips through the *last* ")" rather than the first, because a process
    // may legally have a parenthesis in its name -- and everything after it is
    // whitespace-separated and safe to split. Fields are then offset by two: utime is
    // /proc stat field 14, which is f[12] here.
    readonly property string script: "echo '#stat'; grep '^cpu ' /proc/stat; " + "echo '#mem'; grep -E '^(MemTotal|MemAvailable|SwapTotal|SwapFree):' /proc/meminfo; " + "echo '#load'; cut -d' ' -f1 /proc/loadavg; " + "echo '#jif'; awk '{ s = $0; sub(/^.*\\) /, \"\", s); split(FILENAME, p, \"/\"); split(s, f, \" \"); print p[3], f[12] + f[13] }' /proc/[0-9]*/stat 2>/dev/null; " + "echo '#ps'; ps -eo pid=,rss=,nlwp=,args= 2>/dev/null"

    // ---- previous sample, for the deltas ----
    property real prevTotal: 0
    property real prevIdle: -1
    property var prevJiffies: ({})
    property var prevCpu: ({})

    function sample(): void {
        if (!proc.running)
            proc.running = true;
    }

    function parse(out: string): void {
        const sections = {};
        let key = "";
        for (const line of String(out).split("\n")) {
            if (line.charAt(0) === "#") {
                key = line.substring(1);
                sections[key] = [];
            } else if (key && line.trim().length) {
                sections[key].push(line);
            }
        }

        // ---- machine-wide CPU, and the divisor every process share uses ----
        let total = 0;
        let idle = 0;
        const cpuLine = (sections.stat ?? [])[0];
        if (cpuLine) {
            const p = cpuLine.trim().split(/\s+/);
            idle = Number(p[4]) + Number(p[5]);
            for (let i = 1; i < p.length; i++)
                total += Number(p[i]);
        }
        const dTotal = total - root.prevTotal;
        if (root.prevIdle >= 0 && dTotal > 0)
            root.cpu = Math.max(0, Math.min(1, 1 - (idle - root.prevIdle) / dTotal));
        root.prevIdle = idle;
        root.prevTotal = total;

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

        root.load1 = Number((sections.load ?? [])[0]) || 0;

        // ---- per-process CPU time ----
        const jiffies = {};
        for (const line of sections.jif ?? []) {
            const sp = line.indexOf(" ");
            if (sp > 0)
                jiffies[line.substring(0, sp)] = Number(line.substring(sp + 1));
        }

        // ---- identity, and the join ----
        const prevJif = root.prevJiffies;
        const prevCpu = root.prevCpu;
        const nextJif = {};
        const nextCpu = {};
        const list = [];
        let threads = 0;

        for (const line of sections.ps ?? []) {
            const m = line.match(/^\s*(\d+)\s+(\d+)\s+(\d+)\s+(.*)$/);
            if (!m)
                continue;

            const pid = m[1];
            const args = m[4];
            const now = jiffies[pid];

            let share = 0;
            if (now !== undefined) {
                nextJif[pid] = now;
                const before = prevJif[pid];
                if (before !== undefined && dTotal > 0)
                    share = Math.max(0, Math.min(100, 100 * (now - before) / dTotal));
            }

            // Only smooth against a reading this process actually had. A pid that has
            // just appeared has no history to be smoothed toward, and seeding it from
            // a recycled pid's would be worse than not smoothing at all.
            const settled = prevCpu[pid] !== undefined ? prevCpu[pid] * root.cpuSmoothing + share * (1 - root.cpuSmoothing) : share;
            nextCpu[pid] = settled;

            const count = Number(m[3]) || 1;
            threads += count;

            list.push({
                pid: pid,
                name: root.nameFor(args),
                args: args,
                cpu: settled,
                mem: Number(m[2]) * 1024,
                threads: count,
                kernel: args.charAt(0) === "["
            });
        }

        root.prevJiffies = nextJif;
        root.prevCpu = nextCpu;
        root.processes = list;
        root.threadCount = threads;
        root.sampleCount = root.sampleCount + 1;
    }

    Process {
        id: proc
        command: ["bash", "-lc", root.script]
        stdout: StdioCollector {
            onStreamFinished: root.parse(text)
        }
    }

    Timer {
        // The first two samples come fast, because the second one is what turns the
        // baseline into readings: at the resting interval the table would sit at a
        // uniform zero, sorted meaninglessly, for two full seconds after opening.
        interval: root.warming ? 500 : root.sampleInterval
        repeat: true
        running: root.enabled
        triggeredOnStart: true
        onTriggered: root.sample()
    }

    // Everything held here describes a window that is now shut. The deltas would
    // otherwise report however long it was closed for as one enormous spike, and the
    // traces would draw a gap as though it were continuous time.
    onEnabledChanged: {
        if (root.enabled)
            return;
        root.prevIdle = -1;
        root.prevJiffies = ({});
        root.prevCpu = ({});
        root.sampleCount = 0;
        root.processes = [];
        root.query = "";
        root.selectedKey = "";
    }
}
