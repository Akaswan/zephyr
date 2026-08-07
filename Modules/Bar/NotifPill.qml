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
        // Unread is the one state in this pill that is not a malfunction -- it is
        // something waiting for you, the same relationship the workspace switch's
        // accent pill has to the workspace you're on. That is why it gets the primary
        // colour rather than the alert ladder; DND still overrides it, since a paused
        // pill should not also look like it wants attention.
        filled: Notifs.unread > 0
        color: Notifs.dnd ? Theme.warn : (Notifs.unread > 0 ? Theme.accent : root.contentColor)
    }

    Text {
        anchors.verticalCenter: parent.verticalCenter
        visible: Notifs.unread > 0
        text: Notifs.unread > 99 ? "99+" : String(Notifs.unread)
        color: Notifs.dnd ? Theme.warn : Theme.accent
        font.family: Theme.monoFamily
        font.pixelSize: Theme.textMeta
        font.weight: Font.DemiBold
    }
}
