pragma Singleton

import QtQuick
import Quickshell

// Desktop light/dark mode.
//
// Writing the gsettings key is nearly the whole implementation: the portal
// follows it, GTK apps follow the portal, and Colors is already watching the same
// key -- so the shell restyles in place with no restart. The one thing Zephyr has
// to do that DMS used to is re-render the templates for the other mode, which
// Theming picks up from Colors.dark changing.
Singleton {
    id: root

    readonly property bool dark: Colors.dark
    readonly property string status: root.dark ? "Dark" : "Light"
    readonly property string icon: root.dark ? "dark_mode" : "light_mode"

    function setDark(value) {
        Quickshell.execDetached(["gsettings", "set", "org.gnome.desktop.interface", "color-scheme", value ? "prefer-dark" : "prefer-light"]);
    }

    function toggle() {
        root.setDark(!root.dark);
    }
}
