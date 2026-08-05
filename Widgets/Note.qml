import QtQuick
import QtQuick.Layouts
import qs.Config

// A footnote: the sentence under a control that says what it will do, why a gauge
// has the ceiling it has, or what to install to make a dead tile work.
//
// Its own widget because these are the lines most likely to be written inline with
// a hand-picked size, and three different sizes for "a note" is how a panel stops
// looking designed.
Text {
    id: root

    property bool centered: false

    Layout.fillWidth: true

    color: Theme.fgDim
    font.family: Theme.fontFamily
    font.pixelSize: Theme.textMeta

    horizontalAlignment: root.centered ? Text.AlignHCenter : Text.AlignLeft
    wrapMode: Text.WordWrap
}
