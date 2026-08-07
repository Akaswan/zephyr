import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Widgets

// The panel behind the clock: what day it is, what the month looks like, and what it is
// doing outside.
//
// Centre-aligned, because the clock is the centre pill and a sheet that drops out from
// under the thing you clicked is the whole point of the drop-panel geometry -- Hub hangs
// right off the status pill, Notifications right off its own, and this one has no reason
// to pick an edge it does not sit on.
//
// Two columns of the same shape the Hub uses, and content-sized rather than taking the
// fixed panel floor: a month grid and a three-day forecast are short, and a 550px sheet
// with 200px of nothing under it is the "chin" the Hub already opted out of.
DropPanel {
    panelId: "calendar"
    align: "center"
    panelHeight: 0

    content: ColumnLayout {
        id: content

        spacing: Theme.spaceCard

        // The Hub's rule: report the taller of the two real card stacks rather than the
        // layout's own implicit height, so the balancing spacer below does not become
        // panel height.
        readonly property real panelContentHeight: columns.y + Math.max(leftColumn.cardsBottom, rightColumn.cardsBottom)

        TimeCard {}

        RowLayout {
            id: columns

            Layout.fillWidth: true
            spacing: Theme.spaceCard

            // preferredWidth 1 on both is what splits the row evenly. fillWidth alone
            // distributes leftover space on top of differing implicit widths, and a
            // month grid is much wider than a forecast row.
            ColumnLayout {
                id: leftColumn

                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                spacing: Theme.spaceCard

                readonly property real cardsBottom: monthCard.y + monthCard.height

                MonthCard {
                    id: monthCard
                }

                Item {
                    Layout.fillHeight: true
                }
            }

            ColumnLayout {
                id: rightColumn

                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                spacing: Theme.spaceCard

                readonly property real cardsBottom: weatherCard.y + weatherCard.height

                WeatherCard {
                    id: weatherCard
                }

                Item {
                    Layout.fillHeight: true
                }
            }
        }
    }
}
