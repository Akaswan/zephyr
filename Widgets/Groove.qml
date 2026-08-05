import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import qs.Config

// A drag-anywhere slider, laid out as [icon button] [track] [readout].
//
// Named Groove after what DESIGN.md §1.1 calls it -- "a groove you drag in" -- which
// is also its role: the track is a Well, not a Control. You do not press it, you set
// a value inside it. That distinction is the one the Control/Well pair exists to
// carry, and a slider is where it is easiest to get backwards.
//
// The fill is one of the four places solid accent is spent. In Atmospheric the fill
// also carries a glow and the knob is deleted entirely -- a knob on a borderless
// track reads as a floating dot with nothing holding it (DESIGN.md §6).
//
// Deliberately not QtQuick.Controls.Slider: a plain MouseArea keeps this in the same
// hand-rolled language as everything else, and Controls would bring its own styling
// stack to fight with.
Item {
    id: root

    property string icon: ""
    property real from: 0
    property real to: 100
    property real value: 0
    property real step: 1

    property string readout: Math.round(root.ratio * 100) + "%"
    property bool showReadout: true

    // Set when the icon button does something (mute). Otherwise it is inert and just
    // labels the row.
    property bool iconInteractive: false
    property bool iconOn: false

    property bool available: true

    readonly property bool pressed: drag.pressed
    readonly property real ratio: root.to > root.from ? Math.max(0, Math.min(1, (root.value - root.from) / (root.to - root.from))) : 0

    signal userChanged(real value)
    signal iconTapped

    Layout.fillWidth: true
    implicitHeight: 32

    // Consumers of userChanged shell out -- busctl, asusctl, logind -- and a drag
    // fires dozens of times a second. Without throttling that is dozens of queued
    // subprocesses per drag, and the slider feels laggy because it is still working
    // through the backlog long after the mouse stopped. The visual fill still tracks
    // the cursor every frame; only the write is rate-limited, with a final one
    // guaranteed on release so the settled value always lands.
    property int commitIntervalMs: 80

    function setFromX(x: real) {
        const r = Math.max(0, Math.min(1, x / track.width));
        let v = root.from + r * (root.to - root.from);
        if (root.step > 0) {
            v = root.from + Math.round((v - root.from) / root.step) * root.step;
            v = Math.max(root.from, Math.min(root.to, v));
        }
        root.value = v;
        if (!commitTimer.running)
            commitTimer.start();
    }

    Timer {
        id: commitTimer
        interval: root.commitIntervalMs
        onTriggered: root.userChanged(root.value)
    }

    RowLayout {
        anchors.fill: parent
        spacing: Theme.gapGroup

        IconButton {
            visible: root.icon !== ""
            size: 26
            icon: root.icon
            on: root.iconOn
            interactive: root.iconInteractive
            available: root.available
            onClicked: root.iconTapped()
        }

        Item {
            id: track

            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter

            // Grows under the cursor. Not a style value: a groove being easier to
            // hit while you are pointing at it is behaviour, and behaviour is
            // identical across styles (DESIGN.md §1).
            Layout.preferredHeight: (drag.containsMouse || drag.pressed) ? 14 : 10

            Behavior on Layout.preferredHeight {
                NumberAnimation {
                    duration: Theme.animState
                    easing.type: Easing.OutCubic
                }
            }

            Surface {
                anchors.fill: parent
                role: Surface.Role.Well
                pill: true
                available: root.available
            }

            // ClippingRectangle rather than `clip: true`: plain clipping ignores
            // radius, so the fill's square corners would poke out of the round
            // track's ends.
            ClippingRectangle {
                anchors.fill: parent
                radius: height / 2
                color: "transparent"
                antialiasing: true

                Surface {
                    id: fill

                    height: parent.height

                    // Never narrower than it is tall: a fill at 2% of a rounded
                    // track would otherwise render as a lens rather than a dot.
                    width: Math.max(parent.height, parent.width * root.ratio)

                    role: Surface.Role.Control
                    pill: true
                    solidAccent: true
                    available: root.available

                    // The affordance in a style with no rim to say "drag me": the
                    // filled portion glows, the empty portion doesn't (DESIGN.md §6).
                    on: true

                    Behavior on width {
                        // Not while dragging. The fill has to be exactly under the
                        // cursor during a drag, and an animation makes it lag behind
                        // by however long the animation is.
                        enabled: !drag.pressed
                        NumberAnimation {
                            duration: Theme.animMeter
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }

            // The knob, in the styles that have one. Atmospheric deletes it: without
            // a rim there is nothing for it to sit in, so it reads as a dot floating
            // over a bar.
            Rectangle {
                visible: !Style.isAtmospheric && root.available
                width: parent.height + 4
                height: width
                radius: width / 2
                antialiasing: true
                y: (parent.height - height) / 2
                x: Math.max(0, Math.min(parent.width - width, parent.width * root.ratio - width / 2))
                color: Theme.accent
                border.width: Style.isArchitectural ? 0 : 1
                border.color: Theme.alpha(Theme.onAccent, 0.35)

                Behavior on x {
                    enabled: !drag.pressed
                    NumberAnimation {
                        duration: Theme.animMeter
                        easing.type: Easing.OutCubic
                    }
                }
            }

            MouseArea {
                id: drag

                anchors.fill: parent

                // The hit target is style-invariant and taller than the visible
                // track: a 10px groove is a hard thing to hit, and the rows above
                // and below it are 8px away.
                anchors.topMargin: -8
                anchors.bottomMargin: -8

                enabled: root.available
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor

                onPressed: mouse => root.setFromX(mouse.x)
                onPositionChanged: mouse => {
                    if (drag.pressed)
                        root.setFromX(mouse.x);
                }
                onReleased: {
                    commitTimer.stop();
                    root.userChanged(root.value);
                }
            }
        }

        Text {
            visible: root.showReadout
            Layout.preferredWidth: 36
            horizontalAlignment: Text.AlignRight
            text: root.readout
            color: Theme.fgDim

            // The mono family, so the digits don't reflow as they tick (§2.4).
            font.family: Theme.monoFamily
            font.pixelSize: Theme.textMeta
        }
    }
}
