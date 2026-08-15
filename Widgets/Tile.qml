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
//
// Both halves of that split have to be *visible* or the tile is a coin toss, and the
// two things that make it one are worth naming, because the first version had both:
//
//  - The chevron was a bare glyph at `fgDim` -- the same treatment as the decorative
//    icon two columns to its left -- over an invisible hit box. Every other disclosure
//    in the shell is an IconButton, a chip you can see is pressable; this one opted
//    out on the grounds that a chip inside a tile would be "a second control claiming
//    to be the thing you press". It *is* a second control. It should claim it.
//  - Hover did not discriminate. The chevron's MouseArea is a child of the body's, so
//    `body.containsMouse` stays true over it and the whole tile lit identically either
//    way -- the one moment the split could have shown itself, it denied it.
Item {
    id: root

    property string icon: ""
    property string label: ""
    property string value: ""

    property bool on: false
    property bool available: true
    property bool expandable: false
    property bool expanded: false

    // Reserved on every tile, expandable or not, so a row that mixes the two -- the
    // Hub's Screen card does -- does not come out ragged.
    readonly property int discloseSize: 22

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

        // Scoped to the body's own region: over the chevron this drops back to rest,
        // so moving the pointer across the tile visibly hands off between the switch
        // and the disclosure instead of lighting them as one thing.
        hovered: body.containsMouse && !chev.containsMouse
        pressed: body.pressed && !chev.pressed

        ColumnLayout {
            id: content

            anchors.fill: parent
            anchors.margins: Theme.padControl
            spacing: 2

            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: root.discloseSize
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

                // The disclosure, drawn as the chip it has always been: the shell's
                // disclosure vocabulary everywhere else is IconButton, and a tile's
                // should not be the one that looks like decoration.
                //
                // It cannot *be* an IconButton, because the body's MouseArea is
                // declared over this whole surface and would take the chip's hover
                // and press before it ever saw them. So the chip is drawn here and
                // driven by the nested MouseArea below.
                Item {
                    id: chevron

                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: root.discloseSize
                    Layout.preferredHeight: root.discloseSize
                    visible: root.expandable

                    Surface {
                        anchors.fill: parent
                        role: Surface.Role.Control
                        pill: true
                        chip: true

                        available: root.available
                        hovered: chev.containsMouse
                        pressed: chev.pressed

                        // A Control chip on a Control tile is the same fill as the
                        // tile under it, and `rimControl` is 0 at rest in both frosted
                        // styles -- so the chip needs a mark of its own or it is
                        // invisible until you find it with the pointer, which is the
                        // whole complaint.
                        //
                        // A scrim, not a ring. An outlined circle is a hard edge on a
                        // surface that has none, and it read as something dropped onto
                        // the tile rather than part of it. A soft disc separates just
                        // as well and belongs to what it sits on -- which is also why
                        // it is mixed from the tile's own `contentColor` rather than
                        // from `outline`: on an accent-filled tile a neutral grey disc
                        // goes muddy, and this one cannot.
                        Rectangle {
                            anchors.fill: parent
                            radius: height / 2
                            color: Theme.alpha(surface.contentColor, root.expanded ? 0.18 : 0.11)

                            Behavior on color {
                                ColorAnimation {
                                    duration: Theme.animState
                                }
                            }
                        }

                        // Open is the rotation and the glyph coming up to full weight,
                        // with the detail itself unfolding right underneath. No accent:
                        // a disclosure is not one of the four things solid accent is
                        // spent on (DESIGN.md §2.6), and an accent glyph is invisible
                        // on a tile that is already accent-filled because it is on.
                        // 16 in a 22 disc, and the parity is not incidental: it is what
                        // makes the glyph sit on the middle of the circle rather than
                        // half a pixel above it. `NativeRendering` snaps a glyph raster
                        // to whole pixels, so `centerIn` lands the baseline on `.5` --
                        // and gets floored -- whenever the icon and its container differ
                        // by an odd number. At 15 that was a measured 0.9px high and it
                        // is what "the chevron doesn't line up with the circle" was.
                        // Keep (disclosureSize - size) even.
                        //
                        // No `Behavior on color` here: `MaterialIcon.color` is an alias
                        // onto its Text, which already animates it, and a second
                        // interceptor on one property is a warning per instance.
                        MaterialIcon {
                            anchors.centerIn: parent
                            name: "expand_more"
                            size: 16
                            color: Theme.alpha(surface.contentColor, root.expanded ? 1.0 : 0.7)
                            rotation: root.expanded ? 180 : 0

                            Behavior on rotation {
                                NumberAnimation {
                                    duration: Theme.animState
                                    easing.type: Easing.OutCubic
                                }
                            }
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

        // The chevron's own target, generous on purpose and larger than the chip it
        // drives: missing it toggles the thing you were trying to configure.
        MouseArea {
            id: chev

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
