pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.services
import qs.widgets

// The wallpaper picker (services/WallPicker): a sheet along the bottom of the screen it was
// called on, the screen above it clear so a pointed-at wallpaper is seen as it would be.
// Esc, × or a click above the sheet closes it (and drops the preview).
Scope {
    LazyLoader {
        active: WallPicker.open

        PanelWindow {
            id: win
            readonly property int u: Theme.u
            screen: Shell.screenByName(WallPicker.screenName) || Shell.focusedScreen
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "angelos-wallpicker"
            WlrLayershell.layer: WlrLayer.Overlay
            // takes input: the picker — its search fields want the keyboard, a click above it closes it
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            MouseArea {
                anchors.fill: parent
                onClicked: WallPicker.close()
            }
            Shortcut {
                sequence: "Escape"
                onActivated: WallPicker.close()
            }
            Shortcut {
                sequences: ["Return", "Enter"]
                onActivated: WallPicker.applySelected()
            }

            PxBox {
                id: sheet
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: win.u * 6 + (BarLayout.edge === "bottom" ? Theme.barHeight : 0)
                width: Math.min(parent.width - win.u * 12, win.u * 560)
                height: Math.min(parent.height * 0.6, win.u * 250)
                shadow: true
                focus: true
                // its own clicks are not clicks above it
                MouseArea {
                    anchors.fill: parent
                }
                transform: Translate {
                    id: rise
                }
                NumberAnimation {
                    running: true
                    target: rise
                    property: "y"
                    from: win.u * 30
                    to: 0
                    duration: Motion.calm ? 0 : 180
                    easing.type: Easing.OutCubic
                }

                // ---- the top row: the tabs, where it goes, the rest ----
                Row {
                    id: head
                    x: win.u * 4
                    y: win.u * 4
                    spacing: win.u * 2
                    PxButton {
                        compact: true
                        icon: "image"
                        text: I18n.t("Мои", "Mine")
                        checked: WallPicker.tab === "mine"
                        onClicked: WallPicker.tab = "mine"
                    }
                    PxButton {
                        compact: true
                        icon: "search"
                        text: I18n.t("Найти", "Find")
                        checked: WallPicker.tab === "find"
                        onClicked: {
                            WallPicker.tab = "find";
                            if (!WallPicker.items.length)
                                WallPicker.search();
                        }
                    }
                }
                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: win.u * 4
                    y: win.u * 4
                    spacing: win.u * 2
                    PxButton {
                        compact: true
                        icon: "sparkle"
                        text: I18n.t("Случайные", "Random")
                        onClicked: Wallpapers.random(WallPicker.target === "all" ? "" : WallPicker.screenName)
                    }
                    // the windows aside for a look at the whole picture (angel-niri: they part to the edges)
                    PxButton {
                        compact: true
                        icon: "monitor"
                        text: I18n.t("Стол", "Desktop")
                        onClicked: DeskMenu.showDesktop(WallPicker.screenName)
                    }
                    PxButton {
                        compact: true
                        icon: "gear"
                        onClicked: {
                            WallPicker.close();
                            Shell.openSettings("wallpaper");
                        }
                    }
                    PxButton {
                        compact: true
                        icon: "close"
                        onClicked: WallPicker.close()
                    }
                }

                // ---- Мои: the recent ones over the folder's ----
                Item {
                    id: mine
                    visible: WallPicker.tab === "mine"
                    anchors.left: parent.left
                    anchors.right: panel.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.topMargin: win.u * 18
                    anchors.leftMargin: win.u * 4
                    anchors.rightMargin: win.u * 4
                    anchors.bottomMargin: win.u * 4
                    property string folder: ""
                    property string filter: ""
                    // a scene the networks made is its picture's effect: not a card of its own
                    readonly property var list: Wallpapers.heads.filter(p => !SceneMaker.originOf(p) && (!folder || p.slice(0, p.lastIndexOf("/")) === folder) && (!filter || p.toLowerCase().includes(filter.toLowerCase())))
                    readonly property var folders: {
                        const set = {};
                        for (const p of Wallpapers.heads)
                            if (!SceneMaker.originOf(p))
                                set[p.slice(0, p.lastIndexOf("/"))] = true;
                        return Object.keys(set).sort();
                    }
                    readonly property int cell: Math.floor(width / Math.max(3, Math.floor(width / (win.u * 62))))
                    Row {
                        id: mineBar
                        spacing: win.u * 2
                        PxCombo {
                            width: win.u * 100
                            model: [
                                {
                                    "label": I18n.t("все папки", "All folders"),
                                    "value": ""
                                }
                            ].concat(mine.folders.map(f => ({
                                        "label": f.replace(Config.home, "~"),
                                        "value": f
                                    })))
                            currentValue: mine.folder
                            onActivated: v => mine.folder = v
                        }
                        PxField {
                            width: win.u * 70
                            icon: "search"
                            placeholder: I18n.t("Имя файла", "File name")
                            onEdited: mine.filter = text
                        }
                        PxButton {
                            id: addWall
                            compact: true
                            icon: "plus"
                            text: Wallpapers.importing ? "…" : I18n.t("Добавить", "Add")
                            visible: !Wallpapers.hellOn
                            enabled: !Wallpapers.importing
                            onClicked: Wallpapers.pickToImport()
                        }
                        PxText {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(0, mine.width - x)
                            elide: Text.ElideRight
                            kind: "tiny"
                            dim: true
                            text: Wallpapers.importNote || I18n.t("клик — выбрать, двойной — поставить", "click picks, double-click puts up")
                        }
                    }
                    // only the cards in view exist (1000+ wallpapers): a GridView, the recent ones its header
                    GridView {
                        id: mineGrid
                        anchors.top: mineBar.bottom
                        anchors.topMargin: win.u * 3
                        anchors.bottom: parent.bottom
                        width: parent.width
                        clip: true
                        cellWidth: mine.cell
                        cellHeight: Math.round(mine.cell * 9 / 16)
                        cacheBuffer: cellHeight * 2
                        boundsBehavior: Flickable.StopAtBounds
                        readonly property bool showRecent: WallPicker.recent.length > 0 && !mine.filter && !mine.folder
                        model: mine.list
                        header: Column {
                            width: mineGrid.width
                            spacing: win.u * 2
                            bottomPadding: win.u * 2
                            PxText {
                                visible: mineGrid.showRecent
                                kind: "tiny"
                                font.bold: true
                                text: I18n.t("Недавние", "Recent")
                            }
                            Row {
                                visible: mineGrid.showRecent
                                Repeater {
                                    model: mineGrid.showRecent ? WallPicker.recent.slice(0, Math.max(3, Math.floor(mineGrid.width / mine.cell))) : []
                                    WallCard {
                                        width: mine.cell
                                    }
                                }
                            }
                            PxText {
                                kind: "tiny"
                                font.bold: true
                                text: I18n.t("Все", "All") + " · " + mine.list.length
                            }
                        }
                        delegate: WallCard {
                            width: mine.cell
                        }
                        // the look goes back to the picked one when the pointer leaves the pictures
                        HoverHandler {
                            onHoveredChanged: if (!hovered)
                                WallPicker.hoverLook("")
                        }
                        WheelHandler {
                            acceptedDevices: PointerDevice.AllDevices
                            onWheel: e => mineGrid.contentY = Math.max(mineGrid.originY, Math.min(mineGrid.originY + mineGrid.contentHeight - mineGrid.height, mineGrid.contentY - e.angleDelta.y))
                        }
                    }
                }

                // ---- the picked one: its effect, where it goes, put it up ----
                PxBox {
                    id: panel
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.margins: win.u * 4
                    anchors.topMargin: win.u * 18
                    width: win.u * 110
                    sunken: true
                    readonly property string pic: WallPicker.selected
                    Column {
                        visible: panel.pic !== ""
                        x: win.u * 4
                        y: win.u * 4
                        width: parent.width - win.u * 8
                        spacing: win.u * 3
                        PxText {
                            width: parent.width
                            elide: Text.ElideMiddle
                            font.bold: true
                            text: Wallpapers.wallName(panel.pic)
                        }
                        Image {
                            width: parent.width
                            height: Math.round(width * 9 / 16)
                            source: panel.pic ? "file://" + Wallpapers.display(Wallpapers.pick(panel.pic, WallPicker.screenName)) : ""
                            sourceSize: Qt.size(width, height)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                        }
                        PxText {
                            kind: "tiny"
                            dim: true
                            text: I18n.t("Эффект", "Effect")
                        }
                        // a scene of its own (a hand-made pack) has its depth already
                        Grid {
                            visible: !Wallpapers.sceneOf(panel.pic)
                            columns: 2
                            spacing: win.u * 2
                            Repeater {
                                model: [["none", I18n.t("Нет", "None"), ""], ["depth", I18n.t("Вырезка", "Cut out"), I18n.t("виджеты за главным", "widgets behind the subject")], ["parallax", I18n.t("Слои", "Layers"), I18n.t("главное и фон расходятся", "subject and background drift")], ["spatial", I18n.t("Объём", "Volume"), I18n.t("кадр поворачивается за мышью", "the frame turns with the pointer")]]
                                PxButton {
                                    required property var modelData
                                    width: (panel.width - win.u * 10) / 2
                                    compact: true
                                    checked: WallPicker.effect === modelData[0]
                                    // made already: a dot; making now: …
                                    text: modelData[1] + (WallPicker.making && SceneMaker.pending.mode === modelData[0] ? " …" : modelData[0] !== "none" && WallPicker.variants[modelData[0]] ? " •" : "")
                                    enabled: !SceneMaker.busy || modelData[0] === "none" || !!WallPicker.variants[modelData[0]]
                                    onClicked: WallPicker.setEffect(modelData[0])
                                }
                            }
                        }
                        PxText {
                            visible: !!Wallpapers.sceneOf(panel.pic)
                            width: parent.width
                            wrapMode: Text.Wrap
                            kind: "tiny"
                            text: I18n.t("Это сцена со слоями: глубина в ней уже есть.", "A layered scene: it has its depth already.")
                        }
                        PxText {
                            width: parent.width
                            wrapMode: Text.Wrap
                            kind: "tiny"
                            dim: !SceneMaker.error
                            color: SceneMaker.error ? Theme.danger : Theme.text
                            text: WallPicker.making ? SceneMaker.stepText + (SceneMaker.progress > 0 && SceneMaker.progress < 1 ? "  " + Math.round(SceneMaker.progress * 100) + "%" : "") : SceneMaker.error ? SceneMaker.error : WallPicker.effect === "none" ? I18n.t("Нейросеть разложит картинку на слои: пара секунд, первый раз — установка.", "The networks split the picture into layers: a couple of seconds, the first time an install.") : ({
                                        "depth": I18n.t("Виджеты встают за главным.", "Widgets stand behind the subject."),
                                        "parallax": I18n.t("Главное и фон расходятся за мышью.", "Subject and background drift with the pointer."),
                                        "spatial": I18n.t("Шесть слоёв по глубине.", "Six slices by depth.")
                                    })[WallPicker.effect]
                        }
                        PxButton {
                            visible: WallPicker.effect !== "none" && !!WallPicker.variants[WallPicker.effect]
                            compact: true
                            kind: "tiny"
                            icon: "refresh"
                            text: I18n.t("Переделать", "Make again")
                            enabled: !SceneMaker.busy
                            onClicked: WallPicker.remake()
                        }
                        PxText {
                            kind: "tiny"
                            dim: true
                            text: I18n.t("Куда", "Where")
                        }
                        Flow {
                            width: parent.width
                            spacing: win.u * 2
                            Repeater {
                                model: [["all", I18n.t("Везде", "Everywhere")], ["output", I18n.t("Монитор", "Monitor")], ["workspace", I18n.t("Стол", "Desk")]]
                                PxButton {
                                    required property var modelData
                                    compact: true
                                    text: modelData[1]
                                    checked: WallPicker.target === modelData[0]
                                    onClicked: {
                                        WallPicker.target = modelData[0];
                                        WallPicker.previewOn("");
                                    }
                                }
                            }
                        }
                        Row {
                            spacing: win.u * 2
                            PxButton {
                                compact: true
                                icon: "music"
                                text: I18n.t("Под музыку", "With music")
                                onClicked: {
                                    const p = WallPicker.selectedPath || panel.pic;
                                    WallPicker.close();
                                    WallStudio.edit(Wallpapers.sceneOf(p) || p);
                                }
                            }
                            PxButton {
                                compact: true
                                icon: "folder"
                                onClicked: Quickshell.execDetached(["xdg-open", panel.pic.replace(/\/[^/]*$/, "")])
                            }
                        }
                    }
                    // at the bottom, always in the same place (the column above grows and shrinks)
                    PxButton {
                        visible: panel.pic !== ""
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: win.u * 4
                        accent: true
                        icon: "check"
                        text: I18n.t("Поставить", "Put up") + "  ⏎"
                        enabled: !!WallPicker.selectedPath
                        onClicked: WallPicker.applySelected()
                    }
                    PxText {
                        visible: panel.pic === ""
                        anchors.centerIn: parent
                        width: parent.width - win.u * 10
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        dim: true
                        text: I18n.t("Выбери картинку — здесь её эффекты (вырезка, слои, объём) и куда поставить.\n\nДвойной клик — поставить сразу.", "Pick a picture: its effects (cut out, layers, volume) and where it goes are here.\n\nDouble-click puts it up at once.")
                    }
                }

                // ---- Найти ----
                Item {
                    id: find
                    visible: WallPicker.tab === "find"
                    anchors.left: parent.left
                    anchors.right: panel.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.topMargin: win.u * 18
                    anchors.leftMargin: win.u * 4
                    anchors.rightMargin: win.u * 4
                    anchors.bottomMargin: win.u * 4
                    Row {
                        id: findBar
                        spacing: win.u * 2
                        Repeater {
                            model: [["wallhaven", "Wallhaven"], ["packs", I18n.t("Паки angelOS", "angelOS packs")], ["github", "GitHub"]]
                            PxButton {
                                required property var modelData
                                compact: true
                                text: modelData[1]
                                checked: WallPicker.source === modelData[0]
                                onClicked: WallPicker.setSource(modelData[0])
                            }
                        }
                        Item {
                            width: win.u * 4
                            height: 1
                        }
                        PxField {
                            visible: WallPicker.source === "wallhaven"
                            width: win.u * 90
                            icon: "search"
                            placeholder: I18n.t("Что ищем (пусто — лучшее за месяц)", "What to find (empty: the month's best)")
                            onAccepted: {
                                WallPicker.query = text;
                                WallPicker.page = 1;
                                WallPicker.search();
                            }
                        }
                        Repeater {
                            model: WallPicker.source === "wallhaven" ? [["", I18n.t("Любые", "Any")], ["16x9", "16:9"], ["21x9", "21:9"], ["9x16", "9:16"]] : []
                            PxButton {
                                required property var modelData
                                compact: true
                                text: modelData[1]
                                checked: WallPicker.ratio === modelData[0]
                                onClicked: {
                                    WallPicker.ratio = modelData[0];
                                    WallPicker.page = 1;
                                    WallPicker.search();
                                }
                            }
                        }
                        PxField {
                            visible: WallPicker.source === "github"
                            width: win.u * 100
                            icon: "url"
                            text: Config.wallpaper.pickerRepo
                            placeholder: I18n.t("владелец/репозиторий с обоями", "owner/repository of wallpapers")
                            onAccepted: WallPicker.setRepo(text)
                        }
                        PxCombo {
                            visible: WallPicker.source !== "wallhaven" && WallPicker.folders.length > 1
                            width: win.u * 80
                            model: [
                                {
                                    "label": I18n.t("все папки", "All folders"),
                                    "value": ""
                                }
                            ].concat(WallPicker.folders.map(f => ({
                                        "label": f,
                                        "value": f
                                    })))
                            currentValue: WallPicker.folderFilter
                            onActivated: v => WallPicker.folderFilter = v
                        }
                    }
                    Row {
                        anchors.right: parent.right
                        spacing: win.u * 2
                        visible: WallPicker.source === "wallhaven"
                        PxButton {
                            compact: true
                            icon: "arrowLeft"
                            enabled: WallPicker.page > 1 && !WallPicker.loading
                            onClicked: {
                                WallPicker.page--;
                                WallPicker.search();
                            }
                        }
                        PxText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: WallPicker.page + " / " + WallPicker.lastPage
                        }
                        PxButton {
                            compact: true
                            icon: "arrowRight"
                            enabled: WallPicker.page < WallPicker.lastPage && !WallPicker.loading
                            onClicked: {
                                WallPicker.page++;
                                WallPicker.search();
                            }
                        }
                    }
                    GridView {
                        id: findGrid
                        anchors.top: findBar.bottom
                        anchors.topMargin: win.u * 3
                        anchors.bottom: parent.bottom
                        width: parent.width
                        clip: true
                        readonly property int cols: Math.max(3, Math.floor(width / (win.u * 66)))
                        cellWidth: Math.floor(width / cols)
                        cellHeight: Math.round(cellWidth * 9 / 16)
                        boundsBehavior: Flickable.StopAtBounds
                        // a GitHub repo can hold hundreds: a screenful at a time as it scrolls
                        cacheBuffer: 0
                        model: WallPicker.shownItems
                        delegate: Item {
                            id: hit
                            required property var modelData
                            width: findGrid.cellWidth
                            height: findGrid.cellHeight
                            readonly property var prog: WallPicker.progress[modelData.id]
                            readonly property bool have: !!WallPicker.saved[modelData.id]
                            PxBox {
                                anchors.fill: parent
                                anchors.margins: win.u
                                sunken: true
                                edgeColor: hm.containsMouse ? Theme.accent : Theme.edge
                                Image {
                                    anchors.fill: parent
                                    anchors.margins: 1
                                    source: hit.modelData.thumb
                                    sourceSize: Qt.size(Math.ceil(width / 64) * 64, Math.ceil(height / 64) * 64)
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    PxText {
                                        anchors.centerIn: parent
                                        visible: parent.status === Image.Loading
                                        kind: "tiny"
                                        dim: true
                                        text: "…"
                                    }
                                }
                                // its download going
                                Rectangle {
                                    visible: hit.prog !== undefined
                                    anchors.left: parent.left
                                    anchors.bottom: parent.bottom
                                    height: win.u * 2
                                    width: parent.width * (hit.prog || 0)
                                    color: Theme.accent
                                }
                                PxIcon {
                                    visible: hit.have
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.margins: win.u * 2
                                    name: "check"
                                }
                            }
                            HoverHandler {
                                id: hh
                            }
                            MouseArea {
                                id: hm
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: WallPicker.download(hit.modelData, "select")
                            }
                            Row {
                                visible: hh.hovered
                                anchors.bottom: parent.bottom
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.bottomMargin: win.u * 3
                                spacing: win.u * 2
                                PxButton {
                                    compact: true
                                    accent: true
                                    kind: "tiny"
                                    text: I18n.t("Поставить", "Put up")
                                    onClicked: WallPicker.download(hit.modelData, "apply")
                                }
                                PxButton {
                                    compact: true
                                    kind: "tiny"
                                    icon: "download"
                                    enabled: !hit.have
                                    onClicked: WallPicker.download(hit.modelData, "")
                                }
                            }
                        }
                        WheelHandler {
                            acceptedDevices: PointerDevice.AllDevices
                            onWheel: e => findGrid.contentY = Math.max(0, Math.min(findGrid.contentHeight - findGrid.height, findGrid.contentY - e.angleDelta.y))
                        }
                    }
                    PxText {
                        anchors.centerIn: findGrid
                        visible: WallPicker.loading || WallPicker.error !== "" || (!WallPicker.shownItems.length && WallPicker.source === "github" && !WallPicker.repo)
                        dim: !WallPicker.error
                        color: WallPicker.error ? Theme.danger : Theme.text
                        text: WallPicker.loading ? I18n.t("Ищу…", "Searching…") : WallPicker.error ? WallPicker.error : I18n.t("Вставь ссылку на репозиторий GitHub с картинками и нажми Enter", "Paste a GitHub repository of pictures and press Enter")
                    }
                }
            }
            // the networks at work (services/SceneMaker): a line along the bottom of the sheet
            PxBox {
                visible: SceneMaker.busy || SceneMaker.error !== ""
                anchors.horizontalCenter: sheet.horizontalCenter
                anchors.bottom: sheet.top
                anchors.bottomMargin: win.u * 2
                width: makerLine.implicitWidth + win.u * 8
                height: makerLine.implicitHeight + win.u * 4
                PxText {
                    id: makerLine
                    anchors.centerIn: parent
                    color: SceneMaker.error ? Theme.danger : Theme.text
                    text: SceneMaker.busy ? "▦ " + SceneMaker.stepText + (SceneMaker.progress > 0 && SceneMaker.progress < 1 ? "  " + Math.round(SceneMaker.progress * 100) + "%" : "") : SceneMaker.error
                }
            }
            RightClickGuard {}
        }
    }
}
