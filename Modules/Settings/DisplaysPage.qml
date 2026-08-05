import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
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

    // The compositor only reports a newly applied output position after it has reloaded its
    // configuration. Keep the in-progress location here so a tile follows the pointer instead
    // of appearing immovable until that round-trip completes.
    property var dragPreview: ({})

    readonly property var current: root.outputs.find(o => o.name === root.selected) ?? root.outputs[0] ?? null

    function arrangedLogical(output) {
        // This must be niri's live geometry, not the saved setting. niri resolves overlapping
        // output positions on its own; drawing an unaccepted saved position made the map lie
        // about the actual desktop arrangement.
        const logical = output?.logical;
        if (!logical)
            return null;
        // `niri msg outputs` rounds logical size down. That loses part of a pixel for fractional
        // scale factors (for example 2880 / 1.75 = 1645.714…), enough to make tiles that appear
        // to touch still overlap. Keep the exact extent for collision and edge calculations.
        const scale = logical.scale ?? 1;
        return Object.assign({}, logical, {
            width: output.current?.width ? output.current.width / scale : logical.width,
            height: output.current?.height ? output.current.height / scale : logical.height
        });
    }

    function previewLogical(output) {
        const logical = root.arrangedLogical(output);
        return root.dragPreview[output.name] ?? logical;
    }

    function setDragPreview(name, logical) {
        const next = Object.assign({}, root.dragPreview);
        next[name] = logical;
        root.dragPreview = next;
    }

    function clearDragPreview(name) {
        if (root.dragPreview[name] === undefined)
            return;
        const next = Object.assign({}, root.dragPreview);
        delete next[name];
        root.dragPreview = next;
    }

    function applyOutputPosition(name, x, y) {
        // Do not route this through Niri.action(): that service has one shared shell process
        // intended for short compositor actions. A dedicated argv-based process makes this
        // position update atomic and avoids shell quoting or concurrent-action races.
        // `--` prevents negative logical coordinates from being parsed as niri CLI options.
        applyPosition.command = ["niri", "msg", "output", name, "position", "set", "--", String(x), String(y)];
        applyPosition.running = true;
    }

    function positionsOverlap(a, b) {
        return a.x < b.x + b.width && a.x + a.width > b.x
                && a.y < b.y + b.height && a.y + a.height > b.y;
    }

    function snappedPosition(name, logical, x, y) {
        const others = root.outputs.filter(output => output.name !== name)
                .map(output => root.arrangedLogical(output)).filter(output => output !== null);
        if (others.length === 0)
            return { x: Math.round(x), y: Math.round(y), width: logical.width, height: logical.height };

        // Dock on release, but retain the full usable span of the neighbouring monitor. A smaller
        // display placed beside a larger one may move anywhere from its top edge to its bottom
        // edge; only the shared horizontal edge is fixed.
        const within = (value, start, span, size) => {
            const end = start + span - size;
            return Math.round(end >= start ? Math.max(start, Math.min(end, value)) : start);
        };
        const choices = [];
        for (const other of others) {
            // Positions are integers, so round away from the neighbour. Rounding a fractional
            // left/above edge upward recreates the sub-pixel overlap we are avoiding.
            const left = Math.floor(other.x - logical.width);
            const right = Math.ceil(other.x + other.width);
            const above = Math.floor(other.y - logical.height);
            const below = Math.ceil(other.y + other.height);
            choices.push(
                { x: left, y: within(y, other.y, other.height, logical.height), width: logical.width, height: logical.height },
                { x: right, y: within(y, other.y, other.height, logical.height), width: logical.width, height: logical.height },
                { x: within(x, other.x, other.width, logical.width), y: above, width: logical.width, height: logical.height },
                { x: within(x, other.x, other.width, logical.width), y: below, width: logical.width, height: logical.height }
            );
        }
        choices.sort((a, b) => Math.hypot(a.x - x, a.y - y) - Math.hypot(b.x - x, b.y - y));
        return choices[0];
    }

    function normalizeInvalidSavedPositions() {
        // Older versions let overlapping coordinates reach Settings. niri accepts the config but
        // silently relocates one output, so replace only those impossible saved positions with
        // the compositor's accepted geometry. This runs when the output poll first has data.
        for (const output of root.outputs) {
            const saved = Settings.outputs[output.name];
            const logical = root.arrangedLogical(output);
            if (!logical || saved?.x === undefined || saved?.y === undefined)
                continue;
            const requested = { x: saved.x, y: saved.y, width: logical.width, height: logical.height };
            const overlaps = root.outputs.some(other => {
                const otherLogical = root.arrangedLogical(other);
                return other.name !== output.name && otherLogical
                        && root.positionsOverlap(requested, otherLogical);
            });
            if (overlaps)
                Settings.setIn("outputs", output.name, Object.assign({}, saved, {
                    x: logical.x,
                    y: logical.y
                }));
        }
    }

    Process {
        id: applyPosition

        onExited: outputPoll.poll()

        stderr: StdioCollector {
            onStreamFinished: {
                const error = String(text).trim();
                if (error)
                    console.warn("Could not apply monitor arrangement: " + error);
            }
        }
    }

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

    onOutputsChanged: {
        if (!root.selected && root.outputs.length)
            root.selected = root.outputs[0].name;
        root.normalizeInvalidSavedPositions();
    }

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

        // Everything is scaled to fit and then centred as a group. Recompute this from the
        // effective arrangement (including saved overrides) so a 4K panel cannot push another
        // panel off the map.
        readonly property real spanW: {
            let minX = Infinity, maxX = -Infinity;
            for (const o of root.outputs) {
                const logical = root.arrangedLogical(o);
                if (!logical)
                    continue;
                minX = Math.min(minX, logical.x);
                maxX = Math.max(maxX, logical.x + logical.width);
            }
            return Number.isFinite(minX) ? Math.max(1, maxX - minX) : 1;
        }

        readonly property real spanH: {
            let minY = Infinity, maxY = -Infinity;
            for (const o of root.outputs) {
                const logical = root.arrangedLogical(o);
                if (!logical)
                    continue;
                minY = Math.min(minY, logical.y);
                maxY = Math.max(maxY, logical.y + logical.height);
            }
            return Number.isFinite(minY) ? Math.max(1, maxY - minY) : 1;
        }

        readonly property real originX: {
            let minX = Infinity;
            for (const o of root.outputs) {
                const logical = root.arrangedLogical(o);
                if (logical)
                    minX = Math.min(minX, logical.x);
            }
            return Number.isFinite(minX) ? minX : 0;
        }

        readonly property real originY: {
            let minY = Infinity;
            for (const o of root.outputs) {
                const logical = root.arrangedLogical(o);
                if (logical)
                    minY = Math.min(minY, logical.y);
            }
            return Number.isFinite(minY) ? minY : 0;
        }

        readonly property real zoom: Math.min((map.width - 32) / map.spanW, (map.height - 32) / map.spanH)
        readonly property real contentX: (map.width - map.spanW * map.zoom) / 2
        readonly property real contentY: (map.height - map.spanH * map.zoom) / 2

        Repeater {
            model: root.outputs

            delegate: Item {
                id: tile
                required property var modelData

                readonly property var lg: root.previewLogical(tile.modelData)

                visible: tile.lg !== null

                x: map.contentX + (tile.lg ? (tile.lg.x - map.originX) * map.zoom : 0)
                y: map.contentY + (tile.lg ? (tile.lg.y - map.originY) * map.zoom : 0)
                width: tile.lg ? tile.lg.width * map.zoom : 0
                height: tile.lg ? tile.lg.height * map.zoom : 0

                Surface {
                    anchors.fill: parent
                    anchors.margins: 2
                    role: Surface.Role.Control
                    on: root.selected === tile.modelData.name
                    hovered: tileMa.containsMouse
                    focused: tileMa.containsMouse || root.selected === tile.modelData.name
                }

                // Arrangement is a spatial editor, not a normal settings control: an always-on
                // silhouette keeps every display legible over the low-contrast frosted styles.
                // This deliberately uses the palette outline instead of branching on a style.
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 3
                    color: "transparent"
                    border.width: root.selected === tile.modelData.name ? 2 : 1
                    border.color: root.selected === tile.modelData.name
                                  ? Theme.accent
                                  : Theme.alpha(Theme.outline, 0.9)
                    radius: Math.max(2, Theme.radiusControl - 2)
                }

                ColumnLayout {
                    anchors.centerIn: parent
                    z: 1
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
                    z: 2
                    onClicked: root.selected = tile.modelData.name

                    // Dragged in map space and resolved to a touching edge. niri stores only
                    // coordinates, so this is what gives the arrangement its monitor semantics.
                    property real pressMapX: 0
                    property real pressMapY: 0
                    property var pressLogical: null

                    onPressed: mouse => {
                        root.selected = tile.modelData.name;
                        const point = map.mapFromItem(tileMa, mouse.x, mouse.y);
                        tileMa.pressMapX = point.x;
                        tileMa.pressMapY = point.y;
                        tileMa.pressLogical = root.arrangedLogical(tile.modelData);
                    }

                    onPositionChanged: {
                        if (!tileMa.pressed || !tileMa.pressLogical)
                            return;
                        // mouseX/Y are relative to this MouseArea. Since the area moves with its
                        // tile, using them directly feeds the tile's own movement back into the
                        // next position calculation. Convert each point into the stable map space.
                        const point = map.mapFromItem(tileMa, tileMa.mouseX, tileMa.mouseY);
                        root.setDragPreview(tile.modelData.name, {
                            x: tileMa.pressLogical.x + (point.x - tileMa.pressMapX) / map.zoom,
                            y: tileMa.pressLogical.y + (point.y - tileMa.pressMapY) / map.zoom,
                            width: tileMa.pressLogical.width,
                            height: tileMa.pressLogical.height
                        });
                    }

                    onReleased: {
                        const start = tileMa.pressLogical;
                        const preview = root.dragPreview[tile.modelData.name];
                        root.clearDragPreview(tile.modelData.name);
                        tileMa.pressLogical = null;
                        if (!start || !preview)
                            return;
                        const dx = preview.x - start.x;
                        const dy = preview.y - start.y;
                        if (Math.abs(dx) < 4 && Math.abs(dy) < 4)
                            return;
                        const existing = Settings.outputs[tile.modelData.name] ?? ({});
                        const position = root.snappedPosition(tile.modelData.name, start, start.x + dx, start.y + dy);
                        const x = position.x;
                        const y = position.y;
                        Settings.setIn("outputs", tile.modelData.name, Object.assign({}, existing, {
                            x: x,
                            y: y
                        }));
                        // Apply immediately as well as persisting through NiriWrite. niri's config
                        // watcher is asynchronous, while `msg output` updates the live arrangement.
                        root.applyOutputPosition(tile.modelData.name, x, y);
                    }

                    onCanceled: {
                        root.clearDragPreview(tile.modelData.name);
                        tileMa.pressLogical = null;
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
        text: "Drag freely. On release, the display docks to the nearest edge."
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
