import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.Config
import qs.Services
import qs.Widgets

// The login screen.
//
// Zephyr's own greeter, replacing dms-greeter -- the last DMS process on the machine and
// the one surface the user saw before the shell that replaced DMS everywhere else. It is
// not a lookalike: this file imports the same Config, the same Style engine and the same
// Widgets the Hub does, so the login screen is Architectural, Vitreous or Atmospheric
// exactly as the desktop behind it is, from the same tokens and the same tweak sliders.
//
// What makes that possible is that greetd runs a compositor and this is a layer surface
// inside it, the same as every other panel in the shell -- see bin/zephyr-greeter for the
// niri session that hosts it and the palette snapshot that feeds Colors.
//
// One instance, on the first output, while the wallpaper is drawn on all of them. A form
// per monitor would be two password fields fighting over one keyboard, and at the greeter
// there is no focused output to prefer -- nothing has been focused yet.
PanelWindow {
    id: win

    screen: Quickshell.screens[0] ?? null
    color: "transparent"

    WlrLayershell.namespace: "zephyr-greeter"
    WlrLayershell.layer: WlrLayer.Overlay

    // Unconditional, unlike the drop panels: there is nothing else on this screen to hand
    // the keyboard to, and the field has to take a keystroke without a click first.
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    exclusionMode: ExclusionMode.Ignore

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    Item {
        id: content

        anchors.centerIn: parent
        width: 380
        height: column.implicitHeight

        // The style's own entrance, the same three modes DropPanel runs. The slide goes
        // through a Translate because this item is anchored, and an anchor owns the
        // position it sets -- animating `y` under one is a binding the anchor overwrites.
        property bool shown: false
        Component.onCompleted: content.shown = true

        opacity: content.shown ? 1 : 0
        scale: content.shown ? 1 : (Style.t.enterMode === "dissolve" ? Style.t.enterScale : 1)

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

            // Above the panel rather than inside it, exactly as on the lock screen: the
            // time is what you look at, the panel is what you use.
            Text {
                Layout.alignment: Qt.AlignHCenter
                // 12-hour, because the bar's clock pill is (Modules/Bar/Clock.qml). Two
                // surfaces of one shell disagreeing about what time it is reads as two
                // different programs, which is the whole thing this greeter exists to
                // stop.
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

            Item {
                id: panel

                Layout.fillWidth: true
                implicitHeight: body.implicitHeight + Theme.padPanel * 2

                Surface {
                    anchors.fill: parent
                    role: Surface.Role.Panel
                    screen: win.screen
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

                    // ---- who ----------------------------------------------
                    // The account, as an identity badge and a name. A badge rather than a
                    // photograph: an avatar would have to be copied out of a home directory
                    // this process cannot read, and a face that is missing on a fresh
                    // account reads worse than a glyph that was never going to be one.
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Theme.gapGroup

                        Badge {
                            size: 30
                            icon: "person"
                            identity: true
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            Text {
                                Layout.fillWidth: true
                                text: Greeter.selectedUserEntry?.label ?? "No account"
                                color: Theme.fg
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.textBody
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }

                            // The account name under the real name, and only when they
                            // differ. GECOS is empty on most accounts made by hand, in which
                            // case the label above already *is* the account name -- and a
                            // panel that says "akaswan" twice reads as a rendering fault.
                            Text {
                                Layout.fillWidth: true
                                visible: Greeter.selectedUserEntry !== null && Greeter.selectedUserEntry.label !== Greeter.selectedUser
                                text: Greeter.selectedUser
                                color: Theme.fgDim
                                font.family: Theme.monoFamily
                                font.pixelSize: Theme.textMeta
                                elide: Text.ElideRight
                            }
                        }
                    }

                    // Only when there is a choice to make. One account is the normal case on
                    // a personal machine, and a picker with a single option in it is a
                    // control that cannot do anything.
                    Segmented {
                        Layout.fillWidth: true
                        visible: Greeter.users.length > 1
                        options: Greeter.users.map(u => ({
                                    label: u.label,
                                    value: u.name
                                }))
                        current: Greeter.selectedUser
                        available: !Greeter.busy
                        onSelected: value => Greeter.selectedUser = value
                    }

                    // ---- the password -------------------------------------
                    Field {
                        id: password

                        Layout.fillWidth: true
                        Layout.preferredHeight: 34

                        icon: "lock"
                        placeholder: Greeter.busy ? "Checking…" : "Password"
                        password: true
                        available: !Greeter.busy && Greeter.available && Greeter.selectedUser !== ""

                        onAccepted: {
                            if (password.text.length === 0)
                                return;
                            Greeter.rememberSelection();
                            Greeter.authenticate(password.text);
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 16
                        horizontalAlignment: Text.AlignHCenter
                        text: Greeter.available ? Greeter.message : "greetd is not running"
                        color: (Greeter.messageIsError || !Greeter.available) ? Theme.bad : Theme.fgDim
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.textMeta
                        elide: Text.ElideRight
                    }

                    // ---- the session --------------------------------------
                    Segmented {
                        Layout.fillWidth: true
                        visible: Greeter.sessions.length > 1
                        options: Greeter.sessions.map((s, i) => ({
                                    label: s.name,
                                    value: i
                                }))
                        current: Greeter.sessionIndex
                        available: !Greeter.busy
                        onSelected: value => Greeter.sessionIndex = value
                    }

                    // ---- the machine --------------------------------------
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Theme.gapTight

                        Note {
                            Layout.fillWidth: true
                            text: Greeter.selectedSession ? "Session · " + Greeter.selectedSession.name : "No session found"
                        }

                        IconButton {
                            size: 26
                            icon: "bedtime"
                            available: !Greeter.busy
                            onClicked: Quickshell.execDetached(["systemctl", "suspend"])
                        }

                        IconButton {
                            size: 26
                            icon: "restart_alt"
                            available: !Greeter.busy
                            onClicked: Quickshell.execDetached(["systemctl", "reboot"])
                        }

                        IconButton {
                            size: 26
                            icon: "power_settings_new"
                            danger: true
                            available: !Greeter.busy
                            onClicked: Quickshell.execDetached(["systemctl", "poweroff"])
                        }
                    }
                }
            }
        }
    }

    // Cleared on every completed attempt, so a rejected password does not stay in the box
    // for the next one -- and so a shoulder-surfer cannot count the characters.
    Connections {
        target: Greeter

        function onBusyChanged() {
            if (Greeter.busy)
                return;
            password.text = "";
            password.input.forceActiveFocus();
        }
    }

    Component.onCompleted: password.input.forceActiveFocus()
}
