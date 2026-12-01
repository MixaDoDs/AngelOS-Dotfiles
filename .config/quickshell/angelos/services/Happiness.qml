pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import "../modules/happiness/engine.js" as RoomState

Singleton {
    id: root

    readonly property string savePath: Config.stateDir + "/happiness.json"
    readonly property var releaseMark: ({number: 7, codename: "Happiness"})
    property string phase: ""
    property string output: ""
    property real zoom: 0
    property real swipeX: 0
    property real swipeY: 0
    property bool invited: false
    property bool introduced: false
    property bool resumePending: false
    property string savedOutput: ""
    readonly property bool directing: phase === "approach" || phase === "armed" || phase === "depart"
    readonly property bool playing: phase === "room"
    readonly property var screen: output ? Shell.screenByName(output) : null
    readonly property bool eligible: Angel.present && !Angel.demon && !Angel.streamer && !Angel.transition
                                     && !Shell.hiddenScreen(Angel.screenName) && !StreamMode.onStream(Angel.screenName)
                                     && !Novel.line && !Novel.noteOpen
    readonly property bool available: !!screen && !StreamMode.onStream(output)
    readonly property bool safe: available && !Shell.locked && !Shell.setupLocked
    readonly property string resumeOutput: {
        if (!Config.ready || Shell.desktopHeld || Shell.locked || Shell.setupLocked)
            return "";
        const allowed = Shell.screens.filter(s => !StreamMode.onStream(s.name));
        return (allowed.find(s => s.name === savedOutput)
            || allowed.find(s => s.name === Angel.screenName)
            || allowed.find(s => s.name === Niri.focusedOutput)
            || allowed[0])?.name ?? "";
    }
    signal leaving(bool keepRoom)

    onResumeOutputChanged: Qt.callLater(resumeRoom)
    onResumePendingChanged: if (resumePending) Qt.callLater(resumeRoom)

    function resumeRoom() {
        if (!resumePending || phase || !resumeOutput)
            return;
        output = resumeOutput;
        phase = "room";
        resumePending = false;
    }

    FileView {
        id: stored
        path: root.savePath
        printErrors: false
        onLoaded: {
            const desk = RoomState.desktopSession(text());
            root.introduced = desk.introduced;
            root.savedOutput = desk.output;
            root.resumePending = desk.active;
        }
    }

    Timer {
        interval: 8000
        running: root.eligible && !root.invited && !root.introduced && !root.phase
                 && !Angel.talking && !Angel.menuOpen && !Novel.wantsClick
        onTriggered: root.invite()
    }

    function invite(): bool {
        if (!eligible || phase || resumePending) return false;
        invited = true;
        Angel.say(I18n.t("Привет. Ты свободен?", "Hey. Are you free?"), {
            "label": I18n.t("Слушаю", "I'm listening"),
            "icon": "chat",
            "run": () => root.approach()
        }, -1, false, true);
        return true;
    }

    function approach(): bool {
        if (!eligible || phase) return false;
        Angel.hush();
        Angel.perchedOn = -1;
        output = Angel.screenName;
        phase = "approach";
        approachAnim.restart();
        return true;
    }

    function release(dx: real, dy: real, displayX: real, displayY: real): bool {
        if (phase !== "armed" || dx < Math.max(70, Theme.u * 34) || dx < 1.65 * Math.abs(dy)) return false;
        swipeX = displayX;
        swipeY = displayY;
        phase = "depart";
        Angel.hush();
        departAnim.restart();
        return true;
    }

    function leave(keepRoom) {
        if (playing) leaving(!!keepRoom);
        const clearDialogue = directing;
        approachAnim.stop();
        departAnim.stop();
        phase = "";
        if (clearDialogue) Angel.hush();
        output = "";
        zoom = 0;
        swipeX = swipeY = 0;
        resumePending = !!keepRoom;
    }

    readonly property bool dialogueUsable: eligible && Angel.screenName === output
    onDialogueUsableChanged: if (directing && !dialogueUsable) leave()
    onAvailableChanged: if (playing && !available) leave(true)

    Connections {
        target: Angel
        function onTalkingChanged() {
            if (Angel.talking) return;
            if (root.phase === "armed") root.leave();
        }
    }

    NumberAnimation {
        id: approachAnim
        target: root; property: "zoom"; to: 1; duration: Motion.ms(760)
        easing.type: Easing.InOutQuint
        onFinished: {
            root.phase = "armed";
            Angel.say(root.introduced
                ? I18n.t("Хочешь вернуться? Смахни меня вправо. Продолжишь с того же места.",
                         "Ready to go back? Swipe me right to pick up where you left off.")
                : I18n.t("Слушай… Если мы уже достаточно близки, думаю, ты готов это увидеть. Смахни меня вправо.",
                         "Listen… If we're close enough, I think you're ready to see this. Swipe me right."),
                null, -1, false, true);
        }
    }
    NumberAnimation {
        id: departAnim
        target: root; property: "swipeX"; to: root.screen ? root.screen.width / 2 : 300
        duration: Motion.ms(240)
        easing.type: Easing.InCubic
        onFinished: {
            if (!root.safe) { root.leave(); return; }
            root.introduced = true;
            root.phase = "room";
            root.zoom = 0;
        }
    }
}
