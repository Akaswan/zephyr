import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import qs.Config
import qs.Services
import qs.Widgets

// One readout per fan with its own speed trace, and the curve editor behind them.
//
// sysfs exposes no maximum RPM for any of these, so each trace is drawn against a
// ceiling this session has actually observed. It answers "how hard is it working
// compared to how hard it has worked", rather than against an invented absolute.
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
    // signal, so every trace bound to it would only catch up the next time some *other*
    // reading happened to move.
    function trackPeak(id: string, rpm: int) {
        if (!rpm || (root.peakSeen[id] ?? 0) >= rpm)
            return;
        const next = Object.assign({}, root.peakSeen);
        next[id] = rpm;
        root.peakSeen = next;
    }

    function peakFor(id: string): int {
        const history = G14.fanHistory[id] ?? [];
        return Math.max(0, root.peakSeen[id] ?? 0, ...history);
    }

    // The top of the plot, rounded to a whole thousand so the quarter gridlines land on
    // round numbers, and chosen so the highest reading seen sits around two thirds of the
    // way up. That headroom is the difference between a trace you can read the shape of and
    // a line pressed flat against the top edge reading as "maxed out" -- the plot is only
    // about forty pixels tall, so a peak at 80% leaves no room for the next spike to show.
    //
    // The floor keeps a fan that has only ever idled from filling the plot at 400rpm -- the
    // first reading of the session would otherwise define the ceiling -- but it is
    // deliberately low enough that an idling fan still draws a visible trace rather than a
    // line pinned to the baseline.
    function ceilingFor(id: string): int {
        return Math.max(3000, Math.ceil(root.peakFor(id) / 0.7 / 1000) * 1000);
    }

    // One fan: label and current reading on the left, its own history filling the rest of
    // the row.
    //
    // Stacked full width rather than three plots side by side. Sixty samples across a third
    // of a card is three pixels each, which reads as texture rather than as a line -- and a
    // fan trace is only worth drawing if its *shape* is legible.
    component FanRow: Item {
        id: fan

        property string label: ""
        property int currentRpm: 0
        property int peakRpm: 0
        property int ceiling: 3000
        property var samples: []
        property color traceColor: Theme.accent

        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: Theme.fanRowMinimumHeight
        implicitHeight: Theme.fanRowMinimumHeight

        Surface {
            anchors.fill: parent
            role: Surface.Role.Well
        }

        RowLayout {
            anchors.fill: parent
            anchors.margins: Theme.padWell
            spacing: Theme.gapGroup

            // Fixed width, not content width: three fans whose traces started at three
            // different x positions would read as three unrelated charts.
            ColumnLayout {
                Layout.alignment: Qt.AlignVCenter
                Layout.preferredWidth: Theme.fanReadoutWidth
                Layout.maximumWidth: Theme.fanReadoutWidth
                spacing: 1

                GroupLabel {
                    micro: true
                    text: fan.label
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 3

                    Text {
                        Layout.alignment: Qt.AlignBottom
                        text: fan.currentRpm > 0 ? String(fan.currentRpm) : "off"
                        color: fan.currentRpm > 0 ? Theme.fg : Theme.fgDim
                        font.family: Theme.monoFamily
                        font.pixelSize: Theme.textLarge
                        font.weight: Font.DemiBold

                        Behavior on color {
                            ColorAnimation {
                                duration: Theme.animState
                            }
                        }
                    }

                    Text {
                        Layout.alignment: Qt.AlignBottom
                        Layout.bottomMargin: 1
                        visible: fan.currentRpm > 0
                        text: "rpm"
                        color: Theme.fgDim
                        font.family: Theme.monoFamily
                        font.pixelSize: Theme.textMeta
                    }

                    Item {
                        Layout.fillWidth: true
                    }
                }

                // The one number that makes the plot's scale readable without labelling
                // every gridline: the ceiling is the next whole thousand above this.
                Text {
                    Layout.fillWidth: true
                    visible: fan.peakRpm > 0
                    text: "peak " + fan.peakRpm
                    color: Theme.fgDim
                    font.family: Theme.monoFamily
                    font.pixelSize: Theme.textMicro
                    elide: Text.ElideRight
                }
            }

            // The trace. RPM rises upward, samples run oldest to newest left to right, so
            // the newest reading is always the marked point at the right edge.
            Item {
                id: plot

                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: Theme.fanTraceMinimumHeight

                // The newest sample carries a marker, so the plot stops half a marker short
                // of the right edge rather than drawing it half outside the well. The
                // vertical inset is half a stroke, for the same reason.
                readonly property real edge: Theme.fanTraceDotSize / 2
                readonly property real plotWidth: Math.max(1, plot.width - plot.edge)
                readonly property real plotTop: Theme.fanTraceThickness / 2
                readonly property real plotHeight: Math.max(1, plot.height - Theme.fanTraceThickness)

                readonly property int lastRpm: fan.samples.length ? fan.samples[fan.samples.length - 1] : 0

                function xAt(index: int): real {
                    return plot.plotWidth * index / Math.max(1, fan.samples.length - 1);
                }

                function yAt(rpm: real): real {
                    const ratio = Math.max(0, Math.min(1, rpm / Math.max(1, fan.ceiling)));
                    return plot.plotTop + plot.plotHeight * (1 - ratio);
                }

                readonly property var linePoints: {
                    const count = fan.samples.length;
                    if (count === 0)
                        return [];
                    // A single sample is still a reading. Drawn flat across the plot rather
                    // than not at all, because a stroke needs two points to exist.
                    if (count === 1) {
                        const only = plot.yAt(fan.samples[0]);
                        return [Qt.point(0, only), Qt.point(plot.plotWidth, only)];
                    }
                    return fan.samples.map((rpm, i) => Qt.point(plot.xAt(i), plot.yAt(rpm)));
                }

                // The same line, closed down onto the baseline. A separate path from the
                // stroke so the closing edge along the bottom is filled but never drawn.
                readonly property var washPoints: {
                    const line = plot.linePoints;
                    if (!line.length)
                        return [];
                    const base = plot.yAt(0);
                    return [Qt.point(line[0].x, base)].concat(line, [Qt.point(line[line.length - 1].x, base)]);
                }

                // Quarter gridlines, unlabelled -- the same device the fan curve editor
                // uses, for the same reason: a trace is read as a shape, and a plot with a
                // label on every line reads as a spreadsheet.
                Repeater {
                    model: [0.25, 0.5, 0.75]

                    delegate: Rectangle {
                        required property real modelData

                        width: plot.width
                        height: 1
                        y: Math.round(plot.yAt(fan.ceiling * modelData))
                        color: Theme.gridline
                    }
                }

                Rectangle {
                    width: plot.width
                    height: 1
                    y: Math.round(plot.yAt(0))
                    color: Theme.gauge
                }

                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    visible: fan.samples.length > 0

                    ShapePath {
                        strokeColor: "transparent"
                        strokeWidth: 0

                        // Anchored to the plot, not to the data, so the wash means the same
                        // thing in all three rows: how dense it is says how high the line is.
                        fillGradient: LinearGradient {
                            x1: 0
                            y1: plot.plotTop
                            x2: 0
                            y2: plot.yAt(0)

                            GradientStop {
                                position: 0
                                color: Theme.alpha(fan.traceColor, Theme.fanTraceWashTop)
                            }

                            GradientStop {
                                position: 1
                                color: Theme.alpha(fan.traceColor, Theme.fanTraceWashBottom)
                            }
                        }

                        PathPolyline {
                            path: plot.washPoints
                        }
                    }

                    ShapePath {
                        strokeColor: fan.traceColor
                        strokeWidth: Theme.fanTraceThickness
                        fillColor: "transparent"
                        capStyle: ShapePath.RoundCap
                        joinStyle: ShapePath.RoundJoin

                        PathPolyline {
                            path: plot.linePoints
                        }
                    }
                }

                // "Now", without a word for it.
                Rectangle {
                    visible: fan.samples.length > 0
                    x: plot.plotWidth - width / 2
                    y: plot.yAt(plot.lastRpm) - height / 2
                    width: Theme.fanTraceDotSize
                    height: width
                    radius: width / 2
                    color: fan.traceColor
                    antialiasing: true
                }

                Text {
                    anchors.centerIn: parent
                    visible: fan.samples.length === 0
                    text: "no readings yet"
                    color: Theme.fgDim
                    font.family: Theme.monoFamily
                    font.pixelSize: Theme.textMicro
                }
            }
        }
    }

    headerContent: [
        // What the plots span, rather than a peak figure: the per-fan peaks are in the rows
        // now, and a fourth number in the header only made the reader check it against them.
        Text {
            text: "last " + G14.fanHistorySpanMinutes + " min"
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

    ColumnLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: Theme.gapGroup

        Repeater {
            model: root.fans

            delegate: FanRow {
                id: row
                required property var modelData

                readonly property int rpm: (G14.fans[row.modelData.id]?.rpm) ?? 0
                readonly property int peak: root.peakFor(row.modelData.id)

                onRpmChanged: root.trackPeak(row.modelData.id, row.rpm)
                Component.onCompleted: root.trackPeak(row.modelData.id, row.rpm)

                label: row.modelData.label
                currentRpm: row.rpm
                peakRpm: row.peak
                ceiling: root.ceilingFor(row.modelData.id)
                samples: G14.fanHistory[row.modelData.id] ?? []
                traceColor: Theme.heat(row.peak > 0 ? (row.rpm / row.peak) * 100 : 0, 65, 90)
            }
        }
    }

    Expander {
        expanded: root.curvesExpanded
        sourceComponent: FanCurveEditor {}
    }
}
