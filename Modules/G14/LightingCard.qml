import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Services
import qs.Widgets

// Keyboard backlight and the Slash lid light bar.
//
// Brightness stays out at rest because that is the one you change; the effect and its colour
// sit in a well behind the palette button, since picking a lighting effect is a thing you do
// once. Effect names and their index order come from `asusctl aura effect --help`, filtered to
// whatever this keyboard reports as supported.
//
// Both controls are mode-remembered rather than mode-decided (SPEC §2): setting the brightness
// is what teaches this mode what it should be, and until you have set it once in a mode
// nothing is applied. The note says which mode it just learned, because automation you cannot
// see is automation you cannot trust.
//
// No AniMe Matrix: this SKU does not have one (SPEC §5). The Slash bar is the only lid
// lighting hardware present, so there is no third section here and nothing to hide.
Card {
    id: root

    icon: "keyboard"
    title: "LIGHTING"

    readonly property var kb: G14.lighting.keyboard ?? null
    readonly property var slash: G14.lighting.slash ?? null
    readonly property bool slashOn: root.slash?.enabled ?? false

    property bool effectsExpanded: false
    property bool slashExpanded: false

    readonly property var effects: ({
            0: {
                label: "Static",
                icon: "lightbulb"
            },
            1: {
                label: "Breathe",
                icon: "air"
            },
            2: {
                label: "Rainbow",
                icon: "gradient"
            },
            3: {
                label: "Wave",
                icon: "waves"
            },
            4: {
                label: "Stars",
                icon: "star"
            },
            5: {
                label: "Rain",
                icon: "rainy"
            },
            6: {
                label: "Highlight",
                icon: "highlight"
            },
            7: {
                label: "Laser",
                icon: "blur_linear"
            },
            8: {
                label: "Ripple",
                icon: "water_drop"
            },
            9: {
                label: "Pulse",
                icon: "graphic_eq"
            },
            10: {
                label: "Comet",
                icon: "bolt"
            },
            11: {
                label: "Flash",
                icon: "flash_on"
            }
        })

    function effectOf(mode: int): var {
        return root.effects[mode] ?? ({
                label: "Mode " + mode,
                icon: "auto_awesome"
            });
    }

    // The palette's own accent first, then a set of hand-picked ones. Offering the theme
    // colour is the point: the keyboard is the one piece of hardware that can actually match
    // the wallpaper-derived palette, and it would be strange for the shell to recolour
    // everything else and leave it out.
    readonly property var swatches: [String(Theme.accent), "#ffffff", "#ff5c5c", "#ffb454", "#a6da95", "#7aa1a6", "#c68aff"]

    function isCurrentColour(hex: string): bool {
        const c = root.kb?.colour ?? [];
        return c.length === 3 && c[0] === parseInt(hex.slice(1, 3), 16) && c[1] === parseInt(hex.slice(3, 5), 16) && c[2] === parseInt(hex.slice(5, 7), 16);
    }

    headerContent: IconButton {
        size: 22
        visible: root.kb !== null
        icon: "palette"
        on: root.effectsExpanded
        onClicked: root.effectsExpanded = !root.effectsExpanded
    }

    ColumnLayout {
        Layout.fillWidth: true
        visible: root.kb !== null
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
            current: root.kb?.brightness ?? 0
            onSelected: value => {
                G14.setKeyboardBrightness(value);
                Mode.remember("keyboardBrightness", value);
            }
        }
    }

    // Not gated on the backlight being lit: setting the effect you want before turning it on
    // is the normal order to do this in, and yanking the well shut the moment brightness hits
    // Off would be its own small betrayal.
    Expander {
        expanded: root.effectsExpanded

        sourceComponent: ColumnLayout {
            spacing: 4

            GroupLabel {
                text: "Effect"
            }

            // A list rather than a segmented track: "Breathe" and "Highlight" do not fit in a
            // fifth of a column, and a keyboard reporting all twelve modes would give a track
            // no chance at all.
            Repeater {
                model: root.kb?.modes ?? []

                delegate: ListRow {
                    id: effectRow
                    required property int modelData
                    required property int index

                    readonly property var effect: root.effectOf(effectRow.modelData)

                    icon: effectRow.effect.icon
                    label: effectRow.effect.label
                    on: (root.kb?.mode ?? -1) === effectRow.modelData
                    last: effectRow.index === (root.kb?.modes ?? []).length - 1
                    onClicked: G14.setKeyboardMode(effectRow.modelData)

                    trailing: [
                        MaterialIcon {
                            visible: effectRow.on
                            name: "check_circle"
                            size: 14
                            filled: true
                            color: Theme.accent
                        }
                    ]
                }
            }

            GroupLabel {
                Layout.topMargin: 4
                text: "Colour"
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.gapTight

                Repeater {
                    model: root.swatches

                    delegate: Swatch {
                        id: chip
                        required property string modelData

                        swatch: chip.modelData
                        selected: root.isCurrentColour(chip.modelData)
                        onClicked: G14.setKeyboardColor(parseInt(chip.modelData.slice(1, 3), 16), parseInt(chip.modelData.slice(3, 5), 16), parseInt(chip.modelData.slice(5, 7), 16))
                    }
                }

                Item {
                    Layout.fillWidth: true
                }
            }

            Note {
                Layout.topMargin: 2
                Layout.bottomMargin: 2
                text: "The first swatch is the current theme accent. Colour applies to effects that use one."
            }
        }
    }

    // The whole surface discloses, so the chevron is a bare glyph and the power switch lives
    // inside the well -- the same split the Hub's radios use.
    Tile {
        visible: root.slash !== null
        icon: "animation"
        label: "Slash ledbar"
        value: root.slashOn ? Math.round(((root.slash?.brightness ?? 0) / 255) * 100) + "% brightness" : "Off"
        on: root.slashOn
        expandable: true
        expanded: root.slashExpanded

        onClicked: {
            G14.setSlashEnabled(!root.slashOn);
            Mode.remember("slashEnabled", !root.slashOn);
        }
        onExpandToggled: root.slashExpanded = !root.slashExpanded
    }

    Expander {
        expanded: root.slashExpanded

        sourceComponent: ColumnLayout {
            spacing: Theme.gapTight

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.gapGroup

                GroupLabel {
                    Layout.fillWidth: false
                    text: "Slash ledbar"
                }

                Item {
                    Layout.fillWidth: true
                }

                Toggle {
                    checked: root.slashOn
                    onToggled: {
                        G14.setSlashEnabled(!root.slashOn);
                        Mode.remember("slashEnabled", !root.slashOn);
                    }
                }
            }

            Groove {
                visible: root.slashOn
                icon: "light_mode"
                from: 0
                to: 255
                value: root.slash?.brightness ?? 0
                onUserChanged: v => G14.setSlashBrightness(v)
            }

            Note {
                visible: !root.slashOn
                text: "Switch it on to set the brightness."
            }
        }
    }

    Note {
        visible: root.kb === null && root.slash === null
        centered: true
        text: G14.asusdAvailable ? "No controllable lighting on this machine" : "asusd is not responding"
    }
}
