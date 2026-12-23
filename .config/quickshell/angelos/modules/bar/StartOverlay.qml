pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.services
import qs.widgets
import qs.modules.mac
import qs.modules.serp  // serp-skin

// Start menu as a layer-shell overlay: opens from the Start button, from a
// Meta tap or over IPC, takes the keyboard and closes on a click outside.
// Looks (Settings → Bar → Start): classic Win98 list, Windows 11 panel (the Win10 skin: tiles) — by the button;
// iPhone-like grid, PSP XMB — the whole screen; Spotlight — a search pill centred in the
// upper third. All of them animate
// through `reveal` (0 → 1) and share the body interface: closeRequested, current,
// reset(), setQuery(text), key(event). While the demon rules: each of them in a hell
// version (re-inked, the circle's rim on its edges), or hell's own (StartHell).
Variants {
    model: Shell.screens

    PanelWindow {
        id: win

        required property var modelData
        readonly property string screenName: modelData.name
        readonly property bool open: Shell.startScreen === screenName
        // while the demon rules Start goes to hell (Y2K → Angel or demon → Start in hell):
        // "skin" — your look in a hell version (re-inked, shaders/hell_ink.frag, the circle's rim),
        // "hell" — hell's own menu (StartHell), "" — untouched
        readonly property bool hellish: !Theme.desktop10 && Angel.demon && Config.y2k.hellStart === "hell"
        readonly property bool hellSkin: !Theme.desktop10 && Angel.demon && Config.y2k.hellStart === "skin"
        // the Golden Gate skin: its own Spotlight (modules/mac/MacSpotlight)
        readonly property string style: hellish ? "hell" : Serp.on ? "serp" : GoldenGate.on ? "mac" : StartPrefs.current === "launcher" ? "spotlight" : StartPrefs.current  // serp-skin; launcher normally opens modules/launcher/Launcher instead
        readonly property bool full: style === "fullscreen" || style === "xmb"
        readonly property bool spot: style === "spotlight" || style === "mac" || style === "serp"  // serp-skin
        property bool shown: false
        property real reveal: 0
        // this look's deep settings (services/StartPrefs: Settings → Bar → Start → Fine-tune)
        readonly property var prefs: StartPrefs.of(Theme.desktop10 && style === "tiles" ? "desktop10" : style === "hell" ? "classic" : style === "mac" || style === "serp" ? "spotlight" : style)  // serp-skin

        screen: modelData
        visible: shown
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.namespace: "angelos-start"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: open ? (Shell.dev ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive) : WlrKeyboardFocus.None

        // built by the click that opens it (modules/LazyWindows): open is already true then
        Component.onCompleted: if (open)
            openChanged()
        onOpenChanged: {
            if (open) {
                shown = true;
                if (body.item && body.item.reset)
                    body.item.reset();
                if (body.item)
                    body.item.current = -1;
                Qt.callLater(win.takePrefill);
                revealAnim.to = 1;
                revealAnim.duration = !win.prefs.anim ? 1 : Math.round((win.full ? 340 : 230) / win.prefs.speed);
                if (win.prefs.sound)
                    Sounds.play("open");
                revealAnim.easing.type = win.full ? Easing.OutQuint : Easing.OutCubic;
                revealAnim.restart();
                Qt.callLater(() => {
                    if (win.open)
                        keys.forceActiveFocus();
                });
            } else if (shown) {
                appMenu.close();
                // typed into: the search flyout takes Start's frame over (Shell.morphStartToSearch);
                // gone as soon as that is on the screen, no fade under it
                if (Shell.searchMorphFrom.width > 0) {
                    revealAnim.stop();
                    handOver.restart();
                    return;
                }
                revealAnim.to = 0;
                revealAnim.duration = !win.prefs.anim ? 1 : Math.round((win.full ? 200 : 140) / win.prefs.speed);
                revealAnim.easing.type = Easing.InCubic;
                revealAnim.restart();
            }
        }
        // `angelos startText …`: the search box of the open Start takes the text
        function takePrefill() {
            if (!open || !body.item || !body.item.setQuery)
                return;
            if (Shell.startPrefill) {
                body.item.setQuery(Shell.startPrefill);
                Shell.startPrefill = "";
            }
        }
        Connections {
            target: Shell
            function onStartPrefillChanged() {
                Qt.callLater(win.takePrefill);
            }
            function onDismissStartOverlay() {
                if (!win.shown)
                    return;
                appMenu.close();
                revealAnim.stop();
                win.reveal = 0;
                win.finishClose();
            }
        }
        // Clear the typed text so the search bindings stop running behind the closed menu.
        function finishClose() {
            shown = false;
            if (body.item && body.item.setQuery)
                body.item.setQuery("");
        }
        Timer {
            id: handOver
            interval: 50
            onTriggered: if (!win.open) {
                win.reveal = 0;
                win.finishClose();
            }
        }
        NumberAnimation {
            id: revealAnim
            target: win
            property: "reveal"
            onFinished: if (!win.open)
                win.finishClose()
        }

        // where the Start button of this screen sits (layer shell does not tell
        // us the bar position, so it is derived from the bar window's anchors).
        // A screen without a bar: the bottom-left corner itself, not a gap for a
        // taskbar that isn't there (#48)
        readonly property rect button: Shell.barButtonRect(Shell.startButtons[screenName], width, height) || Qt.rect(Theme.u * 2, height - Theme.u * 2, Theme.u * 40, 0)
        readonly property bool above: button.y > height / 2
        // a taskbar on the left or the right edge (BarLayout.side): Start opens beside it, from
        // the button's top down, as Windows 10 does
        readonly property string side: BarLayout.side

        // "close on a click outside" off: only the menu takes the pointer, the rest of the
        // screen keeps working under it (Esc or Start close it).
        // Either way only up to the bar's edge (lane): the menu sliding in from behind the bar
        // takes no click over it, and the taskbar keeps working under an open Start — a click on
        // it closes Start (TaskbarWindow) and does what it does, as in Windows. The Start button
        // stays the catcher's: a click there closes Start.
        // (a child Region never gets a null item: an empty one would intersect the mask to nothing)
        mask: Region {
            item: !win.open ? null : win.full || win.prefs.clickOutside ? catcher : body
            Region {
                item: win.full ? catcher : lane
                intersection: Intersection.Intersect
            }
            Region {
                item: win.open && !win.full && win.prefs.clickOutside ? startZone : catcher
                intersection: win.open && !win.full && win.prefs.clickOutside ? Intersection.Combine : Intersection.Intersect
            }
        }
        Item {
            id: startZone
            x: win.button.x
            y: win.button.y
            width: win.button.width
            height: win.button.height
        }
        // (the pixel Spotlight's pill and list are near opaque; its box is mostly air. Golden
        // Gate's is Liquid Glass: blur under its capsule and its results only)
        readonly property var macLook: win.style === "mac" && body.item && body.item.capsuleItem ? body.item : null
        // (Golden Gate's: none while it drops in. Its regions follow the capsule and the panel, and
        // those don't move inside the body that does: the blur stayed where the first frame had
        // them, Theme.u * 10 higher, a second band of glass over the capsule. Set anew at rest)
        // (none while it fades in or out either: niri's blur is all or nothing, it does not fade
        // with the menu — a full-strength frosted box flashed in before the menu and stayed after it)
        BackgroundEffect.blurRegion: !win.shown ? null : win.macLook ? (GoldenGate.blurOn && !revealAnim.running ? macBlur : null) : (Theme.desktop10 ? Theme.desktop10Glass : Config.appearance.blur) && !win.spot && win.open && !revealAnim.running && !handOver.running ? blurRegion : null
        Region {
            id: blurRegion
            item: win.full ? catcher : body
            Region {
                item: win.full ? catcher : lane
                intersection: Intersection.Intersect
            }
        }
        Region {
            id: macBlur
            Region {
                item: win.macLook ? win.macLook.capsuleItem : null
                radius: win.macLook ? win.macLook.capsuleItem.radius : 0
            }
            Region {
                item: win.macLook && win.macLook.panelItem.visible ? win.macLook.panelItem : null
                radius: win.macLook ? win.macLook.panelItem.radius : 0
            }
            // an app's menu (a right click in Spotlight)
            Region {
                item: win.macLook && win.macLook.menuItem && win.macLook.menuItem.visible ? win.macLook.menuItem : null
                radius: GoldenGate.menuRadius
            }
        }

        MouseArea {
            id: catcher
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onPressed: Shell.closeStart()
        }

        Item {
            id: keys
            focus: true
            Keys.onPressed: e => {
                // "typing searches" off: letters do nothing, the keys still walk the menu
                if (!win.prefs.typeSearch && e.text && e.text.trim() !== "" && !(e.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
                    e.accepted = true;
                    return;
                }
                if (body.item)
                    body.item.key(e);
            }
        }

        // the look is built when Start opens and kept a while after it closes (a quick
        // reopen, the closing animation); a closed Start holds nothing on any screen
        Linger {
            id: keep
            when: win.shown
            ms: 30000
        }
        // what the menu may cover: up to its resting edge on the bar's side (and its gap there),
        // never the taskbar — sliding in it comes from behind the bar's edge, as Windows 10's
        // Start does, and neither shows nor takes clicks over the bar while it moves
        Item {
            id: lane
            readonly property bool edged: !win.full && !win.spot && !win.side
            x: 0
            y: edged && !win.above ? body.restY - body.barGap : 0
            width: win.width
            height: (edged && win.above ? body.restY + body.height + body.barGap : win.height) - y
            clip: edged
            Loader {
                id: body
                // Desktop 10: kept built on the taskbar's screen (modules/LazyWindows desktop10Warm)
                active: keep.alive || (Theme.desktop10 && !!Shell.startButtons[win.screenName])
                // the room the look has on this screen: a look taller than that (big fonts, a big art
                // pixel, its own Scale, a small or 2× screen) fits itself in (`room` of the looks: fewer
                // rows, a scrolling list) instead of running off the screen
                readonly property real room: win.full ? win.height : win.spot ? win.height * 0.75 : win.side ? win.height - Theme.u * 8 : win.above ? win.button.y - Theme.u * 4 : win.height - win.button.y - win.button.height - Theme.u * 4
                Binding {
                    target: body.item
                    property: "room"
                    value: body.room
                    when: !!body.item && body.item.room !== undefined
                }
                // Settings → Bar → Start: auto keeps classic at the button and win11 centred;
                // left / center / right pin either of them there. Fullscreen fills.
                // (whole pixels at rest: the button's place comes from mapToItem and may be fractional)
                // (Desktop 10: flush on the taskbar and the screen's edge, as Windows 10's)
                readonly property int barGap: Theme.desktop10 ? 0 : Theme.u * 2
                readonly property real restY: Math.round(win.side ? Math.max(Theme.u * 4, Math.min(win.height - height - Theme.u * 4, win.button.y)) : win.above ? win.button.y - height - barGap : win.button.y + win.button.height + barGap)
                readonly property string align: win.spot ? "center" : Theme.desktop10 ? "button" : Config.bar.startAlign && Config.bar.startAlign !== "auto" ? Config.bar.startAlign : win.style === "win11" ? "center" : "button"
                readonly property real edge: Theme.u * 4
                readonly property real sideX: Theme.desktop10 ? (win.side === "left" ? win.button.x + win.button.width : win.button.x - width) : win.side === "left" ? win.button.x + win.button.width + Theme.u * 4 : win.button.x - width - Theme.u * 4
                x: Math.round(win.full ? 0 : win.side && !win.spot && (align === "button" || align === "center") ? sideX : align === "center" ? (win.width - width) / 2 : align === "left" ? edge : align === "right" ? win.width - width - edge : Math.max(barGap, Math.min(win.width - width - barGap, win.button.x)))
                // win11 (and anything over a centred taskbar) slides up like Windows 11;
                // Fine-tune → Animation can make any of them fade, slide or zoom instead
                readonly property string kind: win.prefs.animKind || "auto"
                readonly property bool slides: kind === "slide" || (kind === "auto" && (win.style === "win11" || win.style === "tiles" || Config.bar.taskbarAlign === "center"))
                readonly property bool zooms: kind === "zoom" || (kind === "auto" && (win.style === "classic" || win.style === "hell") && !slides)
                // Spotlight: a fifth down the screen, dropping in a little
                y: win.full ? 0 : win.spot ? Math.round(win.height * 0.2) - (kind === "auto" || kind === "slide" ? (1 - win.reveal) * Theme.u * 10 : 0) : restY + (slides && !win.side ? (win.above ? 1 : -1) * (1 - win.reveal) * Theme.u * 24 : 0) - lane.y
                opacity: win.full ? 1 : win.reveal
                // classic pops out of its corner, win11 slides, Spotlight swells — while it opens or
                // closes only: at rest the scale is exactly 1, so pixel art stays on whole pixels (a
                // look's own size, Fine-tune → Scale, is laid out by the look: StartPrefs unit/iu)
                scale: win.full ? 1 : 1 - (1 - win.reveal) * (win.spot && kind === "auto" ? 0.04 : zooms ? (kind === "zoom" ? 0.15 : 0.1) : 0)
                transformOrigin: win.side === "left" ? Item.TopLeft : win.side === "right" ? Item.TopRight : align === "right" ? (win.above ? Item.BottomRight : Item.TopRight) : align === "center" ? (win.above ? Item.Bottom : Item.Top) : (win.above ? Item.BottomLeft : Item.TopLeft)
                sourceComponent: ({
                        "fullscreen": fullComp,
                        "xmb": xmbComp,
                        "win11": win11Comp,
                        "tiles": tilesComp,
                        "spotlight": spotComp,
                        "mac": macComp,
                        "serp": serpComp,  // serp-skin
                        "hell": hellComp
                    })[win.style] || classicComp
                // hell's version of whatever look this is
                layer.enabled: win.hellSkin && win.shown
                layer.effect: ShaderEffect {
                    fragmentShader: Qt.resolvedUrl("../../shaders/hell_ink.frag.qsb")
                    property real keep: 0.3
                    property color plate: Theme.hellPlate
                    property color face: Theme.mix(Theme.hellRim, Theme.hellFace, 0.4)
                    property color dim: Theme.hellTextDim
                    property color text: Theme.hellText
                    property color accent: Theme.hellAccent
                }
                onLoaded: {
                    item.closeRequested.connect(Shell.closeStart);
                    if (item.menuAsked)
                        item.menuAsked.connect((items, from, x, y) => {
                            const p = from.mapToItem(null, x, y);
                            appMenu.popup(items, "", p.x, p.y);
                        });
                    if (win.open && item.reset)
                        item.reset();
                    if (win.open)
                        Qt.callLater(win.takePrefill);
                }
                MouseArea {
                    visible: !win.full
                    anchors.fill: parent
                    z: -1
                }
            }
        }
        // a tile's right-click menu, for every look (menuAsked)
        PxMenu {
            id: appMenu
            parentWindow: win
            kind: "panel"
        }
        // hell's version: the circle's rim on the menu's edges (still; HellAmbient may stir it)
        HellEdge {
            visible: win.hellSkin && win.shown && !!body.item && !win.full
            x: body.x
            y: body.y + lane.y
            width: body.width * body.scale
            height: body.height * body.scale
            opacity: body.opacity
            seed: 5
        }
        Component {
            id: classicComp
            StartMenuBody {}
        }
        Component {
            id: win11Comp
            StartWin11 {}
        }
        Component {
            id: tilesComp
            StartTiles {
                roomWidth: win.width - Theme.u * 4
            }
        }
        Component {
            id: fullComp
            StartFullscreen {
                reveal: win.reveal
                width: win.width
                height: win.height
            }
        }
        Component {
            id: xmbComp
            StartXmb {
                reveal: win.reveal
                width: win.width
                height: win.height
            }
        }
        Component {
            id: spotComp
            StartSpotlight {}
        }
        Component {
            id: macComp
            MacSpotlight {}
        }
        // serp-skin: Start in the Serpantinum look
        Component {
            id: serpComp
            SerpLauncher {}
        }
        Component {
            id: hellComp
            StartHell {
                reveal: win.reveal
            }
        }

        RightClickGuard {}
    }
}
