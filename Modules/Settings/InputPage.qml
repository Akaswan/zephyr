import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Services
import qs.Widgets

// Mouse and trackpad, mapping onto niri's `input { mouse {} touchpad {} }` blocks.
//
// Nothing here is shell state -- every value goes straight into the generated KDL and takes effect
// because niri reloaded. It is in a shell settings page for the reason SPEC §4.17 gives: niri has no
// settings app, and "make the trackpad less fast" should not require finding out that libinput's
// accel-speed runs from -1 to 1.
ColumnLayout {
    id: root

    Layout.fillWidth: true
    Layout.fillHeight: true
    spacing: Theme.spaceCard

    readonly property var accelProfiles: [
        {
            label: "Adaptive",
            value: "adaptive"
        },
        {
            label: "Flat",
            value: "flat"
        }
    ]

    // ---- mouse ----
    GroupLabel {
        text: "Mouse"
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: Theme.gapTight

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.gapTight

            GroupLabel {
                Layout.fillWidth: false
                micro: true
                text: "Speed"
            }

            Item {
                Layout.fillWidth: true
            }

            Text {
                text: Settings.mouseSpeed.toFixed(2)
                color: Theme.fg
                font.family: Theme.monoFamily
                font.pixelSize: Theme.textMeta
                font.weight: Font.DemiBold
            }
        }

        // -1 to 1, which is libinput's own range. Shown as the raw number rather than as a
        // percentage: 0 is the hardware's natural speed and that is a meaningful centre, where "50%"
        // would not be.
        Groove {
            showReadout: false
            icon: "mouse"
            from: -100
            to: 100
            step: 5
            value: Settings.mouseSpeed * 100
            onUserChanged: v => Settings.set("mouseSpeed", Math.round(v) / 100)
        }

        Segmented {
            options: root.accelProfiles
            current: Settings.mouseAccel
            onSelected: value => Settings.set("mouseAccel", value)
        }

        Note {
            text: "Flat disables pointer acceleration entirely. 0 speed is the hardware's own."
        }
    }

    // ---- touchpad ----
    GroupLabel {
        Layout.topMargin: Theme.gapGroup
        text: "Trackpad"
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: Theme.gapTight

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.gapTight

            GroupLabel {
                Layout.fillWidth: false
                micro: true
                text: "Speed"
            }

            Item {
                Layout.fillWidth: true
            }

            Text {
                text: Settings.touchpadSpeed.toFixed(2)
                color: Theme.fg
                font.family: Theme.monoFamily
                font.pixelSize: Theme.textMeta
                font.weight: Font.DemiBold
            }
        }

        Groove {
            showReadout: false
            icon: "touch_app"
            from: -100
            to: 100
            step: 5
            value: Settings.touchpadSpeed * 100
            onUserChanged: v => Settings.set("touchpadSpeed", Math.round(v) / 100)
        }

        Segmented {
            options: root.accelProfiles
            current: Settings.touchpadAccel
            onSelected: value => Settings.set("touchpadAccel", value)
        }
    }

    ListRow {
        icon: "swipe_vertical"
        label: "Natural scrolling"
        sub: "Content follows your fingers"
        on: Settings.naturalScroll
        filled: false
        onClicked: Settings.set("naturalScroll", !Settings.naturalScroll)

        trailing: [
            Toggle {
                checked: Settings.naturalScroll
                onToggled: Settings.set("naturalScroll", !Settings.naturalScroll)
            }
        ]
    }

    ListRow {
        icon: "touch_app"
        label: "Tap to click"
        on: Settings.tapToClick
        filled: false
        last: true
        onClicked: Settings.set("tapToClick", !Settings.tapToClick)

        trailing: [
            Toggle {
                checked: Settings.tapToClick
                onToggled: Settings.set("tapToClick", !Settings.tapToClick)
            }
        ]
    }

    ColumnLayout {
        Layout.fillWidth: true
        Layout.topMargin: Theme.gapGroup
        spacing: Theme.gapTight

        GroupLabel {
            micro: true
            text: "Click method"
        }

        Segmented {
            options: [
                {
                    label: "Clickfinger",
                    value: "clickfinger"
                },
                {
                    label: "Button areas",
                    value: "button-areas"
                }
            ]
            current: Settings.clickMethod
            onSelected: value => Settings.set("clickMethod", value)
        }

        Note {
            text: "Clickfinger: one finger is left, two is right, anywhere on the pad."
        }
    }

    Item {
        Layout.fillHeight: true
    }
}
