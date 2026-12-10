pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config

// Which app a window is (its app id, its pid) and what its icon is — the one place that works it
// out: the taskbar's buttons and pins, Start's, every AppIcon, the title-bar icons angel-niri
// reads (TitleIcons). In turn: the .desktop with that id; the same id in another case; one whose
// StartupWMClass it is; the last part of a reverse-DNS id (org.gnome.Nautilus ↔ nautilus); the
// program its Exec runs (a Qt app that never names its .desktop file reports its binary); a Steam
// game (steam_app_N: the .desktop running steam://rungameid/N, the icon steam_icon_N); a browser's
// web app (crx_<id>, chrome-<id>-Default: the .desktop with that id); Quickshell's own guess.
// Last, read from /proc — files only, the process is never touched — the flatpak it runs in
// (.flatpak-info) or the .desktop it was launched from (GIO_LAUNCHED_DESKTOP_FILE, only when its
// own pid is the launched one: a terminal's children inherit it). Steam and the web apps come
// before /proc: a game of a flatpak Steam would read as Steam there.
// Kept per app id (and pid, for /proc); dropped when the .desktop files or the icon theme change.
Singleton {
    id: root

    // read by every lookup: bumped when what is kept is dropped or a /proc answer comes
    property int rev: 0
    // what is kept, changed in place (never a property write from inside a binding):
    // found: app id | app id + "|" + pid -> {"e": entry or null}; themed: icon name -> the theme's
    // url ("" none); index: the .desktop entries by their names; queue, job: /proc
    readonly property var _c: ({
            "found": {},
            "themed": {},
            "index": null,
            "queue": [],
            "job": null
        })

    function _reset() {
        _c.found = {};
        _c.themed = {};
        _c.index = null;
        rev++;
    }
    Connections {
        target: DesktopEntries.applications
        function onValuesChanged() {
            root._reset();
        }
    }
    Connections {
        target: Theme
        function onIconRevChanged() {
            root._reset();
        }
    }

    // last parts too common to tell apps apart (org.telegram.desktop)
    readonly property var _vague: ["desktop", "app", "application", "client", "gui", "main", "bin"]
    function _tail(id) {
        const i = id.lastIndexOf(".");
        const t = i < 0 ? "" : id.slice(i + 1);
        return t.length >= 3 && !_vague.includes(t) ? t : "";
    }
    // the program an Exec runs, lower case (past env and its VAR=…; not a shell or flatpak)
    function _program(command) {
        const argv = command || [];
        let i = 0;
        while (i < argv.length && (argv[i] === "env" || /^[A-Za-z_][A-Za-z0-9_]*=/.test(argv[i])))
            i++;
        const bin = String(argv[i] || "").split("/").pop().toLowerCase();
        return ["", "sh", "bash", "python", "python3", "flatpak"].includes(bin) ? "" : bin;
    }
    function _idx() {
        if (_c.index)
            return _c.index;
        const ix = {
            "lower": {},
            "wm": {},
            "tail": {},
            "exec": {},
            "steam": {},
            "all": []
        };
        // the first one, but a shown entry before a hidden one
        const put = (map, k, e) => {
            if (k && (!map[k] || (map[k].noDisplay && !e.noDisplay)))
                map[k] = e;
        };
        for (const e of DesktopEntries.applications.values) {
            const id = String(e.id || "").toLowerCase();
            ix.all.push(e);
            put(ix.lower, id, e);
            put(ix.wm, String(e.startupClass || "").toLowerCase(), e);
            put(ix.tail, _tail(id), e);
            put(ix.exec, _program(e.command), e);
            const m = String(e.execString || "").match(/steam:\/\/rungameid\/(\d+)/);
            put(ix.steam, m ? m[1] : "", e);
        }
        _c.index = ix;
        return ix;
    }
    // everything short of /proc
    function _find(appId) {
        const byId = DesktopEntries.byId(appId);
        if (byId)
            return byId;
        const ix = _idx();
        const low = appId.toLowerCase();
        const tail = _tail(low);
        const e = ix.lower[low] || ix.wm[low] || (tail && (ix.lower[tail] || ix.wm[tail] || ix.tail[tail])) || ix.tail[low] || ix.exec[low] || (tail && ix.exec[tail]);
        if (e)
            return e;
        // (before Quickshell's guess: it takes a game for Steam itself)
        const steam = low.match(/^steam_app_(\d+)$/);
        if (steam)
            return ix.steam[steam[1]] || null;
        const web = low.match(/(?:^|[-_])([a-p]{32})(?:[-_]|$)/);
        const app = web ? ix.all.find(x => String(x.id || "").toLowerCase().includes(web[1]) || String(x.startupClass || "").toLowerCase().includes(web[1])) : null;
        return app || DesktopEntries.heuristicLookup(appId) || null;
    }

    // the app's .desktop entry, null when none is found
    function entry(appId, pid) {
        rev;
        const a = String(appId || "");
        if (!a)
            return null;
        let hit = _c.found[a];
        if (!hit) {
            hit = {
                "e": _find(a)
            };
            _c.found[a] = hit;
        }
        if (hit.e || !(pid > 0) || /^steam_app_\d+$/i.test(a))
            return hit.e;
        const k = a + "|" + pid;
        const byPid = _c.found[k];
        if (byPid)
            return byPid.e;
        _ask(k, pid);
        return null;
    }
    // what a taskbar button and a pin stand for: the .desktop id, else the app id itself
    function key(appId, pid) {
        const e = entry(appId, pid);
        return e ? e.id : String(appId || "");
    }
    // the icon's name: the .desktop's, a Steam game's own, else the app id
    function iconName(appId, pid) {
        const e = entry(appId, pid);
        if (e && e.icon)
            return e.icon;
        const steam = String(appId || "").match(/^steam_app_(\d+)$/i);
        return steam ? "steam_icon_" + steam[1] : String(appId || "");
    }
    // the icon to show ("" none — the caller draws its own): a given icon name (a path, a url, a
    // theme name) or the app's. None in the theme: a pixel icon of ours (StdIcon); Desktop 10 none
    function icon(appId, pid, name) {
        const n = String(name || "") || iconName(appId, pid);
        if (!n)
            return "";
        if (n.startsWith("/") || n.includes("://"))
            return n.startsWith("/") ? "file://" + n : n;
        rev;
        let t = _c.themed[n];
        if (t === undefined) {
            t = Theme.iconPath(n, true) || Theme.iconPath(n.toLowerCase(), true) || "";
            _c.themed[n] = t;
        }
        return t || (Theme.desktop10 ? "" : StdIcon.pixel(n));
    }

    // ---- /proc, one process at a time ----
    function _ask(k, pid) {
        if (_c.queue.some(q => q.k === k) || (_c.job && _c.job.k === k))
            return;
        _c.queue.push({
            "k": k,
            "pid": Math.floor(pid)
        });
        Qt.callLater(_next);
    }
    function _next() {
        if (_c.job || !_c.queue.length)
            return;
        _c.job = _c.queue.shift();
        proc.command = ["sh", "-c", "p=$1\n" + "n=$(sed -n 's/^name=//p' \"/proc/$p/root/.flatpak-info\" 2>/dev/null | head -n1)\n" + "if [ -n \"$n\" ]; then echo \"flatpak $n\"; exit 0; fi\n" + "e=$(tr '\\000' '\\n' < \"/proc/$p/environ\" 2>/dev/null)\n" + "f=$(printf '%s\\n' \"$e\" | sed -n 's/^GIO_LAUNCHED_DESKTOP_FILE=//p')\n" + "q=$(printf '%s\\n' \"$e\" | sed -n 's/^GIO_LAUNCHED_DESKTOP_FILE_PID=//p')\n" + "if [ -n \"$f\" ] && [ \"$q\" = \"$p\" ]; then echo \"gio $f\"; fi\n" + "true", "sh", String(_c.job.pid)];
        proc.running = true;
    }
    Process {
        id: proc
        stdout: StdioCollector {
            id: procOut
        }
        onExited: {
            const line = procOut.text.trim();
            let e = null;
            if (line.startsWith("flatpak "))
                e = DesktopEntries.byId(line.slice(8).trim());
            else if (line.startsWith("gio "))
                e = DesktopEntries.byId(line.slice(4).trim().split("/").pop().replace(/\.desktop$/, ""));
            if (root._c.job)
                root._c.found[root._c.job.k] = {
                    "e": e
                };
            root._c.job = null;
            if (e)
                root.rev++;
            root._next();
        }
    }
}
