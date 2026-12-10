pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Shapes
import Quickshell
import qs.config
import qs.services
import qs.widgets

Rectangle {
    id: root

    required property var view
    readonly property alias searchSlot: searchSlot
    readonly property alias resultsSlot: resultsSlot
    readonly property alias pageSlot: pageSlot
    readonly property bool sidebarVisible: !!view && !view.atHome
    readonly property string title: I18n.t("Параметры", "Settings")
    readonly property var featured: ["system", "devices", "network", "personal", "apps", "angelos"]
    readonly property var sections: view ? view.navSections.filter(s => s.id !== "main") : []
    readonly property var section: view ? view.navSectionOf(view.currentId) : null
    // the glyphs of Windows 10's Settings (Segoe MDL2), as close as Fluent's icons come:
    // by section or page id; the rest keep their own icon
    readonly property var glyphs: ({
            "system": "laptop", "devices": "keyboard_mouse", "network": "globe", "personal": "desktop_edit",
            "apps": "apps_list", "angelos": "arrow_sync", "windows": "window_multiple", "stream": "video_clip",
            "a11y": "accessibility", "game": "games", "account": "person",
            "display": "desktop", "notifications": "comment_text", "capture": "video_clip", "wellbeing": "timer",
            "bluetooth": "bluetooth", "gamepad": "xbox_controller", "quickshare": "share",
            "wallpaper": "image", "wallpaper-scene": "image_multiple", "theme": "color", "fonts": "text_font",
            "start": "apps_grid", "alttab": "window_multiple", "defaults": "apps_list_detail", "programs": "apps_list",
            "care": "wrench", "plugins": "puzzle_piece", "studio": "paint_brush", "obs": "video_clip",
            "updates": "arrow_sync", "about": "info", "telemetry": "data_usage"
        })
    function glyphOf(id, own) {
        return glyphs[id] || own || "";
    }
    // Windows 10's Settings, Fluent: the window's chrome (the search's band, the pane of pages,
    // the home page) acrylic — a tint a step lighter than the page over the blurred desktop and a
    // grain of noise (Theme.desktop10Glass; solid without it) —, the page itself black (white by
    // day). Reveal: a light under the pointer on what it is over, the edges near it lit up
    color: "transparent"
    border.color: Theme.edge
    border.width: 1
    readonly property bool acrylic: Theme.desktop10Glass
    readonly property color tint: Theme.dark ? "#1f1f1f" : "#f2f2f2"
    // the pointer over the window, for Reveal (root's coordinates)
    readonly property point pointer: pointerHover.point.position
    readonly property bool pointerIn: pointerHover.hovered
    HoverHandler {
        id: pointerHover
    }
    Rectangle {
        anchors.fill: parent
        anchors.margins: 1
        z: -2
        color: Qt.alpha(root.tint, Theme.desktop10Alpha(0.8))
        Image {
            anchors.fill: parent
            visible: root.acrylic
            source: Qt.resolvedUrl("../../../data/desktop10/acrylic-noise.png")
            fillMode: Image.Tile
            opacity: 0.025
            smooth: false
        }
    }
    // the open page's own ground
    Rectangle {
        visible: pageSlot.visible
        z: -1
        x: sidebar.x + sidebar.width
        y: header.y + header.height
        width: parent.width - x - 1
        height: parent.height - y - 1
        color: Theme.dark ? "#000000" : "#ffffff"
    }

    // Reveal (Windows 10's Fluent): the edges of what is within reach of the pointer light up
    // around it, and what it is over gets a soft light under it
    component Reveal: Shape {
        id: reveal
        property bool lit: false
        property real reach: 90
        readonly property point p: root.pointerIn ? mapFromItem(root, root.pointer.x, root.pointer.y) : Qt.point(-1e4, -1e4)
        readonly property bool near: root.pointerIn && p.x > -reach && p.y > -reach && p.x < width + reach && p.y < height + reach
        anchors.fill: parent
        visible: near
        preferredRendererType: Shape.GeometryRenderer
        ShapePath {
            strokeColor: "transparent"
            fillRule: ShapePath.OddEvenFill
            fillGradient: RadialGradient {
                centerX: reveal.p.x
                centerY: reveal.p.y
                centerRadius: reveal.reach
                focalX: centerX
                focalY: centerY
                GradientStop {
                    position: 0
                    color: Qt.alpha(Theme.text, reveal.lit ? 0.7 : 0.45)
                }
                GradientStop {
                    position: 1
                    color: Qt.alpha(Theme.text, 0)
                }
            }
            PathRectangle {
                width: reveal.width
                height: reveal.height
            }
            PathRectangle {
                x: 1
                y: 1
                width: reveal.width - 2
                height: reveal.height - 2
            }
        }
        ShapePath {
            strokeColor: "transparent"
            fillGradient: RadialGradient {
                centerX: reveal.p.x
                centerY: reveal.p.y
                centerRadius: Math.max(reveal.height, 60) * 1.2
                focalX: centerX
                focalY: centerY
                GradientStop {
                    position: 0
                    color: Qt.alpha(Theme.text, reveal.lit ? 0.12 : 0)
                }
                GradientStop {
                    position: 1
                    color: Qt.alpha(Theme.text, 0)
                }
            }
            PathRectangle {
                x: 1
                y: 1
                width: reveal.width - 2
                height: reveal.height - 2
            }
        }
    }

    function target(s) {
        return s.id === "angelos" ? "updates" : view.sectionTarget(s);
    }
    function openPage(page) {
        view.goLocOf({"page": page});
        view.focusNav();
    }
    function back() {
        if (view.canBack)
            view.back();
        else
            view.goUp();
        view.focusSearch();
    }
    function focusNavigation() {
        const target = view.atHome ? featuredButtons.itemAt(0) : backButton;
        if (target)
            target.forceActiveFocus();
    }
    Connections {
        target: root.Window.window
        function onActiveFocusItemChanged() {
            const page = root.view?.pageItem;
            const focus = target.activeFocusItem;
            if (!page?.flick || !focus)
                return;
            for (let item = focus; item; item = item.parent) {
                if (item !== page.flick.contentItem)
                    continue;
                const y = focus.mapToItem(item, 0, 0).y;
                if (y < page.contentY || y + focus.height > page.contentY + page.height)
                    page.scrollBy(y - page.contentY - Theme.gap);
                break;
            }
        }
    }

    component NavButton: Button {
        id: button

        property string glyph: ""
        property string summary: ""
        property bool selected: false
        property bool large: false
        property bool tool: false
        property Item scroll: null
        font.family: Theme.fontBody
        padding: tool ? 0 : 11
        implicitHeight: Math.max(tool ? 34 : large ? 72 : 40, contentItem.implicitHeight + 2 * padding)
        Keys.onReturnPressed: clicked()
        Keys.onEnterPressed: clicked()
        onActiveFocusChanged: if (activeFocus && scroll) {
            const y = mapToItem(scroll.flick.contentItem, 0, 0).y;
            if (y < scroll.contentY)
                scroll.contentY = y;
            else if (y + height > scroll.contentY + scroll.height)
                scroll.contentY = y + height - scroll.height;
        }
        contentItem: Item {
            implicitHeight: Math.max(iconTile.height, labels.implicitHeight)
            // Windows 10's: the glyph bare — the accent's on the home page, the text's in the list
            Item {
                id: iconTile
                anchors.left: button.tool ? undefined : parent.left
                anchors.horizontalCenter: button.tool ? parent.horizontalCenter : undefined
                anchors.verticalCenter: parent.verticalCenter
                width: button.large ? 40 : 20
                height: width
                PxIcon {
                    anchors.centerIn: parent
                    name: button.glyph
                    visible: button.glyph !== ""
                    pixel: button.large ? 4 : 2
                    ink: button.large ? Theme.accent : Theme.text
                }
            }
            Column {
                id: labels
                visible: !button.tool
                anchors.left: button.glyph === "" ? parent.left : iconTile.right
                anchors.leftMargin: button.glyph === "" ? 0 : 12
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                PxText {
                    width: parent.width
                    text: button.text
                    font.weight: Font.Normal
                    font.pixelSize: button.large ? 15 : 14
                    wrapMode: Text.Wrap
                }
                PxText {
                    visible: button.summary !== ""
                    width: parent.width
                    text: button.summary
                    dim: true
                    wrapMode: Text.Wrap
                }
            }
        }
        // Windows 10: square; Reveal's light under the pointer and on the edges near it, the
        // accent's bar beside the page that is open; the keyboard's focus a plain frame
        background: Rectangle {
            color: button.down ? Qt.alpha(Theme.text, 0.16) : button.hovered ? Qt.alpha(Theme.text, button.large ? 0.04 : 0.08) : "transparent"
            border.width: button.activeFocus ? 2 : 0
            border.color: Theme.text
            Reveal {
                visible: near && !button.tool
                lit: button.hovered
                reach: button.large ? 110 : 70
            }
            Rectangle {
                visible: button.selected
                width: 4
                height: Math.round(parent.height * 0.6)
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.accent
            }
        }
    }

    Item {
        id: header
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 1
        height: Math.max(54, searchSlot.height + 16)
        NavButton {
            id: backButton
            objectName: "desktop10-back"
            visible: root.sidebarVisible
            anchors.left: parent.left
            anchors.leftMargin: 15
            anchors.verticalCenter: parent.verticalCenter
            tool: true
            width: 38
            glyph: "arrowLeft"
            text: I18n.t("Назад", "Back")
            onClicked: root.back()
        }
        Item {
            id: searchSlot
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(540, parent.width - 126)
            height: root.view ? root.view.searchFieldHeight : 34
        }
    }

    PxScroll {
        id: home
        objectName: "desktop10-home"
        visible: root.view && root.view.atHome && !root.view.searching
        anchors.top: header.bottom
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 1
        contentHeight: homeContent.implicitHeight + 48
        Column {
            id: homeContent
            x: Math.round((parent.width - width) / 2)
            y: 12
            width: Math.min(parent.width - 48, 880)
            spacing: 12
            PxText {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: 28
                text: root.title
            }
            Item {
                width: 1
                height: 8
            }
            Flow {
                id: featuredFlow
                width: parent.width
                spacing: 8
                readonly property int columns: width >= 820 ? 3 : width >= 475 ? 2 : 1
                Repeater {
                    id: featuredButtons
                    model: root.featured.map(id => root.sections.find(s => s.id === id)).filter(s => !!s)
                    NavButton {
                        required property var modelData
                        scroll: home
                        objectName: "desktop10-section-" + modelData.id
                        width: Math.floor((featuredFlow.width - (featuredFlow.columns - 1) * featuredFlow.spacing) / featuredFlow.columns)
                        large: true
                        glyph: root.glyphOf(modelData.id, modelData.icon)
                        text: modelData.id === "angelos" ? I18n.t("Обновления", "Updates") : modelData.label
                        summary: ({
                            system: I18n.t("Экран, звук, окна", "Display, sound, windows"),
                            devices: I18n.t("Bluetooth, мышь, клавиатура", "Bluetooth, mouse, keyboard"),
                            network: I18n.t("Подключение и обмен файлами", "Connection and file sharing"),
                            personal: I18n.t("Фон, тема, панель задач", "Background, theme, taskbar"),
                            apps: I18n.t("По умолчанию и автозапуск", "Defaults and autostart"),
                            angelos: I18n.t("Версия angelOS и обновления", "angelOS version and updates")
                        })[modelData.id]
                        onClicked: root.openPage(root.target(modelData))
                    }
                }
            }
            Rectangle {
                width: parent.width
                height: 1
                color: Theme.pixelDivider
            }
            PxText {
                font.pixelSize: 20
                font.weight: Font.DemiBold
                text: I18n.t("Настройки angelOS", "angelOS settings")
            }
            Flow {
                id: extraFlow
                width: parent.width
                spacing: 8
                Repeater {
                    model: root.sections.filter(s => !root.featured.includes(s.id))
                    NavButton {
                        required property var modelData
                        scroll: home
                        width: Math.floor((extraFlow.width - (featuredFlow.columns - 1) * extraFlow.spacing) / featuredFlow.columns)
                        glyph: root.glyphOf(modelData.id, modelData.icon)
                        text: modelData.label
                        onClicked: root.openPage(root.target(modelData))
                    }
                }
            }
        }
    }
    Item {
        id: resultsSlot
        visible: !!root.view && root.view.searching
        anchors.top: header.bottom
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(parent.width - 48, 880)
    }

    PxScroll {
        id: sidebar
        visible: root.sidebarVisible && !root.view.searching
        anchors.top: header.bottom
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.margins: 1
        width: Math.min(245, Math.max(166, Math.round(root.width * 0.26)))
        compactScrollbar: true
        contentHeight: navigation.implicitHeight + 24
        Column {
            id: navigation
            x: 10
            y: 10
            width: parent.width - 20
            spacing: 3
            NavButton {
                scroll: sidebar
                width: parent.width
                text: I18n.t("Главная", "Home")
                glyph: "home"
                onClicked: {
                    root.view.goHome();
                    root.view.focusSearch();
                }
            }
            PxText {
                x: 11
                width: parent.width - x - 5
                height: Math.max(40, implicitHeight + 12)
                verticalAlignment: Text.AlignBottom
                bottomPadding: 6
                font.pixelSize: 15
                font.weight: Font.DemiBold
                text: root.section ? root.section.label : ""
                wrapMode: Text.Wrap
            }
            Repeater {
                model: root.section ? root.section.pages : []
                NavButton {
                    required property string modelData
                    scroll: sidebar
                    readonly property var entry: SettingsTree.page(modelData)
                    objectName: "desktop10-page-" + modelData
                    width: navigation.width
                    selected: !!root.view && root.view.currentId === modelData
                    glyph: root.glyphOf(modelData, entry ? entry.icon : "")
                    text: entry ? entry.label : ""
                    onClicked: root.openPage(modelData)
                }
            }
        }
    }

    PxText {
        id: pageHeading
        visible: root.sidebarVisible && !root.view.searching
        anchors.top: header.bottom
        anchors.left: sidebar.right
        anchors.right: parent.right
        anchors.leftMargin: 22
        anchors.rightMargin: 12
        anchors.topMargin: 8
        text: root.view ? root.view.labelOf(root.view.currentId) : ""
        font.pixelSize: 28
        wrapMode: Text.Wrap
    }
    Item {
        id: pageSlot
        visible: root.sidebarVisible && !root.view.searching
        anchors.top: pageHeading.bottom
        anchors.left: sidebar.right
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.bottomMargin: 1
    }
    MouseArea {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        width: 10
        height: 10
        cursorShape: Qt.SizeFDiagCursor
        onPressed: if (root.view.hostWindow)
            root.view.hostWindow.startSystemResize(Edges.Bottom | Edges.Right)
    }
}
