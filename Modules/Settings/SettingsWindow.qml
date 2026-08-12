import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.Config
import qs.Services
import qs.Widgets

// Settings. Its own surface rather than a Hub page, and SPEC §4.17 is explicit about why: the
// scope is too wide for the Hub's two columns, and it is not a glance surface -- it is a
// destination you open, change something in, and close.
//
// The scope is also much larger than "shell preferences". niri has no settings app of its own,
// and hand-editing config.kdl is the only alternative today, so this is effectively a GUI over
// the parts of niri's config that matter day to day: displays, gaps, radius, mouse and trackpad,
// per-mode idle timeouts. What that writes goes into one generated file niri includes last (see
// Services/NiriWrite.qml) rather than into the file the user wrote by hand.
PanelWindow {
    id: win

    // Hold the layer surface until the exit motion has completed. Without this
    // flag the close action unmaps the window before opacity can animate.
    readonly property bool shouldShow: Panels.settingsOpen
    property bool rendered: false

    visible: win.shouldShow || win.rendered

    onShouldShowChanged: {
        if (win.shouldShow) {
            win.rendered = true;
            retire.stop();
        } else if (win.rendered) {
            retire.restart();
        }
    }

    Timer {
        id: retire

        interval: shell.exitMs
        repeat: false
        onTriggered: {
            if (!win.shouldShow)
                win.rendered = false;
        }
    }

    WlrLayershell.namespace: "zephyr-settings"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    // The open action snapshots niri's focused output, rather than inheriting
    // the last drop-panel's screen.
    screen: Panels.settingsScreen

    color: "transparent"
    exclusionMode: ExclusionMode.Ignore

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    readonly property var pages: [
        {
            id: "style",
            label: "Style",
            icon: "palette"
        },
        {
            id: "theme",
            label: "Theme",
            icon: "colorize"
        },
        {
            id: "displays",
            label: "Displays",
            icon: "desktop_windows"
        },
        {
            id: "layout",
            label: "Layout",
            icon: "grid_view"
        },
        {
            id: "input",
            label: "Input",
            icon: "mouse"
        },
        {
            id: "power",
            label: "Power & idle",
            icon: "bedtime"
        },
        {
            id: "hardware",
            label: "Hardware",
            icon: "laptop_chromebook"
        },
        {
            id: "notifications",
            label: "Notifications",
            icon: "notifications"
        },
        {
            id: "bar",
            label: "Bar",
            icon: "space_dashboard"
        },
        {
            id: "keybinds",
            label: "Keybinds",
            icon: "keyboard"
        },
        {
            id: "launcher",
            label: "Launcher",
            icon: "search"
        }
    ]

    MouseArea {
        anchors.fill: parent
        onPressed: Panels.settingsOpen = false
    }

    Item {
        id: shell

        anchors.centerIn: parent
        width: Theme.settingsWidth
        height: Theme.settingsHeight

        opacity: win.shouldShow ? 1 : 0
        scale: win.shouldShow ? 1 : 0.98

        // Short even in Atmospheric. The style's slow dissolve is its signature on a surface you
        // glance at; on a destination you are about to work in, it is a wait.
        readonly property int enterMs: Math.min(240, Style.t.animEnter)
        readonly property int exitMs: Math.min(220, Style.t.animExit)

        Behavior on opacity {
            NumberAnimation {
                duration: win.shouldShow ? shell.enterMs : shell.exitMs
                easing.type: Easing.OutCubic
            }
        }
        Behavior on scale {
            NumberAnimation {
                duration: win.shouldShow ? shell.enterMs : shell.exitMs
                easing.type: Easing.OutCubic
            }
        }

        focus: win.shouldShow
        Keys.onEscapePressed: Panels.settingsOpen = false

        MouseArea {
            anchors.fill: parent
            onPressed: mouse => mouse.accepted = true
        }

        Surface {
            anchors.fill: parent
            role: Surface.Role.Panel
            screen: win.screen
        }

        RowLayout {
            anchors.fill: parent
            anchors.margins: Theme.padPanel
            spacing: Theme.spaceCard

            // ---- nav ----
            ColumnLayout {
                // A ColumnLayout defaults Layout.fillWidth to true (nested layout types do, unlike
                // plain Items), so without this override the nav column competes with the page area
                // for the RowLayout's leftover width instead of staying pinned at 190.
                Layout.preferredWidth: 190
                Layout.fillWidth: false
                Layout.fillHeight: true
                spacing: 2

                RowLayout {
                    Layout.fillWidth: true
                    Layout.bottomMargin: Theme.gapGroup
                    spacing: Theme.gapTight

                    MaterialIcon {
                        name: "settings"
                        size: 15
                        color: Theme.fgDim
                    }

                    GroupLabel {
                        Layout.fillWidth: true
                        text: "Zephyr"
                    }

                    IconButton {
                        size: 22
                        icon: "close"
                        onClicked: Panels.settingsOpen = false
                    }
                }

                Repeater {
                    model: win.pages

                    delegate: ListRow {
                        required property var modelData
                        required property int index

                        icon: modelData.icon
                        label: modelData.label
                        on: Panels.settingsPage === modelData.id
                        filled: false
                        last: index === win.pages.length - 1
                        onClicked: Panels.settingsPage = modelData.id
                    }
                }

                Item {
                    Layout.fillHeight: true
                }

                // Where the loop is either closed or not. A Settings page whose controls silently
                // do nothing because config.kdl never included the generated file is the worst
                // possible version of this feature, so the state is stated rather than assumed.
                Note {
                    Layout.fillWidth: true
                    visible: !NiriWrite.included
                    text: "niri isn't including zephyr.kdl yet — add\ninclude \"zephyr.kdl\"\nto your config.kdl for the display, layout and input pages to take effect."
                }
            }

            // ---- page ----
            // A Loader, so only the page you are looking at exists. Several of these pages poll
            // (Displays reads niri's output list, Hardware reads asusd) and building all ten to
            // show one would have every poller running at once.
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                Well {
                    anchors.fill: parent
                    pad: Theme.padPanel

                    Loader {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        source: {
                            const pages = {
                                theme: "ThemePage.qml",
                                displays: "DisplaysPage.qml",
                                layout: "LayoutPage.qml",
                                input: "InputPage.qml",
                                power: "PowerPage.qml",
                                hardware: "HardwarePage.qml",
                                notifications: "NotificationsPage.qml",
                                bar: "BarPage.qml",
                                keybinds: "KeybindsPage.qml",
                                launcher: "LauncherPage.qml",
                                style: "StylePage.qml"
                            };
                            return "file://" + Quickshell.shellDir + "/Modules/Settings/" + (pages[Panels.settingsPage] ?? "StylePage.qml");
                        }
                    }
                }
            }
        }
    }
}
