# Runs local Blender/Godot jobs on the owner's PC with multi-lane scheduling, live logs, and resource limits.
# All jobs share one CPU pool of 95% of the logical processors, spread over all cores (job-affinity.ps1); the RAM cap
# follows free memory.
# At most 6 jobs run at once on 12 logical processors, all lanes together (lane-slots.ps1); more wait.
# Lanes (auto-detected unless -Lane is passed):
#   fast      (1 slot)  - Blender exports and standalone Godot --import; a full suite leaves room for one
#   general   (2 slots, 4 from 32 GB) - Focused Godot tests, screenshots, and batched -ImportFirst runs
#   suite     (3 slots, 5 from 32 GB) - Shards of a whole-suite run (verify.ps1 -Cmd suite); a shard waits for free RAM
#   soak      (1 slot)  - Long multi-day sims (e.g. playtest_sim mode=spire), isolated + low priority
#   exclusive (all)     - Benchmarks / perf_report.tscn; drains all lanes so FPS timings stay clean
# Usage:
#   powershell -NoProfile -File tools/local-compute.ps1 -Status
#   powershell -NoProfile -File tools/local-compute.ps1 -Status -Tail 20
#   powershell -NoProfile -File tools/local-compute.ps1 -Label "#238 export" -Exe blender -ArgList "-b -P tools/blender/export_glb.py -- --asset wind_turbine"
#   powershell -NoProfile -File tools/local-compute.ps1 -Label "#N capture" -ImportFirst -Exe godot -ArgList "--path . --resolution 1600x900 --fixed-fps 60 res://tests/screenshot.tscn -- out=tmp.png seed=42"
#   powershell -NoProfile -File tools/local-compute.ps1 -Label "#283 perf" -Exclusive -Exe godot -ArgList "--path . --resolution 1600x900 --fixed-fps 60 res://tests/perf_report.tscn -- seed=42"
# -Exe accepts blender, godot or a full path. Set BLENDER_EXE / GODOT_EXE to override discovery.
# -Quiet starts the job once at most 2 others run, and holds back new suite shards until it is done.
# -UserDir gives a Godot job a user:// folder of its own, so test runs at the same time don't share saves.
[CmdletBinding()]
param(
    [string]$Exe,
    [string]$Label = 'unnamed job',
    [ValidateSet('auto', 'fast', 'general', 'suite', 'soak', 'exclusive')]
    [string]$Lane = 'auto',
    [switch]$Exclusive,
    [switch]$Quiet,
    [switch]$ImportFirst,
    [int]$WaitMinutes = 60,
    [int]$MaxMinutes = 30,              # run-time limit per step; raise it for a long render/sim
    [switch]$Status,
    [int]$Tail = 0,                     # with -Status, print the last N lines of each active job's log
    [string]$UserDir = '',              # the job's own user:// folder; not used by the -ImportFirst step
    [ValidateSet('', 'general', 'suite')]
    [string]$SlotsOf = '',              # print how many slots this lane has on this PC, and exit
    [string]$ArgList = ''
)
$ErrorActionPreference = 'Stop'

$MaxCpuShare = 0.95                     # about 5% of the CPU stays free for the owner (owner, 2026-12-26)
$MaxRamShare = 0.80                     # hard 80% ceiling on owner's PC (owner, 2026-12-13)
$OwnerRamBytes = [int64]5GB             # keep about 5 GB free for the owner's browser (owner, 2026-12-24)
$SmallPcReserveShare = 0.22             # of the RAM, where 5 GB is too much to keep: 3.5 GB of 16 GB, as before
$EmergencyFreeRamBytes = [int64](1.5GB) # kill job if system free RAM drops below 1.5 GB
$MinRamCapBytes = [int64](2.0GB)
$SuiteStartGapSeconds = 5               # a new shard has claimed most of its RAM by then, so the next one sees it
$SuitePollMs = 1000                     # a waiting shard reads the free RAM, which costs more than trying a mutex
$MaxOthersOfQuietJob = 2
$AdmissionWaitMs = 1000                 # the check it guards takes well under a second
$MaxLogFiles = 100

