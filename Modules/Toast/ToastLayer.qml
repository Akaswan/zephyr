import QtQuick
import QtQuick.Layouts
import Quickshell
// For NotificationUrgency, used below to decide whether a popup is a "bad" toast.
// Without it that expression threw a ReferenceError on every notification and every
// critical one was rendered as ordinary -- the long-standing warning in `qs log`.
import Quickshell.Services.Notifications
import Quickshell.Wayland
import qs.Config
import qs.Services
import qs.Widgets

// The one overlay every transient thing uses: notification popups, the dGPU offer, the DND
// suggestion, a screenshot confirmation. SPEC §4.6 is explicit that these are one mechanism
// with several triggers rather than three implementations that drift apart.
//
// Three properties this surface has to keep, and they are the reason it is not just a window
// with some text in it:
//
//   It appears unprompted, so it must never steal focus. keyboardFocus stays None, always.
//   It must not swallow clicks meant for what is under it, so the window is only as big as the
//   stack and the empty area below it is not part of the surface at all.
//   It must not reserve space, or every toast would reflow the desktop.
PanelWindow {
    id: win

    required property var modelData

    // Toasts from the queue plus live notification popups. Both go through the same delegate,
    // because a notification *is* a toast with a longer body -- and DESIGN.md §7 lists one
    // Toast row, not one per source.
    readonly property var notifPopups: Notifs.live.filter(n => Notifs.shouldPopup(n))
    readonly property int total: Toasts.items.length + win.notifPopups.length

    screen: win.modelData
    color: "transparent"
    visible: win.total > 0

    // Only the internal panel unless there is no internal panel. A notification on every
    // monitor is a notification you dismiss twice.
    readonly property bool primary: win.screen?.name === "eDP-1" || Quickshell.screens.length === 1

    WlrLayershell.namespace: "zephyr-toasts"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    exclusionMode: ExclusionMode.Ignore

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    // Full-screen, with input masked back to the stack. The obvious alternative -- a window only as
    // big as the stack -- keeps the desktop clickable just as well, but it also makes this window's
    // coordinate system unrelated to the output's, and Frost needs those to be the same thing to
    // position the wallpaper it samples. The bar already uses this trick for its own overhang.
    mask: Region {
        x: stack.x
        y: stack.y
        width: stack.width
        height: stack.height
    }

    // Whether an open drop panel is actually in the way of this stack.
    //
    // Three separate conditions, and only the last one used to be checked -- so a Hub
    // open on the *other* monitor pushed this monitor's notifications down by the height
    // of a panel that was not on screen, which is the "imaginary hub window" the toasts
    // were queueing under. And a panel open on this monitor pushed them down by
    // `Theme.panelHeight` even when the panel had sized itself to a much shorter
    // content height, or was anchored to the opposite edge.
    readonly property bool panelOnThisScreen: Panels.anyOpen && Panels.screen === win.screen

    // The open panel's horizontal extent, in this window's coordinates. Both surfaces
    // are full-output, so no mapping is needed -- but this one ignores the bar's
    // exclusive zone (see `exclusionMode` above) and the panel does not, which is why
    // the vertical arithmetic below has to add the bar back in.
    readonly property real panelLeft: {
        if (Panels.openPanelAlign === "left")
            return Theme.barSideInset;
        if (Panels.openPanelAlign === "center")
            return (win.width - Panels.openPanelWidth) / 2;
        return win.width - Theme.barSideInset - Panels.openPanelWidth;
    }

    readonly property bool panelInTheWay: {
        if (!win.panelOnThisScreen || Panels.openPanelHeight <= 0)
            return false;
        const toastLeft = win.width - Theme.barSideInset - Theme.toastWidth;
        const toastRight = win.width - Theme.barSideInset;
        return win.panelLeft + Panels.openPanelWidth > toastLeft && win.panelLeft < toastRight;
    }

    ColumnLayout {
        id: stack

        width: Theme.toastWidth

        anchors {
            top: parent.top
            right: parent.right
            rightMargin: Theme.barSideInset

            // Below the bar normally, and below an open drop panel when one is genuinely
            // overlapping this corner. A toast hidden behind the Hub is a toast you never
            // see -- which for a prompt that is waiting on an answer is the whole feature
            // failing -- but a toast pushed below a panel that is not there is just as bad.
            //
            // `barGap * 2 + barItemHeight` is the bar's exclusive zone plus niri's outer
            // gap: the line application windows and the drop-panels start at.
            topMargin: Theme.barGap * 2 + Theme.barItemHeight + (win.panelInTheWay ? Panels.openPanelHeight + Theme.spaceCard : 0)

            Behavior on topMargin {
                NumberAnimation {
                    duration: Theme.animState
                    easing.type: Easing.OutCubic
                }
            }
        }
        spacing: Theme.gapGroup

        // Notifications first, then shell toasts. A shell toast is usually a response to
        // something you just did, so it belongs nearest the bottom of the stack where your
        // attention already is.
        Repeater {
            model: win.primary ? win.notifPopups : []

            delegate: Toast {
                required property var modelData

                screen: win.screen
                icon: "notifications"
                title: modelData.summary || modelData.appName
                body: modelData.body
                appName: modelData.appName
                image: modelData.image
                appIcon: modelData.appIcon
                kind: modelData.urgency === NotificationUrgency.Critical ? "bad" : "info"
                timeout: Notifs.timeoutFor(modelData)
                notification: modelData

                onDismissed: modelData.dismiss()
            }
        }

        Repeater {
            model: win.primary ? Toasts.items : []

            delegate: Toast {
                required property var modelData

                screen: win.screen
                icon: modelData.icon
                title: modelData.title
                body: modelData.body
                kind: modelData.kind
                actions: modelData.actions
                timeout: modelData.timeout

                onDismissed: Toasts.dismiss(modelData.id)
            }
        }
    }
}
