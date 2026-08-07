import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Config
import qs.Services
import qs.Widgets

// The panel's header: the time and date on the left, the current conditions on the right.
//
// Second precision here, unlike the bar clock, and the difference is deliberate rather
// than an inconsistency. The bar's argument against seconds is that it ticks forever on
// a surface nobody asked for; this one exists only while the panel is open, and
// DropPanel destroys its content subtree on close -- so the SystemClock is gone the frame
// the sheet retires. A panel you opened to look at the time is exactly where a second
// hand earns its wakeup.
//
// The time stays at textLarge rather than growing a display size for itself. DESIGN.md
// §2.4 is five type steps and never a sixth, and "the calendar panel wanted a big clock"
// is precisely the argument that ends with three sizes all meaning "a headline".
Card {
    id: root

    SystemClock {
        id: clock
        precision: SystemClock.Seconds
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.padControl

        Badge {
            Layout.alignment: Qt.AlignVCenter
            size: 40
            icon: "calendar_month"
            identity: true
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 2

            Text {
                Layout.fillWidth: true
                text: Qt.formatDateTime(clock.date, "h:mm:ss AP")
                color: Theme.fg
                font.family: Theme.monoFamily
                font.pixelSize: Theme.textLarge
                font.weight: Font.DemiBold
            }

            Text {
                Layout.fillWidth: true
                text: Qt.formatDate(clock.date, "dddd, d MMMM yyyy")
                color: Theme.fgDim
                font.family: Theme.fontFamily
                font.pixelSize: Theme.textMeta
                elide: Text.ElideRight
            }
        }

        // The same reading the bar pill carries, restated here so the panel answers on
        // its own terms rather than making you look back up at the pill you clicked.
        // Hidden entirely when there is nothing to say -- the weather card below already
        // owns the "no data" message, and two of them is one too many.
        RowLayout {
            Layout.alignment: Qt.AlignVCenter
            visible: Weather.hasData
            spacing: Theme.gapTight

            MaterialIcon {
                Layout.alignment: Qt.AlignVCenter
                name: Weather.icon
                size: 26
                color: Theme.accent
            }

            ColumnLayout {
                Layout.alignment: Qt.AlignVCenter
                spacing: 2

                Text {
                    Layout.alignment: Qt.AlignRight
                    text: Weather.temperature + Weather.degrees
                    color: Theme.fg
                    font.family: Theme.monoFamily
                    font.pixelSize: Theme.textLarge
                    font.weight: Font.DemiBold
                }

                Text {
                    Layout.alignment: Qt.AlignRight
                    text: Weather.description
                    color: Theme.fgDim
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.textMeta
                }
            }
        }
    }
}