$Logical = [Environment]::ProcessorCount
# Rounded down to stay under the ceiling, e.g. 12 logical processors -> 11. One affinity mask holds at most 62.
$JobThreads = [Math]::Max(1, [Math]::Min(62, [int][Math]::Floor($Logical * $MaxCpuShare)))
# The same processors for every job, so all jobs together never exceed the pool.
$Cores = [int](Get-CimInstance Win32_Processor -Property NumberOfCores | Measure-Object NumberOfCores -Sum).Sum
$JobAffinity = [IntPtr][int64](& (Join-Path $PSScriptRoot 'job-affinity.ps1') -Logical $Logical -Cores $Cores -JobThreads $JobThreads)
$TotalRamBytes = [int64](Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory
$MaxRamBytes = [int64]($TotalRamBytes * $MaxRamShare)
$ReserveRamBytes = [int64][Math]::Min($OwnerRamBytes, $TotalRamBytes * $SmallPcReserveShare)

$StateDir = Join-Path $env:LOCALAPPDATA 'planet-colony-survivor'
$SlotsDir = Join-Path $StateDir 'slots'
$LogsDir = Join-Path $StateDir 'logs'
$WaitingDir = Join-Path $StateDir 'waiting'                   # one <pid>.json per job that waits for a slot
$WaitingFile = Join-Path $WaitingDir "$PID.json"
$StateFile = Join-Path $StateDir 'compute-job.json'           # legacy single-file pointer (kept updated best-effort)
$HistoryFile = Join-Path $StateDir 'compute-history.jsonl'    # one line per job, read by tools/workflow_metrics.py
New-Item -ItemType Directory -Force -Path $StateDir, $SlotsDir, $LogsDir | Out-Null

$GateMutexName = 'Global\PlanetColonySurvivorLocalCompute_ExclusiveGate'
$LogMutexName = 'Global\PlanetColonySurvivorLocalCompute_Log'
$LegacyMutexName = 'Global\PlanetColonySurvivorLocalCompute'
$AdmissionMutexName = 'Global\PlanetColonySurvivorLocalCompute_SuiteAdmission'  # older worktrees use this name too
$QuietMutexName = 'Global\PlanetColonySurvivorLocalCompute_Quiet'  # held by a -Quiet job while it waits and runs
$SuiteStartFile = Join-Path $StateDir 'suite-last-start.txt'  # UTC ticks of the last suite shard's start

# The `general` and `suite` lanes get as many slots as the RAM carries, e.g. "general=2" and "suite=3" on 16 GB.
# "total" is not a lane: it caps the jobs of all lanes together.
$LaneSlots = @{}
foreach ($line in (& (Join-Path $PSScriptRoot 'lane-slots.ps1') -TotalRamBytes $TotalRamBytes -JobThreads $JobThreads)) {
    $laneName, $count = $line -split '='
    $LaneSlots[$laneName] = [int]$count
}
if ($SlotsOf) {
    Write-Output $LaneSlots[$SlotsOf]
    exit 0
}

$AllSlotSpecs = @(@{ Name = 'fast'; Lane = 'fast'; Mutex = 'Global\PlanetColonySurvivorLocalCompute_Fast' })
foreach ($laneName in 'general', 'suite') {
    $title = $laneName.Substring(0, 1).ToUpper() + $laneName.Substring(1)  # the mutex names say General_0, Suite_0
    foreach ($i in 0..($LaneSlots[$laneName] - 1)) {
        $AllSlotSpecs += @{ Name = "$laneName-$i"; Lane = $laneName; Mutex = "Global\PlanetColonySurvivorLocalCompute_${title}_$i" }
    }
}
$AllSlotSpecs += @{ Name = 'soak'; Lane = 'soak'; Mutex = 'Global\PlanetColonySurvivorLocalCompute_Soak' }

function Get-FreeRamBytes {
    return [int64](Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory * 1024
}

function Get-DynamicBudget {
    $cpuBusy = 0
    try {
        $perf = Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'" -ErrorAction Stop
        $cpuBusy = [int]$perf.PercentProcessorTime
    } catch {
        $cpu = Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cpu -and $null -ne $cpu.LoadPercentage) { $cpuBusy = [int]$cpu.LoadPercentage }
    }
    $freeRam = Get-FreeRamBytes

    $ramCap = $freeRam - $ReserveRamBytes
    $ramCap = [Math]::Max($MinRamCapBytes, [Math]::Min($MaxRamBytes, $ramCap))

    return [pscustomobject]@{
        CpuBusyPct   = $cpuBusy
        FreeRamGB    = [Math]::Round($freeRam / 1GB, 2)
        FreeRamBytes = $freeRam
        RamCapBytes  = $ramCap
        RamCapGB     = [Math]::Round($ramCap / 1GB, 2)
    }
}

function Test-MutexBusy([string]$mutexName) {
    $probe = $null
    try {
        $probe = New-Object System.Threading.Mutex($false, $mutexName)
        $free = $false
        try { $free = $probe.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $free = $true }
        if ($free) {
            try { $probe.ReleaseMutex() } catch { }
            return $false
        }
        return $true
    } finally {
        if ($probe) { $probe.Dispose() }
    }
}

function Get-SlotStatePath([string]$slotName) {
    return (Join-Path $SlotsDir "$slotName.json")
}

function Get-ActiveSlotStates {
    $active = @()
    foreach ($file in (Get-ChildItem -LiteralPath $SlotsDir -Filter '*.json' -ErrorAction SilentlyContinue)) {
        try {
            $state = Get-Content -Raw -LiteralPath $file.FullName | ConvertFrom-Json
            if ($state -and $state.state -eq 'running' -and $state.pid) {
                $alive = Get-Process -Id ([int]$state.pid) -ErrorAction SilentlyContinue
                if ($alive) {
                    $active += $state
                }
            }
        } catch { }
    }
    return $active
}

function Write-SlotState([string]$slotName, [System.Collections.IDictionary]$payload) {
    $path = Get-SlotStatePath $slotName
    $json = $payload | ConvertTo-Json -Depth 4
    Set-Content -Encoding UTF8 -LiteralPath $path -Value $json
    # Best-effort mirror to legacy compute-job.json when no pre-lanes caller holds the legacy mutex
    try {
        if (-not (Test-MutexBusy $LegacyMutexName)) {
            Set-Content -Encoding UTF8 -LiteralPath $StateFile -Value $json
        }
    } catch { }
}

function Clear-SlotState([string]$slotName, [string]$label, [string]$logPath) {
    $path = Get-SlotStatePath $slotName
    $payload = @{
        slot     = $slotName
        label    = $label
        state    = 'idle'
        finished = (Get-Date).ToString('s')
        logPath  = $logPath
    }
    try { Set-Content -Encoding UTF8 -LiteralPath $path -Value ($payload | ConvertTo-Json -Depth 4) } catch { }
}

# So that -Status readers such as Mossfall Tools see a waiting job and can cancel it. procStart tells this
# process apart from a later one that gets the same pid. Best-effort: a job never fails on its own record.
function Write-WaitingState([string]$lane) {
    try {
        New-Item -ItemType Directory -Force -Path $WaitingDir | Out-Null
        $json = @{
            label     = $Label
            lane      = $lane
            pid       = $PID
            procStart = [string](Get-Process -Id $PID).StartTime.ToFileTimeUtc()
            queued    = $queuedAt.ToString('s')
        } | ConvertTo-Json
        Set-Content -Encoding UTF8 -LiteralPath $WaitingFile -Value $json
    } catch { }
}

function Clear-WaitingState {
    Remove-Item -LiteralPath $WaitingFile -Force -ErrorAction SilentlyContinue
}

function Format-ActiveSummary {
    $active = Get-ActiveSlotStates
    if ($active.Count -eq 0) { return 'none' }
    $parts = foreach ($s in $active) {
        $elapsed = ''
        try {
            $span = (Get-Date) - [datetime]::Parse($s.started)
            $elapsed = ("{0:N1}m" -f $span.TotalMinutes)
        } catch { }
        "[$($s.slot)] '$($s.label)' pid=$($s.pid) elapsed=$elapsed log=$($s.logPath)"
    }
    return ($parts -join '; ')
}

function Resolve-Lane([bool]$isBlender, [string]$argList, [string]$requestedLane, [bool]$exclusiveSwitch, [bool]$importFirst) {
    if ($exclusiveSwitch -or $requestedLane -eq 'exclusive') { return 'exclusive' }
    if ($requestedLane -ne 'auto') { return $requestedLane }
    if ($isBlender) { return 'fast' }
    if ($argList -match '(?i)perf_report\.tscn') { return 'exclusive' }
    if ($argList -match '(?i)(playtest_sim\.tscn.*mode=spire|mode=spire.*playtest_sim\.tscn|--soak\b|soak=1)') { return 'soak' }
    if (-not $importFirst -and $argList -match '(?i)--import(\s|$)' -and $argList -notmatch '\.tscn') { return 'fast' }
    return 'general'
}

function Get-JobPriority([string]$resolvedLane) {
    if ($resolvedLane -eq 'soak') { return 'Idle' }
    return 'BelowNormal'
}

function Get-SafeSlug([string]$text) {
    $slug = ($text -replace '[^a-zA-Z0-9._-]+', '-').Trim('-')
    if (-not $slug) { return 'job' }
    if ($slug.Length -gt 40) { return $slug.Substring(0, 40).Trim('-') }
    return $slug
}

function Prune-OldLogs {
    try {
        $old = Get-ChildItem -LiteralPath $LogsDir -Filter '*.log' -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending | Select-Object -Skip $MaxLogFiles
        foreach ($f in $old) { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue }
    } catch { }
}

function Write-HistoryEntry([System.Collections.IDictionary]$entry) {
    $logMutex = $null
    $locked = $false
    try {
        $logMutex = New-Object System.Threading.Mutex($false, $LogMutexName)
        try { $locked = $logMutex.WaitOne(5000) } catch [System.Threading.AbandonedMutexException] { $locked = $true }
        Add-Content -Encoding UTF8 -Path $HistoryFile -Value ($entry | ConvertTo-Json -Compress)
    } catch { } finally {
        if ($locked -and $logMutex) { try { $logMutex.ReleaseMutex() } catch { } }
        if ($logMutex) { $logMutex.Dispose() }
    }
}

function Try-AcquireMutex([System.Threading.Mutex]$m, [int]$timeoutMs) {
    try { return $m.WaitOne($timeoutMs) } catch [System.Threading.AbandonedMutexException] { return $true }
}

# True when one more suite shard may start. The first needs a whole job's worth of RAM above the point where the
# RAM guard stops jobs, or it is stopped at once. One beside another needs that above the reserve, and waits until
# the shard before it has claimed its RAM. Call it inside the admission mutex.
function Test-SuiteRoom([int]$runningShards) {
    if ($runningShards -eq 0) { return (Get-FreeRamBytes) -ge ($EmergencyFreeRamBytes + $MinRamCapBytes) }
    $lastStart = [int64]0
    try { $lastStart = [int64](Get-Content -Raw -LiteralPath $SuiteStartFile -ErrorAction Stop) } catch { }
    if (([DateTime]::UtcNow.Ticks - $lastStart) -lt [TimeSpan]::FromSeconds($SuiteStartGapSeconds).Ticks) { return $false }
    return (Get-FreeRamBytes) -ge ($ReserveRamBytes + $MinRamCapBytes)
}

function Get-BusySlots {
    return @($AllSlotSpecs | Where-Object { Test-MutexBusy $_.Mutex })
}

# True when one more job may start in this lane. Call it inside the admission mutex.
function Test-JobRoom([string]$lane) {
    $busy = @(Get-BusySlots)
    if ($busy.Count -ge $LaneSlots['total']) { return $false }
    if ($Quiet -and $busy.Count -gt $MaxOthersOfQuietJob) { return $false }
    if ($lane -ne 'suite') { return $true }
    # A mutex this process holds itself does not count as busy, so a quiet shard does not hold itself back.
    if (Test-MutexBusy $QuietMutexName) { return $false }
    $shards = @($busy | Where-Object { $_.Lane -eq 'suite' })
    return Test-SuiteRoom $shards.Count
}

# Takes a free slot of the lane and returns its name, or $null when there is none or no room for one more job. The
# admission mutex makes the check and the start one step, so two jobs never take the same room.
function Get-FreeSlot([object[]]$candidates, [string]$lane) {
    $admission = $null
    $admitted = $false
    try {
        $admission = New-Object System.Threading.Mutex($false, $AdmissionMutexName)
        $admitted = Try-AcquireMutex $admission $AdmissionWaitMs
        if (-not $admitted -or -not (Test-JobRoom $lane)) { return $null }
        foreach ($c in $candidates) {
            if (Try-AcquireMutex $c.Mutex 0) {
                $heldMutexes.Add($c.Mutex)
                if ($lane -eq 'suite') { Set-Content -Encoding ASCII -LiteralPath $SuiteStartFile -Value ([DateTime]::UtcNow.Ticks) }
                return $c.Name
            }
        }
        return $null
    } finally {
        if ($admitted) { try { $admission.ReleaseMutex() } catch { } }
        if ($admission) { $admission.Dispose() }
    }
}

if ($Status) {
    $b = Get-DynamicBudget
    Write-Host ("System: CPU busy {0}% | Free RAM {1} GB | Job pool: {2}/{3} threads shared, {4} GB RAM cap per job (max {5} GB)" -f `
        $b.CpuBusyPct, $b.FreeRamGB, $JobThreads, $Logical, $b.RamCapGB, [Math]::Round($MaxRamBytes / 1GB, 1))

    $gateBusy = Test-MutexBusy $GateMutexName
    $legacyBusy = Test-MutexBusy $LegacyMutexName
    Write-Host ("Exclusive gate: {0}" -f $(if ($gateBusy) { 'HELD (draining/running exclusive job)' } else { 'FREE' }))

    Write-Host "`nLanes:"
    foreach ($spec in $AllSlotSpecs) {
        $busy = Test-MutexBusy $spec.Mutex
        $statePath = Get-SlotStatePath $spec.Name
        if ($busy -and (Test-Path -LiteralPath $statePath)) {
            $s = Get-Content -Raw -LiteralPath $statePath | ConvertFrom-Json
            $elapsed = '?'
            try { $elapsed = "{0:N1} min" -f ((Get-Date) - [datetime]::Parse($s.started)).TotalMinutes } catch { }
            Write-Host ("  [{0,-9}] BUSY  '{1}' pid={2} elapsed={3} threads={4} ramCap={5}GB" -f $spec.Name, $s.label, $s.pid, $elapsed, $s.threads, $s.ramLimitGB)
            if ($s.cwd) { Write-Host ("              cwd: {0}" -f $s.cwd) }
            if ($s.logPath) {
                Write-Host ("              log: {0}" -f $s.logPath)
                if ($Tail -gt 0 -and (Test-Path -LiteralPath $s.logPath)) {
                    Write-Host "              --- last $Tail lines ---"
                    Get-Content -LiteralPath $s.logPath -Tail $Tail | ForEach-Object { Write-Host "              $_" }
                }
            }
        } elseif ($busy) {
            Write-Host ("  [{0,-9}] BUSY  (no state metadata)" -f $spec.Name)
        } else {
            Write-Host ("  [{0,-9}] FREE" -f $spec.Name)
        }
    }

    # An exclusive job holds every slot, so counting them says nothing then.
    if (-not $gateBusy) { Write-Host ("`nJobs at once: {0} of {1}" -f @(Get-BusySlots).Count, $LaneSlots['total']) }

    if ($legacyBusy) {
        Write-Host "`nLegacy single-slot mutex: BUSY (pre-lanes caller still running)"
        if (Test-Path -LiteralPath $StateFile) { Get-Content -Raw -LiteralPath $StateFile | Write-Host }
    }
    Write-Host "`nLogs dir: $LogsDir"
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
            $commonGit = git -C $PSScriptRoot rev-parse --path-format=absolute --git-common-dir 2>$null
            if ($commonGit) {
                $searchParents += (Split-Path -Parent (Split-Path -Parent $commonGit))
            }
            foreach ($parent in $searchParents) {
                $known = Join-Path $parent 'Godot_v4.8-stable_win64_console.exe'
                if (Test-Path -LiteralPath $known) { return $known }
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

function Invoke-ManagedProcess(
    [string]$exePath,
    [string]$stepArgs,
    [string]$stepLabel,
    [string]$resolvedLane,
    [string]$slotName,
    [bool]$isBlender,
    [int]$maxMinutes,
    [string]$logPath,
    [string]$jobStartedIso,
    [IO.StreamWriter]$logWriter,
    [string]$userDir = ''
) {
    $budget = Get-DynamicBudget
    if ($isBlender -and $stepArgs -notmatch '(^|\s)(--threads|-t)\s') {
        $stepArgs = "--threads $JobThreads $stepArgs"
    }

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $exePath
    $psi.Arguments = $stepArgs
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.WorkingDirectory = (Get-Location).Path
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = [Text.Encoding]::UTF8
    $psi.StandardErrorEncoding = [Text.Encoding]::UTF8
    if ($userDir) {
        New-Item -ItemType Directory -Force -Path $userDir | Out-Null
        # Godot keeps user:// under %APPDATA%, so this job reads and writes saves and settings of its own.
        $psi.EnvironmentVariables['APPDATA'] = $userDir
    }

    $logWriter.WriteLine("=== [$((Get-Date).ToString('s'))] [$resolvedLane/$slotName] $stepLabel ===")
    $logWriter.WriteLine("CMD: `"$exePath`" $stepArgs")
    $logWriter.WriteLine("CWD: $($psi.WorkingDirectory)")
    if ($userDir) { $logWriter.WriteLine("USERDIR: $userDir") }

    $proc = [System.Diagnostics.Process]::Start($psi)
    try {
        $proc.PriorityClass = Get-JobPriority $resolvedLane
        $proc.ProcessorAffinity = $JobAffinity
    } catch { if (-not $proc.HasExited) { throw } }

    Write-SlotState $slotName @{
        slot       = $slotName
        lane       = $resolvedLane
        label      = $stepLabel
        state      = 'running'
        pid        = $proc.Id
        exe        = $exePath
        cwd        = $psi.WorkingDirectory
        started    = $jobStartedIso
        updated    = (Get-Date).ToString('s')
        threads    = $JobThreads
        ramLimitGB = $budget.RamCapGB
        logPath    = $logPath
    }
    Write-Host "Running '$stepLabel' [$resolvedLane/$slotName] (pid $($proc.Id)) on $JobThreads/$Logical shared threads (CPU $($budget.CpuBusyPct)% busy, RAM cap $($budget.RamCapGB) GB, Free $($budget.FreeRamGB) GB)."
    Write-Host "Log: $logPath"

    $outTask = $proc.StandardOutput.ReadLineAsync()
    $errTask = $proc.StandardError.ReadLineAsync()
    $runTime = [System.Diagnostics.Stopwatch]::StartNew()
    $lastRamCheck = $runTime.Elapsed.TotalMilliseconds

    while ($true) {
        $didIO = $false
        if ($null -ne $outTask -and $outTask.IsCompleted) {
            $didIO = $true
            $line = $null
            try { $line = $outTask.GetAwaiter().GetResult() } catch { $outTask = $null }
            if ($null -ne $outTask) {
                if ($null -eq $line) {
                    $outTask = $null
                } else {
                    [Console]::Out.WriteLine($line)
                    $logWriter.WriteLine($line)
                    $outTask = $proc.StandardOutput.ReadLineAsync()
                }
            }
        }
        if ($null -ne $errTask -and $errTask.IsCompleted) {
            $didIO = $true
            $line = $null
            try { $line = $errTask.GetAwaiter().GetResult() } catch { $errTask = $null }
            if ($null -ne $errTask) {
                if ($null -eq $line) {
                    $errTask = $null
                } else {
                    [Console]::Error.WriteLine($line)
                    $logWriter.WriteLine("[stderr] $line")
                    $errTask = $proc.StandardError.ReadLineAsync()
                }
            }
        }

        if ($proc.HasExited -and $null -eq $outTask -and $null -eq $errTask) {
            break
        }

        if (-not $proc.HasExited -and $runTime.Elapsed.TotalMinutes -ge $maxMinutes) {
            $msg = "'$stepLabel' ran longer than $maxMinutes min and was stopped. Check $logPath for a parse error or a missing quit()."
            Write-Warning $msg
            $logWriter.WriteLine("=== TIMEOUT: $msg ===")
            & taskkill /PID $proc.Id /T /F | Out-Null
            return 124
        }

        if (-not $proc.HasExited -and ($runTime.Elapsed.TotalMilliseconds - $lastRamCheck) -ge 2000) {
            $lastRamCheck = $runTime.Elapsed.TotalMilliseconds
            $live = Get-DynamicBudget
            $tree = @($proc.Id) + @(Get-CimInstance Win32_Process -Filter "ParentProcessId=$($proc.Id)" -ErrorAction SilentlyContinue | ForEach-Object { $_.ProcessId })
            $ws = [int64]0
            foreach ($id in $tree) { $p = Get-Process -Id $id -ErrorAction SilentlyContinue; if ($p) { $ws += $p.WorkingSet64 } }
            if ($ws -gt $live.RamCapBytes -or $live.FreeRamBytes -lt $EmergencyFreeRamBytes) {
                $msg = "'$stepLabel' hit RAM safety boundary (job $([Math]::Round($ws / 1GB, 2)) GB / cap $($live.RamCapGB) GB, system free $($live.FreeRamGB) GB). Stopping to keep PC responsive."
                Write-Warning $msg
                $logWriter.WriteLine("=== RAM GUARD: $msg ===")
                & taskkill /PID $proc.Id /T /F | Out-Null
                return 137
            }
        }

        if (-not $didIO) {
            Start-Sleep -Milliseconds 100
        }
    }

    $proc.WaitForExit()
    $logWriter.WriteLine("=== [$((Get-Date).ToString('s'))] EXIT $($proc.ExitCode) ===")
    return $proc.ExitCode
}

$exePath = Resolve-Tool $Exe
$isBlender = [IO.Path]::GetFileNameWithoutExtension($exePath) -match '^blender'
$resolvedLane = Resolve-Lane $isBlender $ArgList $Lane ([bool]$Exclusive) ([bool]$ImportFirst)

$heldMutexes = New-Object System.Collections.Generic.List[System.Threading.Mutex]
$gateMutex = New-Object System.Threading.Mutex($false, $GateMutexName)
$slotName = $null
$logPath = $null
$logWriter = $null
$queuedAt = Get-Date
$startedAt = $null
$jobExit = $null
$deadline = $queuedAt.AddMinutes($WaitMinutes)

try {
    $reportedWait = $false
    if ($resolvedLane -eq 'exclusive') {
        $remainingMs = [int][Math]::Max(0, ($deadline - (Get-Date)).TotalMilliseconds)
        $gateHeld = Try-AcquireMutex $gateMutex 0
        if (-not $gateHeld) {
            Write-WaitingState $resolvedLane
            $gateHeld = Try-AcquireMutex $gateMutex $remainingMs
        }
        if (-not $gateHeld) {
            $jobExit = 75
            [Console]::Error.WriteLine("Timed out waiting for exclusive gate ($WaitMinutes min).")
            exit 75
        }
        $heldMutexes.Add($gateMutex)
        foreach ($spec in $AllSlotSpecs) {
            $m = New-Object System.Threading.Mutex($false, $spec.Mutex)
            $remainingMs = [int][Math]::Max(0, ($deadline - (Get-Date)).TotalMilliseconds)
            if (-not (Try-AcquireMutex $m 0)) {
                if (-not $reportedWait) {
                    Write-WaitingState $resolvedLane
                    Write-Host "Exclusive job '$Label' draining active lanes (up to $WaitMinutes min): $(Format-ActiveSummary)"
                    $reportedWait = $true
                }
                if (-not (Try-AcquireMutex $m $remainingMs)) {
                    $m.Dispose()
                    $jobExit = 75
                    [Console]::Error.WriteLine("Timed out draining lane '$($spec.Name)' for exclusive job.")
                    exit 75
                }
            }
            $heldMutexes.Add($m)
        }
        $slotName = 'exclusive'
    } else {
        $candidates = @($AllSlotSpecs | Where-Object { $_.Lane -eq $resolvedLane })
        $candidateMutexes = @()
        foreach ($spec in $candidates) {
            $candidateMutexes += [pscustomobject]@{
                Name  = $spec.Name
                Mutex = New-Object System.Threading.Mutex($false, $spec.Mutex)
            }
        }
        $quietMutex = if ($Quiet) { New-Object System.Threading.Mutex($false, $QuietMutexName) }
        try {
            while ($true) {
                $remainingMs = [int][Math]::Max(0, ($deadline - (Get-Date)).TotalMilliseconds)
                if ($remainingMs -le 0) {
                    $jobExit = 75
                    [Console]::Error.WriteLine("Timed out waiting for lane '$resolvedLane' ($WaitMinutes min).")
                    exit 75
                }
                $gateFree = Try-AcquireMutex $gateMutex ([Math]::Min(250, $remainingMs))
                if ($gateFree) {
                    try { $gateMutex.ReleaseMutex() } catch { }
                    if ($Quiet -and -not $heldMutexes.Contains($quietMutex) -and (Try-AcquireMutex $quietMutex 0)) {
                        $heldMutexes.Add($quietMutex)
                    }
                    if (-not $Quiet -or $heldMutexes.Contains($quietMutex)) {
                        $slotName = Get-FreeSlot $candidateMutexes $resolvedLane
                        if ($slotName) { break }
                    }
                }
                if (-not $reportedWait) {
                    $why = if ($resolvedLane -eq 'suite') { 'has no room (jobs or free RAM)' } else { 'has no room' }
                    Write-WaitingState $resolvedLane
                    Write-Host "Lane '$resolvedLane' $why for '$Label' (waiting up to $WaitMinutes min). Active: $(Format-ActiveSummary)"
                    $reportedWait = $true
                }
                Start-Sleep -Milliseconds $(if ($resolvedLane -eq 'suite') { $SuitePollMs } else { 250 })
            }
        } finally {
            foreach ($c in $candidateMutexes) {
                if (-not $heldMutexes.Contains($c.Mutex)) { $c.Mutex.Dispose() }
            }
        }
    }

    Clear-WaitingState
    $startedAt = Get-Date
    $jobStartedIso = $startedAt.ToString('s')
    $stamp = $startedAt.ToString('yyyyMMdd-HHmmss')
    $slug = Get-SafeSlug $Label
    $logPath = Join-Path $LogsDir "$stamp-$slotName-$slug.log"
    Prune-OldLogs
    $logWriter = New-Object System.IO.StreamWriter($logPath, $true, [Text.UTF8Encoding]::new($false))
    $logWriter.AutoFlush = $true

    if (-not $isBlender -and (& (Join-Path $PSScriptRoot 'seed-godot-cache.ps1')) -eq 'seeded') {
        # The copied cache may come from another branch, so an import has to bring it up to date first.
        $ImportFirst = $ArgList -notmatch '(?i)--import(\s|$)'
    }

    if ($ImportFirst) {
        if ($isBlender) {
            Write-Warning '-ImportFirst only applies to Godot; skipping import step for Blender.'
        } else {
            $stampFile = Join-Path (Get-Location).Path '.godot\import-stamp'
            $fingerprint = & (Join-Path $PSScriptRoot 'import-fingerprint.ps1')
            # A different Godot version imports differently, so the executable is part of the stamp.
            $stamp = "$exePath $fingerprint"
            if ($fingerprint -and (Test-Path -LiteralPath $stampFile) -and (Get-Content -Raw -LiteralPath $stampFile).Trim() -eq $stamp) {
                Write-Host 'Nothing changed since the last import, so it is skipped.'
            } else {
                $importExit = Invoke-ManagedProcess $exePath '--headless --path . --import' "$Label (import)" $resolvedLane $slotName $false $MaxMinutes $logPath $jobStartedIso $logWriter
                if ($importExit -ne 0) {
                    $jobExit = $importExit
                    exit $importExit
                }
                # Taken before the import: a file edited while it ran is imported again next time.
                if ($fingerprint) { Set-Content -Encoding UTF8 -LiteralPath $stampFile -Value $stamp }
            }
        }
    }

    # Resolved here: the job's working directory is not always PowerShell's.
    $userDirPath = if ($UserDir) { $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($UserDir) } else { '' }
    $jobExit = Invoke-ManagedProcess $exePath $ArgList $Label $resolvedLane $slotName $isBlender $MaxMinutes $logPath $jobStartedIso $logWriter $userDirPath
    exit $jobExit
} finally {
    Clear-WaitingState
    if ($logWriter) {
        try { $logWriter.Dispose() } catch { }
    }
    try {
        $endedAt = Get-Date
        $waitEnd = if ($startedAt) { $startedAt } else { $endedAt }
        $entry = [ordered]@{
            label    = $Label
            lane     = $resolvedLane
            slot     = $slotName
            exe      = [IO.Path]::GetFileNameWithoutExtension($exePath)
            queued   = $queuedAt.ToString('s')
            started  = if ($startedAt) { $startedAt.ToString('s') } else { $null }
            finished = $endedAt.ToString('s')
            waitMin  = [Math]::Round(($waitEnd - $queuedAt).TotalMinutes, 2)
            runMin   = if ($startedAt) { [Math]::Round(($endedAt - $startedAt).TotalMinutes, 2) } else { 0 }
            exit     = $jobExit
            logPath  = $logPath
        }
        Write-HistoryEntry $entry
    } catch { }
    if ($slotName) {
        Clear-SlotState $slotName $Label $logPath
    }
    for ($i = $heldMutexes.Count - 1; $i -ge 0; $i--) {
        $m = $heldMutexes[$i]
        try { $m.ReleaseMutex() } catch { }
        if ($m -ne $gateMutex) {
            try { $m.Dispose() } catch { }
        }
    }
    if ($gateMutex) {
        try { $gateMutex.Dispose() } catch { }
    }
}
