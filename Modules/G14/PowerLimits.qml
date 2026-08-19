import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Services
import qs.Widgets

// The firmware power limits behind the platform profile, straight off the asus-armoury
// attributes.
//
// Two columns, because six grooves in one stack is a scrolling page and the panel is 680
// wide. A row only appears if that attribute reports an adjustable range on *this* machine --
// several of them are read-only constants on any given board, and a dead slider is worse
// than no slider.
ColumnLayout {
    id: root

    Layout.fillWidth: true
    spacing: Theme.gapGroup

    readonly property var limits: [
        {
            id: "ppt_pl1_spl",
            label: "Sustained",
            icon: "bolt",
            unit: "W"
        },
        {
            id: "ppt_pl2_sppt",
            label: "Boost",
            icon: "flash_on",
            unit: "W"
        },
        {
            id: "ppt_pl3_fppt",
            label: "Peak",
            icon: "electric_bolt",
            unit: "W"
        },
        {
            id: "nv_tgp",
            label: "dGPU TGP",
            icon: "developer_board",
            unit: "W"
        },
        {
            id: "nv_dynamic_boost",
            label: "Dynamic boost",
            icon: "speed",
            unit: "W"
        },
        {
            id: "nv_temp_target",
            label: "dGPU temp limit",
            icon: "device_thermostat",
            unit: "°"
        }
    ]

    readonly property bool anyAdjustable: root.limits.some(l => {
        const n = G14.armoury[l.id];
        return !!(n && n.min < n.max);
    })

    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.gapGroup

        GroupLabel {
            Layout.fillWidth: false
            text: "Firmware power limits"
        }

        Item {
            Layout.fillWidth: true
        }

        Text {
            visible: G14.socWatts > 0
            text: G14.socWatts.toFixed(1) + " W now"
            color: Theme.fgDim
            font.family: Theme.monoFamily
            font.pixelSize: Theme.textMeta
        }
    }

    GridLayout {
        Layout.fillWidth: true
        visible: root.anyAdjustable
        columns: 2
        columnSpacing: Theme.spaceCard
        rowSpacing: Theme.gapGroup

        Repeater {
            model: root.limits

            delegate: ColumnLayout {
                id: limit
                required property var modelData

                readonly property var node: G14.armoury[limit.modelData.id]

                visible: !!(limit.node && limit.node.min < limit.node.max)
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                spacing: Theme.gapTight

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.gapTight

                    GroupLabel {
                        micro: true
                        text: limit.modelData.label
                    }

                    // The groove's own readout is off: this caption row already has the
                    // width to say what the number means, and a value printed at both ends
                    // of one control just asks the reader to check that the two agree.
                    Text {
                        text: (groove.pressed ? Math.round(groove.value) : (limit.node?.current ?? 0)) + limit.modelData.unit
                        color: Theme.fg
                        font.family: Theme.monoFamily
                        font.pixelSize: Theme.textMeta
                        font.weight: Font.DemiBold
                    }
                }

                Groove {
                    id: groove

                    showReadout: false
                    icon: limit.modelData.icon
                    from: limit.node?.min ?? 0
                    to: limit.node?.max ?? 100
                    value: limit.node?.current ?? 0
                    onUserChanged: v => G14.setArmoury(limit.modelData.id, v)
                }
            }
        }
    }

    Note {
        visible: root.anyAdjustable
        text: "Switching profile rewrites these."
    }

    Note {
        visible: !root.anyAdjustable
        centered: true
        text: G14.asusdAvailable ? "No adjustable limits" : "asusd is not responding"
    }

    // ---- the dGPU clock floor ----
    //
    // Here rather than on a card of its own because it is dGPU tuning and this is the
    // dGPU tuning drawer: it belongs beside the TGP and the temperature target, which
    // are the two other things that decide what the card does with the power it has.
    //
    // One switch and two readouts, and that is deliberate -- the frequencies live in
    // Settings (Services/Settings.qml says why). What you come here to know is whether
    // the floor is being held right now, and the only decision is whether to hold it.
    ColumnLayout {
        Layout.fillWidth: true
        Layout.topMargin: 2
        visible: GpuClock.present || GpuClock.wired
        spacing: Theme.gapTight

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.gapTight

            GroupLabel {
                Layout.fillWidth: false
                text: "dGPU clock floor"
            }

            Item {
                Layout.fillWidth: true
            }

            // The live clocks, not the configured floor -- the floor is what was asked
            // for and this is what the card is running at, which is the whole question.
            // Absent while the card is asleep: reading it would wake it (SPEC §3), and
            // there are no clocks to report on a card in D3cold anyway.
            Text {
                visible: GpuClock.awake && GpuClock.smNow > 0
                text: GpuClock.smNow + " / " + GpuClock.memNow + " MHz"
                color: Theme.fg
                font.family: Theme.monoFamily
                font.pixelSize: Theme.textMeta
                font.weight: Font.DemiBold
            }
        }

        ListRow {
            icon: "speed"
            // The switch's meaning, not an explanation of it: on means hold the floor
            // whenever the card has a display on it, which is the only time the cold
            // clocks are visible to anyone.
            label: "While driving a display"
            sub: {
                if (GpuClock.pending)
                    return "Applying";
                if (GpuClock.held)
                    return "Held";
                return GpuClock.blocker;
            }
            filled: false
            on: GpuClock.held
            available: GpuClock.wired && GpuClock.present
            onClicked: GpuClock.setEnabled(!GpuClock.enabled)
            last: true

            trailing: [
                Toggle {
                    checked: GpuClock.enabled
                    available: GpuClock.wired && GpuClock.present
                    onToggled: GpuClock.setEnabled(!GpuClock.enabled)
                }
            ]
        }

        Note {
            visible: !GpuClock.wired
            text: "sudo ./bin/zephyr-gpu-clock install"
        }
    }

    // Polls only while this drawer exists. The floor is applied by systemd and udev
    // whether the shell is running or not, so nothing outside this view needs the
    // answer -- which is also why GpuClock is not armed from shell.qml.
    Component.onCompleted: GpuClock.watch()
    Component.onDestruction: GpuClock.unwatch()
}
