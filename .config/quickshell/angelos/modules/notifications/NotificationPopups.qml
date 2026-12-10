pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Notifications
import qs.config
import qs.services
import qs.widgets
import qs.modules.mac
import "../../widgets/Place.js" as Place

// Stack of notification cards in the top-right corner of the chosen screen. The Golden Gate skin
// has banners of its own (modules/mac/MacBanner), right under its menu bar; Desktop 10 Windows 10's
// toasts (Desktop10Toast) in the bottom-right corner over the taskbar, the newest at the bottom.
PanelWindow {
    id: win

    screen: Notifs.popupTarget
    // over the first-run wizard nothing pops up (they wait in the history)
    visible: Notifs.popups.length > 0 && !Shell.setupLocked
    readonly property bool d10: Theme.desktop10 && !Serp.on && !GoldenGate.on
    readonly property string pos: Serp.on ? Serp.cfg.notifPosition : d10 ? "bottom-right" : Config.notifications.position || "top-right"  // serp-skin
    anchors.top: Place.top(pos)
    anchors.bottom: Place.bottom(pos)
    anchors.left: Place.left(pos)
    anchors.right: Place.right(pos)
    readonly property bool mac: GoldenGate.on
    margins.top: mac ? GoldenGate.px(8) : d10 ? 12 : Theme.u * 4
    margins.bottom: mac ? GoldenGate.px(8) : d10 ? 12 : Theme.u * 4
    margins.left: mac ? GoldenGate.px(10) : d10 ? 12 : Theme.u * 4
    margins.right: mac ? GoldenGate.px(10) : d10 ? 12 : Theme.u * 4
    implicitWidth: mac ? GoldenGate.px(356) + GoldenGate.px(12) : d10 ? 364 : Theme.u * 175
    implicitHeight: Math.max(1, col.implicitHeight + (mac ? GoldenGate.px(40) : d10 ? 0 : Theme.u * 3))
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: 0
    color: "transparent"
    WlrLayershell.namespace: "angelos-notifications"
    WlrLayershell.layer: WlrLayer.Overlay
    // the keyboard only while a reply is being typed in a card (Enter sends it, Esc gives it back)
    WlrLayershell.keyboardFocus: Notifs.replyTo ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // Golden Gate: niri blurs under each banner's rounded glass (no more than 8 stand at once)
    BackgroundEffect.blurRegion: mac ? (GoldenGate.blurOn ? macBlur : null) : d10 ? (Theme.desktop10Glass ? d10Blur : null) : Config.appearance.blur ? blurRegion : null
    Region {
        id: blurRegion
        item: col
    }
    // Desktop 10: under each toast standing in its place (Desktop10Toast.atRest), not the whole
    // column: a toast sliding in, swiped or leaving left the frosted box behind it
    Region {
        id: d10Blur
        Region {
            item: toasts.count > 0 && toasts.itemAt(0) && toasts.itemAt(0).atRest ? toasts.itemAt(0) : null
        }
        Region {
            item: toasts.count > 1 && toasts.itemAt(1) && toasts.itemAt(1).atRest ? toasts.itemAt(1) : null
        }
        Region {
            item: toasts.count > 2 && toasts.itemAt(2) && toasts.itemAt(2).atRest ? toasts.itemAt(2) : null
        }
        Region {
            item: toasts.count > 3 && toasts.itemAt(3) && toasts.itemAt(3).atRest ? toasts.itemAt(3) : null
        }
        Region {
            item: toasts.count > 4 && toasts.itemAt(4) && toasts.itemAt(4).atRest ? toasts.itemAt(4) : null
        }
        Region {
            item: toasts.count > 5 && toasts.itemAt(5) && toasts.itemAt(5).atRest ? toasts.itemAt(5) : null
        }
        Region {
            item: toasts.count > 6 && toasts.itemAt(6) && toasts.itemAt(6).atRest ? toasts.itemAt(6) : null
        }
        Region {
            item: toasts.count > 7 && toasts.itemAt(7) && toasts.itemAt(7).atRest ? toasts.itemAt(7) : null
        }
    }
    Region {
        id: macBlur
        Region {
            item: banners.count > 0 && banners.itemAt(0) ? banners.itemAt(0).glassItem : null
            radius: GoldenGate.px(20)
        }
        Region {
            item: banners.count > 1 && banners.itemAt(1) ? banners.itemAt(1).glassItem : null
            radius: GoldenGate.px(20)
        }
        Region {
            item: banners.count > 2 && banners.itemAt(2) ? banners.itemAt(2).glassItem : null
            radius: GoldenGate.px(20)
        }
        Region {
            item: banners.count > 3 && banners.itemAt(3) ? banners.itemAt(3).glassItem : null
            radius: GoldenGate.px(20)
        }
        Region {
            item: banners.count > 4 && banners.itemAt(4) ? banners.itemAt(4).glassItem : null
            radius: GoldenGate.px(20)
        }
        Region {
            item: banners.count > 5 && banners.itemAt(5) ? banners.itemAt(5).glassItem : null
            radius: GoldenGate.px(20)
        }
        Region {
            item: banners.count > 6 && banners.itemAt(6) ? banners.itemAt(6).glassItem : null
            radius: GoldenGate.px(20)
        }
        Region {
            item: banners.count > 7 && banners.itemAt(7) ? banners.itemAt(7).glassItem : null
            radius: GoldenGate.px(20)
        }
    }

    Column {
        id: col
        x: win.mac ? GoldenGate.px(6) : 0
        y: win.mac ? GoldenGate.px(6) : 0
        width: parent.width - (win.mac ? GoldenGate.px(12) : win.d10 ? 0 : Theme.u * 3)
        spacing: win.mac ? GoldenGate.px(10) : win.d10 ? 8 : Theme.u * 5
        // Desktop 10: the others slide into the room a toast left, as Windows 10's
        move: Transition {
            enabled: win.d10
            NumberAnimation {
                properties: "y"
                duration: Motion.ms(200)
                easing.type: Easing.OutCubic
            }
        }

        Repeater {
            model: win.mac || win.d10 ? [] : Notifs.popups
            NotificationCard {
                required property var modelData
                notification: modelData
                width: col.width
                onMenuAsked: (x, y) => cardMenu.popup(Notifs.menuFor(modelData), "", x, y)
            }
        }
        Repeater {
            id: toasts
            model: win.d10 ? Notifs.popups : []
            Desktop10Toast {
                required property var modelData
                notification: modelData
                width: col.width
                onMenuAsked: (x, y) => cardMenu.popup(Notifs.menuFor(modelData), "", x, y)
            }
        }
        Repeater {
            id: banners
            model: win.mac ? Notifs.popups : []
            MacBanner {
                required property var modelData
                notification: modelData
                width: col.width
                onMenuAsked: (x, y) => cardMenu.popup(Notifs.menuFor(modelData), "", x, y)
            }
        }
    }

    // a card's right-click menu (Notifs.menuFor)
    PxMenu {
        id: cardMenu
        parentWindow: win
        kind: "panel"
    }

    RightClickGuard {}
}
