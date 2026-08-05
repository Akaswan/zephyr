import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Config
import qs.Services
import qs.Widgets

// Who is logged in, how long the box has been up, and the two things that live at the top
// of a control centre: the way into Settings and the way out of the session.
//
// CPU and RAM deliberately do not appear here even though they would fit. Every fact in
// this panel has exactly one home -- uptime belongs to the header, CPU and RAM to the
// system card -- so nothing makes you check whether two copies agree.
Card {
    id: root

    property bool powerExpanded: false

    FileView {
        id: hostname
        path: "/etc/hostname"
        printErrors: false
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.padControl

        Badge {
            Layout.alignment: Qt.AlignVCenter
            size: 40
            icon: "account_circle"
            identity: true
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 2

            Text {
                Layout.fillWidth: true
                text: Quickshell.env("USER") || "user"
                color: Theme.fg
                font.family: Theme.fontFamily
                font.pixelSize: Theme.textLarge
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            // The glance line. Kept to facts that have no other home on the panel.
            RowLayout {
                Layout.fillWidth: true
                spacing: 5

                MaterialIcon {
                    Layout.alignment: Qt.AlignVCenter
                    name: "dns"
                    size: 11
                    color: Theme.fgDim
                }

                Text {
                    Layout.alignment: Qt.AlignVCenter
                    text: String(hostname.text()).trim() || "localhost"
                    color: Theme.fgDim
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.textMeta
                }

                Rectangle {
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: 3
                    Layout.preferredHeight: 3
                    radius: 1.5
                    color: Theme.fgDim
                }

                MaterialIcon {
                    Layout.alignment: Qt.AlignVCenter
                    name: "schedule"
                    size: 11
                    color: Theme.fgDim
                }

                Text {
                    Layout.alignment: Qt.AlignVCenter
                    text: "up " + SysInfo.uptimeText
                    color: Theme.fgDim
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.textMeta
                }

                Item {
                    Layout.fillWidth: true
                }
            }
        }

        // 36px on both, for a reason worth keeping: a round chip on an odd width picks up
        // sub-pixel positioning jitter as the row reflows around a changing glance line.
        IconButton {
            Layout.alignment: Qt.AlignVCenter
            size: 36
            icon: "settings"
            onClicked: {
                Panels.openSettings("");
                Panels.close();
            }
        }

        IconButton {
            Layout.alignment: Qt.AlignVCenter
            size: 36
            icon: root.powerExpanded ? "close" : "power_settings_new"
            danger: !root.powerExpanded
            on: root.powerExpanded
            onClicked: root.powerExpanded = !root.powerExpanded
        }
    }

    Expander {
        expanded: root.powerExpanded

        sourceComponent: SessionGrid {
            onActionTaken: root.powerExpanded = false
        }
    }
}
