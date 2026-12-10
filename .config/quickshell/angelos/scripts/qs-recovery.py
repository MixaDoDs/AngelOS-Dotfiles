#!/usr/bin/env python3
"""Track shell starts and start a verified code snapshot after repeated failures."""
import fcntl
import hashlib
import json
import os
import re
import secrets
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from contextlib import contextmanager
from pathlib import Path

STABLE_SECONDS = 30
FAILURE_WINDOW = 120
SKIP = {".git", "__pycache__", "graphify-out", "tests", "docs"}


def excluded(name):
    return name in SKIP or ".bak" in name or name.endswith((".orig", ".swp", "~"))


def read(path):
    try:
        return json.loads(path.read_text())
    except (OSError, ValueError):
        return {}


def write(path, value):
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as out:
        temporary = Path(out.name)
        try:
            json.dump(value, out, ensure_ascii=False)
            out.close()
            temporary.replace(path)
        finally:
            temporary.unlink(missing_ok=True)


def signature(source):
    digest = hashlib.sha256()
    for path, dirs, files in os.walk(source):
        dirs[:] = sorted(name for name in dirs if not excluded(name))
        for name in sorted(dirs + [name for name in files if not excluded(name)]):
            entry = Path(path) / name
            stat = entry.lstat()
            fields = (str(entry.relative_to(source)), stat.st_mode, stat.st_size, stat.st_mtime_ns)
            if entry.is_symlink():
                fields += (os.readlink(entry),)
            digest.update(repr(fields).encode())
    return digest.hexdigest()


def diagnose(result, status, journal, hung):
    if hung and status in {"ABRT", "6", "SIGABRT"}:
        return "hung", ""
    if result == "oom-kill":
        return "memory", ""
    if re.search(r"error while loading shared libraries|symbol lookup error|Cannot mix incompatible Qt", journal):
        return "libraries", ""
    if re.search(r"Failed to create wl_display|could not connect to display|Failed to connect to Wayland", journal, re.I):
        return "wayland", ""
    if "Failed to load configuration" in journal:
        matches = re.findall(
            r"caused by @((?:config/|services/|modules/|widgets/)?[\w/.-]+\.qml)\[(\d+):\d+\]",
            journal.rsplit("Failed to load configuration", 1)[1],
        )
        if matches:
            file, line = matches[-1]
            # The public splash can appear on a stream. Show a QML basename and line only.
            return "qml", f"{Path(file).name}:{line}"
        return "qml", ""
    if result in {"signal", "core-dump"}:
        try:
            sig = signal.Signals(int(status)).name
        except ValueError:
            sig = f"SIG{status}" if re.fullmatch(r"[A-Z0-9]{2,8}", status) else ""
        return "signal", sig
    if result == "timeout":
        return "timeout", ""
    return "exit", status if status.isdecimal() else ""


