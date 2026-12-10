pragma ComponentBehavior: Bound

import QtQuick
import qs.config
import qs.services

Column {
    id: root

    width: parent.width
    spacing: Theme.u * 4
    property string error: ""
    property string requested: ""
    property bool askWidgets: false
    readonly property bool switching: KeyProfile.pendingSkin !== ""
    readonly property string problem: error || KeyProfile.error

    function pick(skin) {
        if (skin === "desktop10" && Config.settingsUi.skin !== skin && !Config.desktop10Appearance.widgetsChosen) {
            askWidgets = true;
            revealLater.restart();
            return;
        }
        askWidgets = false;
        requested = skin;
        const result = GoldenGate.setSkin(skin);
        error = result === "ok" || result === "pending" ? "" : result;
        if (result === "ok" && Config.settingsUi.skin === skin)
            rememberChoice();
    }
    // the cards are taller than the page: what a click asks or answers must come into view
    function reveal(item) {
        for (let f = root.parent; f; f = f.parent) {
            // a page's own Flickable grows to its content; the one that scrolls is further up
            if (f.contentItem === undefined || f.contentY === undefined || !(f.contentHeight > f.height))
                continue;
            const y = item.mapToItem(f.contentItem, 0, 0).y;
            const bottom = y + item.height + Theme.u * 6;
            if (bottom > f.contentY + f.height)
                f.contentY = Math.max(0, Math.min(bottom - f.height, f.contentHeight - f.height));
            else if (y < f.contentY)
                f.contentY = y;
            return;
        }
    }
    Timer {
        id: revealLater
        interval: 60    // after the Column and the page around it have laid the question out
        onTriggered: root.reveal(question)
    }
    function rememberChoice() {
        Config.settingsUi.skinChosen = true;
        requested = "";
    }
    Connections {
        target: Config.settingsUi
        function onSkinChanged() {
            if (Config.settingsUi.skin === root.requested)
                root.rememberChoice();
        }
    }

    Flow {
        id: skins
        width: parent.width
        spacing: root.spacing
        readonly property int columns: Math.max(2, Math.floor((width + spacing) / (Theme.u * 92 + spacing)))
        Repeater {
            model: GoldenGate.skins
            SettingsSkinCard {
                required property string modelData
                objectName: "settings-skin-" + modelData
                skin: modelData
                enabled: !root.switching
                width: Math.min(Theme.u * 100, Math.floor((skins.width - skins.spacing * (skins.columns - 1)) / skins.columns))
                onPicked: root.pick(skin)
            }
        }
    }
    PxText {
        width: parent.width
        visible: text !== ""
        wrapMode: Text.Wrap
        color: root.problem && !root.switching ? Theme.danger : Theme.textDim
        text: root.switching ? I18n.t("Применяю профиль клавиш…", "Applying the keyboard profile…")
            : root.problem ? root.problem
            : !Niri.desktop10Probed ? I18n.t("Проверяю поддержку рабочего стола 10…", "Checking Desktop 10 support…")
            : !Niri.desktop10Supported ? I18n.t("Для рабочего стола 10 нужен совместимый angel-niri.", "Desktop 10 requires a compatible angel-niri.") : ""
        objectName: "settings-skin-status"
    }
    Column {
        id: question
        width: parent.width
        spacing: Theme.u * 3
        visible: root.askWidgets
        PxText {
            width: parent.width
            wrapMode: Text.Wrap
            text: I18n.t("Игра будет приостановлена; её прогресс сохранится для оригинальной темы angelOS.", "The game will pause; its progress remains saved for the original angelOS theme.")
        }
        PxText {
            width: parent.width
            wrapMode: Text.Wrap
            text: I18n.t("Оставить виджеты на рабочем столе 10? В других темах они сохранятся.", "Keep widgets on Desktop 10? They stay in your other themes.")
        }
        Row {
            spacing: Theme.u * 3
            PxButton {
                text: I18n.t("Скрыть виджеты", "Hide widgets")
                onClicked: {
                    Config.desktop10Appearance.showWidgets = false;
                    Config.desktop10Appearance.widgetsChosen = true;
                    root.askWidgets = false;
                    root.pick("desktop10");
                }
            }
            PxButton {
                text: I18n.t("Оставить", "Keep widgets")
                onClicked: {
                    Config.desktop10Appearance.showWidgets = true;
                    Config.desktop10Appearance.widgetsChosen = true;
                    root.askWidgets = false;
                    root.pick("desktop10");
                }
            }
        }
    }
}
