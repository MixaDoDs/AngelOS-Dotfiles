pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import qs.config

// Which widget sits where on the bar. Edited in Settings → Панель.
Singleton {
    id: root

    readonly property var sections: ["left", "center", "right"]
    // the taskbar sits on any edge, like Windows 10 (Config.bar.edge); on the left or the right
    // it stands upright (BarContent.vertical) and its menus open sideways (`side`)
    readonly property var edges: ["bottom", "top", "left", "right"]
    readonly property string edge: {
        const selected = Theme.desktop10 ? Config.desktop10Appearance.barEdge : Config.bar.edge;
        return edges.includes(selected) ? selected : "bottom";
    }
    readonly property bool vertical: edge === "left" || edge === "right"
    readonly property string side: vertical ? edge : ""
    readonly property bool bottom: edge === "bottom"
    // while the demon rules the looks have hell versions of their own (Y2K → Bar in hell):
    // the content re-inked (shaders/hell_ink.frag), the frame each style's own — not the dock
    readonly property bool hell: !Theme.desktop10 && Config.ready && Angel.demon && Config.y2k.hellBar
    readonly property var defaults: ({
            "left": ["start", "workspaces", "tasks"],
            "center": ["runner", "lyrics"],
            "right": ["media", "tray", "layout", "wired", "wifi", "bluetooth", "battery", "peripherals", "eq", "winmode", "awake", "volume", "bell", "clock", "showdesk"]
        })
    readonly property var meta: ({
            "start": {
                "label": I18n.t("Пуск", "Start"),
                "icon": "pill"
            },
            "workspaces": {
                "label": I18n.t("Воркспейсы", "Workspaces"),
                "icon": "heart"
            },
            "tasks": {
                "label": I18n.t("Окна", "Windows"),
                "icon": "window"
            },
            "lyrics": {
                "label": I18n.t("Лирика", "Lyrics"),
                "icon": "mic"
            },
            // «Забег» (services/Waiting): the cat runs here while a build or an update runs,
            // the lyrics step aside; nothing the rest of the time. Hidden = off
            "runner": {
                "label": I18n.t("Забег", "Build run"),
                "icon": "gamepad",
                "section": "center"
            },
            "media": {
                "label": I18n.t("Плеер", "Player"),
                "icon": "music"
            },
            "tray": {
                "label": I18n.t("Трей", "Tray"),
                "icon": "sparkle"
            },
            "layout": {
                "label": I18n.t("Раскладка", "Layout"),
                "icon": "keyboard"
            },
            "volume": {
                "label": I18n.t("Громкость", "Volume"),
                "icon": "speaker"
            },
            "eq": {
                "label": I18n.t("Эквалайзер", "Equalizer"),
                "icon": "music",
                "before": "volume"
            },
            // a cup of coffee: «Stay awake» (services/Awake) on and off, steaming while on
            "awake": {
                "label": I18n.t("Не выключать", "Stay awake"),
                "icon": "coffee",
                "before": "volume"
            },
            // Desktop or the Strip (services/WindowConfig): angel-niri's, not in Golden Gate
            "winmode": {
                "label": I18n.t("Режим окон", "Window mode"),
                "icon": "layers",
                "before": "awake"
            },
            // the thin strip at the very end: show the desktop (services/DeskMenu.showDesktop)
            "showdesk": {
                "label": I18n.t("Показать рабочий стол", "Show the desktop"),
                "icon": "monitor"
            },
            "bell": {
                "label": I18n.t("Уведомления", "Notifications"),
                "icon": "bell"
            },
            // issue #19: network status with a panel each; hidden where there is no such hardware
            "wired": {
                "label": I18n.t("Проводная сеть", "Wired network"),
                "icon": "ethernet",
                "before": "volume"
            },
            "wifi": {
                "label": "Wi-Fi",
                "icon": "wifi",
                "before": "volume"
            },
            "bluetooth": {
                "label": "Bluetooth",
                "icon": "bluetooth",
                "before": "volume"
            },
            // laptops: hidden where there is no battery
            "battery": {
                "label": I18n.t("Батарея", "Battery"),
                "icon": "battery",
                "before": "volume"
            },
            // the mouse's, the keyboard's, the headphones' charge: hidden where none reports it
            "peripherals": {
                "label": I18n.t("Заряд беспроводных", "Wireless charge"),
                "icon": "ampoule",
                "before": "volume"
            },
            "clock": {
                "label": I18n.t("Часы", "Clock"),
                "icon": "calendar"
            }
        })

    readonly property var pluginIds: Plugins.barWidgets.map(p => "plugin:" + p.id)
    readonly property var hidden: (Config.bar.hidden || []).filter(id => valid(id))
    // tray icons pinned to the bar (#136): "tray:<the app's StatusNotifier id>", there while the app runs
    readonly property var trayIds: SystemTray.items.values.map(t => "tray:" + t.id)
    function trayItem(id) {
        return SystemTray.items.values.find(t => "tray:" + t.id === id) || null;
    }
    function pinned(t) {
        return !!t && all.includes("tray:" + t.id);
    }
    // pin: next to the tray's arrow (the start of the right side without one); unpin: out of the layout
    function pinTray(t, on) {
        const id = "tray:" + t.id;
        if (!on) {
            const cfg = Config.bar.layout || {};
            const out = {};
            for (const s of sections)
                out[s] = (cfg[s] || effective[s]).filter(x => x !== id);
            Config.bar.layout = out;
            return;
        }
        for (const s of sections) {
            const at = effective[s].indexOf("tray");
            if (at >= 0)
                return move(id, s, at);
        }
        move(id, "right", 0);
    }

    function valid(id) {
        // the equalizer: not with a RØDECaster plugged in (services/Eq, `offered`)
        if (id === "eq" && !Eq.offered)
            return false;
        if (id === "winmode" && (!Niri.nativeMinimize || GoldenGate.on))
            return false;
        if (id.startsWith("tray:"))
            return trayIds.includes(id);
        return id.startsWith("plugin:") ? pluginIds.includes(id) : !!meta[id];
    }
    function info(id) {
        if (id.startsWith("tray:")) {
            const t = trayItem(id);
            return {
                "label": t ? (t.tooltipTitle || t.title || t.id) : id.slice(5),
                "icon": "layers"
            };
        }
        if (id.startsWith("plugin:")) {
            const p = Plugins.byId(id.slice(7));
            return {
                "label": p ? I18n.label(p.name) : id.slice(7),
                "icon": p ? (p.icon || "plug") : "plug"
            };
        }
        return meta[id] || {
            "label": id,
            "icon": "heart"
        };
    }

    readonly property var effective: {
        const cfg = Config.bar.layout || {};
        const base = cfg.left || cfg.center || cfg.right ? cfg : defaults;
        const hid = Config.bar.hidden || [];
        const out = {};
        const placed = {};
        for (const s of sections) {
            out[s] = (base[s] || []).filter(id => valid(id) && !hid.includes(id) && !placed[id]);
            for (const id of out[s])
                placed[id] = true;
        }
        // newly enabled plugins land at the start of the right side,
        // built-ins missing from an older saved layout at its end
        const custom = !!(cfg.left || cfg.center || cfg.right);
        const fresh = pluginIds.filter(id => !placed[id] && !hid.includes(id));
        const missing = custom ? Object.keys(meta).filter(id => valid(id) && !placed[id] && !hid.includes(id)) : [];
        out.right = fresh.concat(out.right);
        // a new built-in with a place of its own ("before", or the start of its "section") goes
        // there, the rest to the end
        for (const id of missing) {
            if (meta[id].section && out[meta[id].section]) {
                out[meta[id].section].unshift(id);
                continue;
            }
            const at = meta[id].before ? out.right.indexOf(meta[id].before) : -1;
            if (at >= 0)
                out.right.splice(at, 0, id);
            else
                out.right.push(id);
        }
        return out;
    }
    readonly property var all: effective.left.concat(effective.center, effective.right)
    function has(id) {
        return all.includes(id);
    }

    // move `id` to `section` ("left" | "center" | "right" | "hidden") at `index`
    function move(id, section, index) {
        const cur = {
            "left": effective.left.slice(),
            "center": effective.center.slice(),
            "right": effective.right.slice()
        };
        for (const s of sections)
            cur[s] = cur[s].filter(x => x !== id);
        let hid = (Config.bar.hidden || []).filter(x => x !== id);
        if (section === "hidden")
            hid.push(id);
        else {
            const list = cur[section];
            list.splice(Math.max(0, Math.min(index, list.length)), 0, id);
        }
        Config.bar.layout = cur;
        Config.bar.hidden = hid;
    }
    function reset() {
        Config.bar.layout = ({});
        Config.bar.hidden = [];
    }
}
