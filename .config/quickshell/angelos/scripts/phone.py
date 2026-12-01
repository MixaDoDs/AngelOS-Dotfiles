#!/usr/bin/env python3
"""The real phone for the «Телефон» window (services/PhoneLink, modules/phonelink): what KDE Connect
knows (kdeconnectd over D-Bus: battery, signal, notifications with their replies and buttons, SMS
threads, a call coming in, «find my phone») and what adb + scrcpy can do once the phone's wireless
debugging is paired: its screen in a window, one of its apps as a window of its own, its camera as
a webcam (v4l2loopback) and its microphone as a microphone (a PipeWire source). Nothing here is
kept on disk; the phone's own permissions decide what KDE Connect gives.

A line of JSON out for each change:
  {"kind": "state", "device": {...} | null, "notifications": [...], "adb": {...}, "sessions": [...],
   "camDevice": "/dev/videoN" | ""}
  {"kind": "threads", "threads": [...]}   {"kind": "thread", "id", "messages": [...]}
  {"kind": "apps", "apps": [{name, package, system}]}   {"kind": "call", event, number, name}
  {"kind": "log", "text"}                 (a short line for the window: what went wrong)
A line of JSON in for each command: {"cmd": ..., ...} — see `handle`.
"""
import json
import os
import re
import shutil
import signal
import subprocess
import sys

import gi

gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib  # noqa: E402

KDC = "org.kde.kdeconnect"
ROOT = "/modules/kdeconnect"
MIC_SINK = "angelos_phone_mic"


def say(obj):
    sys.stdout.write(json.dumps(obj, ensure_ascii=False) + "\n")
    sys.stdout.flush()


def log(text):
    say({"kind": "log", "text": text})


def run(cmd, timeout=15):
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
        return r.returncode, (r.stdout or "") + (r.stderr or "")
    except (OSError, subprocess.SubprocessError) as e:
        return 1, str(e)


