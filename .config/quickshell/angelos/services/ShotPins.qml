pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config

// Screenshots pinned over the windows (modules/capture/ShotPins), like ryopin / Snipaste: a
// picture that floats on its screen above everything, on every desk, until it is closed — to
// look at while working. The corner's card and the editor have «Закрепить», `angelos pin <file>`
// pins any picture. The wheel sizes it, a drag moves it, the right button has its menu.
// A pin is a copy of the picture in ~/.local/state/angelos/pins (the shot may be edited or
// deleted after) and a line of pins.json: {id, file, screen, x, y, w} — x, y on its screen, w its
// width (0: not placed yet, the window picks a size from the picture). They come back after a
// restart of the shell, gone only when closed.
Singleton {
    id: root

    readonly property string dir: Config.home + "/.local/state/angelos/pins"
    property var pins: []
    property int made: 0

    FileView {
        id: store
        path: root.dir + "/pins.json"
        printErrors: false
        onLoaded: {
            try {
                const l = JSON.parse(text());
                root.pins = Array.isArray(l) ? l.filter(p => p && p.id && p.file) : [];
            } catch (e) {
                root.pins = [];
            }
        }
    }
    function save() {
        Quickshell.execDetached(["mkdir", "-p", dir]);
        store.setText(JSON.stringify(pins));
    }

    // a picture pinned on that screen ("" = the focused one), a copy of it kept with the pins
    function pin(file, screen) {
        if (!file)
            return;
        made++;
        const id = Date.now().toString(36) + "-" + made;
        const to = dir + "/" + id + ".png";
        const p = copier.createObject(root, {
            "entry": {
                "id": id,
                "file": to,
                "screen": screen || Niri.focusedOutput || "",
                "x": -1,
                "y": -1,
                "w": 0
            },
            "command": ["sh", "-c", 'mkdir -p -- "${2%/*}" && cp -- "$1" "$2"', "sh", file, to]
        });
        p.running = true;
        Achievements.note("explore", "shotpin");
    }
    Component {
        id: copier
        Process {
            id: cp
            property var entry
            onExited: code => {
                if (code === 0) {
                    root.pins = root.pins.concat([cp.entry]);
                    root.save();
                }
                Qt.callLater(cp.destroy);
            }
        }
    }
    // where it is and how big, once a drag or the wheel is done
    function place(id, x, y, w) {
        pins = pins.map(p => p.id === id ? Object.assign({}, p, {
                "x": Math.round(x),
                "y": Math.round(y),
                "w": Math.round(w)
            }) : p);
        save();
    }
    function unpin(id) {
        const gone = pins.find(p => p.id === id);
        pins = pins.filter(p => p.id !== id);
        save();
        if (gone)
            Quickshell.execDetached(["rm", "-f", "--", gone.file]);
    }
    function unpinAll() {
        for (const p of pins)
            Quickshell.execDetached(["rm", "-f", "--", p.file]);
        pins = [];
        save();
    }
}
