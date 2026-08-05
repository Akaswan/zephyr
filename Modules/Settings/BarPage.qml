import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Services
import qs.Widgets

// Which bar modules are shown, and which edge the bar sits on.
//
// Visibility only, not ordering. SPEC §4.17 asks for both, and ordering is genuinely the harder half:
// the bar is three anchored groups (left, centre, right) rather than one list, so "order" means
// per-group order plus which group each module is in -- a drag-and-drop surface with three drop
// targets. Left out of this pass deliberately rather than half-built, and said here rather than left
// as a gap someone has to discover.
ColumnLayout {
    id: root

    Layout.fillWidth: true
    Layout.fillHeight: true
    spacing: Theme.spaceCard

    readonly property var modules: [
        {
            key: "workspaces",
            label: "Workspaces",
            icon: "grid_view",
            group: "Left"
        },
        {
            key: "media",
            label: "Now playing",
            icon: "music_note",
            group: "Left"
        },
        {
            key: "clock",
            label: "Clock",
            icon: "schedule",
            group: "Centre"
        },
        {
            key: "tray",
            label: "System tray",
            icon: "apps",
            group: "Right"
        },
        {
            key: "updates",
            label: "Updates",
            icon: "system_update",
            group: "Right"
        },
        {
            key: "notifications",
            label: "Notifications",
            icon: "notifications",
            group: "Right"
        },
        {
            key: "mode",
            label: "Mode",
            icon: "laptop_chromebook",
            group: "Right"
        },
        {
            key: "peripherals",
            label: "Peripheral batteries",
            icon: "mouse",
            group: "Right"
        },
        {
            key: "g14",
            label: "Machine vitals",
            icon: "memory",
            group: "Right"
        },
        {
            key: "status",
            label: "Status",
            icon: "wifi",
            group: "Right"
        }
    ]

    GroupLabel {
        text: "Position"
    }

    Segmented {
        options: [
            {
                label: "Top",
                value: "top"
            },
            {
                label: "Bottom",
                value: "bottom"
            }
        ]
        current: Settings.barPosition
        onSelected: value => Settings.set("barPosition", value)
    }

    GroupLabel {
        Layout.topMargin: Theme.gapGroup
        text: "Modules"
    }

    Repeater {
        model: root.modules

        delegate: ListRow {
            id: mod
            required property var modelData
            required property int index

            readonly property bool shown: Settings.barModules[mod.modelData.key] !== false

            icon: mod.modelData.icon
            label: mod.modelData.label
            sub: mod.modelData.group
            on: mod.shown
            filled: false
            last: mod.index === root.modules.length - 1

            onClicked: Settings.setIn("barModules", mod.modelData.key, !mod.shown)

            trailing: [
                Toggle {
                    checked: mod.shown
                    onToggled: Settings.setIn("barModules", mod.modelData.key, !mod.shown)
                }
            ]
        }
    }

    Item {
        Layout.fillHeight: true
    }

    Note {
        text: "Ordering isn't editable yet — the bar is three anchored groups rather than one list, so reordering means moving modules between groups too."
    }
}
