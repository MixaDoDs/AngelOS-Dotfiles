// Экран компьютера внутри комнаты: рабочий стол, значки, окно, курсор. Нарисован в пикселях
// крупного плана; в комнате тот же экран уменьшен — при приближении картинка не меняется.
pragma ComponentBehavior: Bound

import QtQuick
import qs.config
import "engine.js" as E
import "shop.js" as Shop

Item {
    id: screen
    required property var room
    // Поля JS-состояния меняются без сигналов. Привязки обновляются по room.frame.
    readonly property int windowIndex: { void room.frame; return room.ready ? E.S.screenWin : -1; }
    readonly property int cursorX: { void room.frame; return room.ready ? Math.round(E.S.cursor[0] * (width - 1)) : 0; }
    readonly property int cursorY: { void room.frame; return room.ready ? Math.round(E.S.cursor[1] * (height - 1)) : 0; }
    readonly property bool ordered: { void room.frame; return room.ready && Shop.hasCactus(E.S); }
    readonly property bool confirming: { void room.frame; return room.ready && E.S.shopConfirm === true; }
    readonly property int coins: { void room.frame; return Shop.balance(room.ready ? E.S : null); }
    clip: true
    visible: { void room.frame; return room.ready && !E.S.broken; }

    component PixelText: Text {
        color: "#24323d"
        font.family: "CozetteVector"
        font.pixelSize: 11
        renderType: Text.NativeRendering
    }

    component ScreenButton: Rectangle {
        id: button
        required property string label
        required property bool hovered
        property color fill: "#d8e4ea"
        color: hovered ? Qt.lighter(fill, 1.16) : fill
        border.color: "#304b58"
        border.width: 1

        PixelText {
            anchors.fill: parent
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: button.label
        }
    }

    Rectangle { anchors.fill: parent; color: "#a9d9ec" }   // светлый: вокруг монитора нарисовано свечение яркого экрана
    Rectangle { x: 0; y: parent.height - 9; width: parent.width; height: 9; color: "#5f93ab" }

    Repeater {
        model: Shop.iconRects
        Rectangle {
            id: desktopIcon
            required property var modelData
            required property int index
            x: modelData[0]; y: modelData[1]; width: modelData[2]; height: modelData[3]
            color: ["#e8c46a", "#7fc8a0", "#c87f9a"][index]

            Rectangle {
                visible: desktopIcon.index !== 0
                x: 3; y: 3; width: 14; height: 4
                color: "#2a4a5a"; opacity: 0.45
            }
            Item {
                visible: desktopIcon.index === 0
                anchors.fill: parent
                Rectangle { x: 7; y: 3; width: 6; height: 5; color: "transparent"; border.color: "#594632" }
                Rectangle { x: 4; y: 6; width: 12; height: 9; color: "#fff0aa"; border.color: "#594632" }
                Rectangle { x: 7; y: 9; width: 6; height: 1; color: "#b78e47" }
                PixelText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 18; height: 12
                    verticalAlignment: Text.AlignVCenter
                    text: I18n.t("Магазин", "Shop")
                }
            }
        }
    }
    Rectangle {
        id: win
        readonly property bool storeOpen: screen.windowIndex === 0
        visible: screen.windowIndex >= 0
        x: Shop.windowRect[0]; y: Shop.windowRect[1]
        width: Shop.windowRect[2]; height: Shop.windowRect[3]
        color: "#d8e4ea"
        border.color: "#0e1a22"; border.width: 1
        Rectangle {
            x: 1; y: 1; width: win.width - 2; height: 12
            color: win.storeOpen ? "#365f70" : screen.windowIndex === 2 ? "#c87f9a" : "#7fc8a0"
        }
        ScreenButton {
            x: Shop.closeRect[0] - win.x; y: Shop.closeRect[1] - win.y
            width: Shop.closeRect[2]; height: Shop.closeRect[3]
            fill: "#ecaa99"
            hovered: Shop.contains(Shop.closeRect, screen.cursorX, screen.cursorY)
            label: "×"
        }
        Item {
            visible: win.storeOpen
            anchors.fill: parent

            PixelText { x: 7; y: 1; color: "#f5f4ea"; text: I18n.t("Магазин", "Shop") }
            PixelText {
                x: Shop.closeRect[0] - win.x - width - 4; y: 1
                width: implicitWidth
                color: "#f8df96"; text: I18n.t("Монеты %1", "Coins %1").arg(screen.coins)
            }

            Rectangle {
                x: 8; y: 20; width: 44; height: 47
                color: "#b5cbd0"
                border.color: "#7799a6"

                Image {
                    anchors.centerIn: parent
                    source: "data/cactus-delivery.png"
                    width: 30; height: 42
                    smooth: false
                }
            }

            PixelText { x: 58; y: 19; text: I18n.t("Настольный\nкактус", "Desk\ncactus") }
            PixelText {
                x: 58; y: 47
                text: screen.ordered ? I18n.t("На книжной\nполке", "On the\nbookshelf") : screen.confirming
                    ? I18n.t("Списать %1 монет?", "Spend %1 coins?").arg(Shop.cactusPrice)
                    : I18n.t("Цена %1 монет", "%1 coins").arg(Shop.cactusPrice)
            }
            ScreenButton {
                visible: screen.confirming && !screen.ordered
                x: Shop.cancelRect[0] - win.x; y: Shop.cancelRect[1] - win.y
                width: Shop.cancelRect[2]; height: Shop.cancelRect[3]
                hovered: Shop.contains(Shop.cancelRect, screen.cursorX, screen.cursorY)
                label: I18n.t("Отмена", "Cancel")
            }
            ScreenButton {
                visible: !screen.ordered
                x: Shop.orderRect[0] - win.x; y: Shop.orderRect[1] - win.y
                width: Shop.orderRect[2]; height: Shop.orderRect[3]
                fill: "#a6d3b6"
                hovered: Shop.contains(Shop.orderRect, screen.cursorX, screen.cursorY)
                label: screen.confirming ? I18n.t("Подтвердить", "Confirm") : I18n.t("Купить", "Buy")
            }
            PixelText {
                visible: screen.ordered
                x: Shop.orderRect[0] - win.x; y: Shop.orderRect[1] - win.y
                width: Shop.orderRect[2]; height: Shop.orderRect[3]
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                color: "#32674c"
                text: I18n.t("Куплено", "Purchased")
            }
        }
        Item {
            visible: !win.storeOpen
            anchors.fill: parent
            Repeater {
                model: 5
                Rectangle { required property int index; x: 8; y: 18 + index * 14; width: 60 + (index * 37) % 80; height: 5; color: "#9aaab4" }
            }
        }
    }
    Item {      // курсор
        x: screen.cursorX
        y: screen.cursorY
        Repeater {
            model: ["X", "XX", "XWX", "XWWX", "XWWWX", "XWWWWX", "XWWXXX", "XXXWX", "X..XW", "....X"]
            Repeater {
                id: line
                required property string modelData
                required property int index
                model: modelData.length
                Rectangle {
                    required property int index
                    visible: line.modelData[index] !== "."
                    x: index; y: line.index; width: 1; height: 1
                    color: line.modelData[index] === "W" ? "#f4f8fa" : "#08080c"
                }
            }
        }
    }
}
