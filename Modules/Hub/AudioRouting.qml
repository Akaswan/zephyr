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

            readonly property string detail: Audio.streamDetail(stream.modelData)

            Layout.fillWidth: true
            spacing: 2

            // Application and stream on one line, the application at full weight and the
            // stream dim after the shell's separator dot. Two lines was the alternative
            // and it doubles the height of a mixer that can easily hold six rows.
            //
            // The dim half is what makes this usable with a browser open: every Brave tab
            // used to render as the word "Brave", so the only way to find the right
            // slider was to drag one and listen. `Audio.streamDetail` returns "" when it
            // has nothing true to say, and the row then collapses back to just the
            // application name rather than inventing something.
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 2
                spacing: Theme.gapTight

                Text {
                    // Capped rather than filled: the application name is the shorter and
                    // less informative half, so when the row is tight the tab title is
                    // what should survive.
                    Layout.maximumWidth: stream.width * 0.45
                    text: Audio.appName(stream.modelData)
                    color: Theme.fg
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.textMeta
                    elide: Text.ElideRight
                }

                Dot {
                    Layout.alignment: Qt.AlignVCenter
                    visible: stream.detail !== ""
                }

                Text {
                    Layout.fillWidth: true
                    visible: stream.detail !== ""
                    text: stream.detail
                    color: Theme.fgDim
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.textMeta
                    elide: Text.ElideRight
                }

                Item {
                    Layout.fillWidth: stream.detail === ""
                }
            }

            Groove {
                id: appGroove

                // PipeWire stores per-stream volume as a cubic-ish gain, so a linear
                // slider spends most of its travel in the bottom of the audible range.
                // The exponent flattens that out; 0.3 is what makes the middle of the
                // groove sound like the middle.
                readonly property real curveExponent: .3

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
