import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.Config
import qs.Services
import qs.Widgets

// One launcher result. Apps, sums and clippings all render through this, which is what makes the
// list read as one ranked list rather than as three sections that happen to be adjacent.
//
// The kind shows as a small trailing tag rather than as a section header, so the ranking stays
// free to interleave them -- a calculator result above an app is the correct answer when you
// typed an expression, and a section header would make that look like a bug.
Item {
    id: root

    required property var result
    property bool selected: false
    property bool last: false
    // False until the pointer has moved (see LauncherWindow's pointerArmed). A row under a
    // cursor that has not moved must not light up either: the highlight is what Enter looks
    // like it will act on, so an unearned hover is the same bug as an unearned selection.
    property bool pointerActive: true

    signal clicked
    // Scene-space pointer position, not a bare "hovered" -- the list moves under a stationary
    // cursor every time the results change, and Qt re-delivers hover to whatever ends up under
    // it. The caller compares the position against the last one it saw so that only a real
    // movement takes the selection away from the keyboard.
    signal pointed(var pos)

    Layout.fillWidth: true
    implicitHeight: 42

    Surface {
        id: surface

        anchors.fill: parent
        role: Surface.Role.Row
        scalesOnPress: false

        // Keyboard selection and mouse hover are the same state here. They have to be: the
        // selection is what Enter acts on, so a separate hover highlight would show two
        // candidates and make it ambiguous which one Enter takes.
        on: root.selected
        hovered: ma.containsMouse && root.pointerActive
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Theme.padWell
        anchors.rightMargin: Theme.padWell
        spacing: Theme.gapGroup

        Item {
            Layout.alignment: Qt.AlignVCenter
            width: 22
            height: 22

            IconImage {
                anchors.fill: parent
                visible: root.iconPath !== ""
                source: root.iconPath
            }

            MaterialIcon {
                anchors.centerIn: parent
                visible: root.iconPath === ""
                // Desktop entries supply freedesktop icon identifiers (for example
                // `network-wired`), not Material Symbol names. Passing an unresolved
                // identifier to MaterialIcon renders the identifier itself as text, so
                // app results deliberately fall back to one known glyph instead.
                name: root.result.kind === "app" ? "apps" : (root.result.icon || "apps")
                size: 17
                color: root.selected ? surface.contentColor : Theme.fgDim
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 1

            Text {
                Layout.fillWidth: true
                text: root.result.title
                color: surface.contentColor
                font.family: root.result.kind === "calc" ? Theme.monoFamily : Theme.fontFamily
                font.pixelSize: Theme.textBody
                font.weight: root.selected ? Font.DemiBold : Font.Normal
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                visible: root.result.subtitle !== ""
                text: root.result.subtitle
                color: Theme.fgDim
                font.family: Theme.fontFamily
                font.pixelSize: Theme.textMeta
                elide: Text.ElideRight
            }
        }

        // What pressing Enter will do, not what kind of thing this is -- "Copy" is more useful
        // than "Clipboard", because the question at this moment is what happens next.
        Text {
            Layout.alignment: Qt.AlignVCenter
            visible: root.selected
            text: {
                switch (root.result.kind) {
                case "calc":
                    return "copy";
                case "clip":
                    return "copy";
                case "window":
                    return "focus";
                case "folder":
                    return "browse";
                }
                return "open";
            }
            color: Theme.fgDim
            font.family: Theme.fontFamily
            font.pixelSize: Theme.textMicro
            font.capitalization: Font.AllUppercase
            font.letterSpacing: Theme.capsTracking
        }
    }

    readonly property string iconPath: {
        if (root.result.kind !== "app")
            return "";
        const icon = root.result.icon ?? "";
        return icon ? Quickshell.iconPath(icon, true) : "";
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: root.pointed(ma.mapToItem(null, ma.mouseX, ma.mouseY))
        onPositionChanged: root.pointed(ma.mapToItem(null, ma.mouseX, ma.mouseY))
        onClicked: root.clicked()
    }
}
