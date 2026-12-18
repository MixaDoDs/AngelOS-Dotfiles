pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.config
import qs.services
import qs.widgets

// Alt+Tab of Desktop 10, as Windows 10's: a dark translucent slab (it stays dark in the light
// mode too, like Windows'), each window as its picture at its own proportions under its icon and
// title, the rows centred. The pick has a white frame, the pointer a grey one and a × that closes
// the window. The pictures are angel-niri's (SnapshotWindow): the last ones at once, fresh ones a
// beat later; a minimized one its picture from when it went (angel-niri leaves it there);
// plain niri, or one not saved yet, shows its icon. A window of an app hidden from the stream
// shows its picture too: the stream gets a cover over its card instead (castCovers).

Item {
    id: root

    required property var host
    readonly property string dir: Quickshell.env("XDG_RUNTIME_DIR") + "/angel-niri/preview"
    property int tick: 1

    readonly property real screenW: host.screen ? host.screen.width : 1920
    readonly property real screenH: host.screen ? host.screen.height : 1080
    readonly property int pad: 8                // inside a card, around its picture
    readonly property int gap: 6                // between cards
    readonly property int titleH: 30
    // Keep the entire selection on screen, including on portrait displays.
    readonly property int thumbH: {
        const normal = Math.round(Math.max(110, Math.min(190, screenH * 0.16)));
        for (let h = normal; h > 60; h -= 12) {
            if (pack(h).length * (titleH + h + pad * 2 + gap) + 32 <= screenH * 0.94)
                return h;
        }
        return 60;
    }
    readonly property int maxRowW: Math.round(screenW * 0.86)

    function hiddenFromStream(w) {
        return !!w && Privacy.hiddenNow.some(a => a.id === w.app_id);
    }
    // angel-niri draws a layer into the stream only: the owner sees the private pictures, the
    // viewers a cover; plain niri: no picture for them at all, as before
    readonly property bool castCover: Niri.nativeMinimize
    function shotOf(w, minimized) {
        if (!w || (hiddenFromStream(w) && !castCover))
            return "";
        const fresh = Niri.nativeMinimize ? "file://" + dir + "/" + w.id + ".png?" + tick : "";
        return minimized ? (Minimize.shots[w.id] || fresh) : fresh;
    }
    function thumbW(w, h) {
        const l = Niri.layoutOf(w);
        const s = l ? l.window_size : null;
        const ratio = s && s[0] > 0 && s[1] > 0 ? s[0] / s[1] : 16 / 9;
        return Math.round(h * Math.max(0.6, Math.min(2.4, ratio)));
    }
    function cardW(w, h = thumbH) {
        return Math.max(thumbW(w, h), 150) + pad * 2;
    }
    // the cards in rows no wider than most of the screen
    function pack(h) {
        const out = [];
        let row = [], width = 0;
        AltTab.items.forEach((w, i) => {
            const cw = cardW(w, h);
            if (row.length && width + gap + cw > maxRowW) {
                out.push(row);
                row = [];
                width = 0;
            }
            width += (row.length ? gap : 0) + cw;
            row.push(i);
        });
        if (row.length)
            out.push(row);
        return out;
    }

    readonly property var allRows: pack(thumbH)
    readonly property var rows: {
        const count = Math.max(1, Math.floor((screenH * 0.94 - 32) / (titleH + thumbH + pad * 2 + gap)));
        if (allRows.length <= count)
            return allRows;
        const row = allRows.findIndex(r => r.includes(AltTab.index));
        const first = Math.max(0, Math.floor(row / count) * count);
        return allRows.slice(first, first + count);
    }

    // fresh pictures once per opening (Mission Control does the same)
    Component.onCompleted: {
        if (!Niri.nativeMinimize)
            return;
        for (const w of AltTab.items)
            if (!Minimize.isMinimized(w) && (!hiddenFromStream(w) || castCover))
                Niri.action("SnapshotWindow", {
                    "id": w.id,
                    "path": root.dir + "/" + w.id + ".png"
                });
        reload.restart();
    }
    // read again a beat later, and once more for a big window still being saved then (a
    // picture missing at the one look stayed missing)
    Timer {
        id: reload
        interval: 300
        onTriggered: {
            root.tick++;
            if (root.tick < 4)
                restart();
        }
    }

    // the private cards' pictures, where they are on the screen (the switcher fills it from 0, 0)
    property var coverCards: []
    function covers() {
        return coverCards.filter(c => c.cover && c.visible).map(c => {
            // the picture's place only: the title row stays as the stream saw it before
            const p = c.mapToItem(null, pad, titleH + pad);
            return {
                "x": Math.round(p.x),
                "y": Math.round(p.y),
                "w": Math.round(c.width - pad * 2),
                "h": thumbH,
                "app": c.win ? c.win.app_id || "" : "",
                "name": c.win ? root.host.appName(c.win) : ""
            };
        });
    }
    Timer {
        interval: 50
        repeat: true
        triggeredOnStart: true
        running: root.castCover && root.coverCards.length > 0
        onTriggered: {
            const c = root.covers();
            if (JSON.stringify(c) !== JSON.stringify(AltTab.castCovers))
                AltTab.castCovers = c;
        }
    }
    Component.onDestruction: AltTab.castCovers = []

    implicitWidth: Math.min(maxRowW, Math.max(...rows.map(r => r.reduce((a, i) => a + root.cardW(AltTab.items[i]), 0) + root.gap * (r.length - 1)), 0)) + 32
    implicitHeight: rows.length * (titleH + thumbH + pad * 2) + (rows.length - 1) * gap + 32

    Rectangle {
        anchors.fill: parent
        color: Qt.alpha("#1f1f1f", Theme.desktop10Alpha(0.82))
        border.width: 1
        border.color: Qt.alpha("#ffffff", 0.08)
    }

    Column {
        anchors.centerIn: parent
        spacing: root.gap
        Repeater {
            model: root.rows
            Row {
                id: line
                required property var modelData
                anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
                spacing: root.gap
                Repeater {
                    model: line.modelData
                    Item {
                        id: card
                        required property int modelData
                        readonly property int at: modelData
                        readonly property var win: AltTab.items[at] || null
                        readonly property bool picked: at === AltTab.index
                        readonly property bool minimized: !!win && Minimize.isMinimized(win)
                        readonly property bool cover: root.castCover && root.hiddenFromStream(win)
                        Component.onCompleted: root.coverCards = root.coverCards.concat([card])
                        Component.onDestruction: root.coverCards = root.coverCards.filter(c => c !== card)
                        width: root.cardW(win)
                        height: root.titleH + root.thumbH + root.pad * 2

                        Accessible.role: Accessible.ListItem
                        Accessible.name: win ? (Niri.titleOf(win) || root.host.appName(win)) : ""
                        Accessible.selected: picked

                        Rectangle {
                            anchors.fill: parent
                            color: mouse.containsMouse && !card.picked ? Qt.alpha("#ffffff", 0.06) : "transparent"
                            border.width: card.picked ? 3 : mouse.containsMouse ? 2 : 0
                            border.color: card.picked ? Qt.alpha("#ffffff", 0.92) : Qt.alpha("#ffffff", 0.42)
                        }
                        MouseArea {
                            id: mouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: {
                                AltTab.select(card.at);
                                AltTab.commit();
                            }
                        }
                        // the icon and the title over the picture
                        AppIcon {
                            id: icon
                            x: root.pad + 2
                            y: Math.round((root.titleH - height) / 2) + 2
                            appId: card.win ? card.win.app_id || "" : ""
                            size: 18
                        }
                        PxText {
                            x: icon.x + icon.width + 8
                            width: card.width - x - (closeBtn.visible ? closeBtn.width + root.pad : root.pad)
                            anchors.verticalCenter: icon.verticalCenter
                            elide: Text.ElideRight
                            text: card.win ? (Niri.titleOf(card.win) || root.host.appName(card.win)) : ""
                            font.pixelSize: 12
                            color: "#ffffff"
                        }
                        Rectangle {
                            id: closeBtn
                            visible: (mouse.containsMouse || closeMouse.containsMouse || card.picked) && AltTab.mode === "windows" && !AltTab.demo
                            anchors.right: parent.right
                            anchors.rightMargin: 3
                            y: 3
                            width: root.titleH
                            height: root.titleH - 2
                            color: closeMouse.containsMouse ? "#e81123" : "transparent"
                            PxIcon {
                                anchors.centerIn: parent
                                name: "close"
                                pixel: 2
                                ink: "#ffffff"
                            }
                            MouseArea {
                                id: closeMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: if (card.win)
                                    AltTab.closeItem(card.win.id)
                            }
                        }
                        // the picture
                        Item {
                            x: root.pad
                            y: root.titleH + root.pad
                            width: card.width - root.pad * 2
                            height: root.thumbH
                            Image {
                                id: shot
                                anchors.fill: parent
                                fillMode: Image.PreserveAspectFit
                                asynchronous: true
                                // Keep the previous frame during refresh, and the icon across retries.
                                retainWhileLoading: true
                                property bool failed: false
                                onStatusChanged: {
                                    if (status !== Image.Loading)
                                        failed = status === Image.Error;
                                }
                                cache: false
                                smooth: true
                                mipmap: true
                                // a private one waits for its cover in the stream (AltTabHost)
                                opacity: card.cover && (!AltTab.castReady || root.rows.length < root.allRows.length) ? 0 : card.minimized ? 0.6 : 1
                                source: root.shotOf(card.win, card.minimized)
                            }
                            Rectangle {
                                visible: shot.status === Image.Null || shot.failed
                                anchors.centerIn: parent
                                width: Math.min(parent.width, Math.round(root.thumbH * 16 / 9))
                                height: parent.height
                                color: Qt.alpha("#ffffff", 0.06)
                                AppIcon {
                                    anchors.centerIn: parent
                                    appId: card.win ? card.win.app_id || "" : ""
                                    size: 48
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
