#!/usr/bin/env python3
"""The Desktop 10 skin's icons as Windows shows them, on and off (run by render-templates.py with
every render: templates.json entry "desktop10-icons"; on while the palette says skin desktop10).

On Windows an app keeps its own icon; the folders, files, drives and the system's own are
Windows'. So the icon theme is a thin one of ours, angelOS-Win10 (-dark in the dark mode), built
here in ~/.local/share/icons: it inherits hicolor first — the icons the apps installed —, then
Win11 (-dark) for everything else (folders, files, devices, the generic names), and holds only the
system's own apps in Win11's look (the file manager as Explorer). Without Win11, We10X as before
(the owner chose Win11's 10.12: We10X's folders were neither 10's nor 11's).

  desktop10-icons.py PALETTE.json    on: angelOS-Win10 (-dark) as the icon theme of
                                     GTK (gsettings, gtk-3.0/gtk-4.0 settings.ini) and Qt (qt6ct),
                                     and Inter / Cascadia Mono as GTK's fonts (Qt's: qt-theme.py);
                                     off: the icon themes and fonts from before the skin
  desktop10-icons.py status          JSON: on or off, what was there before

What was set before is kept once in ~/.local/state/angelos/desktop10-icons-before.json and put
back when the skin goes. A theme that is not installed is not set (Win11, GPL-3: its own
`install.sh -t default` from https://github.com/yeyushengfan258/Win11-icon-theme into
~/.local/share/icons; or We10X, https://github.com/yeyushengfan258/We10X-icon-theme). The shell itself
reads the icon theme when it starts: its Start and taskbar show the new icons from its next start.
"""
import configparser
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

HOME = Path.home()
STATE = HOME / ".local/state/angelos/desktop10-icons-before.json"
INI = [HOME / ".config/gtk-3.0/settings.ini", HOME / ".config/gtk-4.0/settings.ini"]
QT = [HOME / ".config/qt6ct/qt6ct.conf", HOME / ".config/qt5ct/qt5ct.conf"]
GS = "org.gnome.desktop.interface"
# the tests run in a home of their own, and gsettings would reach the real session
LIVE = os.environ.get("ANGELOS_TEST") != "1"


def gsettings(value=None):
    if not LIVE:
        return None
    try:
        if value is None:
            r = subprocess.run(["gsettings", "get", GS, "icon-theme"], capture_output=True, text=True, timeout=5)
            return r.stdout.strip().strip("'") if r.returncode == 0 else None
        subprocess.run(["gsettings", "set", GS, "icon-theme", value], capture_output=True, timeout=5)
    except (OSError, subprocess.TimeoutExpired):
        return None
    return value


def theme_here(name):
    return any((d / name / "index.theme").exists() for d in (HOME / ".local/share/icons", HOME / ".icons", Path("/usr/share/icons")))


def read(path, section):
    cp = configparser.RawConfigParser()
    cp.optionxform = str
    if path.exists():
        try:
            cp.read(path)
        except configparser.Error:
            pass
    if not cp.has_section(section):
        cp.add_section(section)
    return cp


def write(path, cp):
    from io import StringIO
    buf = StringIO()
    cp.write(buf, space_around_delimiters=False)
    text = buf.getvalue().rstrip("\n") + "\n"
    if not path.exists() or path.read_text() != text:
        path.parent.mkdir(parents=True, exist_ok=True)
        tmp = path.with_suffix(path.suffix + ".tmp")
        tmp.write_text(text)
        tmp.replace(path)


# the system's own apps, drawn as Windows draws its own: an app id → We10X's icon of the same role
SYSTEM_APPS = {
    "io.github.lgse.Strata": "system-file-manager",
    "org.gnome.Nautilus": "system-file-manager",
}


# We10X's own icons for these app names too: the freedesktop's generic ones (a terminal, a text
# editor, the settings — what Windows draws itself), never an app's own
GENERIC = ("accessories-", "applications-", "utilities-", "system-", "preferences-", "help-", "user-")


