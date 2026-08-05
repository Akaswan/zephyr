pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications

// The notification daemon, its history, and the do-not-disturb rules. SPEC §4.3.
//
// Quickshell's own NotificationServer registers org.freedesktop.Notifications
// in-process, so there is no second daemon to supervise -- which also means the
// history lives here rather than in a file some other process owns.
//
// Popups are Modules/Notifications/NotifToasts.qml; the history and rules are
// Modules/Notifications/NotifPanel.qml, its own panel rather than a Hub card.
// The Hub is already two full columns, and a third card's worth of timeline plus
// filtering plus per-app rules is what pushed it into being a page you scroll.
Singleton {
    id: root

    // Live notifications, newest first: the ones a popup is currently showing or
    // that are still resident.
    readonly property var live: (server.trackedNotifications?.values ?? []).slice().reverse()

    // The persisted timeline. Plain records rather than Notification objects,
    // because a Notification dies with its sender and history has to outlive the
    // app that sent it.
    property var history: []
    property bool loaded: false

    readonly property int unread: root.history.filter(n => !n.read).length
    readonly property bool dnd: Settings.dnd

    // ---- the daemon ------------------------------------------------------
    NotificationServer {
        id: server

        // Survives a shell reload rather than dropping every live notification on
        // the floor every time a QML file is saved.
        keepOnReload: true

        bodySupported: true
        bodyMarkupSupported: true
        actionsSupported: true
        actionIconsSupported: true
        imageSupported: true
        inlineReplySupported: true
        persistenceSupported: true

        onNotification: notification => {
            notification.tracked = true;
            root._record(notification);
        }
    }

    function _record(n) {
        const rule = Settings.notifAppRules[n.appName] ?? "allow";
        const entry = {
            key: String(n.id) + ":" + Date.now(),
            id: n.id,
            appName: n.appName ?? "",
            appIcon: n.appIcon ?? "",
            summary: n.summary ?? "",
            body: n.body ?? "",
            image: n.image ?? "",
            urgency: root.urgencyName(n.urgency),
            ts: Date.now(),
            read: false
        };

        // A transient notification is explicitly "show it, don't keep it" -- a
        // volume OSD from another app, a progress ping. Recording those would fill
        // the timeline with things nobody wants to scroll back through.
        if (!n.transient && rule !== "mute") {
            root.history = [entry].concat(root.history).slice(0, Settings.notifRetention);
            saveTimer.restart();
        }
    }

    function urgencyName(u): string {
        if (u === NotificationUrgency.Critical)
            return "critical";
        if (u === NotificationUrgency.Low)
            return "low";
        return "normal";
    }

    // ---- what gets a popup ----------------------------------------------
    // Urgency feeds both the timeout and whether DND can be interrupted, which
    // is the one place the two interact: critical is the only urgency allowed
    // through, and only because DND's job is quiet, not blind.
    function shouldPopup(n): bool {
        const rule = Settings.notifAppRules[n.appName] ?? "allow";
        if (rule === "mute")
            return false;
        if (!root.dnd)
            return true;
        if (rule === "critical")
            return true;
        return Settings.dndAllowCritical && n.urgency === NotificationUrgency.Critical;
    }

    function timeoutFor(n): int {
        // A notification's own expireTimeout wins when it set one -- the sender
        // knows more about its own notification than a global default does.
        if (n.expireTimeout > 0)
            return n.expireTimeout * 1000;
        switch (n.urgency) {
        case NotificationUrgency.Critical:
            return Settings.toastTimeoutCritical;   // 0 = until dismissed
        case NotificationUrgency.Low:
            return Settings.toastTimeoutLow;
        }
        return Settings.toastTimeoutNormal;
    }

    // ---- do not disturb --------------------------------------------------
    function toggleDnd() {
        Settings.set("dnd", !Settings.dnd);
    }

    function setAppRule(appName: string, rule: string) {
        Settings.setIn("notifAppRules", appName, rule);
    }

    // An external monitor connected is exactly the "might be presenting or
    // screen-sharing" signal that should *suggest* DND -- the same
    // offer-don't-act pattern GpuToggle established, not a silent flip. SPEC §4.3.
    property bool _wasDesktop: false

    Connections {
        target: Mode
        function onCurrentChanged() {
            const isDesktop = Mode.isDesktop;
            if (isDesktop && !root._wasDesktop && Settings.dndSuggestOnDock && !Settings.dnd) {
                Toasts.prompt({
                    icon: "notifications_paused",
                    title: "External display connected",
                    body: "Silence notifications while you're docked?",
                    tag: "dnd-suggest",
                    actions: [
                        {
                            label: "Turn on DND",
                            fn: () => Settings.set("dnd", true)
                        },
                        {
                            label: "Not now"
                        }
                    ]
                });
            }
            root._wasDesktop = isDesktop;
        }
    }

    // ---- history ---------------------------------------------------------
    function markAllRead() {
        root.history = root.history.map(n => Object.assign({}, n, {
            read: true
        }));
        saveTimer.restart();
    }

    function remove(key: string) {
        root.history = root.history.filter(n => n.key !== key);
        saveTimer.restart();
    }

    function clearHistory() {
        root.history = [];
        saveTimer.restart();
    }

    // Dismisses every live popup without touching the timeline -- "I've seen
    // these" is a different action from "delete these".
    function dismissAll() {
        for (const n of root.live)
            n.dismiss();
    }

    readonly property var apps: {
        const seen = {};
        for (const n of root.history)
            if (n.appName)
                seen[n.appName] = (seen[n.appName] ?? 0) + 1;
        return Object.keys(seen).sort().map(name => ({
                    name: name,
                    count: seen[name],
                    rule: Settings.notifAppRules[name] ?? "allow"
                }));
    }

    Timer {
        id: saveTimer
        interval: 1200
        onTriggered: if (root.loaded)
            store.setText(JSON.stringify(root.history))
    }

    FileView {
        id: store
        path: Quickshell.statePath("notifications.json")
        printErrors: false

        onLoaded: {
            try {
                const parsed = JSON.parse(store.text());
                if (Array.isArray(parsed))
                    root.history = parsed.slice(0, Settings.notifRetention);
            } catch (e) {}
            root.loaded = true;
        }

        onLoadFailed: root.loaded = true
    }
}
