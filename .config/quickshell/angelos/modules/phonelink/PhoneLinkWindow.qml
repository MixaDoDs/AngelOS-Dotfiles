pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.config
import qs.services
import qs.widgets

// The «Телефон» window (services/PhoneLink): a window of its own (Alt+Tab to it, another desk),
// pages down the left — the phone, its notifications, messages, its screen and apps, its camera
// and microphone — and a call card over them while one rings.
Scope {
    LazyLoader {
        active: PhoneLink.open

        FloatingWindow {
            id: win
            title: Shell.appTitle + " · " + I18n.t("Телефон", "Phone")
            visible: true
            color: Theme.face
            implicitWidth: 940
            implicitHeight: 660
            minimumSize: Qt.size(760, 520)
            onClosed: PhoneLink.open = false
            onVisibleChanged: if (!visible)
                PhoneLink.open = false

            readonly property int u: Theme.u
            property string page: "home"
            readonly property var dev: PhoneLink.device
            readonly property bool here: !!dev && dev.reachable
            onPageChanged: {
                if (page === "sms")
                    PhoneLink.send({
                        "cmd": "threads"
                    });
                if (page === "screen" && PhoneLink.linked && !PhoneLink.apps.length)
                    PhoneLink.send({
                        "cmd": "apps"
                    });
            }

            // ---- the pages ----
            Column {
                id: side
                x: win.u * 4
                y: win.u * 4
                width: win.u * 62
                spacing: win.u
                Repeater {
                    model: [["home", "phone", I18n.t("Телефон", "Phone")], ["notes", "bell", I18n.t("Уведомления", "Notifications") + (PhoneLink.notifications.length ? "  " + PhoneLink.notifications.length : "")], ["sms", "chat", I18n.t("Сообщения", "Messages")], ["screen", "monitor", I18n.t("Экран и приложения", "Screen and apps")], ["cam", "camera", I18n.t("Камера и микрофон", "Camera and mic")]]
                    PxButton {
                        required property var modelData
                        width: side.width
                        compact: true
                        icon: modelData[1]
                        text: modelData[2]
                        checked: win.page === modelData[0]
                        onClicked: win.page = modelData[0]
                    }
                }
            }
            PxText {
                anchors.left: side.left
                anchors.bottom: parent.bottom
                anchors.margins: win.u * 4
                width: side.width
                wrapMode: Text.Wrap
                kind: "tiny"
                dim: true
                text: PhoneLink.log
            }

            Item {
                id: body
                anchors.left: side.right
                anchors.leftMargin: win.u * 6
                anchors.right: parent.right
                anchors.rightMargin: win.u * 4
                anchors.top: callCard.visible ? callCard.bottom : parent.top
                anchors.topMargin: win.u * 4
                anchors.bottom: parent.bottom
                anchors.bottomMargin: win.u * 4

                // ---- the phone ----
                Column {
                    visible: win.page === "home"
                    width: parent.width
                    spacing: win.u * 4
                    PxText {
                        kind: "title"
                        text: win.dev ? win.dev.name : I18n.t("Телефон не связан", "No phone linked")
                    }
                    PxText {
                        width: parent.width
                        wrapMode: Text.Wrap
                        text: !win.dev ? I18n.t("Поставь KDE Connect на телефон и свяжи его с компьютером (Настройки → Отправить рядом).", "Install KDE Connect on the phone and pair it with this computer (Settings → Send nearby).") : !win.here ? I18n.t("Телефон не в сети: та же Wi-Fi и открытый KDE Connect.", "The phone isn't around: the same Wi-Fi and KDE Connect running.") : I18n.t("Заряд ", "Battery ") + win.dev.battery + "%" + (win.dev.charging ? I18n.t(" · заряжается", " · charging") : "") + (win.dev.network ? "  ·  " + win.dev.network + " " + "▮".repeat(Math.max(0, win.dev.signal)) : "")
                    }
                    Row {
                        spacing: win.u * 3
                        visible: win.here
                        PxButton {
                            icon: "bell"
                            text: I18n.t("Найти телефон (позвонить)", "Find the phone (ring it)")
                            onClicked: PhoneLink.send({
                                "cmd": "ring"
                            })
                        }
                    }
                    // adb: the screen, apps, the camera, answering calls
                    PxBox {
                        width: parent.width
                        height: adbCol.implicitHeight + win.u * 8
                        sunken: true
                        Column {
                            id: adbCol
                            x: win.u * 4
                            y: win.u * 4
                            width: parent.width - win.u * 8
                            spacing: win.u * 3
                            PxText {
                                font.bold: true
                                text: PhoneLink.linked ? I18n.t("Отладка по Wi-Fi: подключено · ", "Wireless debugging: connected · ") + PhoneLink.adb.serial : I18n.t("Отладка по Wi-Fi: не подключено", "Wireless debugging: not connected")
                            }
                            PxText {
                                visible: !PhoneLink.linked
                                width: parent.width
                                wrapMode: Text.Wrap
                                kind: "tiny"
                                text: I18n.t("Для экрана телефона, его приложений в окнах, камеры, микрофона и ответа на звонки. На телефоне: Настройки → Для разработчиков → Отладка по Wi-Fi → «Подключить с кодом». Впиши код сюда. Порт отладки открыт, пока включена эта настройка — выключай, когда не нужно.", "For the phone's screen, its apps in windows, the camera, the mic and answering calls. On the phone: Settings → Developer options → Wireless debugging → «Pair with code». Type the code here. The debugging port is open while that is on — turn it off when not needed.")
                            }
                            Row {
                                visible: !PhoneLink.linked
                                spacing: win.u * 3
                                PxField {
                                    id: code
                                    width: win.u * 50
                                    placeholder: I18n.t("Код из 6 цифр", "6-digit code")
                                    onAccepted: PhoneLink.send({
                                        "cmd": "pair",
                                        "code": text
                                    })
                                }
                                PxButton {
                                    accent: true
                                    text: I18n.t("Связать", "Pair")
                                    enabled: code.text.length >= 6
                                    onClicked: PhoneLink.send({
                                        "cmd": "pair",
                                        "code": code.text
                                    })
                                }
                                PxButton {
                                    text: I18n.t("Уже связан — подключить", "Paired before — connect")
                                    onClicked: PhoneLink.send({
                                        "cmd": "connect"
                                    })
                                }
                            }
                        }
                    }
                }

                // ---- notifications ----
                ListView {
                    visible: win.page === "notes"
                    anchors.fill: parent
                    clip: true
                    spacing: win.u * 3
                    model: PhoneLink.notifications
                    delegate: PxBox {
                        id: note
                        required property var modelData
                        width: ListView.view.width
                        height: noteCol.implicitHeight + win.u * 8
                        Column {
                            id: noteCol
                            x: win.u * 4
                            y: win.u * 4
                            width: parent.width - win.u * 20
                            spacing: win.u * 2
                            PxText {
                                kind: "tiny"
                                dim: true
                                text: note.modelData.app
                            }
                            PxText {
                                width: parent.width
                                font.bold: true
                                elide: Text.ElideRight
                                text: note.modelData.title
                            }
                            PxText {
                                width: parent.width
                                wrapMode: Text.Wrap
                                maximumLineCount: 6
                                text: note.modelData.text
                            }
                            Flow {
                                width: parent.width
                                spacing: win.u * 2
                                Repeater {
                                    model: note.modelData.actions
                                    PxButton {
                                        required property string modelData
                                        compact: true
                                        text: modelData
                                        onClicked: PhoneLink.send({
                                            "cmd": "action",
                                            "id": note.modelData.id,
                                            "action": modelData
                                        })
                                    }
                                }
                            }
                            PxField {
                                visible: !!note.modelData.replyId
                                width: parent.width
                                placeholder: I18n.t("Ответить… (Enter)", "Reply… (Enter)")
                                onAccepted: {
                                    PhoneLink.send({
                                        "cmd": "reply",
                                        "replyId": note.modelData.replyId,
                                        "text": text
                                    });
                                    text = "";
                                }
                            }
                        }
                        PxButton {
                            visible: note.modelData.dismissable
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: win.u * 3
                            compact: true
                            icon: "close"
                            onClicked: PhoneLink.send({
                                "cmd": "dismiss",
                                "id": note.modelData.id
                            })
                        }
                    }
                    PxText {
                        anchors.centerIn: parent
                        width: parent.width * 0.8
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        visible: !PhoneLink.notifications.length
                        dim: true
                        text: I18n.t("Уведомлений нет. Если они должны быть — на телефоне в KDE Connect разреши «Синхронизация уведомлений».", "No notifications. If there should be — allow «Notification sync» in KDE Connect on the phone.")
                    }
                }

                // ---- messages ----
                Item {
                    visible: win.page === "sms"
                    anchors.fill: parent
                    ListView {
                        id: threadList
                        width: win.u * 90
                        height: parent.height
                        clip: true
                        spacing: win.u
                        model: PhoneLink.threads
                        header: PxButton {
                            width: threadList.width
                            compact: true
                            icon: "plus"
                            text: I18n.t("Новое сообщение", "New message")
                            onClicked: PhoneLink.thread = {
                                "id": 0,
                                "messages": []
                            }
                        }
                        delegate: PxBox {
                            id: th
                            required property var modelData
                            width: threadList.width
                            height: thCol.implicitHeight + win.u * 4
                            sunken: !!PhoneLink.thread && PhoneLink.thread.id === modelData.thread
                            Column {
                                id: thCol
                                x: win.u * 3
                                y: win.u * 2
                                width: parent.width - win.u * 6
                                PxText {
                                    width: parent.width
                                    elide: Text.ElideRight
                                    font.bold: !th.modelData.read
                                    text: th.modelData.who
                                }
                                PxText {
                                    width: parent.width
                                    elide: Text.ElideRight
                                    kind: "tiny"
                                    dim: true
                                    text: th.modelData.body
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    PhoneLink.thread = {
                                        "id": th.modelData.thread,
                                        "messages": []
                                    };
                                    PhoneLink.send({
                                        "cmd": "thread",
                                        "id": th.modelData.thread
                                    });
                                }
                            }
                        }
                    }
                    Item {
                        anchors.left: threadList.right
                        anchors.leftMargin: win.u * 4
                        anchors.right: parent.right
                        height: parent.height
                        PxField {
                            id: toField
                            visible: !!PhoneLink.thread && PhoneLink.thread.id === 0
                            width: parent.width
                            placeholder: I18n.t("Номер телефона", "Phone number")
                        }
                        ListView {
                            id: msgs
                            anchors.top: toField.visible ? toField.bottom : parent.top
                            anchors.topMargin: win.u * 2
                            anchors.bottom: compose.top
                            anchors.bottomMargin: win.u * 2
                            width: parent.width
                            clip: true
                            spacing: win.u * 2
                            model: PhoneLink.thread ? PhoneLink.thread.messages : []
                            onCountChanged: positionViewAtEnd()
                            delegate: Item {
                                id: msg
                                required property var modelData
                                width: msgs.width
                                height: bubble.height
                                PxBox {
                                    id: bubble
                                    x: msg.modelData.mine ? parent.width - width : 0
                                    width: Math.min(parent.width * 0.75, msgText.implicitWidth + win.u * 8)
                                    height: msgText.implicitHeight + win.u * 6
                                    sunken: !msg.modelData.mine
                                    PxText {
                                        id: msgText
                                        x: win.u * 4
                                        y: win.u * 3
                                        width: Math.min(implicitWidth, msgs.width * 0.75 - win.u * 8)
                                        wrapMode: Text.Wrap
                                        text: msg.modelData.body
                                    }
                                }
                            }
                        }
                        PxText {
                            anchors.centerIn: msgs
                            width: msgs.width * 0.8
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.Wrap
                            visible: !PhoneLink.threads.length && !PhoneLink.thread
                            dim: true
                            text: I18n.t("Сообщений не видно. На телефоне разреши KDE Connect доступ к SMS и контактам.", "No messages to show. Allow KDE Connect SMS and contacts access on the phone.")
                        }
                        PxField {
                            id: compose
                            visible: !!PhoneLink.thread
                            anchors.bottom: parent.bottom
                            width: parent.width
                            placeholder: I18n.t("Сообщение… (Enter — отправить)", "Message… (Enter sends)")
                            onAccepted: {
                                if (!text.trim())
                                    return;
                                PhoneLink.send(PhoneLink.thread.id ? {
                                    "cmd": "send",
                                    "thread": PhoneLink.thread.id,
                                    "text": text
                                } : {
                                    "cmd": "send",
                                    "to": toField.text,
                                    "text": text
                                });
                                text = "";
                            }
                        }
                    }
                }

                // ---- the screen and the apps ----
                Item {
                    visible: win.page === "screen"
                    anchors.fill: parent
                    PxText {
                        visible: !PhoneLink.linked
                        width: parent.width
                        wrapMode: Text.Wrap
                        text: I18n.t("Нужна отладка по Wi-Fi: страница «Телефон» → «Связать».", "Wireless debugging is needed: the «Phone» page → «Pair».")
                    }
                    Row {
                        id: screenBar
                        visible: PhoneLink.linked
                        spacing: win.u * 3
                        PxButton {
                            accent: !PhoneLink.running("mirror")
                            icon: "monitor"
                            text: PhoneLink.running("mirror") ? I18n.t("Закрыть экран телефона", "Close the phone's screen") : I18n.t("Экран телефона", "The phone's screen")
                            onClicked: PhoneLink.send(PhoneLink.running("mirror") ? {
                                "cmd": "stop",
                                "key": "mirror"
                            } : {
                                "cmd": "mirror"
                            })
                        }
                        PxField {
                            id: appFilter
                            width: win.u * 70
                            icon: "search"
                            placeholder: I18n.t("Приложение", "App")
                        }
                        PxButton {
                            compact: true
                            icon: "refresh"
                            onClicked: PhoneLink.send({
                                "cmd": "apps"
                            })
                        }
                    }
                    PxText {
                        visible: PhoneLink.linked
                        anchors.top: screenBar.bottom
                        anchors.topMargin: win.u * 2
                        kind: "tiny"
                        dim: true
                        text: I18n.t("Клик — приложение телефона откроется своим окном (отдельный виртуальный экран, сам телефон свободен)", "Click: the phone's app opens as a window of its own (a separate virtual display, the phone stays free)")
                    }
                    GridView {
                        visible: PhoneLink.linked
                        anchors.top: screenBar.bottom
                        anchors.topMargin: win.u * 10
                        anchors.bottom: parent.bottom
                        width: parent.width
                        clip: true
                        cellWidth: Math.floor(width / Math.max(1, Math.floor(width / (win.u * 70))))
                        cellHeight: win.u * 14
                        model: PhoneLink.apps.filter(a => !a.system && (!appFilter.text || a.name.toLowerCase().includes(appFilter.text.toLowerCase())))
                        delegate: PxButton {
                            required property var modelData
                            width: GridView.view.cellWidth - win.u * 2
                            compact: true
                            checked: PhoneLink.running("app:" + modelData.package)
                            text: modelData.name
                            onClicked: PhoneLink.send(checked ? {
                                "cmd": "stop",
                                "key": "app:" + modelData.package
                            } : {
                                "cmd": "app",
                                "package": modelData.package,
                                "name": modelData.name
                            })
                        }
                    }
                }

                // ---- the camera and the microphone ----
                Column {
                    visible: win.page === "cam"
                    width: parent.width
                    spacing: win.u * 4
                    PxText {
                        width: parent.width
                        wrapMode: Text.Wrap
                        text: !PhoneLink.linked ? I18n.t("Нужна отладка по Wi-Fi: страница «Телефон» → «Связать».", "Wireless debugging is needed: the «Phone» page → «Pair».") : I18n.t("Камера телефона становится вебкамерой «Phone camera» для OBS, Discord и пузыря в записи; микрофон — «Микрофон_телефона».", "The phone's camera becomes the «Phone camera» webcam for OBS, Discord and the recording bubble; its mic becomes «Микрофон_телефона».")
                    }
                    Row {
                        visible: PhoneLink.linked && !PhoneLink.camDevice
                        spacing: win.u * 3
                        PxButton {
                            icon: "camera"
                            text: I18n.t("Настроить камеру (пароль администратора, один раз)", "Set up the camera (admin password, once)")
                            onClicked: PhoneLink.setupCamera()
                        }
                    }
                    Row {
                        visible: PhoneLink.linked && !!PhoneLink.camDevice
                        spacing: win.u * 3
                        PxButton {
                            accent: !PhoneLink.running("camera")
                            icon: "camera"
                            text: PhoneLink.running("camera") ? I18n.t("Выключить камеру", "Camera off") : I18n.t("Фронтальная камера", "Front camera")
                            onClicked: PhoneLink.send(PhoneLink.running("camera") ? {
                                "cmd": "stop",
                                "key": "camera"
                            } : {
                                "cmd": "camera",
                                "facing": "front"
                            })
                        }
                        PxButton {
                            visible: !PhoneLink.running("camera")
                            icon: "camera"
                            text: I18n.t("Основная камера", "Back camera")
                            onClicked: PhoneLink.send({
                                "cmd": "camera",
                                "facing": "back"
                            })
                        }
                    }
                    PxButton {
                        visible: PhoneLink.linked
                        accent: !PhoneLink.running("mic")
                        icon: "mic"
                        text: PhoneLink.running("mic") ? I18n.t("Выключить микрофон телефона", "Phone mic off") : I18n.t("Микрофон телефона", "Phone mic")
                        onClicked: PhoneLink.send(PhoneLink.running("mic") ? {
                            "cmd": "stop",
                            "key": "mic"
                        } : {
                            "cmd": "mic"
                        })
                    }
                }
            }

            // ---- a call coming in ----
            PxBox {
                id: callCard
                visible: !!PhoneLink.call
                anchors.left: side.right
                anchors.leftMargin: win.u * 6
                anchors.right: parent.right
                anchors.rightMargin: win.u * 4
                y: win.u * 4
                height: win.u * 22
                color: Theme.mix(Theme.face, Theme.accent, 0.2)
                Row {
                    x: win.u * 4
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: win.u * 4
                    PxIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: "phone"
                        pixel: Math.max(1, Math.round(win.u / 2))
                    }
                    PxText {
                        anchors.verticalCenter: parent.verticalCenter
                        font.bold: true
                        text: PhoneLink.call ? (PhoneLink.call.event === "talking" ? I18n.t("Разговор: ", "On a call: ") : I18n.t("Звонит ", "Calling: ")) + (PhoneLink.call.name || PhoneLink.call.number) : ""
                    }
                    PxButton {
                        visible: PhoneLink.linked && !!PhoneLink.call && PhoneLink.call.event === "ringing"
                        accent: true
                        text: I18n.t("Ответить", "Answer")
                        onClicked: PhoneLink.send({
                            "cmd": "answer"
                        })
                    }
                    PxButton {
                        visible: PhoneLink.linked
                        danger: true
                        text: I18n.t("Сбросить", "Hang up")
                        onClicked: {
                            PhoneLink.send({
                                "cmd": "hangup"
                            });
                            PhoneLink.call = null;
                        }
                    }
                }
            }
            RightClickGuard {}
        }
    }
}