class Phone:
    def __init__(self):
        self.bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
        self.dev = None          # the phone's KDE Connect id
        self.name = ""
        self.ip = ""
        self.sessions = {}       # key -> Popen (mirror, app:<pkg>, camera, mic)
        self.mic_modules = []
        self.serial = ""
        self.threads = {}        # threadID -> last message
        self.messages = {}       # threadID -> {uID: message}
        self.contacts = {}
        for sig in ("notificationPosted", "notificationRemoved", "allNotificationsRemoved", "refreshed"):
            self.bus.signal_subscribe(KDC, None, sig, None, None, Gio.DBusSignalFlags.NONE, lambda *a: GLib.timeout_add(300, self.push_once), None)
        self.bus.signal_subscribe(KDC, "org.kde.kdeconnect.device.telephony", "callReceived", None, None, Gio.DBusSignalFlags.NONE, self.on_call, None)
        for sig in ("conversationCreated", "conversationUpdated"):
            self.bus.signal_subscribe(KDC, "org.kde.kdeconnect.device.conversations", sig, None, None, Gio.DBusSignalFlags.NONE, self.on_message, None)
        self.bus.signal_subscribe(KDC, "org.kde.kdeconnect.device.conversations", "conversationLoaded", None, None, Gio.DBusSignalFlags.NONE, self.on_loaded, None)
        self.notif_ids = {}      # our call notification id -> action handler
        self.bus.signal_subscribe("org.freedesktop.Notifications", "org.freedesktop.Notifications", "ActionInvoked", "/org/freedesktop/Notifications", None, Gio.DBusSignalFlags.NONE, self.on_action, None)
        GLib.timeout_add_seconds(10, self.push)
        self.push()

    # ---- D-Bus helpers ----
    def call(self, path, iface, method, args=None, rtype=None):
        try:
            v = self.bus.call_sync(KDC, path, iface, method, args, GLib.VariantType(rtype) if rtype else None, Gio.DBusCallFlags.NONE, 5000, None)
            return v.unpack() if v is not None else None
        except GLib.Error:
            return None

    def props(self, path, iface):
        r = self.call(path, "org.freedesktop.DBus.Properties", "GetAll", GLib.Variant("(s)", (iface,)), "(a{sv})")
        return r[0] if r else {}

    def dpath(self, sub=""):
        return f"{ROOT}/devices/{self.dev}" + (("/" + sub) if sub else "")

    # ---- what the phone says ----
    def find_device(self):
        r = self.call(ROOT, "org.kde.kdeconnect.daemon", "devices", GLib.Variant("(bb)", (False, True)), "(as)")
        ids = r[0] if r else []
        best = None
        for i in ids:
            p = self.props(f"{ROOT}/devices/{i}", "org.kde.kdeconnect.device")
            if p.get("type") in ("phone", "tablet") and (best is None or p.get("isReachable")):
                best = (i, p)
        if best:
            self.dev, self.name = best[0], best[1].get("name", "")
        return best[1] if best else None

    def phone_ip(self):
        code, out = run(["kdeconnect-cli", "-l"], 5)
        m = re.search(re.escape(self.dev or "-") + r" on ([\d.]+)", out)
        return m.group(1) if m else ""

    def notifications(self):
        r = self.call(self.dpath("notifications"), "org.kde.kdeconnect.device.notifications", "activeNotifications", None, "(as)")
        out = []
        for nid in (r[0] if r else []):
            p = self.props(self.dpath("notifications/" + nid), "org.kde.kdeconnect.device.notifications.notification")
            out.append({"id": nid, "app": p.get("appName", ""), "title": p.get("title", ""), "text": p.get("text", ""),
                        "replyId": p.get("replyId", ""), "dismissable": bool(p.get("dismissable", True)),
                        "actions": list(p.get("actions", []) or []), "icon": p.get("iconPath", "") if p.get("hasIcon") else ""})
        return out

    def adb_state(self):
        if not shutil.which("adb"):
            return {"installed": False, "connected": False, "serial": ""}
        code, out = run(["adb", "devices"], 5)
        serials = [l.split()[0] for l in out.splitlines()[1:] if l.strip().endswith("device")]
        pick = next((s for s in serials if self.ip and s.startswith(self.ip + ":")), serials[0] if serials else "")
        self.serial = pick
        return {"installed": True, "connected": bool(pick), "serial": pick}

    def cam_device(self):
        base = "/sys/class/video4linux"
        try:
            for d in sorted(os.listdir(base)):
                name = open(os.path.join(base, d, "name")).read().strip()
                if "loopback" in name.lower() or "phone" in name.lower() or "dummy" in name.lower():
                    return "/dev/" + d
        except OSError:
            pass
        return ""

    def push(self):
        dev = self.find_device()
        state = {"kind": "state", "device": None, "notifications": [], "adb": {"installed": bool(shutil.which("adb")), "connected": False, "serial": ""},
                 "sessions": [k for k, p in self.sessions.items() if p.poll() is None], "camDevice": self.cam_device(),
                 "scrcpy": bool(shutil.which("scrcpy"))}
        if dev:
            self.ip = self.ip or self.phone_ip()
            bat = self.props(self.dpath("battery"), "org.kde.kdeconnect.device.battery")
            net = self.props(self.dpath("connectivity_report"), "org.kde.kdeconnect.device.connectivity_report")
            state["device"] = {"id": self.dev, "name": self.name, "reachable": bool(dev.get("isReachable")), "ip": self.ip,
                               "battery": bat.get("charge", -1), "charging": bool(bat.get("isCharging")),
                               "signal": net.get("cellularNetworkStrength", -1), "network": net.get("cellularNetworkType", "")}
            if dev.get("isReachable"):
                state["notifications"] = self.notifications()
        state["adb"] = self.adb_state()
        for k in [k for k, p in self.sessions.items() if p.poll() is not None]:
            self.sessions.pop(k, None)
        say(state)
        return True

    def push_once(self):
        self.push()
        return False

    # ---- calls ----
    def on_call(self, _c, _s, _p, _i, _sig, params):
        event, number, name = params.unpack()
        say({"kind": "call", "event": event, "number": number, "name": name})
        if event == "ringing" and self.adb_state()["connected"]:
            # its own notification with the buttons adb can press (kdeconnectd's has none)
            nid = self.notify(name or number, "Звонок на телефон", [("answer", "Ответить"), ("hangup", "Сбросить")])
            if nid:
                self.notif_ids[nid] = True

    def notify(self, title, body, actions):
        flat = []
        for k, label in actions:
            flat += [k, label]
        try:
            v = self.bus.call_sync("org.freedesktop.Notifications", "/org/freedesktop/Notifications", "org.freedesktop.Notifications", "Notify",
                                   GLib.Variant("(susssasa{sv}i)", ("Телефон", 0, "phone", title, body, flat, {"urgency": GLib.Variant("y", 2)}, 30000)),
                                   GLib.VariantType("(u)"), Gio.DBusCallFlags.NONE, 3000, None)
            return v.unpack()[0]
        except GLib.Error:
            return 0

    def on_action(self, _c, _s, _p, _i, _sig, params):
        nid, key = params.unpack()
        if self.notif_ids.pop(nid, None):
            self.handle({"cmd": key})

    # ---- SMS ----
    def contact_names(self):
        if self.contacts or not self.dev:
            return self.contacts
        d = os.path.expanduser(f"~/.local/share/kpeoplevcard/kdeconnect-{self.dev}")
        try:
            for f in os.listdir(d):
                text = open(os.path.join(d, f), errors="replace").read()
                fn = re.search(r"^FN[^:]*:(.+)$", text, re.M)
                for tel in re.findall(r"^TEL[^:]*:(.+)$", text, re.M):
                    if fn:
                        self.contacts[re.sub(r"[^\d+]", "", tel)[-10:]] = fn.group(1).strip()
        except OSError:
            pass
        return self.contacts

    def who(self, addresses):
        names = self.contact_names()
        out = []
        for a in addresses or []:
            num = a.get("address", "") if isinstance(a, dict) else str(a)
            out.append(names.get(re.sub(r"[^\d+]", "", num)[-10:], num))
        return ", ".join(out)

    def message(self, m):
        return {"thread": m.get("threadID", 0), "uid": m.get("uID", 0), "body": m.get("body", ""), "date": m.get("date", 0),
                "mine": m.get("type", 1) == 2, "who": self.who(m.get("addresses")), "read": bool(m.get("read", 1))}

    def on_message(self, _c, _s, _p, _i, sig, params):
        m = params.unpack()[0]
        if not isinstance(m, dict):
            return
        msg = self.message(m)
        t = msg["thread"]
        self.messages.setdefault(t, {})[msg["uid"]] = msg
        if t not in self.threads or msg["date"] >= self.threads[t]["date"]:
            self.threads[t] = msg
        GLib.timeout_add(250, self.push_threads_once)

    def on_loaded(self, _c, _s, _p, _i, _sig, params):
        tid, _n = params.unpack()
        self.push_thread(tid)

    def push_threads_once(self):
        say({"kind": "threads", "threads": sorted(self.threads.values(), key=lambda m: -m["date"])[:60]})
        return False

    def push_thread(self, tid):
        msgs = sorted(self.messages.get(tid, {}).values(), key=lambda m: m["date"])
        say({"kind": "thread", "id": tid, "messages": msgs[-200:]})

    # ---- adb / scrcpy ----
    def mdns(self, kind):
        code, out = run(["adb", "mdns", "services"], 8)
        hits = re.findall(r"_adb-tls-" + kind + r"\._tcp\.?\s+([\d.]+:\d+)", out)
        return next((h for h in hits if self.ip and h.startswith(self.ip + ":")), hits[0] if hits else "")

    def start(self, key, cmd, env=None):
        old = self.sessions.get(key)
        if old and old.poll() is None:
            return
        try:
            self.sessions[key] = subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE,
                                                  env=dict(os.environ, **(env or {})), start_new_session=True)
        except OSError as e:
            log(str(e))
            return
        GLib.timeout_add(1500, self.check_session, key)
        self.push()

    def check_session(self, key):
        p = self.sessions.get(key)
        if p and p.poll() is not None:
            err = (p.stderr.read() or b"").decode(errors="replace").strip().splitlines()
            log((err[-1] if err else "scrcpy") [:240])
            self.sessions.pop(key, None)
            if key == "mic":
                self.mic_down()
            self.push()
        return False

    def stop(self, key):
        p = self.sessions.pop(key, None)
        if p and p.poll() is None:
            os.killpg(p.pid, signal.SIGTERM)
        if key == "mic":
            self.mic_down()
        self.push()

    def mic_up(self):
        if self.mic_modules:
            return
        for args in (["module-null-sink", f"sink_name={MIC_SINK}", "sink_properties=device.description=Phone-mic-out"],
                     ["module-remap-source", f"master={MIC_SINK}.monitor", "source_name=angelos_phone_mic_src", "source_properties=device.description=Микрофон_телефона"]):
            code, out = run(["pactl", "load-module"] + args, 5)
            if code == 0 and out.strip().isdigit():
                self.mic_modules.append(out.strip())

    def mic_down(self):
        for m in reversed(self.mic_modules):
            run(["pactl", "unload-module", m], 5)
        self.mic_modules = []

    def handle(self, c):
        cmd = c.get("cmd")
        dev_iface = "org.kde.kdeconnect.device"
        s = ["-s", self.serial] if self.serial else []
        if cmd == "refresh":
            self.push()
        elif cmd == "ring" and self.dev:
            self.call(self.dpath("findmyphone"), dev_iface + ".findmyphone", "ring")
        elif cmd == "reply" and self.dev:
            self.call(self.dpath("notifications"), dev_iface + ".notifications", "sendReply", GLib.Variant("(ss)", (c.get("replyId", ""), c.get("text", ""))))
        elif cmd == "action" and self.dev:
            self.call(self.dpath("notifications"), dev_iface + ".notifications", "sendAction", GLib.Variant("(ss)", (c.get("id", ""), c.get("action", ""))))
        elif cmd == "dismiss" and self.dev:
            self.call(self.dpath("notifications/" + c.get("id", "")), dev_iface + ".notifications.notification", "dismiss")
            GLib.timeout_add(400, self.push_once)
        elif cmd == "threads" and self.dev:
            self.call(self.dpath(), dev_iface + ".conversations", "requestAllConversationThreads")
            r = self.call(self.dpath(), dev_iface + ".conversations", "activeConversations", None, "(av)")
            for m in (r[0] if r else []):
                if isinstance(m, dict):
                    msg = self.message(m)
                    self.threads[msg["thread"]] = msg
            self.push_threads_once()
        elif cmd == "thread" and self.dev:
            tid = int(c.get("id", 0))
            self.push_thread(tid)
            self.call(self.dpath(), dev_iface + ".conversations", "requestConversation", GLib.Variant("(xii)", (tid, 0, 50)))
        elif cmd == "send" and self.dev:
            if c.get("thread"):
                self.call(self.dpath(), dev_iface + ".conversations", "replyToConversation", GLib.Variant("(xsav)", (int(c["thread"]), c.get("text", ""), [])))
            elif c.get("to"):
                code, out = run(["kdeconnect-cli", "-d", self.dev, "--send-sms", c.get("text", ""), "--destination", c["to"]])
                if code:
                    log(out.strip()[:200])
        elif cmd == "pair":
            if not self.ip:
                self.ip = self.phone_ip()
            where = c.get("where") or self.mdns("pairing")
            if not where:
                log("Не вижу телефон: на телефоне открой «Отладка по Wi-Fi» → «Подключить с кодом»")
                return
            code, out = run(["adb", "pair", where, c.get("code", "")], 20)
            log(out.strip().splitlines()[-1][:200] if out.strip() else "adb pair")
            if code == 0:
                self.handle({"cmd": "connect"})
        elif cmd == "connect":
            where = c.get("where") or self.mdns("connect")
            if not where:
                log("Не вижу телефон: включи «Отладка по Wi-Fi» на телефоне")
                return
            code, out = run(["adb", "connect", where], 15)
            log(out.strip()[:200])
            self.push()
        elif cmd in ("answer", "hangup") and self.serial:
            run(["adb"] + s + ["shell", "input", "keyevent", "KEYCODE_CALL" if cmd == "answer" else "KEYCODE_ENDCALL"], 8)
        elif cmd == "apps" and self.serial:
            code, out = run(["scrcpy"] + s + ["--list-apps"], 30)
            apps = []
            for line in out.splitlines():
                m = re.match(r"\s*([*-])\s+(.+?)\s{2,}([\w.]+)\s*$", line)
                if m:
                    apps.append({"name": m.group(2), "package": m.group(3), "system": m.group(1) == "*"})
            say({"kind": "apps", "apps": sorted(apps, key=lambda a: (a["system"], a["name"].lower()))})
        elif cmd == "mirror" and self.serial:
            self.start("mirror", ["scrcpy"] + s + ["--window-title=" + (self.name or "Телефон"), "--stay-awake", "--no-audio"])
        elif cmd == "app" and self.serial and c.get("package"):
            self.start("app:" + c["package"], ["scrcpy"] + s + ["--new-display", "--start-app=" + c["package"], "--no-vd-system-decorations",
                                                                  "--window-title=" + c.get("name", c["package"]), "--no-audio"])
        elif cmd == "camera" and self.serial:
            dev = self.cam_device()
            if not dev:
                log("Нет виртуальной камеры (v4l2loopback): нажми «Настроить камеру»")
                return
            self.start("camera", ["scrcpy"] + s + ["--video-source=camera", "--camera-facing=" + c.get("facing", "front"), "--camera-size=1280x720",
                                                     "--no-audio", "--no-playback", "--v4l2-sink=" + dev])
        elif cmd == "mic" and self.serial:
            self.mic_up()
            self.start("mic", ["scrcpy"] + s + ["--no-video", "--audio-source=mic", "--no-window"],
                       {"SDL_AUDIODRIVER": "pulseaudio", "PULSE_SINK": MIC_SINK})
        elif cmd == "stop":
            self.stop(c.get("key", ""))


def main():
    try:   # go away together with the shell, even on its SIGKILL
        import ctypes
        ctypes.CDLL(None).prctl(1, signal.SIGTERM)
    except (OSError, AttributeError):
        pass
    phone = Phone()

    def bye(*_):
        for k in list(phone.sessions):
            phone.stop(k)
        phone.mic_down()
        sys.exit(0)
    signal.signal(signal.SIGTERM, bye)

    def on_stdin(*_):
        line = sys.stdin.readline()
        if not line:
            bye()
        try:
            phone.handle(json.loads(line))
        except (ValueError, TypeError, KeyError) as e:
            log(str(e))
        return True
    GLib.io_add_watch(sys.stdin.fileno(), GLib.IO_IN | GLib.IO_HUP, on_stdin)
    GLib.MainLoop().run()


if __name__ == "__main__":
    main()
