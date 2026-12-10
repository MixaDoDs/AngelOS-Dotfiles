pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.services
import qs.widgets

// Desktop 10's search: a flyout of its own, as Windows 10's — not Start. It opens from the
// taskbar's search box or icon (parts/Desktop10SearchButton) and from typing while Start is open
// (Shell.openSearch). The tabs at the top narrow it (All, Apps, Documents, Settings); with nothing
// typed it offers the apps used most; with a query the results are grouped under «Best match»,
// the one picked is described on the right with what can be done with it. With the box on a
// bottom taskbar the typing happens in that box (drawn over it); otherwise at the flyout's foot.
// The search itself is services/Search, the one Start and the launcher use.
Variants {
    model: Shell.screens

    PanelWindow {
        id: win

        required property var modelData
        readonly property string screenName: modelData.name
        readonly property bool open: Shell.searchScreen === screenName && Theme.desktop10
        property bool shown: false
        property real reveal: 0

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
        WlrLayershell.namespace: "angelos-search"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: open ? (Shell.dev ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive) : WlrKeyboardFocus.None
        mask: Region {
            item: win.open ? catcher : null
        }
        // (at rest or while it morphs out of Start, its frame opaque then; not while it fades: the
        // blur does not fade with it)
        BackgroundEffect.blurRegion: win.shown && win.open && Theme.desktop10Glass && (win.morphing || !anim.running) ? blurRegion : null
        Region {
            id: blurRegion
            item: frame
        }

        // ---- where: the taskbar's search (or Start) on this screen ----
        readonly property rect searchRect: Shell.barButtonRect(Shell.searchButtons[screenName], width, height) || Qt.rect(0, 0, 0, 0)
        readonly property rect startRect: Shell.barButtonRect(Shell.startButtons[screenName], width, height) || Qt.rect(0, height, 0, 0)
        readonly property rect anchorRect: searchRect.width > 0 ? searchRect : startRect
        readonly property string side: BarLayout.side
        readonly property bool fromTop: !side && anchorRect.y < height / 2
        // the box on a bottom or top taskbar: typing in it, over the taskbar (Windows 10's)
        readonly property bool boxOnBar: Config.desktop10Appearance.search === "box" && !side && searchRect.width > 0 && Shell.searchButtons[screenName] && Shell.searchButtons[screenName].item.box === true
        readonly property int panelW: Math.min(width - 16, 760)
        readonly property int room: side ? height - 16 : fromTop ? height - anchorRect.y - anchorRect.height : anchorRect.y
        readonly property int panelH: Math.max(320, Math.min(room, 600))

        Component.onCompleted: if (open)
            openChanged()
        // typed into Start (Shell.morphStartToSearch): the frame grows (or shrinks) from Start's rect
        // into the flyout's, the flyout's content coming up in it — one panel changing, not two
        property bool morphing: false
        property rect from: Qt.rect(0, 0, 0, 0)
        property real morph: 1
        NumberAnimation {
            id: morphAnim
            target: win
            property: "morph"
            from: 0
            to: 1
            duration: Motion.ms(200)
            easing.type: Easing.OutCubic
            onFinished: win.morphing = false
        }
        onOpenChanged: {
            if (open && Shell.searchMorphFrom.width > 0) {
                from = Shell.searchMorphFrom;
                Shell.searchMorphFrom = Qt.rect(0, 0, 0, 0);
                morphing = true;
                shown = true;
                panel.reset(Shell.searchPrefill);
                Shell.searchPrefill = "";
                anim.stop();
                reveal = 1;
                morph = 0;
                morphAnim.restart();
                Qt.callLater(() => panel.focusInput());
            } else if (open) {
                morphAnim.stop();
                morphing = false;
                shown = true;
                panel.reset(Shell.searchPrefill);
                Shell.searchPrefill = "";
                anim.to = 1;
                anim.duration = Motion.ms(170);
                anim.easing.type = Easing.OutCubic;
                anim.restart();
                Qt.callLater(() => panel.focusInput());
            } else if (shown) {
                menu.close();
                morphAnim.stop();
                morphing = false;
                anim.to = 0;
                anim.duration = Motion.ms(110);
                anim.easing.type = Easing.InCubic;
                anim.restart();
            }
        }
        Connections {
            target: Shell
            function onSearchPrefillChanged() {
                if (win.open && Shell.searchPrefill) {
                    panel.reset(panel.query + Shell.searchPrefill);
                    Shell.searchPrefill = "";
                }
            }
        }
        NumberAnimation {
            id: anim
            target: win
            property: "reveal"
            onFinished: if (!win.open) {
                win.shown = false;
                panel.reset("");
            }
        }

        // a click outside closes it; on the Start button it opens Start instead, as Windows does
        MouseArea {
            id: catcher
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onPressed: m => {
                const s = win.startRect;
                if (m.x >= s.x && m.x < s.x + s.width && m.y >= s.y && m.y < s.y + s.height)
                    Shell.openStart(win.screenName);
                else
                    Shell.closeSearch();
            }
        }

        // the flyout's frame: the panel's own place, or on the way there from Start's (morph)
        Item {
            id: frame
            readonly property real m: win.morphing ? win.morph : 1
            readonly property real px: win.side === "left" ? win.anchorRect.x + win.anchorRect.width : win.side === "right" ? win.anchorRect.x - win.panelW : 0
            readonly property real restY: win.side ? Math.max(8, Math.min(win.height - win.panelH - 8, win.anchorRect.y)) : win.fromTop ? win.anchorRect.y + win.anchorRect.height : win.anchorRect.y - win.panelH
            x: Math.round(win.from.x + (px - win.from.x) * m)
            y: Math.round(win.morphing ? win.from.y + (restY - win.from.y) * m : restY + (win.side ? 0 : (win.fromTop ? -1 : 1) * (1 - win.reveal) * 24))
            width: Math.round(win.morphing ? win.from.width + (win.panelW - win.from.width) * m : win.panelW)
            height: Math.round(win.morphing ? win.from.height + (win.panelH - win.from.height) * m : win.panelH)
            clip: win.morphing
            opacity: win.morphing ? 1 : win.reveal
            // the frame alone while it changes shape (the panel draws its own at rest)
            Rectangle {
                anchors.fill: parent
                visible: win.morphing
                color: Theme.desktop10Flyout
                border.width: 1
                border.color: Theme.dark ? "#3c3c3c" : "#c4c4c4"
            }
            Desktop10SearchPanel {
                id: panel
                width: win.panelW
                height: win.panelH
                boxOnBar: win.boxOnBar
                screenName: win.screenName
                x: win.morphing ? frame.px - frame.x : 0
                y: win.morphing ? frame.restY - frame.y : 0
                color: win.morphing ? "transparent" : Theme.desktop10Flyout
                border.width: win.morphing ? 0 : 1
                // the content comes up once the frame is most of the way there
                opacity: win.morphing ? Math.max(0, (win.morph - 0.35) / 0.65) : 1
                onMenuAsked: (items, item, x, y) => {
                    const p = item.mapToItem(null, x, y);
                    menu.popup(items, "", p.x, p.y);
                }
                onFocusWanted: barInput.focusText()
            }
        }

        // the box over the taskbar's own, where the typing happens (Windows 10's)
        Rectangle {
            visible: win.shown && win.boxOnBar
            x: win.searchRect.x
            y: win.searchRect.y
            width: win.searchRect.width
            height: win.searchRect.height
            color: Theme.dark ? "#2b2b2b" : "#ffffff"
            border.width: 1
            border.color: Theme.accent
            Desktop10SearchInput {
                id: barInput
                anchors.fill: parent
                panel: panel
            }
        }

        RightClickGuard {}

        PxMenu {
            id: menu
            parentWindow: win
            kind: "panel"
        }
    }
}
