"""Tests for import-fingerprint.ps1. Skipped when no PowerShell is installed."""

import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).with_name("import-fingerprint.ps1")
POWERSHELL = shutil.which("pwsh") or shutil.which("powershell")


@unittest.skipUnless(POWERSHELL, "PowerShell is not installed")
class ImportFingerprintTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(ignore_cleanup_errors=True)
        self.addCleanup(temp.cleanup)
        self.project = Path(temp.name)
        subprocess.run(["git", "-C", temp.name, "init", "-q"], check=True)
        self.write("project.godot", "")
        self.write("player.gd", "extends Node")
        self.write("README.md", "docs")
        self.before = self.fingerprint()

    def write(self, name, content):
        (self.project / name).write_text(content, encoding="utf-8")

    def fingerprint(self):
        command = [POWERSHELL, "-NoProfile", "-ExecutionPolicy", "Bypass",
                   "-File", str(SCRIPT), "-Project", str(self.project)]
        return subprocess.run(command, check=True, capture_output=True, text=True).stdout.strip()

    def test_is_stable(self):
        self.assertTrue(self.before)
        self.assertEqual(self.before, self.fingerprint())

    def test_ignores_documentation(self):
        self.write("README.md", "more docs")
        self.write("NOTES.md", "new")
        self.assertEqual(self.before, self.fingerprint())

    def test_changes_with_a_file(self):
        self.write("player.gd", "extends Node2D")
        self.assertNotEqual(self.before, self.fingerprint())

    def test_changes_with_a_new_or_deleted_file(self):
        self.write("enemy.gd", "extends Node")
        self.assertNotEqual(self.before, self.fingerprint())
        (self.project / "enemy.gd").unlink()
        (self.project / "player.gd").unlink()
        self.assertNotEqual(self.before, self.fingerprint())


if __name__ == "__main__":
    unittest.main()
