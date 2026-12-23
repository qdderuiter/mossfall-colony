# Copies the Godot import cache from another worktree into one that has none, so that Godot imports only the
# assets that differ. Writes 'seeded' when it copied a cache and nothing otherwise.
# Godot compares checksums, not timestamps, so a fresh checkout reuses every unchanged asset.
# local-compute.ps1 runs this before Godot jobs.
[CmdletBinding()]
param([string]$Project = (Get-Location).Path)
$ErrorActionPreference = 'Stop'

$imported = Join-Path $Project '.godot\imported'
if (-not (Test-Path -LiteralPath (Join-Path $Project 'project.godot'))) { return }
if (Test-Path -LiteralPath $imported) { return }

try {
    # The most recently imported worktree is likely the closest to this one.
    $source = git -C $Project worktree list --porcelain |
        Where-Object { $_ -like 'worktree *' } |
        ForEach-Object { Join-Path $_.Substring('worktree '.Length) '.godot' } |
        Where-Object { (Test-Path -LiteralPath (Join-Path $_ 'imported')) -and (Test-Path -LiteralPath (Join-Path $_ 'uid_cache.bin')) } |
        Sort-Object { (Get-Item -LiteralPath (Join-Path $_ 'uid_cache.bin')).LastWriteTimeUtc } -Descending |
        Select-Object -First 1
    if (-not $source) { return }

    $target = Join-Path $Project '.godot'
    New-Item -ItemType Directory -Force -Path $target | Out-Null
    # Copies, not hard links: Godot rewrites these files in place, which would change the source worktree too.
    foreach ($name in 'imported', 'uid_cache.bin', 'global_script_class_cache.cfg') {
        $path = Join-Path $source $name
        if (Test-Path -LiteralPath $path) { Copy-Item -LiteralPath $path -Destination $target -Recurse -Force }
    }
    Write-Host "Seeded the Godot cache from $source"
    'seeded'
} catch {
    # A missing cache only makes the import slower, so it never stops the job.
    Write-Warning "Could not seed the Godot cache: $_"
}
