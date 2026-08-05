import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Services
import qs.Widgets

// niri's `layout` block: gaps, border width, focus-ring width, corner radius.
//
// This page closes a loop that was read-only in the earlier build. Theme derives the shell's own
// radius and spacing from these same values, so changing them here restyles the shell *and* niri
// together -- move the gaps slider and the bar's inset, the panel's corner radius and the space
// between your windows all follow. That is the whole reason these four live in a shell settings
// page rather than in a text editor.
ColumnLayout {
    id: root

    Layout.fillWidth: true
    Layout.fillHeight: true
    spacing: Theme.spaceCard

    GroupLabel {
        text: "Windows"
    }

    Repeater {
        model: [
            {
                key: "gaps",
                label: "Gaps",
                icon: "space_bar",
                from: 0,
                to: 32,
                note: "The bar's inset and the space around panels follow this."
            },
            {
                key: "cornerRadius",
                label: "Corner radius",
                icon: "rounded_corner",
                from: 0,
                to: 24,
                note: "Every surface in the shell derives its radius from this, by size class."
            },
            {
                key: "borderWidth",
                label: "Border width",
                icon: "border_style",
                from: 0,
                to: 8,
                note: ""
            },
            {
                key: "focusRingWidth",
                label: "Focus ring width",
                icon: "filter_center_focus",
                from: 0,
                to: 8,
                note: "The ring's colour is the accent, written from the palette."
            }
        ]

        delegate: ColumnLayout {
            id: row
            required property var modelData

            Layout.fillWidth: true
            Layout.topMargin: Theme.gapTight
            spacing: Theme.gapTight

            readonly property int current: {
                switch (row.modelData.key) {
                case "gaps":
                    return Settings.gaps;
                case "cornerRadius":
                    return Settings.cornerRadius;
                case "borderWidth":
                    return Settings.borderWidth;
                }
                return Settings.focusRingWidth;
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.gapTight

                MaterialIcon {
                    name: row.modelData.icon
                    size: 13
                    color: Theme.fgDim
                }

                GroupLabel {
                    Layout.fillWidth: false
                    text: row.modelData.label
                }

                Item {
                    Layout.fillWidth: true
                }

                Text {
                    text: row.current + " px"
                    color: Theme.fg
                    font.family: Theme.monoFamily
                    font.pixelSize: Theme.textMeta
                    font.weight: Font.DemiBold
                }
            }

            Groove {
                showReadout: false
                icon: row.modelData.icon
                from: row.modelData.from
                to: row.modelData.to
                step: 1
                value: row.current
                onUserChanged: v => Settings.set(row.modelData.key, Math.round(v))
            }

            Note {
                visible: row.modelData.note !== ""
                text: row.modelData.note
            }
        }
    }

    Item {
        Layout.fillHeight: true
    }

    Note {
        text: NiriWrite.included ? "niri reloads its config on write, so these apply as you drag." : "Add include \"zephyr.kdl\" to config.kdl — until then these change the shell but not niri."
    }
}
