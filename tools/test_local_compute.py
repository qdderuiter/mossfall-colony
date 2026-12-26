"""Tests for when local-compute.ps1 starts a job and what it records of a waiting one. Windows only: the script holds Windows mutexes."""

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
        for name in ("job-affinity.ps1", "lane-slots.ps1"):
            shutil.copy(TOOLS / name, tools)
        (tools / "seed-godot-cache.ps1").write_text("", encoding="utf-8")
        self.state = self.temp / "planet-colony-survivor"
        self.hold = self.temp / "hold.py"
        self.hold.write_text("import os, sys, time\nwhile not os.path.exists(sys.argv[1]): time.sleep(0.1)\n",
                             encoding="utf-8")

    def slots(self, general, suite, total):
        (self.temp / "tools" / "lane-slots.ps1").write_text(
            f"param($TotalRamBytes, $JobThreads)\n'general={general}'\n'suite={suite}'\n'total={total}'\n", encoding="utf-8")

    def release(self, label):
        (self.temp / f"release-{label}").touch()

    def job(self, label, lane="soak", *more):
        process = subprocess.Popen(
            [POWERSHELL, "-NoProfile", "-ExecutionPolicy", "Bypass", "-File",
             str(self.temp / "tools" / "local-compute.ps1"), "-Label", label, "-Lane", lane, *more, "-Exe", sys.executable,
             "-ArgList", f'"{self.hold}" "{self.temp / f"release-{label}"}"'],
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

    def running(self, slot):
        try:
            return json.loads((self.state / "slots" / f"{slot}.json").read_text(encoding="utf-8-sig"))["state"] == "running"
        except (OSError, ValueError):
            return False

    def waiting(self, process):
        return (self.state / "waiting" / f"{process.pid}.json").exists()

    def test_a_job_waits_while_the_total_is_reached_though_its_lane_is_free(self):
        self.slots(general=2, suite=1, total=2)
        soak, general = self.job("soak"), self.job("general", "general")
        self.wait_for(lambda: self.running("soak") and self.running("general-0"), "two running jobs")
        fast = self.job("fast", "fast")
        self.wait_for(lambda: self.waiting(fast), "the third job to wait")
        self.release("soak")
        self.wait_for(lambda: self.running("fast"), "the third job to run")
        self.release("general")
        self.release("fast")
        self.assertEqual([0, 0, 0], [job.wait(60) for job in (soak, general, fast)])

    def test_a_quiet_job_waits_for_two_others_and_holds_back_new_shards(self):
        self.slots(general=2, suite=2, total=6)
        others = [self.job("soak"), self.job("a", "general"), self.job("b", "general")]
        self.wait_for(lambda: all(map(self.running, ("soak", "general-0", "general-1"))), "three running jobs")
        quiet = self.job("quiet", "fast", "-Quiet")
        self.wait_for(lambda: self.waiting(quiet), "the quiet job to wait")
        shard = self.job("shard", "suite")
        self.wait_for(lambda: self.waiting(shard), "the shard to wait")
        self.release("soak")
        self.wait_for(lambda: self.running("fast"), "the quiet job to run")
        self.assertTrue(self.waiting(shard))
        self.release("quiet")
        self.wait_for(lambda: self.running("suite-0"), "the shard to run")
        for label in ("a", "b", "shard"):
            self.release(label)
        self.assertEqual([0] * 5, [job.wait(60) for job in (*others, quiet, shard)])

    def test_a_waiting_job_is_recorded_until_it_starts(self):
        first = self.job("first")
        running = self.state / "slots" / "soak.json"
        self.wait_for(running.exists, "the first job to run")
        second = self.job("second")
        record = self.state / "waiting" / f"{second.pid}.json"

        def read():
            try:
                return json.loads(record.read_text(encoding="utf-8-sig"))
            except (OSError, ValueError):
                return None

        waiting = self.wait_for(read, "the waiting record")
        self.assertEqual((waiting["label"], waiting["lane"], waiting["pid"]), ("second", "soak", second.pid))
        self.assertGreater(int(waiting["procStart"]), 0)
        self.release("first")
        self.release("second")
        self.assertEqual((first.wait(60), second.wait(60)), (0, 0))
        self.assertFalse(record.exists())


if __name__ == "__main__":
    unittest.main()
