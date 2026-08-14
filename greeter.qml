//@ pragma UseQApplication
//@ pragma AppId com.zephyr.greeter

import QtQuick
import Quickshell
import Quickshell.Services.Greetd
import qs.Config
import qs.Services
import qs.Modules.Greeter
import qs.Modules.Wallpaper

// The greeter's root -- the second entry point in this repo, loaded by bin/zephyr-greeter
// as `qs -p .../greeter.qml` inside the niri session greetd starts on vt1.
//
// Deliberately the same tree as shell.qml rather than a project of its own. The login
// screen was the last DankMaterialShell process on this machine and the only surface that
// did not follow the palette, the style or the radius the rest of the shell was set to;
// making it a second root over the same Config, Services and Widgets is what makes that
// impossible to drift again. Nothing here is greeter-specific except which windows get
// instantiated.
//
// Everything else the shell puts on screen is absent on purpose: there is no session to
// report on yet, so there is no bar, no hub, no notifications and no IPC.
ShellRoot {
    // The wallpaper, per output, exactly as the desktop draws it -- and for the same
    // structural reason: it is what every frosted surface samples, so without it the
    // greeter's panel would be a flat fill in the two styles that are mostly glass.
    Variants {
        model: Quickshell.screens

        WallpaperLayer {}
    }

    GreeterWindow {}

    // greetd starts the session when the *greeter* exits, and the greeter it started is
    // niri -- this process is only a client inside it. So a successful launch has to bring
    // the compositor down, or greetd waits forever on a login that already succeeded.
    //
    // Told to niri rather than achieved by quitting: Greetd.launch's own `quit` flag exits
    // quickshell, which niri would survive.
    Connections {
        target: Greetd

        function onLaunched() {
            Quickshell.execDetached(["niri", "msg", "action", "quit", "-s"]);
        }
    }
}
