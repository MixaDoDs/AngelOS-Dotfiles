pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.SystemTray
import qs.config
import qs.services
import qs.widgets

// The Golden Gate menu bar. The strip (Config.mac.barStyle "bar"): 24 pt along the top of every screen, no band of its own (the
// wallpaper shows through; Config.mac.barBackground puts one under it), ink black or white by
// the wallpaper under it. Leading: angelOS's emblem where the Apple logo is (its menu: About,
// Settings, Force Quit, Sleep…), the focused app's name in bold and its menus (services/AppMenu).
// Trailing, right to left: the date and time (Notification Center), Control Center, Spotlight,
// the input source, sound, Bluetooth, Wi-Fi, the apps' tray icons and the plugins' panel widgets
// (menu bar extras). The screen's desks and an overview button (MacDesks, Config.mac.barDesks and
// barOverview) stand where Settings puts them: before the emblem, by the clock or left of the status
// icons (barDesksAt, barOverviewAt). While the demon rules: hell's ink and her horns on the emblem.
// Islands (Config.mac.barStyle, GoldenGate.islands): the same rows, each on a glass pill held off
// the top edge: the desks on the left and the menus, the status items on the right. The Halo in the
// bar (GoldenGate.haloInBar), either style: its window of its own lies over the bar's middle at the
// bar's height (HaloWindow), and the menus stop short of it.
PanelWindow {
    id: win

    required property var modelData
    readonly property string screenName: modelData.name
    readonly property color ink: GoldenGate.barInk(screenName)
    readonly property bool menuHere: MacMenus.isOpen && MacMenus.screen === screenName
    readonly property real h: GoldenGate.barHeight
    readonly property bool islands: GoldenGate.islands
    // the rows' height and top: the whole bar, or the islands' pills inside it
    readonly property real rowH: islands ? GoldenGate.islandHeight : h
    readonly property real rowY: islands ? GoldenGate.islandGap : 0
    // room between an island's round end and its first item
    readonly property real islandPad: islands ? GoldenGate.px(6) : 0
    // the plugins' panel widgets the panel would show (BarLayout: its order, hidden ones stay
    // hidden), leftmost first — the status row runs right to left
    readonly property var plugins: BarLayout.all.filter(id => id.startsWith("plugin:")).reverse()

    screen: modelData
    anchors {
        top: true
        left: true
        right: true
    }
    implicitHeight: h
    exclusiveZone: Shell.dev ? 0 : h
    exclusionMode: Shell.dev ? ExclusionMode.Ignore : ExclusionMode.Normal
    color: "transparent"
    WlrLayershell.namespace: "angelos-macbar"
    WlrLayershell.layer: WlrLayer.Top
    // the edge it keeps from windows, for the screenshot selector (services/Zones)
    ZoneReport {
        win: win
        key: "macbar"
    }
    BackgroundEffect.blurRegion: !GoldenGate.blurOn ? null : islands ? islandsRegion : Config.mac.barBackground ? blurRegion : null
    Region {
        id: blurRegion
        item: band
    }
    Region {
        id: islandsRegion
        Region {
            item: leftIsland
            radius: leftIsland.radius
        }
        Region {
            item: rightIsland
            radius: rightIsland.radius
        }
    }

    Rectangle {
        id: band
        anchors.fill: parent
        visible: !win.islands
        color: GoldenGate.barBand(win.screenName)
    }
    // the islands' glass, under the rows they hold
    component Island: Rectangle {
        y: win.rowY
        height: win.rowH
        radius: height / 2
        visible: win.islands && width > 0
        color: GoldenGate.barGlass
        border.width: 1
        border.color: GoldenGate.glassEdge
    }
    Island {
        id: leftIsland
        // from the desks if they stand on the left, to the end of the menus
        x: (leftDesks.width > 0 ? leftDesks.x : titles.x) - win.islandPad
        width: titles.width > 0 || leftDesks.width > 0 ? titles.x + titles.width - x + win.islandPad : 0
    }
    Island {
        id: rightIsland
        x: status.x - win.islandPad
        width: status.width + win.islandPad * 2
    }

    // ---- leading: the desks and the overview button if they stand here (MacDesks), the emblem,
    // the app, its menus ----
    MacDesks {
        id: leftDesks
        place: "left"
        x: win.islands ? GoldenGate.islandGap + win.islandPad : GoldenGate.px(10)
        y: win.rowY
        screenName: win.screenName
        ink: win.ink
        rowH: win.rowH
    }
    Row {
        id: titles
        x: leftDesks.x + (leftDesks.width > 0 ? leftDesks.width + GoldenGate.px(4) : 0)
        y: win.rowY
        height: win.rowH
        spacing: 0
        clip: true
        // the Halo in the middle: the menus stop short of it
        width: Math.min(implicitWidth, (GoldenGate.haloInBar && Halo.on(win.screenName) ? (win.width - Halo.notch) / 2 : status.x) - x - GoldenGate.px(16))
        // the desks on the left (MacDesks) move the row: the menus' places go along (MacMenus.titleX)
        onXChanged: win.recordTitles()

        Repeater {
            id: titleRep
            model: titleModel

            Item {
                id: title
                // the title's own row (key, title, bold, emblem), kept in place by syncTitles
                required property var model
                readonly property var modelData: model
                required property int index
                readonly property bool isOpen: win.menuHere && MacMenus.index === index
                width: modelData.emblem ? GoldenGate.px(38) : label.implicitWidth + GoldenGate.px(20)
                height: win.rowH
                // where its menu hangs, for ←/→ (MacMenus.step)
                onXChanged: win.recordTitles()
                Component.onCompleted: win.recordTitles()

                Rectangle {
                    anchors.fill: parent
                    anchors.topMargin: GoldenGate.px(2)
                    anchors.bottomMargin: GoldenGate.px(2)
                    radius: height / 2
                    color: Qt.alpha(win.ink, GoldenGate.dark || win.ink.r > 0.5 ? 0.22 : 0.1)
                    visible: title.isOpen
                }
                MacIcon {
                    visible: title.modelData.emblem === true
                    anchors.centerIn: parent
                    name: Angel.demon || Story.marked ? "angel-horns" : "angel"
                    size: GoldenGate.px(17)
                    color: win.ink
                }
                MacText {
                    id: label
                    visible: !title.modelData.emblem
                    anchors.centerIn: parent
                    text: title.modelData.title || ""
                    bold: title.modelData.bold === true
                    color: win.ink
                }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    onPressed: MacMenus.toggle(win.screenName, title.index, win.titleLeft(title))
                    onEntered: if (win.menuHere && MacMenus.index >= 0 && MacMenus.index !== title.index)
                        MacMenus.open(win.screenName, title.index, win.titleLeft(title))
                }
            }
        }
    }
    // the titles as a model updated in place: AppMenu.menus is built anew on every change of
    // niri's windows (focus, layout — the menu overlay taking the keyboard is one), and a
    // Repeater over a new array makes all its titles again — the bar blinked each time
    ListModel {
        id: titleModel
    }
    function syncTitles() {
        const menus = MacMenus.barMenus || [];
        for (let i = 0; i < menus.length; i++) {
            const m = menus[i] || {};
            const row = {
                "key": String(m.id || i),
                "title": String(m.title || ""),
                "bold": m.bold === true,
                "emblem": m.emblem === true
            };
            if (i < titleModel.count) {
                const cur = titleModel.get(i);
                for (const k in row)
                    if (cur[k] !== row[k])
                        titleModel.setProperty(i, k, row[k]);
            } else
                titleModel.append(row);
        }
        if (titleModel.count > menus.length)
            titleModel.remove(menus.length, titleModel.count - menus.length);
    }
    Connections {
        target: MacMenus
        function onBarMenusChanged() {
            win.syncTitles();
        }
    }
    Component.onCompleted: syncTitles()
    function titleLeft(t) {
        return titles.x + t.x;
    }
    function recordTitles() {
        Qt.callLater(() => {
            const xs = [];
            for (let i = 0; i < titleRep.count; i++) {
                const t = titleRep.itemAt(i);
                xs.push(t ? titles.x + t.x : 0);
            }
            const all = Object.assign({}, MacMenus.titleX);
            all[win.screenName] = xs;
            MacMenus.titleX = all;
        });
    }

    // ---- trailing: status items ----
    component StatusButton: MacStatusButton {
        property string kind: ""
        ink: win.ink
        rowH: win.rowH
        active: win.menuHere && MacMenus.statusKind === kind && kind !== ""
    }
    function rightOf(item) {
        return item.mapToItem(null, item.width, 0).x;
    }

    Row {
        id: status
        anchors.right: parent.right
        anchors.rightMargin: win.islands ? GoldenGate.islandGap + win.islandPad : GoldenGate.px(8)
        y: win.rowY
        height: win.rowH
        layoutDirection: Qt.RightToLeft
        spacing: GoldenGate.px(2)

        // the date and time: "Вс 4 окт. 16:27" / "Sun Oct 4 4:27 PM"
        StatusButton {
            id: clock
            property date now: new Date()
            active: GoldenGate.panel === "nc" && GoldenGate.panelScreen === win.screenName
            onClicked: GoldenGate.togglePanel("nc", win.screenName)
            Timer {
                interval: 1000
                running: !Shell.hiddenScreen(win.screenName)
                repeat: true
                triggeredOnStart: true
                onTriggered: clock.now = new Date()
            }
            MacText {
                text: {
                    const d = I18n.english ? I18n.locale.toString(clock.now, "ddd MMM d") : I18n.locale.toString(clock.now, "ddd d MMM");
                    return d.charAt(0).toUpperCase() + d.slice(1) + "  " + I18n.time(clock.now);
                }
                color: win.ink
            }
        }
        // the desks and the overview button by the clock (MacDesks)
        MacDesks {
            place: "clock"
            screenName: win.screenName
            ink: win.ink
            rowH: win.rowH
        }
        // Control Center
        StatusButton {
            active: GoldenGate.panel === "cc" && GoldenGate.panelScreen === win.screenName
            MacIcon {
                name: "control-center"
                color: win.ink
                stroke: 1.8
            }
            onClicked: GoldenGate.togglePanel("cc", win.screenName)
        }
        // Spotlight
        StatusButton {
            MacIcon {
                name: "search"
                color: win.ink
                stroke: 2
            }
            onClicked: Shell.toggleStart(win.screenName)
        }
        // the input source: the layout's short name in a rounded frame, like macOS's
        StatusButton {
            id: input
            kind: "input"
            visible: Niri.keyboardLayouts.length > 1
            Rectangle {
                width: inputLabel.implicitWidth + GoldenGate.px(8)
                height: GoldenGate.px(16)
                radius: GoldenGate.px(4)
                color: "transparent"
                border.width: Math.max(1, GoldenGate.px(1.3))
                border.color: win.ink
                MacText {
                    id: inputLabel
                    anchors.centerIn: parent
                    text: Niri.layoutShort.toUpperCase()
                    size: GoldenGate.px(10)
                    semibold: true
                    color: win.ink
                }
            }
            onClicked: MacMenus.toggleStatus(win.screenName, "input", win.rightOf(input))
        }
        // the battery as macOS draws it: a rounded case filled to the charge, a bolt while charging
        StatusButton {
            id: battery
            kind: "battery"
            visible: Power.hasBattery && Config.power.showBattery
            Row {
                spacing: GoldenGate.px(4)
                MacText {
                    visible: Config.power.barPercent || Config.power.barPercentOnly
                    anchors.verticalCenter: parent.verticalCenter
                    text: Power.percent + " %"
                    size: GoldenGate.px(12)
                    color: win.ink
                }
                Item {
                    visible: !Config.power.barPercentOnly
                    anchors.verticalCenter: parent.verticalCenter
                    width: GoldenGate.px(26)
                    height: GoldenGate.px(12)
                    Rectangle {
                        width: parent.width - GoldenGate.px(2)
                        height: parent.height
                        radius: GoldenGate.px(3.5)
                        color: "transparent"
                        border.width: Math.max(1, GoldenGate.px(1))
                        border.color: Qt.alpha(win.ink, 0.55)
                        Rectangle {
                            x: GoldenGate.px(2)
                            y: GoldenGate.px(2)
                            height: parent.height - GoldenGate.px(4)
                            width: Math.max(GoldenGate.px(1.5), (parent.width - GoldenGate.px(4)) * Power.percent / 100)
                            radius: GoldenGate.px(1.5)
                            color: Power.discharging && Power.percent <= Config.power.lowAt ? "#ff3b30" : Power.eco ? "#ffcc00" : Power.charging ? "#34c759" : win.ink
                        }
                    }
                    Rectangle {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: GoldenGate.px(1.5)
                        height: GoldenGate.px(4)
                        radius: GoldenGate.px(1)
                        color: Qt.alpha(win.ink, 0.55)
                    }
                    MacIcon {
                        visible: Power.charging
                        anchors.centerIn: parent
                        anchors.horizontalCenterOffset: -GoldenGate.px(1)
                        name: "zap"
                        size: GoldenGate.px(11)
                        stroke: 2.4
                        color: win.ink
                    }
                }
            }
            onClicked: MacMenus.toggleStatus(win.screenName, "battery", win.rightOf(battery))
        }
        StatusButton {
            id: sound
            kind: "sound"
            visible: Audio.ready
            MacIcon {
                name: Audio.muted || Audio.volume === 0 ? "volume-x" : Audio.volume < 0.34 ? "volume" : Audio.volume < 0.67 ? "volume-1" : "volume-2"
                color: win.ink
                stroke: 2
            }
            onClicked: MacMenus.toggleStatus(win.screenName, "sound", win.rightOf(sound))
        }
        StatusButton {
            id: bt
            kind: "bluetooth"
            visible: Bt.available
            MacIcon {
                name: "bluetooth"
                color: Bt.enabled ? win.ink : Qt.alpha(win.ink, 0.45)
                stroke: 2
            }
            onClicked: MacMenus.toggleStatus(win.screenName, "bluetooth", win.rightOf(bt))
        }
        StatusButton {
            id: wifi
            kind: "wifi"
            visible: Wifi.hasWifi
            MacIcon {
                name: !Wifi.enabled ? "wifi-off" : !Wifi.connected ? "wifi-zero" : Wifi.strength < 0.4 ? "wifi-low" : "wifi"
                color: win.ink
                stroke: 2
            }
            onClicked: MacMenus.toggleStatus(win.screenName, "wifi", win.rightOf(wifi))
        }
        // the apps' tray icons (menu bar extras): click — the app's action, right click — its menu
        Repeater {
            model: SystemTray.items
            StatusButton {
                id: extra
                required property var modelData
                kind: ""
                active: win.menuHere && MacMenus.statusKind === "tray" && MacMenus.trayItem === modelData
                Image {
                    width: GoldenGate.px(16)
                    height: width
                    sourceSize: Qt.size(width * 2, height * 2)
                    source: StdIcon.safe(extra.modelData.icon, "application-x-executable")
                    smooth: true
                    mipmap: true
                }
                onClicked: m => {
                    if (m.button === Qt.MiddleButton)
                        extra.modelData.secondaryActivate();
                    else if ((m.button === Qt.RightButton || extra.modelData.onlyMenu) && extra.modelData.hasMenu)
                        MacMenus.toggleStatus(win.screenName, "tray", win.rightOf(extra), extra.modelData);
                    else
                        extra.modelData.activate();
                }
            }
        }
        // the plugins' panel widgets (manifest "barWidget") as menu bar extras. Their content sees
        // settingsSkin "goldengate": a plugin on the Theme API (services/Skin) draws its Mac
        // version — monochrome in Skin.ink(screenName), its popup a glass popover (BarPopup)
        Repeater {
            model: win.plugins
            Item {
                id: plugExtra
                required property string modelData
                readonly property var p: Plugins.byId(modelData.slice(7))
                readonly property string settingsSkin: "goldengate"
                visible: !!plug.item
                width: plug.item ? Math.max(GoldenGate.px(22), Math.round(plug.item.implicitWidth) + GoldenGate.px(10)) : 0
                height: win.rowH
                // the open state under it, like the other extras
                Rectangle {
                    anchors.fill: parent
                    anchors.topMargin: GoldenGate.px(2)
                    anchors.bottomMargin: GoldenGate.px(2)
                    radius: height / 2
                    color: Qt.alpha(win.ink, win.ink.r > 0.5 ? 0.22 : 0.1)
                    visible: !!plug.item && plug.item.barOpen === true
                }
                Loader {
                    id: plug
                    anchors.centerIn: parent
                    // a new path after the plugin was changed (Plugin Studio): load the new files
                    readonly property string src: plugExtra.p ? Plugins.url(plugExtra.p, plugExtra.p.barWidget) : ""
                    function load() {
                        if (plugExtra.p && !item)
                            setSource(src, {
                                "plugin": Plugins.context(plugExtra.p),
                                "screenName": win.screenName,
                                "barWindow": win
                            });
                    }
                    onSrcChanged: if (item) {
                        source = "";
                        load();
                    }
                    Component.onCompleted: load()
                }
            }
        }
        // the desks and the overview button at the left of the status icons (MacDesks)
        MacDesks {
            place: "icons"
            screenName: win.screenName
            ink: win.ink
            rowH: win.rowH
        }
    }

    RightClickGuard {}
}
