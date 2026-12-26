# Writes the affinity mask of the processors that local-compute.ps1 jobs share, as a decimal number.
# It takes one thread of every core first and second threads after that, so the jobs use all cores.
# E.g. 11 of 12 threads on 6 cores: 0, 2, 4, 6, 8, 10, then 1, 3, 5, 7, 9. The second thread of the last core stays free.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][int]$Logical,
    [Parameter(Mandatory)][int]$Cores,
    [Parameter(Mandatory)][int]$JobThreads
)
$ErrorActionPreference = 'Stop'

$MaskThreads = 62                       # one mask holds no more
# Windows numbers the threads of a core next to each other. Cores with unequal thread counts keep the plain order.
$step = if ($Cores -gt 0 -and $Logical % $Cores -eq 0) { [int]($Logical / $Cores) } else { 1 }
$usable = [Math]::Min($Logical, $MaskThreads)
$order = foreach ($first in 0..($step - 1)) {
    for ($thread = $first; $thread -lt $usable; $thread += $step) { $thread }
}
$mask = [int64]0
foreach ($thread in ($order | Select-Object -First $JobThreads)) { $mask = $mask -bor ([int64]1 -shl $thread) }
$mask
