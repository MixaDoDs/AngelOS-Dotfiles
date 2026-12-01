#!/usr/bin/env python3
"""angelOS's own password questions (services/AskPass, modules/polkit/AskPassDialog) instead of
other programs' dialogs:

  the keyring  gnome-keyring asks through org.gnome.keyring.SystemPrompter (gcr-prompter's
               place): this owns the name while the shell runs (gcr-prompter allows the
               replacement, and takes over again when this is gone) and speaks its D-Bus protocol,
               org.gnome.keyring.internal.Prompter; the secret goes back through Gcr's secret
               exchange (encrypted to the caller), never in plain text over the bus
  GPG / SSH    bin/angelos-pinentry and bin/angelos-askpass ask over a socket,
               $XDG_RUNTIME_DIR/angelos/askpass.sock (0600)

With the shell: a line of JSON out for each question
    {"id", "kind": "password" | "confirm" | "message", "source": "keyring" | "gpg" | "ssh",
     "title", "message", "description", "warning", "choice", "newPassword", "ok", "cancel"}
and {"id", "kind": "close"} when the asker gives up; a line in for each answer
    {"id", "ok": bool, "secret": "...", "choice": bool}.
Secrets are never written anywhere but back to the asker.
"""
import json
import os
import socket
import sys

import gi

gi.require_version("Gcr", "4")
from gi.repository import Gcr, Gio, GLib  # noqa: E402

PROMPTER_XML = """<node><interface name="org.gnome.keyring.internal.Prompter">
<method name="BeginPrompting"><arg type="o" name="callback" direction="in"/></method>
<method name="PerformPrompt"><arg type="o" name="callback" direction="in"/>
  <arg type="s" name="type" direction="in"/><arg type="a{sv}" name="properties" direction="in"/>
  <arg type="s" name="exchange" direction="in"/></method>
<method name="StopPrompting"><arg type="o" name="callback" direction="in"/></method>
</interface></node>"""
CALLBACK = "org.gnome.keyring.internal.Prompter.Callback"
BUS_NAME = "org.gnome.keyring.SystemPrompter"
OBJECT = "/org/gnome/keyring/Prompter"

asks = {}        # id -> callable(answer dict | None)
counter = [0]


def say(obj):
    sys.stdout.write(json.dumps(obj, ensure_ascii=False) + "\n")
    sys.stdout.flush()


def ask(question, answered):
    counter[0] += 1
    qid = counter[0]
    asks[qid] = answered
    question["id"] = qid
    say(question)
    return qid


def withdraw(qid):
    if asks.pop(qid, None) is not None:
        say({"id": qid, "kind": "close"})


# ---- the keyring: gcr's prompter protocol ----
class Keyring:
    def __init__(self):
        self.active = {}   # (sender, callback path) -> {"exchange", "ask"}
        self.node = Gio.DBusNodeInfo.new_for_xml(PROMPTER_XML)

    def own(self):
        Gio.bus_own_name(Gio.BusType.SESSION, BUS_NAME,
                         Gio.BusNameOwnerFlags.ALLOW_REPLACEMENT | Gio.BusNameOwnerFlags.REPLACE,
                         self.on_bus, None, None)

    def on_bus(self, conn, _name):
        conn.register_object(OBJECT, self.node.interfaces[0], self.method, None, None)

    def ready(self, conn, sender, path, reply, props, secret=None):
        state = self.active.get((sender, path))
        if not state:
            return
        ex = state["exchange"]
        exchange = ex.send(secret, -1) if secret is not None else ex.begin()
        # gcr reads each property as a variant in the variant
        wrapped = {k: GLib.Variant("v", v) for k, v in props.items()}
        conn.call(sender, path, CALLBACK, "PromptReady",
                  GLib.Variant("(sa{sv}s)", (reply, wrapped, exchange)),
                  None, Gio.DBusCallFlags.NONE, -1, None, None)

    def method(self, conn, sender, _obj, _iface, name, params, inv):
        args = params.unpack()
        key = (sender, args[0])
        if name == "BeginPrompting":
            self.active[key] = {"exchange": Gcr.SecretExchange.new(None), "ask": None}
            inv.return_value(None)
            self.ready(conn, sender, args[0], "", {})
        elif name == "PerformPrompt":
            _path, kind, props, exchange = args
            state = self.active.get(key)
            if not state or not state["exchange"].receive(exchange):
                inv.return_dbus_error("org.gnome.keyring.Prompter.Failed", "the exchange is not valid")
                return
            inv.return_value(None)
            question = {
                "kind": "password" if kind == "password" else "confirm",
                "source": "keyring",
                "title": props.get("title", ""),
                "message": props.get("message", ""),
                "description": props.get("description", ""),
                "warning": props.get("warning", ""),
                "choice": props.get("choice-label", ""),
                "choiceChosen": bool(props.get("choice-chosen", False)),
                "newPassword": bool(props.get("password-new", False)),
                "ok": props.get("continue-label", ""),
                "cancel": props.get("cancel-label", ""),
            }

            def answered(a, conn=conn, sender=sender, path=args[0], kind=kind):
                if (sender, path) in self.active:
                    self.active[(sender, path)]["ask"] = None
                ok = bool(a and a.get("ok"))
                props = {"choice-chosen": GLib.Variant("b", bool(a and a.get("choice")))}
                if kind == "password":
                    props["password-strength"] = GLib.Variant("i", 1 if ok and a.get("secret") else 0)
                self.ready(conn, sender, path, "yes" if ok else "no", props,
                           a.get("secret", "") if ok and kind == "password" else None)
            state["ask"] = ask(question, answered)
        elif name == "StopPrompting":
            state = self.active.pop(key, None)
            inv.return_value(None)
            if state and state["ask"]:
                withdraw(state["ask"])
            conn.call(sender, args[0], CALLBACK, "PromptDone", None, None,
                      Gio.DBusCallFlags.NONE, -1, None, None)


