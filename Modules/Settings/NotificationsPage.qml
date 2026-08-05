import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Services
import qs.Widgets

// Do-not-disturb behaviour, popup timeouts by urgency, per-app rules, history retention. SPEC §4.3.
//
// The per-app rules list is built from apps that have actually sent something rather than from a
// fixed list, because there is no way to know in advance what will notify you -- and a rules page
// with nothing in it is a rules page you cannot use.
ColumnLayout {
    id: root

    Layout.fillWidth: true
    Layout.fillHeight: true
    spacing: Theme.spaceCard

    GroupLabel {
        text: "Do not disturb"
    }

    ListRow {
        icon: Notifs.dnd ? "notifications_paused" : "notifications_active"
        label: "Silence popups"
        sub: "History still records everything"
        on: Notifs.dnd
        filled: false
        onClicked: Notifs.toggleDnd()

        trailing: [
            Toggle {
                checked: Notifs.dnd
                onToggled: Notifs.toggleDnd()
            }
        ]
    }

    ListRow {
        icon: "priority_high"
        label: "Let critical through"
        sub: "DND's job is quiet, not blind"
        on: Settings.dndAllowCritical
        filled: false
        onClicked: Settings.set("dndAllowCritical", !Settings.dndAllowCritical)

        trailing: [
            Toggle {
                checked: Settings.dndAllowCritical
                onToggled: Settings.set("dndAllowCritical", !Settings.dndAllowCritical)
            }
        ]
    }

    // Suggest, not act. An external monitor is the "might be presenting" signal, and SPEC §4.3 asks
    // for the same offer-don't-act pattern GpuToggle established rather than a silent flip.
    ListRow {
        icon: "cast"
        label: "Offer DND when a monitor connects"
        sub: "A prompt, not an automatic switch"
        on: Settings.dndSuggestOnDock
        filled: false
        last: true
        onClicked: Settings.set("dndSuggestOnDock", !Settings.dndSuggestOnDock)

        trailing: [
            Toggle {
                checked: Settings.dndSuggestOnDock
                onToggled: Settings.set("dndSuggestOnDock", !Settings.dndSuggestOnDock)
            }
        ]
    }

    // ---- timeouts ----
    GroupLabel {
        Layout.topMargin: Theme.gapGroup
        text: "How long popups stay"
    }

    Repeater {
        model: [
            {
                key: "toastTimeoutLow",
                label: "Low urgency"
            },
            {
                key: "toastTimeoutNormal",
                label: "Normal"
            },
            {
                key: "toastTimeoutCritical",
                label: "Critical"
            }
        ]

        delegate: RowLayout {
            id: row
            required property var modelData

            Layout.fillWidth: true
            spacing: Theme.gapGroup

            readonly property int current: {
                switch (row.modelData.key) {
                case "toastTimeoutLow":
                    return Settings.toastTimeoutLow;
                case "toastTimeoutNormal":
                    return Settings.toastTimeoutNormal;
                }
                return Settings.toastTimeoutCritical;
            }

            GroupLabel {
                Layout.preferredWidth: 110
                Layout.fillWidth: false
                micro: true
                text: row.modelData.label
            }

            Segmented {
                Layout.fillWidth: true
                options: [
                    {
                        label: "3s",
                        value: 3000
                    },
                    {
                        label: "6s",
                        value: 6000
                    },
                    {
                        label: "10s",
                        value: 10000
                    },
                    {
                        label: "Until dismissed",
                        value: 0
                    }
                ]
                current: row.current
                onSelected: value => Settings.set(row.modelData.key, value)
            }
        }
    }

    Note {
        text: "A notification that sets its own timeout wins — the sender knows more about it than a default does."
    }

    // ---- per-app ----
    GroupLabel {
        Layout.topMargin: Theme.gapGroup
        text: "Per app"
    }

    Repeater {
        model: Notifs.apps

        delegate: RowLayout {
            id: app
            required property var modelData

            Layout.fillWidth: true
            spacing: Theme.gapGroup

            Text {
                Layout.fillWidth: true
                text: app.modelData.name
                color: Theme.fg
                font.family: Theme.fontFamily
                font.pixelSize: Theme.textLabel
                elide: Text.ElideRight
            }

            Text {
                text: app.modelData.count
                color: Theme.fgDim
                font.family: Theme.monoFamily
                font.pixelSize: Theme.textMicro
            }

            Segmented {
                Layout.preferredWidth: 210
                Layout.fillWidth: false
                options: [
                    {
                        label: "Allow",
                        value: "allow"
                    },
                    {
                        label: "Critical only",
                        value: "critical"
                    },
                    {
                        label: "Mute",
                        value: "mute"
                    }
                ]
                current: app.modelData.rule
                onSelected: value => Notifs.setAppRule(app.modelData.name, value)
            }
        }
    }

    Note {
        visible: Notifs.apps.length === 0
        centered: true
        text: "Nothing has notified yet — apps appear here once they do."
    }

    Item {
        Layout.fillHeight: true
    }

    // ---- retention ----
    ColumnLayout {
        Layout.fillWidth: true
        spacing: Theme.gapTight

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.gapTight

            GroupLabel {
                Layout.fillWidth: false
                micro: true
                text: "Keep"
            }

            Item {
                Layout.fillWidth: true
            }

            Text {
                text: Settings.notifRetention + " notifications"
                color: Theme.fg
                font.family: Theme.monoFamily
                font.pixelSize: Theme.textMeta
            }
        }

        Groove {
            showReadout: false
            icon: "history"
            from: 20
            to: 500
            step: 20
            value: Settings.notifRetention
            onUserChanged: v => Settings.set("notifRetention", Math.round(v))
        }
    }
}
