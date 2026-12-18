pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.services
import qs.widgets
import qs.modules.serp  // serp-skin

// The Alt+Tab switcher (services/AltTab) on the screen Alt+Tab was pressed on.
// It exists only while it is shown, so a quick Alt+Tab tap never takes the
// keyboard from the app. Keys: Tab / arrows move, Enter or letting Alt go
// picks, Esc cancels, Delete closes the highlighted window; the mouse picks too, and a
// click beside the switcher (on any screen) cancels it.
// ⌘Tab (AltTab.mode "apps"), and Alt+Tab in Golden Gate, show the apps the Mac way (AltTabMac);
// letting the key go picks.
Scope {
    LazyLoader {
        active: AltTab.shown
        PanelWindow {
            id: win

            screen: Shell.screenByName(AltTab.screenName) || Shell.focusedScreen
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            // takes input: the whole screen — a click beside the switcher cancels it (`outside`);
            // the settings' preview (demo) takes clicks on the switcher only
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            mask: AltTab.demo ? stageOnly : null
            Region {
                id: stageOnly
                item: stage
            }
            WlrLayershell.namespace: "angelos-alttab"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: AltTab.demo ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive

            function appName(w) {
                const e = w && w.app_id ? DesktopEntries.heuristicLookup(w.app_id) : null;
                return e ? e.name : (w && w.app_id ? w.app_id : "?");
            }
            function place(w) {
                const ws = w ? Niri.workspaceById(w.workspace_id) : null;
                if (!ws)
                    return "";
                const names = Config.workspaces.names || {};
                const name = names[ws.output + ":" + ws.idx] || ws.name || "";
                return (name ? name : I18n.t("стол ", "desk ") + ws.idx) + (Quickshell.screens.length > 1 ? " · " + ws.output : "");
            }

            Item {
                id: keys
                anchors.fill: parent
                focus: true
                Keys.onPressed: e => {
                    const k = e.key;
                    if (k === Qt.Key_Escape)
                        AltTab.cancel();
                    else if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space)
                        AltTab.commit();
                    else if (k === Qt.Key_Tab || k === Qt.Key_Right || k === Qt.Key_Down)
                        AltTab.select((AltTab.index + 1) % AltTab.items.length);
                    else if (k === Qt.Key_Backtab || k === Qt.Key_Left || k === Qt.Key_Up)
                        AltTab.select((AltTab.index - 1 + AltTab.items.length) % AltTab.items.length);
                    else if (k === Qt.Key_Delete && AltTab.current && AltTab.mode === "windows")
                        AltTab.closeItem(AltTab.current.id);
                    else
                        return;
                    e.accepted = true;
                }
                // the fallback when the keyboard watcher is not allowed to read keys
                Keys.onReleased: e => {
                    const mod = AltTab.modKey === "meta" ? [Qt.Key_Meta, Qt.Key_Super_L, Qt.Key_Super_R] : [Qt.Key_Alt, Qt.Key_AltGr];
                    if (mod.includes(e.key)) {
                        if (!AltTab.demo)
                            AltTab.commit();
                        e.accepted = true;
                    }
                }
            }

            // while the demon rules (Y2K → Angel or demon → Alt+Tab in hell): "hell" — hell's
            // own switcher (AltTabHell), "skin" — the chosen style re-inked in hell's palette
            // (shaders/hell_ink.frag) with the circle's rim, "" — untouched
            readonly property bool hellOwn: Angel.demon && Config.y2k.hellAltTab === "hell"
            readonly property bool hellSkin: Angel.demon && Config.y2k.hellAltTab === "skin"
            readonly property int skinPad: 0
            // Golden Gate's ⌘Tab panel is Liquid Glass: niri blurs under its rounded slab
            readonly property bool win10: Theme.desktop10 && AltTab.mode === "windows" && !hellOwn
            BackgroundEffect.blurRegion: Serp.on ? (Serp.blurOn && !win.hellOwn ? serpAtBlur : null) : AltTab.mode === "apps" && GoldenGate.on && GoldenGate.blurOn ? atBlur : win.win10 && Theme.desktop10Glass ? win10Blur : null  // serp-skin
            // serp-skin: niri's blur under the skin's island, and the wallpaper for its liquid glass
            Region {
                id: serpAtBlur
                item: stage
                radius: Math.min(Serp.px(24), Math.round(Serp.radius * 1.4))
            }
            SerpBackdrop {
                id: serpAtBack
                origin: Qt.point(0, 0)
            }
            Region {
                id: win10Blur
                item: stage
            }
            Region {
                id: atBlur
                item: stage
                radius: GoldenGate.px(26)
            }

            MouseArea {
                id: outside
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
                onPressed: AltTab.cancel()
            }
            Item {
                id: stage
                anchors.centerIn: parent
                width: Math.min(implicitWidth, win.width - Theme.u * 16)
                height: implicitHeight
                implicitWidth: view.item ? view.item.implicitWidth : 0
                implicitHeight: (view.item ? view.item.implicitHeight : 0) + win.skinPad
                opacity: 0
                scale: win.win10 ? 1 : 0.94   // Windows 10's switcher only fades in
                Component.onCompleted: {
                    opacity = 1;
                    scale = 1;
                }
                Behavior on opacity {
                    NumberAnimation {
                        duration: win.win10 ? 0 : Motion.ms(110)
                    }
                }
                Behavior on scale {
                    NumberAnimation {
                        duration: Motion.ms(140)
                        easing.type: Easing.OutBack
                    }
                }
                // a click on the switcher between its cards is not one beside it
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.AllButtons
                }
                Loader {
                    id: view
                    anchors.fill: parent
                    anchors.topMargin: win.skinPad
                    sourceComponent: Serp.on && !win.hellOwn ? serpLook : AltTab.mode === "apps" ? mac : win.hellOwn ? hell : win.win10 ? win10 : AltTab.style === "ngo" ? ngo : AltTab.style === "y2k" ? y2k : angelos  // serp-skin
                    layer.enabled: win.hellSkin
                    layer.effect: ShaderEffect {
                        property real keep: 0.35
                        fragmentShader: Qt.resolvedUrl("../../shaders/hell_ink.frag.qsb")
                        property color plate: Theme.hellPlate
                        property color face: Theme.mix(Theme.hellRim, Theme.hellFace, 0.4)
                        property color dim: Theme.hellTextDim
                        property color text: Theme.hellText
                        property color accent: Theme.hellAccent
                    }
                }
                // the hell version: the circle's rim on the switcher's edges
                HellEdge {
                    visible: win.hellSkin
                    anchors.fill: view
                    seed: 4
                }
            }
            Component {
                id: angelos
                AltTabAngel {
                    host: win
                }
            }
            Component {
                id: ngo
                AltTabNgo {
                    host: win
                }
            }
            Component {
                id: y2k
                AltTabY2k {
                    host: win
                }
            }
            Component {
                id: hell
                AltTabHell {
                    host: win
                }
            }
            // serp-skin: the skin's switcher
            Component {
                id: serpLook
                SerpAltTab {
                    host: win
                    backdrop: serpAtBack
                }
            }
            // Desktop 10: Windows 10's thumbnails (the style chosen for the other skins stays)
            Component {
                id: win10
                AltTabWin10 {
                    host: win
                }
            }
            Component {
                id: mac
                AltTabMac {
                    host: win
                }
            }

            RightClickGuard {}
        }
    }
    // the stream's view of the switcher (angel-niri): covers over the pictures of apps hidden
    // from the stream (Privacy). It is drawn only into screencasts, so the owner sees every
    // picture and the viewers a card with the app's icon, as before. Mapped after the switcher,
    // so it lies over it on the same layer.
    LazyLoader {
        active: AltTab.shown && AltTab.castCovers.length > 0 && Niri.nativeMinimize
        PanelWindow {
            screen: Shell.screenByName(AltTab.screenName) || Shell.focusedScreen
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            mask: Region {}
            WlrLayershell.namespace: "angelos-alttab-cast"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            Component.onCompleted: Niri.action("SetCastOnlyLayer", {
                "namespace": "angelos-alttab-cast",
                "on": true
            })
            Component.onDestruction: AltTab.castReady = false
            // a few frames for the covers to reach the screen before the pictures under them show
            Timer {
                running: true
                interval: 80
                onTriggered: AltTab.castReady = true
            }
            Repeater {
                model: AltTab.castCovers
                Rectangle {
                    required property var modelData
                    x: modelData.x
                    y: modelData.y
                    width: modelData.w
                    height: modelData.h
                    color: "#1f1f1f"
                    Rectangle {
                        anchors.centerIn: parent
                        width: Math.min(parent.width, Math.round(parent.height * 16 / 9))
                        height: parent.height
                        color: Qt.alpha("#ffffff", 0.06)
                        AppIcon {
                            anchors.centerIn: parent
                            appId: modelData.app
                            size: 48
                        }
                    }
                }
            }
            RightClickGuard {}
        }
    }
    // the other screens: a click there cancels it too (nothing drawn, gone with the switcher)
    Variants {
        model: AltTab.shown && !AltTab.demo ? Shell.screens.filter(s => s !== (Shell.screenByName(AltTab.screenName) || Shell.focusedScreen)) : []
        PanelWindow {
            required property var modelData
            screen: modelData
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            // takes input: a click anywhere here cancels the switcher
            WlrLayershell.namespace: "angelos-alttab-outside"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
                onPressed: AltTab.cancel()
            }
            RightClickGuard {}
        }
    }
}
