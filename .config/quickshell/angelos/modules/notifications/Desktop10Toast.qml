pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import qs.config
import qs.services
import qs.widgets

// Desktop 10's notification, as Windows 10 shows a toast: 364 px wide in the bottom-right corner
// over the taskbar (NotificationPopups), sliding in from the right. On top the app's small icon
// and name, the × when the pointer is over it; under them the big picture (the sender's own, else
// the app's), the title and up to three lines; the app's buttons in one row of equal grey
// buttons, the reply as a box with a send arrow. No time bar: it waits while the pointer is on it.
Rectangle {
    id: root

    required property var notification
    signal menuAsked(real x, real y)        // a right click: NotificationPopups opens Notifs.menuFor

    readonly property bool critical: notification && notification.urgency === NotificationUrgency.Critical
    readonly property int timeout: critical ? 0 : (notification && notification.expireTimeout > 0 ? notification.expireTimeout : Config.notifications.timeout)
    readonly property bool replying: Notifs.same(Notifs.replyTo, notification)
    readonly property var buttons: notification ? notification.actions.filter(a => a.identifier !== "default" && a.identifier !== "inline-reply") : []
    readonly property bool canReply: !!notification && notification.hasInlineReply
    readonly property bool canOpen: Notifs.canOpen(notification)
    // the app's own icon for the header; the notification's picture (a sender, a cover) for the
    // body, else the app's icon again. From the icon theme only — no pixel stand-in (StdIcon's):
    // an app without one shows none, as in Windows
    function themed(src) {
        const s = String(src || "");
        if (!s)
            return "";
        if (s.startsWith("image://icon/"))
            return themed(decodeURIComponent(s.slice(13).split("?")[0]));
        if (s.startsWith("/"))
            return "file://" + s;
        if (s.includes(":"))
            return s;
        return Theme.iconPath(s, true) || Theme.iconPath(s.toLowerCase(), true) || "";
    }
    readonly property string appIcon: {
        const n = notification;
        if (!n)
            return "";
        const entry = n.desktopEntry ? DesktopEntries.byId(n.desktopEntry) : null;
        return themed(n.appIcon) || (entry ? themed(entry.icon) : "") || themed((n.appName || "").toLowerCase());
    }
    readonly property string picture: notification && notification.image ? themed(notification.image) : appIcon
    readonly property color face: Theme.desktop10FlyoutSolid
    readonly property color plate: Qt.alpha(Theme.text, 0.1)

    implicitHeight: content.y + content.implicitHeight + 16
    color: Qt.alpha(hover.hovered ? Theme.mix(face, Theme.text, 0.05) : face, Theme.desktop10Glass ? 0.94 : 1)
    border.width: 1
    border.color: Qt.alpha(Theme.text, Theme.dark ? 0.12 : 0.18)

    // in from the right edge, as Windows 10's, and out to it again: closed, timed out or swiped
    // away (dragged right past a third of its width; less, it springs back)
    property real slide: 1
    Component.onCompleted: slide = 0
    Behavior on slide {
        enabled: !root.leaving
        NumberAnimation {
            duration: Motion.ms(260)
            easing.type: Easing.OutCubic
        }
    }
    property bool leaving: false
    // where it stands: the blur under it only then (NotificationPopups), niri's blur neither
    // moves with the Translate nor fades with it
    readonly property bool atRest: slide === 0 && dragX === 0 && !leaving && !swipe.active
    property real dragX: 0
    Behavior on dragX {
        enabled: !swipe.active && !root.leaving
        NumberAnimation {
            duration: Motion.ms(180)
            easing.type: Easing.OutCubic
        }
    }
    opacity: 1 - Math.min(0.6, dragX / Math.max(1, width))
    transform: Translate {
        x: root.slide * (root.width + 16) + root.dragX
    }
    // out to the right, then gone: closed for good (closeIt), or only off the screen (into the
    // action center's history, as a toast timed out or swiped away on Windows)
    function leave(closeIt) {
        if (leaving)
            return;
        leaving = true;
        slide = Math.min(1, slide + dragX / (width + 16));
        dragX = 0;
        outAnim.closeIt = closeIt;
        outAnim.restart();
    }
    SequentialAnimation {
        id: outAnim
        property bool closeIt: false
        NumberAnimation {
            target: root
            property: "slide"
            to: 1
            duration: Motion.ms(200)
            easing.type: Easing.InCubic
        }
        ScriptAction {
            script: outAnim.closeIt ? Notifs.close(root.notification) : Notifs.dismissPopup(root.notification)
        }
    }
    DragHandler {
        id: swipe
        target: null
        yAxis.enabled: false
        enabled: !root.leaving && !root.replying
        onActiveTranslationChanged: if (active)
            root.dragX = Math.max(0, activeTranslation.x)
        onActiveChanged: if (!active && !root.leaving) {
            if (root.dragX > root.width * 0.3)
                root.leave(false);
            else
                root.dragX = 0;
        }
    }

    property real elapsed: 0
    FrameAnimation {
        running: root.timeout > 0 && !hover.hovered && !root.replying && !root.leaving && !swipe.active
        onTriggered: {
            root.elapsed += Math.min(frameTime, 0.1) * 1000;
            if (root.elapsed >= root.timeout)
                root.leave(false);
        }
    }
    HoverHandler {
        id: hover
    }

    // a click opens it, the middle button closes it, the right one asks for the menu
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: m => {
            if (m.button === Qt.MiddleButton) {
                root.leave(true);
                return;
            }
            if (m.button === Qt.RightButton) {
                const p = mapToItem(null, m.x, m.y);
                root.menuAsked(p.x, p.y);
                return;
            }
            if (!root.replying)
                Notifs.open(root.notification);
        }
    }

    // the header: the app's icon and name
    Image {
        id: headIcon
        x: 12
        y: 12
        width: 16
        height: 16
        sourceSize: Qt.size(32, 32)
        smooth: true
        source: root.appIcon
        visible: status === Image.Ready
    }
    PxText {
        x: headIcon.visible ? 36 : 12
        anchors.verticalCenter: headIcon.verticalCenter
        width: close.x - x - 8
        text: root.notification ? (root.notification.appName || I18n.t("Уведомление", "Notification")) : ""
        textFormat: Text.PlainText
        font.pixelSize: 12
        color: Theme.textDim
        elide: Text.ElideRight
    }
    // ×, while the pointer is on the toast
    Rectangle {
        id: close
        x: parent.width - width - 4
        y: 4
        width: 32
        height: 32
        visible: hover.hovered
        color: closeMouse.containsMouse ? Qt.alpha(Theme.text, closeMouse.pressed ? 0.2 : 0.12) : "transparent"
        PxIcon {
            anchors.centerIn: parent
            name: "close"
            ink: Theme.text
        }
        MouseArea {
            id: closeMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: root.leave(true)
        }
    }

    Column {
        id: content
        x: 12
        y: 40
        width: parent.width - 24
        spacing: 12

        Row {
            width: parent.width
            spacing: 12
            Image {
                id: pic
                width: 48
                height: 48
                sourceSize: Qt.size(96, 96)
                fillMode: Image.PreserveAspectCrop
                smooth: true
                source: root.picture
                visible: root.picture !== "" && status !== Image.Error
            }
            Column {
                width: parent.width - (pic.visible ? pic.width + 12 : 0)
                spacing: 2
                PxText {
                    width: parent.width
                    text: root.notification ? Notifs.shownSummary(root.notification) : ""
                    textFormat: Text.PlainText
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    color: root.critical ? Theme.danger : Theme.text
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
                PxText {
                    width: parent.width
                    visible: text !== ""
                    text: root.notification ? Notifs.safeMarkup(Notifs.shownBody(root.notification)) : ""
                    textFormat: Text.StyledText
                    font.pixelSize: 14
                    color: Theme.textDim
                    linkColor: Theme.accent2
                    onLinkActivated: l => Notifs.openLink(l)
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                }
            }
        }

        // the app's buttons (and Reply, Open), side by side, the row's width shared
        Row {
            id: actions
            readonly property var items: (root.canReply ? [{"text": I18n.t("Ответить", "Reply"), "run": () => {
                            Notifs.replyTo = root.notification;
                            Qt.callLater(() => reply.forceActiveFocus());
                        }}] : []).concat(root.buttons.map(a => ({"text": a.text || a.identifier, "run": () => {
                                a.invoke();
                                Notifs.dismissPopup(root.notification);
                            }}))).concat(root.canOpen && !root.buttons.length ? [{"text": I18n.t("Открыть", "Open"), "run": () => Notifs.open(root.notification)}] : [])
            visible: !root.replying && items.length > 0
            width: parent.width
            spacing: 4
            Repeater {
                model: actions.items
                Rectangle {
                    id: act
                    required property var modelData
                    width: (actions.width - actions.spacing * (actions.items.length - 1)) / actions.items.length
                    height: 32
                    color: actMouse.pressed ? Qt.alpha(Theme.text, 0.24) : actMouse.containsMouse ? Qt.alpha(Theme.text, 0.18) : root.plate
                    border.width: actMouse.containsMouse ? 1 : 0
                    border.color: Qt.alpha(Theme.text, 0.3)
                    PxText {
                        anchors.centerIn: parent
                        width: parent.width - 16
                        horizontalAlignment: Text.AlignHCenter
                        text: act.modelData.text
                        textFormat: Text.PlainText
                        font.pixelSize: 14
                        elide: Text.ElideRight
                    }
                    MouseArea {
                        id: actMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: act.modelData.run()
                    }
                }
            }
        }

        // the reply: a box, Enter or the arrow sends it, Esc puts it away
        Rectangle {
            visible: root.replying
            width: parent.width
            height: 32
            color: Theme.dark ? "#2b2b2b" : "#ffffff"
            border.width: 1
            border.color: reply.activeFocus ? Theme.desktop10Accent : Qt.alpha(Theme.text, 0.4)
            TextInput {
                id: reply
                x: 8
                width: parent.width - x - send.width - 4
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.text
                selectionColor: Theme.desktop10Accent
                selectedTextColor: "#ffffff"
                font.family: Theme.fontBody
                font.pixelSize: 14
                clip: true
                Keys.onReturnPressed: if (text.trim() !== "")
                    Notifs.reply(root.notification, text)
                Keys.onEscapePressed: Notifs.replyTo = null
                PxText {
                    visible: !reply.text
                    anchors.verticalCenter: parent.verticalCenter
                    text: Notifs.replyHint(root.notification) || I18n.t("Введите ответ", "Type a reply")
                    textFormat: Text.PlainText
                    font.pixelSize: 14
                    color: Theme.textDim
                }
            }
            Rectangle {
                id: send
                anchors.right: parent.right
                width: 32
                height: parent.height
                color: sendMouse.containsMouse ? Qt.alpha(Theme.text, 0.12) : "transparent"
                PxIcon {
                    anchors.centerIn: parent
                    name: "send"
                    ink: reply.text.trim() !== "" ? Theme.desktop10Accent : Theme.textDim
                }
                MouseArea {
                    id: sendMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: if (reply.text.trim() !== "")
                        Notifs.reply(root.notification, reply.text)
                }
            }
        }
    }
}
