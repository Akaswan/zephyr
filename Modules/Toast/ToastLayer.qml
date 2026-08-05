import QtQuick
import QtQuick.Layouts
import Quickshell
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

    ColumnLayout {
        id: stack

        width: Theme.toastWidth

        anchors {
            top: parent.top
            right: parent.right
            rightMargin: Theme.barSideInset

            // Below the bar normally, and below an open drop panel when there is one. Both live in
            // the top-right corner, and a toast hidden behind the Hub is a toast you never see --
            // which for a prompt that is waiting on an answer is the whole feature failing.
            topMargin: Panels.anyOpen ? Theme.barGap * 2 + Theme.barItemHeight + Theme.panelHeight + Theme.spaceCard : Theme.barGap * 2 + Theme.barItemHeight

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
