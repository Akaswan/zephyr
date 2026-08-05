import QtQuick
import QtQuick.Layouts
import qs.Config
import qs.Services
import qs.Widgets

// Tailscale's state: which tailnet, this machine's address, and whether traffic is going
// through an exit node.
//
// The exit node is the reason this section exists at all. Being on a tailnet is background
// information; having all your traffic routed through another machine changes what you can
// reach and how fast, and it is invisible from anywhere else on the desktop.
ColumnLayout {
    id: root

    Layout.fillWidth: true
    spacing: Theme.gapTight

    Component.onCompleted: Vpn.refresh()

    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.gapGroup

        GroupLabel {
            Layout.fillWidth: false
            text: "Tailscale"
        }

        Item {
            Layout.fillWidth: true
        }

        Toggle {
            checked: Vpn.up
            available: Vpn.available
            onToggled: Vpn.toggle()
        }
    }

    ListRow {
        visible: Vpn.up
        icon: "dns"
        label: Vpn.tailnet || "Tailnet"
        sub: Vpn.hostname ? Vpn.hostname + " · " + Vpn.address : Vpn.address
        interactive: false
        on: true
    }

    ListRow {
        visible: Vpn.up && Vpn.exitNodeName !== ""
        icon: "vpn_lock"
        label: "Exit node"
        sub: "All traffic via " + Vpn.exitNodeName
        interactive: false
        on: true
        last: true
    }

    Note {
        visible: !Vpn.up
        centered: true
        text: Vpn.available ? "Tailscale is " + Vpn.status.toLowerCase() : "tailscale is not installed"
    }

    Note {
        visible: Vpn.up && Vpn.exitNodeName === ""
        text: "No exit node — traffic goes out normally."
    }
}
