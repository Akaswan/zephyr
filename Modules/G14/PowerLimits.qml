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
        text: G14.asusdAvailable ? "This machine exposes no adjustable limits" : "asusd is not responding"
    }
}
