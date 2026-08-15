import QtQuick
import Quickshell
import qs.Config

// Material Symbols Rounded, vendored into Assets/fonts rather than loaded out of
// the DMS package. Zephyr replaces DMS entirely (SPEC §1), which includes not
// depending on its files being installed -- and a shell whose every icon vanishes
// when an unrelated package is removed is not standalone.
//
// One FontLoader for the whole shell: it is a 14MB variable font, and a loader per
// icon instance would ask Qt to resolve it hundreds of times.
Item {
    id: root

    property string name: ""
    property alias size: label.font.pixelSize
    property alias color: label.color

    // The FILL axis, not a different glyph. Material's filled and outlined icons
    // are the same codepoint at two axis positions, which is why this is a bool
    // rather than a name suffix.
    property bool filled: false

    property int weight: 400

    implicitWidth: Math.round(root.size)
    implicitHeight: Math.round(root.size)

    FontLoader {
        id: symbols
        source: Qt.resolvedUrl("../Assets/fonts/MaterialSymbolsRounded.ttf")
    }

    FontMetrics {
        id: fm
        font: label.font
    }

    Text {
        id: label

        // Centred on the icon's own box, not on the line box.
        //
        // Every Material Symbol is drawn in a square centred 0.5em above the baseline
        // (measured off the font: the 24-grid box is y 80..880 of a 960 upem, centre
        // 480). `verticalAlignment: AlignVCenter` centres the *line* box instead --
        // ascent 1.10em over descent 0.10em, which is not symmetric about that square
        // -- and lands every icon in the shell about a pixel high. In a row of icons
        // that is invisible; inside a 22px disc it is the first thing you see, which
        // is where it was finally noticed.
        //
        // So place the baseline by hand: put it `size / 2` below the item's centre and
        // the icon box lands on the centre. Deriving it from `FontMetrics` rather than
        // from the numbers above is deliberate -- these are the metrics Qt actually
        // laid the text out with, so whatever it thinks the ascent is cancels out.
        x: 0
        width: parent.width
        y: parent.height / 2 + root.size / 2 - fm.ascent
        height: fm.height
        verticalAlignment: Text.AlignTop

        text: root.name
        color: Theme.fg

        font.family: symbols.name
        font.pixelSize: Theme.iconSize
        font.hintingPreference: Font.PreferNoHinting
        font.variableAxes: ({
                "FILL": root.filled ? 1.0 : 0.0,
                "GRAD": 0,
                "opsz": 24,
                "wght": root.weight
            })

        horizontalAlignment: Text.AlignHCenter

        // NativeRendering keeps the glyph crisp at 11-13px on a 1.75-scaled panel,
        // where distance-field rendering visibly softens the thin strokes.
        renderType: Text.NativeRendering

        Behavior on color {
            ColorAnimation {
                duration: Theme.animState
            }
        }
    }
}
