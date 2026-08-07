import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Services
import qs.Widgets

// The colour engine. SPEC §4.13 -- three sources, one algorithm picker, and a list
// of what a theme change repaints beyond the shell.
//
// Colour is a separate axis from style (DESIGN.md's opening line): this page changes
// what the palette *is*, the Style page changes how surfaces are finished. Both are
// live.
//
// Read top to bottom it is one sentence: this image, this way of reading it, this
// palette, and these other applications get it too. That ordering is the whole of
// the reorganisation -- the wallpaper used to sit *below* the source picker that
// consumes it, and the "algorithm" control was six words with no colour in it, on a
// page about colour.
//
// A Flickable for the same reason BarPage and KeybindsPage are: the settings loader
// is bottom-unbounded (see CLAUDE.md), so a page that outgrows the window overflows
// it rather than scrolling, and the algorithm previews took this page past 612px.
Flickable {
    id: root

    Layout.fillWidth: true
    Layout.fillHeight: true
    implicitHeight: Math.min(contentHeight, Theme.settingsHeight - Theme.padPanel * 4)
    contentWidth: width
    contentHeight: layout.implicitHeight
    clip: true
    flickableDirection: Flickable.VerticalFlick
    boundsBehavior: Flickable.StopAtBounds
    acceptedButtons: Qt.LeftButton

    // The previews are computed by the theme helper rather than guessed at here, and
    // asked for only while this page exists -- Theming holds the answer for the life
    // of the image so reopening the page is instant.
    readonly property string previewKey: Theming.wantedPreviewKey
    onPreviewKeyChanged: Theming.requestPreview()
    Component.onCompleted: Theming.requestPreview()

    ColumnLayout {
        id: layout

        width: root.width
        spacing: Theme.spaceCard

        // ---- 1. the image ------------------------------------------------
        WallpaperPicker {}

        // ---- 2. where the colour comes from ------------------------------
        GroupLabel {
            Layout.topMargin: Theme.gapGroup
            text: "Palette source"
        }

        Repeater {
            model: [
                {
                    id: "wallpaper",
                    label: "From the wallpaper",
                    sub: "Regenerated whenever the wallpaper changes",
                    icon: "image"
                },
                {
                    id: "manual",
                    label: "One accent, fixed",
                    sub: "For when the generated palette gets it wrong",
                    icon: "colorize"
                },
                {
                    id: "pinned",
                    label: "Pinned",
                    sub: "Keep exactly what's on screen now — the wallpaper can still cycle",
                    icon: "push_pin"
                }
            ]

            delegate: ListRow {
                required property var modelData
                required property int index

                icon: modelData.icon
                label: modelData.label
                sub: modelData.sub
                on: Settings.themeSource === modelData.id
                last: index === 2
                onClicked: Theming.setSource(modelData.id)
            }
        }

        // ---- 3a. wallpaper source: which reading of the image ------------
        ColumnLayout {
            Layout.fillWidth: true
            Layout.topMargin: Theme.gapGroup
            visible: Settings.themeSource === "wallpaper"
            spacing: Theme.gapTight

            GroupLabel {
                text: "Algorithm"
            }

            // A grid rather than the Segmented this used to be: six names in one
            // strip made the choice look like a slider from cold to hot, and it
            // could not carry a swatch. Each cell now shows what that algorithm
            // pulls out of *this* wallpaper, which is the only form of the question
            // anyone can actually answer.
            GridLayout {
                Layout.fillWidth: true
                columns: 3
                columnSpacing: Theme.gapTight
                rowSpacing: Theme.gapTight

                Repeater {
                    model: Theming.algorithms

                    delegate: Item {
                        id: algo

                        required property string modelData

                        readonly property var sample: Theming.algoPreviews[algo.modelData] ?? null
                        readonly property bool selected: Settings.themeAlgo === algo.modelData

                        Layout.fillWidth: true
                        implicitHeight: 40

                        Surface {
                            id: algoSurface

                            anchors.fill: parent
                            role: Surface.Role.Control
                            on: algo.selected
                            hovered: algoMa.containsMouse
                            pressed: algoMa.pressed

                            RowLayout {
                                anchors {
                                    fill: parent
                                    leftMargin: Theme.padControl
                                    rightMargin: Theme.padControl
                                }
                                spacing: Theme.gapTight

                                // The three seeds, in the order the palette assigns
                                // them. They overlap slightly so a trio reads as one
                                // sample of a palette rather than as three unrelated
                                // dots -- and so six of them fit across the page.
                                Row {
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: -5

                                    Repeater {
                                        model: ["primary", "secondary", "tertiary"]

                                        delegate: Swatch {
                                            required property string modelData

                                            size: 16
                                            interactive: false

                                            // Until the helper answers, the neutral
                                            // gauge tone: a placeholder that is
                                            // visibly not a colour anyone chose.
                                            swatch: algo.sample ? algo.sample[modelData] : Theme.gauge

                                            Behavior on swatch {
                                                ColorAnimation {
                                                    duration: Theme.animEnter
                                                }
                                            }
                                        }
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: algo.modelData.replace("_", " ")
                                    color: algoSurface.contentColor
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.textMeta
                                    font.weight: algo.selected ? Font.DemiBold : Font.Normal
                                    elide: Text.ElideRight

                                    Behavior on color {
                                        ColorAnimation {
                                            duration: Theme.animState
                                        }
                                    }
                                }
                            }
                        }

                        MouseArea {
                            id: algoMa

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Theming.setAlgorithm(algo.modelData)
                        }
                    }
                }
            }

            Note {
                text: {
                    if (Settings.wallpaper === "")
                        return "Set a wallpaper above and each algorithm will show what it makes of it.";
                    if (Theming.previewKey !== Theming.wantedPreviewKey)
                        return "Sampling the wallpaper…";
                    return "Vivid takes the most saturated cluster, merged averages neighbouring hues first, and the warm and cool pairs rotate the result toward one end of the spectrum.";
                }
            }
        }

        // ---- 3b. manual source: one hand-picked accent -------------------
        ColumnLayout {
            Layout.fillWidth: true
            Layout.topMargin: Theme.gapGroup
            visible: Settings.themeSource === "manual"
            spacing: Theme.gapTight

            GroupLabel {
                text: "Accent"
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.gapTight

                Repeater {
                    model: ["#c9825a", "#89b4fa", "#a6da95", "#c68aff", "#eed49f", "#ed8796", "#7aa1a6"]

                    delegate: Swatch {
                        required property string modelData
                        size: 26
                        swatch: modelData
                        selected: Settings.themeManualAccent.toLowerCase() === modelData
                        onClicked: Theming.setManualAccent(modelData)
                    }
                }

                Item {
                    Layout.fillWidth: true
                }
            }

            Note {
                text: "The rest of the palette is derived from this the same way it is from a wallpaper, so the two sources produce the same kind of shell."
            }
        }

        // ---- 3c. pinned source -------------------------------------------
        Note {
            Layout.topMargin: Theme.gapGroup
            visible: Settings.themeSource === "pinned"
            text: "Frozen at the palette below. Changing the wallpaper will not recolour anything until the source is changed back."
        }

        // ---- 4. what came out of it ---------------------------------------
        GroupLabel {
            Layout.topMargin: Theme.gapGroup
            text: "In use"
        }

        Well {
            Layout.fillWidth: true

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.gapGroup

                Repeater {
                    model: [
                        {
                            label: "Accent",
                            color: Theme.accent
                        },
                        {
                            label: "Secondary",
                            color: Colors.secondary
                        },
                        {
                            label: "Tertiary",
                            color: Colors.tertiary
                        },
                        {
                            label: "Surface",
                            color: Colors.surfaceContainer
                        },
                        {
                            label: "Text",
                            color: Colors.surfaceText
                        }
                    ]

                    delegate: RowLayout {
                        required property var modelData

                        Layout.fillWidth: true
                        spacing: Theme.gapTight

                        Swatch {
                            size: 18
                            interactive: false
                            swatch: modelData.color

                            Behavior on swatch {
                                ColorAnimation {
                                    duration: Theme.animState
                                }
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: modelData.label
                            color: Theme.fgDim
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.textMicro
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }

        // ---- 5. and who else gets it ---------------------------------------
        GroupLabel {
            Layout.topMargin: Theme.gapGroup
            text: "Repaint beyond the shell"
        }

        Flow {
            Layout.fillWidth: true
            spacing: Theme.gapTight

            Repeater {
                model: Theming.availableTargets

                delegate: Chip {
                    required property string modelData

                    label: modelData
                    primary: Settings.themeTargets[modelData] === true
                    onClicked: Theming.setTarget(modelData, Settings.themeTargets[modelData] !== true)
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Theme.gapGroup
            spacing: Theme.gapTight

            Note {
                Layout.fillWidth: true
                text: Theming.busy ? "Working…" : (Colors.generated ? "Palette generated." : "No palette yet — using the built-in fallback.")
            }

            Chip {
                icon: "refresh"
                label: "Regenerate"
                primary: true
                available: !Theming.busy
                onClicked: Theming.regenerate()
            }
        }
    }
}
