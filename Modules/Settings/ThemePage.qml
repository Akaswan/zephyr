import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Services
import qs.Widgets

// The colour engine. SPEC §4.13.
//
// Colour is a separate axis from style (DESIGN.md's opening line): this page changes
// what the palette *is*, the Style page changes how surfaces are finished. Both are
// live.
//
// Four sections, each one question, in the order the answers depend on each other:
//
//   1. Wallpaper       which image
//   2. Colour          how to read it, which accent out of it, and what came out
//   3. Appearance      light or dark
//   4. Beyond the shell which other applications get the palette
//
// The reorganisation (NEEDS_CHANGING item 26) is that grouping. Before it, the page was
// a flat column of eight labelled blocks at one level: the read-only "In use" swatch row
// sat between two groups of controls, the fifteen repaint targets were one undifferentiated
// Flow mixing terminals with editors with chat clients, the Regenerate button was at the
// far bottom away from everything that needs it, and light/dark -- the single largest
// colour decision on the machine -- was not on the colour page at all.
//
// Now: every section has a header, results sit directly under the controls that produce
// them, and the targets are grouped by what kind of application they are.
//
// A Flickable for the same reason BarPage and KeybindsPage are: the settings loader is
// bottom-unbounded (see CLAUDE.md), so a page that outgrows the window overflows it
// rather than scrolling.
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

    WheelBoost {
        flick: root
    }

    readonly property bool fromWallpaper: Settings.themeSource === "wallpaper"

    // Both of the wallpaper-derived answers are computed by the theme helper rather than
    // guessed at here, and asked for only while this page exists -- Theming holds each
    // for the life of the image, so reopening the page is instant.
    readonly property string previewKey: Theming.wantedPreviewKey
    readonly property string candidateKey: Theming.wantedCandidateKey

    function refresh() {
        if (!root.fromWallpaper)
            return;
        Theming.requestPreview();
        Theming.requestCandidates();
    }

    onPreviewKeyChanged: root.refresh()
    onCandidateKeyChanged: root.refresh()
    Component.onCompleted: root.refresh()

    // Which application each repaint target is, so fifteen chips read as four short
    // lists instead of one wall. Ids the helper knows about but this does not fall into
    // "Other" rather than disappearing -- the helper owns the list, and a target added
    // there must not need a change here to be reachable.
    readonly property var targetGroups: [
        {
            label: "Desktop",
            ids: ["gtk", "qt", "kcolorscheme", "niri", "hyprland"]
        },
        {
            label: "Terminals",
            ids: ["kitty", "kitty_tabs", "foot", "alacritty", "ghostty", "wezterm"]
        },
        {
            label: "Editors",
            ids: ["nvim", "nvim_lualine", "vscode", "zed", "emacs"]
        },
        {
            label: "Applications",
            ids: ["firefox", "discord", "pywalfox"]
        }
    ]

    readonly property var groupedTargets: {
        const known = ({});
        const out = [];
        for (const group of root.targetGroups) {
            const present = group.ids.filter(id => Theming.availableTargets.indexOf(id) >= 0);
            for (const id of present)
                known[id] = true;
            if (present.length)
                out.push({
                    label: group.label,
                    ids: present
                });
        }
        const rest = Theming.availableTargets.filter(id => !known[id]);
        if (rest.length)
            out.push({
                label: "Other",
                ids: rest
            });
        return out;
    }

    ColumnLayout {
        id: layout

        width: root.width
        spacing: Theme.spaceCard

        // ---- 1. the image ------------------------------------------------
        // No header here: the picker carries its own, like every other section's.
        WallpaperPicker {}

        // ---- 2. the colour -----------------------------------------------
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

        // ---- 2a. wallpaper source: which reading of the image ------------
        ColumnLayout {
            Layout.fillWidth: true
            Layout.topMargin: Theme.gapGroup
            visible: root.fromWallpaper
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

        // ---- 2b. wallpaper source: which of its colours is the accent ----
        // NEEDS_CHANGING item 27. An algorithm picks the one seed it scores highest,
        // and a wallpaper with two or three strong colours in it has more than one
        // right answer -- so the runners-up are offered rather than discarded.
        //
        // The first swatch is the algorithm's own pick and stays the default: nothing
        // has to be chosen for the page to behave as it did.
        ColumnLayout {
            Layout.fillWidth: true
            Layout.topMargin: Theme.gapGroup
            visible: root.fromWallpaper
            spacing: Theme.gapTight

            GroupLabel {
                text: "Accent"
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.gapTight

                Repeater {
                    model: Theming.candidates

                    delegate: Swatch {
                        required property var modelData

                        size: 26
                        // The rendered primary, not the raw pixel colour it came from:
                        // this is the colour the shell will actually be, which is the
                        // thing being chosen between.
                        swatch: modelData.primary
                        selected: Math.abs(Theming.activeHue - modelData.hue) < 0.5
                        onClicked: Theming.setPrimaryHue(modelData.default ? -1 : modelData.hue)

                        Behavior on swatch {
                            ColorAnimation {
                                duration: Theme.animState
                            }
                        }
                    }
                }

                Item {
                    Layout.fillWidth: true
                }

                Chip {
                    visible: Settings.themePrimaryHue >= 0
                    icon: "restart_alt"
                    label: "Auto"
                    onClicked: Theming.setPrimaryHue(-1)
                }
            }

            Note {
                text: {
                    if (Settings.wallpaper === "")
                        return "Set a wallpaper above to choose which of its colours leads.";
                    if (Theming.candidateKey !== Theming.wantedCandidateKey)
                        return "Reading the wallpaper's colours…";
                    if (Theming.candidates.length <= 1)
                        return "This wallpaper only has one colour worth leading with.";
                    return "The first is the algorithm's own pick. Choosing another is remembered for this wallpaper and comes back with it.";
                }
            }
        }

        // ---- 2c. manual source: one hand-picked accent -------------------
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

        // ---- 2d. pinned source -------------------------------------------
        Note {
            Layout.topMargin: Theme.gapGroup
            visible: Settings.themeSource === "pinned"
            text: "Frozen at the palette below. Changing the wallpaper will not recolour anything until the source is changed back."
        }

        // ---- 2e. what came out of it -------------------------------------
        // Directly under the controls that produce it. It used to sit between two
        // groups of controls, where it read as another thing to set.
        GroupLabel {
            Layout.topMargin: Theme.gapGroup
            micro: true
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

        // ---- 3. light or dark ---------------------------------------------
        // On the colour page because it is a colour decision, and the biggest one:
        // every role in the palette has a light and a dark value and this picks which
        // half is live. It is also reachable from the Hub's Screen card, which is where
        // you want it at the end of the day rather than in Settings -- the same control,
        // not a second copy of the state (both write the one gsettings key).
        GroupLabel {
            Layout.topMargin: Theme.gapGroup
            text: "Appearance"
        }

        Segmented {
            options: [
                {
                    label: "Dark",
                    value: true,
                    icon: "dark_mode"
                },
                {
                    label: "Light",
                    value: false,
                    icon: "light_mode"
                }
            ]
            current: Appearance.dark
            onSelected: value => Appearance.setDark(value)
        }

        Note {
            text: "Switching re-renders from the palette already generated — both halves are in it, so this does not re-read the wallpaper."
        }

        // ---- 4. and who else gets it ---------------------------------------
        GroupLabel {
            Layout.topMargin: Theme.gapGroup
            text: "Beyond the shell"
        }

        Repeater {
            model: root.groupedTargets

            delegate: ColumnLayout {
                required property var modelData

                Layout.fillWidth: true
                spacing: Theme.gapTight

                GroupLabel {
                    micro: true
                    text: modelData.label
                }

                Flow {
                    Layout.fillWidth: true
                    Layout.bottomMargin: Theme.gapTight
                    spacing: Theme.gapTight

                    Repeater {
                        model: modelData.ids

                        delegate: Chip {
                            required property string modelData

                            label: modelData.replace("_", " ")
                            primary: Settings.themeTargets[modelData] === true
                            onClicked: Theming.setTarget(modelData, Settings.themeTargets[modelData] !== true)
                        }
                    }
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
