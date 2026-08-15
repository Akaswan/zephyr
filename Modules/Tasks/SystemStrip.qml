import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Services
import qs.Widgets

// The machine's own numbers, as one slim strip.
//
// This was a full Card -- four Stat wells and two history traces -- and that was the
// wrong emphasis. This window exists to find a process and end it; everything above
// the table is furniture between you and that, and it was taking a third of the
// height. What survives is only what you need *while reading the table*: whether the
// machine is busy at all, and whether the thing you are about to blame is even the
// problem.
//
// A Well rather than a Card for the same reason: a card announces a section, and this
// is a caption on the one below it.
Item {
    id: root

    Layout.fillWidth: true
    implicitHeight: 34

    // One reading, on one line: what it is, what it says, and how far along it is.
    // The bar takes the leftover width rather than a fixed size, so four readings
    // split the strip evenly however wide the window is.
    component Readout: RowLayout {
        id: cell

        property string icon: ""
        property string label: ""
        property string value: ""
        property string note: ""
        property real ratio: -1
        property color barColor: Theme.accent

        Layout.fillWidth: true
        spacing: Theme.gapTight

        MaterialIcon {
            Layout.alignment: Qt.AlignVCenter
            name: cell.icon
            size: 12
            color: Theme.fgDim
        }

        GroupLabel {
            Layout.alignment: Qt.AlignVCenter
            Layout.fillWidth: false
            micro: true
            text: cell.label
        }

        Text {
            Layout.alignment: Qt.AlignVCenter
            text: cell.value
            color: Theme.fg
            font.family: Theme.monoFamily
            font.pixelSize: Theme.textMeta
            font.weight: Font.DemiBold
        }

        Text {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            visible: cell.ratio < 0
            text: cell.note
            color: Theme.fgDim
            font.family: Theme.monoFamily
            font.pixelSize: Theme.textMicro
            elide: Text.ElideRight
        }

        Meter {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            Layout.rightMargin: 2
            visible: cell.ratio >= 0
            ratio: cell.ratio
            barColor: cell.barColor
        }
    }

    Surface {
        anchors.fill: parent
        role: Surface.Role.Well
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Theme.padWell
        anchors.rightMargin: Theme.padWell
        spacing: Theme.spaceCard

        Readout {
            icon: "speed"
            label: "CPU"
            value: Math.round(Tasks.cpu * 100) + "%"
            ratio: Tasks.cpu
            barColor: Theme.heat(Tasks.cpu * 100, 70, 90)
        }

        Readout {
            icon: "memory"
            label: "MEM"
            value: Tasks.fmtBytes(Tasks.memUsed) + " / " + Tasks.fmtBytes(Tasks.memTotal) + " " + Tasks.byteUnit(Tasks.memTotal)
            ratio: Tasks.memRatio
            barColor: Theme.heat(Tasks.memRatio * 100, 75, 92)
        }

        Readout {
            icon: "swap_horiz"
            label: "SWAP"
            value: Tasks.swapTotal > 0 ? Tasks.fmtBytes(Tasks.swapUsed) + " " + Tasks.byteUnit(Tasks.swapUsed) : "none"
            // Any swap in use on a machine with this much RAM is worth noticing, so
            // this one climbs earlier than the two beside it.
            ratio: Tasks.swapTotal > 0 ? Tasks.swapRatio : -1
            note: ""
            barColor: Theme.heat(Tasks.swapRatio * 100, 20, 60)
        }

        Readout {
            icon: "account_tree"
            label: "RUNNING"
            value: Tasks.processes.length.toString()
            note: "procs · " + Tasks.threadCount + " threads"
        }
    }
}
