pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Geometry and accent colours read straight out of the niri config, live.
//
// niri has no IPC for "what is your current config", so this parses the KDL
// itself. Files are listed in include order and later ones win, matching how
// niri resolves duplicate nodes -- so Zephyr's own generated zephyr.kdl, which
// niri includes last, overrides anything in the hand-written config.kdl.
//
// This is the read half of the loop Settings closes: NiriWrite regenerates
// zephyr.kdl in full on every change, this notices the file changed, and the
// whole shell restyles alongside niri itself.
//
// The parser only understands the shape of niri's config: named blocks,
// `key <number>` and `key "<string>"`. It counts braces, so a string value
// containing an unbalanced brace would confuse it. niri has none.
Singleton {
    id: root

    readonly property string dir: Quickshell.env("HOME") + "/.config/niri"

    // In include order, later wins. zephyr.kdl is last because niri includes it
    // last -- see NiriWrite for why Settings owns one generated file rather than
    // rewriting the user's hand-authored config.kdl.
    readonly property var sources: [mainConfig.text(), zephyrKdl.text()]

    // Which files config.kdl actually pulls in, in include order, as written.
    //
    // GpuToggle needs this and nothing else does yet: that service owns a
    // generated file, and writing the file niri *doesn't* include is a no-op that
    // cannot be detected from the write side -- setText succeeds, the session
    // restarts, and niri comes back having read a file nobody wrote. Commented
    // includes are skipped, because config.kdl keeps DMS's as documentation.
    readonly property var includes: {
        const out = [];
        for (const raw of (mainConfig.text() ?? "").split("\n")) {
            const line = raw.trim();
            if (line.startsWith("//"))
                continue;
            const hit = line.match(/^include\s+"([^"]+)"/);
            if (hit)
                out.push(hit[1]);
        }
        return out;
    }

    // ---- geometry ----
    readonly property int gaps: _blockNumber("layout", "gaps") ?? 8
    readonly property int borderWidth: _nestedNumber("layout", "border", "width") ?? 1
    readonly property int focusRingWidth: _nestedNumber("layout", "focus-ring", "width") ?? 1
    readonly property int cornerRadius: _windowRuleNumber("geometry-corner-radius") ?? 8

    // ---- colours ----
    // The focus ring is the closest thing niri has to an accent colour, and
    // Zephyr writes it (NiriWrite) from the palette -- so reading it back is how
    // the shell and the windows around it agree on one accent.
    //
    // Exposed as a nullable string rather than a `color` with a hardcoded
    // fallback: on the very first run zephyr.kdl does not exist yet, and a
    // wrong-but-confident blue for the second before NiriWrite lands is worse
    // than letting Theme fall back to the palette's own primary.
    readonly property var accentRaw: _nestedString("layout", "focus-ring", "active-color")
    readonly property bool hasAccent: root.accentRaw !== null && root.accentRaw !== undefined

    readonly property color accent: root.hasAccent ? root.accentRaw : "#89b4fa"
    readonly property color accentInactive: _nestedString("layout", "focus-ring", "inactive-color") ?? "#5c6678"
    readonly property color urgent: _nestedString("layout", "focus-ring", "urgent-color") ?? "#ed8796"

    FileView {
        id: mainConfig
        path: root.dir + "/config.kdl"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }

    FileView {
        id: zephyrKdl
        path: root.dir + "/zephyr.kdl"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }

    // ---- lookups: walk sources backwards, first hit wins ----

    function _blockNumber(block: string, key: string): var {
        return _search(text => {
            for (const body of _blocks(text, block)) {
                const v = _number(body, key);
                if (v !== null)
                    return v;
            }
            return null;
        });
    }

    function _nestedNumber(block: string, sub: string, key: string): var {
        return _search(text => _nested(text, block, sub, body => _number(body, key)));
    }

    function _nestedString(block: string, sub: string, key: string): var {
        return _search(text => _nested(text, block, sub, body => _string(body, key)));
    }

    // Only window-rules with no `match` apply to every window.
    function _windowRuleNumber(key: string): var {
        return _search(text => {
            const rules = _blocks(text, "window-rule");
            for (let i = rules.length - 1; i >= 0; i--) {
                if (/(^|\n)\s*match(\s|$)/.test(rules[i]))
                    continue;
                const v = _number(rules[i], key);
                if (v !== null)
                    return v;
            }
            return null;
        });
    }

    function _search(fn): var {
        const texts = root.sources;
        for (let i = texts.length - 1; i >= 0; i--) {
            if (!texts[i])
                continue;
            const v = fn(_strip(texts[i]));
            if (v !== null && v !== undefined)
                return v;
        }
        return null;
    }

    function _nested(text: string, block: string, sub: string, fn): var {
        for (const body of _blocks(text, block)) {
            for (const inner of _blocks(body, sub)) {
                const v = fn(inner);
                if (v !== null)
                    return v;
            }
        }
        return null;
    }

    // ---- minimal KDL scanning ----

    function _strip(text: string): string {
        return text.replace(/\/\/[^\n]*/g, "");
    }

    // Bodies of every `<name> { ... }` block, brace-counted so nesting is safe.
    function _blocks(text: string, name: string): var {
        const out = [];
        const re = new RegExp("(?:^|\\n)[ \\t]*" + name + "[ \\t]*\\{", "g");
        let m;
        while ((m = re.exec(text)) !== null) {
            const start = re.lastIndex;
            let depth = 1;
            let i = start;
            while (i < text.length && depth > 0) {
                if (text[i] === "{")
                    depth++;
                else if (text[i] === "}")
                    depth--;
                i++;
            }
            out.push(text.slice(start, i - 1));
            re.lastIndex = i;
        }
        return out;
    }

    function _number(text: string, key: string): var {
        const m = text.match(new RegExp("(?:^|\\n)[ \\t]*" + key + "[ \\t]+(-?[0-9]+(?:\\.[0-9]+)?)"));
        return m ? parseFloat(m[1]) : null;
    }

    function _string(text: string, key: string): var {
        const m = text.match(new RegExp("(?:^|\\n)[ \\t]*" + key + "[ \\t]+\"([^\"]*)\""));
        return m ? m[1] : null;
    }
}