# where the apps keep their own icons: hicolor (the system's, the user's, Flatpak's), pixmaps
HICOLOR = [HOME / ".local/share/icons/hicolor", Path("/var/lib/flatpak/exports/share/icons/hicolor"), Path("/usr/share/icons/hicolor")]
DESKTOP_DIRS = [HOME / ".local/share/applications", Path("/var/lib/flatpak/exports/share/applications"), Path("/usr/share/applications")]


def own_icon(icon):
    """The app's own icon file for the Icon= name `icon`: hicolor's scalable, else its biggest
    PNG, else pixmaps; None when it brought none"""
    if not icon:
        return None
    if icon.startswith("/"):
        return Path(icon) if Path(icon).is_file() else None
    for root in HICOLOR:
        f = root / "scalable/apps" / f"{icon}.svg"
        if f.is_file():
            return f
    best = None
    for root in HICOLOR:
        for d in root.glob("*x*/apps"):
            f = d / f"{icon}.png"
            size = int(d.parent.name.split("x")[0]) if d.parent.name.split("x")[0].isdigit() else 0
            if f.is_file() and (not best or size > best[0]):
                best = (size, f)
    if best:
        return best[1]
    for ext in ("svg", "png"):
        f = Path("/usr/share/pixmaps") / f"{icon}.{ext}"
        if f.is_file():
            return f
    return None


VAGUE = {"desktop", "app", "application", "client", "launcher", "linux", "gtk", "qt", "bin"}


def own_aliases(shadowed):
    """{name: file}: the names an app is looked up by besides its Icon= (its window's class, its
    desktop id and that id's last part, lower case) pointing at its own icon, for the names
    We10X draws an icon of its own for (`shadowed`) — Discord's window says «discord», and
    We10X's discord.svg came up instead of Discord's own"""
    out = {}
    for d in DESKTOP_DIRS:
        for f in sorted(d.glob("*.desktop")) if d.is_dir() else []:
            cp = configparser.ConfigParser(interpolation=None, strict=False)
            try:
                cp.read(f, encoding="utf-8")
            except (configparser.Error, UnicodeDecodeError):
                continue
            if not cp.has_section("Desktop Entry"):
                continue
            e = cp["Desktop Entry"]
            target = own_icon(e.get("Icon", "").strip())
            if not target:
                continue
            ident = f.name[: -len(".desktop")]
            # org.telegram.desktop → telegram, com.discordapp.Discord → discord; never a word as
            # general as «desktop» or «app» (the generic icons of those names stay We10X's)
            parts = [p for p in ident.split(".")[-2:] if p.lower() not in VAGUE]
            names = {ident, *parts, e.get("StartupWMClass", "").strip(), e.get("Name", "").strip().split(" ")[0]}
            for n in names:
                n = n.lower()
                if n and n in shadowed and n not in out:
                    out[n] = target
    return out


