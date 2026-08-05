pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

// The on-screen display bus: volume, brightness, mic, caps lock, power profile.
// SPEC §4.6.
//
// A single "what is currently being shown" record with a self-clearing timer,
// rather than one OSD per source. The rendering is Modules/Osd/OsdWindow.qml.
//
// Deliberately reactive rather than called: the volume OSD fires because the
// volume changed, whoever changed it -- a keybind, this shell's own slider, or
// pavucontrol. Wiring it to the keybind instead would leave the OSD silent for
// every other cause, which is how an OSD ends up feeling unreliable.
Singleton {
    id: root

    // "" | "volume" | "mic" | "brightness" | "caps" | "profile"
    property string kind: ""
    property real value: 0        // 0..1 for the bar kinds
    property bool muted: false
    property string label: ""
    property string icon: ""

    readonly property bool visible: root.kind !== ""

    // Suppressed while the panel that owns the same control is open: dragging the
    // Hub's volume slider should not also throw an OSD over the panel you are
    // dragging it in.
    property bool suppressed: false

    function show(kind: string, icon: string, value: real, label: string) {
        if (root.suppressed || !root._enabledFor(kind))
            return;
        root.kind = kind;
        root.icon = icon;
        root.value = value;
        root.label = label;
        hide.restart();
    }

    function _enabledFor(kind: string): bool {
        switch (kind) {
        case "volume":
            return Settings.osdVolume;
        case "mic":
            return Settings.osdMic;
        case "brightness":
            return Settings.osdBrightness;
        case "caps":
            return Settings.osdCapsLock;
        case "profile":
            return Settings.osdProfile;
        }
        return true;
    }

    Timer {
        id: hide
        interval: 1600
        onTriggered: root.kind = ""
    }

    // ---- volume / mic ----------------------------------------------------
    readonly property PwNode sink: Pipewire.defaultAudioSink
    readonly property PwNode source: Pipewire.defaultAudioSource

    PwObjectTracker {
        objects: [root.sink, root.source]
    }

    // Reported straight off PipeWire rather than assumed from the slider
    // position. On this machine the default sink routinely swaps to a Bluetooth
    // headset, and the speaker slider then moves nothing -- see the
    // dms_bluetooth_volume_bug note. Showing PipeWire's own number means the OSD
    // stays truthful in that case instead of showing a level nothing is at.
    readonly property real sinkVolume: root.sink?.audio?.volume ?? 0
    readonly property bool sinkMuted: root.sink?.audio?.muted ?? false
    readonly property real sourceVolume: root.source?.audio?.volume ?? 0
    readonly property bool sourceMuted: root.source?.audio?.muted ?? false

    // First value after startup is not a change the user made, so it must not
    // throw an OSD at login.
    property bool _armed: false
    Timer {
        interval: 2000
        running: true
        onTriggered: root._armed = true
    }

    function _volIcon(v: real, m: bool): string {
        if (m)
            return "volume_off";
        if (v <= 0)
            return "volume_mute";
        if (v < 0.34)
            return "volume_down";
        return "volume_up";
    }

    onSinkVolumeChanged: if (root._armed)
        root.show("volume", root._volIcon(root.sinkVolume, root.sinkMuted), root.sinkVolume, Math.round(root.sinkVolume * 100) + "%")

    onSinkMutedChanged: if (root._armed)
        root.show("volume", root._volIcon(root.sinkVolume, root.sinkMuted), root.sinkVolume, root.sinkMuted ? "Muted" : Math.round(root.sinkVolume * 100) + "%")

    onSourceMutedChanged: if (root._armed)
        root.show("mic", root.sourceMuted ? "mic_off" : "mic", root.sourceVolume, root.sourceMuted ? "Mic muted" : "Mic on")

    // ---- brightness ------------------------------------------------------
    readonly property real backlight: Brightness.ratio
    onBacklightChanged: if (root._armed && Brightness.ready)
        root.show("brightness", "brightness_6", root.backlight, Math.round(root.backlight * 100) + "%")

    // ---- power profile ---------------------------------------------------
    readonly property string profile: G14.platform.profile ?? ""
    onProfileChanged: {
        if (!root._armed || !root.profile)
            return;
        const name = root.profile.charAt(0).toUpperCase() + root.profile.slice(1);
        root.show("profile", root._profileIcon(root.profile), -1, name);
    }

    function _profileIcon(p: string): string {
        switch (p) {
        case "quiet":
            return "bedtime";
        case "performance":
            return "local_fire_department";
        }
        return "balance";
    }

    // ---- caps lock -------------------------------------------------------
    // No Wayland protocol hands a shell the modifier state, so this is the one
    // OSD that needs a poll. Kept to one cheap sysfs-ish read of the LED state,
    // and only while a keyboard actually reports one.
    property bool caps: false
    property bool _capsArmed: false

    Process {
        id: capsProc
        command: ["bash", "-lc", "cat /sys/class/leds/input*::capslock/brightness 2>/dev/null | grep -m1 . || echo -"]
        stdout: StdioCollector {
            onStreamFinished: {
                const v = String(text).trim();
                if (v === "-" || v === "")
                    return;
                const on = v !== "0";
                if (root._capsArmed && on !== root.caps)
                    root.show("caps", on ? "keyboard_capslock" : "keyboard", -1, on ? "Caps Lock on" : "Caps Lock off");
                root.caps = on;
                root._capsArmed = true;
            }
        }
    }

    Timer {
        interval: 700
        running: Settings.osdCapsLock
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!capsProc.running)
            capsProc.running = true
    }
}
