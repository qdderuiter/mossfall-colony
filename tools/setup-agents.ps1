# Run from the owner's checkout. Existing worktrees and labels are never overwritten.
[CmdletBinding(SupportsShouldProcess)]
param()
$ErrorActionPreference = 'Stop'
$repo = 'qdderuiter/planet-colony-survivor'
$root = Split-Path -Parent $PSScriptRoot
$origin = git -C $root remote get-url origin
if ($LASTEXITCODE -ne 0 -or $origin -notmatch '^((https://github\.com/)|(git@github\.com:))qdderuiter/planet-colony-survivor(\.git)?$') {
    throw 'Check the origin URL before running setup.'
}
if ($PSCmdlet.ShouldProcess($repo, 'Fetch main')) {
    git -C $root fetch origin main:refs/remotes/origin/main
    if ($LASTEXITCODE -ne 0) { throw 'Fetch failed. Check GitHub access.' }
}
foreach ($agent in 'codex','claude','gemini') {
    $target = "$root-$agent"
    if (Test-Path -LiteralPath $target) {
        Write-Warning "Leaving existing path untouched. Verify with git worktree list before use. $target"
    } elseif ($PSCmdlet.ShouldProcess($target, 'Create detached worktree from origin/main')) {
        git -C $root worktree add --detach $target origin/main
        if ($LASTEXITCODE -ne 0) { throw "Could not create $target" }
    }
}
$labels = @{
    'agent:codex' = '228468'
    'agent:claude' = 'CD622B'
    'agent:gemini' = '1A73E8'
    'agent:shared' = '7959BD'
    'model:gemini-hydrogen' = '64B5F6'
    'model:gemini-carbon' = '1E88E5'
    'model:gemini-helium' = '1976D2'
    'model:gemini-neon' = '0D47A1'
    'model:claude-haiku' = 'F4A261'
    'model:claude-sonnet' = 'E76F51'
    'model:claude-opus' = '9B2226'
    'model:codex-terra' = '52B788'
    'model:codex-astra' = '1B4332'
    'effort:low' = 'D4EDDA'
    'effort:medium' = 'FFE69C'
    'effort:high' = 'F8D7DA'
    'status:in-progress' = '176ACC'
    'status:blocked' = 'BC3030'
    'status:review' = 'EFC749'
    'needs:mockup' = 'D876E3'
    'mockup:approved' = '0E8A16'
}
if ($PSCmdlet.ShouldProcess($repo, 'Create missing labels and tag visual stories')) {
    $existing = gh label list --repo $repo --limit 500 --json name --jq '.[].name'
    if ($LASTEXITCODE -ne 0) { throw 'Check GitHub CLI access.' }
    foreach ($name in $labels.Keys) {
        if ($existing -contains $name) { continue }
        gh label create $name --repo $repo --color $labels[$name]
        if ($LASTEXITCODE -ne 0) { throw "Failed to create $name" }
    }
    $json = gh issue list --repo $repo --state open --label art --limit 500 --json number,title,body,labels
    if ($LASTEXITCODE -ne 0) { throw 'Issue lookup failed.' }
    foreach ($issue in ($json | ConvertFrom-Json)) {
        if ($issue.number -ne 97 -and $issue.body -notlike 'Part of #97 *') { continue }
        if ($issue.labels.name -like 'agent:*') { continue }
        if ($issue.title -match '\[(Codex|Claude|Gemini|Shared)\]') {
            $owner = $Matches[1].ToLowerInvariant()
            gh issue edit $issue.number --repo $repo --add-label "agent:$owner"
            if ($LASTEXITCODE -ne 0) { throw "Could not label issue $($issue.number)" }
        }
    }
}
