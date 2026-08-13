import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Services
import qs.Widgets

// Recent copies fill the card at rest; the full history adds a filter and removal controls.
//
// Showing only the newest entry left a large, inert void below it even though the same
// history already has useful nearby entries.
//
// The same ClipHistory the launcher searches (SPEC §4.2): one store, two entry points, not
// a duplicate history.
Card {
    id: root

    icon: "content_paste"
    title: "CLIPBOARD"

    // Starts expanded when the Hub was opened *for* the clipboard -- the Mod+V keybind,
    // which used to open a DMS window of its own. The card is destroyed on panel close
    // (DropPanel builds its content on open), so this is read once at construction and
    // does not need clearing.
    property bool expanded: Panels.hubIntent === "clipboard"
    property string query: ""

    // Capped rather than scrolled. The Hub is a glance surface and a panel that grows to
    // fifty rows stops being one; the footer says what got cut so the cap is visible rather
    // than silent.
    readonly property int visibleLimit: 12

    // A stable two-row baseline keeps the card from resizing whenever another Hub card
    // opens. It also closely matches the space this card receives in the panel at rest.
    readonly property int compactLimit: 2

    readonly property var filtered: {
        const q = root.query.toLowerCase();
        const out = [];
        const items = ClipHistory.items;
        for (let i = 0; i < items.length; i++) {
            if (!q.length || String(items[i].text).toLowerCase().indexOf(q) >= 0)
                out.push({
                    index: i,
                    entry: items[i]
                });
        }
        return out;
    }

    headerContent: [
        Text {
            visible: ClipHistory.items.length > 0
            text: ClipHistory.items.length
            color: Theme.fgDim
            font.family: Theme.monoFamily
            font.pixelSize: Theme.textMeta
        },
        IconButton {
            size: 22
            icon: "history"
            on: root.expanded
            onClicked: root.expanded = !root.expanded
        }
    ]

    // This invisible row is the height reference for the compact list below. It stays out
    // of Card's layout while keeping the row calculation tied to ListRow's real metrics.
    ListRow {
        id: recentRowMetric
        visible: false
        icon: "content_copy"
        label: "Recent clipboard item"
        sub: "Copied just now"
    }

    // At rest this card holds two recent entries. That gives its reserved panel space
    // useful content while keeping its compact height independent of other cards. A longer
    // history remains reachable through the history button, keeping the Hub a glance surface.
    ListView {
        id: recentList

        Layout.fillWidth: true
        Layout.preferredHeight: recentRowMetric.implicitHeight * root.compactLimit
        visible: !root.expanded && ClipHistory.items.length > 0
        clip: true
        interactive: false
        model: ClipHistory.items.slice(0, root.compactLimit)

        delegate: ListRow {
            id: recentClipRow
            required property var modelData
            required property int index

            width: recentList.width
            height: implicitHeight
            filled: false
            icon: "content_copy"
            label: ClipHistory.preview(recentClipRow.modelData.text)
            sub: ClipHistory.describe(recentClipRow.modelData)
            on: recentClipRow.index === 0
            last: recentClipRow.index === recentList.count - 1
            onClicked: ClipHistory.copy(recentClipRow.index)
        }
    }

    // Suppressed while the history is open, which says the same thing one well lower down.
    // Two copies of one message on one card makes the reader check whether they disagree.
    Note {
        visible: ClipHistory.items.length === 0 && !root.expanded
        text: "Nothing copied yet"
    }

    Expander {
        expanded: root.expanded

        sourceComponent: ColumnLayout {
            spacing: 5

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.gapTight

                Field {
                    id: search

                    icon: "search"
                    placeholder: "Filter"
                    onEdited: text => root.query = text
                    onCancelled: {
                        search.text = "";
                        root.query = "";
                    }

                    // This field only exists while the card is expanded, so its lifetime is
                    // exactly the window in which the panel needs keyboard focus.
                    Component.onCompleted: Panels.wantKeyboard(search, true)
                    Component.onDestruction: Panels.wantKeyboard(search, false)
                }

                IconButton {
                    size: 26
                    icon: "delete_sweep"
                    danger: true
                    onClicked: ClipHistory.clear()
                }
            }

            Repeater {
                model: root.filtered.slice(0, root.visibleLimit)

                delegate: ListRow {
                    id: clipRow
                    required property var modelData
                    required property int index

                    icon: "content_copy"
                    label: ClipHistory.preview(clipRow.modelData.entry.text)
                    sub: ClipHistory.describe(clipRow.modelData.entry)
                    on: clipRow.modelData.index === 0
                    last: clipRow.index === Math.min(root.filtered.length, root.visibleLimit) - 1
                    onClicked: ClipHistory.copy(clipRow.modelData.index)

                    trailing: [
                        IconButton {
                            size: 20
                            icon: "close"
                            danger: true
                            onClicked: ClipHistory.remove(clipRow.modelData.index)
                        }
                    ]
                }
            }

            Note {
                visible: root.filtered.length === 0
                centered: true
                text: root.query.length ? "No match" : "Nothing copied yet"
            }

            Note {
                visible: root.filtered.length > root.visibleLimit
                text: "+" + (root.filtered.length - root.visibleLimit) + " more — filter to narrow"
            }
        }
    }
}
