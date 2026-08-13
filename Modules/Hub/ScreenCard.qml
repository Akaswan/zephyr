import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Services
import qs.Widgets

// Everything about what the screen is doing to your eyes: how bright it is, how warm it is,
// whether the desktop is light or dark, and whether it is allowed to blank at all.
//
// Grouped this way because these are the four things you reach for together at the end of
// the day, and none of them belongs to any other card.
Card {
    id: root

    icon: "brightness_medium"
    title: "SCREEN"

    property bool nightExpanded: false
    property bool awakeExpanded: false

    Groove {
        id: brightness

        icon: "brightness_6"
        from: Brightness.minPercent
        to: 100
        step: 1
        available: Brightness.ready

        onUserChanged: v => Brightness.setPercent(v)

        // The service already holds the value optimistically after a write and corrects it
        // from a slow poll, so the binding only has to stay out of the way of a drag.
        Binding {
            target: brightness
            property: "value"
            value: Brightness.percent
            when: !brightness.pressed
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.gapGroup

        Tile {
            Layout.preferredWidth: 1
            icon: "nightlight"
            label: "Night Light"
            value: NightLight.status
            on: NightLight.enabled
            available: NightLight.available
            expandable: NightLight.available
            expanded: root.nightExpanded

            onClicked: NightLight.toggle()
            onExpandToggled: root.nightExpanded = !root.nightExpanded
        }

        Tile {
            Layout.preferredWidth: 1
            icon: Appearance.icon
            label: "Appearance"
            value: Appearance.status
            on: !Appearance.dark
            onClicked: Appearance.toggle()
        }

        Tile {
            Layout.preferredWidth: 1
            icon: "coffee"
            label: "Keep Awake"
            value: Caffeine.status
            on: Caffeine.active
            expandable: true
            expanded: root.awakeExpanded

            onClicked: Caffeine.toggle()
            onExpandToggled: root.awakeExpanded = !root.awakeExpanded
        }
    }

    // Not gated on NightLight.enabled: yanking the panel shut underneath you the moment you
    // toggle the tile off is disorienting, and the temperature is worth setting before you
    // turn it on.
    Expander {
        expanded: root.nightExpanded

        sourceComponent: ColumnLayout {
            spacing: Theme.gapTight

            GroupLabel {
                text: "Colour temperature"
            }

            Groove {
                icon: "thermostat"
                from: NightLight.minTemp
                to: NightLight.maxTemp
                step: 100
                value: NightLight.temperature
                readout: Math.round(value / 100) * 100 + "K"
                onUserChanged: v => NightLight.commit(v)
            }

            Note {
                text: "Lower is warmer. Takes a moment to settle."
            }
        }
    }

    Expander {
        expanded: root.awakeExpanded

        sourceComponent: ColumnLayout {
            spacing: Theme.gapTight

            GroupLabel {
                text: "Stay awake for"
            }

            Segmented {
                options: Caffeine.durations.map(d => ({
                            label: d.label,
                            value: d.minutes
                        }))
                current: Caffeine.active ? Caffeine.minutes : -1
                onSelected: value => Caffeine.start(value)
            }

            Note {
                text: "Tap the tile itself to switch it off."
            }
        }
    }

    // Same treatment as the wlsunset row below: an unavailable groove says why. This one
    // used to be the shell's most confusing dead control -- the service was pointed at a
    // backlight device that does not exist on this machine, so the slider was greyed out
    // with nothing anywhere saying so.
    ListRow {
        visible: !Brightness.ready
        interactive: false
        filled: false
        last: NightLight.available
        icon: "info"
        label: "No usable backlight found"
        sub: "Nothing under /sys/class/backlight is attached to a panel"
    }

    // The one case where a tile cannot act: wlsunset is not installed. Said with the fix
    // rather than left as a dead control -- and unfilled, because it sits on the card rather
    // than in a well.
    ListRow {
        visible: !NightLight.available
        interactive: false
        filled: false
        last: true
        icon: "info"
        label: "Night light needs wlsunset"
        sub: "sudo pacman -S wlsunset"
    }
}
