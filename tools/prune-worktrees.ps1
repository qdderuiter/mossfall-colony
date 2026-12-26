# Lists agent worktrees that can go: idle, clean, and their branch merged into origin/main or its PR merged or closed.
# Review checkouts have no PR branch of their own, so they go by commit: every commit is in a merged or closed PR.
# Each worktree holds its own .godot import cache, so stale ones cost disk and slow searches.
# Dry run by default, as a table or, with -Json, for Mossfall Tools, which also lists what stays and why; -Apply removes them. Never touches the main checkout, branches with an open PR, or trees with
# changes other than regenerated .import metadata.
# -Approved names a file with one worktree path per line. Only those are looked at, so nothing else can be removed.
[CmdletBinding()]
param(
    [switch]$Apply,
    [switch]$Json,
    [string]$Approved,
    # A new ticket or a running reviewer sits on a main commit with no changes yet; recent ones stay.
    [int]$MinIdleHours = 24
)
$ErrorActionPreference = 'Stop'
# git and gh print UTF-8, and Mossfall Tools reads this script's output as UTF-8. Without this a path with a
# non-ASCII letter arrives mangled and matches nothing.
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false
$root = Split-Path -Parent $PSScriptRoot
$repo = 'qdderuiter/mossfall-colony'
# An empty file approves nothing, so whether the parameter was given decides, not what it holds.
$limited = $PSBoundParameters.ContainsKey('Approved')
if ($limited) { $approvedPaths = @(Get-Content -LiteralPath $Approved -Encoding UTF8 | Where-Object { $_ }) }

git -C $root fetch --quiet origin main
if ($LASTEXITCODE -ne 0) { throw 'Fetch failed. Check GitHub access.' }

# One call for every PR state; a branch with several PRs counts as open if any is open.
$prState = @{}
$prs = gh pr list --repo $repo --state all --limit 1000 --json number,headRefName,headRefOid,state | ConvertFrom-Json
if ($LASTEXITCODE -ne 0) { throw 'Check GitHub CLI access.' }
foreach ($pr in $prs) {
    if ($prState[$pr.headRefName] -ne 'OPEN') { $prState[$pr.headRefName] = $pr.state }
}

# Squash merges leave the PR's own commits out of main, so fetch the PR heads to compare with. No refs are stored.
$pullRefs = @($prs | ForEach-Object { "refs/pull/$($_.number)/head" })
git -C $root fetch --quiet --no-write-fetch-head origin @pullRefs
if ($LASTEXITCODE -ne 0) { throw 'Fetching the PR heads failed.' }

# Commits outside main that belong to an open PR, and to a merged or closed one.
function Get-PrCommit([object[]]$Pr) {
    $commits = New-Object 'System.Collections.Generic.HashSet[string]'
    @($Pr.headRefOid) + '^origin/main' | git -C $root rev-list --ignore-missing --stdin | ForEach-Object { [void]$commits.Add($_) }
    if ($LASTEXITCODE -ne 0) { throw 'Listing the PR commits failed.' }
    return , $commits
}
$openCommits = Get-PrCommit @($prs | Where-Object { $_.state -eq 'OPEN' })
$doneCommits = Get-PrCommit @($prs | Where-Object { $_.state -ne 'OPEN' })

# Porcelain output: blocks of "worktree <path>", "HEAD <sha>", "branch refs/heads/<name>" or "detached".
$worktrees = @()
$current = $null
foreach ($line in (git -C $root worktree list --porcelain)) {
    if ($line -like 'worktree *') { $current = @{ Path = $line.Substring(9); Branch = ''; Head = '' }; $worktrees += $current }
    elseif ($line -like 'HEAD *') { $current.Head = $line.Substring(5) }
    elseif ($line -like 'branch refs/heads/*') { $current.Branch = $line.Substring(18) }
}

$removable = @()
$kept = @()
function Add-Kept([string]$Reason) {
    $script:kept += [pscustomobject]@{ Path = $wt.Path; Branch = $(if ($wt.Branch) { $wt.Branch } else { '(detached)' }); Reason = $Reason; Go = $false }
}
# git lists the main checkout first.
foreach ($wt in ($worktrees | Select-Object -Skip 1)) {
    if ($limited -and $wt.Path -notin $approvedPaths) { continue }
    if (-not (Test-Path -LiteralPath $wt.Path)) { continue }
    $branch = $wt.Branch
    if ($openCommits.Contains($wt.Head) -or ($branch -and $prState[$branch] -eq 'OPEN')) { Add-Kept 'open PR'; continue }
    if ($branch -and $prState[$branch] -in 'MERGED', 'CLOSED') { $reason = "PR $($prState[$branch].ToLower())" }
    elseif ($doneCommits.Contains($wt.Head)) { $reason = 'in a finished PR' }
    else {
        git -C $root merge-base --is-ancestor $wt.Head origin/main
        if ($LASTEXITCODE -ne 0) { Add-Kept 'no finished PR'; continue }
        $reason = 'in origin/main'
    }
    # When this worktree last moved HEAD, from the reflog entry itself: "HEAD@{<unix seconds>}". The commit's own
    # date would make a new checkout of an old commit look idle.
    $lastMove = git -C $wt.Path reflog -1 --date=unix --format=%gd HEAD
    if ($lastMove -match '\{(\d+)\}' -and [DateTimeOffset]::FromUnixTimeSeconds([long]$Matches[1]) -gt [DateTimeOffset]::UtcNow.AddHours(-$MinIdleHours)) { Add-Kept "used less than $MinIdleHours h ago"; continue }
    # A fresh import rewrites .import files and creates missing ones; anything else is someone's work.
    # A new asset still counts: its source file is untracked next to the .import.
    $changes = @(git -C $wt.Path status --porcelain)
    $real = @($changes | Where-Object { $_ -notmatch '^( M|\?\?) .*\.import$' })
    if ($real.Count -gt 0) { Add-Kept 'unsaved changes'; continue }
    $removable += [pscustomobject]@{ Path = $wt.Path; Branch = $(if ($branch) { $branch } else { '(detached)' }); Reason = $reason; Go = $true; ImportOnly = $changes.Count -gt 0 }
}

if ($Json -and -not $Apply) { ConvertTo-Json -InputObject @($removable + $kept) -Compress; return }
if ($limited) {
    $found = @($removable | ForEach-Object { $_.Path })
    foreach ($path in ($approvedPaths | Where-Object { $_ -notin $found })) { Write-Warning "Kept $path; it can no longer be removed." }
}
if (-not $removable) { Write-Output 'No removable worktrees.'; return }
# With -Approved the caller has already shown this list, and the result has to stay in sight.
if (-not $limited) { $removable | Format-Table Path, Branch, Reason -AutoSize | Out-String -Width 200 | Write-Output }
if (-not $Apply) { Write-Output "$($removable.Count) removable. Run again with -Apply to remove them."; return }
$removed = 0
foreach ($wt in $removable) {
    # --force only discards the .import churn checked above.
    if ($wt.ImportOnly) { git -C $root worktree remove --force $wt.Path } else { git -C $root worktree remove $wt.Path }
    if ($LASTEXITCODE -eq 0) { $removed++ } else { Write-Warning "Could not remove $($wt.Path); left in place." }
}
git -C $root worktree prune
Write-Output "Removed $removed of $($removable.Count) worktrees. Branches are kept; delete merged ones with git branch -d."
