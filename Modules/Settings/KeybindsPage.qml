import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Config
import qs.Services
import qs.Widgets

// A read-only cheat sheet over niri's own binds, plus the IPC calls the shell exposes.
//
// Read-only on purpose. SPEC §4.17 puts an *editable* keybind UI out of scope given the size of
// niri's binds block, and that judgement holds: rewriting binds would mean either parsing and
// re-emitting arbitrary hand-written KDL (which is the problem NiriWrite exists to avoid) or moving
// every bind into the generated file, which would take them out of the file the user actually
// maintains them in.
//
// So this reads config.kdl and lists what is there. The second half is the part that is genuinely
// useful and could not be found any other way: what the shell will answer if you bind a key to it.
Flickable {
    id: root

    Layout.fillWidth: true
    Layout.fillHeight: true
    implicitHeight: Math.min(contentHeight, Theme.settingsHeight - Theme.padPanel * 4)
    contentWidth: width
    contentHeight: layout.implicitHeight
    clip: true
    flickableDirection: Flickable.VerticalFlick
    boundsBehavior: Flickable.StopAtBounds
    acceptedButtons: Qt.LeftButton

    FileView {
        id: config
        path: Quickshell.env("HOME") + "/.config/niri/config.kdl"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }

    // The same brace-counting approach NiriConfig uses, scoped to one block. Not a general KDL
    // parser and not trying to be: it looks for `Mod+X { action; }` lines inside `binds { }` and
    // ignores anything it does not recognise, which is the correct failure mode for a cheat sheet.
    readonly property var binds: {
        const text = String(config.text() ?? "").replace(/\/\/[^\n]*/g, "");
        const start = text.search(/(^|\n)[ \t]*binds[ \t]*\{/);
        if (start < 0)
            return [];

        let i = text.indexOf("{", start) + 1;
        let depth = 1;
        const body = [];
        while (i < text.length && depth > 0) {
            if (text[i] === "{")
                depth++;
            else if (text[i] === "}")
                depth--;
            if (depth > 0)
                body.push(text[i]);
            i++;
        }

        const out = [];
        const re = /(^|\n)[ \t]*([A-Za-z0-9+_]+)[ \t]*(?:repeat=[a-z]+[ \t]*)*\{([^}]*)\}/g;
        let m;
        const src = body.join("");
        while ((m = re.exec(src)) !== null) {
            const keys = m[2];
            const action = m[3].trim().replace(/;\s*$/, "").replace(/\s+/g, " ");
            if (!keys || !action)
                continue;
            out.push({
                keys: keys,
                action: action
            });
        }
        return out;
    }

    readonly property var shellCalls: [
        {
            call: "launcher",
            what: "Open the launcher"
        },
        {
            call: "hub",
            what: "Toggle the control centre"
        },
        {
            call: "g14",
            what: "Toggle the machine panel"
        },
        {
            call: "notifications",
            what: "Toggle the notification panel"
        },
        {
            call: "settings",
            what: "Open Settings"
        },
        {
            call: "power",
            what: "Open the power menu"
        },
        {
            call: "lock",
            what: "Lock the session"
        },
        {
            call: "dnd",
            what: "Toggle do-not-disturb"
        },
        {
            call: "volume up|down|mute",
            what: "Volume, with the OSD"
        },
        {
            call: "mic",
            what: "Toggle mic mute"
        },
        {
            call: "brightness up|down",
            what: "Backlight, with the OSD"
        },
        {
            call: "sleepDisplays",
            what: "Blank the displays now"
        },
        {
            call: "reload",
            what: "Reload the shell"
        }
    ]

    ColumnLayout {
        id: layout

        width: root.width
        spacing: Theme.spaceCard

        GroupLabel {
            text: "Shell actions"
        }

        Note {
            text: "Bind these in niri's own binds block: spawn \"qs\" \"-c\" \"zephyr\" \"ipc\" \"call\" \"shell\" \"<action>\". The compositor owns the keymap; a layer surface only gets keys while it holds focus, and these deliberately don't."
        }

        Repeater {
            model: root.shellCalls

            delegate: ListRow {
                required property var modelData
                required property int index

                icon: "terminal"
                label: "shell " + modelData.call
                sub: modelData.what
                interactive: false
                filled: false
                last: index === root.shellCalls.length - 1
            }
        }

        GroupLabel {
            Layout.topMargin: Theme.gapGroup
            text: "Your niri binds"
        }

        // Capped, and it says so. niri's binds block on this machine is long, and a settings page is not
        // where anyone reads all of it.
        Repeater {
            model: root.binds.slice(0, 40)

            delegate: RowLayout {
                required property var modelData

                Layout.fillWidth: true
                spacing: Theme.gapGroup

                Text {
                    Layout.preferredWidth: 190
                    text: modelData.keys.replace(/\+/g, " + ")
                    color: Theme.accent
                    font.family: Theme.monoFamily
                    font.pixelSize: Theme.textMeta
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                Text {
                    Layout.fillWidth: true
                    text: modelData.action
                    color: Theme.fgDim
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.textMeta
                    elide: Text.ElideRight
                }
            }
        }

        Note {
            visible: root.binds.length > 40
            text: "+" + (root.binds.length - 40) + " more in config.kdl"
        }

        Note {
            visible: root.binds.length === 0
            centered: true
            text: "Couldn't read a binds block out of config.kdl"
        }

        Item {
            Layout.fillHeight: true
        }

        Note {
            text: "Read-only. Binds stay in the file you maintain them in — Zephyr only ever writes zephyr.kdl."
        }
    }
}