def wrapper(base):
    """angelOS-Win10 (-dark): We10X (-dark) without its apps — its folders, files, devices, status
    and actions linked in, its generic and system app icons only —, then hicolor (the apps' own),
    then We10X's for an app without one. Its name, or None without We10X"""
    src = next((d / base for d in (HOME / ".local/share/icons", HOME / ".icons", Path("/usr/share/icons")) if (d / base / "index.theme").exists()), None)
    if not src:
        return None
    name = "angelOS-Win10" + ("-dark" if base.endswith("-dark") else "")
    out = HOME / ".local/share/icons" / name
    out.mkdir(parents=True, exist_ok=True)
    cp = read(src / "index.theme", "Icon Theme")
    keep = lambda d: not d.split("/")[0].startswith("apps") or d.split("/")[-1] == "scalable"
    dirs = [d for d in cp.get("Icon Theme", "Directories", fallback="").split(",") if d and keep(d)]
    scaled = [d for d in cp.get("Icon Theme", "ScaledDirectories", fallback="").split(",") if d and keep(d)]
    # every context but the apps: links to We10X's own folders
    for ctx in sorted({d.split("/")[0] for d in dirs + scaled} - {"apps", "apps@2x"}):
        link, target = out / ctx, (src / ctx).resolve()
        if target.is_dir() and (not link.is_symlink() or link.resolve() != target):
            if link.is_symlink() or link.is_file():
                link.unlink()
            link.symlink_to(target)
    # the apps: a folder of our own, the generic and the system ones in it
    apps = out / "apps/scalable"
    apps.mkdir(parents=True, exist_ok=True)
    if not (out / "apps@2x").is_symlink():
        (out / "apps@2x").symlink_to("apps")
    want = {}
    srcapps = (src / "apps/scalable").resolve()
    for f in srcapps.glob("*.svg"):
        if f.name.startswith(GENERIC):
            want[f.name] = f.resolve()
    for app, icon in SYSTEM_APPS.items():
        if (srcapps / f"{icon}.svg").exists():
            want[f"{app}.svg"] = (srcapps / f"{icon}.svg").resolve()
    # an app's other names that We10X would answer with its own drawing: the app's icon instead
    shadowed = {f.stem.lower() for f in srcapps.glob("*.svg")} - {n[:-4].lower() for n in want}
    # not resolved: Flatpak's exported path stays when the app updates, its version folder goes
    for n, target in own_aliases(shadowed).items():
        want[f"{n}{target.suffix}"] = target
    for f in apps.iterdir():
        if f.name not in want and f.is_symlink():
            f.unlink()
    for fname, target in want.items():
        link = apps / fname
        if not link.is_symlink() or os.readlink(link) != str(target):
            link.unlink(missing_ok=True)
            link.symlink_to(target)
    cp.set("Icon Theme", "Name", name)
    cp.set("Icon Theme", "Comment", f"angelOS Desktop 10: apps keep their own icons, as on Windows; folders, files and the system's from {base}")
    # hicolor first (the apps' own); We10X's app icons only for an app that brought none
    cp.set("Icon Theme", "Inherits", f"hicolor,{base},breeze")
    cp.set("Icon Theme", "Directories", ",".join(dirs))
    if scaled:
        cp.set("Icon Theme", "ScaledDirectories", ",".join(scaled))
    for sec in list(cp.sections()):
        if sec != "Icon Theme" and not keep(sec):
            cp.remove_section(sec)
    write(out / "index.theme", cp)
    if shutil.which("gtk-update-icon-cache"):
        subprocess.run(["gtk-update-icon-cache", "-q", "-f", "-t", str(out)], stderr=subprocess.DEVNULL, check=False)
    return name


# the system's fonts while the skin is on: Windows' look, not the pixel skins' (Segoe UI is
# Microsoft's: Inter in its place; Cascadia Mono, Windows Terminal's, for code)
FONTS = {"font-name": "Inter 10", "monospace-font-name": "Cascadia Mono 10"}
GG_STATE = HOME / ".local/state/angelos/goldengate-before.json"


def font_installed(value):
    fam = value.rsplit(" ", 1)[0]
    try:
        out = subprocess.run(["fc-list", fam, "family"], capture_output=True, text=True, timeout=15).stdout
    except (OSError, subprocess.TimeoutExpired):
        return False
    return bool(out.strip())


def fonts_before():
    """the fonts to give back when the skin goes: the ones before Golden Gate if it was on"""
    if GG_STATE.exists():
        try:
            gg = json.loads(GG_STATE.read_text())
            return {"gsettings": {k: gg["gsettings"].get(k) for k in FONTS},
                    "ini": {p: (v or {}).get("gtk-font-name") for p, v in gg.get("ini", {}).items()}}
        except (OSError, ValueError, KeyError, AttributeError):
            pass
    return {"gsettings": {k: gsettings_key(k) for k in FONTS},
            "ini": {str(p): read(p, "Settings").get("Settings", "gtk-font-name", fallback=None) for p in INI}}


def gsettings_key(key, value=None):
    if not LIVE:
        return None
    try:
        if value is None:
            r = subprocess.run(["gsettings", "get", GS, key], capture_output=True, text=True, timeout=5)
            return r.stdout.strip().strip("'") if r.returncode == 0 else None
        subprocess.run(["gsettings", "set", GS, key, value], capture_output=True, timeout=5)
    except (OSError, subprocess.TimeoutExpired):
        return None
    return value


