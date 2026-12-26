"""Tests for prune-worktrees.ps1. Skipped when no PowerShell is installed."""

import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).with_name("prune-worktrees.ps1")
POWERSHELL = shutil.which("pwsh") or shutil.which("powershell")


@unittest.skipUnless(POWERSHELL, "PowerShell is not installed")
class PruneWorktreesTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(ignore_cleanup_errors=True)
        self.addCleanup(temp.cleanup)
        self.temp = Path(temp.name)
        self.main = self.temp / "main"
        self.main.mkdir()
        self.git("init", "-q", "-b", "main")
        (self.main / "tools").mkdir()
        shutil.copy(SCRIPT, self.main / "tools")
        self.commit(self.main, "init")
        subprocess.run(["git", "init", "-q", "--bare", str(self.temp / "origin.git")], check=True)
        self.git("remote", "add", "origin", str(self.temp / "origin.git"))
        self.git("push", "-q", "origin", "main")
        self.prs = []

    def git(self, *args, cwd=None, env=None):
        result = subprocess.run(["git", "-C", str(cwd or self.main), "-c", "user.name=t", "-c", "user.email=t@t", *args],
                                check=True, capture_output=True, text=True, env={**os.environ, **(env or {})})
        return result.stdout.strip()

    def commit(self, tree, name, date=None):
        (tree / name).write_text(name, encoding="utf-8")
        self.git("add", ".", cwd=tree)
        self.git("commit", "-qm", name, *(["--date", date] if date else []), cwd=tree,
                 env={"GIT_COMMITTER_DATE": date} if date else {})

    def review_checkout(self, state, committed=None):
        """A detached checkout of a PR head that is not in main, as a squash merge leaves it."""
        number = len(self.prs) + 1
        tree = self.temp / f"review-{number}"
        self.git("worktree", "add", "-q", "--detach", str(tree))
        self.commit(tree, f"pr-{number}", committed)
        head = self.git("rev-parse", "HEAD", cwd=tree)
        self.git("push", "-q", "origin", f"{head}:refs/pull/{number}/head")
        self.prs.append({"number": number, "headRefName": f"feat/{number}", "headRefOid": head, "state": state})
        return tree

    def prune(self, *args, idle_hours=0):
        # Stands in for the GitHub CLI, which needs a login.
        fake = self.temp / "bin"
        fake.mkdir(exist_ok=True)
        (fake / "prs.json").write_text(json.dumps(self.prs), encoding="utf-8")
        (fake / "gh.cmd").write_text('@type "%~dp0prs.json"\n', encoding="utf-8")
        (fake / "gh").write_text('#!/bin/sh\ncat "$(dirname "$0")/prs.json"\n', encoding="utf-8")
        (fake / "gh").chmod(0o755)
        env = {**os.environ, "PATH": f"{fake}{os.pathsep}{os.environ['PATH']}"}
        return subprocess.run([POWERSHELL, "-NoProfile", "-ExecutionPolicy", "Bypass", "-File",
                               str(self.main / "tools" / SCRIPT.name), "-MinIdleHours", str(idle_hours), *args],
                              check=True, capture_output=True, encoding="utf-8", errors="replace", env=env).stdout

    def test_removes_the_review_checkout_of_a_merged_pr(self):
        tree = self.review_checkout("MERGED")
        self.prune("-Apply")
        self.assertFalse(tree.exists())

    def test_keeps_a_new_checkout_of_an_old_commit(self):
        old = self.review_checkout("MERGED", committed="2020-01-01T00:00:00Z")
        new = self.temp / "new-review"
        self.git("worktree", "add", "-q", "--detach", str(new), self.git("rev-parse", "HEAD", cwd=old))
        self.prune("-Apply", idle_hours=24)
        self.assertTrue(new.exists())

    def test_lists_without_removing_by_default(self):
        tree = self.review_checkout("MERGED")
        self.prune()
        self.assertTrue(tree.exists())

    def test_json_lists_the_removable_worktrees(self):
        self.assertEqual(json.loads(self.prune("-Json")), [])
        tree = self.review_checkout("MERGED")
        found = [f for f in json.loads(self.prune("-Json")) if f["Go"]]
        self.assertEqual([(Path(f["Path"]).name, f["Reason"]) for f in found], [(tree.name, "in a finished PR")])
        self.assertTrue(tree.exists())

    def test_json_says_why_each_kept_worktree_stays(self):
        open_pr, dirty, local = (self.review_checkout(state) for state in ("OPEN", "MERGED", "MERGED"))
        (dirty / "notes.txt").write_text("draft", encoding="utf-8")
        self.commit(local, "local-work")
        found = {Path(f["Path"]).name: (f["Go"], f["Reason"]) for f in json.loads(self.prune("-Json"))}
        self.assertEqual(found, {open_pr.name: (False, "open PR"), dirty.name: (False, "unsaved changes"),
                                 local.name: (False, "no finished PR")})
        recent = json.loads(self.prune("-Json", idle_hours=24))
        self.assertIn("used less than 24 h ago", [f["Reason"] for f in recent])

    def test_keeps_the_review_checkout_of_an_open_pr(self):
        tree = self.review_checkout("OPEN")
        self.prune("-Apply")
        self.assertTrue(tree.exists())

    def test_keeps_commits_that_are_not_in_any_pr(self):
        tree = self.review_checkout("MERGED")
        self.commit(tree, "local-work")
        self.prune("-Apply")
        self.assertTrue(tree.exists())

    def test_keeps_uncommitted_changes(self):
        tree = self.review_checkout("MERGED")
        (tree / "notes.txt").write_text("draft", encoding="utf-8")
        self.prune("-Apply")
        self.assertTrue(tree.exists())

    def approve(self, *trees):
        """The file Mossfall Tools writes: paths as -Json printed them."""
        listed = {Path(f["Path"]).name: f["Path"] for f in json.loads(self.prune("-Json")) if f["Go"]}
        approved = self.temp / "approved list.txt"
        approved.write_text("".join(listed[t.name] + "\n" for t in trees), encoding="utf-8")
        return approved

    def test_removes_only_the_approved_worktrees(self):
        seen = self.review_checkout("MERGED")
        approved = self.approve(seen)
        later = self.review_checkout("MERGED")
        output = self.prune("-Apply", "-Approved", str(approved))
        self.assertFalse(seen.exists())
        self.assertTrue(later.exists())
        self.assertIn("Removed 1 of 1 worktrees.", output)

    def test_checks_an_approved_worktree_again_before_removing_it(self):
        tree = self.review_checkout("MERGED")
        approved = self.approve(tree)
        (tree / "notes.txt").write_text("draft", encoding="utf-8")
        output = self.prune("-Apply", "-Approved", str(approved))
        self.assertTrue(tree.exists())
        self.assertIn(f"{tree.name}; it can no longer be removed.", output)

    def test_an_empty_approval_removes_nothing(self):
        tree = self.review_checkout("MERGED")
        self.prune("-Apply", "-Approved", str(self.approve()))
        self.assertTrue(tree.exists())

    def test_removes_an_approved_worktree_with_a_non_ascii_path(self):
        number = len(self.prs) + 1
        tree = self.temp / "reviéw überprüfung"
        self.git("worktree", "add", "-q", "--detach", str(tree))
        self.commit(tree, f"pr-{number}")
        head = self.git("rev-parse", "HEAD", cwd=tree)
        self.git("push", "-q", "origin", f"{head}:refs/pull/{number}/head")
        self.prs.append({"number": number, "headRefName": "feat/x", "headRefOid": head, "state": "MERGED"})
        approved = self.approve(tree)
        self.prune("-Apply", "-Approved", str(approved))
        self.assertFalse(tree.exists())

    def test_counts_real_removals_and_names_the_others(self):
        gone, locked = self.review_checkout("MERGED"), self.review_checkout("MERGED")
        approved = self.approve(gone, locked)
        self.git("worktree", "lock", str(locked))
        output = self.prune("-Apply", "-Approved", str(approved))
        self.assertFalse(gone.exists())
        self.assertTrue(locked.exists())
        self.assertIn("Removed 1 of 2 worktrees.", output)
        # PowerShell wraps warnings to the console width.
        self.assertIn(f"{locked.name}; left in place.", output.replace("\n", ""))


if __name__ == "__main__":
    unittest.main()
