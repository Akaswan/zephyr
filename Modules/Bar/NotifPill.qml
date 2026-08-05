import QtQuick
import qs.Config
import qs.Services
import qs.Widgets

// The bell that opens the notification panel, with an unread count.
//
// SPEC §4.3 gives notifications their own panel rather than a Hub card, and this is the
// entry point. It shows a count rather than a dot: "three things happened" and "something
// happened" are different amounts of information for the same width.
BarItem {
    id: root

    required property var screen

    onClicked: Panels.toggle("notifications", root.screen)
    onRightClicked: Notifs.toggleDnd()

    on: Panels.isOpen("notifications")

    MaterialIcon {
        anchors.verticalCenter: parent.verticalCenter
        size: Theme.iconSize
        name: {
            if (Notifs.dnd)
                return "notifications_paused";
            return Notifs.unread > 0 ? "notifications_active" : "notifications";
        }
        filled: Notifs.unread > 0
        color: {
            if (Notifs.dnd)
                return Theme.warn;
            return Notifs.unread > 0 ? Theme.accent : root.contentColor;
        }
    }

    Text {
        anchors.verticalCenter: parent.verticalCenter
        visible: Notifs.unread > 0
        text: Notifs.unread > 99 ? "99+" : String(Notifs.unread)
        color: Theme.accent
        font.family: Theme.monoFamily
        font.pixelSize: Theme.textMeta
        font.weight: Font.DemiBold
    }
}
