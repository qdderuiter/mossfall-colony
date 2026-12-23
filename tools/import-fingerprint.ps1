# Writes one hash of everything a Godot import can depend on: path, size and write time of every tracked or
# untracked file except Markdown. local-compute.ps1 skips -ImportFirst while it matches the last good import.
# Writes nothing outside a git checkout, so the import then always runs.
[CmdletBinding()]
param([string]$Project = (Get-Location).Path)
$ErrorActionPreference = 'Stop'

if (-not (Test-Path -LiteralPath (Join-Path $Project 'project.godot'))) { return }
try {
    $files = git -C $Project -c core.quotepath=false ls-files --cached --others --exclude-standard
    if ($LASTEXITCODE -ne 0) { return }
    $entries = foreach ($file in $files) {
        if ($file -like '*.md') { continue }
        $info = New-Object System.IO.FileInfo((Join-Path $Project $file))
        if ($info.Exists) { "$file|$($info.Length)|$($info.LastWriteTimeUtc.Ticks)" } else { "$file|deleted" }
    }
    $sha = [System.Security.Cryptography.SHA256]::Create()
    [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($entries -join "`n")))
} catch {
    Write-Warning "Could not fingerprint the project, so the import runs: $_"
}
