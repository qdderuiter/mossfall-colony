# Drives Planet Colony Survivor for verification through tools/local-compute.ps1 (the repo's compute-slot wrapper).
#   verify.ps1 doctor
#   verify.ps1 tests [-Areas hud,minimap]        headless test runner; smoke always runs; no -Areas = every area
#   verify.ps1 tests -Tests power_poles          only those _test_ functions, without smoke; the fastest check
#   verify.ps1 shot  -Name <label> [-ShotArgs "seed=42 mine=right ..."]   one rendered capture of the real game
# Evidence (PNG + the Godot log copy) goes to %LOCALAPPDATA%\planet-colony-survivor\verify\<run>\ and is never cleaned up.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('doctor', 'tests', 'shot')][string]$Cmd,
    [string]$Areas = '',
    [string]$Tests = '',
    [string]$Name = 'shot',
    [string]$ShotArgs = ''  # space-separated key=value pairs for tests/screenshot.gd, in one quoted string
)
$ErrorActionPreference = 'Stop'
$Repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
$Compute = Join-Path $Repo 'tools\local-compute.ps1'
$EvidenceRoot = Join-Path $env:LOCALAPPDATA 'planet-colony-survivor\verify'
$CompletedMarker = 'ALL PASSED'     # printed by tests/test_runner.gd when no check failed
$ScriptErrorMarker = 'SCRIPT ERROR' # Godot prints this when a script aborts; the test runner can still say ALL PASSED
$SlotBusyExit = 75                   # local-compute.ps1 exit code when it could not get a slot in time

function Find-Godot {
    if ($env:GODOT_EXE) { return $env:GODOT_EXE }
    $common = git -C $Repo rev-parse --path-format=absolute --git-common-dir
    $mainCheckoutParent = Split-Path -Parent (Split-Path -Parent $common)  # folder that holds the main checkout and the Godot exe
    $hit = Get-ChildItem -LiteralPath $mainCheckoutParent -Filter 'Godot_v*-stable_win64_console.exe' -ErrorAction SilentlyContinue |
        Sort-Object Name -Descending | Select-Object -First 1
    if ($hit) { return $hit.FullName }
    throw 'Cannot find Godot. Set GODOT_EXE to Godot_v4.8-stable_win64_console.exe.'
}

function Invoke-Compute([string]$Label, [string]$GodotArgs) {
    $lines = & powershell -NoProfile -File $Compute -Label $Label -ImportFirst -Exe godot -ArgList $GodotArgs
    $exit = $LASTEXITCODE
    $lines | ForEach-Object { Write-Host $_ }
    $logLine = $lines | Where-Object { $_ -like 'Log: *' } | Select-Object -First 1
    return [pscustomobject]@{ Exit = $exit; Log = if ($logLine) { $logLine.Substring(5) } else { $null } }
}

function New-EvidenceDir {
    $dir = Join-Path $EvidenceRoot ((Get-Date).ToString('yyyyMMdd-HHmmss') + '-' + $Name)
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    return $dir
}

switch ($Cmd) {
    'doctor' {
        $godot = Find-Godot
        Write-Host "godot:    $godot ($(& $godot --version))"
        Write-Host "repo:     $Repo @ $(git -C $Repo rev-parse --short HEAD) (dirty files: $((git -C $Repo status --porcelain | Measure-Object).Count))"
        Write-Host "imported: $(Test-Path (Join-Path $Repo '.godot\imported'))  (false: the first run imports, about a minute)"
        & powershell -NoProfile -File $Compute -Status
    }
    'tests' {
        if (-not $PSBoundParameters.ContainsKey('Name')) { $Name = 'tests' }
        $dir = New-EvidenceDir
        $picks = @()
        if ($Areas) { $picks += "area=$Areas" }
        if ($Tests) { $picks += "test=$Tests" }
        $areaArg = if ($picks) { " -- $picks" } else { '' }
        $run = Invoke-Compute "verify tests $Areas$Tests" "--headless --path . res://tests/test_runner.tscn --fixed-fps 60$areaArg"
        if ($run.Log) { Copy-Item $run.Log (Join-Path $dir 'tests.log') }
        $text = if ($run.Log) { Get-Content $run.Log -Raw } else { '' }
        $passed = ($run.Exit -eq 0) -and $text.Contains($CompletedMarker) -and -not $text.Contains($ScriptErrorMarker)
        Write-Host "evidence: $dir"
        if ($run.Exit -eq $SlotBusyExit) { Write-Host 'RESULT: no compute slot; nothing ran'; exit $SlotBusyExit }
        Write-Host ("RESULT: " + $(if ($passed) { 'PASS' } else { 'FAIL' }))
        exit $(if ($passed) { 0 } else { 1 })
    }
    'shot' {
        $dir = New-EvidenceDir
        $png = Join-Path $dir "$Name.png"
        $argText = $ShotArgs
        # A rendered window is needed: headless Godot writes no pixels. fixed-fps keeps frame counts reproducible.
        $run = Invoke-Compute "verify shot $Name" "--path . --resolution 1600x900 --fixed-fps 60 res://tests/screenshot.tscn -- out=$png $argText"
        if ($run.Log) { Copy-Item $run.Log (Join-Path $dir 'shot.log') }
        $text = if ($run.Log) { Get-Content $run.Log -Raw } else { '' }
        $made = Test-Path $png
        $clean = -not $text.Contains($ScriptErrorMarker)
        Write-Host "evidence: $dir"
        if ($run.Exit -eq $SlotBusyExit) { Write-Host 'RESULT: no compute slot; nothing ran'; exit $SlotBusyExit }
        Write-Host ("RESULT: " + $(if ($made -and $clean -and $run.Exit -eq 0) { 'PASS (png written, no SCRIPT ERROR)' } else { "FAIL (png=$made, script-error-free=$clean, exit=$($run.Exit))" }))
        exit $(if ($made -and $clean -and $run.Exit -eq 0) { 0 } else { 1 })
    }
}
