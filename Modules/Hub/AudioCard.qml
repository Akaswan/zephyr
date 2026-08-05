import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Services
import qs.Widgets

// Output and input on one card. The two grooves are what you actually reach for, so they
// stay at rest; routing and the per-app mixer are one tap down because you change those
// rarely and they need the room.
//
// The active output device is named in the header rather than hidden inside the panel.
// "Which headphones am I on" is a glance question -- and on this machine specifically it is
// the answer to "why did the volume slider do nothing", because the default sink swaps to a
// Bluetooth headset whenever one connects.
Card {
    id: root

    icon: "graphic_eq"
    title: "AUDIO"

    property bool expanded: false

    // The OSD is suppressed while this card is open: dragging the groove here should not
    // also throw an OSD over the panel you are dragging it in.
    Component.onCompleted: Osd.suppressed = true
    Component.onDestruction: Osd.suppressed = false

    headerContent: [
        Text {
            width: Math.min(implicitWidth, 150)
            text: Audio.deviceName
            color: Theme.fgDim
            font.family: Theme.fontFamily
            font.pixelSize: Theme.textMeta
            elide: Text.ElideRight
        },
        IconButton {
            size: 22
            icon: "tune"
            on: root.expanded
            onClicked: root.expanded = !root.expanded
        }
    ]

    Groove {
        id: volGroove

        icon: Audio.icon
        iconInteractive: true
        iconOn: Audio.muted
        from: 0
        to: 100
        step: 1

        onIconTapped: Audio.toggleMute()
        onUserChanged: v => Audio.setVolume(v / 100)

        // Rounded to even so the readout does not jitter between two values while PipeWire
        // settles on the exact float it stored. `when: !pressed` is what stops the binding
        // fighting the drag.
        Binding {
            target: volGroove
            property: "value"
            value: Math.round((Audio.volume * 100) / 2) * 2
            when: !volGroove.pressed
        }
    }

    Groove {
        id: micGroove

        icon: Audio.micMuted ? "mic_off" : "mic"
        iconInteractive: true
        iconOn: Audio.micMuted
        from: 0
        to: 100
        step: 1

        onIconTapped: Audio.toggleMicMute()
        onUserChanged: v => Audio.setMicVolume(v / 100)

        Binding {
            target: micGroove
            property: "value"
            value: Math.round((Audio.micVolume * 100) / 2) * 2
            when: !micGroove.pressed
        }
    }

    Expander {
        expanded: root.expanded
        sourceComponent: AudioRouting {}
    }
}
