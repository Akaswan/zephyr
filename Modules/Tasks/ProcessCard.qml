import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Services
import qs.Widgets

// The table, its filter, and the strip that acts on whatever is selected in it.
//
// Sorting lives in the column headers rather than in a control beside the filter,
// which is the one interaction everybody already knows for a table -- and it costs no
// width, on a card that has four columns and a search box competing for the same row.
Card {
    id: root

    icon: "list_alt"
    title: "PROCESSES"

    // The second press of Force quit is the confirmation. A modal over a modal to
    // confirm a SIGKILL would be heavier than the action deserves, and a chip that
    // has visibly changed into "Confirm" is unmissable in the place you are already
    // looking. End task is not gated the same way: SIGTERM is the signal a program is
    // allowed to save its work on, which is why it is the unguarded one.
    property bool confirmingForce: false

    Timer {
        id: forceWindow
        interval: 3000
        repeat: false
        onTriggered: root.confirmingForce = false
    }

    // ---- the table's model, and why it is not just `Tasks.rows` ----------------
    //
    // Handing a ListView a fresh JS array is a full model *reset*, and a reset sends
    // the view back to the top -- so every two-second sample threw away wherever you
    // had scrolled to, which on a four-hundred-row table means it cannot be scrolled
    // at all.
    //
    // So the rows are synced into a ListModel in place instead: overwrite what is
    // there, append what is new, drop the tail. `set()` on an existing index emits a
    // change rather than a reset, so the view never moves, the delegates are never
    // rebuilt (no icon reloading every tick), and a re-sort reads as the numbers
    // moving rather than as the list flickering.
    //
    // `dynamicRoles` because a row carries a `pids` array, and a plain ListModel
    // would flatten that into a nested ListModel on the way in. It has to be set
    // before the first insert, which is why it is declared here rather than switched
    // on later.
    ListModel {
        id: tableModel

        dynamicRoles: true
    }

    function syncModel(): void {
        const rows = Tasks.rows;
        const n = rows.length;
        for (let i = 0; i < n; i++) {
            if (i < tableModel.count)
                tableModel.set(i, {
                    rowData: rows[i]
                });
            else
                tableModel.append({
                    rowData: rows[i]
                });
        }
        if (tableModel.count > n)
            tableModel.remove(n, tableModel.count - n);
    }

    Component.onCompleted: root.syncModel()

    Connections {
        target: Tasks

        function onRowsChanged() {
            root.syncModel();
        }

        // Selecting something else must not leave a confirmation armed for it.
        function onSelectedKeyChanged() {
            root.confirmingForce = false;
            forceWindow.stop();
            if (Tasks.selectedIndex >= 0)
                table.positionViewAtIndex(Tasks.selectedIndex, ListView.Contain);
        }
    }

    // One column heading. Clicking sorts by it; clicking the one already sorted by
    // reverses it, which is what the arrow is there to report.
    //
    // The arrow sits *before* the label rather than after it, so that a right-aligned
    // heading's last character stays on the column's right edge whether or not it is
    // the active one -- an arrow on the trailing side would shunt the word out of
    // line with the digits under it every time the sort moved.
    component HeaderCell: Item {
        id: cell

        property string label: ""
        property string key: ""
        property bool trailing: true

        readonly property bool active: Tasks.sortKey === cell.key

        implicitHeight: 16

        Row {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: cell.trailing ? undefined : parent.left
            anchors.right: cell.trailing ? parent.right : undefined
            spacing: 1

            MaterialIcon {
                anchors.verticalCenter: parent.verticalCenter
                visible: cell.active
                name: Tasks.sortDesc ? "arrow_downward" : "arrow_upward"
                size: 11
                color: Theme.accent
            }

            GroupLabel {
                anchors.verticalCenter: parent.verticalCenter
                micro: true
                text: cell.label
                color: cell.active ? Theme.accent : (headerMa.containsMouse ? Theme.fg : Theme.fgDim)

                Behavior on color {
                    ColorAnimation {
                        duration: Theme.animState
                    }
                }
            }
        }

        MouseArea {
            id: headerMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: Tasks.sortBy(cell.key)
        }
    }

    headerContent: [
        Text {
            text: Tasks.rows.length + (Tasks.query.length ? " matching" : (Tasks.mode === "apps" ? " apps" : " processes"))
            color: Theme.fgDim
            font.family: Theme.fontFamily
            font.pixelSize: Theme.textMeta
        },
        Segmented {
            // Wide enough for the longer of the two labels at its own weight. A
            // Segmented sizes every option identically so the sliding pill travels
            // evenly, which means the narrow option cannot lend the wide one room.
            width: 200
            height: 24
            options: [
                {
                    label: "Apps",
                    value: "apps"
                },
                {
                    label: "All processes",
                    value: "all"
                }
            ]
            current: Tasks.mode
            onSelected: value => Tasks.mode = value
        }
    ]

    // The filter. Committed per keystroke, unlike the weather field on the Bar page:
    // this one filters an array already in memory, so there is no request to spare.
    Field {
        id: filter

        icon: "search"
        placeholder: "Filter by name, command or pid"

        onEdited: text => Tasks.query = text
        onCancelled: {
            if (filter.text.length) {
                filter.text = "";
                Tasks.query = "";
            } else {
                Panels.tasksOpen = false;
            }
        }

        Keys.onUpPressed: Tasks.move(-1)
        Keys.onDownPressed: Tasks.move(1)

        // No Panels.wantKeyboard, for the same reason the Settings fields skip it:
        // this window takes WlrKeyboardFocus.Exclusive for its whole lifetime, so
        // the claim list that arbitrates focus for the drop-panels has nothing to
        // say about it.
        Connections {
            target: Panels
            function onTasksOpenChanged() {
                if (!Panels.tasksOpen)
                    return;
                // This window is kept alive between opens, so Component.onCompleted
                // fires exactly once and would leave every open after the first
                // unfocused and still showing the last filter.
                filter.text = "";
                filter.input.forceActiveFocus();
            }
        }
    }

    // Built out of Surface rather than out of Widgets/Well, and that is deliberate:
    // Well anchors its inner column left/right/top only, so it sizes to its content
    // and a `Layout.fillHeight` inside one is silently ignored. A table has to take
    // the leftover height of the card, so it owns its own filling layout.
    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true

        Surface {
            anchors.fill: parent
            role: Surface.Role.Well
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Theme.padWell
            spacing: 4

            // The headings carry the row's own inset and the scroll gutter, which is
            // the whole of what keeps them over their columns: the cells they label
            // are in TaskRow.qml, and the only thing tying the two files together is
            // that both read the same tokens.
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: Theme.padWell
                Layout.rightMargin: Theme.padWell + Theme.taskScrollGutter
                spacing: Theme.gapGroup

                Item {
                    Layout.preferredWidth: Theme.taskIconSize
                }

                HeaderCell {
                    Layout.fillWidth: true
                    label: "Process"
                    key: "name"
                    trailing: false
                }

                HeaderCell {
                    Layout.preferredWidth: Theme.taskCpuColumn
                    label: "CPU"
                    key: "cpu"
                }

                HeaderCell {
                    Layout.preferredWidth: Theme.taskMemColumn
                    label: "Memory"
                    key: "mem"
                }

                HeaderCell {
                    Layout.preferredWidth: Theme.taskPidColumn
                    label: Tasks.mode === "apps" ? "Count" : "PID"
                    key: "pid"
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 1
                color: Theme.gauge
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                ListView {
                    id: table

                    anchors.fill: parent
                    anchors.rightMargin: Theme.taskScrollGutter
                    clip: true
                    spacing: 1
                    model: tableModel
                    boundsBehavior: Flickable.StopAtBounds

                    WheelBoost {
                        flick: table
                    }

                    // The role is named rather than taken as `modelData`, because the
                    // model below is a ListModel: Qt fills a delegate's required
                    // properties by role name, and TaskRow's own `entry` is bound from
                    // it explicitly so the two cannot drift.
                    delegate: TaskRow {
                        required property var rowData
                        required property int index

                        width: ListView.view.width
                        entry: rowData
                        selected: rowData.key === Tasks.selectedKey
                        last: index === tableModel.count - 1
                        cpuScale: Tasks.cpuScale

                        onClicked: Tasks.selectedKey = (Tasks.selectedKey === rowData.key) ? "" : rowData.key
                    }
                }

                // A scroll position, in the gutter the rows were inset out of. Four
                // hundred processes in the All view is far past what any list in this
                // shell shows, and without this there is nothing on screen that says
                // how far down it you are.
                Rectangle {
                    anchors.right: parent.right
                    width: 3
                    radius: width / 2
                    color: Theme.alpha(Theme.fgDim, 0.4)
                    antialiasing: true

                    visible: table.contentHeight > table.height + 1
                    y: table.visibleArea.yPosition * parent.height
                    height: Math.max(20, table.visibleArea.heightRatio * parent.height)
                }

                Text {
                    anchors.centerIn: parent
                    visible: tableModel.count === 0
                    text: Tasks.warming ? "sampling…" : (Tasks.query.length ? "Nothing matches “" + Tasks.query + "”" : "No processes")
                    color: Theme.fgDim
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.textMeta
                }
            }
        }
    }

    // The action strip. Always present rather than appearing with a selection: it is
    // the tallest thing in the card that could come and go, and a table that resized
    // itself every time you clicked a row would move the row you were aiming at.
    Item {
        Layout.fillWidth: true
        implicitHeight: strip.implicitHeight + Theme.padWell * 2

        Surface {
            anchors.fill: parent
            role: Surface.Role.Well
        }

        RowLayout {
            id: strip

            anchors.fill: parent
            anchors.margins: Theme.padWell
            spacing: Theme.gapGroup

            MaterialIcon {
                Layout.alignment: Qt.AlignVCenter
                name: Tasks.selected ? "terminal" : "touch_app"
                size: 14
                color: Theme.fgDim
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 1

                Text {
                    Layout.fillWidth: true
                    text: Tasks.selected ? Tasks.selected.name : "Nothing selected"
                    color: Tasks.selected ? Theme.fg : Theme.fgDim
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.textLabel
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                Text {
                    Layout.fillWidth: true
                    text: {
                        if (!Tasks.selected)
                            return "Pick a row to end it, or use ↑ ↓ from the filter.";
                        const sel = Tasks.selected;
                        const lead = sel.count > 1 ? sel.count + " processes · " : "pid " + sel.pids[0] + " · ";
                        return lead + sel.args;
                    }
                    color: Theme.fgDim
                    font.family: Theme.monoFamily
                    font.pixelSize: Theme.textMicro
                    elide: Text.ElideRight
                }
            }

            // The one accent-carrying control in the window, and it earns it: this is
            // what the window is for, and DESIGN.md §2.6's "primary is the one that
            // suggests what to do next" is exactly true here. Gated on a selection so
            // it lights up when there is something to end rather than sitting lit.
            Chip {
                Layout.alignment: Qt.AlignVCenter
                icon: "cancel"
                label: "End task"
                primary: Tasks.selected !== null
                available: Tasks.selected !== null
                onClicked: {
                    Tasks.endTask(Tasks.selected);
                    Tasks.selectedKey = "";
                }
            }

            Chip {
                Layout.alignment: Qt.AlignVCenter
                icon: root.confirmingForce ? "priority_high" : "dangerous"
                label: root.confirmingForce ? "Confirm" : "Force quit"
                danger: true
                available: Tasks.selected !== null
                onClicked: {
                    if (!root.confirmingForce) {
                        root.confirmingForce = true;
                        forceWindow.restart();
                        return;
                    }
                    forceWindow.stop();
                    root.confirmingForce = false;
                    Tasks.forceQuit(Tasks.selected);
                    Tasks.selectedKey = "";
                }
            }
        }
    }
}
