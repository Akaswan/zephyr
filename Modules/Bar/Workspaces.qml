import QtQuick
import Quickshell.Widgets
import qs.Config
import qs.Services
import qs.Widgets

// One capsule holding every workspace on this output. Occupied workspaces show the
// icons of their windows, empty ones just their number, and a single accent pill slides
// between them rather than each slot animating its own background.
//
// Which makes it a segmented control, and it is drawn as one: a Well you choose
// *within*, with the solid accent spent on the sliding fill. That is one of the four
// places DESIGN.md §2.6 allows solid accent, and it is why this pill is recessed while
// the two next to it are raised.
Item {
    id: root

    required property string screenName

    readonly property var list: Niri.workspacesFor(root.screenName)
    readonly property int activeIndex: root.list.findIndex(w => w.is_active)

    // itemAt() is not a binding source on its own; reading rep.count is what makes this
    // re-evaluate when the repeater rebuilds.
    readonly property Item activeItem: (root.activeIndex >= 0 && rep.count > root.activeIndex) ? rep.itemAt(root.activeIndex) : null

    property int hoveredIndex: -1
    readonly property Item hoveredItem: (root.hoveredIndex >= 0 && rep.count > root.hoveredIndex) ? rep.itemAt(root.hoveredIndex) : null

    implicitWidth: wsRow.implicitWidth + Theme.padControl * 2
    implicitHeight: Theme.barItemHeight

    // The track.
    Surface {
        anchors.fill: parent
        role: Surface.Role.Well
        pill: true
    }

    // The hovered slot, under the selection.
    Surface {
        role: Surface.Role.Control
        pill: true
        scalesOnPress: false
        hovered: true

        anchors.verticalCenter: parent.verticalCenter
        height: 21
        x: root.hoveredItem ? wsRow.x + root.hoveredItem.x : 0
        width: root.hoveredItem ? root.hoveredItem.width : 0

        opacity: (root.hoveredIndex >= 0 && root.hoveredIndex !== root.activeIndex) ? 1 : 0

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
        id: activePill

        role: Surface.Role.Control
        pill: true
        solidAccent: true
        on: true
        scalesOnPress: false

        anchors.verticalCenter: parent.verticalCenter
        height: 20
        x: root.activeItem ? wsRow.x + root.activeItem.x : 0
        width: root.activeItem ? root.activeItem.width : 0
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
        id: wsRow

        anchors.centerIn: parent
        spacing: Theme.gapTight

        Repeater {
            id: rep
            model: root.list

            // Children of a Row cannot use anchors -- the positioner owns their x and
            // y. Everything inside a slot centres within the slot instead.
            delegate: Item {
                id: slot

                required property var modelData
                required property int index

                readonly property bool active: slot.index === root.activeIndex

                // Every window on this workspace, in the order niri actually lays them
                // out: by column, then by tile within the column. Ascending window id --
                // which is what Object.values hands back -- is *creation* order, so the
                // icons used to disagree with the screen as soon as you moved anything
                // or opened a window to the left of another.
                //
                // Floating windows have no slot in the scrolling layout, so they sort
                // after the tiled ones, id-ordered among themselves. Ties fall back to
                // id to keep the order stable rather than letting equal keys shuffle.
                readonly property var windowsHere: {
                    const here = Object.values(Niri.windows).filter(w => w.workspace_id === slot.modelData.id);
                    return here.sort((a, b) => {
                        const pa = a.layout?.pos_in_scrolling_layout ?? null;
                        const pb = b.layout?.pos_in_scrolling_layout ?? null;
                        if (pa && pb)
                            return (pa[0] - pb[0]) || (pa[1] - pb[1]) || (a.id - b.id);
                        if (pa)
                            return -1;
                        if (pb)
                            return 1;
                        return a.id - b.id;
                    });
                }

                readonly property bool occupied: slot.windowsHere.length > 0

                width: inner.implicitWidth + 10
                height: 22

                Behavior on width {
                    NumberAnimation {
                        duration: Theme.animExpand
                        easing.type: Easing.OutCubic
                    }
                }

                // Urgency is the one thing here that gets to interrupt: a workspace
                // asking for attention has to be visible without the accent pill on it.
                Surface {
                    anchors.centerIn: parent
                    width: parent.width
                    height: 20
                    role: Surface.Role.Control
                    pill: true
                    scalesOnPress: false
                    visible: slot.modelData.is_urgent === true && !slot.active
                    danger: true
                    on: true
                }

                Row {
                    id: inner
                    anchors.centerIn: parent
                    spacing: 3

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: slot.modelData.idx
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.textLabel
                        font.weight: slot.active ? Font.Normal : Font.Normal

                        // The number always shows -- it is what tells you which key to
                        // hit -- with the icons riding alongside it rather than stacked
                        // under it.
                        color: slot.active ? activePill.contentColor : (slot.occupied ? Theme.fg : Theme.fgDim)

                        Behavior on color {
                            ColorAnimation {
                                duration: Theme.animPress
                            }
                        }
                    }

                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        visible: slot.occupied

                        Repeater {
                            model: slot.windowsHere

                            delegate: Item {
                                id: winIcon

                                required property var modelData

                                readonly property string iconPath: Icons.forApp(winIcon.modelData.app_id ?? "")
                                readonly property bool focused: winIcon.modelData.id === Niri.focusedWindowId

                                width: 12
                                height: 12

                                IconImage {
                                    anchors.centerIn: parent
                                    implicitSize: 12
                                    source: winIcon.iconPath
                                    visible: winIcon.iconPath !== ""

                                    // Every window shows, but only the one you are
                                    // actually focused on reads at full strength.
                                    opacity: winIcon.focused ? 1 : 0.4

                                    Behavior on opacity {
                                        NumberAnimation {
                                            duration: Theme.animPress
                                        }
                                    }
                                }

                                // A dot for a window whose app has no icon we can
                                // resolve.
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 4
                                    height: 4
                                    radius: 2
                                    visible: winIcon.iconPath === ""
                                    color: slot.active ? activePill.contentColor : (winIcon.focused ? Theme.fg : Theme.fgDim)
                                    opacity: winIcon.focused ? 1 : 0.4
                                }
                            }
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: root.hoveredIndex = slot.index
                    onExited: if (root.hoveredIndex === slot.index)
                        root.hoveredIndex = -1
                    onClicked: Niri.focusWorkspace(slot.modelData)
                }
            }
        }
    }
}
