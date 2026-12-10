pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config

// A short tap of Meta opens the Start menu, like on Windows (scripts/meta-tap.py).
// Holding Meta alone shows the shortcut sheet (services/KeySheet) until it is let go;
// using it in a shortcut does neither.
Singleton {
    id: root

    property string status: "off"      // off | starting | ready | noperm | noevdev | error
    // a dev instance next to the live one would open a second menu on every tap
    readonly property bool wanted: Config.ready && (Theme.desktop10 || Config.bar.metaTap || Config.bar.keySheetHold) && (!Shell.dev || Quickshell.env("ANGELOS_DEV_TAP") === "1")

    function coversOutput(w) {
        const s = Shell.screenByName(Niri.focusedOutput);
        const l = Niri.layoutOf(w);
        const size = l ? l.window_size : null;
        return !!s && !!size && size[0] >= s.width && size[1] >= s.height;
    }
    function tap() {
        if (!Theme.desktop10 && !Config.bar.metaTap)
            return;
        if (Shell.locked || Shell.sessionOpen || Shell.clipboardOpen || Idle.active)
            return;
        if (Shell.launcherOpen) {
            Shell.launcherOpen = false;
            return;
        }
        // Desktop 10's search (typed into from Start, or its own): the key closes it, as it
        // closes Start — not Start again
        if (Shell.searchScreen !== "") {
            Shell.closeSearch();
            return;
        }
        if (Shell.startScreen === "" && !Config.bar.metaTapFullscreen && coversOutput(Niri.focusedWindow))
            return;   // games and fullscreen video keep the keyboard
        Shell.toggleStart(Theme.desktop10 ? Niri.focusedOutput : "");
    }

    Process {
        id: daemon
        running: root.wanted
        command: ["python3", "-u", Quickshell.shellDir + "/scripts/meta-tap.py", "--max-ms", String(Config.bar.metaTapMs)]
        onRunningChanged: {
            if (running)
                root.status = "starting";
            else if (root.status === "starting" || root.status === "ready")
                root.status = root.wanted ? "error" : "off";
        }
        stdout: SplitParser {
            onRead: line => {
                if (line === "tap")
                    root.tap();
                else if (line === "down")
                    KeySheet.holdStart();
                else if (line === "spoil" || line === "up")
                    KeySheet.holdEnd();
                else if (["ready", "noperm", "noevdev"].includes(line))
                    root.status = line;
            }
        }
        stderr: StdioCollector {}
        onExited: if (root.wanted && root.status !== "noperm" && root.status !== "noevdev")
            restart.start()
    }
    Timer {
        id: restart
        interval: 5000
        onTriggered: if (root.wanted)
            daemon.running = true
    }
    // new threshold: restart the daemon with it
    Connections {
        target: Config.bar
        function onMetaTapMsChanged() {
            if (daemon.running) {
                daemon.running = false;
                restart.interval = 300;
                restart.start();
            }
        }
    }
}
