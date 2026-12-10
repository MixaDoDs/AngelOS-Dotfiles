pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import "DesktopPlacement.js" as Placement

// Widgets on the wallpaper: which, where, with what settings. Dragged by their title bar.
Singleton {
    id: root

    property bool editMode: false
    property var selectedUids: []
    // the screen edit mode was asked on: its bar (EditBarWindow) shows there, over the windows
    property string editScreen: ""
    property string _editFrom: ""
    function toggleEdit(screen) {
        _editFrom = screen || "";
        editMode = !editMode;
    }
    onEditModeChanged: {
        selectedUids = [];
        if (drag.group)
            drag = {uid: "", x: 0, y: 0};
        if (editMode)
            editScreen = _editFrom || Pointer.screen || (Shell.focusedScreen ? Shell.focusedScreen.name : "") || Shell.primaryName;
        _editFrom = "";
    }

    // ---- the look: angelOS's pixel windows or macOS Golden Gate cards ----
    // Config.desktop.widgetStyle: "auto" follows the skin (Golden Gate → cards), "pixel", "mac".
    // In hell (Theme.realm) the circle's look stays whatever the style: the built-in widgets
    // and the plugins that know it ("macLook") draw a card face of their own, the host draws
    // the card (widgets/MacWidgetCard) and drags it by the whole card in edit mode.
    readonly property string style: ["auto", "pixel", "mac"].includes(Config.desktop.widgetStyle) ? Config.desktop.widgetStyle : "auto"
    readonly property bool macStyle: Config.ready && (style === "mac" || (style === "auto" && (GoldenGate.on || Serp.on)))  // serp-skin
    readonly property bool macLook: macStyle && !Theme.hell
    // macOS widget measures (points, grown with the font scale): 16 pt inside, 22 pt corners
    function mpx(v) {
        return Math.round(v * Theme.fs);
    }
    readonly property int macPad: mpx(16)
    readonly property int macRadius: Serp.on ? Math.min(Serp.px(24), Math.round(Serp.radius * 1.4)) : mpx(22)  // serp-skin
    // SF Pro when it is installed (Display from 20 pt up, as Apple sets it), else the skin's
    // font (Inter); Config.mac.font wins when it is set
    readonly property bool sfPro: Theme.macFamilies.includes("SF Pro Text")
    readonly property string macTextFamily: Serp.on ? Serp.font : Config.mac.font && Theme.macFamilies.includes(Config.mac.font) ? Config.mac.font : sfPro ? "SF Pro Text" : Theme.macFont
    readonly property string macDisplayFamily: Serp.on ? Serp.font : Config.mac.font && Theme.macFamilies.includes(Config.mac.font) ? Config.mac.font : sfPro ? (Theme.macFamilies.includes("SF Pro Display") ? "SF Pro Display" : "SF Pro Text") : Theme.macFont
    function macFamily(px) {
        return px >= 20 ? macDisplayFamily : macTextFamily;
    }
    // colours from the theme in use (its flavour, light or dark): the Golden Gate skin's Mac
    // palette while it is on, the wallpaper's or a flavour's otherwise
    readonly property color macLabel: Serp.on ? Serp.text : Qt.alpha(Theme.text, 0.95)  // serp-skin
    readonly property color macSecondary: Serp.on ? Serp.subtext1 : Theme.mix(Theme.textDim, Theme.text, Theme.dark ? 0.15 : 0.4)
    readonly property color macTertiary: Serp.on ? Serp.subtext0 : Theme.dark ? Qt.alpha(Theme.textDim, 0.8) : Theme.mix(Theme.textDim, Theme.text, 0.15)
    readonly property color macSeparator: Serp.on ? Serp.line : Qt.alpha(Theme.text, Theme.dark ? 0.12 : 0.1)
    // the glass: a tint of the theme's surface over the blurred wallpaper (no blur: nearly
    // opaque, as macOS's Reduce Transparency); Golden Gate's clear … tinted slider moves it
    readonly property real macTintAlpha: Config.appearance.blur ? 0.46 + Math.max(0, Math.min(1, Config.mac.glass)) * 0.38 : 0.92
    readonly property color macFill: Serp.on ? Serp.cardFill : Qt.alpha(Theme.mix(Theme.face, Theme.dark ? "#000000" : "#ffffff", 0.12), macTintAlpha)
    readonly property color macEdge: Serp.on ? Serp.line : Theme.dark ? Qt.rgba(0, 0, 0, 0.45) : Qt.rgba(0, 0, 0, 0.1)
    readonly property color macRim: Serp.on ? "transparent" : Theme.dark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.7)
    readonly property color macShadow: Qt.rgba(0, 0, 0, Theme.dark ? 0.42 : 0.18)
    // a theme colour as ink on the glass: a flavour's dark accent (a wallpaper's) lifted on dark
    // glass, a pale one deepened on light glass — the hue stays
    function macInk(c) {
        const l = c.hslLightness;
        if (Theme.dark && l < 0.6)
            return Qt.hsla(c.hslHue, Math.max(c.hslSaturation, 0.45), 0.62, 1);
        if (!Theme.dark && l > 0.4)
            return Qt.hsla(c.hslHue, Math.max(c.hslSaturation, 0.45), 0.38, 1);
        return c;
    }
    // a set of distinct tints from the theme's accents (a flavour may repeat one: then the next)
    function macTints(n) {
        const pool = Serp.on ? [Serp.mauve, Serp.blue, Serp.peach, Serp.green, Serp.teal, Serp.red, Serp.pink] : [Theme.accent, Theme.accent2, Theme.accent4, Theme.accent3, Theme.ok, Theme.danger, Theme.title2].map(macInk);  // serp-skin
        const out = [];
        const far = (a, b) => Math.abs(a.r - b.r) + Math.abs(a.g - b.g) + Math.abs(a.b - b.b) > 0.3;
        for (const c of pool)
            if (out.length < n && out.every(o => far(o, c)))
                out.push(c);
        while (out.length < n)
            out.push(pool[out.length % pool.length]);
        return out;
    }
    readonly property var macColors: macTints(4)

    // Every widget lives twice (DesktopWidgetHost): its face in the backdrop,
    // which niri never slides — so it stays put however a workspace switch
    // starts, and shows in the overview — and an input copy at opacity 0 on
    // angelos-desktop, which slides with the workspaces. The input copy only
    // shows over the face while a button in it is hovered or pressed, or in a
    // drag / edit mode; then it steps aside for a switch:
    //   a switch the shell starts (workspace keys via `angelos ws`, the bar):
    //   prepareSwitch() hides it and waits for that frame before niri moves;
    //   a switch niri starts by itself: onWorkspaceActivated, a few frames late —
    //   only ever with the pointer on a widget's button.
    property var asideUntil: ({})            // screen -> ms: input copies hidden until
    property double asideClock: 0
    function steppedAside(screen) {
        return Niri.overviewOpen || (asideUntil[screen] || 0) > asideClock;
    }
    // how long niri's slide takes (cfg/animation.kdl: preset × slowdown) and a margin
    readonly property int switchMs: Math.round(WorkspaceAnim.slideMs * WorkspaceAnim.slowdown) + 80
    function stepAside(screen, ms) {
        const now = Date.now();
        const u = Object.assign({}, asideUntil);
        u[screen] = Math.max(u[screen] || 0, now + (ms || switchMs));
        asideUntil = u;
        asideClock = now;
        // one clock for every screen: wake up when the last of them is done, or
        // an earlier screen's end would leave a later one stepped aside for good
        let last = now;
        for (const k in u)
            last = Math.max(last, u[k]);
        settle.interval = Math.max(1, last - now + 20);
        settle.restart();
    }
    Timer {
        id: settle
        onTriggered: root.asideClock = Date.now()
    }
    Connections {
        target: Niri
        function onWorkspaceActivated(ws, focused) {
            if (ws && !Niri.overviewOpen && !WorkspaceAnim.captured && WorkspaceAnim.current.id !== "instant")
                root.stepAside(ws.output);
        }
    }

    // ---- a switch the shell starts: an input copy on show hides first ----
    property var job: null                   // {screen, go, frames}
    readonly property bool preparing: job !== null
    function shownOn(screen) {
        for (const uid of uidsFor(screen)) {
            const h = hosts[uid];
            if (h && h.visible && h.shown)
                return true;
        }
        return false;
    }
    function prepareSwitch(screen, go) {
        if (job)
            advance();                       // another key before the last one got through
        if (!screen || !shownOn(screen)) {
            go();
            return;
        }
        stepAside(screen, switchMs + 200);   // niri's own event makes it exact
        job = {
            "screen": screen,
            "go": go,
            "frames": 0
        };
        jobGuard.restart();
    }
    // Background: a frame of the desktop surface reached the screen. Two frames
    // after the change, or one and then quiet, and the copy is gone from it.
    function framePresented(screen) {
        const j = job;
        if (!j || j.screen !== screen)
            return;
        j.frames++;
        if (j.frames >= 2)
            advance();
        else
            jobQuiet.restart();
    }
    function advance() {
        const j = job;
        if (!j)
            return;
        job = null;
        jobQuiet.stop();
        jobGuard.stop();
        j.go();
    }
    Timer {
        id: jobQuiet
        interval: 14
        onTriggered: root.advance()
    }
    // no frame at all (a stalled window): go on anyway
    Timer {
        id: jobGuard
        interval: 70
        onTriggered: root.advance()
    }

    // ---- heaven ⇄ hell: the widgets burn over (DesktopWidgetHost draws it) ----
    // While the demon rules (and Y2K → Widgets in hell is on) the widgets live in
    // hell. A swap holds them until the glass breaks (Angel.holdWidgets); then they
    // burn over in burnMs — the old look goes, Theme.realm flips at the middle and
    // the new one shows. At start-up they are simply where they belong.
    readonly property bool hellWanted: Config.ready && Angel.demon && Config.y2k.hellWidgets
    property real burn: 1                    // 0 → 1 through a burn-over; 1 = settled
    property string burnTo: ""               // "hell" | "heaven" while burning
    readonly property bool burning: burnTo !== ""
    readonly property int burnMs: 1500
    property bool _realmSet: false
    onHellWantedChanged: Qt.callLater(settleRealm)
    Component.onCompleted: {
        Qt.callLater(settleRealm);
        if (Config.ready)
            Qt.callLater(migrate);
    }
    Connections {
        target: Config
        function onReadyChanged() {
            Qt.callLater(root.settleRealm);
        }
    }
    Connections {
        target: Angel
        function onHoldWidgetsChanged() {
            if (!Angel.holdWidgets)
                Qt.callLater(root.settleRealm);
        }
    }
    function settleRealm() {
        if (!Config.ready || Angel.holdWidgets)
            return;
        const want = hellWanted ? "hell" : "heaven";
        if (!_realmSet) {
            _realmSet = true;
            Theme.realm = want;
            return;
        }
        if (want === (burning ? burnTo : Theme.realm))
            return;
        // the quiet switch (Angel.instant, C1): straight over, no burn
        if (Angel.instant || Motion.still) {
            burnAnim.stop();
            burnTo = "";
            burn = 1;
            Theme.realm = want;
            return;
        }
        burnTo = want;
        burnAnim.restart();
    }
    // dev/owner (`angelos helper realm`): burn over to the other side and back, for a look
    function burnPreview(to) {
        burnTo = to === "hell" || to === "heaven" ? to : (Theme.hell ? "heaven" : "hell");
        burnAnim.restart();
        return burnTo;
    }
    NumberAnimation {
        id: burnAnim
        target: root
        property: "burn"
        from: 0
        to: 1
        duration: root.burnMs
        onFinished: {
            Theme.realm = root.burnTo || Theme.realm;
            root.burnTo = "";
            // the wish may have changed while it burned (a quick toggle)
            Qt.callLater(root.settleRealm);
        }
    }
    onBurnChanged: if (burnTo && burn >= 0.5 && Theme.realm !== burnTo)
        Theme.realm = burnTo

    property var hosts: ({})                 // uid -> DesktopWidgetHost, the input copy
    property var faces: ({})                 // uid -> DesktopWidgetHost, the face
    function registerFace(uid, item) {
        const m = Object.assign({}, faces);
        m[uid] = item;
        faces = m;
    }
    function unregisterFace(uid, item) {
        if (faces[uid] !== item)
            return;
        const m = Object.assign({}, faces);
        delete m[uid];
        faces = m;
    }
    property var drag: ({
            "uid": "",
            "x": 0,
            "y": 0
        })
    readonly property var groupOrigins: drag.group || null

    function startDrag(uid, screen, x, y, w, h) {
        const next = {uid, screen, x, y, w, h};
        if (editMode && selectedUids.includes(uid)) {
            const members = {};
            const obstacles = [];
            for (const id of uidsFor(screen)) {
                const face = faces[id];
                if (!face || !face.visible || face.width <= 0 || face.height <= 0)
                    continue;
                const bounds = {x: face.x, y: face.y, width: face.width, height: face.height};
                if (selectedUids.includes(id))
                    members[id] = bounds;
                else
                    obstacles.push(bounds);
            }
            if (members[uid] && Object.keys(members).length > 1) {
                next.group = members;
                next.obstacles = obstacles;
                next.offset = Qt.point(0, 0);
            }
        } else if (editMode && selectedUids.length) {
            selectedUids = [];
        }
        drag = next;
    }

    function updateGroupDrag(dx, dy, width, height) {
        const d = drag;
        const offset = Placement.groupOffset(Object.values(d.group), d.obstacles, dx, dy,
            width, height, snapOn ? gridPx : 1, gutter);
        if (offset && (offset.x !== d.offset.x || offset.y !== d.offset.y)
                && groupFits(d, offset, width, height))
            drag = Object.assign({}, d, {offset});
    }

    // A neighbour may be sitting away from its saved slot because a selected widget
    // occupied it. Check the settled layout at the new positions before showing a drop.
    function groupFits(d, offset, width, height) {
        const placed = {};
        for (const uid of uidsFor(d.screen)) {
            const face = faces[uid];
            if (!face || !face.visible || face.width <= 0 || face.height <= 0)
                continue;
            const member = d.group[uid];
            const x = member ? member.x + offset.x : face.wantedPlace.x;
            const y = member ? member.y + offset.y : face.wantedPlace.y;
            const p = settledPlace(uid, d.screen, x, y, face.width, face.height, width, height, placed);
            const bounds = {x: p.x, y: p.y, width: face.width, height: face.height};
            if (member && (p.x !== x || p.y !== y || Object.values(placed).some(r => Placement.intersects(bounds, r, gutter))))
                return false;
            placed[uid] = bounds;
        }
        return true;
    }

    function moveGroup(d) {
        if (!d.offset.x && !d.offset.y)
            return;
        _save((Config.desktop.widgets || []).map(w => {
            const member = d.group[w.uid];
            return member ? Object.assign({}, w, {x: member.x + d.offset.x, y: member.y + d.offset.y}) : w;
        }));
    }
    function registerHost(uid, item) {
        const m = Object.assign({}, hosts);
        m[uid] = item;
        hosts = m;
    }
    function unregisterHost(uid, item) {
        if (hosts[uid] !== item)
            return;
        const m = Object.assign({}, hosts);
        delete m[uid];
        hosts = m;
    }

    // `sizes`: the layouts it has (S/M/L in the right-click menu; L shows more). The pixel and
    // hell looks follow them; the macOS cards keep one layout (DesktopWidgets.macLook)
    readonly property var builtin: [
        {
            "type": "clock",
            "label": I18n.t("Часы", "Clock"),
            "icon": "calendar",
            "title": "clock",
            "sizes": ["s", "m", "l"]
        },
        {
            "type": "sysmon",
            "label": I18n.t("Системный монитор", "System monitor"),
            "icon": "chip",
            "title": "sysmon",
            "sizes": ["s", "m", "l"]
        },
        {
            // the cava spectrum and the player in one: S the spectrum, M the player, L both
            "type": "music",
            "label": I18n.t("Музыка", "Music"),
            "icon": "music",
            "title": "music",
            "sizes": ["s", "m", "l"]
        },
        {
            // a GIF, a picture, a silent video or a folder's slideshow (modules/desktop/widgets/PictureWidget)
            "type": "picture",
            "label": I18n.t("Картинка", "Picture"),
            "icon": "image",
            "title": "picture",
            "sizes": ["s", "m", "l"]
        },
        {
            "type": "note",
            "label": I18n.t("Заметка", "Note"),
            "icon": "note",
            "title": "note",
            "sizes": ["s", "m", "l"]
        },
        {
            "type": "disks",
            "label": I18n.t("Диски и папки", "Disks & folders"),
            "icon": "hdd",
            "title": "disks",
            "sizes": ["s", "m", "l"]
        },
        {
            // who is in your Discord call (services/DiscordVoice): S the faces, M with names, L the channel too
            "type": "discord",
            "label": I18n.t("Discord: кто в звонке", "Discord: who is in the call"),
            "icon": "headphones",
            "title": "discord",
            "sizes": ["s", "m", "l"]
        },
        {
            // the race of the stream's chat (services/StreamChat.race): a new track every stream,
            // the writers as cats on it; S the first three, M five, L ten on a bigger track
            "type": "chatrace",
            "label": I18n.t("Гонка чата стрима", "Stream chat race"),
            "icon": "fire",
            "title": "chatrace",
            "sizes": ["s", "m", "l"]
        },
        {
            // hell's own: offered, shown and spun only while the demon rules
            "type": "hellwheel",
            "label": I18n.t("Колесо Ада", "Wheel of Hell"),
            "icon": "pentagram",
            "title": "wheel666",
            "hell": true
        }
    ]
    // the types that became others (2026-10-09): cava → music S, nowplaying → music M, gif → picture
    readonly property var renamed: ({
            "cava": {
                "type": "music",
                "size": "s"
            },
            "nowplaying": {
                "type": "music",
                "size": "m"
            },
            "gif": {
                "type": "picture"
            }
        })
    function migrate() {
        const list = Config.desktop.widgets || [];
        if (!list.some(w => renamed[w.type]))
            return;
        _save(list.map(w => {
            const r = renamed[w.type];
            if (!r)
                return w;
            const out = Object.assign({}, w, {
                "type": r.type
            });
            if (r.size && !w.size)
                out.size = r.size;
            return out;
        }));
    }
    // the list arrives a moment after Config says it's ready (and may come back from a file
    // edited by hand): look again whenever it changes
    Connections {
        target: Config.desktop
        function onWidgetsChanged() {
            if (Config.ready)
                Qt.callLater(root.migrate);
        }
    }
    readonly property var pluginTypes: Plugins.desktopWidgets.map(p => ({
                "type": "plugin:" + p.id,
                "label": p.name,
                "icon": p.icon || "plug",
                "title": p.desktopTitle || p.id,
                "plugin": p
            }))
    // the demon's widgets (the Wheel of Hell) don't exist in heaven: not offered, not shown
    // (they stay in the settings and come back with her)
    readonly property var types: builtin.filter(t => !t.hell || Angel.hellShown).concat(pluginTypes)
    readonly property var widgets: (Config.desktop.widgets || []).filter(w => !!typeInfo(w.type))

    // "clock.exe" → "clock.sh": the ending picked in Settings → Appearance (I18n.exe)
    readonly property var suffixes: I18n.suffixes
    function titleOf(info) {
        if (!info)
            return "";
        return I18n.exe(I18n.label(info.title));
    }
    // widget size: 70–130 % of its natural size
    readonly property real minScale: 0.7
    readonly property real maxScale: 1.3
    function scaleOf(w) {
        return w && w.scale ? Math.max(minScale, Math.min(maxScale, w.scale)) : 1;
    }
    function setScale(uid, s) {
        const v = Math.round(Math.max(minScale, Math.min(maxScale, s)) * 100) / 100;
        _save((Config.desktop.widgets || []).map(w => w.uid === uid ? Object.assign({}, w, {
                    "scale": v
                }) : w));
    }

    // ---- S / M / L: the layout (the type's `sizes`; plugins have none) ----
    function sizesOf(info) {
        return info && info.sizes ? info.sizes : [];
    }
    function sizeOf(w) {
        const sizes = sizesOf(w ? typeInfo(w.type) : null);
        return !sizes.length ? "" : sizes.includes(w.size) ? w.size : sizes.includes("m") ? "m" : sizes[0];
    }
    function setSize(uid, size) {
        _patch(uid, {
            "size": size
        });
    }
    // ---- the frame: a little .exe window, a plain plate or none; each widget may differ ----
    readonly property var frameKinds: ["window", "plate", "none"]
    readonly property string frameDefault: frameKinds.includes(Config.desktop.widgetFrame) ? Config.desktop.widgetFrame : "window"
    function frameOf(w) {
        return w && frameKinds.includes(w.frame) ? w.frame : frameDefault;
    }
    function setFrame(uid, frame) {
        _patch(uid, {
            "frame": frameKinds.includes(frame) ? frame : ""
        });
    }
    function frameLabel(f) {
        return ({
                "window": I18n.t("Окошко ", "Window ") + I18n.exe(""),
                "plate": I18n.t("Плашка", "Plate"),
                "none": I18n.t("Без рамки", "No frame")
            })[f] || I18n.t("Как у всех", "Like the others");
    }
    // ---- its depth in a layered wallpaper (widgets/SceneWall, WidgetDepth): between the
    // layers where the nearer ones cover a little of it (auto), more of it, over it all, or
    // just behind one thing of the scene ("behind:<layer id>": the bench, the TV) ----
    readonly property var depthKinds: ["", "deep", "front"]
    function depthOk(d) {
        return depthKinds.includes(d) || (typeof d === "string" && d.startsWith("behind:"));
    }
    function depthOf(w) {
        return w && depthOk(w.depth) ? w.depth : "";
    }
    function setDepth(uid, depth) {
        _patch(uid, {
            "depth": depthOk(depth) ? depth : ""
        });
    }
    function depthLabel(d) {
        return ({
                "deep": I18n.t("Глубже в кадре", "Deeper in the picture"),
                "front": I18n.t("Поверх обоев", "Over the wallpaper")
            })[d] || I18n.t("Сама (чуть за листвой)", "By itself (just behind the leaves)");
    }
    // the widget under the pointer (its input copy says so): the plate shows its name then
    property string hoverUid: ""
    // Ctrl held, read from the keyboards while the pointer is over a widget: the desktop's
    // layer window never has the keyboard focus, so the wheel event's modifiers are stale (#84)
    property bool ctrlHeld: false
    Process {
        command: ["python3", Quickshell.shellDir + "/scripts/alt-watch.py", "--mod", "ctrl", "--follow"]
        running: root.hoverUid !== ""
        stdout: SplitParser {
            onRead: line => root.ctrlHeld = line.trim() === "down"
        }
        onRunningChanged: if (!running)
            root.ctrlHeld = false
    }
    // the clocks that show the weather keep it coming (services/Weather)
    readonly property bool weatherWanted: widgets.some(w => w.type === "clock" && !(w.settings && w.settings.weather === false))
    Binding {
        target: Weather
        property: "wanted"
        value: root.weatherWanted || Halo.weatherWanted || StartPrefs.current === "tiles" || Serp.on  // serp-skin
    }
    // ---- choosing a file or a folder for a widget (the picture; the desktop's file chooser,
    // scripts/pick-file.py), from Settings → Widgets or the widget's right-click menu ----
    property string picking: ""              // uid:key while the chooser is open
    function pick(uid, key, folder) {
        if (picker.running)
            return;
        picking = uid + ":" + key;
        picker.command = folder ? ["python3", Quickshell.shellDir + "/scripts/pick-file.py", "--dir", I18n.t("angelOS — папка для слайд-шоу", "angelOS — a folder for the slideshow")] : ["python3", Quickshell.shellDir + "/scripts/pick-file.py", I18n.t("angelOS — картинка на рабочий стол", "angelOS — a picture for the desktop"), I18n.t("Картинки и видео", "Pictures and videos"), "*.gif", "*.webp", "*.png", "*.apng", "*.mng", "*.jpg", "*.jpeg", "*.bmp", "*.svg", "*.avif", "*.mp4", "*.webm", "*.mkv", "*.mov"];
        picker.running = true;
    }
    Process {
        id: picker
        stdout: StdioCollector {
            onStreamFinished: {
                const f = text.trim();
                const at = root.picking.lastIndexOf(":");
                if (f && at > 0)
                    root.setSetting(root.picking.slice(0, at), root.picking.slice(at + 1), f);
                root.picking = "";
            }
        }
        onExited: code => {
            if (code !== 0)
                root.picking = "";
        }
    }
    // the notes' text (NoteWidget): one place for both copies of a note, so the face shows what
    // the input copy just ticked or wrote without waiting for the file
    property var notes: ({})
    function setNote(uid, text) {
        if (notes[uid] === text)
            return;
        const m = Object.assign({}, notes);
        m[uid] = text;
        notes = m;
    }
    // the widget's own requests from its menu (a note opens its editor, a slideshow steps on):
    // the widget listens for its uid
    signal request(string uid, string what)

    function _patch(uid, patch) {
        _save((Config.desktop.widgets || []).map(w => w.uid === uid ? Object.assign({}, w, patch) : w));
    }

    function typeInfo(t) {
        return types.find(x => x.type === t) || null;
    }
    function byUid(uid) {
        return widgets.find(w => w.uid === uid) || null;
    }
    // a widget whose monitor isn't connected (unplugged, renamed) shows on the main screen
    function screenOf(w) {
        return !w || Quickshell.screens.some(s => s.name === w.screen) ? (w ? w.screen : "") : Shell.primaryName;
    }
    function uidsFor(screen) {
        return Theme.desktop10 && !Config.desktop10Appearance.showWidgets ? [] : widgets.filter(w => screenOf(w) === screen).map(w => w.uid);
    }
    // Widgets never cover each other (translucent, one's text would show through the other's).
    // Their places are kept in pixels while their sizes follow the art pixel and the fonts, and
    // the screen may be smaller than the one they were placed on (a 2× monitor): a widget that
    // would land on one placed before it on its screen (the list's order) goes to the nearest
    // free place next to one of them (below, above, beside), inside the screen. The saved place
    // stays as it is, so the old sizes bring the old layout back. No free place at all (more
    // widgets than screen): it stays where it was put.
    // With the grid on, every place it gives is on the grid's lines: the wish itself, the edges of
    // the screen and the places next to the others (a widget is a whole number of cells less the
    // gutter, fit(), so the one next to a neighbour starts on a line again).
    function settledPlace(uid, screen, x, y, w, h, aw, ah, projected) {
        const gap = gutter;
        const grid = snapOn;
        const g = gridPx;
        const onX = v => grid ? Math.max(0, Math.min(Math.floor((aw - w) / g) * g, Math.round(v / g) * g)) : v;
        const onY = v => grid ? Math.max(0, Math.min(Math.floor((ah - h) / g) * g, Math.round(v / g) * g)) : v;
        x = onX(x);
        y = onY(y);
        const before = [];
        for (const o of widgets) {
            if (o.uid === uid)
                break;
            if (screenOf(o) !== screen)
                continue;
            const f = faces[o.uid];
            const bounds = projected ? projected[o.uid] : (groupOrigins && groupOrigins[o.uid]) || f;
            if (f && f.visible && bounds && bounds.width > 0)
                before.push([bounds.x, bounds.y, bounds.width, bounds.height]);
        }
        const free = (px, py) => !before.some(r => px < r[0] + r[2] + gap && px + w + gap > r[0] && py < r[1] + r[3] + gap && py + h + gap > r[1]);
        if (free(x, y))
            return Qt.point(x, y);
        const cx = v => grid ? Math.max(0, Math.min(Math.floor((aw - w) / g) * g, v)) : Math.max(0, Math.min(aw - w, v));
        const cy = v => grid ? Math.max(0, Math.min(Math.floor((ah - h) / g) * g, v)) : Math.max(0, Math.min(ah - h, v));
        // the edges of the others (and of the screen) are where a free place can start; on the grid
        // the lines on both sides of each
        let xs = [x, 0, aw - w], ys = [y, 0, ah - h];
        for (const r of before) {
            xs.push(r[0], r[0] + r[2] + gap, r[0] - gap - w);
            ys.push(r[1], r[1] + r[3] + gap, r[1] - gap - h);
        }
        if (grid) {
            // no Array.flatMap in Qt's JS engine
            const lines = list => [].concat(...list.map(v => [Math.floor(v / g) * g, Math.ceil(v / g) * g]));
            xs = lines(xs);
            ys = lines(ys);
        }
        let best = null, bestD = Infinity;
        for (const px0 of xs)
            for (const py0 of ys) {
                const px = cx(px0), py = cy(py0);
                const d = (px - x) * (px - x) + (py - y) * (py - y);
                if (d < bestD && free(px, py)) {
                    best = Qt.point(px, py);
                    bestD = d;
                }
            }
        return best || Qt.point(x, y);
    }
    // Settings → Monitor → "Move every widget here": all of them onto one screen, as they are
    function moveAllTo(screen) {
        if (!screen)
            return 0;
        const moved = (Config.desktop.widgets || []).filter(w => w.screen !== screen).length;
        _save((Config.desktop.widgets || []).map(w => w.screen === screen ? w : Object.assign({}, w, {
                    "screen": screen
                })));
        return moved;
    }
    function has(type, screen) {
        return widgets.some(w => w.type === type && w.screen === screen);
    }

    function _save(list) {
        Config.desktop.widgets = list;
    }
    function add(type, screen, x, y, size) {
        Achievements.note("widget.add", type);
        screen = screen || Shell.primaryName;
        const n = widgets.filter(w => w.screen === screen).length;
        const w = {
            "uid": type.replace(/[^\w-]/g, "_") + "-" + Date.now().toString(36) + n,
            "type": type,
            "screen": screen,
            // new widgets fill a loose grid instead of piling up
            "x": x !== undefined ? x : Theme.u * (20 + (n % 3) * 170),
            "y": y !== undefined ? y : Theme.u * (20 + Math.floor(n / 3) * 95),
            "settings": ({})
        };
        if (size)
            w.size = size;
        _save((Config.desktop.widgets || []).concat([w]));
    }

    // ---- the wizard's sets (SetupAssistant, step "widgets") ----
    // [type, size, x, y] in angelOS pixels; negative = from the right / the bottom. Picking a set
    // takes away the built-in widgets of the one before on that screen (plugins stay)
    readonly property var sets: ({
            "empty": [],
            "minimum": [["clock", "m", 20, 20], ["music", "m", 20, -20]],
            "center": [["clock", "l", 20, 20], ["sysmon", "l", 20, 120], ["music", "l", -20, 20], ["disks", "m", -20, 110]]
        })
    function applySet(name, screen) {
        const set = sets[name];
        if (!set)
            return;
        screen = screen || Shell.primaryName || (Quickshell.screens[0] || {}).name || "";
        const kept = (Config.desktop.widgets || []).filter(w => w.screen !== screen || !builtin.some(b => b.type === w.type));
        const t = Date.now().toString(36);
        _save(kept.concat(set.map((e, i) => ({
                        "uid": e[0] + "-" + t + i,
                        "type": e[0],
                        "screen": screen,
                        "size": e[1],
                        "x": e[2] * Theme.u,
                        "y": e[3] * Theme.u,
                        "settings": ({})
                    }))));
        Config.desktop.widgetSet = name;
    }
    function remove(uid) {
        _save((Config.desktop.widgets || []).filter(w => w.uid !== uid));
    }
    function toggle(type, screen) {
        const w = widgets.find(w => w.type === type && w.screen === screen);
        if (w)
            remove(w.uid);
        else
            add(type, screen);
    }
    function move(uid, x, y) {
        _save((Config.desktop.widgets || []).map(w => w.uid === uid ? Object.assign({}, w, {
                    "x": snap(x),
                    "y": snap(y)
                }) : w));
    }

    // ---- the grid (edit mode draws it: DesktopGrid; the bar on top picks its cell: EditBar) ----
    readonly property var gridSteps: [4, 8, 16, 32]
    readonly property int gridStep: gridSteps.includes(Config.desktop.gridStep) ? Config.desktop.gridStep : 8
    readonly property bool snapOn: Config.ready && Config.desktop.snap !== false
    readonly property int gridPx: Theme.u * gridStep
    // between two widgets side by side (settledPlace keeps them this far apart)
    readonly property int gutter: Theme.u * 2
    // a widget's size on the grid: a whole number of cells less the gutter, so the next one starts
    // on a line (`zoom`: the host draws it scaled; the size is given unscaled)
    function fit(v, zoom) {
        if (!snapOn || !(v > 0))
            return v;
        const z = zoom || 1;
        return (Math.ceil((v * z + gutter) / gridPx) * gridPx - gutter) / z;
    }
    function snap(v) {
        return snapOn ? Math.round(v / gridPx) * gridPx : Math.round(v);
    }
    // the macOS cards (Serpantinum, Golden Gate) in fixed sizes, as macOS widgets: S one cell,
    // M two side by side, L two by two, the gutter between, so they tile on the grid. The
    // content sits in the middle scaled to the card (up to macGrow larger; a plugin's never
    // larger: its pixels stay whole). A widget without S/M/L (a plugin) takes the smallest
    // card that holds it. {w, h, scale}
    readonly property real macGrow: 1.25
    function macCard(size, cw, ch, grows) {
        const w1 = fit(mpx(236)), h1 = fit(mpx(180)), pad = macPad * 2;
        const cards = {
            "s": [w1, h1],
            "m": [w1 * 2 + gutter, h1],
            "l": [w1 * 2 + gutter, h1 * 2 + gutter]
        };
        const c = cards[size] || [cards.s, cards.m, cards.l].find(b => b[0] - pad >= cw && b[1] - pad >= ch) || cards.l;
        const k = cw > 0 && ch > 0 ? Math.min(grows ? macGrow : 1, (c[0] - pad) / cw, (c[1] - pad) / ch) : 1;
        return {
            "w": c[0],
            "h": c[1],
            "scale": k
        };
    }
    // 0 = off, else the cell in angelOS pixels
    readonly property var gridLevels: [
        {
            "value": 0,
            "label": I18n.t("Выкл", "Off")
        },
        {
            "value": 4,
            "label": I18n.t("Мелкая", "Fine")
        },
        {
            "value": 8,
            "label": I18n.t("Средняя", "Medium")
        },
        {
            "value": 16,
            "label": I18n.t("Крупная", "Coarse")
        },
        {
            "value": 32,
            "label": I18n.t("Огромная", "Huge")
        }
    ]
    readonly property int gridLevel: snapOn ? gridStep : 0
    function setGrid(v) {
        if (!v) {
            Config.desktop.snap = false;
            return;
        }
        Config.desktop.gridStep = v;
        Config.desktop.snap = true;
    }
    // every widget of a screen onto the grid (where it is now on screen, not where it was saved)
    function alignAll(screen) {
        const g = snapOn ? gridPx : Theme.u * 8;
        const at = v => Math.round(v / g) * g;
        _save((Config.desktop.widgets || []).map(w => {
            const f = faces[w.uid];
            if (screenOf(w) !== screen || !f)
                return w;
            return Object.assign({}, w, {
                "x": at(f.x),
                "y": at(f.y)
            });
        }));
    }
    // pinned in place: it does not move by its title bar or plate (the menu's «Закрепить на месте»)
    function setLocked(uid, on) {
        _patch(uid, {
            "locked": !!on
        });
    }
    function setScreen(uid, screen) {
        _save((Config.desktop.widgets || []).map(w => w.uid === uid ? Object.assign({}, w, {
                    "screen": screen
                }) : w));
    }
    function resetPosition(uid) {
        const w = byUid(uid);
        if (!w)
            return;
        const n = widgets.filter(x => x.screen === w.screen && x.uid !== uid).length;
        move(uid, Theme.u * (20 + (n % 3) * 170), Theme.u * (20 + Math.floor(n / 3) * 95));
    }
    function removeAll(screen) {
        _save((Config.desktop.widgets || []).filter(w => screen && w.screen !== screen));
    }
    function setSetting(uid, key, value) {
        _save((Config.desktop.widgets || []).map(w => {
            if (w.uid !== uid)
                return w;
            const s = Object.assign({}, w.settings || {});
            s[key] = value;
            return Object.assign({}, w, {
                "settings": s
            });
        }));
    }

    // first run: bring over the plugin widgets that used to place themselves
    Timer {
        running: Config.ready && !Config.desktop.initialized && Plugins.plugins.length > 0
        interval: 1500
        onTriggered: {
            const first = Shell.primaryName || (Quickshell.screens[0] || {}).name || "DP-1";
            const list = (Config.desktop.widgets || []).slice();
            for (const p of Plugins.desktopWidgets) {
                if (list.some(w => w.type === "plugin:" + p.id))
                    continue;
                const pref = (Config.plugins.data[p.id] || {});
                list.push({
                    "uid": "plugin_" + p.id + "-init",
                    "type": "plugin:" + p.id,
                    "screen": pref.orbScreen || pref.screen || first,
                    "x": p.id === "claude-companion" ? Theme.u * 20 : -Theme.u * 20,
                    "y": p.id === "claude-companion" ? -Theme.u * 40 : Theme.u * 30,
                    "settings": ({})
                });
            }
            Config.desktop.widgets = list;
            Config.desktop.initialized = true;
        }
    }
}
