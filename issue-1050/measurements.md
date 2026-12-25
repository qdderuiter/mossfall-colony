# #1050 measurements

Head `e4051234`, base `fd31b8f7`, Godot 4.8 stable, the owner's PC, every Godot job through `tools/local-compute.ps1`.

## Exported build

A throwaway worktree at the head, with four temporary edits that are not in the PR:

- `export_presets.cfg` (Windows preset): `tests/*` in `exclude_filter` became `tests/core/*, tests/features/*, tests/art/*, tests/sweeps/*`, so the fixtures ship.
- `project.godot`: `run/main_scene` is the probe scene, a `Node` with the script below.
- `tests/fixtures/broken/broken.gd`: `const ROW := {"n": nope}`, which does not compile.
- `tests/fixtures/export_probe/`: the probe.

Commands: `godot --headless --path . --export-release "Windows Desktop" export/probe.exe`, then `probe.exe --headless`.

Output (stdout and stderr interleave):

```
=== [2026-12-25T05:13:32] [general/general-1] #1050 probe export ===
CMD: "C:\Users\Quinten\.t3\worktrees\planet-colony-survivor\1050-export\export\probe.exe" --headless -- none
CWD: C:\Users\Quinten\.t3\worktrees\planet-colony-survivor\1050-export
USERDIR: C:\Users\Quinten\AppData\Local\Temp\tmp.JpgQSYrJuS
Godot Engine v4.8.stable.official.6b1d9928d - https://godotengine.org

template=true editor=false debug=false
[stderr] SCRIPT ERROR: Parse Error: Identifier "nope" not declared in the current scope.
DirAccess lists ["a.gd.remap", "a.gdc", "c.gd.remap", "c.gdc"]
[stderr]    at: GDScript::reload (res://tests/fixtures/broken/broken.gd:1)
ResourceLoader lists ["a.gd", "c.gd", "sub/"]
[stderr] SCRIPT ERROR: Parse Error: Assigned value for constant "ROW" isn't a constant expression.
found res://tests/fixtures/declared_scripts/a.gd ROW={ "n": 1 }
[stderr]    at: GDScript::reload (res://tests/fixtures/broken/broken.gd:1)
found res://tests/fixtures/declared_scripts/sub/b.gd ROW={ "n": 2 }
[stderr] ERROR: Failed to load script "res://tests/fixtures/broken/broken.gd" with error "Parse error".
folders read: first call 2, after the second call 2
[stderr]    at: load (modules/gdscript/gdscript_resource_format.cpp:50)
broken: [(res://tests/fixtures/broken/broken.gd):<GDScript#-9223371909666699561>]
[stderr] ERROR: res://tests/fixtures/broken/broken.gd does not load, so its ROW is unknown
[stderr]    at: push_error (core/variant/variant_utility.cpp:1024)
=== [2026-12-25T05:13:34] EXIT 0 ===
```

The probe:

```gdscript
extends Node
## Prints what DeclaredScripts finds. `-- root=<folder> [after_main=1]` times the first call for that root.
func _ready() -> void:
	var root := ""
	var after_main := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("root="):
			root = arg.trim_prefix("root=")
		after_main = after_main or arg == "after_main=1"
	print("template=%s editor=%s debug=%s" % [OS.has_feature("template"), OS.has_feature("editor"), OS.is_debug_build()])
	if root != "":
		if after_main:
			load("res://scenes/main.tscn")
		var start := Time.get_ticks_usec()
		var found := DeclaredScripts.with_constant(&"ROW", ["res://" + root])
		var first := Time.get_ticks_usec()
		DeclaredScripts.with_constant(&"ROW", ["res://" + root])
		var second := Time.get_ticks_usec()
		print("TIME %s after_main=%s first=%.1f ms second=%.4f ms folders=%d found=%d" % [root, after_main, (first - start) / 1e3, (second - first) / 1e3, DeclaredScripts.folders_read, found.size()])
	else:
		var dir := "res://tests/fixtures/declared_scripts"
		print("DirAccess lists ", DirAccess.get_files_at(dir))
		print("ResourceLoader lists ", ResourceLoader.list_directory(dir))
		for script in DeclaredScripts.with_constant(&"ROW", [dir]):
			print("found ", script.resource_path, " ROW=", script.get("ROW"))
		var reads := DeclaredScripts.folders_read
		DeclaredScripts.with_constant(&"ROW", [dir])
		print("folders read: first call ", reads, ", after the second call ", DeclaredScripts.folders_read)
		print("broken: ", DeclaredScripts.with_constant(&"ROW", ["res://tests/fixtures/broken"]))
	get_tree().quit()
```

## Time of the first call

One new process per run, one after another. "Cold" is a process that loaded nothing else; "after main" first loads `scenes/main.tscn`, as a boot does. No run reported a script that does not load. A second call took 0.003 to 0.007 ms.

| Build | Root | Cold, ms | After main, ms |
| --- | --- | --- | --- |
| Editor binary, headless (what the tests use) | `scripts/ui` (66 scripts) | 803.9, 804.8, 933.0 | 216.9, 220.0, 268.4 |
| Editor binary, headless | `scripts/world` (56 scripts) | 383.3, 396.7, 425.6 | 9.1, 9.4, 10.0 |
| Exported release build | `scripts/ui` | 349.5, 356.3, 363.8 | 130.9, 138.2, 142.1 |
| Exported release build | `scripts/world` | 170.1, 170.7, 179.7 | 6.9, 7.0, 7.8 |

One earlier trial run of the editor binary for `scripts/ui` after main, before the series, took 275.1 ms.

## Test area

Time inside `run()` of `declared_scripts`, 3 runs of `area=declared_scripts`: 114.7, 112.3, 366.0 ms.
