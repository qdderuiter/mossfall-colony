"""Tests for job-affinity.ps1. Skipped when no PowerShell is installed."""

import shutil
import subprocess
import unittest
from pathlib import Path

SCRIPT = Path(__file__).with_name("job-affinity.ps1")
POWERSHELL = shutil.which("pwsh") or shutil.which("powershell")


@unittest.skipUnless(POWERSHELL, "PowerShell is not installed")
class JobAffinityTests(unittest.TestCase):
    def threads(self, logical, cores, job_threads):
        command = [POWERSHELL, "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", str(SCRIPT),
                   "-Logical", str(logical), "-Cores", str(cores), "-JobThreads", str(job_threads)]
        mask = int(subprocess.run(command, check=True, capture_output=True, text=True).stdout)
        return [thread for thread in range(64) if mask >> thread & 1]

    def test_9_of_12_threads_use_all_6_cores(self):
        self.assertEqual([0, 1, 2, 3, 4, 5, 6, 8, 10], self.threads(12, 6, 9))

    def test_11_of_12_threads_leave_the_last_one_free(self):
        self.assertEqual(list(range(11)), self.threads(12, 6, 11))

    def test_25_of_32_threads_use_all_16_cores(self):
        threads = self.threads(32, 16, 25)
        self.assertEqual(25, len(threads))
        self.assertEqual(set(range(16)), {thread // 2 for thread in threads})

    def test_one_thread_per_core_takes_the_first_ones(self):
        self.assertEqual([0, 1, 2, 3, 4, 5], self.threads(8, 8, 6))

    def test_cores_with_unequal_thread_counts_keep_the_plain_order(self):
        self.assertEqual(list(range(16)), self.threads(20, 14, 16))

    def test_a_large_pc_stays_within_one_mask(self):
        self.assertEqual(list(range(62)), self.threads(128, 64, 62))


if __name__ == "__main__":
    unittest.main()
