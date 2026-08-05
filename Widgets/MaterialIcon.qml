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

    Text {
        id: label

        anchors.fill: parent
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

        verticalAlignment: Text.AlignVCenter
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
