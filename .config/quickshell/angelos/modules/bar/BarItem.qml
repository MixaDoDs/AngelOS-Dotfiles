pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.config
import qs.services
import qs.modules.bar.parts
import qs.widgets

// One bar widget by id ("clock", "tray", "plugin:cat", …).
Loader {
    id: root

    required property string wid
    required property var bar          // BarContent: screenName, barWindow, above, compact, itemHeight, …
    property bool fillTasks: false
    property real lyricsMax: Theme.u * 150
    // the dense right side: narrower buttons (widgets built on PxButton)
    property bool dense: false
    // the hell bar (BarContent.hellInk): every widget in the circle's own colours — the ones
    // that can (barInk: PxButton and the bar's parts, hellBar: plugins that draw it) are told
    // so, the rest goes through HellBarTint
    readonly property bool hellBar: !!bar && bar.hellInk
    // a taskbar on the left or the right edge (BarContent.vertical): the widgets in a column
    readonly property bool vertical: !!bar && bar.vertical === true
    // the bar's grid (not on the hell bar, which keeps its own): every button in a cell as tall
    // as the bar's, square for an icon alone, its icon in the middle — one step for all of them.
    // The hearts, the lyrics, the runner and the player aren't buttons, and "show desktop" is the
    // bar's end strip: they keep their own sizes.
    readonly property bool gridded: !hellBar && !["workspaces", "lyrics", "runner", "media", "showdesk"].includes(wid)
    // the run this widget is in (BarSection): its cell and gap. One step for the whole row: an
    // icon takes one cell; a wider widget (the cat, the charge rack) only its own width, never
    // a second cell's worth of air around it
    property var section: null
    onLoaded: {
        if (item && item.vertical !== undefined)
            item.vertical = Qt.binding(() => root.vertical);
        if (item && item.hpad !== undefined)
            item.hpad = Qt.binding(() => root.dense ? Theme.u * 2 : -1);
        if (item && item.barInk !== undefined)
            item.barInk = Qt.binding(() => root.hellBar);
        if (item && item.flatChrome !== undefined)
            item.flatChrome = Qt.binding(() => Theme.desktop10);
        if (item && item.barGrid !== undefined)
            item.barGrid = Qt.binding(() => root.gridded);
    }
    // an icon without words takes a square cell on the hell bar: one grid, equal steps
    // (a plugin drawn as one square — the eye — is an icon too: one cell, its margin may spill into the gap)
    readonly property bool iconOnly: !!item && (item.barInk !== undefined && item.icon !== undefined && item.icon !== "" && item.text === "" || item.square === true)

    readonly property bool tall: wid === "start" || wid === "tasks" || wid === "media" || wid === "lyrics" || wid === "runner" || wid === "peripherals" || wid === "eq"
    // Windows 11-like centred taskbar: the window buttons as wide as they need, shrinking when crowded
    property bool centered: false
    // upright: "Windows" as wide as the bar and as tall as the room left (or its buttons, compact)
    Layout.fillWidth: vertical ? wid === "tasks" : (fillTasks || centered) && wid === "tasks"
    Layout.fillHeight: vertical && fillTasks && wid === "tasks" && Config.bar.tasksWidth !== "compact"
    // compact "Windows": grows only as far as its buttons need, the next widgets follow right after (issue #16)
    readonly property real _maxWidth: !vertical && wid === "tasks" && (centered || (fillTasks && !Theme.desktop10 && Config.bar.tasksWidth === "compact")) && item ? Math.max(Theme.u * 16, item.naturalWidth) : Number.POSITIVE_INFINITY
    // Desktop 10: the notification area's icons stand close, as Windows 10's (a narrow cell each)
    readonly property bool d10Narrow: Theme.desktop10 && !vertical && !!bar && (wid === "tray" || wid.startsWith("tray:") || ["awake", "wired", "wifi", "bluetooth", "volume"].includes(wid))
    readonly property int d10NarrowW: !!bar ? Math.max(24, Math.round(bar.itemHeight * 0.6)) : 0
    Layout.minimumWidth: Theme.desktop10 && !vertical && wid === "battery" && item ? item.implicitWidth : d10Narrow ? d10NarrowW : !vertical && wid === "tasks" ? Theme.u * 16 : !vertical && gridded && !!section ? section.cell : vertical && gridded && !!bar ? bar.itemHeight : -1
    // upright: the keys as wide as the bar's cell, one under another
    Layout.maximumWidth: d10Narrow ? d10NarrowW : _maxWidth
    Layout.preferredWidth: d10Narrow ? d10NarrowW : vertical ? (gridded && wid !== "tasks" && !!bar ? bar.itemHeight : -1) : wid === "tasks" ? (centered && item ? Math.max(Theme.u * 16, item.naturalWidth) : fillTasks ? Theme.u * 16 : Theme.u * 120) : hellBar && iconOnly ? bar.itemHeight : gridded && iconOnly && !!section ? section.cell : -1
    Layout.minimumHeight: vertical && wid === "tasks" ? Theme.u * 16 : vertical && gridded && !!section ? section.cell : -1
    // the hell bar: every widget as tall as the bar's cell, so the state plates are one height
    Layout.preferredHeight: vertical ? (wid === "tasks" ? ((fillTasks && Config.bar.tasksWidth !== "compact") || !item ? Theme.u * 16 : Math.max(Theme.u * 16, item.naturalHeight)) : -1) : tall || hellBar || gridded ? bar.itemHeight : -1
    Layout.alignment: vertical ? Qt.AlignHCenter : Qt.AlignVCenter
    // Never bind a parent's visibility to its child's effective visibility:
    // once hidden during a track change, both can otherwise stay hidden.
    visible: {
        if (wid === "tasks")
            return Theme.desktop10 || Config.bar.showWindows;
        // Desktop has no desk strip on the bar: the desks are in Mission Control (Mod+W)
        if (wid === "workspaces")
            return !WindowConfig.floatAll;
        // network indicators show only where there is such hardware
        if (wid === "layout" && Theme.desktop10)
            return Niri.keyboardLayouts.length > 1 || CapsLock.on;
        if (wid === "wifi")
            return Wifi.available && Wifi.hasWifi && Config.network.showWifi;
        if (wid === "bluetooth")
            return Bt.available && Config.network.showBluetooth;
        if (wid === "wired")
            return Wifi.available && !!Wifi.wiredDevice && Config.network.showWired;
        if (wid === "battery")
            return Power.hasBattery && Config.power.showBattery;
        // the devices' ampoules: only where a device reports its charge
        if (wid === "peripherals")
            return Config.peripherals.show && Peripherals.onBar.length > 0;
        if (wid === "media")
            return Config.bar.showMedia && !!Lyrics.player && Lyrics.title !== "";
        // «Забег»: only while a wait runs, on its one screen; the lyrics step aside meanwhile
        if (wid === "runner")
            return !vertical && Waiting.shown && Waiting.screen === bar.screenName;
        if (wid === "lyrics")
            return !vertical && !(BarLayout.has("runner") && Waiting.shown && Waiting.screen === bar.screenName) && Config.lyrics.enabled && Lyrics.visibleToggle && Lyrics.hasLyrics && Lyrics.placeOn(bar.screenName) === "bar" && lyricsMax >= Theme.u * 50;
        return true;
    }

    // the hell bar's one rule for the plates of a state, for widgets that don't draw it
    // themselves (PxButton does, barInk): the pointer on it → hellBarHover, open or on (the
    // widget's `barOpen`) → hellBarActive; as tall as the cell
    readonly property bool itemOpen: !!item && item.barOpen === true
    Rectangle {
        z: -1
        anchors.fill: parent
        visible: root.hellBar && !!root.item && root.item.barInk === undefined && (cellHover.hovered || root.itemOpen)
        color: root.itemOpen ? Theme.hellBarActive : Theme.hellBarHover
    }
    HoverHandler {
        id: cellHover
        enabled: root.hellBar
    }

    // RetroUI's bubble over an icon the pointer rests on:
    // the widget's own `barTip`, else what it tells screen readers (its name, its state — the
    // unread count, the volume…). A plugin only when it gives a barTip (some draw their own).
    // Gone when its panel opens or a button goes down.
    readonly property string tipText: {
        if (!item || !(Theme.desktop10 || Theme.win10 || (bar && bar.pixelBar)) || hellBar || vertical)
            return "";
        if (item.barTip !== undefined)
            return String(item.barTip || "");
        if (wid.startsWith("plugin:") || ["tasks", "workspaces", "lyrics", "runner", "media", "start", "clock"].includes(wid))
            return "";
        const n = item.Accessible.name || "", d = item.Accessible.description || "";
        return d ? n + ": " + d : n;
    }
    HoverHandler {
        id: tipHover
        enabled: root.tipText !== ""
        onHoveredChanged: hovered ? tipWait.restart() : (tipWait.stop(), tip.visible = false)
    }
    TapHandler {
        enabled: tip.visible
        acceptedButtons: Qt.AllButtons
        grabPermissions: PointerHandler.TakeOverForbidden
        gesturePolicy: TapHandler.DragThreshold
        onPressedChanged: if (pressed)
            tip.visible = false
    }
    Timer {
        id: tipWait
        interval: 600
        onTriggered: tip.visible = tipHover.hovered && !root.itemOpen && !(root.item && root.item.checked === true && root.item.barInk !== undefined && root.wid !== "awake" && root.wid !== "layout")
    }
    onItemOpenChanged: if (itemOpen)
        tip.visible = false
    PxTip {
        id: tip
        anchorItem: root
        above: !!root.bar && root.bar.above
        text: root.tipText
        visible: false
    }

    // guided tips find bar elements by "bar:<id>"
    Component.onCompleted: if (bar && bar.barWindow)
        Tour.register("bar:" + wid, root, bar.barWindow)
    Component.onDestruction: Tour.unregister("bar:" + wid, root)

    sourceComponent: {
        switch (wid) {
        case "start":
            return startC;
        case "desktop10-search":
            return searchC;
        case "desktop10-mission":
            return missionC;
        case "workspaces":
            return wsC;
        case "tasks":
            return tasksC;
        case "lyrics":
            return lyricsC;
        case "runner":
            return runnerC;
        case "media":
            return mediaC;
        case "tray":
            return trayC;
        case "layout":
            return layoutC;
        case "volume":
            return volumeC;
        case "eq":
            return eqC;
        case "bell":
            return bellC;
        case "awake":
            return awakeC;
        case "winmode":
            return winModeC;
        case "showdesk":
            return showDeskC;
        case "wifi":
            return wifiC;
        case "bluetooth":
            return btC;
        case "wired":
            return wiredC;
        case "battery":
            return batteryC;
        case "peripherals":
            return peripheralsC;
        case "clock":
            return clockC;
        default:
            return wid.startsWith("plugin:") ? pluginC : wid.startsWith("tray:") ? trayIconC : null;
        }
    }

    Component {
        id: startC
        StartButton {
            small: root.bar.compact || root.vertical
            above: root.bar.above
            screenName: root.bar.screenName
            barWindow: root.bar.barWindow
        }
    }
    Component {
        id: searchC
        Desktop10SearchButton {
            screenName: root.bar.screenName
            barWindow: root.bar.barWindow
        }
    }
    Component {
        id: missionC
        PxButton {
            icon: "layout-dashboard"
            Accessible.name: I18n.t("Обзор задач", "Task View")
            flatChrome: true
            checked: Mission.shown && Mission.screenName === root.bar.screenName
            onClicked: Mission.toggle(root.bar.screenName)
        }
    }
    Component {
        id: wsC
        Workspaces {
            screenName: root.bar.screenName
        }
    }
    Component {
        id: tasksC
        Tasks {
            screenName: root.bar.screenName
            above: root.bar.above
            pixelBar: root.bar.pixelBar
            iconsOnly: Theme.desktop10 || root.bar.compact || root.vertical || !Config.bar.taskLabels
            visible: Theme.desktop10 || Config.bar.showWindows
        }
    }
    Component {
        id: lyricsC
        BarLyrics {
            screenName: root.bar.screenName
            maxWidth: root.lyricsMax
            fixedWidth: true
        }
    }
    Component {
        id: runnerC
        Runner {
            screenName: root.bar.screenName
            maxWidth: root.lyricsMax
        }
    }
    Component {
        id: mediaC
        Media {
            maxWidth: root.bar.compact || root.vertical ? 0 : Theme.u * 130
            showTitle: !root.bar.lyricsShown
            visible: Config.bar.showMedia && !!Lyrics.player && Lyrics.title !== ""
        }
    }
    Component {
        id: trayC
        Tray {
            above: root.bar.above
        }
    }
    Component {
        id: trayIconC
        TrayIcon {
            tray: BarLayout.trayItem(root.wid)
            above: root.bar.above
        }
    }
    Component {
        id: layoutC
        KbLayout {}
    }
    Component {
        id: volumeC
        Volume {
            above: root.bar.above
            showPercent: !root.bar.compact && !root.vertical
        }
    }
    Component {
        id: eqC
        EqButton {
            above: root.bar.above
            vertical: root.vertical
        }
    }
    Component {
        id: awakeC
        AwakeButton {}
    }
    Component {
        id: winModeC
        WinModeButton {}
    }
    Component {
        id: showDeskC
        ShowDesktop {
            screenName: root.bar.screenName
            vertical: root.vertical
        }
    }
    Component {
        id: bellC
        Bell {
            screenName: root.bar.screenName
            above: root.bar.above
        }
    }
    Component {
        id: wifiC
        WifiButton {
            above: root.bar.above
        }
    }
    Component {
        id: btC
        BluetoothButton {
            above: root.bar.above
        }
    }
    Component {
        id: wiredC
        WiredButton {
            above: root.bar.above
        }
    }
    Component {
        id: batteryC
        BatteryButton {
            above: root.bar.above
        }
    }
    Component {
        id: peripheralsC
        PeripheralsButton {
            above: root.bar.above
        }
    }
    Component {
        id: clockC
        Clock {
            screenName: root.bar.screenName
            above: root.bar.above
            showDate: !root.vertical
            narrow: root.vertical
        }
    }
    Component {
        id: pluginC
        // the plugin in the middle of its cell, as the bar's own widgets stand in theirs; one
        // drawn square and bigger than the cell (an icon with room around it) is fitted into it
        Item {
            readonly property bool barOpen: plug.barOpen
            readonly property bool square: plug.item && plug.item.implicitWidth === plug.item.implicitHeight && root.gridded && !!root.bar && plug.item.implicitHeight > root.bar.itemHeight
            implicitWidth: square ? root.bar.itemHeight : plug.implicitWidth
            implicitHeight: square ? root.bar.itemHeight : plug.implicitHeight
            Loader {
                id: plug
                anchors.centerIn: parent
                width: parent.square ? parent.implicitWidth : implicitWidth
                height: parent.square ? parent.implicitHeight : implicitHeight
                readonly property var p: Plugins.byId(root.wid.slice(7))
                // the hell bar: a plugin with `hellBar` draws it itself; any other goes through the
                // tint, so its sprite keeps its shape and its darks don't sink into the plate
                readonly property bool own: !!item && item.hellBar !== undefined
                readonly property bool barOpen: !!item && item.barOpen === true
                layer.enabled: root.hellBar && !!item && !own
                layer.effect: HellBarTint {}
                onLoaded: if (own)
                    item.hellBar = Qt.binding(() => root.hellBar)
                // a new path after the plugin was changed (Plugin Studio): load the new files
                readonly property string src: p ? Plugins.url(p, p.barWidget) : ""
                function load() {
                    if (p && !item)
                        setSource(src, {
                            "plugin": Plugins.context(p),
                            "screenName": root.bar.screenName,
                            "barWindow": root.bar.barWindow
                        });
                }
                onPChanged: load()
                onSrcChanged: if (item) {
                    source = "";
                    load();
                }
                Component.onCompleted: load()
            }
        }
    }
}
