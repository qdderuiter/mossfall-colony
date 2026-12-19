# Runs one heavy local job (Blender or Godot) on the owner's PC with dynamic resource scaling.
# - One job at a time across ALL agents, worktrees and sessions (machine-wide named mutex).
# - A job still running after -MaxMinutes is killed (exit 124), so a hung one cannot hold the slot.
# - Dynamically measures free CPU and RAM before launch AND every 2 s during execution,
#   scaling thread affinity up or down between a safe floor (2 threads / 2 GB) and the
#   80% ceiling (9/12 threads / 12.7 GB) while reserving headroom so the PC never freezes.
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
    [int]$MaxMinutes = 30,              # run-time limit; raise it for a long Blender render
    [switch]$Status,
    [string]$ArgList = ''
)
$ErrorActionPreference = 'Stop'

$MaxShare = 0.80                        # hard 80% ceiling on owner's PC (owner, 2026-12-13)
$MinThreads = 2                         # healthy floor so jobs make progress
$ReserveRamBytes = [int64](3.5GB)       # keep >= 3.5 GB free for OS/IDE/browser
$EmergencyFreeRamBytes = [int64](1.5GB) # kill job if system free RAM drops below 1.5 GB
$MinRamCapBytes = [int64](2.0GB)

$Logical = [Environment]::ProcessorCount
$MaxThreads = [Math]::Max($MinThreads, [int][Math]::Floor($Logical * $MaxShare))
$TotalRamBytes = [int64](Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory
$MaxRamBytes = [int64]($TotalRamBytes * $MaxShare)

$StateDir = Join-Path $env:LOCALAPPDATA 'planet-colony-survivor'
$StateFile = Join-Path $StateDir 'compute-job.json'
$MutexName = 'Global\PlanetColonySurvivorLocalCompute'
$HistoryFile = Join-Path $StateDir 'compute-history.jsonl'  # one line per job, read by tools/workflow_metrics.py
New-Item -ItemType Directory -Force -Path $StateDir | Out-Null

function Get-DynamicBudget {
    $cpuBusy = 0
    try {
        $perf = Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'" -ErrorAction Stop
        $cpuBusy = [int]$perf.PercentProcessorTime
    } catch {
        $cpu = Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cpu -and $null -ne $cpu.LoadPercentage) { $cpuBusy = [int]$cpu.LoadPercentage }
    }
    $os = Get-CimInstance Win32_OperatingSystem
    $freeRam = [int64]$os.FreePhysicalMemory * 1024

    $freeCpuFrac = [Math]::Max(0.15, (100 - $cpuBusy) / 100.0)
    $threads = [int][Math]::Floor($freeCpuFrac * $Logical * $MaxShare)
    $threads = [Math]::Max($MinThreads, [Math]::Min($MaxThreads, $threads))

    $ramCap = $freeRam - $ReserveRamBytes
    $ramCap = [Math]::Max($MinRamCapBytes, [Math]::Min($MaxRamBytes, $ramCap))

    return [pscustomobject]@{
        CpuBusyPct   = $cpuBusy
        FreeRamGB    = [Math]::Round($freeRam / 1GB, 2)
        FreeRamBytes = $freeRam
        Threads      = $threads
        RamCapBytes  = $ramCap
        RamCapGB     = [Math]::Round($ramCap / 1GB, 2)
    }
}

