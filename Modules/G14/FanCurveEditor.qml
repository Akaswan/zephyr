import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import qs.Config
import qs.Services
import qs.Widgets

// An 8-point temperature/PWM editor, per fan, scoped per power profile -- because that is
// how asusd stores them (an independent curve set per profile, and they differ
// substantially: Quiet tops the CPU fan around 37%, Performance around 73%).
//
// SPEC §4.5 decided this in rather than read-only, and budgeted a polkit rule for it on the
// assumption that writing needs root. It does not: `asusctl fan-curve --mod-profile ... --fan
// ... --data ...` authorises the active session exactly like everything else asusd exposes,
// and succeeds unprivileged. So the one polkit rule the spec set aside is not needed, and the
// property that every hardware control in this shell works with no prompt and no root holds
// with no exceptions.
//
// A real 2D editor rather than eight number fields: a fan curve is a *shape*, and the thing
// you want to know while editing one is whether it ramps too early -- which you read off a
// line and cannot read off a column of digits.
ColumnLayout {
    id: root

    Layout.fillWidth: true
    spacing: Theme.gapTight

    readonly property var profiles: G14.platform.profile_choices ?? ["quiet", "balanced", "performance"]

    // Defaults to whatever profile is live, because that is the one whose curve you are
    // hearing while you edit it.
    property string profile: G14.platform.profile ?? "balanced"
    property string fan: "cpu"

    function profileKey(p: string): string {
        return p.charAt(0).toUpperCase() + p.slice(1);
    }

    // asusd's stored curves, keyed by profile then fan. `g14-sensors` reports what is
    // *loaded* in hwmon, which differs from this whenever custom curves are switched off --
    // so the editor reads the stored table and says separately whether it is in effect.
    readonly property var stored: (G14.asusd.fan_curves ?? ({}))[root.profileKey(root.profile)] ?? ({})
    readonly property var curve: root.stored[root.fan] ?? null
    readonly property bool curveEnabled: root.curve?.enabled === true

    // The working copy. Edits land here and are pushed to asusd on release, so a drag does
    // not fire eight subprocesses -- and so the graph does not snap back to the stored values
    // between the write and the next 15-second asusd poll.
    property var points: []
    property bool dirty: false

    function loadFromStored() {
        const src = root.curve?.points ?? [];
        root.points = src.map(p => ({
                    temp: p.temp,
                    pct: p.pct
                }));
        root.dirty = false;
    }

    onCurveChanged: if (!root.dirty)
        root.loadFromStored()

    onProfileChanged: root.loadFromStored()
    onFanChanged: root.loadFromStored()
    Component.onCompleted: root.loadFromStored()

    // asusctl's data format: `30c:10%,49c:20%,...`. Percent rather than raw, because the
    // 0-255 form silently means something different and this is the one write in the shell
    // where getting the scale wrong is audible.
    function commit() {
        if (!root.points.length)
            return;
        const data = root.points.map(p => `${Math.round(p.temp)}c:${Math.round(p.pct)}%`).join(",");
        // The working copy goes along with the write so G14 can claim it: without that,
        // the refresh poll lands before asusd has stored the curve and `onCurveChanged`
        // reloads the old shape under the handles.
        G14.setFanCurve(root.profileKey(root.profile), root.fan, data, root.points);
        root.dirty = false;
    }

    function resetToDefault() {
        G14.resetFanCurves(root.profileKey(root.profile));
    }

    // ---- controls ---------------------------------------------------------
    Segmented {
        options: root.profiles.map(p => ({
                    label: root.profileKey(p),
                    value: p
                }))
        current: root.profile
        available: G14.asusdAvailable
        onSelected: value => root.profile = value
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.gapGroup

        Segmented {
            Layout.preferredWidth: 1
            options: [
                {
                    label: "CPU",
                    value: "cpu"
                },
                {
                    label: "GPU",
                    value: "gpu"
                },
                {
                    label: "Mid",
                    value: "mid"
                }
            ]
            current: root.fan
            onSelected: value => root.fan = value
        }

        Toggle {
            Layout.alignment: Qt.AlignVCenter
            checked: root.curveEnabled
            available: G14.asusdAvailable && root.curve !== null
            onToggled: G14.setFanCurveEnabled(root.profileKey(root.profile), root.fan, !root.curveEnabled)
        }
    }

    // ---- the graph --------------------------------------------------------
    Item {
        id: plot

        Layout.fillWidth: true
        implicitHeight: 132

        readonly property int minTemp: 20
        readonly property int maxTemp: 100

        readonly property real plotLeft: 26
        readonly property real plotBottom: 16
        readonly property real plotW: Math.max(1, plot.width - plot.plotLeft - 8)
        readonly property real plotH: Math.max(1, plot.height - plot.plotBottom - 8)

        function xFor(temp: real): real {
            return plot.plotLeft + plot.plotW * (temp - plot.minTemp) / (plot.maxTemp - plot.minTemp);
        }

        function yFor(pct: real): real {
            return 8 + plot.plotH * (1 - pct / 100);
        }

        function tempFor(x: real): real {
            return plot.minTemp + (plot.maxTemp - plot.minTemp) * (x - plot.plotLeft) / plot.plotW;
        }

        function pctFor(y: real): real {
            return 100 * (1 - (y - 8) / plot.plotH);
        }

        Surface {
            anchors.fill: parent
            role: Surface.Role.Well
        }

        // Gridlines, as the axis. Deliberately faint and unlabelled except at the ends: a
        // fan curve is read as a shape, and a plot with eight labelled gridlines reads as a
        // spreadsheet.
        Repeater {
            model: [25, 50, 75]

            delegate: Rectangle {
                required property int modelData
                x: plot.plotLeft
                width: plot.plotW
                height: 1
                y: plot.yFor(modelData)
                color: Theme.gridline
            }
        }

        Repeater {
            model: [0, 50, 100]

            delegate: Text {
                required property int modelData
                x: 2
                y: plot.yFor(modelData) - height / 2
                text: modelData + "%"
                color: Theme.fgDim
                font.family: Theme.monoFamily
                font.pixelSize: Theme.textMicro
            }
        }

        Repeater {
            model: [40, 60, 80, 100]

            delegate: Text {
                required property int modelData
                x: plot.xFor(modelData) - width / 2
                y: plot.height - height - 2
                text: modelData + "°"
                color: Theme.fgDim
                font.family: Theme.monoFamily
                font.pixelSize: Theme.textMicro
            }
        }

        // The curve. A Shape rather than eight rotated Rectangles, because the CurveRenderer
        // is what makes a diagonal line at 1.75 scale come out smooth (DESIGN.md §9).
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeColor: root.curveEnabled ? Theme.accent : Theme.alpha(Theme.accent, 0.45)
                strokeWidth: 2
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin

                // Rebuilt whenever a point moves. PathPolyline takes the whole list at once,
                // which is exactly the shape the working copy is already in.
                PathPolyline {
                    path: root.points.map(p => Qt.point(plot.xFor(p.temp), plot.yFor(p.pct)))
                }
            }
        }

        // One draggable handle per point. Both axes, clamped so the points stay in order --
        // asusd rejects an unsorted curve, and a curve that silently failed to apply is the
        // worst outcome here.
        Repeater {
            model: root.points.length

            delegate: Item {
                id: handle
                required property int index

                readonly property var point: root.points[handle.index] ?? ({
                        temp: 0,
                        pct: 0
                    })

                x: plot.xFor(handle.point.temp) - width / 2
                y: plot.yFor(handle.point.pct) - height / 2
                width: 18
                height: 18

                Rectangle {
                    anchors.centerIn: parent
                    width: drag.pressed ? 12 : 9
                    height: width
                    radius: width / 2
                    color: Theme.accent
                    antialiasing: true

                    Behavior on width {
                        NumberAnimation {
                            duration: Theme.animPress
                        }
                    }
                }

                MouseArea {
                    id: drag

                    anchors.fill: parent
                    cursorShape: Qt.SizeAllCursor
                    enabled: G14.asusdAvailable

                    onPositionChanged: mouse => {
                        if (!drag.pressed)
                            return;
                        const scenePos = handle.mapToItem(plot, mouse.x, mouse.y);

                        const prev = root.points[handle.index - 1];
                        const next = root.points[handle.index + 1];

                        // A degree of separation kept between neighbours: equal temps are
                        // legal in the stored table (Quiet's CPU curve ends 78, 78) but make
                        // a handle impossible to grab back apart once they overlap.
                        const lowT = prev ? prev.temp + 1 : plot.minTemp;
                        const highT = next ? next.temp - 1 : plot.maxTemp;

                        const t = Math.max(lowT, Math.min(highT, Math.round(plot.tempFor(scenePos.x))));
                        const p = Math.max(0, Math.min(100, Math.round(plot.pctFor(scenePos.y))));

                        const nextPoints = root.points.slice();
                        nextPoints[handle.index] = {
                            temp: t,
                            pct: p
                        };
                        root.points = nextPoints;
                        root.dirty = true;
                    }

                    // On release, not per frame: a drag would otherwise queue an asusctl call
                    // per pixel, and this one takes long enough that the backlog is visible.
                    onReleased: root.commit()
                }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.gapTight

        Note {
            Layout.fillWidth: true
            text: {
                if (!G14.asusdAvailable)
                    return "asusd is not responding";
                if (!root.curveEnabled)
                    return "Stored, but not in effect — switch the curve on to use it.";
                return "In effect for " + root.profileKey(root.profile) + ".";
            }
        }

        Chip {
            visible: root.dirty
            label: "Revert"
            onClicked: root.loadFromStored()
        }

        Chip {
            label: "Default"
            onClicked: root.resetToDefault()
        }
    }
}
