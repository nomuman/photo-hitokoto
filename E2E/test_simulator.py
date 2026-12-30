import fcntl
import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import call, patch

import simulator
import simulator_status as status
import verify


def device(state="Shutdown", udid="A"):
    return {"udid": udid, "name": "Test", "isAvailable": True, "state": state}


class SimulatorTests(unittest.TestCase):
    def setUp(self):
        home = tempfile.TemporaryDirectory()
        self.addCleanup(home.cleanup)
        self.home = Path(home.name)
        for mock in (patch.object(Path, "home", return_value=self.home),
                     patch.object(simulator.time, "sleep"), patch.object(simulator, "devices"),
                     patch.object(subprocess, "run")):
            mock.start()
            self.addCleanup(mock.stop)

    def test_waits_for_existing_device_including_same_target(self):
        simulator.devices.side_effect = [
            [device(), device("Booted", "B")], [device("Booting")], [device("Booted")],
            [device("Shutting Down")], [device()], [device("Booted")],
        ]
        with simulator.simulator("A") as udid:
            self.assertEqual(udid, "A")
            self.assertEqual(simulator.time.sleep.call_count, 4)
        self.assertEqual(subprocess.run.call_args_list, [
            call(["xcrun", "simctl", step, "A"], check=True) for step in ("boot", "bootstatus", "shutdown")
        ])

    def test_exclusive_until_failure_and_released_afterwards(self):
        simulator.devices.side_effect = [[device()], [device("Booted")]]
        path = self.home / "Library/Application Support/SimulatorLock/session.lock"
        with self.assertRaises(KeyboardInterrupt):
            with simulator.simulator("Test"):
                with path.open("a") as other:
                    with self.assertRaises(BlockingIOError):
                        fcntl.flock(other, fcntl.LOCK_EX | fcntl.LOCK_NB)
                raise KeyboardInterrupt
        subprocess.run.assert_called_with(["xcrun", "simctl", "shutdown", "A"], check=True)
        with path.open("a") as other:
            fcntl.flock(other, fcntl.LOCK_EX | fcntl.LOCK_NB)

    def test_failed_boot_does_not_stop_another_session(self):
        simulator.devices.return_value = [device()]
        subprocess.run.side_effect = subprocess.CalledProcessError(1, "boot")
        with self.assertRaises(subprocess.CalledProcessError):
            with simulator.simulator("A"):
                self.fail()
        subprocess.run.assert_called_once_with(["xcrun", "simctl", "boot", "A"], check=True)

    def test_duplicate_device_names_are_rejected(self):
        simulator.devices.return_value = [device(), device(udid="B")]
        with self.assertRaises(SystemExit):
            with simulator.simulator("Test"):
                self.fail()
        subprocess.run.assert_not_called()

    def test_status_tracks_phase_and_cleans_up(self):
        directory = simulator.lock_directory()
        directory.mkdir(parents=True)
        path = directory / f"{os.getpid()}.json"
        with patch.dict(os.environ, CODEX_THREAD_ID="sample"):
            with simulator.session_status(directory, "Phone") as update:
                self.assertEqual(json.loads(path.read_text())["phase"], "queued")
                update("running")
                row = json.loads(path.read_text())
                self.assertEqual((row["phase"], row["thread"], row["target"]), ("running", "sample", "Phone"))
                self.assertEqual(path.stat().st_mode & 0o077, 0)
        self.assertFalse(path.exists())

    def test_status_ignores_dead_processes_and_handles_missing_record(self):
        (self.home / "session.lock").touch()
        (self.home / "1.json").write_text('{"phase": "running"}')
        subprocess.run.return_value = subprocess.CompletedProcess([], 0, "2\n", "")
        rows = status.participants(self.home, [])
        self.assertEqual([(r["pid"], r["phase"]) for r in rows], [("2", "unknown")])

    def test_status_shows_usage_and_wait_time_in_request_order(self):
        rows = [dict(pid="1", phase="running", target="A", thread="one", since=0, changed=60),
                dict(pid="2", phase="queued", target="B", thread="two", since=40),
                dict(pid="3", phase="waiting", target="C", thread="three", since=20)]
        text = status.render(rows, [device("Booted")], {"one": "Example\nTitle"}, 70)
        self.assertIn("使用中  1件", text)
        self.assertIn("待機中  2件", text)
        self.assertIn("Example Title", text)
        self.assertIn("00:00:10  Test", text)
        self.assertIn("端末の停止待ち  00:00:50", text)
        self.assertLess(text.index("three"), text.index("two"))
        self.assertIn("使用者を特定できません", status.render([], [device("Booted")], {}, 70))

    def test_only_ios_checks_acquire_the_lock(self):
        with patch.dict(os.environ, HITOKOTO_SIMULATOR="Hitokoto-Preview-E2E", HITOKOTO_BASE="http://127.0.0.1:8797"):
            with patch.object(verify, "simulator") as acquire:
                with verify.test_device({"web"}) as udid:
                    self.assertIsNone(udid)
                acquire.assert_not_called()
                for key in ("ios", "xcui", *verify.NATIVE):
                    verify.test_device({key})
                    acquire.assert_called_once_with("Hitokoto-Preview-E2E")
                    acquire.reset_mock()


if __name__ == "__main__":
    unittest.main()
