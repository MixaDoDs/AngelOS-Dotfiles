pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import qs.config
import qs.services
import qs.widgets
import "CropGeometry.js" as Geometry

Scope {
    Instantiator {
        active: LiveCrops.interactiveSupported
        model: LiveCrops.cards

        delegate: Scope {
            id: entry
            required property int index
            required property string clipId
            required property var windowId
            required property string screen
            required property string appId
            required property string title
            required property real cropX
            required property real cropY
            required property real cropW
            required property real cropH
            required property real aspect
            required property real placeX
            required property real placeY

            PanelWindow {
                id: win
                readonly property int u: Theme.u
                readonly property int shadow: u * 2
                readonly property real ratio: Math.max(0.25, Math.min(5, entry.aspect))
                readonly property int screenWidth: screen ? screen.width : 1920
                readonly property int screenHeight: screen ? screen.height : 1080
                readonly property int sideSpace: card.inset * 2 + shadow
                readonly property int topSpace: chrome.height + grip.height + sideSpace
                readonly property int maxHeight: Math.max(1, screenHeight - topSpace)
                readonly property int minWidth: Math.min(actions.implicitWidth + u * 16,
                    Math.max(1, screenWidth - sideSpace))
                readonly property int maxWidth: Math.max(minWidth,
                    Math.min(screenWidth - sideSpace, Math.floor(maxHeight * ratio)))
                readonly property int previewWidth: Math.round(Math.max(minWidth, Math.min(wantedWidth, maxWidth)))
                readonly property int previewHeight: Math.min(maxHeight,
                    Math.max(u * 12, Math.round(previewWidth / ratio)))

                property real placeX: entry.placeX
                property real placeY: entry.placeY
                property real wantedWidth: 0

                screen: Shell.screenByName(entry.screen)
                visible: LiveCrops.permitted(entry.windowId, entry.screen)
                    && (!LiveCrops.pickerVisible || LiveCrops.picking.screen !== entry.screen)
                color: "transparent"
                // Keep pointer coordinates stable while the card moves inside the layer.
                anchors {
                    left: true
                    right: true
                    top: true
                    bottom: true
                }
                exclusionMode: ExclusionMode.Ignore
                mask: Region { item: card }
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.namespace: entry.clipId
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

                // The header holds the pointer grab. Send its new origin once the drag ends.
                readonly property point inputOrigin: drag.pressed ? drag.startOrigin : Qt.point(card.x, card.y)
                readonly property string desiredInput: visible && image.status === Image.Ready && !feed.failed
                    ? [[entry.cropX, entry.cropY, entry.cropW, entry.cropH].join(","),
                        [inputOrigin.x + card.inset + image.x, inputOrigin.y + card.inset + chrome.height + image.y,
                            image.width, image.height].join(","),
                        String(obsButton.checked)].join("|") : ""
                property string sentInput: ""

                function inputCommand(value) {
                    const args = ["niri", "msg", "action", "set-live-crop", "--namespace", entry.clipId,
                        "--window-id", value ? String(entry.windowId) : "0"];
                    if (value) {
                        const [crop, content, cast] = value.split("|");
                        args.push("--crop", crop, "--content", content, "--show-in-cast", cast);
                    }
                    return args;
                }

                function scheduleInput() {
                    if (syncInput.running || desiredInput === sentInput)
                        return;
                    if (visible && feed.frameUrl && !feed.failed) {
                        // The image can leave Ready briefly while swapping its two frame files.
                        if (!syncDelay.running)
                            syncDelay.start();
                    } else {
                        syncDelay.stop();
                        sendInput();
                    }
                }

                function sendInput() {
                    if (syncInput.running || desiredInput === sentInput)
                        return;
                    sentInput = desiredInput;
                    syncInput.command = inputCommand(sentInput);
                    syncInput.running = true;
                }

                onDesiredInputChanged: scheduleInput()
                Component.onCompleted: wantedWidth = u * Math.max(90, Math.min(176, 115 * ratio))
                Component.onDestruction: if (sentInput)
                    Quickshell.execDetached(inputCommand(""));

                Timer {
                    id: syncDelay
                    interval: 32
                    onTriggered: win.sendInput()
                }
                Process {
                    id: syncInput
                    stderr: SplitParser {
                        onRead: line => console.warn("Live crop: " + line)
                    }
                    onExited: win.scheduleInput()
                }
                WindowCropFeed {
                    id: feed
                    windowId: entry.windowId
                    requested: win.visible
                    crop: ({x: entry.cropX, y: entry.cropY, w: entry.cropW, h: entry.cropH})
                }

                PxBox {
                    id: card
                    readonly property var app: DesktopEntries.heuristicLookup(entry.appId)
                    readonly property int maxX: Math.max(0, win.screenWidth - width - win.shadow)
                    readonly property int maxY: Math.max(0, win.screenHeight - height - win.shadow)
                    x: Math.round(Math.max(0, Math.min(win.placeX, maxX)))
                    y: Math.round(Math.max(0, Math.min(win.placeY, maxY)))
                    width: win.previewWidth + inset * 2
                    height: chrome.height + picture.height + grip.height + inset * 2
                    shadow: true

                    Rectangle {
                        id: chrome
                        width: parent.width
                        height: actions.buttonSize + win.u * 2
                        color: Theme.menuHeader

                        IconImage {
                            id: appIcon
                            anchors.left: parent.left
                            anchors.leftMargin: win.u * 2
                            anchors.verticalCenter: parent.verticalCenter
                            implicitSize: win.u * 8
                            source: card.app ? Quickshell.iconPath(card.app.icon, "") : ""
                            visible: source.toString() !== ""
                        }
                        PxText {
                            anchors.left: appIcon.visible ? appIcon.right : parent.left
                            anchors.leftMargin: win.u * 2
                            anchors.right: actions.left
                            anchors.rightMargin: win.u * 2
                            anchors.verticalCenter: parent.verticalCenter
                            text: card.app ? card.app.name : entry.title
                            elide: Text.ElideMiddle
                        }
                        MouseArea {
                            id: drag
                            objectName: "crop-drag"
                            anchors.left: parent.left
                            anchors.right: actions.left
                            height: parent.height
                            hoverEnabled: true
                            preventStealing: true
                            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                            property point grabOffset
                            property point startOrigin

                            onPressed: mouse => {
                                grabOffset = mapToItem(card, mouse.x, mouse.y);
                                startOrigin = Qt.point(card.x, card.y);
                            }
                            onPositionChanged: mouse => {
                                if (!pressed)
                                    return;
                                const p = mapToItem(win.contentItem, mouse.x, mouse.y);
                                win.placeX = Math.max(0, Math.min(card.maxX, p.x - grabOffset.x));
                                win.placeY = Math.max(0, Math.min(card.maxY, p.y - grabOffset.y));
                            }
                        }
                        Row {
                            id: actions
                            readonly property int buttonSize: win.u * 15
                            anchors.right: parent.right
                            anchors.rightMargin: win.u
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: win.u

                            PxButton {
                                id: editButton
                                objectName: "crop-edit"
                                width: actions.buttonSize
                                height: width
                                compact: true
                                flat: true
                                icon: "crop"
                                Accessible.name: I18n.t("Изменить область вырезки", "Change clipped area")
                                onClicked: LiveCrops.edit(entry.index)
                            }
                            PxButton {
                                id: obsButton
                                objectName: "crop-obs"
                                width: actions.buttonSize
                                height: width
                                compact: true
                                flat: true
                                icon: checked ? "eye" : "eye-off"
                                checkable: true
                                Accessible.name: checked
                                    ? I18n.t("Скрыть вырезку из OBS", "Hide clip from OBS")
                                    : I18n.t("Показать вырезку в OBS", "Show clip in OBS")
                            }
                            PxButton {
                                objectName: "crop-close"
                                width: actions.buttonSize
                                height: width
                                compact: true
                                flat: true
                                danger: true
                                icon: "close"
                                Accessible.name: I18n.t("Убрать вырезку", "Remove clip")
                                onClicked: LiveCrops.cards.remove(entry.index)
                            }
                        }
                    }

                    Rectangle {
                        id: picture
                        anchors.top: chrome.bottom
                        width: parent.width
                        height: win.previewHeight
                        color: Theme.sunken
                        Image {
                            id: image
                            objectName: "crop-image"
                            readonly property real ratio: sourceSize.width > 0 && sourceSize.height > 0
                                ? sourceSize.width / sourceSize.height : win.ratio
                            readonly property var area: Geometry.fit(picture.width, picture.height, ratio)
                            x: area.x
                            y: area.y
                            width: area.w
                            height: area.h
                            fillMode: Image.Stretch
                            source: feed.frameUrl
                            cache: false
                        }
                        PxText {
                            anchors.centerIn: parent
                            visible: image.status !== Image.Ready
                            text: feed.failed || image.status === Image.Error
                                ? I18n.t("Нет кадра", "No frame") : "…"
                        }
                    }

                    MouseArea {
                        id: grip
                        objectName: "crop-resize"
                        anchors.right: parent.right
                        anchors.top: picture.bottom
                        width: win.u * 13
                        height: win.u * 9
                        hoverEnabled: true
                        preventStealing: true
                        cursorShape: Qt.SizeFDiagCursor
                        property point start
                        property int startWidth
                        property real widthLimit

                        onPressed: mouse => {
                            start = mapToItem(win.contentItem, mouse.x, mouse.y);
                            startWidth = win.previewWidth;
                            const availableW = win.screenWidth - card.x - win.sideSpace;
                            const availableH = win.screenHeight - card.y - win.topSpace;
                            widthLimit = Math.max(startWidth, Math.min(win.maxWidth, availableW, availableH * win.ratio));
                        }
                        onPositionChanged: mouse => {
                            if (!pressed)
                                return;
                            const p = mapToItem(win.contentItem, mouse.x, mouse.y);
                            const inv = 1 / win.ratio;
                            const width = startWidth + ((p.x - start.x) + (p.y - start.y) * inv) / (1 + inv * inv);
                            win.wantedWidth = Math.max(win.minWidth, Math.min(widthLimit, width));
                        }

                        Repeater {
                            model: 3
                            Rectangle {
                                required property int index
                                x: grip.width - win.u * (4 + index * 2)
                                y: grip.height - win.u * (2 + index * 2)
                                width: win.u * 2
                                height: win.u
                                color: grip.containsMouse ? Theme.text : Theme.textDim
                            }
                        }
                    }
                }

                readonly property Item tipTarget: obsButton.hovered ? obsButton : editButton.hovered ? editButton
                    : drag.containsMouse && !drag.pressed ? drag : null
                onTipTargetChanged: {
                    tipDelay.shown = false;
                    if (tipTarget)
                        tipDelay.restart();
                    else
                        tipDelay.stop();
                }
                Timer {
                    id: tipDelay
                    property bool shown: false
                    interval: 600
                    onTriggered: shown = true
                }
                PxTip {
                    anchorItem: win.tipTarget
                    visible: win.visible && !!win.tipTarget && tipDelay.shown
                    above: false
                    text: win.tipTarget === drag
                        ? I18n.t("Перетащите за заголовок. Mod+Ctrl+Shift+P освобождает курсор игры или возвращает его.",
                            "Drag the title bar. Mod+Ctrl+Shift+P releases or recaptures the game's pointer.")
                        : win.tipTarget === obsButton ? obsButton.Accessible.name : editButton.Accessible.name
                }
                RightClickGuard {}
            }
        }
    }
}
