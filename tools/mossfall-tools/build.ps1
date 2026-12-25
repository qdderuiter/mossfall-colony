# Builds Mossfall Tools and, with -Run, starts it on this checkout. mossfall-tools.cmd in the repo root calls this.
# Needs Rust (rustup, GNU toolchain) and dlltool.exe plus as.exe, see README.md here.
[CmdletBinding()]
param(
    [switch]$Run
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$local = Join-Path $env:LOCALAPPDATA 'mossfall-tools'
# Outside the repo: Godot and the worktree cleanup never see it, and all worktrees share one build.
$target = Join-Path $local 'target'
$app = Join-Path $local 'app'
$tools = Join-Path $local 'build-tools'
if (Test-Path -LiteralPath $tools) { $env:PATH = "$tools;$env:PATH" }

if ($Run) {
    & (Join-Path $PSScriptRoot 'update.ps1') -Root $root
    # The console closes once the app starts, so hold a warning long enough to read.
    if ($LASTEXITCODE -ne 0) { Start-Sleep -Seconds 8 }
}

cargo build --release --locked --manifest-path (Join-Path $PSScriptRoot 'Cargo.toml') --target-dir $target
if ($LASTEXITCODE -ne 0) { throw 'The build failed. See tools/mossfall-tools/README.md.' }

New-Item -ItemType Directory -Force $app | Out-Null
$exe = Join-Path $app 'mossfall-tools.exe'
# Cargo's folder layout under build/ differs between versions.
$loader = Get-ChildItem (Join-Path $target 'release/build') -Recurse -Filter WebView2Loader.dll |
    Where-Object { $_.Directory.Name -eq 'x64' } | Select-Object -First 1
if (-not $loader) { throw "WebView2Loader.dll was not built under $target." }
# A running window keeps its files locked; it is started again from the copy it already has.
try {
    Copy-Item (Join-Path $target 'release/mossfall-tools.exe') $exe -Force
    Copy-Item $loader.FullName $app -Force
} catch {
    Write-Warning "Mossfall Tools is open, so the new build was not copied: $_"
}
if ($Run) { Start-Process -FilePath $exe -ArgumentList "`"$root`"" -WorkingDirectory $root }
else { Write-Output "Built $exe" }
