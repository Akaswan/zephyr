import QtQuick
import QtQuick.Layouts
import qs.Config

// An uppercase group header: a card title, or a section label inside a well.
//
// One device at two sizes rather than two devices, which is why `micro` is a flag
// and not a second file. `capsTracking` is a style token (Architectural runs wider),
// so the tracking follows the style while the size stays put -- see DESIGN.md §2.4.
//
// Named GroupLabel rather than Label on purpose: `Label` is a QtQuick.Controls type,
// and a widget whose name collides with a built-in gets silently shadowed the first
// time someone adds that import to a file downstream.
Text {
    id: root

    property bool micro: false

    Layout.fillWidth: true

    color: Theme.fgDim
    font.family: Theme.fontFamily
    font.pixelSize: root.micro ? Theme.textMicro : Theme.textLabel
    font.weight: Font.DemiBold
    font.capitalization: Font.AllUppercase

    // Pixels, not em -- font.letterSpacing is a pixel value in Qt, which is the
    // detail that makes a tracking token copied from CSS come out wrong by an order
    // of magnitude.
    font.letterSpacing: Theme.capsTracking

    elide: Text.ElideRight
}
