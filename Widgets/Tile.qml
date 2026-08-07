import QtQuick
import QtQuick.Layouts
import qs.Config

// A tile: glyph, label, value, and optionally a chevron that opens its detail.
//
// The two hit targets matter, and the split is the interesting part. The body
// toggles the thing; the chevron opens its settings. Folding both into one tap means
// an enabled tile can only ever open its detail and never switch itself off, and an
// open detail has no way to close.
//
// The chevron is a child MouseArea inside the body's, because a child takes the press
// grab and the parent never sees it -- a guarantee two sibling TapHandlers do not
// give (DESIGN.md §2.5).
Item {
    id: root

    property string icon: ""
    property string label: ""
    property string value: ""

    property bool on: false
    property bool available: true
    property bool expandable: false
    property bool expanded: false

    signal clicked
    signal expandToggled

    Layout.fillWidth: true
    // Derive the tile from its three content rows. The old fixed 58px height was
    // shorter than the icon, label, and value stack plus its two control insets,
    // leaving only a few pixels below the value while the top kept its full pad.
    implicitHeight: content.implicitHeight + Theme.padControl * 2

    Surface {
        id: surface

        anchors.fill: parent
        role: Surface.Role.Control

        on: root.on
        available: root.available
        hovered: body.containsMouse
        pressed: body.pressed

        ColumnLayout {
            id: content

            anchors.fill: parent
            anchors.margins: Theme.padControl
            spacing: 2

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.gapTight

                MaterialIcon {
                    Layout.alignment: Qt.AlignVCenter
                    name: root.icon
                    size: 16
                    filled: root.on
                    color: surface.contentColor
                }

                Item {
                    Layout.fillWidth: true
                }

                // A bare glyph rather than its own chip: the whole surface is what
                // discloses, and a chip inside a tile would be a second control
                // claiming to be the thing you press.
                MaterialIcon {
                    id: chevron

                    Layout.alignment: Qt.AlignVCenter
                    visible: root.expandable
                    name: "expand_more"
                    size: 15
                    color: root.expanded ? Theme.accent : Theme.fgDim
                    rotation: root.expanded ? 180 : 0

                    Behavior on rotation {
                        NumberAnimation {
                            duration: Theme.animState
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                text: root.label
                color: surface.contentColor
                font.family: Theme.fontFamily
                font.pixelSize: Theme.textLabel
                font.weight: Font.DemiBold
                elide: Text.ElideRight

                Behavior on color {
                    ColorAnimation {
                        duration: Theme.animState
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                visible: root.value !== ""
                text: root.value
                color: Theme.fgDim
                font.family: Theme.fontFamily
                font.pixelSize: Theme.textMeta
                elide: Text.ElideRight
            }
        }
    }

    MouseArea {
        id: body
        anchors.fill: parent
        enabled: root.available
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()

        // The chevron's own target, generous on purpose: it is a 15px glyph in the
        // corner of a 58px tile, and missing it toggles the thing you were trying to
        // configure.
        MouseArea {
            visible: root.expandable
            width: 34
            height: 34
            anchors {
                right: parent.right
                top: parent.top
                rightMargin: -2
                topMargin: -2
            }
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.expandToggled()
        }
    }
}
