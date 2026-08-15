pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Which drop-panel is open, on which screen. One service for all of them
// instead of a HubState and a G14State that each had to remember to close the
// other -- with three panels (SPEC §4.3 adds Notifications) that pairwise
// closing would have been six call sites and one of them would have been wrong.
// It is five now, which is the argument making itself.
Singleton {
    id: root

    // "" | "hub" | "g14" | "notifications" | "calendar" | "media"
    property string open: ""
    property var screen: Quickshell.screens.length ? Quickshell.screens[0] : null

    readonly property bool anyOpen: root.open !== ""

    function isOpen(which: string): bool {
        return root.open === which;
    }

    // Toggles closed if the same panel is already open on the screen that
    // asked, and re-anchors rather than closing if a different screen did --
    // clicking the same pill on the other monitor should move the panel there,
    // not dismiss it.
    function toggle(which: string, scr) {
        if (root.open === which && root.screen === scr) {
            root.close();
            return;
        }
        root.hubIntent = "";
        root.screen = scr;
        root.open = which;
    }

    function show(which: string, scr) {
        root.screen = scr ?? root.screen;
        root.open = which;
    }

    // Why the Hub was opened, when it was opened for one card in particular. Read by
    // that card at construction time -- the panel's content is built on open and torn
    // down on close, so a card can decide its initial state from this and never has to
    // reset it.
    //
    // "" is the ordinary case: opened by its pill, nothing in particular wanted.
    property string hubIntent: ""

    function showFor(which: string, intent: string, scr) {
        root.hubIntent = intent;
        root.show(which, scr);
    }

    function close() {
        root.open = "";
        // The panel's card subtree is destroyed on close, so every claimant is
        // about to go away anyway -- but dropping them here means the surface
        // gives up keyboard focus in the same frame rather than one destruction
        // later.
        root.keyboardClaimants = [];
    }

    // ---- where the open panel actually is --------------------------------
    // Published by Widgets/DropPanel.qml while it is the open one, for anything that
    // has to get out of its way -- today that is the toast stack.
    //
    // Reported rather than assumed, because the four numbers a reader would guess are
    // all wrong at least some of the time: the panels are not all `Theme.panelWidth`
    // wide (the media panel is narrower), three different edges are anchored, and the
    // ones that size to their content (Hub, Calendar, Media) are usually well short of
    // `Theme.panelHeight`. ToastLayer used to assume the maximum of all of them and
    // pushed notifications down past the bottom of a panel that was not there.
    property real openPanelHeight: 0
    property real openPanelWidth: 0
    property string openPanelAlign: "right"

    // ---- keyboard focus --------------------------------------------------
    // Items inside a panel that need real key events: a Wi-Fi password field,
    // the clipboard filter, a Settings text box. The layer surface asks for
    // keyboard focus only while this is non-empty.
    //
    // Neither constant works, which is why this exists. Exclusive costs a click
    // on the way in, handing focus to the surface before anything inside sees
    // the press. OnDemand costs one on the way out: niri focuses an on-demand
    // layer surface the moment it maps, and the click that takes focus away is
    // consumed doing exactly that -- so the press meant for the bar pill goes to
    // the window under the cursor and closing the panel takes two clicks.
    //
    // A list rather than a bool because two fields can be open at once, and
    // whichever closes second is the one that should release focus.
    property var keyboardClaimants: []
    readonly property bool wantsKeyboard: root.keyboardClaimants.length > 0

    // Idempotent: callers wire this to a visibility change or an object
    // lifetime, both of which can fire more than once for the same state.
    function wantKeyboard(who, want: bool) {
        if (!who)
            return;
        const held = root.keyboardClaimants.indexOf(who) >= 0;
        if (want === held)
            return;
        root.keyboardClaimants = want ? root.keyboardClaimants.concat([who]) : root.keyboardClaimants.filter(c => c !== who);
    }

    // ---- the surfaces that are not drop-panels ---------------------------
    // Separate flags rather than values of `open`, because these are not
    // mutually exclusive with it: the launcher can be opened over the Hub, and
    // the power menu is modal over everything.
    property bool launcherOpen: false
    property bool settingsOpen: false
    property bool tasksOpen: false
    property bool powerMenuOpen: false
    // These are intentionally separate from `screen`: drop-panels follow the
    // screen of their bar trigger, while modal keybinds should open where niri is
    // currently focused. Snapshot on open so an already-open modal does not move.
    property var launcherScreen: root.screen
    property var settingsScreen: root.screen
    property var tasksScreen: root.screen
    property string pendingModal: ""

    function focusedScreen(): var {
        return Niri.focusedScreen ?? root.screen ?? (Quickshell.screens.length ? Quickshell.screens[0] : null);
    }

    // The event stream normally keeps Niri.focusedScreen current. Resolve the
    // authoritative focused output at open time too: a keybind immediately after
    // focus-monitor can otherwise win the one-event race and use the old screen.
    function openOnFocusedScreen(which: string) {
        root.pendingModal = which;
        if (focusedOutput.running)
            return;
        focusedOutput.result = "";
        focusedOutput.exec(["niri", "msg", "-j", "focused-output"]);
    }

    function finishOpenOnFocusedScreen() {
        if (!root.pendingModal)
            return;

        let screen = null;
        try {
            const output = JSON.parse(focusedOutput.result);
            screen = Quickshell.screens.find(s => s.name === output.name) ?? null;
        } catch (e) {}
        screen = screen ?? root.focusedScreen();

        if (root.pendingModal === "launcher") {
            root.launcherScreen = screen;
            root.launcherOpen = true;
        } else if (root.pendingModal === "settings") {
            root.settingsScreen = screen;
            root.settingsOpen = true;
        } else if (root.pendingModal === "tasks") {
            root.tasksScreen = screen;
            root.tasksOpen = true;
        }
        root.pendingModal = "";
    }

    Process {
        id: focusedOutput

        property string result: ""

        stdout: StdioCollector {
            onStreamFinished: focusedOutput.result = String(text).trim()
        }
        onExited: root.finishOpenOnFocusedScreen()
    }

    function showLauncher() {
        root.openOnFocusedScreen("launcher");
    }

    function toggleLauncher() {
        if (root.launcherOpen)
            root.launcherOpen = false;
        else
            root.showLauncher();
    }

    function openSettings(page: string) {
        if (page)
            root.settingsPage = page;
        if (!root.settingsOpen)
            root.openOnFocusedScreen("settings");
    }

    property string settingsPage: "style"

    // The process table (Mod+M). A destination like Settings rather than a
    // drop-panel, and on the focused output for the same reason the other two are:
    // a task manager that opens on the monitor you are not looking at is a task
    // manager you have to go and find while something is pegging a core.
    function openTasks() {
        if (!root.tasksOpen)
            root.openOnFocusedScreen("tasks");
    }

    function toggleTasks() {
        if (root.tasksOpen)
            root.tasksOpen = false;
        else
            root.openTasks();
    }

    function togglePowerMenu() {
        root.powerMenuOpen = !root.powerMenuOpen;
    }

    // Anything holding a full-screen input grab. Used to keep the OSD and toasts
    // from stacking on top of a modal surface.
    readonly property bool modalOpen: root.launcherOpen || root.settingsOpen || root.tasksOpen || root.powerMenuOpen
}
