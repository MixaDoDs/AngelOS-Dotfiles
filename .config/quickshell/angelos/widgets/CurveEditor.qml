pragma ComponentBehavior: Bound

import QtQuick
import qs.config

// An animation's timing to play with (Settings → Desktop 10 → Window animation): ready-made curves,
// the curve itself as a graph with its two handles to drag (cubic-bezier, as niri's `curve
// "cubic-bezier"` and CSS take it), how long it lasts, and a window that keeps doing it beside.
// value: {ms, curve: [x1, y1, x2, y2]}; edited(v) when a pick, a drag or the slider is done.
Item {
    id: root

    property var value: ({
            "ms": 250,
            "curve": [0.1, 0.9, 0.2, 1]
        })
    // what the preview shows: "grow" (a window maximizing and back) or "fly" (into the taskbar)
    property string preview: "grow"
    signal edited(var v)

    readonly property var curve: value && value.curve && value.curve.length === 4 ? value.curve : [0.1, 0.9, 0.2, 1]
    readonly property int ms: value && value.ms > 0 ? value.ms : 250
    // the curve being dragged: shown at once, written when let go
    property var draft: null
    readonly property var shown: draft || curve

    readonly property var presets: [
        {
            "label": "Windows 11",
            "curve": [0.1, 0.9, 0.2, 1]
        },
        {
            "label": I18n.t("Мягко", "Gentle"),
            "curve": [0.33, 1, 0.68, 1]
        },
        {
            "label": I18n.t("Плавно", "Ease"),
            "curve": [0.25, 0.1, 0.25, 1]
        },
        {
            "label": I18n.t("Резко", "Snappy"),
            "curve": [0.16, 1, 0.3, 1]
        },
        {
            "label": I18n.t("С отскоком", "Overshoot"),
            "curve": [0.34, 1.4, 0.64, 1]
        },
        {
            "label": I18n.t("Ровно", "Linear"),
            "curve": [0, 0, 1, 1]
        }
    ]
    function same(a, b) {
        return a && b && a.every((v, i) => Math.abs(v - b[i]) < 0.005);
    }
    function emit(c, ms) {
        edited({
            "ms": Math.round(ms),
            "curve": c.map(v => Math.round(v * 100) / 100)
        });
    }

    // the preview starts over with what changed
    onShownChanged: if (loop.running)
        loop.restart()
    onMsChanged: if (loop.running)
        loop.restart()

    implicitHeight: col.implicitHeight
    width: parent ? parent.width : 480

    Column {
        id: col
        width: parent.width
        spacing: 12

        // the ready-made ones
        Flow {
            width: parent.width
            spacing: 6
            Repeater {
                model: root.presets
                Rectangle {
                    id: chip
                    required property var modelData
                    readonly property bool on: root.same(root.shown, modelData.curve)
                    width: chipText.implicitWidth + 24
                    height: 30
                    radius: 4
                    color: on ? Theme.accent : chipMouse.containsMouse ? Qt.alpha(Theme.text, 0.14) : Qt.alpha(Theme.text, 0.07)
                    border.width: on ? 0 : 1
                    border.color: Qt.alpha(Theme.text, 0.15)
                    PxText {
                        id: chipText
                        anchors.centerIn: parent
                        text: chip.modelData.label
                        color: chip.on ? Theme.inkOn(Theme.accent) : Theme.text
                    }
                    MouseArea {
                        id: chipMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.emit(chip.modelData.curve, root.ms)
                    }
                }
            }
        }

        Row {
            spacing: 20
            // the curve: time across, the way done up; room above and below for a curve that
            // overshoots
            Rectangle {
                id: graph
                readonly property real pad: 12
                readonly property real lo: -0.4
                readonly property real hi: 1.5
                readonly property real gw: width - 2 * pad
                readonly property real gh: height - 2 * pad
                function px(x) {
                    return pad + x * gw;
                }
                function py(y) {
                    return pad + (hi - y) / (hi - lo) * gh;
                }
                width: 200
                height: 200
                radius: 4
                color: Qt.alpha(Theme.text, 0.05)
                border.width: 1
                border.color: Qt.alpha(Theme.text, 0.15)

                Canvas {
                    id: canvas
                    anchors.fill: parent
                    readonly property var c: root.shown
                    readonly property color ink: Theme.text
                    readonly property color accent: Theme.accent
                    onCChanged: requestPaint()
                    onInkChanged: requestPaint()
                    onAccentChanged: requestPaint()
                    onPaint: {
                        const g = getContext("2d");
                        g.reset();
                        const X = graph.px, Y = graph.py;
                        // 0 and 1 of the way
                        g.strokeStyle = Qt.alpha(ink, 0.18);
                        g.lineWidth = 1;
                        for (const y of [0, 1]) {
                            g.beginPath();
                            g.moveTo(X(0), Math.round(Y(y)) + 0.5);
                            g.lineTo(X(1), Math.round(Y(y)) + 0.5);
                            g.stroke();
                        }
                        // the handles' arms
                        g.strokeStyle = Qt.alpha(ink, 0.45);
                        g.beginPath();
                        g.moveTo(X(0), Y(0));
                        g.lineTo(X(c[0]), Y(c[1]));
                        g.moveTo(X(1), Y(1));
                        g.lineTo(X(c[2]), Y(c[3]));
                        g.stroke();
                        // the curve
                        g.strokeStyle = accent;
                        g.lineWidth = 2.5;
                        g.beginPath();
                        g.moveTo(X(0), Y(0));
                        g.bezierCurveTo(X(c[0]), Y(c[1]), X(c[2]), Y(c[3]), X(1), Y(1));
                        g.stroke();
                    }
                }
                // the two handles
                Repeater {
                    model: 2
                    Rectangle {
                        id: knob
                        required property int index
                        readonly property real cx: graph.px(root.shown[index * 2])
                        readonly property real cy: graph.py(root.shown[index * 2 + 1])
                        x: cx - width / 2
                        y: cy - height / 2
                        width: drag.pressed || drag.containsMouse ? 16 : 13
                        height: width
                        radius: width / 2
                        color: Theme.accent
                        border.width: 2
                        border.color: Theme.dark ? "#ffffff" : "#000000"
                        MouseArea {
                            id: drag
                            anchors.fill: parent
                            anchors.margins: -8
                            hoverEnabled: true
                            cursorShape: Qt.SizeAllCursor
                            preventStealing: true
                            onPositionChanged: m => {
                                if (!pressed)
                                    return;
                                const p = mapToItem(graph, m.x, m.y);
                                const x = Math.max(0, Math.min(1, (p.x - graph.pad) / graph.gw));
                                const y = Math.max(graph.lo, Math.min(graph.hi, graph.hi - (p.y - graph.pad) / graph.gh * (graph.hi - graph.lo)));
                                const c = (root.draft || root.curve).slice();
                                c[knob.index * 2] = Math.round(x * 100) / 100;
                                c[knob.index * 2 + 1] = Math.round(y * 100) / 100;
                                root.draft = c;
                            }
                            onReleased: {
                                if (root.draft)
                                    root.emit(root.draft, root.ms);
                                root.draft = null;
                            }
                        }
                    }
                }
            }

            // a window doing it, over and over
            Rectangle {
                id: stage
                width: 260
                height: 200
                radius: 4
                color: Qt.alpha(Theme.text, 0.05)
                border.width: 1
                border.color: Qt.alpha(Theme.text, 0.15)
                clip: true
                // the taskbar, for the flight
                Rectangle {
                    visible: root.preview === "fly"
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: 18
                    color: Qt.alpha(Theme.text, 0.12)
                    Rectangle {
                        id: button
                        x: 70
                        y: 3
                        width: 22
                        height: 12
                        radius: 2
                        color: Qt.alpha(Theme.accent, 0.7)
                    }
                }
                Rectangle {
                    id: mini
                    // 0: small (or in the taskbar), 1: maximized (or in its place)
                    property real p: 0
                    readonly property rect from: root.preview === "fly" ? Qt.rect(button.x + 4, stage.height - 16, 14, 8) : Qt.rect(60, 50, 120, 80)
                    readonly property rect to: root.preview === "fly" ? Qt.rect(60, 40, 140, 90) : Qt.rect(0, 0, stage.width, stage.height - (root.preview === "fly" ? 18 : 0))
                    x: from.x + (to.x - from.x) * p
                    y: from.y + (to.y - from.y) * p
                    width: from.width + (to.width - from.width) * p
                    height: from.height + (to.height - from.height) * p
                    opacity: root.preview === "fly" ? Math.min(1, 0.15 + p * 1.2) : 1
                    radius: 4 * (1 - p)
                    color: Theme.dark ? "#2b2b2b" : "#ffffff"
                    border.width: 1
                    border.color: Theme.accent
                    Rectangle {
                        width: parent.width
                        height: Math.min(parent.height, 14)
                        radius: parent.radius
                        color: Qt.alpha(Theme.accent, 0.35)
                    }
                }
                SequentialAnimation {
                    id: loop
                    running: root.visible && Motion.ms(1) > 0
                    loops: Animation.Infinite
                    PauseAnimation {
                        duration: 450
                    }
                    NumberAnimation {
                        target: mini
                        property: "p"
                        from: 0
                        to: 1
                        duration: root.ms
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: [root.shown[0], root.shown[1], root.shown[2], root.shown[3], 1, 1]
                    }
                    PauseAnimation {
                        duration: 700
                    }
                    NumberAnimation {
                        target: mini
                        property: "p"
                        from: 1
                        to: 0
                        duration: root.ms
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: [root.shown[0], root.shown[1], root.shown[2], root.shown[3], 1, 1]
                    }
                }
            }
        }

        // how long
        Row {
            width: parent.width
            spacing: 12
            PxText {
                id: msLabel
                anchors.verticalCenter: parent.verticalCenter
                text: I18n.t("Длительность", "Duration")
            }
            PxSlider {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(300, parent.width - msLabel.width - 12)
                from: 80
                to: 700
                stepSize: 10
                value: root.ms
                suffix: I18n.t(" мс", " ms")
                live: false
                onReleased: v => root.emit(root.curve, v)
            }
        }
        PxText {
            text: "cubic-bezier(" + root.shown.map(v => v.toFixed(2)).join(", ") + ")"
            color: Theme.textDim
            font.family: Theme.fontMono || font.family
        }
    }
}
