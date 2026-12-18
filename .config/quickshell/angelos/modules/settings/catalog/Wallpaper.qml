// The settings once in WallpaperPage.qml (converted 23.10.2026 into the catalog, modules/settings/kit);
// from now on this file is where these settings live.
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.config
import qs.services
import qs.widgets
import qs.modules.settings.kit

CatPage {
    id: page
    heading: I18n.t("Обои", "Wallpaper")
    subtitle: I18n.t("Картинку выбирают в выборщике (Win+Ctrl+W), здесь — как обои живут: папка, переходы, сцены.", "The picture is picked in the picker (Win+Ctrl+W); here is how wallpapers live: the folder, transitions, scenes.")
    // heaven ⇄ hell: another set of pictures (the folder settings are heaven's)
    readonly property bool hell: Wallpapers.hellOn
    property string output: Shell.focusedScreen ? Shell.focusedScreen.name : ""
    property int wsIdx: {
        const w = Niri.activeWorkspace(output);
        return w ? w.idx : 1;
    }
    CatGroup {
        id: background
        name: "background"
        title: I18n.t("Фоновое изображение", "Background image")
        icon: "image"
        property string scope: "mode"
        readonly property string current: Wallpapers.desktop10Background(scope, page.output, page.wsIdx)
        CatCustom {
            wide: true
            CatBox {
                Rectangle {
                    width: Math.min(280, parent.width)
                    height: Math.round(width * 9 / 16)
                    color: Theme.desk
                    border.color: Theme.edge
                    Image {
                        objectName: "desktop10-background-preview"
                        anchors.fill: parent
                        anchors.margins: 1
                        source: background.current ? "file://" + Wallpapers.display(background.current) : ""
                        sourceSize: Qt.size(width * 2, height * 2)
                        fillMode: Wallpapers.fillMode
                        asynchronous: true
                        onStatusChanged: if (status === Image.Error)
                            Wallpapers.fit(background.current)
                    }
                }
            }
        }
        CatChoice {
            present: Quickshell.screens.length > 1
            label: I18n.t("Монитор", "Monitor")
            combo: true
            model: Quickshell.screens.map(s => s.name)
            currentValue: page.output
            onActivated: v => page.output = v
        }
        CatChoice {
            present: page.output !== ""
            label: I18n.t("Применить к", "Apply to")
            combo: true
            model: [
                { label: I18n.t("Рабочему столу 10", "Desktop 10"), value: "mode" },
                { label: I18n.t("Выбранному монитору", "Selected monitor"), value: "output" },
                { label: I18n.t("Текущему столу на мониторе", "Current workspace on monitor"), value: "workspace" }
            ]
            currentValue: background.scope
            onActivated: v => background.scope = v
        }
        CatButton {
            label: I18n.t("Картинка или видео", "Picture or video")
            hint: Wallpapers.desktop10PickerError || background.current.replace(Config.home + "/", "~/")
            text: I18n.t("Выбрать файл…", "Browse files…")
            icon: "image"
            enabled: !Wallpapers.desktop10Picking
            onClicked: Wallpapers.pickDesktop10File(background.scope, page.output, page.wsIdx)
        }
        CatChoice {
            label: I18n.t("Подгонка", "Fit")
            combo: true
            model: [
                { label: I18n.t("Заполнить экран", "Fill screen"), value: "cover" },
                { label: I18n.t("Показать целиком", "Fit image"), value: "contain" },
                { label: I18n.t("Растянуть", "Stretch"), value: "stretch" }
            ]
            currentValue: Config.desktop10Wall.fit
            onActivated: v => Config.desktop10Wall.fit = v
        }
        CatButton {
            label: I18n.t("Фон по умолчанию", "Default background")
            text: I18n.t("Сбросить", "Reset")
            icon: "refresh"
            onClicked: Wallpapers.setDesktop10Background(background.scope, page.output, page.wsIdx, "")
        }
    }
    // in hell: hell's own wallpaper, heaven's waits untouched (C2)
    CatCustom {
        wide: true
        CatBox {
            // in hell: hell's own wallpaper, heaven's waits untouched (C2)
            PxBox {
                visible: Angel.demon
                width: parent.width
                height: hellNote.implicitHeight + Theme.u * 8
                color: Theme.mix(Theme.toneFor("face", parent), Theme.danger, 0.18)
                Row {
                    x: Theme.u * 4
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - Theme.u * 8
                    spacing: Theme.u * 3
                    PxIcon {
                        name: "fire"
                        pixel: Theme.u * 2
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    PxText {
                        id: hellNote
                        width: parent.width - Theme.u * 20 - (Wallpapers.hellPackHere ? 0 : Theme.u * 40)
                        wrapMode: Text.Wrap
                        text: (I18n.t("Это обои Ада: здесь только адские картины, обои Рая не меняются и вернутся с ангелом. Выбранная картина держится до следующего круга.", "These are hell's wallpapers: only hell's pictures here; heaven's stay as they are and come back with the angel. A picked one stays until the next circle.") + (Wallpapers.hellPackHere ? "" : " " + I18n.t("Адский набор картин не скачан — пока только нарисованные.", "Hell's painting pack isn't downloaded — only the drawn hells for now.")))
                    }
                    PxButton {
                        visible: !Wallpapers.hellPackHere
                        compact: true
                        hell: true
                        icon: "download"
                        enabled: !Wallpapers.fetching
                        text: Wallpapers.fetching ? I18n.t("Скачиваю…", "Downloading…") : I18n.t("Скачать", "Download")
                        anchors.verticalCenter: parent.verticalCenter
                        onClicked: Wallpapers.fetchHell()
                    }
                }
            }
        }
    }
    // the wallpaper editor (services/WallStudio, modules/wallstudio): the picture on the focused
    // screen, its speakers and what moves with the music
    CatGroup {
        id: editorGroup
        name: "editor"
        title: I18n.t("Редактор обоев", "Wallpaper editor")
        icon: "image"
        readonly property string here: Wallpapers.resolve(page.output, page.wsIdx)
        CatButton {
            label: I18n.t("Оживить обои под музыку", "Make the wallpaper move with the music")
            hint: I18n.t("колонки, свет и волны на картинке этого экрана: начни с готовой заготовки", "Speakers, lights and waves on this screen's picture: start from a ready preset")
            text: I18n.t("Открыть", "Open")
            onClicked: WallStudio.edit(Wallpapers.sceneOf(editorGroup.here) || editorGroup.here)
        }
    }
    // the picture is picked in the wallpaper picker (services/WallPicker, Win+Ctrl+W): here what is up
    CatGroup {
        name: "images"
        title: I18n.t("Сейчас", "Now")
        icon: "image"
        CatCustom {
            wide: true
            CatBox {
                Row {
                    spacing: Theme.u * 4
                    PxBox {
                        width: Theme.u * 96
                        height: Theme.u * 54
                        sunken: true
                        Image {
                            anchors.fill: parent
                            anchors.margins: 1
                            source: "file://" + Wallpapers.display(Wallpapers.resolve(page.output, page.wsIdx))
                            sourceSize: Qt.size(Theme.u * 96, Theme.u * 54)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                        }
                    }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Theme.u * 3
                        width: Math.max(Theme.u * 80, parent.parent.width - Theme.u * 104)
                        PxText {
                            width: parent.width
                            wrapMode: Text.Wrap
                            elide: Text.ElideMiddle
                            text: Wallpapers.raw(page.output, page.wsIdx).replace(Config.home, "~")
                        }
                        PxText {
                            width: parent.width
                            wrapMode: Text.Wrap
                            kind: "tiny"
                            dim: true
                            text: I18n.t("Свои обои, обои релизов, Wallhaven и паки angelOS — в выборщике: наведи — посмотреть на экране, клик — поставить. ПКМ по картинке — сцена из неё нейросетью (глубина, слои, объём) и «под музыку».", "Your wallpapers, the releases', Wallhaven and angelOS packs are in the picker: point to see one on the screen, click to put it up. Right-click a picture: a scene from it by neural networks (depth, layers, volume) and «with the music».")
                        }
                        PxButton {
                            accent: true
                            icon: "image"
                            text: I18n.t("Выбрать обои…  Win+Ctrl+W", "Pick a wallpaper…  Win+Ctrl+W")
                            onClicked: WallPicker.show(page.output)
                        }
                    }
                }
            }
        }
    }
    CatGroup {
        name: "destination"
        wide: true
        title: I18n.t("Куда", "Destination")
        icon: "monitor"
        CatChoice {
            present: Quickshell.screens.length > 1
            label: I18n.t("Экран", "Screen")
            hint: I18n.t("чьи обои настраиваются на этой странице", "whose wallpaper this page sets up")
            combo: true
            model: Quickshell.screens.map(s => s.name)
            currentValue: page.output
            onActivated: v => page.output = v
        }
        CatField {
            // hell's pictures have their own place (the Hell pack, the drawn hells)
            present: !page.hell
            label: I18n.t("Папка", "Folder")
            id: dirField
            text: Wallpapers.heavenDir.replace(Config.home + "/", "~/")
            onEditingFinished: Config.wallpaper.dir = text
            CatButton {
                compact: true
                icon: "folder"
                onClicked: Wallpapers.pickDir()
            }
            CatButton {
                compact: true
                icon: "refresh"
                onClicked: {
                    Config.wallpaper.dir = dirField.text;
                    Wallpapers.scan();
                }
            }
        }
        // new pictures into the folder: picked (the chooser opens where the last pick was) or
        // dragged in from the file manager
        CatCustom {
            present: !page.hell
            label: I18n.t("Добавить обои", "Add wallpapers")
            hint: Wallpapers.importNote || I18n.t("Скопирует картинки и видео MP4 или WebM в папку выше. Можно перетащить файлы прямо сюда из файлового менеджера", "Copies pictures and MP4 or WebM videos into the folder above. Files can be dragged right here from the file manager")
            CatBox {
                PxBox {
                    // wide enough for the button and the words (they are longer in Russian)
                    width: Math.min(parent.width, Math.max(Theme.u * 150, pickFilesButton.width + addWords.implicitWidth + Theme.u * 12))
                    // (as tall as the button: P5's is taller and broke the box's edges)
                    height: Math.max(Theme.u * 14, pickFilesButton.height + Theme.u * 4)
                    sunken: true
                    color: addDrop.containsDrag ? Qt.alpha(Theme.accent, 0.25) : Theme.toneFor("sunken", parent)
                    Row {
                        anchors.centerIn: parent
                        spacing: Theme.u * 3
                        PxButton {
                            id: pickFilesButton
                            compact: true
                            icon: "plus"
                            text: Wallpapers.importing ? "…" : I18n.t("Выбрать файлы…", "Pick files…")
                            enabled: !Wallpapers.importing
                            onClicked: Wallpapers.pickToImport()
                        }
                        PxText {
                            id: addWords
                            // a narrow box elides the words, the button stays whole
                            width: Math.max(0, Math.min(implicitWidth, parent.parent.width - pickFilesButton.width - parent.spacing - Theme.u * 6))
                            elide: Text.ElideRight
                            anchors.verticalCenter: parent.verticalCenter
                            dim: !addDrop.containsDrag
                            text: addDrop.containsDrag ? I18n.t("отпусти", "drop") : I18n.t("или перетащи сюда", "or drop here")
                        }
                    }
                    DropArea {
                        id: addDrop
                        anchors.fill: parent
                        onEntered: drag => drag.accepted = drag.hasUrls
                        onDropped: drop => {
                            Wallpapers.importFiles((drop.urls || []).map(u => String(u)).filter(u => u.startsWith("file://")).map(u => decodeURIComponent(u.slice(7))));
                            drop.accept(Qt.CopyAction);
                        }
                    }
                }
            }
        }
    }
    CatGroup {
        name: "video"
        title: I18n.t("Видеообои", "Video wallpapers")
        icon: "image"
        present: !page.hell
        CatToggle {
            label: I18n.t("Проигрывать видео", "Play videos")
            hint: I18n.t("MP4 и WebM идут по кругу без звука. Под окнами, в игре и при блокировке видео останавливается.", "MP4 and WebM loop silently. Playback stops when covered, in a game or while locked.")
            checked: Config.wallpaper.video
            onToggled: c => Config.wallpaper.video = c
        }
        CatToggle {
            present: Power.hasBattery && Config.wallpaper.video
            label: I18n.t("Играть от батареи", "Play on battery")
            checked: Config.wallpaper.videoOnBattery
            onToggled: c => Config.wallpaper.videoOnBattery = c
        }
        CatSpin {
            label: I18n.t("Кадр при импорте", "Poster time on import")
            hint: I18n.t("Секунда видео для палитры, входа и блокировки. Выбери до добавления файла. Ноль — первый кадр.", "Time in seconds for the palette, login and lock screen. Set before adding a file. Zero uses the first frame.")
            from: 0
            to: 86400
            stepSize: 1
            value: Config.wallpaper.videoPosterSecond
            suffix: I18n.t(" с", " s")
            onMoved: v => Config.wallpaper.videoPosterSecond = v
        }
    }
    // half-alive wallpapers (services/LiveWalls): what in the picture may move a little
    CatGroup {
        id: liveGroup
        name: "live"
        title: I18n.t("Живые обои", "Alive")
        icon: "sparkle"
        // the picture on the screen these settings are open on
        readonly property string path: Wallpapers.resolve(page.output, page.wsIdx)
        readonly property var fx: LiveWalls.effective(path)
        readonly property var over: LiveWalls.override(path)
        // what this picture has; the effects it has not are not offered
        readonly property bool alive: Config.wallpaper.live && !!fx && fx.alive
        readonly property bool stars: alive && fx.sky && fx.night >= 0.3
        function value(key) {
            return Wallpapers.own(path, key);
        }
        function pick(key, v) {
            Wallpapers.setOwn(path, key, v);
        }
        Component.onCompleted: LiveWalls.request(path)
        onPathChanged: LiveWalls.request(path)
        present: Wallpapers.sceneOf(path) === "" && !Wallpapers.videoOf(path)
        CatNote {
            dim: true
            text: I18n.t("Ночное небо, вода и огоньки на картинке чуть оживают: звёзды мерцают, вода рябит, окна поблёскивают.", "Night sky, water and lights in the picture come a little alive: stars twinkle, water ripples, windows glint.")
        }
        CatToggle {
            label: I18n.t("Живые обои", "Alive wallpaper")
            hint: Motion.still ? I18n.t("сейчас выключено: движение в оболочке остановлено", "off now: motion is turned off in the shell") : Theme.hell ? I18n.t("в Аду своё: оживает только в Раю", "hell has its own: comes alive in heaven only") : ""
            checked: Config.wallpaper.live
            onToggled: c => Config.wallpaper.live = c
        }
        CatCustom {
            label: I18n.t("На этой картинке", "In this picture")
            hint: liveGroup.path.replace(Config.home, "~")
            CatBox {
                Row {
                    width: parent.width
                    spacing: Theme.u * 3
                    PxText {
                        width: Math.max(0, Math.min(Theme.u * 150, implicitWidth, parent.width - againButton.width - parent.spacing))
                        wrapMode: Text.Wrap
                        anchors.verticalCenter: parent.verticalCenter
                        text: LiveWalls.describe(liveGroup.path)
                    }
                    PxButton {
                        id: againButton
                        compact: true
                        icon: "refresh"
                        enabled: LiveWalls.busy === ""
                        text: I18n.t("ещё раз", "again")
                        onClicked: LiveWalls.reanalyze(liveGroup.path)
                    }
                }
            }
        }
        // paint what is what in this picture (services/SceneEditor)
        CatButton {
            present: SceneEditor.allowed
            label: I18n.t("Редактор сцены", "The scene editor")
            hint: I18n.t("Отметить на картинке небо, воду, водопад и выключить лишние эффекты.", "Mark sky, water and waterfalls on the picture and switch effects off.")
            icon: "layers"
            text: I18n.t("Открыть", "Open")
            onClicked: SceneEditor.edit(Wallpapers.origin(liveGroup.path))
        }
        // the same picture, alive, small
        CatCustom {
            wide: true
            CatBox {
                // the same picture, alive, small
                Item {
                    id: livePreview
                    visible: Config.wallpaper.live
                    width: Math.min(parent.width, Theme.u * 200)
                    height: Math.round(width * 9 / 16)
                    PxBox {
                        anchors.fill: parent
                        sunken: true
                        color: Theme.toneFor("sunken", parent)
                    }
                    Image {
                        id: liveThumb
                        anchors.fill: parent
                        anchors.margins: Theme.u
                        source: liveGroup.path ? "file://" + Wallpapers.display(liveGroup.path) : ""
                        // in steps, not every pixel: resizing Settings decoded the wallpaper again each frame
                        sourceSize: Qt.size(Math.ceil(width * 2 / 128) * 128, Math.ceil(height * 2 / 128) * 128)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        smooth: false
                        visible: false
                    }
                    ShaderEffectSource {
                        id: liveThumbSrc
                        sourceItem: liveThumb
                        hideSource: true
                        visible: false
                    }
                    Image {
                        anchors.fill: liveThumb
                        source: liveThumb.source
                        sourceSize: liveThumb.sourceSize
                        fillMode: Image.PreserveAspectCrop
                        smooth: false
                    }
                    LiveWall {
                        anchors.fill: liveThumb
                        screenName: page.output
                        path: liveGroup.path
                        picture: liveThumbSrc
                        allowed: liveThumb.status === Image.Ready && livePreview.visible
                    }
                }
            }
        }
        CatNote {
            present: liveGroup.alive
            dim: true
            text: I18n.t("Заметность и эффекты ниже — только для этих обоев: " + Wallpapers.wallName(liveGroup.path) + ". У других обоев свои.", "How noticeable and the effects below: for this wallpaper only, " + Wallpapers.wallName(liveGroup.path) + ". Other wallpapers keep their own.")
        }
        CatSlider {
            present: liveGroup.alive
            label: I18n.t("Заметность", "How noticeable")
            hint: I18n.t("насколько сильно мерцает и рябит", "how much it twinkles and ripples")
            from: 10
            to: 100
            stepSize: 5
            value: liveGroup.value("liveStrength")
            suffix: " %"
            onMoved: v => liveGroup.pick("liveStrength", v)
        }
        CatToggle {
            present: liveGroup.stars
            label: I18n.t("Звёзды мерцают", "Stars twinkle")
            hint: I18n.t("звёзды картинки и новые, которые появляются и гаснут", "the picture's stars and new ones that come and go")
            checked: liveGroup.value("liveStars")
            onToggled: c => liveGroup.pick("liveStars", c)
        }
        CatToggle {
            present: liveGroup.stars
            label: I18n.t("Падающие звёзды", "Falling stars")
            hint: I18n.t("изредка, в верхней части неба", "now and then, high in the sky")
            checked: liveGroup.value("liveMeteors")
            onToggled: c => liveGroup.pick("liveMeteors", c)
        }
        CatToggle {
            present: liveGroup.alive && liveGroup.fx.water
            label: I18n.t("Вода", "Water")
            hint: I18n.t("водопады текут, море колышется, туман в бездне, блики, тени облаков", "waterfalls pour, the sea sways, mist in the abyss, glints, clouds' shadows")
            checked: liveGroup.value("liveWater")
            onToggled: c => liveGroup.pick("liveWater", c)
        }
        CatToggle {
            present: liveGroup.alive
            label: I18n.t("Редкие события", "Now and then")
            hint: I18n.t("Иногда на обоях что-то происходит: блик, порыв ветра, круги по воде. Под музыку — в такт.", "Now and then something happens: a glint, a gust, rings on water. With music, on the beat.")
            checked: liveGroup.value("liveEvents")
            onToggled: c => liveGroup.pick("liveEvents", c)
        }
        CatToggle {
            present: liveGroup.alive && liveGroup.fx.lights > 0
            label: I18n.t("Огоньки", "Lights")
            hint: I18n.t("окна и фонари на ночной картинке поблёскивают", "windows and lamps of a night picture glimmer")
            checked: liveGroup.value("liveLights")
            onToggled: c => liveGroup.pick("liveLights", c)
        }
        CatChoice {
            present: Config.wallpaper.live
            label: I18n.t("Кадров в секунду", "Frames per second")
            hint: I18n.t("Меньше — легче для компьютера. «Монитор» на 144 Гц в 6 раз тяжелее, чем 24. На батарее до 24.", "Fewer is lighter. Monitor at 144 Hz is six times the work of 24. On battery, 24 at most.")
            model: [12, 24, 60, 0].map(v => ({
                        "label": v ? String(v) : I18n.t("Монитор", "Monitor"),
                        "value": v
                    }))
            currentValue: Config.wallpaper.liveFps
            onActivated: v => Config.wallpaper.liveFps = v
        }
        // the finding, corrected by hand for this picture
        CatChoice {
            present: Config.wallpaper.live
            label: I18n.t("Небо на этой картинке", "Sky in this picture")
            hint: I18n.t("«есть» — всё выше линии воды", "\"Yes\": everything above the waterline")
            model: [
                {
                    "label": I18n.t("Само", "Auto"),
                    "value": "auto"
                },
                {
                    "label": I18n.t("Есть", "Yes"),
                    "value": "on"
                },
                {
                    "label": I18n.t("Нет", "No"),
                    "value": "off"
                }
            ]
            currentValue: liveGroup.over.sky || "auto"
            onActivated: v => LiveWalls.setOverride(liveGroup.path, "sky", v)
        }
        CatChoice {
            present: Config.wallpaper.live
            label: I18n.t("Вода на этой картинке", "Water in this picture")
            hint: I18n.t("«есть» — всё ниже линии воды, с отражением", "\"Yes\": everything below the waterline, with a reflection")
            model: [
                {
                    "label": I18n.t("Само", "Auto"),
                    "value": "auto"
                },
                {
                    "label": I18n.t("Есть", "Yes"),
                    "value": "on"
                },
                {
                    "label": I18n.t("Нет", "No"),
                    "value": "off"
                }
            ]
            currentValue: liveGroup.over.water || "auto"
            onActivated: v => LiveWalls.setOverride(liveGroup.path, "water", v)
        }
        CatSlider {
            present: Config.wallpaper.live && !!liveGroup.fx && (liveGroup.fx.water || liveGroup.over.sky === "on")
            label: I18n.t("Линия воды", "Waterline")
            hint: I18n.t("где кончается небо и начинается отражение (сверху вниз)", "where the sky ends and the reflection begins (from the top)")
            from: 20
            to: 95
            stepSize: 1
            value: liveGroup.fx ? Math.round(liveGroup.fx.axis * 100) : 65
            suffix: " %"
            onMoved: v => LiveWalls.setOverride(liveGroup.path, "axis", v / 100)
        }
    }
    // pixel wallpapers (services/Wallpapers: pixel): any picture redrawn in big pixels
    CatGroup {
        id: pixelGroup
        name: "pixel"
        title: I18n.t("Пиксельные обои", "Pixel wallpaper")
        icon: "grid"
        // the picture of the screen these settings are open on, and what was made of it
        readonly property string picked: Wallpapers.pick(Wallpapers.raw(page.output, page.wsIdx), page.output)
        readonly property string shownFile: Wallpapers.resolve(page.output, page.wsIdx)
        readonly property var info: Wallpapers.pixelInfo(picked, page.output)
        readonly property bool busy: Config.wallpaper.pixel && !page.hell && !!picked && !info
        readonly property string said: {
            if (page.hell)
                return I18n.t("в Аду свои картины: их не перерисовываю", "hell has its own paintings: they are not redrawn");
            if (!picked)
                return "";
            if (!info)
                return I18n.t("перерисовываю…", "redrawing…");
            if (info.skip === "art")
                return I18n.t("уже пиксель-арт — оставлена как есть", "pixel art already: left as it is");
            if (info.skip === "animated")
                return I18n.t("гифка — оставлена как есть", "a GIF that moves: left as it is");
            if (info.error)
                return I18n.t("не вышло, показываю как есть: ", "it did not work, shown as it is: ") + info.error;
            if (info.small)
                return I18n.t("маленькая картинка — только увеличена без сглаживания, ", "a small picture: only enlarged without smoothing, ") + info.art[0] + "×" + info.art[1];
            return info.art[0] + "×" + info.art[1] + I18n.t(" пикселей, цветов: ", " pixels, colours: ") + info.colors;
        }
        CatNote {
            dim: true
            text: I18n.t("Любая картинка перерисовывается крупными пикселями, как всё в angelOS. Сам файл не меняется.", "Any picture is redrawn in big pixels, like the rest of angelOS. The file itself stays as it is.")
        }
        CatToggle {
            label: I18n.t("Пиксельные обои", "Pixel wallpaper")
            hint: I18n.t("для всех обоев сразу; уже пиксельные и гифки остаются как есть", "for every wallpaper at once; pixel art and GIFs stay as they are")
            checked: Config.wallpaper.pixel
            onToggled: c => Config.wallpaper.pixel = c
        }
        // the copy of this screen's picture: whole, and its middle at the screen's own pixels
        CatCustom {
            wide: true
            CatBox {
                // the copy of this screen's picture: whole, and its middle at the screen's own pixels
                Row {
                    id: pixRow
                    visible: Config.wallpaper.pixel && !page.hell && !!pixelGroup.picked
                    width: parent.width
                    spacing: Theme.u * 4
                    Repeater {
                        model: 2
                        Item {
                            id: pixBox
                            required property int index
                            width: Math.floor((pixRow.width - pixRow.spacing) / 2)
                            height: Math.round(Math.min(width, Theme.u * 160) * 9 / 16)
                            PxBox {
                                anchors.fill: parent
                                sunken: true
                                color: Theme.toneFor("sunken", parent)
                            }
                            Item {
                                anchors.fill: parent
                                anchors.margins: Theme.u
                                clip: true
                                Image {
                                    anchors.centerIn: parent
                                    width: pixBox.index === 0 ? parent.width : implicitWidth
                                    height: pixBox.index === 0 ? parent.height : implicitHeight
                                    source: pixelGroup.shownFile ? "file://" + Wallpapers.display(pixelGroup.shownFile) : ""
                                    fillMode: pixBox.index === 0 ? Image.PreserveAspectCrop : Image.Pad
                                    asynchronous: true
                                    smooth: false
                                }
                            }
                            PxText {
                                x: Theme.u * 3
                                y: Theme.u * 2
                                kind: "tiny"
                                color: "#ffffff"
                                style: Text.Outline
                                styleColor: "#000000"
                                text: pixBox.index === 0 ? I18n.t("целиком", "whole") : I18n.t("как на экране", "as on the screen")
                            }
                        }
                    }
                }
            }
        }
        CatCustom {
            present: Config.wallpaper.pixel
            label: I18n.t("На этой картинке", "In this picture")
            hint: pixelGroup.picked.replace(Config.home, "~")
            CatBox {
                PxText {
                    width: Math.min(Theme.u * 170, implicitWidth)
                    wrapMode: Text.Wrap
                    text: pixelGroup.said
                }
            }
        }
        CatChoice {
            present: Config.wallpaper.pixel
            label: I18n.t("Пиксели обоев", "Wallpaper pixels")
            hint: I18n.t("Насколько крупные пиксели у картинки. 4 — как у обоев релизов.", "How big the picture's pixels are. 4 matches the release wallpapers.")
            model: [2, 3, 4, 5, 6, 8, 10, 12].map(v => ({
                        "label": String(v),
                        "value": v
                    }))
            currentValue: Config.wallpaper.pixelSize
            onActivated: v => Config.wallpaper.pixelSize = v
        }
        CatChoice {
            present: Config.wallpaper.pixel
            label: I18n.t("Цветов", "Colours")
            hint: I18n.t("палитра собирается из цветов самой картинки; меньше — плакатнее", "the palette is made of the picture's own colours; fewer looks more like a poster")
            model: [8, 12, 16, 24, 32, 48, 64].map(v => ({
                        "label": String(v),
                        "value": v
                    }))
            currentValue: Config.wallpaper.pixelColors
            onActivated: v => Config.wallpaper.pixelColors = v
        }
        CatSlider {
            present: Config.wallpaper.pixel
            label: I18n.t("Дизеринг", "Dither")
            hint: I18n.t("Шахматка между цветами на гладких местах. 0 — ровные пятна цвета.", "A checker between colours on smooth areas. 0: flat patches.")
            from: 0
            to: 100
            stepSize: 10
            value: Config.wallpaper.pixelDither
            suffix: " %"
            onReleased: v => Config.wallpaper.pixelDither = Math.round(v)
        }
    }
    CatGroup {
        name: "variants"
        title: I18n.t("Варианты обоев", "Wallpaper variants")
        icon: "layers"
        CatToggle {
            label: I18n.t("Подбирать под тему и экран", "Fit the theme and the screen")
            hint: I18n.t("Варианты одной картинки — днём дневной, ночью ночной. Пометь в имени: «озеро-ночь.png».", "Variants of a picture: day by day, night at night. Mark it in the name: lake-night.png.")
            checked: Config.wallpaper.variants !== false
            onToggled: c => Config.wallpaper.variants = c
        }
        CatNote {
            present: Wallpapers.copiesHidden > 0
            dim: true
            text: I18n.t("Одинаковые картинки показаны один раз: копий спрятано — ", "The same picture is shown once: copies left out — ") + Wallpapers.copiesHidden + I18n.t(". Файлы на месте, из списка убраны только повторы.", ". The files stay where they are, only the repeats are off the list.")
        }
    }
    CatGroup {
        name: "transition"
        title: I18n.t("Переход", "Transition")
        icon: "sparkle"
        CatNote {
            text: I18n.t("Играет только когда меняешь картинку. При переключении столов обои меняются мгновенно.", "Runs when the image changes. Workspace wallpapers otherwise switch instantly.")
            dim: true
        }
        CatChoice {
            id: fxRow
            preview: "WallpaperFx"
            label: I18n.t("Эффект", "Effect")
            hint: {
                const s = Wallpapers.transitions.find(x => x.id === Config.wallpaper.transition);
                return s ? s.hint : Config.wallpaper.transition === "random" ? I18n.t("каждый раз другой", "a different one every time") : I18n.t("картинка меняется сразу", "The picture changes at once");
            }
            combo: true
            model: Wallpapers.transitions.map(s => ({
                        "label": s.label,
                        "value": s.id
                    })).concat([
                    {
                        "label": I18n.t("Случайный", "Random"),
                        "value": "random"
                    },
                    {
                        "label": I18n.t("Нет", "None"),
                        "value": "none"
                    }
                ])
            currentValue: Config.wallpaper.transition
            onActivated: v => {
                Config.wallpaper.transition = v;
                const s = Wallpapers.transitions.find(x => x.id === v);
                fxRow.show(v, s ? s.label : v === "random" ? I18n.t("случайный", "random") : I18n.t("без перехода", "none"));
            }
        }
        CatChoice {
            present: Config.wallpaper.transition === "verdict" || Config.wallpaper.transition === "random"
            label: I18n.t("Слово «Вердикта»", "The verdict's word")
            hint: I18n.t("«Авто» — DESCEND в ад, ASCEND обратно; без слова — пиксельный нимб. Своё слово — verdictTitle в settings.json", "Auto: DESCEND into hell, ASCEND back; no word: a pixel halo. A word of your own: verdictTitle in settings.json")
            model: [
                {
                    "label": I18n.t("Авто", "Auto"),
                    "value": "auto"
                },
                {
                    "label": I18n.t("Без слова", "No word"),
                    "value": "off"
                }
            ]
            currentValue: Config.wallpaper.verdictTitle === "off" ? "off" : "auto"
            onActivated: v => Config.wallpaper.verdictTitle = v
        }
        CatSlider {
            label: I18n.t("Длительность", "Duration")
            from: 200
            to: 2000
            stepSize: 50
            value: Config.wallpaper.duration
            suffix: I18n.t(" мс", " ms")
            onMoved: v => Config.wallpaper.duration = v
        }
        CatSlider {
            label: I18n.t("Крупность мозаики", "Mosaic size")
            hint: I18n.t("Насколько крупные квадраты в переходе мозаикой.", "How big the squares are in the mosaic transition.")
            from: 8
            to: 128
            stepSize: 8
            value: Config.wallpaper.maxBlock
            suffix: " px"
            onMoved: v => Config.wallpaper.maxBlock = v
        }
    }
    // the release's name on the desktop (widgets/ReleaseMark)
    CatGroup {
        name: "release-mark"
        title: I18n.t("Надпись релиза", "Release name")
        icon: "sparkle"
        present: !!Updates.release
        CatToggle {
            label: I18n.t("Показывать на рабочем столе", "Show on the desktop")
            hint: Updates.release ? "angelOS " + Updates.release.number + (Updates.release.codename ? " · " + Updates.release.codename : "") + I18n.t(" — мелко и прозрачно, в свободном углу", ": small and see-through, in a free corner") : ""
            checked: Config.wallpaper.releaseMark
            onToggled: c => Config.wallpaper.releaseMark = c
        }
        CatChoice {
            present: Config.wallpaper.releaseMark
            label: I18n.t("Где", "Where")
            hint: I18n.t("«Само» — угол, который не заняли виджеты", "Auto: a corner no widget covers")
            model: [["auto", "Само", "Auto"], ["top-left", "↖", "↖"], ["top-right", "↗", "↗"], ["bottom-left", "↙", "↙"], ["bottom-right", "↘", "↘"]].map(c => ({
                        "label": I18n.t(c[1], c[2]),
                        "value": c[0]
                    }))
            currentValue: Config.wallpaper.releaseMarkCorner
            onActivated: v => Config.wallpaper.releaseMarkCorner = v
        }
        CatSlider {
            present: Config.wallpaper.releaseMark
            label: I18n.t("Прозрачность", "Opacity")
            from: 10
            to: 80
            stepSize: 5
            value: Config.wallpaper.releaseMarkOpacity
            suffix: " %"
            onMoved: v => Config.wallpaper.releaseMarkOpacity = v
        }
    }
    // layered scenes (widgets/SceneWall): what stands behind their nearer layers
    CatGroup {
        id: sceneGroup
        name: "scene-depth"
        title: I18n.t("Надпись в сцене", "The text in the scene")
        icon: "image"
        // the scene on this screen: the picks below are its own (its release's)
        readonly property string here: Wallpapers.sceneOf(Wallpapers.resolve(page.output, page.wsIdx))
        function value(key) {
            return Wallpapers.own(here, key);
        }
        function pick(key, v) {
            Wallpapers.setOwn(here, key, v);
        }
        present: here !== ""
        CatNote {
            dim: true
            text: I18n.t("Только для этих обоев: " + Wallpapers.wallName(sceneGroup.here) + ". У других обоев свои.", "For this wallpaper only: " + Wallpapers.wallName(sceneGroup.here) + ". Other wallpapers keep their own.")
        }
        CatChoice {
            label: I18n.t("За листвой", "Behind the leaves")
            hint: I18n.t("Крупно в глубине сцены: ближние дома и листва закрывают надпись", "Big, deep in the scene: the nearer houses and leaves stand in front of it")
            model: [["clock", "Часы", "Clock"], ["release", "Релиз", "Release"], ["", "Ничего", "Nothing"]].map(c => ({
                        "label": I18n.t(c[1], c[2]),
                        "value": c[0]
                    }))
            currentValue: sceneGroup.value("sceneDepth")
            onActivated: v => sceneGroup.pick("sceneDepth", v)
        }
        CatChoice {
            present: sceneGroup.value("sceneDepth") !== ""
            label: I18n.t("Стиль", "Look")
            hint: I18n.t("Цвета сами — из палитры сцены, акцента темы и того, что за надписью", "The colours pick themselves: the scene's palette, the theme's accent and what is behind the text")
            model: [["neon", "Неон", "Neon"], ["outline", "Наклейка", "Sticker"], ["chrome", "Хром", "Chrome"], ["cutout", "Вызов", "Calling card"], ["lcd", "Нокиа", "Nokia"], ["aqua", "Пузырь", "Aqua"]].map(c => ({
                        "label": I18n.t(c[1], c[2]),
                        "value": c[0]
                    }))
            currentValue: sceneGroup.value("sceneDepthStyle")
            onActivated: v => sceneGroup.pick("sceneDepthStyle", v)
        }
        CatToggle {
            present: sceneGroup.value("sceneDepth") !== ""
            label: I18n.t("Текстура", "Texture")
            hint: I18n.t("У каждого стиля своя: сцена в хроме, печать на плашках вызова, блик наклейки, сетка экрана Нокиа, блик пузыря", "Each look has its own: the scene in the chrome, the print on the calling card, the sticker's gloss, the Nokia screen's grid, the bubble's gloss")
            checked: sceneGroup.value("sceneDepthTexture")
            onToggled: c => sceneGroup.pick("sceneDepthTexture", c)
        }
    }
    // a layered scene with a night of its own (scripts/scene-night.py): by the clock or always one
    CatGroup {
        id: timeGroup
        name: "scene-time"
        title: I18n.t("Время суток", "Time of day")
        icon: "image"
        readonly property string here: Wallpapers.resolve(page.output, page.wsIdx)
        present: Wallpapers.nightOf(here) !== ""
        CatChoice {
            label: I18n.t("День и ночь", "Day and night")
            hint: I18n.t("«По часам»: в 21:00 двор начинает темнеть, к 8 утра снова день", "By the clock: the yard starts to darken at 21:00, it is day again by 8 in the morning")
            model: [["auto", "По часам", "By the clock"], ["day", "Всегда день", "Always day"], ["night", "Всегда ночь", "Always night"]].map(c => ({
                        "label": I18n.t(c[1], c[2]),
                        "value": c[0]
                    }))
            currentValue: Wallpapers.own(timeGroup.here, "sceneTime")
            onActivated: v => Wallpapers.setOwn(timeGroup.here, "sceneTime", v)
        }
    }
    // a layered scene's sounds (services/SceneSound): its air and its night's event, and how far
    // the air gives way to music; a video or a game silences the air
    CatGroup {
        id: soundGroup
        name: "scene-sounds"
        title: I18n.t("Звуки обоев", "Wallpaper sounds")
        icon: "volume"
        readonly property string here: Wallpapers.resolve(page.output, page.wsIdx)
        present: Wallpapers.sceneOf(Wallpapers.origin(here)) !== ""
        CatToggle {
            label: I18n.t("Звуки обоев", "Wallpaper sounds")
            hint: I18n.t("у этих обоев (у релиза — у всех его обоев)", "For this wallpaper (a release's: all of its wallpapers)")
            checked: Wallpapers.own(soundGroup.here, "sceneSounds")
            onToggled: c => Wallpapers.setOwn(soundGroup.here, "sceneSounds", c)
        }
        CatSlider {
            present: Wallpapers.own(soundGroup.here, "sceneSounds")
            label: I18n.t("Воздух", "Air")
            hint: I18n.t("сверчки ночью, птицы днём, листва — как дует ветер", "Crickets at night, birds by day, the leaves as the wind blows")
            from: 0
            to: 100
            stepSize: 5
            suffix: " %"
            value: Wallpapers.own(soundGroup.here, "sceneSoundAir")
            onMoved: v => Wallpapers.setOwn(soundGroup.here, "sceneSoundAir", Math.round(v))
        }
        CatSlider {
            present: Wallpapers.own(soundGroup.here, "sceneSounds") && Wallpapers.nightOf(soundGroup.here) !== ""
            label: I18n.t("События", "Events")
            hint: I18n.t("то, что случается ночью, и всё до и после — звучит поверх музыки и окон", "What happens at night, and all before and after it — heard over music and windows")
            from: 0
            to: 100
            stepSize: 5
            suffix: " %"
            value: Wallpapers.own(soundGroup.here, "sceneSoundEvent")
            onMoved: v => Wallpapers.setOwn(soundGroup.here, "sceneSoundEvent", Math.round(v))
        }
        CatSlider {
            present: Wallpapers.own(soundGroup.here, "sceneSounds")
            label: I18n.t("Когда звучит программа", "While a program sounds")
            hint: I18n.t("сколько воздуха остаётся, пока звучит музыка, звонок, браузер или игра в окне. Открытые окна не важны. Видео, полный экран и редактор звука — воздух молчит", "How much air stays while music, a call, a browser or a windowed game sounds. Open windows don't matter. A video, fullscreen or a sound editor — the air falls silent")
            from: 0
            to: 100
            stepSize: 5
            suffix: " %"
            value: Config.wallpaper.sceneDuck
            onMoved: v => Config.wallpaper.sceneDuck = Math.round(v)
        }
        CatLink {
            label: I18n.t("Под музыку", "With the music")
            hint: I18n.t("волна, помехи, края — в «Музыке и ритме»", "The wave, the glitches, the edges — in Music and rhythm")
            page: "rhythm"
            group: "scene-rhythm"
        }
    }
    // a layered scene with the music (services/Bass → widgets/SceneWall) — shown on the Music
    // and rhythm page (tree.json "rhythm"); each wallpaper keeps its own (Wallpapers.own)
    CatGroup {
        id: rhythmGroup
        name: "scene-rhythm"
        title: I18n.t("Обои", "Wallpaper")
        icon: "image"
        readonly property string here: Wallpapers.resolve(page.output, page.wsIdx)
        present: Wallpapers.sceneOf(Wallpapers.origin(here)) !== ""
        CatToggle {
            label: I18n.t("Волна под бас", "A wave on the bass")
            hint: I18n.t("Под музыку от каждого удара из старого телевизора по картинке и виджетам расходится волна — первые удары трека ярче, чем громче играет, тем сильнее. Под видео и ночью во время события — нет", "With music each kick sends a wave out of the old TV through the picture and the widgets, a song's first kicks brighter, the louder it plays, the stronger. Not under videos or through the night's event")
            checked: Wallpapers.own(rhythmGroup.here, "sceneBass")
            onToggled: c => Wallpapers.setOwn(rhythmGroup.here, "sceneBass", c)
        }
        CatToggle {
            label: I18n.t("Помехи в телевизоре под малый барабан", "The TV glitches on the snare")
            hint: I18n.t("на каждый малый барабан или хлопок телевизор на миг теряет сигнал: строки срываются, по экрану бегут помехи", "Each snare or clap knocks the TV off its signal for a moment: the rows tear, interference rolls down the screen")
            checked: Wallpapers.own(rhythmGroup.here, "sceneSnare")
            onToggled: c => Wallpapers.setOwn(rhythmGroup.here, "sceneSnare", c)
        }
        CatToggle {
            label: I18n.t("Строки в телевизоре под тарелки", "TV scanlines on the hi-hats")
            hint: I18n.t("на хэты и тарелки по экрану телевизора пробегает светлая строка развёртки", "On the hi-hats and cymbals a light scanline runs across the TV's screen")
            checked: Wallpapers.own(rhythmGroup.here, "sceneHats")
            onToggled: c => Wallpapers.setOwn(rhythmGroup.here, "sceneHats", c)
        }
        CatToggle {
            label: I18n.t("Края экрана расслаиваются под малый барабан", "The screen's edges split on the snare")
            hint: I18n.t("на каждый малый барабан или хлопок по краям картинки и виджетов на миг расходятся красный и синий и пространство гнётся, как в линзе; середина остаётся чистой", "Each snare or clap parts red from blue for a moment at the edges of the picture and the widgets and bends the space like a lens; the middle stays clean")
            checked: Wallpapers.own(rhythmGroup.here, "sceneEdges")
            onToggled: c => Wallpapers.setOwn(rhythmGroup.here, "sceneEdges", c)
        }
        CatToggle {
            label: I18n.t("Края экрана дышат под бас", "The screen's edges breathe with the bass")
            hint: I18n.t("пока играет бас, картинка и виджеты у краёв чуть раздуваются, как в линзе, и слегка расходятся по цветам; середина стоит на месте", "While the bass plays, the picture and the widgets swell a little at the edges, as through a lens, and part slightly by colour; the middle stays put")
            checked: Wallpapers.own(rhythmGroup.here, "sceneBreath")
            onToggled: c => Wallpapers.setOwn(rhythmGroup.here, "sceneBreath", c)
        }
        CatToggle {
            label: I18n.t("Реакция из редактора обоев", "Reactions from the wallpaper editor")
            hint: I18n.t("зоны и волны, настроенные в редакторе обоев, двигаются под музыку", "The zones and waves set up in the wallpaper editor move with the music")
            checked: Wallpapers.own(rhythmGroup.here, "sceneMods")
            onToggled: c => Wallpapers.setOwn(rhythmGroup.here, "sceneMods", c)
        }
        CatSlider {
            label: I18n.t("Сила реакции", "Reaction strength")
            present: Wallpapers.own(rhythmGroup.here, "sceneMods")
            from: 0
            to: 100
            stepSize: 5
            suffix: " %"
            value: Wallpapers.own(rhythmGroup.here, "sceneModsGain")
            onMoved: v => Wallpapers.setOwn(rhythmGroup.here, "sceneModsGain", Math.round(v))
        }
        CatLink {
            label: I18n.t("Зоны и волны настраиваются в редакторе обоев", "The zones and waves are set up in the wallpaper editor")
            page: "wallpaper"
            group: "editor"
        }
    }
    // windows behind a layered scene's nearer things (services/SceneBehind; angel-niri only)
    CatGroup {
        id: behindGroup
        name: "scene-behind"
        title: I18n.t("Окна за сценой", "Windows behind the scene")
        icon: "image"
        // the apps of the windows open now that are not in the list
        readonly property var candidates: {
            const seen = {};
            return Niri.windows.filter(w => {
                const id = w.app_id || "";
                if (!id || id === "org.quickshell" || SceneBehind.entryFor(id) || seen[id])
                    return false;
                seen[id] = true;
                return true;
            }).map(w => w.app_id);
        }
        present: SceneBehind.on
        CatNote {
            dim: true
            text: I18n.t("Плавающие окна этих программ стоят в сцене: ближние предметы их закрывают. Наведи мышь — выйдут вперёд.", "These apps' floating windows sit in the scene behind near objects. Hover one to bring it forward.")
        }
        CatRepeat {
            model: SceneBehind.apps
            delegate: Component {
                CatCustom {
                    id: behindApp
                    required property var modelData
                    label: AppMenu.prettyName(modelData.id)
                    hint: modelData.id
                    CatBox {
                        Flow {
                            id: behindFlow
                            width: parent.width
                            spacing: Theme.u * 3
                            Row {
                                spacing: Theme.u * 3
                                AppIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    appId: behindApp.modelData.id
                                    size: Theme.u * 8
                                }
                                // a click steps to the next depth, as a widget's menu → Depth does
                                PxButton {
                                    compact: true
                                    icon: "image"
                                    // beside the icon, at most the row: a long depth elides
                                    maxWidth: behindFlow.width - Theme.u * 11
                                    text: SceneBehind.depthLabel(behindApp.modelData.id)
                                    onClicked: SceneBehind.setDepth(behindApp.modelData.id, SceneBehind.nextDepth(behindApp.modelData.id))
                                }
                            }
                            PxButton {
                                compact: true
                                icon: "trash"
                                text: I18n.t("Убрать", "Remove")
                                onClicked: SceneBehind.remove(behindApp.modelData.id)
                            }
                        }
                    }
                }
            }
        }
        CatCustom {
            present: behindGroup.candidates.length > 0
            label: I18n.t("Открыто сейчас", "Open right now")
            hint: I18n.t("нажми на программу, чтобы её окна стояли в сцене", "Pick an app to stand its windows in the scene")
            CatBox {
                Flow {
                    width: parent.width
                    spacing: Theme.u * 2
                    Repeater {
                        model: behindGroup.candidates
                        PxButton {
                            required property string modelData
                            compact: true
                            icon: "plus"
                            text: AppMenu.prettyName(modelData)
                            onClicked: SceneBehind.add(modelData)
                        }
                    }
                }
            }
        }
        CatCustom {
            label: I18n.t("Другая программа", "Another app")
            hint: I18n.t("если её нет среди открытых: имя программы, как его знает система", "If it isn't open: the app's name as the system knows it")
            CatBox {
                Flow {
                    width: parent.width
                    spacing: Theme.u * 3
                    PxField {
                        id: behindId
                        width: Math.min(Theme.u * 60, parent.width)
                        placeholder: "spotify"
                        kind: "mono"
                        input.onAccepted: behindAdd.clicked()
                    }
                    PxButton {
                        id: behindAdd
                        compact: true
                        icon: "plus"
                        text: I18n.t("Добавить", "Add")
                        onClicked: {
                            SceneBehind.add(behindId.text);
                            behindId.text = "";
                        }
                    }
                }
            }
        }
    }
}
