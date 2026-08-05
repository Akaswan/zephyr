pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The launcher's ranking, over several sources at once. SPEC §4.2.
//
// Spotlight-shaped, not an app grid: one query box, one ranked result list drawn
// from apps, a calculator and the clipboard. Deliberately not a tab bar -- the
// point of the shape is that you type and the right thing is at the top, whatever
// kind of thing it is. Adding a source later (a file search, a window switcher
// over Niri.windows) is a new entry in `sources` and nothing else.
//
// This is the most latency-sensitive surface in the shell, which drives two
// decisions: everything below is synchronous over data that is already in memory,
// and the app list is scored, not filtered-then-sorted, so one pass produces the
// order.
Singleton {
    id: root

    property string query: ""
    property int selected: 0

    readonly property var apps: (DesktopEntries.applications?.values ?? []).filter(e => e && !e.noDisplay)

    // ---- frecency --------------------------------------------------------
    // Usage count decayed by age, so an app used constantly last month loses to
    // one used twice this week. Half-life rather than a window, because a hard
    // window makes the ordering jump the day something falls out of it.
    readonly property real halfLifeDays: 14

    function frecency(id: string): real {
        const u = Settings.appUsage[id];
        if (!u)
            return 0;
        const ageDays = (Date.now() - (u.last ?? 0)) / 86400000;
        return (u.count ?? 0) * Math.pow(0.5, ageDays / root.halfLifeDays);
    }

    function recordUse(id: string) {
        const u = Settings.appUsage[id] ?? ({
                count: 0,
                last: 0
            });
        Settings.setIn("appUsage", id, {
            count: (u.count ?? 0) + 1,
            last: Date.now()
        });
    }

    // ---- matching --------------------------------------------------------
    // Subsequence match with a position-weighted score: a prefix hit beats a hit
    // in the middle of a word, and a contiguous run beats a scattered one. Enough
    // to make "fx" find Firefox and "gimp" not find "Image Magick".
    function score(text: string, q: string): real {
        if (!q)
            return 0;
        const t = text.toLowerCase();
        const needle = q.toLowerCase();

        const exact = t.indexOf(needle);
        if (exact === 0)
            return 1000;
        if (exact > 0)
            return 700 - exact;

        // Subsequence fallback.
        let ti = 0;
        let hits = 0;
        let run = 0;
        let bestRun = 0;
        let firstAt = -1;
        for (let qi = 0; qi < needle.length; qi++) {
            const found = t.indexOf(needle[qi], ti);
            if (found < 0)
                return -1;
            if (firstAt < 0)
                firstAt = found;
            run = found === ti ? run + 1 : 1;
            bestRun = Math.max(bestRun, run);
            ti = found + 1;
            hits++;
        }
        return 300 + bestRun * 20 - firstAt;
    }

    // ---- calculator ------------------------------------------------------
    // Evaluated in-process rather than by shelling out to qalc or bc, neither of
    // which is installed -- and a launcher that spawns a subprocess per keystroke
    // is the exact thing SPEC §4.2 says this surface cannot feel like.
    //
    // The expression is whitelisted to arithmetic before it is evaluated. This is
    // a launcher, not a REPL: it should not be a way to run arbitrary JS from a
    // textbox, however convenient the parser would be.
    readonly property var calcResult: {
        const q = root.query.trim();
        if (q.length < 2)
            return null;
        if (!/^[-+*/%^().,\d\s]+$/.test(q))
            return null;
        if (!/[-+*/%^]/.test(q))
            return null;
        try {
            // ^ reads as exponentiation in a calculator, not as XOR.
            const expr = q.replace(/,/g, "").replace(/\^/g, "**");
            const value = Function("return (" + expr + ")")();
            if (typeof value !== "number" || !isFinite(value))
                return null;
            return {
                expression: q,
                value: value,
                text: String(Number(value.toFixed(10)))
            };
        } catch (e) {
            return null;
        }
    }

    // ---- results ---------------------------------------------------------
    readonly property var results: {
        const q = root.query.trim();
        const out = [];

        // The calculator goes first when it matched at all: if what you typed is
        // an expression, the answer is what you wanted, and an app that happens to
        // contain a digit is not.
        if (root.calcResult) {
            out.push({
                kind: "calc",
                icon: "calculate",
                title: root.calcResult.text,
                subtitle: root.calcResult.expression + " =",
                payload: root.calcResult.text
            });
        }

        // Apps. With an empty query this is the frecency list, which is the right
        // "just opened the launcher" state -- what you use, not what starts with A.
        const scored = [];
        for (const e of root.apps) {
            const f = root.frecency(e.id);
            if (!q) {
                if (f > 0)
                    scored.push({
                        entry: e,
                        s: f
                    });
                continue;
            }
            let s = root.score(e.name ?? "", q);
            const gs = root.score(e.genericName ?? "", q);
            const ks = root.score(e.keywords ?? "", q);
            s = Math.max(s, gs - 60, ks - 120);
            if (s < 0)
                continue;
            // Frecency breaks ties rather than driving the order: a strong text
            // match on something never opened should still win.
            scored.push({
                entry: e,
                s: s + Math.min(60, f * 12)
            });
        }
        scored.sort((a, b) => b.s - a.s);

        for (const item of scored.slice(0, q ? 12 : 8)) {
            out.push({
                kind: "app",
                icon: item.entry.icon ?? "",
                title: item.entry.name ?? "",
                subtitle: item.entry.genericName || item.entry.comment || "",
                payload: item.entry.id,
                entry: item.entry
            });
        }

        // Clipboard, and only when asked for. The same ClipHistory the Hub's card
        // reads -- one store, two entry points, not a duplicate history. It comes
        // last and only on a query because a launcher that shows your clipboard
        // unprompted is a launcher that shows your passwords to the room.
        if (q.length >= 2) {
            let n = 0;
            for (let i = 0; i < ClipHistory.items.length && n < 4; i++) {
                const entry = ClipHistory.items[i];
                const preview = ClipHistory.preview(entry.text);
                if (root.score(preview, q) < 0)
                    continue;
                out.push({
                    kind: "clip",
                    icon: "content_paste",
                    title: preview,
                    subtitle: ClipHistory.describe(entry),
                    payload: i
                });
                n++;
            }
        }

        return out;
    }

    onQueryChanged: root.selected = 0
    onResultsChanged: if (root.selected >= root.results.length)
        root.selected = Math.max(0, root.results.length - 1)

    function move(delta: int) {
        const n = root.results.length;
        if (n === 0)
            return;
        root.selected = (root.selected + delta + n) % n;
    }

    function activate(index: int) {
        const item = root.results[index ?? root.selected];
        if (!item)
            return;

        switch (item.kind) {
        case "app":
            root.recordUse(item.payload);
            // Through the entry rather than through `execString`: the entry knows
            // about Terminal=, field codes and the working directory, and
            // re-implementing any of that here would get one of them wrong.
            if (item.entry?.execute)
                item.entry.execute();
            else
                Quickshell.execDetached(["gtk-launch", item.payload]);
            break;
        case "calc":
            Quickshell.execDetached(["wl-copy", "--", item.payload]);
            Toasts.good("content_copy", "Copied", item.payload);
            break;
        case "clip":
            ClipHistory.copy(item.payload);
            break;
        }

        root.close();
    }

    function open() {
        root.query = "";
        root.selected = 0;
        Panels.launcherOpen = true;
    }

    function close() {
        Panels.launcherOpen = false;
        root.query = "";
    }
}
