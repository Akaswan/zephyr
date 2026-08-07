import QtQuick
import Quickshell.Services.UPower
import qs.Config
import qs.Widgets

// Battery level for whatever wireless peripherals happen to be connected -- mouse,
// headphones, controller, keyboard.
//
// UPower already tracks these (HID++ receivers, Bluetooth Battery1) alongside the
// laptop's own battery, so this is just its device list filtered down to the peripheral
// types. Collapses away entirely when nothing wireless is connected, which on this
// machine is most of the time.
//
// A readout, so nothing to press -- but still a Control like every other pill. See
// Widgets/BarItem.qml for why the bar does not spend the Control/Well distinction here.
BarItem {
    id: root

    interactive: false
    collapsible: true
    expanded: root.peripherals.length > 0
    spacing: Theme.gapGroup

    readonly property var peripheralTypes: [UPowerDeviceType.Mouse, UPowerDeviceType.Keyboard, UPowerDeviceType.Touchpad, UPowerDeviceType.GamingInput, UPowerDeviceType.Headset, UPowerDeviceType.Headphones, UPowerDeviceType.Speakers, UPowerDeviceType.OtherAudio, UPowerDeviceType.Wearable, UPowerDeviceType.RemoteControl, UPowerDeviceType.BluetoothGeneric]

    readonly property var peripherals: (UPower.devices?.values ?? []).filter(d => d && d.ready && d.isPresent && root.peripheralTypes.includes(d.type) && d.percentage > 0)

    function iconFor(type): string {
        switch (type) {
        case UPowerDeviceType.Mouse:
        case UPowerDeviceType.Touchpad:
            return "mouse";
        case UPowerDeviceType.Keyboard:
            return "keyboard";
        case UPowerDeviceType.GamingInput:
            return "sports_esports";
        case UPowerDeviceType.Headset:
            return "headset_mic";
        case UPowerDeviceType.Headphones:
            return "headphones";
        case UPowerDeviceType.Speakers:
        case UPowerDeviceType.OtherAudio:
            return "speaker";
        case UPowerDeviceType.Wearable:
            return "watch";
        }
        return "bluetooth";
    }

    Repeater {
        model: root.peripherals

        delegate: Row {
            id: entry
            required property var modelData

            anchors.verticalCenter: parent.verticalCenter
            spacing: 3

            readonly property int pct: Math.round(entry.modelData.percentage * 100)
            readonly property bool low: entry.pct <= 15

            MaterialIcon {
                anchors.verticalCenter: parent.verticalCenter
                size: Theme.iconSize - 1
                name: root.iconFor(entry.modelData.type)
                color: entry.low ? Theme.bad : root.contentColor
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: entry.pct + "%"
                color: entry.low ? Theme.bad : root.contentColor
                font.family: Theme.monoFamily
                font.pixelSize: Theme.textMeta
            }
        }
    }
}
