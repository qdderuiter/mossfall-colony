# Planet Colony Survivor

Read [COLLABORATION.md](COLLABORATION.md) first. Check [open issues](https://github.com/qdderuiter/planet-colony-survivor/issues) in P1, P2, P3 order, then by numeric sequence. Follow the first ready ticket's routing. If delegated one ticket, read only that issue and the linked sections in the delegate reading list. Never search `.agent-workspaces/` because it contains other agents' checkouts.

Never push directly to `main`. Create a conventional branch (`feat/`, `fix/`, `chore/`, `docs/`, `test/`, `refactor/`, `perf/`, `ci/`), use Conventional Commits for commits and PR titles, and open a PR with squash auto-merge enabled by default (merges automatically once required CI checks and review are green; keeps `CHANGELOG.md` and SemVer clean via `release.yml`).

Run Godot 4.8.0 imports, headless tests, and Blender `.glb` exports in **GitHub Actions CI first** (push your branch / open the PR — `ubuntu-latest` is free on this public repo and runs in parallel). Use `powershell -NoProfile -File tools/local-compute.ps1` only for local playtesting, hardware FPS/visual checks (`#283`), final visual sign-off, or debugging a CI failure. Its machine-wide lock and 80% resource cap keep local runs from overloading the owner's PC. Attach the ticket's [PR evidence](COLLABORATION.md#pull-request-images) before review or merge.
