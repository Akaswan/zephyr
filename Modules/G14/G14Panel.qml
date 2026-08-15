import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Services
import qs.Widgets

// The machine's own panel: what the hardware is doing and what you can tell it to do.
//
// Same two-column shape and same geometry as the Hub, deliberately -- DESIGN.md §8 and SPEC
// §4.3 both say a difference in panel size reads as broken, so moving between the two does
// not slide the sheet around under the cursor. Only the contents change.
DropPanel {
    panelId: "g14"

    content: ColumnLayout {
        spacing: Theme.spaceCard

        MachineCard {}

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Theme.spaceCard

            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                spacing: Theme.spaceCard

                ThermalCard {}

                FanCard {
                    Layout.fillHeight: true
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                spacing: Theme.spaceCard

                BatteryCard {}

                DisplayCard {}

                LightingCard {
                    Layout.fillHeight: true
                }
            }
        }
    }
}
