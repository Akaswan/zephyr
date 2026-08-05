import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Config
import qs.Services
import qs.Widgets

// The colour engine. SPEC §4.13 -- three sources, one algorithm picker, and a list of what a theme
// change repaints beyond the shell.
//
// Colour is a separate axis from style (DESIGN.md's opening line): this page changes what the
// palette *is*, the Style page changes how surfaces are finished. Both are live.
ColumnLayout {
    id: root

    Layout.fillWidth: true
    Layout.fillHeight: true
    spacing: Theme.spaceCard

    GroupLabel {
        text: "Palette source"
    }

    Repeater {
        model: [
            {
                id: "wallpaper",
                label: "From the wallpaper",
                sub: "Regenerated whenever the wallpaper changes",
                icon: "image"
            },
            {
                id: "manual",
                label: "One accent, fixed",
                sub: "For when the generated palette gets it wrong",
                icon: "colorize"
            },
            {
                id: "pinned",
                label: "Pinned",
                sub: "Keep exactly what's on screen now — the wallpaper can still cycle",
                icon: "push_pin"
            }
        ]

        delegate: ListRow {
            required property var modelData
            required property int index

            icon: modelData.icon
            label: modelData.label
            sub: modelData.sub
            on: Settings.themeSource === modelData.id
            last: index === 2
            onClicked: Theming.setSource(modelData.id)
        }
    }

    // ---- wallpaper source ----
    ColumnLayout {
        Layout.fillWidth: true
        visible: Settings.themeSource === "wallpaper"
        spacing: Theme.gapTight

        GroupLabel {
            text: "Algorithm"
        }

        Segmented {
            options: Theming.algorithms.map(a => ({
                        label: a.replace("_", " "),
                        value: a
                    }))
            current: Settings.themeAlgo
            onSelected: value => Theming.setAlgorithm(value)
        }

        Note {
            // The four fixes from the browser prototype are not in the CLI yet, and SPEC §4.13
            // leaves it open whether to port them first or wire up the current engine now. Wired
            // up now, and said out loud here rather than left as a surprise, because a palette
            // that occasionally comes out muddy is a smaller problem than no palette at all.
            text: "vivid is the reliable pick. The neutral-ramp, hue-merge, khaki-secondary and mud-taper fixes from the Palette Lab prototype aren't in palette-gen yet."
        }
    }

    // ---- manual source ----
    ColumnLayout {
        Layout.fillWidth: true
        visible: Settings.themeSource === "manual"
        spacing: Theme.gapTight

        GroupLabel {
            text: "Accent"
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.gapTight

            Repeater {
                model: ["#c9825a", "#89b4fa", "#a6da95", "#c68aff", "#eed49f", "#ed8796", "#7aa1a6"]

                delegate: Swatch {
                    required property string modelData
                    size: 26
                    swatch: modelData
                    selected: Settings.themeManualAccent.toLowerCase() === modelData
                    onClicked: Theming.setManualAccent(modelData)
                }
            }

            Item {
                Layout.fillWidth: true
            }
        }

        Note {
            text: "The rest of the palette is derived from this the same way it is from a wallpaper, so the two sources produce the same kind of shell."
        }
    }

    // ---- wallpaper ----
    GroupLabel {
        Layout.topMargin: Theme.gapGroup
        text: "Wallpaper"
    }

    ListRow {
        icon: "wallpaper"
        label: Settings.wallpaper ? Settings.wallpaper.split("/").pop() : "None set"
        sub: Settings.wallpaper ? Settings.wallpaper.replace(Quickshell.env("HOME"), "~") : "The shell draws its own — frost has nothing to sample without one"
        interactive: false
        filled: false
        last: true

        trailing: [
            Chip {
                label: "Pick"
                primary: true
                onClicked: picker.expanded = !picker.expanded
            }
        ]
    }

    // A list rather than a file dialog. Quickshell has no portal file chooser, and shelling out to
    // one would put a GTK dialog in the middle of a shell that draws everything itself -- SPEC
    // §4.10 calls a picker UI a nice-to-have, and a list of the wallpaper directory is the version
    // of it that costs nothing.
    Expander {
        id: picker
        property bool expanded: false

        expanded: picker.expanded

        sourceComponent: ColumnLayout {
            spacing: 2

            GroupLabel {
                micro: true
                text: Settings.wallpaperDir.replace(Quickshell.env("HOME"), "~")
            }

            Repeater {
                model: wallpapers.files

                delegate: ListRow {
                    required property string modelData
                    required property int index

                    icon: "image"
                    label: modelData
                    on: Settings.wallpaper.endsWith("/" + modelData)
                    last: index === wallpapers.files.length - 1
                    onClicked: {
                        Wallpaper.set(Settings.wallpaperDir + "/" + modelData);
                        picker.expanded = false;
                    }
                }
            }

            Note {
                visible: wallpapers.files.length === 0
                centered: true
                text: "Nothing in " + Settings.wallpaperDir.replace(Quickshell.env("HOME"), "~")
            }
        }
    }

    Poll {
        id: wallpapers

        // Only while the picker is open. A directory listing is cheap but it is still a process,
        // and this page is open for as long as someone is looking at it.
        running: picker.expanded
        interval: 10000
        command: ["bash", "-lc", `ls -1 '${Settings.wallpaperDir}' 2>/dev/null | grep -iE '\\.(jpg|jpeg|png|webp|bmp)$' | head -60`]
        parse: out => String(out).trim().split("\n").filter(l => l.length)

        readonly property var files: wallpapers.value ?? []
    }

    // ---- targets ----
    GroupLabel {
        Layout.topMargin: Theme.gapGroup
        text: "Repaint beyond the shell"
    }

    Note {
        text: "A theme change re-renders these from the same palette. Brave is deliberately absent — a Chromium theme is an installable extension rather than a config file, so it needs its own generator (SPEC §4.13)."
    }

    Flow {
        Layout.fillWidth: true
        spacing: Theme.gapTight

        Repeater {
            model: Theming.availableTargets

            delegate: Chip {
                required property string modelData

                label: modelData
                primary: Settings.themeTargets[modelData] === true
                onClicked: Theming.setTarget(modelData, Settings.themeTargets[modelData] !== true)
            }
        }
    }

    Item {
        Layout.fillHeight: true
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.gapTight

        Note {
            Layout.fillWidth: true
            text: Theming.busy ? "Working…" : (Colors.generated ? "Palette generated." : "No palette yet — using the built-in fallback.")
        }

        Chip {
            icon: "refresh"
            label: "Regenerate"
            primary: true
            available: !Theming.busy
            onClicked: Theming.regenerate()
        }
    }
}
