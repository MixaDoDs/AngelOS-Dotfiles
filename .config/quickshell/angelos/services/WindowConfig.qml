pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.config

Singleton {
    id: root
    property int gaps: 16
    property string center: "never"
    property string defaultWidth: ""      // "proportion 0.5" | "fixed 1200" | "" (niri default)
    property var presets: []              // Mod+R cycle
    property string frame: "focus"        // focus (niri's ring around the focused one) | all (a pixel border on every window) | none
    property var apps: ({})               // app-id -> width
    property var taskmgr: null            // task manager floating rule as written (window-config.py)
    property bool loaded: false
    property string log: ""

    // "proportion 0.5" -> "50%", "fixed 900" -> "900" (niri msg action set-window-width)
    function niriArg(w) {
        const m = String(w).match(/^(proportion|fixed)\s+([\d.]+)$/);
        if (!m)
            return "";
        return m[1] === "proportion" ? Math.round(parseFloat(m[2]) * 1000) / 10 + "%" : String(Math.round(parseFloat(m[2])));
    }
    function label(w) {
        const m = String(w || "").match(/^(proportion|fixed)\s+([\d.]+)$/);
        if (!m)
            return I18n.t("как у niri", "niri default");
        if (m[1] === "fixed")
            return m[2] + " px";
        const p = parseFloat(m[2]);
        const known = {
            "0.25": "1/4",
            "0.33333": "1/3",
            "0.5": "1/2",
            "0.66667": "2/3",
            "0.75": "3/4",
            "1": I18n.t("вся ширина", "full")
        };
        return known[String(Math.round(p * 100000) / 100000)] || Math.round(p * 100) + "%";
    }
    readonly property var choices: [
        {
            "label": "1/4",
            "value": "proportion 0.25"
        },
        {
            "label": "1/3",
            "value": "proportion 0.33333"
        },
        {
            "label": "1/2",
            "value": "proportion 0.5"
        },
        {
            "label": "2/3",
            "value": "proportion 0.66667"
        },
        {
            "label": "3/4",
            "value": "proportion 0.75"
        },
        {
            "label": I18n.t("вся", "full"),
            "value": "proportion 1.0"
        }
    ]

    // remember a width for an app and resize its open windows right away
    function setAppWidth(appId, width) {
        const a = {};
        a[appId] = width || null;
        save({
            "apps": a
        });
        if (width)
            applyLive(appId, width);
    }
    function applyLive(appId, width) {
        const arg = niriArg(width);
        if (!arg)
            return;
        for (const w of Niri.windows.filter(w => w.app_id === appId && !w.is_floating))
            Quickshell.execDetached(["niri", "msg", "action", "set-window-width", "--id", String(w.id), arg]);
    }
    // Settings → Windows → Desktop: every new window floats (a niri rule, ThemeExport), and the
    // open ones follow right away. Off (the Strip): the windows this floated go back to the
    // columns; the ones floating before stay. On angel-niri the same switch is the stacking mode
    // (niri floats the windows itself, gives them title bars and puts the columns back after);
    // Mod+Ctrl+Shift+M and the bar's mode button flip it too. Golden Gate is always Desktop and
    // leaves the switch alone, so the pixel skins get back what they had.
    readonly property bool floatAll: GoldenGate.on || Theme.desktop10 || Config.windows.floatAll
    // angel-niri's Desktop: it keeps the empty desk at the end out of sight, a "+" opens it
    // (Niri.openSpareDesk): Mission Control's, the Golden Gate menu bar's (MacDesks). Shown while
    // the last desk has windows (niri's own test: an empty last desk in front is the new one)
    readonly property bool desktopMode: Niri.nativeMinimize && floatAll
    function newDeskShown(output) {
        const l = Niri.workspacesOn(output);
        return desktopMode && l.length > 0 && Niri.windowsOn(l[l.length - 1].id).length > 0;
    }
    // the OSD and the first-time hint (modules/osd/Osd.qml): a flip by hand, not a skin change
    signal modeFlipped(bool desktop, bool locked)
    property var _floatedByUs: []
    function setFloatAll(on) {
        if (GoldenGate.on || Theme.desktop10) {
            modeFlipped(true, true);
            return;
        }
        if (Config.windows.floatAll === on)
            return;
        // each side's windows come back as they were (off by default)
        if (Config.windows.stackMemory && Niri.nativeMinimize) {
            StackMemory.run(on ? "strip" : "desk", on ? "desk" : "strip", () => {
                if (Config.windows.floatAll === on)
                    return;
                Config.windows.floatAll = on;
                root.modeFlipped(on, false);
                Sounds.play(on ? "desktopOn" : "desktopOff");
            }, null);
            return;
        }
        Config.windows.floatAll = on;
        modeFlipped(on, false);
        Sounds.play(on ? "desktopOn" : "desktopOff");
        if (Niri.nativeMinimize)
            return;
        if (on) {
            const ids = Niri.windows.filter(w => !w.is_floating).map(w => w.id);
            _floatedByUs = ids;
            for (const id of ids)
                Quickshell.execDetached(["niri", "msg", "action", "move-window-to-floating", "--id", String(id)]);
        } else {
            const open = Niri.windows.map(w => w.id);
            for (const id of _floatedByUs.filter(i => open.includes(i)))
                Quickshell.execDetached(["niri", "msg", "action", "move-window-to-tiling", "--id", String(id)]);
            _floatedByUs = [];
        }
    }
    // write the task manager rule only when it differs from what is in the file
    property var _pendingTaskmgr: undefined
    function setTaskManager(spec) {
        if (!loaded) {
            _pendingTaskmgr = spec;
            return;
        }
        if (JSON.stringify(spec || null) === JSON.stringify(taskmgr || null))
            return;
        if (writer.running) {
            _pendingTaskmgr = spec;
            return;
        }
        _pendingTaskmgr = undefined;
        save({
            "taskmgr": spec
        });
    }
    // angel-niri (our fork, Niri.nativeMinimize): square windows get pixel staircase corners —
    // two steps of one 2 px art pixel, the corner the GTK and Qt themes draw (templates/niri.kdl).
    // Not in Golden Gate, whose windows round like a Mac's
    readonly property bool pixelCorners: Niri.nativeMinimize && Config.windows.pixelCorners && !GoldenGate.on && !Theme.desktop10
    function applyCorners() {
        if (Niri.nativeMinimize)
            Niri.action("SetPixelCorners", {
                "pixel": pixelCorners ? 2 : 0,
                "steps": 2
            });
    }
    onPixelCornersChanged: applyCorners()
    // angel-niri: window shadows as dithered 2 px dots, the focused one in the accent (its glow);
    // colours and softness are templates/niri.kdl's `shadow` (no `on` there: stock niri draws none).
    // None in Desktop (Golden Gate included): the owner wants its windows flat
    readonly property bool pixelShadow: Niri.nativeMinimize && Config.windows.pixelShadow && !floatAll
    function applyShadow() {
        if (Niri.nativeMinimize)
            Niri.action("SetPixelShadow", {
                "pixel": pixelShadow ? 2 : 0
            });
    }
    onPixelShadowChanged: applyShadow()
    // angel-niri: the overview in pixels — sharp thumbnails, a pixel frame and
    // the desk's number in the title font (its native size × the art pixel) by each workspace
    readonly property bool pixelOverview: Niri.nativeMinimize && Config.windows.pixelOverview && !GoldenGate.on && !Theme.desktop10
    readonly property string overviewFont: Theme.fontTitle + " " + (Theme.fontNative[Theme.fontTitle] || 9) * Theme.u
    function applyOverview() {
        if (Niri.nativeMinimize)
            Niri.action("SetPixelOverview", {
                "pixel": pixelOverview ? 2 : 0,
                "font": overviewFont
            });
    }
    onPixelOverviewChanged: applyOverview()
    // angel-niri: a sparse grid of dark dots over every window but the focused one;
    // none in Desktop (Golden Gate included), like the shadows: its windows stay flat
    readonly property bool inactiveDim: Niri.nativeMinimize && Config.windows.inactiveDim && !floatAll
    function applyDim() {
        if (Niri.nativeMinimize)
            Niri.action("SetInactiveDim", {
                "pixel": inactiveDim ? 2 : 0,
                "alpha": 0.5,
                "outputs": dimOutputs
            });
    }
    onInactiveDimChanged: applyDim()
    // only on these monitors (the others are for work); empty: every one
    readonly property var dimOutputs: Config.windows.dimOutputs || []
    onDimOutputsChanged: applyDim()
    // angel-niri: a program pinned by hand opens its first window on its monitor and desk, and the
    // view goes there (Settings → Windows → Program places, a window's right-click menu). niri
    // keeps the pins itself; off, they are kept but not used
    readonly property bool remember: Niri.nativeMinimize && Config.windows.remember
    function applyRemember() {
        if (Niri.nativeMinimize)
            Niri.action("SetRememberWindows", {
                "on": remember
            });
    }
    onRememberChanged: applyRemember()
    property var places: ({})            // app-id -> {output, workspace (a name or null), workspace_idx (from 0), floating}
    // every program in Desktop where and as big as it was closed (Settings → Windows → Program
    // places; off by default, pins win): scripts/window-memory.py, told whether Desktop is on
    Process {
        id: memoryDaemon
        running: Config.ready && Niri.available && Config.windows.rememberAll === true
        stdinEnabled: true
        command: ["python3", "-u", Quickshell.shellDir + "/scripts/window-memory.py"]
        onRunningChanged: {
            if (running)
                tell();
            else if (Config.ready && Niri.available && !Config.windows.rememberAll)
                Niri.request({ "WindowMemory": {} }, null, true);
        }
        function tell() {
            if (running)
                write("desk " + (root.floatAll ? "on" : "off") + "\n");
        }
    }
    // where a window is now: {output, idx (from 1), name, floating}; null when minimized
    function placeOf(w) {
        const ws = w ? Niri.workspaceById(w.workspace_id) : null;
        return ws && !Niri.isHidden(ws) ? {
            "output": ws.output,
            "idx": ws.idx,
            "name": ws.name || "",
            "floating": !!w.is_floating
        } : null;
    }
    // pin a program's place (as placeOf gives it); null forgets it
    function setPlace(appId, p) {
        const args = {
            "app_id": appId
        };
        const all = Object.assign({}, places);
        if (p) {
            Object.assign(args, {
                "output": p.output,
                "workspace": p.idx,
                "workspace_name": p.name || null,
                "floating": !!p.floating
            });
            all[appId] = {
                "output": p.output,
                "workspace": p.name || null,
                "workspace_idx": p.idx - 1,
                "floating": !!p.floating
            };
        } else {
            delete all[appId];
        }
        Niri.action("SetAppPlace", args);
        places = all;
    }
    // a pin as placeOf gives it
    function placeFor(appId) {
        const s = places[appId];
        return s ? {
            "output": s.output,
            "idx": s.workspace_idx + 1,
            "name": s.workspace || "",
            "floating": !!s.floating
        } : null;
    }
    FileView {
        path: Config.home + "/.local/state/angel-niri/windows.json"
        printErrors: false
        onLoaded: {
            try {
                root.places = JSON.parse(text()).pins || {};
            } catch (e) {
                root.places = {};
            }
        }
    }
    // angel-niri: a minimized window goes with the close animation (Golden Gate flies it into
    // the Dock instead)
    readonly property bool minimizeFade: Niri.nativeMinimize && !GoldenGate.on && Minimize.flightMs === 0
    function applyMinimizeFade() {
        if (Niri.nativeMinimize)
            Niri.action("SetMinimizeFade", {
                "on": minimizeFade
            });
    }
    onMinimizeFadeChanged: applyMinimizeFade()
    // angel-niri: the clipboard outlives the program it was copied from (niri keeps a copy in memory)
    readonly property bool clipboardKeep: Niri.nativeMinimize && Config.windows.clipboardKeep
    function applyClipboardKeep() {
        if (Niri.nativeMinimize)
            Niri.action("SetClipboardKeep", {
                "on": clipboardKeep
            });
    }
    onClipboardKeepChanged: applyClipboardKeep()
    // angel-niri: a program doesn't minimize itself right after it copies (Bitwarden's
    // «Minimize on copy»); its own minimize button still works
    readonly property bool keepOnCopy: Niri.nativeMinimize && Config.windows.keepOnCopy
    function applyKeepOnCopy() {
        if (Niri.nativeMinimize)
            Niri.action("SetMinimizeOnCopy", {
                "on": !keepOnCopy
            });
    }
    onKeepOnCopyChanged: applyKeepOnCopy()
    // angel-niri: entering Desktop the other desks' windows are thrown in, leaving thrown back;
    // where a far one hits, angel-niri breaks the picture itself for a few seconds
    readonly property bool deskThrow: Niri.nativeMinimize && Config.windows.deskThrow
    function applyDeskThrow() {
        if (Niri.nativeMinimize)
            Niri.action("SetDeskThrow", {
                "on": deskThrow,
                "strength": ["calm", "normal", "wild"].indexOf(Config.windows.deskThrowFeel) < 0 ? 1 : ["calm", "normal", "wild"].indexOf(Config.windows.deskThrowFeel)
            });
    }
    onDeskThrowChanged: applyDeskThrow()
    readonly property string deskThrowFeel: Config.windows.deskThrowFeel
    onDeskThrowFeelChanged: applyDeskThrow()
    // angel-niri: throwing floating windows — they fly on after a drag, bounce, squash, sway
    readonly property var windowThrow: {
        const w = Config.windows;
        const on = Niri.nativeMinimize && w.throwOn;
        return {
            "strength": on ? w.throwStrength : 0,
            "bounce": on ? w.throwBounce : 0,
            "squash": on ? w.throwSquash : 0,
            "wobble": on ? w.throwWobble : 0
        };
    }
    function applyThrow() {
        if (Niri.nativeMinimize)
            Niri.action("SetWindowThrow", windowThrow);
    }
    onWindowThrowChanged: applyThrow()
    onOverviewFontChanged: {
        applyOverview();
        applyStacking();
    }
    readonly property string desktop10ButtonLook: ["win10", "win11", "angel"].includes(Config.desktop10Appearance.titleButtons) ? Config.desktop10Appearance.titleButtons : "win10"
    // Sent once the bindings of the same change have settled: right away, the skin's change read
    // floatAll before it followed Theme.desktop10 and sent "off" then "on" on every shell restart,
    // which took windows out of full screen and un-maximized them (13.12).
    function applyStacking() {
        Qt.callLater(sendStacking);
    }
    function sendStacking() {
        // On a shell restart the compositor already has the windows and their snap state.
        // Wait for the saved skin's key profile before sending a different stacking state.
        if (Config.ready && Niri.nativeMinimize &&
            (Config.settingsUi.skin !== "desktop10" || Theme.desktop10))
            Niri.action("SetStackingMode", {
                "on": floatAll,
                "gather": !Theme.desktop10,
                "title_font": Theme.desktop10 ? Theme.fontTitle + " 12" : overviewFont,
                // the pixel bars: "light" in a light heaven, the inactive ones pale instead of dark
                "title_style": GoldenGate.on ? "mac" : Theme.desktop10 ? (Theme.dark ? "desktop10-dark" : "desktop10-light") : !Theme.dark && !Angel.demon ? "light" : "win98",
                // one side for every window, by the skin (GTK's follows it, gtk-live.py): Desktop
                // as Windows 11, the Golden Gate as macOS — the owner, 26.10
                "title_buttons": GoldenGate.on ? "left" : Theme.desktop10 && Config.desktop10Appearance.buttonsSide === "left" ? "left" : "right",
                // Golden Gate: Settings → Windows → «The green light» (fullscreen as on a Mac, or maximize)
                "green": GoldenGate.on && Config.mac.greenButton !== "maximize" ? "fullscreen" : "maximize",
                // Settings → Halo → «Windows and the Halo» → around it (it reserves nothing itself
                // then): windows with niri's title bar go up to the top, the bar split around the
                // Halo; the others, and snapped ones whose buttons would be under it, keep clear
                // of it — on its screens only
                "top_inset": aroundHalo ? Halo.strip : 0,
                "notch": aroundHalo ? Halo.notch : 0,
                "notch_outputs": (Config.halo.screens || []).join(","),
                // Settings → Windows → «Window buttons» (GTK's follow, gtk-live.py)
                // Desktop 10: Personalization → Colors → «Window buttons» (Windows 10, 11 or angelOS's)
                "button_look": Theme.desktop10 ? desktop10ButtonLook : Config.windows.buttonLook === "keys" ? "keys" : "glyphs",
                // Desktop 10 → Personalization → Colours → «Title bars and window borders»: the
                // active bar in the accent, else white or dark as Windows 11's (an older
                // angel-niri ignores the key and keeps the accent bars)
                "title_accent": Theme.desktop10 && Config.desktop10Appearance.accentBorders
            });
    }
    readonly property bool aroundHalo: !Theme.desktop10 && Config.halo.enabled && Config.halo.windows === "maximized"
    onFloatAllChanged: {
        applyStacking();
        memoryDaemon.tell();
    }
    readonly property var _stackingLook: [Config.ready, Config.settingsUi.skin, GoldenGate.on, Theme.desktop10, Config.mac.greenButton, Config.halo.windows, Config.halo.enabled, Halo.strip, Halo.notch, String(Config.halo.screens), Config.windows.buttonLook, Config.desktop10Appearance.accentBorders, desktop10ButtonLook, Config.desktop10Appearance.buttonsSide]
    on_StackingLookChanged: applyStacking()
    Connections {
        target: Theme
        function onDarkChanged() {
            root.applyStacking();
        }
    }
    Connections {
        target: Angel
        function onDemonChanged() {
            root.applyStacking();
        }
    }
    // the title bars' look follows the skin even when the mode stays; the OSD says what the
    // windows are now (not while the shell starts and the skin comes up)
    Connections {
        target: GoldenGate
        function onOnChanged() {
            root.applyStacking();
            if (root._settled)
                root.modeFlipped(root.floatAll, GoldenGate.on);
        }
    }
    property bool _settled: false
    Timer {
        interval: 5000
        running: true
        onTriggered: root._settled = true
    }
    Connections {
        target: Shell
        function onLockedChanged() {
            if (!Shell.locked && Theme.desktop10)
                root.applyStacking();
        }
    }
    Connections {
        target: Niri
        function onWindowOpened(id) {
            const output = StartApps.monitorForWindow(Niri.windows.find(window => window.id === id));
            if (output)
                Niri.moveWindowToMonitor(id, output);
        }
        function onMinimizeProbedChanged() {
            root.applyBackgroundApps();
            root.applyCorners();
            root.applyShadow();
            root.applyOverview();
            root.applyDim();
            root.applyRemember();
            root.applyMinimizeFade();
            root.applyThrow();
            root.applyClipboardKeep();
            root.applyKeepOnCopy();
            root.applyDeskThrow();
            root.applyStacking();
        }
    }

    readonly property var backgroundApps: Config.windows.backgroundApps || []
    property bool backgroundAppsSupported: false
    property bool backgroundAppsProbed: false
    function setBackgroundApp(appId, on) {
        if (!appId)
            return;
        Config.windows.backgroundApps = on ? Array.from(new Set(backgroundApps.concat([appId]))) : backgroundApps.filter(id => id !== appId);
    }
    function applyBackgroundApps() {
        if (!Config.ready || !Niri.minimizeProbed)
            return;
        Niri.request({"Action": {"SetBackgroundApps": {"apps": backgroundApps}}}, (ok, err) => {
            backgroundAppsSupported = !err;
            backgroundAppsProbed = true;
        }, true);
    }
    onBackgroundAppsChanged: applyBackgroundApps()
    Connections {
        target: Config
        function onReadyChanged() { root.applyBackgroundApps(); }
    }

    readonly property bool busy: writer.running
    function save(changes) {
        if (writer.running)
            return;
        writer.command = ["python3", Quickshell.shellDir + "/scripts/window-config.py", JSON.stringify(changes)];
        writer.running = true;
    }
    Process {
        id: reader
        running: true
        command: ["python3", Quickshell.shellDir + "/scripts/window-config.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const v = JSON.parse(text);
                    root.gaps = v.gaps;
                    root.center = v.center;
                    root.defaultWidth = v.defaultWidth || "";
                    root.presets = v.presets || [];
                    root.frame = v.frame || "focus";
                    root.apps = v.apps || {};
                    root.taskmgr = v.taskmgr || null;
                    root.loaded = true;
                    if (root._pendingTaskmgr !== undefined)
                        root.setTaskManager(root._pendingTaskmgr);
                } catch (e) {
                    root.log = String(e);
                }
            }
        }
    }
    Process {
        id: writer
        stdout: StdioCollector {
            onStreamFinished: root.log = text.trim()
        }
        stderr: StdioCollector {
            onStreamFinished: if (text.trim())
                root.log = text.trim()
        }
        onExited: reader.running = true
    }
}
