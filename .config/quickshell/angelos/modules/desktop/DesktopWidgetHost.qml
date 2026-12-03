pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Quickshell
import qs.config
import qs.services
import qs.widgets

// One desktop widget in its frame. Every widget lives twice (Background):
//   face   in the backdrop (angelos-wallpaper): what you see. niri never slides
//          the backdrop, so the widget stays put while workspaces switch —
//          however the switch starts — and shows in the overview. No input there.
//   input  on angelos-desktop, which niri draws inside every workspace: the
//          same widget at opacity 0 that takes the pointer (Qt delivers input to
//          invisible items). It shows itself only where it has something the
//          face can't: hover and presses on buttons (NowPlaying) — while hovered,
//          dragged or in edit mode — and steps aside while workspaces slide.
//          Widgets with nothing to click (clock, sysmon, cava, the companions'
//          orbs) keep their input copy empty: one set of timers and processes.
// The content is built only where it is seen (2026-10-12): the face's while somebody can see
// this screen's desk and half a minute after (Shell.hiddenScreen: locked, the idle screen, a
// fullscreen window on top) — then it goes with its timers, textures and helpers, and comes
// back built in the background and faded in; the input copy's only for a widget that has
// something to click (the face knows: it is the same content). The frame keeps the size the
// content had, so no widget moves and none is missed by the pointer.
// The frame (Settings → Widgets, or the widget's own in its right-click menu): a little
// .exe window (PxWindow, dragged by the title bar), a plate or none (WidgetPlate, dragged
// by any bare spot, its name on a tab while the pointer is on it). A double click on the
// handle toggles edit mode, Ctrl + wheel (or the wheel in edit mode) zooms it, a right
// click on a bare spot opens the widget's menu (size S/M/L, frame, its options, remove —
// DesktopMenu.openWidget). Built-in widgets get their layout as `size` ("s" | "m" | "l").
// macOS look (DesktopWidgets.macLook, Settings → Widgets → Style): a Golden Gate card
// (MacWidgetCard) with no title bar — in edit mode the whole card is the handle, a double
// click on a bare spot of it toggles edit mode, its face blurs the wallpaper (`backdrop`).
// Heaven and hell (Theme.realm): in hell the frame is the circle's, with its rim
// (PxWindow.hell, HellEdge) and the built-in widgets draw their own hell look; a plugin
// that doesn't ("realms" in its manifest) is re-inked by shaders/hell_widget.
// Going over, the widget burns (into hell) or turns to ash (back to heaven) —
// not on streamed screens, where it simply changes.
Item {
    id: host

    required property string uid
    required property string screenName
    required property Item area
    // the face's wallpaper (Background: WallpaperView), blurred under a macOS card
    property Item backdrop: null
    // a macOS card instead of the pixel window (not in hell: the circle's look stays)
    readonly property bool mac: DesktopWidgets.macLook
    property string role: "input"            // input | face
    readonly property bool face: role === "face"
    readonly property var body: content.item
    // the content has something to click or hover (a button): see scanInput()
    property bool interactive: false
    readonly property var widget: DesktopWidgets.byUid(uid)
    readonly property var info: widget ? DesktopWidgets.typeInfo(widget.type) : null
    // the content's own say (music with no player hides); without the content: what it said
    // last, and for the input copy what its face says
    readonly property bool liveWants: !content.item || content.item.wantVisible === undefined || content.item.wantVisible
    property bool keptWants: true
    onLiveWantsChanged: if (has)
        keptWants = liveWants
    readonly property bool wants: has ? liveWants : !face && faceTwin ? faceTwin.wants : keptWants
    readonly property var groupOrigin: DesktopWidgets.drag.group ? DesktopWidgets.drag.group[uid] : null
    readonly property bool dragging: DesktopWidgets.drag.uid === uid || !!groupOrigin
    // window | plate | none (DesktopWidgets.frameOf); the macOS card has its own
    readonly property string frameKind: DesktopWidgets.frameOf(widget)
    readonly property bool windowed: !mac && frameKind === "window"
    // the frame on show: the pixel window, the plate (or none) or the macOS card
    readonly property Item frame: mac ? macFrame.item : windowed ? pxFrame : plate.item
    // what drags it: the pixel window's title bar, the plate, or the macOS card (in edit mode)
    // the macOS card stays put outside edit mode (Golden Gate); in Serpantinum it drags (serp-skin)
    readonly property bool cardFixed: mac && !Serp.on
    readonly property MouseArea grip: mac ? (macFrame.item ? macFrame.item.dragArea : null) : windowed ? pxFrame.titleMouse : (plate.item ? plate.item.dragArea : null)
    readonly property Item gripBar: mac ? macFrame.item : windowed ? pxFrame.titleBar : plate.item
    // S / M / L for the built-in widgets ("" for plugins)
    readonly property string size: DesktopWidgets.sizeOf(widget)
    // the plate's name tab: the pointer on it (its input copy says so), edit mode, a drag
    readonly property bool nameShown: DesktopWidgets.hoverUid === uid || DesktopWidgets.editMode || dragging
    // ---- heaven / hell ----
    readonly property bool selfHell: !info || !info.plugin || (info.plugin.realms || []).includes("hell")
    readonly property bool fxOn: StreamMode.effectsOn(screenName)
    readonly property bool burningHere: DesktopWidgets.burning && fxOn
    readonly property real recolor: Theme.hell && !selfHell ? 1 : 0
    // 70–130 %: the frame is drawn scaled, the host takes the scaled size
    readonly property real zoom: DesktopWidgets.scaleOf(widget)
    signal contextMenu(real x, real y)
    signal interactionStarted()

    // ---- the content: only where it is seen ----
    readonly property bool deskSeen: !Shell.hiddenScreen(screenName)
    Linger {
        id: seenKeep
        when: host.deskSeen
        ms: 30000
    }
    readonly property bool wantContent: face ? seenKeep.alive : !!faceTwin && faceTwin.interactive && faceTwin.wantContent
    onWantContentChanged: content.sync()
    // the content is there, whole (a flag of its own: Loader.item changes in the middle of the
    // loader's own sizing, and a size read then loops)
    property bool has: false
    // the content's size, kept while it is away (the input copy without one takes its face's)
    property real keptW: 0
    property real keptH: 0
    readonly property real contentW: has ? content.implicitWidth : !face && faceTwin ? faceTwin.contentW : keptW
    readonly property real contentH: has ? content.implicitHeight : !face && faceTwin ? faceTwin.contentH : keptH
    // the macOS card's fixed size and the content's scale in it (DesktopWidgets.macCard)
    readonly property var card: mac ? DesktopWidgets.macCard(size, contentW, contentH, !info || !info.plugin) : null

    function clampX(v) {
        return Math.max(0, Math.min(area.width - width, v));
    }
    function clampY(v) {
        return Math.max(0, Math.min(area.height - height, v));
    }

    visible: !!widget && (wants || DesktopWidgets.editMode)
    readonly property real baseOpacity: wants ? 1 : 0.45

    // ---- which copy shows ----
    // input: over the face while it matters (hover, a drag, edit mode), and a
    // moment longer so the face (a later frame on another surface) is back first
    readonly property bool engaged: interactive && (hover.hovered || dragging || DesktopWidgets.editMode)
    property bool lingering: false
    onEngagedChanged: if (!engaged && !face) {
        lingering = true;
        linger.restart();
    }
    Timer {
        id: linger
        interval: 160
        onTriggered: host.lingering = false
    }
    readonly property bool shown: !face && (engaged || lingering) && !DesktopWidgets.steppedAside(screenName)
    // face: always, except while its input copy is dragged around on top of it —
    // and only if that copy is on show (not stepped aside): otherwise the face
    // itself follows the drag (x/y below), so the widget never vanishes
    readonly property var twin: face ? DesktopWidgets.hosts[uid] || null : null
    opacity: face ? (twin && twin.shown && twin.dragging ? 0 : baseOpacity) : (shown ? baseOpacity : 0)
    // input over its face: the face already draws the translucent body and the
    // shadow — twice they'd darken the widget — so the copy adds only what's on
    // top (text, buttons and their hover). The face reaches the screen a frame or
    // two later than the copy, so the body goes away a moment after it is back.
    readonly property var faceTwin: face ? null : DesktopWidgets.faces[uid] || null
    readonly property bool faceShowing: !!faceTwin && faceTwin.visible && faceTwin.opacity > 0
    property bool overFace: false
    onFaceShowingChanged: {
        if (faceShowing)
            faceLag.restart();
        else {
            faceLag.stop();
            overFace = false;
        }
    }
    Timer {
        id: faceLag
        interval: 60
        onTriggered: host.overFace = host.faceShowing
    }
    width: frame ? Math.round(frame.width * zoom) : 0
    height: frame ? Math.round(frame.height * zoom) : 0
    // where it was put (negative: from the right or the bottom), then clear of the widgets
    // before it (DesktopWidgets.settledPlace: sizes grow with the art pixel and the fonts)
    readonly property point wantedPlace: widget ? Qt.point(clampX(widget.x < 0 ? area.width + widget.x - width : widget.x),
        clampY(widget.y < 0 ? area.height + widget.y - height : widget.y)) : Qt.point(0, 0)
    readonly property point place: widget ? DesktopWidgets.settledPlace(uid, screenName,
        wantedPlace.x, wantedPlace.y, width, height, area.width, area.height) : Qt.point(0, 0)
    // Show the exact landing place during a drag; otherwise the release jumps from the
    // pointer's free position to the grid line (or away from a neighbouring widget).
    readonly property point dragPlace: groupOrigin
        ? Qt.point(groupOrigin.x + DesktopWidgets.drag.offset.x, groupOrigin.y + DesktopWidgets.drag.offset.y)
        : dragging ? DesktopWidgets.settledPlace(uid, screenName,
            DesktopWidgets.drag.x, DesktopWidgets.drag.y, width, height, area.width, area.height) : Qt.point(0, 0)
    x: dragging ? dragPlace.x : place.x
    y: dragging ? dragPlace.y : place.y
    // in a layered wallpaper (the face's `sceneWall`, widgets/SceneWall) the face stands between
    // its layers (WidgetDepth) and moves with the layer behind it, and its input copy with it,
    // so the buttons stay under what you see
    property Item sceneWall: null
    readonly property WidgetDepth depth: WidgetDepth {
        host: host
        wall: host.face ? host.sceneWall : null
    }
    readonly property point depthShift: face ? depth.shift : faceTwin ? faceTwin.depthShift : Qt.point(0, 0)
    transform: Translate {
        x: host.depthShift.x
        y: host.depthShift.y
    }

    Component.onCompleted: {
        face ? DesktopWidgets.registerFace(uid, host) : DesktopWidgets.registerHost(uid, host);
        overFace = faceShowing;
    }
    Component.onDestruction: face ? DesktopWidgets.unregisterFace(uid, host) : DesktopWidgets.unregisterHost(uid, host)

    HoverHandler {
        id: hover
        enabled: !host.face
        onHoveredChanged: {
            if (hovered)
                DesktopWidgets.hoverUid = host.uid;
            else if (DesktopWidgets.hoverUid === host.uid)
                DesktopWidgets.hoverUid = "";
        }
    }

    // under the widget: right click on a bare spot → the widget's menu; the wheel
    // resizes in edit mode or with Ctrl
    ContextClick {
        anchors.fill: parent
        enabled: !host.face
        z: -1
        onMenu: (x, y) => {
            const p = mapToItem(host.area, x, y);
            host.contextMenu(p.x, p.y);
        }
        onWheel: w => {
            if (DesktopWidgets.editMode || (w.modifiers & Qt.ControlModifier) || DesktopWidgets.ctrlHeld) {
                const notch = (w.angleDelta.y || w.angleDelta.x) / 120;
                if (notch)
                    DesktopWidgets.setScale(host.uid, host.zoom + notch * 0.05);
            } else {
                w.accepted = false;
            }
        }
    }

    // ---- dragging by the title bar (PxWindow's own title MouseArea), or by the whole
    // macOS card in edit mode (MacWidgetCard.dragArea) ----
    property point dragStart
    property point dragOrigin
    function endDrag(canceled) {
        const d = DesktopWidgets.drag;
        if (d.uid !== uid)
            return;
        if (d.group) {
            if (!canceled)
                DesktopWidgets.moveGroup(d);
        } else if (Math.abs(d.x - dragOrigin.x) + Math.abs(d.y - dragOrigin.y) > 1) {
            DesktopWidgets.move(uid, dragPlace.x, dragPlace.y);
        }
        // the saved position is already in place, stop following the pointer
        Qt.callLater(() => {
            if (DesktopWidgets.drag === d)
                DesktopWidgets.drag = {uid: "", x: 0, y: 0};
        });
    }
    Connections {
        target: host.grip
        enabled: !host.face
        function onPressed(m) {
            // a Golden Gate card moves only in edit mode (outside it the press is the content's;
            // Serpantinum's cards move by any bare spot, as the plate); a pinned widget only in
            // edit mode too
            if ((host.cardFixed || (host.widget && host.widget.locked)) && !DesktopWidgets.editMode)
                return;
            host.interactionStarted();
            host.dragStart = host.grip.mapToItem(host.area, m.x, m.y);
            host.dragOrigin = Qt.point(host.x, host.y);
            DesktopWidgets.startDrag(host.uid, host.screenName, host.x, host.y, host.width, host.height);
        }
        function onPositionChanged(m) {
            if (DesktopWidgets.drag.uid !== host.uid)
                return;
            const p = host.grip.mapToItem(host.area, m.x, m.y);
            const dx = p.x - host.dragStart.x;
            const dy = p.y - host.dragStart.y;
            if (DesktopWidgets.drag.group) {
                DesktopWidgets.updateGroupDrag(dx, dy, host.area.width, host.area.height);
                return;
            }
            DesktopWidgets.drag = {
                "uid": host.uid,
                "x": host.clampX(host.dragOrigin.x + dx),
                "y": host.clampY(host.dragOrigin.y + dy),
                "w": host.width,
                "h": host.height,
                "screen": host.screenName
            };
        }
        function onReleased() {
            host.endDrag(false);
        }
        // the grab was taken mid-drag (hot corner, a compositor grab)
        function onCanceled() {
            host.endDrag(true);
        }
        function onDoubleClicked() {
            DesktopWidgets.toggleEdit(host.screenName);
        }
    }
    Binding {
        target: pxFrame.titleMouse
        property: "cursorShape"
        value: host.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
    }
    Binding {
        target: plate.item ? plate.item.dragArea : null
        property: "cursorShape"
        value: host.dragging ? Qt.ClosedHandCursor : DesktopWidgets.editMode ? Qt.OpenHandCursor : Qt.ArrowCursor
    }
    Binding {
        target: macFrame.item ? macFrame.item.dragArea : null
        property: "cursorShape"
        value: host.dragging ? Qt.ClosedHandCursor : DesktopWidgets.editMode ? Qt.OpenHandCursor : Qt.ArrowCursor
    }

    // Anything clickable in the content? Buttons (PxButton), MouseAreas and tap
    // handlers all have a `clicked` or `tapped` signal. A content item may say
    // so itself: `readonly property bool passive: true`.
    function scanInput(item, depth) {
        if (!item || depth > 12)
            return false;
        if (typeof item.clicked === "function" || typeof item.tapped === "function")
            return true;
        for (const c of item.children || [])
            if (scanInput(c, depth + 1))
                return true;
        return false;
    }
    function checkInput() {
        const it = content.item;
        interactive = !!it && (it.passive === undefined ? scanInput(it, 0) : !it.passive);
    }
    // a layout with buttons or without them (music S ⇄ M, the disks' folders at L)
    Connections {
        target: content.item
        ignoreUnknownSignals: true
        function onPassiveChanged() {
            host.checkInput();
        }
    }

    // ---- scripted input for `angelos widgetClick/widgetProbe` (tests) ----
    // The deepest visible, enabled item under the point that has `signalName`.
    function targetAt(px, py, signalName) {
        let item = host, x = px, y = py, found = null;
        while (item) {
            if (item !== host && item.visible && item.enabled !== false && typeof item[signalName] === "function")
                found = {
                    "item": item,
                    "x": x,
                    "y": y
                };
            const child = item.childAt(x, y);
            if (!child)
                break;
            const p = item.mapToItem(child, x, y);
            item = child;
            x = p.x;
            y = p.y;
        }
        return found;
    }
    function isTitleDrag(px, py) {
        if (cardFixed && !DesktopWidgets.editMode)
            return false;
        const p = host.mapToItem(gripBar, px, py);
        const t = targetAt(px, py, "clicked");
        return p.x >= 0 && p.y >= 0 && p.x < gripBar.width && p.y < gripBar.height && (!t || t.item === grip);
    }
    function takes(px, py, button) {
        const t = targetAt(px, py, "clicked");
        return !!t && t.item !== grip && (t.item.acceptedButtons === undefined || !!(t.item.acceptedButtons & button));
    }
    function press(px, py, button) {
        sim.mousePress(host, px, py, button, Qt.NoModifier, -1);
    }
    function release(px, py, button) {
        sim.mouseRelease(host, px, py, button, Qt.NoModifier, -1);
    }
    function cursorAt(px, py) {
        if (isTitleDrag(px, py))
            return Qt.OpenHandCursor;
        const t = targetAt(px, py, "clicked");
        return t && t.item.cursorShape !== undefined ? t.item.cursorShape : Qt.ArrowCursor;
    }
    TestEvent {
        id: sim
    }
    // dev (`angelos widgetDrag uid dx dy ms`): a real drag by the title bar, replayed
    function devDrag(dx, dy, ms) {
        // in the desk's coordinates: the widget itself moves under the pointer
        const p = gripBar.mapToItem(host.area, gripBar.width / 3, Math.min(gripBar.height / 2, Theme.u * 8));
        const n = Math.max(2, Math.round(ms / 16));
        const path = [];
        for (let i = 1; i <= n; i++)
            path.push({
                "x": p.x + dx * i / n,
                "y": p.y + dy * i / n
            });
        path.push({
            "x": p.x + dx,
            "y": p.y + dy,
            "up": true
        });
        sim.mousePress(host.area, p.x, p.y, Qt.LeftButton, Qt.NoModifier, -1);
        dragReplay.path = path;
        dragReplay.start();
    }
    Timer {
        id: dragReplay
        property var path: []
        interval: 16
        repeat: true
        onTriggered: {
            const q = path.shift();
            if (q.up)
                sim.mouseRelease(host.area, q.x, q.y, Qt.LeftButton, Qt.NoModifier, -1);
            else
                sim.mouseMove(host.area, q.x, q.y, -1, Qt.LeftButton, Qt.NoModifier);
            if (!path.length)
                stop();
        }
    }

    // room around the frame for its shadow and the burn; the frame itself sits at the
    // host's (0, 0)
    Item {
        id: canvas
        readonly property int pad: host.mac ? DesktopWidgets.mpx(44) : Theme.u * 12
        x: -pad
        y: -pad
        width: host.width + pad * 2
        height: host.height + pad * 2
        layer.enabled: host.burningHere || host.recolor > 0
        layer.smooth: false
        layer.effect: ShaderEffect {
            readonly property real burn: host.burningHere ? DesktopWidgets.burn : 1
            readonly property real mode: DesktopWidgets.burnTo === "heaven" ? 1 : 0
            readonly property real recolor: host.recolor
            readonly property real seed: (host.uid.length * 7.31) % 13
            readonly property size cell: Qt.size(Theme.u * host.zoom / Math.max(1, canvas.width), Theme.u * host.zoom / Math.max(1, canvas.height))
            readonly property rect box: Qt.rect(canvas.pad / canvas.width, canvas.pad / canvas.height, (canvas.pad + host.width) / canvas.width, (canvas.pad + host.height) / canvas.height)
            readonly property color cDark: Theme.hellBody
            readonly property color cBlood: Theme.hellBlood
            readonly property color cAccent: Theme.hellAccent
            readonly property color cFlame: Theme.hellFlame
            readonly property color cBone: Theme.hellText
            fragmentShader: Qt.resolvedUrl("../../shaders/hell_widget.frag.qsb")
        }

        PxWindow {
            id: pxFrame
            visible: host.windowed
            x: canvas.pad
            y: canvas.pad
            hell: Theme.hell
            flamesLive: host.windowed && (host.face ? !Shell.stillScreen(host.screenName) : host.shown)
            trim: !host.overFace
            scale: host.zoom
            readonly property bool zoomedFrame: host.zoom !== 1
            transformOrigin: Item.TopLeft
            // with the grid on: whole cells (DesktopWidgets.fit), the content in the middle
            width: DesktopWidgets.fit(Math.max(Theme.u * 70, host.contentW + (inset + bodyPadding) * 2), host.zoom)
            height: DesktopWidgets.fit(titleHeight + host.contentH + bodyPadding * 2 + inset * 2 + Theme.u * 2, host.zoom)
            readonly property int inset: Theme.u * 2
            title: DesktopWidgets.titleOf(host.info)
            icon: host.info ? host.info.icon : "heart"
            compact: true
            decor: false
            bodyColor: host.overFace ? "transparent" : Theme.panel
            shadow: Config.appearance.shadows && !host.overFace
            closable: DesktopWidgets.editMode
            active: !host.dragging
            onCloseClicked: DesktopWidgets.remove(host.uid)

            Loader {
                id: content
                // the pixel window's body, the plate's, or the card's
                parent: host.mac ? (macFrame.item ? macFrame.item.bodyItem : null) : host.windowed ? pxFrame.bodyItem : (plate.item ? plate.item.bodyItem : null)
                width: implicitWidth
                height: implicitHeight
                // in the middle of a frame the grid made bigger; in the macOS card scaled to it
                scale: host.card ? host.card.scale : 1
                x: parent ? host.card ? Math.round((parent.width - width) / 2) : Math.max(0, Math.floor((parent.width - width) / 2)) : 0
                y: parent ? host.card ? Math.round((parent.height - height) / 2) : Math.max(0, Math.floor((parent.height - height) / 2)) : 0
                // the input copy of a widget with nothing to click runs nothing: the face shows it
                visible: host.face || host.interactive
                // back after it was away: built in the background (no frame is late for it),
                // then faded in
                property bool again: false
                asynchronous: again
                onLoaded: {
                    host.keptW = implicitWidth;
                    host.keptH = implicitHeight;
                    host.keptWants = host.liveWants;
                    host.has = true;
                    host.checkInput();
                    if (again && host.face)
                        back.restart();
                }
                onImplicitWidthChanged: if (host.has)
                    host.keptW = implicitWidth
                onImplicitHeightChanged: if (host.has)
                    host.keptH = implicitHeight
                NumberAnimation {
                    id: back
                    target: content
                    property: "opacity"
                    from: 0
                    to: 1
                    duration: Motion.ms(160)
                }
                // a plugin changed by Plugin Studio comes back through a new path
                readonly property string src: host.info && host.info.plugin ? Plugins.url(host.info.plugin, host.info.plugin.desktopWidget) : ""
                onSrcChanged: if (item) {
                    host.has = false;
                    source = "";
                    load();
                }
                Component.onCompleted: sync()
                // the content comes and goes with host.wantContent
                function sync() {
                    if (host.wantContent) {
                        if (status === Loader.Null)
                            load();
                    } else if (status !== Loader.Null) {
                        back.stop();
                        opacity = 1;
                        again = true;
                        host.has = false;
                        source = "";
                        host.checkInput();
                    }
                }
                // serp-skin: the skin's faces come and go with the skin
                readonly property bool serpFace: Serp.on
                onSerpFaceChanged: if (status !== Loader.Null) {
                    source = "";
                    load();
                }
                function load() {
                    if (!host.wantContent || !host.widget || !host.info)
                        return;
                    const props = {
                        "screenName": host.screenName,
                        "widget": Qt.binding(() => host.widget)
                    };
                    if (host.info.plugin) {
                        props.plugin = Plugins.context(host.info.plugin);
                        setSource(src, props);
                    } else {
                        const name = host.info.type.charAt(0).toUpperCase() + host.info.type.slice(1);
                        // the built-in ones take their layout and frame too
                        if (host.info.sizes) {
                            props.size = Qt.binding(() => host.size);
                            props.frameKind = Qt.binding(() => host.mac ? "mac" : host.frameKind);
                            props.face = host.face;
                        }
                        setSource(Serp.on && Serp.widgetFaces.includes(name) ? Qt.resolvedUrl("../serp/widgets/" + name + "Widget.qml") : Qt.resolvedUrl("widgets/" + name + "Widget.qml"), props);  // serp-skin
                    }
                }
            }
        }

        // the plate (or none): built only when it is the frame
        Loader {
            id: plate
            active: !host.mac && !host.windowed
            x: canvas.pad
            y: canvas.pad
            sourceComponent: WidgetPlate {
                scale: host.zoom
                readonly property bool zoomedFrame: host.zoom !== 1
                transformOrigin: Item.TopLeft
                width: DesktopWidgets.fit(host.contentW + padding * 2, host.zoom)
                height: DesktopWidgets.fit(host.contentH + padding * 2, host.zoom)
                bare: host.frameKind === "none"
                hell: Theme.hell
                fill: !host.overFace
                shadow: Config.appearance.shadows && !host.overFace
                showName: host.nameShown
                closable: DesktopWidgets.editMode
                title: DesktopWidgets.titleOf(host.info)
                icon: host.info ? host.info.icon : "heart"
                onCloseClicked: DesktopWidgets.remove(host.uid)
            }
        }

        // the macOS card: built only in the macOS look (its glass is a blur of the wallpaper)
        Loader {
            id: macFrame
            active: host.mac
            x: canvas.pad
            y: canvas.pad
            sourceComponent: MacWidgetCard {
                scale: host.zoom
                readonly property bool zoomedFrame: host.zoom !== 1
                transformOrigin: Item.TopLeft
                width: host.card ? host.card.w : 0
                height: host.card ? host.card.h : 0
                editing: DesktopWidgets.editMode && !host.face
                closable: DesktopWidgets.editMode
                glassBody: !host.overFace
                shadow: Config.appearance.shadows && !host.overFace
                backdrop: host.face ? host.backdrop : null
                backdropOrigin: Qt.point(host.x, host.y)
                backdropScale: host.zoom
                onCloseClicked: DesktopWidgets.remove(host.uid)
            }
        }
    }
}
