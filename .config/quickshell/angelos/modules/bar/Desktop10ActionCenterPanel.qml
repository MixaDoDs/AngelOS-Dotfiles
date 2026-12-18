pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.config
import qs.services
import qs.widgets

// Desktop 10's action center itself (Desktop10ActionCenter slides it in at the screen's right
// edge): «Manage notifications», the notifications by app — a click opens one, its cross takes it
// away —, «Expand»/«Collapse» and «Clear all notifications», the quick actions (one row, all of them
// expanded) and the screen's brightness. On a streamed screen the notifications stay hidden.
Rectangle {
    id: root

    property string screenName: ""
    property bool expanded: false
    signal closeRequested

    readonly property bool hiddenForStream: StreamMode.onStream(screenName)
    readonly property var history: hiddenForStream ? [] : Notifs.history
    // the notifications by app, newest app first: [{app, icon, items}]
    readonly property var groups: {
        const out = [];
        for (const h of history) {
            let g = out.find(x => x.app === h.appName);
            if (!g) {
                g = {"app": h.appName || "", "icon": h.icon || "", "items": []};
                out.push(g);
            }
            g.items.push(h);
        }
        return out;
    }
    // the groups opened to all their notifications (app → true); each opening starts them closed,
    // the newest one of each showing, as Windows does
    property var openApps: ({})
    function toggleApp(app) {
        const o = Object.assign({}, openApps);
        if (o[app])
            delete o[app];
        else
            o[app] = true;
        openApps = o;
    }
    // opening it reads what is there (not on a streamed screen)
    function opened() {
        openApps = {};
        if (!hiddenForStream)
            Notifs.markRead();
    }
    function openSettings(page) {
        closeRequested();
        Shell.openSettings(page);
    }

    color: Theme.desktop10Flyout
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
    }
    Rectangle {
        width: 1
        height: parent.height
        color: Theme.dark ? "#3c3c3c" : "#c4c4c4"
    }

    // «Manage notifications»
    Link {
        id: manage
        anchors.right: parent.right
        anchors.rightMargin: 16
        y: 14
        text: I18n.t("Управление уведомлениями", "Manage notifications")
        onClicked: {
            root.closeRequested();
            Shell.openSettings("notifications");
        }
    }

    ListView {
        id: list
        x: 12
        y: manage.y + manage.height + 12
        width: parent.width - 24
        height: footer.y - y - 8
        clip: true
        spacing: 12
        boundsBehavior: Flickable.StopAtBounds
        model: root.groups
        delegate: Column {
            id: group
            required property var modelData
            readonly property int count: modelData.items.length
            readonly property bool open: count > 1 && !!root.openApps[modelData.app]
            width: list.width
            spacing: 4
            // the app: its icon, name and how many; the arrow (or a click on the row) opens the
            // group, the cross clears it
            Item {
                width: parent.width
                height: 32
                HoverHandler {
                    id: headHover
                }
                Rectangle {
                    anchors.fill: parent
                    color: headMouse.containsMouse && group.count > 1 ? Qt.alpha(Theme.text, 0.06) : "transparent"
                }
                MouseArea {
                    id: headMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: group.count > 1 ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: if (group.count > 1)
                        root.toggleApp(group.modelData.app)
                }
                AppIcon {
                    id: groupIcon
                    x: 4
                    anchors.verticalCenter: parent.verticalCenter
                    size: 16
                    iconName: group.modelData.icon
                }
                PxText {
                    id: appName
                    x: groupIcon.x + groupIcon.width + 8
                    width: Math.min(implicitWidth, parent.width - x - countText.implicitWidth - 76)
                    anchors.verticalCenter: parent.verticalCenter
                    text: group.modelData.app || I18n.t("Без названия", "Untitled")
                    textFormat: Text.PlainText
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                PxText {
                    id: countText
                    x: appName.x + appName.width + 6
                    anchors.verticalCenter: parent.verticalCenter
                    visible: group.count > 1
                    text: group.count
                    font.pixelSize: 12
                    color: Theme.textDim
                }
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    HeadButton {
                        visible: group.count > 1
                        icon: "arrowDown"
                        turned: group.open
                        tip: group.open ? I18n.t("Свернуть", "Collapse") : I18n.t("Показать все", "Show all")
                        onClicked: root.toggleApp(group.modelData.app)
                    }
                    HeadButton {
                        opacity: headHover.hovered ? 1 : 0
                        icon: "close"
                        tip: I18n.t("Очистить уведомления от ", "Clear the notifications from ") + group.modelData.app
                        onClicked: Notifs.removeHistoryOf(group.modelData.app)
                    }
                }
            }
            Repeater {
                model: group.open ? group.modelData.items : group.modelData.items.slice(0, 1)
                Rectangle {
                    id: card
                    required property var modelData
                    readonly property bool redacted: Notifs.privateOnAir(modelData)
                    width: group.width
                    height: cardText.implicitHeight + 24
                    color: cardMouse.containsMouse ? Qt.alpha(Theme.text, 0.12) : Qt.alpha(Theme.text, 0.07)
                    // a closed group: the others as cards stacked under this one, as on Windows 11
                    Repeater {
                        model: !group.open ? Math.min(2, group.count - 1) : 0
                        Rectangle {
                            required property int index
                            x: 8 * (index + 1)
                            y: card.height + 4 * index
                            width: card.width - 16 * (index + 1)
                            height: 4
                            color: Qt.alpha(Theme.text, index ? 0.035 : 0.055)
                        }
                    }
                    Column {
                        id: cardText
                        x: 12
                        y: 12
                        width: parent.width - 24 - 20
                        spacing: 2
                        PxText {
                            width: parent.width
                            text: Notifs.shownSummary(card.modelData)
                            textFormat: Text.PlainText
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        PxText {
                            width: parent.width
                            visible: text !== ""
                            text: Notifs.safeMarkup(Notifs.shownBody(card.modelData))
                            textFormat: Text.StyledText
                            linkColor: Theme.accent2
                            onLinkActivated: link => Notifs.openLink(link)
                            font.pixelSize: 13
                            color: Theme.textDim
                            wrapMode: Text.Wrap
                            maximumLineCount: 3
                            elide: Text.ElideRight
                        }
                    }
                    PxText {
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        y: 12
                        visible: !cardMouse.containsMouse
                        text: Qt.formatTime(new Date(card.modelData.time), "HH:mm")
                        font.pixelSize: 11
                        color: Theme.textDim
                    }
                    MouseArea {
                        id: cardMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.closeRequested();
                            Notifs.openEntry(card.modelData);
                        }
                    }
                    // dismiss: the cross in the corner while the pointer is on it
                    Rectangle {
                        visible: cardMouse.containsMouse || xMouse.containsMouse
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 6
                        width: 24
                        height: 24
                        color: xMouse.containsMouse ? Qt.alpha(Theme.text, 0.15) : "transparent"
                        PxIcon {
                            anchors.centerIn: parent
                            name: "close"
                            pixel: 1
                            ink: Theme.text
                        }
                        MouseArea {
                            id: xMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Notifs.removeHistory(card.modelData.hid)
                        }
                    }
                }
            }
        }
    }
    PxText {
        visible: root.history.length === 0
        anchors.centerIn: list
        text: root.hiddenForStream ? I18n.t("Уведомления скрыты на трансляции", "Notifications are hidden on stream") : I18n.t("Нет новых уведомлений", "No new notifications")
        color: Theme.textDim
    }

    // the foot: expand/collapse, clear all, the quick actions, the brightness
    Column {
        id: footer
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 12
        x: 12
        width: parent.width - 24
        spacing: 8
        Item {
            width: parent.width
            height: 24
            Link {
                anchors.verticalCenter: parent.verticalCenter
                text: root.expanded ? I18n.t("Свернуть", "Collapse") : I18n.t("Развернуть", "Expand")
                onClicked: root.expanded = !root.expanded
            }
            Link {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                visible: root.history.length > 0
                text: I18n.t("Очистить все уведомления", "Clear all notifications")
                onClicked: Notifs.clearHistory()
            }
        }
        Grid {
            id: tiles
            columns: 4
            spacing: 2
            readonly property int tileW: Math.floor((parent.width - spacing * (columns - 1)) / columns)
            readonly property var all: [
                {"label": I18n.t("Сеть", "Network"), "icon": Wifi.available && Wifi.hasWifi ? (Wifi.enabled ? "wifi" : "wifiOff") : "ethernet", "on": Wifi.available && Wifi.hasWifi ? Wifi.enabled : !!Wifi.wiredDevice, "run": () => Wifi.available && Wifi.hasWifi && Wifi.hardwareEnabled ? Wifi.setEnabled(!Wifi.enabled) : root.openSettings("network")},
                {"label": "Bluetooth", "icon": Bt.enabled ? "bluetooth" : "bluetoothOff", "on": Bt.enabled, "enabled": Bt.available, "run": () => Bt.setEnabled(!Bt.enabled)},
                {"label": I18n.t("Фокусировка внимания", "Focus assist"), "icon": "moon", "on": Config.notifications.dnd, "run": () => Config.notifications.dnd = !Config.notifications.dnd},
                {"label": I18n.t("Все параметры", "All settings"), "icon": "gear", "on": false, "run": () => root.openSettings("")},
                {"label": I18n.t("Звук", "Sound"), "icon": Audio.muted ? "speakerMute" : "speaker2", "on": Audio.ready && !Audio.muted, "enabled": Audio.ready, "run": () => Audio.toggleMute()},
                {"label": I18n.t("Фрагмент экрана", "Screen snip"), "icon": "crop", "on": false, "run": () => {
                        root.closeRequested();
                        Qt.callLater(() => Capture.screenshot(root.screenName));
                    }},
                {"label": I18n.t("Проецировать", "Project"), "icon": "project", "on": false, "run": () => root.openSettings("display")},
                {"label": I18n.t("Отправить рядом", "Nearby sharing"), "icon": "connect", "on": false, "run": () => root.openSettings("quickshare")}
            ]
            Repeater {
                model: root.expanded ? tiles.all : tiles.all.slice(0, 4)
                Rectangle {
                    id: tile
                    required property var modelData
                    readonly property bool usable: tile.modelData.enabled !== false
                    width: tiles.tileW
                    height: 60
                    opacity: usable ? 1 : 0.45
                    color: modelData.on ? (tileMouse.containsMouse ? Theme.mix(Theme.accent, "#ffffff", 0.12) : Theme.accent) : tileMouse.containsMouse ? Qt.alpha(Theme.text, 0.16) : Qt.alpha(Theme.text, 0.09)
                    border.width: tileMouse.containsMouse ? 1 : 0
                    border.color: Qt.alpha(Theme.text, 0.4)
                    PxIcon {
                        x: 10
                        y: 9
                        name: tile.modelData.icon
                        pixel: 2
                        ink: tile.modelData.on ? Theme.inkOn(Theme.accent) : Theme.text
                    }
                    PxText {
                        x: 10
                        width: parent.width - 16
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 6
                        text: tile.modelData.label
                        font.pixelSize: 11
                        elide: Text.ElideRight
                        color: tile.modelData.on ? Theme.inkOn(Theme.accent) : Theme.text
                    }
                    MouseArea {
                        id: tileMouse
                        anchors.fill: parent
                        enabled: tile.usable
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: tile.modelData.run()
                    }
                }
            }
        }
        // Use the same backlight as the keys and OSD on the laptop panel.
        Row {
            width: parent.width
            height: 36
            spacing: 12
            PxIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: "sun"
                pixel: 2
                ink: Theme.text
            }
            PxSlider {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 40
                flatChrome: true
                readonly property bool hardware: Backlight.available && root.screenName !== "" && root.screenName === Laptop.panel
                from: hardware ? Math.round((Config.laptop.minBrightness || 0.02) * 100) : 30
                to: 100
                stepSize: 1
                value: Math.round((hardware ? Backlight.level : ScreenTune.brightnessOf(root.screenName)) * 100)
                suffix: "%"
                onMoved: v => hardware ? Backlight.set(v / 100, true) : ScreenTune.setTune(root.screenName, "brightness", v / 100)
            }
        }
    }

    // a link in the accent, as Windows 10's
    // a group's arrow or cross: a small square button, the arrow turning over when it is open
    component HeadButton: Rectangle {
        id: hb
        property string icon: ""
        property string tip: ""
        property bool turned: false
        signal clicked
        width: 28
        height: 28
        color: hbMouse.containsMouse ? Qt.alpha(Theme.text, 0.12) : "transparent"
        Accessible.role: Accessible.Button
        Accessible.name: tip
        PxIcon {
            anchors.centerIn: parent
            name: hb.icon
            pixel: 1
            ink: Theme.text
            rotation: hb.turned ? 180 : 0
            Behavior on rotation {
                NumberAnimation {
                    duration: Motion.ms(150)
                    easing.type: Easing.OutCubic
                }
            }
        }
        MouseArea {
            id: hbMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: hb.clicked()
        }
    }
    component Link: PxText {
        id: link
        signal clicked
        font.pixelSize: 13
        color: linkMouse.containsMouse ? Theme.text : Theme.dark ? Theme.mix(Theme.accent, "#ffffff", 0.45) : Theme.accent
        MouseArea {
            id: linkMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: link.clicked()
        }
    }
}
