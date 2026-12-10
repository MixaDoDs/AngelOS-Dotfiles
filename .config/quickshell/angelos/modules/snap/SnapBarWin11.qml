pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.modules.background
import qs.services
import qs.widgets

// Desktop 10's snap bar, as Windows 11's (services/SnapAssist; the pixel skins' is SnapBarView): a
// window dragged near the top of a screen brings a small rounded tab down at its middle; the
// pointer on the tab opens it into the screen's layouts, the part under the pointer lights up and
// the screen shows where the window will go; let go on it, the window snaps there. The pointer is
// the compositor's while it drags (angel-niri tells where it is): nothing here takes input.
// Settings → Personalization → «Snap layouts when dragging a window to the top».
Scope {
    LazyLoader {
        active: win11.shown
        PanelWindow {
            id: win

            // the last bar seen: kept while the tab goes back up
            property var bar: null
            readonly property var pos: SnapAssist.bar ? SnapAssist.bar.pos : null
            Connections {
                target: SnapAssist
                function onBarChanged() {
                    if (SnapAssist.bar)
                        win.bar = SnapAssist.bar;
                    else
                        win.open = false;
                }
            }

            screen: Shell.screenByName(bar ? bar.output : "") || Shell.focusedScreen
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            mask: Region {}
            WlrLayershell.namespace: "angelos-snap-bar"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            BackgroundEffect.blurRegion: Theme.desktop10Glass ? blur : null
            Region {
                id: blur
                item: box
                radius: box.radius
            }

            // the tab, closed: a hint at the screen's middle; opened: the layouts
            readonly property int tabW: 168
            readonly property int tabH: 8 + 20
            property bool open: false
            readonly property real cx: width / 2
            // the pointer opens the tab on it (a little around it), and keeps it open over the box
            function near(r, m) {
                return !!pos && pos[0] >= r.x - m && pos[0] < r.x + r.width + m && pos[1] >= r.y - m && pos[1] < r.y + r.height + m;
            }
            onPosChanged: {
                if (!pos)
                    return;
                open = open ? near(Qt.rect(box.openX, box.y, box.openW, box.openH), 32) : near(Qt.rect(cx - tabW / 2, box.y, tabW, tabH), 40);
            }

            // where the part under the pointer puts the window: the room the last snap was cut in
            // on this screen, else the screen above the taskbar
            readonly property var part: open && pos ? layouts.partAt(pos[0] - box.x - layouts.x, pos[1] - box.y - layouts.y) : null
            readonly property rect area: {
                const a = SnapAssist.areas[screen ? screen.name : ""];
                if (a)
                    return Qt.rect(a[0], a[1], a[2], a[3]);
                const b = Shell.barButtonRect(Shell.startButtons[screen ? screen.name : ""], width, height);
                return Qt.rect(0, 0, width, b && BarLayout.edge === "bottom" ? b.y : height);
            }

            // the preview: where the window goes, as Windows 11 shows it behind the bar
            Rectangle {
                id: preview
                readonly property rect r: win.part ? SnapAssist.rectOf(win.part[1], [win.area.x, win.area.y, win.area.width, win.area.height]) : Qt.rect(win.cx, win.area.y + win.area.height / 3, 0, 0)
                x: r.x + 6
                y: r.y + 6
                width: Math.max(0, r.width - 12)
                height: Math.max(0, r.height - 12)
                radius: 8
                opacity: win.part ? 1 : 0
                color: Qt.alpha(Theme.dark ? "#ffffff" : "#000000", 0.10)
                border.width: 1
                border.color: Qt.alpha(Theme.desktop10Accent, 0.9)
                Behavior on x {
                    enabled: preview.opacity > 0
                    NumberAnimation {
                        duration: Motion.ms(160)
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on y {
                    enabled: preview.opacity > 0
                    NumberAnimation {
                        duration: Motion.ms(160)
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on width {
                    enabled: preview.opacity > 0
                    NumberAnimation {
                        duration: Motion.ms(160)
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on height {
                    enabled: preview.opacity > 0
                    NumberAnimation {
                        duration: Motion.ms(160)
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on opacity {
                    NumberAnimation {
                        duration: Motion.ms(120)
                    }
                }
            }

            Rectangle {
                id: box
                readonly property int openW: layouts.implicitWidth
                readonly property int openH: layouts.implicitHeight
                readonly property real openX: Math.round(win.cx - openW / 2)
                // slides down from above the screen as it comes, back up as it goes
                property real drop: 0
                x: Math.round(win.cx - width / 2)
                y: Math.round(-height + drop * (height + 8))
                width: win.open ? openW : win.tabW
                height: win.open ? openH : win.tabH
                radius: 8
                color: Theme.desktop10Flyout
                border.width: 1
                border.color: Theme.dark ? "#3c3c3c" : "#c8c8c8"
                clip: true
                function come() {
                    slide.to = 1;
                    slide.duration = Motion.ms(180);
                    slide.easing.type = Easing.OutCubic;
                    slide.restart();
                }
                Component.onCompleted: {
                    win.bar = SnapAssist.bar;
                    come();
                }
                NumberAnimation {
                    id: slide
                    target: box
                    property: "drop"
                    onFinished: if (box.drop === 0 && win11.leaving) {
                        win11.shown = false;
                        win11.leaving = false;
                    }
                }
                Connections {
                    target: win11
                    function onLeavingChanged() {
                        if (!win11.leaving) {
                            if (win11.shown)
                                box.come();
                            return;
                        }
                        slide.to = 0;
                        slide.duration = Motion.ms(140);
                        slide.easing.type = Easing.InCubic;
                        slide.restart();
                    }
                }
                Behavior on width {
                    NumberAnimation {
                        duration: Motion.ms(200)
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on height {
                    NumberAnimation {
                        duration: Motion.ms(200)
                        easing.type: Easing.OutCubic
                    }
                }

                // closed: a grip line, as the tab's own mark
                Rectangle {
                    anchors.centerIn: parent
                    width: 40
                    height: 4
                    radius: 2
                    color: Qt.alpha(Theme.text, 0.45)
                    opacity: win.open ? 0 : 1
                    Behavior on opacity {
                        NumberAnimation {
                            duration: Motion.ms(100)
                        }
                    }
                }
                SnapLayouts {
                    id: layouts
                    width: implicitWidth
                    screen: win.screen
                    perRow: layouts.layouts.length
                    at: win.pos ? Qt.point(win.pos[0] - box.x - x, win.pos[1] - box.y - y) : Qt.point(-1, -1)
                    opacity: win.open ? 1 : 0
                    Behavior on opacity {
                        NumberAnimation {
                            duration: Motion.ms(140)
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }

            Connections {
                target: SnapAssist
                function onBarDropped(id, output, pos) {
                    if (!win.open || !win.screen || output !== win.screen.name)
                        return;
                    const p = layouts.partAt(pos[0] - box.x - layouts.x, pos[1] - box.y - layouts.y);
                    if (p)
                        SnapAssist.snap(id, p[1], layouts.layouts[p[0]], output);
                }
            }

            RightClickGuard {}
        }
    }
    // shown while a window is dragged near the top, and while the tab goes back up after
    QtObject {
        id: win11
        property bool shown: false
        property bool leaving: false
    }
    Connections {
        target: SnapAssist
        function onBarChanged() {
            if (SnapAssist.bar && Theme.desktop10) {
                win11.shown = true;
                win11.leaving = false;
            } else if (win11.shown) {
                win11.leaving = true;
            }
        }
    }
}
