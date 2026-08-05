import QtQuick
import Quickshell
import qs.Config
import qs.Services
import qs.Widgets

// The clock, and the thing that opens the Hub.
//
// Minute precision, not seconds: a SystemClock at second precision wakes the shell once
// a second forever to redraw two digits nobody is reading. On a machine whose whole
// premise is being quiet on battery that is the easiest wakeup in the shell to not spend.
BarItem {
    id: root

    required property var screen

    onClicked: Panels.toggle("hub", root.screen)
    onRightClicked: Panels.togglePowerMenu()

    on: Panels.isOpen("hub")

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    MaterialIcon {
        anchors.verticalCenter: parent.verticalCenter
        name: "schedule"
        size: Theme.iconSize
        color: root.contentColor
    }

    Text {
        anchors.verticalCenter: parent.verticalCenter
        text: Qt.formatDateTime(clock.date, "ddd d MMM  HH:mm")
        color: root.contentColor

        // The mono family so the digits don't reflow as the minute ticks over -- the
        // clock is the one thing in the bar whose width must not move (§2.4).
        font.family: Theme.monoFamily
        font.pixelSize: Theme.textMeta
        font.weight: Font.DemiBold
    }
}
