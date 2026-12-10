pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.services
import qs.modules.desktop
import qs.modules.capture
import qs.modules.happiness
import qs.modules.mac
import qs.modules.y2k
import qs.widgets
import "../../services/DesktopPlacement.js" as Placement

// Two background-layer surfaces per screen:
//   angelos-wallpaper — the picture, the desktop widgets' faces, the release's name
//                       (ReleaseMark) and the demon's broken glass (ScreenCracks); niri keeps it
//                       in the backdrop (layer-rule place-within-backdrop): it
//                       does not slide with workspaces and shows once in the
//                       overview, but gets no input
//   angelos-desktop   — transparent, drawn inside every workspace: the widgets'
//                       input copies (invisible unless a button in them is used,
//                       see DesktopWidgetHost), the right-click menu, the
//                       sparkle trail and, in Golden Gate, a glass card under
//                       every desk in niri's overview (MacOverviewCard)
// and, under angel-niri while windows stand behind a layered wallpaper (services/SceneBehind),
// a bottom-layer one:
//   angelos-scene-behind — the scene's nearer layers once more over each such window (niri draws
//                       it under this layer), click-through
Variants {
    model: Shell.desktopHeld ? [] : Shell.screens

    Scope {
        id: scope
        required property var modelData
        readonly property bool happinessHere: Happiness.playing && Happiness.output === modelData.name
        readonly property bool roomInput: happinessHere && !Shell.stillScreen(modelData.name)
                                          && !Niri.overviewOpen && !DesktopWidgets.editMode
        property var wallpaperSelection: null
        onHappinessHereChanged: wallpaperSelection = happinessHere ? JSON.parse(Wallpapers.stateKey) : null
        function selectedWallpaper(selection, desk) {
            const name = modelData.name;
            return (selection[2] || {})[name + ":" + desk] || (selection[1] || {})[name] || selection[0];
        }
        Connections {
            target: Wallpapers
            function onStateKeyChanged() {
                if (!scope.happinessHere || !scope.wallpaperSelection)
                    return;
                const previous = scope.wallpaperSelection;
                const next = JSON.parse(Wallpapers.stateKey);
                const ws = Niri.activeWorkspace(scope.modelData.name);
                const desk = ws ? ws.idx : 1;
                scope.wallpaperSelection = next;
                if (scope.selectedWallpaper(previous, desk) !== scope.selectedWallpaper(next, desk))
                    Happiness.leave();
            }
        }

        PanelWindow {
            screen: scope.modelData
            color: Theme.desk
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Background
            WlrLayershell.namespace: "angelos-wallpaper"

            WallpaperView {
                id: wallpaper
                anchors.fill: parent
                screenName: scope.modelData.name
                visible: !scope.happinessHere
            }

            Loader {
                id: happiness
                anchors.fill: parent
                active: scope.happinessHere
                sourceComponent: Room {
                    id: room
                    interactive: scope.roomInput
                    onLeaveRequested: Qt.callLater(() => Happiness.leave())
                    Connections {
                        target: Happiness
                        function onLeaving(keepRoom) { room.pause(keepRoom); }
                    }
                }
            }

            // The close-up dims the backdrop. Widgets, panels and apps keep their own layers.
            Rectangle {
                anchors.fill: parent
                visible: Happiness.directing && Happiness.output === scope.modelData.name
                color: "#110b1a"
                opacity: Math.max(0.76 * Happiness.zoom, Happiness.phase === "depart" && width > 0
                    ? Math.min(1, 0.76 + 0.45 * Happiness.swipeX / width) : 0)
            }

            // the desktop widgets as you see them: pinned like the wallpaper
            Item {
                id: faceArea
                anchors.fill: parent
                anchors.topMargin: Serp.on ? Serp.barHeight + Serp.px(8) : 0  // serp-skin
                anchors.bottomMargin: Serp.on && Serp.cfg.dock && !Serp.cfg.dockAutohide ? Serp.px(Serp.cfg.dockSize) + Serp.px(40) : 0  // serp-skin
                // the music's wave out of the CRT passes through the widgets as through the scene
                // (shaders/scene_kick, the wall's own kick), and the meteor's blast; not while they
                // are moved about
                readonly property Item wall: scope.happinessHere ? null : wallpaper.sceneItem
                layer.enabled: !!wall && (wall.kick > 0 || wall.edge > 0 || wall.breathOn || (wall.shockAge >= 0 && wall.shockAge < 3)) && !DesktopWidgets.editMode
                layer.smooth: false
                layer.effect: SceneKickFx {
                    wall: faceArea.wall
                    widgets: true
                }
                // edit mode: the grid under the widgets, the dragged one's landing place over them
                DesktopGrid {
                    anchors.fill: parent
                    screenName: scope.modelData.name
                }
                // in a layered wallpaper the widgets stand between its layers (WidgetDepth):
                // their shadows on the layers behind them, the widgets, the nearer layers over them
                Repeater {
                    model: DesktopWidgets.uidsFor(scope.modelData.name)
                    Rectangle {
                        required property string modelData
                        readonly property Item face: DesktopWidgets.faces[modelData] || null
                        readonly property var depth: face ? face.depth : null
                        visible: !!depth && depth.shadowed
                        x: face ? face.x + depth.shift.x + depth.shadowOffset.x : 0
                        y: face ? face.y + depth.shift.y + depth.shadowOffset.y : 0
                        width: face ? face.width : 0
                        height: face ? face.height : 0
                        radius: face && face.mac ? DesktopWidgets.macRadius * face.zoom : 0
                        antialiasing: !!face && face.mac
                        color: depth ? depth.shade : "transparent"
                        opacity: face ? face.opacity : 0
                    }
                }
                Repeater {
                    model: DesktopWidgets.uidsFor(scope.modelData.name)
                    DesktopWidgetHost {
                        required property string modelData
                        role: "face"
                        uid: modelData
                        screenName: scope.modelData.name
                        area: faceArea
                        backdrop: happiness.item || wallpaper
                        sceneWall: faceArea.wall
                    }
                }
                Repeater {
                    model: DesktopWidgets.uidsFor(scope.modelData.name)
                    // over the frame, its own hard shadow and the one it casts on the scene
                    SceneFront {
                        required property string modelData
                        readonly property Item face: DesktopWidgets.faces[modelData] || null
                        readonly property var depth: face ? face.depth : null
                        readonly property int pad: Theme.u * 4
                        readonly property point reach: depth ? Qt.point(Math.max(pad, depth.shadowOffset.x), Math.max(pad, depth.shadowOffset.y)) : Qt.point(0, 0)
                        wall: depth ? depth.wall : null
                        wave: !faceArea.layer.enabled
                        plane: depth && depth.covered ? depth.plane : Infinity
                        area: face ? Qt.rect(face.x + depth.shift.x - pad, face.y + depth.shift.y - pad, face.width + pad + reach.x, face.height + pad + reach.y) : Qt.rect(0, 0, 0, 0)
                    }
                }
                DesktopGrid {
                    anchors.fill: parent
                    screenName: scope.modelData.name
                    ghost: true
                }
            }

            // «angelOS 3 · Principality», small, in a corner no widget covers
            ReleaseMark {
                anchors.fill: parent
                obstacles: faceArea
                screenName: scope.modelData.name
                backdropRelease: scope.happinessHere ? Happiness.releaseMark : null
            }

            // her glass, where her fist landed: pinned like the wallpaper
            ScreenCracks {
                anchors.fill: parent
                screenName: scope.modelData.name
            }

            RightClickGuard {}
        }

        PanelWindow {
            id: win

            readonly property var modelData: scope.modelData
            screen: scope.modelData
            color: "transparent"
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Background
            WlrLayershell.namespace: "angelos-desktop"
            WlrLayershell.keyboardFocus: scope.roomInput ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

            // (not in Golden Gate: no glitter behind a Mac's pointer)
            readonly property bool sparkles: !GoldenGate.on && !Theme.desktop10 && Config.y2k.sparkles && Heaven.has("fx.sparkles") && (!(Config.y2k.sparkleScreens || []).length || Config.y2k.sparkleScreens.includes(modelData.name)) && StreamMode.effectsOn(modelData.name)

            // Golden Gate: in niri's overview every desk on a glass card (MacOverviewCard)
            BackgroundEffect.blurRegion: deskCard.blurring ? deskCard.region : null
            MacOverviewCard {
                id: deskCard
                anchors.fill: parent
            }
            // where the pointer is, over the widgets too (Pointer: the demon's glass
            // clears up as it comes near)
            HoverHandler {
                onPointChanged: if (hovered)
                    Pointer.report("desk", win.modelData.name, point.position.x, point.position.y)
                onHoveredChanged: if (!hovered)
                    Pointer.left("desk", win.modelData.name)
            }
            // the menu opens where the right button went down (ContextClick: B2); the middle
            // button opens the ring, aimed while it is held
            function closeDesktopPopups(finishEditing) {
                menu.close();
                PopupManager.barPressed();
                if (finishEditing)
                    DesktopWidgets.editMode = false;
            }
            DesktopSelection {
                id: marquee
                anchors.fill: parent
                hoverEnabled: win.sparkles
                selectionEnabled: !Niri.overviewOpen
                // any of angelOS's popups (the clock's calendar, a flyout, a menu) holds the pointer grab too
                menuOpen: menu.visible || menu.reopening || !!PopupManager.active
                accent: Theme.hell ? Theme.hellAccent : Theme.accent
                stroke: Math.max(1, Math.round(Theme.u / 2))
                animate: !Motion.still && StreamMode.effectsOn(win.modelData.name)

                onPositionChanged: m => {
                    if (win.sparkles)
                        trail.spawn(m.x, m.y);
                    if (m.buttons & Qt.MiddleButton)
                        ring.aim(m.x, m.y);
                }
                onMiddlePressed: (x, y) => {
                    menu.close();
                    if (!GoldenGate.on)
                        ring.openRing(x, y);
                }
                onMiddleReleased: (x, y) => ring.release(x, y)
                // Golden Gate: Finder's desktop menu in the skin's glass (MacMenus)
                onMenu: (x, y) => GoldenGate.on ? MacMenus.openDesktop(win.modelData.name, x, y) : menu.openAt(x, y)
                onDismissMenu: win.closeDesktopPopups(false)
                onOtherClicked: m => {
                    // the middle button's ring stays: it closes by itself
                    if (m.button === Qt.MiddleButton)
                        return;
                    win.closeDesktopPopups(!marquee.selectionEnabled);
                }

                function widgetBounds(uid) {
                    const item = DesktopWidgets.hosts[uid];
                    return item && item.visible && item.width > 0 && item.height > 0
                        ? item.mapToItem(marquee, 0, 0, item.width, item.height) : null;
                }

                onCleared: if (DesktopWidgets.editMode) DesktopWidgets.selectedUids = []
                onAreaChanged: area => {
                    if (DesktopWidgets.editMode) {
                        const selected = DesktopWidgets.uidsFor(win.modelData.name).filter(uid => {
                            const r = marquee.widgetBounds(uid);
                            return r && Placement.intersects(area, r, 0);
                        });
                        const previous = DesktopWidgets.selectedUids;
                        if (selected.length !== previous.length || selected.some((uid, i) => uid !== previous[i]))
                            DesktopWidgets.selectedUids = selected;
                    }
                }
            }

            // The room only takes left presses on interactive pixels. Widgets above it,
            // the desktop's other buttons and blank wallpaper keep their usual input.
            MouseArea {
                id: roomPointer
                anchors.fill: parent
                enabled: scope.roomInput && !!happiness.item
                focus: enabled
                hoverEnabled: enabled
                acceptedButtons: Qt.LeftButton
                cursorShape: enabled ? happiness.item.pointerCursor : Qt.ArrowCursor
                onPressed: m => {
                    m.accepted = happiness.item.pressPointer(m.x, m.y);
                    if (m.accepted) {
                        roomPointer.forceActiveFocus();
                        win.closeDesktopPopups(true);
                    }
                }
                onPositionChanged: m => {
                    if (win.sparkles)
                        trail.spawn(m.x, m.y);
                    happiness.item.movePointer(m.x, m.y, m.buttons & Qt.LeftButton);
                }
                onReleased: m => happiness.item.releasePointer(m.x, m.y)
                onCanceled: if (happiness.item) happiness.item.cancelPointer()
                onExited: if (happiness.item) happiness.item.pointerLeft()
                Keys.onPressed: event => {
                    if (!roomPointer.enabled || event.isAutoRepeat) return;
                    if (event.key === Qt.Key_Escape)
                        event.accepted = happiness.item.handleEscape();
                    else if (event.key === Qt.Key_R || event.text.toLowerCase() === "к")
                        event.accepted = happiness.item.rotateKey(true);
                }
                Keys.onReleased: event => {
                    if (roomPointer.enabled && !event.isAutoRepeat && (event.key === Qt.Key_R || event.text.toLowerCase() === "к"))
                        event.accepted = happiness.item.rotateKey(false);
                }
            }

            // Y2K glitter behind the pointer (Settings → Y2K), under the widgets
            SparkleTrail {
                id: trail
                anchors.fill: parent
                visible: win.sparkles
            }

            // the desktop widgets' input copies (built-in + plugins)
            Item {
                id: deskArea
                anchors.fill: parent
                anchors.topMargin: Serp.on ? Serp.barHeight + Serp.px(8) : 0  // serp-skin
                anchors.bottomMargin: Serp.on && Serp.cfg.dock && !Serp.cfg.dockAutohide ? Serp.px(Serp.cfg.dockSize) + Serp.px(40) : 0  // serp-skin
                // a switch the shell prepares waits for an input copy on show to be gone
                Connections {
                    target: deskArea.Window.window
                    enabled: DesktopWidgets.preparing
                    function onFrameSwapped() {
                        DesktopWidgets.framePresented(win.modelData.name);
                    }
                }
                Repeater {
                    model: DesktopWidgets.uidsFor(win.modelData.name)
                    DesktopWidgetHost {
                        required property string modelData
                        uid: modelData
                        screenName: win.modelData.name
                        area: deskArea
                        onInteractionStarted: menu.close()
                        onContextMenu: (x, y) => menu.openWidget(modelData, x, y)
                    }
                }
                Repeater {
                    model: DesktopWidgets.selectedUids
                    Rectangle {
                        required property string modelData
                        readonly property Item widgetHost: DesktopWidgets.hosts[modelData] || null
                        visible: !DesktopWidgets.steppedAside(win.modelData.name) && !!widgetHost && widgetHost.visible && widgetHost.screenName === win.modelData.name
                        x: widgetHost ? widgetHost.x : 0
                        y: widgetHost ? widgetHost.y : 0
                        width: widgetHost ? widgetHost.width : 0
                        height: widgetHost ? widgetHost.height : 0
                        color: "transparent"
                        border.color: marquee.accent
                        border.width: marquee.stroke
                    }
                }
            }

            DesktopCrops {
                anchors.fill: parent
                screenName: win.modelData.name
            }

            // «what's new» after an update to a big release, on the main screen
            ChangelogPaper {
                anchors.fill: parent
                screenName: win.modelData.name
            }

            DesktopMenu {
                id: menu
                parentWindow: win
                radial: ring
                Component.onCompleted: {
                    const m = Shell.desktopMenus;
                    m[win.modelData.name] = menu;
                    Shell.desktopMenus = m;
                }
            }
            Loader {
                active: win.modelData === Shell.screens[0]
                sourceComponent: TitleIcons {}
            }
            // the pixel skins' flight into the taskbar (Golden Gate has its own in MacDesktop)
            Loader {
                active: !GoldenGate.on && Minimize.flightMs > 0
                sourceComponent: MacMinimizeFx {
                    modelData: win.modelData
                }
            }
            // a right click on a window's title bar (angel-niri's stacking mode): its menu here
            Connections {
                target: Niri
                function onWindowMenuRequested(id, output, pos, green) {
                    const w = Niri.windows.find(x => x.id === id);
                    if (w && output === win.modelData.name) {
                        if (green)
                            menu.openGreen(w, pos[0], pos[1]);
                        else
                            menu.openWindow(w, pos[0], pos[1]);
                    }
                }
            }

            // the ring on the middle button, and the right-click menu's heaven's and hell's looks
            RadialMenu {
                id: ring
                parentWindow: win
            }

            // the surface is drawn inside every workspace, and its popups with it: an open menu
            // closes when the screen goes to another workspace (#99)
            readonly property int activeWsId: {
                const ws = Niri.activeWorkspace(modelData.name);
                return ws ? ws.id : -1;
            }
            onActiveWsIdChanged: {
                marquee.cancel();
                menu.close();
            }

            RightClickGuard {}
        }

        // edit mode's bar (the grid's cell, align all, done): over the windows, on the screen
        // edit mode was asked on only — the desktop under the windows would hide it
        PanelWindow {
            screen: scope.modelData
            visible: DesktopWidgets.editMode && DesktopWidgets.editScreen === scope.modelData.name
            anchors.top: true
            margins.top: Theme.u * 40
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "angelos-editbar"
            color: "transparent"
            implicitWidth: editBar.width + Theme.u * 3
            implicitHeight: editBar.height + Theme.u * 3
            EditBar {
                id: editBar
                screenName: scope.modelData.name
            }
            RightClickGuard {}
        }

        // the windows behind the scene (services/SceneBehind): its nearer layers over each of
        // them, the very pixels the wallpaper draws there, so only where a window is under them
        // do they show
        PanelWindow {
            id: front
            readonly property string name: scope.modelData.name
            readonly property Item wall: faceArea.wall
            onWallChanged: SceneBehind.setWall(name, wall)
            Component.onCompleted: {
                SceneBehind.setWall(name, wall);
                refresh();
            }
            // the windows' ids, kept as they are while only their places change, so a moved
            // window's layers are not made again
            property var ids: []
            function refresh() {
                const now = SceneBehind.windowsOn(name).map(x => x.id);
                if (JSON.stringify(now) !== JSON.stringify(ids))
                    ids = now;
            }
            Connections {
                target: Niri
                function onWindowsChanged() {
                    front.refresh();
                }
                function onWorkspacesChanged() {
                    front.refresh();
                }
            }
            Connections {
                target: SceneBehind
                function onAppsChanged() {
                    front.refresh();
                }
                function onOnChanged() {
                    front.refresh();
                }
            }

            screen: scope.modelData
            visible: SceneBehind.on && !!wall && ids.length > 0
            color: "transparent"
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.namespace: "angelos-scene-behind"
            mask: Region {}

            Repeater {
                model: front.ids
                SceneFront {
                    required property var modelData
                    readonly property var info: SceneBehind.windowsOn(front.name).find(x => x.id === modelData) || null
                    readonly property string depth: info ? info.depth : ""
                    // behind a thing: just under its z; a scene without that thing takes it by itself
                    readonly property var thing: front.wall && depth.startsWith("behind:") ? front.wall.layers.find(l => l.id === depth.slice(7)) || null : null
                    wall: info ? front.wall : null
                    area: info ? info.rect : Qt.rect(0, 0, 0, 0)
                    plane: !info || !front.wall ? Infinity : thing ? thing.z - 0.5 : front.wall.planeFor(info.rect, depth === "deep" ? 0.45 : 0.2)
                }
            }
        }
    }
}
