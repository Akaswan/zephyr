pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Live view of niri's state, fed by the compositor's event stream.
//
// niri exposes a unix socket at $NIRI_SOCKET. Send the JSON request
// `"EventStream"` and it replies `{"Ok":"Handled"}` then streams one JSON
// event per line forever. That avoids polling and avoids a `niri msg`
// subprocess sitting around.
Singleton {
    id: root

    // Array of workspace objects, exactly as niri reports them:
    // { id, idx, name, output, is_active, is_focused, is_urgent, active_window_id }
    property var workspaces: []

    // Map of window id -> window object { id, title, app_id, workspace_id, ... }
    property var windows: ({})

    property int focusedWindowId: -1
    property bool overviewOpen: false
    property var keyboardLayouts: []
    property int keyboardLayoutIndex: 0

    readonly property string keyboardLayout: keyboardLayouts[keyboardLayoutIndex] ?? ""

    readonly property var focusedWindow: windows[focusedWindowId] ?? null
    // A focused workspace always belongs to niri's focused output, including when
    // there is no focused toplevel window. Keep the output name in compositor
    // terms here, then resolve it to Quickshell's Screen object for surfaces.
    readonly property var focusedWorkspace: root.workspaces.find(w => w.is_focused) ?? null
    readonly property string focusedOutput: root.focusedWorkspace?.output ?? ""
    readonly property var focusedScreen: Quickshell.screens.find(s => s.name === root.focusedOutput) ?? null

    // Workspaces on one output, in display order.
    function workspacesFor(outputName: string): var {
        return workspaces
            .filter(w => w.output === outputName)
            .sort((a, b) => a.idx - b.idx);
    }

    function activeWorkspaceFor(outputName: string): var {
        return workspaces.find(w => w.output === outputName && w.is_active) ?? null;
    }

    // niri's CLI resolves a workspace index against the *focused* output, so
    // focus the output first when clicking a bar on a different monitor.
    function focusWorkspace(ws) {
        if (!ws)
            return;
        action(`niri msg action focus-monitor ${ws.output} && niri msg action focus-workspace ${ws.idx}`);
    }

    function action(shellCommand: string) {
        actionProc.command = ["sh", "-c", shellCommand];
        actionProc.running = true;
    }

    Process {
        id: actionProc
    }

    Socket {
        id: events

        path: Quickshell.env("NIRI_SOCKET")
        connected: true

        onConnectionStateChanged: {
            if (connected) {
                write('"EventStream"\n');
                flush();
            } else {
                retry.start();
            }
        }

        parser: SplitParser {
            onRead: line => root._handle(line)
        }
    }

    Timer {
        id: retry
        interval: 1000
        onTriggered: events.connected = true
    }

    function _handle(line: string) {
        if (!line)
            return;

        let event;
        try {
            event = JSON.parse(line);
        } catch (e) {
            return;
        }

        // Every event is a single-key object: { EventName: payload }
        const name = Object.keys(event)[0];
        const data = event[name];

        switch (name) {
        case "WorkspacesChanged":
            root.workspaces = data.workspaces;
            break;

        case "WorkspaceActivated": {
            const list = root.workspaces.slice();
            const target = list.find(w => w.id === data.id);
            if (!target)
                break;
            for (const w of list) {
                if (w.output === target.output)
                    w.is_active = w.id === data.id;
                if (data.focused)
                    w.is_focused = w.id === data.id;
            }
            root.workspaces = list;
            break;
        }

        case "WorkspaceActiveWindowChanged": {
            const list = root.workspaces.slice();
            const ws = list.find(w => w.id === data.workspace_id);
            if (!ws)
                break;
            ws.active_window_id = data.active_window_id;
            root.workspaces = list;
            break;
        }

        case "WorkspaceUrgencyChanged": {
            const list = root.workspaces.slice();
            const ws = list.find(w => w.id === data.id);
            if (!ws)
                break;
            ws.is_urgent = data.urgent;
            root.workspaces = list;
            break;
        }

        case "WindowsChanged": {
            const map = {};
            let focused = -1;
            for (const w of data.windows) {
                map[w.id] = w;
                if (w.is_focused)
                    focused = w.id;
            }
            root.windows = map;
            root.focusedWindowId = focused;
            break;
        }

        case "WindowOpenedOrChanged": {
            const map = Object.assign({}, root.windows);
            map[data.window.id] = data.window;
            root.windows = map;
            if (data.window.is_focused)
                root.focusedWindowId = data.window.id;
            break;
        }

        // Rearranging windows -- moving a column, swapping tiles within one --
        // emits only this, never WindowOpenedOrChanged. Without it every
        // window's `layout` stays frozen at whatever it was when the window
        // last opened, so anything ordered by layout position (the bar's
        // per-workspace icons) goes stale the moment you move something.
        //
        // `changes` is a list of [id, layout] pairs. Rebuilding the window
        // object rather than mutating `layout` in place is what makes the
        // delegates reading it actually re-evaluate.
        case "WindowLayoutsChanged": {
            const map = Object.assign({}, root.windows);
            for (const change of data.changes) {
                const w = map[change[0]];
                if (!w)
                    continue;
                map[change[0]] = Object.assign({}, w, {
                    layout: change[1]
                });
            }
            root.windows = map;
            break;
        }

        case "WindowClosed": {
            const map = Object.assign({}, root.windows);
            delete map[data.id];
            root.windows = map;
            if (root.focusedWindowId === data.id)
                root.focusedWindowId = -1;
            break;
        }

        case "WindowFocusChanged":
            root.focusedWindowId = data.id ?? -1;
            break;

        case "OverviewOpenedOrClosed":
            root.overviewOpen = data.is_open;
            break;

        case "KeyboardLayoutsChanged":
            root.keyboardLayouts = data.keyboard_layouts.names;
            root.keyboardLayoutIndex = data.keyboard_layouts.current_idx;
            break;

        case "KeyboardLayoutSwitched":
            root.keyboardLayoutIndex = data.idx;
            break;
        }
    }
}
