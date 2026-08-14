pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Greetd

// The login screen's state: who can log in, what they can log in to, and the greetd
// conversation that does it. The surface is Modules/Greeter/GreeterWindow.qml.
//
// This is only ever instantiated by greeter.qml, the second entry point in this repo --
// the main shell never touches it. That is the whole reason it can live beside the other
// services and reuse Config, Widgets and the style engine unchanged: the greeter is not a
// separate project that has to be kept looking like Zephyr, it *is* Zephyr, loaded with a
// different root and a snapshot of the user's palette (see bin/zephyr-greeter).
//
// The conversation is the same shape as Services/Lock.qml's PAM one and for the same
// reason: greetd asks for the password rather than being handed it, so the typed string is
// parked here and given up when the prompt arrives. Answering before being asked is the
// mistake that makes authentication silently never complete.
Singleton {
    id: root

    // ---- who ------------------------------------------------------------
    // Read out of /etc/passwd rather than asked of accountsservice: the greeter runs as an
    // unprivileged system user with no session bus of its own, and passwd is the one list
    // that is always there and always readable.
    property var users: []

    property string selectedUser: ""

    readonly property var selectedUserEntry: root.users.find(u => u.name === root.selectedUser) ?? null

    // ---- what -----------------------------------------------------------
    // Desktop entries out of the session directories, in the order the spec lists them.
    property var sessions: []

    property int sessionIndex: 0

    readonly property var selectedSession: root.sessions[root.sessionIndex] ?? null

    // ---- conversation ---------------------------------------------------
    property string message: ""
    property bool messageIsError: false

    // True from the moment a password is submitted until greetd has either rejected it or
    // launched the session. The field goes unavailable, so a second Return cannot start a
    // second conversation over the top of the first.
    property bool busy: false

    readonly property bool available: Greetd.available

    // Parked until greetd asks. Cleared the instant it is handed over -- a greeter holding
    // a plaintext password in a property after it has been spent is a greeter with a
    // password in a core dump.
    property string _pending: ""

    function _clear() {
        root.message = "";
        root.messageIsError = false;
    }

    function _fail(text: string) {
        root.busy = false;
        root._pending = "";
        root.message = text;
        root.messageIsError = true;
    }

    function authenticate(password: string) {
        if (root.busy || root.selectedUser === "")
            return;

        root._clear();
        root.busy = true;
        root._pending = password;

        // A conversation cannot be restarted while one is open, and a rejected attempt
        // leaves greetd mid-stack -- so the previous one is always cancelled first, even
        // on the happy path where there was none. cancelSession on an inactive connection
        // is a no-op, which is what makes this safe to do unconditionally.
        if (Greetd.state !== GreetdState.Inactive)
            Greetd.cancelSession();

        Greetd.createSession(root.selectedUser);
    }

    // The session is launched rather than the greeter simply exiting: greetd wants to be
    // told what to run, and it is what turns "correct password" into a desktop.
    function _launch() {
        const session = root.selectedSession;
        if (!session) {
            root._fail("No session to launch");
            return;
        }

        Greetd.launch(session.command, session.environment, false);
    }

    Connections {
        target: Greetd

        function onAuthMessage(message: string, error: bool, responseRequired: bool, echoResponse: bool) {
            // greetd relays PAM's prompts verbatim, and PAM's own "Password: " is noise on a
            // screen whose field already says so. Anything else it says is worth showing --
            // an expiring password, a lockout, a message from pam_faillock.
            const text = String(message ?? "").trim();
            const isPrompt = /^password:?$/i.test(text);

            if (text !== "" && !isPrompt) {
                root.message = text;
                root.messageIsError = error;
            }

            if (!responseRequired)
                return;

            const answer = root._pending;
            root._pending = "";
            Greetd.respond(answer);
        }

        function onAuthFailure(message: string) {
            const text = String(message ?? "").trim();
            root._fail(text === "" ? "Authentication failed" : text);

            // Back to Inactive, so the next Return starts a clean stack rather than
            // answering this one's prompt.
            Greetd.cancelSession();
        }

        function onReadyToLaunch() {
            root._launch();
        }

        function onLaunched() {
            root.busy = false;
        }

        function onError(error: string) {
            root._fail(String(error ?? "greetd error"));
        }
    }

    // ---- the user list --------------------------------------------------
    FileView {
        id: passwd

        path: "/etc/passwd"
        blockLoading: true
        printErrors: false

        onLoaded: {
            const out = [];

            for (const line of String(passwd.text()).split("\n")) {
                const f = line.split(":");
                if (f.length < 7)
                    continue;

                const uid = parseInt(f[2], 10);
                const shell = f[6];

                // The ordinary human range on a systemd machine, minus `nobody` at the top
                // of it, minus anyone whose shell says they are not meant to log in.
                if (!(uid >= 1000 && uid < 60000))
                    continue;
                if (/(nologin|\/false)$/.test(shell))
                    continue;

                // GECOS's first comma-separated field is the real name, and it is routinely
                // empty -- in which case the account name is the better label anyway.
                const real = String(f[4] ?? "").split(",")[0].trim();

                out.push({
                    name: f[0],
                    label: real === "" ? f[0] : real,
                    uid: uid,
                    home: f[5]
                });
            }

            out.sort((a, b) => a.uid - b.uid);
            root.users = out;

            if (root.selectedUser === "" && out.length > 0)
                root.selectedUser = out[0].name;
        }
    }

    // ---- the session list -----------------------------------------------
    // One `sh` rather than a FileView per directory: the spec's search path is four
    // directories of *.desktop, and neither FileView nor QML has a glob.
    Process {
        id: scanSessions

        running: true
        command: ["sh", "-c", "for d in /usr/local/share/wayland-sessions /usr/share/wayland-sessions /usr/local/share/xsessions /usr/share/xsessions; do [ -d \"$d\" ] || continue; for f in \"$d\"/*.desktop; do [ -f \"$f\" ] || continue; case \"$d\" in *xsessions) t=x11;; *) t=wayland;; esac; printf '%s\\t%s\\n' \"$t\" \"$f\"; done; done"]

        stdout: StdioCollector {
            onStreamFinished: {
                const files = String(text).trim().split("\n").filter(l => l.length > 0);
                if (files.length === 0)
                    return;

                readSessions.entries = files;
                readSessions.index = 0;
                readSessions.collected = [];
                readSessions.next();
            }
        }
    }

    // Each entry read in turn rather than all at once. `cat`ting them together would be one
    // process instead of a handful, but then the Name= lines and the Exec= lines arrive in
    // one stream with nothing marking which file each belongs to.
    Process {
        id: readSessions

        property var entries: []
        property int index: 0
        property var collected: []

        property string currentType: ""

        function next() {
            if (readSessions.index >= readSessions.entries.length) {
                root.sessions = readSessions.collected;
                root._restoreLastSession();
                return;
            }

            const parts = readSessions.entries[readSessions.index].split("\t");
            readSessions.currentType = parts[0];
            readSessions.command = ["cat", parts[1]];
            readSessions.running = true;
        }

        stdout: StdioCollector {
            onStreamFinished: {
                const entry = readSessions._parse(String(text), readSessions.currentType);
                if (entry)
                    readSessions.collected = readSessions.collected.concat([entry]);

                readSessions.index++;
                readSessions.next();
            }
        }

        // Only the [Desktop Entry] group, and only the four keys that decide what gets run.
        // A hidden or no-display entry is one the spec says not to offer.
        function _parse(body: string, type: string): var {
            let inGroup = false;
            let name = "";
            let exec = "";
            let desktopNames = "";
            let hidden = false;

            for (const raw of body.split("\n")) {
                const line = raw.trim();

                if (line.startsWith("[")) {
                    inGroup = line === "[Desktop Entry]";
                    continue;
                }
                if (!inGroup || line === "" || line.startsWith("#"))
                    continue;

                const eq = line.indexOf("=");
                if (eq < 0)
                    continue;

                const key = line.slice(0, eq).trim();
                const value = line.slice(eq + 1).trim();

                if (key === "Name")
                    name = value;
                else if (key === "Exec")
                    exec = value;
                else if (key === "DesktopNames")
                    desktopNames = value;
                else if (key === "Hidden" || key === "NoDisplay")
                    hidden = hidden || value.toLowerCase() === "true";
            }

            if (hidden || exec === "")
                return null;

            // Field codes (%f, %U, ...) mean nothing to a session and greetd takes an argv,
            // not a shell string -- so they are dropped rather than passed through.
            const argv = exec.split(/\s+/).filter(a => a !== "" && !/^%[a-zA-Z]$/.test(a));

            const env = ["XDG_SESSION_TYPE=" + type];
            if (desktopNames !== "") {
                env.push("XDG_CURRENT_DESKTOP=" + desktopNames);
                env.push("XDG_SESSION_DESKTOP=" + desktopNames.split(";")[0]);
            }

            return {
                name: name === "" ? argv[0] : name,
                type: type,
                command: argv,
                environment: env
            };
        }
    }

    // ---- remembering the last session -----------------------------------
    // Written next to the greeter's own state rather than into the user's settings: the
    // greeter cannot write to a home directory it cannot read, and which session was picked
    // last is the greeter's business anyway.
    readonly property string _lastSessionFile: Quickshell.statePath("last-session.json")

    function _restoreLastSession() {
        const saved = lastSession.text();
        if (!saved)
            return;

        try {
            const parsed = JSON.parse(saved);
            if (parsed.user)
                root.selectedUser = parsed.user;

            const i = root.sessions.findIndex(s => s.name === parsed.session);
            if (i >= 0)
                root.sessionIndex = i;
        } catch (e) {}
    }

    function rememberSelection() {
        lastSession.setText(JSON.stringify({
            user: root.selectedUser,
            session: root.selectedSession?.name ?? ""
        }));
    }

    FileView {
        id: lastSession

        path: root._lastSessionFile
        blockLoading: true
        printErrors: false
    }
}
