# Writes how many jobs the `general` and `suite` lanes of local-compute.ps1 may run at once, as "<lane>=<count>" lines.
# RAM sets the counts, up to what the job threads carry: every job shares those threads, and a test run with its
# co-op clients holds up to 2 GB. E.g. 16 GB on 9 threads: general=2, suite=3; from 32 GB: general=4, suite=6.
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
$ThreadsKeptFromSuite = 3               # left to the other lanes while a suite run fills its own

# Rounded, because a PC reports a little less than it holds: 15.9 GB at 8 GB a slot is 2 slots, not 1.
function Get-SlotCount([int64]$ramPerSlotBytes, [int]$min, [int]$max) {
    $byRam = [int][Math]::Round($TotalRamBytes / $ramPerSlotBytes)
    return [Math]::Max($min, [Math]::Min($max, $byRam))
}

"general=$(Get-SlotCount $GeneralRamPerSlotBytes $MinGeneralSlots $MaxGeneralSlots)"
"suite=$(Get-SlotCount $SuiteRamPerSlotBytes 1 ([Math]::Max(1, $JobThreads - $ThreadsKeptFromSuite)))"
