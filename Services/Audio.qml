pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Mpris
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

    // ---- naming a stream -------------------------------------------------
    // A browser is one application with many players in it, and "Brave" four times over
    // is a mixer you cannot use. The tab has to be named, and PipeWire on its own will
    // not name it: Chromium-family browsers hand every audio stream the same generic
    // stream name, so `application.name` is "Brave" and `media.name` is a constant.
    //
    // So two sources, in this order:
    //
    //   1. PipeWire's own per-stream detail, when it is actually a detail. `media.title`
    //      first (players that set it set it properly), then `media.name` -- but only
    //      when it is not one of the placeholder names below, and not just the
    //      application's own name again.
    //   2. MPRIS. A browser registers one MPRIS player per media-playing tab, and its
    //      metadata carries the real title. This is the source that works for Brave.
    //
    // Pairing MPRIS players to PipeWire streams is a heuristic and is treated as one:
    // matched by application identity, and only used when the count on both sides
    // agrees, so a mismatch degrades to "no detail" rather than to a confidently wrong
    // title on the wrong slider.

    // Stream names that carry no information. Everything a Chromium-family browser, an
    // Electron app or a bare ALSA/Pulse client emits by default.
    readonly property var genericStreamNames: ["playback", "audio stream", "audiostream", "capture", "record", "recording", "output", "input", "stream", "alsa playback", "alsa capture", "simple-protocol-play"]

    function _prop(node, key): string {
        const v = (node?.properties ?? ({}))[key];
        return v === undefined || v === null ? "" : String(v);
    }

    // The application, not the stream: what every stream of one app shares.
    function appName(node): string {
        const props = node?.properties ?? ({});
        return props["application.name"] || node?.nickname || props["application.process.binary"] || root.describe(node);
    }

    function _isGeneric(name: string, app: string): bool {
        const n = name.trim().toLowerCase();
        if (n === "")
            return true;
        if (n === app.trim().toLowerCase())
            return true;
        return root.genericStreamNames.indexOf(n) >= 0;
    }

    // MPRIS players belonging to one application name, in a stable order so the pairing
    // below is deterministic between updates.
    function _playersFor(app: string): var {
        const key = app.trim().toLowerCase();
        if (key === "")
            return [];
        return (Mpris.players?.values ?? []).filter(p => {
            if (!p)
                return false;
            const candidates = [p.identity, p.desktopEntry, p.dbusName];
            return candidates.some(c => c && String(c).toLowerCase().indexOf(key) >= 0);
        }).slice().sort((a, b) => String(a.dbusName).localeCompare(String(b.dbusName)));
    }

    // Every stream of one application, in the same stable order. PipeWire ids are
    // monotonic, so this is creation order -- which is the order the MPRIS names sort
    // into for a browser too, both being per-tab and assigned as the tab starts playing.
    function _streamsFor(app: string): var {
        const key = app.trim().toLowerCase();
        return root.streams.filter(n => root.appName(n).trim().toLowerCase() === key).slice().sort((a, b) => (a.id ?? 0) - (b.id ?? 0));
    }

    // The distinguishing half of a stream's name, or "" when there is nothing honest to
    // put there.
    function streamDetail(node): string {
        const app = root.appName(node);

        const title = root._prop(node, "media.title");
        if (!root._isGeneric(title, app))
            return title;

        const media = root._prop(node, "media.name");
        if (!root._isGeneric(media, app))
            return media;

        // Nothing in PipeWire. Ask MPRIS, and only trust it when the two sides line up.
        const players = root._playersFor(app);
        if (players.length === 0)
            return "";

        const siblings = root._streamsFor(app);
        if (players.length === 1 && siblings.length <= 1)
            return players[0].trackTitle || "";
        if (players.length !== siblings.length)
            return "";

        const idx = siblings.findIndex(n => n === node);
        if (idx < 0)
            return "";
        return players[idx].trackTitle || "";
    }

    // One line, for callers with no room for two.
    function streamLabel(node): string {
        const app = root.appName(node);
        const detail = root.streamDetail(node);
        return detail === "" ? app : app + " — " + detail;
    }

    // Kept for callers that only ever wanted the application.
    function appLabel(node): string {
        return root.appName(node);
    }

    function setDefaultSink(node) {
        Pipewire.preferredDefaultAudioSink = node;
    }

    function setDefaultSource(node) {
        Pipewire.preferredDefaultAudioSource = node;
    }
}
