pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config

// The real phone (not the angel's phone of the story, modules/sidebar/Phone*): the «Телефон» window
// (modules/phonelink/PhoneLinkWindow), like Windows' «Связь с телефоном». scripts/phone.py talks to
// kdeconnectd (notifications with replies and buttons, SMS, a call coming in, battery, «find
// my phone») and, once wireless debugging is paired, to adb + scrcpy (the screen, an app as a
// window, the camera as a webcam, the microphone). The phone's notifications and calls already
// come up as our notifications through kdeconnectd; with adb a call gets «Ответить/Сбросить».
// `angelos phonelink`, the launcher's «Телефон», Settings → Account → «Окно телефона».
Singleton {
    id: root

    readonly property bool wanted: Config.ready && Config.system.phoneLink !== false && hasKdc && !Shell.dev
    property bool hasKdc: false
    property bool open: false
    property var device: null
    property var notifications: []
    property var adb: ({})
    property var sessions: []
    property string camDevice: ""
    property bool scrcpy: false
    property var threads: []
    property var thread: null                // {id, messages}
    property var apps: []
    property var call: null                  // {event, number, name} while it rings or talks
    property string log: ""
    readonly property bool linked: !!adb && !!adb.connected

    function show() {
        open = true;
        send({
            "cmd": "refresh"
        });
        Achievements.note("explore", "phonelink");
    }
    function toggle() {
        if (open)
            open = false;
        else
            show();
    }
    function send(c) {
        if (helper.running)
            helper.write(JSON.stringify(c) + "\n");
    }
    function running(key) {
        return sessions.includes(key);
    }

    Process {
        running: true
        command: ["sh", "-c", "command -v kdeconnect-cli"]
        onExited: code => root.hasKdc = code === 0
    }
    Process {
        id: helper
        running: root.wanted
        stdinEnabled: true
        command: ["python3", "-u", Quickshell.shellDir + "/scripts/phone.py"]
        stdout: SplitParser {
            onRead: line => {
                let m;
                try {
                    m = JSON.parse(line);
                } catch (e) {
                    return;
                }
                if (m.kind === "state") {
                    root.device = m.device;
                    root.notifications = m.notifications || [];
                    root.adb = m.adb || {};
                    root.sessions = m.sessions || [];
                    root.camDevice = m.camDevice || "";
                    root.scrcpy = !!m.scrcpy;
                } else if (m.kind === "threads")
                    root.threads = m.threads || [];
                else if (m.kind === "thread") {
                    if (!root.thread || root.thread.id === m.id)
                        root.thread = m;
                } else if (m.kind === "apps")
                    root.apps = m.apps || [];
                else if (m.kind === "call")
                    root.call = m.event === "ringing" || m.event === "talking" ? m : null;
                else if (m.kind === "log")
                    root.log = m.text;
            }
        }
        stderr: StdioCollector {}
        onExited: if (root.wanted)
            again.start()
    }
    Timer {
        id: again
        interval: 8000
        onTriggered: if (root.wanted)
            helper.running = true
    }
    // a call over (or missed): the card goes after a while even if no word comes
    Timer {
        running: !!root.call
        interval: 90000
        onTriggered: root.call = null
    }

    // the phone's camera as a webcam needs a v4l2loopback device: made once, kept for the next boots
    function setupCamera() {
        Quickshell.execDetached(["pkexec", "sh", "-c", "printf 'v4l2loopback\\n' > /etc/modules-load.d/angelos-phonecam.conf && printf 'options v4l2loopback video_nr=42 card_label=\"Phone camera\" exclusive_caps=1\\n' > /etc/modprobe.d/angelos-phonecam.conf && modprobe v4l2loopback video_nr=42 card_label='Phone camera' exclusive_caps=1"]);
        later.restart();
    }
    Timer {
        id: later
        interval: 6000
        onTriggered: root.send({
            "cmd": "refresh"
        })
    }
}
