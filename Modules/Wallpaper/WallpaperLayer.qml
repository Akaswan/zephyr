import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import qs.Config
import qs.Services

// The wallpaper, one window per output, on the background layer.
//
// Two jobs. The obvious one is showing the image -- nothing else on this machine
// paints one (SPEC §4.10: no swaybg, no swww, and niri does not paint one either).
// The structural one is producing the single blurred copy per output that every
// frosted surface in the shell samples, which is the only reason Vitreous and
// Atmospheric can have frost at all (see Widgets/Frost.qml).
//
// The blurred copy sits *underneath* the crisp one and is therefore never seen. That
// looks like a waste and is the opposite: it means the blur is a real part of the
// scene graph, so its layer texture exists and can be sampled -- and because the
// content is static, Qt renders it once and then leaves it alone. One blur per output
// for the life of the wallpaper, which is DESIGN.md §8 rule 2 exactly.
PanelWindow {
    id: win

    required property var modelData

    screen: win.modelData
    color: "transparent"

    WlrLayershell.namespace: "zephyr-wallpaper"
    WlrLayershell.layer: WlrLayer.Background

    // Below everything, and taking up no space: windows tile over the wallpaper.
    exclusionMode: ExclusionMode.Ignore

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    readonly property string source: Wallpaper.pathFor(win.screen)

    // Every sourceSize below is in *logical* pixels, which is not what the output has.
    // This laptop's panel is scale 1.75: a window 1645 logical px wide is a 2880 px
    // surface, so decoding to the logical width and letting the scene graph scale it up
    // throws away 43% of the image's resolution and the wallpaper arrives soft. Only the
    // crisp copy really cares, but both are stated in the same unit so the ratio between
    // them stays meaningful.
    readonly property real dpr: win.screen?.devicePixelRatio ?? 1
    readonly property int pxWidth: Math.round(win.width * win.dpr)
    readonly property int pxHeight: Math.round(win.height * win.dpr)

    // ---- the blurred copy ------------------------------------------------
    Item {
        id: blurred

        anchors.fill: parent
        visible: win.source !== ""

        Image {
            anchors.fill: parent
            source: win.source ? "file://" + win.source : ""
            fillMode: Wallpaper.fillMode
            asynchronous: true

            // Not cached: this is a 2880x1800-class image held twice already, and the
            // pixmap cache would keep a third copy of every wallpaper ever set.
            cache: false

            // Sampled rather than displayed at 1:1, so there is no reason to decode
            // it at full resolution. Quarter size is well past what a 48px blur can
            // resolve, and it cuts the blur's own cost by the same factor.
            sourceSize.width: Math.round(win.pxWidth / 4)
            sourceSize.height: Math.round(win.pxHeight / 4)
        }

        layer.enabled: true
        layer.effect: MultiEffect {
            blurEnabled: true
            blurMax: 48
            blur: 1.0

            // Desaturated, not saturated. Frost should carry the wallpaper's *colour*
            // without its detail or its intensity -- a fully saturated blur reads as a
            // stained-glass panel rather than as frosted glass, and it fights the
            // palette that was derived from the same image.
            saturation: -0.25

            // A touch darker than the wallpaper, because every surface that samples
            // this stacks its own translucent fill on top and the sum tends bright.
            brightness: -0.06
        }
    }

    // ---- the wallpaper you actually see ----------------------------------
    Image {
        anchors.fill: parent
        source: win.source ? "file://" + win.source : ""
        fillMode: Wallpaper.fillMode
        asynchronous: true
        cache: false
        sourceSize.width: win.pxWidth
        sourceSize.height: win.pxHeight
    }

    // A plain fill for the no-wallpaper case, so a fresh install is a considered
    // colour rather than whatever the compositor happens to clear to.
    Rectangle {
        anchors.fill: parent
        visible: win.source === ""
        color: Colors.background
        z: -1
    }

    Component.onCompleted: Wallpaper.register(win.screen.name, blurred)
    Component.onDestruction: Wallpaper.unregister(win.screen.name)

    // Re-registered on a source change too: the item is the same, but the counter
    // bump is what makes every Frost re-schedule its sample against the new texture.
    onSourceChanged: Wallpaper.register(win.screen.name, blurred)
}
