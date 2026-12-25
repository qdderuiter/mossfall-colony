"""Tests for mossfall-tools/update.ps1. Skipped when no PowerShell is installed."""

import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).with_name("mossfall-tools") / "update.ps1"
POWERSHELL = shutil.which("pwsh") or shutil.which("powershell")


@unittest.skipUnless(POWERSHELL, "PowerShell is not installed")
class UpdateCheckoutTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(ignore_cleanup_errors=True)
        self.addCleanup(temp.cleanup)
        self.temp = Path(temp.name)
        self.origin = self.temp / "origin.git"
        subprocess.run(["git", "init", "-q", "--bare", "-b", "main", str(self.origin)], check=True)
        # The space and the accent are part of the test.
        self.main = self.clone("máin repo")
        self.commit(self.main, "init")
        self.git(self.main, "push", "-q", "origin", "main")
        other = self.clone("other")
        self.commit(other, "newer")
        self.git(other, "push", "-q", "origin", "main")
        self.newer = self.git(other, "rev-parse", "HEAD")

    def clone(self, name):
        path = self.temp / name
        subprocess.run(["git", "clone", "-q", str(self.origin), str(path)], check=True, capture_output=True)
        return path

    def git(self, repo, *args):
        result = subprocess.run(["git", "-C", str(repo), "-c", "user.name=t", "-c", "user.email=t@t", *args],
                                check=True, capture_output=True, encoding="utf-8")
        return result.stdout.strip()

    def commit(self, repo, name, text=None):
        (repo / name).write_text(text or name, encoding="utf-8")
        self.git(repo, "add", name)
        self.git(repo, "commit", "-qm", name)

    def head(self):
        return self.git(self.main, "rev-parse", "HEAD")

    def update(self):
        return subprocess.run([POWERSHELL, "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", str(SCRIPT),
                               "-Root", str(self.main)], capture_output=True, encoding="utf-8", errors="replace")

    def assert_skipped(self, why):
        before = self.head()
        result = self.update()
        self.assertEqual(result.returncode, 1)
        self.assertIn(why, " ".join((result.stdout + result.stderr).split()))
        self.assertEqual(self.head(), before)

    def test_fast_forwards_main_and_keeps_untracked_files(self):
        (self.main / "game.exe").write_text("mine", encoding="utf-8")
        result = self.update()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.head(), self.newer)
        self.assertEqual((self.main / "game.exe").read_text(encoding="utf-8"), "mine")

    def test_leaves_another_branch_alone(self):
        self.git(self.main, "switch", "-q", "-c", "feat/mine")
        self.assert_skipped("not on main")

    def test_opens_offline(self):
        self.git(self.main, "remote", "set-url", "origin", str(self.temp / "gone.git"))
        self.assert_skipped("could not be reached")

    def test_keeps_local_commits(self):
        self.commit(self.main, "local")
        self.assert_skipped("cannot be fast-forwarded")

    def test_keeps_an_edited_file_the_update_would_overwrite(self):
        (self.main / "newer").write_text("mine", encoding="utf-8")
        self.assert_skipped("cannot be fast-forwarded")
        self.assertEqual((self.main / "newer").read_text(encoding="utf-8"), "mine")


if __name__ == "__main__":
    unittest.main()
