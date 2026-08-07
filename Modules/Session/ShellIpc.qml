import QtQuick
import Quickshell
import Quickshell.Io
import qs.Config
import qs.Services

// The shell's one IPC surface, so niri's `binds` block can drive it without a second
// process and without the shell having to grab keys itself.
//
//   qs -c zephyr ipc call shell launcher
//   qs -c zephyr ipc call shell volume up
//   qs -c zephyr ipc call shell brightness down
//
// Grabbing keys from inside the shell was the alternative and it is the wrong one on niri:
// a layer surface only receives keys while it holds keyboard focus, and these surfaces
// deliberately do not (see DropPanel's keyboardFocus comment). The compositor already owns
// the keymap; asking it to call us is the only version that works when nothing of ours is
// focused.
Item {
    IpcHandler {
        target: "shell"

        // Toggles rather than opens, like `hub` below: this is the entry point a keybind
        // uses, and the same key has to put away what it brought up. A script that needs
        // to say which state it means has `open`/`closePanel`.
        function launcher(): void {
            if (Panels.launcherOpen)
                Launcher.close();
            else
                Launcher.open();
        }

        function hub(): void {
            Panels.toggle("hub", Quickshell.screens[0]);
        }

        // Explicit open/close alongside the toggles. A toggle is what a keybind wants; a script
        // driving the shell -- a test, a screenshot pass -- needs to be able to say which state it
        // means without knowing which one it is in.
        function open(which: string): void {
            Panels.show(which, Quickshell.screens[0]);
        }

        function closePanel(): void {
            Panels.close();
        }

        // Setting the wallpaper is a shell action, not a file to edit: the palette follows it (unless
        // the theme is pinned) and so does every frosted surface's sample.
        function wallpaper(path: string): void {
            Wallpaper.set(path);
        }

        function style(variant: string): void {
            const idx = Style.variantNames.findIndex(n => n.toLowerCase() === variant.toLowerCase());
            if (idx >= 0)
                Settings.set("styleVariant", idx);
        }

        function g14(): void {
            Panels.toggle("g14", Quickshell.screens[0]);
        }

        function notifications(): void {
            Panels.toggle("notifications", Quickshell.screens[0]);
        }

        function calendar(): void {
            Panels.toggle("calendar", Quickshell.screens[0]);
        }

        function media(): void {
            Panels.toggle("media", Quickshell.screens[0]);
        }

        function settings(page: string): void {
            Panels.openSettings(page);
        }

        function power(): void {
            Panels.togglePowerMenu();
        }

        function lock(): void {
            Lock.lock();
        }

        function dnd(): void {
            Notifs.toggleDnd();
        }

        // Volume and brightness go through the services rather than through wpctl and a
        // sysfs write, so the OSD fires from the same state change either way -- an OSD
        // wired to the keybind instead would stay silent for every other cause.
        function volume(direction: string): void {
            if (direction === "mute") {
                Audio.toggleMute();
                return;
            }
            Audio.step(direction === "up" ? 0.05 : -0.05);
        }

        function mic(): void {
            Audio.toggleMicMute();
        }

        function brightness(direction: string): void {
            Brightness.step(direction === "up" ? 5 : -5);
        }

        function sleepDisplays(): void {
            Idle.sleepDisplaysNow();
        }

        // For the development loop, and cheaper than restarting the session.
        function reload(): void {
            Quickshell.reload(true);
        }
    }
}
