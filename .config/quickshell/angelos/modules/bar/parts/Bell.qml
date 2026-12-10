import QtQuick
import qs.config
import qs.services
import qs.widgets
import qs.modules.bar

// The bell: a click opens the notifications (the clock's panel: the month and the history, with
// «Quiet» in it), as the bell does on Windows and macOS. A click used to switch Do not disturb on
// silently — the number next to it read "3 unread, click to read". Right click: Do not disturb.
PxButton {
    id: root
    // screen readers (widgets/A11y.js): what this icon is
    Accessible.name: I18n.t("Уведомления", "Notifications")
    Accessible.description: (Config.notifications.dnd ? I18n.t("не беспокоить; ", "do not disturb; ") : "") + I18n.t("непрочитанных: ", "unread: ") + Notifs.unread

    property bool above: true
    property string screenName: ""
    // the bubble over it (BarItem)
    readonly property string barTip: (Notifs.unread > 0 ? I18n.t("Непрочитанных: ", "Unread: ") + Notifs.unread : I18n.t("Новых уведомлений нет", "No new notifications")) + (Config.notifications.dnd ? I18n.t(" · не беспокоить", " · do not disturb") : "")

    compact: true
    flat: true
    // Desktop 10: the action center's bubble, filled while something waits; focus assist: the moon
    icon: Theme.desktop10 ? (Config.notifications.dnd ? "moon" : Notifs.unread > 0 ? "actionCenterNew" : "actionCenter") : Config.notifications.dnd ? "bellOff" : "bell"
    // unread ones: a dot in the key's corner, not the count (80 and 2 read the same — something
    // is waiting); the list itself is in the panel the click opens. The hell bar keeps the count.
    text: barInk && Notifs.unread > 0 ? String(Notifs.unread) : ""
    checked: Theme.desktop10 ? Shell.actionCenterScreen !== "" && Shell.actionCenterScreen === screenName : pop.visible

    Rectangle {
        visible: Notifs.unread > 0 && !root.barInk && !Theme.desktop10
        x: parent.width - width - Theme.u * 2
        y: Theme.u * 2
        width: Theme.u * 4
        height: Theme.u * 4
        color: Config.notifications.dnd ? Theme.textDim : Theme.accent
        border.width: Theme.u
        border.color: Theme.edge
    }
    // Desktop 10: how many wait, in a small badge at the bubble's lower right, as Windows 10's
    Rectangle {
        visible: Theme.desktop10 && Notifs.unread > 0 && !Config.notifications.dnd
        x: Math.round(parent.width / 2 + Theme.u * 2)
        y: Math.round(parent.height / 2 + Theme.u)
        width: Math.max(height, count.implicitWidth + 6)
        height: 14
        radius: 7
        color: Theme.accent
        PxText {
            id: count
            anchors.centerIn: parent
            text: Notifs.unread > 99 ? "99+" : String(Notifs.unread)
            font.pixelSize: 10
            color: Theme.inkOn(Theme.accent)
        }
    }
    // Desktop 10: the action center at the screen's edge (Desktop10ActionCenter)
    onClicked: Theme.desktop10 ? Shell.toggleActionCenter(screenName) : pop.toggle()
    onRightClicked: Config.notifications.dnd = !Config.notifications.dnd

    // built when the pointer comes to the bell, gone a while after it closed (LazyPopup)
    LazyPopup {
        id: pop
        panelId: "calendar"
        anchorItem: root
        warm: root.hovered && !Theme.desktop10
        popup: calendar
    }
    Component {
        id: calendar
        CalendarPanel {
            anchorItem: root
            above: root.above
        }
    }
}
