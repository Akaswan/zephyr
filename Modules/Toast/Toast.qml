import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.Config
import qs.Services
import qs.Widgets

// One toast. A Panel, not a Card -- it is a surface that appeared over the desktop rather than
// a section inside something, so it gets the panel treatment including frost, and DESIGN.md
// §7's Toast row is exactly the Panel recipe at a small size.
Item {
    id: root

    property string icon: "info"
    property string title: ""
    property string body: ""
    property string appName: ""
    property string image: ""
    property string appIcon: ""

    // "info" | "good" | "warn" | "bad" | "prompt"
    property string kind: "info"

    // [{ label, danger, fn }] -- a prompt's choices. SPEC §2's "offers, never silently does"
    // is implemented here: the offer is a toast with actions, and doing nothing is a valid
    // answer.
    property var actions: []

    // 0 means until dismissed.
    property int timeout: 4500

    // The live Notification, when this toast is one. Inline replies need it.
    property var notification: null

    // The output this toast is on, forwarded to the Panel surface so frost knows which wallpaper it
    // is sampling. See Widgets/Frost.qml.
    property var screen: null

    signal dismissed

    Layout.fillWidth: true
    implicitHeight: content.implicitHeight + Theme.padPanel * 2

    readonly property color tint: {
        switch (root.kind) {
        case "good":
            return Theme.good;
        case "warn":
            return Theme.warn;
        case "bad":
            return Theme.bad;
        }
        return Theme.accent;
    }

    // ---- entrance --------------------------------------------------------
    // Slides in from the edge it is anchored to, in whatever way the style says panels move.
    // A toast is a panel arriving, so it uses the panel entrance rather than one of its own.
    opacity: 0
    x: Style.t.enterMode === "slide" ? Style.t.enterSlide : 0
    scale: Style.t.enterMode === "dissolve" ? Style.t.enterScale : 1

    Component.onCompleted: enter.start()

    ParallelAnimation {
        id: enter

        NumberAnimation {
            target: root
            property: "opacity"
            to: 1
            duration: Style.t.animEnter
            easing.type: Style.t.easing
            easing.bezierCurve: Style.t.easingCurve
        }
        NumberAnimation {
            target: root
            property: "x"
            to: 0
            duration: Style.t.animEnter
            easing.type: Style.t.easing
            easing.bezierCurve: Style.t.easingCurve
        }
        NumberAnimation {
            target: root
            property: "scale"
            to: 1
            duration: Style.t.animEnter
            easing.type: Style.t.easing
            easing.bezierCurve: Style.t.easingCurve
        }
    }

    // Hovering holds it. A toast that vanishes while you are reaching for its action button is
    // a toast whose action you can never press.
    Timer {
        running: root.timeout > 0 && !ma.containsMouse
        interval: root.timeout
        onTriggered: root.dismissed()
    }

    Surface {
        anchors.fill: parent
        role: Surface.Role.Panel
        screen: root.screen

        // The one place a toast diverges from a plain panel: a non-neutral kind tints the whole
        // surface rather than getting a stripe. In Atmospheric that means the toast glows in its
        // own colour, which is the style's own way of saying "this one matters".
        on: root.kind !== "info"
        danger: root.kind === "bad"
    }

    RowLayout {
        id: content

        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: Theme.padPanel
        }
        spacing: Theme.gapGroup

        Item {
            Layout.alignment: Qt.AlignTop
            width: 24
            height: 24

            IconImage {
                anchors.fill: parent
                visible: root.imageSource !== ""
                source: root.imageSource
            }

            MaterialIcon {
                anchors.centerIn: parent
                visible: root.imageSource === ""
                name: root.icon
                size: 18
                filled: root.kind !== "info"
                color: root.tint
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3

            Text {
                Layout.fillWidth: true
                visible: root.title !== ""
                text: root.title
                color: Theme.fg
                font.family: Theme.fontFamily
                font.pixelSize: Theme.textBody
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                visible: root.body !== ""
                text: root.body
                color: Theme.fgDim
                font.family: Theme.fontFamily
                font.pixelSize: Theme.textMeta
                wrapMode: Text.WordWrap
                maximumLineCount: 4
                elide: Text.ElideRight
                textFormat: Text.StyledText
            }

            Text {
                Layout.fillWidth: true
                visible: root.appName !== ""
                text: root.appName
                color: Theme.fgDim
                font.family: Theme.fontFamily
                font.pixelSize: Theme.textMicro
            }

            // The shell's own prompt actions.
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                visible: root.actions.length > 0
                spacing: Theme.gapTight

                Repeater {
                    model: root.actions

                    delegate: Chip {
                        required property var modelData
                        required property int index

                        // The first action is the one being offered, so it is the primary. The
                        // rest are ways of declining, and declining should not look like a
                        // recommendation.
                        primary: index === 0
                        danger: modelData.danger === true
                        label: modelData.label
                        onClicked: {
                            if (modelData.fn)
                                modelData.fn();
                            root.dismissed();
                        }
                    }
                }

                Item {
                    Layout.fillWidth: true
                }
            }

            // A notification's own actions, which are the sending app's, not ours.
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                visible: (root.notification?.actions ?? []).length > 0
                spacing: Theme.gapTight

                Repeater {
                    model: root.notification?.actions ?? []

                    delegate: Chip {
                        required property var modelData
                        required property int index

                        primary: index === 0
                        label: modelData.text
                        onClicked: modelData.invoke()
                    }
                }

                Item {
                    Layout.fillWidth: true
                }
            }
        }

        IconButton {
            Layout.alignment: Qt.AlignTop
            size: 20
            icon: "close"
            onClicked: root.dismissed()
        }
    }

    readonly property string imageSource: {
        if (root.image)
            return root.image;
        if (root.appIcon)
            return Quickshell.iconPath(root.appIcon, true);
        return "";
    }

    // Hover-to-hold, and nothing else. Deliberately not click-to-dismiss: a prompt's whole
    // point is that its buttons are the answer, and a stray click on the body dismissing the
    // offer would make "do nothing" and "decline" the same gesture.
    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
    }
}
