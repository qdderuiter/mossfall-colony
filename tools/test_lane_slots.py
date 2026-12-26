"""Tests for lane-slots.ps1. Skipped when no PowerShell is installed."""

import shutil
import subprocess
import unittest
from pathlib import Path

SCRIPT = Path(__file__).with_name("lane-slots.ps1")
POWERSHELL = shutil.which("pwsh") or shutil.which("powershell")
GIB = 2**30
OWNER_THREADS = 11  # 95% of the owner's 12 logical processors


@unittest.skipUnless(POWERSHELL, "PowerShell is not installed")
class LaneSlotsTests(unittest.TestCase):
    def slots(self, ram_gib, threads=OWNER_THREADS):
        command = [POWERSHELL, "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", str(SCRIPT),
                   "-TotalRamBytes", str(int(ram_gib * GIB)), "-JobThreads", str(threads)]
        lines = subprocess.run(command, check=True, capture_output=True, text=True).stdout.split()
        return {lane: int(count) for lane, count in (line.split("=") for line in lines)}

    def test_16_gb_keeps_two_general_slots(self):
        # A PC with 16 GB reports 15.9.
        self.assertEqual({"general": 2, "suite": 3, "total": 6}, self.slots(15.9))

    def test_32_gb_gives_both_lanes_more_slots(self):
        self.assertEqual({"general": 4, "suite": 5, "total": 6}, self.slots(31.9))

    def test_48_gb_stops_at_what_the_threads_carry(self):
        self.assertEqual({"general": 4, "suite": 5, "total": 6}, self.slots(47.9))

    def test_a_small_pc_still_gets_a_suite_slot(self):
        self.assertEqual({"general": 2, "suite": 1, "total": 2}, self.slots(7.9, threads=3))


if __name__ == "__main__":
    unittest.main()
