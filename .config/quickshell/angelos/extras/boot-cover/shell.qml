import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "HaloCat.js" as Cat

// The cover while the shell comes up (`angelos cover`, launched by the service: a
// restart, a crash, the login): the desktop half-built — no bar, bare wallpaper, windows popping
// in — is never seen, on the stream either. A quickshell of its own, small and quick to start;
// `angelos cover` runs it from a copy in the runtime dir with the Halo's RunCat cat
// (modules/halo/HaloCat.js) beside it. It goes when the new shell is ready (it touches
// $ANGELOS_COVER_READY), on a click, or after 45 s whatever happens. The look (colours, font,
// the words) is the last shell's, from $ANGELOS_COVER_LOOK; the login's Y2K show
// (modules/y2k/BootScreen) comes up over it.
ShellRoot {
    id: root

    property var look: ({})
    property var message: ({})
    property bool ready: false
    property bool leaving: false
    readonly property color bg: look.bg || "#17111f"
    readonly property color ink: look.text || "#f1e6ff"
    readonly property color accent: look.accent || "#ff6ec7"

    FileView {
        path: Quickshell.env("ANGELOS_COVER_LOOK") || ""
        blockLoading: true
        printErrors: false
        onLoaded: {
            try {
                root.look = JSON.parse(text());
            } catch (e) {}
        }
    }
    FileView {
        path: Quickshell.env("ANGELOS_COVER_MESSAGE") || ""
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const next = JSON.parse(text());
                if (next.recovery && root.leaving && !root.message.recovery) {
                    bye.stop();
                    root.leaving = false;
                }
                root.message = next;
            } catch (e) {}
        }
    }
    FileView {
        path: Quickshell.env("ANGELOS_COVER_READY") || ""
        watchChanges: true
        printErrors: false
        onFileChanged: {
            root.ready = false;
            readTime.stop();
            reload();
        }
        onLoaded: {
            root.ready = true;
            if (root.message.recovery)
                readTime.restart();
            else
                root.leave();
        }
    }
    function leave() {
        if (!leaving) {
            leaving = true;
            bye.start();
        }
    }
    Timer {
        interval: 45000
        running: true
        onTriggered: root.leave()
    }
    Timer {
        id: readTime
        interval: 3800
        onTriggered: root.leave()
    }
    Timer {
        id: bye
        interval: 320
        onTriggered: Qt.quit()
    }

    Variants {
        model: {
            const names = (Quickshell.env("ANGELOS_SCREENS") || "").split(",").filter(Boolean);
            return names.length ? Quickshell.screens.filter(screen => names.includes(screen.name)) : Quickshell.screens;
        }
        PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            exclusionMode: ExclusionMode.Ignore
            // takes input: a cover — a click on it sends it away (no clicks into a half-built desktop)
            WlrLayershell.namespace: "angelos-boot-cover"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            color: "transparent"

            Rectangle {
                id: face
                anchors.fill: parent
                color: root.bg
                opacity: root.leaving ? 0 : 1
                Behavior on opacity {
                    NumberAnimation {
                        duration: 300
                    }
                }
                // the cat runs in place, frame after frame, as on the Halo
                Canvas {
                    id: cat
                    readonly property int px: Math.max(3, Math.round(Math.min(win.width, win.height) / 180))
                    property int frame: 0
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: -px * 6
                    width: 20 * px
                    height: 12 * px
                    onFrameChanged: requestPaint()
                    onPaint: {
                        const g = getContext("2d");
                        g.reset();
                        g.fillStyle = root.ink;
                        const rows = Cat.run[frame % Cat.run.length];
                        for (let y = 0; y < rows.length; y++)
                            for (let x = 0; x < rows[y].length; x++)
                                if (rows[y][x] === "#")
                                    g.fillRect(x * px, y * px, px, px);
                    }
                    Timer {
                        interval: 90
                        repeat: true
                        running: !root.leaving && !root.message.recovery
                        onTriggered: cat.frame++
                    }
                }
                // the ground running under it
                Row {
                    id: ground
                    anchors.top: cat.bottom
                    anchors.topMargin: cat.px
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: cat.px * 2
                    property int shift: 0
                    Repeater {
                        model: 9
                        Rectangle {
                            required property int index
                            width: cat.px * 2
                            height: cat.px
                            color: root.accent
                            opacity: ((index + ground.shift) % 3) === 0 ? 1 : 0.35
                        }
                    }
                    Timer {
                        interval: 140
                        repeat: true
                        running: !root.leaving && !root.message.recovery
                        onTriggered: ground.shift = (ground.shift + 2) % 3
                    }
                }
                Column {
                    anchors.top: ground.bottom
                    anchors.topMargin: cat.px * 4
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(face.width - 32, 720)
                    spacing: cat.px * 2
                    Text {
                        width: parent.width
                        textFormat: Text.PlainText
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        color: root.ink
                        font.family: root.look.font || "monospace"
                        font.pixelSize: Math.max(13, cat.px * 4)
                        text: root.message.label || root.look.label || "angelOS…"
                    }
                    Text {
                        width: parent.width
                        visible: !!text
                        textFormat: Text.PlainText
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        color: root.ink
                        opacity: 0.88
                        font.family: root.look.font || "monospace"
                        font.pixelSize: Math.max(12, cat.px * 3)
                        text: (root.ready ? root.message.readyDetail : root.message.detail) || ""
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.leave()
                }
            }
            // the shell's RightClickGuard (no angelOS modules in this process): Qt 6.11
            // segfaults on a right press on a window's very first pixel with nothing focused
            MouseArea {
                z: -1
                width: 1
                height: 1
                acceptedButtons: Qt.RightButton
            }
        }
    }
}
