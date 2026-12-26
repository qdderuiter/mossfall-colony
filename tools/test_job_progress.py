"""Tests for tools/job-progress.ps1. Skipped when no PowerShell is installed."""

import json
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent / "job-progress.ps1"
POWERSHELL = shutil.which("powershell") or shutil.which("pwsh")
HEADER = "=== [2026-12-26T10:00:00] [general/general-0] verify tests ===\n"
PLAN = "Running test tier: all\nExpected seconds per area: 20 100 80\n"


@unittest.skipUnless(POWERSHELL, "PowerShell is not installed")
class JobProgressTests(unittest.TestCase):
    def _progress(self, log_text, seconds_in, history=""):
        """What the script reads from this log, that many seconds after the job's start."""
        with tempfile.TemporaryDirectory() as folder:
            log = Path(folder) / "job.log"
            log.write_text(log_text, encoding="utf-8", newline="\n")
            past = Path(folder) / "history.jsonl"
            past.write_text(history, encoding="utf-8", newline="\n")
            command = (
                f"$ErrorActionPreference = 'Stop'; . '{SCRIPT}'; "
                f"$p = Get-JobProgress '{log}' ([datetime]'2026-12-26T10:00:00').AddSeconds({seconds_in}) '{past}'; "
                "$p | Add-Member Text (Format-JobProgress $p); ConvertTo-Json -Compress $p"
            )
            result = subprocess.run([POWERSHELL, "-NoProfile", "-Command", command], check=True, capture_output=True, text=True)
            return json.loads(result.stdout)

    def test_names_the_area_and_the_time_left(self):
        got = self._progress(HEADER + PLAN + "[1/3] smoke\n[2/3] requests\n", 66)
        self.assertEqual(got["Step"], "2/3 requests")
        # 200 expected seconds at the usual pace of 1.1 are 220, of which 66 are over.
        self.assertAlmostEqual(got["SecondsLeft"], 154, delta=1)
        self.assertEqual(got["Text"], "[######--------------]   30%  2/3 requests  about 3 min left")

    def test_a_slow_run_corrects_the_time_left(self):
        # 240 s for areas that should take 120 s: the pace is at least 2, so the last 80 s take 160 s.
        got = self._progress(HEADER + PLAN + "[1/3] smoke\n[2/3] requests\n", 240)
        self.assertAlmostEqual(got["SecondsLeft"], 160, delta=1)

    def test_a_fast_run_corrects_the_time_left(self):
        # 60 s for the 120 s of the first two areas: the pace is at most 0.5.
        got = self._progress(HEADER + PLAN + "[1/3] smoke\n[2/3] requests\n[3/3] hud\n", 60)
        self.assertAlmostEqual(got["SecondsLeft"], 40, delta=1)

    def test_an_overdue_last_area_never_reads_as_done(self):
        got = self._progress(HEADER + PLAN + "[3/3] hud\n", 900)
        self.assertEqual(got["Text"], "[###################-]   99%  3/3 hud  taking longer than usual")

    def test_counts_failed_checks(self):
        got = self._progress(HEADER + PLAN + "[1/3] smoke\n[stderr]   FAIL a\n[stderr]   FAIL b\n", 5)
        self.assertTrue(got["Text"].endswith("2 FAILED"), got["Text"])

    def test_an_import_does_not_count_toward_the_job(self):
        importing = "=== [2026-12-26T09:50:00] [general/general-0] verify tests (import) ===\n"
        self.assertEqual(self._progress(importing, 0)["Text"], "importing assets")
        got = self._progress(importing + "=== [2026-12-26T09:59:59] EXIT 0 ===\n" + HEADER + PLAN + "[1/3] smoke\n", 11)
        self.assertAlmostEqual(got["SecondsLeft"], 209, delta=1)

    def test_a_capture_takes_its_time_left_from_earlier_captures(self):
        shot = "=== [2026-12-26T10:00:00] [general/general-0] verify shot base ===\n"
        entry = '{{"label":"{0}","runMin":{1},"exit":{2},"logPath":"x"}}\n'
        history = "".join(entry.format(*past) for past in [
            ("verify shot a", 0.5, 0), ("verify shot b", 1.0, 0), ("verify shot c", 2.0, 0),
            ("verify shot failed", 9.0, 1), ("verify tests hud", 9.0, 0),
        ])
        got = self._progress(shot, 30, history)
        self.assertEqual(got["Text"], "[##########----------]   50%  capturing  less than 1 min left")
        self.assertEqual(self._progress(shot, 30)["Text"], "capturing")

    def test_a_job_without_a_plan_still_names_its_step(self):
        self.assertEqual(self._progress(HEADER + "[2/3] requests\n", 60)["Text"], "2/3 requests")
        self.assertEqual(self._progress(HEADER + "Area: power\n", 60)["Text"], "power")
        self.assertEqual(self._progress(HEADER, 60)["Text"], "running")


if __name__ == "__main__":
    unittest.main()
