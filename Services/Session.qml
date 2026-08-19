pragma Singleton

import QtQuick
import Quickshell

// Lock, log out, suspend, hibernate, reboot, power off -- and restart the shell or
// the session.
// SPEC §4.8.
//
// Plain systemd and niri calls; nothing here depends on any other shell being
// alive. The list is data so the power menu, the Hub's grid and a future keybind
// all drive the same actions rather than each spelling out its own systemctl line.
Singleton {
    id: root

    readonly property var actions: [
        {
            id: "lock",
            label: "Lock",
            icon: "lock",
            fn: () => Lock.lock()
        },
        {
            id: "suspend",
            label: "Suspend",
            icon: "bedtime",
            fn: () => root.suspend()
        },
        {
            id: "hibernate",
            label: "Hibernate",
            icon: "ac_unit",
            cmd: "systemctl hibernate"
        },
        {
            id: "logout",
            label: "Log out",
            icon: "logout",
            cmd: "niri msg action quit",
            danger: true,
            confirm: true
        },
        {
            id: "reboot",
            label: "Reboot",
            icon: "restart_alt",
            cmd: "systemctl reboot",
            danger: true,
            confirm: true
        },
        {
            id: "poweroff",
            label: "Power off",
            icon: "power_settings_new",
            cmd: "systemctl poweroff",
            danger: true,
            confirm: true
        },
        {
            // Zephyr's own development loop. Same sequence GpuToggle uses when it
            // restarts the session, kept in one place rather than duplicated at
            // both call sites.
            id: "restart-shell",
            label: "Restart shell",
            icon: "refresh",
            fn: () => root.restartShell(),
            confirm: true
        },
        {
            // The heavier restart, already reachable from the dGPU toggle. Listing it
            // beside the shell one is also what keeps both grids at two full rows of
            // four -- seven buttons in a four-column grid leaves a hole that reads as
            // a button that failed to load.
            id: "restart-session",
            label: "Restart session",
            icon: "autorenew",
            fn: () => root.restartSession(),
            danger: true,
            confirm: true
        }
    ]

    function run(action) {
        if (action.fn)
            action.fn();
        else if (action.cmd)
            Quickshell.execDetached(["bash", "-lc", action.cmd]);
    }

    function byId(id: string) {
        return root.actions.find(a => a.id === id) ?? null;
    }

    function suspend() {
        Quickshell.execDetached(["systemctl", "suspend"]);
    }

    // Restarting Quickshell in place rather than the whole session: this is the
    // one a development loop actually wants, and it does not take the windows
    // with it.
    function restartShell() {
        Quickshell.reload(true);
    }

    // The heavier one, for when the compositor itself needs to come back --
    // freeing or restoring the dGPU, or a niri config change that needs a real
    // restart. niri.service first, then niri-session-manager once niri's socket
    // is back (it is PartOf the same target, so it goes down with niri too).
    function restartSession() {
        Quickshell.execDetached(["bash", "-lc", "systemctl --user restart niri.service; sleep 2; systemctl --user restart niri-session-manager.service"]);
    }
}
