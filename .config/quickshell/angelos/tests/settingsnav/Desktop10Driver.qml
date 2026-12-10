pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import qs.config
import qs.services
import qs.modules.settings

Scope {
    id: root

    property int step: 0
    property int failures: 0
    property real deadline: 0
    property bool capturing: false
    property bool runningAction: false
    readonly property var view: Shell.settingsView
    readonly property string defaultWall: Config.home + "/Pictures/AngelOS/03-principality/wall-1-night.png"
    readonly property string customWall: Config.home + "/custom.png"
    readonly property string removeWall: Config.home + "/remove.png"
    readonly property string output: "TEST-1"

    SettingsWindow {
        id: settings
        implicitWidth: 1180
        implicitHeight: 680
    }
    TestEvent { id: event }
    // A real Qt image exercises decode and the resolver without a Wayland layer surface.
    Image {
        id: wallpaper
        visible: false
        readonly property string path: Wallpapers.resolve(root.output, 1)
        source: path ? "file://" + Wallpapers.display(path) : ""
        sourceSize: Qt.size(480, 270)
        asynchronous: true
        onStatusChanged: if (status === Image.Error)
            Wallpapers.fit(path)
    }
    Process {
        id: removeFile
        command: ["rm", "--", root.removeWall]
        onExited: code => root.check("delete-fixture", code === 0)
    }

    function check(name, ok) {
        console.log("TEST " + name + (ok ? " PASS" : " FAIL"));
        if (!ok)
            failures++;
    }
    function inView(item) {
        for (let f = item?.parent; f; f = f.parent) {
            if (f.contentY === undefined || !(f.contentHeight > f.height))
                continue;
            const y = item.mapToItem(f, 0, 0).y;
            return y >= 0 && y + item.height <= f.height;
        }
        return !!item;
    }
    function find(name, from) {
        if (!from)
            return null;
        if (from.visible && (typeof name === "function" ? name(from) : from.objectName === name))
            return from;
        for (const child of from.children) {
            const item = find(name, child);
            if (item)
                return item;
        }
        return null;
    }
    function keyboardClick(item) {
        if (!item)
            return;
        item.forceActiveFocus();
        event.keyClick(Qt.Key_Return, Qt.NoModifier, 0);
    }
    function screenshot(name) {
        const dir = Quickshell.env("ANGELOS_TEST_SCREENSHOTS");
        if (dir && view) {
            capturing = true;
            if (!view.grabToImage(result => {
                check("render-" + name, result.saveToFile(dir + "/" + name + ".png"));
                capturing = false;
            })) {
                check("render-" + name, false);
                capturing = false;
            }
        }
    }

    // Run the real Settings window and the wallpaper renderer against an isolated HOME.
    readonly property var steps: [
        [() => Config.ready, () => {
            Config.appearance.mode = "dark";
            Config.settingsUi.skin = "classic";
            Wallpapers.setEverywhere(root.customWall);
            Config.settingsUi.skin = "desktop10";
            Config.settingsUi.look = "p5";
            Shell.openSettings();
        }],
        [() => view && view.searchFocused && SettingsSearch.loaded, () => {
            const home = find("desktop10-home", view);
            const system = find("desktop10-section-system", view);
            check("grouped-home", !!home && !!system && view.atHome && !view.diagnostics().sidebarVisible && !SettingsLook.overDesk);
            check("noto-cyrillic", !!system && system.font.family === "Noto Sans");
            check("default-night-wallpaper", Wallpapers.resolve(output, 1) === root.defaultWall);
            screenshot("desktop10-settings-home-dark");
        }],
        [() => !!view, () => {
            const system = find("desktop10-section-system", view);
            view.focusSearch();
            event.keyClick(Qt.Key_Tab, Qt.NoModifier, 0);
            check("tab-to-system", !!system && system.activeFocus);
            keyboardClick(system);
        }],
        [() => Shell.settingsPage === "cat:system" && !!find("desktop10-page-windows", view), () => {
            check("system-sidebar", !!view && view.diagnostics().sidebarVisible && !!find("desktop10-page-windows", view));
            keyboardClick(find("desktop10-page-windows", view));
        }],
        [() => Shell.settingsPage === "windows" && !!view.pageItem, () => {
            check("multitasking-page", !!view && Shell.settingsPage === "windows" && !!view.pageItem);
            keyboardClick(find("desktop10-back", view));
        }],
        [() => Shell.settingsPage === "cat:system", () => {
            check("back-to-system", Shell.settingsPage === "cat:system");
            keyboardClick(find("desktop10-back", view));
        }],
        [() => view && view.atHome, () => {
            check("back-to-home", !!view && view.atHome);
            view.focusSearch();
            for (const letter of "BACKGROUND")
                event.keyClick(letter.charCodeAt(0), Qt.NoModifier, 0);
            check("type-to-search", view.query.toLowerCase() === "background");
            view.setQuery("фон");
        }],
        [() => view && view.results.some(r => r.page === "wallpaper"), () => {
            const result = view?.results.find(r => r.page === "wallpaper");
            check("find-background-in-russian", !!result);
            view.openResult(result);
        }],
        [() => Shell.settingsPage === "wallpaper" && !!view?.pageItem, () => {
            check("search-opens-background", Shell.settingsPage === "wallpaper" && !!view?.pageItem);
            view.Window.window.width = 720;
            view.Window.window.height = 480;
            Config.desktop10Appearance.mode = "light";
            Shell.openSettings("taskbar");
        }],
        [() => view?.pageItem?.pageId === "taskbar" && !!find(item => item.text === "Слева", view.pageItem), () => {
            check("direct-link", view?.pageItem?.pageId === "taskbar");
            const originalEdge = Config.bar.edge;
            keyboardClick(find(item => item.text === "Слева", view.pageItem));
            check("taskbar-edge-works-in-desktop10", BarLayout.edge === "left" && Config.bar.edge === originalEdge);
            const hide = find(item => item.flatChrome === true && typeof item.flip === "function", view.pageItem);
            keyboardClick(hide);
            check("taskbar-autohide-toggle-writes-setting", Config.bar.autoHide);
            check("taskbar-only-shows-supported-settings", view.pageItem.cardColumns === 1 && !view.pageItem.hasMore
                && !find(item => item.text === "Мини-плеер" || item.text === "Кнопки на панели", view.pageItem));
            view.focusNav();
        }],
        [() => !!find(item => item.text === "Справа", view.pageItem), () => {
            screenshot("desktop10-settings-taskbar-light-small");
        }],
        [() => true, () => {
            Config.bar.autoHide = false;
            Config.desktop10Appearance.barEdge = "bottom";
            Shell.openSettings("wallpaper");
        }],
        [() => find("desktop10-background-preview", view)?.status === Image.Ready && view.pageItem.contentHeight > 160, () => {
            const preview = find("desktop10-background-preview", view);
            check("small-light-background", preview?.status === Image.Ready && view.pageItem.contentHeight > 160 && !Theme.dark && view.width === 720 && view.height === 480);
            screenshot("desktop10-settings-background-light-small");
        }],
        [() => true, () => {
            const browse = find(item => item.activeFocusOnTab && item.text === "Выбрать файл…", view.pageItem);
            const fit = find(item => item.activeFocusOnTab && item.currentValue === "cover", view.pageItem);
            check("background-controls-in-tab-order", !!browse && !!fit);
            keyboardClick(fit);
            event.keyClick(Qt.Key_Down, Qt.NoModifier, 0);
            event.keyClick(Qt.Key_Return, Qt.NoModifier, 0);
            check("keyboard-sets-wallpaper-fit", Config.desktop10Wall.fit === "contain");
            Wallpapers.setDesktop10Background("output", output, 1, root.removeWall);
            Wallpapers.setDesktop10Background("workspace", output, 1, root.customWall);
            Wallpapers.setDesktop10Background("mode", "", 1, root.customWall);
            check("workspace-output-global-priority", Wallpapers.resolve(output, 1) === root.customWall && Wallpapers.resolve(output, 2) === root.removeWall && Wallpapers.resolve("TEST-2", 2) === root.customWall);
            check("wallpaper-fit", Wallpapers.fillMode === Image.PreserveAspectFit);
            Config.settingsUi.skin = "win10";
        }],
        [() => !Theme.desktop10, () => {
            check("legacy-wallpaper-and-appearance", !!view && view.viewId === "win11" && Wallpapers.raw(output, 2) === root.customWall && Theme.dark && SettingsLook.overDesk);
        }],
        [() => true, () => {
            Config.settingsUi.skin = "desktop10";
            check("desktop10-restored", Wallpapers.raw(output, 2) === root.removeWall && !Theme.dark && Wallpapers.fillMode === Image.PreserveAspectFit);
            removeFile.running = true;
        }],
        [() => !removeFile.running && Wallpapers.resolve(output, 1) === root.customWall, () => {
            // Force the removed output override onto the actual rendering path.
            Wallpapers.setForWorkspace(output, 1, "");
        }],
        [() => Wallpapers.resolve(output, 1) === root.defaultWall && wallpaper.status === Image.Ready, () => {
            check("deleted-file-uses-default", Wallpapers.resolve(output, 1) === root.defaultWall && wallpaper.status === Image.Ready);
            Shell.settingsOpen = false;
            Config.settingsUi.look = "win11";
            Config.settingsUi.skin = "classic";
            Shell.openSettings("theme");
        }],
        [() => !!find("settings-skin-desktop10", view), () => {
            const card = find("settings-skin-desktop10", view);
            check("separate-skin-card", !!card && !!find("settings-skin-win10", view));
            KeyProfile.pendingSkin = "desktop10";
            check("pending-skin-keeps-classic", Config.settingsUi.skin === "classic" && !!card && !card.enabled && !!find("settings-skin-status", view));
            KeyProfile.pendingSkin = "";
            KeyProfile.error = "Fixture: profile refused";
            const status = find("settings-skin-status", view);
            check("failed-skin-keeps-classic", Config.settingsUi.skin === "classic" && !!card && card.enabled && status?.text === KeyProfile.error);
            KeyProfile.error = "";
            keyboardClick(card);
            const hideWidgets = find(item => item.text === "Скрыть виджеты", view);
            check("keyboard-opens-widget-choice", !!hideWidgets && Config.settingsUi.skin === "classic");
        }],
        // the question comes into view: the Desktop 10 card is the last one, far down the page
        [() => inView(find(item => item.text === "Скрыть виджеты", view)), () => {
            const hideWidgets = find(item => item.text === "Скрыть виджеты", view);
            check("widget-choice-in-view", inView(hideWidgets));
            hideWidgets?.activate();
            check("widget-choice-applies-desktop10", Theme.desktop10 && Config.settingsUi.skinChosen);
        }]
    ]
    Timer {
        interval: 80
        running: true
        repeat: true
        onTriggered: {
            if (root.capturing || root.runningAction)
                return;
            const test = root.steps[root.step];
            if (!test) {
                stop();
                console.log("TEST DONE " + root.failures);
                Qt.quit();
                return;
            }
            if (!root.deadline)
                root.deadline = Date.now() + (root.step === 0 ? 15000 : 2200);
            if (!test[0]() && Date.now() < root.deadline)
                return;
            root.runningAction = true;
            try {
                test[1]();
            } catch (e) {
                root.check("step-" + root.step + "-" + String(e).replace(/\s/g, "-"), false);
            }
            root.step++;
            root.deadline = 0;
            root.runningAction = false;
        }
    }
}
