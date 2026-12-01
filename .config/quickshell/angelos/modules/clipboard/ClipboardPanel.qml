pragma ComponentBehavior: Bound

import QtQuick
import QtQml.Models
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.services
import qs.widgets
import "../../services/Links.js" as Links

// Clipboard history (Mod+V): type to filter, Enter or a click pastes into the window you were in
// (Shift+Enter only copies, services/Clipboard), Delete or the right-click menu removes,
// Ctrl+D or the star keeps an entry in Favourites (never dropped or cleared by "Clear").
// An entry with a link opens it in the mini island: the ↗ beside the star, or Ctrl+O.
PanelWindow {
    id: win

    screen: Shell.focusedScreen
    visible: Shell.clipboardOpen
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: Qt.alpha(Theme.shadow, 0.25)
    WlrLayershell.namespace: "angelos-clipboard"
    WlrLayershell.layer: WlrLayer.Overlay
    // takes input: the clipboard history: a click beside it closes it
    WlrLayershell.keyboardFocus: visible ? (Shell.dev ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive) : WlrKeyboardFocus.None

    readonly property var pages: [
        {label: I18n.t("Буфер", "Clipboard"), value: "clipboard"},
        {label: I18n.t("Эмодзи", "Emoji"), value: "emoji"},
        {label: I18n.t("Символы", "Symbols"), value: "symbols"}
    ]
    property string tab: "clipboard"
    readonly property bool historyTab: tab === "clipboard"
    property string query: ""
    property int current: 0
    property string kind: "all"          // all | text | image | fav
    // the history as rows filtered in C++ (SortFilterProxyModel): typing keeps the rows that still
    // match, so their pictures are not decoded again on every key
    readonly property var byKey: {
        const m = {};
        for (const h of Clipboard.history)
            m[Clipboard.key(h)] = h;
        return m;
    }
    readonly property int count: list.count
    function entryAt(i) {
        if (i < 0 || i >= shown.rowCount())
            return null;
        const src = shown.mapToSource(shown.index(i, 0)).row;
        return src < 0 ? null : byKey[rows.get(src).key] || null;
    }
    function hay(h) {
        return h.kind === "image" ? I18n.t("картинка", "image") + " image " + (h.mime || "") : String(h.text || "");
    }
    // brings `rows` to the history in place: moves, inserts and removes, never a reset
    function sync() {
        const want = Clipboard.history;
        for (let i = 0; i < want.length; i++) {
            const h = want[i];
            const k = Clipboard.key(h);
            let j = i;
            while (j < rows.count && rows.get(j).key !== k)
                j++;
            if (j === rows.count)
                rows.insert(i, {
                    "key": k,
                    "kind": h.kind || "text",
                    "fav": !!h.fav,
                    "hay": hay(h)
                });
            else {
                if (j !== i)
                    rows.move(j, i, 1);
                if (rows.get(i).fav !== !!h.fav)
                    rows.setProperty(i, "fav", !!h.fav);
            }
        }
        if (rows.count > want.length)
            rows.remove(want.length, rows.count - want.length);
    }
    Connections {
        target: Clipboard
        function onHistoryChanged() {
            win.sync();
        }
    }
    ListModel {
        id: rows
        // gives the model its roles before the filters look for them; sync() clears it
        ListElement {
            key: ""
            kind: ""
            fav: false
            hay: ""
        }
    }
    SortFilterProxyModel {
        id: shown
        model: rows
        filters: [
            RegExpFilter {
                roleName: "hay"
                enabled: win.historyTab
                regExp: new RegExp(win.query.replace(/[.*+?^${}()|[\]\\]/g, "\\$&"), "i")
            },
            ValueFilter {
                roleName: "kind"
                value: win.kind
                enabled: win.kind === "text" || win.kind === "image"
            },
            ValueFilter {
                roleName: "fav"
                value: true
                enabled: win.kind === "fav"
            }
        ]
    }
    function sizeLabel(h) {
        const parts = [];
        if (h.width && h.height)
            parts.push(h.width + "×" + h.height);
        if (h.bytes)
            parts.push(h.bytes > 1048576 ? (h.bytes / 1048576).toFixed(1) + I18n.t(" МБ", " MB") : Math.max(1, Math.round(h.bytes / 1024)) + I18n.t(" КБ", " KB"));
        parts.push(String(h.mime || "image").replace("image/", "").toUpperCase());
        return parts.join(" · ");
    }

    // the first web link of a text entry (a long one is looked at only at its start)
    function linkOf(entry) {
        if (!entry || entry.kind === "image")
            return "";
        const l = Links.scan(String(entry.text || "").slice(0, 2000)).find(x => x.kind === "url");
        return l ? l.url : "";
    }
    function openLink(entry) {
        const u = linkOf(entry);
        if (!u)
            return;
        Island.open(u);
        Shell.clipboardOpen = false;
    }
    function pick(entry, copyOnly) {
        if (!entry)
            return;
        if (copyOnly)
            Clipboard.copy(entry);
        else
            Clipboard.paste(entry);
        Shell.clipboardOpen = false;
    }

    // a row's right-click menu (issue #181): the row's own actions, "Delete" last
    function menuFor(entry) {
        const fav = Clipboard.isFav(entry);
        const items = [];
        if (Clipboard.pastes)
            items.push({
                "label": I18n.t("Вставить", "Paste"),
                "icon": "arrowRight",
                "keys": "Enter",
                "run": () => pick(entry, false)
            });
        items.push({
            "label": I18n.t("Скопировать", "Copy"),
            "icon": "document",
            "keys": Clipboard.pastes ? "Shift+Enter" : "Enter",
            "run": () => pick(entry, true)
        });
        if (linkOf(entry))
            items.push({
                "label": I18n.t("Открыть ссылку", "Open link"),
                "icon": "window",
                "keys": "Ctrl+O",
                "run": () => openLink(entry)
            });
        items.push({
            "label": fav ? I18n.t("Убрать из избранного", "Remove from Favourites") : I18n.t("В избранное", "Add to Favourites"),
            "icon": "star",
            "keys": "Ctrl+D",
            "run": () => Clipboard.toggleFav(entry)
        }, {
            "separator": true
        }, {
            "label": I18n.t("Удалить", "Delete"),
            "icon": "trash",
            "keys": "Delete",
            "run": () => {
                Clipboard.remove(entry);
                current = Math.min(current, Math.max(0, count - 1));
            }
        });
        return items;
    }

    function selectTab(value) {
        tab = value;
        tabs.currentValue = value;
        query = "";
        current = 0;
        field.text = "";
        field.focusField();
    }
    function cycleTab(back) {
        const index = pages.findIndex(p => p.value === tab);
        selectTab(pages[(index + (back ? pages.length - 1 : 1)) % pages.length].value);
    }
    function pickCurrent(copyOnly) {
        if (historyTab)
            pick(entryAt(current), copyOnly);
        else if (picker.item)
            picker.item.pickCurrent(copyOnly);
    }
    function pickerKey(event) {
        if (!picker.item)
            return false;
        switch (event.key) {
        case Qt.Key_Tab:
        case Qt.Key_Backtab:
            picker.item.cycleCategory(event.key === Qt.Key_Backtab || !!(event.modifiers & Qt.ShiftModifier));
            return true;
        case Qt.Key_Up:
        case Qt.Key_Down:
            picker.item.moveSelection(0, event.key === Qt.Key_Up ? -1 : 1);
            return true;
        case Qt.Key_Left:
        case Qt.Key_Right:
            // Keep the normal cursor keys while editing a search.
            if (query !== "" && !(event.modifiers & Qt.AltModifier))
                return false;
            picker.item.moveSelection(event.key === Qt.Key_Left ? -1 : 1, 0);
            return true;
        default:
            return false;
        }
    }

    // built when it opens (shell.qml: LazyLoader), so the first showing is the creation itself
    Component.onCompleted: {
        sync();
        if (visible)
            opened();
    }
    onVisibleChanged: {
        if (visible)
            opened();
        else {
            rowMenu.close();
            if (!Shell.clipboardOpen)
                Clipboard.rememberPickerTab(tab);
        }
    }
    function opened() {
        Clipboard.aim();
        kind = "all";
        kinds.currentValue = "all";
        selectTab(Clipboard.restorePickerTab());
    }

    MouseArea {
        anchors.fill: parent
        onClicked: Shell.clipboardOpen = false
    }

    BackgroundEffect.blurRegion: Config.appearance.blur ? blurRegion : null
    Region {
        id: blurRegion
        item: dialog
    }

    PxWindow {
        id: dialog
        anchors.centerIn: parent
        width: Theme.u * 230
        height: Theme.u * 250
        title: I18n.t("буфер_обмена.txt", "clipboard.txt")
        icon: "package"
        onCloseClicked: Shell.clipboardOpen = false

        MouseArea {
            anchors.fill: parent
        }

        PxSegmented {
            id: tabs
            width: parent.width
            spacing: Theme.gap
            model: win.pages
            currentValue: win.tab
            onActivated: value => win.selectTab(value)
        }

        PxField {
            id: field
            keepFocus: true
            y: tabs.height + Theme.gap
            width: win.historyTab ? parent.width - clearBtn.width - Theme.gap : parent.width
            icon: "search"
            placeholder: win.historyTab ? I18n.t("Поиск по буферу…", "Search clipboard…") : win.tab === "emoji" ? I18n.t("Поиск эмодзи…", "Search emoji…") : I18n.t("Поиск символов…", "Search symbols…")
            onEdited: {
                win.query = text;
                win.current = 0;
            }
            onAccepted: win.pickCurrent(false)
            onKeyPressed: e => {
                const shift = !!(e.modifiers & Qt.ShiftModifier);
                const ctrl = !!(e.modifiers & Qt.ControlModifier);
                const tabKey = e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab;
                const back = e.key === Qt.Key_Backtab || shift;
                if (e.key === Qt.Key_Escape) {
                    Shell.clipboardOpen = false;
                    e.accepted = true;
                } else if (ctrl && tabKey) {
                    win.cycleTab(back);
                    e.accepted = true;
                } else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && shift) {
                    win.pickCurrent(true);
                    e.accepted = true;
                } else if (!win.historyTab) {
                    e.accepted = win.pickerKey(e);
                } else if (e.key === Qt.Key_O && ctrl && win.count) {
                    win.openLink(win.entryAt(win.current));
                    e.accepted = true;
                } else if (e.key === Qt.Key_D && ctrl && win.count) {
                    Clipboard.toggleFav(win.entryAt(win.current));
                    e.accepted = true;
                } else if (tabKey) {
                    const order = ["all", "text", "image", "fav"];
                    win.kind = order[(order.indexOf(win.kind) + (back ? 3 : 1)) % 4];
                    kinds.currentValue = win.kind;   // PxSegmented keeps its own value after clicks
                    win.current = 0;
                    e.accepted = true;
                } else if ((e.key === Qt.Key_Down || e.key === Qt.Key_Up) && win.count) {
                    win.current = Math.max(0, Math.min(win.count - 1, win.current + (e.key === Qt.Key_Up ? -1 : 1)));
                    list.positionViewAtIndex(win.current, ListView.Contain);
                    e.accepted = true;
                } else if (e.key === Qt.Key_Delete && win.count) {
                    Clipboard.remove(win.entryAt(win.current));
                    win.current = Math.min(win.current, Math.max(0, win.count - 1));
                    e.accepted = true;
                }
            }
        }
        // "Clear" keeps favourites; on the Favourites tab it clears them, after a second click
        PxButton {
            id: clearBtn
            property bool armed: false
            visible: win.historyTab
            y: field.y
            anchors.right: parent.right
            height: field.height
            icon: "trash"
            text: armed ? I18n.t("ещё раз", "again") : ""
            checked: armed
            onClicked: {
                if (win.kind !== "fav") {
                    Clipboard.clear();
                } else if (armed) {
                    armed = false;
                    Clipboard.clearFavorites();
                } else {
                    armed = true;
                    disarm.restart();
                }
            }
            Timer {
                id: disarm
                interval: 3000
                onTriggered: clearBtn.armed = false
            }
        }

        PxSegmented {
            id: kinds
            visible: win.historyTab
            y: field.y + field.height + Theme.gap
            width: parent.width
            model: [
                {
                    "label": I18n.t("Всё", "All") + " · " + Clipboard.history.length,
                    "value": "all"
                },
                {
                    "label": I18n.t("Текст", "Text"),
                    "value": "text"
                },
                {
                    "label": I18n.t("Картинки", "Images") + " · " + Clipboard.imageCount,
                    "value": "image"
                },
                {
                    "label": "★ " + I18n.t("Избранное", "Favourites") + " · " + Clipboard.favCount,
                    "value": "fav"
                }
            ]
            currentValue: win.kind
            onActivated: v => {
                win.kind = v;
                win.current = 0;
                field.focusField();
            }
        }

        Loader {
            id: picker
            active: !win.historyTab
            y: field.y + field.height + Theme.gap
            width: parent.width
            height: parent.height - y
            sourceComponent: ClipboardPicker {
                emoji: win.tab === "emoji"
                query: win.query
                onFocusSearch: field.focusField()
                onPicked: (glyph, copyOnly) => win.pick(glyph, copyOnly)
            }
        }

        PxBox {
            visible: win.historyTab
            y: kinds.y + kinds.height + Theme.gap
            width: parent.width
            height: parent.height - y
            sunken: true
            color: Qt.alpha(Theme.sunken, 0.75)

            PxText {
                visible: win.count === 0
                anchors.centerIn: parent
                width: parent.width - Theme.u * 20
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: win.kind === "fav" ? I18n.t("здесь живут записи со звёздочкой — нажми ★ у записи или Ctrl+D", "Starred entries live here: press ★ on an entry or Ctrl+D") : I18n.t("пусто… скопируй что-нибудь ♡", "Nothing here… copy something ♡")
                dim: true
            }

            ListView {
                id: list
                anchors.fill: parent
                anchors.margins: Theme.u * 2
                clip: true
                model: shown
                boundsBehavior: Flickable.StopAtBounds
                delegate: Rectangle {
                    id: item
                    required property string key
                    readonly property var entry: win.byKey[key] || ({})
                    required property int index
                    readonly property bool sel: index === win.current
                    readonly property bool isImage: item.entry.kind === "image"
                    readonly property string link: win.linkOf(item.entry)
                    readonly property bool video: VideoGrab.grabbable(link)
                    readonly property bool overGrab: grabMouse.containsMouse || soundMouse.containsMouse
                    width: list.width
                    height: isImage ? (sel ? Theme.u * 70 : Theme.u * 44) : txt.implicitHeight + Theme.u * 6
                    color: sel ? Theme.select : m.containsMouse ? Theme.mix(Theme.face, Theme.accent, 0.12) : "transparent"
                    Behavior on height {
                        NumberAnimation {
                            duration: Motion.ms(Theme.fast)
                            easing.type: Easing.OutCubic
                        }
                    }
                    // checkerboard behind transparent pictures
                    Rectangle {
                        id: frame
                        visible: item.isImage
                        x: Theme.u * 3
                        y: Theme.u * 3
                        width: Math.min(parent.width * 0.62, (parent.height - Theme.u * 6) * Math.max(0.6, Math.min(2.4, preview.ratio)))
                        height: parent.height - Theme.u * 6
                        color: Theme.sunken
                        border.width: Math.max(1, Theme.u / 2)
                        border.color: item.sel ? Theme.selectText : Theme.lo
                        clip: true
                        Image {
                            id: preview
                            readonly property real ratio: item.entry.width && item.entry.height ? item.entry.width / item.entry.height : (implicitHeight > 0 ? implicitWidth / implicitHeight : 1.6)
                            anchors.fill: parent
                            anchors.margins: parent.border.width
                            source: item.isImage ? "file://" + item.entry.path : ""
                            // never decode a full-size screenshot for a thumbnail
                            sourceSize.width: Math.ceil(list.width * 0.62)
                            sourceSize.height: Theme.u * 70
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            cache: false
                            smooth: true
                            mipmap: true
                        }
                        PxText {
                            anchors.centerIn: parent
                            visible: preview.status === Image.Error
                            text: I18n.t("файл удалён", "file missing")
                            kind: "tiny"
                            dim: true
                        }
                    }
                    Column {
                        visible: item.isImage
                        anchors.left: frame.right
                        anchors.leftMargin: Theme.u * 4
                        anchors.right: parent.right
                        anchors.rightMargin: Theme.u * 5 + star.width
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Theme.u
                        Row {
                            spacing: Theme.u * 2
                            PxIcon {
                                name: "image"
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            PxText {
                                text: I18n.t("Картинка", "Image")
                                color: item.sel ? Theme.selectText : Theme.text
                                font.bold: true
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }
                        PxText {
                            width: parent.width
                            text: win.sizeLabel(item.entry)
                            kind: "tiny"
                            wrapMode: Text.Wrap
                            color: item.sel ? Theme.selectText : Theme.textDim
                        }
                        PxText {
                            visible: item.sel
                            width: parent.width
                            text: Clipboard.pastes ? I18n.t("Enter — вставить, Shift+Enter — только скопировать", "Enter: paste, Shift+Enter: copy only") : I18n.t("Enter — скопировать", "Enter: copy")
                            kind: "tiny"
                            wrapMode: Text.Wrap
                            color: item.sel ? Theme.selectText : Theme.textDim
                        }
                    }
                    PxText {
                        id: txt
                        visible: !item.isImage
                        x: Theme.u * 4
                        width: parent.width - Theme.u * 8 - star.width - (item.link ? linkBtn.width : 0) - (item.video ? grabBtns.width : 0)
                        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                        text: String(item.entry.text || "").replace(/\s+/g, " ").slice(0, 300)
                        maximumLineCount: 2
                        wrapMode: Text.WrapAnywhere
                        elide: Text.ElideRight
                        color: item.sel ? Theme.selectText : Theme.text
                    }
                    MouseArea {
                        id: m
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton) {
                                win.current = item.index;
                                const p = mapToItem(null, mouse.x, mouse.y);
                                rowMenu.popup(win.menuFor(item.entry), "", p.x, p.y);
                            } else
                                win.pick(item.entry, !!(mouse.modifiers & Qt.ShiftModifier));
                        }
                    }
                    // ↗ opens its link in the mini island: on the row under the mouse or the selection
                    Item {
                        id: linkBtn
                        anchors.right: star.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: Theme.u * 12
                        height: Theme.u * 12
                        visible: !!item.link && (m.containsMouse || openMouse.containsMouse || starMouse.containsMouse || item.overGrab || item.sel)
                        PxIcon {
                            anchors.centerIn: parent
                            name: "window"
                            ink: item.sel ? Theme.selectText : (Theme.dark ? Theme.text : Theme.edge)
                            scale: openMouse.containsMouse ? 1.2 : 1
                        }
                        MouseArea {
                            id: openMouse
                            anchors.fill: parent
                            anchors.margins: -Theme.u
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.openLink(item.entry)
                        }
                    }
                    // ⇩ a video's link: the video (up to 1080p) or ♪ its sound into ~/Downloads (services/VideoGrab)
                    Row {
                        id: grabBtns
                        anchors.right: linkBtn.left
                        anchors.verticalCenter: parent.verticalCenter
                        visible: item.video && (m.containsMouse || openMouse.containsMouse || starMouse.containsMouse || item.overGrab || item.sel)
                        Item {
                            width: Theme.u * 12
                            height: Theme.u * 12
                            PxIcon {
                                anchors.centerIn: parent
                                name: "download"
                                ink: item.sel ? Theme.selectText : (Theme.dark ? Theme.text : Theme.edge)
                                scale: grabMouse.containsMouse ? 1.2 : 1
                            }
                            MouseArea {
                                id: grabMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    VideoGrab.grab(item.link, false);
                                    Shell.clipboardOpen = false;
                                }
                            }
                        }
                        Item {
                            width: Theme.u * 12
                            height: Theme.u * 12
                            PxIcon {
                                anchors.centerIn: parent
                                name: "music"
                                ink: item.sel ? Theme.selectText : (Theme.dark ? Theme.text : Theme.edge)
                                scale: soundMouse.containsMouse ? 1.2 : 1
                            }
                            MouseArea {
                                id: soundMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    VideoGrab.grab(item.link, true);
                                    Shell.clipboardOpen = false;
                                }
                            }
                        }
                    }
                    // ★ keeps it: shown on favourites, and on the row under the mouse or the selection
                    Item {
                        id: star
                        anchors.right: parent.right
                        anchors.rightMargin: Theme.u * 2
                        anchors.verticalCenter: parent.verticalCenter
                        width: Theme.u * 12
                        height: Theme.u * 12
                        visible: item.entry.fav || m.containsMouse || starMouse.containsMouse || item.sel
                        PxIcon {
                            anchors.centerIn: parent
                            name: "star"
                            hollow: !item.entry.fav
                            fill3: item.entry.fav ? Theme.accent3 : Theme.accent4
                            ink: item.sel ? Theme.selectText : (Theme.dark ? Theme.text : Theme.edge)
                            scale: starMouse.containsMouse ? 1.2 : 1
                        }
                        MouseArea {
                            id: starMouse
                            anchors.fill: parent
                            anchors.margins: -Theme.u * 2
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Clipboard.toggleFav(item.entry)
                        }
                    }
                }
            }
        }
    }

    PxMenu {
        id: rowMenu
        parentWindow: win
        kind: "panel"
    }

    RightClickGuard {}
}
