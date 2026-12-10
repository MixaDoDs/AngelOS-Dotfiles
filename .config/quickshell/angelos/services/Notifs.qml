pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import qs.config
import "Links.js" as Links

// Notification daemon. `popups` drives on-screen cards, `history` feeds the calendar panel.
Singleton {
    id: root

    property var popups: []      // Notification objects currently on screen
    readonly property var popupTarget: popupScreen(Shell.screens.filter(s => Halo.on(s.name)), Shell.focusedScreen)
    function popupScreen(haloScreens, focused) {
        const selected = Config.notifications.screen === "primary" ? Shell.primaryScreen : Shell.screenByName(Config.notifications.screen);
        if (Config.notifications.screen)
            return selected || focused;
        if (Config.halo.notify !== false && !Halo.seenSomewhere && haloScreens.length)
            return haloScreens.find(s => s.name === Shell.primaryName) || haloScreens[0];
        return focused;
    }
    // every incoming notification ({appName, summary, urgency, quiet}); the Y2K
    // sounds and the angel listen here
    signal arrived(var info)
    property var history: []     // plain objects, newest first
    readonly property int unread: history.filter(h => !h.read).length
    // how many the history keeps: past 99 so the counters can say «99+» (Windows), not stop at the cap
    readonly property int keep: 200
    readonly property string historyFile: Config.stateDir + "/notifications.json"

    // on air (OBS streams or records, whatever the stream mode says): a notification of an app
    // the privacy list hides (Telegram, Discord…) shows its app only, not who wrote or what —
    // the window was black on stream, its popup was not (16.10: a private message on DP-1)
    readonly property string hushText: I18n.t("новое сообщение", "new message")
    function privateOnAir(n) {
        if (!StreamMode.onAir || !n)
            return false;
        const keys = [n.appName, n.desktopEntry].map(x => String(x || "").toLowerCase()).filter(x => x);
        return Privacy.hidden.some(a => {
            const id = String(a.id || "").toLowerCase(), name = String(a.name || "").toLowerCase();
            return keys.some(k => k === id || (name && k.includes(name)));
        });
    }
    function shownSummary(n) {
        return privateOnAir(n) ? hushText : n.summary;
    }
    function shownBody(n) {
        return privateOnAir(n) ? "" : n.body;
    }
    function isScreenshot(info) {
        const shot = /screenshot|скриншот/i.test(info.appName || "") || (info.appName === "niri" && /screenshot|скриншот/i.test(info.summary || ""));
        return shot && !/ошибк|error|fail/i.test(info.summary || "");
    }
    function same(a, b) {
        return a === b || (!!a && !!b && a.id !== undefined && a.id === b.id);
    }
    function dismissPopup(n) {
        popups = popups.filter(p => !same(p, n));
        if (same(replyTo, n))
            replyTo = null;
    }
    // the notification whose card has its reply field open (one at a time)
    property var replyTo: null
    // a reply typed into the card goes back to the app (Telegram's inline reply)
    function reply(n, text) {
        text = String(text || "").trim();
        if (!text || !n || !n.hasInlineReply)
            return;
        n.sendInlineReply(text);
        close(n);
    }
    // The app's own window for a notification, from niri's app_id against the sender's name and
    // desktop entry (freshGram → io.github.snowyfluffy.freshgram, com.discordapp.Discord →
    // discord). Discord sends no name at all; its sender is in the summary and its window title
    // names the open chat, which is the last clue.
    function appWindow(n) {
        if (!n)
            return null;
        const names = [];
        for (const s of [n.appName, n.desktopEntry, (n.hints || {})["desktop-entry"]]) {
            const low = String(s || "").toLowerCase().replace(/\.desktop$/, "");
            if (!low)
                continue;
            names.push(low, low.split(".").pop());
        }
        const wins = Niri.windows.filter(w => w.app_id && w.app_id !== "org.quickshell");
        const own = wins.find(w => {
            const id = w.app_id.toLowerCase();
            return names.some(s => id === s || id.split(".").pop() === s);
        });
        if (own)
            return own;
        const who = String(n.summary || "").trim();
        return names.length === 0 && who.length >= 3 ? wins.find(w => String(w.title || "").includes(who)) || null : null;
    }
    // the field's hint: the app's own (KDE's "x-kde-reply-placeholder-text", Telegram sends it);
    // the reply action's label ("Reply") says nothing a field doesn't
    function replyHint(n) {
        return n ? String((n.hints || {})["x-kde-reply-placeholder-text"] || "") : "";
    }
    function canOpen(n) {
        return !!n && (n.actions.some(a => a.identifier === "default") || !!appWindow(n));
    }
    // "Open": the app's default action (Telegram opens the chat) and its window in front — niri
    // gives focus to a window only on a token the app gets from us, so we bring it ourselves
    function open(n) {
        if (!n)
            return;
        const w = appWindow(n);
        const def = n.actions.find(a => a.identifier === "default");
        if (def)
            def.invoke();
        if (w)
            Niri.focusWindow(w.id);
        dismissPopup(n);
    }
    function close(n) {
        dismissPopup(n);
        if (n && n.tracked)
            n.dismiss();
    }
    // a card's right-click menu (NotificationCard, MacBanner): closing first, the middle
    // button's quick action
    function menuFor(n) {
        return [
            {
                "label": I18n.t("Закрыть", "Close"),
                "icon": "close",
                "run": () => close(n)
            },
            {
                "label": I18n.t("Открыть", "Open"),
                "icon": "window",
                "enabled": canOpen(n),
                "run": () => open(n)
            },
            {
                "separator": true
            },
            {
                "label": I18n.t("Не беспокоить", "Do not disturb"),
                "icon": "bellOff",
                "checkable": true,
                "checked": () => Config.notifications.dnd,
                "keepOpen": true,
                "run": () => Config.notifications.dnd = !Config.notifications.dnd
            },
            {
                "label": I18n.t("Настройки уведомлений…", "Notification settings…"),
                "icon": "gear",
                "run": () => Shell.openSettings("notifications")
            }
        ];
    }
    function clearHistory() {
        history = [];
        save();
    }
    function markRead() {
        history = history.map(h => Object.assign({}, h, {
                "read": true
            }));
        save();
    }
    function removeHistory(id) {
        history = history.filter(h => h.hid !== id);
        save();
    }
    // an app's whole group (Desktop 10's action center: the group's cross)
    function removeHistoryOf(app) {
        history = history.filter(h => (h.appName || "") !== app);
        save();
    }

    // ---- the lock screen's stack (modules/lock/LockNotifs) ----
    // a history entry's live notification while its app keeps it (hid → Notification): "Open"
    // invokes the app's own action (Telegram opens the chat), not just its window
    property var live: ({})
    // the entry picked on the lock screen: opened once the screen is unlocked (as an iPhone does)
    property var afterUnlock: null
    function openEntry(h) {
        if (!h)
            return;
        const n = live[h.hid];
        if (n && n.tracked) {
            open(n);
            return;
        }
        const w = appWindow({
            "appName": h.appName,
            "summary": h.summary
        });
        if (w)
            Niri.focusWindow(w.id);
    }
    Connections {
        target: Shell
        function onLockedChanged() {
            if (Shell.locked || !root.afterUnlock)
                return;
            const h = root.afterUnlock;
            root.afterUnlock = null;
            // after the unlock's own goodbye has begun: the window comes up over the desktop
            Qt.callLater(root.openEntry, h);
        }
        // a pick in the preview opens nothing: the preview has no unlock, and a later real one
        // must not open what was tried there
        function onLockPreviewChanged() {
            if (!Shell.lockPreview && !Shell.locked)
                root.afterUnlock = null;
        }
    }
    function save() {
        saveTimer.restart();
    }

    // Notification bodies may carry markup. Keep a small whitelist: no images or
    // other remote fetches, links only to http(s)/mailto; bare addresses become links (services/Links.js).
    function safeMarkup(text) {
        return Links.linkify(String(text || "").replace(/<\s*(script|style|iframe|object)\b[\s\S]*?<\/\s*\1\s*>/gi, "").replace(/<(\/?)([a-z][a-z0-9]*)(\s[^>]*|\/)?>/gi, (m, close, name, attrs) => {
            name = name.toLowerCase();
            if (["b", "i", "u", "br", "em", "strong", "p"].includes(name))
                return "<" + close + name + ">";
            if (name === "a") {
                if (close)
                    return "</a>";
                const href = ((attrs || "").match(/href\s*=\s*["']([^"']*)["']/i) || [])[1] || "";
                return /^(https?:|mailto:)/i.test(href) ? "<a href=\"" + href.replace(/"/g, "&quot;") + "\">" : "<a>";
            }
            return "";
        }));
    }
    // a web link into the mini island, mail to its app
    function openLink(url) {
        if (/^https?:/i.test(url))
            Island.open(url);
        else if (/^mailto:/i.test(url))
            Qt.openUrlExternally(url);
    }

    // through StdIcon: a name the icon theme lacks (`notify-send -i image` came as image://icon/image)
    // is a pixel icon of ours, else a bell — never the checkerboard
    function iconFor(n) {
        if (n.image)
            return StdIcon.safe(n.image, "notification");
        if (n.appIcon)
            return StdIcon.safe(n.appIcon, "notification");
        const entry = n.desktopEntry ? DesktopEntries.byId(n.desktopEntry) : null;
        return entry && entry.icon ? StdIcon.safe(entry.icon) : "";
    }

    NotificationServer {
        id: server
        keepOnReload: true
        actionsSupported: true
        actionIconsSupported: false
        bodySupported: true
        bodyMarkupSupported: true
        bodyHyperlinksSupported: true
        imageSupported: true
        persistenceSupported: true
        inlineReplySupported: true
        onNotification: n => {
            n.tracked = true;
            const entry = {
                "hid": Date.now() + "-" + n.id,
                "appName": n.appName || "",
                "desktopEntry": n.desktopEntry || "",
                "summary": n.summary || "",
                "body": n.body || "",
                "icon": root.iconFor(n),
                "time": Date.now(),
                "urgency": n.urgency,
                "read": false
            };
            if (!n.transient) {
                root.history = [entry].concat(root.history).slice(0, root.keep);
                root.save();
                const l = Object.assign({}, root.live);
                l[entry.hid] = n;
                root.live = l;
                n.closed.connect(() => {
                    const k = Object.assign({}, root.live);
                    delete k[entry.hid];
                    root.live = k;
                });
            }
            const dnd = Config.notifications.dnd && n.urgency !== NotificationUrgency.Critical;
            const hush = root.privateOnAir(n);
            // the Halo shows it (Settings → Halo → Notifications): no corner popup then, but
            // for a critical one
            const toHalo = Halo.takesNotifications && n.urgency !== NotificationUrgency.Critical;
            // a fullscreen game or film where the cards would stand: nothing over it, the bell
            // keeps it (the owner, 16.10; Windows' focus assist in games) — but a critical one
            const at = root.popupTarget;
            const overGame = n.urgency !== NotificationUrgency.Critical && !!at && Shell.fullscreenOn(at.name);
            if (!dnd && !toHalo && !overGame)
                root.popups = root.popups.concat([n]).slice(-Config.notifications.maxPopups);
            n.closed.connect(() => root.dismissPopup(n));
            root.arrived({
                "appName": entry.appName,
                "summary": hush ? root.hushText : entry.summary,
                "body": hush ? "" : entry.body,
                "icon": entry.icon,
                "n": n,
                "critical": n.urgency === NotificationUrgency.Critical,
                "quiet": dnd
            });
            // a sender of ours may name its own sound (x-angelos-sound: heaven's stars ✦ have a quiet one)
            const own = String((n.hints || {})["x-angelos-sound"] || "");
            const sound = n.urgency === NotificationUrgency.Critical ? "error" : root.isScreenshot(entry) ? "screenshot" : Sounds.events.includes(own) ? own : "notify";
            if (root.isScreenshot(entry))
                Achievements.note("screenshot");
            // Golden Gate's shutter sounds under Do Not Disturb too (like a Mac's)
            if (!dnd || (sound === "screenshot" && GoldenGate.on))
                Sounds.play(sound);
        }
    }

    Timer {
        id: saveTimer
        interval: 800
        onTriggered: store.write(JSON.stringify(root.history.slice(0, root.keep)))
    }
    AsyncFile {
        id: store
        path: root.historyFile
        printErrors: false
        onLoaded: {
            try {
                // images handed over by the notifying app (image://qsimage/…) live only
                // as long as the shell that got them: after a restart they point nowhere
                root.history = (JSON.parse(text()) || []).map(h => String(h.icon || "").startsWith("image://qsimage/") ? Object.assign({}, h, {
                        "icon": ""
                    }) : h);
            } catch (e) {}
        }
    }
}
