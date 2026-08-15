import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Services
import qs.Widgets

// Every temperature the board reports, plus the power figure that explains them.
//
// Readouts, so they are Wells rather than anything pressable -- there is nothing to do here
// except look, and the depth cue says so without making you try clicking one.
//
// The thresholds differ per sensor because the parts do: 85° is an emergency on the board and
// unremarkable on the CPU package.
Card {
    id: root

    icon: "thermostat"
    title: "THERMALS"

    readonly property var gpu: G14.dgpu

    readonly property int nvmeTemp: {
        const t = G14.sensors.nvme_temps ?? [];
        return t.length ? Math.max(...t) : 0;
    }

    // Every sensor here is optional -- a sleeping dGPU reports nothing, and not every board
    // wires up every probe. A dash beats a confident zero, and -1 means "no bar" rather than
    // "empty bar".
    function reading(value): string {
        return value ? String(value) : "--";
    }

    function ratioOf(value): real {
        return value ? value / 100 : -1;
    }

    GridLayout {
        Layout.fillWidth: true
        columns: 2
        columnSpacing: Theme.gapGroup
        rowSpacing: Theme.gapGroup

        Stat {
            Layout.preferredWidth: 1
            icon: "memory"
            label: "CPU"
            value: root.reading(G14.cpuTemp)
            suffix: "°C"
            ratio: root.ratioOf(G14.cpuTemp)
            barColor: Theme.heat(G14.cpuTemp, 70, 85)
            valueColor: Theme.heat(G14.cpuTemp, 70, 85)
        }

        // Reported only when the card is already awake. Never wake the dGPU just to read it
        // (SPEC §3) -- nvidia-smi pulls it out of D3cold, which costs real battery, and this
        // is the reading most likely to tempt someone into doing that.
        Stat {
            Layout.preferredWidth: 1
            icon: "developer_board"
            // Not "DGPU (ASLEEP)": a stat label names the thing, and the "--" beside it
            // already says there is no reading to have.
            label: "DGPU"
            value: root.reading(root.gpu.temp)
            suffix: "°C"
            ratio: root.ratioOf(root.gpu.temp)
            barColor: Theme.heat(root.gpu.temp ?? 0, 75, 87)
            valueColor: Theme.heat(root.gpu.temp ?? 0, 75, 87)
        }

        Stat {
            Layout.preferredWidth: 1
            icon: "monitor"
            label: "IGPU"
            value: root.reading(G14.sensors.igpu_temp)
            suffix: "°C"
            ratio: root.ratioOf(G14.sensors.igpu_temp)
            barColor: Theme.heat(G14.sensors.igpu_temp ?? 0, 70, 85)
        }

        Stat {
            Layout.preferredWidth: 1
            icon: "dashboard"
            label: "BOARD"
            value: root.reading(G14.sensors.board_temp)
            suffix: "°C"
            ratio: root.ratioOf(G14.sensors.board_temp)
            barColor: Theme.heat(G14.sensors.board_temp ?? 0, 70, 85)
        }

        Stat {
            Layout.preferredWidth: 1
            icon: "hard_drive"
            label: "NVME"
            value: root.reading(root.nvmeTemp)
            suffix: "°C"
            ratio: root.ratioOf(root.nvmeTemp)
            barColor: Theme.heat(root.nvmeTemp, 60, 70)
        }

        // Against the sustained limit the firmware is actually enforcing, not against a round
        // number -- the same watt figure means something different at a 15W cap than at 80W.
        Stat {
            id: socPower
            Layout.preferredWidth: 1

            readonly property int cap: G14.armoury.ppt_pl1_spl?.current ?? 0

            icon: "bolt"
            label: "SOC POWER"
            value: G14.socWatts > 0 ? G14.socWatts.toFixed(1) : "--"
            suffix: socPower.cap > 0 ? "/ " + socPower.cap + "W" : "W"
            ratio: socPower.cap > 0 ? G14.socWatts / socPower.cap : -1
        }
    }
}
