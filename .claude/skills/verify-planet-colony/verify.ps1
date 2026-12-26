# Drives Mossfall Colony for verification through tools/local-compute.ps1 (the repo's compute-slot wrapper).
#   verify.ps1 doctor
#   verify.ps1 tests [-Areas hud,minimap]        headless test runner; smoke always runs; no -Areas = every area
#   verify.ps1 tests -Tests power_poles          only those _test_ functions, without smoke; the fastest check
#   verify.ps1 suite [-Tier core] [-Shards 4]    every area as shards side by side in the `suite` lane; -Areas narrows it.
#                                                It skips the areas that already passed on the same files; -NoSkip runs them too
#   -Affected (tests, suite) takes the areas from tools/affected_areas.py for what this checkout changed since origin/main
#   verify.ps1 shot  -Name <label> [-ShotArgs "seed=42 mine=right ..."]   one rendered capture of the real game
#   verify.ps1 watch                             how far every local job on this PC is, whoever started it; Ctrl+C stops
# While a job runs, a terminal shows its area, percentage and time left; redirected output gets one line a minute.
# Evidence (PNG + the Godot log copy) goes to %LOCALAPPDATA%\planet-colony-survivor\verify\<run>\ and is never cleaned up.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('doctor', 'tests', 'suite', 'shot', 'watch')][string]$Cmd,
    [string]$Areas = '',
    [string]$Tests = '',
    [switch]$Affected,
    [ValidateSet('all', 'core', 'features', 'art', 'sweeps')][string]$Tier = 'all',  # suite: the tier to run
    [int]$Shards = 0,       # suite: at most this many parts; 0 = one per slot of the `suite` lane
    [switch]$NoSkip,        # suite: also run the areas that already passed on the same files
    [string]$Name = 'shot',
    [string]$ShotArgs = ''  # space-separated key=value pairs for tests/screenshot.gd, in one quoted string
)
$ErrorActionPreference = 'Stop'
$Repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
$Compute = Join-Path $Repo 'tools\local-compute.ps1'
$AreaKeys = Join-Path $Repo 'tools\area_keys.py'
$PassStore = Join-Path $env:LOCALAPPDATA 'planet-colony-survivor\area-passes.sqlite'  # shared by all worktrees
$EvidenceRoot = Join-Path $env:LOCALAPPDATA 'planet-colony-survivor\verify'
$CompletedMarker = 'ALL PASSED'     # printed by tests/test_runner.gd when no check failed
$ScriptErrorMarker = 'SCRIPT ERROR' # Godot prints this when a script aborts; the test runner can still say ALL PASSED
$SlotBusyExit = 75                   # local-compute.ps1 exit code when it could not get a slot in time
$FailLine = '^\[stderr\]\s+FAIL '     # a failed check in a job log, e.g. "[stderr]   FAIL spawn is open land"
# The test runner's list of areas to repeat, e.g. "FAILED AREAS: prediction,requests". It prints none when something
# failed outside an area, e.g. a script that did not load, because repeating areas would then clear a real failure.
$FailedAreasLine = '(?m)^FAILED AREAS: (\S+)\s*$'
$ChecksFailedExit = 1                # the test runner's exit code after a full run with failures; a crash has another
# Short on purpose: a co-op test nests its client's user folder inside its own, and a Windows path ends at 260 characters.
$UserDirRoot = Join-Path $env:LOCALAPPDATA 'planet-colony-survivor\u'
$UserDirKeepHours = 24               # longer than any run lasts, so an older folder is from a run stopped from outside
$QuietAreas = @('place_stroke')    # frame-time checks that a suite of several shards cannot hold, see Invoke-SuiteJobs
$ShardMaxMinutes = 120               # one shard holding every area takes about an hour on the owner's PC
$ShardWaitMinutes = 240              # on a PC short of RAM the shards run one after another
$PollSeconds = 1
$WatchLabelWidth = 30
$WaitingStep = 'waiting for room on this PC (jobs or free RAM)'
$StateDir = Join-Path $env:LOCALAPPDATA 'planet-colony-survivor'  # local-compute.ps1 keeps its job records here
. (Join-Path $Repo 'tools\job-progress.ps1')

