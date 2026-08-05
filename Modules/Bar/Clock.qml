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

    Row {
    anchors.verticalCenter: parent.verticalCenter
    spacing: 6

    Text {
        anchors.verticalCenter: parent.verticalCenter
        text: Qt.formatDateTime(clock.date, "ddd MMM d")
        color: root.contentColor
        font.family: Theme.monoFamily
        font.pixelSize: Theme.textMeta
        font.weight: Font.DemiBold
    }

    // Custom circle dot
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: 2
        height: 2
        radius: 2
        color: root.contentColor
        opacity: 0.8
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
