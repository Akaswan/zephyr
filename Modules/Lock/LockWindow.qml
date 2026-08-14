import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.Config
import qs.Services
import qs.Widgets

// The lock screen. SPEC §4.7.
//
// A WlSessionLock, which is the part that makes this safe: the compositor takes over the
// session and keeps the lock surface up even if this process dies. A lock screen that is just an
// overlay window is a lock screen that a crash unlocks.
//
// Password only -- this SKU has no fingerprint reader, so there is no biometric path, no
// fallback to keep consistent with it, and no second PAM stack.
//
// The one place this shell draws over the whole screen. §2.1 forbids modifying pixels outside a
// surface's own bounds, and a lock screen is the exception that proves the rule: the whole point
// is that the desktop is not visible, so the surface's bounds *are* the screen. It still does not
// dim a wallpaper to flatter itself -- it replaces it.
//
// Everything the reader interacts with sits on a Panel Surface, exactly as it does in the Hub,
// the launcher and the power menu. It used to float naked on a flat 0.82 wash of the background
// colour: no rim, no spine, no grade, no glow, no frost -- so the one surface you see before the
// desktop was the one surface that carried none of the shell's style. The clock stays outside the
// panel, because it is not something you operate.
WlSessionLock {
    id: lock

    locked: Lock.locked

    readonly property int batteryCapacity: G14.battery.capacity ?? 0
    readonly property color batteryColor: Theme.batteryColor(lock.batteryCapacity)

    WlSessionLockSurface {
        id: surface

        color: "transparent"

        // The wallpaper again, and this time actually treated the way the shell treats wallpaper
        // it draws behind itself: blurred hard, desaturated and dimmed, which is Frost's recipe
        // (Widgets/Frost.qml) applied to the whole output instead of to one surface's bounds. Its
        // own copy rather than sampling the shared one, and for once that is right: this surface
        // covers the whole output, so there is no sub-rect to sample, and it exists for seconds at
        // a time rather than for the life of the session.
        //
        // Blurred in every style, including the one that asks for no frost: Architectural's panels
        // are opaque, so nothing behind them is legible anyway, and reading the wallpaper's detail
        // is never what a lock screen is for. The blur is also what lets the scrim below be light
        // enough to keep the wallpaper's colour, instead of the near-solid wash that was here
        // before -- §2.1's ban on scrims is suspended on this surface, not its reasoning.
        Item {
            id: backdrop

            anchors.fill: parent
            visible: Wallpaper.pathFor(surface.screen) !== ""

            Image {
                anchors.fill: parent
                source: Wallpaper.pathFor(surface.screen) ? "file://" + Wallpaper.pathFor(surface.screen) : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false

                // A third of the output, like Frost's sample: it is about to be blurred by 48px,
                // so there is nothing in the full-resolution image for the blur to preserve.
                sourceSize.width: Math.round(surface.width / 3)
                sourceSize.height: Math.round(surface.height / 3)
            }

            layer.enabled: backdrop.visible
            layer.effect: MultiEffect {
                blurEnabled: true
                blurMax: 48
                blur: 1.0
                saturation: -0.3
                brightness: -(Style.t.frostDim ?? 0.12)
            }
        }

        Rectangle {
            anchors.fill: parent
            color: Theme.alpha(Colors.background, 0.62)
        }

        Rectangle {
            anchors.fill: parent
            visible: Wallpaper.pathFor(surface.screen) === ""
            color: Colors.background
        }

        SystemClock {
            id: clock
            precision: SystemClock.Minutes
        }

        // Entrance, from the style's own tokens rather than a second set of numbers -- the same
        // three modes DropPanel runs, so the lock surface arrives the way every other surface in
        // the shell does. Atmospheric's dissolve keeps its scale and fade and drops the blur pass:
        // the whole output behind this is already being blurred once this frame, and a second
        // full-screen effect for the length of the entrance is the one place §8's budget would
        // actually be felt.
        Item {
            id: content

            anchors.centerIn: parent
            width: 380
            height: column.implicitHeight

            property bool shown: false
            Component.onCompleted: content.shown = true

            opacity: content.shown ? 1 : 0
            scale: content.shown ? 1 : (Style.t.enterMode === "dissolve" ? Style.t.enterScale : 1)

            // The slide runs through a Translate rather than through `y`, because this item is
            // anchored: an anchor owns the position it sets, so animating `y` underneath one is a
            // binding the anchor overwrites on its next update. DropPanel gets away with `y`
            // because its own anchor is the opposite edge.
            transform: Translate {
                y: content.shown ? 0 : (Style.t.enterMode === "float" ? Style.t.enterSlide : (Style.t.enterMode === "slide" ? -Style.t.enterSlide : 0))

                Behavior on y {
                    NumberAnimation {
                        duration: Style.t.animEnter
                        easing.type: Style.t.easing
                        easing.bezierCurve: Style.t.easingCurve
                    }
                }
            }

            Behavior on opacity {
                NumberAnimation {
                    duration: Style.t.animEnter
                    easing.type: Style.t.easing
                    easing.bezierCurve: Style.t.easingCurve
                }
            }

            Behavior on scale {
                NumberAnimation {
                    duration: Style.t.animEnter
                    easing.type: Style.t.easing
                    easing.bezierCurve: Style.t.easingCurve
                }
            }

            ColumnLayout {
                id: column

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: Theme.spaceCard

                // Big, and above the panel rather than inside it. The time is what you look at
                // while the machine is locked; the panel is what you use once you have decided to
                // unlock it, so the two are different kinds of thing and do not share a surface.
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    // 12-hour, matching the bar's clock pill and the greeter's. This was
                    // the one clock in the shell still on a 24-hour face.
                    text: Qt.formatDateTime(clock.date, "h:mm AP")
                    color: Theme.fg
                    font.family: Theme.monoFamily
                    font.pixelSize: 72
                    font.weight: Font.Light
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.bottomMargin: Theme.spaceCard
                    text: Qt.formatDateTime(clock.date, "dddd d MMMM")
                    color: Theme.fgDim
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.textBody
                }

                // The panel. `screen` is deliberately not handed down: Surface would then sample
                // and blur the wallpaper a second time, inside a rectangle that is already sitting
                // on a blurred copy of it. What the fill composites over here is the backdrop
                // above, which is the same image with the same treatment -- so a frosted style
                // reads frosted without paying for the sample twice.
                Item {
                    id: panel

                    Layout.fillWidth: true
                    implicitHeight: body.implicitHeight + Theme.padPanel * 2

                    Surface {
                        anchors.fill: parent
                        role: Surface.Role.Panel
                    }

                    ColumnLayout {
                        id: body

                        anchors {
                            left: parent.left
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                            margins: Theme.padPanel
                        }
                        spacing: Theme.spaceCard

                        // Media, when something is playing. Nice rather than necessary, and cheap
                        // because Mpris is already wired for the bar -- but genuinely useful:
                        // skipping a track without unlocking is the main thing anyone wants from a
                        // lock screen besides the time.
                        MediaControls {
                            Layout.fillWidth: true
                            visible: player !== null
                        }

                        Field {
                            id: password

                            Layout.fillWidth: true
                            Layout.preferredHeight: 34

                            icon: "lock"
                            placeholder: Lock.authenticating ? "Checking…" : "Password"
                            password: true
                            available: !Lock.authenticating

                            onAccepted: {
                                if (password.text.length)
                                    Lock.authenticate(password.text);
                            }
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.preferredHeight: 16
                            text: Lock.message
                            color: Lock.messageIsError ? Theme.bad : Theme.fgDim
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.textMeta
                        }

                        // The one thing worth reporting from the machine itself: whether it is
                        // going to run out of battery while locked. Glyph and value share the
                        // tight readout gap the bar uses, and the AC note is separated by the
                        // shell's own punctuation rather than a "·" typed into the string.
                        RowLayout {
                            Layout.alignment: Qt.AlignHCenter
                            spacing: Theme.gapTight

                            RowLayout {
                                spacing: Theme.barReadoutGap

                                MaterialIcon {
                                    Layout.alignment: Qt.AlignVCenter
                                    name: G14.battery.status === "Charging" ? "battery_charging_full" : "battery_full"
                                    size: Theme.iconSize
                                    color: lock.batteryColor
                                }

                                Text {
                                    text: lock.batteryCapacity + "%"
                                    color: Theme.fgDim
                                    font.family: Theme.monoFamily
                                    font.pixelSize: Theme.textMeta
                                }
                            }

                            Dot {
                                Layout.alignment: Qt.AlignVCenter
                                visible: G14.battery.on_ac === true
                                tint: Theme.fgDim
                            }

                            Text {
                                visible: G14.battery.on_ac === true
                                text: "on AC"
                                color: Theme.fgDim
                                font.family: Theme.monoFamily
                                font.pixelSize: Theme.textMeta
                            }
                        }
                    }
                }
            }
        }

        // Cleared on every completed attempt, so a rejected password does not stay in the box
        // for the next one -- and so a shoulder-surfer cannot count the characters.
        Connections {
            target: Lock
            function onAuthenticatingChanged() {
                if (!Lock.authenticating) {
                    password.text = "";
                    password.input.forceActiveFocus();
                }
            }
        }

        // Taken when the surface appears, not when it is constructed: the surface is created once
        // and shown many times.
        Component.onCompleted: password.input.forceActiveFocus()
    }
}