def fonts_on(before):
    if "fonts" not in before:
        before["fonts"] = fonts_before()
        STATE.write_text(json.dumps(before, indent=1))
    for key, value in FONTS.items():
        if font_installed(value) and gsettings_key(key) not in (None, value):
            gsettings_key(key, value)
    if font_installed(FONTS["font-name"]):
        for path in INI:
            cp = read(path, "Settings")
            if cp.get("Settings", "gtk-font-name", fallback=None) != FONTS["font-name"]:
                cp.set("Settings", "gtk-font-name", FONTS["font-name"])
                write(path, cp)


def fonts_off(before):
    f = before.get("fonts")
    if not f:
        return
    for key, value in (f.get("gsettings") or {}).items():
        if value:
            gsettings_key(key, value)
    for path_s, value in (f.get("ini") or {}).items():
        path = Path(path_s)
        if not path.exists():
            continue
        cp = read(path, "Settings")
        if value is None:
            cp.remove_option("Settings", "gtk-font-name")
        else:
            cp.set("Settings", "gtk-font-name", value)
        write(path, cp)


def files():
    """(path, section, key) of every place an icon theme is named"""
    out = [(p, "Settings", "gtk-icon-theme-name") for p in INI]
    out += [(p, "Appearance", "icon_theme") for p in QT if p.exists()]
    return out


def on(want):
    if not STATE.exists() and GG_STATE.exists():
        # straight from Golden Gate: it goes first (its entry renders after this one and would put
        # its "before" over ours, and ours would keep Golden Gate's icons for the way back)
        subprocess.run([sys.executable, str(Path(__file__).resolve().parent / "goldengate.py"), "off"],
                       capture_output=True, timeout=30)
    if not STATE.exists():
        before = {"gsettings": gsettings(), "files": {}}
        for path, sec, key in files():
            before["files"][str(path)] = read(path, sec).get(sec, key, fallback=None)
        STATE.parent.mkdir(parents=True, exist_ok=True)
        STATE.write_text(json.dumps(before, indent=1))
    if gsettings() not in (None, want):
        gsettings(want)
    for path, sec, key in files():
        if not path.exists() and path.parent.name.startswith("qt"):
            continue
        cp = read(path, sec)
        if cp.get(sec, key, fallback=None) != want:
            cp.set(sec, key, want)
            write(path, cp)
    fonts_on(json.loads(STATE.read_text()))
    print(json.dumps({"desktop10-icons": "on", "theme": want, "fonts": FONTS}))


def off():
    if not STATE.exists():
        print(json.dumps({"desktop10-icons": "off"}))
        return
    before = json.loads(STATE.read_text())
    fonts_off(before)
    if before.get("gsettings"):
        gsettings(before["gsettings"])
    for path_s, v in (before.get("files") or {}).items():
        path = Path(path_s)
        if not path.exists():
            continue
        sec = "Appearance" if path.parent.name.startswith("qt") else "Settings"
        key = "icon_theme" if sec == "Appearance" else "gtk-icon-theme-name"
        cp = read(path, sec)
        if v is None:
            cp.remove_option(sec, key)
        else:
            cp.set(sec, key, v)
        write(path, cp)
    STATE.unlink()
    print(json.dumps({"desktop10-icons": "off", "restored": True}))


def main():
    args = sys.argv[1:]
    if not args:
        print(__doc__.strip().split("\n\n")[0])
        return 2
    if args[0] == "status":
        print(json.dumps({"on": STATE.exists(), "before": json.loads(STATE.read_text()) if STATE.exists() else None}))
        return 0
    pal = json.loads(Path(args[0]).read_text())
    dark = "-dark" if pal.get("mode") == "dark" else ""
    base = next((b + dark for b in ("Win11", "We10X") if theme_here(b + dark)), "Win11" + dark)
    want = wrapper(base) if pal.get("skin") == "desktop10" and theme_here(base) else None
    if want:
        on(want)
    else:
        off()
    return 0


if __name__ == "__main__":
    sys.exit(main())
