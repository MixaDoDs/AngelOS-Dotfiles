pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import qs.config

// Desktop 10's notification area, as Windows 10's: the tray apps chosen for the taskbar stand
// there, the rest wait under «^»; the system icons (clock, volume, network, power, input
// indicator, action center, the cup of «Stay awake») can each be turned off. Settings → Personalization → Taskbar, and
// the tray icon's own menu, change it.
Singleton {
    id: root

    readonly property var settings: Config.desktop10Appearance
    // what stands on the taskbar before anything was chosen: the messengers and the game launchers,
    // the icons people look at (Windows promotes the first icons an app puts there)
    readonly property var promoted: /telegram|ayugram|kotatogram|64gram|discord|vesktop|vencord|legcord|equibop|steam|obs|spotify|nekoray|throne|keepassxc|bitwarden/i
    function keyOf(t) {
        return t ? String(t.id || t.title || "") : "";
    }
    function onTaskbar(t) {
        if (!t)
            return false;
        if (settings.trayShowAll)
            return true;
        const k = keyOf(t);
        if ((settings.trayShown || []).includes(k))
            return true;
        if ((settings.trayHidden || []).includes(k))
            return false;
        return promoted.test(k + " " + (t.title || ""));
    }
    function setOnTaskbar(t, on) {
        const k = keyOf(t);
        if (!k)
            return;
        settings.trayShown = (settings.trayShown || []).filter(x => x !== k).concat(on ? [k] : []);
        settings.trayHidden = (settings.trayHidden || []).filter(x => x !== k).concat(on ? [] : [k]);
    }
    readonly property var items: SystemTray.items.values
    readonly property var shown: items.filter(t => onTaskbar(t))
    readonly property var hidden: items.filter(t => !onTaskbar(t))

    // «Turn system icons on or off»
    readonly property var systemIds: ["clock", "volume", "network", "power", "layout", "actions", "awake"]
    function systemOn(id) {
        const m = settings.systemTray || {};
        return m[id] !== false;
    }
    function setSystem(id, on) {
        const m = Object.assign({}, settings.systemTray || {});
        if (on)
            delete m[id];
        else
            m[id] = false;
        settings.systemTray = m;
    }
    // the taskbar's ids for a system icon
    function systemOf(wid) {
        return ({
                "clock": "clock",
                "volume": "volume",
                "wired": "network",
                "wifi": "network",
                "bluetooth": "network",
                "battery": "power",
                "layout": "layout",
                "bell": "actions",
                "awake": "awake"
            })[wid] || "";
    }
    // the tray's menu entry that moves an icon between the taskbar and «^»
    function menuEntry(t) {
        const on = onTaskbar(t);
        return {
            "label": on ? I18n.t("Скрыть в области уведомлений", "Hide in the notification area") : I18n.t("Показывать на панели задач", "Show on the taskbar"),
            "enabled": !settings.trayShowAll,
            "run": () => root.setOnTaskbar(t, !on)
        };
    }
}
