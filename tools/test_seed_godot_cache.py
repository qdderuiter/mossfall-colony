"""Tests for seed-godot-cache.ps1. Skipped when no PowerShell is installed."""

import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).with_name("seed-godot-cache.ps1")
POWERSHELL = shutil.which("pwsh") or shutil.which("powershell")


@unittest.skipUnless(POWERSHELL, "PowerShell is not installed")
class SeedGodotCacheTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(ignore_cleanup_errors=True)
        self.addCleanup(temp.cleanup)
        self.main = Path(temp.name) / "main"
        self.main.mkdir()
        self.git("init", "-q")
        (self.main / "project.godot").write_text("", encoding="utf-8")
        self.git("add", ".")
        self.git("-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "init")
        self.fresh = Path(temp.name) / "fresh"
        self.git("worktree", "add", "-q", "--detach", str(self.fresh))

    def git(self, *args):
        subprocess.run(["git", "-C", str(self.main), *args], check=True)

    def write_cache(self, project, content):
        cache = project / ".godot"
        (cache / "imported").mkdir(parents=True)
        (cache / "imported" / "a.sample").write_text(content, encoding="utf-8")
        (cache / "uid_cache.bin").write_text(content, encoding="utf-8")

    def seed(self):
        command = [POWERSHELL, "-NoProfile", "-ExecutionPolicy", "Bypass",
                   "-File", str(SCRIPT), "-Project", str(self.fresh)]
        result = subprocess.run(command, check=True, capture_output=True, text=True)
        return "seeded" in result.stdout.splitlines()

    def cached_asset(self):
        return (self.fresh / ".godot/imported/a.sample").read_text(encoding="utf-8")

    def test_copies_the_cache_into_a_worktree_without_one(self):
        self.write_cache(self.main, "main")
        self.assertTrue(self.seed())
        self.assertEqual("main", self.cached_asset())

    def test_takes_the_most_recently_imported_worktree(self):
        newer = self.main.with_name("newer")
        self.git("worktree", "add", "-q", "--detach", str(newer))
        self.write_cache(self.main, "older")
        self.write_cache(newer, "newer")
        os.utime(self.main / ".godot/uid_cache.bin", (1, 1))
        self.assertTrue(self.seed())
        self.assertEqual("newer", self.cached_asset())

    def test_keeps_an_existing_cache(self):
        self.write_cache(self.main, "main")
        self.write_cache(self.fresh, "own")
        self.assertFalse(self.seed())
        self.assertEqual("own", self.cached_asset())

    def test_does_nothing_without_a_source(self):
        self.assertFalse(self.seed())
        self.assertFalse((self.fresh / ".godot").exists())


if __name__ == "__main__":
    unittest.main()
