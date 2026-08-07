import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Services
import qs.Widgets

// The visual style picker, and the tweaks for whichever one is picked. DESIGN.md §3.3: it has to
// apply instantly, without a shell restart, because the only way to choose between these is to look
// at them. That goes double for the tweaks -- a blur radius you cannot see move is a number, not a
// control.
//
// Which also makes this page the test for the whole architecture. Switching style must never move
// anything -- if a control shifts position when you switch, a geometry value leaked into a style
// token.
//
// ---- what belongs on this page ----
//
// Only multipliers over a style's own token set, never per-role absolutes. The styles are built out
// of *relationships* -- a card is lighter than its panel, a well is denser than the control beside
// it (DESIGN.md §6) -- and a slider per role would let one drag invert them and leave the shell
// looking broken with no way back but Reset. So: one density, one motion scale, one glow scale.
// Config/Style.qml holds every default; nothing here keeps a second copy, because the slider
// positions are read back out of the tokens themselves.
ColumnLayout {
    id: root

    Layout.fillWidth: true
    Layout.fillHeight: true
    spacing: Theme.spaceCard

    // The *selected* variant, not the effective one. Laptop Mode's degrade can be
    // stepping the shell down to Vitreous while you are here, and having the sliders
    // jump to another style's values when the charger comes out would be nonsense.
    readonly property int variant: Settings.styleVariant
    readonly property string styleKey: Style.variantKeys[root.variant]
    readonly property string styleName: Style.variantNames[root.variant]

    // One labelled row: [name] [groove] [readout]. Inline rather than a file in
    // Widgets/, because a label-plus-groove is this page's layout and not a shell
    // primitive -- Widgets holds things more than one module uses.
    component Tweak: RowLayout {
        id: tw

        property string label: ""
        property string icon: ""
        property real from: 0
        property real to: 100
        property real step: 1
        property real value: 0

        // Overridable, because these are not all percentages: a blur is px and a
        // duration scale is a multiplier, and "1.25x" shown as "125%" of nothing in
        // particular is a readout that has to be decoded.
        property string readout: Math.round(tw.value) + "%"

        signal userChanged(real v)

        Layout.fillWidth: true
        spacing: Theme.gapTight

        GroupLabel {
            Layout.fillWidth: false
            Layout.preferredWidth: 76
            Layout.alignment: Qt.AlignVCenter
            micro: true
            text: tw.label
        }

        Groove {
            id: groove

            icon: tw.icon
            from: tw.from
            to: tw.to
            step: tw.step
            value: tw.value
            readout: tw.readout
            onUserChanged: v => tw.userChanged(v)
        }

        // A Groove writes its own `value` while you drag it (Widgets/Groove.qml), which
        // kills the binding above the first time it is touched. Re-asserting it from out
        // here is what makes Reset -- or the same token being moved from anywhere else --
        // still move the knob. During a drag this writes back the value the user just
        // set, so it costs nothing and cannot fight the cursor.
        onValueChanged: groove.value = tw.value
    }

    // One toggle row, for the tokens that are a yes/no rather than an amount.
    //
    // Resolves the style key itself rather than reading root.styleKey: an inline
    // component cannot see the ids of the file it is declared in, so a reference to
    // the outer `root` here would not resolve.
    component TweakSwitch: ListRow {
        id: sw

        property string tweakKey: ""
        property bool fallback: true

        readonly property string styleKey: Style.variantKeys[Settings.styleVariant]

        filled: false
        on: Settings.tweak(sw.styleKey, sw.tweakKey, sw.fallback)
        onClicked: Settings.setTweak(sw.styleKey, sw.tweakKey, !sw.on)

        trailing: [
            Toggle {
                checked: sw.on
                onToggled: Settings.setTweak(sw.styleKey, sw.tweakKey, !sw.on)
            }
        ]
    }

    GroupLabel {
        text: "Visual style"
    }

    Repeater {
        model: [
            {
                variant: Style.atmosphericVariant,
                name: "Atmospheric",
                blurb: "Diffused light, no edges, glow carries state.",
                icon: "blur_on"
            },
            {
                variant: Style.vitreousVariant,
                name: "Vitreous",
                blurb: "Frosted glass, soft rim, filled accents.",
                icon: "deblur"
            },
            {
                variant: Style.architecturalVariant,
                name: "Architectural",
                blurb: "Flat structure, hairlines, bordered accents.",
                icon: "grid_4x4"
            }
        ]

        delegate: ListRow {
            required property var modelData
            required property int index

            icon: modelData.icon
            label: modelData.name
            sub: modelData.blurb
            on: Settings.styleVariant === modelData.variant
            last: index === 2
            onClicked: Settings.set("styleVariant", modelData.variant)

            trailing: [
                MaterialIcon {
                    visible: Style.effective === modelData.variant && Settings.styleVariant !== modelData.variant
                    name: "arrow_downward"
                    size: 13
                    color: Theme.warn
                },
                MaterialIcon {
                    visible: Settings.styleVariant === modelData.variant
                    name: "check_circle"
                    size: 14
                    filled: true
                    color: Theme.accent
                }
            ]
        }
    }

    // ---- tweaks ----
    // Two columns rather than one, and that is a layout decision with a reason: this
    // page is not scrollable (no page in Settings is yet), so a single column of ten
    // grooves would run off the bottom of the window in Atmospheric and there would be
    // no way to reach the last of them.
    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: Theme.gapGroup
        spacing: Theme.spaceCard

        // What every style has. Same four tokens, same order, whichever one is
        // selected -- so muscle memory survives switching.
        Card {
            Layout.fillWidth: true
            Layout.fillHeight: true
            icon: "tune"
            title: "Form & motion"
            spacing: Theme.gapTight

            Tweak {
                label: "Radius"
                icon: "rounded_corner"
                from: 0
                to: 200
                step: 5
                value: Style.selected.radiusScale * 100
                onUserChanged: v => Settings.setTweak(root.styleKey, "radius", Math.round(v) / 100)
            }

            // Density, not "transparency": the number going up makes the surfaces more
            // present, which is the direction the label has to agree with. Floored well
            // above zero -- DESIGN.md §2.1 forbids solving legibility with a scrim, so a
            // panel that has faded to nothing has nothing underneath to save the text.
            Tweak {
                label: "Opacity"
                icon: "opacity"
                from: 40
                to: 130
                step: 2
                value: Style.selected.dens * 100
                onUserChanged: v => Settings.setTweak(root.styleKey, "opacity", Math.round(v) / 100)
            }

            // This darkens the palette-tinted *ground*, not the alpha. It is dark-mode
            // only because light mode intentionally uses the palette as-is; a control
            // that does nothing in that mode should not remain on the page.
            Tweak {
                visible: Colors.dark
                label: "Dark tint"
                icon: "dark_mode"
                from: 0
                to: 100
                step: 2
                value: Style.selected.darkK * 100
                onUserChanged: v => Settings.setTweak(root.styleKey, "darkTint", Math.round(v) / 100)
            }

            Tweak {
                label: "Motion"
                icon: "speed"
                from: 25
                to: 250
                step: 5
                value: Style.selected.motionK * 100
                readout: (value / 100).toFixed(2) + "x"
                onUserChanged: v => Settings.setTweak(root.styleKey, "motion", Math.round(v) / 100)
            }

            Tweak {
                label: "Hover"
                icon: "mouse"
                from: 0
                to: 200
                step: 10
                value: Style.selected.hoverK * 100
                onUserChanged: v => Settings.setTweak(root.styleKey, "hover", Math.round(v) / 100)
            }
        }

        // What only this style has. Each block reads its own token set by name rather
        // than through Style.selected: the two it isn't are invisible, but their
        // bindings still evaluate, and a hidden slider quietly reading the wrong
        // style's numbers is the kind of thing that surfaces as a bug months later.
        Card {
            Layout.fillWidth: true
            Layout.fillHeight: true
            icon: "auto_awesome"
            title: root.styleName
            spacing: Theme.gapTight

            // ---- Architectural: the edges are the design ----
            ColumnLayout {
                Layout.fillWidth: true
                visible: root.variant === Style.architecturalVariant
                spacing: Theme.gapTight

                // Cannot reach zero, on purpose. In this style a control has no fill and
                // the border *is* the control (Config/Style.qml), so a hairline faded out
                // is a panel of invisible buttons.
                Tweak {
                    label: "Hairlines"
                    icon: "line_weight"
                    from: 20
                    to: 160
                    step: 5
                    value: Style.architectural.hairK * 100
                    onUserChanged: v => Settings.setTweak("architectural", "rim", Math.round(v) / 100)
                }

                Tweak {
                    label: "Focus ring"
                    icon: "center_focus_strong"
                    from: 1
                    to: 4
                    step: 1
                    value: Style.architectural.focusRim
                    readout: Math.round(value) + "px"
                    onUserChanged: v => Settings.setTweak("architectural", "focus", Math.round(v))
                }

                TweakSwitch {
                    icon: "border_left"
                    label: "Accent spine"
                    tweakKey: "spine"
                    fallback: true
                }

                TweakSwitch {
                    icon: "horizontal_rule"
                    label: "Row hairlines"
                    tweakKey: "rowHairline"
                    fallback: true
                    last: true
                }
            }

            // ---- Vitreous: the rim and the glass behind it ----
            ColumnLayout {
                Layout.fillWidth: true
                visible: root.variant === Style.vitreousVariant
                spacing: Theme.gapTight

                // The one tweak that predates this page: blurBorderOpacity is a top-level
                // Settings key, read straight into rimPanel, so it is set with `set` and
                // not with `setTweak`.
                Tweak {
                    label: "Rim"
                    icon: "line_weight"
                    from: 0
                    to: 100
                    step: 5
                    value: Settings.blurBorderOpacity * 100
                    onUserChanged: v => Settings.set("blurBorderOpacity", Math.round(v) / 100)
                }

                Tweak {
                    label: "Frost blur"
                    icon: "blur_on"
                    from: 4
                    to: 64
                    step: 2
                    value: Style.vitreous.frostBlur
                    readout: Math.round(value) + "px"
                    onUserChanged: v => Settings.setTweak("vitreous", "frostBlur", Math.round(v))
                }

                Tweak {
                    label: "Frost dim"
                    icon: "brightness_medium"
                    from: 0
                    to: 40
                    step: 2
                    value: Style.vitreous.frostDim * 100
                    onUserChanged: v => Settings.setTweak("vitreous", "frostDim", Math.round(v) / 100)
                }

                Tweak {
                    label: "Focus ring"
                    icon: "center_focus_strong"
                    from: 1
                    to: 4
                    step: 0.5
                    value: Style.vitreous.focusRim
                    readout: value.toFixed(1) + "px"
                    onUserChanged: v => Settings.setTweak("vitreous", "focus", v)
                }
            }

            // ---- Atmospheric: light does the work ----
            ColumnLayout {
                Layout.fillWidth: true
                visible: root.variant === Style.atmosphericVariant
                spacing: Theme.gapTight

                // How far apart the surface roles sit. First slider in the block on
                // purpose: with no borders anywhere, this is the only thing telling a
                // card from its panel or a groove from the card around it, and it is
                // the first thing to reach for if the style reads as one flat sheet.
                Tweak {
                    label: "Separation"
                    icon: "layers"
                    from: 0
                    to: 200
                    step: 5
                    value: Style.atmospheric.sepK * 100
                    onUserChanged: v => Settings.setTweak("atmospheric", "separation", Math.round(v) / 100)
                }

                // Scales hover, on and focus together. Their ordering is what the style
                // reads by, so it is not up for editing -- only how loud the whole
                // channel is.
                Tweak {
                    label: "Glow"
                    icon: "flare"
                    from: 0
                    to: 200
                    step: 5
                    value: Style.atmospheric.glowK * 100
                    onUserChanged: v => Settings.setTweak("atmospheric", "glow", Math.round(v) / 100)
                }

                // How far the halo travels. Turn this up far enough and three lit
                // controls in a row stop reading as three states (Widgets/Glow.qml),
                // which is the thing to watch for while dragging it.
                Tweak {
                    label: "Reach"
                    icon: "open_in_full"
                    from: 6
                    to: 48
                    step: 2
                    value: Style.atmospheric.glowSpread
                    readout: Math.round(value) + "px"
                    onUserChanged: v => Settings.setTweak("atmospheric", "glowReach", Math.round(v))
                }

                // The gradient falloff that stands in for a border here. At 0 every
                // surface flattens to its top stop and the style loses its edges
                // altogether -- worth seeing once, to understand what the grade is doing.
                Tweak {
                    label: "Depth"
                    icon: "gradient"
                    from: 0
                    to: 150
                    step: 5
                    value: Style.atmospheric.gradeK * 100
                    onUserChanged: v => Settings.setTweak("atmospheric", "grade", Math.round(v) / 100)
                }

                Tweak {
                    label: "Frost blur"
                    icon: "blur_on"
                    from: 4
                    to: 64
                    step: 2
                    value: Style.atmospheric.frostBlur
                    readout: Math.round(value) + "px"
                    onUserChanged: v => Settings.setTweak("atmospheric", "frostBlur", Math.round(v))
                }

                Tweak {
                    label: "Frost dim"
                    icon: "brightness_medium"
                    from: 0
                    to: 40
                    step: 2
                    value: Style.atmospheric.frostDim * 100
                    onUserChanged: v => Settings.setTweak("atmospheric", "frostDim", Math.round(v) / 100)
                }
            }
        }
    }

    Note {
        text: "Tweaks are saved per style — each one keeps its own set, and Reset only clears this one."
    }

    // Lives here rather than with the three style rows because it is not a style: it
    // is what happens to the one you chose when the charger comes out.
    ListRow {
        icon: "battery_saver"
        label: "Step down on battery"
        sub: "Laptop Mode falls back from Atmospheric to Vitreous"
        on: Settings.degradeOnBattery
        filled: false
        onClicked: Settings.set("degradeOnBattery", !Settings.degradeOnBattery)

        trailing: [
            Toggle {
                checked: Settings.degradeOnBattery
                onToggled: Settings.set("degradeOnBattery", !Settings.degradeOnBattery)
            }
        ]
    }

    ListRow {
        icon: "restart_alt"
        label: "Reset " + root.styleName + " tweaks"
        filled: false
        last: true
        onClicked: Settings.resetTweaks(root.styleKey)
    }

    Item {
        Layout.fillHeight: true
    }
}
