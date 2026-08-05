import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Services
import qs.Widgets

// The readouts, and one thing to do about them.
//
// Every figure here is a rate or a fraction, which is why they all come from one sampler:
// independent pollers would each keep their own baseline and quietly disagree about how much
// of the last two seconds they covered.
//
// The process list and the update list are both behind disclosures, and both gate their own
// polling on being open (SPEC §3) -- `ps` every 2.5s and a pacman database sync are not
// things to be doing while nobody is looking.
Card {
    id: root

    icon: "monitoring"
    title: "SYSTEM"

    property bool processesExpanded: false
    property bool updatesExpanded: false

    Binding {
        target: SysInfo
        property: "processesEnabled"
        value: root.processesExpanded
    }

    headerContent: [
        IconButton {
            size: 22
            visible: Updates.available
            icon: "system_update"
            on: root.updatesExpanded
            onClicked: root.updatesExpanded = !root.updatesExpanded
        },
        IconButton {
            size: 22
            icon: "format_list_bulleted"
            on: root.processesExpanded
            onClicked: root.processesExpanded = !root.processesExpanded
        }
    ]

    GridLayout {
        Layout.fillWidth: true
        columns: 2
        columnSpacing: Theme.gapGroup
        rowSpacing: Theme.gapGroup

        Stat {
            Layout.preferredWidth: 1
            icon: "memory"
            label: "CPU"
            value: String(Math.round(SysInfo.cpu * 100))
            suffix: "%"
            ratio: SysInfo.cpu
            barColor: Theme.heat(SysInfo.cpu * 100, 60, 85)
        }

        Stat {
            Layout.preferredWidth: 1
            icon: "developer_board"
            label: "MEMORY"
            value: SysInfo.fmtBytes(SysInfo.memUsed)
            suffix: "/ " + SysInfo.fmtBytes(SysInfo.memTotal)
            ratio: SysInfo.memRatio

            // 16GB soldered, no upgrade path, so the thresholds sit lower than they would on
            // a machine you could put more RAM in: at 90% on this box the next thing that
            // happens is swap.
            barColor: Theme.heat(SysInfo.memRatio * 100, 70, 88)
        }

        Stat {
            Layout.preferredWidth: 1
            icon: "thermostat"
            label: "CPU TEMP"
            value: String(SysInfo.cpuTemp)
            suffix: "°C"
            ratio: SysInfo.cpuTemp / 100
            barColor: Theme.heat(SysInfo.cpuTemp, 70, 85)
        }

        Stat {
            Layout.preferredWidth: 1
            icon: "hard_drive"
            label: "DISK /"
            value: SysInfo.fmtBytes(SysInfo.diskUsed)
            suffix: "/ " + SysInfo.fmtBytes(SysInfo.diskTotal)
            ratio: SysInfo.diskRatio
            barColor: Theme.heat(SysInfo.diskRatio * 100, 80, 92)
        }

        Stat {
            Layout.preferredWidth: 1
            icon: "download"
            label: "DOWN"
            value: SysInfo.fmtRate(SysInfo.netDown)
            suffix: SysInfo.rateUnit(SysInfo.netDown)
        }

        Stat {
            Layout.preferredWidth: 1
            icon: "upload"
            label: "UP"
            value: SysInfo.fmtRate(SysInfo.netUp)
            suffix: SysInfo.rateUnit(SysInfo.netUp)
        }
    }

    Expander {
        expanded: root.processesExpanded

        sourceComponent: ColumnLayout {
            spacing: 4

            GroupLabel {
                text: "Busiest processes"
            }

            Repeater {
                model: SysInfo.processes

                delegate: ListRow {
                    id: procRow
                    required property var modelData
                    required property int index

                    interactive: false
                    icon: "memory"
                    label: procRow.modelData.name
                    sub: "pid " + procRow.modelData.pid + " · " + procRow.modelData.cpu + "% cpu · " + procRow.modelData.mem + "% mem"
                    last: procRow.index === SysInfo.processes.length - 1

                    // SIGTERM, not SIGKILL: this is a control panel, not a last resort, and
                    // anything that ignores a polite ask is a job for a terminal.
                    trailing: [
                        IconButton {
                            size: 22
                            icon: "close"
                            danger: true
                            onClicked: SysInfo.kill(procRow.modelData.pid)
                        }
                    ]
                }
            }
        }
    }

    Expander {
        expanded: root.updatesExpanded

        sourceComponent: ColumnLayout {
            spacing: 4

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.gapGroup

                GroupLabel {
                    Layout.fillWidth: false
                    text: "Pending updates"
                }

                Item {
                    Layout.fillWidth: true
                }

                Chip {
                    icon: Updates.checking ? "sync" : "refresh"
                    label: Updates.checking ? "Checking" : "Check"
                    onClicked: Updates.check()
                }
            }

            Repeater {
                // Capped for the same reason the clipboard list is: this is a glance
                // surface, and a full 200-package upgrade belongs in a terminal.
                model: Updates.packages.slice(0, 8)

                delegate: ListRow {
                    id: pkg
                    required property var modelData
                    required property int index

                    interactive: false
                    icon: "package_2"
                    label: pkg.modelData.name
                    sub: pkg.modelData.from + " → " + pkg.modelData.to
                    last: pkg.index === Math.min(Updates.packages.length, 8) - 1
                }
            }

            Note {
                visible: Updates.packages.length > 8
                text: "+" + (Updates.packages.length - 8) + " more"
            }

            Note {
                visible: Updates.packages.length === 0
                centered: true
                text: Updates.status
            }
        }
    }
}