class Recovery:
    def __init__(self, source, runtime, state):
        self.source = source
        self.runtime = runtime
        self.state = state

    def last(self):
        return read(self.state / "last-incident.json")

    def snapshot(self):
        info = read(self.state / "known-good.json")
        name = info.get("directory", "")
        if re.fullmatch(r"snapshot-[a-z0-9_]+", name):
            path = self.state / name
            if (path / "shell.qml").is_file():
                return path, info.get("signature")
        return None, None

    def episode(self):
        failure = read(self.runtime / "episode.json")
        if time.time() - failure.get("time", 0) <= FAILURE_WINDOW:
            return failure
        return {}

    def next_source(self):
        failure = self.episode()
        if failure.get("attempts", 0) >= 2 and not failure.get("fallback_failed"):
            snapshot, _ = self.snapshot()
            if snapshot:
                return snapshot
        return self.source

    def retry(self):
        (self.runtime / "episode.json").unlink(missing_ok=True)

    def start_info(self, invocation):
        info = read(self.runtime / "start.json")
        return info if invocation and info.get("invocation") == invocation else {}

    def begin(self, invocation):
        selected = self.next_source()
        if invocation:
            write(self.runtime / "start.json", {
                "invocation": invocation,
                "fallback": selected != self.source,
                "signature": signature(self.source) if selected == self.source else "",
            })
            if selected != self.source:
                incident = self.episode()
                incident["action"] = "fallback-starting"
                write(self.state / "last-incident.json", incident)
        return selected

    def hang(self, invocation):
        if self.start_info(invocation):
            write(self.runtime / "hang.json", {"invocation": invocation})

    @contextmanager
    def lock_attempt(self):
        self.runtime.mkdir(mode=0o700, parents=True, exist_ok=True)
        with (self.runtime / "attempt.lock").open("a") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            yield

    def record(self, invocation, result, status, get_journal, display_path=None):
        with self.lock_attempt():
            info = self.start_info(invocation)
            if not info:
                return
            (self.runtime / "start.json").unlink(missing_ok=True)
            if result == "success":
                return
            hung = read(self.runtime / "hang.json").get("invocation") == invocation
            log = get_journal()
            reason, detail = diagnose(result, status, log, hung)
            if (reason == "exit" and result == "exit-code" and status == "1" and display_path is not None
                    and not display_path.exists() and "Error reading events from display: Broken pipe" in log):
                return
            previous = self.episode()
            fallback_failed = info["fallback"] or previous.get("fallback_failed", False)
            incident = {
                "time": time.time(),
                "invocation": invocation,
                "attempts": previous.get("attempts", 0) + 1,
                "reason": reason,
                "detail": detail,
                "fallback_failed": fallback_failed,
                "action": "fallback-failed" if fallback_failed else "retry",
            }
            write(self.runtime / "episode.json", incident)
            write(self.state / "last-incident.json", incident)

    def ready(self, invocation):
        with self.lock_attempt():
            info = self.start_info(invocation)
            if not info:
                return
            if not info["fallback"]:
                self.remember(invocation, info["signature"])
            if not self.start_info(invocation):
                return
            incident = self.episode()
            if incident:
                incident["action"] = "fallback-ready" if info["fallback"] else "ready"
                write(self.state / "last-incident.json", incident)
                if not info["fallback"]:
                    self.retry()

    def remember(self, invocation, expected):
        old, saved = self.snapshot()
        if expected == saved or signature(self.source) != expected:
            return
        self.state.mkdir(mode=0o700, parents=True, exist_ok=True)
        target = Path(tempfile.mkdtemp(dir=self.state, prefix="snapshot-"))
        published = False
        try:
            shutil.copytree(
                self.source, target, dirs_exist_ok=True, symlinks=True,
                ignore=lambda _path, names: [name for name in names if excluded(name)],
            )
            if signature(self.source) != expected or not self.start_info(invocation):
                return
            write(self.state / "known-good.json", {"directory": target.name, "signature": expected})
            published = True
        finally:
            if not published:
                shutil.rmtree(target)
        if old is not None:
            shutil.rmtree(old)

    def language(self):
        config = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
        language = os.environ.get("ANGELOS_LANG") or read(config / "angelos/settings.json").get(
            "appearance", {}
        ).get("language")
        if language in {"ru", "en"}:
            return language
        locale = os.environ.get("LC_ALL") or os.environ.get("LC_MESSAGES") or os.environ.get("LANG", "")
        return "ru" if locale.startswith("ru") else "en"

    def message(self, refresh=False):
        lang = 0 if self.language() == "ru" else 1
        incident = self.episode()
        if incident:
            label = reason_text(incident, lang)
            if self.next_source() != self.source:
                action = ("Запускаю рабочую копию", "Starting the last working copy")[lang]
                ready = ("Рабочая копия запущена", "The last working copy started")[lang]
            else:
                action = ("Пробую запустить снова", "Trying to start again")[lang]
                ready = ("Оболочка снова работает", "The shell is running again")[lang]
            payload = {"label": label, "detail": action, "readyDetail": ready, "recovery": True}
        elif refresh:
            return
        else:
            lines = []
            for name in ("lines-lore.json", "lines-work.json"):
                data = read(self.source / "extras/boot-cover" / name)
                if isinstance(data, list):
                    lines.extend(data)
            previous = read(self.runtime / "cover-message.json").get("label")
            labels = [line[lang] for line in lines if line[lang] != previous]
            payload = {
                "label": secrets.choice(labels) if labels else ("angelOS запускается…", "angelOS is starting…")[lang],
                "recovery": False,
            }
        write(self.runtime / "cover-message.json", payload)

    def status(self):
        lang = 0 if self.language() == "ru" else 1
        incident = self.last()
        if not incident:
            print(("Сбоев оболочки пока не записано.", "No shell failures recorded.")[lang])
            return
        when = time.strftime("%Y-%m-%d %H:%M:%S", time.localtime(incident["time"]))
        print(f"{when}  {reason_text(incident, lang)}")
        states = {
            "retry": ("Повторный запуск текущей версии.", "Retrying the current version."),
            "ready": ("Текущая версия снова работает.", "The current version is running again."),
            "fallback-starting": ("Запускается рабочая копия оболочки.", "Starting the last working shell copy."),
            "fallback-ready": ("Запустилась рабочая копия оболочки.", "The last working shell copy started."),
            "fallback-failed": ("Рабочая копия тоже не запустилась.", "The last working copy also failed."),
        }
        print(states[incident["action"]][lang])
        print(("Подробности: angelos recovery --log", "Details: angelos recovery --log")[lang])


