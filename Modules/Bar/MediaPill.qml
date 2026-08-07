import QtQuick
import Quickshell.Services.Mpris
import qs.Config
import qs.Services
import qs.Widgets

// Now playing: a live spectrum, the track, and transport. Collapses away entirely when
// nothing is playing.
//
// SPEC §4.1 wanted this in the centre slot where the old bar showed the focused window
// title. It ended up on the left instead, growing out of the workspaces pill, for a
// reason worth recording: a centred pill that changes width every time a track changes
// drags the clock sideways, and a clock that moves is a clock you have to look for.
//
// The pill used to be a Well on the grounds that it is a readout. It is a Control now,
// because it opens the media panel -- and a pill you can click that looks recessed is the
// Control/Well distinction pointing the wrong way, which DESIGN.md §1.1 treats as worse
// than either plane being slightly wrong on its own. The transport buttons inside it
// still carry their own Control treatment; BarItem's own MouseArea sits *under* the pill
// content so their presses reach them first.
BarItem {
    id: root

    required property var screen

    property var players: Mpris.players.values
    property MprisPlayer player: null

    onClicked: Panels.toggle("media", root.screen)
    on: Panels.isOpen("media")

    collapsible: true
    expanded: root.player !== null && !!root.player?.trackTitle
    spacing: Theme.gapGroup

    function pickPlayer() {
        const ps = root.players ?? [];
        for (const p of ps) {
            if (p && p.isPlaying) {
                root.player = p;
                return;
            }
        }
        root.player = ps.length ? ps[0] : null;
    }

    // Polled rather than bound: Mpris.players is a model whose *contents* change without
    // the list identity changing, and `isPlaying` on a player that was not the chosen one
    // is not something a binding on `player` would see.
    Timer {
        interval: 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.pickPlayer()
    }

    readonly property string trackLabel: {
        const title = root.player?.trackTitle ?? "";
        const artist = root.player?.trackArtist ?? "";
        return artist ? `${artist} — ${title}` : title;
    }

    // The label is held through the collapse. Clearing it the moment the player goes
    // away would snap the pill down to transport-width before the width animation had
    // anything left to animate.
    property string heldLabel: ""
    onTrackLabelChanged: if (root.trackLabel)
        root.heldLabel = root.trackLabel

    // ---- visualiser ----
    // cava only runs while this pill is actually showing bars -- see Services/Cava.qml
    // for why that is refcounted rather than always-on.
    onExpandedChanged: Cava.want(root, root.expanded)
    Component.onCompleted: Cava.want(root, root.expanded)
    Component.onDestruction: Cava.want(root, false)

    Row {
        anchors.verticalCenter: parent.verticalCenter
        spacing: 1
        visible: Cava.enabled

        Repeater {
            model: Cava.barCount

            delegate: Item {
                id: spectrumBar
                required property int index

                width: 1
                height: Theme.barItemHeight - 12

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    radius: width / 2
                    height: Math.max(2, (Cava.bars[spectrumBar.index] ?? 0) / 7 * parent.height)

                    // The pill's own content colour rather than a fixed accent: with the
                    // panel open this pill is `on`, and in Vitreous that means a solid
                    // accent fill -- accent bars on an accent pill are invisible bars.
                    color: Theme.primary

                    // Short, because this is the one thing in the shell that updates
                    // continuously and a long easing would smear it into a blur. Note
                    // that it is deliberately not inside any effect: DESIGN.md §8 rule 4
                    // -- nothing that updates per-frame sits in a live blur or glow.
                    Behavior on height {
                        NumberAnimation {
                            duration: 90
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }
        }
    }

    // ---- track ----
    Text {
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, 180)
        elide: Text.ElideRight

        text: root.heldLabel
        color: root.contentColor
        font.family: Theme.fontFamily
        font.pixelSize: Theme.textMeta
        font.weight: Font.DemiBold

        // A new track is a width change too, so it slides rather than snaps.
        Behavior on width {
            NumberAnimation {
                duration: Theme.animExpand
                easing.type: Easing.OutCubic
            }
        }
    }

    // ---- transport ----
    Row {
        anchors.verticalCenter: parent.verticalCenter
        spacing: 3

        IconButton {
            anchors.verticalCenter: parent.verticalCenter
            size: 20
            icon: "skip_previous"
            available: root.player?.canGoPrevious ?? false
            onClicked: root.player?.previous()
        }

        // The one transport control this pill is about, so it is the one that gets a
        // Control surface of its own rather than a bare glyph.
        IconButton {
            anchors.verticalCenter: parent.verticalCenter
            size: 22
            icon: root.player?.isPlaying ? "pause" : "play_arrow"
            filled: true
            on: true
            available: root.player?.canTogglePlaying ?? false
            onClicked: root.player?.togglePlaying()
        }

        IconButton {
            anchors.verticalCenter: parent.verticalCenter
            size: 20
            icon: "skip_next"
            available: root.player?.canGoNext ?? false
            onClicked: root.player?.next()
        }
    }
}
