pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.Config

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
    // A wallpaper carries its own colour choice. If this image has been themed before,
    // the algorithm and accent it was themed with come back with it -- otherwise the
    // accent falls back to "whatever the algorithm picks", which is what a wallpaper
    // nobody has had an opinion about should get.
    //
    // Restoring before regenerating, not after, so this is one palette run and not two.
    function onWallpaperChanged(path: string) {
        if (Settings.themeSource !== "wallpaper")
            return;
        root.recallChoice(path);
        root.regenerate();
    }

    function recallChoice(path: string) {
        const saved = Settings.themeWallpaperChoices[path];
        if (saved) {
            if (saved.algo && saved.algo !== Settings.themeAlgo)
                Settings.set("themeAlgo", saved.algo);
            const hue = saved.primaryHue ?? -1;
            if (hue !== Settings.themePrimaryHue)
                Settings.set("themePrimaryHue", hue);
            return;
        }
        // The algorithm is a standing preference and survives; the accent is a choice
        // about one image's colours and does not. Carrying a hue over to an image that
        // has no colour anywhere near it is how you get an accent from the last
        // wallpaper on this one.
        if (Settings.themePrimaryHue !== -1)
            Settings.set("themePrimaryHue", -1);
    }

    // Remember what the current wallpaper was last themed with. Only for the wallpaper
    // source: a manual accent or a pinned palette is not a fact about an image.
    function rememberChoice() {
        if (Settings.themeSource !== "wallpaper" || Settings.wallpaper === "")
            return;
        Settings.setIn("themeWallpaperChoices", Settings.wallpaper, {
            algo: Settings.themeAlgo,
            primaryHue: Settings.themePrimaryHue
        });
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

        const args = [root.helper, "apply", "--out", root.paletteFile, "--mode", Colors.dark ? "dark" : "light", "--targets", root.enabledTargets.join(","), "--radius", String(Settings.cornerRadius)].concat(root.groundArgs);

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
            // `--image` is already in groundArgs; repeated here because this branch is
            // what makes it *required* rather than merely useful, and argparse keeps the
            // last of a repeated option -- both are the same path.
            args.push("--image", image, "--algo", Settings.themeAlgo);
            // Absent means "the algorithm decides", which is the helper's own default
            // and the path that has to stay untouched.
            if (Settings.themePrimaryHue >= 0)
                args.push("--primary-hue", String(Settings.themePrimaryHue));
        }

        gen.command = args;
        gen.running = true;
    }

    // Re-render the targets from the palette already on disk, without touching
    // the palette itself. This is what a pinned theme does on a wallpaper change,
    // and what any source does on a light/dark flip.
    function rerender() {
        if (root.busy) {
            // A render that was asked for while one was running is not a render that
            // can be dropped: the thing that asked is usually a slider, and the last
            // position is the one that has to reach disk. Retried on the way out.
            root.renderWanted = true;
            return;
        }
        root.renderWanted = false;
        root.busy = true;
        gen.command = [root.helper, "render", "--palette", root.paletteFile, "--mode", Colors.dark ? "dark" : "light", "--targets", root.enabledTargets.join(","), "--radius", String(Settings.cornerRadius)].concat(root.groundArgs);
        gen.running = true;
    }

    property bool renderWanted: false

    // Called once from shell.qml. Does nothing except exist: a Quickshell singleton is
    // built on first use, and everything below that watches for a change rather than
    // being asked for a value needs the object to have been built before the change
    // happens. That is `onDarkChanged` and `onGroundArgsChanged`.
    function arm() {}

    // ---- the shell's dark tint, applied to everything else ---------------
    // Config/Style.qml owns both numbers and the reasoning behind them; this only
    // carries them across. They go to `render`/`apply` and never to `palette`, so the
    // file on disk -- which Services/Colors.qml watches and the shell then tints itself
    // -- stays the untinted palette it has always been.
    // `--image` is here for `render` as well as `apply`, and not only because a template
    // asks for the path: the frost the applications are being matched against is made of
    // that image, so the helper has to be able to read it on a plain re-render too.
    readonly property var groundArgs: ["--dark-tint", String(Style.groundTint), "--dark-lift", String(Style.groundLift), "--ground-fills", Style.groundFills.join(","), "--ground-frost", String(Style.groundFrost)].concat(Settings.wallpaper ? ["--image", Settings.wallpaper] : [])

    // Moving the tint slider is a desktop-wide event, not a shell-only one. Debounced
    // because it is a slider: a drag emits a change per frame and each one is a Python
    // process that rewrites a dozen config files.
    onGroundArgsChanged: groundDebounce.restart()

    Timer {
        id: groundDebounce
        interval: 400
        onTriggered: root.rerender()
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
            if (root.renderWanted)
                root.rerender();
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

    // ---- accent candidates -----------------------------------------------
    // Which colours in this wallpaper could be the accent, and what each would make of
    // the palette. Same shape and same lifecycle as the algorithm previews above --
    // held for the life of image+algo+mode, asked for only by the page that shows it --
    // but keyed on the algorithm too, because the algorithm decides how the image is
    // clustered and therefore which candidates exist at all.
    property var candidates: []
    property string candidateKey: ""
    property bool candidateBusy: false
    property bool candidateWanted: false

    readonly property string wantedCandidateKey: Settings.wallpaper + "|" + Settings.themeAlgo + "|" + (Colors.dark ? "dark" : "light")

    function requestCandidates() {
        if (Settings.wallpaper === "" || root.candidateKey === root.wantedCandidateKey)
            return;
        if (root.candidateBusy) {
            root.candidateWanted = true;
            return;
        }
        root.candidateWanted = false;
        root.candidateBusy = true;
        candidateProc.wanted = root.wantedCandidateKey;
        candidateProc.command = [root.helper, "candidates", "--image", Settings.wallpaper, "--algo", Settings.themeAlgo, "--mode", Colors.dark ? "dark" : "light"];
        candidateProc.running = true;
    }

    Process {
        id: candidateProc

        // The key this run was started for. Compared on the way out, because a run for
        // the previous wallpaper can land after the wallpaper has already changed.
        property string wanted: ""

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(String(text));
                    root.candidates = data.candidates ?? [];
                    root.candidateKey = candidateProc.wanted;
                } catch (e) {
                    root.candidates = [];
                    root.candidateKey = "";
                }
            }
        }

        onExited: {
            root.candidateBusy = false;
            if (root.candidateWanted)
                root.requestCandidates();
        }
    }

    // Which candidate is live. -1 means the algorithm's own pick, which is also what
    // the first candidate is -- so the picker can show that one as selected without
    // the setting having to name a hue.
    readonly property real activeHue: {
        if (Settings.themePrimaryHue >= 0)
            return Settings.themePrimaryHue;
        const first = root.candidates.length ? root.candidates[0] : null;
        return first ? first.hue : -1;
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
        // The candidates belong to the algorithm that clustered them, so a hue chosen
        // under the old one does not carry over. Cleared rather than re-matched: the
        // new algorithm's own pick is a better default than the nearest cluster to a
        // choice that was made about a different set of clusters.
        if (Settings.themePrimaryHue !== -1)
            Settings.set("themePrimaryHue", -1);
        if (Settings.themeSource === "wallpaper") {
            root.rememberChoice();
            root.regenerate();
        }
    }

    // -1 to hand the choice back to the algorithm.
    function setPrimaryHue(hue: real) {
        Settings.set("themePrimaryHue", hue);
        if (Settings.themeSource === "wallpaper") {
            root.rememberChoice();
            root.regenerate();
        }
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
