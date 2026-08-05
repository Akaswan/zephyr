import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Services
import qs.Widgets

// The visual style picker. DESIGN.md §3.3: it has to apply instantly, without a shell restart,
// because the only way to choose between these is to look at them.
//
// Which also makes this page the test for the whole architecture. Switching style must never move
// anything -- if a control shifts position when you switch, a geometry value leaked into a style
// token. The row of sample widgets at the bottom is there to make that visible while you switch.
ColumnLayout {
    id: root

    Layout.fillWidth: true
    Layout.fillHeight: true
    spacing: Theme.spaceCard

    GroupLabel {
        text: "Visual style"
    }

    Repeater {
        model: [
            {
                variant: Style.atmosphericVariant,
                name: "Atmospheric",
                blurb: "Diffused light, no edges, glow carries state. Highest cost.",
                icon: "blur_on"
            },
            {
                variant: Style.vitreousVariant,
                name: "Vitreous",
                blurb: "Frosted glass, soft rim, filled accents. Middle.",
                icon: "deblur"
            },
            {
                variant: Style.architecturalVariant,
                name: "Architectural",
                blurb: "Flat structure, hairlines, bordered accents. The floor — always usable.",
                icon: "grid_4x4"
            }
        ]

        delegate: ListRow {
            required property var modelData
            required property int index

            icon: modelData.icon
            label: modelData.name
            sub: modelData.blurb
            on: Settings.styleVariant === modelData.variant
            last: index === 2
            onClicked: Settings.set("styleVariant", modelData.variant)

            trailing: [
                MaterialIcon {
                    visible: Style.effective === modelData.variant && Settings.styleVariant !== modelData.variant
                    name: "arrow_downward"
                    size: 13
                    color: Theme.warn
                },
                MaterialIcon {
                    visible: Settings.styleVariant === modelData.variant
                    name: "check_circle"
                    size: 14
                    filled: true
                    color: Theme.accent
                }
            ]
        }
    }
}
