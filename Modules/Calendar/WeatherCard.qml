import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Services
import qs.Widgets

// Current conditions, the three readings that qualify them, and three days ahead.
//
// Feels-like sits next to the temperature rather than in the stat grid below, because it
// is the same fact reported twice and separating them makes the reader compare two
// numbers in two places. Humidity, wind and UV are different facts, so they get the grid.
//
// The card is always present, even with nothing in it. A weather card that vanishes when
// the network is down leaves the panel's right column empty with no explanation, and the
// one thing a reader needs at that moment is the reason.
Card {
    id: root

    icon: "partly_cloudy_day"
    title: "WEATHER"

    headerContent: [
        IconButton {
            size: 22
            icon: Weather.loading ? "sync" : "refresh"
            available: Settings.weatherEnabled && !Weather.loading
            onClicked: Weather.refresh()
        }
    ]

    Text {
        Layout.fillWidth: true
        visible: Weather.hasData && Weather.place !== ""
        text: Weather.place
        color: Theme.fgDim
        font.family: Theme.fontFamily
        font.pixelSize: Theme.textMeta
        elide: Text.ElideRight
    }

    // ---- now -------------------------------------------------------------
    Well {
        visible: Weather.hasData

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.padControl

            MaterialIcon {
                Layout.alignment: Qt.AlignVCenter
                name: Weather.icon
                size: 34
                color: Theme.accent
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 2

                Text {
                    Layout.fillWidth: true
                    text: Weather.temperature + Weather.degrees
                    color: Theme.fg
                    font.family: Theme.monoFamily
                    font.pixelSize: Theme.textLarge
                    font.weight: Font.DemiBold
                }

                Text {
                    Layout.fillWidth: true
                    text: Weather.description
                    color: Theme.fg
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.textMeta
                    elide: Text.ElideRight
                }

                Text {
                    Layout.fillWidth: true
                    text: "Feels like " + Weather.feelsLike + Weather.degrees
                    color: Theme.fgDim
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.textMeta
                }
            }
        }
    }

    GridLayout {
        Layout.fillWidth: true
        visible: Weather.hasData
        columns: 3
        columnSpacing: Theme.gapGroup
        rowSpacing: Theme.gapGroup

        Stat {
            Layout.preferredWidth: 1
            icon: "humidity_percentage"
            label: "HUMIDITY"
            value: String(Weather.humidity)
            suffix: "%"
        }

        Stat {
            Layout.preferredWidth: 1
            icon: "air"
            label: "WIND"
            value: String(Weather.wind)
            suffix: Weather.windUnit
        }

        Stat {
            Layout.preferredWidth: 1
            icon: "wb_sunny"
            label: "UV"
            value: String(Weather.uvIndex)

            // The WHO scale, in the two places it starts to matter: 6 is "protection
            // required" and 8 is "extra protection". Same warm-then-hot device every
            // other reading in the shell uses, so a high UV reads the way a high
            // temperature does.
            valueColor: Theme.heat(Weather.uvIndex, 6, 8)
        }
    }

    // ---- ahead -----------------------------------------------------------
    GroupLabel {
        Layout.topMargin: Theme.gapTight
        visible: Weather.hasData && Weather.forecast.length > 0
        text: "Forecast"
    }

    Repeater {
        model: Weather.hasData ? Weather.forecast : []

        delegate: ListRow {
            id: day

            required property var modelData
            required property int index

            interactive: false
            filled: false
            last: day.index === Weather.forecast.length - 1

            icon: day.modelData.icon
            label: day.modelData.label
            sub: day.modelData.description

            trailing: [
                // Rain chance only when it is worth knowing. A "0%" on every dry day is a
                // column of zeroes that trains you to stop reading the one that isn't.
                Chip {
                    visible: day.modelData.rain >= 20
                    icon: "rainy"
                    label: day.modelData.rain + "%"
                },
                Text {
                    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                    text: day.modelData.high + "° / " + day.modelData.low + "°"
                    color: Theme.fg
                    font.family: Theme.monoFamily
                    font.pixelSize: Theme.textMeta
                    font.weight: Font.DemiBold
                }
            ]
        }
    }

    // ---- nothing to show --------------------------------------------------
    Note {
        visible: !Weather.hasData
        centered: true
        text: {
            if (!Settings.weatherEnabled)
                return "Weather is turned off in Settings → Bar.";
            if (Weather.error)
                return Weather.error;
            return Weather.loading ? "Fetching…" : "No weather yet.";
        }
    }
}
