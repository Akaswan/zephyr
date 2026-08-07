import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Config
import qs.Widgets

// A month at a time, with today marked and the two neighbouring months a click away.
//
// Six rows of seven, always, rather than the four-to-six a month actually needs. A grid
// that changes height as you page through it makes the whole panel jump under the cursor,
// and the panel is content-sized, so that jump would move the sheet's bottom edge too.
// The spare row costs one row of empty cells in a short month.
//
// Days outside the displayed month are drawn rather than blanked, at the dim tone. The
// blank version leaves the first and last weeks looking truncated, and "what weekday is
// the 1st" is easier to answer when the days before it are visible.
Card {
    id: root

    icon: "calendar_month"
    title: "CALENDAR"

    // Minutes, not seconds: the only thing this drives is which cell is today, and the
    // panel already has a second-precision clock in its header for the readout that
    // needs one.
    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    readonly property date today: clock.date

    // The month on display. Reset to today's every time the panel is built, which is
    // every time it opens -- DropPanel tears the subtree down on close, so paging three
    // months forward and dismissing does not leave the calendar there tomorrow.
    property int shownYear: root.today.getFullYear()
    property int shownMonth: root.today.getMonth()

    readonly property bool onToday: root.shownYear === root.today.getFullYear() && root.shownMonth === root.today.getMonth()

    // Day 0 of the next month is the last day of this one -- the standard trick, and the
    // only one that gets February right in a leap year without a table.
    readonly property int daysInMonth: new Date(root.shownYear, root.shownMonth + 1, 0).getDate()
    readonly property int firstWeekday: new Date(root.shownYear, root.shownMonth, 1).getDay()

    function step(months: int) {
        const d = new Date(root.shownYear, root.shownMonth + months, 1);
        root.shownYear = d.getFullYear();
        root.shownMonth = d.getMonth();
    }

    function goToday() {
        root.shownYear = root.today.getFullYear();
        root.shownMonth = root.today.getMonth();
    }

    headerContent: [
        IconButton {
            size: 22
            icon: "today"
            // Only once there is something to go back to. A "today" button on today is a
            // control that does nothing, which is worse than one that is not there.
            visible: !root.onToday
            onClicked: root.goToday()
        },
        IconButton {
            size: 22
            icon: "chevron_left"
            onClicked: root.step(-1)
        },
        IconButton {
            size: 22
            icon: "chevron_right"
            onClicked: root.step(1)
        }
    ]

    Text {
        Layout.fillWidth: true
        text: Qt.formatDate(new Date(root.shownYear, root.shownMonth, 1), "MMMM yyyy")
        color: Theme.fg
        font.family: Theme.fontFamily
        font.pixelSize: Theme.textLabel
        font.weight: Font.DemiBold
    }

    // The weekday header and the grid are one GridLayout rather than a Row above a Grid,
    // so the column widths cannot disagree: a separate header row would size its seven
    // labels off their own text and drift out of line with the numbers below.
    GridLayout {
        id: grid

        Layout.fillWidth: true
        columns: 7
        columnSpacing: 2
        rowSpacing: 2

        // Square cells, derived from the column width the panel actually gave this card
        // rather than fixed. Two reasons: a grid of squares is what a calendar looks
        // like, and at a fixed 22px the month came out barely half the height of the
        // weather card beside it, which left a visible hole under the left column.
        readonly property real cellSize: Math.max(20, (grid.width - grid.columnSpacing * 6) / 7)

        Repeater {
            model: ["S", "M", "T", "W", "T", "F", "S"]

            delegate: GroupLabel {
                required property var modelData

                Layout.fillWidth: true
                micro: true
                horizontalAlignment: Text.AlignHCenter
                text: modelData
            }
        }

        Repeater {
            // Six weeks from the Sunday on or before the 1st. Offsetting by the weekday
            // of the 1st is what puts each number under the right column heading.
            model: 42

            delegate: Item {
                id: cell

                required property int index

                readonly property date cellDate: new Date(root.shownYear, root.shownMonth, cell.index - root.firstWeekday + 1)
                readonly property bool inMonth: cell.cellDate.getMonth() === root.shownMonth
                readonly property bool isToday: cell.cellDate.getFullYear() === root.today.getFullYear()
                                             && cell.cellDate.getMonth() === root.today.getMonth()
                                             && cell.cellDate.getDate() === root.today.getDate()

                Layout.fillWidth: true
                Layout.preferredHeight: grid.cellSize

                // A tint, not a slab: DESIGN.md §2.6 spends solid accent in four places
                // and a calendar cell is not one of them. Surface resolves what "on"
                // looks like per style, so today is a bordered box in Architectural and a
                // glow in Atmospheric without this file knowing either.
                Surface {
                    id: mark

                    // Capped rather than filling the cell. `pill` makes this a circle, and
                    // a circle as wide as a square cell leaves 2px of gap to its
                    // neighbours -- close enough to read as a fill that overflowed.
                    anchors.centerIn: parent
                    width: Math.min(26, Math.min(parent.width, parent.height))
                    height: width

                    role: Surface.Role.Control
                    pill: true
                    chip: true
                    scalesOnPress: false
                    on: cell.isToday
                    visible: cell.isToday
                }

                Text {
                    anchors.centerIn: parent
                    text: cell.cellDate.getDate()
                    color: cell.isToday ? mark.contentColor : (cell.inMonth ? Theme.fg : Theme.alpha(Theme.fgDim, 0.45))
                    font.family: Theme.monoFamily
                    font.pixelSize: Theme.textMeta
                    font.weight: cell.isToday ? Font.DemiBold : Font.Normal
                }
            }
        }
    }
}
