pragma ComponentBehavior: Bound

import QtQuick
import qs.config
import qs.services
import qs.widgets

// Desktop 10's search flyout itself (Desktop10Search hosts it over the screen): the tabs, the
// apps used most before anything is typed, the results grouped under «Best match» with the
// picked one described on the right and what can be done with it, and — unless the typing
// happens in the taskbar's box (boxOnBar) — the box at its foot. The search is services/Search.
Rectangle {
    id: root

    property bool boxOnBar: false
    property string screenName: ""
    // a right click: the overlay opens the menu (items, the item clicked, x, y in it)
    signal menuAsked(var items, Item item, real x, real y)
    // the text was set from here (a prefill, a reset): the boxes show it
    signal textReset(string text)
    // the typing is in the overlay's box over the taskbar: it should take the keyboard
    signal focusWanted
    function focusInput() {
        if (boxOnBar)
            focusWanted();
        else
            footInput.focusText();
    }
    readonly property alias query: body.query
    function reset(text) {
        typing.stop();
        body.reset(text);
    }
    // the results follow the typing a moment after the last key (every key rebuilt them all —
    // fast typing lagged, 10.12); the first letter and an emptied box at once, Enter takes
    // what was typed
    property string typedText: ""
    function typed(text) {
        typedText = text;
        if (body.query.trim() === "" || text.trim() === "")
            applyTyped();
        else
            typing.restart();
    }
    function applyTyped() {
        typing.stop();
        body.query = typedText;
        body.current = 0;
        list.positionViewAtBeginning();
    }
    Timer {
        id: typing
        interval: 70
        onTriggered: root.applyTyped()
    }
    function key(e) {
        if (typing.running)
            applyTyped();
        body.key(e);
    }

    color: Theme.desktop10Flyout
    border.width: 1
    border.color: Theme.dark ? "#3c3c3c" : "#c4c4c4"

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
    }

    Item {
        id: body
        anchors.fill: parent
        anchors.margins: 1

        property string query: ""
        property string tab: "all"
        property int current: 0
        readonly property bool searching: query.trim() !== ""
        readonly property var tabs: [
            {"id": "all", "label": I18n.t("Все", "All")},
            {"id": "apps", "label": I18n.t("Приложения", "Apps")},
            {"id": "docs", "label": I18n.t("Документы", "Documents")},
            {"id": "settings", "label": I18n.t("Параметры", "Settings")}
        ]
        function inTab(r) {
            return tab === "all" || (tab === "apps" ? r.kind === "app" : tab === "docs" ? r.kind === "file" : r.kind === "setting");
        }
        readonly property var hits: searching ? StartApps.searchAll(query, 60).filter(r => inTab(r)) : []
        function groupOf(r) {
            return r.kind === "app" ? "apps" : r.kind === "setting" ? "settings" : r.kind === "file" ? "docs" : "other";
        }
        readonly property var groupNames: ({
                "apps": I18n.t("Приложения", "Apps"),
                "settings": I18n.t("Параметры", "Settings"),
                "docs": I18n.t("Документы", "Documents"),
                "other": I18n.t("Другое", "Other")
            })
        // the rows: «Best match» first, then the rest by kind; {head} rows between, `n` the
        // selectable ones' order
        readonly property var rows: {
            const out = [];
            if (!hits.length)
                return out;
            let n = 0;
            out.push({"head": I18n.t("Лучшее соответствие", "Best match")});
            out.push({"r": hits[0], "n": n++, "best": true});
            for (const g of ["apps", "settings", "docs", "other"]) {
                const of = hits.slice(1).filter(r => groupOf(r) === g).slice(0, 8);
                if (!of.length)
                    continue;
                out.push({"head": groupNames[g]});
                for (const r of of)
                    out.push({"r": r, "n": n++});
            }
            return out;
        }
        readonly property var picks: rows.filter(x => !!x.r)
        readonly property var picked: picks[Math.max(0, Math.min(current, picks.length - 1))] ? picks[Math.max(0, Math.min(current, picks.length - 1))].r : null
        // the apps used most, before anything is typed
        readonly property var topApps: {
            const use = Config.launcher.usage || {};
            const used = StartApps.apps.filter(a => (use[a.id] || 0) > 0).sort((a, b) => (use[b.id] || 0) - (use[a.id] || 0));
            const rest = StartApps.pinned.filter(a => !used.includes(a));
            return used.concat(rest).slice(0, 6);
        }

        function reset(text) {
            tab = "all";
            current = 0;
            query = text || "";
            root.textReset(query);
            list.positionViewAtBeginning();
        }
        function kindLabel(r) {
            return !r ? "" : r.kind === "app" ? I18n.t("Приложение", "App") : r.kind === "file" ? (r.file && r.file.isDir ? I18n.t("Папка", "Folder") : I18n.t("Файл", "File")) : r.kind === "setting" ? I18n.t("Параметр", "Setting") : r.kind === "calc" ? I18n.t("Калькулятор", "Calculator") : r.kind === "action" ? I18n.t("Действие", "Action") : r.kind === "vault" ? I18n.t("Пароль", "Password") : I18n.t("Таймер", "Timer");
        }
        function iconOf(r) {
            return r.kind === "calc" ? "calcResult" : r.kind === "setting" ? "gear" : r.kind === "action" ? (r.icon || "action") : r.kind === "vault" ? "password" : r.kind === "timer" || r.kind === "timerItem" ? "timer" : r.icon || "search";
        }
        function activate(r) {
            if (!r)
                return;
            if (r.keep) {
                r.run();
                return;
            }
            if (r.kind === "calc" && !(r.calc && r.calc.copy)) {
                r.run();
                return;
            }
            Shell.closeSearch();
            Qt.callLater(r.run);
        }
        function launch(app) {
            Shell.closeSearch();
            Qt.callLater(() => StartApps.launch(app));
        }
        // what can be done with it: the preview's list, the right click's menu
        function actionsOf(r) {
            if (!r)
                return [];
            if (r.kind === "app")
                return StartApps.menuFor(r.app, () => body.activate(r)).concat([StartApps.taskPinEntry(r.app.id)]);
            if (r.kind === "file")
                return StartApps.fileMenuFor(() => {
                    Shell.closeSearch();
                    Qt.callLater(() => FileSearch.reveal(r.file));
                }, () => body.activate(r)).reverse();
            if (r.kind === "calc")
                return [{"label": I18n.t("Копировать", "Copy"), "icon": "copy", "run": () => body.activate(r)}];
            return [{"label": I18n.t("Открыть", "Open"), "icon": "external", "run": () => body.activate(r)}];
        }
        function move(d) {
            if (!picks.length)
                return;
            current = Math.max(0, Math.min(picks.length - 1, current + d));
            const at = rows.findIndex(x => x.r && x.n === current);
            list.positionViewAtIndex(at, ListView.Contain);
        }
        function key(e) {
            if (e.key === Qt.Key_Escape) {
                Shell.closeSearch();
            } else if (e.key === Qt.Key_Down) {
                move(1);
            } else if (e.key === Qt.Key_Up) {
                move(-1);
            } else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
                activate(picked);
            } else if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) {
                const i = tabs.findIndex(t => t.id === tab);
                tab = tabs[(i + (e.key === Qt.Key_Backtab ? tabs.length - 1 : 1)) % tabs.length].id;
                current = 0;
            } else if (e.key === Qt.Key_Super_L || e.key === Qt.Key_Super_R) {
                Shell.openStart(root.screenName);
            } else {
                return;
            }
            e.accepted = true;
        }

        // ---- the tabs ----
        Row {
            id: tabRow
            x: 12
            height: 48
            spacing: 4
            Repeater {
                model: body.tabs
                Item {
                    id: tabItem
                    required property var modelData
                    readonly property bool on: body.tab === modelData.id
                    width: tabText.implicitWidth + 20
                    height: tabRow.height
                    Rectangle {
                        anchors.fill: parent
                        color: tabMouse.containsMouse ? Qt.alpha(Theme.text, 0.08) : "transparent"
                    }
                    PxText {
                        id: tabText
                        anchors.centerIn: parent
                        text: tabItem.modelData.label
                        color: tabItem.on ? Theme.text : Theme.textDim
                    }
                    Rectangle {
                        visible: tabItem.on
                        anchors.bottom: parent.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: parent.width - 12
                        height: 2
                        color: Theme.accent
                    }
                    MouseArea {
                        id: tabMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            body.tab = tabItem.modelData.id;
                            body.current = 0;
                            root.focusInput();
                        }
                    }
                }
            }
        }
        Rectangle {
            y: tabRow.height
            width: parent.width
            height: 1
            color: Qt.alpha(Theme.text, 0.1)
        }

        Item {
            id: content
            y: tabRow.height + 1
            width: parent.width
            height: parent.height - y - (root.boxOnBar ? 0 : footField.height)

            // nothing typed: the apps used most and what can be typed
            Column {
                visible: !body.searching
                x: 20
                y: 20
                width: parent.width - 40
                spacing: 12
                PxText {
                    text: I18n.t("Лучшие приложения", "Top apps")
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                }
                Row {
                    spacing: 4
                    Repeater {
                        model: body.searching ? [] : body.topApps
                        Rectangle {
                            id: top
                            required property var modelData
                            width: 100
                            height: 100
                            color: topMouse.pressed ? Qt.alpha(Theme.text, 0.16) : topMouse.containsMouse ? Qt.alpha(Theme.text, 0.12) : Qt.alpha(Theme.text, 0.06)
                            AppIcon {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: 18
                                iconName: top.modelData.icon || ""
                                appId: top.modelData.id || ""
                                size: 36
                            }
                            PxText {
                                x: 6
                                width: parent.width - 12
                                y: 66
                                horizontalAlignment: Text.AlignHCenter
                                text: top.modelData.name || ""
                                font.pixelSize: 12
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }
                            MouseArea {
                                id: topMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: m => {
                                    if (m.button === Qt.RightButton)
                                        root.menuAsked(StartApps.menuFor(top.modelData, () => body.launch(top.modelData)).concat([StartApps.taskPinEntry(top.modelData.id)]), topMouse, m.x, m.y);
                                    else
                                        body.launch(top.modelData);
                                }
                            }
                        }
                    }
                }
                Item {
                    width: 1
                    height: 12
                }
                PxText {
                    width: parent.width
                    wrapMode: Text.Wrap
                    text: I18n.t("Введите имя приложения, файла или параметра. Работают и примеры вроде «2+2», «10 км в милях» или «5м чай» — таймер.", "Type the name of an app, a file or a setting. Things like “2+2”, “10 km in mi” or “5m tea” (a timer) work too.")
                    color: Theme.textDim
                }
            }

            PxText {
                visible: body.searching && body.rows.length === 0
                anchors.centerIn: parent
                text: I18n.t("Ничего не нашлось", "No results")
                color: Theme.textDim
            }

            // the results, grouped
            ListView {
                id: list
                visible: body.searching
                width: Math.round(parent.width * 0.52)
                height: parent.height
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                topMargin: 6
                reuseItems: true
                model: body.searching ? body.rows : []
                delegate: Item {
                    id: line
                    required property var modelData
                    readonly property bool head: !!modelData.head
                    readonly property bool best: !!modelData.best
                    readonly property bool sel: !head && modelData.n === body.current
                    width: list.width
                    height: head ? 34 : best ? 64 : 40
                    PxText {
                        visible: line.head
                        x: 20
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 6
                        text: line.modelData.head || ""
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }
                    Rectangle {
                        visible: !line.head
                        anchors.fill: parent
                        color: line.sel ? Qt.alpha(Theme.accent, Theme.dark ? 0.45 : 0.25) : rowMouse.containsMouse ? Qt.alpha(Theme.text, 0.08) : "transparent"
                    }
                    StartGlyph {
                        visible: !line.head
                        x: 16
                        anchors.verticalCenter: parent.verticalCenter
                        width: line.best ? 40 : 28
                        height: width
                        app: !line.head && line.modelData.r.kind === "app" ? line.modelData.r.app : null
                        file: !line.head && line.modelData.r.kind === "file" ? line.modelData.r.file : null
                        icon: line.head ? "" : body.iconOf(line.modelData.r)
                        appSize: line.best ? 32 : 24
                        pixelIcon.pixel: 2
                        pixelIcon.ink: Theme.text
                    }
                    Column {
                        visible: !line.head
                        x: line.best ? 68 : 56
                        width: parent.width - x - 12
                        anchors.verticalCenter: parent.verticalCenter
                        PxText {
                            width: parent.width
                            elide: Text.ElideRight
                            maximumLineCount: 1
                            text: line.head ? "" : line.modelData.r.kind === "calc" ? line.modelData.r.calc.title : line.modelData.r.title
                            font.pixelSize: line.best ? 15 : 13
                        }
                        PxText {
                            visible: line.best || (!line.head && line.modelData.r.kind === "file")
                            width: parent.width
                            elide: Text.ElideMiddle
                            maximumLineCount: 1
                            text: line.head ? "" : line.best ? body.kindLabel(line.modelData.r) : line.modelData.r.kind === "file" && line.modelData.r.file ? FileSearch.where(line.modelData.r.file) : ""
                            font.pixelSize: 12
                            color: Theme.textDim
                        }
                    }
                    MouseArea {
                        id: rowMouse
                        visible: !line.head
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onEntered: body.current = line.modelData.n
                        onClicked: m => {
                            if (m.button === Qt.RightButton)
                                root.menuAsked(body.actionsOf(line.modelData.r), rowMouse, m.x, m.y);
                            else
                                body.activate(line.modelData.r);
                        }
                    }
                }
            }
            SmoothWheel {
                anchors.fill: list
                flick: list
                step: 108
            }

            // the one picked, described, with what can be done with it
            Rectangle {
                visible: body.searching && !!body.picked
                x: list.width
                width: parent.width - x
                height: parent.height
                color: Qt.alpha(Theme.text, Theme.dark ? 0.04 : 0.03)
                Column {
                    x: 24
                    y: 28
                    width: parent.width - 48
                    spacing: 6
                    StartGlyph {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 72
                        height: 72
                        app: body.picked && body.picked.kind === "app" ? body.picked.app : null
                        file: body.picked && body.picked.kind === "file" ? body.picked.file : null
                        icon: body.picked ? body.iconOf(body.picked) : ""
                        appSize: 64
                        thumbSize: 72
                        pixelIcon.pixel: 6
                        pixelIcon.ink: Theme.text
                    }
                    Item {
                        width: 1
                        height: 6
                    }
                    PxText {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        text: !body.picked ? "" : body.picked.kind === "calc" ? body.picked.calc.title : body.picked.title
                        font.pixelSize: 20
                    }
                    PxText {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: body.kindLabel(body.picked)
                        font.pixelSize: 12
                        color: Theme.textDim
                    }
                    PxText {
                        visible: text !== ""
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        maximumLineCount: 3
                        elide: Text.ElideRight
                        text: !body.picked ? "" : body.picked.kind === "file" ? FileSearch.where(body.picked.file) : body.picked.kind === "calc" ? (body.picked.calc.subtitle || "") : (body.picked.sub || "")
                        font.pixelSize: 12
                        color: Theme.textDim
                    }
                    Item {
                        width: 1
                        height: 10
                    }
                    Rectangle {
                        width: parent.width
                        height: 1
                        color: Qt.alpha(Theme.text, 0.12)
                    }
                    Repeater {
                        model: body.actionsOf(body.picked)
                        Rectangle {
                            id: act
                            required property var modelData
                            width: parent.width
                            height: 36
                            color: actMouse.containsMouse ? Qt.alpha(Theme.text, 0.08) : "transparent"
                            PxIcon {
                                x: 8
                                anchors.verticalCenter: parent.verticalCenter
                                name: act.modelData.icon || "external"
                                pixel: 2
                                ink: Theme.text
                            }
                            PxText {
                                x: 40
                                width: parent.width - x - 8
                                anchors.verticalCenter: parent.verticalCenter
                                elide: Text.ElideRight
                                text: act.modelData.label
                            }
                            MouseArea {
                                id: actMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: act.modelData.run()
                            }
                        }
                    }
                }
            }
        }

        // the typing, at the foot when the box isn't on the taskbar (Desktop10Search types in
        // the taskbar's box otherwise)
        Rectangle {
            id: footField
            visible: !root.boxOnBar
            anchors.bottom: parent.bottom
            width: parent.width
            height: root.boxOnBar ? 0 : 48
            color: Theme.dark ? "#2b2b2b" : "#ffffff"
            Rectangle {
                width: parent.width
                height: 1
                color: Qt.alpha(Theme.text, 0.12)
            }
            Desktop10SearchInput {
                id: footInput
                anchors.fill: parent
                panel: root
            }
        }
    }
}
