pragma Singleton

import QtQuick
import Quickshell

// The one transient-overlay primitive, with several triggers. SPEC §4.6 is
// explicit about this: the GPU prompt, the notification popups and every OSD are
// one mechanism, not three separate implementations that drift apart.
//
// Everything here is data. The rendering lives in Modules/Toast/ToastLayer.qml,
// which is the only thing that knows what a toast looks like -- so a style change
// (DESIGN.md §7's Toast row) touches one file.
Singleton {
    id: root

    // [{ id, icon, title, body, kind, actions, timeout, urgency }] -- newest last,
    // so the stack grows downward in reading order.
    property var items: []
    property int maxVisible: 4

    property int _nextId: 1

    // kind drives the accent treatment, not the layout: "info" | "good" | "warn"
    // | "bad" | "prompt". A prompt is the only kind that carries actions and the
    // only one that does not auto-dismiss.
    function push(spec) {
        const item = {
            id: root._nextId++,
            icon: spec.icon ?? "info",
            title: spec.title ?? "",
            body: spec.body ?? "",
            kind: spec.kind ?? "info",
            actions: spec.actions ?? [],
            // A prompt with no timeout would sit there forever if nobody acts on
            // it, so it still gets a long backstop rather than none.
            timeout: spec.timeout ?? (spec.actions?.length ? 60000 : 4500),
            // Replaces an existing toast rather than stacking, for repeated
            // triggers of the same thing -- a profile changed twice in five
            // seconds is one toast that updates, not two that pile up.
            tag: spec.tag ?? ""
        };

        let next = root.items.slice();
        if (item.tag)
            next = next.filter(t => t.tag !== item.tag);
        next.push(item);

        // Oldest out first once the stack is full. Dropping the newest instead
        // would mean the toast that just fired is the one you never see.
        root.items = next.slice(-root.maxVisible);
        return item.id;
    }

    function dismiss(id: int) {
        root.items = root.items.filter(t => t.id !== id);
    }

    function dismissTag(tag: string) {
        root.items = root.items.filter(t => t.tag !== tag);
    }

    function clear() {
        root.items = [];
    }

    // ---- convenience wrappers, so call sites read as intent --------------
    function info(icon: string, title: string, body: string) {
        return root.push({
            icon: icon,
            title: title,
            body: body
        });
    }

    function good(icon: string, title: string, body: string) {
        return root.push({
            icon: icon,
            title: title,
            body: body,
            kind: "good"
        });
    }

    function warn(icon: string, title: string, body: string) {
        return root.push({
            icon: icon,
            title: title,
            body: body,
            kind: "warn"
        });
    }

    // A prompt: title, body, and a list of { label, danger, fn }. Used by
    // GpuToggle's free/restore offer and the DND suggestion, both of which are
    // "offers, never silently does" (SPEC §2).
    function prompt(spec) {
        return root.push(Object.assign({
            kind: "prompt"
        }, spec));
    }
}
