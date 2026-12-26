"""Tests for prune-branches.ps1. Skipped when no PowerShell is installed."""

import json
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).with_name("prune-branches.ps1")
POWERSHELL = shutil.which("pwsh") or shutil.which("powershell")


@unittest.skipUnless(POWERSHELL, "PowerShell is not installed")
class PruneBranchesTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(ignore_cleanup_errors=True)
        self.addCleanup(temp.cleanup)
        self.temp = Path(temp.name)
        # The space and the accents are part of the test.
        self.main = self.temp / "máin repo"
        self.main.mkdir()
        self.git("init", "-q", "-b", "main")
        (self.main / "tools").mkdir()
        shutil.copy(SCRIPT, self.main / "tools")
        self.commit("init")
        subprocess.run(["git", "init", "-q", "--bare", str(self.temp / "origin.git")], check=True)
        self.git("remote", "add", "origin", str(self.temp / "origin.git"))
        self.git("push", "-q", "origin", "main")

    def git(self, *args, cwd=None):
        result = subprocess.run(["git", "-C", str(cwd or self.main), "-c", "user.name=t", "-c", "user.email=t@t", *args],
                                check=True, capture_output=True, encoding="utf-8")
        return result.stdout.strip()

    def commit(self, name, cwd=None):
        ((cwd or self.main) / name).write_text(name, encoding="utf-8")
        self.git("add", ".", cwd=cwd)
        self.git("commit", "-qm", name, cwd=cwd)

    def unmerged(self, name):
        """A branch with a commit that origin/main does not have."""
        self.git("switch", "-q", "-c", name)
        self.commit(f"work-{len(self.branches())}")
        self.git("switch", "-q", "main")

    def branches(self):
        return set(self.git("for-each-ref", "--format=%(refname:lstrip=2)", "refs/heads").splitlines())

    def run_script(self, *args):
        return subprocess.run([POWERSHELL, "-NoProfile", "-ExecutionPolicy", "Bypass", "-File",
                               str(self.main / "tools" / SCRIPT.name), *args],
                              check=True, capture_output=True, encoding="utf-8", errors="replace").stdout

    def listed(self):
        return json.loads(self.run_script("-Json"))

    def delete(self, *names):
        approved = self.temp / "approved branches.txt"
        approved.write_text("".join(n + "\n" for n in names), encoding="utf-8")
        return self.run_script("-Apply", "-Approved", str(approved))

    def test_lists_only_merged_branches_that_are_not_checked_out(self):
        self.git("branch", "feat/done")
        self.git("branch", "fix/überholt-é")
        self.git("worktree", "add", "-q", str(self.temp / "a tree"), "-b", "feat/checked-out")
        self.unmerged("feat/unmerged")
        found = self.listed()
        self.assertEqual(sorted(found["Deletable"]), ["feat/done", "fix/überholt-é"])
        # main, the checked out one and the unmerged one.
        self.assertEqual(found["Others"], 3)
        self.assertEqual(len(self.branches()), 5)

    def test_deletes_the_approved_merged_branches_only(self):
        for name in ("feat/done", "fix/überholt-é", "feat/not-asked"):
            self.git("branch", name)
        output = self.delete("feat/done", "fix/überholt-é")
        self.assertEqual(self.branches(), {"main", "feat/not-asked"})
        self.assertIn("Deleted 2 of 2 branches.", output)

    def test_checks_each_branch_again_before_deleting_it(self):
        for name in ("feat/moved-on", "feat/now-open"):
            self.git("branch", name)
        approved = self.listed()["Deletable"]
        self.git("switch", "-q", "feat/moved-on")
        self.commit("new-work")
        self.git("switch", "-q", "main")
        self.git("worktree", "add", "-q", str(self.temp / "trée two"), "feat/now-open")
        output = self.delete(*approved)
        self.assertEqual(self.branches(), {"main", "feat/moved-on", "feat/now-open"})
        self.assertIn("Deleted 0 of 2 branches.", output)

    def test_never_deletes_main_even_when_nothing_has_it_checked_out(self):
        self.git("switch", "-q", "-c", "feat/here")
        self.assertNotIn("main", self.listed()["Deletable"])
        self.delete("main")
        self.assertIn("main", self.branches())

    def test_a_name_does_not_take_the_branches_under_it_along(self):
        self.git("branch", "feat/group/one")
        self.delete("feat/group")
        self.assertIn("feat/group/one", self.branches())

    def test_apply_without_a_list_deletes_nothing(self):
        self.git("branch", "feat/done")
        with self.assertRaises(subprocess.CalledProcessError):
            self.run_script("-Apply")
        self.assertIn("feat/done", self.branches())


if __name__ == "__main__":
    unittest.main()
