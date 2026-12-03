pragma ComponentBehavior: Bound

import QtQuick
import qs.config
import qs.services
import qs.widgets
import qs.modules.settings.views

// Settings' own look (the view "win11" by its old name; Config.settingsUi.view): a sunken strip
// on the left — the search, your account card, the categories with their tiles, the open one
// unfolding its pages like a tree; on the right a title plate (the page's tile in its
// category's colour, «Category ›» and the page's name big) and the page as raised cards in
// columns (PxGroup, PxCards: SettingsView.fluent). A category with several pages has a page of
// its own: its pages as cards (CategoryPage). Narrow, the strip keeps only the tiles and a
// magnifier; searching, it opens over the page with the field and what it finds. ↑↓ walk the
// categories (the page follows), → or Enter opens the first page of a category, ← goes back
// up to it.
Item {
    id: root

    required property var view              // SettingsView
    readonly property alias searchSlot: searchSlot
    readonly property alias resultsSlot: resultsSlot
    readonly property alias pageSlot: pageSlot
    readonly property bool sidebarVisible: true
    readonly property bool pixelLayout: view.pixelLayout
    readonly property bool narrow: width < Theme.u * 330
    // narrow and not searching: the tiles only
    property bool searchOpen: false
    readonly property bool rail: narrow && !searchOpen
    readonly property real railWidth: Theme.u * (pixelLayout ? 24 : 22)
    readonly property real navWidth: rail ? railWidth : narrow ? Math.min(Theme.u * 170, width - railWidth) : Math.floor(Math.min(Theme.u * 128, width * 0.29))
    readonly property string here: root.view.settingsNav.settingsPage
    readonly property string hereSection: root.view.sectionOf(here)

    function revealSearch() {
        if (narrow)
            searchOpen = true;
    }

    Connections {
        target: root.view
        function onSearchingChanged() {
            if (root.view.searching)
                root.searchOpen = true;
        }
        function onSearchFocusedChanged() {
            if (!root.view.searchFocused && root.view.query.trim() === "")
                root.searchOpen = false;
        }
    }
    // a page picked (a result, a tile): the page is what you want to see now
    Connections {
        target: root.view.settingsNav
        function onSettingsPageChanged() {
            root.searchOpen = false;
        }
    }

    function navKey(e) {
        if (e.key === Qt.Key_Down || e.key === Qt.Key_Up) {
            view.navSection(e.key === Qt.Key_Down ? 1 : -1);
            return true;
        }
        if (e.key === Qt.Key_Home || e.key === Qt.Key_End) {
            const list = view.navSections;
            view.openSection(e.key === Qt.Key_Home ? list[0] : list[list.length - 1]);
            return true;
        }
        if (e.key === Qt.Key_Right || e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
            // a category's own page → its first page; on a page → the next one of the category
            if (root.here.startsWith("cat:")) {
                const s = view.navSectionOf(root.here);
                if (s && s.pages.length) {
                    root.view.settingsNav.settingsPage = s.pages[0];
                    root.view.settingsNav.settingsSub = "";
                }
            } else
                view.navPage(1);
            return true;
        }
        if (e.key === Qt.Key_Left) {
            view.goUp();
            return true;
        }
        return false;
    }
    function go(mouse, id) {
        if (root.view.clickedNew(mouse, id))
            return;
        root.view.settingsNav.settingsPage = id;
        root.view.settingsNav.settingsSub = "";
        root.view.focusNav();
    }

    Rectangle {
        anchors.fill: parent
        z: 1
        visible: root.narrow && root.searchOpen
        color: Qt.alpha(Theme.shadow, Theme.dark ? 0.45 : 0.24)
        MouseArea {
            anchors.fill: parent
            onClicked: {
                root.view.setQuery("");
                root.view.focusNav();
            }
        }
    }

    component SelectionMark: Rectangle {
        readonly property real progress: root.pixelLayout && visible && !Motion.calm ? pageSlot.revealProgress : 1
        readonly property int step: Theme.u * 2
        width: Theme.u
        height: root.pixelLayout ? step * Math.max(1, Math.round((parent.height - Theme.gap) * progress / step)) : parent.height - Theme.gap
        anchors.verticalCenter: parent.verticalCenter
        color: Theme.accent
    }

    // ---- the strip on the left: the search, you, the categories ----
    Item {
        id: nav
        readonly property int inset: Theme.gap
        readonly property int labelStart: Theme.u * 16
        readonly property int tileSize: Theme.u * 10
        readonly property int rowInset: Theme.u * 3
        readonly property int listEnd: inset + (root.pixelLayout ? cats.scrollbarGutter : 0)
        property Item tipAnchor: null
        property string tipText: ""
        z: 2
        width: root.navWidth
        height: parent.height

        function railHint(anchor, text) {
            tipAnchor = anchor;
            tipText = text;
            railDelay.restart();
        }

        Timer {
            id: railDelay
            interval: 500
        }
        Loader {
            active: root.rail && nav.tipAnchor !== null && !railDelay.running
            sourceComponent: PxTip {
                anchorItem: nav.tipAnchor
                text: nav.tipText
                above: false
                visible: true
            }
        }

        // A lower surface for navigation, with a crisp boundary at the page.
        Rectangle {
            anchors.fill: parent
            anchors.margins: -Theme.u * 2
            anchors.rightMargin: 0
            color: Theme.mix(Theme.face, Theme.sunken, Theme.dark ? 0.62 : 0.4)
            Rectangle {
                anchors.right: parent.right
                width: Theme.u
                height: parent.height
                color: Theme.pixelDivider
            }
        }

        // the search field (SettingsView puts it here); narrow, a magnifier that widens it
        Item {
            id: searchSlot
            visible: !root.rail
            x: nav.inset
            y: nav.inset
            width: parent.width - x - nav.listEnd
            height: root.view.searchFieldHeight
        }
        PxButton {
            id: lens
            visible: root.rail
            y: nav.inset
            anchors.horizontalCenter: parent.horizontalCenter
            compact: true
            flat: true
            icon: "search"
            Accessible.name: I18n.t("Поиск настроек", "Search settings")
            onClicked: root.view.focusSearch(true)
        }

        // you: the avatar, the name — your account
        PxBox {
            id: you
            readonly property bool sel: root.hereSection === "account"
            flat: true
            bevel: Math.max(1, Math.floor(Theme.u / 2))
            visible: !root.view.searching
            x: root.rail ? (root.pixelLayout ? cats.scrollbarGutter : Theme.u * 2) : nav.inset
            y: (root.rail ? lens.y + lens.height : searchSlot.y + searchSlot.height) + Theme.gap
            width: parent.width - x - (root.rail ? x : nav.listEnd)
            height: root.rail ? (root.pixelLayout ? Theme.u * 20 : Theme.fit(20)) : Theme.fit(24)
            color: sel ? Theme.pixelSelected : youMouse.containsMouse ? Theme.pixelHover : Theme.face
            edgeColor: sel ? Theme.accent : Theme.pixelDivider
            PxBox {
                id: face
                x: root.rail ? Math.floor((parent.width - width) / 2) : nav.rowInset - you.inset
                anchors.verticalCenter: parent.verticalCenter
                width: root.rail && !root.pixelLayout ? Theme.u * 13 : nav.tileSize
                height: width
                color: Theme.accent2
                Image {
                    id: avatarPic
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
                    visible: avatarPic.status !== Image.Ready
                    anchors.centerIn: parent
                    name: "heart"
                    fill: "#ffffff"
                }
            }
            Column {
                visible: !root.rail
                anchors.left: face.right
                anchors.leftMargin: nav.labelStart - nav.rowInset - nav.tileSize
                anchors.right: parent.right
                anchors.rightMargin: nav.rowInset
                anchors.verticalCenter: parent.verticalCenter
                PxText {
                    width: parent.width
                    text: StartPrefs.userName
                    font.bold: true
                    elide: Text.ElideRight
                }
                PxText {
                    width: parent.width
                    text: root.view.labelOf(SettingsTree.accountPage)
                    kind: "tiny"
                    dim: true
                    elide: Text.ElideRight
                }
            }
            MouseArea {
                id: youMouse
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                cursorShape: Qt.PointingHandCursor
                onContainsMouseChanged: if (root.rail)
                    nav.railHint(containsMouse ? you : null, root.view.labelOf(SettingsTree.accountPage))
                onClicked: mouse => root.go(mouse, SettingsTree.accountPage)
            }
        }

        // the categories — the open one shows its pages — or what the search finds
        PxScroll {
            id: cats
            visible: !root.view.searching
            anchors.fill: parent
            anchors.topMargin: you.y + you.height + Theme.gap
            anchors.leftMargin: root.rail ? (root.pixelLayout ? scrollbarGutter : 0) : nav.inset
            anchors.rightMargin: root.rail ? 0 : nav.inset
            reserveScrollbar: root.pixelLayout
            compactScrollbar: root.pixelLayout && root.rail
            contentHeight: catCol.implicitHeight + Theme.u * 4

            Column {
                id: catCol
                width: parent.width
                spacing: Theme.u
                Repeater {
                    model: root.view.visibleSections
                    Column {
                        id: cat
                        required property var modelData
                        readonly property bool open: root.hereSection === modelData.id
                        // its pages under it, like a tree (a category of one page is that page)
                        readonly property bool tree: open && !root.rail && modelData.pages.length > 1
                        width: catCol.width

                        Rectangle {
                            id: categoryRow
                            readonly property bool picked: cat.open && (!cat.tree || root.here.startsWith("cat:"))
                            width: parent.width
                            height: root.pixelLayout && root.rail ? Theme.u * 17 : Theme.fit(17)
                            color: picked ? Theme.pixelSelected : catMouse.containsMouse ? Theme.pixelHover : "transparent"
                            border.width: (root.pixelLayout ? picked : cat.open) && root.view.navActive ? Math.max(1, Theme.u / 2) : 0
                            border.color: Theme.accent

                            SelectionMark {
                                visible: categoryRow.picked && (root.pixelLayout || !root.view.navActive)
                            }
                            SettingsTile {
                                x: root.rail ? Math.floor((parent.width - width) / 2) : nav.rowInset
                                anchors.verticalCenter: parent.verticalCenter
                                size: nav.tileSize
                                icon: cat.modelData.icon
                                tint: cat.modelData.tint
                            }
                            PxText {
                                visible: !root.rail
                                x: nav.labelStart
                                width: Math.max(0, cat.width - x - nav.rowInset - (catStar.visible ? catStar.width + Theme.u : 0))
                                anchors.verticalCenter: parent.verticalCenter
                                elide: Text.ElideRight
                                text: cat.modelData.label
                                font.bold: cat.open
                                color: Theme.text
                            }
                            // something new in it (services/SettingsNews); on the rail, on the tile's corner
                            NewStar {
                                id: catStar
                                visible: SettingsNews.sectionNew(cat.modelData)
                                x: root.rail ? Math.floor((parent.width + nav.tileSize - width) / 2) : parent.width - width - nav.rowInset
                                y: root.rail ? Theme.u : (parent.height - height) / 2
                            }
                            MouseArea {
                                id: catMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                cursorShape: Qt.PointingHandCursor
                                onContainsMouseChanged: if (root.rail)
                                    nav.railHint(containsMouse ? categoryRow : null, cat.modelData.label)
                                onClicked: mouse => {
                                    if (root.view.clickedNew(mouse, root.view.sectionTarget(cat.modelData)))
                                        return;
                                    root.view.openSection(cat.modelData);
                                    root.view.focusNav();
                                }
                            }
                        }
                        // The page rows share the selection edge; indentation marks their level.
                        Repeater {
                            model: cat.tree ? cat.modelData.pages : []
                            Item {
                                id: sub
                                required property string modelData
                                readonly property bool sel: root.here === modelData
                                readonly property int highlightStart: root.pixelLayout ? 0 : nav.labelStart - Theme.gap
                                width: cat.width
                                height: Theme.fit(15)
                                SelectionMark {
                                    visible: sub.sel
                                    x: sub.highlightStart
                                    z: 1
                                }
                                Rectangle {
                                    x: sub.highlightStart
                                    width: parent.width - x
                                    height: parent.height
                                    color: sub.sel ? Theme.pixelSelected : subMouse.containsMouse ? Theme.pixelHover : "transparent"
                                    border.width: root.pixelLayout && sub.sel && root.view.navActive ? Math.max(1, Theme.u / 2) : 0
                                    border.color: Theme.accent
                                    PxText {
                                        x: root.pixelLayout ? nav.labelStart + Theme.u * 3 : Theme.gap
                                        width: Math.max(0, parent.width - x - nav.rowInset - (subStar.visible ? subStar.width + Theme.u : 0))
                                        anchors.verticalCenter: parent.verticalCenter
                                        elide: Text.ElideRight
                                        text: root.view.labelOf(sub.modelData)
                                        font.bold: sub.sel
                                        color: sub.sel || subMouse.containsMouse ? Theme.text : Theme.textDim
                                    }
                                    NewStar {
                                        id: subStar
                                        visible: SettingsNews.pageNew(sub.modelData)
                                        x: parent.width - width - (root.pixelLayout ? nav.rowInset : Theme.u * 2)
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }
                                MouseArea {
                                    id: subMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: mouse => root.go(mouse, sub.modelData)
                                }
                            }
                        }
                    }
                }
            }
        }
        Item {
            id: resultsSlot
            anchors.fill: parent
            anchors.topMargin: searchSlot.y + searchSlot.height + Theme.gap
            anchors.leftMargin: nav.inset
            anchors.rightMargin: nav.inset
        }
    }

    // ---- the right side: the title plate, then the page ----
    Item {
        id: main
        // the page keeps its place when the search opens over it
        anchors.left: parent.left
        anchors.leftMargin: (root.narrow ? root.railWidth : root.navWidth) + Theme.gap
        anchors.right: parent.right
        height: parent.height

        // where you are: the page's tile, «Category › Page ›» small, the last one big
        readonly property var crumbs: root.view.crumbs
        readonly property var entry: root.view.currentPage
        Item {
            id: header
            x: Theme.gap
            width: parent.width - x * 2 - (root.pixelLayout && root.view.pageItem && root.view.pageItem.reserveScrollbar ? root.view.pageItem.scrollbarGutter : 0)
            height: Math.max(badge.height, titles.implicitHeight, undo.visible ? undo.height : newWin.height) + Theme.gap * 2
            SettingsTile {
                id: badge
                anchors.verticalCenter: parent.verticalCenter
                size: Theme.u * 17
                iconFill: 0.72
                icon: main.entry ? main.entry.icon || "gear" : "gear"
                tint: root.hereSection === "account" ? Theme.accent : String(root.here).startsWith("cat:") ? (root.view.navSectionOf(root.here) || {}).tint || Theme.accent : root.view.tintOf(root.view.currentId)
            }
            Column {
                id: titles
                anchors.left: badge.right
                anchors.leftMargin: Theme.gap
                anchors.right: undo.visible ? undo.left : newWin.left
                anchors.rightMargin: Theme.gap
                anchors.verticalCenter: parent.verticalCenter
                // the earlier crumbs, each a click back up
                Flow {
                    visible: main.crumbs.length > 1
                    width: parent.width
                    spacing: Theme.u * 2
                    Repeater {
                        model: main.crumbs.slice(0, -1)
                        PxText {
                            id: crumb
                            required property string modelData
                            required property int index
                            width: Math.min(implicitWidth, titles.width)
                            elide: Text.ElideRight
                            kind: "tiny"
                            text: modelData + " ›"
                            color: crumbMouse.containsMouse ? Theme.accent : Theme.textDim
                            MouseArea {
                                id: crumbMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.view.crumbClicked(crumb.index)
                            }
                        }
                    }
                }
                PxText {
                    width: parent.width
                    elide: Text.ElideRight
                    text: main.crumbs.length ? main.crumbs[main.crumbs.length - 1] : ""
                    kind: root.narrow ? "title" : "big"
                    font.bold: true
                }
            }
            // "Undo": the last change of a setting (Config.undo)
            PxButton {
                id: undo
                visible: Config.canUndo
                anchors.right: newWin.left
                anchors.rightMargin: Theme.gap
                maxWidth: Math.max(1, header.width / 3)
                anchors.verticalCenter: parent.verticalCenter
                compact: true
                icon: "refresh"
                text: root.narrow ? "" : I18n.t("Отменить", "Undo") + (main.width > Theme.u * 320 && SettingsKeys.loaded ? " " + SettingsKeys.stepLabel(Config.lastStep) : "")
                Accessible.name: I18n.t("Отменить последнее изменение", "Undo last change")
                onClicked: Config.undo()
            }
            // this page in one more window (Ctrl+N; a middle click on a category does the same)
            PxButton {
                id: newWin
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                compact: true
                flat: true
                icon: "window"
                Accessible.name: I18n.t("Открыть в новом окне", "Open in a new window")
                enabled: Shell.settingsMore.count < Shell.settingsMoreMax
                opacity: enabled ? 1 : 0.35
                onClicked: root.view.openNew()
            }
        }

        Item {
            id: pageSlot
            anchors.fill: parent
            anchors.topMargin: header.height

            readonly property string location: root.view.loc
            readonly property bool ready: root.view.pageUp
            readonly property bool animate: root.pixelLayout && visible && root.view.settingsNav.settingsOpen && !Motion.still
            property bool completed: false
            property bool revealPending: false
            property real revealProgress: 1
            readonly property real revealStart: Motion.calm ? 0.94 : 0.81
            opacity: revealStart + (1 - revealStart) * revealProgress

            // A page and its sub-page can change together. Fade once, after the new page is ready.
            onLocationChanged: {
                revealPending = animate && completed;
                if (revealPending)
                    Qt.callLater(reveal);
            }
            onReadyChanged: if (ready && revealPending)
                Qt.callLater(reveal)
            onAnimateChanged: if (!animate) {
                revealPending = false;
                firstFrame.stop();
                revealAnimation.stop();
                revealProgress = 1;
            }
            Component.onCompleted: completed = true

            function reveal() {
                if (!revealPending || !ready)
                    return;
                revealPending = false;
                revealAnimation.stop();
                revealProgress = 0;
                firstFrame.restart();
            }

            // Give a newly loaded page a frame to lay out before starting the fade clock.
            FrameAnimation {
                id: firstFrame
                onTriggered: {
                    if (currentFrame < 2)
                        return;
                    stop();
                    revealAnimation.start();
                }
            }

            NumberAnimation {
                id: revealAnimation
                target: pageSlot
                property: "revealProgress"
                from: 0
                to: 1
                duration: Motion.calm ? 90 : Theme.fast
                easing.type: Easing.OutQuad
            }
        }
    }
}
