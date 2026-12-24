class_name DevChatContext
## What the dev chat adds to a message so "make this bigger" says what "this" is: a picture of the game and a
## few lines about the run. Development only, and only called while a message is being sent (or, for `clean_up`,
## when the chat window is made).

const SHOT_DIR := "user://dev_chat"
const SHOT_PREFIX := "shot_"
const SHOTS_KEPT := 20
const NOTHING := "nothing"
const UNKNOWN_COMMIT := "unknown"

static var _commit := ""  # asked of git once per run of the game


## The context block for `run` (the main scene, or null in the menus) with the mouse at `mouse` on screen.
static func block(run: Node, mouse: Vector2) -> String:
	var lines: Array[String] = ["Game context"]
	var world: World = run.get("world") if run != null else null
	if world == null:
		lines.append("- run: none, in the menus")
	else:
		lines.append("- world seed: %d" % world.gen.seed_value)
		lines.append("- game time: %s" % GameClock.clock_text())
		var player := local_player(run)
		if player != null:
			lines.append("- player cell: %s, facing %s" % [world.cell_of(player.global_position), Vector2i(player.facing.round())])
			lines.append("- hovered cell: %s" % _hovered(run, world, player, mouse))
			lines.append("- selected build item: %s" % (player.placing_id if player.placing_id != "" else NOTHING))
		var camera: CameraRig = run.get("camera")
		lines.append("- camera zoom: %.2f" % camera.zoom)
	lines.append("- FPS: %d" % roundi(Engine.get_frames_per_second()))
	lines.append("- git commit: %s" % commit())
	return "\n".join(lines)


## The first colonist played on this screen.
static func local_player(run: Node) -> Player:
	for p: Player in run.get_tree().get_nodes_in_group("players"):
		if not p.remote and run.is_ancestor_of(p):
			return p
	return null


static func _hovered(run: Node, world: World, player: Player, mouse: Vector2) -> String:
	var cell := CameraRig.mouse_cell(run.get("camera"), world, mouse, player.global_position)
	if cell == CameraRig.NO_CELL:
		return "none, the mouse is off the map"
	return "%s, %s" % [cell, what_is_on(world, cell)]


## The building or deposit on `cell`, by id.
static func what_is_on(world: World, cell: Vector2i) -> String:
	var b := world.building_at(cell)
	if b != null:
		return "building %s" % b.id
	var deposit := world.deposit_at(cell)
	return "deposit %s" % deposit.type if not deposit.is_empty() else NOTHING


## The commit this copy of the game runs from.
static func commit() -> String:
	if _commit == "":
		var out: Array = []
		var code := OS.execute("git", ["-C", ProjectSettings.globalize_path("res://"), "rev-parse", "--short", "HEAD"], out)
		_commit = str(out[0]).strip_edges() if code == 0 and not out.is_empty() else UNKNOWN_COMMIT
	return _commit


## Writes `frame` into `dir`. Returns the full path on disk, "" when that failed.
static func save_shot(frame: Image, dir := SHOT_DIR) -> String:
	if frame == null or frame.is_empty():
		return ""
	DirAccess.make_dir_recursive_absolute(dir)
	# Milliseconds since 1970 sort by age as text, e.g. "shot_1766574000123.png"
	var path := "%s/%s%d.png" % [dir, SHOT_PREFIX, int(Time.get_unix_time_from_system() * 1000.0)]
	return ProjectSettings.globalize_path(path) if frame.save_png(path) == OK else ""


## Deletes all but the newest SHOTS_KEPT pictures in `dir`; other files there stay.
static func clean_up(dir := SHOT_DIR) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	var shots := Array(DirAccess.get_files_at(dir)).filter(
		func(f: String) -> bool: return f.begins_with(SHOT_PREFIX) and f.ends_with(".png"))
	shots.sort()
	for f: String in shots.slice(0, maxi(shots.size() - SHOTS_KEPT, 0)):
		DirAccess.remove_absolute(dir.path_join(f))