function Find-Godot {
    if ($env:GODOT_EXE) { return $env:GODOT_EXE }
    $common = git -C $Repo rev-parse --path-format=absolute --git-common-dir
    $mainCheckoutParent = Split-Path -Parent (Split-Path -Parent $common)  # folder that holds the main checkout and the Godot exe
    $hit = Get-ChildItem -LiteralPath $mainCheckoutParent -Filter 'Godot_v*-stable_win64_console.exe' -ErrorAction SilentlyContinue |
        Sort-Object Name -Descending | Select-Object -First 1
    if ($hit) { return $hit.FullName }
    throw 'Cannot find Godot. Set GODOT_EXE to Godot_v4.8-stable_win64_console.exe.'
}

# Two strings like "a,b": the areas a suite run has to run, and those it skips because they passed on the same files.
function Get-SuitePlan([string]$GodotVersion, [string]$KeysFile) {
    # An empty string would get lost on the way to Python, so -Areas is only passed when there is one.
    $more = @(if ($Areas) { "--areas=$Areas" }) + @(if ($NoSkip) { '--no-skip' })
    & python $AreaKeys $GodotVersion --store $PassStore --keys $KeysFile --plan --tier $Tier @more
    if ($LASTEXITCODE -ne 0) { throw 'tools/area_keys.py failed; see above.' }
}

function Save-PassedAreas([string]$GodotVersion, [string]$KeysFile, [object[]]$Jobs, [string]$EvidenceDir) {
    $logs = @($Jobs | ForEach-Object { Join-Path $EvidenceDir "$($_.Key).log" } | Where-Object { Test-Path -LiteralPath $_ })
    if (-not $logs) { return }
    & python $AreaKeys $GodotVersion --store $PassStore --keys $KeysFile --record $logs | ForEach-Object { Write-Host $_ }
    if ($LASTEXITCODE -ne 0) { Write-Warning 'tools/area_keys.py could not store the passed areas; the next run repeats them.' }
}

