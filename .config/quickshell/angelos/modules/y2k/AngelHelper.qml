pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import QtTest
import qs.config
import qs.services
import qs.widgets
import "AngelSprite.js" as AngelArt
import "DemonSprite.js" as DemonArt
import "AngelSpriteMini.js" as AngelMini
import "DemonSpriteMini.js" as DemonMini

// The Y2K helper: a pixel angel (or the demon, services/Angel) floating in the
// bottom-right corner of her screen. Speech bubble with buttons; a click on her
// opens a menu, "Ask…" takes typed questions. Stepped animation at ~8 fps that
// pauses while the screen is locked or covered by a fullscreen window; the
// angel ↔ demon swap drops one through the floor into flames and brings the
// other in.
// On stream (services/StreamAngel) she moves to the streamed screen and sits on the
// taskbar like a streamer at her desk: cut off at the waist on its top edge (the bottom
// of the screen when the bar is elsewhere), her mouth on the streamer's mic, sized by
// Settings → Y2K → The angel on stream (Ctrl + wheel on her too); clicks, the menu and
// the throw into hell work as always.
Scope {
    id: root

    // Her window lost with its screen comes back (#71, #75). niri closes a layer surface
    // whose output goes away (sleep, a monitor that drops off as it powers down, a cable),
    // and Quickshell keeps such a window hidden for good, also once it moves to another
    // screen or the output is back: she talked on, unseen. A window that went away by
    // itself is made anew a moment later (the outputs settle first), on the screen she is
    // on by then; again and again it waits longer (2× each time, up to 30 s) until one stays.
    property bool rebuilding: false
    property int revivals: 0
    function rebuildWindow() {
        rebuilding = true;
        Qt.callLater(() => rebuilding = false);
    }
    Connections {
        target: Happiness
        function onDirectingChanged() {
            // Recreate the normal corner panel after its fullscreen scene geometry.
            if (!Happiness.directing && loader.item)
                root.rebuildWindow();
        }
    }
    Timer {
        id: revive
        interval: Math.min(30000, 400 * Math.pow(2, root.revivals))
        onTriggered: {
            if (!loader.active || !loader.item || loader.item.visible)
                return;
            root.revivals++;
            root.rebuildWindow();
        }
    }

    // created only while she is wanted (no binding on the window's own visible:
    // Quickshell re-applies it when the screen changes, which loops)
    LazyLoader {
        id: loader
        // hidden from you by Mod+Alt+A while OBS runs (StreamAngel.hidden): only her window
        // for OBS draws her (StreamerCast). With no output at all Qt stands a placeholder
        // screen in, with no name: niri closes a window on it at once (#75)
        active: Angel.shown && !Shell.bootOpen && !Shell.bootCover && !!Angel.screen && Angel.screenName !== "" && !StreamAngel.hidden && !root.rebuilding

        PanelWindow {
            id: win

            screen: Angel.screen
            // closed by the compositor (or hidden for a moment while Quickshell moves it to
            // another screen: then it is back before the timer looks)
            onVisibleChanged: if (!visible)
                revive.restart()
            // shown for a while: the next loss is revived quickly again
            Timer {
                running: win.visible && root.revivals > 0
                interval: 10000
                onTriggered: root.revivals = 0
            }
            // on stream: the bar is her desk. The window keeps out of the bar's exclusive
            // zone, so with no gap under it she sits on the bar's top edge (on the
            // screen's bottom edge when the bar is at the top or a side)
            readonly property bool streamer: Angel.streamer
            readonly property bool atLeft: streamer && Config.stream.streamerSide === "left"
            readonly property bool happinessFocus: Happiness.directing && !streamer
            anchors {
                bottom: !win.perched
                top: win.perched || win.happinessFocus
                right: !win.atLeft && !win.perched
                left: win.atLeft || win.perched || win.happinessFocus
            }
            // an auto-hiding taskbar keeps no zone of its own: she would sit where it slides
            // up and cover its buttons (#51), so its height stays free under her
            readonly property bool overHiddenBar: BarLayout.edge === "bottom" && Config.bar.autoHide && !GoldenGate.on && (!Config.bar.screens || Config.bar.screens.length === 0 || Config.bar.screens.includes(screen.name))
            readonly property real helperBottom: (streamer ? 0 : Theme.u * 4) + (overHiddenBar ? Theme.barHeight : 0)
            margins {
                bottom: win.happinessFocus ? 0 : win.helperBottom
                right: win.atLeft || win.happinessFocus ? 0 : Theme.u * 6
                left: win.perched ? win.perchLeft : win.atLeft ? Theme.u * 6 : 0
                top: win.perched ? win.perchTop : 0
            }
            // she sits on a window (her menu → «Sit on the window», Angel.perchedOn): on its top
            // edge a third in from its left, her lower part over it — on its bottom edge, legs
            // hanging, when there is no room above it (a tiled window under the bar); in her corner while its
            // workspace isn't shown, the overview is open or she swaps. Negative margins put the
            // window's empty part off screen (smithay doesn't clamp them); her body stays on it
            readonly property var perch: {
                const w = Angel.perchedOn < 0 || streamer || Niri.overviewOpen ? null : Niri.windows.find(x => x.id === Angel.perchedOn);
                const ws = w ? Niri.workspaceById(w.workspace_id) : null;
                const l = w && !w.is_minimized ? Niri.layoutOf(w) : null;
                const p = l && l.tile_pos_in_workspace_view;
                return p && ws && ws.is_active && ws.output === Angel.screenName ? {
                    "x": p[0],
                    "y": p[1],
                    "w": l.tile_size[0],
                    "h": l.tile_size[1]
                } : null;
            }
            readonly property bool perched: perch !== null && !Angel.transition
            readonly property int perchLeft: !perched ? 0 : Math.round(Math.max(sprite.width - width, Math.min(screen.width - width, perch.x + perch.w / 3 + sprite.width / 2 - width)))
            // where her feet are: the edge she sits on, a fifth of her below it
            readonly property real perchFeet: !perched ? 0 : (perch.y >= sprite.height * 0.8 ? perch.y : perch.y + perch.h) + sprite.height * 0.2
            readonly property int perchTop: !perched ? 0 : Math.round(Math.max(sprite.height + Theme.u * 2 - height, Math.min(screen.height + Theme.u * 2 - height, perchFeet - height + Theme.u * 2)))
            // the window she sat on is gone: back to her corner for good
            Connections {
                target: Niri
                function onWindowsChanged() {
                    if (Angel.perchedOn >= 0 && !Niri.windows.some(x => x.id === Angel.perchedOn))
                        Angel.perchedOn = -1;
                }
            }
            // the window's left edge on its screen (her gaze measures from it)
            readonly property real screenLeft: happinessFocus ? 0 : perched ? perchLeft : atLeft ? Theme.u * 6 : screen.width - margins.right - width
            exclusionMode: win.perched || win.happinessFocus ? ExclusionMode.Ignore : ExclusionMode.Normal
            exclusiveZone: 0
            color: "transparent"
            readonly property real availableWidth: Math.max(1, screen.width - Theme.u * 12)
            readonly property real happinessInset: !happinessFocus ? 0
                : Math.round(Theme.u * 6 * (1 - Happiness.zoom) + (width - sprite.width) * 0.5 * Happiness.zoom)
            readonly property real happinessLift: happinessFocus ? helperBottom + screen.height * 0.105 * Happiness.zoom : 0
            function happinessScale(artHeight, normalPx) {
                const nearPx = Math.max(normalPx, screen.height * 0.6 / Math.max(1, artHeight));
                return normalPx + (nearPx - normalPx) * Happiness.zoom;
            }
            readonly property real spritePadding: Math.min(Theme.u * 12, availableWidth / 4)
            readonly property real maxSpriteWidth: Math.max(1, Math.floor(availableWidth - spritePadding))
            readonly property real maxSpriteHeight: Math.max(1, Math.floor(screen.height * (happinessFocus ? 0.65 : 0.55)))
            implicitWidth: Math.min(availableWidth, Math.max(Theme.u * 160, sprite.width + spritePadding))
            // room above her for the one coming down from the sky, or while she is held
            readonly property int headroom: (Angel.transition ? Theme.u * 70 : grab.held ? Theme.u * 30 : Novel.wantsClick ? Theme.u * 16 : 0) + liftRoom
            // the window doesn't change its height under the pointer (#76): anchored to the
            // bottom, a new height moves its surface's top, and until niri has placed the new
            // size the pointer's coordinates are off by the change — held, she jerked away from
            // the cursor (a jump down could even read as a fling into hell). So the room for
            // the swap, her held lift and a short line of hers is always there, and while she is
            // pressed or held the window doesn't shrink either (the menu closing as she is
            // picked up). The empty space is transparent and outside the input mask below:
            // clicks go through it to the windows under it.
            readonly property real restHeight: Math.min(screen.height * 0.95, sprite.height + Theme.u * 4 + Theme.u * 70 + Theme.u * 80)
            property real keptHeight: 0
            implicitHeight: Math.max(restHeight, body.height + headroom, keptHeight)
            // on stream over fullscreen games too, as OBS sees the screen
            WlrLayershell.layer: win.streamer || win.happinessFocus ? WlrLayer.Overlay : WlrLayer.Top
            WlrLayershell.namespace: "angelos-angel"
            WlrLayershell.keyboardFocus: Angel.menuOpen && ["ask", "assistant"].includes(Angel.menuMode) ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
            // the bubble's own `visible` follows the window's: the mask uses the state
            readonly property bool bubbleOn: (Angel.talking || Angel.menuOpen) && !Angel.transition
            // a cutscene on her screen (the circle coming up, CircleFx) hides her: never over it
            readonly property bool underCutscene: CircleFx.active && CircleFx.shownOn(Angel.screenName)
            mask: Region {
                item: win.underCutscene ? null : hit
                Region {
                    item: win.bubbleOn && !win.underCutscene ? bubble : null
                }
            }

            // ---- 8 fps clock: wings, bobbing, blinking, talking ----
            // The demon keeps still: in hell the clock runs only while she talks, is held,
            // swaps, or stirs — once every few minutes, for a moment (the thing seen from the
            // corner of an eye). Gluttony's authored belly mouth keeps its regular clock
            // at rest, unless calm motion is selected — the belly alone: her wings, tail and
            // eyes rest like any demon's (`swing` stands still while only the belly ticks).
            property int tick: 0
            property int swing: 0
            readonly property bool still: demonArt && !Angel.transition
            readonly property bool bellyClock: sprite.circleSkin && sprite.skin === "gluttony" && !Motion.calm
            property bool stirring: false
            readonly property string assistantMood: Angel.assistant && Angel.assistant.helperMood || ""
            readonly property bool assistantBusy: !!Angel.assistant && Angel.assistant.helperBusy === true
            readonly property bool expressive: !Motion.calm && !Angel.transition && !grab.held
            readonly property bool awake: !still || stirring || Angel.talking || Angel.menuOpen || grab.held || Novel.wantsClick || voiceOn || assistantBusy || !!assistantMood || Angel.petting || onPhone
            // on stream she stays awake over a fullscreen game: the viewers see her
            readonly property bool clockOn: win.visible && (streamer ? !Shell.locked : !Shell.hiddenScreen(Angel.screenName)) && (awake || bellyClock)
            Timer {
                interval: 125
                running: win.clockOn
                repeat: true
                onTriggered: {
                    win.tick++;
                    // a flat battery (Angel.tired ≥ 2): the wings hang still
                    if (win.awake && Angel.tired < 2)
                        win.swing++;
                }
            }
            Timer {
                id: stirWait
                running: win.still && win.visible && !win.stirring && !Motion.calm
                interval: (100 + Math.random() * 200) * 1000
                onTriggered: {
                    win.stirring = true;
                    stirEnd.restart();
                }
            }
            Timer {
                id: stirEnd
                interval: 2600
                onTriggered: {
                    win.stirring = false;
                    stirWait.interval = (100 + Math.random() * 200) * 1000;
                }
            }
            // petted (Angel.petting): eyes shut, a blush that comes and goes softly, a little
            // tilt into each stroke
            readonly property bool petFace: Angel.petting && !grab.held && !Angel.transition
            property real petGlow: petFace ? 1 : 0
            Behavior on petGlow {
                NumberAnimation {
                    duration: win.petFace ? 260 : 900
                }
            }
            property int petTilt: 0
            // the swap flips the sprite halfway through (Angel.becomeDemon/becomeAngel)
            readonly property bool demonArt: Angel.demon
            // asleep on a flat battery: eyes shut; tired: heavier lids, a blink more often
            readonly property bool blinking: petFace || clockOn && (Angel.tired >= 3 || awake && (tick % (Angel.tired ? 13 : 29) === 0 || (expressive && assistantMood === "happy" && tick % 24 < 3)))
            // her own words type out; on stream the streamer's voice moves her mouth too
            // (a PNGtuber's: open on loud syllables, flapping in between)
            readonly property bool voiceOn: streamer && StreamAngel.talking && !Angel.transition
            // on the flip phone with you (PhoneLine): the phone at her ear, her mouth with the call
            readonly property bool onPhone: PhoneLine.talking && PhoneLine.herCall && PhoneLine.call.who === (Angel.demon ? "demon" : "angel")
            readonly property bool mouthOpen: (onPhone && PhoneLine.speaking && tick % 2 === 0) || (Angel.talking && typer.shown < Angel.text.length && tick % 2 === 0) || (voiceOn && (StreamAngel.level > StreamAngel.threshold * 1.5 || tick % 2 === 0)) || yawning
            // tired (a low battery): a long yawn now and then, more often when the wings are down
            readonly property bool yawning: !Angel.transition && !grab.held && !Angel.talking && (Angel.tired === 1 && tick % 320 < 12 || Angel.tired === 2 && tick % 200 < 12)
            // Settings → Y2K → Looks, each of them apart: glitch (the cracked-halo angel /
            // the sleepless neon demon, SpriteRig), chibi (the angel's first pictures) or mini
            // (20×21); the 30×40 pixel sprite only when the pictures are missing; the angel's own
            // past cold is the story's (Angel.angelLook: story/game.json → angel.fallen.look)
            readonly property string angelLook: Angel.angelLook
            readonly property string demonLook: ["glitch", "mini"].includes(Config.y2k.demonLook) ? Config.y2k.demonLook : "glitch"
            readonly property string look: demonArt ? demonLook : angelLook
            readonly property bool mini: look === "mini"
            // her requested size: 75…200 % in 5 % steps; screen bounds cap the rendered size
            readonly property real zoom: Math.max(0.75, Math.min(2, Config.y2k.helperScale || 1))
            // on stream her size is the part above the bar: a share of the screen's height
            // (10…50 %), whole screen pixels per art pixel while there are enough of them
            readonly property real streamShare: Math.max(10, Math.min(50, Config.stream.streamerSize || 30))
            readonly property real waist: sprite.ready && sprite.rig.waist ? sprite.rig.waist : 0.66
            function streamPx(artH) {
                const raw = (win.screen ? win.screen.height : 1080) * streamShare / 100 / Math.max(1, artH * waist);
                return raw >= 3 ? Math.floor(raw) : Math.max(0.5, raw);
            }
            // below the waist she is under the bar's edge (the window ends there)
            readonly property real sink: streamer ? Math.round(sprite.height * (1 - waist)) + Theme.u * 2 : 0
            // she bobs up with the voice and breathes slowly while quiet
            property real voiceBounce: voiceOn && !Motion.still ? StreamAngel.level : 0
            Behavior on voiceBounce {
                NumberAnimation {
                    duration: 90
                }
            }
            readonly property real artPx: sprite.ready ? sprite.px : pixelArt.exactPixel
            readonly property real liftRoom: streamer ? Math.ceil(artPx * 6) : 0
            readonly property real voiceLift: !streamer ? 0 : Math.round(voiceBounce * 4) * artPx + (Motion.still || (still && !stirring) ? 0 : [0, 0, 1, 1][Math.floor(tick / 4) % 4] * artPx)
            readonly property var art: mini ? (demonArt ? DemonMini : AngelMini) : (demonArt ? DemonArt : AngelArt)
            readonly property var frame: {
                if (mouthOpen)
                    return art.talk;
                if (blinking)
                    return art.blink;
                return Math.floor(tick / 3) % 2 ? art.down : art.up;
            }
            readonly property int bob: Angel.transition || Motion.calm || Angel.tired >= 2 || grooving || (still && !stirring && !assistantBusy && !assistantMood) ? 0 : [0, 1, 2, 2, 1, 0, -1, -1][Angel.tired ? Math.floor(tick / 2) % 8 : tick % 8]
            // she nods to the music (Settings → Y2K → Helper, services/Bass): each beat drops her two
            // art pixels and back in two steps; her float stands still meanwhile, the beat moves her.
            // The beat is the kicks' tempo (Bass.beat), so a bass line doesn't shake her and a
            // missed kick doesn't skip a nod; until the tempo is known, the kicks themselves
            readonly property bool grooving: !demonArt && Config.y2k.nod !== false && clockOn && Lyrics.playing && !Motion.calm && !Angel.transition
            onGroovingChanged: Bass.angelListens = grooving
            Component.onCompleted: Bass.angelListens = grooving
            Component.onDestruction: Bass.angelListens = false
            property int nod: 0
            Connections {
                target: win.grooving ? Bass : null
                function onBeat() {
                    win.nod = 2;
                    nodBack.restart();
                }
                function onKicked() {
                    if (Bass.period > 0)
                        return;
                    win.nod = 2;
                    nodBack.restart();
                }
            }
            Timer {
                id: nodBack
                interval: 90
                repeat: true
                running: win.nod > 0
                onTriggered: win.nod--
            }
            // she looks at the pointer, the demon too (Settings → Y2K → Helper): angel-niri says
            // where it is, four times a second while she is shown; stock niri can't, she looks ahead
            property int lookX: 0
            property double askedAt: 0
            Timer {
                interval: 250
                repeat: true
                running: win.visible && !win.underCutscene && !Shell.hiddenScreen(Angel.screenName) && sprite.ready && !!sprite.rig.look && Niri.pointerKnown && !Motion.still && Config.y2k.lookAt !== false
                onRunningChanged: if (!running)
                    win.lookX = 0
                onTriggered: {
                    // (a reply lost with the socket: asked again after a while)
                    if (Date.now() - win.askedAt < 2000)
                        return;
                    win.askedAt = Date.now();
                    Niri.pointer(p => {
                        win.askedAt = 0;
                        if (!p || p.output !== Angel.screenName || stage.moving) {
                            win.lookX = 0;
                            return;
                        }
                        const c = sprite.mapToItem(null, sprite.body.x + sprite.body.width / 2, 0);
                        const dx = p.x - (win.screenLeft + c.x);
                        const near = sprite.body.width * 0.6;
                        win.lookX = dx < -near ? -1 : dx > near ? 1 : 0;
                    });
                }
            }
            // swap motion: the leaving one hops and drops through the floor, the new one
            // climbs out of the flames (demon) or comes down from the sky (angel)
            readonly property real swapY: {
                const p = Angel.swap;
                if (!Angel.transition)
                    return 0;
                const h = sprite.height + Theme.u * 8;
                if (p < 0.5) {
                    const q = p / 0.5;
                    // thrown: she keeps falling from where she was let go
                    if (Angel.thrown)
                        return Angel.throwY + q * q * (h * 1.2 - Angel.throwY);
                    return q < 0.25 ? -Math.sin(q / 0.25 * Math.PI) * Theme.u * 8 : (q - 0.25) / 0.75 * h * 1.2;
                }
                const q = (p - 0.5) / 0.5;
                return Angel.transition === "toHell" ? (1 - q) * h * 1.2 : -(1 - q) * Theme.u * 70;
            }
            // where the sprite is: held by the pointer, springing back, or falling from the throw
            readonly property real offX: Happiness.phase === "depart" ? Happiness.swipeX
                                         : Angel.transition ? (Angel.thrown && Angel.swap < 0.5 ? Angel.throwX : 0) : grab.dx
            readonly property real offY: Happiness.phase === "depart" ? Happiness.swipeY
                                         : Angel.transition ? swapY : grab.dy
            // the angel coming back: from halfway through the swap, and a moment after
            property bool afterglow: false
            property string lastTransition: ""
            readonly property bool resurrecting: (Angel.transition === "ascend" && Angel.swap >= 0.5) || afterglow
            Connections {
                target: Angel
                function onTransitionChanged() {
                    if (!Angel.transition && win.lastTransition === "ascend") {
                        win.afterglow = true;
                        afterglowEnd.restart();
                    }
                    win.lastTransition = Angel.transition;
                }
            }
            Timer {
                id: afterglowEnd
                interval: 1200
                onTriggered: win.afterglow = false
            }
            // hellfire under her: while the swap runs, and as she is pushed into the floor
            readonly property real flames: Angel.transition ? Math.max(0, 1 - Math.abs(Angel.swap - 0.5) * 2.4) : (!demonArt && grab.dy > 0 ? Math.min(1, grab.dy / (sprite.height * 0.55)) : 0)

            Item {
                id: body
                opacity: win.underCutscene ? 0 : 1
                visible: opacity > 0
                Behavior on opacity {
                    NumberAnimation {
                        duration: 180
                    }
                }
                anchors.bottom: parent.bottom
                anchors.bottomMargin: win.happinessLift
                width: parent.width
                height: angel.height + (win.bubbleOn ? bubble.height + Theme.u * 2 + win.liftRoom : 0) + Theme.u * 4

                // ---- speech bubble / menu ----
                PxBox {
                    id: bubble
                    visible: win.bubbleOn
                    anchors.right: win.atLeft ? undefined : parent.right
                    anchors.rightMargin: win.happinessFocus ? Math.max(0, win.happinessInset + (angel.width - width) / 2) : 0
                    anchors.left: win.atLeft ? parent.left : undefined
                    anchors.bottom: angel.top
                    anchors.bottomMargin: Theme.u * 2 + win.liftRoom
                    width: win.happinessFocus ? Math.min(win.width * 0.83, Theme.u * 250) : Theme.u * 150
                    height: bubbleCol.implicitHeight + Theme.u * 8
                    // in hell the bubble is the circle's: its plate, its bone text, its buttons
                    hell: Angel.demon
                    color: Angel.demon ? Theme.hellPanel : Theme.menuSurface
                    shadow: Config.appearance.shadows

                    Column {
                        id: bubbleCol
                        x: Theme.u * 4
                        y: Theme.u * 4
                        width: parent.width - Theme.u * 8
                        spacing: Theme.u * 3

                        Row {
                            width: parent.width
                            spacing: Theme.u * 2
                            // what she says: Undertale letters, typed out and trembling
                            ShakyText {
                                visible: !Angel.menuOpen
                                width: parent.width - closeBtn.width - Theme.u * 2
                                text: Angel.text
                                color: Angel.demon ? Theme.hellText : Theme.text
                                shown: typer.shown
                                shake: 1
                                // Y2K → Text tremble: off | light | strong; the demon's words barely move
                                twitch: Config.y2k.textShake === "off" || Motion.calm ? 0 : (Config.y2k.textShake === "strong" ? 0.18 : 0.05) * (Angel.demon ? 0.5 : 1)
                            }
                            PxText {
                                visible: Angel.menuOpen
                                color: Angel.demon ? Theme.hellText : Theme.text
                                width: parent.width - closeBtn.width - Theme.u * 2
                                text: !Angel.menuOpen ? "" : Angel.menuMode === "assistant" ? (Angel.assistant && Angel.assistant.helperTitle || I18n.t("AI-помощник", "AI assistant")) : Angel.menuMode === "ask" ? (Angel.demon ? I18n.t("Спрашивай. Может, отвечу.", "Go on, ask. Maybe I'll answer.") : I18n.t("Спроси что угодно — и про настройки тоже ♡", "Ask me anything, settings included ♡")) : (Angel.demon ? I18n.t("Ну? Чего тебе? Ангела хочешь — «Спросить…», и проси красиво.", "Well? What do you want? Want your angel — “Ask…”, and beg nicely.") : I18n.t("Чем помочь? ♡", "How can I help? ♡"))
                                wrapMode: Text.Wrap
                            }
                            PxButton {
                                hell: Angel.demon
                                id: closeBtn
                                compact: true
                                flat: true
                                icon: "close"
                                onClicked: Angel.hush()
                            }
                        }

                        // buttons of what she said (undo a prank, show the setting, another joke…):
                        // the first is the one she means; answers to her question (`choice`) all
                        // look the same, none is singled out
                        Flow {
                            visible: !Angel.menuOpen && Angel.actions.length > 0 && typer.shown >= Angel.text.length
                            width: parent.width
                            spacing: Theme.u * 2
                            Repeater {
                                model: Angel.menuOpen ? [] : Angel.actions
                                PxButton {
                                    hell: Angel.demon
                                    required property var modelData
                                    required property int index
                                    compact: true
                                    accent: index === 0 && !modelData.choice
                                    icon: modelData.icon || "heart"
                                    text: modelData.label
                                    onClicked: {
                                        const run = modelData.run;
                                        Angel.hush();
                                        if (run)
                                            run();
                                    }
                                }
                            }
                        }

                        // ---- the menu ----
                        Flow {
                            visible: Angel.menuOpen && Angel.menuMode === "main"
                            width: parent.width
                            spacing: Theme.u * 2
                            PxButton {
                                hell: Angel.demon
                                compact: true
                                accent: true
                                icon: "chat"
                                text: I18n.t("Спросить…", "Ask…")
                                onClicked: Angel.openMenu("ask")
                            }
                            PxButton {
                                hell: Angel.demon
                                visible: !!Angel.assistantUrl
                                compact: true
                                icon: "bot"
                                text: Angel.assistant && Angel.assistant.helperTitle || I18n.t("AI-помощник", "AI assistant")
                                onClicked: Angel.openMenu("assistant")
                            }
                            PxButton {
                                hell: Angel.demon
                                visible: !Angel.demon && !Happiness.playing
                                compact: true
                                icon: "heart"
                                text: "Happiness"
                                enabled: Happiness.eligible
                                onClicked: Happiness.invite()
                            }
                            PxButton {
                                hell: Angel.demon
                                visible: !Angel.demon
                                compact: true
                                icon: "star"
                                text: I18n.t("Совет", "A tip")
                                onClicked: Angel.tip()
                            }
                            PxButton {
                                hell: Angel.demon
                                compact: true
                                icon: "sparkle"
                                text: Angel.demon ? I18n.t("Пошути", "Joke") : I18n.t("Шутка", "A joke")
                                onClicked: Angel.joke()
                            }
                            // she asks something, three answers to pick from (the angel too, while
                            // warm); in a circle it is the demon's talk with the player instead
                            // (Story → closeness, item 12)
                            PxButton {
                                hell: Angel.demon
                                visible: Angel.demon || Story.angelStep < 2
                                compact: true
                                icon: "chat"
                                text: Story.circle ? I18n.t("Поговорить", "Talk") : I18n.t("Поболтаем", "Let's chat")
                                onClicked: Story.circle ? Angel.demonDo("talk") : Angel.talk()
                            }
                            PxButton {
                                hell: Angel.demon
                                visible: Angel.demon && !!Story.circle
                                compact: true
                                icon: "heartHorns"
                                text: I18n.t("Подарок: ", "Gift: ") + Story.giftName()
                                onClicked: Angel.demonDo("gift")
                            }
                            PxButton {
                                hell: Angel.demon
                                visible: Angel.demon && !!Story.circle
                                compact: true
                                icon: "pin"
                                text: I18n.t("Остаться", "Stay")
                                onClicked: Angel.demonDo("stay")
                            }
                            PxButton {
                                hell: Angel.demon
                                visible: !Angel.demon
                                compact: true
                                icon: "gear"
                                text: I18n.t("Настройки", "Settings")
                                onClicked: {
                                    Angel.hush();
                                    Shell.openSettings();
                                }
                            }
                            // on stream she is big (her share of the screen): back to the
                            // little helper, and the way back while OBS runs or after that
                            PxButton {
                                hell: Angel.demon
                                visible: Angel.streamer
                                compact: true
                                icon: "micMute"
                                text: I18n.t("Перестать быть стримером", "Stop being a streamer")
                                onClicked: {
                                    Angel.hush();
                                    StreamAngel.set("drop");
                                }
                            }
                            PxButton {
                                hell: Angel.demon
                                visible: !Angel.streamer && !Config.stream.streamer && (!!Config.stream.streamerDropped || StreamMode.obsUp)
                                compact: true
                                icon: "mic"
                                text: I18n.t("Снова стример", "Streamer again")
                                onClicked: {
                                    Angel.hush();
                                    StreamAngel.set("on");
                                }
                            }
                            // she sits on the window in front (Niri.focusedWindow), on her screen
                            PxButton {
                                readonly property var w: Niri.focusedWindow
                                hell: Angel.demon
                                visible: !win.perched && !Angel.streamer && !!w && !!(Niri.layoutOf(w) || {}).tile_pos_in_workspace_view && (Niri.workspaceById(w.workspace_id) || {}).output === Angel.screenName
                                compact: true
                                icon: "window"
                                text: I18n.t("Сесть на окно", "Sit on the window")
                                onClicked: {
                                    Angel.hush();
                                    Angel.perchedOn = w.id;
                                }
                            }
                            PxButton {
                                hell: Angel.demon
                                visible: win.perched
                                compact: true
                                icon: "arrowDown"
                                text: I18n.t("Вернуться в угол", "Back to the corner")
                                onClicked: {
                                    Angel.hush();
                                    Angel.perchedOn = -1;
                                }
                            }
                            PxButton {
                                hell: Angel.demon
                                compact: true
                                icon: "moon"
                                text: Angel.demon ? I18n.t("Отстань на час", "Leave me for an hour") : I18n.t("Спрячься на час", "Hide for an hour")
                                onClicked: Angel.hide(60)
                            }
                            // the portal: open after the angel's third comeback (or for the owner) —
                            // heaven ↔ hell at once, no begging and no throwing
                            PxButton {
                                hell: Angel.demon
                                visible: Angel.portalOpen
                                compact: true
                                accent: true
                                icon: "sparkle"
                                text: Angel.demon ? I18n.t("Портал в рай", "Portal to heaven") : I18n.t("Портал в ад", "Portal to hell")
                                onClicked: Angel.portal()
                            }
                            PxButton {
                                hell: Angel.demon
                                compact: true
                                icon: "close"
                                text: I18n.t("Выключить", "Turn off")
                                onClicked: {
                                    Angel.hush();
                                    Story.act("helper.off");
                                    Config.y2k.helper = false;
                                }
                            }
                        }

                        // Plugin-owned input/confirmation panel, in both heaven and hell.
                        Loader {
                            width: parent.width
                            active: Angel.menuOpen && Angel.menuMode === "assistant" && !!Angel.assistantUrl
                            visible: active
                            source: active ? Angel.assistantUrl : ""
                            height: active && item ? item.implicitHeight : 0
                        }

                        // ---- Ask… ----
                        PxField {
                            id: askField
                            keepFocus: true
                            visible: Angel.menuOpen && Angel.menuMode === "ask"
                            width: parent.width
                            icon: "chat"
                            placeholder: Angel.demon ? I18n.t("Ну, спроси…", "Go on, ask…") : I18n.t("Например: как сделать крупнее?", "E.g. how do I make things bigger?")
                            onAccepted: {
                                const q = text;
                                text = "";
                                Angel.answer(q);
                            }
                            onKeyPressed: e => {
                                if (e.key === Qt.Key_Escape) {
                                    Angel.hush();
                                    e.accepted = true;
                                }
                            }
                            onVisibleChanged: if (visible)
                                focusLater.restart()
                            Timer {
                                id: focusLater
                                interval: 60
                                onTriggered: askField.focusField()
                            }
                        }
                        Flow {
                            visible: Angel.menuOpen && Angel.menuMode === "ask"
                            width: parent.width
                            spacing: Theme.u * 2
                            PxButton {
                                hell: Angel.demon
                                visible: Angel.demon
                                compact: true
                                accent: true
                                icon: "heart"
                                text: Angel.now && Story.tryLabel(I18n.t("Искать выход", "Seek the way out"))
                                onClicked: Angel.plea()
                            }
                            PxButton {
                                hell: Angel.demon
                                compact: true
                                icon: "sparkle"
                                text: I18n.t("Пошути", "Tell a joke")
                                onClicked: Angel.joke()
                            }
                            PxButton {
                                hell: Angel.demon
                                visible: !Angel.demon
                                compact: true
                                icon: "star"
                                text: I18n.t("Дай совет", "Give me a tip")
                                onClicked: Angel.tip()
                            }
                            PxButton {
                                hell: Angel.demon
                                compact: true
                                icon: "chat"
                                text: I18n.t("Как дела?", "How are you?")
                                onClicked: Angel.answer(I18n.t("как дела", "how are you"))
                            }
                            PxButton {
                                hell: Angel.demon
                                compact: true
                                icon: "info"
                                text: I18n.t("Кто ты?", "Who are you?")
                                onClicked: Angel.answer(I18n.t("кто ты", "who are you"))
                            }
                            PxButton {
                                hell: Angel.demon
                                compact: true
                                flat: true
                                icon: "arrowLeft"
                                text: I18n.t("Назад", "Back")
                                onClicked: Angel.openMenu("main")
                            }
                        }
                    }
                }

                // typewriter for the bubble text: a letter at a time, each with a
                // "pip" of her voice like in Undertale (Y2K → Sounds → Voices)
                QtObject {
                    id: typer
                    property int shown: 0
                }
                Timer {
                    interval: 32
                    running: Angel.talking && typer.shown < Angel.text.length
                    repeat: true
                    onTriggered: {
                        typer.shown = Math.min(Angel.text.length, typer.shown + 1);
                        const c = Angel.text.charAt(typer.shown - 1);
                        if (/[0-9A-Za-zÀ-ɏЀ-ӿ]/.test(c))
                            voice.pip(c);
                    }
                }
                Connections {
                    target: Angel
                    function onTextChanged() {
                        typer.shown = 0;
                        if (voice.on)
                            Sounds.ensure();
                    }
                }
                // a few players take turns: a pip is shorter than a letter
                Item {
                    id: voice
                    readonly property bool on: Sounds.enabled("voice") && !StreamMode.quiet && Sounds.ready && !(Shell.gaming && Shell.fullscreenOn(Angel.screenName))  // no pips while a game fills her screen
                    // loaded once the pack is ready: an older, louder pack is synthesised again first
                    readonly property string clip: Sounds.ready ? Sounds.dir + "/" + (Angel.demon ? "voiceDemon" : "voiceAngel") + ".wav" : ""
                    // decoded ahead in sfx-player, so the first letter isn't late
                    onClipChanged: if (on)
                        Sounds.playFile(clip, 0)
                    onOnChanged: if (on)
                        Sounds.playFile(clip, 0)
                    // past cold (story/game.json → angel.fallen) her voice is broken: no pips — a
                    // syllable on each vowel, one of five, never the same twice running, not on
                    // top of the last one's start (Sounds.fallenVoice, scripts/y2k-sounds.py)
                    readonly property bool broken: !Angel.demon && Story.angelFallen
                    property int lastSyllable: -1
                    property double sungAt: 0
                    function syllable(c) {
                        if (!/[аеёиоуыэюяaeiouy]/i.test(c) || Date.now() - sungAt < 90)
                            return;
                        let v = Math.floor(Math.random() * 5);
                        if (v === lastSyllable)
                            v = (v + 1 + Math.floor(Math.random() * 4)) % 5;
                        lastSyllable = v;
                        sungAt = Date.now();
                        const name = Sounds.fallenVoice[v];
                        Sounds.playFile(Sounds.dir + "/" + name + ".wav", Sounds.volumeOf(name));
                    }
                    function pip(c) {
                        if (!on)
                            return;
                        if (broken)
                            return syllable(c);
                        // sfx-player mixes, so a pip rings over the last one's tail
                        Sounds.playFile(clip, Sounds.volumeOf("voiceAngel"));
                    }
                }

                // ---- the angel (or the demon) ----
                Item {
                    id: angel
                    anchors.right: win.atLeft ? undefined : parent.right
                    anchors.rightMargin: win.happinessInset
                    anchors.left: win.atLeft ? parent.left : undefined
                    anchors.bottom: parent.bottom
                    width: sprite.width
                    height: sprite.height + Theme.u * 4 - win.sink

                    // the window takes the pointer over her body, where she stands at
                    // rest; the air around the wings and the tail lets clicks through
                    Item {
                        id: hit
                        x: sprite.body.x
                        y: Theme.u * 2 + sprite.body.y
                        width: sprite.body.width
                        height: Math.max(1, Math.min(sprite.body.height, angel.height - y))
                    }

                    // her stage reaches up into the sky and across the window while she
                    // moves; below the floor she is cut off (drops through it instead of
                    // over the bar)
                    Item {
                        id: stage
                        readonly property bool moving: !!Angel.transition || grab.held || Happiness.phase === "depart"
                        anchors.bottom: parent.bottom
                        anchors.right: win.atLeft ? undefined : parent.right
                        anchors.rightMargin: moving ? -win.happinessInset : 0
                        anchors.left: win.atLeft ? parent.left : undefined
                        width: moving ? win.width : parent.width
                        height: parent.height + win.headroom
                        clip: moving

                        // the angel is back from the dead: she floats down a column of
                        // light in a glow, and it lingers a moment after she lands
                        Item {
                            id: rise
                            anchors.fill: parent
                            opacity: win.resurrecting ? 1 : 0
                            visible: opacity > 0
                            Behavior on opacity {
                                NumberAnimation {
                                    duration: 450
                                }
                            }
                            readonly property real cx: sprite.x + sprite.body.x + sprite.body.width / 2
                            readonly property real cy: sprite.y + sprite.body.y + sprite.body.height / 2
                            Rectangle {
                                x: rise.cx - width / 2
                                width: sprite.width * 0.8
                                height: sprite.y + sprite.height * 0.85
                                gradient: Gradient {
                                    GradientStop {
                                        position: 0
                                        color: Qt.rgba(1, 0.95, 0.72, 0)
                                    }
                                    GradientStop {
                                        position: 0.55
                                        color: Qt.rgba(1, 0.95, 0.72, 0.28)
                                    }
                                    GradientStop {
                                        position: 1
                                        color: Qt.rgba(1, 0.98, 0.86, 0.5)
                                    }
                                }
                            }
                            // the glow in stepped pixel rings, breathing with the 8 fps clock
                            Repeater {
                                model: 3
                                Rectangle {
                                    required property int index
                                    readonly property real pad: Theme.u * (3 + index * 5 + (win.tick + index) % 2)
                                    x: sprite.x - pad
                                    y: sprite.y - pad
                                    width: sprite.width + pad * 2
                                    height: sprite.height + pad * 2
                                    radius: Theme.u * (6 + index * 3)
                                    color: Qt.rgba(1, 0.92, 0.6, 0.2 - index * 0.055)
                                }
                            }
                            // sparkles around her, twinkling in turns
                            Repeater {
                                model: 6
                                PxIcon {
                                    required property int index
                                    readonly property real a: index / 6 * Math.PI * 2 + win.tick * 0.35
                                    name: "sparkle"
                                    pixel: Math.max(1, Theme.u)
                                    fill: "#fff3b0"
                                    fill3: "#ffe07a"
                                    x: rise.cx + Math.cos(a) * sprite.body.width * 0.85 - width / 2
                                    y: rise.cy + Math.sin(a) * sprite.height * 0.55 - height / 2
                                    visible: (win.tick + index) % 3 !== 0
                                }
                            }
                        }

                        // asleep on a flat battery (Angel.tired 3): "z Z" drift up from her head
                        Repeater {
                            model: Angel.tired >= 3 && !stage.moving ? 2 : 0
                            PxText {
                                id: zz
                                required property int index
                                // motion off (the eco mode too): they hang where they are
                                readonly property real t: Motion.still ? 0.25 + index * 0.4 : ((win.tick + index * 12) % 24) / 24
                                z: 3
                                text: index ? "Z" : "z"
                                kind: index ? "title" : "body"
                                color: win.demonArt ? Theme.hellAccent : Theme.accent
                                opacity: 1 - t
                                x: sprite.x + sprite.width * (win.atLeft ? 0.25 : 0.62) + t * Theme.u * 6
                                y: sprite.y + sprite.height * 0.12 - t * Theme.u * 14
                            }
                        }

                        // her pictures in parts: wings (and the demon's tail) swing,
                        // she blinks and talks (sprites/, SpriteRig)
                        SpriteRig {
                            id: sprite
                            x: (win.atLeft ? 0 : stage.width - width - (stage.moving ? win.happinessInset : 0)) + win.offX
                            // + 0.02: at a fractional size a screen pixel centred right on an art-pixel edge picked
                            // its row by float error, so one row (above the bow) flickered while bobbing (#85)
                            y: stage.height - angel.height + Theme.u * 2 + (stage.moving ? 0 : (win.streamer ? -win.voiceLift : win.bob * Math.max(1, Theme.u / 2)) + win.nod * Math.max(1, Math.round(win.artPx))) + win.offY + 0.02
                            width: ready ? implicitWidth : pixelArt.width
                            height: ready ? implicitHeight : pixelArt.height
                            who: win.demonArt ? "demon" : "angel"
                            tick: win.tick
                            swingTick: win.swing
                            blink: win.blinking
                            talk: win.mouthOpen
                            // Small whole-rig gestures keep authored sprite parts aligned.
                            rotation: win.petFace && !Motion.calm ? win.petTilt * 2 : win.expressive ? win.assistantBusy ? Math.sin(win.tick * 0.23) * 2 : win.assistantMood === "happy" ? Math.sin(win.tick * 0.65) * 3 : win.assistantMood === "concerned" ? -2 : 0 : 0
                            // a flat battery (Angel.tired): she slumps — still, so in the eco mode too
                            transform: Rotation {
                                origin.x: sprite.width / 2
                                origin.y: sprite.height
                                angle: Angel.transition || grab.held || Angel.tired < 2 ? 0 : (win.atLeft ? 1 : -1) * (Angel.tired >= 3 ? 6 : 3)
                            }
                            transformOrigin: Item.Bottom
                            flutter: grab.held || (win.expressive && win.assistantMood === "happy")
                            // past cold she cries (story/game.json → angel.fallen); motion off: no drops
                            tears: !win.demonArt && Story.angelFallen && !Motion.still
                            blush: win.petGlow
                            lookX: win.lookX
                            // her skin from heaven's prayers (services/HeavenStars)
                            layer.enabled: !win.demonArt && ready && HeavenStars.worn !== null
                            layer.smooth: false
                            layer.effect: AngelSkinFx {
                                skin: HeavenStars.worn
                            }
                            use: win.look === "chibi" || win.look === "glitch" || win.look === "ophanim"
                            // each figure's pictures, both read up front: the swap flips at once
                            // even when the angel's look and the demon's differ
                            angelVariant: win.angelLook === "glitch" || win.angelLook === "ophanim" ? win.angelLook : ""
                            demonVariant: win.demonLook === "glitch" ? "glitch" : ""
                            // the circle's own demon, once her pictures are cut (sprite-rig.py skins);
                            // the debug panel may stand any circle's demon here
                            skin: !win.demonArt ? "" : GameDebug.skin === "-" ? "" : GameDebug.skin || (Story.inHell ? HellLook.circle : "")
                            // At Theme.u=2, the 236px circle body is ~271px at 115%.
                            // Bound the whole rig, including wings, without changing the saved zoom.
                            px: ready ? Math.min(win.streamer ? win.streamPx(rig.size[1]) : win.happinessScale(rig.size[1], Math.max(1, Theme.u / 2) * win.zoom),
                                                 win.maxSpriteWidth / Math.max(1, rig.size[0]),
                                                 win.maxSpriteHeight / Math.max(1, rig.size[1]))
                                      : Math.max(1, Theme.u / 2) * win.zoom

                            // in hell too she is drawn in her own colours, as the author painted her:
                            // no recolouring into the circle's palette (each circle has its own girl)

                            // without the pictures: the 30×40 pixel sprite, 3 screen
                            // pixels each at the default size; the mini ones 4 each
                            PxIcon {
                                id: pixelArt
                                visible: !sprite.ready
                                bitmap: sprite.ready ? null : win.frame
                                pixel: win.mini ? Theme.u * 2 : Math.max(2, Math.round(Theme.u * 1.5))
                                exactPixel: Math.min(win.streamer ? win.streamPx(win.frame.length) : win.happinessScale(win.frame.length, pixel * win.zoom),
                                                     win.maxSpriteWidth / Math.max(1, win.frame.reduce((w, row) => Math.max(w, row.length), 0)),
                                                     win.maxSpriteHeight / Math.max(1, win.frame.length))
                                // the mini ones: the colours they had, from the theme
                                ink: win.demonArt ? "#1a0a14" : (Theme.dark ? Theme.text : Theme.edge)
                                body: win.demonArt ? "#f7d9e3" : "#ffd9c7"
                                fill: win.demonArt ? "#ff3b6b" : Theme.accent
                                fill2: "#3a1a46"
                                fill3: Theme.dark ? "#ffe07a" : "#f5c542"
                                light: win.demonArt ? "#7a1e46" : "#ffffff"
                                bad: "#d8203a"
                                // the adult ones: her own colours; the angel's pink follows the accent
                                palette: win.mini ? ({}) : win.demonArt ? DemonArt.palette : Object.assign({}, AngelArt.palette, {
                                    "o": Theme.hex(Theme.accent)
                                })
                            }
                        }
                        // hearts from under the hand as she is petted; a burst when she grows warmer
                        HeartBurst {
                            id: petHearts
                            anchors.fill: parent
                            z: 4
                            poolSize: 24
                            gravity: 0.08
                            colors: win.demonArt ? [Theme.hellAccent, "#ff3b6b", "#c01848"] : [Theme.accent, "#ff7aa8", "#ffb3cc"]
                            Connections {
                                target: Angel
                                function onPetWarmer() {
                                    if (!Motion.still)
                                        petHearts.burst(sprite.x + sprite.body.x + sprite.body.width / 2, sprite.y + sprite.body.y + sprite.body.height * 0.2, 14, Theme.u * 8);
                                }
                            }
                        }
                        // the flip phone at her ear while she talks to you on it
                        PxIcon {
                            visible: win.onPhone && !stage.moving
                            z: 3
                            name: "phone"
                            pixel: Math.max(Theme.u, Math.round(sprite.body.width / 26))
                            fill: win.demonArt ? Theme.hellAccent : Theme.accent
                            x: win.atLeft ? sprite.x + sprite.body.x + sprite.body.width * 0.78 : sprite.x + sprite.body.x + sprite.body.width * 0.04 - width * 0.5
                            y: sprite.y + sprite.body.y + sprite.body.height * 0.2 + (win.tick % 8 < 4 ? 0 : Theme.u)
                        }
                        // the novel has a question for you: a "?" bobbing over her head (click her)
                        PxBox {
                            visible: Novel.wantsClick && !win.bubbleOn && !stage.moving
                            x: sprite.x + sprite.body.x + (sprite.body.width - width) / 2
                            y: Math.max(0, sprite.y + sprite.body.y - height - Theme.u * 3 + (win.tick % 4 < 2 ? 0 : -Theme.u))
                            width: Theme.u * 11
                            height: Theme.u * 13
                            color: Angel.demon ? Theme.hellBlood : Theme.accent
                            PxText {
                                anchors.centerIn: parent
                                kind: "title"
                                font.bold: true
                                color: Angel.demon ? Theme.hellText : Theme.selectText
                                text: "?"
                            }
                        }
                        // hellfire at the floor under her while they swap, or as she is
                        // pushed down
                        Row {
                            visible: win.flames > 0
                            opacity: win.flames
                            anchors.bottom: parent.bottom
                            x: sprite.x + sprite.body.x + (sprite.body.width - width) / 2
                            spacing: 0
                            Repeater {
                                model: 4
                                PxIcon {
                                    required property int index
                                    name: "fire"
                                    pixel: Theme.u * 2
                                    // the circle's fire, not a cartoon's: its accent, its blood, its dim light
                                    ink: Theme.hellEdge
                                    fill3: Theme.hellAccent
                                    bad: Theme.hellBlood
                                    light: Theme.hellFlame
                                    y: ((win.tick + index) % 2) * Theme.u
                                }
                            }
                        }
                    }
                    // a click opens her menu; press and drag picks her up. Let go deep
                    // below the floor (or fling her down) and she falls into hell;
                    // anything less and she springs back. The demon always springs back.
                    MouseArea {
                        id: grab
                        anchors.fill: parent
                        enabled: !Angel.transition && Happiness.phase !== "approach" && Happiness.phase !== "depart"
                        cursorShape: dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                        property bool dragging: false
                        readonly property bool held: dragging || spring.running
                        // petting: the pointer, no button, swung to and fro over her head. Three
                        // turns, each within 0.9 s of the last, begin it; then every turn is a stroke
                        hoverEnabled: true
                        property int petDir: 0          // which way the pointer goes: -1 left, 1 right
                        property real petEdge: 0        // the farthest x of this swing (sprite px)
                        property int petTurns: 0
                        property double petTurnAt: 0
                        property bool petAnchored: false
                        onExited: {
                            petDir = 0;
                            petAnchored = false;
                        }
                        function petMove(mx, my) {
                            if (Angel.transition)
                                return;
                            const p = grab.mapToItem(sprite, mx, my);
                            const b = sprite.body;
                            if (p.x < b.x || p.x > b.x + b.width || p.y < b.y || p.y > b.y + b.height * 0.42) {
                                petDir = 0;
                                petAnchored = false;
                                return;
                            }
                            const swing = Math.max(Theme.u * 3, b.width * 0.12);
                            // just come over her head: this is where the first swing starts from
                            if (!petAnchored) {
                                petAnchored = true;
                                petEdge = p.x;
                                return;
                            }
                            const d = p.x - petEdge;
                            if (petDir === 0) {
                                if (Math.abs(d) > swing) {
                                    petDir = d > 0 ? 1 : -1;
                                    petEdge = p.x;
                                }
                                return;
                            }
                            if (d * petDir > 0) {
                                petEdge = p.x;
                                return;
                            }
                            if (Math.abs(d) < swing)
                                return;
                            // turned back far enough: a stroke
                            petDir = -petDir;
                            petEdge = p.x;
                            const t = Date.now();
                            petTurns = t - petTurnAt < 900 ? petTurns + 1 : 1;
                            petTurnAt = t;
                            if (petTurns < 3 && !Angel.petting)
                                return;
                            Angel.stroke();
                            win.petTilt = petDir;
                            if (!Motion.still && Math.random() < 0.6) {
                                const h = grab.mapToItem(stage, mx, my);
                                petHearts.pop(h.x, h.y - Theme.u * 4);
                            }
                        }
                        // the window keeps its height from the press until she is back (#76)
                        readonly property bool holding: pressed || held
                        onHoldingChanged: win.keptHeight = holding ? win.implicitHeight : 0
                        property real dx: 0
                        property real dy: 0
                        property point start
                        property real vy: 0                      // downward speed, px/ms
                        property real lastY: 0
                        property double lastT: 0
                        readonly property real deep: sprite.height * 0.55

                        property bool unperched: false
                        property bool happinessGesture: false
                        onPressed: m => {
                            unperched = false;
                            happinessGesture = Happiness.phase === "armed";
                            spring.stop();
                            start = Qt.point(m.x, m.y);
                            dragging = false;
                            dx = 0;
                            dy = 0;
                            vy = 0;
                            lastY = m.y;
                            lastT = Date.now();
                        }
                        onPositionChanged: m => {
                            if (!pressed)
                                return petMove(m.x, m.y);
                            if (unperched)
                                return;
                            if (!dragging) {
                                if (Math.abs(m.x - start.x) + Math.abs(m.y - start.y) < Theme.u * 3)
                                    return;
                                if (win.perched) {
                                    unperched = true;
                                    Angel.perchedOn = -1;
                                    return;
                                }
                                dragging = true;
                                if (!happinessGesture)
                                    Angel.grabbed();
                            }
                            const now = Date.now();
                            if (now > lastT) {
                                vy = vy * 0.4 + (m.y - lastY) / (now - lastT) * 0.6;
                                lastY = m.y;
                                lastT = now;
                            }
                            if (happinessGesture) {
                                dx = Math.max(-Theme.u * 26, Math.min(sprite.width, m.x - start.x));
                                dy = Math.max(-Theme.u * 15, Math.min(Theme.u * 15, (m.y - start.y) * 0.25));
                            } else {
                                dx = win.atLeft ? Math.max(-Theme.u * 4, Math.min(win.width - sprite.width, m.x - start.x)) : Math.max(-(win.width - sprite.width), Math.min(Theme.u * 4, m.x - start.x));
                                dy = Math.max(-Theme.u * 26, m.y - start.y);
                            }
                        }
                        onReleased: m => {
                            if (unperched)
                                return;
                            if (!dragging) {
                                if (happinessGesture)
                                    return;
                                // the novel waits for this click ("?" over her): its question comes
                                if (!Angel.menuOpen && Novel.click())
                                    return;
                                if (Angel.menuOpen)
                                    Angel.hush();
                                else
                                    Angel.openMenu("main");
                                return;
                            }
                            if (happinessGesture) {
                                const entered = Happiness.release(m.x - start.x, m.y - start.y, dx, dy);
                                dragging = false;
                                if (!entered)
                                    spring.start();
                                return;
                            }
                            dragging = false;
                            // flung (fast) or pushed down slowly, on purpose: the game weighs it. A
                            // flick needs a real fling now: 6 steps at 0.9 px/ms was a picture
                            // moved aside, and the desktop went to hell (16.10)
                            const flung = dy > Theme.u * 14 && vy > 1.5;
                            const thrown = !Angel.demon && (dy > deep || flung);
                            Angel.released(thrown, dx, dy, vy > 0.9);
                            if (thrown) {
                                dx = 0;
                                dy = 0;
                            } else {
                                spring.start();
                            }
                        }
                        onCanceled: {
                            dragging = false;
                            spring.start();
                        }
                        // Ctrl + wheel: 75…200 %, 5 % a notch; on stream her share of the
                        // screen, 10…50 %, 2 % a notch
                        property real wheelRest: 0
                        onWheel: w => {
                            if (!(w.modifiers & Qt.ControlModifier)) {
                                w.accepted = false;
                                return;
                            }
                            wheelRest += w.angleDelta.y !== 0 ? w.angleDelta.y / 120 : w.pixelDelta.y / 40;
                            const notches = wheelRest > 0 ? Math.floor(wheelRest) : Math.ceil(wheelRest);
                            if (!notches)
                                return;
                            wheelRest -= notches;
                            if (win.streamer) {
                                const share = Math.max(10, Math.min(50, Math.round(win.streamShare + notches * 2)));
                                if (share !== Config.stream.streamerSize)
                                    Config.stream.streamerSize = share;
                                sizeNote.show();
                                return;
                            }
                            const next = Math.max(0.75, Math.min(2, Math.round((win.zoom + notches * 0.05) * 100) / 100));
                            if (next !== Config.y2k.helperScale)
                                Config.y2k.helperScale = next;
                            sizeNote.show();
                        }
                        // dev (`angelos helper "drag DX DY MS"`): the same drag, replayed
                        TestEvent {
                            id: sim
                        }
                        Timer {
                            id: replay
                            property var path: []
                            interval: 16
                            repeat: true
                            onTriggered: {
                                const p = path.shift();
                                if (p.up)
                                    sim.mouseRelease(grab, p.x, p.y, Qt.LeftButton, Qt.NoModifier, -1);
                                else
                                    sim.mouseMove(grab, p.x, p.y, -1, Qt.LeftButton, Qt.NoModifier);
                                if (!path.length)
                                    stop();
                            }
                        }
                        // dev (`angelos helper "pet N"`): the pointer, no button, to and fro over her head
                        Timer {
                            id: petReplay
                            property var path: []
                            interval: 16
                            repeat: true
                            onTriggered: {
                                const p = path.shift();
                                sim.mouseMove(grab, p.x, p.y, -1, Qt.NoButton, Qt.NoModifier);
                                if (!path.length)
                                    stop();
                            }
                        }
                        Connections {
                            target: Angel
                            enabled: Shell.dev
                            function onDevPet(swings) {
                                const b = sprite.body, head = grab.mapFromItem(sprite, b.x + b.width / 2, b.y + b.height * 0.22);
                                const reach = b.width * 0.3, path = [];
                                for (let i = 0; i <= swings * 12; i++)
                                    path.push({
                                        "x": head.x + Math.sin(i / 12 * Math.PI) * reach,
                                        "y": head.y
                                    });
                                petReplay.path = path;
                                petReplay.start();
                            }
                        }
                        Connections {
                            target: Angel
                            enabled: Shell.dev
                            function onDevDrag(ddx, ddy, ms) {
                                const x0 = grab.width / 2, y0 = grab.height / 2, n = Math.max(2, Math.round(ms / 16));
                                sim.mousePress(grab, x0, y0, Qt.LeftButton, Qt.NoModifier, -1);
                                const path = [];
                                for (let i = 1; i <= n; i++)
                                    path.push({
                                        "x": x0 + ddx * i / n,
                                        "y": y0 + ddy * i / n
                                    });
                                path.push({
                                    "x": x0 + ddx,
                                    "y": y0 + ddy,
                                    "up": true
                                });
                                replay.path = path;
                                replay.start();
                            }
                        }
                        // back to her place with a little bounce
                        ParallelAnimation {
                            id: spring
                            NumberAnimation {
                                target: grab
                                property: "dx"
                                to: 0
                                duration: 320
                                easing.type: Easing.OutBack
                            }
                            NumberAnimation {
                                target: grab
                                property: "dy"
                                to: 0
                                duration: 320
                                easing.type: Easing.OutBack
                            }
                        }
                    }
                }
            }

            // the size, for a moment, as Ctrl + wheel changes it
            PxBox {
                id: sizeNote
                function show() {
                    opacity = 1;
                    sizeFade.restart();
                }
                opacity: 0
                visible: opacity > 0
                anchors.right: win.atLeft ? undefined : parent.right
                anchors.left: win.atLeft ? parent.left : undefined
                anchors.rightMargin: Theme.u * 2
                anchors.leftMargin: Theme.u * 2
                y: parent.height - angel.height + Theme.u * 2
                width: sizeText.implicitWidth + Theme.u * 6
                height: sizeText.implicitHeight + Theme.u * 3
                color: Theme.menuSurface
                PxText {
                    id: sizeText
                    anchors.centerIn: parent
                    text: Math.round(win.streamer ? win.streamShare : win.zoom * 100) + "%"
                    kind: "tiny"
                }
                Timer {
                    id: sizeFade
                    interval: 900
                    onTriggered: sizeNote.opacity = 0
                }
                Behavior on opacity {
                    NumberAnimation {
                        duration: 200
                    }
                }
            }

            RightClickGuard {}
        }
    }
}
