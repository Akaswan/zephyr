pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Clipboard history without cliphist.
//
// Quickshell exposes Quickshell.clipboardText, but Qt only receives selection
// events on a Wayland surface that holds keyboard focus -- and this shell's
// surfaces deliberately do not. wl-paste speaks wlr-data-control instead,
// which is focus-independent and is exactly how cliphist gets its data, so
// watching it directly costs one long-lived process and skips the daemon,
// the extra package and its separate store.
//
// Named ClipHistory rather than Clipboard on purpose: a singleton whose name
// collides with a built-in type gets silently shadowed, with every read
// coming back empty and nothing in the log.
Singleton {
    id: root

    // [{ text, ts }], newest first.
    property var items: []
    property int maxItems: 50

    // Only the first line ever gets rendered, so there is no reason to keep
    // a 4MB paste of a log file resident and write it back to disk on every
    // subsequent copy.
    readonly property int maxLength: 20000

    readonly property string file: Quickshell.stateDir + "/clipboard.json"
    property bool loaded: false

    readonly property bool available: true

    function preview(text) {
        const firstLine = String(text).split("\n").find(l => l.trim().length > 0) ?? "";
        return firstLine.trim().substring(0, 200);
    }

    function describe(entry) {
        const text = String(entry.text ?? "");
        const lines = text.split("\n").length;
        const chars = text.length + " chars";
        return lines > 1 ? lines + " lines · " + chars : chars;
    }

    function add(text) {
        const value = String(text ?? "");
        if (!value.trim().length || value.length > root.maxLength)
            return;

        // A copy from the history list re-enters through the watcher, which is
        // the behaviour you want -- it just moves that entry back to the top
        // rather than adding a duplicate.
        const next = root.items.filter(e => e.text !== value);
        next.unshift({
            text: value,
            ts: Date.now()
        });
        root.items = next.slice(0, root.maxItems);
        saveTimer.restart();
    }

    function copy(index) {
        const entry = root.items[index];
        if (entry)
            Quickshell.execDetached(["wl-copy", "--", entry.text]);
    }

    function remove(index) {
        const next = root.items.slice();
        next.splice(index, 1);
        root.items = next;
        saveTimer.restart();
    }

    function clear() {
        root.items = [];
        Quickshell.execDetached(["wl-copy", "--clear"]);
        saveTimer.restart();
    }

    // wl-paste --watch runs the command once per new selection with the
    // content on stdin. The trailing RS is what turns a stream of those runs
    // into parseable records -- a newline split would cut every multi-line
    // clip into pieces, and RS cannot appear in text anyone actually copies.
    Process {
        running: true
        command: ["wl-paste", "--type", "text", "--watch", "sh", "-c", "cat; printf '\\036'"]

        stdout: SplitParser {
            splitMarker: "\x1e"
            onRead: data => root.add(data)
        }
    }

    // ---- persistence ----
    Timer {
        id: saveTimer
        interval: 1000
        onTriggered: if (root.loaded)
            store.setText(JSON.stringify(root.items))
    }

    // Merged rather than assigned. The read is async, and the watcher can
    // capture a copy before it lands -- assigning the file's contents over
    // the top silently dropped anything copied in that window, which is
    // exactly the moment after login when you are most likely to be copying
    // something you care about.
    function merge(stored) {
        const seen = {};
        const out = [];
        for (const entry of root.items.concat(stored)) {
            if (!entry || typeof entry.text !== "string" || seen[entry.text])
                continue;
            seen[entry.text] = true;
            out.push(entry);
        }
        root.items = out.slice(0, root.maxItems);
    }

    FileView {
        id: store
        path: root.file
        printErrors: false

        onLoaded: {
            try {
                const parsed = JSON.parse(store.text());
                if (Array.isArray(parsed))
                    root.merge(parsed);
            } catch (e) {}
            root.loaded = true;
        }

        // No history file yet on a fresh install; that is the normal first
        // run, not an error, and saving has to be armed either way.
        onLoadFailed: root.loaded = true
    }
}
