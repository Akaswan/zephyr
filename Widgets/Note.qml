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

    // An empty note is not a blank line. Notes are conditional often enough -- a note
    // that only appears when something is misconfigured -- that a note with nothing to
    // say has to cost no height, or culling one leaves a gap where it used to be.
    // A call site that sets `visible` itself replaces this, so those must not go empty.
    visible: root.text !== ""

    Layout.fillWidth: true

    color: Theme.fgDim
    font.family: Theme.fontFamily
    font.pixelSize: Theme.textMeta

    horizontalAlignment: root.centered ? Text.AlignHCenter : Text.AlignLeft
    wrapMode: Text.WordWrap
}
