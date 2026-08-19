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
            Panels.toggle("hub", Panels.focusedScreen());
        }

        // `Panels.focusedScreen()`, not `Quickshell.screens[0]`.
        //
        // Two bugs in one: the panel always opened on the first output regardless of
        // where you were working, and -- because `Panels.toggle` only closes when the
        // screen it is handed is identical to the one the panel is already on -- a
        // keybind could not close a panel it had opened itself if the panel had since
        // been re-anchored by a pill. Now that these calls are how the keybinds work
        // (the DMS binds are gone), that second half is the difference between Mod+N
        // being a toggle and being an open-only key.
        function open(which: string): void {
            Panels.show(which, Panels.focusedScreen());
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
            Panels.toggle("g14", Panels.focusedScreen());
        }

        function notifications(): void {
            Panels.toggle("notifications", Panels.focusedScreen());
        }

        function calendar(): void {
            Panels.toggle("calendar", Panels.focusedScreen());
        }

        function media(): void {
            Panels.toggle("media", Panels.focusedScreen());
        }

        // A toggle, like `hub` and `launcher` above and for the same reason: this is what
        // Mod+Comma is bound to, and a key that opens a window has to be able to put it
        // away. Naming a page while it is already open switches to that page rather than
        // closing, so `settings theme` from a script does not depend on what is on screen.
        function settings(page: string): void {
            if (Panels.settingsOpen && (!page || page === Panels.settingsPage)) {
                Panels.settingsOpen = false;
                return;
            }
            Panels.openSettings(page);
        }

        // A toggle, like `settings`, `hub` and `launcher`: this is what Mod+M is bound to,
        // and a key that opens a window has to be able to put it away.
        function tasks(): void {
            Panels.toggleTasks();
        }

        function power(): void {
            Panels.togglePowerMenu();
        }

        // Not a panel: this one drives the compositor. It is here rather than in a
        // niri bind because the swap needs to name a workspace on a monitor that is
        // not focused, and `niri msg action --reference` cannot (see Niri.send).
        function swapWorkspaces(): void {
            Niri.swapMonitorWorkspaces();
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

        // Media keys. These used to be DMS's (`dms ipc call mpris playPause` in
        // dms/binds.kdl); routing them through the shell means one implementation of
        // "which player did you mean" -- see Services/Player.qml.
        function player(action: string): void {
            switch (action) {
            case "play-pause":
            case "playPause":
                Player.playPause();
                break;
            case "next":
                Player.next();
                break;
            case "previous":
            case "prev":
                Player.previous();
                break;
            case "stop":
                Player.stop();
                break;
            }
        }

        // The player's own volume, not the system's. Bound to Ctrl+volume, which is
        // what DMS used it for.
        function playerVolume(direction: string): void {
            const p = Player.active;
            if (!p || !p.volumeSupported)
                return;
            const step = direction === "up" ? 0.03 : -0.03;
            p.volume = Math.max(0, Math.min(1, p.volume + step));
        }

        // The clipboard lives in the Hub's Clipboard card rather than in a window of its
        // own, so this opens the Hub with that card already expanded.
        function clipboard(): void {
            if (Panels.isOpen("hub")) {
                Panels.close();
                return;
            }
            Panels.showFor("hub", "clipboard", Panels.focusedScreen());
        }

        // The file manager, by name from Settings rather than hardcoded, so the keybind
        // and the launcher's folder results cannot disagree about what it is.
        function files(): void {
            Quickshell.execDetached([Settings.fileManager]);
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
