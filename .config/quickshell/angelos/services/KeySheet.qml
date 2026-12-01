pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.config

// The shortcut sheet (modules/keysheet/KeySheetWindow), like PowerToys' Shortcut Guide and macOS
// CheatSheet: every niri key of the theme's profile in its sections, from services/Keybinds — the
// same list Settings → Keyboard edits, so it never goes stale.
//   hold  Meta held alone for Config.bar.keySheetHoldMs (scripts/meta-tap.py via MetaTap): a quick
//         look, gone when Meta is let go or used in a shortcut
//   open  Mod+/ (`angelos keysheet`): it stays, with a search, until Esc or a click outside
Singleton {
    id: root

    property string mode: ""                 // "" | hold | open
    readonly property bool shown: mode !== ""

    function toggle() {
        if (mode === "open")
            mode = "";
        else
            show("open");
    }
    function close() {
        mode = "";
    }
    function show(m) {
        if (Shell.locked || Shell.sessionOpen || Shell.setupLocked || Idle.active)
            return;
        Keybinds.refresh();
        mode = m;
        Achievements.note("explore", "keysheet");
    }
    function holdStart() {
        if (!Config.bar.keySheetHold || mode === "open")
            return;
        // games and fullscreen video keep the screen, as for the Start tap
        if (!Config.bar.metaTapFullscreen && MetaTap.coversOutput(Niri.focusedWindow))
            return;
        holdTimer.restart();
    }
    function holdEnd() {
        holdTimer.stop();
        if (mode === "hold")
            mode = "";
    }
    Timer {
        id: holdTimer
        interval: Math.max(300, Config.bar.keySheetHoldMs)
        onTriggered: root.show("hold")
    }

    // ---- what the sheet lists: the sections and their rows, numbered keys folded into one ----
    // a row: {keys: "Win + 1…9", label, icon}
    function cleanSection(s) {
        return String(s || "").replace(/\s*\(.*\)\s*$/, "").replace(/^angelOS:\s*/, "angelOS · ");
    }
    readonly property var groups: {
        const out = [], bySec = {};
        // the media keys and the wheel/mouse binds are not keys one looks up
        const binds = Keybinds.binds.filter(b => !/XF86|Wheel|Mouse|Touchpad/i.test(b.key));
        for (const b of binds) {
            const sec = cleanSection(b.section) || I18n.t("Другое", "Other");
            if (!bySec[sec]) {
                bySec[sec] = [];
                out.push({
                    "title": sec,
                    "rows": bySec[sec]
                });
            }
            const d = Keybinds.describe(b);
            // Mod+1 … Mod+9 doing the same with 1 … 9: one row
            const num = /^(.*?)(\d)$/.exec(b.key);
            const label = String(d.label);
            if (num) {
                const stem = num[1], lab = label.replace(/\d+\s*$/, "").trim();
                const prev = bySec[sec].find(r => r.stem === stem && r.lab === lab);
                if (prev) {
                    prev.last = num[2];
                    prev.keys = Keybinds.pretty(stem + prev.first) + "…" + prev.last;
                    prev.label = lab + " 1…" + prev.last;
                    continue;
                }
                bySec[sec].push({
                    "stem": stem,
                    "lab": lab,
                    "first": num[2],
                    "last": num[2],
                    "keys": Keybinds.pretty(b.key),
                    "label": label,
                    "icon": d.icon
                });
                continue;
            }
            bySec[sec].push({
                "keys": Keybinds.pretty(b.key),
                "label": label,
                "icon": d.icon
            });
        }
        return out.filter(g => g.rows.length);
    }
}
