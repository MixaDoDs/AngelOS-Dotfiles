pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config

// The wallpaper picker (modules/wallpicker/WallPickerWindow, Mod+Ctrl+W, the desktop menu's
// «Обои»): the one place a picture is picked — for every screen, this monitor or this desk.
//   Мои    the wallpapers of the folder: a pointer on one shows it on the screens it would go
//          to (Wallpapers.setPreview: drawn only, the palette and the settings untouched),
//          a click puts it up, leaving puts back what was there
//   Найти  Wallhaven's safe search, angelOS's packs (MixaDoDs/PixelStreetArt_Wallpapers) or any
//          GitHub repository of pictures (scripts/wallfetch.py): «Поставить» downloads into
//          the folder's «Скачанные» and puts it up, «Сохранить» only downloads
// Settings → Wallpaper keeps the rest (the folder, transitions, time of day, scenes).
Singleton {
    id: root

    property bool open: false
    property string screenName: ""
    property string tab: "mine"              // mine | find
    property string target: "all"            // all | output | workspace

    function toggle(screen) {
        if (open)
            close();
        else
            show(screen);
    }
    function show(screen) {
        if (Shell.locked || Shell.setupLocked)
            return;
        screenName = screen || Niri.focusedOutput || "";
        open = true;
        Achievements.note("explore", "wallpicker");
    }
    // the cards' small copies (Wallpapers.thumbs), in the order the cards stand: the recent, the folder's
    function wantThumbs() {
        const pics = (Config.wallpaper.recent || []).map(p => SceneMaker.pictureOf(p)).concat(Wallpapers.heads.filter(p => !SceneMaker.originOf(p)));
        Wallpapers.makeThumbs(pics.map(p => Wallpapers.display(Wallpapers.pick(p, screenName))));
    }
    onOpenChanged: if (open)
        wantThumbs()
    Connections {
        target: Wallpapers
        function onHeadsChanged() {
            if (root.open)
                root.wantThumbs();
        }
    }
    function close() {
        open = false;
        selected = "";
        Wallpapers.setPreview([], "");
    }

    // ---- the picked card and its effect (the panel on the right) ----
    // a scene made from a picture is that picture's effect, not a wallpaper of its own
    property string selected: ""             // the picture (never a made scene)
    property string effect: "none"           // none | depth | parallax | spatial
    readonly property var variants: selected ? SceneMaker.variantsOf(selected) : ({})
    readonly property string selectedPath: !selected ? "" : effect === "none" ? selected : variants[effect] || ""
    readonly property bool making: SceneMaker.busy && !!SceneMaker.pending && SceneMaker.pending.photo === selected
    function select(path) {
        selected = SceneMaker.pictureOf(path);
        // what it is up as now, if it is up where a pick goes
        const cur = SceneMaker.pictureOf(current) === selected ? current : path;
        effect = SceneMaker.effectOf(cur);
        if (selectedPath)
            previewOn(selectedPath);
    }
    function setEffect(m) {
        effect = m;
        if (selectedPath) {
            previewOn(selectedPath);
            return;
        }
        const pic = selected;
        SceneMaker.make(pic, m, screenName, pic, ref => {
            if (root.open && root.selected === pic && root.effect === m)
                root.previewOn(ref);
        });
    }
    // the scene of that effect made again (another try of the networks)
    function remake() {
        if (effect === "none" || !selected)
            return;
        const pic = selected, m = effect;
        SceneMaker.make(pic, m, screenName, variants[m] || pic, ref => {
            if (root.open && root.selected === pic && root.effect === m)
                root.previewOn(ref);
        });
    }
    function applySelected() {
        if (selectedPath)
            apply(selectedPath);
    }
    // the cards a pick was made from, newest first (scenes stand as their picture)
    readonly property var recent: (Config.wallpaper.recent || []).filter(p => Wallpapers.heads.includes(SceneMaker.pictureOf(p)) || !!Wallpapers.sceneOf(p))

    // ---- where a pick goes ----
    readonly property int wsIdx: {
        const w = Niri.activeWorkspace(screenName);
        return w ? w.idx : 1;
    }
    readonly property var targetScreens: target === "all" ? Quickshell.screens.map(s => s.name) : [screenName]
    // a pointer running across the cards does not flash every picture by: a look 160 ms after
    function hoverLook(path) {
        lookTimer.path = path;
        lookTimer.restart();
    }
    Timer {
        id: lookTimer
        property string path: ""
        interval: 160
        onTriggered: root.previewOn(path)
    }
    // a look at a card; none: back to the picked one, if any
    function previewOn(path) {
        const p = path || selectedPath;
        Wallpapers.setPreview(p ? targetScreens : [], p);
    }
    // a pick: the picker goes and the screens play the full transition from what was up
    function apply(path) {
        const screens = targetScreens;
        open = false;
        selected = "";
        Config.wallpaper.recent = [path].concat((Config.wallpaper.recent || []).filter(p => p !== path && SceneMaker.pictureOf(p) !== SceneMaker.pictureOf(path))).slice(0, 12);
        if (target === "all")
            Wallpapers.setEverywhere(path);
        else if (target === "output")
            Wallpapers.setForOutput(screenName, path);
        else
            Wallpapers.setForWorkspace(screenName, wsIdx, path);
        Wallpapers.commitFromPreview(screens);
        Wallpapers.setPreview([], "");
    }
    // what is up now where a pick would go (the card with a heart)
    readonly property string current: target === "all" ? Wallpapers.raw(Quickshell.screens.length ? Quickshell.screens[0].name : "", 1) : target === "output" ? Wallpapers.raw(screenName, -1) : Wallpapers.raw(screenName, wsIdx)

    // ---- «Найти» ----
    readonly property string source: Config.wallpaper.pickerSource || "wallhaven"
    readonly property string packsRepo: "MixaDoDs/PixelStreetArt_Wallpapers"
    readonly property string repo: source === "packs" ? packsRepo : (Config.wallpaper.pickerRepo || "")
    property string query: ""
    property string ratio: ""                // "" | 16x9 | 21x9 | 9x16 (Wallhaven)
    property int page: 1
    property int lastPage: 1
    property var items: []
    property string folderFilter: ""         // a GitHub repo's folder (a pack)
    property bool loading: false
    property string error: ""
    readonly property var folders: {
        const set = {};
        for (const i of items)
            if (i.folder)
                set[i.folder] = true;
        return Object.keys(set).sort();
    }
    readonly property var shownItems: source === "wallhaven" ? items : items.filter(i => !folderFilter || i.folder === folderFilter)
    readonly property string scriptPath: Quickshell.shellDir + "/scripts/wallfetch.py"
    readonly property string downloadDir: Wallpapers.heavenDir + "/" + I18n.t("Скачанные", "Downloaded")

    function setSource(s) {
        Config.wallpaper.pickerSource = s;
        items = [];
        folderFilter = "";
        page = 1;
        search();
    }
    function setRepo(r) {
        Config.wallpaper.pickerRepo = r.trim();
        items = [];
        folderFilter = "";
        search();
    }
    function search() {
        if (source !== "wallhaven" && !repo)
            return;
        error = "";
        loading = true;
        finder.command = source === "wallhaven" ? ["python3", scriptPath, "wallhaven", query, String(page), ratio] : ["python3", scriptPath, "github", repo];
        finder.running = false;
        finder.running = true;
    }
    Process {
        id: finder
        stdout: StdioCollector {
            onStreamFinished: {
                root.loading = false;
                try {
                    const r = JSON.parse(text);
                    if (r.error) {
                        root.error = r.error;
                        return;
                    }
                    root.items = r.items || [];
                    root.lastPage = r.last || 1;
                    if (root.folderFilter && !root.folders.includes(root.folderFilter))
                        root.folderFilter = "";
                } catch (e) {
                    root.error = I18n.t("Нет ответа — нет сети?", "No answer — offline?");
                }
            }
        }
    }

    // downloads: item id -> 0..1 while it goes
    property var progress: ({})
    property var saved: ({})                 // item id -> the file it became
    // then: "apply" (put up), "select" (into the panel), "" (only saved)
    function download(item, then) {
        if (saved[item.id]) {
            if (then === "apply")
                apply(saved[item.id]);
            else if (then === "select") {
                tab = "mine";
                select(saved[item.id]);
            }
            return;
        }
        if (progress[item.id] !== undefined)
            return;
        setProgress(item.id, 0);
        const p = getter.createObject(root, {
            "item": item,
            "then": then || "",
            "command": ["python3", "-u", scriptPath, "get", item.full, downloadDir + (item.folder ? "/" + item.folder.split("/").pop() : ""), item.name]
        });
        p.running = true;
    }
    function setProgress(id, v) {
        const m = Object.assign({}, progress);
        if (v === undefined)
            delete m[id];
        else
            m[id] = v;
        progress = m;
    }
    Component {
        id: getter
        Process {
            id: g
            property var item
            property string then
            stdout: SplitParser {
                onRead: line => {
                    if (line.startsWith("p ")) {
                        root.setProgress(g.item.id, Number(line.slice(2)));
                        return;
                    }
                    try {
                        const r = JSON.parse(line);
                        if (r.path) {
                            const m = Object.assign({}, root.saved);
                            m[g.item.id] = r.path;
                            root.saved = m;
                            Wallpapers.scan();
                            if (g.then === "apply")
                                root.apply(r.path);
                            else if (g.then === "select") {
                                root.tab = "mine";
                                root.select(r.path);
                            }
                        } else if (r.error)
                            root.error = r.error;
                    } catch (e) {}
                }
            }
            onExited: {
                root.setProgress(g.item.id, undefined);
                Qt.callLater(g.destroy);
            }
        }
    }
}
