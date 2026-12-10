import QtQuick
import Quickshell
import qs.config
import qs.modules.bar
import qs.modules.bar.parts
import qs.services
import qs.widgets

ShellRoot {
    FloatingWindow {
        id: stage
        visible: true
        implicitWidth: 1280
        implicitHeight: 720

        Item {
            id: canvas
            anchors.fill: parent
            Rectangle {
                anchors.fill: parent
                color: Theme.desk
            }
            StartTiles {
                id: start
                anchors.left: parent.left
                anchors.bottom: bar.top
                anchors.margins: 4
                roomWidth: stage.width - 8
                room: stage.height - 44
            }
            Rectangle {
                anchors.fill: bar
                color: Theme.face
                Rectangle {
                    height: 1
                    width: parent.width
                    color: Qt.alpha(Theme.text, 0.13)
                }
            }
            BarContent {
                id: bar
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 44
                screenName: "HDMI-A-1"
                barWindow: null
            }
            Desktop10ActionCenterPanel {
                id: actions
                visible: false
                width: 396
                height: 600
                screenName: "HDMI-A-1"
            }
        }
        Tasks {
            id: second
            visible: false
            width: 500
            height: 44
            screenName: "DP-1"
        }

        PxIcon { id: sampleIcon; visible: false; name: "search" }
        PxButton { id: sampleButton; visible: false }
        function check(name, passed) {
            console.log("DESKTOP10", passed ? "PASS" : "FAIL", name);
        }
        function windowOn(id, desk, minimized) {
            return {
                "id": id, "app_id": "org.example.Editor", "workspace_id": desk,
                "is_minimized": minimized, "is_focused": id === 1, "is_urgent": false, "title": "Редактор " + id
            };
        }
        function checkDeskActions() {
            const requests = [];
            let failedMove = false;
            let emptyActive = false;
            const moved = new Set();
            const mockRequest = (request, done) => {
                if (request === "Windows") {
                    if (done)
                        done({ "Windows": Niri.windows.map(w => moved.has(w.id) ? Object.assign({}, w, { "workspace_id": 12 }) : w) }, null);
                } else if (request === "Workspaces") {
                    done({ "Workspaces": [{ "id": 13, "idx": 3, "name": null, "output": "HDMI-A-1", "is_active": true }] }, null);
                } else {
                    const name = Object.keys(request.Action)[0];
                    requests.push(request.Action);
                    if (name === "MoveWindowToWorkspace" && !failedMove)
                        moved.add(request.Action[name].window_id);
                    if (done)
                        done({ "Handled": null }, null);
                }
            };
            const component = Qt.createComponent(Quickshell.shellDir + "/services/Desktop10Desks.qml", Component.PreferSynchronous);
            check("desktop10-workspace-actions-load", component.status === Component.Ready);
            if (component.status !== Component.Ready)
                return;
            const desks = component.createObject(stage, {
                "niri": {
                    "request": mockRequest,
                    "allWorkspaces": Niri.allWorkspaces,
                    "workspacesOn": output => emptyActive ? [{ "id": 13, "idx": 3, "name": null, "is_active": true }] : Niri.workspacesOn(output),
                    "windowsOn": id => Niri.windowsOn(id)
                },
                "minimized": Minimize
            });
            desks.createDesk("HDMI-A-1");
            check("desktop10-new-desk-is-persistent-on-invoking-output",
                requests[0]?.OpenSpareWorkspace?.output === "HDMI-A-1" && requests[1]?.SetWorkspaceName?.workspace?.Id === 13);
            requests.length = 0;
            emptyActive = true;
            desks.createDesk("HDMI-A-1");
            check("desktop10-preserves-an-empty-desk-when-adding-another",
                requests[0]?.SetWorkspaceName?.workspace?.Id === 13 && requests[1]?.OpenSpareWorkspace?.output === "HDMI-A-1");
            requests.length = 0;
            emptyActive = false;
            failedMove = true;
            desks.closeDesk("HDMI-A-1", 11);
            check("desktop10-desk-stays-open-if-a-window-could-not-move", requests.length > 0 &&
                requests.every(action => !action.UnsetWorkspaceName));
            requests.length = 0;
            failedMove = false;
            desks.closeDesk("HDMI-A-1", 11);
            const moves = requests.filter(action => action.MoveWindowToWorkspace).map(action => action.MoveWindowToWorkspace);
            check("desktop10-closes-desk-after-moving-its-windows-to-neighbor",
                moves.map(move => move.window_id).join(",") === "1,2" &&
                moves.every(move => move.reference.Id === 12 && move.focus === false) &&
                requests[2]?.FocusWorkspace?.reference?.Id === 12 &&
                requests[3]?.UnsetWorkspaceName?.reference?.Id === 11);
            check("desktop10-keeps-minimized-windows-on-neighbor", Minimize.origin[5].ws === 12);
            desks.destroy();
        }
        Timer {
            interval: 300
            running: true
            onTriggered: {
                const first = { "id": 11, "idx": 1, "output": "HDMI-A-1", "is_active": true, "is_urgent": false };
                const other = { "id": 12, "idx": 2, "output": "HDMI-A-1", "is_active": false, "is_urgent": false };
                const remote = { "id": 21, "idx": 1, "output": "DP-1", "is_active": true, "is_urgent": false };
                Niri.workspaces = [first, other, remote];
                Niri.allWorkspaces = Niri.workspaces;
                Niri.windows = [
                    stage.windowOn(1, 11, false), stage.windowOn(2, 11, false),
                    stage.windowOn(3, 12, false), stage.windowOn(4, 21, false),
                    stage.windowOn(5, null, true), stage.windowOn(6, null, true),
                    Object.assign(stage.windowOn(7, null, true), { "app_id": "steam" })
                ];
                Niri.taskWindows = Niri.windows;
                Minimize.origin = {
                    "5": { "ws": 11, "output": "HDMI-A-1" }, "6": { "ws": 12, "output": "HDMI-A-1" },
                    "7": { "ws": 11, "output": "HDMI-A-1" }
                };

                Config.settingsUi.skin = "classic";
                stage.check("pixel-start-stays-classic", StartPrefs.current === "classic");
                stage.check("pixel-edge-pref-stays-left", BarLayout.edge === "left");
                Config.settingsUi.skin = "win10";
                stage.check("win10-start-keeps-its-tiles-and-scale", StartPrefs.current === "tiles" && start.prefs.scale === 140);
                Config.settingsUi.skin = "desktop10";
                stage.check("desktop10-uses-tiles-with-classic-start-saved", StartPrefs.current === "tiles" && Config.bar.startStyle === "classic");
                stage.check("desktop10-bar-has-layout-switcher", bar.layout.right.includes("layout"));
                const app = { "id": "org.example.NewApp", "name": "New App" };
                const appMenu = start.appMenu(app, () => {});
                const pin = appMenu.find(item => item.id === "pinTask");
                if (pin)
                    pin.run();
                stage.check("desktop10-can-pin-to-taskbar-from-start", Config.bar.taskPinned.includes(app.id));
                const monitor = appMenu.find(item => item.id === "appMonitor");
                if (monitor)
                    monitor.children.find(item => item.label === "DP-1").run();
                stage.check("desktop10-remembers-monitor-from-start",
                    StartApps.monitorForWindow({ "app_id": app.id, "workspace_id": 11 }) === "DP-1");
                Niri.allWorkspaces = [first, other];
                stage.check("desktop10-falls-back-when-monitor-is-disconnected",
                    StartApps.monitorForWindow({ "app_id": app.id, "workspace_id": 11 }) === "");
                Niri.allWorkspaces = Niri.workspaces;
                stage.check("desktop10-keeps-window-already-on-preferred-monitor",
                    StartApps.monitorForWindow({ "app_id": app.id, "workspace_id": 21 }) === "");
                const taskMenu = DeskMenu.menu("task", {
                    "win": Object.assign({}, Niri.windows[0], { "is_floating": true }), "screen": "HDMI-A-1"
                }).items;
                stage.check("desktop10-window-menu-offers-snap-and-monitor",
                    taskMenu.some(item => item.id === "snapWindow" && item.children.length >= 6)
                    && taskMenu.some(item => item.id === "toMonitor")
                    && taskMenu.some(item => item.id === "pinTask"));
                stage.check("desktop10-start-scale-is-independent", start.prefs.scale === 100);
                stage.check("desktop10-menu-is-flat", MenuLook.tokens(MenuLook.lookFor("desktop")).flat === true);
                stage.check("desktop10-controls-use-line-icons", sampleIcon.desktop10LineIcon === "search");
                Config.game.enabled = true;
                stage.check("desktop10-pauses-story-without-turning-off-setting", !Story.enabled && Config.game.enabled);
                stage.check("desktop10-hides-sidebar", !Sidebar.enabled);
                stage.check("desktop10-font-is-nonpixel", ["Segoe UI", "Inter", "Noto Sans"].includes(Theme.fontBody));
                stage.check("desktop10-kitty-gets-monospace-font", ThemeExport.terminalPalette().kittyExtra.includes("font_family " + Theme.fontMono));
                stage.check("desktop10-kitty-uses-readable-size", ThemeExport.terminalPalette().kittyExtra.includes("font_size 14"));
                sampleButton.activate(Qt.ShiftModifier);
                stage.check("button-passes-shift-modifier", (sampleButton.clickModifiers & Qt.ShiftModifier) !== 0);
                sampleButton.activate();
                stage.check("keyboard-activation-clears-modifier", sampleButton.clickModifiers === 0);
                Config.desktop.widgets = [{ "uid": "test-clock", "type": "clock", "screen": "HDMI-A-1" }];
                const widgetScreen = DesktopWidgets.screenOf(Config.desktop.widgets[0]);
                Config.desktop10Appearance.showWidgets = true;
                stage.check("desktop10-can-show-widgets", DesktopWidgets.uidsFor(widgetScreen).includes("test-clock"));
                Config.desktop10Appearance.showWidgets = false;
                stage.check("desktop10-can-hide-widgets", DesktopWidgets.uidsFor(widgetScreen).length === 0 && Config.desktop.widgets.length === 1);
                Config.settingsUi.skin = "classic";
                stage.check("pixel-keeps-widgets", DesktopWidgets.uidsFor(widgetScreen).includes("test-clock"));
                stage.check("pixel-resumes-story", Story.enabled && Config.game.enabled);
                Config.settingsUi.skin = "desktop10";
                stage.check("desktop10-bar-is-bottom-with-left-saved", BarLayout.edge === "bottom" && Config.bar.edge === "left");
                stage.check("desktop10-other-output-shows-its-active-desk-only", second.list.map(w => w.id).join(",") === "4");
                const taskHost = Array.from(bar.children).reduce((all, item) => all.concat(Array.from(item.children)), []).find(section => section.ids && section.ids.includes("tasks"));
                const tasks = taskHost && Array.from(taskHost.children).find(child => child.wid === "tasks")?.item;
                stage.check("desktop10-filters-other-desks-and-groups-local-windows",
                    tasks && (tasks.byKey["org.example.Editor"] || []).map(w => w.id).sort().join(",") === "1,2,5");
                const taskFlick = tasks?.children.find(child => child.contentItem !== undefined);
                const steam = taskFlick?.contentItem.children[0]?.children.find(child => child.win?.id === 7);
                stage.check("desktop10-minimized-app-keeps-full-opacity", steam?.minimized && steam.opacity === 1);
                stage.check("desktop10-start-fits-720p", start.height <= start.room);
                Notifs.history = [{ "hid": 1, "appName": "Editor", "summary": "Build complete", "body": "", "time": Date.now() }];
                stage.check("desktop10-actions-show-local-history", actions.history.length === 1);
                Config.stream.screens = ["HDMI-A-1"];
                Config.stream.manual = true;
                stage.check("desktop10-actions-hide-history-on-stream-output", actions.history.length === 0);
                Config.stream.manual = false;
                actions.opened();
                stage.check("desktop10-actions-opening-marks-history-as-read", Notifs.unread === 0);
                stage.checkDeskActions();
                render.start();
            }
        }
        Timer {
            id: render
            interval: 250
            onTriggered: {
                const path = Quickshell.env("ANGELOS_TEST_SHOTS");
                if (path)
                    canvas.grabToImage(result => {
                        stage.check("screenshot-saved", result.saveToFile(path + "/desktop10-start-1280.png"));
                        stage.finish();
                    });
                else
                    stage.finish();
            }
        }
        function finish() {
            console.log("DESKTOP10 DONE");
            Qt.exit(0);
        }
    }
}
