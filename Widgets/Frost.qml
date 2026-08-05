import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import qs.Config
import qs.Services

// The frost sample, for the styles that ask for one.
//
// niri does not blur what is behind a layer surface, so there is no compositor frosting to sit on.
// What makes frost possible anyway is that Zephyr draws the wallpaper itself (SPEC §4.10): the shell
// owns the image, so it can draw the part of it that lies behind a surface and blur that.
//
// Frost is not decoration in Atmospheric -- it is what makes the density work. The fills are
// 0.70-0.86, which by design lets a quarter of what is behind show through (DESIGN.md §2.1 forbids
// solving legibility with a scrim, so it has to be solved inside the surface). With frost the thing
// showing through is blurred wallpaper; without it, it is whatever window happens to be underneath,
// and body text lands on live terminal output. Measured on this machine before the fix: 25%
// bleed-through of a text editor straight through the Hub.
//
// ---- why this is per-window and not per-output ----
//
// DESIGN.md §8 rule 2 asks for one blur per output, produced once in the wallpaper layer and sampled
// by every surface. That cannot be done: a ShaderEffectSource can only sample an item in its own
// window's scene graph, and every panel here is its own layer-shell window. Cross-window texture
// sharing is not something Qt offers.
//
// So the blur is per frosted surface, with two mitigations that keep the intent:
//
//   Only the Panel role gets frost, and there is at most one Panel surface per window -- so this is
//   really one blur per *visible window*, and a closed panel has none.
//   The blur covers the surface's own bounds rather than the screen, so a 380px toast blurs 380px
//   of wallpaper rather than 2880.
//
// That is a real divergence from the design document, recorded here rather than quietly absorbed.
ClippingRectangle {
    id: frost

    color: "transparent"
    antialiasing: true

    // Every window that draws frost is full-screen with its input masked back to its content (the
    // bar's trick, applied to the toast layer and the OSD as well), so window coordinates and output
    // coordinates are the same thing. That is what lets the wallpaper be positioned by a simple
    // offset instead of by a global-coordinate lookup Wayland would not answer.
    //
    // The screen is handed in rather than discovered, and that is not tidiness -- it is the fix for
    // the bug that made frost render nothing at all on the first pass. `QsWindow.window` is null for
    // an item in a window that is not currently visible, which every drop panel is at startup, and it
    // does not emit a change signal when the window appears. So the binding evaluated once to null,
    // the wallpaper's size came out zero, and the panels looked plausibly-translucent with no warning
    // anywhere. Passing the screen down from the window is the only version that cannot go stale.
    property var screen: null

    readonly property var scr: frost.screen ?? QsWindow.window?.screen ?? null
    readonly property var win: QsWindow.window

    readonly property string source: {
        Wallpaper.generation;
        const path = Wallpaper.pathFor(frost.scr);
        return path ? "file://" + path : "";
    }

    visible: frost.scr !== null && frost.source !== "" && frost.width > 0 && frost.height > 0

    // Where this surface sits on the output. Recomputed rather than bound, because mapToItem is a
    // function call: it re-evaluates when the properties *named in the binding* change, and an
    // ancestor moving is not one of them. A panel that animates in would otherwise keep the offset it
    // had at its starting position.
    property point originInWindow: Qt.point(0, 0)

    function recompute() {
        const w = QsWindow.window;
        if (!w?.contentItem || frost.width <= 0)
            return;
        frost.originInWindow = frost.mapToItem(w.contentItem, 0, 0);
    }

    onVisibleChanged: {
        frost.recompute();
        if (frost.visible)
            settle.restart();
    }
    onWidthChanged: frost.recompute()
    onHeightChanged: frost.recompute()

    // A short settling pass after the surface appears, then nothing. This covers the entrance
    // animation and any relayout that follows it; at rest a frosted surface does not move, so paying
    // for a position check every frame forever would be paying for nothing.
    Timer {
        id: settle
        interval: 32
        repeat: true
        triggeredOnStart: true
        running: false
        property int ticks: 0

        onTriggered: {
            frost.recompute();
            settle.ticks++;
            if (settle.ticks * settle.interval > Math.max(400, Style.t.animEnter + 120)) {
                settle.running = false;
                settle.ticks = 0;
            }
        }

        onRunningChanged: if (settle.running)
            settle.ticks = 0
    }

    // Opaque, and underneath the blur. A MultiEffect's output alpha is not guaranteed to be 1
    // everywhere its input's was, and any pixel where it is not is a pixel of live desktop showing
    // through a panel. Costs one rectangle and removes a whole class of "why is that see-through".
    Rectangle {
        anchors.fill: parent
        color: Colors.background
    }

    Item {
        id: sample

        // The whole output's worth of wallpaper, shifted so that the piece of it behind this surface
        // lands inside the surface. Clipped by the parent, so only that piece is ever rasterised.
        x: -frost.originInWindow.x
        y: -frost.originInWindow.y
        width: frost.scr?.width ?? 0
        height: frost.scr?.height ?? 0

        Image {
            anchors.fill: parent
            source: frost.source
            fillMode: Wallpaper.fillMode
            asynchronous: true
            cache: true

            // Decoded at a fraction of the panel's resolution: it is about to be blurred by 32px, so
            // there is nothing in the full-resolution image for the blur to preserve, and this is the
            // single biggest lever on what frost costs.
            sourceSize.width: Math.round((frost.scr?.width ?? 1) / 3)
            sourceSize.height: Math.round((frost.scr?.height ?? 1) / 3)
        }

        // Released with the surface. A panel that is closed holds no blur at all, which is DESIGN.md
        // §8 rule 1 -- nothing renders an effect while invisible.
        layer.enabled: frost.visible
        layer.effect: MultiEffect {
            blurEnabled: true

            // Both of these are style tokens the user can tune (Settings -> Style), with the `??`
            // covering the one style that never asks for frost and so declares neither. The px
            // figure matters more than it looks: the Image above is decoded at a third of the
            // output's resolution *because* it is about to be blurred by roughly this much, so a
            // frost turned down to a few px is sampling a texture that no longer has the detail to
            // reward it.
            blurMax: Style.t.frostBlur ?? 32
            blur: 1.0

            // Desaturated, not saturated. Frost should carry the wallpaper's colour without its
            // detail or its intensity; a fully saturated blur reads as stained glass and fights the
            // palette that was derived from the same image.
            saturation: -0.3

            // Darkened, because every surface stacks its own translucent fill on top of this and the
            // sum tends bright -- and on an OLED panel a darker frost is also cheaper to light.
            // Negated at the read site so the token can be a "dim" that goes up.
            brightness: -(Style.t.frostDim ?? 0.12)
        }
    }
}
