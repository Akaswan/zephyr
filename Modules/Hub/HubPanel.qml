import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Services
import qs.Widgets

// The control centre, behind the clock.
//
// Two columns, not one. A single 340px stack got tall enough that the bottom of it sat
// below the middle of the screen, which made a glance surface feel like a page you scroll
// -- and half of these cards are short. It is also the reason notifications got their own
// panel (SPEC §4.3) instead of becoming a third card here: a timeline with filtering and
// per-app rules would have pushed this straight back into being a page.
//
// Cards keep their natural height and both stacks are pinned to their top edges. The
// bottom spacers give the two columns equal height at rest without turning that slack into
// stretched cards. The Hub opts out of DropPanel's fixed-height floor, so its shell ends
// with the same panel inset below the cards as it has on the other three sides.
DropPanel {
    panelId: "hub"
    panelHeight: 0

    content: ColumnLayout {
        id: content

        spacing: Theme.spaceCard

        // ColumnLayout's implicit height includes any space a bottom spacer receives.
        // Report the lower of the two real card stacks instead, so DropPanel ends with
        // precisely its normal panel inset below the cards.
        readonly property real panelContentHeight: columns.y + Math.max(leftColumn.cardsBottom,
                                                                         rightColumn.cardsBottom)

        HeaderCard {}

        RowLayout {
            id: columns

            Layout.fillWidth: true
            spacing: Theme.spaceCard

            // preferredWidth 1 on both is what makes them split the row evenly.
            // fillWidth alone distributes leftover space on top of differing implicit
            // widths, so the column with the longer network name would come out wider.
            ColumnLayout {
                id: leftColumn

                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                spacing: Theme.spaceCard

                readonly property real cardsBottom: clipboardCard.y + clipboardCard.height

                ConnectivityCard {}
                AudioCard {}

                ClipboardCard {
                    id: clipboardCard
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

                readonly property real cardsBottom: systemCard.y + systemCard.height

                ScreenCard {}

                SystemCard {
                    id: systemCard
                }

                Item {
                    Layout.fillHeight: true
                }
            }
        }
    }
}
