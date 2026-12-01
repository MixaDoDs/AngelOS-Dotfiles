// The settings once in AccountPage.qml (converted 23.10.2026 into the catalog, modules/settings/kit);
// from now on this file is where these settings live.
import QtQuick
import qs.config
import qs.services
import qs.widgets
import qs.modules.settings.kit

// You (the card at the top of the sidebar, like macOS's account): the avatar and the name
// every Start look shows (StartPrefs), the language, the setup wizard and the tips, and
// the everyday buttons — the pages you open most.
CatPage {
    id: page
    heading: StartPrefs.userName
    subtitle: I18n.t("Аватарка, имя, язык, мастер первого запуска и подсказки по интерфейсу.", "The avatar, the name, the language, the setup wizard and the interface tips.")
    readonly property var fallbackFrequent: [
        {
            "id": "sound",
            "icon": "speaker",
            "label": I18n.t("Громкость", "Volume")
        },
        {
            "id": "shortcuts",
            "icon": "keyboard",
            "label": I18n.t("Горячие клавиши", "Shortcuts")
        },
        {
            "id": "widgets",
            "icon": "layers",
            "label": I18n.t("Виджеты на столе", "Desktop widgets")
        }
    ]
    // the four most visited pages (Config.settingsUi.usage); the defaults while there is no history
    readonly property var frequent: {
        // visits counted under old page ids count for their pages in the tree
        const raw = Config.settingsUi.usage || {};
        const usage = {};
        for (const k in raw) {
            const to = SettingsTree.resolve(k).page;
            usage[to] = (usage[to] || 0) + raw[k];
        }
        const all = page.view ? page.view.allPages : [];
        const top = Object.keys(usage).filter(id => id !== "wallpaper" && id !== "theme" && id !== "updates" && id !== "account" && usage[id] >= 2 && all.some(p => p.id === id)).sort((a, b) => usage[b] - usage[a]).slice(0, 4).map(id => {
            const p = all.find(x => x.id === id);
            return {
                "id": id,
                "icon": p.icon,
                "label": p.label
            };
        });
        for (const f of fallbackFrequent)
            if (top.length < 3 && !top.some(t => t.id === f.id))
                top.push(f);
        return top;
    }
    CatGroup {
        name: "you"
        title: I18n.t("Ты", "You")
        icon: "heart"
        CatCustom {
            wide: true
            CatBox {
                Row {
                    spacing: Theme.u * 6
                    PxBox {
                        id: face
                        width: Theme.u * 34
                        height: width
                        color: Theme.accent
                        Image {
                            id: pic
                            anchors.fill: parent
                            anchors.margins: face.inset
                            source: StartPrefs.avatarUrl
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            sourceSize: Config.bar.avatarPixel ? Qt.size(20, 20) : Qt.size(width * 2, height * 2)
                            smooth: !Config.bar.avatarPixel
                            visible: status === Image.Ready
                        }
                        PxIcon {
                            visible: pic.status !== Image.Ready
                            anchors.centerIn: parent
                            name: "heart"
                            fill: "#ffffff"
                            pixel: Theme.u * 2
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: StartPrefs.pickAvatar()
                        }
                    }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Theme.u * 3
                        Flow {
                            width: page.innerWidth - face.width - Theme.u * 30
                            spacing: Theme.u * 3
                            PxButton {
                                compact: true
                                icon: "image"
                                text: StartPrefs.picking ? I18n.t("выбираю…", "picking…") : I18n.t("Выбрать аватарку…", "Choose an avatar…")
                                onClicked: StartPrefs.pickAvatar()
                            }
                            PxButton {
                                visible: !!Config.bar.avatar
                                compact: true
                                icon: "trash"
                                text: I18n.t("Убрать", "Remove")
                                onClicked: StartPrefs.clearAvatar()
                            }
                        }
                        PxText {
                            width: page.innerWidth - face.width - Theme.u * 30
                            wrapMode: Text.Wrap
                            kind: "tiny"
                            dim: true
                            text: Config.bar.avatar ? I18n.t("копия лежит в ~/.local/share/angelos", "a copy is kept in ~/.local/share/angelos") : StartPrefs.systemAvatar ? I18n.t("сейчас — картинка системы", "now the system's picture") : I18n.t("пока сердечко", "a heart for now")
                        }
                        PxText {
                            width: page.innerWidth - face.width - Theme.u * 30
                            visible: text !== ""
                            wrapMode: Text.Wrap
                            kind: "tiny"
                            color: Theme.danger
                            text: StartPrefs.pickError
                        }
                    }
                }
            }
        }
        CatField {
            label: I18n.t("Имя", "Name")
            hint: I18n.t("пусто — имя пользователя системы", "Empty: the system's user name")
            text: Config.bar.userName
            placeholder: StartPrefs.userName
            onEdited: Config.bar.userName = text
        }
        CatToggle {
            label: I18n.t("Пиксельная аватарка", "Pixel avatar")
            hint: I18n.t("картинка крупными пикселями, как всё в angelOS", "The picture in big pixels, like the rest of angelOS")
            checked: Config.bar.avatarPixel
            onToggled: c => Config.bar.avatarPixel = c
        }
    }
    CatGroup {
        name: "language-getting-started"
        title: I18n.t("Язык и знакомство", "Language and getting started")
        icon: "info"
        CatChoice {
            label: I18n.t("Язык", "Language")
            combo: true
            model: [
                {
                    label: "Русский",
                    value: "ru"
                },
                {
                    label: "English",
                    value: "en"
                }
            ]
            currentValue: Config.appearance.language
            onActivated: v => Config.appearance.language = v
        }
        CatCustom {
            present: !Shell.setupOpen
            label: I18n.t("Мастер первого запуска", "The setup wizard")
            hint: I18n.t("пройти ещё раз на весь экран: язык, игра, раскладки, тема, движение", "Go through it again, full screen: language, the game, layouts, theme, motion")
            CatBox {
                Flow {
                    width: parent.width
                    spacing: Theme.u * 2
                    PxButton {
                        compact: true
                        text: I18n.t("Открыть", "Open")
                        icon: "sparkle"
                        onClicked: Shell.setupOpen = true
                    }
                    // debug mode (the game's debug panel or developer mode): with the first run's
                    // minute before it — the installer, the waking up, the sound
                    PxButton {
                        visible: GameDebug.allowed || Config.developer.enabled
                        compact: true
                        text: I18n.t("С интро", "With the intro")
                        icon: "play"
                        onClicked: {
                            Shell.setupIntroOnce = true;
                            Shell.setupOpen = true;
                        }
                    }
                    // …or alone, as everyone sees it once after an update brings a new one
                    PxButton {
                        visible: GameDebug.allowed || Config.developer.enabled
                        compact: true
                        text: I18n.t("Интро как после обновления", "The intro as after an update")
                        icon: "play"
                        onClicked: Shell.introRequested()
                    }
                }
            }
        }
        // the first run's intro: no longer before the wizard (SetupIntro), here when wanted
        CatButton {
            present: Config.game.enabled !== false && !Shell.setupOpen
            label: I18n.t("Вступление", "The intro")
            hint: I18n.t("ролик angelOS, около пяти минут: звук, тряска, вспышки", "angelOS's opening, about five minutes: sound, shaking, flashes")
            compact: true
            text: I18n.t("Посмотреть", "Watch")
            icon: "play"
            onClicked: Shell.introRequested()
        }
        CatButton {
            label: I18n.t("Подсказки по интерфейсу", "Interface tips")
            hint: I18n.t("кружки вокруг кнопок: что где", "Circles around the buttons: what's where")
            compact: true
            text: I18n.t("Показать", "Show")
            icon: "info"
            onClicked: {
                page.nav.settingsOpen = false;
                Tour.start();
            }
        }
    }
    // services/AskPass: the keyring's and GPG's password questions in angelOS's own window
    CatGroup {
        name: "passwords"
        title: I18n.t("Окна паролей", "Password windows")
        icon: "lock"
        CatToggle {
            label: I18n.t("Свои окна паролей", "angelOS's own password windows")
            hint: I18n.t("Связка ключей (gnome-keyring) и ключи GPG спрашивают пароль в окне angelOS, как и права администратора. Выключено — их обычные окна", "The keyring (gnome-keyring) and GPG keys ask for a password in angelOS's window, as admin rights do. Off: their usual windows")
            checked: Config.system.askpass !== false
            onToggled: v => Config.system.askpass = v
        }
    }
    // services/PhoneLink: the real phone's window (KDE Connect + adb/scrcpy)
    CatGroup {
        name: "phonelink"
        title: I18n.t("Телефон", "Phone")
        icon: "phone"
        CatToggle {
            label: I18n.t("Окно телефона", "The phone's window")
            hint: I18n.t("Уведомления и сообщения телефона, его экран и приложения окнами, камера и микрофон — через KDE Connect и отладку по Wi-Fi. Открыть: поиск «Телефон» или angelos phonelink", "The phone's notifications and messages, its screen and apps as windows, its camera and mic — through KDE Connect and wireless debugging. Open: search «Phone» or angelos phonelink")
            checked: Config.system.phoneLink !== false
            onToggled: v => Config.system.phoneLink = v
        }
        CatButton {
            present: PhoneLink.wanted
            label: PhoneLink.device ? PhoneLink.device.name + (PhoneLink.device.reachable ? "" : I18n.t(" · не в сети", " · away")) : I18n.t("Телефон не связан через KDE Connect", "No phone paired through KDE Connect")
            text: I18n.t("Открыть", "Open")
            icon: "phone"
            onClicked: PhoneLink.show()
        }
    }
    // Recovery: progress + settings on your GitHub (a private repo) or in a file
    CatGroup {
        name: "recovery"
        title: I18n.t("Восстановление", "Recovery")
        icon: "refresh"
        CatNote {
            dim: true
            text: I18n.t("Прогресс игры и все настройки — в приватном репозитории GitHub или файле. Вернуть — одной кнопкой.", "Game progress and every setting, in a private GitHub repo or a file. One button brings them back.")
        }
        CatButton {
            label: "GitHub"
            hint: !Recovery.checked ? I18n.t("проверяю…", "checking…") : !Recovery.gh ? I18n.t("нет входа: Мастер первого запуска → GitHub (или gh auth login)", "not logged in: the setup wizard → GitHub (or gh auth login)") : Recovery.exists ? I18n.t("последнее сохранение: ", "last save: ") + (Recovery.last || "?") : I18n.t("сохранений ещё нет", "no saves yet")
            compact: true
            icon: "arrowUp"
            enabled: Recovery.gh && Recovery.busy === ""
            text: Recovery.busy === "push" ? I18n.t("Сохраняю…", "Saving…") : I18n.t("Сохранить", "Save")
            onClicked: Recovery.push()
            CatButton {
                compact: true
                icon: "download"
                enabled: Recovery.gh && Recovery.exists && Recovery.busy === ""
                text: Recovery.busy === "pull" ? I18n.t("Восстанавливаю…", "Restoring…") : I18n.t("Восстановить", "Restore")
                onClicked: Recovery.pull()
            }
        }
        CatToggle {
            label: I18n.t("Сохранять каждый день", "Save every day")
            hint: I18n.t("сам, раз в сутки, пока есть вход в GitHub", "by itself, once a day, while you're logged in to GitHub")
            checked: Config.recovery.auto
            onToggled: v => Config.recovery.auto = v
        }
        CatButton {
            label: I18n.t("Файл", "A file")
            hint: I18n.t("без GitHub: сохранить в ~/Documents или вернуть из файла", "without GitHub: save into ~/Documents or restore from a file")
            compact: true
            icon: "folder"
            enabled: Recovery.busy === ""
            text: I18n.t("В файл", "To a file")
            onClicked: Recovery.exportNow()
            CatButton {
                compact: true
                icon: "folder"
                enabled: Recovery.busy === ""
                text: I18n.t("Из файла…", "From a file…")
                onClicked: Recovery.pickImport()
            }
        }
        CatNote {
            present: Recovery.message !== ""
            text: (Recovery.failed ? "✕ " : "✓ ") + Recovery.message
        }
    }
}
