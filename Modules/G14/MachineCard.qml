import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Services
import qs.Widgets

// Which machine this is, what it is doing right now, and the one control you come to this
// panel for: the platform profile.
//
// The profile row carries a "remembered for this power source" note, which is SPEC §2's
// third category made visible. Automatic-per-source is fine for a power profile because it
// is cheap to reverse -- but automation you cannot see is automation you cannot trust, so
// the panel says which state it just learned the value for rather than silently applying it.
//
// The axis is the power source (barrel / USB-C / battery), not Laptop/Desktop: what a
// profile can sustain is a question about the charger, and the barrel and a 100W USB-C
// brick are the same thing to Mode. See Services/PowerSource.qml.
Card {
    id: root

    property bool tuningExpanded: false

    readonly property var bat: G14.battery
    readonly property var gpu: G14.dgpu

    // sysfs spells the model with the board code appended to itself --
    // "ROG Zephyrus G14 GA403UV_GA403UV". The marketing name is the part in front of it; the
    // code earns its own place on the glance line.
    readonly property var modelParts: {
        const raw = String(G14.sensors.model ?? "").trim();
        const m = raw.match(/^(.*?)\s+([A-Za-z0-9]+)_\2$/);
        if (m)
            return {
                name: m[1],
                board: m[2]
            };
        return {
            name: raw || "Zephyrus G14",
            board: ""
        };
    }

    readonly property bool hasTuning: Object.values(G14.armoury).some(n => n && n.min < n.max)

    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.padControl

        Badge {
            Layout.alignment: Qt.AlignVCenter
            size: 40
            icon: Mode.isDesktop ? "desktop_windows" : "laptop_chromebook"
            identity: true
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 2

            Text {
                Layout.fillWidth: true
                text: root.modelParts.name
                color: Theme.fg
                font.family: Theme.fontFamily
                font.pixelSize: Theme.textLarge
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            // The glance line: which mode, why, and what the dGPU is doing -- the three
            // things that decide whether the profile below is the right one, none of which
            // is worth a stat of its own.
            RowLayout {
                Layout.fillWidth: true
                spacing: 5

                MaterialIcon {
                    Layout.alignment: Qt.AlignVCenter
                    visible: root.modelParts.board !== ""
                    name: "memory"
                    size: 11
                    color: Theme.fgDim
                }

                Text {
                    Layout.alignment: Qt.AlignVCenter
                    visible: root.modelParts.board !== ""
                    text: root.modelParts.board
                    color: Theme.fgDim
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.textMeta
                }

                Rectangle {
                    Layout.alignment: Qt.AlignVCenter
                    visible: root.modelParts.board !== ""
                    Layout.preferredWidth: 3
                    Layout.preferredHeight: 3
                    radius: 1.5
                    color: Theme.fgDim
                }

                // The power source rather than Mode.reason's "on AC" half, which said less:
                // this is the thing the profile below is chosen against, and it is the only
                // place in the shell that distinguishes the two ways of being on AC.
                MaterialIcon {
                    Layout.alignment: Qt.AlignVCenter
                    name: PowerSource.icon
                    size: 11
                    filled: !PowerSource.onBattery
                    color: Theme.fgDim
                }

                Text {
                    Layout.alignment: Qt.AlignVCenter
                    text: PowerSource.label
                    color: Theme.fgDim
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.textMeta
                }

                Rectangle {
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: 3
                    Layout.preferredHeight: 3
                    radius: 1.5
                    color: Theme.fgDim
                }

                Text {
                    Layout.alignment: Qt.AlignVCenter
                    text: Mode.displayReason
                    color: Theme.fgDim
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.textMeta
                }

                Rectangle {
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: 3
                    Layout.preferredHeight: 3
                    radius: 1.5
                    color: Theme.fgDim
                }

                MaterialIcon {
                    Layout.alignment: Qt.AlignVCenter
                    name: "developer_board"
                    size: 11
                    filled: Mode.dgpuWasting
                    color: Mode.dgpuWasting ? Theme.bad : Theme.fgDim
                }

                Text {
                    Layout.alignment: Qt.AlignVCenter
                    text: GpuToggle.status
                    color: Mode.dgpuWasting ? Theme.bad : Theme.fgDim
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.textMeta
                }

                Item {
                    Layout.fillWidth: true
                }
            }
        }

        // The dGPU control. A chip rather than a switch, because it is not a toggle you flip
        // casually -- it restarts the session -- and the prompt behind it is the same one
        // GpuToggle offers on its own (SPEC §2: prompt, never silent).
        //
        // Unavailable while a display is attached to the card, because freeing it then would take
        // the monitor with it. The automatic path already knows this -- it only ever *offers* to
        // free when nothing needs the card -- and the manual control has to know it too, or the
        // panel hands you a button that breaks your session.
        Chip {
            Layout.alignment: Qt.AlignVCenter
            visible: root.gpu.present === true
            available: GpuToggle.wired && (GpuToggle.ignoring || root.gpu.driving_display !== true)
            icon: GpuToggle.ignoring ? "developer_board" : "developer_board_off"
            label: GpuToggle.ignoring ? "Restore dGPU" : "Free dGPU"
            onClicked: GpuToggle.toggle()
        }

        IconButton {
            Layout.alignment: Qt.AlignVCenter
            visible: root.hasTuning
            size: 36
            icon: "tune"
            on: root.tuningExpanded
            onClicked: root.tuningExpanded = !root.tuningExpanded
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: Theme.gapTight

        Segmented {
            // Straight off the firmware rather than hardcoded: profile_choices is what this
            // machine actually accepts, and asusctl wants the capitalised spelling of the
            // lowercase name sysfs reports back.
            options: (G14.platform.profile_choices ?? ["quiet", "balanced", "performance"]).map(p => ({
                        label: p.charAt(0).toUpperCase() + p.slice(1),
                        value: p
                    }))
            current: G14.platform.profile ?? "balanced"
            available: G14.asusdAvailable
            onSelected: value => {
                const name = value.charAt(0).toUpperCase() + value.slice(1);
                G14.setProfile(name);
                // Setting it by hand is the moment it becomes this power source's
                // remembered value. PowerSource would capture it from the poll anyway --
                // this is what makes it stick when the change lands inside the settling
                // window just after plugging in, which is exactly when it is most likely.
                PowerSource.remember("powerProfile", name);
            }
        }
    }

    Expander {
        expanded: root.tuningExpanded
        sourceComponent: PowerLimits {}
    }
}
