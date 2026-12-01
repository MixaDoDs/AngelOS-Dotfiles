pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config

// A layered scene made from any picture by neural networks (scripts/scene-from-photo.py),
// Settings → Wallpaper → «Depth from the picture»: for wallpapers without a hand-made pack, so
// the widgets, the windows behind the scene and the soft parallax work on them too. Three ways:
// depth (the subject cut out), parallax (subject and filled-in background), spatial (six slices
// by the depth map). The pack goes into the folder's «Сцены» and takes the picture's place
// wherever it was put up; «Вернуть картинку» puts the picture back. The networks are set up on
// the first use (~/.local/share/angelos/scene-ml; CUDA on NVIDIA, else the CPU).
Singleton {
    id: root

    readonly property string script: Quickshell.shellDir + "/scripts/scene-from-photo.py"
    property bool installed: false
    property string device: ""               // cuda | cpu
    property bool nvidia: false
    property bool busy: false
    property string step: ""                 // venv | packages | model … | load | cut | fill | depth | slices
    property real progress: 0
    property string error: ""
    property string lastDir: ""

    readonly property var stepWords: ({
            "venv": I18n.t("Готовлю место для нейросетей…", "Preparing a place for the networks…"),
            "packages": I18n.t("Ставлю onnxruntime…", "Installing onnxruntime…"),
            "model isnet": I18n.t("Качаю нейросеть вырезки…", "Downloading the cut-out network…"),
            "model depth": I18n.t("Качаю нейросеть глубины…", "Downloading the depth network…"),
            "load": I18n.t("Читаю картинку…", "Reading the picture…"),
            "cut": I18n.t("Вырезаю главное…", "Cutting out the subject…"),
            "fill": I18n.t("Дорисовываю фон…", "Filling in the background…"),
            "depth": I18n.t("Считаю глубину…", "Working out the depth…"),
            "slices": I18n.t("Режу на слои…", "Slicing into layers…")
        })
    readonly property string stepText: stepWords[step] || step

    Component.onCompleted: {
        checker.running = true;
        scanOrigins();
    }
    // the scenes made here: their picture -> the picture they were made from (the picker's
    // «Вернуть картинку»), read from each pack's scene.json "generated"
    property var origins: ({})
    function scanOrigins() {
        if (!originReader.running)
            originReader.running = true;
    }
    function originOf(ref) {
        return origins[ref] || "";
    }
    // a picture's scenes by mode: {depth: ref, parallax: ref, spatial: ref}
    readonly property var byPicture: {
        const m = {};
        for (const ref in origins) {
            const g = origins[ref];
            (m[g.from] = m[g.from] || {})[g.mode] = ref;
        }
        return m;
    }
    function variantsOf(picture) {
        return byPicture[picture] || ({});
    }
    // the picture a wallpaper stands for: a scene made from one is that picture
    function pictureOf(path) {
        const g = origins[path];
        return g ? g.from : path;
    }
    function effectOf(path) {
        const g = origins[path];
        return g ? g.mode : "none";
    }
    Connections {
        target: Wallpapers
        function onScenesChanged() {
            root.scanOrigins();
        }
    }
    Process {
        id: originReader
        command: ["python3", "-c", "import glob,json,os,sys\nout={}\nfor f in glob.glob(sys.argv[1]+'/*/*/scene.json')+glob.glob(sys.argv[1]+'/*/scene.json'):\n  try:\n    g=json.load(open(f)).get('generated')\n  except Exception:\n    continue\n  if g and g.get('from'):\n    g['from']=os.path.normpath(g['from'])\n    out[os.path.normpath(os.path.dirname(f))+'/reference/neutral.png']=g\nprint(json.dumps(out))", Wallpapers.heavenDir]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.origins = JSON.parse(text);
                } catch (e) {}
            }
        }
    }
    Process {
        id: checker
        command: ["python3", root.script, "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    root.installed = !!r.installed;
                    root.device = r.device || "";
                    root.nvidia = !!r.nvidia;
                } catch (e) {}
            }
        }
    }

    // the picture shown on that screen's desk as a scene (set up first when it is not)
    property var pending: null
    // replacing: the wallpaper the new scene takes the place of (a scene made before), else the picture
    // done(ref): the picker's panel — the scene only made and handed back, put up nowhere
    function make(photo, mode, screenName, replacing, done) {
        if (busy || !photo)
            return;
        const sc = Shell.screenByName(screenName) || Shell.focusedScreen;
        const name = photo.split("/").pop().replace(/\.[^.]*$/, "");
        pending = {
            "photo": photo,
            "replacing": replacing || photo,
            "done": done || null,
            "mode": mode,
            "out": Wallpapers.heavenDir.replace(/\/+$/, "") + "/" + I18n.t("Сцены", "Scenes") + "/" + name + "-" + mode,
            // "": the scene only takes the picture's place where it is up (the picker's card menu)
            "screen": screenName || "",
            "w": sc ? sc.width : 1920,
            "h": sc ? sc.height : 1080
        };
        error = "";
        busy = true;
        progress = 0;
        if (!installed) {
            runner.command = ["python3", "-u", script, "setup"];
        } else
            runner.command = ["python3", "-u", script, "make", photo, pending.out, String(pending.w), String(pending.h), mode];
        runner.running = true;
        Achievements.note("explore", "scenemaker");
    }
    Process {
        id: runner
        stdout: SplitParser {
            onRead: line => {
                if (line.startsWith("s ")) {
                    root.step = line.slice(2);
                    return;
                }
                if (line.startsWith("p ")) {
                    root.progress = Number(line.slice(2));
                    return;
                }
                let r;
                try {
                    r = JSON.parse(line);
                } catch (e) {
                    return;
                }
                if (r.error) {
                    root.error = r.error;
                } else if (r.ok) {
                    // set up: now the scene itself
                    root.installed = true;
                    root.device = r.device || "";
                    Qt.callLater(root.again);
                } else if (r.dir) {
                    root.lastDir = r.dir;
                    // a scene is known by its neutral picture (Wallpapers.scenes: picture -> folder)
                    const ref = r.dir + "/reference/neutral.png";
                    if (root.pending.done) {
                        Wallpapers.scan();
                        root.pending.done(ref);
                    } else
                        Wallpapers.swapPicture(root.pending.replacing, ref, root.pending.screen);
                    root.scanOrigins();
                }
            }
        }
        stderr: StdioCollector {}
        onExited: code => {
            if (code !== 0 && !root.error)
                root.error = I18n.t("Не получилось", "Did not work");
            if (!root.installed || root.error || root.lastDir) {
                root.busy = false;
                root.step = "";
            }
        }
    }
    function again() {
        const p = pending;
        runner.command = ["python3", "-u", script, "make", p.photo, p.out, String(p.w), String(p.h), p.mode];
        runner.running = true;
    }
}
