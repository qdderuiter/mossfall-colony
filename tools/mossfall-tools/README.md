# Mossfall Tools

A small Windows program for releases and repo chores. Double-click `mossfall-tools.cmd` in the repo root.

| Screen | What it does |
| --- | --- |
| Status | Test result of main's head, last and next release, open PRs that hold up a release |
| Preview release notes | What main holds since the last release, grouped as `release-please-config.json` groups it |
| Create release | Asks first, then runs [`tools/release.ps1`](../release.ps1) and follows its progress |
| Download latest release | Saves the latest Windows zip in your Downloads folder |
| Clean up worktrees | Runs [`tools/prune-worktrees.ps1`](../prune-worktrees.ps1); removes only worktrees from the list you approved, each checked again, and says how many went and which stayed |

The status refreshes by itself every 2 minutes. Closing the window while a release runs asks first.

A Windows notification appears when a release ends released or failed, and when the tests on `main` change to failed (once per commit; a failure already there when you open the window is not announced). It needs the window open, minimised is fine. The first one adds a tray icon that stays until you close. Windows shows none while Do not disturb is on.

It is light from 07:00 to 19:00 and dark at night, by the PC's clock.

It needs `gh` signed in (`gh auth login`). It reads GitHub only through `gh`, so a private repo works too.

## Building

`mossfall-tools.cmd` builds before it starts, into `%LOCALAPPDATA%\mossfall-tools`. It needs:

- Rust from [rustup](https://rustup.rs/), with the `x86_64-pc-windows-gnu` toolchain.
- `dlltool.exe` and `as.exe`, which that toolchain lacks. Copy them from a [w64devkit](https://github.com/skeeto/w64devkit) release into `%LOCALAPPDATA%\mossfall-tools\build-tools\`, or have them on the `PATH`. Without them the build fails with `error calling dlltool`.

The exe needs `WebView2Loader.dll` beside it; `build.ps1` puts it there. Windows 11 already has the WebView2 runtime.

## Checking a change

`cargo test --manifest-path tools/mossfall-tools/Cargo.toml` covers the parsing and the notification rules in `src/data.rs`. CI does not build Rust.

To try the release and cleanup screens without publishing or removing anything, start the exe on a folder that holds stand-in `tools/release.ps1` and `tools/prune-worktrees.ps1` scripts and a copy of `release-please-config.json`:

```powershell
& "$env:LOCALAPPDATA\mossfall-tools\app\mossfall-tools.exe" C:\path\to\stand-in
```
