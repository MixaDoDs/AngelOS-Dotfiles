pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config

// Files for the searches (Start, the launcher, Spotlight): by name and by type, through fd in
// the home folder (hidden folders and .gitignored ones are skipped, as fd does). "sex" finds
// every file and folder with it in the name; ".jpeg" every JPEG (.jpg too); "sex .jpeg" both;
// a kind with a dot: ".картинки"/".images", ".видео"/".video", ".музыка"/".music",
// ".документы"/".docs", ".архивы"/".archives". The newest come first.
// fd runs a moment after typing stops; until it answers, the last answer narrowed to the new
// text is shown, so the section doesn't blink while typing.
// Rows: {path, name, dir, ext, kind, isDir, mtime, size, s} — s is 0…1 like StartApps.searchAll.
// Settings: launcher.files (search at all), launcher.filePreview (thumbnails and the preview).
Singleton {
    id: root

    readonly property bool enabled: Config.launcher.files !== false
    readonly property bool preview: Config.launcher.filePreview !== false

    readonly property var kinds: ({
            "image": ["jpg", "jpeg", "jpe", "jfif", "png", "gif", "webp", "bmp", "tif", "tiff", "svg", "avif", "heic", "heif", "ico", "jxl"],
            "video": ["mp4", "mkv", "webm", "avi", "mov", "m4v", "wmv", "flv", "mpg", "mpeg", "3gp", "ogv"],
            "audio": ["mp3", "flac", "ogg", "opus", "wav", "m4a", "aac", "wma", "mid", "midi"],
            "pdf": ["pdf"],
            "doc": ["txt", "md", "doc", "docx", "odt", "rtf", "xls", "xlsx", "ods", "ppt", "pptx", "odp", "csv", "epub", "djvu", "fb2"],
            "archive": ["zip", "rar", "7z", "tar", "gz", "xz", "zst", "bz2", "tgz", "iso", "deb", "rpm", "appimage"],
            "code": ["js", "ts", "py", "qml", "c", "h", "cpp", "hpp", "rs", "go", "sh", "fish", "json", "toml", "yaml", "yml", "kdl", "lua", "java", "html", "css", "conf", "ini"]
        })
    // ".kind" words → the extensions of that kind
    readonly property var kindWords: ({
            "картинки": "image",
            "картинка": "image",
            "фото": "image",
            "изображения": "image",
            "images": "image",
            "image": "image",
            "pictures": "image",
            "photos": "image",
            "видео": "video",
            "video": "video",
            "videos": "video",
            "музыка": "audio",
            "аудио": "audio",
            "music": "audio",
            "audio": "audio",
            "документы": "doc",
            "docs": "doc",
            "documents": "doc",
            "архивы": "archive",
            "archives": "archive"
        })
    // one type, several spellings
    readonly property var aliases: [["jpg", "jpeg", "jpe", "jfif"], ["tif", "tiff"], ["htm", "html"], ["yml", "yaml"], ["mpg", "mpeg"], ["md", "markdown"], ["heic", "heif"], ["mid", "midi"]]

    function kindOf(ext, isDir) {
        if (isDir)
            return "folder";
        for (const k in kinds)
            if (kinds[k].includes(ext))
                return k;
        return "file";
    }
    // "sex .jpeg" → {name: "sex", exts: ["jpeg", "jpg", "jpe", "jfif"]}; null = not a file search
    function parse(text) {
        const words = String(text || "").trim().split(/\s+/).filter(w => w !== "");
        let exts = [];
        const name = [];
        for (const w of words) {
            // Qt JS engines without Unicode property escapes still recognize extensions
            // and the Cyrillic aliases in kindWords.
            const m = /^\.([\w\u0400-\u04ff+-]{1,16})$/.exec(w) || /^\.([\p{L}\p{N}_+-]{1,16})$/u.exec(w);
            if (!m) {
                name.push(w);
                continue;
            }
            const e = m[1].toLowerCase();
            if (kindWords[e])
                exts = exts.concat(kinds[kindWords[e]]);
            else
                exts = exts.concat(aliases.find(a => a.includes(e)) || [e]);
        }
        const n = name.join(" ");
        // two letters still find a third of the home (94 000 names, half a second of every core,
        // 10.12): three at least; a type alone is fine
        if (exts.length === 0 && n.length < 3)
            return null;
        return {
            "name": n,
            "exts": Array.from(new Set(exts))
        };
    }
    function same(a, b) {
        return !!a && !!b && a.name === b.name && a.exts.join() === b.exts.join();
    }

    // ---- asking fd ----
    property var asked: null      // what we want answered
    property var answered: null   // what `hits` answer
    property bool answeredAll: false // fd's whole answer was kept (under the 400 cap)
    property var hits: []
    readonly property bool busy: proc.running || debounce.running

    function want(text) {
        const p = enabled ? parse(text) : null;
        if (!p) {
            asked = null;
            return;
        }
        if (same(p, asked))
            return;
        asked = p;
        debounce.restart();
    }
    Timer {
        id: debounce
        interval: 160
        onTriggered: root.run()
    }
    function run() {
        if (!asked || same(asked, answered))
            return;
        // typed on («tel» → «tele»): every name with the longer text is among the hits of the
        // shorter, when they were all kept — rows() narrows them here, no fd again
        if (answered && answeredAll && !proc.running && asked.exts.join() === answered.exts.join()
            && asked.name.toLowerCase().includes(answered.name.toLowerCase())) {
            answered = asked;
            return;
        }
        if (proc.running) {
            proc.running = false;     // the old question is dropped; onExited asks the new one
            return;
        }
        const p = asked;
        const args = ["--absolute-path", "--color", "never", "-i", "-F", "--exclude", "node_modules", "--exclude", "__pycache__", "--exclude", "**/drive_c/windows"];
        for (const e of p.exts)
            args.push("-e", e);
        args.push("--", p.name, Config.home);
        proc.question = p;
        // Sort every match by the full UTC timestamp before keeping the newest 400. Drop
        // the sort field afterward. Names with newlines are still split by stat's output.
        // below everything else on the CPU and the disk: typing and the windows stay smooth
        const command = "nice -n 10 fd -0 \"$@\" | LC_ALL=C TZ=UTC0 nice -n 10 xargs -0 -r stat -L --printf '%y\\t%Y\\t%s\\t%F\\t%n\\n' 2>/dev/null"
            + " | LC_ALL=C sort -r | head -n 400 | cut -f2-";
        proc.command = ["sh", "-c", command, "sh"].concat(args);
        proc.running = true;
    }
    Process {
        id: proc
        property var question: null
        stdout: StdioCollector {
            onStreamFinished: {
                const out = [];
                for (const line of text.split("\n")) {
                    const f = line.split("\t");
                    if (f.length < 4 || !f[3].startsWith("/"))
                        continue;
                    const path = f.slice(3).join("\t");
                    const isDir = f[2] === "directory";
                    const name = path.slice(path.lastIndexOf("/") + 1);
                    const dot = name.lastIndexOf(".");
                    const ext = !isDir && dot > 0 ? name.slice(dot + 1).toLowerCase() : "";
                    out.push({
                        "path": path,
                        "name": name,
                        "dir": path.slice(0, path.lastIndexOf("/")) || "/",
                        "ext": ext,
                        "kind": root.kindOf(ext, isDir),
                        "isDir": isDir,
                        "mtime": Number(f[0]),
                        "size": Number(f[1])
                    });
                }
                root.hits = out;
                root.answeredAll = out.length < 400;
                root.answered = proc.question;
                root.listThumbs();
            }
        }
        onExited: if (root.asked && !root.same(root.asked, root.answered))
            Qt.callLater(root.run)
    }

    // ---- what the searches show ----
    // the hits for `text` ranked: the name exactly, from the start, inside; newer first among
    // equals. Asks fd when the text changed (later, not inside the caller's binding)
    function rows(text, limit) {
        const p = enabled ? parse(text) : null;
        Qt.callLater(() => root.want(text));
        if (!p)
            return [];
        const q = p.name.toLowerCase();
        const now = Date.now() / 1000;
        const out = [];
        for (const h of hits) {
            const n = h.name.toLowerCase();
            const stem = h.isDir || !h.ext ? n : n.slice(0, n.length - h.ext.length - 1);
            if (p.exts.length && !p.exts.includes(h.ext))
                continue;
            const at = q ? n.indexOf(q) : 0;
            if (at < 0)
                continue;
            // a type alone: only the newest order; the files rank under good app matches
            const base = !q ? 0.5 : stem === q ? 0.72 : at === 0 ? 0.6 : 0.42;
            const fresh = Math.max(0, 0.06 - Math.max(0, now - h.mtime) / 86400 / 365 * 0.06);
            out.push(Object.assign({
                "s": base + fresh
            }, h));
        }
        out.sort((a, b) => b.s - a.s || b.mtime - a.mtime);
        return out.slice(0, limit || 30);
    }

    // ---- acting on one ----
    function open(h) {
        Achievements.note("file.open", h.kind || "");
        Shell.openPath(h.path);
    }
    // the file manager with the file picked (Nautilus, Dolphin… via FileManager1), else its folder
    function reveal(h) {
        Shell.exec(["sh", "-c", "gdbus call --session --dest org.freedesktop.FileManager1 --object-path /org/freedesktop/FileManager1 --method org.freedesktop.FileManager1.ShowItems \"['$1']\" '' >/dev/null 2>&1 || xdg-open \"$2\"", "sh", uri(h.path).replace(/'/g, "%27"), h.dir]);
    }
    // copy the path
    function copyPath(h) {
        Quickshell.execDetached(["wl-copy", "--", h.path]);
    }

    // ---- looks ----
    function uri(path) {
        // as GLib writes it (the thumbnail cache's key): # and ? escaped too
        return "file://" + encodeURI(path).replace(/#/g, "%23").replace(/\?/g, "%3F");
    }
    // the pictures to try for a thumbnail, best first: the freedesktop cache (Nautilus filled
    // it), then the picture itself (images only). Only what the cache holds (`cached`): a guess
    // per size was a failed load and a warning for every file without one — 1362 in a day of
    // searching — and Nautilus 45+ writes x-large/xx-large only, which were never tried
    readonly property var thumbSizes: ["large", "x-large", "normal", "xx-large"]
    // pictures that were not there (no thumbnail made yet): not asked for again, each failed
    // try was a "Cannot open" line in the log (1380 in a day, 10-14)
    property var missing: ({})
    function miss(url) {
        if (Object.keys(missing).length > 4000)
            missing = {};
        missing[url] = true;
    }
    function thumbs(h) {
        if (!h || h.isDir)
            return [];
        const key = Qt.md5(uri(h.path)) + ".png";
        const cache = Config.home + "/.cache/thumbnails/";
        const out = [];
        for (const d of thumbSizes)
            if (cached[d + "/" + key])
                out.push("file://" + cache + d + "/" + key);
        if (h.kind === "image")
            out.push(uri(h.path));
        return out.filter(u => !missing[u]);
    }
    // the cache's file names ("x-large/<md5>.png": true), listed again when an answer comes and
    // the list is older than 5 s — new thumbnails show up on the next search
    property var cached: ({})
    property double cachedAt: 0
    function listThumbs() {
        if (!preview || thumbList.running || Date.now() - cachedAt < 5000)
            return;
        cachedAt = Date.now();
        thumbList.running = true;
    }
    Process {
        id: thumbList
        command: ["sh", "-c", "cd \"$1\" 2>/dev/null && find " + root.thumbSizes.join(" ") + " -maxdepth 1 -name '*.png' 2>/dev/null", "sh", Config.home + "/.cache/thumbnails"]
        stdout: StdioCollector {
            onStreamFinished: {
                const s = {};
                for (const line of text.split("\n"))
                    if (line)
                        s[line] = true;
                root.cached = s;
            }
        }
    }
    function previewable(h) {
        return !!h && preview && (h.kind === "image" || h.kind === "video" || h.kind === "pdf");
    }
    function pixelIcon(h) {
        return ({
                "folder": "folder",
                "image": "image",
                "video": "camera",
                "audio": "music",
                "pdf": "document",
                "doc": "document",
                "archive": "package",
                "code": "terminal"
            })[h.kind] || "document";
    }
    function macIcon(h) {
        return ({
                "folder": "folder",
                "image": "image",
                "video": "play",
                "audio": "music",
                "pdf": "file-text",
                "doc": "file-text",
                "archive": "layers",
                "code": "terminal"
            })[h.kind] || "file";
    }
    function sizeText(n) {
        const u = I18n.english ? ["B", "KB", "MB", "GB", "TB"] : ["Б", "КБ", "МБ", "ГБ", "ТБ"];
        let i = 0;
        while (n >= 1024 && i < u.length - 1) {
            n /= 1024;
            i++;
        }
        return (i === 0 ? n : n.toFixed(n < 10 ? 1 : 0)) + " " + u[i];
    }
    // "~/Pictures/2024" — the folder, short
    function where(h) {
        const d = h.dir;
        return d === Config.home ? "~" : d.startsWith(Config.home + "/") ? "~" + d.slice(Config.home.length) : d;
    }
    function dateText(h) {
        return new Date(h.mtime * 1000).toLocaleString(Qt.locale(I18n.english ? "en_US" : "ru_RU"), "d MMM yyyy, HH:mm");
    }
}
