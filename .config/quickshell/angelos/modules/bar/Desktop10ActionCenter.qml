pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.services
import qs.widgets

// Desktop 10's action center, as Windows 10's: a panel the height of the screen on its right
// edge (beside the taskbar), sliding in. The notifications by app, «Manage notifications», «Clear
// all notifications»; the quick actions under them — one row, all of them with «Expand»; the
// brightness. Opened by the bubble at the taskbar's end (parts/Bell, Shell.toggleActionCenter);
// a click beside it or Esc closes it. On a streamed screen the notifications stay hidden.
Variants {
    model: Shell.screens

    PanelWindow {
        id: win

        required property var modelData
        readonly property string screenName: modelData.name
        readonly property bool open: Shell.actionCenterScreen === screenName && Theme.desktop10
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
        WlrLayershell.namespace: "angelos-action-center"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: open ? (Shell.dev ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive) : WlrKeyboardFocus.None
        mask: Region {
            item: win.open ? catcher : panel
        }
        BackgroundEffect.blurRegion: win.shown && Theme.desktop10Glass ? blurRegion : null
        Region {
            id: blurRegion
            item: panel
        }

        // the taskbar's place on this screen: the panel stands beside it
        readonly property rect bar: Shell.barButtonRect(Shell.startButtons[screenName], width, height) || Qt.rect(0, height, 0, 0)
        readonly property string edge: BarLayout.edge
        readonly property real top: edge === "top" ? bar.y + bar.height : 0
        readonly property real bottom: edge === "bottom" ? bar.y : height
        readonly property real right: edge === "right" ? bar.x : width

        Component.onCompleted: if (open)
            openChanged()
        onOpenChanged: {
            if (open) {
                shown = true;
                panel.opened();
                anim.to = 1;
                anim.duration = Motion.ms(200);
                anim.easing.type = Easing.OutCubic;
                anim.restart();
                Qt.callLater(() => keys.forceActiveFocus());
            } else if (shown) {
                anim.to = 0;
                anim.duration = Motion.ms(140);
                anim.easing.type = Easing.InCubic;
                anim.restart();
            }
        }
        NumberAnimation {
            id: anim
            target: win
            property: "reveal"
            onFinished: if (!win.open)
                win.shown = false
        }

        MouseArea {
            id: catcher
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onPressed: Shell.closeActionCenter()
        }
        Item {
            id: keys
            focus: true
            Keys.onEscapePressed: Shell.closeActionCenter()
        }

        Desktop10ActionCenterPanel {
            id: panel
            screenName: win.screenName
            width: Math.min(396, win.width)
            height: win.bottom - win.top
            x: Math.round(win.right - width * win.reveal)
            y: win.top
            onCloseRequested: Shell.closeActionCenter()
        }

        RightClickGuard {}
    }
}
