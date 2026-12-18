pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import "AngelLines.js" as Lines
import "../widgets/Logos.js" as Logos

// Pushes the current palette to other apps through templates (kitty, foot, gtk, niri…).
// The last state always wins: whatever the palette depends on re-renders when it changes,
// one render runs at a time, and a change during a render is rendered right after it.
Singleton {
    id: root

    readonly property string paletteFile: Config.cacheDir + "/palette.json"
    // the palette itself, as it would be written: everything it depends on is in it, so any
    // change re-renders — also the ones that come late: Theme.realm turns midway through the
    // widgets' burn, after Angel.demon (a return "as in the game" used to render heaven's
    // file with hell's accent and stay so); hell's wallpaper accent lands a beat after the circle
    readonly property string paletteText: JSON.stringify(Object.assign(Theme.exportPalette(), decorPalette(), terminalPalette(), appsPalette(), hellPalette(), macPalette(), windowsPalette(), fontPalette(), folderPalette()), null, 2)
    readonly property string disabled: (Config.appearance.disabledTemplates || []).join(",")
    readonly property string signature: Config.appearance.themeApps + "|" + disabled + "|" + paletteText
    property string lastLog: ""
    property var entries: []
    // tests (test-ui) put a stand-in renderer here: the real one reloads kitty and gsettings
    readonly property string stub: Quickshell.env("ANGELOS_TEST") === "1" ? (Quickshell.env("ANGELOS_RENDER_STUB") || "") : ""
    readonly property bool live: !Shell.dev || stub !== ""
    property string rendered: ""                  // the signature the last finished render had
    property string _running: ""                  // the one of the render going on
    property bool _force: false                   // a render asked for by hand while one ran
    // nothing waiting, nothing running, the files are the current palette's (debug panel, checks)
    readonly property bool settled: !render.running && !debounce.running && (rendered === signature || !Config.appearance.themeApps)

    onSignatureChanged: if (Config.ready)
        debounce.restart()
    Component.onCompleted: listEntries.running = true

    // first render once settings are loaded
    Timer {
        running: Config.ready
        interval: 1200
        onTriggered: root.apply()
    }

    // render now, even when nothing changed (Settings → Appearance → apply)
    function apply() {
        sync(true);
    }
    function sync(force) {
        if (!Config.appearance.themeApps || !live)
            return;
        if (render.running) {
            // next after it (onExited). Quickshell would restart a running process asked to run
            // too, but then palette.json would change under the hooks of the render going on
            _force = _force || !!force;
            return;
        }
        if (!force && signature === rendered)
            return;
        _force = false;
        _running = signature;
        // the renderer writes the palette file itself before anything reads it: the hooks of
        // a render see its palette, never the next one half-way
        render.command = ["python3", stub || Quickshell.shellDir + "/scripts/render-templates.py", paletteFile, disabled, "--palette", paletteText];
        render.running = true;
    }

    // the Golden Gate skin (services/GoldenGate) while the demon doesn't rule: "skin" picks the
    // templates' Mac variants (templates.json "variants": gtk3-mac.css, gtk4-mac.css,
    // niri-mac.kdl), the GTK and Qt Mac looks (gtk-live.py, qt-theme.py) and the system font,
    // icons and GTK 3 module (goldengate.py); the mac* colours are macOS 27's
    function macPalette() {
        if (Theme.desktop10)
            return desktop10Palette();
        if (!GoldenGate.on || Angel.demon)
            return {
                "skin": ""
            };
        const d = Theme.dark;
        const h = c => Theme.hex(c);
        const t = c => Theme.macTinted(c);  // the apps' surfaces lean toward the wallpaper
        // Golden Gate is always Desktop: windows float like on a Mac; on angel-niri the stacking
        // mode floats them (WindowConfig), a rule would keep them floating after it
        const rules = Niri.nativeMinimize ? "" : "window-rule {\n    open-floating true\n}\n";
        // no keys here: the Mac keys are Golden Gate's key profile (~/.config/niri/cfg/keybinds-macos.kdl,
        // switched with the theme in one step by services/KeyProfile — a key rendered here, later
        // than the theme switch, would mix the two themes' keys for a moment)
        return {
            "skin": "goldengate",
            // MacTahoe's icons off: the user's own (Pixora, scripts/folder-tint.py), not Adwaita
            "macIcons": Config.mac.dockMacIcons ? "1" : "",
            "macBinds": "",
            "macAccent": h(Theme.macAccent),
            "macWindow": t(d ? "#1e1e1e" : "#f5f5f5"),
            "macContent": t(d ? "#232323" : "#ffffff"),
            "macSidebar": t(d ? "#2a2a2c" : "#e8e8ea"),
            "macPopover": t(d ? "#2b2b2d" : "#f6f6f6"),
            "macText": d ? "#f5f5f7" : "#1d1d1f",
            "macLine": d ? "rgba(255,255,255,0.14)" : "rgba(0,0,0,0.12)",
            "macLineHex": d ? "#ffffff24" : "#0000001f",
            "macControl": d ? "rgba(255,255,255,0.10)" : "rgba(0,0,0,0.05)",
            "macControlHover": d ? "rgba(255,255,255,0.16)" : "rgba(0,0,0,0.09)",
            "macSelectedSidebar": d ? "rgba(255,255,255,0.10)" : "rgba(0,0,0,0.08)",
            "macLightOff": d ? "#4a4a4d" : "#d1d1d6",
            "macOverview": t(d ? "#101012" : "#2c2c30"),
            "macWindowRules": rules,
            // angel-niri draws Mac title bars for the windows that let it (stacking, WindowConfig)
            "macCsd": Niri.nativeMinimize ? "true" : "false"
        };
    }

    // the Desktop 10 skin: templates.json "variants" pick niri-desktop10.kdl (Windows 10's square
    // windows with a one-pixel frame: the accent on the active one when «Title bars and window
    // borders» is on, Windows' greys otherwise)
    // Windows' title bars (angel-niri's, GTK's header bars, the browsers' frame): the accent on
    // the active window with «Title bars and window borders» on, else white by day and dark at
    // night, as Windows 10 and 11 draw them; an inactive one the theme's, its text dimmed. The
    // apps' controls in Windows 10's greys (templates/gtk*-desktop10.css)
    function desktop10Palette() {
        const d = Theme.dark;
        const h = c => Theme.hex(c);
        const accented = Config.desktop10Appearance.accentBorders;
        const title = accented ? h(Theme.accent) : d ? "#202020" : "#ffffff";
        // Same black/white contrast crossover as angel-niri's stacking_title::ink.
        const titleText = Theme.luminance(Qt.color(title)) >= Math.sqrt(0.05 * 1.05) - 0.05 ? "#000000" : "#ffffff";
        return {
            "skin": "desktop10",
            "d10Accent": h(Theme.accent),
            "d10Border": accented ? h(Theme.accent) : d ? "#5a5a5a" : "#8a8a8a",
            "d10BorderInactive": d ? "#3c3c3c" : "#aaaaaa",
            "d10Title": title,
            "d10TitleText": titleText,
            "d10TitleInactive": d ? "#2b2b2b" : "#ffffff",
            "d10TitleTextInactive": d ? "#9a9a9a" : "#999999",
            "d10Button": d ? "#333333" : "#cccccc",
            "d10Outline": d ? "#858585" : "#7a7a7a",
            "d10Pressed": d ? "#666666" : "#999999",
            "d10Field": d ? "#1f1f1f" : "#ffffff",
            "d10FieldLine": d ? "#808080" : "#7a7a7a",
            "d10Menu": d ? "#2b2b2b" : "#f2f2f2",
            "d10MenuHover": d ? "#414141" : "#dadada",
            "d10Line": d ? "#3f3f3f" : "#cccccc",
            "d10Handle": d ? "#4d4d4d" : "#c2c2c2",
            "d10HandleHover": d ? "#7a7a7a" : "#a6a6a6",
            // the browsers' frame is the title bar on Windows
            "browserBar": title,
            "browserBarText": titleText,
            "decorHeader": title,
            "decorText": titleText,
            "decorButtons": "minimize,maximize,close",
            "d10ButtonLook": WindowConfig.desktop10ButtonLook,
            "d10ButtonsSide": Config.desktop10Appearance.buttonsSide === "left" ? "left" : "right",
            // the windows' corners (templates/niri-desktop10.kdl): square as Windows 10, or rounded
            "d10Radius": String(Math.max(0, Math.min(12, Config.desktop10Appearance.corners | 0))),
            // Personalization → Window animation: maximizing (with moving and snapping, which
            // goes along), and the flight into the taskbar and back — only to a niri that knows
            // window-minimize (a config it can't read it would refuse whole)
            "d10MaxAnim": anim(Config.desktop10Appearance.maximizeAnim, 250),
            "d10MinimizeAnim": minimizeAnimKnown ? "window-minimize {\n        " + anim(Config.desktop10Appearance.restoreAnim, 260) + "\n    }" : "// window-minimize: this niri does not know it yet (angel-niri after 10.12)"
        };
    }
    // {ms, curve} as niri's animation lines
    function anim(a, ms) {
        const c = a && a.curve && a.curve.length === 4 ? a.curve.map(v => Number(v)) : [0.1, 0.9, 0.2, 1];
        const x = v => Math.max(0, Math.min(1, v)).toFixed(3);
        const y = v => Math.max(-2, Math.min(3, v)).toFixed(3);
        const d = Math.max(50, Math.min(2000, Math.round(a && a.ms > 0 ? a.ms : ms)));
        return "duration-ms " + d + "\n        curve \"cubic-bezier\" " + [x(c[0]), y(c[1]), x(c[2]), y(c[3])].join(" ");
    }
    // whether the running niri reads `window-minimize` (angel-niri 10.12): its own binary asked to
    // validate a config with one, once
    property bool minimizeAnimKnown: false
    Process {
        running: true
        command: ["sh", "-c", 'f="$(mktemp)" || exit 1; printf "animations {\\n    window-minimize {\\n        duration-ms 200\\n    }\\n}\\n" >"$f"; exe="/proc/$(pgrep -xo niri)/exe"; "$exe" validate -c "$f" >/dev/null 2>&1; r=$?; rm -f "$f"; exit $r']
        onExited: code => root.minimizeAnimKnown = code === 0
    }

    // Settings → Windows → Floating windows: every new window floats (templates/niri.kdl);
    // not on angel-niri, where the switch is the stacking mode (WindowConfig)
    function windowsPalette() {
        return {
            "floatRules": Config.windows.floatAll && !Niri.nativeMinimize ? "// every window floats (Settings → Windows → Desktop)\nwindow-rule {\n    open-floating true\n}\n" : ""
        };
    }

    // window decorations (templates gtk3-decor/gtk4-decor, scripts/gtk-live.py, Helium):
    // heaven's title bars like angelOS's own windows, hell's in obsidian and blood
    // the browsers' bar when Settings → Windows picks no colour: a step brighter than the
    // title bars, so the open tab (the bar's colour) stands out from the dark ones
    readonly property color browserBarAuto: Theme.mix(Theme.faceAlt, Theme.accent, Theme.dark ? 0.30 : 0.16)
    function decorPalette() {
        const hell = Angel.demon;
        const h = c => Theme.hex(c);
        // the browsers' bar (Settings → Windows → Title bars): a colour of its own in heaven, its
        // text light or dark by how bright it is; hell keeps obsidian and blood
        const own = !hell && /^#[0-9a-f]{6}$/i.test(Config.decor.browserBar || "") ? Qt.color(Config.decor.browserBar) : null;
        const bar = own || (hell ? Theme.mix(Theme.hellFaceAlt, Theme.hellBlood, 0.35) : browserBarAuto);
        const barText = own ? (0.299 * own.r + 0.587 * own.g + 0.114 * own.b < 0.58 ? "#fafafa" : "#16181d") : h(hell ? Theme.hellText : (Theme.dark ? Theme.text : Theme.edge));
        return {
            "browserBar": h(bar),
            "browserBarText": barText,
            "realm": hell ? "hell" : "heaven",
            "decorGtk": Config.decor.gtkButtons ? "1" : "",
            // Settings → Windows → «Window buttons»: keys instead of bare glyphs, as niri's
            "decorKeys": Config.windows.buttonLook === "keys" ? "1" : "",
            // Desktop: all three, as niri's lights and any usual desktop; the Strip: as set
            "decorButtons": WindowConfig.floatAll && !GoldenGate.on ? "minimize,maximize,close" : /^[a-z,]*$/.test(Config.decor.gtkLayout || "") ? Config.decor.gtkLayout : "maximize,close",
            "decorHeader": h(hell ? Theme.mix(Theme.hellFaceAlt, Theme.hellBlood, 0.35) : Theme.menuHeader),
            "decorFace": h(hell ? Theme.hellFace : Theme.face),
            "decorFaceAlt": h(hell ? Theme.hellFace : Theme.faceAlt),
            "decorHover": h(hell ? Theme.hellFaceAlt : Theme.mix(Theme.face, Theme.accent, 0.25)),
            "decorHi": h(hell ? Theme.hellHi : Theme.hi),
            "decorLo": h(hell ? Theme.hellLo : Theme.lo),
            "decorEdge": h(hell ? Theme.hellEdge : Theme.edge),
            "decorText": h(hell ? Theme.hellText : (Theme.dark ? Theme.text : Theme.edge)),
            "decorTextDim": h(hell ? Theme.hellTextDim : Theme.textDim),
            "decorTitle": h(hell ? Theme.hellFlame : Theme.text),
            "decorDanger": h(hell ? Theme.hellBlood : Theme.danger)
        };
    }

    // the terminals (kitty, foot, Alacritty: templates with "terminal": true) while the demon
    // rules (Y2K → Terminal in hell): `term` overrides their colours with the circle's
    // (HellLook via Theme.hell*): its dark, its bone text, its one accent; the 16 colours keep
    // their hues (red still means an error) but dulled into the ash. `kittyExtra` lays a
    // scorched background behind kitty (scripts/terminal-hell.py paints it, writes the realm
    // for the fish greeting). No cursor trail and no blinking: in hell things keep still.
    readonly property bool terminalHell: Angel.demon && Config.y2k.hellTerminal
    function h(c) {
        return Theme.hex(c);
    }
    // a terminal colour in the circle: the hue kept, pulled `k` of the way into its dim ink
    function ash(c, k) {
        return h(Theme.mix(Qt.color(c), Theme.hellTextDim, k));
    }
    function terminalPalette() {
        const bgImage = Config.home + "/.local/share/angelos/terminal/hell.png";
        if (!terminalHell)
            return {
                "termRealm": "heaven",
                "term": ({}),
                "hellLines": [],
                "kittyExtra": (Theme.desktop10 ? "font_family " + Theme.fontMono + "\nfont_size 14\n" : "") + "# heaven: kitty's own defaults\ncursor_trail 0\ncursor_blink_interval -1\nbackground_image none\nbackground_tint 0.0"
            };
        return {
            "termRealm": "hell",
            "term": {
                "mode": "dark",
                "bg": h(Theme.hellBody),
                "fg": h(Theme.hellText),
                "bgAlt": h(Theme.hellFace),
                "accent": h(Theme.hellAccent),
                "accent2": h(Theme.hellFlame),
                "selectText": h(Theme.hellBody),
                "textDim": h(Theme.hellTextDim),
                "lo": h(Theme.hellFaceAlt),
                "color0": h(Theme.hellSunken),
                "color1": ash("#c0392b", 0.3),
                "color2": ash("#6f8f3a", 0.35),
                "color3": ash("#c9963a", 0.3),
                "color4": ash("#4a6aa8", 0.35),
                "color5": ash("#8e3a6e", 0.35),
                "color6": ash("#3f8f88", 0.35),
                "color7": h(Theme.hellTextDim),
                "color8": h(Theme.hellRim),
                "color9": ash("#e0533f", 0.25),
                "color10": ash("#93b552", 0.3),
                "color11": ash("#e2b45a", 0.25),
                "color12": ash("#7390d6", 0.3),
                "color13": ash("#b8568f", 0.3),
                "color14": ash("#64b8ae", 0.3),
                "color15": h(Theme.hellText)
            },
            "hellLines": Lines.demonTerminal.map(l => I18n.english ? l[1] : l[0]),
            "fastfetch": fastfetchHell(),
            "kittyExtra": "# hell (Settings → The angel → Hell → Terminal in hell): a scorched background, nothing moving\ncursor_trail 0\ncursor_blink_interval -1\nbackground_image " + bgImage + "\nbackground_image_layout scaled\nbackground_tint 0.7"
        };
    }

    // fastfetch in hell (scripts/terminal-hell.py writes its config from the user's own): the
    // circle — its number and name, its one line, the words for the readings ("CPU · жар") —
    // its colours, and the emblem with horns in them (unless the logo is left to the user)
    function fastfetchHell() {
        const n = HellLook.number;
        const lab = id => HellLook.look.labels && HellLook.look.labels[id] ? I18n.label(HellLook.look.labels[id]) : "";
        const ink = Theme.mix(Theme.hellAccent, Theme.hellEdge, 0.55);
        return {
            "style": FastfetchLogo.style,
            "windowTitle": I18n.exe("AngelOS"),
            "lang": I18n.english ? "en" : "ru",
            "anim": FastfetchLogo.animSeconds,      // its picture moves for a moment (scripts/fastfetch_anim.py)
            "circle": HellLook.circle,
            "number": n,
            "roman": n > 0 ? Theme.roman(n) : "",
            "name": I18n.label(HellLook.title),
            "where": I18n.label(HellLook.where),
            "circleWord": I18n.t("Круг", "Circle"),
            "labels": {
                "cpu": lab("cpu"),
                "gpu": lab("gpu"),
                "ram": lab("ram"),
                "vram": lab("vram")
            },
            "keys": h(Theme.hellAccent),
            "title": h(Theme.hellText),
            "dim": h(Theme.hellTextDim),
            "logo": Config.bar.logoFastfetch === false ? null : {
                "rows": Logos.emblem(["heart", "pill", "star", "cd", "kitty"].includes(Config.bar.logoEmblem) ? Config.bar.logoEmblem : "heart", true),
                "palette": {
                    "#": h(ink),
                    "o": h(Theme.hellAccent),
                    "x": h(Theme.hellBlood),
                    "y": h(Theme.hellFlame),
                    "w": h(Theme.hellText),
                    "f": h(Theme.hellTextDim),
                    "r": h(Theme.hellAccent),
                    "p": h(Theme.mix(Theme.hellAccent, Theme.hellText, 0.45))
                }
            }
        };
    }

    // GTK and Qt apps (templates with "apps": true, scripts/qt-theme.py) while the demon
    // rules (Y2K → Apps in hell): the whole app in the circle's colours, not only its title bar
    readonly property bool appsHell: Angel.demon && Config.y2k.hellApps
    function appsPalette() {
        return {
            "appsRealm": appsHell ? "hell" : "heaven",
            "qtStyle": Config.appearance.qtStyle ? "1" : "",
            "apps": !appsHell ? ({}) : {
                "mode": "dark",
                "bg": h(Theme.hellFace),
                "bgAlt": h(Theme.hellFaceAlt),
                "fg": h(Theme.hellText),
                "textDim": h(Theme.hellTextDim),
                "accent": h(Theme.hellAccent),
                "accent2": h(Theme.hellFlame),
                "accent3": h(Theme.hellGold),
                "selectText": h(Theme.hellText),
                "danger": h(Theme.hellAccent),
                "ok": ash("#6f8f3a", 0.35),
                "face": h(Theme.hellFace),
                "faceAlt": h(Theme.hellFaceAlt),
                "sunken": h(Theme.hellSunken),
                "hi": h(Theme.hellHi),
                "lo": h(Theme.hellLo),
                "edge": h(Theme.hellEdge),
                "select": h(Theme.mix(Theme.hellRim, Theme.hellBlood, 0.5))
            }
        };
    }

    // the fonts, for apps that take a stylesheet (scripts/discord-theme.py): the user's own
    // choice and the body size on its pixel grid (13 px at ×1)
    // Pixora's folders (scripts/folder-tint.py): their body and shade in the accent (hell's in
    // hell), in one of the fixed colours, or as Pixora draws them
    readonly property var folderColors: ({
            "pink": ["#ff9ec7", "#c2668f"],
            "lavender": ["#c9b0ff", "#8f74c9"],
            "mint": ["#9fe6c0", "#5fa883"],
            "sky": ["#9fd2ff", "#5e93c4"],
            "gold": ["#f2d27a", "#b8913f"]
        })
    function folderPalette() {
        const mode = Config.appearance.folders || "theme";
        if (mode === "pixora")
            return {
                "folderTint": "pixora"
            };
        const fixed = folderColors[mode];
        const accent = Angel.demon ? Theme.hellAccent : Theme.accent;
        return {
            "folderTint": mode,
            "folderFill": fixed ? fixed[0] : h(Theme.mix(accent, "#ffffff", 0.35)),
            "folderShade": fixed ? fixed[1] : h(Theme.mix(accent, "#000000", 0.25))
        };
    }

    function fontPalette() {
        return {
            "fontTitle": Theme.fontTitle,
            "fontBody": Theme.fontBody,
            "fontMono": Theme.fontMono,
            "sizeBody": Theme.sizeBody
        };
    }

    // the circle's whole palette while the demon rules (scripts/steam-theme.py): the apps that
    // follow the realm on their own, whatever Y2K → Apps in hell says
    function hellPalette() {
        if (!Angel.demon)
            return {
                "hell": ({})
            };
        return {
            "hell": {
                "circle": HellLook.circle,
                "body": h(Theme.hellBody),
                "face": h(Theme.hellFace),
                "faceAlt": h(Theme.hellFaceAlt),
                "sunken": h(Theme.hellSunken),
                "hi": h(Theme.hellHi),
                "lo": h(Theme.hellLo),
                "edge": h(Theme.hellEdge),
                "rim": h(Theme.hellRim),
                "text": h(Theme.hellText),
                "textDim": h(Theme.hellTextDim),
                "accent": h(Theme.hellAccent),
                "blood": h(Theme.hellBlood),
                "flame": h(Theme.hellFlame),
                "ember": h(Theme.hellEmber),
                "gold": h(Theme.hellGold),
                "ok": ash("#6f8f3a", 0.35)
            }
        };
    }

    Timer {
        id: debounce
        interval: 500
        onTriggered: root.sync(false)
    }

    Process {
        id: render
        stdout: StdioCollector {
            onStreamFinished: root.lastLog = text
        }
        stderr: StdioCollector {
            onStreamFinished: if (text)
                console.warn("angelOS templates:", text)
        }
        // what changed while it ran goes next: the last state is the one on disk
        onExited: {
            root.rendered = root._running;
            if (root.live)
                iconLater.restart();
            if (root._force || root.signature !== root.rendered)
                Qt.callLater(() => root.sync(root._force));
        }
    }

    // a render may have switched the icon theme (Desktop 10 ⇄ the others, Golden Gate): once
    // GTK in this process has it too, the shell's icons go new (Theme.iconRev)
    property string _iconTheme: ""
    Timer {
        id: iconLater
        interval: 800
        onTriggered: iconCheck.running = true
    }
    Process {
        id: iconCheck
        command: ["gsettings", "get", "org.gnome.desktop.interface", "icon-theme"]
        stdout: StdioCollector {
            onStreamFinished: {
                const t = text.trim();
                if (!t)
                    return;
                if (root._iconTheme && t !== root._iconTheme)
                    Theme.iconRev++;
                root._iconTheme = t;
            }
        }
    }

    // list of templates for the settings page
    Process {
        id: listEntries
        command: ["sh", "-c", 'cat "$1"; for f in "$2"/*.json; do [ -f "$f" ] && { printf "\\n"; cat "$f"; }; done', "sh", Quickshell.shellDir + "/templates/templates.json", Config.templatesDir]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = [];
                // naive split on top-level arrays/objects is enough for our own files
                for (const chunk of text.split(/\n(?=[\[{])/)) {
                    try {
                        const d = JSON.parse(chunk);
                        for (const e of (Array.isArray(d) ? d : [d]))
                            if (!out.find(o => o.id === e.id))
                                out.push(e);
                    } catch (e) {}
                }
                root.entries = out;
            }
        }
    }
}
