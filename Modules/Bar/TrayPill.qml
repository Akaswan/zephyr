import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import qs.Config
import qs.Widgets

// Tray icons share one capsule, the same way the workspaces do, so the right side of the
// bar reads as a few grouped objects rather than a row of loose icons.
//
// The capsule is a Control because every icon in it activates something; each slot inside
// is its own round Control chip, which is what gives a tray icon the same hover and press
// as every other chip in the shell at whatever size it happens to be.
Item {
    id: root

    // Which way menus open away from the bar.
    property int menuEdge: Theme.barPosition === "top" ? Edges.Bottom : Edges.Top

    visible: SystemTray.items.values.length > 0
    implicitWidth: iconRow.implicitWidth + Theme.padControl * 2
    implicitHeight: Theme.barItemHeight

    Surface {
        anchors.fill: parent
        role: Surface.Role.Control
        pill: true
        scalesOnPress: false

        // The capsule is the thing on the desktop; the icon chips inside it are backed
        // by it. See Widgets/Surface.qml's `floating`.
        floating: true
    }

    Row {
        id: iconRow

        anchors.centerIn: parent
        spacing: 4

        Repeater {
            model: SystemTray.items

            delegate: Item {
                id: slot

                required property SystemTrayItem modelData

                width: 22
                height: 22

                Surface {
                    anchors.fill: parent
                    role: Surface.Role.Control
                    pill: true
                    chip: true
                    hovered: mouse.containsMouse
                    pressed: mouse.pressed
                }

                IconImage {
                    anchors.centerIn: parent
                    implicitSize: 15
                    source: slot.modelData.icon
                }

                MouseArea {
                    id: mouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.RightButton

                    // `onlyMenu` items have no activate action at all, so a left click on
                    // one has to open the menu or it does nothing and reads as broken.
                    onClicked: event => {
                        if (event.button === Qt.RightButton || slot.modelData.onlyMenu)
                            menu.open();
                        else
                            slot.modelData.activate();
                    }

                    onWheel: event => slot.modelData.scroll(event.angleDelta.y, false)
                }

                QsMenuAnchor {
                    id: menu
                    menu: slot.modelData.menu
                    anchor.item: slot
                    anchor.edges: root.menuEdge
                    anchor.gravity: root.menuEdge
                }
            }
        }
    }
}
