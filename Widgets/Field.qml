import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Services

// A text input: a recessed pill with a leading glyph.
//
// A Well, for the same reason a Stat is one -- you put something *into* it, it does
// not press back. Both of the earlier build's fields were filled with the card colour
// instead, which made a field read as a tile you could click.
//
// Focus is where a Well is allowed to take an accent treatment, because it has to win
// against the well it usually sits inside. Surface resolves what "focused" looks like
// per style: a rim in Vitreous and Architectural, a glow in Atmospheric, which has no
// borders to light up.
Item {
    id: root

    property string icon: ""
    property string placeholder: ""
    property bool password: false
    property bool available: true

    // The inner TextInput, exposed so callers can hand it to Panels.wantKeyboard --
    // the fields in this shell claim keyboard focus on different terms (one by
    // lifetime, one by visibility), so the claim stays at the call site rather than
    // being guessed at here.
    readonly property alias input: field
    property alias text: field.text
    property alias inputFocus: field.focus

    signal accepted
    signal cancelled
    signal edited(string text)

    Layout.fillWidth: true
    implicitHeight: 28

    Surface {
        anchors.fill: parent
        role: Surface.Role.Well
        pill: true
        available: root.available
        focused: field.activeFocus
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Theme.padControl
        anchors.rightMargin: Theme.padControl
        spacing: Theme.gapTight

        MaterialIcon {
            Layout.alignment: Qt.AlignVCenter
            visible: root.icon !== ""
            name: root.icon
            size: 13
            color: field.activeFocus ? Theme.accent : Theme.fgDim
        }

        TextInput {
            id: field

            Layout.fillWidth: true
            Layout.fillHeight: true
            verticalAlignment: TextInput.AlignVCenter

            enabled: root.available
            echoMode: root.password ? TextInput.Password : TextInput.Normal

            color: Theme.fg
            selectionColor: Theme.alpha(Theme.accent, 0.4)
            selectedTextColor: Theme.fg
            font.family: Theme.fontFamily
            font.pixelSize: Theme.textLabel

            // Qt draws the echo character straight out of the font with no tracking of
            // its own, and JetBrains Mono's bullet fills nearly its whole advance -- so a
            // typed password came out as one solid bar rather than as a countable row of
            // dots. Only in password mode: ordinary text is spaced the way the font
            // intends, and a field that tracked out its own contents would not look like
            // the labels beside it.
            font.letterSpacing: root.password ? 3 : 0

            selectByMouse: true
            clip: true

            Keys.onReturnPressed: root.accepted()
            Keys.onEnterPressed: root.accepted()
            Keys.onEscapePressed: root.cancelled()
            onTextEdited: root.edited(field.text)

            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: field.text.length === 0
                text: root.placeholder
                color: Theme.fgDim
                font.family: Theme.fontFamily
                font.pixelSize: Theme.textLabel
            }
        }
    }
}
