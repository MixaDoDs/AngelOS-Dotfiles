pragma ComponentBehavior: Bound

import QtQuick
import qs.config
import qs.services
import qs.widgets

// Desktop 10's network flyout for the wired connection, as Windows 10's: the connection on top
// (lit while it is up: «Connected», «No internet», «Cable unplugged»), «Network & Internet
// settings» under it, and the tiles along the foot — Wi-Fi and Bluetooth where the hardware is.
// Opened by the network icon in the notification area (parts/WiredButton).
BarPopup {
    id: root

    panelId: "desktop10-network"
    flatChrome: true
    contentWidth: 336
    contentHeight: col.implicitHeight

    readonly property var dev: Wifi.wiredDevice
    readonly property bool linked: !!dev && dev.hasLink
    readonly property bool up: !!dev && dev.connected

    Column {
        id: col
        width: parent.width
        spacing: 8

        Rectangle {
            width: parent.width
            height: 64
            color: root.up ? Qt.alpha(Theme.accent, 0.28) : Qt.alpha(Theme.text, 0.06)
            PxIcon {
                x: 14
                anchors.verticalCenter: parent.verticalCenter
                name: "ethernet"
                pixel: 3
                ink: Theme.text
                opacity: root.up ? 1 : 0.6
            }
            Column {
                x: 60
                width: parent.width - x - 12
                anchors.verticalCenter: parent.verticalCenter
                PxText {
                    width: parent.width
                    elide: Text.ElideRight
                    text: root.dev ? (root.dev.name || "Ethernet") : "Ethernet"
                    font.pixelSize: 14
                }
                PxText {
                    width: parent.width
                    elide: Text.ElideRight
                    text: !root.dev ? I18n.t("Нет сетевого адаптера", "No network adapter") : !root.linked ? I18n.t("Кабель не подключён", "Cable unplugged") : !root.up ? I18n.t("Не подключено", "Not connected") : Wifi.online ? I18n.t("Подключено", "Connected") : I18n.t("Нет подключения к Интернету", "No internet")
                    font.pixelSize: 12
                    color: Theme.textDim
                }
            }
        }

        Column {
            width: parent.width
            spacing: 2
            PxText {
                text: I18n.t("Параметры сети и Интернет", "Network & Internet settings")
                font.pixelSize: 13
                color: setMouse.containsMouse ? Theme.text : Theme.dark ? Theme.mix(Theme.accent, "#ffffff", 0.45) : Theme.accent
                MouseArea {
                    id: setMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.visible = false;
                        Shell.openSettings("network");
                    }
                }
            }
            PxText {
                width: parent.width
                wrapMode: Text.Wrap
                text: I18n.t("Изменение параметров подключения, обмен файлами рядом.", "Change connection settings, nearby sharing.")
                font.pixelSize: 12
                color: Theme.textDim
            }
        }

        Row {
            spacing: 2
            Repeater {
                model: [
                    {"label": "Wi-Fi", "icon": Wifi.enabled ? "wifi" : "wifiOff", "on": Wifi.enabled, "shown": Wifi.available && Wifi.hasWifi, "run": () => Wifi.setEnabled(!Wifi.enabled)},
                    {"label": "Bluetooth", "icon": Bt.enabled ? "bluetooth" : "bluetoothOff", "on": Bt.enabled, "shown": Bt.available, "run": () => Bt.setEnabled(!Bt.enabled)}
                ].filter(t => t.shown)
                Rectangle {
                    id: tile
                    required property var modelData
                    width: 84
                    height: 60
                    color: modelData.on ? (tileMouse.containsMouse ? Theme.mix(Theme.accent, "#ffffff", 0.12) : Theme.accent) : tileMouse.containsMouse ? Qt.alpha(Theme.text, 0.16) : Qt.alpha(Theme.text, 0.09)
                    PxIcon {
                        x: 10
                        y: 9
                        name: tile.modelData.icon
                        pixel: 2
                        ink: tile.modelData.on ? Theme.inkOn(Theme.accent) : Theme.text
                    }
                    PxText {
                        x: 10
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 6
                        text: tile.modelData.label
                        font.pixelSize: 11
                        color: tile.modelData.on ? Theme.inkOn(Theme.accent) : Theme.text
                    }
                    MouseArea {
                        id: tileMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: tile.modelData.run()
                    }
                }
            }
        }
    }
}
