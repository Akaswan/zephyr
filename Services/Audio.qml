pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

// A thin layer over PipeWire's default sink and source: the stepping and naming
// logic that would otherwise be copied into the bar, the Hub's sliders, the OSD
// and a keybind handler, all of which need the same three things.
//
// Deliberately does not hold volume state of its own. PipeWire is the truth, and
// a cached copy here would be a second answer to "what is the volume" that
// disagrees the moment something outside the shell changes it -- which on this
// machine happens routinely, because the default sink swaps to a Bluetooth headset
// whenever one connects.
Singleton {
    id: root

    readonly property PwNode sink: Pipewire.defaultAudioSink
    readonly property PwNode source: Pipewire.defaultAudioSource

    PwObjectTracker {
        objects: [root.sink, root.source]
    }

    readonly property real volume: root.sink?.audio?.volume ?? 0
    readonly property bool muted: root.sink?.audio?.muted ?? false
    readonly property real micVolume: root.source?.audio?.volume ?? 0
    readonly property bool micMuted: root.source?.audio?.muted ?? false

    readonly property int percent: Math.round(root.volume * 100)

    // What the slider is actually attached to right now. Worth naming rather than
    // assuming it is "the speakers": the slider moving nothing because the sink is
    // a headset is a real confusion on this machine, and the fix is to say which
    // device you are adjusting rather than to pretend there is only one.
    readonly property string deviceName: root.describe(root.sink)
    readonly property string micName: root.describe(root.source)

    function describe(node): string {
        if (!node)
            return "None";
        return node.nickname || node.description || node.name || "Unknown";
    }

    readonly property string icon: {
        if (root.muted)
            return "volume_off";
        if (root.volume <= 0)
            return "volume_mute";
        if (root.volume < 0.34)
            return "volume_down";
        return "volume_up";
    }

    // ---- writes ----------------------------------------------------------
    // Every setter unmutes first. A volume keybind that raises the level while
    // still muted reads as a broken keybind, since nothing happens.
    function setVolume(v: real) {
        if (!root.sink?.audio)
            return;
        root.sink.audio.muted = false;
        root.sink.audio.volume = Math.max(0, Math.min(1, v));
    }

    function step(delta: real) {
        root.setVolume(root.volume + delta);
    }

    function toggleMute() {
        if (root.sink?.audio)
            root.sink.audio.muted = !root.sink.audio.muted;
    }

    function setMicVolume(v: real) {
        if (!root.source?.audio)
            return;
        root.source.audio.muted = false;
        root.source.audio.volume = Math.max(0, Math.min(1, v));
    }

    function toggleMicMute() {
        if (root.source?.audio)
            root.source.audio.muted = !root.source.audio.muted;
    }

    // ---- routing ---------------------------------------------------------
    // The filters come straight from what PipeWire calls things: a device is a node
    // that is not a stream, an app playing audio is a stream that feeds a sink.
    // Monitor nodes fall out of both because they carry no audio role.
    readonly property var sinks: (Pipewire.nodes?.values ?? []).filter(n => n && n.audio && n.isSink && !n.isStream)
    readonly property var sources: (Pipewire.nodes?.values ?? []).filter(n => n && n.audio && !n.isSink && !n.isStream)
    readonly property var streams: (Pipewire.nodes?.values ?? []).filter(n => n && n.audio && n.isSink && n.isStream)

    function appLabel(node): string {
        const props = node?.properties ?? ({});
        return props["application.name"] || props["media.name"] || root.describe(node);
    }

    function setDefaultSink(node) {
        Pipewire.preferredDefaultAudioSink = node;
    }

    function setDefaultSource(node) {
        Pipewire.preferredDefaultAudioSource = node;
    }
}
