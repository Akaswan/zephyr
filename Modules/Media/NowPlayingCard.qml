import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import Quickshell.Services.Mpris
import qs.Config
import qs.Services
import qs.Widgets

// Everything the bar pill has no room for: album art, the album name, a scrubbable
// position, shuffle and repeat, and a way to pick between players when more than one is
// running.
//
// The player choice is the panel's own, not the pill's. The pill picks whatever is
// playing because it has one line and has to guess; here the reader can say, and that
// choice has to survive the next second's poll -- so `chosen` is a held id that the
// derived `player` falls back off, rather than an index into a list whose order changes.
Card {
    id: root

    icon: "music_note"
    title: "NOW PLAYING"

    // Tighter than the default card rhythm. Five stacked blocks -- track, spectrum,
    // position, transport, volume -- at the between-cards spacing added up to more air
    // than content on a panel this narrow.
    spacing: Theme.gapGroup

    property var players: Mpris.players.values

    // A dbus name rather than the player object: Mpris hands out new wrappers as clients
    // come and go, so an object held across a restart of the same app is a dead reference
    // while the name is still the thing the reader picked.
    property string chosen: ""

    readonly property MprisPlayer player: {
        const ps = root.players ?? [];
        if (root.chosen) {
            const held = ps.find(p => p && p.dbusName === root.chosen);
            if (held)
                return held;
        }
        return ps.find(p => p && p.isPlaying) ?? ps[0] ?? null;
    }

    readonly property bool hasPlayer: root.player !== null

    readonly property real length: root.player?.lengthSupported ? (root.player?.length ?? 0) : 0
    readonly property bool seekable: root.hasPlayer && (root.player?.canSeek ?? false) && root.length > 0

    // Quickshell only refreshes `position` when something emits positionChanged, so a
    // scrubber left to itself sits still while the track plays. One second is the right
    // grain -- the readout is mm:ss -- and the timer stops dead when nothing is playing,
    // which on this panel is most of the time it is open.
    Timer {
        interval: 1000
        repeat: true
        running: root.player?.isPlaying ?? false
        onTriggered: root.player?.positionChanged()
    }

    // Hours only when there are hours. A podcast or a two-hour video would otherwise read
    // "89:21", which is a duration nobody parses on the first look; a three-minute track
    // does not need a leading "0:" to prove it is short.
    function clock(seconds: real): string {
        if (!(seconds > 0))
            return "0:00";
        const total = Math.floor(seconds);
        const h = Math.floor(total / 3600);
        const m = Math.floor(total / 60) % 60;
        const s = total % 60;
        const ss = (s < 10 ? "0" : "") + s;
        return h > 0 ? h + ":" + (m < 10 ? "0" : "") + m + ":" + ss : m + ":" + ss;
    }

    // ---- the track --------------------------------------------------------
    RowLayout {
        Layout.fillWidth: true
        visible: root.hasPlayer
        spacing: Theme.padControl

        // ClippingRectangle rather than `clip: true`: plain clipping ignores radius, so
        // square art corners would poke out of the rounded frame (DESIGN.md §9).
        ClippingRectangle {
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: 60
            Layout.preferredHeight: 60
            // The size-class radius *times the style's scale*, which is what Surface
            // itself computes -- a frame that skipped the multiplier would sit visibly
            // squarer than the Well behind it in Atmospheric.
            radius: Theme.radiusFor(Surface.Role.Control) * Style.t.radiusScale
            color: "transparent"
            antialiasing: true

            // The empty state, under the art rather than instead of it: a track with no
            // artwork still gets a frame the right size, so the row below it does not
            // move when the next track has one.
            Surface {
                anchors.fill: parent
                role: Surface.Role.Well
            }

            MaterialIcon {
                anchors.centerIn: parent
                visible: art.status !== Image.Ready
                name: "album"
                size: 24
                color: Theme.fgDim
            }

            Image {
                id: art

                anchors.fill: parent
                // String() rather than the bare optional chain: `undefined` reaching a
                // url property is an implicit conversion Qt warns about on every track
                // change with no art.
                source: String(root.player?.trackArtUrl ?? "")
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: true

                // Downscaled to what is actually drawn. Cover art arrives at whatever the
                // service felt like -- Brave hands over 1000px JPEGs -- and holding that
                // at full size for a 60px frame is the kind of quiet cost DESIGN.md §8
                // is about.
                sourceSize.width: 120
                sourceSize.height: 120
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 3

            Text {
                Layout.fillWidth: true
                text: root.player?.trackTitle ?? ""
                color: Theme.fg
                font.family: Theme.fontFamily
                font.pixelSize: Theme.textLarge
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                visible: text !== ""
                text: root.player?.trackArtist ?? ""
                color: Theme.fg
                font.family: Theme.fontFamily
                font.pixelSize: Theme.textLabel
                elide: Text.ElideRight
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.gapTight

                Text {
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: root.player?.trackAlbum ?? ""
                    color: Theme.fgDim
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.textMeta
                    elide: Text.ElideRight
                }

                Dot {
                    Layout.alignment: Qt.AlignVCenter
                    visible: (root.player?.trackAlbum ?? "") !== ""
                    tint: Theme.fgDim
                }

                Text {
                    Layout.alignment: Qt.AlignVCenter
                    text: root.player?.identity ?? ""
                    color: Theme.fgDim
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.textMeta
                }
            }
        }
    }

    // ---- spectrum ---------------------------------------------------------
    // Between the track and the scrubber, which is where it belongs: both of those are
    // about where you are in the track, and the band is about what the track is doing
    // right now. It holds its height whether or not anything is audible, so the transport
    // row underneath does not shift when a track pauses.
    Spectrum {
        active: root.hasPlayer
        visible: root.hasPlayer
    }

    // ---- position ---------------------------------------------------------
    RowLayout {
        id: positionRow

        Layout.fillWidth: true
        visible: root.seekable
        spacing: Theme.gapTight

        // Wide enough for the format actually in use. Fixed rather than implicit so the
        // groove between them does not resize every time the seconds tick past a digit
        // boundary -- the mono family stops that within a format, this stops it between.
        readonly property int stampWidth: root.length >= 3600 ? 54 : 38

        Text {
            Layout.preferredWidth: positionRow.stampWidth
            text: root.clock(scrubber.value)
            color: Theme.fgDim
            font.family: Theme.monoFamily
            font.pixelSize: Theme.textMeta
        }

        Groove {
            id: scrubber

            Layout.fillWidth: true
            from: 0
            to: root.length
            step: 0
            showReadout: false
            available: root.seekable

            // Groove assigns its own `value` while dragging, which kills any binding put
            // on it -- the quirk StylePage hit first. Pushing the position in from
            // outside is what keeps the knob following the track after the first drag.
            readonly property real livePosition: root.player?.position ?? 0
            onLivePositionChanged: if (!scrubber.pressed)
                scrubber.value = scrubber.livePosition

            onUserChanged: v => {
                if (root.player)
                    root.player.position = v;
            }
        }

        Text {
            Layout.preferredWidth: positionRow.stampWidth
            horizontalAlignment: Text.AlignRight
            text: root.clock(root.length)
            color: Theme.fgDim
            font.family: Theme.monoFamily
            font.pixelSize: Theme.textMeta
        }
    }

    // ---- transport --------------------------------------------------------
    RowLayout {
        Layout.fillWidth: true
        visible: root.hasPlayer
        spacing: Theme.gapGroup

        IconButton {
            size: 24
            icon: "shuffle"
            on: root.player?.shuffle ?? false
            available: root.player?.shuffleSupported ?? false
            onClicked: if (root.player)
                root.player.shuffle = !root.player.shuffle
        }

        Item {
            Layout.fillWidth: true
        }

        IconButton {
            size: 28
            icon: "skip_previous"
            filled: true
            available: root.player?.canGoPrevious ?? false
            onClicked: root.player?.previous()
        }

        IconButton {
            size: 34
            icon: root.player?.isPlaying ? "pause" : "play_arrow"
            filled: true
            on: true
            available: root.player?.canTogglePlaying ?? false
            onClicked: root.player?.togglePlaying()
        }

        IconButton {
            size: 28
            icon: "skip_next"
            filled: true
            available: root.player?.canGoNext ?? false
            onClicked: root.player?.next()
        }

        Item {
            Layout.fillWidth: true
        }

        // Three states on one button rather than two buttons, because MPRIS has three and
        // splitting them would make "repeat this track" a combination the reader has to
        // work out from two indicators.
        IconButton {
            size: 24
            icon: (root.player?.loopState ?? MprisLoopState.None) === MprisLoopState.Track ? "repeat_one" : "repeat"
            on: (root.player?.loopState ?? MprisLoopState.None) !== MprisLoopState.None
            available: root.player?.loopSupported ?? false
            onClicked: {
                if (!root.player)
                    return;
                switch (root.player.loopState) {
                case MprisLoopState.None:
                    root.player.loopState = MprisLoopState.Playlist;
                    break;
                case MprisLoopState.Playlist:
                    root.player.loopState = MprisLoopState.Track;
                    break;
                default:
                    root.player.loopState = MprisLoopState.None;
                }
            }
        }
    }

    // ---- the player's own volume -------------------------------------------
    // This player's level, not the system's -- the status pill's scroll wheel already
    // owns that one, and the reason to open this panel is usually that one tab is louder
    // than everything else rather than that the machine is.
    Groove {
        id: volume

        visible: root.hasPlayer && (root.player?.volumeSupported ?? false)
        icon: "volume_up"
        from: 0
        to: 1
        step: 0
        readout: Math.round(volume.value * 100) + "%"

        // Same Groove quirk as the scrubber: the widget assigns its own value on drag, so
        // the player's level has to be pushed back in rather than bound.
        readonly property real liveVolume: root.player?.volume ?? 0
        onLiveVolumeChanged: if (!volume.pressed)
            volume.value = volume.liveVolume

        onUserChanged: v => {
            if (root.player)
                root.player.volume = v;
        }
    }

    // ---- which player ------------------------------------------------------
    // Only once there is a choice to make. One player and this is a list of one, which is
    // a control that cannot do anything.
    Well {
        visible: (root.players?.length ?? 0) > 1

        GroupLabel {
            micro: true
            text: "Players"
        }

        Repeater {
            model: root.players

            delegate: ListRow {
                id: entry

                required property var modelData
                required property int index

                readonly property bool active: root.player === entry.modelData

                icon: entry.modelData?.isPlaying ? "graphic_eq" : "music_note"
                label: entry.modelData?.identity ?? "Player"
                sub: entry.modelData?.trackTitle ?? "Nothing playing"
                on: entry.active
                last: entry.index === (root.players?.length ?? 0) - 1

                onClicked: root.chosen = entry.modelData?.dbusName ?? ""
            }
        }
    }

    // ---- nothing playing ---------------------------------------------------
    Note {
        visible: !root.hasPlayer
        centered: true
        text: "Nothing is playing."
    }
}
