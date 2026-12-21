class_name GameSettings
## Player settings, saved to user://settings.cfg and applied on startup.

const PATH := "user://settings.cfg"
const BUS_MASTER := "Master"
const BUS_MUSIC := "Music"
const BUS_AMBIENCE := "Ambience"
const BUS_SFX := "SFX"
const AUDIO_BUSES: Array[String] = [BUS_MASTER, BUS_MUSIC, BUS_AMBIENCE, BUS_SFX]
const MUTE_THRESHOLD := 0.001  # linear gain at or below which a bus is muted
const MIN_LINEAR_GAIN := 0.0001  # floor passed to linear_to_db to avoid -INF
const CAMERA_ZOOM_MIN := 0.8
const CAMERA_ZOOM_MAX := 2.4

static var master_volume: float = 0.8
static var music_volume: float = 0.7
static var ambience_volume: float = 0.8
static var sfx_volume: float = 0.8
static var fullscreen: bool = true
static var vsync: bool = true
static var always_names: bool = false  # keep name tags of everything near the camera on screen (key N)
static var show_fps: bool = false  # F3 FPS and frame-time readout
static var floating_numbers: bool = true  # "+N Item" labels floating up when items are collected
static var machine_lamps: bool = true  # show status lamps above nearby machines
static var chatter: bool = true  # show small speech bubbles above nearby settlers
static var muted_alerts: Array[String] = []  # alert ids the player hid (see Alerts.ALERTS)
static var alert_chime := false  # a soft tone when a new alert appears
static var adjacent_handoff := true  # producers push output into the building next to them
static var buildings_placed := 0  # counts placements so the ghost control hint hides after the first 3
static var camera_zoom := 1.25:
	set(value):
		camera_zoom = clampf(value, CAMERA_ZOOM_MIN, CAMERA_ZOOM_MAX)
static var camera_edge_pan := false  # pan the camera when the mouse nears the screen edge
static var camera_screen_relative_move := true  # WASD follows camera yaw (false = world axes)


## Ensures Master, Music, Ambience and SFX buses exist on AudioServer and send to Master.
static func ensure_buses() -> void:
	for i in range(1, AUDIO_BUSES.size()):
		var bus_name: String = AUDIO_BUSES[i]
		var idx := AudioServer.get_bus_index(bus_name)
		if idx == -1:
			AudioServer.add_bus()
			idx = AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, BUS_MASTER)


static func _apply_bus(bus_name: String, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	var clamped := clampf(linear, 0.0, 1.0)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(clamped, MIN_LINEAR_GAIN)))
	AudioServer.set_bus_mute(idx, clamped <= MUTE_THRESHOLD)


static func load_and_apply() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		master_volume = clampf(float(cfg.get_value("audio", "master_volume", master_volume)), 0.0, 1.0)
		music_volume = clampf(float(cfg.get_value("audio", "music_volume", music_volume)), 0.0, 1.0)
		ambience_volume = clampf(float(cfg.get_value("audio", "ambience_volume", ambience_volume)), 0.0, 1.0)
		sfx_volume = clampf(float(cfg.get_value("audio", "sfx_volume", sfx_volume)), 0.0, 1.0)
		fullscreen = cfg.get_value("display", "fullscreen", fullscreen)
		vsync = cfg.get_value("display", "vsync", vsync)
		always_names = cfg.get_value("ui", "always_names", always_names)
		show_fps = cfg.get_value("ui", "show_fps", show_fps)
		floating_numbers = cfg.get_value("ui", "floating_numbers", floating_numbers)
		machine_lamps = cfg.get_value("ui", "machine_lamps", machine_lamps)
		chatter = cfg.get_value("ui", "chatter", chatter)
		muted_alerts.clear()
		for id: String in cfg.get_value("alerts", "muted", PackedStringArray()):
			muted_alerts.append(id)
		alert_chime = cfg.get_value("alerts", "chime", alert_chime)
		adjacent_handoff = cfg.get_value("game", "adjacent_handoff", adjacent_handoff)
		buildings_placed = cfg.get_value("game", "buildings_placed", buildings_placed)
		camera_zoom = cfg.get_value("camera", "zoom", camera_zoom)
		camera_edge_pan = cfg.get_value("camera", "edge_pan", camera_edge_pan)
		camera_screen_relative_move = cfg.get_value("camera", "screen_relative_move", camera_screen_relative_move)
	apply()


static func apply() -> void:
	ensure_buses()
	_apply_bus(BUS_MASTER, master_volume)
	_apply_bus(BUS_MUSIC, music_volume)
	_apply_bus(BUS_AMBIENCE, ambience_volume)
	_apply_bus(BUS_SFX, sfx_volume)
	if DisplayServer.get_name() == "headless":
		return
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != mode:
		DisplayServer.window_set_mode(mode)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)


static func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master_volume", clampf(master_volume, 0.0, 1.0))
	cfg.set_value("audio", "music_volume", clampf(music_volume, 0.0, 1.0))
	cfg.set_value("audio", "ambience_volume", clampf(ambience_volume, 0.0, 1.0))
	cfg.set_value("audio", "sfx_volume", clampf(sfx_volume, 0.0, 1.0))
	cfg.set_value("display", "fullscreen", fullscreen)
	cfg.set_value("display", "vsync", vsync)
	cfg.set_value("ui", "always_names", always_names)
	cfg.set_value("ui", "show_fps", show_fps)
	cfg.set_value("ui", "floating_numbers", floating_numbers)
	cfg.set_value("ui", "machine_lamps", machine_lamps)
	cfg.set_value("ui", "chatter", chatter)
	cfg.set_value("alerts", "muted", PackedStringArray(muted_alerts))
	cfg.set_value("alerts", "chime", alert_chime)
	cfg.set_value("game", "adjacent_handoff", adjacent_handoff)
	cfg.set_value("game", "buildings_placed", buildings_placed)
	cfg.set_value("camera", "zoom", camera_zoom)
	cfg.set_value("camera", "edge_pan", camera_edge_pan)
	cfg.set_value("camera", "screen_relative_move", camera_screen_relative_move)
	cfg.save(PATH)


## Restores player-facing settings to their default values, preserving internal progress counters.
static func reset_defaults() -> void:
	master_volume = 0.8
	music_volume = 0.7
	ambience_volume = 0.8
	sfx_volume = 0.8
	fullscreen = true
	vsync = true
	always_names = false
	show_fps = false
	floating_numbers = true
	machine_lamps = true
	chatter = true
	muted_alerts.clear()
	alert_chime = false
	adjacent_handoff = true
	apply()
	save()
