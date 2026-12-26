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


@unittest.skipUnless(POWERSHELL, "PowerShell is not installed")
class SuiteJobsTests(unittest.TestCase):
    def _suite(self, to_run, shards, failures=None):
        """Runs Invoke-SuiteJobs from verify.ps1 with stand-ins for the jobs. `failures` maps a job title to the
        areas with a failed check in it; "" is a failure without one, such as a crash."""
        with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as folder:
            harness = Path(folder) / "run.ps1"
            fails = "; ".join(f"'{title}' = '{areas}'" for title, areas in (failures or {}).items())
            harness.write_text(
                "\n".join([
                    "$ErrorActionPreference = 'Stop'",
                    f"$ast = [System.Management.Automation.Language.Parser]::ParseFile('{SCRIPT}', [ref]$null, [ref]$null)",
                    "$assign = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] -and $n.Left.Extent.Text -eq '$QuietAreas' }, $false)",
                    "Invoke-Expression $assign.Extent.Text",
                    "$def = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Invoke-SuiteJobs' }, $false)",
                    "Invoke-Expression $def.Extent.Text",
                    f"$fails = @{{ {fails} }}",
                    "$started = @(); $stored = @()",
                    "function Start-SuiteJob($Title, $Picks, $EvidenceDir, [switch]$Quiet) {",
                    "    $script:started += @{ Title = $Title; Picks = $Picks; Quiet = [bool]$Quiet }",
                    "    [pscustomobject]@{ Title = $Title; Passed = $false; FailedAreas = @() }",
                    "}",
                    "function Complete-SuiteJob($Job, $EvidenceDir) {",
                    "    $Job.Passed = -not $fails.ContainsKey($Job.Title)",
                    "    if ($fails[$Job.Title]) { $Job.FailedAreas = $fails[$Job.Title] -split ',' }",
                    "}",
                    "function Wait-ComputeJobs($Jobs, $OnDone) { foreach ($job in $Jobs) { & $OnDone $job } }",
                    "function Save-PassedAreas($Version, $Keys, $Jobs, $Dir) { $script:stored += @($Jobs | ForEach-Object { $_.Title }) }",
                    f"$suite = Invoke-SuiteJobs '{to_run}' {shards} 'all' 'v' 'k' 'e'",
                    "ConvertTo-Json -Compress -Depth 4 @{ started = @($started); stored = @($stored); "
                    "failed = @($suite.Jobs | Where-Object { -not $_.Passed } | ForEach-Object { $_.Title }) }",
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

    def test_shards_leave_place_stroke_to_one_quiet_job_with_the_retried_areas(self):
        got = self._suite("smoke,gear,place_stroke,roads", 2, {"shard 1/2": "gear"})
        *shards, quiet = got["started"]
        self.assertEqual([job["Title"] for job in shards], ["shard 1/2", "shard 2/2"])
        self.assertFalse(any("place_stroke" in job["Picks"] or job["Quiet"] for job in shards))
        self.assertEqual(quiet, {"Title": "quiet", "Picks": "tier=all area=place_stroke,gear", "Quiet": True})
        self.assertEqual(got["failed"], [])

    def test_quiet_failure_fails_the_suite_and_the_quiet_job_stores_its_passes(self):
        got = self._suite("smoke,gear,place_stroke,roads", 2, {"quiet": "place_stroke"})
        self.assertEqual(got["failed"], ["quiet"])
        self.assertEqual(len(got["started"]), 3)
        self.assertEqual(got["stored"], ["shard 1/2", "shard 2/2", "quiet"])

    def test_crashed_shard_still_fails_and_place_stroke_still_runs(self):
        got = self._suite("smoke,gear,place_stroke,roads", 2, {"shard 2/2": ""})
        self.assertEqual(got["failed"], ["shard 2/2"])
        self.assertEqual(got["started"][-1]["Picks"], "tier=all area=place_stroke")

    def test_one_shard_runs_place_stroke_with_the_rest(self):
        got = self._suite("smoke,gear,place_stroke", 1)
        self.assertEqual(got["started"], [{"Title": "shard 1/1", "Picks": "tier=all area=smoke,gear,place_stroke shard=1/1", "Quiet": False}])


if __name__ == "__main__":
    unittest.main()
