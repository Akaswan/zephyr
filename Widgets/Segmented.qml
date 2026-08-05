import QtQuick
import QtQuick.Layouts
import qs.Config

// A segmented control: a track you choose *within*, with one accent fill sliding
// between the segments rather than each segment animating its own background.
//
// That single sliding fill is the point, not an optimisation. Six segments each
// cross-fading their own background reads as six things reacting; one pill moving
// reads as one selection changing -- and it is what makes the control legible in
// Atmospheric, where a per-segment fill would be six overlapping glows.
//
// The track is a Well (you choose inside it), the sliding fill is the third of the
// four places solid accent is spent.
Item {
    id: root

    // [{ label, value, icon }]
    property var options: []
    property var current: null
    property bool available: true

    signal selected(var value)

    readonly property int currentIndex: root.options.findIndex(o => o.value === root.current)

    Layout.fillWidth: true
    implicitHeight: 26

    // itemAt() is not a binding source on its own; reading rep.count is what makes
    // this re-evaluate when the repeater rebuilds.
    readonly property Item currentItem: (root.currentIndex >= 0 && rep.count > root.currentIndex) ? rep.itemAt(root.currentIndex) : null

    property int hoveredIndex: -1
    readonly property Item hoveredItem: (root.hoveredIndex >= 0 && rep.count > root.hoveredIndex) ? rep.itemAt(root.hoveredIndex) : null

    Surface {
        anchors.fill: parent
        role: Surface.Role.Well
        pill: true
        available: root.available
    }

    // The hovered segment, under the selection. Drawn as its own sliding surface for
    // the same reason the selection is: one thing moving, not N things lighting up.
    Surface {
        role: Surface.Role.Control
        pill: true
        scalesOnPress: false

        height: parent.height - 4
        y: 2
        x: root.hoveredItem ? row.x + root.hoveredItem.x : 0
        width: root.hoveredItem ? root.hoveredItem.width : 0

        opacity: (root.hoveredIndex >= 0 && root.hoveredIndex !== root.currentIndex && root.available) ? 1 : 0
        hovered: true

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.animState
            }
        }
        Behavior on x {
            NumberAnimation {
                duration: Theme.animExpand
                easing.type: Easing.OutCubic
            }
        }
        Behavior on width {
            NumberAnimation {
                duration: Theme.animExpand
                easing.type: Easing.OutCubic
            }
        }
    }

    Surface {
        id: pill

        role: Surface.Role.Control
        pill: true
        solidAccent: true
        on: true
        scalesOnPress: false
        available: root.available

        height: parent.height - 4
        y: 2
        x: root.currentItem ? row.x + root.currentItem.x : 0
        width: root.currentItem ? root.currentItem.width : 0
        visible: width > 0

        Behavior on x {
            NumberAnimation {
                duration: Theme.animExpand
                easing.type: Easing.OutCubic
            }
        }
        Behavior on width {
            NumberAnimation {
                duration: Theme.animExpand
                easing.type: Easing.OutCubic
            }
        }
    }

    Row {
        id: row

        anchors.fill: parent
        anchors.margins: 2

        Repeater {
            id: rep
            model: root.options

            delegate: Item {
                id: seg

                required property var modelData
                required property int index

                readonly property bool isCurrent: seg.index === root.currentIndex

                // Every segment the same width, so the sliding pill's travel is
                // even and the labels don't jump as the selection moves. The
                // alternative -- sizing to content -- makes "Performance" three
                // times the width of "Off" and the whole track lopsided.
                width: root.options.length > 0 ? (row.width / root.options.length) : 0
                height: row.height

                Row {
                    anchors.centerIn: parent
                    spacing: 4

                    MaterialIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: (seg.modelData.icon ?? "") !== ""
                        name: seg.modelData.icon ?? ""
                        size: 12
                        color: seg.isCurrent ? pill.contentColor : Theme.fgDim
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: seg.modelData.label ?? ""
                        color: seg.isCurrent ? pill.contentColor : Theme.fgDim
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.textMeta
                        font.weight: seg.isCurrent ? Font.DemiBold : Font.Normal
                        elide: Text.ElideRight
                        width: Math.min(implicitWidth, seg.width - 8)
                        horizontalAlignment: Text.AlignHCenter

                        Behavior on color {
                            ColorAnimation {
                                duration: Theme.animState
                            }
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: root.available
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: root.hoveredIndex = seg.index
                    onExited: if (root.hoveredIndex === seg.index)
                        root.hoveredIndex = -1
                    onClicked: root.selected(seg.modelData.value)
                }
            }
        }
    }
}
