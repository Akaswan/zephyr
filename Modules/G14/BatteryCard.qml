import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Services
import qs.Widgets

// What the pack is doing, and the one thing worth changing about it: the charge limit.
//
// Everything above the groove is a readout, so it is a grid of Wells; the limit is a value
// you set, so it is a groove you drag. The note under it is not decoration -- a 73Wh pack
// with no upgrade path degrades fastest sitting at 100%, and the whole reason to expose this
// control is that the reason to use it is non-obvious (SPEC §4.5).
Card {
    id: root

    icon: "battery_full"
    title: "BATTERY"

    readonly property var bat: G14.battery
    readonly property bool charging: root.bat.status === "Charging"
    readonly property int capacity: root.bat.capacity ?? 0

    // Reported from asusd rather than from sysfs while a drag is in flight: sysfs lags the
    // write by a poll, and a groove that snaps back for three seconds reads as a control that
    // did not take.
    readonly property int limit: root.bat.charge_limit ?? G14.asusd.charge_limit ?? 100

    headerContent: Text {
        text: {
            if (root.charging)
                return "Charging";
            return root.bat.on_ac ? "On AC · " + (root.bat.status ?? "Idle") : "On battery";
        }
        color: root.charging ? Theme.good : Theme.fgDim
        font.family: Theme.fontFamily
        font.pixelSize: Theme.textMeta
    }

    GridLayout {
        Layout.fillWidth: true
        columns: 2
        columnSpacing: Theme.gapGroup
        rowSpacing: Theme.gapGroup

        // Low charge is the one reading here that inverts -- warn and bad sit at the *bottom*
        // of the range, not the top -- so it takes the heat thresholds against what is
        // missing rather than against the level.
        Stat {
            Layout.preferredWidth: 1
            icon: root.charging ? "battery_charging_full" : "battery_full"
            label: "CHARGE"
            value: String(root.capacity)
            suffix: "%"
            ratio: root.capacity / 100
            barColor: root.charging ? Theme.good : Theme.heat(100 - root.capacity, 75, 90)
            valueColor: root.charging ? Theme.fg : Theme.heat(100 - root.capacity, 75, 90)
        }

        Stat {
            Layout.preferredWidth: 1
            icon: "bolt"
            label: root.charging ? "CHARGE RATE" : "DRAW"
            value: (root.bat.watts ?? 0) > 0 ? root.bat.watts.toFixed(1) : "--"
            suffix: "W"
        }

        Stat {
            Layout.preferredWidth: 1
            icon: "ecg_heart"
            label: "HEALTH"
            value: root.bat.health_pct ? Math.round(root.bat.health_pct).toString() : "--"
            suffix: "%"
            ratio: root.bat.health_pct ? root.bat.health_pct / 100 : -1
            barColor: Theme.heat(100 - (root.bat.health_pct ?? 100), 20, 35)
        }

        Stat {
            Layout.preferredWidth: 1
            icon: "schedule"
            label: root.charging ? "TIME TO FULL" : "TIME LEFT"
            value: root.bat.hours_remaining ? root.bat.hours_remaining.toFixed(1) : "--"
            suffix: "h"
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: Theme.gapTight

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.gapTight

            GroupLabel {
                Layout.fillWidth: false
                text: "Charge limit"
            }

            Item {
                Layout.fillWidth: true
            }

            Text {
                text: (limitGroove.pressed ? Math.round(limitGroove.value) : root.limit) + "%"
                color: Theme.fg
                font.family: Theme.monoFamily
                font.pixelSize: Theme.textMeta
                font.weight: Font.DemiBold
            }
        }

        Groove {
            id: limitGroove

            showReadout: false
            icon: "battery_saver"
            from: 20
            to: 100
            value: root.limit
            available: G14.asusdAvailable
            onUserChanged: v => G14.setChargeLimit(v)
        }
    }
}
