"""Tests for the record local-compute.ps1 keeps of a waiting job. Windows only: the script holds Windows mutexes."""

import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
import unittest
import uuid
from pathlib import Path

TOOLS = Path(__file__).parent
POWERSHELL = shutil.which("powershell") or shutil.which("pwsh")


@unittest.skipUnless(os.name == "nt" and POWERSHELL, "needs Windows PowerShell")
class LocalComputeWaitingTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(ignore_cleanup_errors=True)
        self.addCleanup(temp.cleanup)
        self.temp = Path(temp.name)
        tools = self.temp / "tools"
        tools.mkdir()
        # Mutexes of its own, so the test never takes a slot from a real job on this PC.
        script = (TOOLS / "local-compute.ps1").read_text(encoding="utf-8")
        own = script.replace("PlanetColonySurvivorLocalCompute", f"LocalComputeTest{uuid.uuid4().hex}")
        (tools / "local-compute.ps1").write_text(own, encoding="utf-8")
        shutil.copy(TOOLS / "lane-slots.ps1", tools)
        (tools / "seed-godot-cache.ps1").write_text("", encoding="utf-8")
        self.state = self.temp / "planet-colony-survivor"
        self.release = self.temp / "release"
        self.hold = self.temp / "hold.py"
        self.hold.write_text("import os, sys, time\nwhile not os.path.exists(sys.argv[1]): time.sleep(0.1)\n",
                             encoding="utf-8")

    def job(self, label):
        process = subprocess.Popen(
            [POWERSHELL, "-NoProfile", "-ExecutionPolicy", "Bypass", "-File",
             str(self.temp / "tools" / "local-compute.ps1"), "-Label", label, "-Lane", "soak", "-Exe", sys.executable,
             "-ArgList", f'"{self.hold}" "{self.release}"'],
            cwd=self.temp, env={**os.environ, "LOCALAPPDATA": str(self.temp)},
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.addCleanup(process.kill)
        return process

    def wait_for(self, found, what):
        deadline = time.monotonic() + 60
        while time.monotonic() < deadline:
            value = found()
            if value:
                return value
            time.sleep(0.2)
        self.fail(f"timed out waiting for {what}")

    def test_a_waiting_job_is_recorded_until_it_starts(self):
        first = self.job("first")
        running = self.state / "slots" / "soak.json"
        self.wait_for(running.exists, "the first job to run")
        second = self.job("second job")
        record = self.state / "waiting" / f"{second.pid}.json"

        def read():
            try:
                return json.loads(record.read_text(encoding="utf-8-sig"))
            except (OSError, ValueError):
                return None

        waiting = self.wait_for(read, "the waiting record")
        self.assertEqual((waiting["label"], waiting["lane"], waiting["pid"]), ("second job", "soak", second.pid))
        self.assertGreater(int(waiting["procStart"]), 0)
        self.release.touch()
        self.assertEqual((first.wait(60), second.wait(60)), (0, 0))
        self.assertFalse(record.exists())


if __name__ == "__main__":
    unittest.main()
