//@ pragma UseQApplication
//@ pragma AppId com.zephyr.shell

import QtQuick
import Quickshell
import qs.Config
import qs.Services
import qs.Modules.Bar
import qs.Modules.Calendar
import qs.Modules.Hub
import qs.Modules.G14
import qs.Modules.Media
import qs.Modules.Notifications
import qs.Modules.Launcher
import qs.Modules.Lock
import qs.Modules.Osd
import qs.Modules.Session
import qs.Modules.Settings
import qs.Modules.Toast
import qs.Modules.Wallpaper

// Zephyr. A standalone shell for the ASUS ROG Zephyrus G14 (GA403UV), replacing
// DankMaterialShell outright -- see SPEC.md for what exists and DESIGN.md for what it
// looks like.
//
// What is per-screen and what is not is a decision, not an accident. The bar and the
// wallpaper are per-output because they are *of* an output. Every panel is a single
// instance that re-anchors, because there is one Hub, not one per monitor: opening it on
// the other screen should move it, not give you a second one with its own accordion state.
ShellRoot {
    Component.onCompleted: {
        // Hot reload. On by default; stated here so it is obvious where to turn it off.
        Quickshell.watchFiles = true;

        // The login screen reads a copy of the palette and the settings, because it runs
        // as a user that cannot open this home directory (see bin/zephyr-greeter). This
        // is what keeps that copy current. Touched from here because a singleton nothing
        // reads is a singleton that is never built.
        GreeterSync.arm();

        // Same reason, and it had been missing: Theming is only referenced from the
        // Theme settings page and from a wallpaper change, so on a session where neither
        // happened the singleton did not exist -- and neither did its two standing
        // watches. Light/dark flips and dark-tint changes both re-render every
        // application's theme through `rerender`, and both were silently doing nothing
        // until something else happened to build it first.
        Theming.arm();
    }

    // ---- per-output ------------------------------------------------------
    Variants {
        model: Quickshell.screens

        WallpaperLayer {}
    }

    Variants {
        model: Quickshell.screens

        Bar {}
    }

    // ---- the drop panels -------------------------------------------------
    // Panels decides which is open and where it is anchored, so none of these needs
    // Variants of its own.
    HubPanel {}
    G14Panel {}
    NotifPanel {}
    CalendarPanel {}
    MediaPanel {}

    // ---- overlays --------------------------------------------------------
    // Toasts and the OSD are per-output: a notification popup belongs on the screen you
    // are looking at, and on a docked laptop that is not always the internal panel.
    Variants {
        model: Quickshell.screens

        ToastLayer {}
    }

    Variants {
        model: Quickshell.screens

        OsdWindow {}
    }

    // ---- modal surfaces --------------------------------------------------
    LauncherWindow {}
    PowerMenu {}
    SettingsWindow {}

    // The lock screen owns a WlSessionLock, which the compositor keeps up even if this
    // process dies -- the property that makes a QML lock screen safe to run at all.
    LockWindow {}

    // ---- the outside world -----------------------------------------------
    // One IPC surface, so keybinds in niri's config can drive the shell without a second
    // process: `qs -c zephyr ipc call shell launcher`, and so on.
    ShellIpc {}
}
