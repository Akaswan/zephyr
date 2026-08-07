import QtQuick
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
WlSessionLock {
    id: lock

    locked: Lock.locked

    readonly property int batteryCapacity: G14.battery.capacity ?? 0
    readonly property color batteryColor: Theme.batteryColor(lock.batteryCapacity)

    WlSessionLockSurface {
        id: surface

        color: "transparent"

        // The wallpaper again, blurred hard and darkened. Its own copy rather than sampling the
        // shared one, and for once that is right: this surface covers the whole output, so there
        // is no sub-rect to sample, and it exists for seconds at a time rather than for the life
        // of the session.
        Image {
            anchors.fill: parent
            source: Wallpaper.pathFor(surface.screen) ? "file://" + Wallpaper.pathFor(surface.screen) : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            sourceSize.width: Math.round(surface.width / 2)
            sourceSize.height: Math.round(surface.height / 2)
        }

        Rectangle {
            anchors.fill: parent
            color: Theme.alpha(Colors.background, 0.82)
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

        ColumnLayout {
            anchors.centerIn: parent
            width: 360
            spacing: Theme.spaceCard

            // Big, and above the field rather than beside it. The time is what you look at while
            // the machine is locked; the field is what you use once you have decided to unlock it.
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: Qt.formatDateTime(clock.date, "HH:mm")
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

            // Media, when something is playing. Nice rather than necessary, and cheap because
            // Mpris is already wired for the bar -- but genuinely useful: skipping a track without
            // unlocking is the main thing anyone wants from a lock screen besides the time.
            MediaControls {
                Layout.fillWidth: true
                visible: player !== null
            }

            Item {
                Layout.fillWidth: true
                implicitHeight: 34

                Field {
                    id: password

                    anchors.fill: parent
                    icon: "lock"
                    placeholder: Lock.authenticating ? "Checking…" : "Password"
                    password: true
                    available: !Lock.authenticating

                    onAccepted: {
                        if (password.text.length)
                            Lock.authenticate(password.text);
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

            Text {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredHeight: 16
                text: Lock.message
                color: Lock.messageIsError ? Theme.bad : Theme.fgDim
                font.family: Theme.fontFamily
                font.pixelSize: Theme.textMeta
            }

            // The one thing worth reporting from the machine itself: whether it is going to run
            // out of battery while locked.
            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: Theme.gapTight

                MaterialIcon {
                    name: G14.battery.status === "Charging" ? "battery_charging_full" : "battery_full"
                    size: 13
                    color: lock.batteryColor
                }

                Text {
                    text: lock.batteryCapacity + "%" + (G14.battery.on_ac ? " · on AC" : "")
                    color: Theme.fgDim
                    font.family: Theme.monoFamily
                    font.pixelSize: Theme.textMeta
                }
            }
        }

        // Taken when the surface appears, not when it is constructed: the surface is created once
        // and shown many times.
        Component.onCompleted: password.input.forceActiveFocus()
    }
}
