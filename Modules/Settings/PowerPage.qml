import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Services
import qs.Widgets

// Screen-off, lock and suspend timeouts, and what a closing lid does. Per mode, because SPEC §4.9
// makes every one of these independent for Laptop and Desktop -- exactly the ac/battery split DMS
// had, but declared once with a shape rather than twice with a prefix.
//
// Both modes are editable on one page rather than only the live one. The whole reason Desktop Mode
// exists is that you set it up while docked and it is then correct next time; being able to only
// edit whichever mode you happen to be in makes that impossible.
ColumnLayout {
    id: root

    Layout.fillWidth: true
    Layout.fillHeight: true
    spacing: Theme.spaceCard

    property string editing: Mode.current

    readonly property var conf: root.editing === "desktop" ? Settings.desktop : Settings.laptop

    // Minutes on the dial, seconds in the file. Nobody thinks about an idle timeout in seconds, and
    // 0 has to be reachable because "never" is a real answer for a docked machine.
    readonly property var steps: [0, 60, 120, 300, 600, 900, 1800, 3600]

    function stepLabel(secs: int): string {
        if (secs === 0)
            return "Never";
        if (secs < 3600)
            return (secs / 60) + "m";
        return (secs / 3600) + "h";
    }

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

    Note {
        text: root.editing === Mode.current ? "This is the mode you're in — " + Mode.reason.toLowerCase() + "." : "Not the current mode; changes apply next time you're in it."
    }

    // ---- timeouts ----
    Repeater {
        model: [
            {
                key: "screenOff",
                label: "Turn displays off after",
                icon: "brightness_low",
                note: "niri's own power-off-monitors — nothing of ours does DPMS."
            },
            {
                key: "lock",
                label: "Lock after",
                icon: "lock",
                note: "Shorter than screen-off is fine; they're independent."
            },
            {
                key: "suspend",
                label: "Suspend after",
                icon: "bedtime",
                note: "Locks first unless you turn that off below."
            }
        ]

        delegate: ColumnLayout {
            id: row
            required property var modelData

            Layout.fillWidth: true
            Layout.topMargin: Theme.gapGroup
            spacing: Theme.gapTight

            readonly property int current: root.conf[row.modelData.key] ?? 0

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
                    text: root.stepLabel(row.current)
                    color: Theme.fg
                    font.family: Theme.monoFamily
                    font.pixelSize: Theme.textMeta
                    font.weight: Font.DemiBold
                }
            }

            // Stepped through a fixed list rather than a free slider: the useful values are a
            // handful of round numbers, and a continuous groove would let you set 7 minutes 14
            // seconds, which is a precision nobody wants and a value nobody meant.
            Groove {
                showReadout: false
                icon: "timer"
                from: 0
                to: root.steps.length - 1
                step: 1
                value: Math.max(0, root.steps.indexOf(row.current))
                onUserChanged: v => root.set(row.modelData.key, root.steps[Math.round(v)])
            }

            Note {
                text: row.modelData.note
            }
        }
    }

    // ---- lid ----
    ColumnLayout {
        Layout.fillWidth: true
        Layout.topMargin: Theme.gapGroup
        spacing: Theme.gapTight

        GroupLabel {
            text: "When the lid closes"
        }

        Segmented {
            options: [
                {
                    label: "Suspend",
                    value: "suspend"
                },
                {
                    label: "Lock only",
                    value: "lock"
                },
                {
                    label: "Ignore",
                    value: "ignore"
                }
            ]
            current: root.conf.lidClose ?? "suspend"
            onSelected: value => root.set("lidClose", value)
        }

        Note {
            text: root.editing === "desktop" ? "Ignore is the right answer while docked: a shut lid is clamshell operation, not a request to sleep." : "Suspend is the right answer on battery."
        }
    }

    ListRow {
        Layout.topMargin: Theme.gapGroup
        icon: "shield_lock"
        label: "Lock before suspending"
        sub: "A machine that suspends unlocked hands its session to whoever opens the lid"
        on: root.conf.lockBeforeSuspend !== false
        filled: false
        last: true
        onClicked: root.set("lockBeforeSuspend", root.conf.lockBeforeSuspend === false)

        trailing: [
            Toggle {
                checked: root.conf.lockBeforeSuspend !== false
                onToggled: root.set("lockBeforeSuspend", root.conf.lockBeforeSuspend === false)
            }
        ]
    }

    Item {
        Layout.fillHeight: true
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.gapTight

        Note {
            Layout.fillWidth: true
            text: "Idle is detected over ext-idle-notify-v1 — no swayidle, no polling."
        }

        Chip {
            icon: "brightness_low"
            label: "Sleep displays now"
            onClicked: {
                Idle.sleepDisplaysNow();
                Panels.settingsOpen = false;
            }
        }

        Chip {
            icon: "lock"
            label: "Lock now"
            onClicked: {
                Panels.settingsOpen = false;
                Lock.lock();
            }
        }
    }
}
