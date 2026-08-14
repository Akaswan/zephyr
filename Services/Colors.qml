pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The live Material palette. Same JSON shape DankMaterialShell's matugen run
// used to produce (`colors.dark` / `colors.light` + `dank16`), because that
// shape is good and every one of the existing matugen templates already
// consumes it -- but written by Zephyr's own engine now (Services/Theming.qml
// driving ~/.local/bin/palette-gen), into Zephyr's own cache. SPEC §4.13:
// replace the source, not the shape.
//
// Watched rather than read once, so a theme, wallpaper or light/dark change
// restyles the shell in place with no restart.
Singleton {
    id: root

    readonly property string file: Quickshell.cachePath("palette.json")

    // Seeded from the settings file rather than hardcoded, because one of the two shells
    // that read this cannot answer the question for itself: the greeter runs as a system
    // user with no session bus, so `gsettings` there reports the key as unset no matter
    // what the desktop is set to. bin/zephyr-greeter snapshots the real answer into the
    // greeter's copy of settings.json, and this is where it lands. The watchers below
    // still win the moment they have something to say.
    property bool dark: Settings.colorSchemeDark

    readonly property var _json: {
        const raw = source.text();
        if (!raw)
            return null;
        try {
            return JSON.parse(raw);
        } catch (e) {
            return null;
        }
    }

    readonly property bool generated: root._json !== null

    readonly property string _mode: root.dark ? "dark" : "light"
    readonly property var c: root._json?.colors?.[root._mode] ?? ({})

    // The 16 terminal colours, for anything that wants a real red/green/yellow
    // rather than a Material role.
    function ansi(n: int, fallback: color): color {
        return root._json?.dank16?.["color" + n]?.[root._mode] ?? fallback;
    }

    // ---- Material roles, with fallbacks for the first run ---------------
    // The fallbacks are a real palette rather than magenta placeholders: the
    // shell has to be usable before palette-gen has produced anything, which is
    // exactly the state a fresh checkout starts in.
    //
    // NOTE: never name one of these `onSurface` / `onPrimary`. QML parses a
    // property named `on` + Uppercase as a signal handler, so the declaration
    // silently does nothing and every read comes back black.
    readonly property color background: root.c.background ?? "#161821"
    readonly property color surface: root.c.surface ?? "#1e2030"
    readonly property color surfaceContainer: root.c.surface_container ?? "#242739"
    readonly property color surfaceContainerHigh: root.c.surface_container_high ?? "#2a2e42"
    readonly property color surfaceContainerHighest: root.c.surface_container_highest ?? "#343a52"
    readonly property color surfaceBright: root.c.surface_bright ?? "#343a52"
    readonly property color surfaceDim: root.c.surface_dim ?? root.background

    // palette-gen emits no `surface_variant` of its own (it has
    // `on_surface_variant` and `outline_variant`, which are different things).
    // Derived rather than added to the generator, because every consumer of the
    // JSON shape -- the matugen templates included -- already works without it,
    // and DESIGN.md leans on it heavily for the Card and Well tones.
    readonly property color surfaceVariant: root.c.surface_variant ?? (root.dark ? root.surfaceContainerHigh : root.surfaceDim)

    readonly property color surfaceText: root.c.on_surface ?? "#c8d0e0"
    readonly property color outline: root.c.outline ?? "#5c6678"
    readonly property color outlineVariant: root.c.outline_variant ?? root.background

    readonly property color primary: root.c.primary ?? "#89b4fa"
    readonly property color primaryText: root.c.on_primary ?? "#161821"
    readonly property color primaryContainer: root.c.primary_container ?? "#3a5a8a"
    readonly property color secondary: root.c.secondary ?? "#7e93a3"
    readonly property color tertiary: root.c.tertiary ?? "#a38fb0"
    readonly property color error: root.c.error ?? "#ed8796"
    readonly property color errorText: root.c.on_error ?? "#161821"

    // Vitreous's rim source. An outline-coloured hairline vanishes against a
    // light surface, so light mode rims in white instead -- DESIGN.md §5.
    readonly property color rim: root.dark ? root.outline : "#ffffff"
    readonly property real rimBoost: root.dark ? 1.0 : 1.6

    FileView {
        id: source
        path: root.file
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }

    // Light vs dark follows the desktop portal's colour scheme, which is backed
    // by this gsettings key -- unrelated to DMS, and the same key GTK apps
    // themselves read. `gsettings monitor` blocks and prints a line on every
    // change, so one long-lived process keeps us synced with no polling.
    // Both readers go through this rather than testing for "prefer-dark" alone. The key
    // has three values, and the third one is the trap: `default` means the user has never
    // expressed a preference, which is not the same as having asked for light. Treating
    // it as light is what brought the greeter up in light mode over a dark desktop --
    // `gsettings` answers `default` for a user with no session bus of its own, which the
    // `greeter` account is, so the honest reading of `default` is "no answer, keep what
    // you were given".
    function _applyScheme(text: string) {
        if (text.includes("prefer-dark"))
            root.dark = true;
        else if (text.includes("prefer-light"))
            root.dark = false;
    }

    Process {
        running: true
        command: ["gsettings", "monitor", "org.gnome.desktop.interface", "color-scheme"]
        stdout: SplitParser {
            onRead: line => root._applyScheme(line)
        }
    }

    Process {
        running: true
        command: ["gsettings", "get", "org.gnome.desktop.interface", "color-scheme"]
        stdout: StdioCollector {
            onStreamFinished: root._applyScheme(String(text))
        }
    }
}
