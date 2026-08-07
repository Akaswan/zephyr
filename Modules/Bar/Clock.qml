import QtQuick
import Quickshell
import qs.Config
import qs.Services
import qs.Widgets

// The clock, the weather, and the thing that opens the calendar panel.
//
// Minute precision, not seconds: a SystemClock at second precision wakes the shell once
// a second forever to redraw two digits nobody is reading. On a machine whose whole
// premise is being quiet on battery that is the easiest wakeup in the shell to not spend.
//
// Weather sits in this pill rather than getting one of its own because it answers the
// same question the date does -- what is it like out there, right now -- and a second
// pill for two more glyphs is width the bar does not have. It collapses out of the row
// entirely when there is nothing to show, so a machine with no network reads as a plain
// clock rather than as a clock with a hole next to it.
//
// Deliberately no `on:` binding, unlike every other pill that owns a panel. The clock
// lighting up in the accent colour was the complaint that got it unbound from the Hub in
// the first place, and giving it a panel of its own is not a reason to put that back.
// The date itself is the exception: it is the calendar context and the stable anchor in
// a value that otherwise changes every minute, so it can carry the primary colour
// without making the whole clock look switched on.
BarItem {
    id: root

    required property var screen

    onClicked: Panels.toggle("calendar", root.screen)
    onRightClicked: Panels.togglePowerMenu()

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    Row {
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.gapTight

        // A glyph and a temperature, sharing the tight readout gap the G14 pill's
        // thermometer uses -- the two are the same device and belong at the same rhythm.
        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.barReadoutGap
            visible: Weather.hasData

            MaterialIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: Weather.icon
                size: Theme.iconSize
                color: root.contentColor
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Weather.barText
                color: root.contentColor
                font.family: Theme.monoFamily
                font.pixelSize: Theme.textMeta
                font.weight: Font.DemiBold
            }
        }

        Dot {
            anchors.verticalCenter: parent.verticalCenter
            visible: Weather.hasData
            tint: root.contentColor
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: Qt.formatDateTime(clock.date, "ddd MMM d")
            color: Theme.accent
            font.family: Theme.monoFamily
            font.pixelSize: Theme.textMeta
            font.weight: Font.DemiBold
        }

        Dot {
            anchors.verticalCenter: parent.verticalCenter
            tint: root.contentColor
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: Qt.formatDateTime(clock.date, "h:mm AP")
            color: root.contentColor
            font.family: Theme.monoFamily
            font.pixelSize: Theme.textMeta
            font.weight: Font.DemiBold
        }
    }
}
