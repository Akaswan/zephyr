import QtQuick
import qs.Config
import qs.Services
import qs.Widgets

// Pending Arch updates. SPEC §4.1 lists this as a real gap once DMS is gone -- nothing
// else on this machine surfaces it.
//
// Collapses away entirely when there is nothing pending, because "up to date" is the
// normal state and a permanent pill saying so is a permanent pill saying nothing. Clicking
// opens the Hub, where the system card lists what is actually waiting.
BarItem {
    id: root

    required property var screen

    collapsible: true
    expanded: Updates.count > 0 || !Updates.available

    onClicked: {
        if (!Updates.available) {
            Toasts.info("terminal", "Updates need pacman-contrib", "sudo pacman -S pacman-contrib");
            return;
        }
        Panels.toggle("hub", root.screen);
    }

    onRightClicked: Updates.check()

    MaterialIcon {
        anchors.verticalCenter: parent.verticalCenter
        size: Theme.iconSize
        name: Updates.available ? "system_update" : "help"
        color: root.contentColor
    }

    Text {
        anchors.verticalCenter: parent.verticalCenter
        text: Updates.available ? String(Updates.count) : "?"
        color: root.contentColor
        font.family: Theme.monoFamily
        font.pixelSize: Theme.textMeta
        font.weight: Font.DemiBold
    }
}
