pragma Singleton

import QtQuick
import Quickshell

// Which image each output shows, and -- the part that matters structurally --
// the single blurred copy per output that every frosted surface samples.
//
// Zephyr draws the wallpaper itself (SPEC §4.10) and that is not just a feature:
// it is the only reason Vitreous and Atmospheric can have frost at all. niri does
// not blur behind a layer surface (a `layer-rule` rejects a `blur` node
// outright), so there is no compositor frosting to sit on. Because the shell owns
// the image, it can render its own blurred copy and let each surface sample the
// part of it that sits behind where that surface is on screen.
//
// DESIGN.md §8 rule 2: ONE blur per output, produced once at wallpaper-set time,
// sampled by every surface. Not one blur per panel. That is the difference
// between frost being free at rest and frost being the reason the fans spin.
Singleton {
    id: root

    // Output name -> the Item holding the blurred copy. Registered by
    // Modules/Wallpaper/WallpaperLayer.qml, one per screen.
    property var blurSources: ({})

    // Bumped whenever a source is registered or replaced, so the Frost
    // instances -- which cannot bind to a mutated map -- have something to
    // re-evaluate against.
    property int generation: 0

    function register(outputName: string, item) {
        const next = Object.assign({}, root.blurSources);
        next[outputName] = item;
        root.blurSources = next;
        root.generation++;
    }

    function unregister(outputName: string) {
        const next = Object.assign({}, root.blurSources);
        delete next[outputName];
        root.blurSources = next;
        root.generation++;
    }

    function blurredFor(screen) {
        if (!screen)
            return null;
        return root.blurSources[screen.name] ?? null;
    }

    // ---- which image ----------------------------------------------------
    // Per-output first, then the single wallpaper, then nothing. "Nothing" is a
    // real state: a fresh install has no wallpaper set, and the shell has to be
    // usable and legible before one is -- which is what Frost's `ready` guard and
    // the fill alphas in Style are for.
    function pathFor(screen): string {
        if (!screen)
            return Settings.wallpaper;
        return Settings.wallpapersPerOutput[screen.name] ?? Settings.wallpaper;
    }

    readonly property bool ready: Settings.wallpaper !== "" || Object.keys(Settings.wallpapersPerOutput).length > 0

    function set(path: string) {
        Settings.set("wallpaper", path);
        // The palette follows the wallpaper unless the user pinned or overrode
        // it -- SPEC §4.13's three theme sources, decided in one place rather
        // than re-decided here.
        Theming.onWallpaperChanged(path);
    }

    function setForOutput(outputName: string, path: string) {
        Settings.setIn("wallpapersPerOutput", outputName, path);
        Theming.onWallpaperChanged(path);
    }

    // Fill mode is deliberately not per-output-configurable yet: every panel on
    // this machine is 16:9-ish and PreserveAspectCrop is right for all of them.
    // The token is here so a future Settings control has one place to land.
    readonly property int fillMode: Image.PreserveAspectCrop
}
