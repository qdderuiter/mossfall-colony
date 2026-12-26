# Lists local branches that can be deleted: their tip is in origin/main and no worktree has them checked out.
# Dry run by default; with -Json for Mossfall Tools. -Apply -Approved <file, one branch per line> deletes only
# those, each checked again just before. `main` always stays.
[CmdletBinding()]
param(
    [switch]$Apply,
    [switch]$Json,
    [string]$Approved
)
$ErrorActionPreference = 'Stop'
# git prints UTF-8; a branch name with a non-ASCII letter must arrive and go out unchanged.
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false
$root = Split-Path -Parent $PSScriptRoot
if ($Apply -and -not $PSBoundParameters.ContainsKey('Approved')) { throw '-Apply needs -Approved: a file that names the branches.' }

git -C $root fetch --quiet origin main
if ($LASTEXITCODE -ne 0) { throw 'Fetch failed. Check GitHub access.' }

# Tip in origin/main and checked out nowhere. With $Branch, only that one.
function Get-Deletable([string]$Branch) {
    $ref = if ($Branch) { "refs/heads/$Branch" } else { 'refs/heads' }
    $lines = git -C $root for-each-ref --merged=refs/remotes/origin/main '--format=%(refname)%09%(worktreepath)' $ref
    if ($LASTEXITCODE -ne 0) { throw 'Listing the branches failed.' }
    foreach ($line in $lines) {
        $name, $tree = $line -split "`t", 2
        $name = $name.Substring('refs/heads/'.Length)
        # A pattern also matches the branches under it, so the name is compared in full.
        if (-not $tree -and $name -cne 'main' -and (-not $Branch -or $name -ceq $Branch)) { $name }
    }
}

if (-not $Apply) {
    $deletable = @(Get-Deletable)
    $all = @(git -C $root for-each-ref '--format=%(refname)' refs/heads).Count
    if ($Json) { ConvertTo-Json -InputObject @{ Deletable = $deletable; Others = $all - $deletable.Count } -Compress; return }
    $deletable | Write-Output
    Write-Output "$($deletable.Count) can be deleted, $($all - $deletable.Count) stay."
    return
}

$names = @(Get-Content -LiteralPath $Approved -Encoding UTF8 | Where-Object { $_ })
$deleted = 0
foreach ($name in $names) {
    if (-not (Get-Deletable $name)) { Write-Warning "Kept $name; it can no longer be deleted."; continue }
    # git itself refuses a branch that a worktree has checked out in the meantime.
    git -C $root branch --quiet -D -- $name
    if ($LASTEXITCODE -eq 0) { $deleted++ } else { Write-Warning "Could not delete $name; left in place." }
}
Write-Output "Deleted $deleted of $($names.Count) branches."
