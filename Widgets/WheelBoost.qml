import QtQuick
import qs.Services

// Drop inside any Flickable/ListView in the shell to keep its wheel scrolling usable
// when niri's touchpad `scroll-factor` is turned down.
//
// The problem this exists for: `scroll-factor` scales the axis deltas the compositor
// hands to every client, and a Qt Flickable consumes those deltas strictly linearly --
// one scrolled pixel per delivered pixel. GTK and the browsers do not; they run their
// own kinetic acceleration on top, which quietly hides a low factor. So a setting that
// feels right in Firefox leaves the shell's own panels crawling, and at 0.10 they are
// effectively stuck. Dividing the factor back out here is what keeps "slow scrolling in
// apps" from meaning "broken scrolling in the shell".
//
// Only the continuous (pixelDelta) path is touched -- that is the trackpad. A discrete
// mouse wheel is handed back to the Flickable unaccepted so its notch feel stays
// exactly as Qt tuned it, and because mouseScrollFactor is a separate setting that
// defaults to 1.0 anyway.
WheelHandler {
    id: root

    // Passed explicitly rather than read off `parent`: Flickable's default property
    // reparents what it is given onto its contentItem, so `parent` here is the moving
    // content, not the viewport that owns contentY.
    required property Flickable flick

    // Clamped: 1 means never make scrolling *faster* than the compositor intended, and
    // the ceiling stops a near-zero factor from turning one flick into a whole page.
    readonly property real boost: Math.max(1, Math.min(10, 1 / Math.max(0.01, Settings.touchpadScrollFactor)))

    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad

    onWheel: event => {
        console.error("ZDBG wheel px=" + event.pixelDelta.y + " ang=" + event.angleDelta.y + " y=" + root.flick.contentY + "/" + root.flick.contentHeight + " h=" + root.flick.height);
        // No pixelDelta means a discrete wheel. Decline it; Flickable handles it.
        if (event.pixelDelta.y === 0) {
            event.accepted = false;
            return;
        }
        const span = Math.max(0, root.flick.contentHeight - root.flick.height);
        root.flick.contentY = Math.max(0, Math.min(span, root.flick.contentY - event.pixelDelta.y * root.boost));
        event.accepted = true;
    }
}
