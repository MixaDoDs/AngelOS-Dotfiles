"""Focused startup/recovery tests; no systemd service or desktop is touched."""
import importlib.util
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

spec = importlib.util.spec_from_file_location(
    "qs_recovery", Path(__file__).resolve().parents[2] / "scripts/qs-recovery.py"
)
recovery = importlib.util.module_from_spec(spec)
spec.loader.exec_module(recovery)


class RecoveryTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.source = self.root / "source"
        self.source.mkdir()
        (self.source / "shell.qml").write_text("ShellRoot {}")
        self.rec = recovery.Recovery(self.source, self.root / "run", self.root / "state")
        self.rec.begin("good")
        self.rec.ready("good")

    def record_failure(self, invocation, result="exit-code", status="255", journal=""):
        self.rec.record(invocation, result, status, lambda: journal)

    def test_wayland_shutdown_is_not_a_crash_but_real_crashes_remain(self):
        missing = self.root / "wayland-gone"
        journal = "Error reading events from display: Broken pipe"
        self.rec.begin("logout")
        self.rec.record("logout", "exit-code", "1", lambda: journal, missing)
        self.assertFalse(self.rec.last())
        self.assertFalse(self.rec.episode())
        self.rec.begin("genuine")
        self.rec.record("genuine", "core-dump", "11", lambda: journal, missing)
        self.assertEqual(self.rec.last()["reason"], "signal")
        self.rec.retry()
        self.rec.begin("display-still-present")
        display = self.root / "display"
        display.touch()
        self.rec.record("display-still-present", "exit-code", "1", lambda: journal, display)
        self.assertEqual(self.rec.last()["reason"], "exit")
        self.rec.retry()
        self.rec.begin("qml-error")
        self.rec.record("qml-error", "exit-code", "1", lambda: "Failed to load configuration\n" + journal, missing)
        self.assertEqual(self.rec.last()["reason"], "qml")

    def test_select_known_good_after_two_failures_and_keep_live_files(self):
        (self.source / "shell.qml").write_text("broken")
        self.assertEqual(self.rec.begin("bad1"), self.source)
        self.record_failure("bad1")
        self.assertEqual(self.rec.begin("bad2"), self.source)
        self.record_failure("bad2")
        fallback = self.rec.begin("fallback")
        self.assertNotEqual(fallback, self.source)
        self.assertEqual((fallback / "shell.qml").read_text(), "ShellRoot {}")
        self.assertEqual((self.source / "shell.qml").read_text(), "broken")
        self.rec.ready("fallback")
        self.assertEqual(self.rec.last()["action"], "fallback-ready")
        self.rec.retry()
        self.assertEqual(self.rec.begin("manual"), self.source)

    def test_failed_fallback_does_not_repeat(self):
        for invocation in ("bad1", "bad2", "fallback"):
            self.rec.begin(invocation)
            self.record_failure(invocation)
        self.assertEqual(self.rec.begin("bad3"), self.source)

    def test_does_not_promote_files_changed_after_launch(self):
        self.rec.begin("editing")
        (self.source / "shell.qml").write_text("unsaved candidate")
        self.rec.ready("editing")
        self.assertEqual((self.rec.snapshot()[0] / "shell.qml").read_text(), "ShellRoot {}")

    def test_late_ready_does_not_promote_a_failed_start(self):
        (self.source / "shell.qml").write_text("crashes during startup")
        self.rec.begin("failed")
        self.record_failure("failed", "core-dump", "SEGV")
        self.rec.ready("failed")
        self.assertEqual(self.rec.last()["action"], "retry")
        self.assertEqual((self.rec.snapshot()[0] / "shell.qml").read_text(), "ShellRoot {}")

    def test_qml_diagnostic_keeps_only_the_source_location(self):
        self.rec.begin("bad")
        self.record_failure("bad", journal=(
            'Failed to load configuration\n'
            '  caused by @shell.qml[92:5]: Type Example unavailable\n'
            '  caused by @modules/Example.qml[17:4]: Cannot assign private content\n'
        ))
        self.assertEqual(self.rec.last()["reason"], "qml")
        self.assertEqual(self.rec.last()["detail"], "Example.qml:17")

    def test_guard_marker_belongs_to_the_same_abort(self):
        self.rec.begin("hang")
        self.rec.hang("hang")
        self.record_failure("hang", "core-dump", "ABRT")
        self.assertEqual(self.rec.last()["reason"], "hung")
        self.rec.begin("fault")
        self.record_failure("fault", "core-dump", "SEGV")
        self.assertEqual(self.rec.last()["reason"], "signal")

    def test_expired_incident_and_clean_exit_do_not_trigger_fallback(self):
        self.rec.begin("bad1")
        self.record_failure("bad1")
        self.rec.begin("bad2")
        self.record_failure("bad2")
        with patch.object(recovery.time, "time", return_value=recovery.time.time() + 180):
            self.assertEqual(self.rec.begin("fresh"), self.source)
        self.record_failure("fresh", "success", "0")
        self.assertEqual(self.rec.last()["attempts"], 2)


if __name__ == "__main__":
    unittest.main()
