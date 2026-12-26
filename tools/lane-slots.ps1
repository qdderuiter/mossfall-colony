# Writes how many jobs local-compute.ps1 may run at once, as "<lane>=<count>" lines for the `general` and `suite` lanes
# and "total=<count>" for all lanes together.
# RAM sets the counts, up to what the job threads carry: every job shares those threads, and a test run with its
# co-op clients holds up to 2 GB. E.g. 16 GB on 11 threads: general=2, suite=3, total=6; from 32 GB: general=4, suite=5.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][int64]$TotalRamBytes,
    [Parameter(Mandatory)][int]$JobThreads
)
$ErrorActionPreference = 'Stop'

$GeneralRamPerSlotBytes = [int64]8GB
$MinGeneralSlots = 2                    # what a 16 GB PC ran before the lanes followed the RAM
$MaxGeneralSlots = 4
$SuiteRamPerSlotBytes = [int64]5GB
$SpareThreads = 5                       # a test run uses more than one thread; with 7 jobs, frame-time spikes got far worse
$MinTotalJobs = 2

# Rounded, because a PC reports a little less than it holds: 15.9 GB at 8 GB a slot is 2 slots, not 1.
function Get-SlotCount([int64]$ramPerSlotBytes, [int]$min, [int]$max) {
    $byRam = [int][Math]::Round($TotalRamBytes / $ramPerSlotBytes)
    return [Math]::Max($min, [Math]::Min($max, $byRam))
}

$totalJobs = [Math]::Max($MinTotalJobs, $JobThreads - $SpareThreads)
"general=$(Get-SlotCount $GeneralRamPerSlotBytes $MinGeneralSlots $MaxGeneralSlots)"
# One job less than the total, so a quick test or export can run beside a suite.
"suite=$(Get-SlotCount $SuiteRamPerSlotBytes 1 ($totalJobs - 1))"
"total=$totalJobs"
