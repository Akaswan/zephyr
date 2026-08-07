import QtQuick
import qs.Config
import qs.Services
import qs.Widgets

// The machine's own vitals, and the thing that opens the G14 panel: profile, CPU
// temperature, fan, battery.
//
// Everything in here is the pill's own content colour until a reading leaves its
// ordinary range -- see Theme.batteryAlert / Theme.cpuTemperatureAlert for why the bar
// takes the neutral-at-normal ladder and the G14 panel keeps the full one.
BarItem {
    id: root

    required property var screen

    onClicked: Panels.toggle("g14", root.screen)

    readonly property var bat: G14.battery
    readonly property int capacity: root.bat.capacity ?? 0
    readonly property bool charging: root.bat.status === "Charging"
    // Mains is a transport in exactly the way the network link in StatusPill is, so it
    // gets the primary colour on the same grounds: it says what is carrying the machine
    // right now. It covers charging *and* plugged-in-but-holding, which on this laptop is
    // most of the day -- the charge limit means "Charging" is a brief state and "on AC at
    // 85%" is the normal one, and those two are the same fact for this readout. On battery
    // the glyph falls back to the neutral-at-normal alert ladder, so a real problem still
    // has somewhere to show.
    readonly property color batteryColor: (root.charging || Mode.onAc) ? Theme.accent : Theme.batteryAlert(root.capacity, root.contentColor)
    // Both live gauges rather than alerts: they take the full ladder, so they sit in the
    // primary colour while the machine is idle and travel up through yellow, orange and
    // red as it works. These are the only two readings in the bar that move by themselves
    // all day, which is exactly what makes the travel worth watching -- and it is the same
    // ladder the G14 panel shows, so the pill and the panel can never disagree.
    readonly property color temperatureColor: Theme.cpuTemperatureColor(G14.cpuTemp)
    readonly property color fanColor: Theme.fanColor(G14.peakFanRpm)

    on: Panels.isOpen("g14")

    readonly property string profileIcon: {
        switch (G14.platform.profile) {
        case "quiet":
            return "bedtime";
        case "performance":
            return "local_fire_department";
        }
        return "balance";
    }

    MaterialIcon {
        anchors.verticalCenter: parent.verticalCenter
        size: Theme.iconSize
        // The primary colour, whichever profile is live. The glyph is the pill's subject --
        // it names the mode the whole machine is running in, and it changes only when you
        // change it -- so it reads as the pill's identity rather than as one more reading.
        // It is the one thing in here that is *not* a hue on a scale: the two gauges beside
        // it own that job, and they start from this same colour when the machine is idle.
        name: root.profileIcon
        color: Theme.accent
    }

    Dot {
        anchors.verticalCenter: parent.verticalCenter
        tint: root.contentColor
    }

    // A compact temperature readout rather than a bare number: the thermometer is
    // legible at a glance, and both it and the value share the heat colour.
    Row {
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.barReadoutGap
        visible: G14.cpuTemp > 0

        MaterialIcon {
            anchors.verticalCenter: parent.verticalCenter
            name: "thermostat"
            size: Theme.iconSize
            color: root.temperatureColor
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: G14.cpuTemp + "°"
            color: root.temperatureColor
            font.family: Theme.monoFamily
            font.pixelSize: Theme.textMeta
            font.weight: Font.DemiBold

            // MaterialIcon crossfades its own colour, so the number has to as well or the
            // glyph and the value it belongs to change hue at visibly different times.
            Behavior on color {
                ColorAnimation {
                    duration: Theme.animState
                }
            }
        }
    }

    // Only once a fan is actually turning. On this machine at Quiet on battery they are
    // usually stopped, and "0 rpm" is a reading nobody needs to see all day.
    Row {
        anchors.verticalCenter: parent.verticalCenter
        spacing: 3
        visible: G14.peakFanRpm > 0

        MaterialIcon {
            anchors.verticalCenter: parent.verticalCenter
            size: Theme.iconSize - 1
            name: "mode_fan"
            color: root.fanColor
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: Math.round(G14.peakFanRpm / 100) / 10 + "k"
            color: root.fanColor
            font.family: Theme.monoFamily
            font.pixelSize: Theme.textMeta

            Behavior on color {
                ColorAnimation {
                    duration: Theme.animState
                }
            }
        }
    }

    Row {
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.barReadoutGap

        MaterialIcon {
            anchors.verticalCenter: parent.verticalCenter
            size: Theme.iconSize
            name: {
                if (root.charging)
                    return "battery_charging_full";
                if (root.capacity >= 90)
                    return "battery_full";
                if (root.capacity >= 60)
                    return "battery_5_bar";
                if (root.capacity >= 35)
                    return "battery_3_bar";
                if (root.capacity >= 15)
                    return "battery_2_bar";
                return "battery_alert";
            }
            color: root.batteryColor
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.capacity + "%"
            color: root.contentColor
            font.family: Theme.monoFamily
            font.pixelSize: Theme.textMeta
            font.weight: Font.DemiBold
        }
    }
}
