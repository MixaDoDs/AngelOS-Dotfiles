pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.config
import qs.services
import qs.widgets

// The windows of a task button (modules/bar/parts/Tasks), a picture of each under its title:
// live on angel-niri (snapshot-window once a second while it shows), a minimized one the picture
// it left with (services/Minimize). A click on one brings that window up. Opened by resting the
// pointer on a button, or by clicking a group of one app's windows.
PopupWindow {
    id: root

    property Item anchorItem: null
    property var wins: []
    property bool above: true
    property bool pinned: false            // a group clicked open
    required property string outputName
    // Hold an auto-hidden bar up while the pointer is over its pictures.
    readonly property string panelId: "task-preview"
    Component.onCompleted: PopupManager.registerPopup(root)
    Component.onDestruction: PopupManager.unregisterPopup(root)
    readonly property bool hovered: Theme.desktop10 ? over.hovered : hov.hovered
    readonly property string dir: Quickshell.env("XDG_RUNTIME_DIR") + "/angel-niri/preview"
    property int tick: 0
    signal picked(var win)
    // the window whose picture the pointer is on (Tasks: Aero Peek)
    property var peekWin: null
    onVisibleChanged: if (!visible) {
        peekWin = null;
        if (Theme.desktop10)
            scroll.contentY = 0;
    }

    readonly property var output: anchorItem ? anchorItem.QsWindow.window?.screen : null
    readonly property int roomW: (output?.width || 1280) - (side && anchorItem ? anchorItem.width : 0) - 16
    readonly property int roomH: (output?.height || 720) - (!side && anchorItem ? anchorItem.height : 0) - 16
    readonly property int cardW: Math.max(196, Theme.fit(98))
    readonly property int titleH: Math.max(30, Theme.fit(15))
    readonly property int cardH: titleH + Math.round(cardW * 0.56)
    readonly property bool listMode: Theme.desktop10 && (wins.length * cardW + 4 > roomW || cardH + 4 > roomH)
    readonly property int gap: Theme.desktop10 ? 0 : Theme.u * 2

    function privateWindow(w) {
        return Theme.desktop10 && Privacy.hiddenNow.some(a => a.id === w.app_id);
    }

    readonly property int tileW: Theme.u * 84
    readonly property int tileH: Theme.u * 52

    property string side: BarLayout.side
    anchor.item: anchorItem
    anchor.rect.x: side === "left" ? (anchorItem ? anchorItem.width : 0) + gap : side === "right" ? -gap : 0
    anchor.rect.y: side ? 0 : above ? -gap : (anchorItem ? anchorItem.height : 0) + gap
    anchor.rect.width: side ? 1 : (anchorItem ? anchorItem.width : 1)
    anchor.rect.height: side ? (anchorItem ? anchorItem.height : 1) : 1
    anchor.edges: side === "left" ? Edges.Top | Edges.Right : side === "right" ? Edges.Top | Edges.Left : (above ? Edges.Top : Edges.Bottom)
    anchor.gravity: side === "left" ? Edges.Bottom | Edges.Right : side === "right" ? Edges.Bottom | Edges.Left : (above ? Edges.Top : Edges.Bottom)
    anchor.adjustment: PopupAdjustment.Slide | PopupAdjustment.Flip
    color: "transparent"
    implicitWidth: Theme.desktop10 ? flyout.width : box.width
    implicitHeight: Theme.desktop10 ? flyout.height : box.height
    visible: false

    // a fresh picture of each window a second; the images reload a beat later, once it is saved
    Timer {
        interval: 1000
        repeat: true
        triggeredOnStart: true
        running: root.visible && !root.listMode && Niri.nativeMinimize
        onTriggered: {
            for (const w of root.wins) {
                if (!Minimize.isMinimized(w) && !root.privateWindow(w))
                    Niri.action("SnapshotWindow", {
                        "id": w.id,
                        "path": root.dir + "/" + w.id + ".png"
                    });
            }
            reload.restart();
        }
    }
    Timer {
        id: reload
        interval: 300
        onTriggered: root.tick++
    }

    Rectangle {
        id: flyout
        visible: Theme.desktop10
        width: root.listMode ? Math.min(root.roomW, Math.max(320, Theme.fit(160))) : root.cardW * root.wins.length + 4
        height: root.listMode ? Math.min(root.roomH, root.titleH * root.wins.length + 4) : root.cardH + 4
        color: Theme.desktop10Flyout
        border.color: Theme.menuBorder
        HoverHandler {
            id: over
        }
        PxScroll {
            id: scroll
            anchors.fill: parent
            anchors.margins: 2
            compactScrollbar: true
            handleColor: Theme.textDim
            scrolls: root.listMode
            contentHeight: root.listMode ? root.titleH * root.wins.length : root.cardH
            Repeater {
                model: Theme.desktop10 && root.visible ? root.wins.length : 0
                Rectangle {
                    id: card
                    required property int index
                    readonly property var win: root.wins[index] || null
                    readonly property string title: win ? (!root.privateWindow(win) && Niri.titleOf(win)) || win.app_id || "?" : ""
                    x: root.listMode ? 0 : index * root.cardW
                    y: root.listMode ? index * root.titleH : 0
                    width: root.listMode ? scroll.flick.width : root.cardW
                    height: root.listMode ? root.titleH : root.cardH
                    color: hover.hovered ? Qt.alpha(Theme.text, 0.16) : win?.is_focused ? Qt.alpha(Theme.text, 0.08) : "transparent"
                    Accessible.role: Accessible.Button
                    Accessible.name: title
                    Accessible.onPressAction: if (win) root.picked(win)
                    HoverHandler {
                        id: hover
                        onHoveredChanged: if (hovered)
                            root.peekWin = card.win
                        else if (root.peekWin === card.win)
                            root.peekWin = null
                    }
                    onWinChanged: if (hover.hovered) root.peekWin = win
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                        property int pressedId: -1
                        onPressed: pressedId = card.win?.id ?? -1
                        onClicked: e => {
                            if (!card.win || card.win.id !== pressedId)
                                return;
                            if (e.button === Qt.MiddleButton)
                                Niri.closeWindow(card.win.id);
                            else
                                root.picked(card.win);
                        }
                    }
                    AppIcon {
                        id: icon
                        x: 8
                        y: Math.round((root.titleH - height) / 2)
                        size: Math.round(root.titleH * 0.53)
                        appId: card.win?.app_id || ""
                        pid: card.win?.pid || 0
                    }
                    PxText {
                        x: icon.x + icon.width + 6
                        width: card.width - x - (closeBtn.visible ? closeBtn.width : 8)
                        height: root.titleH
                        text: card.title
                        elide: Text.ElideRight
                        font.pixelSize: Math.round(root.titleH * 0.43)
                    }
                    Rectangle {
                        id: closeBtn
                        visible: hover.hovered
                        anchors.right: parent.right
                        width: root.titleH
                        height: root.titleH
                        color: closeMouse.containsMouse ? "#e81123" : "transparent"
                        Accessible.role: Accessible.Button
                        Accessible.name: I18n.t("Закрыть", "Close") + " " + card.title
                        Accessible.onPressAction: if (card.win) Niri.closeWindow(card.win.id)
                        PxIcon {
                            anchors.centerIn: parent
                            name: "close"
                            pixel: 2
                            ink: closeMouse.containsMouse ? "#ffffff" : Theme.text
                        }
                        MouseArea {
                            id: closeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            property int pressedId: -1
                            onPressed: pressedId = card.win?.id ?? -1
                            onClicked: if (card.win && card.win.id === pressedId) Niri.closeWindow(card.win.id)
                        }
                    }
                    Image {
                        id: shot
                        visible: !root.listMode
                        x: 8
                        y: root.titleH
                        width: card.width - 16
                        height: root.cardH - y - 8
                        fillMode: Image.PreserveAspectFit
                        cache: false
                        smooth: true
                        sourceSize: Qt.size(width * Screen.devicePixelRatio, height * Screen.devicePixelRatio)
                        source: {
                            const w = card.win;
                            if (!visible || !w || root.privateWindow(w))
                                return "";
                            // Native minimize leaves its last picture in the Alt+Tab directory.
                            if (Minimize.isMinimized(w) && Minimize.shots[w.id])
                                return Minimize.shots[w.id];
                            return Niri.nativeMinimize ? "file://" + root.dir + "/" + w.id + ".png?" + root.tick : "";
                        }
                        AppIcon {
                            visible: shot.status !== Image.Ready
                            anchors.centerIn: parent
                            appId: icon.appId
                            pid: icon.pid
                            size: 40
                        }
                    }
                }
            }
        }
    }

    PxBox {
        id: box
        visible: !Theme.desktop10
        width: tiles.implicitWidth + Theme.u * 8
        height: tiles.implicitHeight + Theme.u * 8
        color: Theme.panel
        shadow: Config.appearance.shadows

        HoverHandler {
            id: hov
        }

        Row {
            id: tiles
            anchors.centerIn: parent
            spacing: Theme.u * 4

            Repeater {
                model: Theme.desktop10 ? [] : root.wins
                Item {
                    id: tile
                    required property var modelData
                    readonly property bool minimized: Minimize.isMinimized(modelData)
                    width: root.tileW
                    height: title.height + Theme.u * 2 + root.tileH

                    Row {
                        id: title
                        width: parent.width
                        spacing: Theme.u * 2
                        AppIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            appId: tile.modelData.app_id || ""
                            size: Theme.u * 7
                        }
                        PxText {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - Theme.u * 9
                            text: Niri.titleOf(tile.modelData) || tile.modelData.app_id || "?"
                            elide: Text.ElideRight
                            font.bold: tile.modelData.is_focused
                        }
                    }
                    PxBox {
                        id: frame
                        y: title.height + Theme.u * 2
                        width: parent.width
                        height: root.tileH
                        color: pick.containsMouse ? Theme.accent : Theme.face
                        Image {
                            id: shot
                            anchors.fill: parent
                            anchors.margins: Theme.u * 2
                            fillMode: Image.PreserveAspectFit
                            // loaded at once: an async reload blanks the picture every second
                            asynchronous: false
                            cache: false
                            smooth: true
                            opacity: tile.minimized ? 0.6 : 1
                            source: tile.minimized ? (Minimize.shots[tile.modelData.id] || "") : Niri.nativeMinimize && root.tick > 0 ? "file://" + root.dir + "/" + tile.modelData.id + ".png?" + root.tick : ""
                        }
                        // no picture (plain niri, or not saved yet): the app's icon
                        AppIcon {
                            visible: shot.status !== Image.Ready
                            anchors.centerIn: parent
                            appId: tile.modelData.app_id || ""
                            size: Theme.u * 16
                        }
                        MouseArea {
                            id: pick
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: root.picked(tile.modelData)
                            onContainsMouseChanged: if (containsMouse)
                                root.peekWin = tile.modelData
                            else if (root.peekWin === tile.modelData)
                                root.peekWin = null
                        }
                    }
                }
            }
        }
    }

    RightClickGuard {}
}
