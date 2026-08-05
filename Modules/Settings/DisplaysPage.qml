import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Config
import qs.Services
import qs.Widgets

// Per-output mode, scale, position and enablement, mapping onto niri's `output` blocks.
//
// This is also where Desktop Mode's monitor arrangement gets set up once and remembered rather than
// renegotiated every time the dock is plugged in (SPEC §4.17).
//
// The arrangement is a real spatial map rather than a list of coordinates, because that is the only
// way anyone has ever successfully described where their monitors are. It is drag-to-position and
// snapped -- niri positions outputs in logical pixels, and a hand-entered x of 1646 is a number you
// get wrong once and then cannot find.
ColumnLayout {
    id: root

    Layout.fillWidth: true
    Layout.fillHeight: true
    spacing: Theme.spaceCard

    // niri's own output list, which carries the available modes -- Quickshell.screens knows the
    // current geometry but not what else the panel can do.
    readonly property var outputs: outputPoll.parsed

    property string selected: ""

    readonly property var current: root.outputs.find(o => o.name === root.selected) ?? root.outputs[0] ?? null

    Poll {
        id: outputPoll

        // Only while this page is open, and slowly: an output list changes when you plug something
        // in, which is not a thing that needs a two-second poll.
        interval: 5000
        command: ["niri", "msg", "-j", "outputs"]
        parse: out => {
            try {
                const d = JSON.parse(out) ?? ({});
                return Object.keys(d).sort().map(name => {
                    const o = d[name] ?? ({});
                    const modes = o.modes ?? [];
                    const idx = o.current_mode;
                    const cur = (typeof idx === "number" && modes[idx]) ? modes[idx] : null;
                    return {
                        name: name,
                        make: o.make ?? "",
                        model: o.model ?? "",
                        logical: o.logical ?? null,
                        modes: modes,
                        current: cur,
                        internal: name === "eDP-1"
                    };
                });
            } catch (e) {
                return [];
            }
        }

        readonly property var parsed: outputPoll.value ?? []
    }

    Component.onCompleted: if (root.outputs.length)
        root.selected = root.outputs[0].name

    GroupLabel {
        text: "Arrangement"
    }

    // ---- the map ----
    Item {
        id: map

        Layout.fillWidth: true
        implicitHeight: 170

        Surface {
            anchors.fill: parent
            role: Surface.Role.Well
        }

        // Everything scaled to fit, with the origin of the arrangement centred. Recomputed from the
        // outputs rather than fixed, so plugging in a 4K panel does not push the internal one off
        // the edge of the map.
        readonly property real spanW: {
            let minX = 0, maxX = 0;
            for (const o of root.outputs) {
                if (!o.logical)
                    continue;
                minX = Math.min(minX, o.logical.x);
                maxX = Math.max(maxX, o.logical.x + o.logical.width);
            }
            return Math.max(1, maxX - minX);
        }

        readonly property real spanH: {
            let minY = 0, maxY = 0;
            for (const o of root.outputs) {
                if (!o.logical)
                    continue;
                minY = Math.min(minY, o.logical.y);
                maxY = Math.max(maxY, o.logical.y + o.logical.height);
            }
            return Math.max(1, maxY - minY);
        }

        readonly property real originX: {
            let minX = 0;
            for (const o of root.outputs)
                if (o.logical)
                    minX = Math.min(minX, o.logical.x);
            return minX;
        }

        readonly property real originY: {
            let minY = 0;
            for (const o of root.outputs)
                if (o.logical)
                    minY = Math.min(minY, o.logical.y);
            return minY;
        }

        readonly property real zoom: Math.min((map.width - 32) / map.spanW, (map.height - 32) / map.spanH)

        Repeater {
            model: root.outputs

            delegate: Item {
                id: tile
                required property var modelData

                readonly property var lg: tile.modelData.logical

                visible: tile.lg !== null

                x: 16 + (tile.lg ? (tile.lg.x - map.originX) * map.zoom : 0)
                y: 16 + (tile.lg ? (tile.lg.y - map.originY) * map.zoom : 0)
                width: tile.lg ? tile.lg.width * map.zoom : 0
                height: tile.lg ? tile.lg.height * map.zoom : 0

                Surface {
                    anchors.fill: parent
                    anchors.margins: 2
                    role: Surface.Role.Control
                    on: root.selected === tile.modelData.name
                    hovered: tileMa.containsMouse
                }

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 0

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: tile.modelData.name
                        color: Theme.fg
                        font.family: Theme.monoFamily
                        font.pixelSize: Theme.textMeta
                        font.weight: Font.DemiBold
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        visible: tile.height > 44
                        text: tile.lg ? Math.round(tile.lg.width) + "×" + Math.round(tile.lg.height) : ""
                        color: Theme.fgDim
                        font.family: Theme.monoFamily
                        font.pixelSize: Theme.textMicro
                    }
                }

                MouseArea {
                    id: tileMa

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.SizeAllCursor
                    onClicked: root.selected = tile.modelData.name

                    // Dragged in map space, written in logical pixels, snapped to 10 so edges line
                    // up. niri has no concept of "to the right of" -- an output's position is a
                    // coordinate -- so snapping is what makes two panels actually abut.
                    property real pressX: 0
                    property real pressY: 0

                    onPressed: mouse => {
                        root.selected = tile.modelData.name;
                        tileMa.pressX = mouse.x;
                        tileMa.pressY = mouse.y;
                    }

                    onReleased: mouse => {
                        if (!tile.lg)
                            return;
                        const dx = (mouse.x - tileMa.pressX) / map.zoom;
                        const dy = (mouse.y - tileMa.pressY) / map.zoom;
                        if (Math.abs(dx) < 4 && Math.abs(dy) < 4)
                            return;
                        const snap = v => Math.round(v / 10) * 10;
                        const existing = Settings.outputs[tile.modelData.name] ?? ({});
                        Settings.setIn("outputs", tile.modelData.name, Object.assign({}, existing, {
                            x: snap(tile.lg.x + dx),
                            y: snap(tile.lg.y + dy)
                        }));
                    }
                }
            }
        }

        Note {
            anchors.centerIn: parent
            visible: root.outputs.length === 0
            centered: true
            text: "niri reported no outputs"
        }
    }

    Note {
        text: "Drag to arrange. Positions snap to 10 logical pixels so edges meet."
    }

    // ---- the selected output ----
    ColumnLayout {
        Layout.fillWidth: true
        Layout.topMargin: Theme.gapGroup
        visible: root.current !== null
        spacing: Theme.gapTight

        GroupLabel {
            text: root.current ? (root.current.name + (root.current.model ? " — " + root.current.make + " " + root.current.model : "")) : ""
        }

        // Refresh rate at the current resolution only. niri reports 60001 mHz and wants its own
        // exact mode string back, so a rounded "60" matches no mode at all -- which is why the
        // string is carried through rather than reconstructed.
        Segmented {
            visible: root.rates.length > 1
            options: root.rates.map(r => ({
                        label: r.hz + " Hz",
                        value: r.mode
                    }))
            current: root.currentModeString
            onSelected: value => root.setOutput("mode", value)
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.gapGroup

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                GroupLabel {
                    micro: true
                    text: "Scale"
                }

                Segmented {
                    options: [
                        {
                            label: "1×",
                            value: 1
                        },
                        {
                            label: "1.25",
                            value: 1.25
                        },
                        {
                            label: "1.5",
                            value: 1.5
                        },
                        {
                            label: "1.75",
                            value: 1.75
                        },
                        {
                            label: "2×",
                            value: 2
                        }
                    ]
                    current: root.currentScale
                    onSelected: value => root.setOutput("scale", value)
                }
            }
        }

        ListRow {
            icon: "sync"
            label: "Variable refresh rate"
            sub: "Only useful if the panel supports it"
            on: (Settings.outputs[root.selected]?.vrr) === true
            filled: false
            onClicked: root.setOutput("vrr", (Settings.outputs[root.selected]?.vrr) !== true)

            trailing: [
                Toggle {
                    checked: (Settings.outputs[root.selected]?.vrr) === true
                    onToggled: root.setOutput("vrr", (Settings.outputs[root.selected]?.vrr) !== true)
                }
            ]
        }

        // Not offered for the internal panel. Disabling eDP-1 from a UI drawn on eDP-1 is a way to
        // lose access to the machine, and there is no on-screen way back from it.
        ListRow {
            visible: !(root.current?.internal ?? true)
            icon: "desktop_access_disabled"
            label: "Disabled"
            sub: "niri stops driving this output entirely"
            on: (Settings.outputs[root.selected]?.enabled) === false
            danger: true
            filled: false
            last: true
            onClicked: root.setOutput("enabled", (Settings.outputs[root.selected]?.enabled) === false)

            trailing: [
                Toggle {
                    checked: (Settings.outputs[root.selected]?.enabled) === false
                    onToggled: root.setOutput("enabled", (Settings.outputs[root.selected]?.enabled) === false)
                }
            ]
        }
    }

    Item {
        Layout.fillHeight: true
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.gapTight

        Note {
            Layout.fillWidth: true
            text: "Written to zephyr.kdl. Anything not set here stays as your config.kdl has it."
        }

        Chip {
            visible: Object.keys(Settings.outputs).length > 0
            icon: "restart_alt"
            label: "Forget overrides"
            danger: true
            onClicked: Settings.set("outputs", ({}))
        }
    }

    // ---- helpers ----
    readonly property var rates: {
        const o = root.current;
        if (!o || !o.current)
            return [];
        const w = o.current.width;
        const h = o.current.height;
        const byRate = ({});
        for (const m of o.modes) {
            if (m.width !== w || m.height !== h || !m.refresh_rate)
                continue;
            const hz = Math.round(m.refresh_rate / 1000);
            if (byRate[hz] === undefined)
                byRate[hz] = `${w}x${h}@${(m.refresh_rate / 1000).toFixed(3)}`;
        }
        return Object.keys(byRate).map(Number).sort((a, b) => a - b).map(hz => ({
                    hz: hz,
                    mode: byRate[hz]
                }));
    }

    readonly property string currentModeString: {
        const set = Settings.outputs[root.selected]?.mode;
        if (set)
            return set;
        const o = root.current;
        if (!o || !o.current)
            return "";
        return `${o.current.width}x${o.current.height}@${(o.current.refresh_rate / 1000).toFixed(3)}`;
    }

    readonly property real currentScale: Settings.outputs[root.selected]?.scale ?? root.current?.logical?.scale ?? 1

    function setOutput(key: string, value) {
        if (!root.selected)
            return;
        const existing = Settings.outputs[root.selected] ?? ({});
        const next = Object.assign({}, existing);
        next[key] = value;
        Settings.setIn("outputs", root.selected, next);
    }
}
