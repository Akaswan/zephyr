import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Mpris
import qs.Config
import qs.Widgets

// Transport for the lock screen. Its own file rather than reusing the bar's MediaPill, because
// the bar's version is a bar pill -- collapsible, 28px tall, with a spectrum in it -- and none of
// that is what a lock screen wants.
//
// Exposed as `player` so the caller can hide the whole block when nothing is playing rather than
// showing an empty control.
Item {
    id: root

    property var players: Mpris.players.values
    readonly property var player: (root.players ?? []).find(p => p && p.isPlaying) ?? (root.players ?? [])[0] ?? null

    Layout.fillWidth: true
    implicitHeight: 52

    // A Card, not a Well: this is one section inside the lock panel, which is what a Card is
    // for, and the transport buttons sitting on it are Controls that have to come toward you.
    // As a Well it was also the only surface on the old lock screen with a role at all, floating
    // on the scrim with no panel under it -- in Atmospheric that put a recessed plane directly on
    // the wallpaper, which is the "reads as a hole" failure CLAUDE.md warns about.
    Surface {
        anchors.fill: parent
        role: Surface.Role.Card
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Theme.padControl
        anchors.rightMargin: Theme.padControl
        spacing: Theme.gapGroup

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1

            Text {
                Layout.fillWidth: true
                text: root.player?.trackTitle ?? ""
                color: Theme.fg
                font.family: Theme.fontFamily
                font.pixelSize: Theme.textLabel
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                text: root.player?.trackArtist ?? ""
                color: Theme.fgDim
                font.family: Theme.fontFamily
                font.pixelSize: Theme.textMeta
                elide: Text.ElideRight
            }
        }

        IconButton {
            size: 26
            icon: "skip_previous"
            available: root.player?.canGoPrevious ?? false
            onClicked: root.player?.previous()
        }

        IconButton {
            size: 30
            icon: root.player?.isPlaying ? "pause" : "play_arrow"
            filled: true
            on: true
            available: root.player?.canTogglePlaying ?? false
            onClicked: root.player?.togglePlaying()
        }

        IconButton {
            size: 26
            icon: "skip_next"
            available: root.player?.canGoNext ?? false
            onClicked: root.player?.next()
        }
    }
}