if ($Status) {
    $b = Get-DynamicBudget
    Write-Host ("System: CPU busy {0}% | Free RAM {1} GB | Dynamic budget: {2}/{3} threads, {4} GB cap (max {7}% = {5}t/{6} GB)" -f `
        $b.CpuBusyPct, $b.FreeRamGB, $b.Threads, $Logical, $b.RamCapGB, $MaxThreads, [Math]::Round($MaxRamBytes / 1GB, 1), [int]($MaxShare * 100))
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
            $searchParents = @((Split-Path -Parent (Split-Path -Parent $PSScriptRoot)))
            # T3 worktrees live under ~/.t3/worktrees, so also look next to the main checkout.
            # git-common-dir is the main repo's .git, e.g. C:/.../Projects/planet-colony-survivor/.git
            $commonGit = git -C $PSScriptRoot rev-parse --path-format=absolute --git-common-dir 2>$null
            if ($commonGit) {
                $searchParents += (Split-Path -Parent (Split-Path -Parent $commonGit))
            }
            foreach ($parent in $searchParents) {
                $known = Join-Path $parent 'Godot_v4.8-stable_win64_console.exe'
                if (Test-Path -LiteralPath $known) { return $known }   # owner keeps Godot next to the project folders
                $any = Get-ChildItem -LiteralPath $parent -Filter 'Godot_v*-stable_win64_console.exe' -ErrorAction SilentlyContinue |
                    Sort-Object Name -Descending | Select-Object -First 1
                if ($any) { return $any.FullName }
            }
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

$mutex = New-Object System.Threading.Mutex($false, $MutexName)
$owned = $false
$queuedAt = Get-Date
$startedAt = $null
$jobExit = $null
try {
    try { $owned = $mutex.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $owned = $true }
    if (-not $owned) {
        $holder = if (Test-Path $StateFile) { Get-Content -Raw $StateFile } else { 'unknown' }
        Write-Host "Compute slot busy, waiting up to $WaitMinutes min. Current job: $holder"
        try { $owned = $mutex.WaitOne([TimeSpan]::FromMinutes($WaitMinutes)) } catch [System.Threading.AbandonedMutexException] { $owned = $true }
        if (-not $owned) { $jobExit = 75; [Console]::Error.WriteLine('Timed out waiting for the compute slot. Do not start a parallel job.'); exit 75 }
    }
    $startedAt = Get-Date

    $budget = Get-DynamicBudget
    $currentThreads = $budget.Threads
    if ($isBlender -and $ArgList -notmatch '(^|\s)(--threads|-t)\s') {
        $ArgList = "--threads $currentThreads $ArgList"
    }

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $exePath
    $psi.Arguments = $ArgList
    $psi.UseShellExecute = $false
    $psi.WorkingDirectory = (Get-Location).Path
    $proc = [System.Diagnostics.Process]::Start($psi)

    try {
        $proc.PriorityClass = 'BelowNormal'
        $proc.ProcessorAffinity = [IntPtr]([int64][Math]::Pow(2, $currentThreads) - 1)
    } catch { if (-not $proc.HasExited) { throw } }

    @{ label = $Label; pid = $proc.Id; exe = $exePath; cwd = $psi.WorkingDirectory; started = (Get-Date).ToString('s'); threads = $currentThreads; ramLimitGB = $budget.RamCapGB } |
        ConvertTo-Json | Set-Content -Encoding UTF8 $StateFile
    Write-Host "Running '$Label' (pid $($proc.Id)) on $currentThreads/$Logical threads (CPU $($budget.CpuBusyPct)% busy, RAM cap $($budget.RamCapGB) GB, Free $($budget.FreeRamGB) GB)."

    $runTime = [System.Diagnostics.Stopwatch]::StartNew()
    while (-not $proc.WaitForExit(2000)) {
        if ($runTime.Elapsed.TotalMinutes -ge $MaxMinutes) {
            Write-Warning "'$Label' ran longer than $MaxMinutes min and was stopped. Check its output for a parse error or a missing quit()."
            & taskkill /PID $proc.Id /T /F | Out-Null
            $jobExit = 124
            exit 124
        }
        $live = Get-DynamicBudget
        # Dynamically scale thread affinity up or down if system load shifts
        if ($live.Threads -ne $currentThreads -and -not $proc.HasExited) {
            try {
                $proc.ProcessorAffinity = [IntPtr]([int64][Math]::Pow(2, $live.Threads) - 1)
                $proc.PriorityClass = if ($live.CpuBusyPct -ge 85) { 'Idle' } else { 'BelowNormal' }
                Write-Host "Scaled '$Label' threads: $currentThreads -> $($live.Threads)/$Logical (CPU $($live.CpuBusyPct)% busy, Free RAM $($live.FreeRamGB) GB)."
                $currentThreads = $live.Threads
                @{ label = $Label; pid = $proc.Id; exe = $exePath; cwd = $psi.WorkingDirectory; started = (Get-Date).ToString('s'); threads = $currentThreads; ramLimitGB = $live.RamCapGB } |
                    ConvertTo-Json | Set-Content -Encoding UTF8 $StateFile
            } catch { }
        }

        $tree = @($proc.Id) + @(Get-CimInstance Win32_Process -Filter "ParentProcessId=$($proc.Id)" -ErrorAction SilentlyContinue | ForEach-Object { $_.ProcessId })
        $ws = [int64]0
        foreach ($id in $tree) { $p = Get-Process -Id $id -ErrorAction SilentlyContinue; if ($p) { $ws += $p.WorkingSet64 } }
        if ($ws -gt $live.RamCapBytes -or $live.FreeRamBytes -lt $EmergencyFreeRamBytes) {
            Write-Warning "'$Label' hit RAM safety boundary (job $([Math]::Round($ws / 1GB, 2)) GB / cap $($live.RamCapGB) GB, system free $($live.FreeRamGB) GB). Stopping to keep PC responsive."
            & taskkill /PID $proc.Id /T /F | Out-Null
            $jobExit = 137
            exit 137
        }
    }
    $jobExit = $proc.ExitCode
    exit $proc.ExitCode
} finally {
    try {  # logging must never fail a job or skip the mutex release
        $endedAt = Get-Date
        $waitEnd = if ($startedAt) { $startedAt } else { $endedAt }
        $entry = [ordered]@{
            label = $Label; exe = [IO.Path]::GetFileNameWithoutExtension($exePath); queued = $queuedAt.ToString('s')
            started = if ($startedAt) { $startedAt.ToString('s') } else { $null }; finished = $endedAt.ToString('s')
            waitMin = [Math]::Round(($waitEnd - $queuedAt).TotalMinutes, 2)
            runMin = if ($startedAt) { [Math]::Round(($endedAt - $startedAt).TotalMinutes, 2) } else { 0 }
            exit = $jobExit
        }
        Add-Content -Encoding UTF8 -Path $HistoryFile -Value ($entry | ConvertTo-Json -Compress)
    } catch { }
    if ($owned) {
        Set-Content -Encoding UTF8 $StateFile (@{ label = $Label; finished = (Get-Date).ToString('s'); state = 'idle' } | ConvertTo-Json)
        $mutex.ReleaseMutex()
    }
    $mutex.Dispose()
}
