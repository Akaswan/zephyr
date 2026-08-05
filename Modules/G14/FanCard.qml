import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Services
import qs.Widgets

// One readout per fan, and the curve editor behind them.
//
// sysfs exposes no maximum RPM for any of these, so the gauge is drawn against the highest
// reading this session has seen -- which makes it "how hard is it working compared to how
// hard it has worked" rather than a percentage of anything absolute. Said plainly in the
// footnote, since a bar with an invented ceiling is otherwise just a lie with a gradient.
Card {
    id: root

    icon: "mode_fan"
    title: "FANS"

    property bool curvesExpanded: false

    readonly property var fans: [
        {
            id: "cpu_fan",
            label: "CPU FAN"
        },
        {
            id: "gpu_fan",
            label: "GPU FAN"
        },
        {
            id: "mid_fan",
            label: "MID FAN"
        }
    ]

    property var peakSeen: ({})

    // Reassigned rather than mutated in place: writing into a `var` object fires no change
    // signal, so every gauge bound to it would only catch up the next time some *other*
    // reading happened to move.
    function trackPeak(id: string, rpm: int) {
        if (!rpm || (root.peakSeen[id] ?? 0) >= rpm)
            return;
        const next = Object.assign({}, root.peakSeen);
        next[id] = rpm;
        root.peakSeen = next;
    }

    headerContent: [
        Text {
            visible: G14.peakFanRpm > 0
            text: G14.peakFanRpm + " rpm peak"
            color: Theme.fgDim
            font.family: Theme.monoFamily
            font.pixelSize: Theme.textMeta
        },
        IconButton {
            size: 22
            icon: "show_chart"
            on: root.curvesExpanded
            onClicked: root.curvesExpanded = !root.curvesExpanded
        }
    ]

    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.gapGroup

        Repeater {
            model: root.fans

            delegate: Stat {
                id: fan
                required property var modelData

                readonly property int rpm: (G14.fans[fan.modelData.id]?.rpm) ?? 0

                // A floor of 7000 so a fan that has only ever idled does not show a full bar
                // at 400rpm -- the first reading of the session would otherwise define the
                // ceiling and make everything look maxed out.
                readonly property int peak: (root.peakSeen[fan.modelData.id] ?? 0) < 7000 ? 7000 : root.peakSeen[fan.modelData.id]

                onRpmChanged: root.trackPeak(fan.modelData.id, fan.rpm)
                Component.onCompleted: root.trackPeak(fan.modelData.id, fan.rpm)

                Layout.preferredWidth: 1
                icon: "mode_fan"
                label: fan.modelData.label
                value: fan.rpm > 0 ? String(fan.rpm) : "off"
                suffix: fan.rpm > 0 ? "rpm" : ""
                ratio: fan.peak > 0 ? fan.rpm / fan.peak : 0
                barColor: Theme.heat(fan.peak > 0 ? (fan.rpm / fan.peak) * 100 : 0, 65, 90)
            }
        }
    }

    Expander {
        expanded: root.curvesExpanded
        sourceComponent: FanCurveEditor {}
    }
}
