pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Every user-settable value in the shell, in one persisted store.
//
// Hand-rolled over a FileView rather than a JsonAdapter, for two reasons: the
// per-mode blocks (SPEC §2, §4.9) are nested objects that a flat adapter would
// force into `acLockTimeout`/`batteryLockTimeout`-style name mangling, and every
// value needs a defined default whether or not the file on disk has it yet --
// `?? default` at the read site gives that for free and survives a settings
// file written by an older build.
//
// Deliberately reads no other service. Mode reads Settings (to find the
// per-mode defaults it should apply), so this cannot read Mode back; consumers
// pick `laptop` or `desktop` themselves.
Singleton {
    id: root

    readonly property string file: Quickshell.statePath("settings.json")

    property var data: ({})
    property bool loaded: false

    // ---- reads ----------------------------------------------------------
    // Style (DESIGN.md §3)
    readonly property int styleVariant: root.data.styleVariant ?? 2          // Atmospheric
    readonly property bool degradeOnBattery: root.data.degradeOnBattery ?? false
    readonly property real blurBorderOpacity: root.data.blurBorderOpacity ?? 0.35

    // Per-style token overrides, driven by Settings -> Style. One flat object keyed
    // "<style>.<tweak>" rather than a block per style: setIn reaches exactly one
    // level down, and a nested shape would need a setter of its own for no gain.
    //
    // Nothing in here has a default *here*. The fallback is passed in at the read
    // site in Config/Style.qml, which is where the design's own value already lives
    // -- duplicating it as a Settings default is how the two drift apart.
    readonly property var styleTweaks: root.data.styleTweaks ?? ({})

    // Bar
    readonly property string barPosition: root.data.barPosition ?? "top"
    readonly property var barModules: root.data.barModules ?? root.defaultBarModules

    // Weather, which rides in the clock pill and fills the calendar panel's right
    // column. The location is free text passed straight to wttr.in -- a city, a postcode,
    // an airport code -- and empty means "geolocate by IP", which is the case that needs
    // no setup at all.
    readonly property bool weatherEnabled: root.data.weatherEnabled ?? true
    readonly property string weatherLocation: root.data.weatherLocation ?? ""
    readonly property string weatherUnits: root.data.weatherUnits ?? "imperial"

    // Theming (SPEC §4.13)
    readonly property string themeSource: root.data.themeSource ?? "wallpaper"  // wallpaper | manual | pinned

    // Light or dark, but only as a *fallback* for a shell that cannot ask gsettings
    // itself -- Services/Colors.qml seeds from this and then lets the live watcher
    // override it. Nothing in the desktop shell ever writes it; bin/zephyr-greeter puts
    // the desktop's real answer into the greeter's copy of this file, because the
    // `greeter` account has no session bus and gsettings there reports the key as unset
    // whatever the desktop is set to. That is what brought the login screen up in light
    // mode over a dark desktop.
    readonly property bool colorSchemeDark: root.data.colorSchemeDark ?? true
    readonly property string themeAlgo: root.data.themeAlgo ?? "vivid"
    readonly property string themeManualAccent: root.data.themeManualAccent ?? "#89b4fa"
    readonly property var themeTargets: root.data.themeTargets ?? root.defaultThemeTargets

    // Which of the wallpaper's colours is the accent. A hue in degrees, or -1 for "let
    // the algorithm pick" -- which is the default and stays the default.
    //
    // A hue and not a hex: palette-gen renders every hue-tinted role at a role-fixed
    // saturation and lightness, so the hue is the entire choice (see the note above
    // `cluster_candidates` in bin/zephyr-theme).
    readonly property real themePrimaryHue: root.data.themePrimaryHue ?? -1

    // wallpaper path -> { algo, primaryHue }. A colour choice belongs to the image it
    // was made against, not to the desktop: the point of picking the blue out of one
    // wallpaper is lost the moment the next one loads and keeps the setting. Written
    // whenever a choice is made, read back whenever that image comes round again.
    readonly property var themeWallpaperChoices: root.data.themeWallpaperChoices ?? ({})

    // Wallpaper (SPEC §4.10)
    readonly property string wallpaper: root.data.wallpaper ?? ""
    readonly property var wallpapersPerOutput: root.data.wallpapersPerOutput ?? ({})
    readonly property string wallpaperDir: root.data.wallpaperDir ?? (Quickshell.env("HOME") + "/Pictures/Wallpapers")

    // Notifications (SPEC §4.3)
    readonly property bool dnd: root.data.dnd ?? false
    readonly property bool dndSuggestOnDock: root.data.dndSuggestOnDock ?? true
    readonly property bool dndAllowCritical: root.data.dndAllowCritical ?? true
    readonly property int notifRetention: root.data.notifRetention ?? 100
    readonly property var notifAppRules: root.data.notifAppRules ?? ({})       // appName -> "allow"|"mute"|"critical"
    readonly property int toastTimeoutLow: root.data.toastTimeoutLow ?? 4000
    readonly property int toastTimeoutNormal: root.data.toastTimeoutNormal ?? 6000
    readonly property int toastTimeoutCritical: root.data.toastTimeoutCritical ?? 0   // 0 = until dismissed

    // OSD (SPEC §4.6)
    readonly property bool osdVolume: root.data.osdVolume ?? true
    readonly property bool osdBrightness: root.data.osdBrightness ?? true
    readonly property bool osdMic: root.data.osdMic ?? true
    readonly property bool osdCapsLock: root.data.osdCapsLock ?? true
    readonly property bool osdProfile: root.data.osdProfile ?? true

    // Per-mode blocks (SPEC §2, §4.9, §4.5). Independent values for Laptop and
    // Desktop, exactly as DMS's ac*/battery* split did -- but declared once
    // with a shape instead of twice with a prefix.
    readonly property var laptop: Object.assign({}, root.defaultLaptop, root.data.laptop ?? ({}))
    readonly property var desktop: Object.assign({}, root.defaultDesktop, root.data.desktop ?? ({}))

    readonly property var defaultLaptop: ({
            screenOff: 300,          // seconds; 0 disables
            lock: 600,
            suspend: 900,
            lidClose: "suspend",     // suspend | lock | ignore
            lockBeforeSuspend: true,
            keyboardBrightness: 0,
            slashEnabled: false
        })

    readonly property var defaultDesktop: ({
            screenOff: 1800,
            lock: 0,
            suspend: 0,
            lidClose: "ignore",      // clamshell: a docked closed lid is normal operation
            lockBeforeSuspend: true,
            keyboardBrightness: 3,
            slashEnabled: true
        })

    // Whether the per-mode hardware defaults have been learned yet. SPEC §2:
    // lighting is "user-set, mode-remembered, not auto-decided" -- so nothing
    // is applied until the user has actually set it once in that mode.
    readonly property var learned: root.data.learned ?? ({
            laptop: false,
            desktop: false
        })

    // ---- per power source ----
    // A second, finer axis than Laptop/Desktop, and a different question: that one
    // asks "am I set up at a desk", this one asks "how much power can this machine
    // actually draw". They are not the same -- a 100W USB-C charger and a 240W barrel
    // are both "on AC" and only one of them can feed Performance without the pack
    // draining underneath it. `Services/PowerSource.qml` owns the behaviour; the
    // profile lives here rather than in the Laptop/Desktop blocks above because two
    // axes writing one attribute is two writers fighting.
    //
    // Seeded with what asusd's own change_platform_profile_on_ac/battery rule used to
    // do, so taking that over changes nothing until the memory learns something else.
    // `refreshHz` is deliberately absent from the seed: an unasked-for drop to 60Hz on
    // first unplug is a surprise, and the memory fills it in the moment the rate is
    // set by hand in that state.
    // Merged per source, not per map: a stored block naming only `refreshHz` must not
    // drop the seeded profile beside it, which a single top-level Object.assign would.
    readonly property var powerSources: {
        const stored = root.data.powerSources ?? ({});
        const out = {};
        for (const name of ["barrel", "usbc", "battery"])
            out[name] = Object.assign({}, root.defaultPowerSources[name], stored[name] ?? ({}));
        return out;
    }

    readonly property var defaultPowerSources: ({
            barrel: {
                powerProfile: "Performance"
            },
            usbc: {
                powerProfile: "Balanced"
            },
            battery: {
                powerProfile: "Quiet"
            }
        })

    readonly property bool powerSourceMemory: root.data.powerSourceMemory ?? true

    // The dGPU clock floor -- read by `bin/zephyr-gpu-clock`, which is a root
    // systemd unit and parses this file directly rather than being told. That is
    // why the block is flat and typed loosely: the QML side and a Python parser
    // both have to agree about it. `Services/GpuClock.qml` is the shell's half.
    //
    // The two frequencies are settings and not sliders. The memory clock is
    // discrete on this card (405/810/6001/7001/8001) so a groove would offer four
    // values out of five that -lmc refuses, and the pair was chosen together --
    // high enough to render an animation from cold, low enough not to fight the
    // TGP limit. The panel toggle is the control that earns a place; these are the
    // numbers behind it. zephyr-gpu-clock snaps the memory value to the nearest
    // supported one, so editing them here cannot produce a floor that never applies.
    readonly property var gpuClockFloor: Object.assign({}, root.defaultGpuClockFloor, root.data.gpuClockFloor ?? ({}))

    readonly property var defaultGpuClockFloor: ({
            enabled: true,
            smMhz: 900,
            memMhz: 7001
        })

    // Input (SPEC §4.17 -> niri `input`)
    readonly property real mouseSpeed: root.data.mouseSpeed ?? 0
    readonly property string mouseAccel: root.data.mouseAccel ?? "adaptive"
    readonly property real touchpadSpeed: root.data.touchpadSpeed ?? 0
    readonly property string touchpadAccel: root.data.touchpadAccel ?? "adaptive"
    readonly property bool naturalScroll: root.data.naturalScroll ?? true
    readonly property bool tapToClick: root.data.tapToClick ?? true
    readonly property string scrollMethod: root.data.scrollMethod ?? "two-finger"
    readonly property string clickMethod: root.data.clickMethod ?? "clickfinger"
    // niri `dwt` -- libinput ignores the pad for a moment after each keystroke.
    // Defaults on: a palm brushing the pad mid-sentence moves the caret, and that
    // is never what was meant. Off is for people who type and point at once.
    readonly property bool touchpadDisableWhileTyping: root.data.touchpadDisableWhileTyping ?? true
    // Scroll distance multipliers, separate from pointer accel: libinput's
    // accel-speed does not touch scroll deltas at all, so a trackpad can be
    // comfortable to point with and still throw a page four screens at a flick.
    // 1.0 is the hardware's own rate.
    readonly property real touchpadScrollFactor: root.data.touchpadScrollFactor ?? 1
    readonly property real mouseScrollFactor: root.data.mouseScrollFactor ?? 1

    // Layout (SPEC §4.17 -> niri `layout`).
    //
    // Real defaults rather than null, and that is a decision: these are the values
    // niri is running with today, and Zephyr writing them means the shell's own
    // radius and spacing -- which derive from niri's config, not from Zephyr's --
    // have a source once the DMS-generated layout.kdl is out of the include list.
    // Leaving them null closed the loop on paper and left the shell reading its
    // fallbacks in practice.
    readonly property int gaps: root.data.gaps ?? 8
    readonly property int borderWidth: root.data.borderWidth ?? 1
    readonly property int focusRingWidth: root.data.focusRingWidth ?? 1
    readonly property int cornerRadius: root.data.cornerRadius ?? 12

    // Displays (SPEC §4.17 -> niri `output`). Keyed by output name.
    readonly property var outputs: root.data.outputs ?? ({})

    // Launcher
    readonly property var appUsage: root.data.appUsage ?? ({})   // desktop id -> { count, last }
    readonly property var launcherBlacklist: root.data.launcherBlacklist ?? ({}) // desktop id -> hidden
    readonly property bool launcherAppsEnabled: root.data.launcherAppsEnabled ?? true
    readonly property bool launcherCalculatorEnabled: root.data.launcherCalculatorEnabled ?? true
    readonly property bool launcherClipboardEnabled: root.data.launcherClipboardEnabled ?? true
    readonly property bool launcherFilesEnabled: root.data.launcherFilesEnabled ?? true
    readonly property bool launcherWindowsEnabled: root.data.launcherWindowsEnabled ?? true
    readonly property var launcherFileFolders: Object.assign({}, root.defaultLauncherFileFolders, root.data.launcherFileFolders ?? ({}))
    readonly property bool launcherFileIncludeHidden: root.data.launcherFileIncludeHidden ?? false
    readonly property bool launcherFileExcludeCaches: root.data.launcherFileExcludeCaches ?? true
    readonly property bool launcherFileIncludeFolders: root.data.launcherFileIncludeFolders ?? true
    readonly property int launcherFileResultLimit: root.data.launcherFileResultLimit ?? 12
    readonly property bool launcherFileRecentFirst: root.data.launcherFileRecentFirst ?? true
    readonly property string launcherFileExcludedExtensions: root.data.launcherFileExcludedExtensions ?? ""
    readonly property var fileUsage: root.data.fileUsage ?? ({}) // absolute path -> { count, last }

    // The file manager, named once. Two things read it: the launcher, when the result
    // you picked is a folder, and the generated niri binds block, which spawns it.
    //
    // A setting rather than a call to `xdg-open` everywhere, because a folder is the one
    // case where the desktop-wide default is not necessarily what the shell should use --
    // and because a keybind has to name a command, so the value has to exist somewhere
    // either way. `xdg-mime default thunar.desktop inode/directory` is still set
    // alongside it so everything *outside* the shell agrees.
    readonly property string fileManager: root.data.fileManager ?? "thunar"

    readonly property var defaultLauncherFileFolders: ({
            desktop: true,
            documents: true,
            downloads: true,
            pictures: true,
            videos: true,
            music: true
        })

    readonly property var defaultBarModules: ({
            workspaces: true,
            media: true,
            clock: true,
            tray: true,
            updates: true,
            notifications: true,
            mode: true,
            g14: true,
            peripherals: true,
            status: true
        })

    // Which of DMS's matugen templates a theme change re-renders. The template
    // rendering step doesn't care which engine computed the colours, so this is
    // most of SPEC §4.13's "changes everything" for free.
    readonly property var defaultThemeTargets: ({
            gtk: true,
            kitty: true,
            foot: true,
            alacritty: false,
            ghostty: false,
            wezterm: false,
            qt: true,
            niri: true,
            nvim: true,
            vscode: true,
            zed: false,
            emacs: false,
            discord: false,
            firefox: false,
            pywalfox: false
        })

    // ---- writes ---------------------------------------------------------
    // Reassigns rather than mutates: writing into a `var` object fires no
    // change signal, so every binding reading it would only catch up the next
    // time some unrelated key happened to move.
    function set(key: string, value) {
        const next = Object.assign({}, root.data);
        next[key] = value;
        root.data = next;
        saveTimer.restart();
    }

    // One level down, for the per-mode blocks and the keyed maps.
    function setIn(key: string, subKey: string, value) {
        const branch = Object.assign({}, root.data[key] ?? ({}));
        branch[subKey] = value;
        root.set(key, branch);
    }

    function setMode(mode: string, key: string, value) {
        root.setIn(mode, key, value);
    }

    function modeValue(mode: string, key: string) {
        return (mode === "desktop" ? root.desktop : root.laptop)[key];
    }

    function markLearned(mode: string) {
        root.setIn("learned", mode, true);
    }

    // The per-source block, merged rather than replaced: a source remembers several
    // independent keys and a write naming one of them must not drop the others.
    function setSource(source: string, key: string, value) {
        const block = Object.assign({}, root.powerSources[source] ?? ({}));
        block[key] = value;
        root.setIn("powerSources", source, block);
    }

    function forgetSource(source: string) {
        root.setIn("powerSources", source, root.defaultPowerSources[source] ?? ({}));
    }

    // Untyped return on purpose: the same accessor serves the real-valued tweaks and
    // the bool ones, and a declared `real` would coerce a stored false to 0.
    function tweak(style, key, fallback) {
        const v = root.styleTweaks[style + "." + key];
        return (v === undefined || v === null) ? fallback : v;
    }

    function setTweak(style: string, key: string, value) {
        root.setIn("styleTweaks", style + "." + key, value);
    }

    // Drops one style's overrides and leaves the other two alone -- "reset" on the
    // Style page means the style you are looking at, not all three.
    function resetTweaks(style: string) {
        const prefix = style + ".";
        const next = ({});
        for (const k in root.styleTweaks)
            if (k.indexOf(prefix) !== 0)
                next[k] = root.styleTweaks[k];
        root.set("styleTweaks", next);
    }

    function reset(key: string) {
        const next = Object.assign({}, root.data);
        delete next[key];
        root.data = next;
        saveTimer.restart();
    }

    Timer {
        id: saveTimer
        interval: 400
        onTriggered: if (root.loaded)
            store.setText(JSON.stringify(root.data, null, 2))
    }

    FileView {
        id: store
        path: root.file
        printErrors: false

        onLoaded: {
            try {
                const parsed = JSON.parse(store.text());
                if (parsed && typeof parsed === "object")
                    root.data = parsed;
            } catch (e) {}
            root.loaded = true;
        }

        // No settings file yet is the normal first run, not an error -- and
        // saving has to be armed either way or the first change is lost.
        onLoadFailed: root.loaded = true
    }
}
