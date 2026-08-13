import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import qs.Config
import qs.Services

// The window every drop-panel is: a full-screen overlay so a click anywhere outside
// dismisses it, with the panel itself anchored under the bar.
//
// One file for all three panels (Hub, G14, Notifications), because they share their
// geometry by design -- DESIGN.md §8 and SPEC §4.3 both say a difference in panel size
// reads as broken, and the only reliable way to hold that is to have one place decide
// it.
//
// Content is a Component, not a child. That is not ceremony: it is what makes the
// panel build on open and tear down on close. A panel that stays alive while hidden
// comes back exactly as you left it -- accordions open, a filter still typed, a
// password field half filled -- and every card would otherwise need its own reset
// hook. Destroying the subtree is that reset, once, and it covers cards that do not
// exist yet.
//
// The entrance is where the three styles differ most, and it is the style's signature.
// All three live here rather than in Surface because an entrance animates the window's
// content, not a surface's fill:
//
//   Architectural  slides 9px on one axis and stops. A thing snapping into a slot.
//   Vitreous       fades and floats 14px. Motion allowed to be felt.
//   Atmospheric    dissolves: blur out, scale 1.03->1, fade. Slow, and the cost.
PanelWindow {
    id: win

    // Which panel this is, as Panels knows it.
    required property string panelId

    required property Component content

    readonly property bool shouldShow: Panels.isOpen(win.panelId) && Panels.screen !== null

    // Held true across the closing animation. A PanelWindow that goes invisible the
    // instant `open` flips takes its own exit animation with it.
    property bool rendered: false

    property int panelWidth: Theme.panelWidth
    property int panelHeight: Theme.panelHeight

    // A panel normally sizes from its root item's implicit height. A layout with a
    // bottom spacer can instead expose `panelContentHeight`, the visible content edge
    // before that spacer, so the panel still has equal outer insets.
    readonly property real contentHeight: loader.item?.panelContentHeight ?? loader.item?.implicitHeight ?? 0

    // Which edge the panel hangs from.
    property string align: "right"

    screen: Panels.screen
    visible: win.shouldShow || win.rendered
    color: "transparent"

    onShouldShowChanged: if (win.shouldShow)
        win.rendered = true

    // Keep retiring the surface separate from the opacity Behavior. Tying the
    // two together lets the Behavior restart while the window visibility
    // binding resolves, flashing the panel back to its resting opacity.
    Timer {
        id: retire

        interval: Style.t.animExit
        repeat: false
        onTriggered: {
            if (!win.shouldShow)
                win.rendered = false;
        }
    }

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    WlrLayershell.namespace: "zephyr-" + win.panelId
    WlrLayershell.layer: WlrLayer.Overlay

    // None until something inside actually needs typing, then Exclusive for as long as
    // it does.
    //
    // Neither constant works as a *resting* value. Exclusive at rest costs a click on
    // the way in, handing focus to this surface before anything inside sees the press;
    // OnDemand at rest costs one on the way out, because niri focuses an on-demand layer
    // surface the moment it maps and the click that takes focus away is consumed doing
    // exactly that -- so the press meant for the bar pill went to the window under the
    // cursor and closing the panel took two clicks.
    //
    // The transient value used to be OnDemand as well, and that silently did nothing:
    // niri gives an on-demand surface the keyboard when it *maps*, so flipping an
    // already-mapped surface to OnDemand leaves the keyboard exactly where it was --
    // which is why the Wi-Fi password field could not be typed into. Exclusive is
    // unconditional, and the click that opened the field has already happened, so the
    // usual cost of Exclusive is not paid here.
    WlrLayershell.keyboardFocus: Panels.wantsKeyboard ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // No scrim, no dim, no vignette. The desktop shows through at full brightness --
    // DESIGN.md §2.1 is a hard rule, and this is the surface most tempted to break it.
    // This area only swallows presses so a click out here dismisses the panel.
    MouseArea {
        anchors.fill: parent
        onPressed: Panels.close()
    }

    Item {
        id: shell

        width: win.panelWidth
        height: Math.max(win.contentHeight + Theme.padPanel * 2, win.panelHeight)

        anchors {
            top: parent.top
            // PanelWindow's usable area already begins after the bar's exclusive
            // zone. Add only niri's normal outer gap so this edge lands on the
            // same horizontal line as application windows, rather than adding the
            // reserved bar height a second time.
            topMargin: Theme.barGap
            right: win.align === "right" ? parent.right : undefined
            left: win.align === "left" ? parent.left : undefined
            horizontalCenter: win.align === "center" ? parent.horizontalCenter : undefined
            rightMargin: Theme.barSideInset
            leftMargin: Theme.barSideInset
        }

        // Grows out of the corner it is anchored to rather than from its own middle, so
        // it reads as unfolding from the bar item that opened it.
        transformOrigin: win.align === "right" ? Item.TopRight : (win.align === "left" ? Item.TopLeft : Item.Top)

        // ---- entrance / exit ---------------------------------------------
        readonly property bool shown: win.shouldShow

        opacity: shell.shown ? 1 : 0
        scale: shell.shown ? 1 : (Style.t.enterMode === "dissolve" ? Style.t.enterScale : 1)
        y: shell.shown ? 0 : (Style.t.enterMode === "float" ? Style.t.enterSlide : (Style.t.enterMode === "slide" ? -Style.t.enterSlide : 0))

        Behavior on opacity {
            NumberAnimation {
                duration: shell.shown ? Style.t.animEnter : Style.t.animExit
                easing.type: Style.t.easing
                easing.bezierCurve: Style.t.easingCurve
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: shell.shown ? Style.t.animEnter : Style.t.animExit
                easing.type: Style.t.easing
                easing.bezierCurve: Style.t.easingCurve
            }
        }

        Behavior on y {
            NumberAnimation {
                duration: shell.shown ? Style.t.animEnter : Style.t.animExit
                easing.type: Style.t.easing
                easing.bezierCurve: Style.t.easingCurve
            }
        }

        // Atmospheric's dissolve. Animating `blur` re-runs the effect pipeline every
        // frame for the whole entrance, so this is a one-second budget and never a
        // resting state: the layer is dropped the moment the animation finishes, every
        // time, without exception (DESIGN.md §8 rules 3 and 5).
        layer.enabled: false
        layer.effect: MultiEffect {
            blurEnabled: true
            blurMax: 24
            blur: dissolve.amount
        }

        QtObject {
            id: dissolve
            property real amount: 0
        }

        onShownChanged: {
            if (shell.shown) {
                win.rendered = true;
                retire.stop();
            } else if (win.rendered) {
                retire.restart();
            }

            if (Style.t.enterMode !== "dissolve")
                return;
            shell.layer.enabled = true;
            dissolveAnim.from = shell.shown ? 1 : 0;
            dissolveAnim.to = shell.shown ? 0 : 0.6;
            dissolveAnim.duration = shell.shown ? Style.t.animEnter : Style.t.animExit;
            dissolveAnim.restart();
        }

        NumberAnimation {
            id: dissolveAnim
            target: dissolve
            property: "amount"
            easing.type: Easing.InOutQuad
            onFinished: shell.layer.enabled = false
        }

        // Tell Panels where this panel is while it is the open one, so the toast stack
        // can step around the real rectangle instead of the largest possible one.
        // `when` rather than an unconditional assignment: a Binding restores the
        // previous value when it deactivates, so closing the panel puts the height back
        // to zero without a second handler, and only ever one of the five panels is
        // driving these at a time.
        Binding {
            target: Panels
            property: "openPanelHeight"
            value: shell.height
            when: win.shouldShow
        }

        Binding {
            target: Panels
            property: "openPanelWidth"
            value: shell.width
            when: win.shouldShow
        }

        Binding {
            target: Panels
            property: "openPanelAlign"
            value: win.align
            when: win.shouldShow
        }

        // A press inside the panel must not reach the dismiss area behind it.
        MouseArea {
            anchors.fill: parent
            onPressed: mouse => mouse.accepted = true
        }

        Surface {
            anchors.fill: parent
            role: Surface.Role.Panel
            screen: win.screen
        }

        Loader {
            id: loader

            // Tied to `rendered` rather than `shouldShow` so the teardown lands in the
            // same step that hides the window: unloading during the fade would collapse
            // the content height and animate the panel shrinking on its way out.
            active: win.rendered
            sourceComponent: win.content

            // All four sides: the panel is taller than its content whenever the height
            // floor is what governs, and only a stretched content column can hand that
            // extra height down to the cards that absorb it.
            anchors.fill: parent
            anchors.margins: Theme.padPanel
        }
    }
}
