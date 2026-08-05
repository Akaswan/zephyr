import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Services
import qs.Widgets

// The last thing you copied, always visible; everything before it one tap down, with a
// filter over it.
//
// Showing the most recent entry at rest is the point of the card -- it is the one you are
// most likely to want back, and it doubles as proof the watcher is alive without making you
// open anything.
//
// The same ClipHistory the launcher searches (SPEC §4.2): one store, two entry points, not
// a duplicate history.
Card {
    id: root

    icon: "content_paste"
    title: "CLIPBOARD"

    property bool expanded: false
    property string query: ""

    // Capped rather than scrolled. The Hub is a glance surface and a panel that grows to
    // fifty rows stops being one; the footer says what got cut so the cap is visible rather
    // than silent.
    readonly property int visibleLimit: 12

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

    // Unfilled, because this row sits on the card itself rather than inside the well below
    // it -- at row strength on a card surface the fill reads as a smudge.
    ListRow {
        visible: ClipHistory.items.length > 0
        filled: false
        last: true
        icon: "content_copy"
        label: ClipHistory.items.length ? ClipHistory.preview(ClipHistory.items[0].text) : ""
        sub: ClipHistory.items.length ? ClipHistory.describe(ClipHistory.items[0]) : ""
        onClicked: ClipHistory.copy(0)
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