# ---- GPG / SSH: one question a connection, a line of JSON each way ----
class Socket:
    def __init__(self, path):
        self.path = path
        os.makedirs(os.path.dirname(path), exist_ok=True)
        try:
            os.unlink(path)
        except FileNotFoundError:
            pass
        old = os.umask(0o177)
        self.sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.sock.bind(path)
        os.umask(old)
        self.sock.listen(4)
        GLib.io_add_watch(self.sock.fileno(), GLib.IO_IN, self.accept)

    def accept(self, *_):
        client, _ = self.sock.accept()
        client.settimeout(2)
        data = b""
        try:
            while not data.endswith(b"\n") and len(data) < 65536:
                chunk = client.recv(4096)
                if not chunk:
                    break
                data += chunk
            q = json.loads(data.decode()) if data.strip() else None
        except (OSError, ValueError):
            q = None
        if not isinstance(q, dict):   # a look whether we are here (angelos-pinentry), or junk
            client.close()
            return True
        question = {k: q.get(k, "") for k in ("kind", "source", "title", "message", "description", "warning", "ok", "cancel")}
        question["kind"] = question["kind"] if question["kind"] in ("password", "confirm", "message") else "password"
        question["newPassword"] = bool(q.get("newPassword"))
        question["choice"] = ""
        watch = [0]

        def answered(a, client=client):
            if watch[0]:
                GLib.source_remove(watch[0])
                watch[0] = 0
            try:
                client.sendall((json.dumps({"ok": bool(a and a.get("ok")), "secret": (a or {}).get("secret", "")}) + "\n").encode())
            except OSError:
                pass
            client.close()
        qid = ask(question, answered)

        # the asker gone (gpg-agent's timeout, Ctrl+C): the dialog goes too
        def hung_up(*_):
            watch[0] = 0
            withdraw(qid)
            client.close()
            return False
        watch[0] = GLib.io_add_watch(client.fileno(), GLib.IO_HUP | GLib.IO_ERR, hung_up)
        return True


def on_stdin(*_):
    line = sys.stdin.readline()
    if not line:
        GLib.idle_add(lambda: sys.exit(0))
        return False
    try:
        a = json.loads(line)
        answered = asks.pop(int(a.get("id", 0)), None)
        if answered:
            answered(a)
    except (ValueError, TypeError):
        pass
    return True


def gpg_conf(on):
    """Our pinentry in ~/.gnupg/gpg-agent.conf (on), or ours taken out (off); a pinentry the user
    picked by hand is never touched."""
    import re
    import subprocess
    home = os.environ.get("GNUPGHOME") or os.path.expanduser("~/.gnupg")
    conf = os.path.join(home, "gpg-agent.conf")
    ours = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "bin", "angelos-pinentry")
    try:
        lines = open(conf).read().splitlines()
    except FileNotFoundError:
        lines = []
    picked = [l for l in lines if re.match(r"\s*pinentry-program\s", l)]
    if on:
        if picked:
            return
        os.makedirs(home, mode=0o700, exist_ok=True)
        lines += ["# angelOS: its own password window (Settings → Account → Password windows; services/AskPass)", "pinentry-program " + ours]
    else:
        keep = [l for l in lines if not (re.match(r"\s*pinentry-program\s", l) and l.strip().endswith("angelos-pinentry")) and "angelOS: its own password window" not in l]
        if keep == lines:
            return
        lines = keep
    with open(conf + ".part", "w") as f:
        f.write("\n".join(lines) + ("\n" if lines else ""))
    os.replace(conf + ".part", conf)
    subprocess.run(["gpgconf", "--reload", "gpg-agent"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)


def main():
    if sys.argv[1:2] == ["gpg-conf"]:
        gpg_conf(sys.argv[2:3] == ["on"])
        return
    try:   # go away together with the shell, even on its SIGKILL
        import ctypes
        import signal
        ctypes.CDLL(None).prctl(1, signal.SIGTERM)
    except (OSError, AttributeError):
        pass
    run = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "angelos")
    Socket(os.path.join(run, "askpass.sock"))
    if "--no-keyring" not in sys.argv:
        Keyring().own()
    GLib.io_add_watch(sys.stdin.fileno(), GLib.IO_IN | GLib.IO_HUP, on_stdin)
    say({"kind": "ready"})
    GLib.MainLoop().run()


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        pass
