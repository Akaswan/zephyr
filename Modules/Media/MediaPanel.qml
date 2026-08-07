import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Widgets

// The panel behind the media pill: art, the full track, a scrubber, and the transport
// controls that do not fit in 28px of bar.
//
// Left-aligned, because the media pill grows out of the workspaces pill on the left edge
// and a sheet that drops from the opposite side of the screen to the thing you clicked
// reads as a different surface entirely.
//
// Content-sized like the Hub rather than taking the fixed panel floor, and narrower than
// the shared panel width as well. This is one track and a row of buttons; the 680x550
// default was mostly empty sheet in both directions (Theme.mediaPanelWidth records why
// this is the one panel allowed to be a different size).
DropPanel {
    panelId: "media"
    align: "left"
    panelHeight: 0
    panelWidth: Theme.mediaPanelWidth

    content: ColumnLayout {
        id: content

        spacing: Theme.spaceCard

        readonly property real panelContentHeight: nowPlaying.y + nowPlaying.height

        NowPlayingCard {
            id: nowPlaying
        }
    }
}
