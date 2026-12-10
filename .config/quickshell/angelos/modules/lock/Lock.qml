pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam
import qs.config
import qs.services
import qs.widgets

// ext-session-lock screen with PAM auth, plus a preview that shows the same
// screen in an ordinary overlay (no session lock, password is not checked).
Scope {
    id: root

    property string status: ""
    property bool busy: pam.active || unlocking
    property int fails: 0
    property string buffer: ""
    property bool unlocking: false         // PAM said yes; the goodbye animation plays
    property real lockedAt: 0
    property bool caps: false
    readonly property bool previewing: Shell.lockPreview && !Shell.locked
    readonly property bool shown: Shell.locked || previewing
    // Settings → Lock → Look; the unlock picked there ("auto": the look's own)
    readonly property string look: Config.lock.style === "heaven" || Config.lock.style === "2004" ? Config.lock.style : "ngo"
    readonly property var fxStyles: ["heart", "pixels", "crt", "gate", "glitch"]
    readonly property string fx: !Config.lock.reactions || Config.lock.unlockFx === "none" ? "none" : fxStyles.includes(Config.lock.unlockFx) ? Config.lock.unlockFx : look === "heaven" ? "gate" : look === "2004" ? "pixels" : "heart"

    signal shake
    signal success
    signal typed(int length, bool added)
    signal demo(string text)               // the preview types this in by itself
    signal captureNow                      // every screen: a picture of yourself, please
    // a key typed on a screen without the password box: the box takes it (the main screen's)
    signal relayKey(string text, int key)

    // where the password box is: the main screen (Settings → Monitor; people did not see where
    // to type when it followed niri's focus, which goes where the pointer is), or niri's focus
    function passwordScreen(list) {
        const names = list.map(s => s.name);
        if (names.length <= 1)
            return names[0] || "";
        if (Config.lock.passwordOn !== "focus" && names.includes(Shell.primaryName))
            return Shell.primaryName;
        const f = Shell.focusedScreen;
        return f && names.includes(f.name) ? f.name : names[0];
    }
    readonly property string lockMain: passwordScreen(Quickshell.screens)
    readonly property string shownMain: passwordScreen(Shell.screens)

    function submit(pw) {
        if (busy)
            return;
        if (previewing) {
            // preview only: nothing is checked, an empty field shows the failure
            if (pw === "")
                fail();
            else
                succeed();
            return;
        }
        buffer = pw;
        status = I18n.t("проверяю…", "Checking…");
        pam.start();
    }
    function fail() {
        fails++;
        status = fails > 2 ? I18n.t("ну пожааалуйста, вспомни пароль…", "Try your password again…") : I18n.t("неправильный пароль ✕", "Incorrect password ✕");
        shake();
    }

    // ---- the unlock ----
    // 1. the lock plays its own part (a sticker, the gate swinging open)
    // 2. every screen grabs a picture of itself
    // 3. an overlay over the desktop puts those pictures up (still under the lock)
    // 4. the lock goes; the overlay plays the pictures away (UnlockReveal)
    property var shots: ({})               // screen name -> grab result
    property var origins: ({})             // screen name -> where the heart grows from
    property bool revealing: false         // the overlay is up
    property bool revealGo: false          // …and playing
    // a look that plays something longer at the unlock (the stream's highlights, heaven's
    // prayer) asks for the time from its success handler; any key or click hurries it
    property int hold: 0
    // what this unlock brought (both looks show it): the day's login reward (LockStream.claim)
    // and the prayer (HeavenStars.pull) — the preview prays for show, nothing counted
    property var claimed: null
    property var wished: null
    function succeed() {
        status = "";
        unlocking = true;
        hold = 0;
        claimed = null;
        wished = null;
        if (Config.lock.reactions && !Motion.still) {
            if (!previewing && Config.lock.dailyReward)
                claimed = LockStream.claim();
            if (previewing ? Config.lock.wish : HeavenStars.canWish && HeavenStars.payWish(true))
                wished = HeavenStars.pull(previewing);
            // the lock only teases the rarity (the falling star's colour): the prize itself
            // opens in the chest on the desktop (services/Chests)
            if (wished && !previewing)
                Chests.fromLock(wished);
        }
        success();
        if (!previewing)
            HeavenStars.unlocked(fails);
        if (fx === "none" && hold === 0) {
            leave();
            return;
        }
        ownPart.interval = Motion.still ? 0 : Math.max(hold, look === "heaven" ? 700 : fx === "crt" ? 650 : 420);
        ownPart.restart();
    }
    function hurry() {
        if (ownPart.running) {
            ownPart.stop();
            ownPartDone();
        }
    }
    function ownPartDone() {
        if (fx === "none") {
            leave();
            return;
        }
        shots = {};
        origins = {};
        captureNow();
        captureWait.restart();
    }
    function captured(name, result, origin) {
        if (!unlocking || revealing)
            return;
        const s = Object.assign({}, shots);
        s[name] = result;
        shots = s;
        const o = Object.assign({}, origins);
        o[name] = origin;
        origins = o;
        if (Object.keys(s).length >= (previewing ? Shell.screens.length : Quickshell.screens.length))
            startReveal();
    }
    function startReveal() {
        if (!unlocking || revealing)
            return;
        captureWait.stop();
        revealing = true;
        revealUp.restart();
    }
    function leave() {
        unlocking = false;
        if (previewing)
            Shell.lockPreview = false;
        else
            Shell.locked = false;
    }
    Timer {
        id: ownPart
        onTriggered: root.ownPartDone()
    }
    // a screen that does not answer is covered by plain colour
    Timer {
        id: captureWait
        interval: 800
        onTriggered: root.startReveal()
    }
    // the overlay maps and shows its pictures before the lock lets go
    Timer {
        id: revealUp
        interval: 180
        onTriggered: {
            root.leave();
            root.revealGo = true;
            revealEnd.restart();
        }
    }
    Timer {
        id: revealEnd
        interval: 1400
        onTriggered: {
            root.revealGo = false;
            root.revealing = false;
            root.shots = {};
            root.origins = {};
        }
    }

    // heaven's stars count the minutes at the computer from the start, not from the first lock
    readonly property bool starsReady: HeavenStars.loaded
    Component.onCompleted: Shell.lockPreviewTry = text => {
        if (!root.previewing)
            return;
        root.demo(text);
    }
    Connections {
        target: Shell
        function onLockedChanged() {
            if (Shell.locked) {
                root.lockedAt = Date.now();
                root.status = "";
                root.fails = 0;
                root.unlocking = false;
                root.revealing = false;
                root.revealGo = false;
                Shell.lockPreview = false;
            }
        }
        function onLockPreviewChanged() {
            if (Shell.lockPreview) {
                root.lockedAt = Date.now();
                root.status = "";
                root.fails = 0;
                root.unlocking = false;
                if (Shell.lockPreviewDemo !== "")
                    demoSoon.restart();
            }
        }
    }
    // Settings → Lock → Show the unlock: the preview types the word in by itself
    Timer {
        id: demoSoon
        interval: 1600
        onTriggered: {
            const text = Shell.lockPreviewDemo;
            Shell.lockPreviewDemo = "";
            if (root.previewing && text !== "")
                root.demo(text);
        }
    }

    PamContext {
        id: pam
        configDirectory: Quickshell.shellDir + "/pam"
        config: "angelos-lock"
        onResponseRequiredChanged: {
            if (responseRequired) {
                respond(root.buffer);
                root.buffer = "";
            }
        }
        onCompleted: result => {
            root.buffer = "";
            if (result === PamResult.Success)
                root.succeed();
            else
                root.fail();
        }
        onError: e => {
            root.buffer = "";
            root.status = I18n.t("ошибка PAM: ", "PAM error: ") + e;
        }
    }

    // ---- the finger (fprintd, Settings → Lock): a PAM conversation of its own beside the
    // password's; a finger on the reader unlocks as the password does. Tried again after each
    // round of misses or its timeout, for as long as the lock is up ----
    readonly property bool fingerOn: Shell.locked && !unlocking && !previewing && Config.laptop.fingerprint && Laptop.fprintEnrolled > 0
    property string fingerStatus: ""
    onFingerOnChanged: {
        if (fingerOn)
            finger.start();
        else if (finger.active)
            finger.abort();
    }
    PamContext {
        id: finger
        configDirectory: Quickshell.shellDir + "/pam"
        config: "angelos-fprint"
        onMessageChanged: if (message)
            root.fingerStatus = message
        onCompleted: result => {
            if (result === PamResult.Success && root.fingerOn) {
                root.fingerStatus = "";
                root.succeed();
            } else {
                root.fingerStatus = I18n.t("палец не узнан", "finger not recognised");
                fingerAgain.restart();
            }
        }
        onError: e => fingerAgain.restart()
    }
    Timer {
        id: fingerAgain
        interval: 2500
        onTriggered: if (root.fingerOn && !finger.active)
            finger.start()
    }

    // Caps Lock from the keyboard LEDs (a lock screen has no other way to know)
    Process {
        running: root.shown && Config.lock.indicators
        command: ["sh", "-c", "while :; do cat /sys/class/leds/*::capslock/brightness 2>/dev/null | tr -d '\\n'; echo; sleep 0.3; done"]
        stdout: SplitParser {
            onRead: line => root.caps = /[1-9]/.test(line)
        }
    }

    // ---- lock before sleep, and on `loginctl lock-session` ----
    // logind waits for a "delay" inhibitor before suspending, so the lock surface
    // is up and confirmed by niri before the machine sleeps; waking up never
    // shows the desktop. The inhibitor is released once the lock is secure and
    // taken again after resume.
    readonly property bool sleepLock: Config.lock.onSleep && !Shell.dev
    property bool sleeping: false
    // logind object path of this session (sd_bus_path_encode: "3" -> "_33")
    readonly property string sessionPath: {
        const id = Quickshell.env("XDG_SESSION_ID") || "";
        if (!id)
            return "";
        let out = "";
        for (let i = 0; i < id.length; i++) {
            const c = id[i];
            if (/[A-Za-z0-9]/.test(c) && !(i === 0 && /[0-9]/.test(c)))
                out += c;
            else
                out += "_" + ("0" + c.charCodeAt(0).toString(16)).slice(-2);
        }
        return "/org/freedesktop/login1/session/" + out;
    }
    // if the lock cannot come up, sleep must still happen (logind waits at most
    // InhibitDelayMaxSec anyway); this lets go a little earlier
    property bool sleepTimedOut: false
    onSleepingChanged: {
        sleepTimedOut = false;
        if (sleeping)
            sleepGrace.restart();
    }
    Timer {
        id: sleepGrace
        interval: 4000
        onTriggered: root.sleepTimedOut = true
    }
    Process {
        id: inhibitor
        // held while awake; let go once the lock is confirmed (or after 4 s)
        running: root.sleepLock && !(root.sleeping && (lock.secure || root.sleepTimedOut))
        stdinEnabled: true           // `cat` exits with the pipe, so nothing is left behind
        command: ["systemd-inhibit", "--what=sleep", "--mode=delay", "--who=angelOS", "--why=Lock the screen before sleep", "cat"]
    }
    Process {
        id: logind
        // Shell.resumed also drives services when automatic locking is disabled.
        running: !Shell.dev
        // setpriv: gdbus goes with the shell, even on its SIGKILL (stand restarts left dozens behind)
        command: ["setpriv", "--pdeathsig", "TERM", "gdbus", "monitor", "--system", "--dest", "org.freedesktop.login1"]
        stdout: SplitParser {
            onRead: line => {
                const sleep = line.match(/\.Manager\.PrepareForSleep \((true|false)/);
                if (sleep) {
                    if (sleep[1] === "true") {
                        if (root.sleepLock) {
                            root.sleeping = true;
                            Shell.asleep = true;
                            Shell.lock();
                        }
                    } else {
                        root.sleeping = false;
                        Shell.asleep = false;
                        Shell.resumed();
                        // in case the lock could not come up before sleeping
                        if (root.sleepLock && !Shell.locked)
                            Shell.lock();
                    }
                } else if (root.sleepLock && root.sessionPath && line.startsWith(root.sessionPath + ":") && /\.Session\.Lock \(\)/.test(line)) {
                    Shell.lock();
                }
            }
        }
        onExited: if (!Shell.dev)
            logindRestart.start()
    }
    Timer {
        id: logindRestart
        interval: 2000
        onTriggered: logind.running = !Shell.dev
    }

    // idle auto-lock (on battery: Settings → Battery's own, services/Power)
    IdleWatch {
        enabled: Power.lockMinutes > 0
        timeout: Math.max(1, Power.lockMinutes) * 60
        respectInhibitors: true
        onIsIdleChanged: if (isIdle)
            Shell.lock()
    }

    WlSessionLock {
        id: lock
        locked: Shell.locked

        WlSessionLockSurface {
            id: surface
            // going to sleep (Start → Sleep's black, or logind's PrepareForSleep): the lock comes
            // up black over the black, so the last thing on screen is the CRT's dot, not a flash
            // of the lock screen; it shows on waking
            // (a waking logind never told about: the mouse moved over it shows the lock anyway)
            readonly property bool dark: (Shell.sleepFx || root.sleeping) && !stirred
            property bool stirred: false
            Connections {
                target: root
                function onSleepingChanged() {
                    surface.stirred = false;
                }
            }
            color: dark ? "#000000" : Theme.desk
            MouseArea {
                anchors.fill: parent
                enabled: surface.dark
                hoverEnabled: true
                cursorShape: Qt.BlankCursor
                property point at: Qt.point(-1, -1)
                onPositionChanged: m => {
                    if (at.x >= 0 && Math.abs(m.x - at.x) + Math.abs(m.y - at.y) > 24)
                        surface.stirred = true;
                    else if (at.x < 0)
                        at = Qt.point(m.x, m.y);
                }
            }

            LockScreen {
                visible: !surface.dark
                anchors.fill: parent
                screenName: surface.screen ? surface.screen.name : ""
                primary: !!surface.screen && surface.screen.name === root.lockMain
                lockScope: root
            }

            RightClickGuard {}
        }
    }

    // preview: Settings → Lock screen, or `angelos lockPreview`
    Variants {
        model: root.previewing ? Shell.screens : []
        PanelWindow {
            id: previewWin
            required property var modelData
            screen: modelData
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            exclusionMode: ExclusionMode.Ignore
            color: Theme.desk
            WlrLayershell.namespace: "angelos-lock-preview"
            WlrLayershell.layer: WlrLayer.Overlay
            // takes input: the lock screen
            WlrLayershell.keyboardFocus: Shell.dev ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive

            LockScreen {
                anchors.fill: parent
                screenName: previewWin.modelData.name
                primary: previewWin.modelData.name === root.shownMain
                lockScope: root
                preview: true
            }

            RightClickGuard {}
        }
    }

    // the unlock's second half, over the desktop (input passes through)
    Variants {
        model: root.revealing ? Shell.screens : []
        PanelWindow {
            id: revealWin
            required property var modelData
            screen: modelData
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            mask: Region {}
            WlrLayershell.namespace: "angelos-unlock"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            UnlockReveal {
                anchors.fill: parent
                readonly property var grab: root.shots[revealWin.modelData.name] || null
                shot: grab ? grab.url : ""
                style: root.fx
                origin: root.origins[revealWin.modelData.name] || Qt.point(0.5, 0.5)
                primary: revealWin.modelData.name === (root.previewing ? root.shownMain : root.lockMain)
                go: root.revealGo
            }

            RightClickGuard {}
        }
    }
}
