# Cuts a playtest release from the owner's PC: waits for open PRs and green tests on main, then runs release.yml twice
# with the release PR merged in between (see "Cut a playtest build" in README.md). Needs `gh auth login`.
# Safe to run again after an interruption or a failed step.
# Usage (or double-click release.cmd in the repo root):
#   powershell -NoProfile -File tools/release.ps1          # wait for open PRs, then release
#   powershell -NoProfile -File tools/release.ps1 -NoWait  # release what is on main now
[CmdletBinding()]
param(
    [switch]$NoWait
)
$ErrorActionPreference = 'Stop'

$Repo = 'qdderuiter/mossfall-colony'
$Workflow = 'release.yml'
$TestWorkflow = 'godot-tests.yml'
$ReleaseBranch = 'release-please--branches--main'
$PendingLabel = 'autorelease: pending'  # release-please swaps it once the release is published
# The changelog PR is reopened after every merge, so waiting for it would never end.
$IgnoredBranches = @($ReleaseBranch, 'chore/changelog')
$PollSeconds = 30
$RunAppearSeconds = 5
$RunAppearTries = 24
$RunHistory = 20
# Check results that will never turn green by waiting.
$DeadConclusions = @('FAILURE', 'CANCELLED', 'TIMED_OUT', 'STARTUP_FAILURE')

# gh.exe failures do not throw by themselves.
function Invoke-Gh {
    $output = gh @args --repo $Repo
    if ($LASTEXITCODE -ne 0) { throw "gh $($args -join ' ') failed (exit $LASTEXITCODE)" }
    $output
}

function Get-GhJson {
    $parsed = (Invoke-Gh @args) -join "`n" | ConvertFrom-Json
    $parsed
}

function Get-LatestRunId {
    $runs = Get-GhJson run list --workflow $Workflow --event workflow_dispatch --limit 1 --json databaseId
    if ($runs) { [long]@($runs)[0].databaseId } else { [long]0 }
}

function Invoke-ReleaseWorkflow {
    $previous = Get-LatestRunId
    Invoke-Gh workflow run $Workflow --ref main | Out-Host
    for ($try = 0; $try -lt $RunAppearTries; $try++) {
        Start-Sleep -Seconds $RunAppearSeconds
        $id = Get-LatestRunId
        if ($id -gt $previous) {
            Invoke-Gh run watch $id --exit-status --interval $PollSeconds | Out-Host
            return
        }
    }
    throw "The $Workflow run did not appear. Check the Actions tab."
}

# Drafts are parked on purpose, so they do not hold a release back.
function Wait-OpenPullRequests {
    while ($true) {
        $open = Get-GhJson pr list --state open --limit 50 --json 'number,title,isDraft,headRefName'
        $blocking = @($open | Where-Object { $_ -and -not $_.isDraft -and $IgnoredBranches -notcontains $_.headRefName })
        if ($blocking.Count -eq 0) { return }
        Write-Host "$(Get-Date -Format HH:mm) waiting for $($blocking.Count) open PR(s):"
        $blocking | ForEach-Object { Write-Host "  #$($_.number) $($_.title)" }
        Start-Sleep -Seconds $PollSeconds
    }
}

function Get-MainHead {
    $sha = gh api "repos/$Repo/commits/main" --jq .sha
    if ($LASTEXITCODE -ne 0) { throw "Could not read the head of main (exit $LASTEXITCODE)" }
    $sha
}

# A PR can merge after running only some test areas, so only the run on main covers the whole suite.
function Wait-CommitTests($sha, $advice) {
    $short = $sha.Substring(0, 8)
    $missing = 0
    while ($true) {
        $runs = Get-GhJson run list --workflow $TestWorkflow --branch main --event push --commit $sha --limit 1 --json 'status,conclusion,url'
        $run = if ($runs) { @($runs)[0] }
        if ($run -and $run.status -eq 'completed') {
            if ($run.conclusion -eq 'success') { return }
            throw "Tests on main ($short) ended as $($run.conclusion): $($run.url). $advice"
        }
        if (-not $run -and ++$missing -ge $RunAppearTries) { throw "No test run for main ($short). Check the Actions tab." }
        Write-Host "$(Get-Date -Format HH:mm) waiting for the tests on main ($short)"
        Start-Sleep -Seconds $(if ($run) { $PollSeconds } else { $RunAppearSeconds })
    }
}

# A PR can merge while this waits, which also cancels a queued run of the older commit.
function Wait-MainTests {
    while ($true) {
        $sha = Get-MainHead
        $failure = $null
        try { Wait-CommitTests $sha 'Fix or re-run them, then run this again.' } catch { $failure = $_ }
        if ((Get-MainHead) -ne $sha) { continue }
        if ($failure) { throw $failure }
        return
    }
}

# release-please tags the merge commit of the release PR, whatever main is by then.
function Wait-ReleaseCommitTests($sha) {
    Wait-CommitTests $sha ('Re-run them, then run this again. If this commit is really broken, ' +
        "run $Workflow by hand to publish it anyway, then release the fix as the next version.")
}

