// The settings once in LockPage.qml (converted 23.10.2026 into the catalog, modules/settings/kit);
// from now on this file is where these settings live.
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import qs.services
import qs.widgets
import qs.modules.idle
import qs.modules.settings.kit

CatPage {
    id: lockPage
    // the stream's options belong to the NGO look only
    readonly property bool ngo: Config.lock.style !== "heaven" && Config.lock.style !== "2004"
    heading: I18n.t("Блокировка и заставка", "Lock and idle screen")
    subtitle: I18n.t("Экран блокировки и заставка, когда ты отошёл. Любая клавиша возвращает стол.", "The lock screen and the idle screen. Any key brings the desktop back.")
    CatGroup {
        name: "lock-screen"
        title: I18n.t("Экран блокировки", "Lock screen")
        icon: "lock"
        CatChoice {
            id: lookRow
            label: I18n.t("Облик", "Look")
            hint: I18n.t("Стрим — замок как пиксельная трансляция; Небеса — врата над облаками; 2004 — игра на паузе.", "Stream: a pixel broadcast. Heaven: a gate above the clouds. 2004: a game on pause.")
            preview: "LockScreen"
            model: [
                {
                    "label": I18n.t("Стрим", "Stream"),
                    "value": "ngo"
                },
                {
                    "label": I18n.t("Небеса", "Heaven"),
                    "value": "heaven"
                },
                {
                    "label": "2004",
                    "value": "2004"
                }
            ]
            currentValue: Config.lock.style === "heaven" || Config.lock.style === "2004" ? Config.lock.style : "ngo"
            onActivated: v => {
                Config.lock.style = v;
                lookRow.show(v === "heaven" ? "heaven" : "stream", v === "heaven" ? I18n.t("небеса", "heaven") : I18n.t("стрим", "stream"));
            }
        }
        CatChoice {
            present: Quickshell.screens.length > 1
            label: I18n.t("Где вводить пароль", "Where the password goes")
            hint: I18n.t("«На главном» — всегда на главном экране; «Где фокус» — там, где мышь.", "Main screen: always on the main screen. Focus: where the pointer is.")
            model: [
                {
                    "label": I18n.t("На главном", "Main screen"),
                    "value": "main"
                },
                {
                    "label": I18n.t("Где фокус", "Focus"),
                    "value": "focus"
                }
            ]
            currentValue: Config.lock.passwordOn === "focus" ? "focus" : "main"
            onActivated: v => Config.lock.passwordOn = v
        }
        CatChoice {
            label: I18n.t("Размер окна входа", "Login window size")
            hint: I18n.t("крупнее остальной оболочки; пиксели остаются целыми", "bigger than the rest of the shell; the pixels stay whole")
            model: [1, 1.5, 2].map(v => ({
                        "label": "×" + v,
                        "value": v
                    }))
            currentValue: Config.lock.size
            onActivated: v => Config.lock.size = v
        }
        CatChoice {
            id: fxRow
            label: I18n.t("Разблокировка", "Unlock")
            hint: I18n.t("как экран блокировки уходит с рабочего стола: «Авто» — сердце у NGO, врата у Небес, пиксели у 2004", "how the lock leaves the desktop: Auto is the heart for NGO, the gate for Heaven, pixels for 2004")
            preview: "LockScreen"
            combo: true
            model: [
                {
                    "label": I18n.t("Авто (по облику)", "Auto (the look's own)"),
                    "value": "auto"
                },
                {
                    "label": I18n.t("Сердце", "Heart"),
                    "value": "heart"
                },
                {
                    "label": I18n.t("Пиксели", "Pixels"),
                    "value": "pixels"
                },
                {
                    "label": I18n.t("«Стрим окончен» (ТВ)", "“Stream ended” (TV)"),
                    "value": "crt"
                },
                {
                    "label": I18n.t("Небесные врата", "Heaven's gate"),
                    "value": "gate"
                },
                {
                    "label": I18n.t("Глитч", "Glitch"),
                    "value": "glitch"
                },
                {
                    "label": I18n.t("Без анимации", "None"),
                    "value": "none"
                }
            ]
            currentValue: Config.lock.unlockFx
            onActivated: v => {
                Config.lock.unlockFx = v;
                const fx = v === "auto" ? (Config.lock.style === "heaven" ? "gate" : Config.lock.style === "2004" ? "pixels" : "heart") : v;
                if (fx !== "none")
                    fxRow.show("fx:" + fx, I18n.t("разблокировка", "unlock"));
            }
        }
        CatToggle {
            id: pixelRow
            label: I18n.t("Пикселизовать обои", "Pixelate the wallpaper")
            preview: "LockScreen"
            checked: Config.lock.pixelate
            onToggled: c => {
                Config.lock.pixelate = c;
                if (c)
                    pixelRow.show("pixelate", I18n.t("пиксели", "pixels"));
            }
        }
        CatButton {
            text: I18n.t("Предпросмотр", "Preview")
            icon: "sparkle"
            onClicked: {
                lockPage.nav.settingsOpen = false;
                Shell.lockPreview = true;
            }
            CatButton {
                text: I18n.t("Показать вход", "Show the unlock")
                icon: "heart"
                onClicked: {
                    lockPage.nav.settingsOpen = false;
                    Shell.lockPreviewDemo = "angel";
                    Shell.lockPreview = true;
                }
            }
            CatButton {
                text: I18n.t("Заблокировать", "Lock now")
                icon: "lock"
                onClicked: Shell.lock()
            }
        }
        CatNote {
            dim: true
            text: I18n.t("В предпросмотре пароль не проверяется: пустой Enter показывает ошибку, любой текст — вход. Esc закрывает.", "The preview never checks a password: an empty Enter shows the mistake, any text the unlock. Esc closes it.")
        }
    }
    CatGroup {
        // services/Awake: a Wayland idle inhibitor — niri then never counts the system idle
        name: "awake"
        title: I18n.t("Не засыпать", "Stay awake")
        icon: "coffee"
        CatToggle {
            label: I18n.t("Не засыпать сейчас", "Stay awake now")
            hint: Awake.active ? I18n.t("сейчас не засыпает: ", "awake now: ") + Awake.reasonText : I18n.t("ни заставки, ни блокировки, ни сна, пока включено; после перезапуска оболочки выключено", "No idle screen, lock or sleep while on; off again after a shell restart")
            checked: Awake.manual
            onToggled: c => Awake.set(c ? "on" : "off")
        }
        CatToggle {
            label: I18n.t("Во время стрима", "While streaming")
            hint: I18n.t("пока включён стрим-режим (сам по OBS или вручную)", "While stream mode is on (by OBS or by hand)")
            checked: Config.idle.awakeStream
            onToggled: c => Config.idle.awakeStream = c
        }
        CatToggle {
            label: I18n.t("Когда окно на весь экран", "While a window is full-screen")
            hint: I18n.t("видео, игра — любое окно размером с монитор на видимом столе", "A video, a game — any window as big as its monitor on a visible workspace")
            checked: Config.idle.awakeFullscreen
            onToggled: c => Config.idle.awakeFullscreen = c
        }
    }
    CatGroup {
        name: "lock-details"
        title: I18n.t("Детали блокировки", "Lock screen details")
        icon: "sparkle"
        CatToggle {
            id: heartsRow
            label: I18n.t("Летающие сердечки", "Floating hearts")
            hint: I18n.t("Сердечки плывут по экрану блокировки.", "Hearts drift across the lock screen.")
            preview: "LockScreen"
            checked: Config.lock.hearts
            onToggled: c => {
                Config.lock.hearts = c;
                if (c)
                    heartsRow.show("hearts", I18n.t("сердечки", "hearts"));
            }
        }
        CatToggle {
            id: reactRow
            label: I18n.t("Реакции на ввод", "Typing reactions")
            hint: I18n.t("сердечко на каждый символ, разбитое сердце при ошибке, фейерверк при входе", "A heart per character, a broken heart on a mistake, a burst on unlock")
            preview: "LockScreen"
            checked: Config.lock.reactions
            onToggled: c => {
                Config.lock.reactions = c;
                if (c)
                    reactRow.show("reactions", I18n.t("реакции", "reactions"));
            }
        }
        CatToggle {
            id: indRow
            label: I18n.t("Индикаторы", "Indicators")
            hint: I18n.t("Caps Lock, раскладка, заряд, сколько заблокировано, новые уведомления (только число)", "Caps Lock, layout, battery, time locked, new notifications (count only)")
            preview: "LockScreen"
            checked: Config.lock.indicators
            onToggled: c => {
                Config.lock.indicators = c;
                if (c)
                    indRow.show("indicators", I18n.t("индикаторы", "indicators"));
            }
        }
        CatToggle {
            label: I18n.t("Уведомления", "Notifications")
            hint: I18n.t("что пришло, пока экран заблокирован: приложение и от кого, стопкой справа. Клик — откроется после входа, смахнуть — убрать", "what came while locked: the app and who, a stack on the right. Click: opens once unlocked; swipe: gone")
            preview: "LockScreen"
            checked: Config.lock.notifs
            onToggled: c => Config.lock.notifs = c
        }
        CatToggle {
            visible: Config.lock.notifs
            label: I18n.t("Текст уведомлений", "Notification text")
            hint: I18n.t("показывать и сам текст. Его увидит любой у компьютера; в эфире и при записи OBS он скрыт всегда", "show the text too. Anyone at the computer sees it; on air or while OBS records it is always hidden")
            checked: Config.lock.notifsText
            onToggled: c => Config.lock.notifsText = c
        }
        CatToggle {
            label: I18n.t("Логотип", "Logo")
            hint: I18n.t("логотип angelOS над часами (какой — «Пуск» → «Кнопка «Пуск» и логотип»)", "the angelOS logo above the clock (pick one in Start → The Start button and the logo)")
            checked: Config.lock.logo
            onToggled: c => Config.lock.logo = c
        }
    }
    CatGroup {
        name: "lock-stream"
        title: I18n.t("Эфир на блокировке", "Stream on the lock screen")
        icon: "camera"
        CatToggle {
            id: streamRow
            present: lockPage.ngo
            label: I18n.t("NGO-стрим", "NGO stream")
            hint: I18n.t("Чат замка выдумывает сообщения про твой день. Всё на этом компьютере, никуда не уходит.", "The lock's chat makes up messages about your day. All on this computer, nothing leaves it.").arg(LockStream.days)
            preview: "LockScreen"
            checked: Config.lock.stream
            onToggled: c => {
                Config.lock.stream = c;
                if (c)
                    streamRow.show("stream", "LIVE");
            }
        }
        CatField {
            present: Config.lock.stream && lockPage.ngo
            label: I18n.t("Название «стрима»", "Stream title")
            hint: I18n.t("Подпись над «эфиром» на экране блокировки.", "The caption over the lock screen's «stream».")
            text: Config.lock.streamTitle
            placeholder: I18n.t("ангел ушёл на перерыв ♡ скоро вернусь", "angel is on a break ♡ be right back")
            onEdited: Config.lock.streamTitle = text
        }
        CatToggle {
            present: Config.lock.stream && lockPage.ngo
            label: I18n.t("Повтор эфира", "Replay")
            hint: I18n.t("Через время сзади идёт случайное видео с компьютера — без звука и сильно размыто.", "After a while a random video plays behind — silent and heavily blurred.")
            checked: Config.lock.replay
            onToggled: c => Config.lock.replay = c
        }
        CatSpin {
            present: Config.lock.stream && Config.lock.replay && lockPage.ngo
            label: I18n.t("Повтор через", "Replay after")
            hint: I18n.t("Через сколько после блокировки пойдёт размытый повтор видео.", "How long after locking the blurred video replay starts.")
            from: 10
            to: 600
            stepSize: 10
            value: Config.lock.replayDelay
            suffix: I18n.t(" с", " s")
            onMoved: v => Config.lock.replayDelay = v
        }
        CatField {
            present: Config.lock.stream && Config.lock.replay && lockPage.ngo
            label: I18n.t("Папка с видео", "Video folder")
            hint: I18n.t("пусто — ~/Videos (записи экрана, клипы); берутся и вложенные папки", "empty: ~/Videos (screen recordings, clips); folders inside count too")
            text: Config.lock.replayDir
            placeholder: "~/Videos"
            onEdited: Config.lock.replayDir = text
        }
        CatToggle {
            present: lockPage.ngo && Config.lock.stream
            label: I18n.t("Вебка с ангелом", "Webcam with the angel")
            hint: I18n.t("спит, пока тебя нет, просыпается от клавиш, закрывает глаза на пароле, плачет при ошибке", "sleeps while you are away, wakes at a key, shuts her eyes on the password, cries at a mistake")
            checked: Config.lock.streamCam
            onToggled: c => Config.lock.streamCam = c
        }
        CatToggle {
            present: lockPage.ngo && Config.lock.stream
            label: I18n.t("Шкалы как в NGO", "NGO stats")
            hint: I18n.t("подписчики, стресс (нагрузка процессора и аптайм), привязанность (дни с angelOS), тьма (ночь и ошибки)", "followers, stress (CPU load and uptime), affection (days with angelOS), darkness (night and mistakes)")
            checked: Config.lock.streamMeters
            onToggled: c => Config.lock.streamMeters = c
        }
        CatToggle {
            present: lockPage.ngo && Config.lock.stream
            label: I18n.t("Опросы и алерты", "Polls and alerts")
            hint: I18n.t("опрос в чате, донаты, рейды, подписки, рубежи зрителей", "a poll in the chat, donations, raids, follows, viewer milestones")
            checked: Config.lock.streamAlerts
            onToggled: c => Config.lock.streamAlerts = c
        }
        CatToggle {
            present: lockPage.ngo && Config.lock.stream
            label: I18n.t("Клипы и хайлайты", "Clips and highlights")
            hint: I18n.t("ошибки становятся клипами, при входе — короткие хайлайты стрима (клик или клавиша пропускают)", "mistakes become clips, the unlock shows the stream\u2019s highlights (a click or a key skips)")
            checked: Config.lock.highlights
            onToggled: c => Config.lock.highlights = c
        }
    }
    CatGroup {
        name: "lock-rewards"
        title: I18n.t("Награды при входе", "Rewards at login")
        icon: "star"
        CatToggle {
            present: Config.lock.style === "heaven"
            label: I18n.t("Ангел у врат", "The angel by the gate")
            hint: I18n.t("дремлет, просыпается, не подглядывает пароль, грустит при ошибке, радуется входу", "dozes, wakes up, never peeks at the password, is sad at a mistake, cheers at the unlock")
            checked: Config.lock.heavenAngel
            onToggled: c => Config.lock.heavenAngel = c
        }
        CatToggle {
            label: I18n.t("Крутка при входе", "A wish at the unlock")
            hint: I18n.t("Первый вход за день — бесплатная молитва за звёзды. Клик или клавиша пропускают.", "The first unlock of a day prays for free. A click or a key skips it.")
            checked: Config.lock.wish
            onToggled: c => Config.lock.wish = c
        }
        CatToggle {
            present: Config.lock.wish
            label: I18n.t("Платные крутки при входе", "Paid wishes at the unlock")
            hint: I18n.t("после бесплатной — каждый вход тратит 160 ✦, пока хватает звёзд", "past the free one, every unlock spends 160 ✦ while the stars last")
            checked: Config.lock.wishPaid
            onToggled: c => Config.lock.wishPaid = c
        }
        CatToggle {
            label: I18n.t("Награда за вход", "Daily login reward")
            hint: I18n.t("звёзды ✦ при первом входе за день, цикл на 7 дней, серия дней — в обоих обликах", "stars ✦ with the first unlock of a day, a 7-day cycle, a streak — in both looks")
            checked: Config.lock.dailyReward
            onToggled: c => Config.lock.dailyReward = c
        }
        CatToggle {
            present: Config.lock.style === "heaven"
            label: I18n.t("Доска объявлений", "Notice board")
            hint: I18n.t("обновления angelOS, кто писал, пока тебя не было, музыка, достижения, время за компьютером", "angelOS updates, who wrote while you were away, music, achievements, time at the computer")
            checked: Config.lock.notices
            onToggled: c => Config.lock.notices = c
        }
    }
    CatGroup {
        id: sddmGroup
        name: "login-screen"
        title: I18n.t("Экран входа", "Login screen")
        icon: "monitor"
        property var info: ({})
        property string palette: "ngo"
        property string pick: "stream"           // the look shown in the preview
        property string screenKind: "wide"
        property string log: ""
        readonly property string previewDir: (Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache") + "/angelos/sddm/preview"
        readonly property var looks: [
            {
                "id": "stream",
                "icon": "chat",
                "name": I18n.t("NGO-стрим", "NGO stream"),
                "hint": I18n.t("«скоро эфир»: пиксельные обои, сердечки вместо пароля, чат ждёт", "“starting soon”: pixel wallpaper, hearts for the password, a waiting chat")
            },
            {
                "id": "heaven",
                "icon": "sparkle",
                "name": I18n.t("Небеса", "Heaven"),
                "hint": I18n.t("золотые врата над облаками, небо по времени суток, ангел дремлет рядом", "a gold gate above the clouds, the sky of the hour, the angel dozing by it")
            },
            {
                "id": "retro",
                "icon": "monitor",
                "name": "angelOS 98",
                "hint": I18n.t("Y2K-рабочий стол: окно входа, «Пуск», ошибка как в 98-й", "a Y2K desktop: the logon dialog, Start, the error box of ’98")
            },
            {
                "id": "hell",
                "icon": "ghost",
                "name": I18n.t("Ад", "Hell"),
                "hint": I18n.t("пентаграмма, угли, договор о душе — подпись паролем", "a pentagram, embers, a contract for your soul signed with the password")
            },
            {
                "id": "quiet",
                "icon": "moon",
                "name": I18n.t("Тишина", "Quiet"),
                "hint": I18n.t("только обои, большие часы и одно тонкое поле", "just the wallpaper, a big clock and one slim field")
            }
        ]
        readonly property bool canSwitch: info.installed === true && info.user === true && info.walls === true
        Component.onCompleted: sddmStatus.running = true
        onPaletteChanged: previewBuild.start()
        Process {
            id: sddmStatus
            command: ["python3", Quickshell.shellDir + "/scripts/sddm-theme.py", "status"]
            stdout: StdioCollector {
                onStreamFinished: {
                    try {
                        sddmGroup.info = JSON.parse(text);
                        if (sddmGroup.info.look)
                            sddmGroup.pick = sddmGroup.info.look;
                        if (sddmGroup.info.palette === "system" || sddmGroup.info.palette === "ngo")
                            sddmGroup.palette = sddmGroup.info.palette;
                    } catch (e) {}
                    previewBuild.start();
                }
            }
        }
        // the theme for the preview, built like the real one (the colours, the wallpapers)
        // the theme for the preview, built like the real one (the colours, the wallpapers)
        Process {
            id: previewBuild
            property bool again: false
            function start() {
                if (running) {
                    again = true;
                    return;
                }
                command = ["python3", Quickshell.shellDir + "/scripts/sddm-theme.py", "build", "--out", sddmGroup.previewDir, "--palette", sddmGroup.palette, "--look", sddmGroup.pick, "--wallpaper", Wallpapers.loginWalls()[0] || "", "--tall", Wallpapers.loginWalls()[1] || ""];
                running = true;
            }
            onExited: code => {
                if (again) {
                    again = false;
                    start();
                    return;
                }
                if (code === 0)
                    preview.stamp++;
            }
        }
        Process {
            id: sddmInstall
            command: ["python3", Quickshell.shellDir + "/scripts/sddm-theme.py", "install", "--palette", sddmGroup.palette, "--look", sddmGroup.pick, "--wallpaper", Wallpapers.loginWalls()[0] || "", "--tall", Wallpapers.loginWalls()[1] || ""]
            stderr: StdioCollector {
                onStreamFinished: if (text.trim() !== "")
                    sddmGroup.log = text.trim().split("\n").slice(-1)[0]
            }
            onExited: code => {
                sddmGroup.log = code === 0 ? I18n.t("готово: тема входа установлена ♡", "done: the login theme is installed ♡") : sddmGroup.log || I18n.t("не вышло (пароль не введён?)", "it did not work (no password given?)");
                sddmStatus.running = true;
            }
        }
        // a look (and colours) for the installed theme: walls/theme.conf.user, no password
        // a look (and colours) for the installed theme: walls/theme.conf.user, no password
        Process {
            id: sddmLook
            command: ["python3", Quickshell.shellDir + "/scripts/sddm-theme.py", "look", sddmGroup.pick, "--palette", sddmGroup.palette]
            stdout: StdioCollector {
                onStreamFinished: {
                    let r = {};
                    try {
                        r = JSON.parse(text);
                    } catch (e) {}
                    sddmGroup.log = r.set ? I18n.t("готово: при следующем входе — «", "done: the next login shows “") + sddmGroup.looks.find(l => l.id === sddmGroup.pick).name + I18n.t("» ♡", "” ♡") : I18n.t("не вышло — обновите тему входа кнопкой рядом", "it did not work: update the login theme with the button beside it");
                    sddmStatus.running = true;
                }
            }
        }
        CatNote {
            dim: true
            text: I18n.t("Как выглядит вход в систему. Ниже — живой образец. Пароль администратора спросят только в первый раз.", "How the login screen looks, live below. The admin password is asked only the first time.")
        }
        // the looks: a card each; the one picked plays below
        CatCustom {
            wide: true
            CatBox {
                // the looks: a card each; the one picked plays below
                Flow {
                    width: parent.width
                    spacing: Theme.u * 4
                    Repeater {
                        model: sddmGroup.looks
                        Item {
                            id: card
                            required property var modelData
                            readonly property bool picked: sddmGroup.pick === modelData.id
                            readonly property bool current: sddmGroup.info.installed === true && sddmGroup.info.look === modelData.id
                            width: Math.floor((parent.width - Theme.u * 8) / 3)
                            height: cardCol.implicitHeight + Theme.u * 10
                            PxBox {
                                anchors.fill: parent
                                sunken: card.picked
                                color: card.picked ? Theme.mix(Theme.toneFor("face", parent), Theme.accent, 0.22) : cm.containsMouse ? Theme.mix(Theme.toneFor("face", parent), Theme.accent, 0.1) : Theme.toneFor("face", parent)
                                edgeColor: card.picked ? Theme.accent : Theme.toneFor("edge", parent)
                            }
                            Column {
                                id: cardCol
                                x: Theme.u * 5
                                y: Theme.u * 5
                                width: parent.width - Theme.u * 10
                                spacing: Theme.u * 2
                                Row {
                                    width: parent.width
                                    spacing: Theme.u * 3
                                    PxIcon {
                                        id: lookIcon
                                        name: card.modelData.icon
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                    PxText {
                                        // a narrow card elides the name: "· now" stays inside it
                                        width: Math.max(0, Math.min(implicitWidth, parent.width - lookIcon.width - parent.spacing - (nowMark.visible ? nowMark.width + parent.spacing : 0)))
                                        elide: Text.ElideRight
                                        text: card.modelData.name
                                        font.bold: true
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                    PxText {
                                        id: nowMark
                                        visible: card.current
                                        text: I18n.t("· сейчас", "· now")
                                        kind: "tiny"
                                        color: Theme.accent
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }
                                PxText {
                                    width: parent.width
                                    text: card.modelData.hint
                                    kind: "tiny"
                                    dim: true
                                    wrapMode: Text.Wrap
                                }
                            }
                            MouseArea {
                                id: cm
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: sddmGroup.pick = card.modelData.id
                            }
                        }
                    }
                }
            }
        }
        // the live preview and what to show on it
        CatCustom {
            wide: true
            CatBox {
                // the live preview and what to show on it
                PxBox {
                    width: parent.width
                    height: preview.height + Theme.u * 6
                    sunken: true
                    color: Theme.toneFor("sunken", parent)
                    SddmPreview {
                        id: preview
                        x: Theme.u * 3
                        y: Theme.u * 3
                        width: parent.width - Theme.u * 6
                        look: sddmGroup.pick
                        screenKind: sddmGroup.screenKind
                        themeDir: stamp > 0 ? sddmGroup.previewDir : ""
                    }
                    PxText {
                        anchors.centerIn: parent
                        visible: !preview.ready
                        text: previewBuild.running ? I18n.t("собираю предпросмотр…", "building the preview…") : I18n.t("предпросмотра нет", "no preview")
                        dim: true
                    }
                }
            }
        }
        CatCustom {
            wide: true
            CatBox {
                Row {
                    spacing: Theme.u * 4
                    PxSegmented {
                        model: [
                            {
                                "label": I18n.t("Экран", "Screen"),
                                "value": "wide"
                            },
                            {
                                "label": I18n.t("Вертикальный", "Portrait"),
                                "value": "tall"
                            },
                            {
                                "label": I18n.t("Второй экран", "Second screen"),
                                "value": "cam"
                            }
                        ]
                        currentValue: sddmGroup.screenKind
                        onActivated: v => sddmGroup.screenKind = v
                    }
                    PxButton {
                        text: I18n.t("Ошибка", "Mistake")
                        icon: "warn"
                        enabled: preview.ready && sddmGroup.screenKind !== "cam"
                        onClicked: preview.failed()
                    }
                    PxButton {
                        text: I18n.t("Вход", "Log in")
                        icon: "heart"
                        enabled: preview.ready && sddmGroup.screenKind !== "cam"
                        onClicked: preview.succeeded()
                    }
                }
            }
        }
        CatChoice {
            label: I18n.t("Цвета", "Colours")
            hint: I18n.t("Небеса и Ад держат свои цвета; остальные облики — NGO-розовый или цвета системы", "Heaven and Hell keep their own colours; the other looks take NGO pink or the desktop's")
            model: [
                {
                    "label": I18n.t("NGO-розовый", "NGO pink"),
                    "value": "ngo"
                },
                {
                    "label": I18n.t("Как в системе", "As the desktop"),
                    "value": "system"
                }
            ]
            currentValue: sddmGroup.palette
            onActivated: v => sddmGroup.palette = v
        }
        CatToggle {
            label: I18n.t("Обои как на рабочем столе", "Wallpaper as on the desktop")
            hint: sddmGroup.info.installed && sddmGroup.info.walls === false ? I18n.t("тема поставлена раньше — обновите её, чтобы обои менялись без пароля", "the theme predates this: update it so the wallpaper can follow without a password") : I18n.t("сменили обои — экран входа подхватит их сам: горизонтальным экранам горизонтальные, вертикальным вертикальные", "change the wallpaper and the login screen takes it too: landscape screens the landscape one, portrait screens the portrait one")
            checked: Config.lock.sddmWalls
            onToggled: c => Config.lock.sddmWalls = c
        }
        CatCustom {
            wide: true
            CatBox {
                Row {
                    spacing: Theme.u * 4
                    // the theme is in place and knows the looks: just switch, no password
                    PxButton {
                        visible: sddmGroup.canSwitch
                        text: I18n.t("Поставить этот облик", "Use this look")
                        icon: "heart"
                        accent: true
                        enabled: !sddmLook.running && (sddmGroup.pick !== sddmGroup.info.look || sddmGroup.palette !== sddmGroup.info.palette)
                        onClicked: {
                            sddmGroup.log = "";
                            sddmLook.running = true;
                        }
                    }
                    PxButton {
                        text: sddmGroup.info.installed ? I18n.t("Обновить тему входа", "Update the login theme") : I18n.t("Установить тему входа", "Install the login theme")
                        icon: "download"
                        accent: !sddmGroup.canSwitch
                        enabled: !sddmInstall.running && sddmGroup.info.sddm !== false
                        onClicked: {
                            sddmGroup.log = I18n.t("ставлю… (спросит пароль)", "installing… (asks for the password)");
                            sddmInstall.running = true;
                        }
                    }
                }
            }
        }
        CatNote {
            text: sddmGroup.log !== "" ? sddmGroup.log : sddmGroup.info.sddm === false ? I18n.t("SDDM не установлен", "SDDM is not installed") : sddmGroup.info.installed && !sddmGroup.canSwitch ? I18n.t("тема входа старая: обновите её один раз — дальше облики меняются без пароля", "the login theme is an old one: update it once, then the looks change without a password") : I18n.t("сейчас: ", "now: ") + (sddmGroup.info.current || "—") + (sddmGroup.info.current === "angelos" ? " · " + ((sddmGroup.looks.find(l => l.id === sddmGroup.info.look) || {}).name || "") + " ♡" : "")
            dim: sddmGroup.log === ""
        }
    }
    CatGroup {
        name: "idle-screen"
        title: I18n.t("Заставка", "Screensaver")
        advanced: true
        icon: "moon"
        CatChoice {
            label: I18n.t("Эффект", "Effect")
            combo: true
            model: [{
                    "label": I18n.t("Случайный", "Random"),
                    "value": "random"
                }].concat(Idle.effects.map(e => ({
                        "label": ({
                                "decrypt": I18n.t("Расшифровка", "Decrypt"),
                                "rain": I18n.t("Дождь", "Rain"),
                                "beams": I18n.t("Лучи", "Beams"),
                                "wave": I18n.t("Волна", "Wave"),
                                "typewriter": I18n.t("Печатная машинка", "Typewriter"),
                                "hearts": I18n.t("Сердечки", "Hearts"),
                                "glitch": I18n.t("Глитч", "Glitch")
                            })[e],
                        "value": e
                    })))
            currentValue: Config.idle.effect
            onActivated: v => Config.idle.effect = v
        }
        CatChoice {
            label: I18n.t("Цвета", "Colours")
            model: [
                {
                    "label": I18n.t("Тема", "Theme"),
                    "value": "accent"
                },
                {
                    "label": I18n.t("Белый", "White"),
                    "value": "mono"
                },
                {
                    "label": I18n.t("Радуга", "Rainbow"),
                    "value": "rainbow"
                }
            ]
            currentValue: Config.idle.colors
            onActivated: v => Config.idle.colors = v
        }
        CatToggle {
            label: I18n.t("Часы под текстом", "Clock below")
            checked: Config.idle.clock
            onToggled: c => Config.idle.clock = c
        }
        CatToggle {
            label: I18n.t("На всех экранах", "On every screen")
            checked: Config.idle.allScreens
            onToggled: c => Config.idle.allScreens = c
        }
        CatNote {
            text: I18n.t("Текст или ASCII-арт (пусто — логотип angelOS):", "Text or ASCII art (empty = angelOS logo):")
        }
        CatCustom {
            wide: true
            CatBox {
                PxTextArea {
                    width: parent.width
                    implicitHeight: Theme.u * 70
                    monospace: true
                    text: Config.idle.text
                    placeholder: Idle.defaultArt
                    onEdited: Config.idle.text = text
                }
            }
        }
        CatCustom {
            wide: true
            CatBox {
                PxBox {
                    width: parent.width
                    height: Theme.u * 90
                    sunken: true
                    color: Theme.mix(Qt.color("#000000"), Theme.accent, 0.035)
                    clip: true
                    AsciiArt {
                        anchors.centerIn: parent
                        text: Idle.text
                        maxWidth: parent.width - Theme.u * 10
                        maxHeight: parent.height - Theme.u * 10
                        effect: Config.idle.effect
                        palette: Config.idle.colors
                    }
                }
            }
        }
        CatCustom {
            wide: true
            CatBox {
                Row {
                    spacing: Theme.u * 4
                    PxButton {
                        text: I18n.t("Запустить", "Start now")
                        icon: "sparkle"
                        accent: true
                        onClicked: {
                            lockPage.nav.settingsOpen = false;
                            Idle.start();
                        }
                    }
                    PxButton {
                        visible: Config.idle.text !== ""
                        text: I18n.t("Вернуть логотип", "Restore logo")
                        icon: "refresh"
                        onClicked: Config.idle.text = ""
                    }
                }
            }
        }
    }
    CatGroup {
        name: "idle-aod"
        title: I18n.t("Always On Display на других экранах", "Always On Display on the other screens")
        icon: "clock"
        CatToggle {
            label: I18n.t("Вместо заставки — AOD", "AOD instead of the screensaver")
            hint: I18n.t("на всех экранах, кроме основного и стримового: время, музыка, уведомления на чёрном, тускло и почти неподвижно", "on every screen but the main and the streamed one: time, music, notifications on black, dim and almost still")
            checked: Config.idle.aod
            onToggled: c => Config.idle.aod = c
        }
        CatToggle {
            label: I18n.t("Что играет", "What's playing")
            checked: Config.idle.aodMusic
            onToggled: c => Config.idle.aodMusic = c
            enabled: Config.idle.aod
        }
        CatToggle {
            label: I18n.t("Непрочитанные уведомления", "Unread notifications")
            checked: Config.idle.aodNotifications
            onToggled: c => Config.idle.aodNotifications = c
            enabled: Config.idle.aod
        }
        CatToggle {
            label: I18n.t("Заряд беспроводных", "Wireless charge")
            checked: Config.idle.aodDevices
            onToggled: c => Config.idle.aodDevices = c
            enabled: Config.idle.aod
        }
        CatToggle {
            label: I18n.t("Спящий ангел", "The angel asleep")
            hint: I18n.t("На других экранах дремлет ангел.", "The angel dozes on the other screens.")
            checked: Config.idle.aodAngel
            onToggled: c => Config.idle.aodAngel = c
            enabled: Config.idle.aod
        }
        CatButton {
            label: I18n.t("Посмотреть", "Try it")
            hint: I18n.t("включает заставку; мышь или клавиша — выйти", "starts the screensaver; the mouse or a key ends it")
            text: I18n.t("Показать", "Show")
            icon: "clock"
            onClicked: Idle.start()
        }
    }
}
