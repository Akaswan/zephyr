import QtQuick
import qs.Config
import qs.Services
import qs.Widgets

// The machine's own vitals, and the thing that opens the G14 panel: profile, CPU
// temperature, fan, battery.
//
// The battery is the one reading in the bar allowed to pull the eye, and it gets the
// accent when it goes critical rather than spending it on decoration. `on` at 15% and
// below is the only unprompted colour change in the resting bar.
BarItem {
    id: root

    required property var screen

    onClicked: Panels.toggle("g14", root.screen)

    readonly property var bat: G14.battery
    readonly property int capacity: root.bat.capacity ?? 0
    readonly property bool charging: root.bat.status === "Charging"
    readonly property bool critical: !root.charging && root.capacity > 0 && root.capacity <= 15

    on: root.critical || Panels.isOpen("g14")
    danger: root.critical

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
        name: root.profileIcon
        color: G14.platform.profile === "performance" ? Theme.warn : root.contentColor
    }

    // Temperature, coloured by the heat ramp -- the same one the G14 panel's thermal card
    // uses, so a CPU that reads orange in the bar reads orange in the panel and nobody has
    // to check whether the two figures disagree.
    Text {
        anchors.verticalCenter: parent.verticalCenter
        visible: G14.cpuTemp > 0
        text: G14.cpuTemp + "°"
        color: Theme.heat(G14.cpuTemp, 70, 85)
        font.family: Theme.monoFamily
        font.pixelSize: Theme.textMeta
        font.weight: Font.DemiBold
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
            color: Theme.fgDim
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: Math.round(G14.peakFanRpm / 100) / 10 + "k"
            color: Theme.fgDim
            font.family: Theme.monoFamily
            font.pixelSize: Theme.textMeta
        }
    }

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
        color: root.critical ? root.contentColor : (root.charging ? Theme.good : root.contentColor)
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
