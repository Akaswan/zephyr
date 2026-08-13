pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The launcher's ranking, over several sources at once. SPEC §4.2.
//
// Spotlight-shaped, not an app grid: one query box, one ranked result list drawn
// from apps, files, open windows, a calculator and the clipboard. Deliberately
// not a tab bar -- the point of the shape is that you type and the right thing
// is at the top, whatever kind of thing it is.
//
// This is the most latency-sensitive surface in the shell, which drives two
// decisions: everything below is synchronous over data that is already in memory,
// and the app list is scored, not filtered-then-sorted, so one pass produces the
// order.
Singleton {
    id: root

    property string query: ""
    property int selected: 0

    // Keep the complete launchable list available to Settings as well as the
    // filtered list used by the launcher itself. A hidden entry needs to remain
    // discoverable there, otherwise there would be no way to unhide it again.
    readonly property var allApps: (DesktopEntries.applications?.values ?? []).filter(e => e && !e.noDisplay)
    readonly property var apps: root.allApps.filter(e => !root.isBlacklisted(e.id))

    function isBlacklisted(id: string): bool {
        return !!id && Settings.launcherBlacklist[id] === true;
    }

    function setBlacklisted(id: string, blacklisted: bool) {
        if (!id)
            return;
        Settings.setIn("launcherBlacklist", id, blacklisted);
    }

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

    function fileFrecency(path: string): real {
        const u = Settings.fileUsage[path];
        if (!u)
            return 0;
        const ageDays = (Date.now() - (u.last ?? 0)) / 86400000;
        return (u.count ?? 0) * Math.pow(0.5, ageDays / root.halfLifeDays);
    }

    function recordFileUse(path: string) {
        const u = Settings.fileUsage[path] ?? ({
                count: 0,
                last: 0
            });
        Settings.setIn("fileUsage", path, {
            count: (u.count ?? 0) + 1,
            last: Date.now()
        });
    }

    function clearUsageHistory() {
        Settings.reset("appUsage");
        Settings.reset("fileUsage");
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

    // ---- file search -----------------------------------------------------
    // `fd` is deliberately only launched after a short debounce and only below
    // the folders the user opted into. This keeps a full home-directory walk out
    // of the hot path while still making a filename feel as direct as an app.
    readonly property var fileRoots: {
        const home = Quickshell.env("HOME");
        const enabled = Settings.launcherFileFolders;
        const folders = {
            desktop: "Desktop",
            documents: "Documents",
            downloads: "Downloads",
            pictures: "Pictures",
            videos: "Videos",
            music: "Music"
        };
        const roots = [];
        for (const key in folders)
            if (enabled[key] !== false)
                roots.push(home + "/" + folders[key]);
        return roots;
    }

    readonly property var excludedFileExtensions: Settings.launcherFileExcludedExtensions
        .split(/[\s,]+/)
        .map(extension => extension.replace(/^\./, "").toLowerCase())
        .filter(extension => extension.length > 0)

    readonly property bool shouldSearchFiles: Settings.launcherFilesEnabled
        && root.query.trim().length >= 2 && root.fileRoots.length > 0
    readonly property string fileSearchKey: [
        root.query,
        Settings.launcherFilesEnabled,
        JSON.stringify(Settings.launcherFileFolders),
        Settings.launcherFileIncludeHidden,
        Settings.launcherFileExcludeCaches,
        Settings.launcherFileIncludeFolders,
        Settings.launcherFileResultLimit,
        Settings.launcherFileExcludedExtensions
    ].join("\u001f")

    property var fileResults: []
    property string activeFileSearchKey: ""
    property bool fileSearchPending: false
    readonly property bool searchingFiles: fileSearch.running || fileSearchDelay.running

    function fileName(path: string): string {
        const slash = path.lastIndexOf("/");
        return slash >= 0 ? path.slice(slash + 1) : path;
    }

    function shortPath(path: string): string {
        const home = Quickshell.env("HOME");
        return path.indexOf(home + "/") === 0 ? "~/" + path.slice(home.length + 1) : path;
    }

    function fileSearchCommand(): var {
        // `--fixed-strings` is important: launcher input is text, not a regular
        // expression. It also gives `fd` substring semantics without needing to
        // interpolate user input into a shell command.
        const limit = Math.max(5, Settings.launcherFileResultLimit * 5);
        const args = ["fd", "--fixed-strings", "--ignore-case", "--full-path",
            "--absolute-path", "--color", "never", "--max-results", String(limit),
            "--type", "file"];
        if (Settings.launcherFileIncludeFolders)
            args.push("--type", "directory");
        if (Settings.launcherFileIncludeHidden)
            args.push("--hidden");
        if (Settings.launcherFileExcludeCaches)
            args.push("--exclude", ".cache", "--exclude", "Cache");
        for (const extension of root.excludedFileExtensions)
            args.push("--exclude", "*." + extension);
        args.push("--", root.query.trim());
        return args.concat(root.fileRoots);
    }

    function scheduleFileSearch() {
        root.fileResults = [];
        fileSearchDelay.stop();
        if (!root.shouldSearchFiles) {
            root.fileSearchPending = false;
            return;
        }
        root.fileSearchPending = true;
        if (!fileSearch.running)
            fileSearchDelay.start();
    }

    function startFileSearch() {
        if (!root.shouldSearchFiles || fileSearch.running)
            return;
        root.fileSearchPending = false;
        root.activeFileSearchKey = root.fileSearchKey;
        fileSearch.command = root.fileSearchCommand();
        fileSearch.running = true;
    }

    function receiveFileResults(text: string) {
        if (root.activeFileSearchKey !== root.fileSearchKey)
            return;
        const paths = [];
        const seen = ({});
        for (const rawPath of String(text).split("\n")) {
            const folder = rawPath.endsWith("/");
            const path = folder ? rawPath.replace(/\/+$/, "") : rawPath;
            if (!path || seen[path])
                continue;
            seen[path] = true;
            paths.push({
                path: path,
                folder: folder
            });
        }
        root.fileResults = paths;
    }

    onFileSearchKeyChanged: root.scheduleFileSearch()

    Timer {
        id: fileSearchDelay

        interval: 100
        repeat: false
        onTriggered: root.startFileSearch()
    }

    Process {
        id: fileSearch

        stdout: StdioCollector {
            onStreamFinished: root.receiveFileResults(String(text))
        }
        onExited: {
            if (root.fileSearchPending || root.activeFileSearchKey !== root.fileSearchKey) {
                if (root.shouldSearchFiles) {
                    root.fileSearchPending = false;
                    fileSearchDelay.restart();
                }
            }
        }
    }

    // ---- results ---------------------------------------------------------
    readonly property var results: {
        const q = root.query.trim();
        const out = [];

        // The calculator goes first when it matched at all: if what you typed is
        // an expression, the answer is what you wanted, and an app that happens to
        // contain a digit is not.
        if (Settings.launcherCalculatorEnabled && root.calcResult) {
            out.push({
                kind: "calc",
                icon: "calculate",
                title: root.calcResult.text,
                subtitle: root.calcResult.expression + " =",
                payload: root.calcResult.text
            });
        }

        // Apps, files and windows share one score so a very strong filename hit
        // can win over a vague app match. With an empty query, apps alone become
        // the frecency list -- the right "just opened the launcher" state.
        const scored = [];
        if (Settings.launcherAppsEnabled) {
            for (const e of root.apps) {
                const f = root.frecency(e.id);
                if (!q) {
                    if (f > 0) {
                        scored.push({
                            result: {
                                kind: "app",
                                icon: e.icon ?? "",
                                title: e.name ?? "",
                                subtitle: e.genericName || e.comment || "",
                                payload: e.id,
                                entry: e
                            },
                            s: f
                        });
                    }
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
                    result: {
                        kind: "app",
                        icon: e.icon ?? "",
                        title: e.name ?? "",
                        subtitle: e.genericName || e.comment || "",
                        payload: e.id,
                        entry: e
                    },
                    s: s + Math.min(60, f * 12)
                });
            }
        }

        if (q && Settings.launcherFilesEnabled) {
            for (const file of root.fileResults) {
                const path = file.path;
                const title = root.fileName(path);
                const match = Math.max(root.score(title, q), root.score(path, q) - 80);
                if (match < 0)
                    continue;
                const f = Settings.launcherFileRecentFirst ? root.fileFrecency(path) : 0;
                scored.push({
                    result: {
                        kind: file.folder ? "folder" : "file",
                        icon: file.folder ? "folder" : "draft",
                        title: title,
                        subtitle: root.shortPath(path),
                        payload: path
                    },
                    s: match - 30 + Math.min(60, f * 12)
                });
            }
        }

        if (q && Settings.launcherWindowsEnabled) {
            for (const window of Object.values(Niri.windows)) {
                const title = window.title || window.app_id || "Untitled window";
                const appId = window.app_id ?? "";
                const match = Math.max(root.score(title, q), root.score(appId, q) - 60);
                if (match < 0)
                    continue;
                const workspace = Niri.workspaces.find(ws => ws.id === window.workspace_id);
                const workspaceName = workspace?.name || workspace?.idx || "another workspace";
                scored.push({
                    result: {
                        kind: "window",
                        icon: "window",
                        title: title,
                        subtitle: appId ? appId + " · " + workspaceName : String(workspaceName),
                        payload: window.id
                    },
                    s: match - 20
                });
            }
        }

        scored.sort((a, b) => b.s - a.s);

        const primaryLimit = q ? Math.max(12, Settings.launcherFileResultLimit) : 5;
        for (const item of scored.slice(0, primaryLimit))
            out.push(item.result);

        // Clipboard, and only when asked for. The same ClipHistory the Hub's card
        // reads -- one store, two entry points, not a duplicate history. It comes
        // last and only on a query because a launcher that shows your clipboard
        // unprompted is a launcher that shows your passwords to the room.
        if (Settings.launcherClipboardEnabled && q.length >= 2) {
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
        case "file":
            root.recordFileUse(item.payload);
            Quickshell.execDetached(["xdg-open", item.payload]);
            break;
        // A folder goes to the file manager by name rather than through xdg-open. Same
        // destination when the mime default agrees, but this is the one result kind
        // where the shell has an opinion of its own (Settings.fileManager) and should
        // not be second-guessed by whatever last registered for inode/directory --
        // which on this machine was kitty, so every folder result opened a terminal.
        case "folder":
            root.recordFileUse(item.payload);
            Quickshell.execDetached([Settings.fileManager, item.payload]);
            break;
        case "window":
            Quickshell.execDetached(["niri", "msg", "action", "focus-window", "--id", String(item.payload)]);
            break;
        }

        root.close();
    }

    function open() {
        root.query = "";
        root.selected = 0;
        Panels.showLauncher();
    }

    function close() {
        Panels.launcherOpen = false;
        root.query = "";
    }
}
