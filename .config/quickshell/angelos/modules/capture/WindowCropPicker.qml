pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.services
import qs.widgets
import "CropGeometry.js" as Geometry

Scope {
    LazyLoader {
        active: LiveCrops.pickerVisible

        PanelWindow {
            id: win

            readonly property var pick: LiveCrops.picking
            screen: pick ? Shell.screenByName(pick.screen) : null
            color: Qt.alpha(Theme.shadow, 0.79)
            exclusionMode: ExclusionMode.Ignore
            anchors {
                left: true
                right: true
                top: true
                bottom: true
            }
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: LiveCrops.interactiveSupported ? "angelos-live-crop-picker" : "angelos-window-crop-picker"
            // takes input: the user is selecting a rectangle, and Escape cancels it.
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            RightClickGuard {}

            WindowCropFeed {
                id: feed
                windowId: win.pick ? win.pick.windowId : -1
                requested: !!win.pick
                once: true
                maxWidth: 1440
                maxHeight: 900
            }

            FocusScope {
                id: form
                anchors.fill: parent
                focus: true

                property var selection: win.pick ? win.pick.crop || null : null

                function finish() {
                    if (selection && preview.status === Image.Ready)
                        LiveCrops.pin(selection, preview.sourceSize.width / preview.sourceSize.height);
                }

                Keys.onEscapePressed: LiveCrops.picking = null
                Keys.onReturnPressed: finish()
                Keys.onEnterPressed: finish()

                Column {
                    anchors.centerIn: parent
                    spacing: Theme.pad * 2

                    PxText {
                        width: parent.width
                        text: win.pick ? win.pick.title : ""
                        color: Theme.text
                        kind: "title"
                        elide: Text.ElideMiddle
                        horizontalAlignment: Text.AlignHCenter
                    }

                    PxBox {
                        id: frame
                        anchors.horizontalCenter: parent.horizontalCenter
                        readonly property real aspect: preview.sourceSize.width > 0 && preview.sourceSize.height > 0
                            ? preview.sourceSize.width / preview.sourceSize.height : 16 / 9
                        readonly property real maxW: Math.max(1, win.width - Theme.u * 40)
                        readonly property real maxH: Math.max(1, win.height - Theme.u * 100)
                        width: Math.round(Math.min(maxW, maxH * aspect))
                        height: Math.round(width / aspect)
                        shadow: true

                        Image {
                            id: preview
                            anchors.fill: parent
                            source: feed.frameUrl
                            cache: false
                            fillMode: Image.Stretch
                        }

                        PxText {
                            anchors.centerIn: parent
                            visible: preview.status !== Image.Ready
                            text: feed.failed || preview.status === Image.Error
                                ? I18n.t("Кадр окна недоступен", "Window preview is unavailable")
                                : I18n.t("Получаю кадр окна…", "Getting a preview of the window…")
                        }

                        MouseArea {
                            id: selectArea
                            anchors.fill: parent
                            enabled: preview.status === Image.Ready
                            cursorShape: Qt.CrossCursor

                            property point start: Qt.point(0, 0)

                            onPressed: mouse => {
                                start = Qt.point(mouse.x, mouse.y);
                                form.selection = null;
                            }
                            onPositionChanged: mouse => {
                                if (pressed)
                                    form.selection = Geometry.select(start.x, start.y, mouse.x, mouse.y, width, height);
                            }
                            onReleased: mouse => {
                                form.selection = Geometry.select(start.x, start.y, mouse.x, mouse.y, width, height);
                            }
                        }

                        Rectangle {
                            id: selectionOutline
                            readonly property var crop: form.selection
                            visible: !!crop
                            x: crop ? Math.round(crop.x * parent.width) : 0
                            y: crop ? Math.round(crop.y * parent.height) : 0
                            width: crop ? Math.round(crop.w * parent.width) : 0
                            height: crop ? Math.round(crop.h * parent.height) : 0
                            color: Qt.alpha(Theme.accent, 0.16)
                            border.width: Theme.u
                            border.color: Theme.accent
                        }

                        Rectangle {
                            id: handle
                            visible: !!(win.pick && win.pick.clipId) && selectionOutline.visible
                                && preview.status === Image.Ready
                            width: Theme.u * 6
                            height: width
                            x: Math.max(0, Math.min(preview.width - width, selectionOutline.x
                                + selectionOutline.width - width / 2))
                            y: Math.max(0, Math.min(preview.height - height, selectionOutline.y
                                + selectionOutline.height - height / 2))
                            color: Theme.accent
                            border.width: Theme.u
                            border.color: Theme.edge

                            MouseArea {
                                objectName: "crop-selection-resize"
                                anchors.fill: parent
                                preventStealing: true
                                cursorShape: Qt.SizeFDiagCursor
                                property point start
                                property var originalCrop: null

                                onPressed: mouse => {
                                    start = mapToItem(preview, mouse.x, mouse.y);
                                    originalCrop = form.selection;
                                }
                                onPositionChanged: mouse => {
                                    if (!pressed || !originalCrop)
                                        return;
                                    const p = mapToItem(preview, mouse.x, mouse.y);
                                    form.selection = Geometry.resizeSelection(originalCrop, p.x - start.x,
                                        p.y - start.y, preview.width, preview.height);
                                }
                            }
                        }
                    }

                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: Theme.pad

                        PxButton {
                            text: I18n.t("Отмена", "Cancel")
                            onClicked: LiveCrops.picking = null
                        }
                        PxButton {
                            text: win.pick && win.pick.clipId ? I18n.t("Применить", "Apply")
                                : LiveCrops.interactiveSupported ? I18n.t("Закрепить поверх окон", "Pin over windows")
                                : I18n.t("Оставить на столе", "Pin to desktop")
                            icon: "pin"
                            accent: true
                            enabled: !!form.selection && preview.status === Image.Ready
                            onClicked: form.finish()
                        }
                    }

                    PxText {
                        width: parent.width
                        text: win.pick && win.pick.clipId
                            ? I18n.t("Потяните за угол рамки или выделите область заново",
                                "Drag the selection corner or select a new area")
                            : I18n.t("Выделите нужную часть окна", "Drag to select part of the window")
                        horizontalAlignment: Text.AlignHCenter
                    }
                }
            }
        }
    }
}
