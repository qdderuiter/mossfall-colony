# How far a local job is, read from the log that local-compute.ps1 writes while the job runs. Dot-source it.
#   Get-JobProgress <log>    the step, the share done and the seconds left of one job
#   Format-JobProgress       that as one line, e.g. "[########------------]   41%  2/3 requests  about 3 min left"
#   Show-Progress            keeps a block of such lines up to date in a terminal, or prints a line a minute elsewhere

# How much longer an area takes here than tests/test_runner.gd expects, per lane: the median of 2,100 jobs on the
# owner's PC (2026-12-26). One job can be off by a factor of two, so the areas it finished correct this.
$PaceOfLane = @{ suite = 1.5; general = 1.1 }
$BarWidth = 20
$HistoryFile = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'planet-colony-survivor\compute-history.jsonl'  # local-compute.ps1 writes it
$CaptureSample = 30                  # the median of this many earlier captures says how long the next one takes
$script:CaptureSeconds = @{}         # per history file; it is large, so one process reads it once
$PlainLineSeconds = 60               # output that is not a terminal is mostly an agent's, which pays for every line
$IsTerminal = -not [Console]::IsOutputRedirected
$script:ShownRows = 0                # rows of the block that is on the screen now
$script:LastPlainLine = Get-Date

function Read-SharedText([string]$Path, [Text.Encoding]$Encoding = [Text.Encoding]::UTF8) {
    $stream = New-Object IO.FileStream($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
    $reader = New-Object IO.StreamReader($stream, $Encoding)
    try { return $reader.ReadToEnd() } finally { $reader.Dispose() }
}

# How long a capture of verify.ps1 takes on this PC, or 0 when none has passed yet.
function Get-CaptureSeconds([string]$Path) {
    if (-not $script:CaptureSeconds.ContainsKey($Path)) {
        $minutes = @()
        if (Test-Path -LiteralPath $Path) {
            $minutes = @((Read-SharedText $Path) -split "`n" | Where-Object { $_.Contains('"label":"verify shot ') -and $_.Contains('"exit":0,') } |
                    Select-Object -Last $CaptureSample | ForEach-Object { [double]($_ | ConvertFrom-Json).runMin } | Sort-Object)
        }
        $script:CaptureSeconds[$Path] = if ($minutes) { 60 * $minutes[[int][Math]::Floor($minutes.Count / 2)] } else { 0 }
    }
    return $script:CaptureSeconds[$Path]
}

# Fraction and SecondsLeft are $null while nothing says how long the job takes, e.g. for an import.
function Get-JobProgress([string]$LogPath, [datetime]$Now = (Get-Date), [string]$History = $HistoryFile) {
    $progress = [pscustomobject]@{ Step = 'starting'; Fraction = $null; SecondsLeft = $null; Failed = 0 }
    $text = Read-SharedText $LogPath
    $header = [regex]::Matches($text, '(?m)^=== \[(\S+)\] \[(\w+)/\S+\] (.+) ===\r?$') | Select-Object -Last 1
    if (-not $header) { return $progress }
    if ($header.Groups[3].Value.EndsWith('(import)')) { $progress.Step = 'importing assets'; return $progress }
    $text = $text.Substring($header.Index)
    $elapsed = [Math]::Max([double]0, ($Now - [datetime]::Parse($header.Groups[1].Value)).TotalSeconds)
    $progress.Failed = [regex]::Matches($text, '(?m)^\[stderr\]\s+FAIL ').Count

    $area = [regex]::Matches($text, '(?m)^\[(\d+)/(\d+)\] (\w+)\r?$') | Select-Object -Last 1
    if (-not $area) {
        $single = [regex]::Matches($text, '(?m)^Area: (\w+)\r?$') | Select-Object -Last 1  # a run of single tests
        $progress.Step = if ($single) { $single.Groups[1].Value } else { 'running' }
        if ($header.Groups[3].Value.StartsWith('verify shot ')) {
            $progress.Step = 'capturing'
            $typical = Get-CaptureSeconds $History
            if ($typical) {
                $progress.SecondsLeft = [Math]::Max([double]0, $typical - $elapsed)
                $progress.Fraction = [Math]::Min(0.99, $elapsed / $typical)
            }
        }
        return $progress
    }
    $index = [int]$area.Groups[1].Value
    $progress.Step = '{0}/{1} {2}' -f $index, $area.Groups[2].Value, $area.Groups[3].Value
    $planned = [regex]::Match($text, '(?m)^Expected seconds per area: ([\d ]+)')
    if (-not $planned.Success) { return $progress }  # a checkout from before the runner printed it

    $seconds = [int[]](-split $planned.Groups[1].Value)
    $total = ($seconds | Measure-Object -Sum).Sum
    $begun = ($seconds | Select-Object -First $index | Measure-Object -Sum).Sum
    $finished = $begun - $seconds[$index - 1]
    # The time so far limits the pace from both sides: the finished areas fit in it, and the ones begun do not yet.
    $pace = $PaceOfLane[$header.Groups[2].Value]
    if (-not $pace) { $pace = 1.0 }
    if ($finished -gt 0) { $pace = [Math]::Min($pace, $elapsed / $finished) }
    $pace = [Math]::Max($pace, $elapsed / $begun)
    $progress.SecondsLeft = [Math]::Max([double]0, $pace * $total - $elapsed)
    $progress.Fraction = [Math]::Min(0.99, $elapsed / [Math]::Max(1, $pace * $total))
    return $progress
}

function Format-TimeLeft([double]$Seconds) {
    if ($Seconds -lt 1) { return 'taking longer than usual' }
    if ($Seconds -lt 60) { return 'less than 1 min left' }
    return 'about {0} min left' -f [Math]::Ceiling($Seconds / 60)
}

function Format-JobProgress([object]$Progress, [switch]$NoBar) {
    $parts = @()
    if ($null -ne $Progress.Fraction) {
        $filled = [int][Math]::Floor($Progress.Fraction * $BarWidth)
        if (-not $NoBar) { $parts += '[' + ('#' * $filled) + ('-' * ($BarWidth - $filled)) + ']' }
        $parts += '{0,3}%' -f [int][Math]::Floor($Progress.Fraction * 100)
    }
    $parts += $Progress.Step
    if ($null -ne $Progress.SecondsLeft) { $parts += Format-TimeLeft $Progress.SecondsLeft }
    if ($Progress.Failed) { $parts += "$($Progress.Failed) FAILED" }
    return $parts -join '  '
}

# Takes the block off the screen. Call it before other output, which would otherwise land below a stale block.
function Clear-Progress {
    if ($script:ShownRows -eq 0) { return }
    $top = [Math]::Max(0, [Console]::CursorTop - $script:ShownRows)
    [Console]::SetCursorPosition(0, $top)
    foreach ($row in 1..$script:ShownRows) { [Console]::WriteLine(' ' * ([Console]::WindowWidth - 1)) }
    [Console]::SetCursorPosition(0, $top)
    $script:ShownRows = 0
}

# $Rows is the block for a terminal; $Line says the same in one line for everything else.
function Show-Progress([string[]]$Rows, [string]$Line) {
    if (-not $IsTerminal) {
        if (((Get-Date) - $script:LastPlainLine).TotalSeconds -lt $PlainLineSeconds) { return }
        $script:LastPlainLine = Get-Date
        Write-Host $Line
        return
    }
    $width = [Math]::Max(1, [Console]::WindowWidth - 1)  # a full row would wrap and break the row count
    $shown = @($Rows | Select-Object -First ([Math]::Max(1, [Console]::WindowHeight - 2)))
    $blank = [Math]::Max(0, $script:ShownRows - $shown.Count)
    [Console]::SetCursorPosition(0, [Math]::Max(0, [Console]::CursorTop - $script:ShownRows))
    foreach ($row in $shown + @('') * $blank) {
        [Console]::WriteLine($row.Substring(0, [Math]::Min($row.Length, $width)).PadRight($width))
    }
    [Console]::SetCursorPosition(0, [Math]::Max(0, [Console]::CursorTop - $blank))
    $script:ShownRows = $shown.Count
}
