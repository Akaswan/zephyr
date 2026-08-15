pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// How this machine is being powered right now -- barrel, USB-C, or battery -- and the
// settings it remembers for each.
//
// This is a finer axis than `Services/Mode.qml`, and a different question. Mode asks "am
// I set up at a desk" and owns what follows from that: idle timeouts, what a closing lid
// does, the lighting. This asks "how much power can the machine actually draw", and owns
// what follows from *that*: the platform profile and the panel refresh rate. A 100W USB-C
// charger and the 240W barrel are both "on AC" to Mode, and only one of them can hold
// Performance without the pack draining underneath it.
//
// They are separate axes rather than one because the profile can only have one writer.
// Before this, it had three: asusd's own change_platform_profile_on_ac/battery rule, this
// shell's Laptop/Desktop memory, and the panel's own control. asusd's rule is now off (see
// /etc/asusd/asusd.ron) and Mode no longer writes a profile -- everything about the
// profile arrives here.
Singleton {
    id: root

    // ---- which source ----
    // `g14-sensors` resolves this, because it is two sysfs reads on a poll that already
    // runs every three seconds. The fallback covers a sensors payload that predates the
    // field: on_ac cannot tell barrel from USB-C, so it answers with the commoner of the
    // two rather than inventing a third state.
    readonly property string source: {
        const s = G14.battery.source;
        if (s === "barrel" || s === "usbc" || s === "battery")
            return s;
        return G14.battery.on_ac === true ? "barrel" : "battery";
    }

    readonly property bool onBattery: root.source === "battery"

    readonly property string label: root.source === "usbc" ? "USB-C power" : root.source === "barrel" ? "Barrel power" : "Battery"

    // Short form, for a glance line that already has three other things on it.
    readonly property string shortLabel: root.source === "usbc" ? "USB-C" : root.source === "barrel" ? "Barrel" : "Battery"

    // Mid-sentence form. A separate property rather than `label.toLowerCase()` at the call
    // site, because that spells the acronym "usb-c".
    readonly property string phrase: root.source === "usbc" ? "USB-C power" : root.source === "barrel" ? "barrel power" : "battery"

    readonly property string icon: root.source === "usbc" ? "usb" : root.source === "barrel" ? "power" : "battery_full"

    // Every state this axis knows about, in the order they are offered in the UI:
    // most power first, so the list reads as a ladder rather than an alphabet.
    readonly property var sources: [
        {
            value: "barrel",
            label: "Barrel",
            icon: "power"
        },
        {
            value: "usbc",
            label: "USB-C",
            icon: "usb"
        },
        {
            value: "battery",
            label: "Battery",
            icon: "battery_full"
        }
    ]

    readonly property var memory: Settings.powerSources[root.source] ?? ({})
    readonly property bool enabled: Settings.powerSourceMemory

    // ---- what is live right now ----
    // Capitalised, because that is the spelling asusctl takes and the spelling the memory
    // stores; sysfs reports it lowercase and `G14.platform.profile` is the sysfs one.
    readonly property string liveProfile: {
        const p = String(G14.platform.profile ?? "");
        return p ? p.charAt(0).toUpperCase() + p.slice(1) : "";
    }

    // The internal panel out of the sensors payload rather than a poll of its own -- the
    // helper already asks niri for every output's mode list on the same three-second tick.
    // Matched by the `internal` flag with a connector-prefix fallback, so a machine whose
    // panel enumerates as eDP-2 is not silently unhandled.
    readonly property var panelOutput: (G14.sensors.outputs ?? []).find(o => o && (o.internal === true || /^(eDP|LVDS|DSI)/.test(o.name))) ?? null

    readonly property int liveHz: root.panelOutput?.current_hz ?? 0

    // ---- applying ----
    function applyFor(name: string) {
        if (!root.enabled)
            return;
        const m = Settings.powerSources[name] ?? ({});

        if (G14.asusdAvailable && m.powerProfile && m.powerProfile !== root.liveProfile)
            G14.setProfile(m.powerProfile);

        if (m.refreshHz)
            root.applyHz(m.refreshHz);
    }

    // niri reports 60001 mHz and wants its own exact mode string back, so the memory holds
    // the rounded Hz and the string is looked up from the live mode list at apply time --
    // never reconstructed. Storing the string instead would go stale the moment the panel
    // ran at a different resolution.
    function applyHz(hz: int) {
        const o = root.panelOutput;
        if (!o || !hz || o.current_hz === hz)
            return;
        const mode = (o.modes ?? ({}))[String(hz)];
        if (!mode)
            return;
        // Persisted as well as applied, exactly as DisplayCard does it: Settings carries it
        // into zephyr.kdl through NiriWrite so it survives a reboot, and the direct call
        // covers the 350ms the config round-trip is debounced by.
        const existing = Settings.outputs[o.name] ?? ({});
        Settings.setIn("outputs", o.name, Object.assign({}, existing, {
            mode: mode
        }));
        applyMode.exec(["niri", "msg", "output", o.name, "mode", mode]);
    }

    // ---- the transition ----
    // `_applied` rather than a plain onSourceChanged handler so the startup pass and the
    // debounce cannot both apply the same state, and so a source that bounces back to what
    // it already was does nothing.
    property string _applied: ""

    onSourceChanged: enterTimer.restart()

    // Debounced for the same reason Mode's is: plugging in bounces the adapter and the UCSI
    // connector over a second or so, and applying per bounce is three asusctl calls and
    // three OSD toasts for one physical action.
    Timer {
        id: enterTimer
        interval: 2500
        onTriggered: root.enter()
    }

    // Applied once at startup too, otherwise a shell restarted on the barrel keeps whatever
    // the last session left behind. Late enough that both polls have answered -- applying
    // before `panelOutput` exists would silently skip the refresh rate.
    Timer {
        interval: 6000
        running: true
        onTriggered: root.enter()
    }

    function enter() {
        if (root._applied === root.source)
            return;
        root._applied = root.source;

        // Capture is off across the transition, and this is the whole reason it exists: the
        // profile arrives up to a poll after asusctl is called, so a capture running in that
        // window would write the *previous* state's values straight into the bucket for the
        // one just entered, and the memory would converge on a single value for all three.
        root.capturing = false;
        root.applyFor(root.source);
        settleTimer.restart();
    }

    // Long enough for a profile write to come back through the fifteen-second asusd poll's
    // chase (~1s) and the three-second sensor poll. If the hardware never adopts what was
    // asked for, capture re-arms anyway and records what actually happened -- the memory is
    // meant to hold reality, not intent.
    Timer {
        id: settleTimer
        interval: 8000
        onTriggered: root.capturing = true
    }

    // ---- learning ----
    // Last-used, captured from observed state rather than only from this shell's own
    // controls: the profile also moves via the Fn key and via asusctl in a terminal, and a
    // memory that missed those would quietly disagree with the machine.
    property bool capturing: false

    onLiveProfileChanged: root.capture()
    onLiveHzChanged: root.capture()

    // And once when capture re-arms, not only on the next change: otherwise a state whose
    // values happen to be right already is never recorded, and the memory stays empty until
    // something moves. "Last used" has to include "what it already was".
    onCapturingChanged: if (root.capturing)
        root.capture()

    function capture() {
        if (!root.enabled || !root.capturing || root._applied !== root.source)
            return;
        if (root.liveProfile && root.liveProfile !== root.memory.powerProfile)
            Settings.setSource(root.source, "powerProfile", root.liveProfile);
        if (root.liveHz && root.liveHz !== root.memory.refreshHz)
            Settings.setSource(root.source, "refreshHz", root.liveHz);
    }

    // Setting something by hand is unambiguous, so it is taken even inside the settling
    // window -- otherwise changing the profile within eight seconds of plugging in would be
    // silently forgotten, which is exactly when someone is most likely to change it.
    function remember(key: string, value) {
        if (!root.enabled)
            return;
        root.capturing = true;
        Settings.setSource(root.source, key, value);
    }

    Process {
        id: applyMode

        stderr: StdioCollector {
            onStreamFinished: {
                const error = String(text).trim();
                if (error)
                    console.warn("Could not apply refresh rate for " + root.source + ": " + error);
            }
        }
    }

    // Referenced from shell.qml so the singleton is built on a session where nothing has
    // opened the G14 panel yet. A Quickshell singleton nobody reads is never constructed,
    // and this one's whole job is to react to a change rather than to answer a question.
    function arm() {}
}