# A release PR that an interrupted run merged but did not publish; step 1 publishes it.
function Get-UnpublishedReleaseCommit {
    $found = Get-GhJson pr list --head $ReleaseBranch --state merged --label $PendingLabel --limit 1 --json mergeCommit
    if ($found) { @($found)[0].mergeCommit.oid }
}

function Get-ReleasePullRequest {
    $found = Get-GhJson pr list --head $ReleaseBranch --state open --json 'number,title,statusCheckRollup'
    if ($found) { @($found)[0] }
}

# A run that stopped halfway leaves auto-merge on. The release PR could then merge after the test check below,
# and step 1 would publish it untested.
function Disable-LeftoverAutoMerge {
    $found = Get-GhJson pr list --head $ReleaseBranch --state open --json 'number,autoMergeRequest'
    $armed = @($found | Where-Object { $_ -and $_.autoMergeRequest })
    $armed | ForEach-Object { Invoke-Gh pr merge $_.number --disable-auto | Out-Host }
}

function Merge-ReleasePullRequest($pr) {
    # GitHub starts no CI for a PR a bot opened; closing and reopening it as the owner does.
    if (@($pr.statusCheckRollup | Where-Object { $_.name -like 'tests*' }).Count -eq 0) {
        Invoke-Gh pr close $pr.number | Out-Host
        Invoke-Gh pr reopen $pr.number | Out-Host
    }
    Invoke-Gh pr merge $pr.number --squash --auto | Out-Host
    while ($true) {
        $now = Get-GhJson pr view $pr.number --json 'state,statusCheckRollup'
        if ($now.state -eq 'MERGED') { return }
        if ($now.state -eq 'CLOSED') { throw "Release PR #$($pr.number) was closed without merging." }
        # Only the required checks: a superseded review-gate run is cancelled without blocking anything.
        $failed = @($now.statusCheckRollup | Where-Object {
            ($_.name -like 'tests*' -or $_.name -in 'conventional-pr', 'hygiene') -and $DeadConclusions -contains $_.conclusion })
        if ($failed.Count -gt 0) {
            throw "Release PR #$($pr.number) has failed checks: $($failed.name -join ', '). Fix or re-run them, then run this again."
        }
        Write-Host "$(Get-Date -Format HH:mm) waiting for release PR #$($pr.number) to merge"
        Start-Sleep -Seconds $PollSeconds
    }
}

function Get-LatestTag {
    $releases = Get-GhJson release list --limit 1 --json tagName
    if ($releases) { @($releases)[0].tagName }
}

function Test-HasDownloads($tag) {
    @((Get-GhJson release view $tag --json assets).assets).Count -gt 0
}

# A build that failed after tagging leaves a release without downloads, and release.yml does not build
# an existing tag again. Re-running the failed jobs of that run does.
function Repair-Release($tag) {
    if (Test-HasDownloads $tag) { return $true }
    $runs = Get-GhJson run list --workflow $Workflow --event workflow_dispatch --limit $RunHistory --json 'databaseId,status,conclusion'
    $broken = @($runs | Where-Object { $_ -and $_.conclusion -ne 'success' })
    if ($broken.Count -eq 0) { return $false }
    Write-Host "Release $tag has no downloads: building it again"
    try {
        # An unfinished run only needs watching.
        if ($broken[0].status -eq 'completed') { Invoke-Gh run rerun $broken[0].databaseId --failed | Out-Host }
        Start-Sleep -Seconds $RunAppearSeconds
        Invoke-Gh run watch $broken[0].databaseId --exit-status --interval $PollSeconds | Out-Host
    } catch {
        # A broken build must not stop a newer release that fixes it.
        Write-Warning "Building $tag again failed: $_"
        return $false
    }
    Test-HasDownloads $tag
}

if (-not $NoWait) { Wait-OpenPullRequests }
Disable-LeftoverAutoMerge
$unpublished = Get-UnpublishedReleaseCommit
if ($unpublished) { Wait-ReleaseCommitTests $unpublished } else { Wait-MainTests }

$tagBefore = Get-LatestTag
$complete = -not $tagBefore -or (Repair-Release $tagBefore)
Write-Host 'Step 1: preparing the release PR'
Invoke-ReleaseWorkflow
$pr = Get-ReleasePullRequest
if ($pr) {
    # Main can have moved during step 1, and is not checked yet when step 1 published an older release PR.
    Wait-MainTests
    Write-Host "Step 2: merging #$($pr.number) '$($pr.title)'"
    Merge-ReleasePullRequest $pr
    # Another PR can merge before the release PR does, and then it is in this release.
    Wait-ReleaseCommitTests (Get-GhJson pr view $pr.number --json mergeCommit).mergeCommit.oid
    Write-Host 'Step 3: tagging and building'
    Invoke-ReleaseWorkflow
}

# With no release PR, step 1 itself publishes a release PR that was merged earlier.
$tag = Get-LatestTag
if ($tag -eq $tagBefore) {
    if (-not $complete) { throw "Release $tag has no downloads. Check its run in the Actions tab." }
    Write-Host "No new release: nothing to release since $tagBefore."
    return
}
$release = Get-GhJson release view $tag --json 'url,assets'
Write-Host "Released ${tag}: $($release.url)"
$release.assets | ForEach-Object { Write-Host "  $($_.name)" }
