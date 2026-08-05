import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Pipewire
import qs.Config
import qs.Services
import qs.Widgets

// Pick a different output or input, and set each app's volume independently.
ColumnLayout {
    id: root

    Layout.fillWidth: true
    spacing: Theme.gapGroup

    // Without a tracker the node properties this panel reads stay unpopulated -- PipeWire
    // only streams details for objects something has asked for.
    PwObjectTracker {
        objects: Audio.sinks.concat(Audio.sources).concat(Audio.streams)
    }

    GroupLabel {
        Layout.topMargin: 2
        text: "Output"
    }

    Repeater {
        model: Audio.sinks

        delegate: ListRow {
            required property var modelData
            required property int index

            icon: "speaker"
            label: Audio.describe(modelData)
            on: modelData === Audio.sink
            last: index === Audio.sinks.length - 1
            onClicked: Audio.setDefaultSink(modelData)

            trailing: [
                MaterialIcon {
                    visible: modelData === Audio.sink
                    name: "check_circle"
                    size: 14
                    filled: true
                    color: Theme.accent
                }
            ]
        }
    }

    GroupLabel {
        Layout.topMargin: 2
        text: "Input"
    }

    Repeater {
        model: Audio.sources

        delegate: ListRow {
            required property var modelData
            required property int index

            icon: "mic"
            label: Audio.describe(modelData)
            on: modelData === Audio.source
            last: index === Audio.sources.length - 1
            onClicked: Audio.setDefaultSource(modelData)

            trailing: [
                MaterialIcon {
                    visible: modelData === Audio.source
                    name: "check_circle"
                    size: 14
                    filled: true
                    color: Theme.accent
                }
            ]
        }
    }

    GroupLabel {
        Layout.topMargin: 2
        visible: Audio.streams.length > 0
        text: "Apps"
    }

    Repeater {
        model: Audio.streams

        delegate: ColumnLayout {
            id: stream
            required property var modelData

            Layout.fillWidth: true
            spacing: 2

            Text {
                Layout.fillWidth: true
                Layout.leftMargin: 2
                text: Audio.appLabel(stream.modelData)
                color: Theme.fg
                font.family: Theme.fontFamily
                font.pixelSize: Theme.textMeta
                elide: Text.ElideRight
            }

            Groove {
                id: appGroove

                // PipeWire stores per-stream volume as a cubic-ish gain, so a linear
                // slider spends most of its travel in the bottom of the audible range.
                // The exponent flattens that out; 0.3 is what makes the middle of the
                // groove sound like the middle.
                readonly property real curveExponent: 0.3

                icon: stream.modelData?.audio?.muted ? "volume_off" : "volume_up"
                iconInteractive: true
                iconOn: stream.modelData?.audio?.muted ?? false
                from: 0
                to: 100
                step: 1

                onIconTapped: if (stream.modelData?.audio)
                    stream.modelData.audio.muted = !stream.modelData.audio.muted

                onUserChanged: v => {
                    if (stream.modelData?.audio) {
                        stream.modelData.audio.muted = false;
                        stream.modelData.audio.volume = Math.pow(v / 100, appGroove.curveExponent);
                    }
                }

                Binding {
                    target: appGroove
                    property: "value"
                    value: {
                        const lin = stream.modelData?.audio?.volume ?? 0;
                        return Math.round(Math.pow(lin, 1 / appGroove.curveExponent) * 100 / 2) * 2;
                    }
                    when: !appGroove.pressed
                }
            }
        }
    }

    Note {
        visible: Audio.streams.length === 0
        text: "Nothing playing"
    }
}
