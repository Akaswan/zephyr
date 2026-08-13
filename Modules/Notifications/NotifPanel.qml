import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Services
import qs.Widgets

// The notification panel: timeline on the left, do-not-disturb and per-app rules on the right.
//
// Its own surface rather than a Hub card, and SPEC §4.3 gives the reason: the Hub is already
// two full columns, and a third card's worth of history list plus filtering plus per-app rules
// is what would push a glance surface into being a page you scroll. Same geometry as the Hub
// and the G14 panel, so moving between the three does not slide the sheet around.
DropPanel {
    panelId: "notifications"

    content: ColumnLayout {
        spacing: Theme.spaceCard

        Card {
            icon: "notifications"
            title: "NOTIFICATIONS"

            headerContent: [
                Text {
                    visible: Notifs.history.length > 0
                    text: Notifs.history.length + (Notifs.unread > 0 ? " · " + Notifs.unread + " unread" : "")
                    color: Theme.fgDim
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.textMeta
                },
                Chip {
                    visible: Notifs.unread > 0
                    label: "Mark read"
                    onClicked: Notifs.markAllRead()
                },
                IconButton {
                    size: 22
                    icon: "delete_sweep"
                    danger: true
                    available: Notifs.history.length > 0
                    onClicked: Notifs.clearHistory()
                }
            ]

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.gapGroup

                Tile {
                    Layout.preferredWidth: 1
                    icon: Notifs.dnd ? "notifications_paused" : "notifications_active"
                    label: "Do not disturb"
                    value: Notifs.dnd ? (Settings.dndAllowCritical ? "On, critical allowed" : "On, everything silenced") : "Off"
                    on: Notifs.dnd
                    onClicked: Notifs.toggleDnd()
                }

                Tile {
                    Layout.preferredWidth: 1
                    icon: "priority_high"
                    label: "Let critical through"
                    value: Settings.dndAllowCritical ? "Yes" : "No"
                    on: Settings.dndAllowCritical
                    available: Notifs.dnd
                    onClicked: Settings.set("dndAllowCritical", !Settings.dndAllowCritical)
                }

                Tile {
                    Layout.preferredWidth: 1
                    icon: "tune"
                    label: "Rules"
                    value: Object.keys(Settings.notifAppRules).length + " set"
                    onClicked: {
                        Panels.openSettings("notifications");
                        Panels.close();
                    }
                }
            }
        }

        Card {
            Layout.fillHeight: true
            icon: "history"
            title: "HISTORY"

            // Scrolled rather than capped, unlike every other list in the shell. A timeline is
            // the one surface where "show me what I missed" genuinely means all of it, and the
            // panel is a destination for that rather than a glance -- which is also why it is
            // not a Hub card.
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                implicitHeight: 300

                Well {
                    anchors.fill: parent
                    pad: 4

                    ListView {
                        id: historyList

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        implicitHeight: 280

                        clip: true

                        WheelBoost {
                            flick: historyList
                        }

                        spacing: 2
                        model: Notifs.history
                        boundsBehavior: Flickable.StopAtBounds

                        delegate: NotifRow {
                            required property var modelData

                            width: ListView.view.width
                            entry: modelData
                        }
                    }
                }

                Note {
                    anchors.centerIn: parent
                    visible: Notifs.history.length === 0
                    centered: true
                    text: "Nothing yet"
                }
            }
        }
    }
}
