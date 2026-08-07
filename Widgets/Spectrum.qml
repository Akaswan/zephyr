import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Services

// A live audio spectrum as a full-width band, for a panel rather than for the bar.
//
// The bar pill's six bars answer "is something playing". This answers "what is playing" --
// so it reads Cava's wide stream, and it is the thing that claims that stream: a band on
// screen is exactly the condition under which the process should exist, and the panel
// destroys its content on close (see DropPanel), so the claim is released for free.
//
// Recessed rather than raised: it holds a value and cannot be pressed, which DESIGN.md §1.1
// makes a Well. Effect-free on purpose -- this updates sixty times a second and DESIGN.md §8
// rule 4 keeps per-frame content out of any live blur or glow.
Item {
    id: root

    // False parks the stream without unloading the band -- a paused panel with no player
    // should not be holding cava open.
    property bool active: true

    property color tint: Theme.accent
    property int pad: Theme.padWell

    Layout.fillWidth: true
    implicitHeight: Theme.spectrumHeight + root.pad * 2

    onActiveChanged: Cava.wantWide(root, root.active)
    Component.onCompleted: Cava.wantWide(root, root.active)
    Component.onDestruction: Cava.wantWide(root, false)

    // Why there are no bars, when there are none. Silence is flat bars; these two are the
    // cases where the band is not running at all, and an empty well with no word for it
    // reads as a broken panel.
    readonly property string offReason: !Cava.available ? "cava is not installed" : (!Mode.onAc ? "spectrum paused on battery" : "")

    Surface {
        anchors.fill: parent
        role: Surface.Role.Well
    }

    Item {
        id: field

        anchors.fill: parent
        anchors.margins: root.pad
        visible: Cava.wideEnabled

        Repeater {
            // A count, not the array. Bound to `Cava.wideBars` this would rebuild every
            // delegate on every frame, which is thirty two Rectangles a sixtieth of a
            // second and no animation surviving long enough to run.
            model: Cava.wideBarCount

            delegate: Item {
                id: slot

                required property int index

                readonly property real span: field.width / Cava.wideBarCount
                readonly property real level: Math.max(0, Math.min(1, (Cava.wideBars[slot.index] ?? 0) / Cava.wideBarMax))

                x: slot.index * slot.span
                width: slot.span
                height: field.height

                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.horizontalCenter: parent.horizontalCenter

                    width: Math.max(Theme.spectrumBarMinimum, parent.width - Theme.spectrumBarGap)
                    height: Math.max(Theme.spectrumBarMinimum, slot.level * parent.height)
                    radius: width / 2
                    antialiasing: true

                    // Lighter at the foot than at the cap, so a loud passage stays a row of
                    // bars instead of collapsing into one filled block.
                    gradient: Gradient {
                        GradientStop {
                            position: 0
                            color: root.tint
                        }

                        GradientStop {
                            position: 1
                            color: Theme.alpha(root.tint, Theme.spectrumFootAlpha)
                        }
                    }

                    // Short, for the same reason the pill's is: this is one of the two
                    // things in the shell that updates continuously, and a long easing
                    // smears a spectrum into a blur.
                    Behavior on height {
                        NumberAnimation {
                            duration: 90
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }
        }
    }

    Text {
        anchors.centerIn: parent
        visible: !Cava.wideEnabled && root.offReason !== ""
        text: root.offReason
        color: Theme.fgDim
        font.family: Theme.monoFamily
        font.pixelSize: Theme.textMicro
    }
}
