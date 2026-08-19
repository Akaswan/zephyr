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

    // Requests sent *to* niri, on a second connection to the same socket.
    //
    // `niri msg action` is enough for anything about the focused thing, and stays the
    // way to do those. It is not enough here: its `--reference` flag can only name a
    // workspace by index or by name, an index is resolved against the focused output,
    // and so a bare `niri msg` cannot address the workspace on the *other* monitor at
    // all. The socket takes `{"Id": n}`, which is unambiguous and needs no focus dance
    // to set up.
    //
    // niri answers newline-delimited requests in order and leaves the connection open,
    // so a batch written in one go arrives as one burst and is handled before the next
    // frame. That is what keeps a multi-step rearrangement to a single animation
    // instead of one animation per step -- the intermediate states never get rendered.
    function send(requests: var) {
        const batch = requests.map(r => JSON.stringify(r)).join("\n") + "\n";
        if (rpc.connected) {
            rpc.write(batch);
            rpc.flush();
        } else {
            root._queued += batch;
            rpc.connected = true;
        }
    }

    // Swap what the two monitors are showing: this monitor's workspace goes to the
    // other one and takes its place in that monitor's list, and vice versa. Every
    // window comes along, so each workspace arrives looking exactly as it left.
    //
    // The slide on each monitor is niri's ordinary workspace switch, and the whole of
    // the work here is making sure both monitors actually get one. Two of niri's own
    // rules are in the way, and each of them cost a round of "one side animates and
    // the other pops in":
    //
    //   - **Moving the focused workspace inserts *and* activates it** in a single
    //     step, so the focus can follow it across. There is no switch left to
    //     animate and it simply appears at its new size. Moving an unfocused one is a
    //     silent insert: it lands in the target's list and that monitor goes on
    //     showing what it was showing, so activating it afterwards is a real switch.
    //     (Verified live: the silent insert holds even when the target is the focused
    //     monitor, which is why parking focus on the other screen is enough and no
    //     third workspace is needed to park it on.)
    //   - **A monitor whose *active* workspace is taken away picks a replacement at
    //     the same position in its list**, and that can be the workspace that just
    //     arrived. Then the activation meant to slide it in is a no-op instead. Only
    //     one monitor can be exposed to this -- whichever one is having its workspace
    //     taken second, since by then the other one has already arrived -- which is
    //     exactly why this used to work in one direction and not the other. It showed
    //     up on the laptop first only because that monitor had fewer workspaces, so
    //     the arrival landed next to the departure.
    //
    // Both are avoided by making each workspace neither focused nor active before it
    // moves. As one batch (see `send`):
    //
    //   1  activate a workspace on the other monitor that is not the one we are
    //      swapping for. This does both jobs at once: it takes focus off ours before
    //      it moves, and it means the other monitor is not showing its own workspace
    //      when that workspace is taken away, so it never has to pick a replacement.
    //   2  move ours across. This monitor does pick a replacement, but its own
    //      workspace has not arrived yet, so it cannot pick that.
    //   3  move theirs here.
    //   4-5 put each one at the index the workspace it displaced was sitting at, so
    //      the swap does not renumber Mod+1..9 out from under you.
    //   6-7 activate both, which is what draws the two slides.
    //   8  put focus back on the monitor it started on, which is now showing the other
    //      workspace. Focus is a side effect of activating, so 6 and 7 leave it on
    //      whichever workspace went last -- and focus should stay with the screen you
    //      are sitting in front of, not ride along with the workspace to the other
    //      one. This is a monitor focus and not a workspace one on purpose: both
    //      monitors are already showing the right workspace by now, so it moves focus
    //      without activating anything, and cannot disturb either slide.
    function swapMonitorWorkspaces() {
        const here = root.focusedWorkspace;
        if (!here)
            return;

        const otherOutput = root._nextOutput(here.output);
        if (!otherOutput)
            return;

        const there = root.activeWorkspaceFor(otherOutput);
        if (!there || there.id === here.id)
            return;

        // Step 1's parking spot: the workspace nearest the one we are swapping for, so
        // the slide it sets up is the short one. niri keeps an empty workspace at the
        // end of every monitor's list, so there is essentially always one to pick --
        // but if the other monitor really is showing its only workspace, focus goes to
        // the monitor instead. That case cannot avoid the second rule above, and it is
        // a swap of an empty workspace, which has nothing to watch anyway.
        const parkable = root.workspaces.filter(w => w.output === otherOutput && w.id !== there.id);
        const park = parkable.length ? parkable.reduce((best, w) => Math.abs(w.idx - there.idx) < Math.abs(best.idx - there.idx) ? w : best) : null;

        root.send([
            park ? {
                Action: {
                    FocusWorkspace: {
                        reference: {
                            Id: park.id
                        }
                    }
                }
            } : {
                Action: {
                    FocusMonitor: {
                        output: otherOutput
                    }
                }
            },
            {
                Action: {
                    MoveWorkspaceToMonitor: {
                        output: otherOutput,
                        reference: {
                            Id: here.id
                        }
                    }
                }
            },
            {
                Action: {
                    MoveWorkspaceToMonitor: {
                        output: here.output,
                        reference: {
                            Id: there.id
                        }
                    }
                }
            },
            {
                Action: {
                    MoveWorkspaceToIndex: {
                        index: there.idx,
                        reference: {
                            Id: here.id
                        }
                    }
                }
            },
            {
                Action: {
                    MoveWorkspaceToIndex: {
                        index: here.idx,
                        reference: {
                            Id: there.id
                        }
                    }
                }
            },
            {
                Action: {
                    FocusWorkspace: {
                        reference: {
                            Id: there.id
                        }
                    }
                }
            },
            {
                Action: {
                    FocusWorkspace: {
                        reference: {
                            Id: here.id
                        }
                    }
                }
            },
            {
                Action: {
                    FocusMonitor: {
                        output: here.output
                    }
                }
            }
        ]);
    }

    // The next output to the right of this one, wrapping. Two monitors is the case
    // this exists for and there it just means "the other one"; ordering by position
    // is what keeps a third from making the answer arbitrary. Outputs come from the
    // workspace list rather than `Quickshell.screens` so a monitor niri is not laying
    // workspaces out on cannot be picked; geometry comes from the screens, which is
    // the only place the shell already knows it.
    function _nextOutput(fromName: string): string {
        const names = [];
        for (const w of root.workspaces) {
            if (w.output && names.indexOf(w.output) < 0)
                names.push(w.output);
        }
        if (names.length < 2)
            return "";

        names.sort((a, b) => {
            const sa = Quickshell.screens.find(s => s.name === a);
            const sb = Quickshell.screens.find(s => s.name === b);
            return ((sa?.x ?? 0) - (sb?.x ?? 0)) || ((sa?.y ?? 0) - (sb?.y ?? 0));
        });

        const i = names.indexOf(fromName);
        if (i < 0)
            return "";
        return names[(i + 1) % names.length];
    }

    property string _queued: ""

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

    // Opened on the first request and then left open -- niri serves as many requests
    // as it is sent on one connection. Nothing reads the replies except to notice a
    // rejected request, which is otherwise completely silent.
    Socket {
        id: rpc

        path: Quickshell.env("NIRI_SOCKET")
        connected: false

        onConnectionStateChanged: {
            if (connected && root._queued !== "") {
                write(root._queued);
                flush();
                root._queued = "";
            }
        }

        parser: SplitParser {
            onRead: line => {
                if (line.indexOf('"Err"') >= 0)
                    console.warn("Niri: request rejected:", line);
            }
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
