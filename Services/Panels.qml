pragma Singleton

import QtQuick
import Quickshell

// Which drop-panel is open, on which screen. One service for all of them
// instead of a HubState and a G14State that each had to remember to close the
// other -- with three panels (SPEC §4.3 adds Notifications) that pairwise
// closing would have been six call sites and one of them would have been wrong.
Singleton {
    id: root

    // "" | "hub" | "g14" | "notifications"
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
        root.screen = scr;
        root.open = which;
    }

    function show(which: string, scr) {
        root.screen = scr ?? root.screen;
        root.open = which;
    }

    function close() {
        root.open = "";
        // The panel's card subtree is destroyed on close, so every claimant is
        // about to go away anyway -- but dropping them here means the surface
        // gives up keyboard focus in the same frame rather than one destruction
        // later.
        root.keyboardClaimants = [];
    }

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
    property bool powerMenuOpen: false

    function toggleLauncher() {
        root.launcherOpen = !root.launcherOpen;
    }

    function openSettings(page: string) {
        if (page)
            root.settingsPage = page;
        root.settingsOpen = true;
    }

    property string settingsPage: "style"

    function togglePowerMenu() {
        root.powerMenuOpen = !root.powerMenuOpen;
    }

    // Anything holding a full-screen input grab. Used to keep the OSD and toasts
    // from stacking on top of a modal surface.
    readonly property bool modalOpen: root.launcherOpen || root.settingsOpen || root.powerMenuOpen
}