# Starts local-compute.ps1 and returns at once. $Title names the job in the output and its files in the evidence. $More
# holds further arguments; Start-Process joins them with spaces, so the ones that hold a space carry their own quotes.
function Start-ComputeJob([string]$Title, [string]$Label, [string]$GodotArgs, [string]$EvidenceDir, [string[]]$More) {
    $key = ($Title -split '/')[0] -replace ' ', '-'
    $out = Join-Path $EvidenceDir "$key.out"
    $computeArgs = @('-NoProfile', '-File', "`"$Compute`"", '-Label', "`"$Label`"", '-Exe', 'godot', '-ArgList', "`"$GodotArgs`"") + $More
    $process = Start-Process powershell -ArgumentList $computeArgs -WorkingDirectory $Repo -NoNewWindow -PassThru `
        -RedirectStandardOutput $out -RedirectStandardError "$out.err"
    $null = $process.Handle  # Windows PowerShell only keeps the exit code of a process whose handle it has read
    return [pscustomobject]@{ Title = $Title; Key = $key; Process = $process; Out = $out; UserDir = ''
        Done = $false; Exit = -1; Passed = $false; FailedAreas = @() }
}

function Get-ComputeJobProgress([object]$Job) {
    $out = Read-SharedText $Job.Out ([Console]::OutputEncoding)
    if ($out -match '(?m)^Log: (.+?)\r?$') { return Get-JobProgress $Matches[1] }
    $step = if ($out -match "(?m)^(Lane|Exclusive job) '") { $WaitingStep } else { 'starting' }
    return [pscustomobject]@{ Step = $step; Fraction = $null; SecondsLeft = $null; Failed = 0 }
}

# Shows how far the open jobs are.
function Show-JobsProgress([object[]]$Jobs, [object[]]$Open, [TimeSpan]$Elapsed) {
    $states = @($Open | ForEach-Object { [pscustomobject]@{ Title = $_.Title; Progress = Get-ComputeJobProgress $_ } })
    $summary = '{0:N1} min so far' -f $Elapsed.TotalMinutes
    if ($Jobs.Count -gt 1) {
        $summary += ", $($Jobs.Count - $Open.Count) of $($Jobs.Count) done"
        # The parts run side by side, so the slowest one says how long the whole takes.
        $left = @($states | Where-Object { $null -ne $_.Progress.SecondsLeft } | ForEach-Object { $_.Progress.SecondsLeft })
        if ($left.Count -eq $Open.Count) { $summary += ', ' + (Format-TimeLeft ($left | Measure-Object -Maximum).Maximum) }
    }
    $rows = @($summary) + @($states | ForEach-Object { '  {0,-10} {1}' -f $_.Title, (Format-JobProgress $_.Progress) })
    $line = "$summary | " + (@($states | ForEach-Object { "$($_.Title): $(Format-JobProgress $_.Progress -NoBar)" }) -join ' | ')
    Show-Progress $rows $line
}

# Waits for the jobs, shows how far they are, and calls $OnDone with each one that finished; that sets its Done.
function Wait-ComputeJobs([object[]]$Jobs, [scriptblock]$OnDone) {
    $watch = [Diagnostics.Stopwatch]::StartNew()
    while ($true) {
        foreach ($job in @($Jobs | Where-Object { -not $_.Done -and $_.Process.HasExited })) {
            Clear-Progress
            & $OnDone $job
        }
        $open = @($Jobs | Where-Object { -not $_.Done })
        if (-not $open) { return }
        # The display never stops a run, e.g. in a terminal that cannot move its cursor.
        try { Show-JobsProgress $Jobs $open $watch.Elapsed } catch { Write-Verbose "no progress shown: $_" }
        Start-Sleep -Seconds $PollSeconds
    }
}

# Runs one job to its end, then prints everything it said.
function Invoke-Compute([string]$Title, [string]$Label, [string]$GodotArgs, [string]$EvidenceDir, [string[]]$More = @()) {
    $job = Start-ComputeJob $Title $Label $GodotArgs $EvidenceDir (@('-ImportFirst') + $More)
    Wait-ComputeJobs @($job) { param($done) $done.Done = $true }
    $said = Read-SharedText $job.Out ([Console]::OutputEncoding)
    Write-Host $said.TrimEnd()
    [Console]::Error.Write((Read-SharedText "$($job.Out).err" ([Console]::OutputEncoding)))
    Remove-Item -LiteralPath $job.Out, "$($job.Out).err" -Force -ErrorAction SilentlyContinue
    $log = if ($said -match '(?m)^Log: (.+?)\r?$') { $Matches[1] } else { $null }
    return [pscustomobject]@{ Exit = $job.Process.ExitCode; Log = $log }
}

# The records of local-compute.ps1 in one folder whose process still runs. A job stopped from outside leaves its record,
# and another process can get its id. A record can also be half-written; it is then left out.
function Get-JobRecords([string]$Folder) {
    foreach ($file in Get-ChildItem -LiteralPath (Join-Path $StateDir $Folder) -Filter '*.json' -ErrorAction SilentlyContinue) {
        try {
            $record = Read-SharedText $file.FullName | ConvertFrom-Json
            if ($record.state -eq 'idle') { continue }
            $process = Get-Process -Id $record.pid
            $same = if ($record.procStart) { [string]$process.StartTime.ToFileTimeUtc() -eq $record.procStart } else { $process.Path -eq $record.exe }
            if ($same) { $record }
        } catch { continue }
    }
}

function Format-WatchRow([object]$Record, [string]$Since, [string]$State) {
    $label = $Record.label
    if ($label.Length -gt $WatchLabelWidth) { $label = $label.Substring(0, $WatchLabelWidth - 3) + '...' }
    return "{0,-$WatchLabelWidth} {1,5:N1} min  {2}" -f $label, ((Get-Date) - [datetime]::Parse($Since)).TotalMinutes, $State
}

function Get-WatchRows([hashtable]$Checkouts) {
    foreach ($record in Get-JobRecords 'slots') {
        if (-not $Checkouts.ContainsKey($record.cwd)) {
            $branch = git -C $record.cwd branch --show-current
            $Checkouts[$record.cwd] = if ($branch) { $branch } else { Split-Path -Leaf $record.cwd }
        }
        Format-WatchRow $record $record.started "$(Format-JobProgress (Get-JobProgress $record.logPath))  ($($Checkouts[$record.cwd]))"
    }
    foreach ($record in Get-JobRecords 'waiting') { Format-WatchRow $record $record.queued $WaitingStep }
}

function New-EvidenceDir {
    # The process id keeps two runs started in the same second apart.
    $dir = Join-Path $EvidenceRoot ((Get-Date).ToString('yyyyMMdd-HHmmss') + '-' + $Name + '-' + $PID)
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    return $dir
}

# A new, empty folder to be one test run's user://. Runs at the same time would otherwise share their saves, and
# the owner's own settings file would change what a test sees. The caller removes it after the run.
function New-UserDir {
    # A run stopped from outside, e.g. by its caller's time limit, could not remove its own folder.
    Get-ChildItem -LiteralPath $UserDirRoot -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.CreationTime -lt (Get-Date).AddHours(-$UserDirKeepHours) } |
        Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
    $userDir = Join-Path $UserDirRoot ([Guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Force -Path $userDir | Out-Null
    return $userDir
}

function Test-RunPassed([int]$Exit, [string]$Text) {
    return ($Exit -eq 0) -and $Text.Contains($CompletedMarker) -and -not $Text.Contains($ScriptErrorMarker)
}

# Starts one job of a suite run in the `suite` lane and returns at once. $Title is "shard 3/6" or "retry": it names
# the job in the output, its lane label (suite 3/6) and its files in the evidence (shard-3.log). -Quiet starts it once
# the PC is quiet, see local-compute.ps1.
function Start-SuiteJob([string]$Title, [string]$Picks, [string]$EvidenceDir, [switch]$Quiet) {
    $userDir = New-UserDir
    $more = @('-Lane', 'suite', '-UserDir', "`"$userDir`"", '-WaitMinutes', $ShardWaitMinutes, '-MaxMinutes', $ShardMaxMinutes)
    if ($Quiet) { $more += '-Quiet' }
    $job = Start-ComputeJob $Title "suite $($Title -replace '^shard ', '')" `
        "--headless --path . res://tests/test_runner.tscn --fixed-fps 60 -- $Picks" $EvidenceDir $more
    $job.UserDir = $userDir
    return $job
}

# Runs the areas of a suite as jobs, stores the passes and returns the jobs that decide the result, with the areas that
# had to run again. Checks against the clock (frame budgets, co-op clocks) can fail when shards crowd the CPU. So an
# area with a failure runs once more on a quiet PC, and only a failure there too fails the suite. $QuietAreas fail there
# nearly always: two or more shards leave them out, and they run once, in that same quiet job.
function Invoke-SuiteJobs([string]$ToRun, [int]$Shards, [string]$Tier, [string]$GodotVersion, [string]$KeysFile, [string]$EvidenceDir) {
    $areas = @($ToRun -split ',')
    $Shards = [Math]::Max(1, [Math]::Min($Shards, $areas.Count - 1))  # smoke runs in every shard
    $held = @()
    if ($Shards -ge 2) {
        $held = @($areas | Where-Object { $_ -in $QuietAreas })
        $areas = @($areas | Where-Object { $_ -notin $QuietAreas })
        $Shards = [Math]::Max(1, [Math]::Min($Shards, $areas.Count - 1))
    }
    $picks = "tier=$Tier area=$($areas -join ',')"
    $jobs = @(foreach ($index in 1..$Shards) { Start-SuiteJob "shard $index/$Shards" "$picks shard=$index/$Shards" $EvidenceDir })
    Write-Host "suite: $Shards shards ($picks) started; a shard waits while the PC is full (jobs or free RAM)"
    Wait-ComputeJobs $jobs { param($done) Complete-SuiteJob $done $EvidenceDir }
    Save-PassedAreas $GodotVersion $KeysFile $jobs $EvidenceDir
    $failedJobs = @($jobs | Where-Object { -not $_.Passed })
    $retried = @()
    # A shard that failed without a failed check (crash, parse error, no slot) is not run again.
    if ($failedJobs -and -not ($failedJobs | Where-Object { -not $_.FailedAreas })) {
        $retried = @($failedJobs | ForEach-Object { $_.FailedAreas } | Select-Object -Unique)
        $jobs = @($jobs | Where-Object { $_.Passed })
    }
    $quiet = @($held + $retried | Select-Object -Unique)
    if ($quiet) {
        Write-Host "quiet: $($quiet -join ',') once, when at most 2 other jobs run"
        $job = Start-SuiteJob 'quiet' "tier=$Tier area=$($quiet -join ',')" $EvidenceDir -Quiet
        Wait-ComputeJobs @($job) { param($done) Complete-SuiteJob $done $EvidenceDir }
        Save-PassedAreas $GodotVersion $KeysFile @($job) $EvidenceDir
        $jobs = @($jobs) + $job
    }
    return [pscustomobject]@{ Jobs = $jobs; Retried = $retried }
}

# Takes in a finished job: copies its log to the evidence, says how it went and removes what only the run needed.
function Complete-SuiteJob([object]$Job, [string]$EvidenceDir) {
    $Job.Done = $true
    $Job.Exit = $Job.Process.ExitCode
    $logLine = Get-Content -LiteralPath $Job.Out | Where-Object { $_ -like 'Log: *' } | Select-Object -First 1
    $text = ''
    if ($logLine) {
        $log = Join-Path $EvidenceDir "$($Job.Key).log"
        Copy-Item -LiteralPath $logLine.Substring(5) -Destination $log
        $text = Get-Content -LiteralPath $log -Raw
    }
    $Job.Passed = Test-RunPassed $Job.Exit $text
    $state = if ($Job.Passed) { 'PASS' } elseif ($Job.Exit -eq $SlotBusyExit) { 'no compute slot; nothing ran' } else { "FAIL (exit $($Job.Exit))" }
    Write-Host "$($Job.Title): $state"
    if (-not $Job.Passed -and $text) {
        $lines = $text -split "`n"
        $failed = @($lines | Where-Object { $_ -match $FailLine })
        if ($Job.Exit -eq $ChecksFailedExit -and -not $text.Contains($ScriptErrorMarker) -and $text -match $FailedAreasLine) { $Job.FailedAreas = $Matches[1] -split ',' }
        # Without a failed check the end of the log says why, e.g. a parse error or an unknown area.
        if (-not $failed) { $failed = @($text.TrimEnd() -split "`n" | Select-Object -Last 5) }
        $failed | ForEach-Object { Write-Host "  $($_.TrimEnd())" }
    }
    Remove-Item -LiteralPath $Job.UserDir -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $Job.Out, "$($Job.Out).err" -Force -ErrorAction SilentlyContinue
}

