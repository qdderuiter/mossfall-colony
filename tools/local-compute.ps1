# Runs one heavy local job (Blender, Godot import/tests/screenshots, exports) on the owner's PC.
# - One job at a time across ALL agents, worktrees and sessions (machine-wide named mutex).
# - Capped at 60% of the PC: 7 of 12 logical CPUs (affinity, inherited by child processes),
#   BelowNormal priority, and a 9.5 GB working-set ceiling for the whole process tree.
# Usage:
#   powershell -NoProfile -File tools/local-compute.ps1 -Label "#238 export" -Exe blender -ArgList "-b -P tools/blender/export_glb.py -- --asset wind_turbine"
#   powershell -NoProfile -File tools/local-compute.ps1 -Label "#214 tests" -Exe godot -ArgList "--headless --path . res://tests/test_runner.tscn --fixed-fps 60"
#   powershell -NoProfile -File tools/local-compute.ps1 -Status
# -Exe accepts blender, godot or a full path. Set BLENDER_EXE / GODOT_EXE to override discovery.
[CmdletBinding()]
param(
    [string]$Exe,
    [string]$Label = 'unnamed job',
    [int]$WaitMinutes = 60,
    [switch]$Status,
    [string]$ArgList = ''
)
$ErrorActionPreference = 'Stop'

$CpuShare = 0.6                       # owner allows 60% of local resources
$Logical = [Environment]::ProcessorCount
$Threads = [Math]::Max(1, [Math]::Floor($Logical * $CpuShare))
$TotalRamBytes = (Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory
$RamLimitBytes = [int64]($TotalRamBytes * $CpuShare)
$StateDir = Join-Path $env:LOCALAPPDATA 'planet-colony-survivor'
$StateFile = Join-Path $StateDir 'compute-job.json'
$MutexName = 'Global\PlanetColonySurvivorLocalCompute'
New-Item -ItemType Directory -Force -Path $StateDir | Out-Null

if ($Status) {
    if (Test-Path $StateFile) { Get-Content -Raw $StateFile } else { 'No job has run yet.' }
    $probe = New-Object System.Threading.Mutex($false, $MutexName)
    try {
        $free = $false
        try { $free = $probe.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $free = $true }
        if ($free) { 'Compute slot: FREE'; $probe.ReleaseMutex() } else { 'Compute slot: BUSY' }
    } finally { $probe.Dispose() }
    exit 0
}

if (-not $Exe) { throw 'Pass -Exe blender|godot|<path>.' }

function Resolve-Tool([string]$name) {
    if (Test-Path -LiteralPath $name) { return (Resolve-Path -LiteralPath $name).Path }
    switch ($name.ToLowerInvariant()) {
        'blender' {
            if ($env:BLENDER_EXE) { return $env:BLENDER_EXE }
            $hit = Get-ChildItem 'C:\Program Files\Blender Foundation' -Recurse -Filter blender.exe -ErrorAction SilentlyContinue |
                Sort-Object FullName -Descending | Select-Object -First 1
            if ($hit) { return $hit.FullName }
        }
        'godot' {
            if ($env:GODOT_EXE) { return $env:GODOT_EXE }
            $known = Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'Godot_v4.7.2-stable_win64_console.exe'
            if (Test-Path -LiteralPath $known) { return $known }   # owner keeps Godot next to the project folders
            $cmd = Get-Command 'godot*' -CommandType Application -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -notmatch 'mcp' } | Select-Object -First 1
            if ($cmd) { return $cmd.Source }
        }
    }
    $cmd = Get-Command $name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { return $cmd.Source }
    throw "Cannot find '$name'. Set BLENDER_EXE or GODOT_EXE, or pass a full path."
}

$exePath = Resolve-Tool $Exe
$isBlender = [IO.Path]::GetFileNameWithoutExtension($exePath) -match '^blender'
if ($isBlender -and $ArgList -notmatch '(^|\s)(--threads|-t)\s') {
    $ArgList = "--threads $Threads $ArgList"   # Blender sizes its pool from this, not from affinity
}

$mutex = New-Object System.Threading.Mutex($false, $MutexName)
$owned = $false
try {
    try { $owned = $mutex.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $owned = $true }
    if (-not $owned) {
        $holder = if (Test-Path $StateFile) { Get-Content -Raw $StateFile } else { 'unknown' }
        Write-Host "Compute slot busy, waiting up to $WaitMinutes min. Current job: $holder"
        try { $owned = $mutex.WaitOne([TimeSpan]::FromMinutes($WaitMinutes)) } catch [System.Threading.AbandonedMutexException] { $owned = $true }
        if (-not $owned) { Write-Error "Timed out waiting for the compute slot. Do not start a parallel job."; exit 75 }
    }

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $exePath
    $psi.Arguments = $ArgList
    $psi.UseShellExecute = $false
    $psi.WorkingDirectory = (Get-Location).Path
    $proc = [System.Diagnostics.Process]::Start($psi)
    try {
        $proc.PriorityClass = 'BelowNormal'
        $proc.ProcessorAffinity = [IntPtr]([int64][Math]::Pow(2, $Threads) - 1)   # children inherit this mask
    } catch { if (-not $proc.HasExited) { throw } }   # a job that already finished needs no cap

    @{ label = $Label; pid = $proc.Id; exe = $exePath; cwd = $psi.WorkingDirectory; started = (Get-Date).ToString('s'); threads = $Threads; ramLimitGB = [Math]::Round($RamLimitBytes / 1GB, 1) } |
        ConvertTo-Json | Set-Content -Encoding UTF8 $StateFile
    Write-Host "Running '$Label' (pid $($proc.Id)) on $Threads/$Logical threads, RAM cap $([Math]::Round($RamLimitBytes / 1GB, 1)) GB."

    while (-not $proc.WaitForExit(2000)) {
        $tree = @($proc.Id) + @(Get-CimInstance Win32_Process -Filter "ParentProcessId=$($proc.Id)" -ErrorAction SilentlyContinue | ForEach-Object { $_.ProcessId })
        $ws = 0
        foreach ($id in $tree) { $p = Get-Process -Id $id -ErrorAction SilentlyContinue; if ($p) { $ws += $p.WorkingSet64 } }
        if ($ws -gt $RamLimitBytes) {
            Write-Warning "'$Label' used $([Math]::Round($ws / 1GB, 1)) GB, over the cap. Stopping it to protect the PC."
            & taskkill /PID $proc.Id /T /F | Out-Null
            exit 137
        }
    }
    exit $proc.ExitCode
} finally {
    if ($owned) {
        Set-Content -Encoding UTF8 $StateFile (@{ label = $Label; finished = (Get-Date).ToString('s'); state = 'idle' } | ConvertTo-Json)
        $mutex.ReleaseMutex()
    }
    $mutex.Dispose()
}
