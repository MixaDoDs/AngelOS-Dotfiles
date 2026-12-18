pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.services
import qs.widgets

// Win98 task buttons for windows on this screen's active workspace (or all; in Desktop every
// window of this screen), one per app in Desktop: an app's windows share a button, a click on it
// shows them (TaskPreview), the wheel brings them forward in turn; one per window in the Strip. Apps pinned to the taskbar (Config.bar.taskPinned) lead the row, with a button
// that starts them while none runs. In Desktop the buttons keep their places and are dragged
// into another order (Config.bar.taskOrder), as on Windows' taskbar.
// Resting the pointer on a button shows its windows' pictures; a click on the window in front
// minimizes it, as in Windows.
// Titles show while every button still gets a readable width; when the windows
// reach the lyrics or other widgets the row turns into icons, and when even the
// icons don't fit it scrolls (mouse wheel, arrows at the edges).
Item {
    id: root

    required property string screenName
    property bool iconsOnly: false         // a compact bar, or titles switched off
    property bool above: true              // the window menu opens above a bottom bar
    // a taskbar on the left or the right edge (BarItem): a column of icons, as wide as the bar,
    // scrolling up and down once there are more than fit
    property bool vertical: false
    readonly property int cellH: Math.min(width, Theme.u * 18)
    // the hell bar (BarItem): flat buttons with the one plate rule, the focused window's the
    // active plate, app icons in the circle's ramp
    property bool barInk: false
    property bool pixelBar: false
    readonly property bool pixelTasks: !barInk && (pixelBar || Theme.win10)
    readonly property var ws: Niri.activeWorkspace(screenName)
    // the windows of the desktop in front, and the ones minimized on this screen (dimmed, a click
    // brings one back — as Windows' taskbar keeps them); in Desktop every desk's of this screen;
    // not an app hidden whole (⌘H). Desktop 10: every window on every desk and screen (the owner's
    // choice, 09.12: an app moved to another desk went dark, and its button took you to it instead
    // of starting one) — a click on one elsewhere goes to its desk
    readonly property var list: Niri.sortedWindows(Niri.taskWindows.filter(w => {
        if (Minimize.isAppHidden(w))
            return false;
        if (Theme.desktop10)
            return true;
        return Config.bar.allWindows || (WindowConfig.floatAll ? Minimize.outputOf(w) === screenName : (ws && w.workspace_id === ws.id) || minimizedHere(w));
    }))
    onListChanged: {
        // the genie's landing places of windows that are gone (they'd pile up for the session)
        const pre = screenName + "|@w";
        for (const k of Object.keys(Minimize.dockSlots))
            if (k.startsWith(pre) && !Niri.taskWindows.some(w => pre + w.id === k))
                delete Minimize.dockSlots[k];
        Qt.callLater(reveal);
    }
    function minimizedHere(w) {
        return Minimize.isMinimized(w) && Minimize.outputOf(w) === screenName;
    }
    function appOf(w) {
        return w.app_id ? (Theme.desktop10 ? AppLookup.key(w.app_id, w.pid) : w.app_id) : "#" + w.id;
    }
    // Desktop: a button per app, its windows in a group (as Windows' taskbar); the Strip: a button
    // per window, as the columns stand
    function keyOf(w) {
        return stable ? appOf(w) : "@" + w.id;
    }
    // Minimize and monitor changes must not shuffle the pictures under the pointer.
    readonly property var openingOrder: stable ? list.slice().sort((a, b) => a.id - b.id) : list
    // the windows by button
    readonly property var byKey: {
        const m = {};
        for (const w of Theme.desktop10 ? openingOrder : list)
            (m[keyOf(w)] = m[keyOf(w)] || []).push(w);
        return m;
    }
    // the pictures follow the button's windows: one closed or opened meanwhile, or the button
    // gone (its last window closed by the × or the middle button — no "left" ever came)
    onByKeyChanged: if (preview.visible) {
        const a = preview.anchorItem;
        const ws = a ? byKey[a.appKey] || [] : [];
        if (ws.length)
            preview.wins = ws;
        else
            preview.visible = false;
    }
    // pins are Desktop 10's: angelOS's own bar shows only what runs (the owner, 13.12)
    readonly property var pinned: {
        if (!Theme.desktop10)
            return [];
        const pins = (Config.bar.taskPinned || []).filter(k => typeof k === "string" && k !== "");
        return [...new Set(pins.map(k => AppLookup.key(k)))];
    }
    // Desktop: the buttons stay where they are — by when the app came, or as dragged; the Strip:
    // in the order of the windows on the desk
    readonly property bool stable: Theme.desktop10 || WindowConfig.floatAll
    // the buttons' apps in order: the pinned ones, then the running ones
    readonly property var keys: {
        const run = [];
        for (const w of openingOrder) {
            const k = keyOf(w);
            if (!run.includes(k) && !pinned.includes(appOf(w)))
                run.push(k);
        }
        // the Strip: a pinned app's windows stand in its place, the pin itself only while none runs
        let out = [];
        for (const p of pinned) {
            const ks = stable ? [] : list.filter(w => appOf(w) === p).map(keyOf);
            out = out.concat(ks.length ? ks : [p]);
        }
        out = out.concat(run);
        if (!stable)
            return out;
        const ord = Config.bar.taskOrder || [];
        const at = k => ord.includes(k) ? ord.indexOf(k) : 1e6 + out.indexOf(k);
        return out.slice().sort((a, b) => at(a) - at(b));
    }
    // the buttons' model: a button stays the same item while its app's windows change (a title,
    // the focus), so the pointer on it and a drag aren't lost
    ListModel {
        id: rows
    }
    function rowIndex(k) {
        for (let i = 0; i < rows.count; i++)
            if (rows.get(i).appKey === k)
                return i;
        return -1;
    }
    function sync() {
        const ks = keys;
        for (let i = rows.count - 1; i >= 0; i--)
            if (!ks.includes(rows.get(i).appKey))
                rows.remove(i);
        // the row as held while a drag goes on; in order once it is let go
        if (dragKey !== "")
            return;
        for (let i = 0; i < ks.length; i++) {
            const j = rowIndex(ks[i]);
            if (j < 0)
                rows.insert(i, {
                    "appKey": ks[i]
                });
            else if (j !== i)
                rows.move(j, i, 1);
        }
    }
    onKeysChanged: sync()
    readonly property int count: rows.count
    function launch(appId) {
        StartApps.launch(AppLookup.entry(appId));
    }
    // a pinned app's button with no window here: its window on another desk or screen comes up
    // (as Windows' taskbar does), a new one starts only while none runs anywhere
    function launchOrShow(appId) {
        const w = Niri.windows.find(x => appOf(x) === appId && !Minimize.isAppHidden(x));
        if (!w)
            launch(appId);
        else if (Minimize.isMinimized(w))
            Minimize.restore(w.id, false, Minimize.outputOf(w));
        else
            Niri.focusWindow(w.id);
    }
    function unpin(appId) {
        Config.bar.taskPinned = pinned.filter(k => k !== appId);
    }

    // ---- dragging a button along the row (Desktop) ----
    property string dragKey: ""
    property int dragFrom: -1           // its place as the drag began
    property real dragShift: 0          // the pointer's offset from its place now
    readonly property real step: (vertical ? cellH : buttonWidth) + spacing
    function startDrag(k) {
        preview.visible = false;
        dwell.stop();
        dragKey = k;
        dragFrom = rowIndex(k);
        dragShift = 0;
        dragOrder = orderNow();
    }
    property var dragOrder: []
    function orderNow() {
        const ks = [];
        for (let i = 0; i < rows.count; i++)
            ks.push(rows.get(i).appKey);
        return ks;
    }
    function dragTo(k, d) {
        const now = rowIndex(k);
        if (now < 0 || dragFrom < 0)
            return;
        const to = Math.max(0, Math.min(rows.count - 1, Math.round(dragFrom + d / step)));
        if (to !== now)
            rows.move(now, to, 1);
        dragShift = (dragFrom - to) * step + d;
    }
    function letGo() {
        if (dragKey === "")
            return;
        const ks = orderNow();
        // a nudge that moved nothing writes nothing: the buttons keep coming in by arrival
        // apps closed meanwhile keep their places after the ones here
        if (ks.join("\n") !== dragOrder.join("\n"))
            Config.bar.taskOrder = ks.concat((Config.bar.taskOrder || []).filter(k => !ks.includes(k))).slice(0, 64);
        dragKey = "";
        dragShift = 0;
        sync();
    }
    // a click on a window: back if minimized, minimized if in front, else to the front
    function activate(w, fromPreview) {
        preview.visible = false;
        peek(-1);
        if (Theme.desktop10) {
            w = list.find(current => current.id === w.id);
            if (!w)
                return;
        }
        // a window rolled up into its title (angel-niri's Desktop) comes back whole
        if (w.is_shaded) {
            Niri.action("SetWindowFlags", {
                "id": w.id,
                "shaded": false
            });
            if (!Minimize.isMinimized(w)) {
                if (!w.is_focused)
                    Niri.focusWindow(w.id);
                return;
            }
        }
        // back on this bar's screen, not wherever the focus is (DP-1 may be on air); Desktop 10's
        // one taskbar has every screen's windows: back on its own
        if (Minimize.isMinimized(w))
            Minimize.restore(w.id, false, Theme.desktop10 ? Minimize.outputOf(w) || root.screenName : root.screenName);
        else if ((w.is_focused || Niri.focusedWindowId === -1 && Niri.focusLostId === w.id && Date.now() - Niri.focusLostAt < 1000) && !(Theme.desktop10 && fromPreview))
            Minimize.request(w.id, "bar");
        else
            Niri.focusWindow(w.id);
    }
    // the pictures: after resting on a button a moment, at once while they already show
    property Item hoverBtn: null
    function hovering(btn, on) {
        if (on) {
            if (!Theme.desktop10) {
                peekOff.stop();
                peekWait.restart();
            }
            hoverBtn = btn;
            if (preview.visible && preview.anchorItem !== btn)
                showPreview(btn, false);
            else if (!preview.visible)
                dwell.restart();
        } else if (hoverBtn === btn) {
            hoverBtn = null;
            dwell.stop();
            leave.restart();
            peekWait.stop();
            peekOff.restart();
        }
    }
    // Aero Peek (angel-niri peek-window): resting on the button of an app with one window, or on a
    // window's picture, melts the other windows of its screen away; off the button and the
    // pictures, or a click, they come back
    property int peekId: -1
    // an older angel-niri answers Err: no more asking
    property bool peekKnown: true
    function peek(id) {
        if (!Niri.nativeMinimize || !peekKnown || id === peekId)
            return;
        peekId = id;
        Niri.request({
            "Action": {
                "PeekWindow": id >= 0 ? {
                    "id": id
                } : {}
            }
        }, (ok, err) => {
            if (err)
                peekKnown = false;
        }, true);
    }
    Timer {
        id: peekWait
        interval: 700
        onTriggered: if (root.hoverBtn && root.hoverBtn.wins.length === 1 && !root.hoverBtn.ghost)
            root.peek(root.hoverBtn.wins[0].id)
    }
    Timer {
        id: peekOff
        interval: 150
        onTriggered: if (!preview.peekWin)
            root.peek(-1)
    }
    Component.onDestruction: peek(-1)
    function showPreview(btn, pin) {
        dwell.stop();
        if (btn.ghost || root.dragKey !== "")
            return;
        if (Theme.desktop10 && pin && preview.visible && preview.pinned && preview.anchorItem === btn) {
            preview.visible = false;
            return;
        }
        if (preview.anchorItem !== btn)
            preview.visible = false;
        leave.stop();
        preview.anchorItem = btn;
        preview.wins = btn.wins;
        preview.pinned = pin;
        preview.visible = true;
    }
    Timer {
        id: dwell
        interval: 450
        onTriggered: if (root.hoverBtn)
            root.showPreview(root.hoverBtn, false)
    }
    Timer {
        id: leave
        interval: 300
        onTriggered: if (!root.hoverBtn && !preview.hovered)
            preview.visible = false
    }
    TaskPreview {
        id: preview
        outputName: root.screenName
        above: root.above
        onHoveredChanged: if (!hovered)
            leave.restart()
        onPicked: w => root.activate(w, true)
        // as Windows: the pointer passing over a picture on its way melts nothing — only resting
        // on it a moment; once a window is peeked, the next picture swaps at once
        onPeekWinChanged: {
            peekOff.stop();
            tileWait.stop();
            if (!peekWin)
                peekOff.restart();
            else if (root.peekId >= 0)
                root.peek(peekWin.id);
            else
                tileWait.restart();
        }
    }
    Timer {
        id: tileWait
        interval: 500
        onTriggered: if (preview.peekWin)
            root.peek(preview.peekWin.id)
    }
    readonly property int spacing: Theme.desktop10 ? 0 : Theme.u * 2
    readonly property int iconWidth: height
    // a title button narrower than this shows two letters and an ellipsis — use icons instead
    readonly property int labelMin: Theme.u * Math.max(28, Config.bar.taskMinWidth)
    readonly property int maxW: Theme.u * Math.max(28, Config.bar.taskMinWidth, Config.bar.taskMaxWidth)
    readonly property real share: count ? (width - (count - 1) * spacing) / count : 0
    readonly property bool labels: !iconsOnly && !vertical && share >= labelMin
    readonly property int buttonWidth: vertical ? width : labels ? Math.min(maxW, Math.floor(share)) : iconWidth
    readonly property real rowWidth: count * buttonWidth + Math.max(0, count - 1) * spacing
    readonly property real colHeight: count * cellH + Math.max(0, count - 1) * spacing
    readonly property bool overflow: vertical ? colHeight > height + 0.5 : rowWidth > width + 0.5
    // as wide as the buttons want to be (Settings → Bar → "Windows" width: compact)
    readonly property real naturalWidth: count * (iconsOnly ? iconWidth : maxW) + Math.max(0, count - 1) * spacing
    readonly property real naturalHeight: colHeight

    clip: true

    function scrollBy(dx) {
        if (vertical)
            return;
        const max = Math.max(0, flick.contentWidth - flick.width);
        glide.stop();
        glide.to = Math.max(0, Math.min(max, flick.contentX + dx));
        glide.start();
    }
    // keep the focused window's button in view when the row scrolls
    function reveal() {
        if (!overflow || vertical)
            return;
        const i = rowIndex(keys.find(k => (byKey[k] || []).some(w => w.is_focused)) || "");
        if (i < 0)
            return;
        const x0 = i * (buttonWidth + spacing), x1 = x0 + buttonWidth;
        if (x0 < flick.contentX)
            scrollBy(x0 - flick.contentX - Theme.u * 8);
        else if (x1 > flick.contentX + flick.width)
            scrollBy(x1 - flick.contentX - flick.width + Theme.u * 8);
    }
    Component.onCompleted: sync()
    onOverflowChanged: if (!overflow) {
        flick.contentX = 0;
        flick.contentY = 0;
    }

    NumberAnimation {
        id: glide
        target: flick
        property: "contentX"
        duration: Motion.ms(140)
        easing.type: Easing.OutCubic
    }

    WindowMenu {
        id: menu
        anchorItem: root
        above: root.above
    }

    PxMenu {
        id: pinMenu
        parentWindow: root.QsWindow.window
        kind: "panel"
        anchor.edges: Edges.Top | Edges.Left
        anchor.gravity: Edges.Top | Edges.Right
    }

    Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: root.vertical ? width : root.rowWidth
        contentHeight: root.vertical ? root.colHeight : height
        interactive: root.overflow
        flickableDirection: root.vertical ? Flickable.VerticalFlick : Flickable.HorizontalFlick
        boundsBehavior: Flickable.StopAtBounds
        pixelAligned: true

        // a row; upright, a column — each button at its index, gliding there while one is dragged
        Item {
            id: row
            width: flick.contentWidth
            height: flick.contentHeight

            Repeater {
                model: rows
                PxButton {
                    id: btn
                    // the app's windows; the one it stands for: in front, else the first. None: a
                    // pinned app not running — a click starts it
                    required property string appKey
                    required property int index
                    readonly property var wins: root.byKey[appKey] || []
                    readonly property var win: wins.find(w => w.is_focused) || wins[0] || null
                    readonly property bool ghost: !win
                    readonly property bool group: wins.length > 1
                    readonly property bool held: root.dragKey === appKey
                    readonly property var entry: ghost ? AppLookup.entry(appKey) : null
                    readonly property string title: win ? Niri.titleOf(win) || win.app_id || "?" : entry ? entry.name : appKey
                    Accessible.name: title
                    Accessible.description: Theme.desktop10 && group ? I18n.t("Окон", "Windows") + " " + wins.length : ghost ? I18n.t("Закреплено", "Pinned") : minimized ? I18n.t("Свёрнуто", "Minimized") : checked ? I18n.t("Активное окно", "Active window") : I18n.t("Открыто", "Open")
                    x: root.vertical ? 0 : index * root.step
                    y: root.vertical ? index * root.step : 0
                    z: held ? 1 : 0
                    transform: Translate {
                        x: btn.held && !root.vertical ? root.dragShift : 0
                        y: btn.held && root.vertical ? root.dragShift : 0
                    }
                    Behavior on x {
                        enabled: root.dragKey !== "" && !btn.held
                        NumberAnimation {
                            duration: Motion.ms(120)
                            easing.type: Easing.OutCubic
                        }
                    }
                    Behavior on y {
                        enabled: root.dragKey !== "" && !btn.held
                        NumberAnimation {
                            duration: Motion.ms(120)
                            easing.type: Easing.OutCubic
                        }
                    }
                    width: root.buttonWidth
                    height: root.vertical ? root.cellH : flick.height
                    barInk: root.barInk
                    flatChrome: Theme.desktop10
                    bare: Theme.desktop10
                    // At rest only the underline splits. Both faces light up together.
                    Rectangle {
                        id: running
                        visible: Theme.desktop10
                        readonly property bool hot: over.hovered || (preview.visible && preview.anchorItem === btn)
                        readonly property int inset: hot || btn.checked ? 1 : 5
                        readonly property int tail: btn.group ? 5 : 0
                        width: btn.width - (btn.group ? tail + 2 : 0)
                        height: btn.height
                        color: Qt.alpha(Theme.text, btn.pressed ? 0.24 : btn.checked ? (hot ? 0.22 : 0.16) : hot ? 0.11 : 0)
                        Rectangle {
                            x: parent.width + 2
                            width: running.tail
                            height: parent.height
                            color: parent.color
                            opacity: 0.55
                        }
                        Rectangle {
                            visible: !btn.ghost
                            x: running.inset
                            anchors.bottom: parent.bottom
                            width: parent.width - 2 * running.inset
                            height: 2
                            color: Theme.accent
                            Rectangle {
                                x: parent.width + 2
                                width: running.tail
                                height: parent.height
                                color: parent.color
                            }
                        }
                    }
                    checked: !!win && win.is_focused
                    DragHandler {
                        enabled: root.stable
                        target: null
                        xAxis.enabled: !root.vertical
                        yAxis.enabled: root.vertical
                        onActiveChanged: active ? root.startDrag(btn.appKey) : root.letGo()
                        onTranslationChanged: if (active)
                            root.dragTo(btn.appKey, root.vertical ? translation.y : translation.x)
                    }
                    // a file or text dragged onto it: after a moment its window comes up, as in Windows
                    DropArea {
                        anchors.fill: parent
                        enabled: !btn.ghost
                        onEntered: raise.restart()
                        onExited: raise.stop()
                    }
                    Timer {
                        id: raise
                        interval: 500
                        onTriggered: if (btn.win)
                            Minimize.isMinimized(btn.win) ? Minimize.restore(btn.win.id, false, Theme.desktop10 ? Minimize.outputOf(btn.win) || root.screenName : root.screenName) : Niri.focusWindow(btn.win.id)
                    }
                    // the pointer anywhere on the button, × included: the ×'s own MouseArea takes the
                    // hover from btn.hovered (a sibling), and hiding the × on that made it flicker
                    HoverHandler {
                        id: over
                        onHoveredChanged: if (!btn.ghost || !hovered)
                            root.hovering(btn, hovered)
                    }
                    middleButton: true
                    readonly property bool minimized: !ghost && wins.every(w => Minimize.isMinimized(w))
                    // where it is on the screen, for the pixel genie (services/Minimize.dockSlots,
                    // MacMinimizeFx): every window of the app lands here
                    function report() {
                        // its window's place from the layer-shell anchors, as BarLyrics.screenPoint()
                        const w = btn.QsWindow.window;
                        if (!w || !w.screen)
                            return;
                        const p = btn.mapToItem(null, btn.width / 2, btn.height / 2);
                        const a = w.anchors || {}, m = w.margins || {};
                        const sw = w.screen.width, sh = w.screen.height;
                        const wx = a.left ? (m.left || 0) : a.right ? sw - w.width - (m.right || 0) : (sw - w.width) / 2;
                        const wy = a.top ? (m.top || 0) : a.bottom ? sh - w.height - (m.bottom || 0) : (sh - w.height) / 2;
                        const at = [wx + p.x, wy + p.y, Math.min(btn.width, btn.height)];
                        for (const v of btn.wins)
                            Minimize.dockSlots[root.screenName + "|@w" + v.id] = at;
                        // Desktop 10 on angel-niri: the whole button, for niri's own minimizing
                        if (Theme.desktop10 && btn.wins.length)
                            Minimize.noteTarget(root.screenName, btn.wins.map(v => v.id), [at[0] - btn.width / 2, at[1] - btn.height / 2, btn.width, btn.height]);
                    }
                    onXChanged: report()
                    onYChanged: report()
                    onWidthChanged: report()
                    onWinsChanged: report()
                    Component.onCompleted: report()
                    // the bar may have slid under it (the section moved, Start or the hearts grew):
                    // the place is asked again right before a window flies
                    Connections {
                        target: Minimize
                        function onSlotsWanted(output) {
                            if (output === root.screenName)
                                btn.report();
                        }
                    }
                    Connections {
                        target: flick
                        function onContentXChanged() {
                            btn.report();
                        }
                        function onContentYChanged() {
                            btn.report();
                        }
                    }
                    opacity: minimized && !root.pixelTasks && !Theme.desktop10 ? 0.5 : 1
                    onClicked: {
                        dwell.stop();
                        if (Theme.desktop10 && (btn.clickModifiers & Qt.ShiftModifier)) {
                            preview.visible = false;
                            root.launch(appKey);
                            return;
                        }
                        if (ghost)
                            root.launchOrShow(appKey);
                        else if (group)
                            root.showPreview(btn, true);
                        else
                            root.activate(win);
                    }
                    // closing from a button closes what it stands for: a group of an app's windows all
                    function closeAll() {
                        for (const w of wins)
                            Niri.closeWindow(w.id);
                    }
                    // On Desktop 10 the wheel click closes a thumbnail, never the entire group.
                    onMiddleClicked: if (ghost || (Theme.desktop10 && group)) {
                        dwell.stop();
                        preview.visible = false;
                        root.launch(appKey);
                    } else if (Config.bar.taskMiddleClose)
                        closeAll()
                    onRightClicked: {
                        dwell.stop();
                        preview.visible = false;
                        // a pinned app not running: no window to act on, the click unpins it
                        if (ghost) {
                            if (Theme.desktop10) {
                                const p = btn.mapToItem(null, 0, 0);
                                pinMenu.popup([StartApps.taskPinEntry(btn.appKey), StartApps.monitorEntry(btn.appKey)], "", p.x, p.y);
                            } else
                                root.unpin(appKey);
                            return;
                        }
                        const mode = Theme.desktop10 ? "menu" : Config.bar.taskRightClick || "menu";
                        if (mode === "close")
                            btn.closeAll();
                        else if (mode === "menu") {
                            const current = Niri.windows.find(w => w.id === win.id);
                            if (current)
                                menu.openFor(btn, current);
                        }
                    }

                    AppIcon {
                        id: ico
                        x: Theme.desktop10 ? Math.round((running.width - width) / 2) : (root.labels ? Theme.u * 4 : (btn.width - width) / 2) + (btn.down && !root.barInk ? Theme.u : 0)
                        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                        anchors.verticalCenterOffset: (btn.down && !root.barInk && !Theme.desktop10 ? Theme.u : 0) - (root.pixelTasks && btn.group && !root.labels ? Theme.u * 2 : 0)
                        appId: btn.win ? btn.win.app_id || "" : btn.appKey
                        pid: btn.win ? btn.win.pid || 0 : 0
                        size: Theme.desktop10 ? Math.round(btn.height * 0.56) : root.labels ? Theme.u * 8 : Math.max(Theme.u * 8, btn.height - Theme.u * 6)
                        opacity: root.pixelTasks && btn.minimized ? 0.55 : 1
                        tint: !Theme.desktop10 && Config.bar.tintTasks && !btn.checked ? Config.bar.trayTint : "off"
                        hellBar: root.barInk
                    }
                    PxText {
                        visible: root.labels
                        anchors.left: ico.right
                        anchors.leftMargin: Theme.u * 3
                        anchors.right: parent.right
                        anchors.rightMargin: closeX.visible ? closeX.width + Theme.u * 4 : Theme.u * 4
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: btn.down && !root.barInk ? Theme.u : 0
                        text: btn.title
                        elide: Text.ElideRight
                        font.bold: btn.checked
                        readonly property bool urgent: !!btn.win && btn.win.is_urgent
                        color: root.barInk ? (urgent ? Theme.hellAccent : btn.ghost ? Theme.hellTextDim : Theme.hellText) : urgent ? Theme.danger : btn.ghost || (root.pixelTasks && btn.minimized) ? Theme.textDim : Theme.text
                    }
                    // the window's cobweb (services/Cobweb): its corner, under the ×
                    CobwebBadge {
                        ids: btn.wins.map(w => w.id)
                        hovered: over.hovered
                        pixel: Math.max(1, Math.round(Theme.u / 2))
                        x: btn.width - width - Theme.u
                        y: Theme.u
                    }
                    // × on hover (Settings → Bar → Closing windows)
                    Rectangle {
                        id: closeX
                        visible: Config.bar.taskHoverClose && over.hovered && !btn.group && !btn.ghost
                        readonly property int s: root.labels ? Theme.u * 9 : Theme.u * 7
                        width: s
                        height: s
                        x: btn.width - width - Theme.u * 2
                        y: root.labels ? (btn.height - height) / 2 : Theme.u * 2
                        color: xm.containsMouse ? Theme.danger : Qt.alpha(Theme.face, 0.85)
                        border.width: Math.max(1, Theme.u / 2)
                        border.color: Theme.edge
                        PxIcon {
                            anchors.centerIn: parent
                            name: "close"
                            pixel: Math.max(1, Theme.u - 1)
                            ink: xm.containsMouse ? "#ffffff" : Theme.text
                        }
                        MouseArea {
                            id: xm
                            anchors.fill: parent
                            anchors.margins: -Theme.u
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Niri.closeWindow(btn.win.id)
                        }
                    }
                    // Up to four marks for the app's windows. The wheel moves the highlight.
                    Item {
                        id: segs
                        visible: btn.group && !Theme.desktop10
                        readonly property int n: Math.min(4, btn.wins.length)
                        readonly property int front: btn.win && btn.win.is_focused ? Math.min(n - 1, btn.wins.indexOf(btn.win)) : -1
                        readonly property int w: root.pixelTasks ? Theme.u : Math.floor((btn.width - Theme.u * 4 - (n - 1) * Theme.u) / Math.max(1, n))
                        x: root.pixelTasks ? Math.round((btn.width - n * w - (n - 1) * Theme.u) / 2) : Theme.u * 2
                        y: btn.height - Theme.u * (root.pixelTasks ? 3 : 2)
                        Repeater {
                            model: segs.n
                            Rectangle {
                                required property int index
                                x: index * (segs.w + Theme.u)
                                width: segs.w
                                height: Theme.u
                                color: Qt.alpha(root.barInk ? Theme.hellText : Theme.text, 0.45)
                            }
                        }
                        Rectangle {
                            visible: segs.front >= 0
                            x: Math.max(0, segs.front) * (segs.w + Theme.u)
                            width: segs.w
                            height: Theme.u
                            color: root.barInk ? Theme.hellAccent : Theme.accent
                            Behavior on x {
                                NumberAnimation {
                                    duration: Motion.ms(140)
                                    easing.type: Easing.OutCubic
                                }
                            }
                        }
                    }
                    // the wheel on a group: its windows in turn, each to the front
                    WheelHandler {
                        enabled: btn.group
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        property real acc: 0
                        onWheel: e => {
                            acc += e.angleDelta.y || e.angleDelta.x;
                            if (Math.abs(acc) < 120)
                                return;
                            const dir = acc < 0 ? 1 : -1;
                            acc = 0;
                            const ws = btn.wins, i = btn.win && btn.win.is_focused ? ws.indexOf(btn.win) : -1;
                            const w = ws[(i + dir + ws.length) % ws.length];
                            root.activate(w);
                            root.flash(w.id);
                            Sounds.play("windowCycle");
                        }
                    }
                }
            }
        }
    }

    // the window the wheel brought forward: its frame blinks twice, dim, in pixels (not while it
    // comes back from minimized — that flies in on its own — nor when motion is calm)
    property rect flashRect
    function flash(id) {
        const s = Shell.screenByName(screenName);
        const w = Niri.windows.find(win => win.id === id);
        const r = !Motion.calm && s && w && !Minimize.isMinimized(w) ? Minimize.rectOf(w, screenName) : null;
        if (!r)
            return;
        flashRect = Qt.rect(r[0] - s.x, r[1] - s.y, r[2], r[3]);
        blink.restart();
    }
    LazyLoader {
        active: blink.running
        source: Qt.resolvedUrl("WindowFlash.qml")
        onItemChanged: if (item)
            item.host = root
    }
    property bool flashOn: false
    SequentialAnimation {
        id: blink
        // the overlay comes up first, so the first blink isn't lost to it
        PauseAnimation {
            duration: 40
        }
        PropertyAction {
            target: root
            property: "flashOn"
            value: true
        }
        PauseAnimation {
            duration: 70
        }
        PropertyAction {
            target: root
            property: "flashOn"
            value: false
        }
        PauseAnimation {
            duration: 70
        }
        PropertyAction {
            target: root
            property: "flashOn"
            value: true
        }
        PauseAnimation {
            duration: 70
        }
        PropertyAction {
            target: root
            property: "flashOn"
            value: false
        }
    }

    // wheel scrolls the row sideways once it overflows
    WheelHandler {
        enabled: root.overflow && !root.vertical
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: e => {
            const d = e.pixelDelta.x !== 0 ? -e.pixelDelta.x : e.pixelDelta.y !== 0 ? -e.pixelDelta.y : -(e.angleDelta.y || e.angleDelta.x) / 120 * (root.buttonWidth + root.spacing);
            root.scrollBy(d);
        }
    }

    // edge arrows while there is more to see on that side
    Repeater {
        model: [-1, 1]
        PxButton {
            required property int modelData
            visible: root.overflow && !root.vertical && (modelData < 0 ? flick.contentX > 1 : flick.contentX < flick.contentWidth - flick.width - 1)
            compact: true
            icon: modelData < 0 ? "arrowLeft" : "arrowRight"
            Accessible.name: modelData < 0 ? I18n.t("Окна левее", "Windows to the left") : I18n.t("Окна правее", "Windows to the right")
            iconPixel: Math.max(1, Theme.u - 1)
            width: Theme.u * 8
            height: root.height
            x: modelData < 0 ? 0 : root.width - width
            onClicked: root.scrollBy(modelData * Math.max(root.buttonWidth + root.spacing, flick.width * 0.6))
        }
    }
}
