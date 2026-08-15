pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Read *and write* niri's keybinds, in the files the user already keeps them in.
//
// SPEC §4.17 put an editable keybind UI out of scope, and CLAUDE.md restates the reason:
// the only two ways anyone had thought of to write binds were both bad. Re-emitting
// arbitrary hand-written KDL eats comments out of a file the user maintains, and moving
// every bind into a generated file takes them out of that file entirely. NiriWrite exists
// precisely to avoid the first, and zephyr-binds.kdl says in its own header that nothing
// rewrites it.
//
// There is a third way, and it is what this does: **edit one line**. Every bind in niri's
// config is a single line -- `Key attrs { action; }` -- so a bind is addressable as (file,
// line index). Changing one means replacing that one line; deleting one means dropping it;
// adding one means inserting a line before the binds block's closing brace. Every other
// byte of the file, every comment, every blank line and every hand-tuned bit of spacing, is
// untouched because it is never rewritten. That is a much smaller claim than "we own this
// file", and it is the whole reason this is now safe to do.
//
// Two properties follow from it and are load-bearing:
//
//   - A bind this parser does not recognise is invisible to it, and invisible means safe:
//     it is never listed, never renumbered and never rewritten. The failure mode of the
//     read-only cheat sheet (show less than is there) is also the failure mode here.
//   - Nothing is written until `niri validate` has accepted it. The candidate line is
//     validated on its own, in a throwaway config in /tmp, so a typo never reaches the
//     real file at all -- niri never sees a broken config and there is nothing to roll
//     back. niri's own error text is what the user is shown.
Singleton {
    id: root

    readonly property string dir: Quickshell.env("HOME") + "/.config/niri"

    // Most binds are not in config.kdl -- they are in whichever file it includes for them.
    // Resolved from NiriConfig.includes rather than hardcoded, so this follows the include
    // if it is ever pointed somewhere else, and edits nothing rather than something stale
    // if the include is removed.
    readonly property string includeName: NiriConfig.includes.find(p => p.endsWith("binds.kdl")) ?? ""
    readonly property string includePath: root.includeName ? root.dir + "/" + root.includeName : ""

    FileView {
        id: mainFile

        path: root.dir + "/config.kdl"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }

    FileView {
        id: incFile

        path: root.includePath
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }

    readonly property var mainBlock: root._parse(mainFile.text(), "config")
    readonly property var incBlock: root._parse(incFile.text(), "binds")

    // Both files' binds, config.kdl first, because niri takes the first bind it finds for
    // a key and the hand-written file is included before the binds file.
    //
    // A later duplicate is kept and flagged rather than filtered out. The cheat sheet used
    // to drop it, which is the wrong call once these are editable: a bind that is present
    // in the file and does nothing is exactly the thing someone opens this page to explain.
    readonly property var binds: {
        const own = root.mainBlock.binds;
        const seen = ({});
        for (const b of own)
            seen[b.key.toLowerCase()] = true;

        const rest = root.incBlock.binds.map(b => {
            const dup = seen[b.key.toLowerCase()] === true;
            return dup ? Object.assign({}, b, {
                shadowed: true
            }) : b;
        });
        return own.concat(rest);
    }

    // Where a new bind goes. The included file if it has a binds block, because that is the
    // file that holds nearly all of them; config.kdl only if there is no include.
    readonly property string defaultTarget: root.incBlock.hasBlock ? "binds" : "config"
    readonly property bool writable: root.mainBlock.hasBlock || root.incBlock.hasBlock

    // Which file a given target's binds actually live in, for the UI to name.
    function fileName(which: string): string {
        return which === "config" ? "config.kdl" : root.includeName;
    }

    signal saved
    signal failed(string message)

    // ---- reading -----------------------------------------------------------

    // KDL comments, minus the ones inside a string. `spawn "sh" "-c" "a // b"` is a legal
    // bind and stripping naively would truncate it mid-action and then fail to match it.
    function _strip(line: string): string {
        let quoted = false;
        for (let i = 0; i < line.length; i++) {
            const c = line[i];
            if (c === "\\") {
                i++;
                continue;
            }
            if (c === "\"") {
                quoted = !quoted;
                continue;
            }
            if (!quoted && c === "/" && line[i + 1] === "/")
                return line.slice(0, i);
        }
        return line;
    }

    function _braces(line: string): var {
        let quoted = false;
        let open = 0;
        let close = 0;
        for (let i = 0; i < line.length; i++) {
            const c = line[i];
            if (c === "\\") {
                i++;
                continue;
            }
            if (c === "\"") {
                quoted = !quoted;
                continue;
            }
            if (quoted)
                continue;
            if (c === "{")
                open++;
            else if (c === "}")
                close++;
        }
        return {
            open: open,
            close: close
        };
    }

    // One line: `    Mod+Shift+P attr=value attr="value" { action "arg"; }`
    readonly property var _bindRe: /^(\s*)([A-Za-z0-9_+]+)\s*((?:[a-z-]+=(?:"[^"]*"|[A-Za-z0-9_.+-]+)\s*)*)\{\s*(.*?)\s*\}\s*$/

    // Attributes, kept as written. Anything this does not have a control for is carried
    // through verbatim on an edit rather than dropped -- cooldown-ms and the rest are
    // rarer than the three below, not less real.
    readonly property var _attrRe: /([a-z-]+)=("[^"]*"|[A-Za-z0-9_.+-]+)/g

    function _parseAttrs(text: string): var {
        const out = [];
        const re = new RegExp(root._attrRe.source, "g");
        let m;
        while ((m = re.exec(text)) !== null)
            out.push({
                name: m[1],
                value: m[2]
            });
        return out;
    }

    // Brace-counted, line by line, so `recent-windows { binds { ... } }` is not mistaken
    // for the real one: only a `binds {` opening at top level counts.
    function _parse(source: string, which: string): var {
        const lines = String(source ?? "").split("\n");
        const out = [];
        let depth = 0;
        let inBlock = false;
        let blockDepth = 0;
        let openLine = -1;
        let closeLine = -1;

        for (let i = 0; i < lines.length; i++) {
            const s = root._strip(lines[i]);
            const b = root._braces(s);

            if (inBlock) {
                if (depth + b.open - b.close < blockDepth) {
                    if (closeLine < 0)
                        closeLine = i;
                    inBlock = false;
                } else if (b.open === b.close) {
                    const m = s.match(root._bindRe);
                    if (m) {
                        const attrs = root._parseAttrs(m[3]);
                        const title = attrs.find(a => a.name === "hotkey-overlay-title");
                        out.push({
                            key: m[2],
                            action: m[4].trim().replace(/;\s*$/, "").replace(/\s+/g, " "),
                            attrs: attrs,
                            title: title ? title.value.replace(/^"|"$/g, "") : "",
                            indent: m[1],
                            which: which,
                            line: i,
                            shadowed: false
                        });
                    }
                }
            } else if (depth === 0 && closeLine < 0 && /^\s*binds\s*\{/.test(s)) {
                inBlock = true;
                blockDepth = depth + 1;
                openLine = i;
            }

            depth += b.open - b.close;
        }

        return {
            binds: out,
            hasBlock: openLine >= 0 && closeLine >= 0,
            openLine: openLine,
            closeLine: closeLine
        };
    }

    // ---- building a line ---------------------------------------------------

    function quote(value: string): string {
        return "\"" + String(value).replace(/\\/g, "\\\\").replace(/"/g, "\\\"") + "\"";
    }

    // Rebuild a bind's attributes from the three the editor owns plus whatever else was
    // already on the line. Order is stable -- title first, then flags, then the rest --
    // so re-saving a bind you did not change does not reshuffle it.
    function attrsFor(spec: var): var {
        const out = [];
        if (spec.title)
            out.push("hotkey-overlay-title=" + root.quote(spec.title));
        if (spec.allowWhenLocked)
            out.push("allow-when-locked=true");
        if (spec.noRepeat)
            out.push("repeat=false");
        for (const a of (spec.extraAttrs ?? []))
            out.push(a.name + "=" + a.value);
        return out;
    }

    function format(spec: var): string {
        const attrs = root.attrsFor(spec);
        const head = attrs.length ? spec.key + " " + attrs.join(" ") : spec.key;
        return head + " { " + String(spec.action).trim().replace(/;\s*$/, "") + "; }";
    }

    // The attributes the editor does not have a control for, so `format` can put them back.
    function extraAttrs(entry: var): var {
        const owned = ["hotkey-overlay-title", "allow-when-locked", "repeat"];
        return (entry?.attrs ?? []).filter(a => owned.indexOf(a.name) < 0);
    }

    function hasAttr(entry: var, name: string, value: string): bool {
        const hit = (entry?.attrs ?? []).find(a => a.name === name);
        return hit !== undefined && hit.value.replace(/^"|"$/g, "") === value;
    }

    // Another bind already on this key. niri takes the first one it loads, so a duplicate
    // is not an error -- it is a bind that silently will not fire, which is worth saying
    // before it is written rather than after.
    function conflict(key: string, exclude: var): var {
        const k = String(key).toLowerCase();
        return root.binds.find(b => b.key.toLowerCase() === k && !(exclude && b.which === exclude.which && b.line === exclude.line)) ?? null;
    }

    // ---- writing -----------------------------------------------------------

    property var _pending: null

    function _lines(which: string): var {
        const f = which === "config" ? mainFile : incFile;
        return String(f.text() ?? "").split("\n");
    }

    function _commit(which: string, lines: var) {
        const f = which === "config" ? mainFile : incFile;
        f.setText(lines.join("\n"));
        reloadConfig.running = true;
        root.saved();
    }

    // Delete is the one operation with nothing to validate: removing a line cannot make a
    // config invalid, and asking niri first would only add a round trip.
    function remove(entry: var) {
        const lines = root._lines(entry.which);
        if (!root._stillThere(lines, entry))
            return;
        lines.splice(entry.line, 1);
        root._commit(entry.which, lines);
    }

    // The file may have moved under us -- the user edits it by hand, that is the point of
    // leaving it theirs. Line numbers are only valid against the text they were parsed
    // from, so every write re-reads and checks the line still says what we think.
    function _stillThere(lines: var, entry: var): bool {
        const s = entry.line >= 0 && entry.line < lines.length ? root._strip(lines[entry.line]) : "";
        const m = s.match(root._bindRe);
        if (m && m[2] === entry.key)
            return true;
        root.failed(root.fileName(entry.which) + " changed on disk — reopen Settings");
        return false;
    }

    function update(entry: var, spec: var) {
        root._submit({
            kind: "update",
            which: entry.which,
            entry: entry,
            spec: spec,
            line: (entry.indent || "    ") + root.format(spec)
        });
    }

    function add(which: string, spec: var) {
        root._submit({
            kind: "add",
            which: which,
            entry: null,
            spec: spec,
            line: "    " + root.format(spec)
        });
    }

    function _submit(op: var) {
        if (validator.running) {
            root.failed("Still checking the last change");
            return;
        }
        root._pending = op;
        validator.out = "";
        validator.command = ["sh", "-c", root._script(op.line)];
        validator.running = true;
    }

    // niri only validates a whole config, so the candidate gets one of its own: a binds
    // block containing nothing but this line. A heredoc with a quoted delimiter, so the
    // line reaches the file exactly as written with no shell expansion of any kind.
    function _script(line: string): string {
        return ["f=$(mktemp /tmp/zephyr-bind-XXXXXX.kdl)", "{ echo 'binds {'", "cat <<'ZEPHYR_BIND_EOF'", line, "ZEPHYR_BIND_EOF", "echo '}'", "} > \"$f\"", "niri validate -c \"$f\" 2>&1", "rc=$?", "rm -f \"$f\"", "exit $rc"].join("\n");
    }

    // niri's diagnostics are a boxed tree; the last `╰─▶` arm is the actual cause
    // ("invalid key: Bogus"), and everything above it is the same thing said in general
    // terms. Nothing else in this shell has a better sentence to offer than niri's own.
    function _reason(text: string): string {
        const arms = String(text).split("\n").map(l => l.trim()).filter(l => l.startsWith("╰─▶") || l.startsWith("├─▶")).map(l => l.replace(/^[╰├]─▶\s*/, ""));
        if (arms.length)
            return arms[arms.length - 1];
        const first = String(text).split("\n").map(l => l.trim()).find(l => l && !l.startsWith("Error:"));
        return first || "niri rejected this bind";
    }

    Process {
        id: validator

        property string out: ""

        stdout: StdioCollector {
            onStreamFinished: validator.out = String(text)
        }

        onExited: exitCode => {
            const op = root._pending;
            root._pending = null;
            if (!op)
                return;
            if (exitCode !== 0) {
                root.failed(root._reason(validator.out));
                return;
            }

            const lines = root._lines(op.which);
            if (op.kind === "update") {
                if (!root._stillThere(lines, op.entry))
                    return;
                lines[op.entry.line] = op.line;
            } else {
                const block = op.which === "config" ? root.mainBlock : root.incBlock;
                if (!block.hasBlock) {
                    root.failed("No binds block in " + root.fileName(op.which));
                    return;
                }
                lines.splice(block.closeLine, 0, op.line);
            }
            root._commit(op.which, lines);
        }
    }

    // niri reloads on its own when it notices, but an include is one level removed from the
    // file it watches and a bind that takes effect "eventually" is indistinguishable from
    // one that did not save. Same reason NiriWrite calls this.
    Process {
        id: reloadConfig

        command: ["niri", "msg", "action", "load-config-file"]
        stderr: StdioCollector {
            onStreamFinished: {
                const error = String(text).trim();
                if (error)
                    console.warn("Could not reload niri config: " + error);
            }
        }
    }

    // ---- key capture -------------------------------------------------------

    // Qt delivers a key code and a modifier mask; niri wants an xkb keysym name. Only the
    // names niri's own config uses are here -- anything else comes back empty and the
    // editor falls back to letting the user type the name, which is also the answer for
    // any key this machine's keyboard does not have.
    readonly property var _named: ({
            [Qt.Key_Escape]: "Escape",
            [Qt.Key_Tab]: "Tab",
            [Qt.Key_Backspace]: "BackSpace",
            [Qt.Key_Return]: "Return",
            [Qt.Key_Enter]: "KP_Enter",
            [Qt.Key_Insert]: "Insert",
            [Qt.Key_Delete]: "Delete",
            [Qt.Key_Pause]: "Pause",
            [Qt.Key_Print]: "Print",
            [Qt.Key_Home]: "Home",
            [Qt.Key_End]: "End",
            [Qt.Key_Left]: "Left",
            [Qt.Key_Up]: "Up",
            [Qt.Key_Right]: "Right",
            [Qt.Key_Down]: "Down",
            [Qt.Key_PageUp]: "Page_Up",
            [Qt.Key_PageDown]: "Page_Down",
            [Qt.Key_Menu]: "Menu",
            [Qt.Key_Space]: "Space",
            [Qt.Key_VolumeUp]: "XF86AudioRaiseVolume",
            [Qt.Key_VolumeDown]: "XF86AudioLowerVolume",
            [Qt.Key_VolumeMute]: "XF86AudioMute",
            [Qt.Key_MicMute]: "XF86AudioMicMute",
            [Qt.Key_MediaPlay]: "XF86AudioPlay",
            [Qt.Key_MediaPause]: "XF86AudioPause",
            [Qt.Key_MediaTogglePlayPause]: "XF86AudioPlay",
            [Qt.Key_MediaStop]: "XF86AudioStop",
            [Qt.Key_MediaNext]: "XF86AudioNext",
            [Qt.Key_MediaPrevious]: "XF86AudioPrev",
            [Qt.Key_MonBrightnessUp]: "XF86MonBrightnessUp",
            [Qt.Key_MonBrightnessDown]: "XF86MonBrightnessDown",
            [Qt.Key_KeyboardBrightnessUp]: "XF86KbdBrightnessUp",
            [Qt.Key_KeyboardBrightnessDown]: "XF86KbdBrightnessDown",
            [Qt.Key_PowerOff]: "XF86PowerOff",
            [Qt.Key_Search]: "XF86Search",
            [Qt.Key_LaunchMail]: "XF86Mail",
            [Qt.Key_HomePage]: "XF86HomePage",
            [Qt.Key_Calculator]: "XF86Calculator"
        })

    // Punctuation, by the character Qt reports. Shift is a modifier in niri, not a
    // different key, so the shifted half maps back to the same keysym -- otherwise
    // Mod+Shift+comma would be written as `less` and niri would want the physical `<`.
    readonly property var _punct: ({
            ",": "comma",
            ".": "period",
            "/": "slash",
            ";": "semicolon",
            "'": "apostrophe",
            "[": "bracketleft",
            "]": "bracketright",
            "\\": "backslash",
            "`": "grave",
            "-": "minus",
            "=": "equal",
            "<": "comma",
            ">": "period",
            "?": "slash",
            ":": "semicolon",
            "\"": "apostrophe",
            "{": "bracketleft",
            "}": "bracketright",
            "|": "backslash",
            "~": "grave",
            "_": "minus",
            "+": "equal",
            "!": "1",
            "@": "2",
            "#": "3",
            "$": "4",
            "%": "5",
            "^": "6",
            "&": "7",
            "*": "8",
            "(": "9",
            ")": "0"
        })

    readonly property var _modifierKeys: [Qt.Key_Shift, Qt.Key_Control, Qt.Key_Meta, Qt.Key_Alt, Qt.Key_AltGr, Qt.Key_CapsLock, Qt.Key_NumLock, Qt.Key_ScrollLock, Qt.Key_Super_L, Qt.Key_Super_R, Qt.Key_Hyper_L, Qt.Key_Hyper_R, Qt.Key_Mode_switch, Qt.Key_unknown]

    function isModifierKey(code: int): bool {
        return root._modifierKeys.indexOf(code) >= 0;
    }

    // The name of one key, with no modifiers applied.
    function keyName(code: int): string {
        if (root._named[code] !== undefined)
            return root._named[code];
        if (code >= Qt.Key_F1 && code <= Qt.Key_F35)
            return "F" + (code - Qt.Key_F1 + 1);
        if (code >= Qt.Key_A && code <= Qt.Key_Z)
            return String.fromCharCode(code);
        if (code >= Qt.Key_0 && code <= Qt.Key_9)
            return String.fromCharCode(code);
        if (code > 0x20 && code < 0x7f) {
            const c = String.fromCharCode(code);
            if (root._punct[c] !== undefined)
                return root._punct[c];
        }
        return "";
    }

    // Modifier order is fixed rather than however the keyboard was pressed, so the same
    // combination always reads the same way in the list and a conflict is detectable by
    // string comparison.
    function comboName(code: int, modifiers: int): string {
        const name = root.keyName(code);
        if (!name)
            return "";
        const parts = [];
        if (modifiers & Qt.MetaModifier)
            parts.push("Mod");
        if (modifiers & Qt.ControlModifier)
            parts.push("Ctrl");
        if (modifiers & Qt.AltModifier)
            parts.push("Alt");
        if (modifiers & Qt.ShiftModifier)
            parts.push("Shift");
        parts.push(name);
        return parts.join("+");
    }
}
