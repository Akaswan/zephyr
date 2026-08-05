import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.Config
import qs.Services
import qs.Widgets

// One notification in the timeline.
//
// Not a ListRow, and the difference is the body text: a notification's body is the content, so
// it wraps rather than eliding, which makes this the one row in the shell whose height depends
// on what is in it. Everything else about it -- the fill, the hover, the press -- still comes
// from Surface, so it reads as the same family.
Item {
    id: root

    required property var entry

    readonly property bool critical: root.entry.urgency === "critical"
    readonly property bool low: root.entry.urgency === "low"

    implicitHeight: content.implicitHeight + Theme.padWell * 2

    Surface {
        id: surface

        anchors.fill: parent
        role: Surface.Role.Row
        scalesOnPress: false

        hovered: ma.containsMouse

        // Unread carries the tint. An urgency stripe would be a second signal for a thing the
        // icon already says, and a critical notification that is *read* is history rather than
        // an alarm.
        on: !root.entry.read
        danger: root.critical
    }

    RowLayout {
        id: content

        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            leftMargin: Theme.padWell
            rightMargin: Theme.padWell
            topMargin: Theme.padWell
        }
        spacing: Theme.gapGroup

        // The notification's own image if it sent one, then its app icon, then a glyph.
        // Falling all the way through matters: a notification with no icon at all is common
        // (anything using notify-send), and an empty 22px hole makes the row look broken.
        Item {
            Layout.alignment: Qt.AlignTop
            Layout.topMargin: 1
            width: 22
            height: 22

            IconImage {
                anchors.fill: parent
                visible: root.iconSource !== ""
                source: root.iconSource
            }

            MaterialIcon {
                anchors.centerIn: parent
                visible: root.iconSource === ""
                name: root.critical ? "priority_high" : "notifications"
                size: 16
                color: root.critical ? Theme.bad : Theme.fgDim
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.gapTight

                Text {
                    Layout.fillWidth: true
                    text: root.entry.summary || root.entry.appName
                    color: surface.contentColor
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.textLabel
                    font.weight: root.entry.read ? Font.Normal : Font.DemiBold
                    elide: Text.ElideRight
                }

                Text {
                    text: root.relative
                    color: Theme.fgDim
                    font.family: Theme.monoFamily
                    font.pixelSize: Theme.textMicro
                }
            }

            Text {
                Layout.fillWidth: true
                visible: root.entry.body !== ""
                text: root.entry.body
                color: Theme.fgDim
                font.family: Theme.fontFamily
                font.pixelSize: Theme.textMeta

                // The body is the content, so it wraps -- but capped, because a notification
                // that pasted in a stack trace should not own the whole panel.
                wrapMode: Text.WordWrap
                maximumLineCount: 3
                elide: Text.ElideRight

                // Bodies arrive with markup (the daemon advertises bodyMarkupSupported), and
                // rendering it as text shows the reader the tags instead of the emphasis.
                textFormat: Text.StyledText
            }

            Text {
                Layout.fillWidth: true
                visible: root.entry.appName !== ""
                text: root.entry.appName
                color: Theme.fgDim
                font.family: Theme.fontFamily
                font.pixelSize: Theme.textMicro
                elide: Text.ElideRight
            }
        }

        IconButton {
            Layout.alignment: Qt.AlignTop
            size: 20
            icon: "close"
            onClicked: Notifs.remove(root.entry.key)
        }
    }

    readonly property string iconSource: {
        if (root.entry.image)
            return root.entry.image;
        if (root.entry.appIcon)
            return Quickshell.iconPath(root.entry.appIcon, true);
        return "";
    }

    // Coarse on purpose. "3m" and "3 minutes ago" carry the same information and one of them
    // fits next to the summary; anything older than a day is a date, because "31h" is a number
    // you have to do arithmetic on.
    readonly property string relative: {
        const secs = Math.max(0, (Date.now() - (root.entry.ts ?? 0)) / 1000);
        if (secs < 60)
            return "now";
        if (secs < 3600)
            return Math.floor(secs / 60) + "m";
        if (secs < 86400)
            return Math.floor(secs / 3600) + "h";
        return Qt.formatDateTime(new Date(root.entry.ts), "d MMM");
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor

        // Clicking marks it read rather than launching anything: the sending app is usually
        // gone by the time you read its history, and a click that silently does nothing is
        // worse than one that does the small obvious thing.
        onClicked: {
            if (!root.entry.read)
                Notifs.history = Notifs.history.map(n => n.key === root.entry.key ? Object.assign({}, n, {
                        read: true
                    }) : n);
        }
    }
}
