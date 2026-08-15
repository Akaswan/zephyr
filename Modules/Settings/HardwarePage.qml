import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Services
import qs.Widgets

// The hardware state the shell remembers for you, on its two axes, editable directly rather than
// only ever learned implicitly.
//
// SPEC §4.5 asks for exactly this, and the reason is worth stating: "user-set, state-remembered" is
// the right behaviour, but a value you can only teach the shell by doing the thing in the right
// state is a value you cannot correct. So the learned state is shown, editable, and clearable.
//
// Two axes, because they answer different questions and the page says so rather than blending them:
//
//   Power source  -- barrel / USB-C / battery. How much power the machine can actually draw, which
//                    is what the platform profile and the panel refresh rate are chosen against.
//   Laptop/Desktop -- whether there is an external display. What the lighting follows.
//
// The profile used to be on the second axis. It moved because the barrel and a 100W USB-C brick are
// the same thing to Mode and are not the same thing to a Performance profile -- and because two
// axes writing one attribute is two writers fighting. See Services/PowerSource.qml.
//
// Scrolls (quirk 1 in CLAUDE.md): two axes' worth of controls is past the settings well's ~612px.
Flickable {
    id: root

    Layout.fillWidth: true
    Layout.fillHeight: true
    implicitHeight: Math.min(contentHeight, Theme.settingsHeight - Theme.padPanel * 4)
    contentWidth: width
    contentHeight: layout.implicitHeight
    clip: true
    flickableDirection: Flickable.VerticalFlick
    boundsBehavior: Flickable.StopAtBounds
    acceptedButtons: Qt.LeftButton

    WheelBoost {
        flick: root
    }

    property string editing: Mode.current
    property string editingSource: PowerSource.source

    readonly property var conf: root.editing === "desktop" ? Settings.desktop : Settings.laptop
    readonly property bool learned: Settings.learned[root.editing] === true

    readonly property var sourceConf: Settings.powerSources[root.editingSource] ?? ({})

    // Whatever the internal panel offers, straight off the sensor payload rather than a list
    // written down here -- an external monitor's rates are not this axis's business, and a panel
    // that reports one rate should not be offered a choice it does not have.
    readonly property var panelRates: PowerSource.panelOutput?.rates ?? []

    function set(key: string, value) {
        Settings.setMode(root.editing, key, value);
    }

    ColumnLayout {
        id: layout

        width: root.width
        spacing: Theme.spaceCard

        // ================= per power source =================
        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.gapGroup

            GroupLabel {
                Layout.fillWidth: false
                text: "Power source"
            }

            Segmented {
                options: PowerSource.sources
                current: root.editingSource
                onSelected: value => root.editingSource = value
            }
        }

        ListRow {
            icon: PowerSource.icon
            label: "Remember per power source"
            sub: PowerSource.enabled ? "On " + PowerSource.phrase : ""
            filled: false
            on: PowerSource.enabled
            last: true
            onClicked: Settings.set("powerSourceMemory", !PowerSource.enabled)

            trailing: [
                Toggle {
                    checked: PowerSource.enabled
                    onToggled: Settings.set("powerSourceMemory", !PowerSource.enabled)
                }
            ]
        }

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
                current: root.sourceConf.powerProfile ?? ""
                available: G14.asusdAvailable
                onSelected: value => {
                    Settings.setSource(root.editingSource, "powerProfile", value);
                    // Applied straight away only when editing the state actually in effect --
                    // previewing a setting for a source you are not on would be the surprise the
                    // whole design avoids, and it would be captured straight back out again.
                    if (root.editingSource === PowerSource.source)
                        G14.setProfile(value);
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.topMargin: Theme.gapGroup
            visible: root.panelRates.length > 1
            spacing: Theme.gapTight

            GroupLabel {
                text: "Panel refresh rate"
            }

            // "Leave alone" is a real answer and the seeded one: dropping to 60Hz the first time the
            // charger comes out, unasked, is a worse surprise than doing nothing. The memory fills
            // this in on its own the moment a rate is set by hand in this state.
            Segmented {
                options: [
                    {
                        label: "Leave alone",
                        value: 0
                    }
                ].concat(root.panelRates.map(hz => ({
                            label: hz + " Hz",
                            value: hz
                        })))
                current: root.sourceConf.refreshHz ?? 0
                onSelected: value => {
                    Settings.setSource(root.editingSource, "refreshHz", value);
                    if (value && root.editingSource === PowerSource.source)
                        PowerSource.applyHz(value);
                }
            }
        }

        ListRow {
            icon: "history"
            label: "Reset " + (PowerSource.sources.find(s => s.value === root.editingSource)?.label ?? "") + " memory"
            interactive: false
            filled: false
            last: true

            trailing: [
                Chip {
                    label: "Forget"
                    danger: true
                    onClicked: Settings.forgetSource(root.editingSource)
                }
            ]
        }

        Note {
            text: "Learned as you go — including changes made with the Fn key or asusctl."
        }

        // ================= per mode =================
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Theme.spaceCard
            spacing: Theme.gapGroup

            GroupLabel {
                Layout.fillWidth: false
                text: "Mode"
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
            sub: root.learned ? "" : "Set a value below to teach it"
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

        // ---- what the shell thinks is going on ----
        Well {
            Layout.topMargin: Theme.spaceCard

            GroupLabel {
                micro: true
                text: "Right now"
            }

            // PowerSource.label already carries the AC half of Mode.reason, so only the
            // display half of it goes here -- the two together were saying "on AC" twice.
            Note {
                text: PowerSource.label + " · " + Mode.displayReason + " · " + (G14.dgpu.present === true ? "dGPU " + Mode.dgpuState.toLowerCase() : Mode.dgpuState)
            }

            Note {
                text: "GPU mode is Hybrid, permanently."
            }
        }
    }
}
