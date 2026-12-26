"""Tests for .claude/skills/verify-planet-colony/verify.ps1. Skipped when no PowerShell is installed."""

import json
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPT = ROOT / ".claude/skills/verify-planet-colony/verify.ps1"
POWERSHELL = shutil.which("pwsh") or shutil.which("powershell")


@unittest.skipUnless(POWERSHELL, "PowerShell is not installed")
class VerifyScriptTests(unittest.TestCase):
    def _complete_suite_job(self, exit_code, log_text):
        """Runs Complete-SuiteJob from verify.ps1 against a synthetic shard log and returns its FailedAreas."""
        with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as folder:
            temp = Path(folder)
            log_path = temp / "raw.log"
            out_path = temp / "shard.out"
            err_path = temp / "shard.out.err"
            user_dir = temp / "u"
            evidence = temp / "ev"
            user_dir.mkdir()
            evidence.mkdir()
            log_path.write_text(log_text, encoding="utf-8", newline="\n")
            out_path.write_text(f"Log: {log_path}\n", encoding="utf-8", newline="\n")
            err_path.write_text("", encoding="utf-8")

            harness = temp / "run.ps1"
            harness.write_text(
                "\n".join([
                    "$ErrorActionPreference = 'Stop'",
                    f"$text = Get-Content -LiteralPath '{SCRIPT}' -Raw",
                    "$errors = $null",
                    "$ast = [System.Management.Automation.Language.Parser]::ParseInput($text, [ref]$null, [ref]$errors)",
                    "if ($errors) { throw ($errors | Out-String) }",
                    "foreach ($name in @('CompletedMarker','ScriptErrorMarker','SlotBusyExit','FailLine','FailedAreasLine','ChecksFailedExit')) {",
                    "    $assign = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] -and $n.Left.Extent.Text -eq ('$' + $name) }, $false)",
                    "    Invoke-Expression $assign.Extent.Text",
                    "}",
                    "foreach ($fn in @('Test-RunPassed','Complete-SuiteJob')) {",
                    "    $def = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $fn }, $false)",
                    "    Invoke-Expression $def.Extent.Text",
                    "}",
                    f"$job = [pscustomobject]@{{ Title = 'shard 1/2'; Key = 'shard-1'; Process = [pscustomobject]@{{ ExitCode = {exit_code} }}; "
                    f"Out = '{out_path}'; UserDir = '{user_dir}'; Done = $false; Exit = -1; Passed = $false; FailedAreas = @() }}",
                    f"Complete-SuiteJob $job '{evidence}' | Out-Null",
                    "ConvertTo-Json -Compress @{ Passed = $job.Passed; FailedAreas = @($job.FailedAreas) }",
                ]),
                encoding="utf-8",
            )
            result = subprocess.run(
                [POWERSHELL, "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", str(harness)],
                check=True,
                capture_output=True,
                text=True,
            )
            return json.loads(result.stdout.strip().splitlines()[-1])

    def test_failed_check_without_script_error_queues_area_for_retry(self):
        log = (
            "[1/2] smoke\nArea: smoke\n  ok a\n"
            "[2/2] gear\nArea: gear\n[stderr]   FAIL clock\n"
            "FAILED AREAS: gear\n\n1 FAILED\n=== [2026-12-26T10:00:00] EXIT 1 ===\n"
        )
        got = self._complete_suite_job(1, log)
        self.assertFalse(got["Passed"])
        self.assertEqual(got["FailedAreas"], ["gear"])

    def test_script_error_never_queues_area_for_isolated_retry(self):
        log = (
            "[1/2] smoke\nArea: smoke\n  ok a\n"
            "[2/2] gear\nArea: gear\n"
            "[stderr] SCRIPT ERROR: Invalid call\n"
            "[stderr]   FAIL script error at res://scripts/a.gd:1\n"
            "FAILED AREAS: gear\n\n1 FAILED\n=== [2026-12-26T10:00:00] EXIT 1 ===\n"
        )
        got = self._complete_suite_job(1, log)
        self.assertFalse(got["Passed"])
        self.assertEqual(got["FailedAreas"], [])


if __name__ == "__main__":
    unittest.main()
