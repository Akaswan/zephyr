pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Screen-off, lock and suspend on idle, per mode. SPEC §4.9.
//
// SPEC left the *detection* mechanism open -- native `ext-idle-notify-v1` if
// Quickshell binds it, versus a managed swayidle subprocess. It does: Quickshell
// exposes IdleMonitor, so this is native, and the swayidle option is gone. That
// matters beyond tidiness: an IdleMonitor is a Wayland event subscription with no
// timer and no process, which is the only implementation that honestly fits a
// shell whose entire premise is being quiet on battery.
//
// Three independent monitors rather than one plus arithmetic. Each timeout is a
// separate compositor-side subscription, so a shorter one firing does not have to
// arrange for the longer ones -- and a timeout set to 0 (disabled) is simply a
// monitor that is not enabled, costing nothing at all.
//
// What happens once idle fires was never in question: niri already owns monitor
// power over wlr-output-power-management, lock is our own lock screen, suspend is
// systemctl. There is no DPMS tool to write.
Singleton {
    id: root

    readonly property var conf: Mode.settings

    readonly property int screenOffAfter: root.conf.screenOff ?? 0
    readonly property int lockAfter: root.conf.lock ?? 0
    readonly property int suspendAfter: root.conf.suspend ?? 0
    readonly property string lidAction: root.conf.lidClose ?? "suspend"

    property bool monitorsOff: false

    // Caffeine holds a logind inhibitor, which `respectInhibitors` already
    // honours -- but the shell's own "keep awake" tile has to work even for the
    // parts of this that are not logind's business (our lock screen, our
    // monitor-off call), so it is checked directly too.
    readonly property bool inhibited: Caffeine.active || Lock.locked

    IdleMonitor {
        id: screenMonitor
        enabled: root.screenOffAfter > 0 && !root.inhibited
        timeout: root.screenOffAfter
        respectInhibitors: true
        onIsIdleChanged: isIdle ? root.powerOffMonitors() : root.powerOnMonitors()
    }

    IdleMonitor {
        id: lockMonitor
        // Not gated on `inhibited` including Lock.locked -- that would disable the
        // monitor the instant it fired, and re-enabling it on unlock is the same
        // thing. It is gated on Caffeine only.
        enabled: root.lockAfter > 0 && !Caffeine.active
        timeout: root.lockAfter
        respectInhibitors: true
        onIsIdleChanged: if (isIdle)
            Lock.lock()
    }

    IdleMonitor {
        id: suspendMonitor
        enabled: root.suspendAfter > 0 && !Caffeine.active
        timeout: root.suspendAfter
        respectInhibitors: true
        onIsIdleChanged: if (isIdle)
            root.suspend()
    }

    // ---- actions ---------------------------------------------------------
    function powerOffMonitors() {
        root.monitorsOff = true;
        Niri.action("niri msg action power-off-monitors");
    }

    function powerOnMonitors() {
        if (!root.monitorsOff)
            return;
        root.monitorsOff = false;
        Niri.action("niri msg action power-on-monitors");
    }

    // Lock-before-sleep is a real security property, not decoration: a machine
    // that suspends unlocked hands its session to whoever opens the lid. The
    // sleep is deferred a beat so the lock surface is actually mapped before the
    // screen goes -- otherwise the first frame after resume is the desktop.
    function suspend() {
        if (root.conf.lockBeforeSuspend !== false && !Lock.locked) {
            Lock.lock();
            suspendAfterLock.restart();
            return;
        }
        Session.suspend();
    }

    Timer {
        id: suspendAfterLock
        interval: 600
        onTriggered: Session.suspend()
    }

    // ---- lid switch ------------------------------------------------------
    // In Desktop Mode the lid is normally shut -- that is clamshell operation,
    // not a request to sleep -- so the action is per mode like everything else
    // here rather than a global logind.conf setting that cannot know which mode
    // the machine is in.
    property bool lidClosed: false

    Process {
        id: lidProc
        command: ["bash", "-lc", "cat /proc/acpi/button/lid/*/state 2>/dev/null | head -n1"]
        stdout: StdioCollector {
            onStreamFinished: {
                const s = String(text);
                if (!s.trim())
                    return;
                const closed = s.indexOf("closed") >= 0;
                if (closed !== root.lidClosed) {
                    root.lidClosed = closed;
                    if (closed)
                        root.onLidClosed();
                    else
                        root.powerOnMonitors();
                }
            }
        }
    }

    // A poll, and the one in this service, because the lid switch is an input
    // event Wayland does not forward to clients and logind's inhibitor API only
    // lets you *delay* the action it already decided on. Two seconds is fast
    // enough for a lid and slow enough not to matter.
    Timer {
        interval: 2000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!lidProc.running)
            lidProc.running = true
    }

    function onLidClosed() {
        switch (root.lidAction) {
        case "suspend":
            root.suspend();
            break;
        case "lock":
            Lock.lock();
            root.powerOffMonitors();
            break;
        default:
            // "ignore" -- clamshell. Deliberately does not even blank the
            // internal panel: niri already stops compositing to a lid-closed
            // output, and blanking here would take the external one with it.
            break;
        }
    }

    // ---- manual ----------------------------------------------------------
    // Settings exposes a "sleep displays now" action alongside the timeout, since
    // that is the thing you actually want at the end of an evening.
    function sleepDisplaysNow() {
        root.powerOffMonitors();
    }
}
