pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Pam

// Lock state and authentication. SPEC §4.7.
//
// Password/PIN only: this SKU has no fingerprint reader, so there is no biometric
// path to build, no fallback UI to keep consistent with it, and no second PAM stack
// to configure. That is a simplification worth stating rather than a gap.
//
// The lock *surface* is Modules/Lock/LockWindow.qml, which owns a WlSessionLock --
// the compositor keeps that surface up even if this process dies, which is the
// property that makes a QML lock screen safe to run at all.
Singleton {
    id: root

    property bool locked: false

    // What the surface shows under the field.
    property string message: ""
    property bool messageIsError: false
    property bool authenticating: false

    function _clear() {
        root.message = "";
        root.messageIsError = false;
    }

    function lock() {
        if (root.locked)
            return;
        root._clear();
        root.locked = true;
    }

    // PamContext's conversation is two-step: setting `active` starts the stack, and
    // the stack then *asks* for a password by setting `responseRequired`. Handing
    // the password to start() before PAM has asked for it is the mistake that makes
    // authentication silently never complete, so the password is parked here and
    // handed over when the prompt arrives.
    property string _pending: ""

    function authenticate(password: string) {
        if (root.authenticating)
            return;
        root._clear();
        root.authenticating = true;
        root._pending = password;

        // A fresh conversation per attempt. Reusing one across a failure leaves PAM
        // mid-stack, and the second attempt is then answering the first one's
        // prompt.
        pam.active = false;
        pam.active = true;
    }

    PamContext {
        id: pam

        // The default `login` stack, which is what greetd authenticates against on
        // this machine -- so the password that logs you in unlocks, with no separate
        // pam.d file to keep in sync.
        config: "login"

        onResponseRequiredChanged: {
            if (!pam.responseRequired || !root.authenticating)
                return;
            const answer = root._pending;
            root._pending = "";
            pam.respond(answer);
        }

        onCompleted: result => {
            root.authenticating = false;
            root._pending = "";

            if (result === PamResult.Success) {
                root.locked = false;
                root._clear();
                return;
            }

            root.message = result === PamResult.MaxTries ? "Too many attempts" : "Wrong password";
            root.messageIsError = true;
        }

        onError: err => {
            root.authenticating = false;
            root._pending = "";
            root.message = "Authentication unavailable";
            root.messageIsError = true;
        }

        // Whatever PAM itself has to say. Nothing on this machine sends anything
        // here, but surfacing it beats a lock screen that ignores a prompt and looks
        // broken -- which is the failure mode you only find out about at the worst
        // possible moment.
        onPamMessage: {
            if (pam.message)
                root.message = pam.message;
            root.messageIsError = pam.messageIsError;
        }
    }
}
