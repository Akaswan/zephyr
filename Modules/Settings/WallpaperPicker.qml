import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.Config
import qs.Services
import qs.Widgets

// The wallpaper picker: a horizontal strip of previews, the current one marked.
//
// It replaced a collapsed list of file *names*, which asked the reader to remember
// what `sunset-03.jpg` looked like -- and the wallpaper is the one setting in this
// shell whose whole content is an image. It is also the setting the rest of the page
// depends on (SPEC §4.13's first palette source is the wallpaper), so it sits at the
// top of the Theme page rather than under the thing it feeds.
//
// Kept in Modules/Settings rather than Widgets: Widgets is the primitive vocabulary,
// and this is one screen's worth of composition built out of it.
ColumnLayout {
    id: root

    Layout.fillWidth: true
    spacing: Theme.gapTight

    readonly property string dir: Settings.wallpaperDir
    readonly property string current: Settings.wallpaper

    // The wallpaper the page opened on, which is the one the strip leads with.
    // A snapshot rather than a binding to `current` on purpose: making the live
    // selection sort itself to the front would re-shuffle the whole strip under the
    // cursor on every click, and the second click would land on a different image
    // than the one it was aimed at. Picking a wallpaper marks it; it does not move
    // anything. The order settles again the next time the page opens.
    property string leading: ""

    Component.onCompleted: root.leading = root.current

    // The directory listing, as absolute paths, alphabetical -- with the leading
    // wallpaper hoisted to the front. That also covers a wallpaper set from outside
    // this picker (an IPC call, a hand-edited settings file) which is not in the
    // directory at all: it still has to be in the strip, or the strip claims nothing
    // is chosen.
    readonly property var entries: {
        const listed = wallpapers.files.map(f => ({
                    name: f,
                    path: root.dir + "/" + f
                }));
        if (root.leading === "")
            return listed;

        const at = listed.findIndex(e => e.path === root.leading);
        const lead = at >= 0 ? listed.splice(at, 1)[0] : {
            name: root.leading.split("/").pop(),
            path: root.leading
        };
        listed.unshift(lead);
        return listed;
    }

    // Which tile the cursor is over, so the caption below can name it. -1 is "none",
    // and the caption falls back to what is actually set.
    property int hoveredIndex: -1

    function display(path: string): string {
        return path.replace(Quickshell.env("HOME"), "~");
    }

    GroupLabel {
        text: "Wallpaper"
    }

    Well {
        Layout.fillWidth: true

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: Theme.wallpaperTileHeight

            ListView {
                id: view

                anchors.fill: parent
                orientation: ListView.Horizontal
                spacing: Theme.gapGroup
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                // Two tiles of headroom either side: enough that a flick never
                // shows a hole, without decoding the whole directory at once.
                // Every one of these is a full-resolution photograph on disk.
                cacheBuffer: Theme.wallpaperTileWidth * 2

                model: root.entries

                // Wheel scrolling, because a horizontal Flickable ignores a vertical
                // wheel and a mouse only has one. Glided rather than jumped: the
                // strip is the one place on this page where the motion is the point.
                WheelHandler {
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onWheel: event => {
                        const d = event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x;
                        view.glideBy(-d);
                    }
                }

                // Chains off the animation's own destination rather than the live
                // contentX, so three quick notches travel three notches instead of
                // re-aiming at wherever the first one had got to.
                function glideBy(dx: real) {
                    const max = Math.max(0, view.contentWidth - view.width);
                    const from = glide.running ? glide.to : view.contentX;
                    glide.stop();
                    glide.from = view.contentX;
                    glide.to = Math.max(0, Math.min(max, from + dx));
                    glide.start();
                }

                NumberAnimation {
                    id: glide

                    target: view
                    property: "contentX"
                    duration: Theme.animState * 2
                    easing.type: Easing.OutCubic
                }

                // A drag takes the strip back off the animation immediately;
                // otherwise the glide keeps pulling against the finger.
                onMovementStarted: glide.stop()

                // Staggered, and capped: a directory of sixty would otherwise still
                // be arriving a second after the page opened. DESIGN.md §9.
                populate: Transition {
                    SequentialAnimation {
                        PauseAnimation {
                            // Clamped at zero: ViewTransition.index is -1 for an item
                            // the view did not attach one to, and a negative duration
                            // is a scene warning per tile.
                            duration: Math.max(0, Math.min(ViewTransition.index * 18, 160))
                        }
                        ParallelAnimation {
                            NumberAnimation {
                                property: "opacity"
                                from: 0
                                to: 1
                                duration: Theme.animEnter
                                easing.type: Easing.OutCubic
                            }
                            NumberAnimation {
                                property: "y"
                                from: 10
                                to: 0
                                duration: Theme.animEnter
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                }

                add: Transition {
                    NumberAnimation {
                        property: "opacity"
                        from: 0
                        to: 1
                        duration: Theme.animEnter
                    }
                }

                delegate: Item {
                    id: tile

                    required property var modelData
                    required property int index

                    width: Theme.wallpaperTileWidth
                    height: Theme.wallpaperTileHeight

                    readonly property bool selected: tile.modelData.path === root.current

                    Surface {
                        id: surface

                        anchors.fill: parent
                        role: Surface.Role.Control
                        on: tile.selected
                        hovered: ma.containsMouse
                        pressed: ma.pressed

                        // ClippingRectangle rather than `clip: true`, which ignores
                        // radius (DESIGN.md §9). Inset by the frame width, and its
                        // radius reduced by the same amount, so the corner of the
                        // photo stays concentric with the corner of the surface in
                        // every style's radius scale.
                        ClippingRectangle {
                            anchors.fill: parent
                            anchors.margins: Theme.wallpaperTileInset
                            radius: Math.max(2, Theme.radiusFor(Surface.Role.Control) * Style.t.radiusScale - Theme.wallpaperTileInset)
                            color: "transparent"
                            antialiasing: true

                            MaterialIcon {
                                anchors.centerIn: parent
                                visible: preview.status !== Image.Ready
                                name: preview.status === Image.Error ? "broken_image" : "image"
                                size: 20
                                color: Theme.fgDim
                            }

                            Image {
                                id: preview

                                anchors.fill: parent
                                source: "file://" + tile.modelData.path
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true

                                // Cached, unlike the wallpaper itself: these are
                                // decoded down to tile size, and the cache is what
                                // makes reopening the page instant instead of
                                // re-reading sixty files off disk.
                                sourceSize.width: Math.round(tile.width * Screen.devicePixelRatio)
                                sourceSize.height: Math.round(tile.height * Screen.devicePixelRatio)

                                // Fades in as it decodes, so the strip fills rather
                                // than snapping tile by tile.
                                opacity: preview.status === Image.Ready ? 1 : 0

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: Theme.animEnter
                                        easing.type: Easing.OutCubic
                                    }
                                }

                                // The hover channel a photograph can carry: it leans
                                // toward you inside its own frame. Scale, not an
                                // effect -- DESIGN.md §8 rule 4, and this is the one
                                // widget in the shell whose content is a bitmap.
                                scale: ma.containsMouse ? 1.06 : 1.0

                                Behavior on scale {
                                    NumberAnimation {
                                        duration: Theme.animState
                                        easing.type: Easing.OutCubic
                                    }
                                }
                            }
                        }

                        // One of DESIGN.md §2.6's four sanctioned solid accents ("a
                        // badge that is on"). The frame alone says selected in
                        // Architectural and Atmospheric, but in Vitreous a tinted
                        // 3px frame around a bright photo is easy to miss.
                        Badge {
                            anchors {
                                right: parent.right
                                top: parent.top
                                margins: Theme.wallpaperTileInset + 2
                            }
                            size: 18
                            icon: "check"
                            on: true

                            opacity: tile.selected ? 1 : 0
                            scale: tile.selected ? 1 : 0.6

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: Theme.animState
                                }
                            }
                            Behavior on scale {
                                NumberAnimation {
                                    duration: Theme.animState
                                    easing.type: Easing.OutBack
                                }
                            }
                        }
                    }

                    MouseArea {
                        id: ma

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: root.hoveredIndex = tile.index
                        onExited: {
                            if (root.hoveredIndex === tile.index)
                                root.hoveredIndex = -1;
                        }
                        onClicked: Wallpaper.set(tile.modelData.path)
                    }
                }
            }

            Note {
                anchors.centerIn: parent
                width: parent.width
                visible: root.entries.length === 0
                centered: true
                text: wallpapers.value === null ? "Reading " + root.display(root.dir) + "…" : "Nothing in " + root.display(root.dir)
            }
        }
    }

    // The caption. Names whatever the cursor is over, and otherwise what is set --
    // so the strip needs no per-tile label, which at this size would be an unreadable
    // line of elided filename under every photograph.
    Note {
        Layout.fillWidth: true
        elide: Text.ElideMiddle
        wrapMode: Text.NoWrap

        text: {
            if (root.hoveredIndex >= 0 && root.hoveredIndex < root.entries.length)
                return root.entries[root.hoveredIndex].name;
            if (root.current !== "")
                return root.display(root.current);
            return "None set — the shell draws its own, and frost has nothing to sample without one";
        }
    }

    Poll {
        id: wallpapers

        // Only while the page is on screen. A directory listing is cheap but it is
        // still a process, and this page stays open for as long as someone is
        // looking at it.
        running: root.visible
        interval: 15000
        command: ["bash", "-lc", `ls -1 '${Settings.wallpaperDir}' 2>/dev/null | grep -iE '\\.(jpg|jpeg|png|webp|bmp)$' | head -60`]
        parse: out => String(out).trim().split("\n").filter(l => l.length)

        readonly property var files: wallpapers.value ?? []
    }
}
