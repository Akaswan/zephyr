import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.Config
import qs.Services
import qs.Widgets

// One line of the process table: an icon, a name, its share of the machine, its
// memory, and its pid.
//
// Single-line and dense on purpose. A task manager is a surface you *scan* -- the
// question is almost always "which of these is the one" -- and a two-line row cuts
// the number of candidates on screen in half to show a command line you only want
// for the one row you have already found. So the command goes inline, dimmed, after
// the name, and in full in the action strip once the row is selected.
Item {
    id: root

    required property var entry

    property bool selected: false
    property bool last: false

    // What the load wash is measured against, handed down rather than read here, so
    // every row in one draw is scaled by the same number.
    property real cpuScale: 100

    signal clicked

    Layout.fillWidth: true
    implicitHeight: Theme.taskRowHeight

    readonly property real load: Math.max(0, Math.min(1, root.entry.cpu / Math.max(1, root.cpuScale)))

    // Resolved from the program's own name, which is what the desktop entry is
    // usually called too -- `brave`, `code`, `thunar` all land. Anything that does
    // not resolve falls back to a glyph rather than to a broken image, and kernel
    // threads get their own so they are separable at a glance in the All view.
    readonly property string iconPath: root.entry.kernel ? "" : Icons.forApp(root.entry.name)

    Surface {
        id: surface

        anchors.fill: parent
        role: Surface.Role.Row

        on: root.selected
        hovered: ma.containsMouse
        pressed: ma.pressed
        scalesOnPress: false
    }

    // Architectural's separator, exactly as ListRow draws it -- this row is not a
    // ListRow (it has a table's columns rather than a label and a trailing slot) but
    // it is the same kind of thing and must not look like a different one.
    Rectangle {
        visible: Style.t.rowHairline && !root.last
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        height: 1
        color: Theme.alpha(Theme.outline, 0.45)
    }

    // How much of the machine this row is using, as a length. Drawn over the row's
    // own fill and under its content, so it composites with hover and selection
    // rather than replacing either.
    //
    // Relative rather than absolute (see Tasks.cpuScale): the column exists to rank
    // the list by eye, and on an idle machine every absolute bar is one pixel wide.
    Rectangle {
        anchors {
            left: parent.left
            top: parent.top
            bottom: parent.bottom
        }
        width: Math.round(parent.width * root.load)
        radius: Theme.radiusRow * Style.t.radiusScale
        antialiasing: true
        visible: root.load > 0.01

        // Fading out toward its own end rather than a flat block, because a short
        // flat block with a rounded right edge reads as a *surface* -- a half-drawn
        // hover, or a row that has failed to paint. A gradient reads as a quantity,
        // which is what it is.
        gradient: Gradient {
            orientation: Gradient.Horizontal

            GradientStop {
                position: 0
                color: Theme.alpha(Theme.accent, Theme.taskLoadWash)
            }

            GradientStop {
                position: 1
                color: Theme.alpha(Theme.accent, Theme.taskLoadWash * 0.15)
            }
        }

        Behavior on width {
            NumberAnimation {
                duration: Theme.animMeter
                easing.type: Easing.OutCubic
            }
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Theme.padWell
        anchors.rightMargin: Theme.padWell
        spacing: Theme.gapGroup

        Item {
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: Theme.taskIconSize
            Layout.preferredHeight: Theme.taskIconSize

            IconImage {
                anchors.fill: parent
                visible: root.iconPath !== ""
                source: root.iconPath
            }

            MaterialIcon {
                anchors.centerIn: parent
                visible: root.iconPath === ""
                // A freedesktop icon name is not a Material ligature, so an
                // unresolved app never reaches MaterialIcon as itself -- it would
                // render as its own literal name, overflowing the cell.
                name: root.entry.kernel ? "developer_board" : "widgets"
                size: Theme.taskIconSize - 3
                color: Theme.fgDim
            }
        }

        // Name and command on one baseline. The command takes the leftover width and
        // elides into it, so a long argv can never push a column out of line.
        RowLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: Theme.gapTight

            // No width cap on the name and `fillWidth` on the command beside it: a
            // cap expressed against the enclosing layout's own width is a binding
            // loop, and a program's name is a basename -- it is the argv that runs
            // long, so that is the one that gets the leftover width and elides.
            Text {
                Layout.alignment: Qt.AlignVCenter
                text: root.entry.name
                color: root.entry.kernel ? Theme.fgDim : surface.contentColor
                font.family: Theme.fontFamily
                font.pixelSize: Theme.textLabel
                font.weight: root.selected ? Font.DemiBold : Font.Normal
                elide: Text.ElideRight

                Behavior on color {
                    ColorAnimation {
                        duration: Theme.animState
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                text: root.entry.detail
                color: Theme.fgDim
                font.family: Theme.fontFamily
                font.pixelSize: Theme.textMicro
                elide: Text.ElideRight
            }
        }

        // The three numeric columns. Mono and right-aligned, so digits line up
        // down the table and a value that ticks does not reflow the row.
        Text {
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: Theme.taskCpuColumn
            horizontalAlignment: Text.AlignRight
            text: root.entry.cpu >= 0.05 ? root.entry.cpu.toFixed(1) + "%" : "—"
            color: root.entry.cpu >= 0.05 ? surface.contentColor : Theme.fgDim
            font.family: Theme.monoFamily
            font.pixelSize: Theme.textMeta
            font.weight: root.entry.cpu >= 1 ? Font.DemiBold : Font.Normal
        }

        Text {
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: Theme.taskMemColumn
            horizontalAlignment: Text.AlignRight
            text: Tasks.fmtBytes(root.entry.mem) + " " + Tasks.byteUnit(root.entry.mem)
            color: Theme.fgDim
            font.family: Theme.monoFamily
            font.pixelSize: Theme.textMeta
        }

        Text {
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: Theme.taskPidColumn
            horizontalAlignment: Text.AlignRight
            // A group is not a pid. Saying how many processes are in it is the
            // useful answer in that column, and it is the number the End task
            // control is about to act on.
            text: root.entry.count > 1 ? root.entry.count + " proc" : root.entry.pids[0]
            color: Theme.fgDim
            font.family: Theme.monoFamily
            font.pixelSize: Theme.textMicro
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
