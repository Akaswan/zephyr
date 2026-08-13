pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Networking

// One answer to "how is this machine on the Internet", for the bar pill, the Hub's
// Network card and the Wi-Fi list.
//
// Those three files each derived it themselves before, and the derivation is subtle
// enough that they disagreed. The bar chose its glyph purely from `device.connected`
// -- an association with an access point -- and only *coloured* it from
// `Networking.connectivity`. So a captive portal, a limited route or a DHCP lease
// with no gateway all showed a confident, ordinary Wi-Fi glyph: the icon did not
// reflect the internet state at all, which is exactly what it looked like.
//
// The two facts are genuinely separate and both are needed:
//
//   link          which transport is associated (Wi-Fi, the USB-C ethernet dongle)
//   connectivity  whether traffic over it actually reaches anything
//
// `connectivity` is NetworkManager's own check, and it can be `Unknown` -- if the
// check is disabled or NM was built without it. Unknown is treated as "no opinion"
// and the link state is trusted, rather than as an outage: reporting offline on a
// working connection is the worse failure of the two. Nothing here turns NM's
// connectivity check on; that is a system-wide NM setting and not the shell's to
// flip behind the user's back.
Singleton {
    id: root

    readonly property var devices: (Networking.devices?.values ?? []).filter(d => d)

    // `Wired`, not `Ethernet`: the enum is None | Wifi | Wired. The old spelling
    // resolved to undefined, so no device ever matched and a plugged dongle stayed
    // invisible everywhere. Named once here so it cannot be got wrong again.
    readonly property var wifiDevice: root.devices.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var wiredDevice: root.devices.find(d => d.type === DeviceType.Wired) ?? null

    readonly property bool wiredUp: root.wiredDevice?.connected ?? false
    readonly property bool wifiUp: root.wifiDevice?.connected ?? false

    // "ethernet" | "wifi" | "none". Ethernet wins when both are up, which is the
    // priority the machine itself routes by.
    readonly property string link: root.wiredUp ? "ethernet" : (root.wifiUp ? "wifi" : "none")
    readonly property bool linked: root.link !== "none"

    readonly property int connectivity: Networking.connectivity

    // The four states anything upstream needs to distinguish, in the order they are
    // acted on: a fault first, then absence, then a working link.
    //
    //   "offline"  no link at all, or NM says the route reaches nothing
    //   "limited"  linked, but behind a captive portal or without full reachability
    //   "online"   linked and confirmed
    //   "unknown"  linked, and NM has no verdict -- treated as online, said as unknown
    readonly property string state: {
        if (!root.linked || root.connectivity === NetworkConnectivity.None)
            return "offline";
        if (root.connectivity === NetworkConnectivity.Portal || root.connectivity === NetworkConnectivity.Limited)
            return "limited";
        if (root.connectivity === NetworkConnectivity.Full)
            return "online";
        return "unknown";
    }

    readonly property bool online: root.state === "online" || root.state === "unknown"
    readonly property bool limited: root.state === "limited"
    readonly property bool offline: root.state === "offline"
    readonly property bool captivePortal: root.connectivity === NetworkConnectivity.Portal

    // The glyph carries both facts: which transport, and whether it is working.
    //
    // A portal is the one state that overrides the transport, because it is the one
    // that names an action -- there is a page to sign in to, and that is true whether
    // you got there over Wi-Fi or over the dongle. Everything else keeps its
    // transport's identity: `signal_wifi_bad` is still recognisably Wi-Fi, and there
    // is no crossed-out `lan` in the font, so a faulted ethernet link stays `lan` and
    // lets the caller's colour ladder carry the fault.
    //
    // Every name here is checked against Assets/fonts/MaterialSymbolsRounded.ttf --
    // a name the font lacks renders as literal text with no warning (CLAUDE.md).
    readonly property string icon: {
        if (!root.linked)
            return "wifi_off";
        if (root.captivePortal)
            return "captive_portal";
        if (root.link === "ethernet")
            return "lan";
        return root.online ? "wifi" : "signal_wifi_bad";
    }

    // What to put next to it. Short enough for the Hub card header.
    readonly property string status: {
        switch (root.state) {
        case "online":
            return "Online";
        case "limited":
            return root.captivePortal ? "Sign-in needed" : "Limited";
        case "offline":
            return root.linked ? "No internet" : "Offline";
        }
        return root.link === "ethernet" ? "Ethernet" : "Connected";
    }

    // ---- Wi-Fi -----------------------------------------------------------
    readonly property bool wifiEnabled: Networking.wifiEnabled
    readonly property bool wifiHardwareEnabled: Networking.wifiHardwareEnabled

    readonly property var networks: (root.wifiDevice?.networks?.values ?? []).filter(n => n)
    readonly property var activeWifi: root.networks.find(n => n.connected) ?? null

    readonly property bool scanning: root.wifiDevice?.scannerEnabled ?? false

    function setWifiEnabled(on: bool) {
        Networking.wifiEnabled = on;
    }

    function toggleWifi() {
        Networking.wifiEnabled = !Networking.wifiEnabled;
    }

    function setScanning(on: bool) {
        if (root.wifiDevice)
            root.wifiDevice.scannerEnabled = on;
    }
}
