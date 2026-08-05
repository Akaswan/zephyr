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
// Neither column is top-aligned and the last card in each takes fillHeight, so both end
// flush with the bottom of the panel. The two stacks are never the same natural height --
// the totals move as accordions open -- and the alternative is a ragged column with a
// strip of bare panel under it, which reads as a hole rather than as breathing room. The
// slack lands *inside* the last card, where it looks like padding.
DropPanel {
    panelId: "hub"

    content: ColumnLayout {
        spacing: Theme.spaceCard

        HeaderCard {}

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Theme.spaceCard

            // preferredWidth 1 on both is what makes them split the row evenly.
            // fillWidth alone distributes leftover space on top of differing implicit
            // widths, so the column with the longer network name would come out wider.
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                spacing: Theme.spaceCard

                ConnectivityCard {}
                AudioCard {}

                ClipboardCard {
                    Layout.fillHeight: true
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                spacing: Theme.spaceCard

                ScreenCard {}

                SystemCard {
                    Layout.fillHeight: true
                }
            }
        }
    }
}
