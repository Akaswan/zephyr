pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Mpris

// Which media player a media key means, and the four things a media key does.
//
// This exists because the media keys used to be DMS's (`dms ipc call mpris playPause`
// and friends, from dms/binds.kdl) and Zephyr had no answer of its own -- so removing
// DMS would have taken play/pause with it. SPEC §4.6's rule for the OSD applies here
// too: the shell already holds this state, so a keybind should ask the shell rather than
// a second process.
//
// "Which player" is the whole of the interesting part. A browser with three tabs open
// plus a music player is four MPRIS clients, and a media key has to pick one without
// asking:
//
//   1. the one that is playing -- if exactly one is, it is unambiguously the one meant
//   2. otherwise the one that was last playing, remembered by dbus name
//   3. otherwise the first that can be controlled at all
//
// Deliberately independent of Modules/Media/NowPlayingCard.qml, which lets the *reader*
// choose a player and must keep whatever they chose. A keybind has no reader and no
// panel open; conflating the two would mean a media key silently retargeting the card,
// or the card's selection deciding what a key does an hour later.
Singleton {
    id: root

    readonly property var players: (Mpris.players?.values ?? []).filter(p => p)

    // Held as a dbus name, not an object: Mpris hands out a fresh wrapper when a client
    // restarts, so an object kept across that is a dead reference while the name still
    // identifies the thing.
    property string lastPlaying: ""

    readonly property var playing: root.players.filter(p => p.playbackState === MprisPlaybackState.Playing)

    readonly property MprisPlayer active: {
        if (root.playing.length === 1)
            return root.playing[0];
        if (root.playing.length > 1) {
            // More than one at once: prefer the remembered one, so hammering play/pause
            // does not walk across players.
            const held = root.playing.find(p => p.dbusName === root.lastPlaying);
            return held ?? root.playing[0];
        }
        const held = root.players.find(p => p.dbusName === root.lastPlaying);
        return held ?? (root.players.length ? root.players[0] : null);
    }

    // Recorded on every change rather than at the moment a key is pressed, because by
    // then the thing worth remembering has usually already stopped.
    onPlayingChanged: if (root.playing.length)
        root.lastPlaying = root.playing[0].dbusName

    readonly property bool available: root.active !== null

    function playPause() {
        const p = root.active;
        if (!p)
            return;
        if (p.canTogglePlaying)
            p.togglePlaying();
    }

    function next() {
        const p = root.active;
        if (p && p.canGoNext)
            p.next();
    }

    function previous() {
        const p = root.active;
        if (p && p.canGoPrevious)
            p.previous();
    }

    function stop() {
        const p = root.active;
        if (p && p.canPause)
            p.pause();
    }
}
