# Mossfall Tools

A small Windows program for releases and repo chores. Double-click `mossfall-tools.cmd` in the repo root.

| Screen | What it does |
| --- | --- |
| Status | Test result of main's head, last and next release, open PRs that hold up a release |
| Preview release notes | What main holds since the last release, grouped as `release-please-config.json` groups it |
| Create release | Asks first, then runs [`tools/release.ps1`](../release.ps1) and follows its progress |
| Play | Installed and latest version; installs or updates the game and starts it |
| Clean up worktrees | What can go and what is kept, with the reason and size; deletes worktrees and merged branches |
| Local jobs | Running and waiting [local jobs](../local-compute.ps1), their logs; stops or cancels one |

The status refreshes by itself every 2 minutes. Closing the window while a release runs asks first.

A Windows notification appears when a release ends released or failed, and when the tests on `main` change to failed (once per commit; a failure already there when you open the window is not announced). It needs the window open, minimised is fine. The first one adds a tray icon that stays until you close. Windows shows none while Do not disturb is on.

It is light from 07:00 to 19:00 and dark at night, by the PC's clock.

## Updates

Opening it first fast-forwards the checkout to `origin/main` ([`update.ps1`](update.ps1)), then builds. That updates the whole checkout, game included. When it is not on `main`, `origin` cannot be reached, or a fast-forward is not possible, a warning says so and it opens with what the checkout has. Close the app before opening it again: an open one keeps its old build.

## Play

The game is installed in one folder, `%LOCALAPPDATA%\mossfall-tools\game`. A new version is downloaded and unpacked beside it and swapped in only when that worked, so a failed download or unpack keeps the old install. Saves live in Godot's own user folder and are not touched.

## Clean up

[`tools/prune-worktrees.ps1`](../prune-worktrees.ps1) removes only the worktrees you left ticked, each checked again, and says how many went and which stayed. Sizes are measured after the list shows.

[`tools/prune-branches.ps1`](../prune-branches.ps1) deletes local branches whose tip is in `origin/main` and that no worktree has checked out. It asks first and checks each branch again just before. `main` always stays.

## Local jobs

The list comes from the records `local-compute.ps1` keeps under `%LOCALAPPDATA%\planet-colony-survivor`. A running job is **hung** when its log has not been written to for 10 minutes; it is marked in red. Stop and cancel ask first, then end that job's process tree, only while the recorded process is still that job. A job started by an older copy of the script (a worktree that has not merged `main`) does not show while it waits.

It needs `gh` signed in (`gh auth login`). It reads GitHub only through `gh`, so a private repo works too.

## Building

`mossfall-tools.cmd` builds before it starts, into `%LOCALAPPDATA%\mossfall-tools`. It needs:

- Rust from [rustup](https://rustup.rs/), with the `x86_64-pc-windows-gnu` toolchain.
- `dlltool.exe` and `as.exe`, which that toolchain lacks. Copy them from a [w64devkit](https://github.com/skeeto/w64devkit) release into `%LOCALAPPDATA%\mossfall-tools\build-tools\`, or have them on the `PATH`. Without them the build fails with `error calling dlltool`.

The exe needs `WebView2Loader.dll` beside it; `build.ps1` puts it there. Windows 11 already has the WebView2 runtime.

## Checking a change

`cargo test --manifest-path tools/mossfall-tools/Cargo.toml` covers the parsing and notification rules, the install swap, the hung rule and stopping a job. CI does not build Rust. CI does run the script tests, `tools/test_prune_worktrees.py` and `tools/test_prune_branches.py`; `tools/test_local_compute.py` runs on Windows only.

To try the release and cleanup screens without publishing or removing anything, start the exe on a folder that holds stand-in `tools/release.ps1`, `tools/prune-worktrees.ps1` and `tools/prune-branches.ps1` scripts and a copy of `release-please-config.json`. Set `LOCALAPPDATA` to a stand-in folder too, so the game install and the job list are not the real ones:

```powershell
& "$env:LOCALAPPDATA\mossfall-tools\app\mossfall-tools.exe" C:\path\to\stand-in
```
