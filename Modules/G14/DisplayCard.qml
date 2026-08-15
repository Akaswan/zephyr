import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import qs.Config
import qs.Services
import qs.Widgets

// The internal panel's refresh rate, which on this machine is the one display setting that is
// really a power setting: 120 Hz is what the laptop is for, 60 Hz is what you drop to when the
// battery has to last the afternoon. That is why it lives here beside the fans and the charge
// limit rather than only on the Displays settings page -- the Displays page is where you arrange
// monitors once, this is where you change your mind at 40%.
//
// Only rates available at the panel's *current* resolution are offered. Changing resolution is a
// different decision with different consequences and belongs on the settings page; this card must
// never be able to move the desktop out from under itself by more than a redraw.
//
// niri reports 60001 mHz, not 60000, and wants its own exact mode string back -- a rounded "60"
// matches no mode at all. So the string is carried through from the mode list rather than
// reconstructed from the rounded label, exactly as DisplaysPage does.
Card {
    id: root

    icon: "monitor"
    title: "DISPLAY"

    // The internal panel. Matched by connector prefix rather than the literal "eDP-1" used
    // elsewhere in the shell: this card would otherwise silently show nothing on a machine whose
    // panel enumerates as eDP-2.
    readonly property var panel: (outputPoll.parsed ?? []).find(o => /^(eDP|LVDS|DSI)/.test(o.name)) ?? null

    readonly property var rates: {
        const o = root.panel;
        if (!o || !o.current)
            return [];
        const w = o.current.width;
        const h = o.current.height;
        const byRate = ({});
        for (const m of (o.modes ?? [])) {
            if (m.width !== w || m.height !== h || !m.refresh_rate)
                continue;
            const hz = Math.round(m.refresh_rate / 1000);
            if (byRate[hz] === undefined)
                byRate[hz] = `${w}x${h}@${(m.refresh_rate / 1000).toFixed(3)}`;
        }
        return Object.keys(byRate).map(Number).sort((a, b) => a - b).map(hz => ({
                    hz: hz,
                    mode: byRate[hz]
                }));
    }

    // The saved override wins over what niri currently reports, so the track moves the instant it
    // is clicked instead of five seconds later when the poll catches up.
    readonly property string currentMode: {
        const set = root.panel ? (Settings.outputs[root.panel.name]?.mode ?? "") : "";
        if (set)
            return set;
        const o = root.panel;
        if (!o || !o.current)
            return "";
        return `${o.current.width}x${o.current.height}@${(o.current.refresh_rate / 1000).toFixed(3)}`;
    }

    readonly property int currentHz: {
        const at = root.currentMode.indexOf("@");
        return at < 0 ? 0 : Math.round(parseFloat(root.currentMode.slice(at + 1)));
    }

    function setMode(mode: string) {
        const o = root.panel;
        if (!o)
            return;
        // Persisted through Settings so NiriWrite carries it into zephyr.kdl and it survives a
        // reboot; applied directly as well because the config round-trip is debounced 350ms and a
        // refresh-rate switch should feel like a switch.
        const existing = Settings.outputs[o.name] ?? ({});
        Settings.setIn("outputs", o.name, Object.assign({}, existing, {
            mode: mode
        }));
        applyMode.exec(["niri", "msg", "output", o.name, "mode", mode]);

        // ...and remembered against the power source, because this is a power setting: the
        // rate you want at 40% on battery is not the rate you want on the barrel. Stored as
        // rounded Hz rather than the mode string, so the memory survives a resolution change
        // -- PowerSource looks the exact string back up from niri's live mode list.
        const at = mode.indexOf("@");
        if (at >= 0)
            PowerSource.remember("refreshHz", Math.round(parseFloat(mode.slice(at + 1))));
    }

    headerContent: Text {
        visible: root.panel !== null
        text: root.panel?.current ? root.panel.current.width + "×" + root.panel.current.height : ""
        color: Theme.fgDim
        font.family: Theme.fontFamily
        font.pixelSize: Theme.textMeta
    }

    ColumnLayout {
        Layout.fillWidth: true
        visible: root.rates.length > 1
        spacing: Theme.gapTight

        GroupLabel {
            text: "Refresh rate"
        }

        Segmented {
            options: root.rates.map(r => ({
                        label: r.hz + " Hz",
                        value: r.mode
                    }))
            current: root.currentMode
            onSelected: value => root.setMode(value)
        }
    }

    Note {
        visible: root.panel === null || root.rates.length <= 1
        centered: true
        text: root.panel === null ? "No internal display" : "Single refresh rate"
    }

    // Only while the panel is open, and slowly: a mode list changes when hardware changes, which
    // is not a thing that needs a two-second poll.
    Poll {
        id: outputPoll

        interval: 5000
        command: ["niri", "msg", "-j", "outputs"]
        parse: out => {
            try {
                const d = JSON.parse(out) ?? ({});
                return Object.keys(d).sort().map(name => {
                    const o = d[name] ?? ({});
                    const modes = o.modes ?? [];
                    const idx = o.current_mode;
                    return {
                        name: name,
                        modes: modes,
                        current: (typeof idx === "number" && modes[idx]) ? modes[idx] : null
                    };
                });
            } catch (e) {
                return [];
            }
        }

        readonly property var parsed: outputPoll.value ?? []
    }

    // A dedicated process rather than Niri.action(): that one shares a single shell process and is
    // not reliable for output reconfiguration -- the same reason DisplaysPage owns its own.
    Process {
        id: applyMode

        onExited: outputPoll.poll()

        stderr: StdioCollector {
            onStreamFinished: {
                const error = String(text).trim();
                if (error)
                    console.warn("Could not apply refresh rate: " + error);
            }
        }
    }
}
