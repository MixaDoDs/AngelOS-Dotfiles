import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import qs.config
import qs.services
import "engine.js" as E
import "shop.js" as Shop

Item {
    id: root
    required property bool interactive

    readonly property string base: Quickshell.shellDir + "/modules/happiness/data/"
    readonly property string url: "file://" + base
    property var info: null
    property int frame: 0
    property int count: 0
    property bool ready: false
    signal leaveRequested()
    property bool figurePressed: false
    property bool hoverFigure: false
    property bool inRoom: false
    readonly property var figure: info ? info.figure : null

    // камера и режимы
    property real camX: 648
    property real camV: 0
    property real zoomT: 0
    readonly property bool inClose: zoomT > 0.999
    property int monitorRepairSeconds: 0
    property real wake: 0
    property real lid: 0

    // ввод
    property int hover: -1
    property int pressItem: -1
    property bool holding: false
    property bool rotating: false
    property bool hoverDesk: false
    property var inspectItem: null
    property real inspectYaw: 0
    property bool pressMonitor: false
    property point pressAt: Qt.point(0, 0)
    property real edgeSince: -1
    property int edgeDir: 0
    property real edgeProgress: 0
    property bool mouseHeld: false
    property bool mouseMoved: false
    property bool backPressed: false
    property bool hoverBack: false
    readonly property rect backRect: Qt.rect(28, 34, 96, 24)
    property bool hoverMouse: false
    property point lastU: Qt.point(0, 0)
    property point pointer: Qt.point(-1, -1)
    property int dropHint: -1
    property string socketHint: ""
    property var laundryDrop: null
    property real laundryProgress: 1
    property var shardBurst: null
    property real shatterProgress: 1

    readonly property real k: Math.min(width / 640, height / 360)
    readonly property var cu: info ? info.closeup : null

    FileView { id: dataFile; path: root.base + "data.json"; blockLoading: true }
    FileView {
        id: saveFile
        path: Happiness.savePath
        blockLoading: true; atomicWrites: true; printErrors: false
    }

    function now() { return Date.now(); }

    Component.onCompleted: {
        try {
            info = JSON.parse(dataFile.text());
            E.init(info);
        } catch (error) {
            console.warn("Happiness:", error);
            leaveRequested();
            return;
        }
        var t = "";
        try { t = saveFile.text(); } catch (e) {}
        if (t && E.restore(t)) camX = E.S.cam ?? 648;
        else E.fresh(Math.floor(Math.random() * 1e9));
        count = E.items.length;
        ready = true;
        enterRoom();
    }

    function enterRoom() {
        inRoom = true;
        const firstFromDesktop = !E.S.desktopIntroduced;
        E.S.desktopIntroduced = true;
        E.setDesktop(true, Happiness.output);
        if (!E.S.woke || firstFromDesktop) {
            E.S.woke = true;
            startWake();
        } else {
            lid = 1;
            skipWake();
        }
        save(true);
    }

    function pause(keepRoom) {
        if (!ready) return;
        cancelPointer();
        saveSoon.stop();
        inRoom = false;
        E.setDesktop(keepRoom, Happiness.output);
        save(true);
    }

    onInteractiveChanged: {
        if (!interactive && ready && inRoom) {
            cancelPointer();
            saveSoon.stop();
            save();
        }
    }
    onKChanged: if (ready) cancelPointer()

    function save(blocking) {
        if (!E.S) return;
        E.S.cam = Math.round(camX);
        saveFile.blockWrites = !!blocking;
        saveFile.setText(E.snapshot());
    }
    Timer { id: saveSoon; interval: 700; onTriggered: root.save() }

    Timer {
        running: { root.frame; return root.inRoom && root.ready && E.S.broken; }
        interval: 250
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            const time = root.now();
            root.monitorRepairSeconds = Math.max(0, Math.ceil((E.S.repairAt - time) / 1000));
            if (E.repairMonitor(time)) {
                root.frame++;
                saveSoon.restart();
            }
        }
    }

    NumberAnimation {
        id: tuckLaundry
        target: root; property: "laundryProgress"; to: 1; duration: 240
        easing.type: Easing.OutCubic
        onFinished: root.laundryDrop = null
    }
    NumberAnimation {
        id: scatterShards
        target: root; property: "shatterProgress"; to: 1; duration: 380
        onFinished: root.shardBurst = null
    }

    function animateLaundry(it, basket) {
        const piece = E.spriteRect(it), target = E.spriteRect(basket);
        laundryDrop = {id: basket.id, before: basket.form, sprite: E.visualForm(it),
                       x: it.x + piece[0], y: E.top(it) + piece[1], w: piece[2], h: piece[3],
                       destX: basket.x + target[0] + target[2] / 2,
                       destY: E.top(basket) + target[1] + target[3] * 0.45,
                       z: E.z(basket) + 0.25};
        laundryProgress = 0;
        tuckLaundry.restart();
    }

    function spriteFor(it) {
        return laundryDrop && laundryDrop.id === it.id && laundryProgress < 0.82 ? laundryDrop.before : E.visualForm(it);
    }

    function shardsOpacity(index) {
        return shardBurst && shardBurst.i === index ? Math.max(0, (shatterProgress - 0.65) / 0.35) : 1;
    }

    // ── пробуждение: размыто и ярко, моргание, резкость возвращается ──
    function startWake() { wake = 1; lid = 1; wakeAnim.restart(); }
    SequentialAnimation {
        id: wakeAnim
        NumberAnimation { target: root; property: "lid"; to: 0.15; duration: 700; easing.type: Easing.OutQuad }
        NumberAnimation { target: root; property: "lid"; to: 1; duration: 260; easing.type: Easing.InQuad }
        PauseAnimation { duration: 280 }
        ParallelAnimation {
            NumberAnimation { target: root; property: "lid"; to: 0.3; duration: 600; easing.type: Easing.OutQuad }
            NumberAnimation { target: root; property: "wake"; to: 0.55; duration: 900 }
        }
        NumberAnimation { target: root; property: "lid"; to: 1; duration: 200; easing.type: Easing.InQuad }
        ParallelAnimation {
            NumberAnimation { target: root; property: "lid"; to: 0; duration: 900; easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "wake"; to: 0; duration: 2200; easing.type: Easing.OutCubic }
        }
    }
    function skipWake() { wakeAnim.stop(); lidSkip.restart(); }
    ParallelAnimation {
        id: lidSkip
        NumberAnimation { target: root; property: "lid"; to: 0; duration: 250 }
        NumberAnimation { target: root; property: "wake"; to: 0; duration: 400 }
    }

    // ── приближение к столу ──
    NumberAnimation { id: zoomIn; target: root; property: "zoomT"; to: 1; duration: 650; easing.type: Easing.InOutQuad
        onFinished: root.save() }
    NumberAnimation { id: zoomOut; target: root; property: "zoomT"; to: 0; duration: 480; easing.type: Easing.InOutQuad }

    function leaveCloseup() {
        if (zoomT <= 0 && !zoomIn.running) return false;
        cancelPointer();
        zoomIn.stop();
        zoomOut.restart();
        return true;
    }

    function viewRect() {
        var r0 = [camX, 8, 640, 360];
        if (!cu || zoomT <= 0) return r0;
        var s = cu.scale, r1 = [cu.rect[0] + 8 / s, cu.rect[1] + 8 / s, 640 / s, 360 / s];
        var t = zoomT;
        return [r0[0] + (r1[0] - r0[0]) * t, r0[1] + (r1[1] - r0[1]) * t, r0[2] + (r1[2] - r0[2]) * t, r0[3] + (r1[3] - r0[3]) * t];
    }

    // ── кадр ──
    FrameAnimation {
        running: root.ready && root.inRoom && root.interactive
        onTriggered: root.tick(Math.min(frameTime, 0.05))
    }
    property real acc: 0
    function tick(dt) {
        var changed = false;
        if (E.held >= 0) changed = true;
        acc += dt;
        while (acc >= 1 / 120) {
            var r = E.step(1 / 120);
            acc -= 1 / 120;
            if (r.active) changed = true;
            for (var i = 0; i < r.events.length; i++) onEvent(r.events[i]);
        }
        // осмотр: задержка у края, плавный разгон, быстрое затихание
        var want = 0;
        if (edgeDir !== 0 && zoomT === 0 && wake < 0.05 && !rotating && !inspectItem) {
            var elapsed = now() - edgeSince;
            edgeProgress = Math.min(1, elapsed / 550);
            if (elapsed > 550) want = edgeDir * Math.min(260, (elapsed - 550) * 0.6);
        } else edgeProgress = 0;
        camV += (want - camV) * (want === 0 ? 0.35 : 0.12);
        if (Math.abs(camV) > 0.5) {
            camX = Math.max(0, Math.min(1936 - 640, camX + camV * dt));
            if (holding && !rotating) moveItem(pointer);
            changed = true;
        } else if (camV !== 0) { camV = 0; saveSoon.restart(); }
        if (changed) frame++;
    }

    function onEvent(ev) {
        if (ev.type === "break") Sounds.playSoft("crack", 0.5);
        if (ev.type === "hit") Sounds.playSoft("deskKnock", 0.38);
        if (ev.type === "shatter") {
            shardBurst = ev;
            shatterProgress = 0;
            scatterShards.restart();
            Sounds.playSoft("shatter", 0.42);
        }
        if (ev.type === "spill") console.log("happiness: пролито у", Math.round(ev.x), Math.round(ev.y));
        if (ev.type === "slip") {
            holding = rotating = false;
            pressItem = -1;
            dropHint = -1;
            socketHint = "";
        }
        if (ev.type === "thud") Sounds.playSoft("deskKnock", 0.75);
        if (ev.type === "rest" || ev.type === "break" || ev.type === "spill" || ev.type === "slip"
                || ev.type === "shatter") saveSoon.restart();
    }

    // ── координаты ──
    function toStage(mx, my) { return Qt.point((mx - stage.x) / k, (my - stage.y) / k); }
    function toRoom(p) { var r = viewRect(); return Qt.point(r[0] + p.x * r[2] / 640, r[1] + p.y * r[3] / 360); }
    function toClose(p) { return Qt.point(p.x + 8, p.y + 8); }

    function moveItem(p) {
        var c = toRoom(p);
        E.drag(c.x, c.y, now(), camX);
        dropHint = E.dropTarget(c.x, c.y);
        socketHint = E.socketTarget(c.x, c.y) || "";
    }

    function interactionHint() {
        if (inspectItem) return I18n.t("ЛКМ + мышь · вращать    Esc · закрыть", "Drag to rotate    Esc to close");
        if (inClose && E.S.broken)
            return I18n.t("Ремонт монитора · %1 с", "Monitor repair · %1 s").arg(Math.max(1, monitorRepairSeconds));
        if (inClose && (hoverMouse || mouseHeld) && !E.S.broken)
            return I18n.t("Зажми и двигай мышь · щёлкни для выбора", "Drag the mouse · click to select");
        if (hoverFigure && !holding) return I18n.t("Фигурка Ангела · вернуться", "Angel figurine · return");
        if (socketHint) return I18n.t("Вставить в розетку", "Plug into socket");
        const i = holding ? dropHint : hover;
        if (i < 0) {
            if (holding && E.held >= 0 && E.canRotate(E.items[E.held]))
                return I18n.t("Удерживай R и двигай мышь · вращать", "Hold R and move the mouse to rotate");
            return hoverDesk ? I18n.t("Щёлкни и нажми R · осмотреть стол", "Click, then press R to inspect the desk") : "";
        }
        const it = E.items[i];
        if (it.form === "plate_shards") return I18n.t("Собрать осколки", "Gather shards");
        if (it.thing === "trashbag" || it.thing === "laundry_basket") {
            const name = it.thing === "trashbag" ? I18n.t("Пакет для мусора", "Trash bag")
                                                : I18n.t("Корзина для белья", "Laundry basket");
            if (holding) return name + I18n.t(" · отпусти предмет", " · drop the item");
            return E.children(it).length ? name + I18n.t(" · щёлкни, чтобы достать", " · click to take an item") : name;
        }
        return E.canRotate(it) ? I18n.t("R · осмотреть", "R to inspect") : "";
    }

    function cancelPointer() {
        if (holding) E.cancelHold();
        pressItem = hover = dropHint = -1;
        holding = rotating = hoverDesk = mouseHeld = hoverMouse = pressMonitor = hoverFigure = figurePressed = false;
        inspectItem = null;
        tuckLaundry.stop();
        scatterShards.stop();
        laundryDrop = shardBurst = null;
        backPressed = hoverBack = false;
        socketHint = "";
        edgeDir = edgeProgress = camV = 0;
        frame++;
    }

    function onFigure(c) {
        return figure && E.onFigure(c.x, c.y);
    }

    function onDesk(c) {
        const desk = info.surfaces.desk;
        return c.x >= desk.x[0] && c.x <= desk.x[1] &&
            c.y >= desk.y[0] - 2 && c.y <= desk.y[1] + 5;
    }

    function rotateKey(down) {
        if (!ready || !interactive || zoomT > 0 || wake > 0.05) return false;
        if (!down) {
            if (!rotating) return false;
            const c = toRoom(pointer);
            E.reanchor(c.x, c.y, now(), camX);
            rotating = false;
            return true;
        }
        if (inspectItem) {
            inspectItem = null;
            return true;
        }
        if (!holding && pressItem >= 0 && E.canRotate(E.items[pressItem])) {
            const from = toRoom(pressAt);
            E.grab(pressItem, from.x, from.y, now(), camX);
            holding = true;
            hover = -1;
        }
        if (holding) {
            if (E.held < 0 || !E.canRotate(E.items[E.held])) return false;
            rotating = true;
            edgeProgress = camV = 0;
            dropHint = -1;
            socketHint = "";
            frame++;
            return true;
        }
        const item = hover >= 0 ? E.items[hover] : null;
        if (!item && hoverDesk) {
            zoomIn.restart();
            return true;
        }
        if (!E.canRotate(item)) return false;
        inspectYaw = E.itemYaw(item);
        camV = edgeProgress = 0;
        inspectItem = item;
        frame++;
        return true;
    }

    function handleEscape() {
        if (inspectItem || holding) {
            cancelPointer();
            return true;
        }
        return leaveCloseup();
    }

    function onMouseSprite(u) {
        var m = cu.mouse, lx = Math.floor(u.x - E.S.mouse[0]), ly = Math.floor(u.y - E.S.mouse[1]);
        return lx >= 0 && ly >= 0 && lx < m.w && ly < m.h && m.bits[ly * m.w + lx] === 1;
    }

    function screenClick() {
        const width = cu.screen[2] - cu.screen[0], height = cu.screen[3] - cu.screen[1];
        const bought = Shop.hasCactus(E.S);
        if (Shop.click(E.S, Math.round(E.S.cursor[0] * (width - 1)), Math.round(E.S.cursor[1] * (height - 1)))) {
            frame++;
            if (!bought && Shop.hasCactus(E.S)) {
                saveSoon.stop();
                save(true);
            } else saveSoon.restart();
        }
    }

    // Input arrives from the desktop surface in the same screen coordinates.
    readonly property int pointerCursor: holding || mouseHeld ? Qt.ClosedHandCursor
        : hoverFigure || hoverBack ? Qt.PointingHandCursor
        : hover >= 0 || hoverMouse ? Qt.OpenHandCursor : Qt.ArrowCursor

    function hitsBack(p) {
        return p.x >= backRect.x && p.x <= backRect.x + backRect.width
            && p.y >= backRect.y && p.y <= backRect.y + backRect.height;
    }

    function pressPointer(mx, my) {
        if (!ready || !interactive) return false;
        const p = toStage(mx, my);
        if (p.x < 0 || p.x >= 640 || p.y < 0 || p.y >= 360) return false;
        if (wake > 0.05) { skipWake(); return false; }
        pointer = pressAt = p;
        if (inspectItem) return true;
        if (inClose) {
            if (hitsBack(p)) { backPressed = true; return true; }
            const u = toClose(p);
            if (!onMouseSprite(u)) return false;
            mouseHeld = true;
            mouseMoved = false;
            lastU = u;
            return true;
        }
        if (zoomT > 0) return false;
        const c = toRoom(p);
        figurePressed = onFigure(c);
        if (figurePressed) return true;
        pressItem = E.hitAt(c.x, c.y);
        pressMonitor = pressItem < 0 && E.onMonitor(c.x, c.y);
        hoverDesk = pressItem < 0 && !pressMonitor && !!onDesk(c);
        return pressItem >= 0 || pressMonitor || hoverDesk;
    }

    function movePointer(mx, my, leftDown) {
        if (!ready || !interactive) return;
        const p = toStage(mx, my);
        const dx = p.x - pointer.x, dy = p.y - pointer.y;
        pointer = p;
        if (inspectItem) {
            if (leftDown) inspectYaw += dx * 0.022;
            return;
        }
        if (rotating) {
            if (leftDown && E.rotateHeld(dx, dy)) frame++;
            return;
        }
        const d = p.y < 0 || p.y >= 360 ? 0 : p.x < 14 ? -1 : p.x > 626 ? 1 : 0;
        if (d !== edgeDir) { edgeDir = d; edgeSince = now(); }
        if (inClose) {
            const u = toClose(p);
            hoverBack = !mouseHeld && hitsBack(p);
            hoverMouse = !mouseHeld && onMouseSprite(u);
            if (mouseHeld) {
                if (u.x === lastU.x && u.y === lastU.y) return;
                mouseMoved = true;
                E.moveMouse(u.x - lastU.x, u.y - lastU.y);
                lastU = u;
                frame++;
            }
            return;
        }
        if (zoomT > 0) return;
        const c = toRoom(p);
        if (pressItem >= 0 && E.items[pressItem].form !== "plate_shards" && !holding && leftDown
                && Math.hypot(p.x - pressAt.x, p.y - pressAt.y) > 3) {
            const from = toRoom(pressAt);
            E.grab(pressItem, from.x, from.y, now(), camX);
            holding = true;
            hover = -1;
        }
        if (holding) { moveItem(p); frame++; return; }
        const overFigure = onFigure(c);
        if (overFigure !== hoverFigure) { hoverFigure = overFigure; frame++; }
        const hit = overFigure ? -1 : E.hitAt(c.x, c.y);
        const desk = !overFigure && hit < 0 && !!onDesk(c);
        if (hit !== hover || desk !== hoverDesk) { hover = hit; hoverDesk = desk; frame++; }
    }

    function releasePointer(mx, my) {
        const p = toStage(mx, my);
        if (inspectItem) return;
        if (p.x < 0 || p.x >= 640 || p.y < 0 || p.y >= 360)
            edgeDir = edgeProgress = 0;
        if (backPressed) {
            backPressed = hoverBack = false;
            if (hitsBack(p)) leaveCloseup();
            return;
        }
        if (figurePressed) {
            figurePressed = false;
            if (onFigure(toRoom(p))) leaveRequested();
            return;
        }
        if (mouseHeld) {
            if (!mouseMoved) screenClick();
            mouseHeld = false;
            saveSoon.restart();
            return;
        }
        if (holding) {
            let c = toRoom(p);
            if (rotating && E.held >= 0) {
                const it = E.items[E.held];
                const wh = E.dims(it);
                c = Qt.point(it.x + wh[0] / 2, E.top(it) + wh[1] / 2);
                E.reanchor(c.x, c.y, now(), camX);
            }
            const dest = E.dropTarget(c.x, c.y);
            const basket = dest >= 0 ? E.items[dest] : null;
            if (basket && basket.thing === "laundry_basket")
                animateLaundry(E.items[E.held], basket);
            E.release(now(), c.x, c.y);
            holding = rotating = false;
            dropHint = -1;
            socketHint = "";
            frame++;
            saveSoon.restart();
        } else if (pressItem >= 0) {
            const it = E.items[pressItem];
            if (it.form === "plate_shards") {
                if (E.hitAt(toRoom(p).x, toRoom(p).y) === pressItem && E.collectShards(it)) {
                    frame++;
                    saveSoon.restart();
                }
            } else if (E.takeStored(it)) {
                frame++;
                saveSoon.restart();
            } else if (it.mode === "rest" && !E.heavy(it)
                       && it.thing !== "trashbag" && it.thing !== "laundry_basket") {
                it.mode = "fly";
                it.vh = 70;
                it.thrown = false;
            }
        } else if (pressMonitor) {
            hover = -1;
            zoomOut.stop();
            zoomIn.restart();
        }
        pressItem = -1;
        pressMonitor = false;
    }

    function pointerLeft() {
        if (!holding) edgeDir = 0;
        hover = -1;
        hoverFigure = hoverMouse = hoverBack = hoverDesk = false;
        frame++;
    }

    Rectangle { anchors.fill: parent; color: "#06060c" }

    // ── сцена 640×360 ──
    Item {
        id: stage
        width: 640; height: 360
        x: Math.round((root.width - width * root.k) / 2)
        y: Math.round((root.height - height * root.k) / 2)
        scale: root.k
        transformOrigin: Item.TopLeft
        clip: true
        layer.enabled: true
        layer.textureSize: Qt.size(1280, 720)
        layer.smooth: true
        layer.effect: MultiEffect {
            blurEnabled: root.wake > 0.01
            blur: root.wake
            blurMax: 40
            brightness: root.wake * 0.3
            saturation: -root.wake * 0.4
        }

        // панорама
        Item {
            id: pano
            readonly property var r: { root.frame; root.zoomT; root.camX; return root.viewRect(); }
            width: 1936; height: 376
            transformOrigin: Item.TopLeft
            scale: 640 / r[2]
            x: -r[0] * scale
            y: -r[1] * scale
            visible: root.zoomT < 1

            Image { source: root.url + "shell.png"; smooth: false; z: -1000 }
            Image {
                visible: !!root.figure
                source: visible ? root.url + "figure.png" : ""
                x: root.figure ? root.figure.x : 0
                y: root.figure ? root.figure.y : 0
                z: root.figure ? root.figure.y + root.figure.h + 0.6 : 0
                smooth: false
                Image {
                    visible: root.hoverFigure && !root.holding
                    source: root.url + "figure-outline.png"
                    x: -1; y: -1; smooth: false; opacity: 0.75
                }
            }
            Image {
                visible: { root.frame; return root.ready && Shop.hasCactus(E.S); }
                source: visible ? root.url + "cactus-delivery.png" : ""
                x: 756; y: 77; z: 99.4
                smooth: false
            }

            Image {
                readonly property var drop: root.laundryDrop
                readonly property real t: root.laundryProgress
                visible: !!drop
                source: drop ? root.url + "sprites/" + drop.sprite + ".png" : ""
                width: drop ? Math.max(1, Math.round(drop.w * (1 - t * 0.45))) : 0
                height: drop ? Math.max(1, Math.round(drop.h * (1 - t * 0.45))) : 0
                x: drop ? Math.round((drop.x + drop.w / 2) * (1 - t) + drop.destX * t - width / 2) : 0
                y: drop ? Math.round(drop.y * (1 - t) + (drop.destY - height / 2) * t - 5 * Math.sin(t * Math.PI)) : 0
                z: drop ? drop.z : 0
                opacity: Math.max(0, Math.min(1, (1 - t) * 5))
                smooth: false
            }

            Repeater {
                model: root.shardBurst ? [[-25, -3, 11], [-16, -9, 8], [-10, 3, 15], [-3, -6, 13],
                                         [6, 3, 8], [11, -8, 11], [18, -3, 14], [26, 1, 9]] : []
                Image {
                    required property int index
                    required property var modelData
                    readonly property real progress: root.shatterProgress
                    source: root.url + "sprites/plate_shard_" + index % 3 + ".png"
                    x: root.shardBurst ? Math.round(root.shardBurst.x + modelData[0] * progress - width / 2) : 0
                    y: root.shardBurst ? Math.round(root.shardBurst.impactY * (1 - progress)
                                                    + (root.shardBurst.y + modelData[1]) * progress - height
                                                    - modelData[2] * Math.sin(Math.PI * progress)) : 0
                    z: root.shardBurst ? root.shardBurst.y + 0.3 : 0
                    rotation: Math.round(progress * (index % 2 ? -5 : 6)) * 15
                    opacity: Math.min(1, (1 - progress) * 5)
                    smooth: false
                }
            }

            Repeater {
                model: root.ready ? E.S.spills.length + root.frame * 0 : 0
                Image {
                    required property int index
                    readonly property var sp: E.S.spills[index]
                    source: root.url + "puddle.png"; smooth: false
                    x: sp[0] - 13; y: sp[1] - 3; z: sp[1] - 0.6
                }
            }

            Image {
                visible: { root.frame; return root.ready && E.S.broken; }
                readonly property var sc: root.info ? root.info.monitor.screen : [0, 0, 0, 0]
                source: root.url + "broken/screen.png"; smooth: false
                x: sc[0]; y: sc[1]; z: 173
            }
            Image {
                visible: { root.frame; return root.ready && E.S.broken; }
                readonly property var pc: root.info ? root.info.monitor.pc : [0, 0, 0, 0]
                source: root.url + "broken/rgb.png"; smooth: false
                x: pc[0]; y: pc[1]; z: 175
            }

            ScreenUI {
                room: root
                readonly property var sc: root.info ? root.info.monitor.screen : [0, 0, 1, 1]
                readonly property var cs: root.cu ? root.cu.screen : [0, 0, 1, 1]
                x: sc[0]; y: sc[1]
                width: cs[2] - cs[0]; height: cs[3] - cs[1]
                transformOrigin: Item.TopLeft
                scale: (sc[2] - sc[0]) / width
                z: 172.8
            }

            Repeater {
                model: root.info ? root.info.occluders : []
                Image {
                    required property var modelData
                    source: root.url + "occ/" + modelData.name + ".png"; smooth: false
                    x: modelData.x; y: modelData.y; z: modelData.base_y + 0.5
                }
            }

            Shape {
                readonly property var plug: { root.frame; return root.ready ? E.byThing("power_plug") : null; }
                readonly property var strip: { root.frame; return root.ready ? E.byThing("power_strip") : null; }
                readonly property real fromX: { root.frame; return plug ? plug.x + E.dims(plug)[0] / 2 : 0; }
                readonly property real fromY: { root.frame; return plug ? E.top(plug) + E.dims(plug)[1] : 0; }
                readonly property real toX: { root.frame; return strip ? strip.x + 2 : 0; }
                readonly property real toY: { root.frame; return strip ? E.top(strip) + E.dims(strip)[1] : 0; }
                id: cable
                visible: !!plug && !!strip
                z: 240
                ShapePath {
                    strokeColor: "#343344"; strokeWidth: 1.5; fillColor: "transparent"
                    startX: cable.fromX; startY: cable.fromY
                    PathLine { x: cable.fromX + (cable.toX - cable.fromX) * 0.02; y: Math.max(cable.fromY, cable.toY, 303) }
                    PathLine { x: cable.toX - (cable.toX - cable.fromX) * 0.08; y: Math.max(cable.toY + 4, 281) }
                    PathLine { x: cable.toX; y: cable.toY }
                }
            }
            Repeater {
                model: root.info ? Object.keys(root.info.sockets) : []
                Rectangle {
                    required property string modelData
                    readonly property var p: root.info.sockets[modelData]
                    visible: root.socketHint === modelData
                    x: p[0] - 5; y: p[1] - 5; width: 10; height: 10
                    color: "transparent"; border.color: "#dac089"
                    z: 460
                }
            }

            Repeater {
                model: root.count
                Item {
                    id: thing
                    required property int index
                    readonly property var it: E.items[index]
                    readonly property var wh: { root.frame; return E.dims(it); }
                    readonly property var picture: { root.frame; return E.spriteRect(it); }
                    readonly property real floorFactor: { root.frame; return E.floorScale(it); }
                    readonly property string form: { root.frame; return root.spriteFor(it); }
                    x: { root.frame; return Math.round(it.x); }
                    y: { root.frame; return E.top(it); }
                    z: { root.frame; return E.z(it); }
                    visible: { root.frame; return E.visible(it); }
                    width: wh[0]; height: wh[1]

                    Image {     // тень на том, на чём вещь стоит
                        visible: { root.frame; return thing.it.mode !== "hung"; }
                        source: root.url + "shadow/" + thing.form + ".png"
                        smooth: false
                        width: Math.round(implicitWidth * thing.floorFactor)
                        height: Math.max(1, Math.round(implicitHeight * thing.floorFactor))
                        x: Math.round((thing.width - width) / 2)
                        y: { root.frame; return Math.round(thing.it.h + thing.height - height / 2); }
                    }
                    Image {
                        opacity: root.shardsOpacity(thing.index)
                        source: root.url + "sprites/" + thing.form + ".png"
                        rotation: { root.frame; return E.spriteAngle(thing.it); }
                        x: thing.picture[0]; y: thing.picture[1]
                        width: thing.picture[2]; height: thing.picture[3]
                        smooth: false
                    }
                    Image {
                        visible: root.dropHint === thing.index || (root.hover === thing.index && !root.holding)
                        source: root.url + "outline/" + thing.form + ".png"
                        rotation: { root.frame; return E.spriteAngle(thing.it); }
                        smooth: false
                        x: thing.picture[0] - 1; y: thing.picture[1] - 1
                        width: thing.picture[2] + 2; height: thing.picture[3] + 2
                        opacity: 0.55
                    }
                }
            }
        }

        // крупный план стола
        Item {
            id: close
            x: -8; y: -8
            width: 656; height: 376
            visible: root.zoomT > 0.55
            opacity: Math.min(1, (root.zoomT - 0.55) / 0.45)
            readonly property var rr: root.cu ? root.cu.rect : [0, 0, 1, 1]
            readonly property real s: root.cu ? root.cu.scale : 3

            Image { source: root.url + "closeup/desk.png"; smooth: false; z: -1000 }

            Repeater {          // вещи той же раскладки, ×3 из листов
                model: root.count
                Item {
                    id: closeThing
                    required property int index
                    readonly property var it: E.items[index]
                    readonly property var wh: { root.frame; return E.dims(it); }
                    readonly property var picture: { root.frame; return E.spriteRect(it); }
                    readonly property string form: { root.frame; return root.spriteFor(it); }
                    readonly property real rx: { root.frame; return it.x; }
                    readonly property real ry: { root.frame; return E.top(it); }
                    visible: { root.frame; return E.visible(it) && it.mode !== "held"
                               && rx + picture[0] + picture[2] > close.rr[0]
                               && rx + picture[0] < close.rr[0] + close.rr[2]
                               && ry + picture[1] + picture[3] > close.rr[1]
                               && ry + picture[1] < close.rr[1] + close.rr[3]; }
                    x: Math.round((rx - close.rr[0]) * close.s)
                    y: Math.round((ry - close.rr[1]) * close.s)
                    width: Math.round(wh[0] * close.s)
                    height: Math.round(wh[1] * close.s)
                    z: { root.frame; return E.z(it); }
                    Image {
                        source: closeThing.visible ? root.url + "sprites3/" + closeThing.form + ".png" : ""
                        opacity: root.shardsOpacity(closeThing.index)
                        rotation: { root.frame; return E.spriteAngle(closeThing.it); }
                        x: Math.round(closeThing.picture[0] * close.s)
                        y: Math.round(closeThing.picture[1] * close.s)
                        width: Math.round(closeThing.picture[2] * close.s)
                        height: Math.round(closeThing.picture[3] * close.s)
                        smooth: false
                    }

                }
            }
            Repeater {
                model: root.cu ? root.cu.occluders : []
                Image {
                    required property var modelData
                    source: root.url + "closeup/" + modelData.name + ".png"
                    smooth: false
                    x: modelData.x; y: modelData.y; z: modelData.depth
                }
            }

            // экран компьютера внутри комнаты
            ScreenUI {
                room: root
                readonly property var sc: root.cu ? root.cu.screen : [0, 0, 1, 1]
                x: sc[0]; y: sc[1]; width: sc[2] - sc[0]; height: sc[3] - sc[1]
                z: 180
            }
            Image {
                visible: { root.frame; return root.ready && E.S.broken; }
                readonly property var sc: root.cu ? root.cu.screen : [0, 0, 0, 0]
                source: root.url + "closeup/broken-screen.png"; smooth: false
                x: sc[0]; y: sc[1]; z: 181
            }
            Image {
                visible: { root.frame; return root.ready && E.S.broken; }
                readonly property var pc: root.cu ? root.cu.pc : [0, 0, 0, 0]
                source: root.url + "closeup/broken-rgb.png"; smooth: false
                x: pc[0]; y: pc[1]; z: 181
            }
            // мышь
            Image {
                source: root.url + "closeup/mouse.png"; smooth: false
                x: { root.frame; return root.ready ? Math.round(E.S.mouse[0]) : 0; }
                y: { root.frame; return root.ready ? Math.round(E.S.mouse[1]) : 0; }
                z: 200
                Image {
                    visible: root.hoverMouse || root.mouseHeld
                    source: root.url + "closeup/mouse-outline.png"; smooth: false
                    x: -1; y: -1; opacity: 0.55
                }
            }
        }

        Rectangle {
            visible: !!root.inspectItem
            anchors.fill: parent
            z: 4800
            color: "#ab101322"

            Image {
                anchors.centerIn: parent
                source: root.inspectItem ? root.url + "sprites3/" + E.visualForm(root.inspectItem, root.inspectYaw) + ".png" : ""
                width: 256; height: 224
                fillMode: Image.PreserveAspectFit
                smooth: false
                rotation: root.inspectItem && root.inspectItem.thing !== "chair"
                    ? Math.round(Math.sin(root.inspectYaw) * 2) * 15 : 0
            }
        }

        Rectangle {
            visible: root.inClose
            x: root.backRect.x; y: root.backRect.y
            width: root.backRect.width; height: root.backRect.height
            color: root.hoverBack ? "#323e55" : "#ad181d2a"; border.color: "#63708c"
            Text {
                anchors.centerIn: parent
                text: I18n.t("‹  К комнате", "‹  Back to room")
                font.pixelSize: 11; color: "#f6eedb"
            }
        }

        // подсказка края: тонкая полоса, растёт с выдержкой
        Rectangle {
            visible: root.edgeProgress > 0 && root.zoomT === 0
            x: root.edgeDir < 0 ? 0 : 639; y: 180 - height / 2
            width: 1; height: 360 * root.edgeProgress
            color: "#c8d7f0"; opacity: 0.35 * root.edgeProgress
        }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 310; width: actionLabel.implicitWidth + 16; height: 22; z: 4900
            visible: root.inRoom && (root.zoomT === 0 || root.inClose) && actionLabel.text !== ""
            color: "#d9181d2a"; border.color: "#63708c"
            Text {
                id: actionLabel
                anchors.centerIn: parent
                text: { root.frame; return root.ready ? root.interactionHint() : ""; }
                color: "#f6eedb"; font.pixelSize: 11
            }
        }

        // веки
        Rectangle { width: 640; height: 181 * root.lid; color: "#020204"; z: 5000 }
        Rectangle { width: 640; height: 181 * root.lid; y: 360 - height; color: "#020204"; z: 5000 }


    }

}
