pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.services
import qs.widgets

// The pinned screenshots (services/ShotPins): each one a little window on the overlay layer of
// its screen, over every window and on every desk, never taking the keyboard. A drag moves it,
// the wheel sizes it (Shift: finer), the right button has its menu, × on hover closes it.
Scope {
    Variants {
        // by id: a pin moved or sized keeps its window
        model: ShotPins.pins.map(p => p.id)

        PanelWindow {
            id: win
            required property string modelData
            readonly property var entry: ShotPins.pins.find(p => p.id === modelData) || null
            readonly property int u: Theme.u
            readonly property int m: u * 3          // room for the frame's shadow
            readonly property real aspect: pic.implicitWidth > 0 ? pic.implicitHeight / pic.implicitWidth : 0.5625
            readonly property int minW: u * 30
            readonly property int maxW: screen ? screen.width - m * 2 : 1920

            // where it is now (a drag or the wheel moves these; the pin keeps them once done)
            property real px: 0
            property real py: 0
            property real pw: 0
            property bool placed: false

            screen: Shell.screenByName(entry ? entry.screen : "") || Shell.focusedScreen
            anchors {
                top: true
                left: true
            }
            margins {
                top: Math.round(py)
                left: Math.round(px)
            }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "angelos-shot-pin"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            implicitWidth: Math.round(pw) + m * 2
            implicitHeight: Math.round(pw * aspect) + m * 2
            visible: placed

            // the first time: a third of the screen at most, in its middle; after: where it was
            function settle() {
                if (placed || !entry || pic.status !== Image.Ready || !screen)
                    return;
                const W = screen.width, H = screen.height;
                pw = entry.w > 0 ? entry.w : Math.max(minW, Math.min(pic.implicitWidth, W / 3, (H / 2) / aspect));
                const h = pw * aspect;
                px = entry.x >= 0 ? Math.min(Math.max(0, entry.x), W - pw - m * 2) : (W - pw) / 2 - m;
                py = entry.y >= 0 ? Math.min(Math.max(0, entry.y), H - h - m * 2) : (H - h) / 2 - m;
                placed = true;
            }
            function keep() {
                ShotPins.place(modelData, px, py, pw);
            }
            // sized about the pointer (cx, cy in the card), the screen's edges hold it
            function resize(f, cx, cy) {
                const w = Math.max(minW, Math.min(maxW, pw * f));
                const k = w / pw;
                px += cx - cx * k;
                py += cy - cy * k;
                pw = w;
                keepTimer.restart();
            }
            Timer {
                id: keepTimer
                interval: 400
                onTriggered: win.keep()
            }

            PxBox {
                id: card
                x: win.m
                y: win.m
                width: Math.round(win.pw)
                height: Math.round(win.pw * win.aspect)
                shadow: true

                Image {
                    id: pic
                    anchors.fill: parent
                    anchors.margins: card.bevel
                    source: win.entry ? FileSearch.uri(win.entry.file) : ""
                    fillMode: Image.PreserveAspectFit
                    smooth: win.pw < implicitWidth
                    mipmap: true
                    asynchronous: true
                    cache: false
                    onStatusChanged: win.settle()
                }

                DragHandler {
                    id: drag
                    target: null
                    acceptedButtons: Qt.LeftButton
                    property real fromX: 0
                    property real fromY: 0
                    onActiveChanged: {
                        if (active) {
                            fromX = win.px;
                            fromY = win.py;
                        } else
                            win.keep();
                    }
                    onTranslationChanged: if (active) {
                        win.px = fromX + translation.x;
                        win.py = fromY + translation.y;
                    }
                }
                WheelHandler {
                    acceptedDevices: PointerDevice.AllDevices
                    onWheel: e => {
                        const steps = e.angleDelta.y / 120;
                        win.resize(Math.pow(e.modifiers & Qt.ShiftModifier ? 1.03 : 1.1, steps), e.x, e.y);
                    }
                }
                HoverHandler {
                    id: hover
                    cursorShape: drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                }
                TapHandler {
                    acceptedButtons: Qt.RightButton
                    onTapped: (ev, button) => menu.popup(win.menuItems(), I18n.t("Закреплённый снимок", "Pinned screenshot"), card.x + ev.position.x, card.y + ev.position.y)
                }
                PxButton {
                    visible: hover.hovered && !drag.active
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: Theme.u
                    compact: true
                    icon: "close"
                    onClicked: ShotPins.unpin(win.modelData)
                }
            }

            function menuItems() {
                const f = entry ? entry.file : "";
                return [
                    {
                        "label": I18n.t("Копировать", "Copy"),
                        "icon": "document",
                        "run": () => Quickshell.execDetached(["sh", "-c", 'wl-copy --type image/png < "$1"', "sh", f])
                    },
                    {
                        "label": I18n.t("Править", "Edit"),
                        "icon": "pen",
                        "run": () => ShotEdit.edit(f)
                    },
                    {
                        "label": I18n.t("Настоящий размер", "Actual size"),
                        "icon": "width",
                        "run": () => win.resize(pic.implicitWidth / win.pw, card.width / 2, card.height / 2)
                    },
                    {
                        "separator": true
                    },
                    {
                        "label": I18n.t("Открепить", "Unpin"),
                        "icon": "close",
                        "run": () => ShotPins.unpin(win.modelData)
                    },
                    {
                        "label": I18n.t("Открепить все", "Unpin all"),
                        "icon": "trash",
                        "enabled": ShotPins.pins.length > 1,
                        "run": () => ShotPins.unpinAll()
                    }
                ];
            }
            PxMenu {
                id: menu
                parentWindow: win
                kind: "panel"
            }
            RightClickGuard {}
        }
    }
}
