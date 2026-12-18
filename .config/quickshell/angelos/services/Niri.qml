pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// niri IPC: event stream for state + a request socket for actions.
Singleton {
    id: root

    readonly property string socketPath: Quickshell.env("NIRI_SOCKET")
    readonly property bool available: socketPath !== ""

    property var workspaces: []       // sorted by output, idx; without the hidden ones (below) and desk 0
    // every workspace, the hidden ones too: a workspace named hiddenPrefix + output holds the
    // windows minimized on that output (services/Minimize — niri itself has no minimizing); the
    // shell's lists of desktops leave it out
    property var allWorkspaces: []
    readonly property string hiddenPrefix: "angelos-minimized-"
    function isHidden(ws) {
        return !!ws && String(ws.name || "").indexOf(hiddenPrefix) === 0;
    }
    // the angel's window for OBS (modules/y2k/StreamerCast) is the shell's own and nobody's to
    // see: kept out of `windows` (the taskbar, Alt+Tab, minimizing), its id and workspace here
    readonly property string castTitle: "angelOS · ангел для OBS"
    property int castWindowId: -1
    property int castWindowWs: -1
    function _isCast(w) {
        return w.app_id === "org.quickshell" && w.title === castTitle;
    }
    // the same for the privacy plates' window (modules/y2k/PrivacyCast)
    readonly property string plateTitle: "angelOS · Privacy для OBS"
    property int plateWindowId: -1
    property int plateWindowWs: -1
    function _isPlate(w) {
        return w.app_id === "org.quickshell" && w.title === plateTitle;
    }
    property var windows: []
    // Task buttons depend on window state and tiling order. Keep their input stable while
    // the full window list follows size and position changes for other consumers.
    property var taskWindows: []
    // niri's screencasts (CastsChanged…): who takes the screen now — Sensors' screen dot
    property var casts: []
    // angel-niri (our fork) minimizes for itself: a window reports is_minimized and is out of every
    // workspace (workspace_id null). Stock niri has no minimizing: services/Minimize keeps such
    // windows on a hidden workspace (isHidden above) instead
    property bool nativeMinimize: false
    property bool minimizeProbed: false     // asked once at start: stock niri answers Err to the action
    property bool desktop10Supported: false
    property bool desktop10Probed: false
    function _probeDesktop10() {
        // An unknown action is refused. A known action with a missing window is a no-op.
        request({
            "Action": {
                "StackingArrow": {
                    "direction": "down",
                    "id": 9007199254740991
                }
            }
        }, (ok, err) => {
            desktop10Supported = !err;
            desktop10Probed = true;
        }, true);
    }
    function _probeMinimize() {
        // a window id no session reaches: angel-niri knows the action and does nothing
        request({
            "Action": {
                "MinimizeWindow": {
                    "id": 9007199254740991,
                    "now": true
                }
            }
        }, (ok, err) => {
            nativeMinimize = !err;
            minimizeProbed = true;
        }, true);
    }
    // angel-niri from 24.11: a window's opacity from the shell (SetWindowOpacity), and on top /
    // sticky for floating windows outside stacking too (the mini island's ear: services/Island)
    property bool windowOpacity: false
    // and later the same day: magnetic edges, MoveWindowWithPointer (the ear moves the island)
    property bool moveWithPointer: false
    function _probeOpacity() {
        request({
            "Action": {
                "SetWindowOpacity": {
                    "id": 9007199254740991
                }
            }
        }, (ok, err) => windowOpacity = !err, true);
        request({
            "Action": {
                "MoveWindowWithPointer": {
                    "id": 9007199254740991
                }
            }
        }, (ok, err) => moveWithPointer = !err, true);
    }
    // angel-niri keeps a clean desk above desk 1 (set-desk-zero; the owner, 30.10: always on, no
    // switch): niri numbers it 0 and the desks with windows stay 1…N. It is left out of
    // `workspaces` — every list of desks and every "desk N" stays as it was — and asked for
    // through zeroDesk(); a window put on it makes it desk 1 (deskZeroTaken). Stock niri: none
    property bool deskZero: false
    function zeroDesk(output) {
        return allWorkspaces.find(w => w.output === output && w.idx === 0) || null;
    }
    // desk 0 of `output` became desk 1, every desk there one number on: what the shell keeps by
    // "output:number" (names, wallpapers) goes along with its desk
    signal deskZeroTaken(string output)
    function shiftDeskKeys(map, output) {
        const out = {};
        for (const k in map || {}) {
            const m = k.match(/^(.*):([0-9]+)$/);
            out[m && m[1] === output ? output + ":" + (Number(m[2]) + 1) : k] = map[k];
        }
        return out;
    }
    Component.onCompleted: if (available) {
        _probeDesktop10();
        _probeMinimize();
        _probeOpacity();
        request({
            "Action": {
                "SetDeskZero": {
                    "on": true
                }
            }
        }, (ok, err) => deskZero = !err, true);
    }
    property int focusedWindowId: -1
    // the window that lost the focus to nothing, and when: Desktop 10's taskbar takes the keyboard
    // on a click (OnDemand), so a press on the active window's button reaches Tasks with the focus
    // already gone; Tasks still counts it as the active one for a moment
    property int focusLostId: -1
    property real focusLostAt: 0
    // A title alone changes many times a second (a terminal's spinner, a player's track):
    // it is patched into its window in place and announced by this tick only, so the
    // taskbar, Alt+Tab and the title bars re-read one string instead of rebuilding
    // their lists. Read titles through titleOf(window).
    property int titleTick: 0
    function titleOf(w) {
        titleTick;
        return w ? w.title || "" : "";
    }
    // Where each window is and how big (window id -> niri's layout). A drag reports the dragged
    // window's place on every pass of niri's loop, a resize as often: kept here and announced by
    // layoutTick alone, never by a new `windows` — rebuilding that list re-ran ~120 bindings each
    // time, and niri dropped the event stream for reading too slowly. A window's own `layout` is
    // the one it had when the list was last rebuilt (its column order is always current there):
    // read where it is now through layoutOf(w), or a whole list through withLayouts(list) — both
    // follow layoutTick in bindings.
    property var _layouts: ({})
    property int layoutTick: 0
    function layoutOf(w) {
        layoutTick;
        return w ? _layouts[w.id] || w.layout || null : null;
    }
    // Fullscreen checks only care about size. A move alone need not wake their bindings.
    property int sizeTick: 0
    function windowSizeOf(w) {
        sizeTick;
        return w ? (_layouts[w.id] || w.layout)?.window_size : null;
    }
    function _storeLayout(id, previous, layout) {
        _layouts[id] = layout;
        const a = previous?.window_size, b = layout?.window_size;
        if (a?.[0] !== b?.[0] || a?.[1] !== b?.[1])
            Qt.callLater(root._bumpSizes);
    }
    function _bumpSizes() {
        sizeTick++;
    }
    function withLayouts(list) {
        layoutTick;
        return list.map(w => {
            const l = _layouts[w.id];
            return l && l !== w.layout ? Object.assign({}, w, {
                "layout": l
            }) : w;
        });
    }
    function _bumpLayouts() {
        layoutTick++;
    }
    property var keyboardLayouts: []
    property int currentLayout: 0
    property bool overviewOpen: false
    property bool ready: false
    readonly property string focusedOutput: {
        const ws = allWorkspaces.find(w => w.is_focused) || workspaces.find(w => w.is_focused);
        return ws ? ws.output : "";
    }
    readonly property var focusedWindow: windows.find(w => w.id === focusedWindowId) || null
    readonly property string layoutName: keyboardLayouts[currentLayout] || ""
    readonly property string layoutShort: shortLayout(layoutName)

    signal windowsReset()  // a complete IPC snapshot at the start of an event stream

    // emitted only after the initial state arrived (never on startup)
    signal workspaceActivated(var ws, bool focused)
    // a hidden workspace came to the front (scrolled to, the overview): services/Minimize
    signal hiddenActivated(var ws, var from)
    // the shell asked to focus a minimized window: services/Minimize brings it back
    signal restoreRequested(int id)
    // angel-niri: a window is about to be minimized (its own button, a taskbar, a bind): where it
    // is on `output` ([x, y, w, h], that output's logical px) and a PNG of it. niri minimizes it
    // a moment later unless services/Minimize does it first (MinimizeWindow now)
    signal minimizeRequested(int id, string output, var rect, string snapshot)
    // angel-niri, stacking mode: a right click on a window's title bar, at `pos` on `output`
    // (logical px) — Shell.desktopMenus opens the window's menu there
    signal windowMenuRequested(int id, string output, var pos, bool green)
    // angel-niri: a floating window snapped to a part of its screen, or left it (zone "") — Snap
    // Assist (services/SnapAssist); area: [x, y, w, h], the room the parts divide
    signal windowSnapped(int id, string output, string zone, var area)
    // angel-niri: a floating window dragged near the top of a screen (pos [x, y]), away again
    // (pos null) or let go there (dropped) — the snap bar (services/SnapAssist)
    signal windowDraggedNearTop(int id, string output, var pos, bool dropped)
    // angel-niri's desk throw: when each thrown window lands, hits or drops ({output, pos, in_ms, far, bottom})
    signal desksThrown(var hits)
    signal layoutSwitched(string name)
    signal configLoaded(bool failed)
    signal windowClosed(int id)
    signal windowOpened(int id)

    function shortLayout(name) {
        if (!name)
            return "";
        const map = {
            "English (US)": "EN",
            "Russian": "RU",
            "Ukrainian": "UA",
            "German": "DE",
            "French": "FR",
            "Japanese": "JP",
            "Belarusian": "BY",
            "Kazakh": "KZ"
        };
        if (map[name])
            return map[name];
        const m = name.match(/\(([A-Z]{2})\)/);
        return m ? m[1] : name.slice(0, 2).toUpperCase();
    }

    function workspacesOn(output) {
        return workspaces.filter(w => w.output === output);
    }
    function activeWorkspace(output) {
        return workspaces.find(w => w.output === output && w.is_active) || allWorkspaces.find(w => w.output === output && w.is_active && w.idx === 0) || null;
    }
    function windowsOn(wsId) {
        return windows.filter(w => w.workspace_id === wsId);
    }
    function workspaceById(id) {
        return workspaces.find(w => w.id === id) || allWorkspaces.find(w => w.id === id) || null;
    }
    function sortedWindows(list) {
        return list.slice().sort((a, b) => {
            const wa = workspaceById(a.workspace_id), wb = workspaceById(b.workspace_id);
            const oa = wa ? wa.output + ":" + ("00" + wa.idx).slice(-3) : "~";
            const ob = wb ? wb.output + ":" + ("00" + wb.idx).slice(-3) : "~";
            if (oa !== ob)
                return oa < ob ? -1 : 1;
            const pa = a.layout && a.layout.pos_in_scrolling_layout ? a.layout.pos_in_scrolling_layout : [999, 999];
            const pb = b.layout && b.layout.pos_in_scrolling_layout ? b.layout.pos_in_scrolling_layout : [999, 999];
            return pa[0] - pb[0] || pa[1] - pb[1] || a.id - b.id;
        });
    }

    // ---- actions ----
    function action(name, args) {
        const body = {};
        body[name] = args || {};
        request({
            "Action": body
        });
    }
    // angel-niri's Desktop: the empty desk it keeps at the end, in front (with the window if one
    // is given); left empty, it is hidden again (WindowConfig.newDeskShown)
    function openSpareDesk(output, windowId) {
        const a = {
            "output": output
        };
        if (windowId !== undefined)
            a.window = windowId;
        action("OpenSpareWorkspace", a);
    }
    function focusWorkspace(id) {
        action("FocusWorkspace", {
            "reference": {
                "Id": id
            }
        });
    }
    function focusWindow(id) {
        const w = windows.find(x => x.id === id);
        if (w && (w.is_minimized || isHidden(workspaceById(w.workspace_id)))) {
            restoreRequested(id);
            return;
        }
        action("FocusWindow", {
            "id": id
        });
    }
    function closeWindow(id) {
        action("CloseWindow", {
            "id": id
        });
    }
    function fullscreenWindow(id) {
        action("FullscreenWindow", {
            "id": id
        });
    }
    function maximizeWindow(id) {
        action("MaximizeWindowToEdges", {
            "id": id
        });
    }
    function toggleFloating(id) {
        action("ToggleWindowFloating", {
            "id": id
        });
    }
    function moveWindowToWorkspace(id, wsIdx) {
        action("MoveWindowToWorkspace", {
            "window_id": id,
            "reference": {
                "Index": wsIdx
            },
            "focus": false
        });
    }
    function moveWindowToMonitor(id, output) {
        action("MoveWindowToMonitor", {
            "id": id,
            "output": output
        });
    }
    function switchLayout(next) {
        action("SwitchLayout", {
            "layout": next === false ? "Prev" : "Next"
        });
    }
    function quit() {
        action("Quit", {
            "skip_confirmation": true
        });
    }
    function powerOffMonitors() {
        action("PowerOffMonitors", {});
    }
    function toggleOverview() {
        action("ToggleOverview", {});
    }

    // angel-niri: where the pointer is ({output, x, y} in the output, or null); stock niri
    // answers Err, pointerKnown turns false and nobody asks again
    // (pointerSeen: it answered — the same angel-niri has press/release binds, services/Chalk)
    property bool pointerKnown: true
    property bool pointerSeen: false
    function pointer(cb) {
        request("PointerPosition", (r, err) => {
            if (err)
                pointerKnown = false;
            else
                pointerSeen = true;
            cb(r ? r.PointerPosition : null);
        }, true);
    }

    // one request per connection (niri closes the socket after replying)
    property var _queue: []
    property var _current: null
    function request(obj, cb, quiet) {
        _queue.push({
            "body": JSON.stringify(obj),
            "cb": cb,
            "quiet": !!quiet
        });
        _pump();
    }
    function _pump() {
        if (_current || _queue.length === 0 || !available)
            return;
        _current = _queue.shift();
        req.connected = true;
    }

    Socket {
        id: req
        path: root.socketPath
        onConnectedChanged: {
            if (connected && root._current) {
                write(root._current.body + "\n");
                flush();
            } else if (!connected) {
                root._current = null;
                Qt.callLater(root._pump);
            }
        }
        onError: {
            root._current = null;
            connected = false;
        }
        parser: SplitParser {
            onRead: line => {
                const cur = root._current;
                try {
                    const reply = JSON.parse(line);
                    if (reply.Err && !(cur && cur.quiet))
                        console.warn("niri:", reply.Err, "←", cur ? cur.body.slice(0, 200) : "");
                    if (cur && cur.cb)
                        cur.cb(reply.Ok !== undefined ? reply.Ok : null, reply.Err || null);
                } catch (e) {
                    console.warn("niri reply parse:", e);
                }
                req.connected = false;
            }
        }
    }

    // ---- event stream ----
    Socket {
        id: events
        path: root.socketPath
        connected: root.available
        onConnectedChanged: {
            if (connected) {
                write('"EventStream"\n');
                flush();
            } else {
                reconnect.start();
            }
        }
        parser: SplitParser {
            onRead: line => root._handle(line)
        }
    }

    Timer {
        id: reconnect
        interval: 1000
        onTriggered: events.connected = true
    }

    // (the layout is _layouts' business: compared by the caller)
    function _sameBesidesTitle(a, b) {
        const ka = Object.keys(a), kb = Object.keys(b);
        if (ka.length !== kb.length)
            return false;
        for (const k of kb)
            if (k !== "title" && k !== "layout" && JSON.stringify(a[k]) !== JSON.stringify(b[k]))
                return false;
        return true;
    }

    function _sameTaskPosition(a, b) {
        const pa = a && a.pos_in_scrolling_layout;
        const pb = b && b.pos_in_scrolling_layout;
        return pa && pb ? pa[0] === pb[0] && pa[1] === pb[1] : !pa && !pb;
    }

    function _sameTaskWindow(a, b) {
        return a.app_id === b.app_id && a.workspace_id === b.workspace_id && a.is_focused === b.is_focused
            && a.is_urgent === b.is_urgent && a.is_shaded === b.is_shaded && a.is_minimized === b.is_minimized
            && a.left_output === b.left_output && a.left_workspace === b.left_workspace && _sameTaskPosition(a.layout, b.layout);
    }

    function _publishWindows(list, tasksChanged = true) {
        windows = list;
        if (tasksChanged)
            taskWindows = list;
    }

    function _updateWindowTitle(window, title) {
        if (window.title === title)
            return;
        window.title = title;
        const task = taskWindows.find(w => w.id === window.id);
        if (task && task !== window)
            task.title = title;
        titleTick++;
    }

    // While a window is dragged with Mod + mouse (niri's interactive move) niri reports it on
    // no workspace (workspace_id null) until it is dropped: the taskbar, Alt+Tab and the
    // window menu would lose it mid-drag. It keeps its last workspace, marked `moving`.
    function _keepWorkspace(w, old) {
        if (w.is_minimized !== undefined && !nativeMinimize)
            nativeMinimize = true;
        // (a minimized window is on no workspace for real; it keeps the screen it left, for the
        // taskbar of that screen — minimized by niri itself, Minimize has no origin for it)
        if (w.is_minimized) {
            const left = old && (old.left_output || (workspaceById(old.workspace_id) || {}).output);
            return left ? Object.assign({}, w, {
                "left_output": left,
                "left_workspace": old.left_workspace ?? old.workspace_id
            }) : w;
        }
        if (w.workspace_id === null || w.workspace_id === undefined) {
            if (old && old.workspace_id !== null && old.workspace_id !== undefined)
                return Object.assign({}, w, {
                    "workspace_id": old.workspace_id,
                    "moving": true
                });
        }
        return w;
    }

    function _setWorkspaces(list) {
        const taken = allWorkspaces.filter(w => w.idx === 0 && list.some(x => x.id === w.id && x.idx === 1 && x.output === w.output)).map(w => w.output);
        allWorkspaces = list.slice().sort((a, b) => a.output === b.output ? a.idx - b.idx : (a.output < b.output ? -1 : 1));
        workspaces = allWorkspaces.filter(w => !isHidden(w) && w.idx !== 0);
        for (const output of taken)
            deskZeroTaken(output);
    }

    function _handle(line) {
        let ev;
        try {
            ev = JSON.parse(line);
        } catch (e) {
            return;
        }
        if (ev.Ok !== undefined)
            return;
        const kind = Object.keys(ev)[0];
        const d = ev[kind];
        switch (kind) {
        case "WorkspacesChanged":
            _setWorkspaces(d.workspaces);
            if (!ready)
                readyTimer.restart();
            break;
        case "WorkspaceActivated":
            {
                const target = allWorkspaces.find(w => w.id === d.id);
                if (!target)
                    break;
                const switched = !target.is_active; // focus moving to another monitor is not a switch
                const from = allWorkspaces.find(w => w.output === target.output && w.is_active) || null;
                _setWorkspaces(allWorkspaces.map(w => {
                    const c = Object.assign({}, w);
                    if (w.output === target.output)
                        c.is_active = w.id === d.id;
                    if (d.focused)
                        c.is_focused = w.id === d.id;
                    return c;
                }));
                if (ready && switched && isHidden(target))
                    hiddenActivated(target, from);
                else if (ready && switched)
                    workspaceActivated(allWorkspaces.find(w => w.id === d.id), d.focused);
                break;
            }
        case "WorkspaceActiveWindowChanged":
            _setWorkspaces(allWorkspaces.map(w => w.id === d.workspace_id ? Object.assign({}, w, {
                    "active_window_id": d.active_window_id
                }) : w));
            break;
        case "WorkspaceUrgencyChanged":
            _setWorkspaces(allWorkspaces.map(w => w.id === d.id ? Object.assign({}, w, {
                    "is_urgent": d.urgent
                }) : w));
            break;
        case "WindowsChanged":
            {
                const cast = d.windows.find(w => root._isCast(w));
                castWindowId = cast ? cast.id : -1;
                castWindowWs = cast ? cast.workspace_id : -1;
                const plate = d.windows.find(w => root._isPlate(w));
                plateWindowId = plate ? plate.id : -1;
                plateWindowWs = plate ? plate.workspace_id : -1;
                const lay = {};
                for (const w of d.windows)
                    if (w.layout)
                        lay[w.id] = w.layout;
                _layouts = lay;
                Qt.callLater(root._bumpLayouts);
            }
            _publishWindows(d.windows.filter(w => !root._isCast(w) && !root._isPlate(w)).map(w => _keepWorkspace(w, windows.find(o => o.id === w.id))));
            {
                const f = d.windows.find(w => w.is_focused);
                focusedWindowId = f ? f.id : -1;
            }
            windowsReset();
            break;
        case "WindowOpenedOrChanged":
            if (_isCast(d.window) || d.window.id === castWindowId) {
                castWindowId = d.window.id;
                castWindowWs = d.window.workspace_id;
                break;
            }
            if (_isPlate(d.window) || d.window.id === plateWindowId) {
                plateWindowId = d.window.id;
                plateWindowWs = d.window.workspace_id;
                break;
            }
            {
                const old = windows.find(w => w.id === d.window.id);
                const next = _keepWorkspace(d.window, old);
                const was = _layouts[d.window.id] || (old ? old.layout : null);
                if (next.layout) {
                    _storeLayout(d.window.id, was, next.layout);
                    if (JSON.stringify(was) !== JSON.stringify(next.layout))
                        Qt.callLater(root._bumpLayouts);
                }
                if (old && _sameBesidesTitle(old, next) && _sameTaskPosition(was, next.layout)) {
                    _updateWindowTitle(old, next.title);
                    break;
                }
                const list = windows.filter(w => w.id !== d.window.id);
                const isNew = !old;
                let tasksChanged = isNew || !_sameTaskWindow(old, next);
                list.push(next);
                if (d.window.is_focused) {
                    focusedWindowId = d.window.id;
                    for (let i = 0; i < list.length; i++)
                        if (list[i].id !== d.window.id && list[i].is_focused) {
                            list[i] = Object.assign({}, list[i], {
                                "is_focused": false
                            });
                            tasksChanged = true;
                        }
                }
                if (!tasksChanged)
                    _updateWindowTitle(old, next.title);
                _publishWindows(list, tasksChanged);
                if (isNew && ready)
                    windowOpened(d.window.id);
                break;
            }
        case "WindowMinimizeRequested":
            if (ready)
                minimizeRequested(d.id, d.output || "", d.rect || null, d.snapshot || "");
            break;
        case "WindowMenuRequested":
            if (ready)
                windowMenuRequested(d.id, d.output || "", d.pos || [0, 0], !!d.green);
            break;
        case "WindowDraggedNearTop":
            if (ready)
                windowDraggedNearTop(d.id, d.output || "", d.pos || null, !!d.dropped);
            break;
        case "WindowSnapped":
            if (ready)
                windowSnapped(d.id, d.output || "", d.zone || "", d.area || [0, 0, 0, 0]);
            break;
        case "DesksThrown":
            if (ready)
                desksThrown(d.throws || []);
            break;
        case "WindowClosed":
            if (d.id === castWindowId) {
                castWindowId = -1;
                castWindowWs = -1;
            }
            if (d.id === plateWindowId) {
                plateWindowId = -1;
                plateWindowWs = -1;
            }
            delete _layouts[d.id];
            _publishWindows(windows.filter(w => w.id !== d.id));
            if (ready)
                windowClosed(d.id);
            if (focusedWindowId === d.id)
                focusedWindowId = -1;
            break;
        case "WindowFocusChanged":
            if (d.id === null && focusedWindowId !== -1) {
                focusLostId = focusedWindowId;
                focusLostAt = Date.now();
            }
            focusedWindowId = d.id === null ? -1 : d.id;
            _publishWindows(windows.map(w => w.is_focused === (w.id === d.id) ? w : Object.assign({}, w, {
                    "is_focused": w.id === d.id
                })));
            break;
        case "WindowFocusTimestampChanged":
            _publishWindows(windows.map(w => w.id === d.id ? Object.assign({}, w, {
                    "focus_timestamp": d.focus_timestamp
                }) : w), false);
            break;
        case "WindowUrgencyChanged":
            _publishWindows(windows.map(w => w.id === d.id ? Object.assign({}, w, {
                    "is_urgent": d.urgent
                }) : w));
            break;
        case "WindowLayoutsChanged":
            {
                // a place or a size: _layouts only. A column order (pos_in_scrolling_layout):
                // the lists too — the taskbar and Alt+Tab sort by it
                let order = false;
                for (const [id, layout] of d.changes) {
                    const previous = _layouts[id] || windows.find(w => w.id === id)?.layout;
                    if (!_sameTaskPosition(previous, layout) && windows.some(w => w.id === id))
                        order = true;
                    _storeLayout(id, previous, layout);
                }
                if (order)
                    _publishWindows(windows.map(w => {
                        const l = _layouts[w.id];
                        return l && l !== w.layout ? Object.assign({}, w, {
                            "layout": l
                        }) : w;
                    }));
                Qt.callLater(root._bumpLayouts);
                break;
            }
        case "KeyboardLayoutsChanged":
            keyboardLayouts = d.keyboard_layouts.names;
            currentLayout = d.keyboard_layouts.current_idx;
            break;
        case "KeyboardLayoutSwitched":
            currentLayout = d.idx;
            if (ready)
                layoutSwitched(layoutName);
            break;
        case "CastsChanged":
            casts = d.casts;
            break;
        case "CastStartedOrChanged":
            casts = casts.filter(c => c.stream_id !== d.cast.stream_id).concat([d.cast]);
            break;
        case "CastStopped":
            casts = casts.filter(c => c.stream_id !== d.stream_id);
            break;
        case "OverviewOpenedOrClosed":
            overviewOpen = d.is_open;
            break;
        case "ConfigLoaded":
            configLoaded(!!d.failed);
            break;
        }
    }

    // initial burst of events settles before we start animating
    Timer {
        id: readyTimer
        interval: 400
        onTriggered: root.ready = true
    }
}
