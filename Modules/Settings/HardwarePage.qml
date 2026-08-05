import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Services
import qs.Widgets

// The per-mode hardware defaults, editable directly rather than only ever learned implicitly.
//
// SPEC §4.5 asks for exactly this, and the reason is worth stating: "user-set, mode-remembered" is
// the right behaviour, but a value you can only teach the shell by doing the thing in the right mode
// is a value you cannot correct. So the learned state is shown, editable, and clearable.
ColumnLayout {
    id: root

    Layout.fillWidth: true
    Layout.fillHeight: true
    spacing: Theme.spaceCard

    property string editing: Mode.current

    readonly property var conf: root.editing === "desktop" ? Settings.desktop : Settings.laptop
    readonly property bool learned: Settings.learned[root.editing] === true

    function set(key: string, value) {
        Settings.setMode(root.editing, key, value);
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.gapGroup

        GroupLabel {
            Layout.fillWidth: false
            text: "Editing"
        }

        Segmented {
            options: [
                {
                    label: "Laptop",
                    value: "laptop",
                    icon: "laptop_chromebook"
                },
                {
                    label: "Desktop",
                    value: "desktop",
                    icon: "desktop_windows"
                }
            ]
            current: root.editing
            onSelected: value => root.editing = value
        }
    }

    ListRow {
        icon: root.learned ? "school" : "help"
        label: root.learned ? "Learned" : "Not learned yet"
        sub: root.learned ? "These are applied when you enter " + root.editing + " mode" : "The lighting values below aren't applied until you set one by hand in this mode"
        interactive: false
        filled: false
        on: root.learned
        last: true

        trailing: [
            Chip {
                visible: root.learned
                label: "Forget"
                danger: true
                onClicked: Settings.setIn("learned", root.editing, false)
            }
        ]
    }

    // ---- power profile ----
    ColumnLayout {
        Layout.fillWidth: true
        Layout.topMargin: Theme.gapGroup
        spacing: Theme.gapTight

        GroupLabel {
            text: "Power profile"
        }

        Segmented {
            options: (G14.platform.profile_choices ?? ["quiet", "balanced", "performance"]).map(p => ({
                        label: p.charAt(0).toUpperCase() + p.slice(1),
                        value: p.charAt(0).toUpperCase() + p.slice(1)
                    }))
            current: root.conf.powerProfile
            available: G14.asusdAvailable
            onSelected: value => root.set("powerProfile", value)
        }

        // Unlike lighting, the profile *is* applied automatically per mode and without a prompt.
        // SPEC §2 draws that line on cost of being wrong: a profile is cheap to reverse and already
        // has a manual override one panel away.
        Note {
            text: "Applied automatically on entering this mode — it's cheap to reverse and the G14 panel overrides it."
        }
    }

    // ---- lighting ----
    ColumnLayout {
        Layout.fillWidth: true
        Layout.topMargin: Theme.gapGroup
        visible: G14.lighting.keyboard !== null
        spacing: Theme.gapTight

        GroupLabel {
            text: "Keyboard backlight"
        }

        Segmented {
            options: [
                {
                    label: "Off",
                    value: 0
                },
                {
                    label: "Low",
                    value: 1
                },
                {
                    label: "Med",
                    value: 2
                },
                {
                    label: "High",
                    value: 3
                }
            ]
            current: root.conf.keyboardBrightness
            onSelected: value => {
                root.set("keyboardBrightness", value);
                Settings.setIn("learned", root.editing, true);
                // Applied straight away only if you are editing the mode you are actually in --
                // otherwise this is a stored preference, and changing the lighting to preview a
                // setting for a mode you are not in would be the surprise the whole design avoids.
                if (root.editing === Mode.current)
                    G14.setKeyboardBrightness(value);
            }
        }
    }

    ListRow {
        visible: G14.lighting.slash !== null
        icon: "animation"
        label: "Slash ledbar"
        sub: "The lid light strip — this SKU has no AniMe Matrix"
        on: root.conf.slashEnabled === true
        filled: false
        last: true
        onClicked: {
            const next = root.conf.slashEnabled !== true;
            root.set("slashEnabled", next);
            Settings.setIn("learned", root.editing, true);
            if (root.editing === Mode.current)
                G14.setSlashEnabled(next);
        }

        trailing: [
            Toggle {
                checked: root.conf.slashEnabled === true
                onToggled: {
                    const next = root.conf.slashEnabled !== true;
                    root.set("slashEnabled", next);
                    Settings.setIn("learned", root.editing, true);
                    if (root.editing === Mode.current)
                        G14.setSlashEnabled(next);
                }
            }
        ]
    }

    Item {
        Layout.fillHeight: true
    }

    // ---- what the shell thinks is going on ----
    Well {
        GroupLabel {
            micro: true
            text: "Right now"
        }

        Note {
            text: Mode.detail
        }

        Note {
            text: "GPU mode is Hybrid, permanently — Integrated is never used on this machine, so nothing here offers it."
        }
    }
}
