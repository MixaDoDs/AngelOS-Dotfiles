pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config

// The keyring's and GPG's password questions in angelOS's own window
// (modules/polkit/AskPassDialog, beside the polkit one), not gcr-prompter's or pinentry's:
// scripts/askpass.py owns org.gnome.keyring.SystemPrompter while the shell runs and listens on
// $XDG_RUNTIME_DIR/angelos/askpass.sock for bin/angelos-pinentry. Without the shell (or with
// this off) the system's own dialogs ask, as before. Settings → Security.
Singleton {
    id: root

    // a dev copy beside the live one would take the keyring's questions away from it
    readonly property bool wanted: Config.ready && Config.system.askpass !== false && !Shell.dev
    property var queue: []                   // questions, the first one shown
    readonly property var current: queue.length ? queue[0] : null
    property string status: "off"            // off | ready | error

    onWantedChanged: if (Config.ready && !Shell.dev)
        Quickshell.execDetached(["python3", Quickshell.shellDir + "/scripts/askpass.py", "gpg-conf", wanted ? "on" : "off"])

    function answer(ok, secret, choice) {
        const q = current;
        if (!q)
            return;
        helper.write(JSON.stringify({
            "id": q.id,
            "ok": !!ok,
            "secret": ok ? String(secret || "") : "",
            "choice": !!choice
        }) + "\n");
        queue = queue.slice(1);
    }

    Process {
        id: helper
        running: root.wanted
        stdinEnabled: true
        command: ["python3", "-u", Quickshell.shellDir + "/scripts/askpass.py"]
        onRunningChanged: if (!running) {
            root.queue = [];
            root.status = root.wanted ? "error" : "off";
        }
        stdout: SplitParser {
            onRead: line => {
                let q;
                try {
                    q = JSON.parse(line);
                } catch (e) {
                    return;
                }
                if (q.kind === "ready")
                    root.status = "ready";
                else if (q.kind === "close")
                    root.queue = root.queue.filter(x => x.id !== q.id);
                else
                    root.queue = root.queue.concat([q]);
            }
        }
        stderr: StdioCollector {}
        onExited: if (root.wanted)
            again.start()
    }
    Timer {
        id: again
        interval: 5000
        onTriggered: if (root.wanted)
            helper.running = true
    }
}
