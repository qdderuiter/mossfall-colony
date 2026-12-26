# Fast-forwards a checkout of main to origin/main, so Mossfall Tools is built from the latest merged tools.
# build.ps1 -Run calls this. It never fails: when it cannot update, it warns and leaves the checkout as it was.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Root
)
$ErrorActionPreference = 'Continue'
# A sign-in prompt would hold up the window; fail instead.
$env:GIT_TERMINAL_PROMPT = '0'
$env:GCM_INTERACTIVE = 'never'

function Skip-Update([string]$Why) {
    Write-Warning "Not updated: $Why Opening what this checkout has."
    exit 1
}

$branch = git -C $Root symbolic-ref --short -q HEAD
if ($branch -ne 'main') { Skip-Update 'the checkout is not on main.' }
git -C $Root -c http.lowSpeedLimit=1000 -c http.lowSpeedTime=15 fetch --quiet origin main
if ($LASTEXITCODE -ne 0) { Skip-Update 'origin could not be reached.' }
git -C $Root merge --ff-only --quiet origin/main
if ($LASTEXITCODE -ne 0) { Skip-Update 'main cannot be fast-forwarded (local commits or edited files).' }
exit 0