if ($Affected) {
    if ($Areas -or $Tests) { throw '-Affected picks the areas itself; drop -Areas and -Tests.' }
    if ($Cmd -notin 'tests', 'suite') { throw '-Affected goes with -Cmd tests or suite.' }
    $picked = & python (Join-Path $Repo 'tools\affected_areas.py') --changed
    if ($LASTEXITCODE -ne 0) { throw 'tools/affected_areas.py failed; see above.' }
    Write-Host "affected areas: $picked"
    if ($picked -eq 'none') { Write-Host 'RESULT: PASS (no changed file can reach the game; nothing ran)'; exit 0 }
    if ($picked -ne 'all') { $Areas = $picked }
    elseif ($Cmd -eq 'tests') { throw 'The changes need the whole suite: use -Cmd suite.' }
}

switch ($Cmd) {
    'doctor' {
        $godot = Find-Godot
        Write-Host "godot:    $godot ($(& $godot --version))"
        Write-Host "repo:     $Repo @ $(git -C $Repo rev-parse --short HEAD) (dirty files: $((git -C $Repo status --porcelain | Measure-Object).Count))"
        Write-Host "imported: $(Test-Path (Join-Path $Repo '.godot\imported'))  (false: the first run imports, about a minute)"
        & powershell -NoProfile -File $Compute -Status
    }
    'watch' {
        $checkouts = @{}
        do {
            $rows = @(Get-WatchRows $checkouts)
            if (-not $rows) { $rows = @('No local job is running.') }
            if ($IsTerminal) { Show-Progress $rows; Start-Sleep -Seconds $PollSeconds } else { $rows | ForEach-Object { Write-Host $_ } }
        } while ($IsTerminal)
    }
    'tests' {
        if (-not $PSBoundParameters.ContainsKey('Name')) { $Name = 'tests' }
        $dir = New-EvidenceDir
        $picks = @()
        if ($Areas) { $picks += "area=$Areas" }
        if ($Tests) { $picks += "test=$Tests" }
        $areaArg = if ($picks) { " -- $picks" } else { '' }
        $userDir = New-UserDir
        $run = Invoke-Compute 'tests' "verify tests $Areas$Tests" "--headless --path . res://tests/test_runner.tscn --fixed-fps 60$areaArg" $dir @('-UserDir', "`"$userDir`"")
        Remove-Item -LiteralPath $userDir -Recurse -Force -ErrorAction SilentlyContinue
        if ($run.Log) { Copy-Item $run.Log (Join-Path $dir 'tests.log') }
        $text = if ($run.Log) { Get-Content $run.Log -Raw } else { '' }
        $passed = Test-RunPassed $run.Exit $text
        Write-Host "evidence: $dir"
        if ($run.Exit -eq $SlotBusyExit) { Write-Host 'RESULT: no compute slot; nothing ran'; exit $SlotBusyExit }
        Write-Host ("RESULT: " + $(if ($passed) { 'PASS' } else { 'FAIL' }))
        exit $(if ($passed) { 0 } else { 1 })
    }
    'suite' {
        if ($Tests) { throw '-Tests picks single tests, which run as one job: use -Cmd tests.' }
        if (-not $PSBoundParameters.ContainsKey('Name')) { $Name = 'suite' }
        $dir = New-EvidenceDir
        $watch = [Diagnostics.Stopwatch]::StartNew()
        $env:GODOT_EXE = Find-Godot  # so that the jobs run the executable whose version is in the keys
        $godotVersion = (Get-Item -LiteralPath $env:GODOT_EXE).VersionInfo.ProductVersion  # read without starting Godot
        $keysFile = Join-Path $dir 'keys.txt'
        $toRun, $skipped = Get-SuitePlan $godotVersion $keysFile
        if ($toRun) {
            # One import before the shards: they share .godot, and two imports at once would damage it. `--version` is the
            # cheapest thing to run after it.
            $import = Invoke-Compute 'import' 'suite import' '--version' $dir @('-Lane', 'fast')
            if ($import.Exit -ne 0) {
                Write-Host "RESULT: FAIL (import, exit $($import.Exit))"
                exit $(if ($import.Exit -eq $SlotBusyExit) { $SlotBusyExit } else { 1 })
            }
            $toRun, $skipped = Get-SuitePlan $godotVersion $keysFile  # again: an import can write .uid and .import files
        }
        if ($skipped) { Write-Host "skipped, passed before on the same files: $($skipped -replace ',', ', ')" }
        if (-not $toRun) {
            Write-Host ("suite: {0:N1} min" -f $watch.Elapsed.TotalMinutes)
            Write-Host 'RESULT: PASS (every area passed before on the same files; nothing ran)'
            exit 0
        }
        if ($Shards -le 0) { $Shards = [int](& powershell -NoProfile -File $Compute -SlotsOf suite) }
        $suite = Invoke-SuiteJobs $toRun $Shards $Tier $godotVersion $keysFile $dir
        $jobs = $suite.Jobs
        $retried = $suite.Retried
        Write-Host ("suite: {0:N1} min" -f $watch.Elapsed.TotalMinutes)
        Write-Host "evidence: $dir"
        if ($jobs | Where-Object { $_.Exit -eq $SlotBusyExit }) { Write-Host 'RESULT: a shard got no compute slot; run it again'; exit $SlotBusyExit }
        $passed = -not ($jobs | Where-Object { -not $_.Passed })
        $note = if ($passed -and $retried) { " (failed beside the other shards, passed on a quiet PC: $($retried -join ', '))" } else { '' }
        Write-Host ("RESULT: " + $(if ($passed) { 'PASS' } else { 'FAIL' }) + $note)
        exit $(if ($passed) { 0 } else { 1 })
    }
    'shot' {
        $dir = New-EvidenceDir
        $png = Join-Path $dir "$Name.png"
        $argText = $ShotArgs
        # A rendered window is needed: headless Godot writes no pixels. fixed-fps keeps frame counts reproducible.
        $run = Invoke-Compute 'shot' "verify shot $Name" "--path . --resolution 1600x900 --fixed-fps 60 res://tests/screenshot.tscn -- out=$png $argText" $dir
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
