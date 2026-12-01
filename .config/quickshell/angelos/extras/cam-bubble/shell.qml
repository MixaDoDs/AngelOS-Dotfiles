//@ pragma UseQApplication
import QtQuick
import QtQuick.Effects
import QtMultimedia
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// The webcam's bubble over a screen recording (services/Capture starts it while one runs and
// Settings → Screenshots and recording → «Webcam in the recording» is on). A quickshell process
// of its own: the camera (QtMultimedia, FFmpeg) never lives in the shell — a driver that hangs
// or crashes takes only this down. It sits on the overlay layer inside the recorded region, so
// the recorder sees it; it never takes the keyboard.
//   the shell → $ANGELOS_CAM_CTL (JSON, watched): {screen, x, y, w, h: the region on that
//               screen, shape: circle | square | wide, mirror, device: an id or ""}
//   this     → $ANGELOS_CAM_STATE (JSON): {fx, fy: where in the region, 0..1, size: px}
// A drag moves it (it stays inside the region), the wheel sizes it.
ShellRoot {
    id: root

    readonly property string ctlPath: Quickshell.env("ANGELOS_CAM_CTL") || ""
    readonly property string statePath: Quickshell.env("ANGELOS_CAM_STATE") || ""
    property var ctl: null
    property real fx: 1
    property real fy: 1
    property real size: 220
    property bool stateRead: false

    FileView {
        path: root.ctlPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                root.ctl = JSON.parse(text());
            } catch (e) {}
        }
    }
    FileView {
        id: state
        path: root.statePath
        printErrors: false
        onLoaded: {
            try {
                const s = JSON.parse(text());
                root.fx = Math.max(0, Math.min(1, Number(s.fx)));
                root.fy = Math.max(0, Math.min(1, Number(s.fy)));
                root.size = Math.max(80, Math.min(720, Number(s.size) || 220));
            } catch (e) {}
            root.stateRead = true;
        }
        onLoadFailed: root.stateRead = true
    }
    function keep() {
        state.setText(JSON.stringify({
            "fx": Math.round(fx * 1000) / 1000,
            "fy": Math.round(fy * 1000) / 1000,
            "size": Math.round(size)
        }));
    }

    MediaDevices {
        id: devices
    }
    readonly property var device: {
        const want = ctl ? ctl.device || "" : "";
        const list = devices.videoInputs;
        for (let i = 0; i < list.length; i++)
            if (want && String(list[i].id) === want)
                return list[i];
        return devices.defaultVideoInput;
    }
    CaptureSession {
        camera: Camera {
            id: camera
            active: !!root.ctl && bubble.visible
            cameraDevice: root.device
            // the smallest format that still fills the bubble: less work for the camera and us
            Component.onCompleted: pickFormat()
            onCameraDeviceChanged: pickFormat()
            function pickFormat() {
                const fmts = cameraDevice.videoFormats || [];
                let best = null;
                for (let i = 0; i < fmts.length; i++) {
                    const f = fmts[i], r = f.resolution;
                    if (r.height >= 480 && r.height <= 720 && (!best || r.height < best.resolution.height || (r.height === best.resolution.height && f.maxFrameRate > best.maxFrameRate)))
                        best = f;
                }
                if (best)
                    cameraFormat = best;
            }
        }
        videoOutput: video
    }

    PanelWindow {
        id: bubble
        readonly property var c: root.ctl
        readonly property string shape: c ? c.shape || "circle" : "circle"
        readonly property real aspect: shape === "wide" ? 9 / 16 : 1
        readonly property int m: 12            // its distance from the region's edges
        readonly property real bw: Math.min(root.size, c ? c.w - m * 2 : root.size)
        readonly property real bh: Math.min(bw * aspect, c ? c.h - m * 2 : bw)
        readonly property real freeW: c ? Math.max(0, c.w - bw - m * 2) : 0
        readonly property real freeH: c ? Math.max(0, c.h - bh - m * 2) : 0

        screen: {
            const want = c ? c.screen : "";
            for (const s of Quickshell.screens)
                if (s.name === want)
                    return s;
            return Quickshell.screens[0];
        }
        visible: !!c && root.stateRead && c.w > 120 && c.h > 120
        anchors {
            top: true
            left: true
        }
        margins {
            left: c ? Math.round(c.x + m + root.fx * freeW) : 0
            top: c ? Math.round(c.y + m + root.fy * freeH) : 0
        }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.namespace: "angelos-cam-bubble"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        implicitWidth: Math.max(1, Math.round(bw))
        implicitHeight: Math.max(1, Math.round(bh))

        Item {
            id: face
            anchors.fill: parent
            layer.enabled: true
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: maskShape
                maskThresholdMin: 0.5
                maskSpreadAtMin: 0.5
            }
            Rectangle {
                anchors.fill: parent
                color: "#111111"
            }
            VideoOutput {
                id: video
                anchors.fill: parent
                fillMode: VideoOutput.PreserveAspectCrop
                transform: Scale {
                    origin.x: video.width / 2
                    xScale: bubble.c && bubble.c.mirror === false ? 1 : -1
                }
            }
        }
        Item {
            id: maskShape
            anchors.fill: parent
            visible: false
            layer.enabled: true
            Rectangle {
                anchors.fill: parent
                radius: bubble.shape === "circle" ? width / 2 : Math.min(width, height) * 0.12
                color: "black"
            }
        }
        // a thin outline, so it reads over any picture
        Rectangle {
            anchors.fill: parent
            radius: bubble.shape === "circle" ? width / 2 : Math.min(width, height) * 0.12
            color: "transparent"
            border.width: 3
            border.color: Qt.rgba(1, 1, 1, 0.85)
        }

        DragHandler {
            id: drag
            target: null
            property real ox: 0
            property real oy: 0
            onActiveChanged: {
                if (active) {
                    ox = root.fx * bubble.freeW;
                    oy = root.fy * bubble.freeH;
                } else
                    root.keep();
            }
            onTranslationChanged: if (active) {
                if (bubble.freeW > 0)
                    root.fx = Math.max(0, Math.min(1, (ox + translation.x) / bubble.freeW));
                if (bubble.freeH > 0)
                    root.fy = Math.max(0, Math.min(1, (oy + translation.y) / bubble.freeH));
            }
        }
        WheelHandler {
            acceptedDevices: PointerDevice.AllDevices
            onWheel: e => {
                root.size = Math.max(80, Math.min(720, root.size * Math.pow(1.08, e.angleDelta.y / 120)));
                keepLater.restart();
            }
        }
        HoverHandler {
            cursorShape: drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        }
        // the shell's RightClickGuard (no angelOS modules in this process): Qt 6.11
        // segfaults on a right press on a window's very first pixel with nothing focused
        MouseArea {
            z: -1
            width: 1
            height: 1
            acceptedButtons: Qt.RightButton
        }
        Timer {
            id: keepLater
            interval: 400
            onTriggered: root.keep()
        }
    }
}
