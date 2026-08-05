import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Services
import qs.Widgets

// The session actions as a grid, for the Hub's header to unfold. The same list the
// standalone power menu uses -- Services/Session.qml owns it, so there is one place that
// knows how to log out and one place that knows it needs confirming.
Item {
    id: root

    signal actionTaken

    Layout.fillWidth: true
    implicitHeight: grid.implicitHeight

    GridLayout {
        id: grid

        width: parent.width
        columns: 4
        columnSpacing: Theme.gapGroup
        rowSpacing: Theme.gapGroup

        Repeater {
            model: Session.actions

            delegate: PushButton {
                id: btn
                required property var modelData

                Layout.preferredWidth: 1

                icon: btn.modelData.icon
                label: btn.armed ? "Confirm?" : btn.modelData.label
                danger: btn.modelData.danger === true

                // Confirm-required actions arm on the first tap and disarm on their own
                // after a few seconds. A dialog would be a second surface to design and
                // dismiss; a button that says "Confirm?" and then goes back to itself
                // cannot trap you and costs nothing.
                Timer {
                    id: armTimer
                    interval: 3000
                    onTriggered: btn.armed = false
                }

                onClicked: {
                    if (btn.modelData.confirm !== true) {
                        Session.run(btn.modelData);
                        root.actionTaken();
                        return;
                    }
                    if (btn.armed) {
                        armTimer.stop();
                        btn.armed = false;
                        Session.run(btn.modelData);
                        root.actionTaken();
                    } else {
                        btn.armed = true;
                        armTimer.restart();
                    }
                }
            }
        }
    }
}
