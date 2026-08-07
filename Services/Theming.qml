pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The theme engine's control surface: decide *which* palette should be live, then
// hand the work to bin/zephyr-theme. SPEC §4.13.
//
// Three sources, a picker rather than one fixed pipeline:
//
//   wallpaper  (default)  derived from the current image by palette-gen
//   manual                one hand-picked accent, unchanged by the wallpaper
//   pinned                the last generated result, frozen
//
// The distinction between `wallpaper` and `pinned` is the whole reason this is a
// picker: cycling the wallpaper and cycling the theme are separable, and a
// wallpaper on a timer should not be allowed to recolour the desktop every five
// minutes unless that is what was asked for.
//
// Nothing here computes a colour. The role table lives in palette-gen (one
// implementation, shared with the CLI) and the rendering lives in the templates.
Singleton {
    id: root

    readonly property string helper: Quickshell.shellDir + "/bin/zephyr-theme"
    readonly property string paletteFile: Quickshell.cachePath("palette.json")

    readonly property var algorithms: ["vivid", "merged", "warm", "warm_strong", "cool", "cool_strong"]

    property bool busy: false
    property string lastError: ""

    // Every target the helper knows about. Read once at startup rather than
    // duplicated here -- a target list in two places is a target list that
    // disagrees with itself.
    property var availableTargets: []

    Process {
        running: true
        command: [root.helper, "targets"]
        stdout: StdioCollector {
            onStreamFinished: root.availableTargets = String(text).trim().split("\n").filter(t => t.length)
        }
    }

    readonly property var enabledTargets: {
        const on = [];
        const t = Settings.themeTargets;
        for (const key of Object.keys(t))
            if (t[key])
                on.push(key);
        return on;
    }

    // ---- triggers --------------------------------------------------------
    function onWallpaperChanged(path: string) {
        if (Settings.themeSource !== "wallpaper")
            return;
        root.regenerate();
    }

    // Light/dark is a re-render, not a regeneration: palette-gen already emits
    // both modes in one file, so flipping the desktop's colour scheme only has
    // to re-run the templates with the other half of the palette.
    readonly property bool dark: Colors.dark
    onDarkChanged: root.rerender()

    function regenerate() {
        if (root.busy)
            return;
        root.busy = true;

        const args = [root.helper, "apply", "--out", root.paletteFile, "--mode", Colors.dark ? "dark" : "light", "--targets", root.enabledTargets.join(",")];

        if (Settings.themeSource === "manual") {
            args.push("--accent", Settings.themeManualAccent);
        } else {
            const image = Settings.wallpaper;
            if (!image) {
                // No wallpaper and no manual accent: there is nothing to derive
                // a palette from, and Colors' built-in fallback is the correct
                // answer rather than an error worth reporting.
                root.busy = false;
                return;
            }
            args.push("--image", image, "--algo", Settings.themeAlgo);
        }

        gen.command = args;
        gen.running = true;
    }

    // Re-render the targets from the palette already on disk, without touching
    // the palette itself. This is what a pinned theme does on a wallpaper change,
    // and what any source does on a light/dark flip.
    function rerender() {
        if (root.busy)
            return;
        root.busy = true;
        gen.command = [root.helper, "render", "--palette", root.paletteFile, "--mode", Colors.dark ? "dark" : "light", "--targets", root.enabledTargets.join(",")];
        gen.running = true;
    }

    Process {
        id: gen
        stderr: StdioCollector {
            onStreamFinished: {
                const err = String(text).trim();
                root.lastError = err;
                if (err)
                    Toasts.warn("palette", "Theme engine", err.split("\n")[0]);
            }
        }
        onExited: exitCode => {
            root.busy = false;
            // The palette file is watched by Colors, so the shell restyles on its
            // own; niri's own colours go through NiriWrite for the same reason
            // Settings does -- one generated KDL file, not two.
            if (exitCode === 0)
                NiriWrite.write();
        }
    }

    // ---- algorithm previews ----------------------------------------------
    // What each of the six algorithms would make of the current wallpaper, so the
    // Theme page can show colours rather than six words. One helper call produces
    // all six (see `preview` in bin/zephyr-theme); it is ~1.5s of k-means, so the
    // result is held for the life of the image+mode rather than recomputed each
    // time the page opens.
    //
    // Nothing asks for this until something displays it -- `requestPreview()` is
    // called by Modules/Settings/ThemePage.qml, not from here -- so the shell never
    // pays for it at startup or on a wallpaper change nobody is watching.
    property var algoPreviews: ({})

    // image + mode the map above describes. Compared rather than assumed: a preview
    // of the previous wallpaper arriving late must not be shown against the new one.
    property string previewKey: ""
    property bool previewBusy: false

    readonly property string wantedPreviewKey: Settings.wallpaper + "|" + (Colors.dark ? "dark" : "light")

    // Set when a request had to be dropped because one was already running, so the
    // run that is in flight can start the one that supersedes it on the way out.
    property bool previewWanted: false

    function requestPreview() {
        if (Settings.wallpaper === "" || root.previewKey === root.wantedPreviewKey)
            return;
        if (root.previewBusy) {
            root.previewWanted = true;
            return;
        }
        root.previewWanted = false;
        root.previewBusy = true;
        preview.command = [root.helper, "preview", "--image", Settings.wallpaper, "--mode", Colors.dark ? "dark" : "light"];
        preview.running = true;
    }

    Process {
        id: preview

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(String(text));
                    const map = {};
                    for (const entry of data.algos)
                        map[entry.algo] = entry;
                    root.algoPreviews = map;
                    root.previewKey = data.image + "|" + data.mode;
                } catch (e) {
                    // A preview is a nicety: a helper that could not read the image
                    // leaves the algorithm names as they were rather than raising
                    // anything at the user, who did not ask for this.
                    root.algoPreviews = ({});
                    root.previewKey = "";
                }
            }
        }

        onExited: {
            root.previewBusy = false;
            if (root.previewWanted)
                root.requestPreview();
        }
    }

    // ---- the picker ------------------------------------------------------
    function setSource(source: string) {
        Settings.set("themeSource", source);
        if (source === "wallpaper" || source === "manual")
            root.regenerate();
        // "pinned" deliberately does nothing: pinning means "keep exactly what is
        // on screen now", so regenerating would be the one thing it must not do.
    }

    function setAlgorithm(algo: string) {
        Settings.set("themeAlgo", algo);
        if (Settings.themeSource === "wallpaper")
            root.regenerate();
    }

    function setManualAccent(hex: string) {
        Settings.set("themeManualAccent", hex);
        if (Settings.themeSource === "manual")
            root.regenerate();
    }

    function setTarget(name: string, on: bool) {
        Settings.setIn("themeTargets", name, on);
        // Only re-render, not regenerate: turning kitty on should not recompute
        // the palette, which would be a slow no-op with a chance of a different
        // answer if the wallpaper changed underneath.
        root.rerender();
    }

    // Generated once at startup if there is no palette at all yet -- which is the
    // state a fresh checkout is in, and the one where the fallback palette in
    // Colors is doing all the work.
    Timer {
        interval: 3000
        running: true
        onTriggered: if (!Colors.generated && Settings.themeSource !== "pinned")
            root.regenerate()
    }
}
