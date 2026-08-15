import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Config
import qs.Services
import qs.Widgets

// The keybind editor: change a bind, add one, delete one.
//
// This page used to be a read-only cheat sheet, and the comment at the top of it explained
// at length why editing was out of scope -- rewriting binds would mean either re-emitting
// arbitrary hand-written KDL or moving every bind into a generated file, and both of those
// take the binds out of the file the user maintains. That reasoning was sound and the
// conclusion drawn from it was too narrow: a bind is one line, so it can be edited as one
// line, leaving every other byte of the file alone. Services/Binds.qml is that, and this is
// the UI over it.
//
// What is on screen is therefore the real contents of config.kdl and whatever binds file it
// includes, in include order, with the shadowed duplicates called out rather than hidden --
// niri takes the first bind it finds for a key, so a later duplicate is a line that is
// present and does nothing, which is exactly what someone opens this page to explain.
//
// Nothing reaches either file until `niri validate` has accepted the line on its own, so a
// typo is a message under the editor rather than a compositor that has stopped reloading.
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

    WheelBoost {
        flick: root
    }

    // ---- editor state ------------------------------------------------------
    //
    // All of it lives here rather than in the editor itself, because the editor is loaded by
    // an Expander and an Expander tears its content down when it closes. Only one editor is
    // ever open -- the add form or one row's -- so one set of fields is enough, and keeping
    // them here is also what lets a capture write into a field the form has not built yet.

    property bool adding: false
    property var editTarget: null
    property string editWhich: Binds.defaultTarget

    property string dKey: ""
    property string dAction: ""
    property string dTitle: ""
    property bool dLocked: false
    property bool dNoRepeat: false
    property var dExtra: []

    property bool capturing: false
    property string error: ""

    // Two-step delete. A bind is a line in a file the user wrote, and a row of one-click
    // delete buttons beside a scrollable list is one mis-aimed click from losing one.
    property string armed: ""

    readonly property bool editorOpen: root.adding || root.editTarget !== null

    function rowId(entry: var): string {
        return entry.which + ":" + entry.line;
    }

    function isEditing(entry: var): bool {
        return root.editTarget !== null && root.editTarget.which === entry.which && root.editTarget.line === entry.line;
    }

    function startAdd(action: string) {
        root.editTarget = null;
        root.editWhich = Binds.defaultTarget;
        root.dKey = "";
        root.dAction = action ?? "";
        root.dTitle = "";
        root.dLocked = false;
        root.dNoRepeat = false;
        root.dExtra = [];
        root.capturing = false;
        root.error = "";
        root.armed = "";
        root.adding = true;
    }

    function startEdit(entry: var) {
        root.adding = false;
        root.editWhich = entry.which;
        root.dKey = entry.key;
        root.dAction = entry.action;
        root.dTitle = entry.title;
        root.dLocked = Binds.hasAttr(entry, "allow-when-locked", "true");
        root.dNoRepeat = Binds.hasAttr(entry, "repeat", "false");
        root.dExtra = Binds.extraAttrs(entry);
        root.capturing = false;
        root.error = "";
        root.armed = "";
        root.editTarget = entry;
    }

    function closeEditor() {
        root.adding = false;
        root.editTarget = null;
        root.capturing = false;
        root.error = "";
    }

    function commit() {
        const spec = {
            key: root.dKey.trim(),
            action: root.dAction.trim(),
            title: root.dTitle.trim(),
            allowWhenLocked: root.dLocked,
            noRepeat: root.dNoRepeat,
            extraAttrs: root.dExtra
        };
        if (!spec.key || !spec.action) {
            root.error = "A bind needs both a key and an action.";
            return;
        }
        if (root.editTarget)
            Binds.update(root.editTarget, spec);
        else
            Binds.add(root.editWhich, spec);
    }

    function removeRow(entry: var) {
        root.armed = "";
        if (root.isEditing(entry))
            root.closeEditor();
        Binds.remove(entry);
    }

    Connections {
        target: Binds

        function onSaved() {
            root.closeEditor();
        }

        function onFailed(message) {
            root.error = message;
        }
    }

    Timer {
        id: disarm

        interval: 3000
        onTriggered: root.armed = ""
    }

    // The line numbers every open editor is addressed by belong to the text they were
    // parsed from. A hand edit to the file underneath renumbers everything, so the editor
    // closes rather than writing to whatever now sits on that line -- Binds re-checks
    // before every write too, but closing is the honest thing to show.
    Connections {
        target: Binds

        function onBindsChanged() {
            if (root.editTarget)
                root.closeEditor();
        }
    }

    // ---- the editor --------------------------------------------------------
    //
    // A Component rather than an inline `component`, deliberately: inline components cannot
    // see the enclosing file's ids (see StylePage), and this one is nothing but a view onto
    // root's fields. Shared by the add form and by whichever row is being edited, which is
    // safe because only one of those is ever expanded.
    Component {
        id: editorForm

        ColumnLayout {
            id: editorRoot

            spacing: Theme.gapGroup

            // The form itself is the key grabber. Capture has to happen while none of the
            // fields hold focus -- otherwise every captured combination is also typed into
            // one of them -- and a zero-height Item to hold the focus instead would still
            // cost the layout a spacing gap, so the focus lands here.
            Keys.onPressed: event => {
                if (!root.capturing)
                    return;
                event.accepted = true;
                if (event.key === Qt.Key_Escape && event.modifiers === Qt.NoModifier) {
                    root.capturing = false;
                    return;
                }
                if (Binds.isModifierKey(event.key))
                    return;

                const combo = Binds.comboName(event.key, event.modifiers);
                if (!combo)
                    return;
                root.dKey = combo;
                root.capturing = false;
            }

            // Clicking into a field takes the focus away, which ends the capture -- the
            // alternative is a form that claims to be listening while every keystroke goes
            // somewhere else.
            onActiveFocusChanged: {
                if (!editorRoot.activeFocus)
                    root.capturing = false;
            }

            Connections {
                target: root

                function onCapturingChanged() {
                    if (root.capturing)
                        editorRoot.forceActiveFocus();
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.gapGroup

                GroupLabel {
                    // GroupLabel fills width by default, and in a row beside a field that
                    // means the label takes every spare pixel and the field collapses to
                    // nothing. Same trap SettingsWindow's nav column documents.
                    Layout.fillWidth: false
                    Layout.preferredWidth: 64
                    micro: true
                    text: "Key"
                }

                Field {
                    id: keyField

                    Layout.fillWidth: true
                    icon: "keyboard"
                    placeholder: "Mod+Shift+P"
                    text: root.dKey

                    // The Groove problem in a different widget: a TextInput drops its text
                    // binding the moment it is typed into, and capture writes dKey from
                    // outside. Push it back in rather than relying on the binding.
                    Connections {
                        target: root

                        function onDKeyChanged() {
                            keyField.text = root.dKey;
                        }
                    }

                    onEdited: text => root.dKey = text
                    onAccepted: root.commit()
                    onCancelled: root.closeEditor()
                }

                Chip {
                    icon: root.capturing ? "close" : "keyboard_alt"
                    label: root.capturing ? "Cancel" : "Press keys"
                    primary: root.capturing
                    onClicked: root.capturing = !root.capturing
                }
            }

            Note {
                visible: root.capturing
                text: "Press the shortcut now — Esc to stop. A combination niri already binds never reaches this window, so to reuse one, type its name instead."
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.gapGroup

                GroupLabel {
                    Layout.fillWidth: false
                    Layout.preferredWidth: 64
                    micro: true
                    text: "Action"
                }

                Field {
                    id: actionField

                    Layout.fillWidth: true
                    icon: "bolt"
                    placeholder: "close-window"
                    text: root.dAction

                    onEdited: text => root.dAction = text
                    onAccepted: root.commit()
                    onCancelled: root.closeEditor()
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.gapGroup

                GroupLabel {
                    Layout.fillWidth: false
                    Layout.preferredWidth: 64
                    micro: true
                    text: "Name"
                }

                Field {
                    id: titleField

                    Layout.fillWidth: true
                    icon: "label"
                    placeholder: "Shown in niri's hotkey overlay"
                    text: root.dTitle

                    onEdited: text => root.dTitle = text
                    onAccepted: root.commit()
                    onCancelled: root.closeEditor()
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.gapGroup

                Chip {
                    icon: "lock_open_right"
                    label: "Works when locked"
                    primary: root.dLocked
                    onClicked: root.dLocked = !root.dLocked
                }

                Chip {
                    icon: "repeat"
                    label: "No key repeat"
                    primary: root.dNoRepeat
                    onClicked: root.dNoRepeat = !root.dNoRepeat
                }

                Item {
                    Layout.fillWidth: true
                }
            }

            // niri does not treat a duplicate as an error -- it takes the first bind it
            // loads and the rest are dead lines -- so this is a warning, not a block.
            Note {
                readonly property var clash: root.dKey ? Binds.conflict(root.dKey.trim(), root.editTarget) : null

                visible: clash !== null
                color: Theme.warn
                text: clash ? ("Already bound in " + Binds.fileName(clash.which) + ": " + clash.action) : ""
            }

            Note {
                visible: root.error !== ""
                color: Theme.bad
                text: root.error
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.gapGroup

                Note {
                    Layout.fillWidth: true
                    text: (root.editTarget ? "Rewrites one line in " : "Appends one line to ") + Binds.fileName(root.editWhich)
                }

                Chip {
                    icon: "close"
                    label: "Cancel"
                    onClicked: root.closeEditor()
                }

                Chip {
                    icon: "check"
                    label: root.editTarget ? "Save" : "Add"
                    primary: true
                    onClicked: root.commit()
                }
            }
        }
    }

    // ---- one bind ----------------------------------------------------------
    //
    // Not a ListRow: the key has to be mono and accented and the action does not, which is
    // one Text too many for that widget's label/sub pair. Everything else about it -- the
    // Row surface, the hairline, no press scaling -- is copied from ListRow so a bind row
    // sits in the same list vocabulary as the rest of Settings.
    component BindRow: Item {
        id: bindRow

        required property var entry
        property bool editing: false
        property bool armed: false

        signal edit
        signal armDelete
        signal confirmDelete

        Layout.fillWidth: true
        implicitHeight: Math.max(30, rowContent.implicitHeight + Theme.padWell * 2)

        Surface {
            id: rowSurface

            anchors.fill: parent
            role: Surface.Role.Row
            on: bindRow.editing
            hovered: rowMouse.containsMouse
            pressed: rowMouse.pressed
            scalesOnPress: false
        }

        Rectangle {
            visible: Style.t.rowHairline && !bindRow.editing
            anchors {
                left: parent.left
                right: parent.right
                bottom: parent.bottom
            }
            height: 1
            color: Theme.alpha(Theme.outline, 0.45)
        }

        RowLayout {
            id: rowContent

            anchors.fill: parent
            anchors.leftMargin: Theme.padWell
            anchors.rightMargin: Theme.padWell
            spacing: Theme.gapGroup

            Text {
                Layout.preferredWidth: 176
                text: bindRow.entry.key.replace(/\+/g, " + ")
                // A shadowed bind is a line that will never fire. It reads as struck
                // through rather than merely dim, because dim is what this page uses for
                // ordinary secondary text.
                color: bindRow.entry.shadowed ? Theme.fgDim : Theme.accent
                font.family: Theme.monoFamily
                font.pixelSize: Theme.textMeta
                font.weight: Font.DemiBold
                font.strikeout: bindRow.entry.shadowed
                elide: Text.ElideRight
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    Layout.fillWidth: true
                    text: bindRow.entry.action
                    color: bindRow.entry.shadowed ? Theme.fgDim : rowSurface.contentColor
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.textMeta
                    elide: Text.ElideRight
                }

                Text {
                    Layout.fillWidth: true
                    visible: bindRow.entry.shadowed
                    text: "Never fires — config.kdl binds this key first"
                    color: Theme.warn
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.textMeta
                    elide: Text.ElideRight
                }
            }

            IconButton {
                size: 22
                icon: "edit"
                on: bindRow.editing
                onClicked: bindRow.edit()
            }

            IconButton {
                size: 22
                icon: bindRow.armed ? "delete_forever" : "delete"
                danger: bindRow.armed
                onClicked: bindRow.armed ? bindRow.confirmDelete() : bindRow.armDelete()
            }
        }

        MouseArea {
            id: rowMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: bindRow.edit()
        }
    }

    // ---- the shell's own IPC surface ---------------------------------------
    //
    // Kept from the cheat sheet, because it is the half that could not be found any other
    // way: what the shell will answer if you bind a key to it. Each one can now start a
    // bind pre-filled with its spawn line, which is the only part of this page's syntax
    // anybody would have to look up.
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
            call: "calendar",
            what: "Toggle the calendar panel"
        },
        {
            call: "media",
            what: "Toggle the media panel"
        },
        {
            call: "clipboard",
            what: "Open the Hub on clipboard history"
        },
        {
            call: "files",
            what: "Open the file manager"
        },
        {
            call: "settings",
            what: "Open Settings"
        },
        {
            call: "tasks",
            what: "Open the process table"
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
            call: "player play-pause|next|previous|stop",
            what: "The active media player"
        },
        {
            call: "playerVolume up|down",
            what: "The player's own volume"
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

    // `shell volume up` -> spawn "qs" "-c" "zephyr" "ipc" "call" "shell" "volume" "up".
    // The first alternative of a `a|b|c` placeholder, so the pre-filled line is a bind that
    // works rather than one that needs the syntax fixed before it will validate.
    function spawnFor(call: string): string {
        const words = String(call).split(" ").map(w => w.split("|")[0]);
        const args = ["qs", "-c", "zephyr", "ipc", "call", "shell"].concat(words);
        return "spawn " + args.map(a => Binds.quote(a)).join(" ");
    }

    readonly property var configBinds: Binds.binds.filter(b => b.which === "config")
    readonly property var includeBinds: Binds.binds.filter(b => b.which === "binds")

    ColumnLayout {
        id: layout

        width: root.width
        spacing: Theme.spaceCard

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.gapGroup

            GroupLabel {
                Layout.fillWidth: true
                text: "Keybinds"
            }

            Chip {
                icon: "add"
                label: "New bind"
                primary: true
                available: Binds.writable
                onClicked: root.startAdd("")
            }
        }

        Note {
            text: Binds.writable ? ("Edits rewrite a single line in the file the bind is already in — every comment and everything else in it is left alone. Nothing is written until niri accepts it.") : "No binds block found in config.kdl or its includes."
        }

        // Delete has no editor open under it to report into, so a failed write says so here.
        Note {
            visible: root.error !== "" && !root.editorOpen
            color: Theme.bad
            text: root.error
        }

        Expander {
            role: Surface.Role.Card
            expanded: root.adding
            sourceComponent: editorForm
        }

        // ---- config.kdl ----
        GroupLabel {
            Layout.topMargin: Theme.gapGroup
            visible: root.configBinds.length > 0
            micro: true
            text: "config.kdl"
        }

        Repeater {
            model: root.configBinds

            delegate: ColumnLayout {
                id: configDelegate

                required property var modelData

                Layout.fillWidth: true
                spacing: 0

                BindRow {
                    entry: configDelegate.modelData
                    editing: root.isEditing(configDelegate.modelData)
                    armed: root.armed === root.rowId(configDelegate.modelData)

                    onEdit: root.isEditing(configDelegate.modelData) ? root.closeEditor() : root.startEdit(configDelegate.modelData)
                    onArmDelete: {
                        root.armed = root.rowId(configDelegate.modelData);
                        disarm.restart();
                    }
                    onConfirmDelete: root.removeRow(configDelegate.modelData)
                }

                Expander {
                    role: Surface.Role.Card
                    expanded: root.isEditing(configDelegate.modelData)
                    sourceComponent: editorForm
                }
            }
        }

        // ---- the included binds file ----
        GroupLabel {
            Layout.topMargin: Theme.gapGroup
            visible: root.includeBinds.length > 0
            micro: true
            text: Binds.includeName
        }

        Repeater {
            model: root.includeBinds

            delegate: ColumnLayout {
                id: includeDelegate

                required property var modelData

                Layout.fillWidth: true
                spacing: 0

                BindRow {
                    entry: includeDelegate.modelData
                    editing: root.isEditing(includeDelegate.modelData)
                    armed: root.armed === root.rowId(includeDelegate.modelData)

                    onEdit: root.isEditing(includeDelegate.modelData) ? root.closeEditor() : root.startEdit(includeDelegate.modelData)
                    onArmDelete: {
                        root.armed = root.rowId(includeDelegate.modelData);
                        disarm.restart();
                    }
                    onConfirmDelete: root.removeRow(includeDelegate.modelData)
                }

                Expander {
                    role: Surface.Role.Card
                    expanded: root.isEditing(includeDelegate.modelData)
                    sourceComponent: editorForm
                }
            }
        }

        Note {
            visible: Binds.binds.length === 0
            centered: true
            text: "No binds found."
        }

        // ---- shell actions ----
        GroupLabel {
            Layout.topMargin: Theme.gapGroup
            text: "Shell actions"
        }

        Note {
            text: "What this shell answers to. The + starts a bind already pointed at it."
        }

        Repeater {
            model: root.shellCalls

            delegate: ListRow {
                id: callRow

                required property var modelData
                required property int index

                icon: "terminal"
                label: "shell " + callRow.modelData.call
                sub: callRow.modelData.what
                filled: false
                last: callRow.index === root.shellCalls.length - 1
                onClicked: root.startAdd(root.spawnFor(callRow.modelData.call))

                trailing: [
                    IconButton {
                        size: 20
                        icon: "add"
                        available: Binds.writable
                        onClicked: root.startAdd(root.spawnFor(callRow.modelData.call))
                    }
                ]
            }
        }

        Item {
            Layout.fillHeight: true
        }

        Note {
            text: "niri's own actions are listed by `niri msg action --help`."
        }
    }
}