def reason_text(incident, lang):
    labels = {
        "hung": ("Оболочка перестала отвечать", "The shell stopped responding"),
        "memory": ("Оболочке не хватило памяти", "The shell ran out of memory"),
        "libraries": ("Quickshell не загрузил библиотеки", "Quickshell could not load its libraries"),
        "wayland": ("Quickshell не подключился к Wayland", "Quickshell could not connect to Wayland"),
        "qml": ("Ошибка загрузки QML", "QML failed to load"),
        "signal": ("Quickshell завершился аварийно", "Quickshell crashed"),
        "timeout": ("Истекло время запуска оболочки", "The shell start timed out"),
        "exit": ("Оболочка завершилась с ошибкой", "The shell exited with an error"),
    }
    text = labels[incident["reason"]][lang]
    detail = incident.get("detail", "")
    return f"{text} ({detail})" if detail else text


def journal(invocation, unit):
    if not re.fullmatch(r"[a-f0-9]{32}", invocation):
        return ""
    try:
        return subprocess.run(
            ["journalctl", "--user", "-u", unit, f"_SYSTEMD_INVOCATION_ID={invocation}", "-n", "160", "-o", "cat", "--no-pager"],
            capture_output=True, text=True, errors="replace", timeout=3,
        ).stdout
    except (OSError, subprocess.SubprocessError):
        return ""


def main():
    source = Path(__file__).resolve().parents[1]
    runtime = Path(os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}")) / "angelos"
    state = Path(os.environ.get("XDG_STATE_HOME", Path.home() / ".local/state")) / "angelos/qs-recovery"
    rec = Recovery(source, runtime / "qs-recovery", state)
    invocation = os.environ.get("INVOCATION_ID", "")
    unit = os.environ.get("ANGELOS_UNIT", "angelos.service")
    command, *args = sys.argv[1:]
    if command == "begin":
        selected = rec.begin(invocation)
        if selected != source:
            print(selected)
    elif command == "message":
        rec.message(bool(args))
    elif command == "record":
        result, status = args
        if invocation:
            display = os.environ.get("WAYLAND_DISPLAY", "")
            display_path = Path(display) if display.startswith("/") else Path(os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}")) / display if display else None
            rec.record(invocation, result, status, lambda: journal(invocation, unit), display_path)
    elif command == "hang":
        rec.hang(invocation)
    elif command == "ready":
        pid, qs = args
        time.sleep(STABLE_SECONDS)
        if rec.start_info(invocation) and (runtime / "cover-ready").is_file():
            probe = subprocess.run(
                [qs, "ipc", "--pid", pid, "show"], stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL, timeout=3,
            )
            if probe.returncode == 0:
                rec.ready(invocation)
    elif command == "retry":
        rec.retry()
    elif command == "status":
        rec.status()
    elif command == "log":
        print(journal(rec.last().get("invocation", ""), unit), end="")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        print(f"angelOS Recovery: {error}", file=sys.stderr)
        sys.exit(1)
