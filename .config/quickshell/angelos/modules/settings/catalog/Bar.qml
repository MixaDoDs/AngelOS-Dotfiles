// The settings once in BarPage.qml (converted 23.10.2026 into the catalog, modules/settings/kit);
// from now on this file is where these settings live.
import QtQuick
import Quickshell
import qs.config
import qs.services
import qs.widgets
import qs.modules.settings
import qs.modules.settings.kit

CatPage {
    id: page
    // the Start looks that fill the screen (no position, no size); the launcher too
    readonly property bool startFull: ["fullscreen", "xmb", "launcher"].includes(StartPrefs.current)
    heading: I18n.t("Панель и «Пуск»", "Bar and Start")
    subtitle: I18n.t("Таскбар как в Win98 — снизу, сверху или сбоку. Всё остальное — по ссылкам ниже.", "A Win98 taskbar — at the bottom, on top or on a side. Everything else is behind the links below.")
    CatGroup {
        name: "style"
        title: I18n.t("Положение", "Position")
        icon: "window"
        // like Windows 10: the taskbar on any edge; on the left or the right it stands upright
        CatChoice {
            label: I18n.t("Положение на экране", "Position on screen")
            hint: Theme.desktop10 ? I18n.t("У какого края закреплена панель.", "The screen edge where the taskbar sits.")
                : BarLayout.vertical ? I18n.t("сбоку панель стоит столбиком: «Пуск», столы и окна сверху, трей и часы снизу; меню открываются вбок, лирика сбоку не помещается", "On a side the bar stands upright: Start, workspaces and windows at the top, the tray and the clock at the bottom; menus open sideways, the lyrics don't fit there") : I18n.t("у какого края экрана панель, как в Windows 10", "Which screen edge the bar sits on, like Windows 10")
            model: [
                {
                    "label": I18n.t("Снизу", "Bottom"),
                    "value": "bottom"
                },
                {
                    "label": I18n.t("Сверху", "Top"),
                    "value": "top"
                },
                {
                    "label": I18n.t("Слева", "Left"),
                    "value": "left"
                },
                {
                    "label": I18n.t("Справа", "Right"),
                    "value": "right"
                }
            ]
            currentValue: BarLayout.edge
            onActivated: v => {
                if (Theme.desktop10)
                    Config.desktop10Appearance.barEdge = v;
                else
                    Config.bar.edge = v;
            }
        }
        CatToggle {
            label: I18n.t("Автоскрытие", "Auto-hide")
            hint: I18n.t("Панель прячется за край экрана; подведи мышь к краю — вернётся.", "The bar hides behind the screen edge; move the pointer there to bring it back.")
            checked: Config.bar.autoHide
            onToggled: c => Config.bar.autoHide = c
        }
        CatSlider {
            present: Config.bar.autoHide
            label: I18n.t("Прятать через", "Hide after")
            from: 200
            to: 3000
            stepSize: 100
            value: Config.bar.autoHideMs
            valueScale: 0.001
            decimals: 1
            suffix: I18n.t(" с", " s")
            onMoved: v => Config.bar.autoHideMs = Math.round(v)
        }
        CatChoice {
            present: !Theme.desktop10
            label: I18n.t("Кнопки на панели", "Taskbar alignment")
            hint: Config.bar.taskbarAlign === "center" ? I18n.t("как в Windows 11: «Пуск» и окна посередине, лирика — слева; меню выезжает снизу", "Like Windows 11: Start and windows in the middle, lyrics on the left; the menu slides up") : I18n.t("«Пуск» и окна у левого края", "Start and windows at the left edge")
            model: [
                {
                    "label": I18n.t("Слева", "Left"),
                    "value": "left"
                },
                {
                    "label": I18n.t("По центру", "Center"),
                    "value": "center"
                }
            ]
            currentValue: Config.bar.taskbarAlign || "left"
            onActivated: v => Config.bar.taskbarAlign = v
        }
    }
    // ---- Desktop 10: Personalization → Taskbar, as Windows 10's ----
    CatGroup {
        name: "d10-taskbar"
        present: Theme.desktop10
        title: I18n.t("Кнопки и поиск", "Buttons and search")
        CatToggle {
            label: I18n.t("Использовать маленькие кнопки панели задач", "Use small taskbar buttons")
            checked: Config.desktop10Appearance.smallButtons
            onToggled: c => Config.desktop10Appearance.smallButtons = c
        }
        CatChoice {
            label: I18n.t("Поиск на панели задач", "Search on the taskbar")
            hint: I18n.t("Поле или значок открывают поиск; начать печатать можно и в открытом «Пуске».", "The box or the icon opens the search; typing in an open Start does too.")
            model: [
                { "label": I18n.t("Показать поле поиска", "Show search box"), "value": "box" },
                { "label": I18n.t("Показать значок поиска", "Show search icon"), "value": "icon" },
                { "label": I18n.t("Скрыто", "Hidden"), "value": "hidden" }
            ]
            currentValue: Config.desktop10Appearance.search
            onActivated: v => Config.desktop10Appearance.search = v
        }
        CatToggle {
            label: I18n.t("Показать кнопку «Представление задач»", "Show Task View button")
            checked: Config.desktop10Appearance.taskView
            onToggled: c => Config.desktop10Appearance.taskView = c
        }
        CatToggle {
            label: I18n.t("Показать панель задач на всех дисплеях", "Show taskbar on all displays")
            hint: I18n.t("Выключено — панель только на главном экране.", "Off: the taskbar is only on the main screen.")
            checked: Config.desktop10Appearance.taskbarAllDisplays
            onToggled: c => Config.desktop10Appearance.taskbarAllDisplays = c
        }
    }
    CatGroup {
        name: "d10-tray"
        present: Theme.desktop10
        title: I18n.t("Область уведомлений", "Notification area")
        CatToggle {
            label: I18n.t("Всегда отображать все значки в области уведомлений", "Always show all icons in the notification area")
            checked: Config.desktop10Appearance.trayShowAll
            onToggled: c => Config.desktop10Appearance.trayShowAll = c
        }
        CatNote {
            present: Desktop10Tray.items.length > 0
            dim: true
            text: I18n.t("Выберите значки, отображаемые на панели задач; остальные — под стрелкой «^». Значок можно и перетащить между панелью и «^» или выбрать в его меню правой кнопки.", "Select which icons appear on the taskbar; the rest wait under «^». An icon can also be dragged between the taskbar and «^», or moved from its right-click menu.")
        }
        CatNote {
            present: Desktop10Tray.items.length === 0
            dim: true
            text: I18n.t("Сейчас ни одно приложение не держит значок в трее.", "No app has a tray icon right now.")
        }
        CatRepeat {
            model: Desktop10Tray.items
            delegate: Component {
                CatToggle {
                    required property var modelData
                    label: modelData.tooltipTitle || modelData.title || modelData.id
                    enabled: !Config.desktop10Appearance.trayShowAll
                    checked: Desktop10Tray.onTaskbar(modelData)
                    onToggled: c => Desktop10Tray.setOnTaskbar(modelData, c)
                }
            }
        }
    }
    CatGroup {
        name: "d10-system"
        present: Theme.desktop10
        title: I18n.t("Включение и выключение системных значков", "Turn system icons on or off")
        CatRepeat {
            model: [
                { "id": "clock", "label": I18n.t("Часы", "Clock") },
                { "id": "volume", "label": I18n.t("Громкость", "Volume") },
                { "id": "network", "label": I18n.t("Сеть", "Network") },
                { "id": "power", "label": I18n.t("Питание", "Power") },
                { "id": "layout", "label": I18n.t("Индикатор ввода", "Input Indicator") },
                { "id": "actions", "label": I18n.t("Центр уведомлений", "Action Center") },
                { "id": "awake", "label": I18n.t("Не выключать", "Stay awake") }
            ]
            delegate: Component {
                CatToggle {
                    required property var modelData
                    label: modelData.label
                    checked: Desktop10Tray.systemOn(modelData.id)
                    onToggled: c => Desktop10Tray.setSystem(modelData.id, c)
                }
            }
        }
    }
    // angelOS's bar widgets on Desktop 10's taskbar, left of the tray (BarLayout.desktop10)
    CatGroup {
        name: "d10-extras"
        present: Theme.desktop10
        title: I18n.t("Из angelOS", "From angelOS")
        CatNote {
            dim: true
            text: I18n.t("Лирика и «Забег» встают посередине панели, остальные виджеты angelOS — слева от значков трея. Каждый виден, только когда ему есть что показать.", "The lyrics and the build run sit in the middle of the taskbar, the other angelOS widgets left of the tray icons. Each shows only while it has something to show.")
        }
        CatRepeat {
            model: BarLayout.desktop10ExtraIds.filter(id => BarLayout.valid(id))
            delegate: Component {
                CatToggle {
                    required property var modelData
                    readonly property var hints: ({
                            "runner": I18n.t("Котик бежит, пока идёт сборка или обновление.", "A cat runs while a build or an update is going."),
                            "lyrics": I18n.t("Строка песни, которая играет.", "The line of the song that is playing."),
                            "media": I18n.t("Мини-плеер: название и кнопки.", "The mini player: the title and its buttons."),
                            "eq": I18n.t("Полоски звука и эквалайзер по клику.", "Sound bars, the equalizer on a click."),
                            "peripherals": I18n.t("Заряд мыши, клавиатуры и наушников.", "The mouse's, keyboard's and headphones' charge.")
                        })
                    label: BarLayout.info(modelData).label
                    hint: hints[modelData] || ""
                    checked: (Config.desktop10Appearance.taskbarExtras || []).includes(modelData)
                    onToggled: c => BarLayout.setDesktop10Extra(modelData, c)
                }
            }
        }
    }
    CatGroup {
        name: "taskbar-windows"
        present: !Theme.desktop10
        title: I18n.t("Окна и столы на панели", "Windows and desks on the taskbar")
        icon: "window"
        CatToggle {
            label: I18n.t("Подписывать окна", "Show window titles")
            hint: I18n.t("подписи видны, пока хватает места; дальше только иконки, потом прокрутка. Выключи — всегда иконки", "Titles show while there is room, then icons only, then scrolling. Off: always icons")
            checked: Config.bar.taskLabels
            onToggled: c => Config.bar.taskLabels = c
        }
        CatCustom {
            present: Config.bar.taskLabels
            label: I18n.t("Ширина кнопок окон", "Window button width")
            hint: I18n.t("мин и макс: кнопки сужаются, когда окон много", "min and max: buttons shrink when many windows are open")
            CatBox {
                Column {
                    width: parent.width
                    spacing: Theme.u * 2
                    PxSlider {
                        width: parent.width
                        from: 16
                        to: 120
                        stepSize: 2
                        value: Config.bar.taskMinWidth
                        valueScale: Theme.u
                        suffix: " px ↓"
                        onMoved: v => {
                            Config.bar.taskMinWidth = v;
                            if (Config.bar.taskMaxWidth < v)
                                Config.bar.taskMaxWidth = v;
                        }
                    }
                    PxSlider {
                        width: parent.width
                        from: 30
                        to: 200
                        stepSize: 2
                        value: Config.bar.taskMaxWidth
                        valueScale: Theme.u
                        suffix: " px ↑"
                        onMoved: v => {
                            Config.bar.taskMaxWidth = v;
                            if (Config.bar.taskMinWidth > v)
                                Config.bar.taskMinWidth = v;
                        }
                    }
                }
            }
        }
        CatChoice {
            label: I18n.t("Столы на панели", "Workspaces on the bar")
            hint: I18n.t("сердечки, иконки открытых приложений или всё вместе", "hearts, icons of open apps, or both")
            model: [
                {
                    "label": I18n.t("Сердечки", "Hearts"),
                    "value": "hearts",
                    "icon": "heart"
                },
                {
                    "label": I18n.t("Иконки", "Icons"),
                    "value": "icons",
                    "icon": "window"
                },
                {
                    "label": I18n.t("Оба", "Both"),
                    "value": "both"
                }
            ]
            currentValue: Config.bar.workspaceStyle
            onActivated: v => Config.bar.workspaceStyle = v
        }
        CatSpin {
            present: Config.bar.workspaceStyle !== "hearts"
            label: I18n.t("Значков на стол", "Icons per workspace")
            hint: I18n.t("Сколько значков программ видно у каждого стола на панели.", "How many app icons each workspace shows on the bar.")
            from: 1
            to: 6
            value: Config.bar.workspaceIcons
            onMoved: v => Config.bar.workspaceIcons = v
        }
    }
    CatGroup {
        name: "taskbar-screens"
        title: I18n.t("Мониторы с панелью", "Monitors with the taskbar")
        icon: "monitor"
        CatCustom {
            label: I18n.t("Мониторы", "Monitors")
            hint: I18n.t("ничего не выбрано = на всех", "No selection = all displays")
            CatBox {
                Flow {
                    width: parent.width
                    spacing: Theme.u * 6
                    Repeater {
                        model: Quickshell.screens
                        PxCheck {
                            required property var modelData
                            text: modelData.name
                            checked: (Config.bar.screens || []).includes(modelData.name)
                            onToggled: c => {
                                const l = (Config.bar.screens || []).filter(s => s !== modelData.name);
                                if (c)
                                    l.push(modelData.name);
                                Config.bar.screens = l;
                            }
                        }
                    }
                }
            }
        }
    }
    CatGroup {
        name: "contents"
        title: Theme.desktop10 ? I18n.t("Часы", "Clock") : I18n.t("Часы и плеер", "Clock and player")
        advanced: true
        icon: "layers"
        CatToggle {
            present: !Theme.desktop10
            label: I18n.t("Мини-плеер", "Mini player")
            checked: Config.bar.showMedia
            onToggled: c => Config.bar.showMedia = c
        }
        CatChoice {
            label: I18n.t("Формат часов", "Clock format")
            hint: I18n.t("«Авто»: 12 часов (AM/PM) на английском, 24 — на русском", "“Auto”: 12-hour (AM/PM) in English, 24-hour in Russian")
            model: [
                {
                    "value": "auto",
                    "label": I18n.t("Авто", "Auto")
                },
                {
                    "value": "24",
                    "label": I18n.t("24 ч", "24 h")
                },
                {
                    "value": "12",
                    "label": "12 AM/PM"
                }
            ]
            currentValue: Config.bar.clockFormat
            onActivated: v => Config.bar.clockFormat = v
        }
        CatToggle {
            label: I18n.t("Секунды в часах", "Show seconds")
            checked: Config.bar.showSeconds
            onToggled: c => Config.bar.showSeconds = c
        }
        CatToggle {
            present: Theme.desktop10
            label: I18n.t("Дата под временем", "Date under the time")
            checked: Config.desktop10Appearance.clockDate
            onToggled: c => Config.desktop10Appearance.clockDate = c
        }
    }
    CatGroup {
        name: "taskbar-buttons"
        present: !Theme.desktop10
        title: I18n.t("Кнопки окон", "Window buttons")
        icon: "window"
        CatToggle {
            label: I18n.t("Кнопки окон", "Window buttons")
            hint: I18n.t("Кнопки открытых окон на панели.", "Buttons of the open windows on the bar.")
            checked: Config.bar.showWindows
            onToggled: c => Config.bar.showWindows = c
        }
        CatToggle {
            label: I18n.t("Окна со всех столов", "Windows from all workspaces")
            checked: Config.bar.allWindows
            onToggled: c => Config.bar.allWindows = c
        }
    }
    CatGroup {
        name: "taskbar-other"
        present: !Theme.desktop10
        title: I18n.t("Другое", "Other")
        icon: "gear"
        CatToggle {
            label: I18n.t("Компактно на вертикальных", "Compact on portrait displays")
            hint: I18n.t("узкие экраны: без плеера, окна иконками", "Narrow screens: compact player and window icons")
            checked: Config.bar.compactOnVertical
            onToggled: c => Config.bar.compactOnVertical = c
        }
    }
    CatGroup {
        name: "layout"
        present: !Theme.desktop10
        title: I18n.t("Раскладка", "Layout")
        advanced: true
        icon: "layers"
        CatNote {
            text: I18n.t("Перетаскивай элементы между частями панели. Виджеты новых плагинов появляются справа сами.", "Drag items between the bar's parts. New plugins' widgets appear on the right by themselves.")
            dim: true
        }
        CatCustom {
            wide: true
            CatBox {
                BarLayoutEditor {
                    width: parent.width
                }
            }
        }
        CatChoice {
            label: I18n.t("Ширина «Окон»", "“Windows” width")
            hint: Config.bar.tasksWidth === "compact" ? I18n.t("по кнопкам открытых окон — то, что после «Окон», встаёт сразу за ними", "As wide as the open windows' buttons: whatever comes after “Windows” sits right next to them") : I18n.t("занимает всё свободное место слева", "Takes all the free room on the left")
            model: [
                {
                    "label": I18n.t("Растягивать", "Fill"),
                    "value": "fill"
                },
                {
                    "label": I18n.t("По содержимому", "Compact"),
                    "value": "compact"
                }
            ]
            currentValue: Config.bar.tasksWidth || "fill"
            onActivated: v => Config.bar.tasksWidth = v
        }
        CatButton {
            text: I18n.t("Как было", "Reset")
            icon: "refresh"
            onClicked: BarLayout.reset()
        }
    }
    CatGroup {
        name: "icons"
        title: I18n.t("Иконки", "Icons")
        advanced: true
        icon: "palette"
        CatChoice {
            present: !Theme.desktop10
            label: I18n.t("Цвет иконок в трее", "Tray icon colors")
            hint: I18n.t("перекрасить под тему, чтобы не было радуги", "Use the current theme for a consistent tray")
            model: [
                {
                    "label": I18n.t("Как есть", "Original"),
                    "value": "off"
                },
                {
                    "label": I18n.t("Моно", "Monochrome"),
                    "value": "mono"
                },
                {
                    "label": I18n.t("Акцент", "Accent"),
                    "value": "accent"
                }
            ]
            currentValue: Config.bar.trayTint
            onActivated: v => Config.bar.trayTint = v
        }
        CatChoice {
            label: I18n.t("Плотность трея", "Tray density")
            hint: ({
                    "compact": I18n.t("6 в ряд, мелкие иконки впритык", "6 per row, small icons close together"),
                    "normal": I18n.t("5 в ряд, как было", "5 per row, as before"),
                    "airy": I18n.t("4 в ряд, иконки крупнее и с отступами", "4 per row, bigger icons with room around them"),
                    "spacious": I18n.t("3 в ряд, крупно и просторно — легко попасть мышкой", "3 per row, big and roomy — easy to hit")
                })[Config.bar.trayDensity] || ""
            model: [
                {
                    "label": I18n.t("Плотно", "Compact"),
                    "value": "compact"
                },
                {
                    "label": I18n.t("Обычно", "Normal"),
                    "value": "normal"
                },
                {
                    "label": I18n.t("Свободно", "Airy"),
                    "value": "airy"
                },
                {
                    "label": I18n.t("Просторно", "Spacious"),
                    "value": "spacious"
                }
            ]
            currentValue: Config.bar.trayDensity || "normal"
            onActivated: v => Config.bar.trayDensity = v
        }
        CatChoice {
            present: !Theme.desktop10
            label: I18n.t("Правая часть панели", "Right side of the bar")
            hint: ({
                    "compact": I18n.t("значки вплотную, кнопки уже — больше места окнам и лирике", "icons packed close, narrower buttons — more room for windows and lyrics"),
                    "normal": I18n.t("как было", "as before"),
                    "airy": I18n.t("с большими промежутками — легче попасть мышкой", "wide gaps — easier to hit")
                })[Config.bar.rightDensity || "normal"] || ""
            model: [
                {
                    "label": I18n.t("Плотно", "Compact"),
                    "value": "compact"
                },
                {
                    "label": I18n.t("Обычно", "Normal"),
                    "value": "normal"
                },
                {
                    "label": I18n.t("Свободно", "Airy"),
                    "value": "airy"
                }
            ]
            currentValue: Config.bar.rightDensity || "normal"
            onActivated: v => Config.bar.rightDensity = v
        }
        CatToggle {
            present: !Theme.desktop10
            label: I18n.t("Красить и кнопки окон", "Tint window icons")
            hint: I18n.t("активное окно остаётся в своих цветах", "The focused window keeps its original colors")
            checked: Config.bar.tintTasks
            onToggled: c => Config.bar.tintTasks = c
        }
    }
    CatGroup {
        name: "sidebar-experimental"
        present: !Theme.desktop10
        title: I18n.t("Боковая панель · эксперимент", "Sidebar · experiment")
        advanced: true
        icon: "layers"
        CatToggle {
            label: I18n.t("Включить сайдбар", "Enable the sidebar")
            hint: I18n.t("закладка на краю экрана: клик — открыть, перетащи — переставить (прилипает к ближайшему краю)", "A tab on the screen edge: click to open, drag to move — it snaps to the nearest edge")
            checked: Config.sidebar.enabled
            onToggled: c => Config.sidebar.enabled = c
        }
        CatChoice {
            present: Config.sidebar.enabled
            label: I18n.t("Вид", "Look")
            hint: I18n.t("телефон-раскладушка в 3D: клавиши — переключатели, на боку — звук, обои и тема", "A 3D flip phone: its keys are the toggles, on its side it holds sound, wallpapers and theme")
            combo: true
            model: [{
                    "label": I18n.t("Телефон", "Phone"),
                    "value": "phone"
                }, {
                    "label": I18n.t("Панель", "Panel"),
                    "value": "panel"
                }]
            currentValue: Config.sidebar.look === "panel" ? "panel" : "phone"
            onActivated: v => Config.sidebar.look = v
        }
        // the phone's line (services/PhoneLine)
        CatToggle {
            present: Config.sidebar.enabled && Sidebar.phone
            label: I18n.t("Звонки ангела", "The angel calls")
            hint: I18n.t("иногда звонит и пишет SMS на раскладушку (демоница — из ада)", "Now and then she calls and texts the flip phone (the demon, from hell)")
            checked: Config.phone.calls
            onToggled: c => Config.phone.calls = c
        }
        CatToggle {
            present: Config.sidebar.enabled && Sidebar.phone
            label: I18n.t("Таймеры звонят", "Timers ring")
            hint: I18n.t("конец таймера — звонок на раскладушку", "A timer's end rings the flip phone")
            checked: Config.phone.timerCalls
            onToggled: c => Config.phone.timerCalls = c
        }
        CatToggle {
            present: Config.sidebar.enabled && Sidebar.phone
            label: I18n.t("Тоны клавиш", "Key tones")
            hint: I18n.t("Писк, как у телефона, при нажатии цифр.", "A phone-like beep when you press the digits.")
            checked: Config.phone.keyTones
            onToggled: c => Config.phone.keyTones = c
        }
        CatChoice {
            present: Config.sidebar.enabled
            label: I18n.t("Экран", "Screen")
            combo: true
            model: [{
                    "label": I18n.t("Основной", "Primary"),
                    "value": ""
                }].concat(Quickshell.screens.map(s => ({
                        "label": s.name,
                        "value": s.name
                    })))
            currentValue: Config.sidebar.screen
            onActivated: v => Config.sidebar.screen = v
        }
        CatCustom {
            present: Config.sidebar.enabled
            label: I18n.t("Разделы", "Sections")
            hint: I18n.t("Какие блоки есть в боковой панели.", "Which blocks the side panel has.")
            CatBox {
                Flow {
                    width: parent.width
                    spacing: Theme.u * 5
                    Repeater {
                        model: [["toggles", I18n.t("Переключатели", "Toggles")], ["media", I18n.t("Музыка", "Media")], ["sound", I18n.t("Звук", "Sound")], ["system", I18n.t("Система", "System")], ["ai", I18n.t("AI-лимиты", "AI limits")]]
                        PxCheck {
                            required property var modelData
                            text: modelData[1]
                            checked: Sidebar.has(modelData[0])
                            onToggled: c => Sidebar.setSection(modelData[0], c)
                        }
                    }
                }
            }
        }
        CatCustom {
            wide: true
            CatBox {
                Row {
                    visible: Config.sidebar.enabled
                    spacing: Theme.u * 4
                    PxButton {
                        text: I18n.t("Открыть", "Open")
                        icon: "layers"
                        onClicked: {
                            page.nav.settingsOpen = false;
                            Sidebar.open = true;
                        }
                    }
                    PxButton {
                        text: I18n.t("Закладку — на место", "Reset tab position")
                        icon: "refresh"
                        onClicked: {
                            Config.sidebar.edge = "right";
                            Config.sidebar.offset = 0.5;
                        }
                    }
                }
            }
        }
    }
    // ---- Desktop 10: Personalization → Start, as Windows 10's ----
    CatGroup {
        name: "d10-start"
        present: Theme.desktop10
        title: I18n.t("Пуск", "Start")
        CatToggle {
            label: I18n.t("Показать список приложений в меню «Пуск»", "Show app list in Start menu")
            checked: Config.desktop10Appearance.startAppList
            onToggled: c => Config.desktop10Appearance.startAppList = c
        }
        CatNote {
            dim: true
            text: I18n.t("Размер меняется перетаскиванием верхнего и правого края «Пуска». Нажмите на букву в списке, чтобы перейти к другой букве; начните печатать — откроется поиск.", "Drag Start's top or right edge to resize it. Click a letter in the list to jump to another; start typing to search.")
        }
    }
    CatGroup {
        name: "d10-start-folders"
        present: Theme.desktop10
        title: I18n.t("Папки в меню «Пуск»", "Folders on Start")
        CatRepeat {
            model: [
                { "id": "explorer", "label": I18n.t("Проводник", "File Explorer") },
                { "id": "settings", "label": I18n.t("Параметры", "Settings") },
                { "id": "documents", "label": I18n.t("Документы", "Documents") },
                { "id": "downloads", "label": I18n.t("Загрузки", "Downloads") },
                { "id": "music", "label": I18n.t("Музыка", "Music") },
                { "id": "pictures", "label": I18n.t("Изображения", "Pictures") },
                { "id": "videos", "label": I18n.t("Видео", "Videos") }
            ]
            delegate: Component {
                CatToggle {
                    required property var modelData
                    label: modelData.label
                    checked: (Config.desktop10Appearance.startFolders || []).includes(modelData.id)
                    onToggled: c => {
                        const order = ["explorer", "documents", "downloads", "music", "pictures", "videos", "settings"];
                        const now = (Config.desktop10Appearance.startFolders || []).filter(id => id !== modelData.id).concat(c ? [modelData.id] : []);
                        Config.desktop10Appearance.startFolders = order.filter(id => now.includes(id));
                    }
                }
            }
        }
    }
    CatGroup {
        name: "start-button"
        title: I18n.t("Вид меню", "Menu look")
        icon: "pill"
        CatNote {
            present: Theme.win10 || Theme.desktop10
            dim: true
            text: I18n.t("В скине Win10 «Пуск» — плитки (Оформление → Скин рабочего стола).", "In the Win10 skin Start is the tiles (Appearance → Desktop skin).")
        }
        CatCustom {
            id: startStyleRow
            present: !Theme.win10 && !Theme.desktop10
            readonly property var styles: [
                {
                    "label": I18n.t("Классика", "Classic"),
                    "value": "classic",
                    "hint": I18n.t("список как в Win98 у кнопки", "A Win98 list next to the button")
                },
                {
                    "label": "Windows 11",
                    "value": "win11",
                    "hint": I18n.t("по центру: поиск, закреплённые (средняя кнопка — закрепить), все приложения, питание", "Centred: search, pinned apps (middle-click pins), all apps, power")
                },
                {
                    "label": I18n.t("Как iPhone", "iPhone-like"),
                    "value": "fullscreen",
                    "rare": true,
                    "hint": I18n.t("на весь экран, как на iPhone: страницы иконок, док, колесо листает", "Full screen like an iPhone: pages of icons, a dock, the wheel flips pages")
                },
                {
                    "label": "PSP XMB",
                    "value": "xmb",
                    "rare": true,
                    "hint": I18n.t("на весь экран, как PSP: разделы в строку, пункты столбиком, волна на фоне; ←→ ↑↓, печатай — поиск", "Full screen like a PSP: sections in a row, items in a column, the wave behind; ←→ ↑↓, type to search")
                },
                {
                    "label": "Spotlight",
                    "value": "spotlight",
                    "hint": I18n.t("только строка поиска посередине: приложения, настройки, папки, действия, калькулятор", "Just a search pill in the middle: apps, settings, folders, actions, the calculator")
                },
                {
                    "label": I18n.t("Лаунчер", "Launcher"),
                    "value": "launcher",
                    "hint": I18n.t("сразу большое поле поиска и список программ — тот же лаунчер, что по Mod+Space", "Opens the big search field and app list straight away — the same launcher as Mod+Space")
                }
            ]
            // the rare looks behind «More…» unless one of them is on
            property bool showRare: false
            readonly property var shown: styles.filter(s => !s.rare || showRare || s.value === Config.bar.startStyle)
            preview: "StartMenu"
            label: I18n.t("Вид меню", "Menu style")
            hint: (styles.find(s => s.value === (Config.bar.startStyle || "classic")) || styles[0]).hint
            CatBox {
                Flow {
                    width: parent.width
                    spacing: Theme.u * 2
                    Repeater {
                        model: startStyleRow.shown
                        PxButton {
                            required property var modelData
                            text: modelData.label
                            checked: (Config.bar.startStyle || "classic") === modelData.value
                            onClicked: {
                                Config.bar.startStyle = modelData.value;
                                startStyleRow.show(modelData.value, modelData.label);
                            }
                        }
                    }
                    PxButton {
                        visible: startStyleRow.shown.length < startStyleRow.styles.length
                        flat: true
                        text: I18n.t("Ещё…", "More…")
                        onClicked: startStyleRow.showRare = true
                    }
                }
            }
        }
        CatChoice {
            id: startPosRow
            preview: "StartMenu"
            present: !page.startFull && StartPrefs.current !== "spotlight"
            label: I18n.t("Где открывать", "Position")
            hint: I18n.t("«Авто»: классика — у кнопки, Windows 11 — посередине", "Auto: classic at the button, Windows 11 in the middle")
            model: [
                {
                    "label": I18n.t("Авто", "Auto"),
                    "value": "auto"
                },
                {
                    "label": I18n.t("Слева", "Left"),
                    "value": "left"
                },
                {
                    "label": I18n.t("Посередине", "Center"),
                    "value": "center"
                },
                {
                    "label": I18n.t("Справа", "Right"),
                    "value": "right"
                }
            ]
            currentValue: Config.bar.startAlign || "auto"
            onActivated: v => {
                Config.bar.startAlign = v;
                startPosRow.show(v, ({
                        "auto": I18n.t("авто", "auto"),
                        "left": I18n.t("слева", "left"),
                        "center": I18n.t("посередине", "center"),
                        "right": I18n.t("справа", "right")
                    })[v]);
            }
        }
    }
    CatGroup {
        name: "start-search"
        title: I18n.t("Поиск в «Пуске»", "Search in Start")
        icon: "search"
        CatCustom {
            label: I18n.t("Поиск", "Search")
            hint: I18n.t("что ещё находит поиск «Пуска» и Win+Space, кроме приложений", "what Start's search and Win+Space find besides apps")
            CatBox {
                Column {
                    width: parent.width
                    spacing: Theme.u * 3
                    PxToggle {
                        text: I18n.t("Настройки — вперемешку с приложениями", "Settings, mixed with apps")
                        checked: Config.launcher.settings !== false
                        onToggled: v => Config.launcher.settings = v
                    }
                    PxToggle {
                        text: I18n.t("Калькулятор: 2+2·3, 15% от 200, 10 км в милях, 100 usd в rub", "Calculator: 2+2·3, 15% of 200, 10 km in mi, 100 usd in rub")
                        checked: Config.launcher.calc !== false
                        onToggled: v => Config.launcher.calc = v
                    }
                    PxToggle {
                        text: I18n.t("Файлы в домашней папке: по имени («отпуск») или типу («.jpeg», «.картинки», «.видео»)", "Files in the home folder: by name (\"holiday\") or type (\".jpeg\", \".images\", \".video\")")
                        checked: Config.launcher.files !== false
                        onToggled: v => Config.launcher.files = v
                    }
                    PxToggle {
                        enabled: Config.launcher.files !== false
                        text: I18n.t("Предпросмотр файлов: миниатюры картинок и видео", "File previews: thumbnails of pictures and videos")
                        checked: Config.launcher.filePreview !== false
                        onToggled: v => Config.launcher.filePreview = v
                    }
                }
            }
        }
    }
    CatGroup {
        name: "start-meta"
        title: I18n.t("Пуск по клавише Win", "Start on the Win key")
        icon: "keyboard"
        CatToggle {
            label: I18n.t("Открывать по нажатию Win", "Open with a Win tap")
            hint: I18n.t("короткое нажатие Win — меню «Пуск», как в Windows. Зажатая клавиша и сочетания (Win+…) меню не открывают.", "A short Win tap opens Start, like on Windows. Holding it or shortcuts (Win+…) never do.")
            checked: Config.bar.metaTap
            onToggled: c => Config.bar.metaTap = c
        }
        CatSlider {
            present: Config.bar.metaTap
            label: I18n.t("Самое долгое нажатие", "Longest tap")
            hint: I18n.t("дольше — это уже удержание", "Anything longer counts as a hold")
            from: 150
            to: 1000
            stepSize: 50
            value: Config.bar.metaTapMs
            suffix: I18n.t(" мс", " ms")
            onReleased: v => Config.bar.metaTapMs = v
        }
        CatToggle {
            present: Config.bar.metaTap
            label: I18n.t("Поверх полноэкранных окон", "Over fullscreen windows")
            hint: I18n.t("выключено — игры и видео на весь экран не прерываются", "Off: fullscreen games and video are never interrupted")
            checked: Config.bar.metaTapFullscreen
            onToggled: c => Config.bar.metaTapFullscreen = c
        }
        CatNote {
            present: Config.bar.metaTap && MetaTap.status !== "ready"
            text: ({
                    "noperm": I18n.t("Нет доступа к клавиатурам. Добавь себя в группу input: sudo usermod -aG input $USER и перезайди.", "No access to keyboards. Join the input group: sudo usermod -aG input $USER, then log in again."),
                    "noevdev": I18n.t("Нужен python-evdev: sudo pacman -S python-evdev", "python-evdev is required: sudo pacman -S python-evdev"),
                    "error": I18n.t("Слушатель клавиши остановился, перезапускаю…", "The key listener stopped; restarting…"),
                    "off": Shell.dev ? I18n.t("В dev-режиме выключено (ANGELOS_DEV_TAP=1 включит)", "Off in dev mode (set ANGELOS_DEV_TAP=1)") : "",
                    "starting": "…"
                })[MetaTap.status] || ""
        }
        CatNote {
            present: Config.bar.metaTap
            dim: true
            text: I18n.t("angelOS сам слушает клавиатуру (только чтение): запоминает лишь «Win нажата» и «нажато что-то ещё», никуда не пишет.", "angelOS listens to the keyboard itself (read only): it keeps only «Win pressed» and «something else pressed», and writes nothing down.")
        }
    }
    // the avatar and the deep settings of every Start look (StartTuner, services/StartPrefs)
    CatGroup {
        name: "start-avatar-fine"
        title: I18n.t("Аватарка и настройка вида", "Avatar and the look's settings")
        icon: "star"
        CatCustom {
            wide: true
            CatBox {
                StartTuner {
                    width: parent.width
                }
            }
        }
    }
    CatGroup {
        name: "angelos-logo"
        title: I18n.t("Кнопка «Пуск» и логотип", "The Start button and the logo")
        icon: "heart"
        CatChoice {
            label: I18n.t("Кнопка", "Button")
            hint: Config.bar.startButtonStyle === "capsule" ? I18n.t("капсула «пуск», как в Windows XP, в цветах темы; на боковой панели — только значок", "A \"start\" capsule like Windows XP, in the theme's colours; on a side bar just the emblem") : I18n.t("кнопка с логотипом angelOS", "The button with the angelOS logo")
            model: [
                {
                    "label": I18n.t("Логотип", "Logo"),
                    "value": "classic"
                },
                {
                    "label": I18n.t("Капсула", "Capsule"),
                    "value": "capsule"
                }
            ]
            currentValue: Config.bar.startButtonStyle || "classic"
            onActivated: v => Config.bar.startButtonStyle = v
        }
        // one choice, as pictures with their names (issue #15: buttons and pictures disagreed)
        CatCustom {
            label: I18n.t("Надпись", "Wordmark")
            hint: I18n.t("на кнопке «Пуск», в меню, на загрузке, экране блокировки и в настройках", "on the Start button, in Start, on the boot and lock screens and in Settings")
            CatBox {
                Flow {
                    width: parent.width
                    spacing: Theme.u * 6
                    Repeater {
                        // Hell is hell's own: offered only while the demon rules (or while it
                        // is the wordmark in use — the portal lets it stay in heaven)
                        model: [
                            {
                                "value": "classic",
                                "label": "Classic 95"
                            },
                            {
                                "value": "angel",
                                "label": "Angel +"
                            },
                            {
                                "value": "windose",
                                "label": "Windose"
                            },
                            {
                                "value": "hell",
                                "label": "Hell"
                            },
                            {
                                "value": "chrome",
                                "label": "Y2K Chrome"
                            }
                        ].filter(v => v.value !== "hell" || Angel.hellShown || (Config.bar.logoStyle === "hell" && Angel.hellAllowed))
                        PxButton {
                            id: logoCard
                            required property var modelData
                            width: Math.max(preview.implicitWidth, caption.implicitWidth) + Theme.u * 12
                            height: preview.implicitHeight + caption.implicitHeight + Theme.u * 14
                            checked: Config.bar.logoStyle === modelData.value
                            onClicked: Config.bar.logoStyle = modelData.value
                            AngelLogo {
                                id: preview
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: Theme.u * 5
                                variant: logoCard.modelData.value
                            }
                            PxText {
                                id: caption
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: Theme.u * 4
                                text: (logoCard.checked ? "♡ " : "") + logoCard.modelData.label
                                kind: "tiny"
                                font.bold: logoCard.checked
                            }
                        }
                    }
                }
            }
        }
        CatCustom {
            label: I18n.t("Значок", "Emblem")
            hint: Angel.hellShown ? I18n.t("пока правит демоница, нимб становится рожками", "while the demon rules, the halo turns into horns") : ""
            CatBox {
                Flow {
                    width: parent.width
                    spacing: Theme.u * 6
                    Repeater {
                        model: [
                            {
                                "value": "heart",
                                "label": I18n.t("Сердце", "Heart")
                            },
                            {
                                "value": "pill",
                                "label": I18n.t("Таблетка", "Pill")
                            },
                            {
                                "value": "star",
                                "label": I18n.t("Звезда", "Star")
                            },
                            {
                                "value": "cd",
                                "label": "CD"
                            },
                            {
                                "value": "kitty",
                                "label": I18n.t("Котик", "Kitty")
                            }
                        ]
                        PxButton {
                            id: emblemCard
                            required property var modelData
                            width: Math.max(emblemPreview.implicitWidth, emblemCaption.implicitWidth) + Theme.u * 12
                            height: emblemPreview.implicitHeight + emblemCaption.implicitHeight + Theme.u * 14
                            checked: Config.bar.logoEmblem === modelData.value
                            onClicked: Config.bar.logoEmblem = modelData.value
                            AngelLogo {
                                id: emblemPreview
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: Theme.u * 5
                                emblemOnly: true
                                emblemName: emblemCard.modelData.value
                            }
                            PxText {
                                id: emblemCaption
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: Theme.u * 4
                                text: (emblemCard.checked ? "♡ " : "") + emblemCard.modelData.label
                                kind: "tiny"
                                font.bold: emblemCard.checked
                            }
                        }
                    }
                }
            }
        }
        CatCustom {
            wide: true
            CatBox {
                PxToggle {
                    text: I18n.t("Надпись на кнопке «Пуск» (выключи — останется только значок)", "Wordmark on the Start button (off leaves the emblem)")
                    checked: Config.bar.logoText !== false
                    onToggled: c => Config.bar.logoText = c
                }
            }
        }
        // fastfetch's own styles draw the emblem anyway (System → fastfetch); this is for a config of one's own
        CatCustom {
            wide: true
            CatBox {
                // fastfetch's own styles draw the emblem anyway (System → fastfetch); this is for a config of one's own
                PxToggle {
                    visible: Config.bar.fastfetchStyle === "own"
                    text: I18n.t("fastfetch рисует этот значок", "fastfetch draws this emblem")
                    checked: Config.bar.logoFastfetch
                    onToggled: v => Config.bar.logoFastfetch = v
                }
            }
        }
        CatNote {
            dim: true
            text: Angel.hellShown ? I18n.t("Classic 95 и Angel + — шрифтом темы, Windose, Hell и Y2K Chrome — пиксельные буквы. Цвета следуют теме (Hell всегда кровавый). Этот же значок рисует fastfetch (Приложения → Приветствие терминала).", "Classic 95 and Angel + use the theme font; Windose, Hell and Y2K Chrome are pixel letters. Colours follow the theme (Hell is always blood red). fastfetch draws this emblem too (Apps → Terminal greeting).") : I18n.t("Classic 95 и Angel + — шрифтом темы, Windose и Y2K Chrome — пиксельные буквы. Цвета следуют теме. Этот же значок рисует fastfetch (Приложения → Приветствие терминала).", "Classic 95 and Angel + use the theme font; Windose and Y2K Chrome are pixel letters. Colours follow the theme. fastfetch draws this emblem too (Apps → Terminal greeting).")
        }
    }
}
