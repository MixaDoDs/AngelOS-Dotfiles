pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import "../plugins/web-search/Engines.js" as Engines

// The mini island: a link opens in a small window in a corner instead of the browser. Two kinds,
// one island at a time (a new link takes its place, where it was, as it was):
// - our own (scripts/island, qml6 + QtWebEngine: Chromium can't live in the shell, and a page
//   that falls over takes only that window), a profile of its own: for looking at a page;
// - the user's Helium (`helium-browser --app=URL`, an app window of their own profile): their
//   logins, passwords and extensions as they are, nothing copied. Its button in our island moves
//   the page there and keeps the site (Config.island.helium): its links go there from then on.
//   The owner, 24.11: a hybrid — the island for looking, Helium for what needs a login.
// niri places it (a rule: floating, bottom right, round corners), the shell moves and sizes it.
// Its ear (modules/island/IslandEar, above the window while it has the focus): pinned (above every
// window, full screen ones too, and on every desk: angel-niri's flags), see-through, full screen,
// put away, closed. Mod+Alt+I puts it away and brings it back (a scratchpad: the page stays).
// It never leaves the screen: dragged past an edge, it comes back; near one, it clings to it.
// Links come from Circle, the clipboard and notifications; a search (Island.search) and a
// search by picture (Island.lens) open their results here too — off, all goes to the browser.
Singleton {
    id: root

    // which island is up: "own", "helium" (while its window is awaited too) or ""
    readonly property string kind: heliumWin || heliumWaiting ? "helium" : proc.running ? "own" : ""
    readonly property bool running: kind !== ""
    readonly property string ownTitle: Shell.dev ? "angelOS · Остров [dev]" : "angelOS · Остров"
    readonly property var ownWin: proc.running ? Niri.windows.find(w => w.title === ownTitle) || null : null
    property int heliumId: -1
    readonly property var heliumWin: heliumId >= 0 ? Niri.windows.find(w => w.id === heliumId) || null : null
    readonly property var win: kind === "helium" ? heliumWin : ownWin
    // niri's: above everything and on every desk (both at once: a pinned island follows the user)
    readonly property bool pinned: !!win && !!win.is_on_top
    // angel-niri while stacking, and a newer one (SetWindowOpacity) anywhere
    readonly property bool canPin: Niri.nativeMinimize && (WindowConfig.floatAll || Niri.windowOpacity)
    property real alpha: 1                  // its opacity (niri's, over the window rules)
    readonly property bool away: !!win && Minimize.isMinimized(win)
    property string last: ""                // the page it opened last: Mod+Alt+I opens it again

    // the screen's free part (no bars) per output, {l, t, r, b} in niri's floating coordinates:
    // the right and bottom from where niri's rule first puts it (24 px off the corner), the
    // size from a probe that the bars push aside (modules/island/IslandProbe)
    property var corner: ({})               // output → [r, b] seen on opening
    property size free: Qt.size(0, 0)       // the probe's size (modules/island/IslandProbe)
    readonly property bool probing: !!win && output !== ""
    property int seq: 0
    property string first: ""               // the link it started with: to the browser if no window came
    property bool shown: false
    onOwnWinChanged: if (ownWin)
        shown = true
    // its screen; while it is dragged niri gives no desk (angel-niri gives where it is drawn):
    // the screen it was last on
    readonly property string wsOutput: {
        const ws = win ? Niri.workspaceById(win.workspace_id) : null;
        return ws ? ws.output : "";
    }
    property string lastOutput: ""
    onWsOutputChanged: if (wsOutput)
        lastOutput = wsOutput
    readonly property bool dragged: !!win && win.workspace_id === null && !win.is_minimized && !!box
    readonly property string output: wsOutput || (dragged ? lastOutput : "")
    // where it is now: [x, y, w, h] (null in full screen)
    readonly property var box: {
        const l = Niri.layoutOf(win);
        return l && l.tile_pos_in_workspace_view ? l.tile_pos_in_workspace_view.concat(l.tile_size) : null;
    }
    onBoxChanged: {
        if (!box || !output)
            return;
        if (!corner[output]) {
            const c = Object.assign({}, corner);
            c[output] = [box[0] + box[2] + 24, box[1] + box[3] + 24];
            corner = c;
        }
        keepIn.restart();
        keepSize.restart();
    }
    onWinChanged: {
        if (win && carry && !place.running)
            place.start();
    }
    // a new window is placed a moment after it shows, and once more: Chromium sets a size of its
    // own after its first frames (a size asked for at once was undone: Helium's window stayed tiny)
    property var placing: null
    Timer {
        id: place
        interval: 450
        repeat: true
        property int left: 0
        onRunningChanged: if (running)
            left = 2
        onTriggered: {
            if (root.carry)
                root.placing = root.carry;
            root.carry = null;
            if (root.placing)
                root.takeCarry(root.placing);
            else if (root.kind === "helium")
                root.fitHelium();
            if (--left <= 0) {
                stop();
                root.placing = null;
            }
        }
    }
    function area() {
        const sc = Shell.screenByName(output);
        const full = {
            "l": 0,
            "t": 0,
            "r": sc ? sc.width : 100000,
            "b": sc ? sc.height : 100000
        };
        const c = corner[output];
        if (!c || free.width <= 0 || free.height <= 0)
            return full;
        return {
            "l": c[0] - free.width,
            "t": c[1] - free.height,
            "r": c[0],
            "b": c[1]
        };
    }

    readonly property string cmdFile: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/angelos-island.json"

    // "github.com/x" → "https://github.com/x"; mail and phones as their own schemes
    function normalize(u) {
        const s = String(u || "").trim();
        if (!s)
            return "";
        if (/^[a-z][\w+.-]*:/i.test(s))
            return s;
        if (/^[\w.+-]+@[\w-]+\.[\w.-]+$/.test(s))
            return "mailto:" + s;
        return "https://" + s;
    }
    // the site of a page as it is kept: "www.youtube.com" → "youtube.com"
    function site(u) {
        const m = /^https?:\/\/([^\/?#:]+)/i.exec(String(u || ""));
        return m ? m[1].toLowerCase().replace(/^www\./, "") : "";
    }
    // a page of a site kept for Helium (the site itself or a part of it: m.youtube.com)
    function forHelium(u) {
        const h = site(u);
        return heliumBin !== "" && h !== "" && (Config.island.helium || []).some(d => h === d || h.endsWith("." + d));
    }
    function open(url) {
        const u = normalize(url);
        if (!u)
            return;
        // the island is for pages (and our own Lens page): mail, phones and the like go to their apps
        if (!Config.island.enabled || !(/^https?:/i.test(u) || u === "file://" + lensFile)) {
            Quickshell.execDetached(["xdg-open", u]);
            return;
        }
        last = u;
        if (forHelium(u)) {
            openHelium(u);
            return;
        }
        if (kind === "helium")
            leave();
        if (proc.running) {
            send({
                "cmd": "open",
                "url": u
            });
            bringBack();
            return;
        }
        shown = false;
        first = u;
        send({
            "cmd": "open",
            "url": u
        });
        const s = startSize();
        opened = s;
        fitted = false;
        proc.command = ["qml6", Quickshell.shellPath("scripts/island/Island.qml"), "--", u, cmdFile, String(s[0]), String(s[1])].concat(Shell.dev ? ["dev"] : [], ["shell-opens"], heliumBin !== "" ? ["helium"] : []);
        proc.running = true;
    }
    // the island there is now goes, its place, pin and see-through kept for the next one
    property var carry: null
    function leave() {
        if (win)
            carry = {
                "box": box,
                "pinned": pinned,
                "alpha": alpha
            };
        if (kind === "helium") {
            const id = heliumId;
            heliumId = -1;
            heliumWaiting = false;
            if (id >= 0)
                Niri.closeWindow(id);
        } else if (proc.running) {
            send({
                "cmd": "quit"
            });
        }
    }
    // the new island where the last one was
    function takeCarry(c) {
        if (!c || !win)
            return;
        if (c.box) {
            const a = area();
            const w = Math.round(Math.min(c.box[2], a.r - a.l)), h = Math.round(Math.min(c.box[3], a.b - a.t));
            opened = [w, h];
            fitted = true;
            size(w, h);
            move(Math.max(a.l, Math.min(c.box[0], a.r - w)), Math.max(a.t, Math.min(c.box[1], a.b - h)));
        }
        if (c.pinned && !pinned)
            setPinned(true);
        if (c.alpha < 1)
            setAlpha(c.alpha);
    }

    // ---- the Helium island ----
    // the user's Helium, when there is one (`helium-browser` on PATH)
    property string heliumBin: ""
    Process {
        running: true
        command: ["sh", "-c", "command -v helium-browser"]
        stdout: StdioCollector {
            onStreamFinished: root.heliumBin = text.trim()
        }
    }
    // an app window of Helium for a page: "chrome-<site>__<path>-<profile>" (24.11); its installed
    // web apps are "chrome-<32 letters>-<profile>", without the "__"
    function isHeliumIsland(w) {
        return !!w && /^chrome-.+__.*-[^-]+$/.test(w.app_id || "");
    }
    property bool heliumWaiting: false
    property var heliumBefore: []
    function openHelium(u) {
        leave();
        heliumBefore = Niri.windows.map(w => w.id);
        heliumWaiting = true;
        heliumWait.restart();
        // a page of its own each time: Helium has no way to hand an open app window another one
        Quickshell.execDetached([heliumBin, "--app=" + u]);
    }
    // the remembered site's pages from now on in Helium (our island's button)
    function toHelium(url) {
        const u = String(url || "");
        const h = site(u);
        if (!h || heliumBin === "")
            return;
        const list = (Config.island.helium || []).filter(d => d !== h);
        Config.island.helium = list.concat([h]);
        last = u;
        openHelium(u);
    }
    function forgetSite(d) {
        Config.island.helium = (Config.island.helium || []).filter(x => x !== d);
    }
    Timer {
        id: heliumWait
        interval: 15000
        onTriggered: root.heliumWaiting = false
    }
    // an island of a shell from before (a restart: its program outlives the shell), steered by no
    // one: ours closed once, when niri first tells the windows; a Helium one (the user's page,
    // logged in) is the island again, seen through no more (its opacity was this shell's to know)
    property bool swept: false
    Connections {
        target: Niri
        function onWindowsChanged() {
            if (!root.swept && Niri.windows.length) {
                root.swept = true;
                if (!proc.running)
                    Niri.windows.filter(w => w.title === root.ownTitle).forEach(w => Niri.closeWindow(w.id));
                const h = root.heliumId < 0 && !root.heliumWaiting ? Niri.windows.filter(w => root.isHeliumIsland(w)) : [];
                if (h.length && !proc.running) {
                    root.heliumId = h[h.length - 1].id;
                    if (Niri.windowOpacity)
                        Niri.action("SetWindowOpacity", {
                            "id": root.heliumId
                        });
                }
            }
            if (root.heliumWaiting) {
                const w = Niri.windows.find(x => root.heliumBefore.indexOf(x.id) < 0 && root.isHeliumIsland(x));
                if (w) {
                    root.heliumId = w.id;
                    root.heliumWaiting = false;
                    heliumWait.stop();
                    place.restart();
                }
            } else if (root.heliumId >= 0 && !Niri.windows.some(x => x.id === root.heliumId)) {
                // closed by its own ✕ or Ctrl+W
                root.heliumId = -1;
                root.alpha = 1;
            }
        }
    }
    // Helium opens its window at a size of its own: ours, in the corner niri's rule put it in
    function fitHelium() {
        if (!win)
            return;
        const s = startSize();
        opened = s;
        fitted = true;
        size(s[0], s[1]);
        const c = corner[output];
        if (c)
            move(c[0] - s[0] - 24, c[1] - s[1] - 24);
    }

    // landscape, like a window: the portrait "phone" (460×720) confused people (20.10); the user's
    // own size once they resized it (Config.island.size); never more than the screen's free part
    property var opened: []
    property bool fitted: false             // niri gave it the size asked for (an older rule may not)
    function startSize() {
        const sc = Shell.screenByName(Niri.focusedOutput) || Shell.primaryScreen;
        const W = sc ? sc.width : 1920, H = sc ? sc.height : 1080;
        const s = Config.island.size || [];
        const w = s.length === 2 ? s[0] : 960, h = s.length === 2 ? s[1] : 640;
        return [Math.round(Math.max(360, Math.min(w, W * 0.9))), Math.round(Math.max(300, Math.min(h, H * 0.85)))];
    }
    // resized by hand: kept for the next time (moves and full screen don't change it)
    Timer {
        id: keepSize
        interval: 800
        onTriggered: {
            const b = root.box, o = root.opened;
            if (!b || o.length !== 2)
                return;
            // a size niri set itself (a rule of before) is no choice of the user's
            if (Math.abs(b[2] - o[0]) < 8 && Math.abs(b[3] - o[1]) < 8) {
                root.fitted = true;
                return;
            }
            if (!root.fitted)
                return;
            root.opened = [Math.round(b[2]), Math.round(b[3])];
            Config.island.size = root.opened;
        }
    }

    // the search engine's results for the words (Settings → Screenshots: Config.circle.engine)
    function searchUrl(text, engine) {
        const e = Engines.engines[engine || Config.circle.engine] || Engines.engines.google;
        return e.url.replace("%s", encodeURIComponent(String(text || "").trim().replace(/\s+/g, " ")));
    }
    function search(text) {
        if (String(text || "").trim())
            open(searchUrl(text));
    }
    // a picture to Google Lens: a page of ours posts it (the PNG inline), the results come back here
    readonly property string lensFile: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/angelos-island-lens.html"
    function lensPage(b64, ts, mime) {
        return '<!doctype html><meta charset="utf-8"><title>Google Lens…</title>' + '<body style="background:#16141c;color:#d8d0ea;font:16px sans-serif;display:grid;place-items:center;height:100vh;margin:0">' + '<form id="f" method="post" enctype="multipart/form-data" action="https://lens.google.com/v3/upload?ep=ccm&amp;hl=' + Qt.locale().name.split("_")[0] + '&amp;st=' + ts + '">' + '<input type="file" name="encoded_image" id="i" hidden></form><p>Google Lens…</p><script>' + 'const b = atob("' + b64 + '"), a = new Uint8Array(b.length);' + 'for (let k = 0; k < b.length; k++) a[k] = b.charCodeAt(k);' + 'const dt = new DataTransfer(); dt.items.add(new File([a], "circle.png", {type: "' + mime + '"}));' + 'document.getElementById("i").files = dt.files; document.getElementById("f").submit();</script>';
    }
    // a picture asked for while the last one is still read goes next (it was dropped); nothing to
    // send is said, not silent
    property string lensNext: ""
    function lens(png) {
        if (!png) {
            lensFailed();
            return;
        }
        // the results in angelOS's own window (services/LensSearch); off: Google's page here
        if (Config.circle.lensWindow) {
            LensSearch.search(png);
            return;
        }
        if (lensReader.running) {
            lensNext = png;
            return;
        }
        lensReader.png = png;
        lensReader.command = ["base64", "-w0", png];
        lensReader.running = true;
    }
    function lensFailed() {
        Quickshell.execDetached(["notify-send", "-a", "angelOS", "-i", "dialog-warning", "-t", "5000", I18n.t("Поиск по картинке не открылся", "Search by picture didn't open"), I18n.t("Снимок не сохранился — попробуйте ещё раз", "The shot wasn't saved — try again")]);
    }
    Process {
        id: lensReader
        property string png: ""
        stdout: StdioCollector {
            onStreamFinished: {
                if (!/^[A-Za-z0-9+\/=]+$/.test(text)) {
                    root.lensFailed();
                    return;
                }
                // Settings → Screenshots may keep JPEGs (capture.shotFormat)
                lensOut.setText(root.lensPage(text, Date.now(), /\.jpe?g$/i.test(lensReader.png) ? "image/jpeg" : "image/png"));
                root.open("file://" + root.lensFile);
            }
        }
        onExited: {
            if (!root.lensNext)
                return;
            const next = root.lensNext;
            root.lensNext = "";
            Qt.callLater(root.lens, next);
        }
    }
    FileView {
        id: lensOut
        path: root.lensFile
        blockWrites: true       // on disk before the island is told to load it
        blockLoading: false
        printErrors: false
    }

    // the island's ↗: its page now to the default browser (never back into the island)
    function toBrowser(url) {
        const u = String(url || "");
        if (/^https?:/i.test(u) || u === "file://" + lensFile)
            Quickshell.execDetached(["xdg-open", u]);
    }
    function close() {
        carry = null;
        place.stop();
        placing = null;
        if (kind === "helium") {
            const id = heliumId;
            heliumId = -1;
            heliumWaiting = false;
            alpha = 1;
            if (id >= 0)
                Niri.closeWindow(id);
            return;
        }
        send({
            "cmd": "quit"
        });
    }
    function send(c) {
        seq++;
        c.seq = seq;
        cmd.setText(JSON.stringify(c));
    }

    // ---- the ear's and Mod+Alt+I's ----
    function setPinned(on) {
        if (!win || !canPin)
            return;
        Niri.action("SetWindowFlags", {
            "id": win.id,
            "on_top": on,
            "sticky": on
        });
    }
    // see-through in steps (the ear's click), by the wheel in between; never below 30 %
    readonly property var alphaSteps: [1, 0.85, 0.7, 0.5]
    function setAlpha(a) {
        if (!win || !Niri.windowOpacity)
            return;
        alpha = Math.max(0.3, Math.min(1, Math.round(a * 20) / 20));
        Niri.action("SetWindowOpacity", alpha < 1 ? {
            "id": win.id,
            "opacity": alpha
        } : {
            "id": win.id
        });
    }
    function nextAlpha() {
        const i = alphaSteps.findIndex(s => s < alpha - 0.01);
        setAlpha(i < 0 ? 1 : alphaSteps[i]);
    }
    // put away: out of sight and out of the Dock (an app hidden, ⌘H's way), the page kept
    function putAway() {
        if (!win || away)
            return;
        const h = Object.assign({}, Minimize.hidden);
        h[win.id] = true;
        Minimize.hidden = h;
        if (Niri.nativeMinimize)
            Niri.action("MinimizeWindow", {
                "id": win.id,
                "now": true
            });
        else
            Minimize.minimize(win.id);
    }
    // back in front: from away, from another desk, from under other windows
    function bringBack() {
        if (!win)
            return;
        if (away) {
            Minimize.restore(win.id, true, Niri.focusedOutput);
            return;
        }
        const ws = Niri.workspaceById(win.workspace_id);
        const here = Niri.focusedOutput;
        if (ws && !win.is_sticky && (!ws.is_active || ws.output !== here)) {
            const to = Minimize.currentDesk(here);
            if (to && to.id !== ws.id)
                Niri.action("MoveWindowToWorkspace", {
                    "window_id": win.id,
                    "reference": {
                        "Id": to.id
                    },
                    "focus": false
                });
        }
        Niri.focusWindow(win.id);
    }
    // Mod+Alt+I: in front with the focus → away; else → in front; none → the last page again
    function toggle() {
        if (!win) {
            if (!running && last)
                open(last);
            return;
        }
        if (!away && Niri.focusedWindowId === win.id)
            putAway();
        else
            bringBack();
    }

    // dragged past an edge: back onto the screen (once the drag has settled). Near an edge it
    // clings to it while dragged on angel-niri (its magnetic edges); on a niri without, the shell
    // puts it against the edge once let go
    Timer {
        id: keepIn
        interval: 350
        onTriggered: {
            if (!root.win || !root.box || root.dragged)
                return;
            const a = root.area(), bx = root.box, m = 16, near = 48;
            // past an edge: back to where the magnet would hold it (a gap in, as niri's gaps)
            let x = bx[0] < a.l ? a.l + m : bx[0] + bx[2] > a.r ? a.r - bx[2] - m : bx[0];
            let y = bx[1] < a.t ? a.t + m : bx[1] + bx[3] > a.b ? a.b - bx[3] - m : bx[1];
            x = Math.max(a.l, Math.min(x, a.r - bx[2]));
            y = Math.max(a.t, Math.min(y, a.b - bx[3]));
            if (!Niri.moveWithPointer) {
                if (x - a.l < near)
                    x = a.l + m;
                else if (a.r - x - bx[2] < near)
                    x = a.r - bx[2] - m;
                if (y - a.t < near)
                    y = a.t + m;
                else if (a.b - y - bx[3] < near)
                    y = a.b - bx[3] - m;
            }
            if (Math.abs(x - bx[0]) > 0.5 || Math.abs(y - bx[1]) > 0.5)
                root.move(x, y);
        }
    }
    function move(x, y) {
        Niri.action("MoveFloatingWindow", {
            "id": win.id,
            "x": x === null ? {
                "AdjustFixed": 0
            } : {
                "SetFixed": x
            },
            "y": y === null ? {
                "AdjustFixed": 0
            } : {
                "SetFixed": y
            }
        });
    }
    function size(w, h) {
        Niri.action("SetWindowWidth", {
            "id": win.id,
            "change": {
                "SetFixed": Math.round(w)
            }
        });
        Niri.action("SetWindowHeight", {
            "id": win.id,
            "change": {
                "SetFixed": Math.round(h)
            }
        });
    }
    function fullscreen() {
        if (!win)
            return;
        Niri.action("FullscreenWindow", {
            "id": win.id
        });
    }

    FileView {
        id: cmd
        path: root.cmdFile
        blockLoading: false
        printErrors: false
    }

    Process {
        id: proc
        environment: ({
                "QML_XHR_ALLOW_FILE_READ": "1",
                "QT_FORCE_STDERR_LOGGING": "1"
            })
        stderr: SplitParser {
            onRead: line => {
                const i = line.indexOf("ISLAND {");
                if (i < 0)
                    return;
                let ev;
                try {
                    ev = JSON.parse(line.slice(i + 7));
                } catch (e) {
                    return;
                }
                if (ev.ev === "fullscreen")
                    root.fullscreen();
                else if (ev.ev === "browser")
                    root.toBrowser(ev.url);
                else if (ev.ev === "helium" && /^https?:/i.test(ev.url || ""))
                    root.toHelium(ev.url);
            }
        }
        onExited: {
            // no qml6 or no QtWebEngine: the link still opens
            if (!root.shown && root.kind !== "helium")
                Quickshell.execDetached(["xdg-open", root.first]);
            if (root.kind === "")
                root.alpha = 1;
        }
    }
}
