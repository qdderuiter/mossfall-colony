class_name GameSettings
## Player settings, saved to user://settings.cfg and applied on startup.

const PATH := "user://settings.cfg"
const MAX_PINNED_RECIPES := 3
const INSTALL_ID_BYTES := 16  # random bytes in an install id: 128 bits, so two installs never share one
const BUS_MASTER := "Master"
const BUS_MUSIC := "Music"
const BUS_AMBIENCE := "Ambience"
const BUS_SFX := "SFX"
const AUDIO_BUSES: Array[String] = [BUS_MASTER, BUS_MUSIC, BUS_AMBIENCE, BUS_SFX]
const MUTE_THRESHOLD := 0.001  # linear gain at or below which a bus is muted
const MIN_LINEAR_GAIN := 0.0001  # floor passed to linear_to_db to avoid -INF
const CAMERA_ZOOM_MIN := 0.8
const CAMERA_ZOOM_MAX := 2.4
const PRESET_CUSTOM := "Custom"
const PRESET_AUTO := "Auto"  # the preset that fits this PC (see HardwareTier and AutoQuality)
const DEFAULT_PRESET := PRESET_AUTO
const FALLBACK_PRESET := "High"  # the values before anything is loaded, and what a headless run counts as
const GRAPHICS_PRESET_ORDER: Array[String] = ["Low", "Medium", "High", "Ultra"]
const VOLUMETRIC_FOG_OFF := 0
const VOLUMETRIC_FOG_WEATHER := 1
const VOLUMETRIC_FOG_ON := 2
const RENDER_SCALE_MIN := 0.5
const RENDER_SCALE_MAX := 1.0
const MAX_3D_PIXELS := 2560 * 1440  # with limit_resolution the 3D view renders no more than this and is upscaled
const DEFAULT_RESOLUTION := Vector2i(1600, 900)
const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1366, 768),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
	Vector2i(3840, 2160),
	Vector2i(5120, 2160),  # 5K ultrawide
]
const UI_SCALE_MIN := 0.8
const UI_SCALE_MAX := 1.5
const UI_SCALE_STEP := 0.1
const UI_SCALE_DEFAULT := 1.0
const DENSITY_MIN := 0.2
const DENSITY_MAX := 1.0
const HINT_TEXT_SMALL := "small"
const HINT_TEXT_NORMAL := "normal"
const HINT_TEXT_LARGE := "large"
const HINT_TEXT_DEFAULT := HINT_TEXT_NORMAL
const HINT_TEXT_ORDER: Array[String] = [HINT_TEXT_SMALL, HINT_TEXT_NORMAL, HINT_TEXT_LARGE]
const HINT_TEXT_PX: Dictionary = {
	HINT_TEXT_SMALL: 11,
	HINT_TEXT_NORMAL: 13,
	HINT_TEXT_LARGE: 17,
}

const GRAPHICS_PRESETS: Dictionary = {
	"Low": {
		"shadow_atlas_size": 1024,
		"shadow_filter_quality": RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
		"shadow_mode": DirectionalLight3D.SHADOW_ORTHOGONAL,
		"msaa_3d": Viewport.MSAA_DISABLED,
		"screen_space_aa": Viewport.SCREEN_SPACE_AA_DISABLED,
		"use_taa": false,
		"render_scale": 0.7,
		"scaling_3d_mode": Viewport.SCALING_3D_MODE_BILINEAR,
		"anisotropic_filtering": Viewport.ANISOTROPY_2X,
		"ssao_enabled": false,
		"ssao_quality": RenderingServer.ENV_SSAO_QUALITY_MEDIUM,
		"ssil_enabled": false,
		"sdfgi_enabled": false,
		"ssr_enabled": false,
		"volumetric_fog_mode": VOLUMETRIC_FOG_OFF,
		"scatter_density": 0.4,
		"particle_density": 0.4,
		"fps_cap": 60,
	},
	"Medium": {
		"shadow_atlas_size": 2048,
		"shadow_filter_quality": RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		"shadow_mode": DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS,
		"msaa_3d": Viewport.MSAA_2X,
		"screen_space_aa": Viewport.SCREEN_SPACE_AA_FXAA,
		"use_taa": false,
		"render_scale": 0.85,
		"scaling_3d_mode": Viewport.SCALING_3D_MODE_BILINEAR,
		"anisotropic_filtering": Viewport.ANISOTROPY_4X,
		"ssao_enabled": false,
		"ssao_quality": RenderingServer.ENV_SSAO_QUALITY_MEDIUM,
		"ssil_enabled": false,
		"sdfgi_enabled": false,
		"ssr_enabled": false,
		"volumetric_fog_mode": VOLUMETRIC_FOG_OFF,
		"scatter_density": 0.7,
		"particle_density": 0.7,
		"fps_cap": 0,
	},
	"High": {
		"shadow_atlas_size": 4096,
		"shadow_filter_quality": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM,
		"shadow_mode": DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS,
		"msaa_3d": Viewport.MSAA_2X,
		"screen_space_aa": Viewport.SCREEN_SPACE_AA_SMAA,
		"use_taa": false,
		"render_scale": 1.0,
		"scaling_3d_mode": Viewport.SCALING_3D_MODE_BILINEAR,
		"anisotropic_filtering": Viewport.ANISOTROPY_8X,
		"ssao_enabled": true,
		"ssao_quality": RenderingServer.ENV_SSAO_QUALITY_MEDIUM,
		"ssil_enabled": true,
		"sdfgi_enabled": false,
		"ssr_enabled": false,
		"volumetric_fog_mode": VOLUMETRIC_FOG_OFF,
		"scatter_density": 1.0,
		"particle_density": 1.0,
		"fps_cap": 0,
	},
	"Ultra": {
		"shadow_atlas_size": 8192,
		"shadow_filter_quality": RenderingServer.SHADOW_QUALITY_SOFT_HIGH,
		"shadow_mode": DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS,
		"msaa_3d": Viewport.MSAA_8X,
		"screen_space_aa": Viewport.SCREEN_SPACE_AA_SMAA,
		"use_taa": false,
		"render_scale": 1.0,
		"scaling_3d_mode": Viewport.SCALING_3D_MODE_BILINEAR,
		"anisotropic_filtering": Viewport.ANISOTROPY_16X,
		"ssao_enabled": true,
		"ssao_quality": RenderingServer.ENV_SSAO_QUALITY_HIGH,
		"ssil_enabled": true,
		"sdfgi_enabled": false,
		"ssr_enabled": true,
		"volumetric_fog_mode": VOLUMETRIC_FOG_ON,
		"scatter_density": 1.0,
		"particle_density": 1.0,
		"fps_cap": 0,
	},
}

static var path: String = PATH  # overridden by tests so real settings.cfg is never touched
static var last_address := ""  # the host address last joined by hand, offered again next time
static var master_volume: float = 0.8
static var music_volume: float = 0.7
static var ambience_volume: float = 0.8
static var sfx_volume: float = 0.8
static var fullscreen: bool = true
static var vsync: bool = true
static var resolution: Vector2i = DEFAULT_RESOLUTION:
	set(value):
		resolution = value if (value.x >= 640 and value.y >= 360) else DEFAULT_RESOLUTION
static var always_names: bool = false  # keep name tags of everything near the camera on screen (key N)
static var show_fps: bool = false  # F3 FPS and frame-time readout
static var floating_numbers: bool = true  # "+N Item" labels floating up when items are collected
static var machine_lamps: bool = true  # show status lamps above nearby machines
static var play_intro: bool = true  # a new game opens with the intro cinematic
static var drill_deposit_name: bool = true  # show the deposit name on drill ghosts and placed drills
static var drill_deposit_icon: bool = true  # show the deposit resource icon on drill ghosts and placed drills
static var chatter: bool = true  # show small speech bubbles above nearby settlers
static var footprints: bool = true  # footprints, walk dust and grass bending round walkers (FootprintView)
static var pinned_recipes: Array[String] = []  # up to MAX_PINNED_RECIPES recipe ids pinned to the HUD checklist
static var ui_scale: float = UI_SCALE_DEFAULT:
	set(value):
		ui_scale = clamp_ui_scale(value)
static var hint_text_size: String = HINT_TEXT_DEFAULT:  # small, normal, or large HUD hint line
	set(value):
		hint_text_size = normalize_hint_text_size(value)
static var muted_alerts: Array[String] = []  # alert ids the player hid (see Alerts.ALERTS)
static var alert_chime := false  # a soft tone when a new alert appears
const AUTO_PAUSE_STORM := "storm_warning"
const AUTO_PAUSE_ARRIVAL := "arrival"
const AUTO_PAUSE_GOAL := "goal"
const AUTO_PAUSE_ALERT := "alert"

static var auto_pause_storm_warning := false  # pause once when a storm warning starts
static var auto_pause_arrival := false  # pause once when a settler visitor arrives
static var auto_pause_goal := false  # pause once when a colony goal completes
static var auto_pause_alert := false  # pause once when a new alert appears
static var adjacent_handoff := true  # producers push output into the building next to them
static var seasons := true  # four seasons of 8 days (see Seasons); off keeps the lush look all year
static var confirm_remove := true  # ask before the remove key deletes a structure
static var buildings_placed := 0  # counts placements so the ghost control hint hides after the first 3
static var copied_layout: Array = []  # the one copy slot (see Blueprint), saved so it survives a restart
static var camera_zoom := 1.25:
	set(value):
		camera_zoom = clampf(value, CAMERA_ZOOM_MIN, CAMERA_ZOOM_MAX)
static var camera_edge_pan := false  # pan the camera when the mouse nears the screen edge
static var camera_nudge := true  # the view jumps slightly when a mining hit lands
static var camera_screen_relative_move := true  # WASD follows camera yaw (false = world axes)

static var graphics_preset: String = FALLBACK_PRESET  # tools that load no settings must never run Auto
static var auto_cap := ""  # the level Auto stepped down to on this GPU; empty while it never had to
static var shadow_atlas_size: int = 4096
static var shadow_filter_quality: int = RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM
static var shadow_mode: int = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
static var msaa_3d: int = int(GRAPHICS_PRESETS[FALLBACK_PRESET]["msaa_3d"])
static var screen_space_aa: int = int(GRAPHICS_PRESETS[FALLBACK_PRESET]["screen_space_aa"])
static var use_taa: bool = false
static var render_scale: float = 1.0
static var limit_resolution := true  # keep big screens fast (see effective_render_scale)
static var scaling_3d_mode: int = Viewport.SCALING_3D_MODE_BILINEAR
static var anisotropic_filtering: int = Viewport.ANISOTROPY_8X
static var ssao_enabled: bool = true
static var ssao_quality: int = RenderingServer.ENV_SSAO_QUALITY_MEDIUM
static var ssil_enabled: bool = bool(GRAPHICS_PRESETS[FALLBACK_PRESET]["ssil_enabled"])
static var sdfgi_enabled: bool = false
static var ssr_enabled: bool = false
static var volumetric_fog_mode: int = int(GRAPHICS_PRESETS[FALLBACK_PRESET]["volumetric_fog_mode"])
static var scatter_density: float = 1.0
static var particle_density: float = 1.0
static var fps_cap: int = 0
## Rebound keys: action -> PackedInt32Array of keys (see InputSetup). Unchanged actions are absent.
static var key_bindings: Dictionary = {}

static var _listeners: Array[Callable] = []


## Registers a callback invoked whenever `apply()` finishes (e.g. WorldLight, MeadowScatter).
static func add_listener(cb: Callable) -> void:
	if cb.is_valid() and cb not in _listeners:
		_listeners.append(cb)


static func remove_listener(cb: Callable) -> void:
	_listeners.erase(cb)


static func _notify_listeners() -> void:
	var alive: Array[Callable] = []
	for cb: Callable in _listeners:
		if cb.is_valid():
			cb.call()
			alive.append(cb)
	_listeners = alive


## The named preset Auto stands for right now.
static func auto_level() -> String:
	var detected := FALLBACK_PRESET
	if DisplayServer.get_name() != "headless":
		detected = HardwareTier.recommend(HardwareTier.current_specs())
	if auto_cap.is_empty():
		return detected
	var level := mini(GRAPHICS_PRESET_ORDER.find(detected), GRAPHICS_PRESET_ORDER.find(auto_cap))
	return GRAPHICS_PRESET_ORDER[maxi(level, 0)]


## Steps Auto down one level and remembers it. False when not on Auto or already on the lowest.
static func lower_auto_quality() -> bool:
	var level := GRAPHICS_PRESET_ORDER.find(auto_level())
	if graphics_preset != PRESET_AUTO or level <= 0:
		return false
	auto_cap = GRAPHICS_PRESET_ORDER[level - 1]
	apply_graphics_preset(PRESET_AUTO)
	return true


## Applies a graphics preset (`Auto`, `Low`, `Medium`, `High`, `Ultra`) to all individual fields.
static func apply_graphics_preset(preset_name: String, should_apply := true, should_save := true) -> void:
	var level := auto_level() if preset_name == PRESET_AUTO else preset_name
	if not GRAPHICS_PRESETS.has(level):
		return
	var preset: Dictionary = GRAPHICS_PRESETS[level]
	shadow_atlas_size = int(preset["shadow_atlas_size"])
	shadow_filter_quality = int(preset["shadow_filter_quality"])
	shadow_mode = int(preset["shadow_mode"])
	msaa_3d = int(preset["msaa_3d"])
	screen_space_aa = int(preset["screen_space_aa"])
	use_taa = bool(preset["use_taa"])
	render_scale = float(preset["render_scale"])
	scaling_3d_mode = int(preset["scaling_3d_mode"])
	anisotropic_filtering = int(preset["anisotropic_filtering"])
	ssao_enabled = bool(preset["ssao_enabled"])
	ssao_quality = int(preset["ssao_quality"])
	ssil_enabled = bool(preset["ssil_enabled"])
	sdfgi_enabled = bool(preset["sdfgi_enabled"])
	ssr_enabled = bool(preset["ssr_enabled"])
	volumetric_fog_mode = int(preset["volumetric_fog_mode"])
	scatter_density = float(preset["scatter_density"])
	particle_density = float(preset["particle_density"])
	fps_cap = int(preset["fps_cap"])
	graphics_preset = preset_name
	if should_apply:
		apply()
	if should_save:
		save()


## Returns the matching preset name if current values equal one, or `Custom`.
static func detect_graphics_preset() -> String:
	for preset_name: String in GRAPHICS_PRESET_ORDER:
		var preset: Dictionary = GRAPHICS_PRESETS[preset_name]
		if (
			shadow_atlas_size == int(preset["shadow_atlas_size"])
			and shadow_filter_quality == int(preset["shadow_filter_quality"])
			and shadow_mode == int(preset["shadow_mode"])
			and msaa_3d == int(preset["msaa_3d"])
			and screen_space_aa == int(preset["screen_space_aa"])
			and use_taa == bool(preset["use_taa"])
			and is_equal_approx(render_scale, float(preset["render_scale"]))
			and scaling_3d_mode == int(preset["scaling_3d_mode"])
			and anisotropic_filtering == int(preset["anisotropic_filtering"])
			and ssao_enabled == bool(preset["ssao_enabled"])
			and ssao_quality == int(preset["ssao_quality"])
			and ssil_enabled == bool(preset["ssil_enabled"])
			and sdfgi_enabled == bool(preset["sdfgi_enabled"])
			and ssr_enabled == bool(preset["ssr_enabled"])
			and volumetric_fog_mode == int(preset["volumetric_fog_mode"])
			and is_equal_approx(scatter_density, float(preset["scatter_density"]))
			and is_equal_approx(particle_density, float(preset["particle_density"]))
			and fps_cap == int(preset["fps_cap"])
		):
			return preset_name
	return PRESET_CUSTOM


## Updates one individual graphics option and switches `graphics_preset` to `Custom`.
static func set_graphics_option(key: String, value: Variant, should_apply := true, should_save := true) -> void:
	match key:
		"shadow_atlas_size":
			shadow_atlas_size = maxi(256, int(value))
		"shadow_filter_quality":
			shadow_filter_quality = int(value)
		"shadow_mode":
			shadow_mode = int(value)
		"msaa_3d":
			msaa_3d = int(value)
		"screen_space_aa":
			screen_space_aa = int(value)
		"use_taa":
			use_taa = bool(value)
		"render_scale":
			render_scale = clampf(float(value), RENDER_SCALE_MIN, RENDER_SCALE_MAX)
		"scaling_3d_mode":
			scaling_3d_mode = int(value)
		"anisotropic_filtering":
			anisotropic_filtering = int(value)
		"ssao_enabled":
			ssao_enabled = bool(value)
		"ssao_quality":
			ssao_quality = int(value)
		"ssil_enabled":
			ssil_enabled = bool(value)
		"sdfgi_enabled":
			sdfgi_enabled = bool(value)
		"ssr_enabled":
			ssr_enabled = bool(value)
		"volumetric_fog_mode":
			volumetric_fog_mode = clampi(int(value), VOLUMETRIC_FOG_OFF, VOLUMETRIC_FOG_ON)
		"scatter_density":
			scatter_density = clampf(float(value), DENSITY_MIN, DENSITY_MAX)
		"particle_density":
			particle_density = clampf(float(value), DENSITY_MIN, DENSITY_MAX)
		"fps_cap":
			fps_cap = maxi(0, int(value))
		_:
			return
	graphics_preset = PRESET_CUSTOM
	if should_apply:
		apply()
	if should_save:
		save()


## Applies viewport-level AA, scaling, and anisotropic filtering settings (no-op in headless mode).
static func apply_to_viewport(vp: Viewport) -> void:
	if vp == null or DisplayServer.get_name() == "headless":
		return
	vp.msaa_3d = msaa_3d as Viewport.MSAA
	vp.screen_space_aa = screen_space_aa as Viewport.ScreenSpaceAA
	vp.use_taa = use_taa
	var window := vp as Window
	var pixels: Vector2i = window.size if window != null else (vp as SubViewport).size
	var scale := effective_render_scale(pixels)
	# FSR keeps an image the limit shrank sharper than a plain stretch would
	var stretched := scale < render_scale and scaling_3d_mode == Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if stretched else scaling_3d_mode as Viewport.Scaling3DMode
	vp.scaling_3d_scale = scale
	vp.anisotropic_filtering_level = anisotropic_filtering as Viewport.AnisotropicFiltering


## The 3D render scale for a window of `pixels`: the chosen one, lowered when limit_resolution is on and the
## window holds more than MAX_3D_PIXELS. A 5120x2160 window renders at 0.58.
static func effective_render_scale(pixels: Vector2i) -> float:
	var chosen := clampf(render_scale, RENDER_SCALE_MIN, RENDER_SCALE_MAX)
	if not limit_resolution or pixels.x * pixels.y <= MAX_3D_PIXELS:
		return chosen
	# may go below RENDER_SCALE_MIN, which only bounds the player's own choice: a 7680x4320 window needs 0.33
	return minf(chosen, sqrt(float(MAX_3D_PIXELS) / (pixels.x * pixels.y)))


## Clamps a UI scale factor to [UI_SCALE_MIN, UI_SCALE_MAX] (80%..150%) in 10% steps.
static func clamp_ui_scale(value: float) -> float:
	return snappedf(clampf(value, UI_SCALE_MIN, UI_SCALE_MAX), UI_SCALE_STEP)


## Applies `ui_scale` to `vp` (or the SceneTree root window when null).
static func apply_ui_scale(vp: Viewport = null) -> void:
	var target := vp
	if target == null:
		var tree := Engine.get_main_loop() as SceneTree
		if tree != null:
			target = tree.root
	if target is Window:
		(target as Window).content_scale_factor = clamp_ui_scale(ui_scale)


## Normalizes a hint text size key to one of `small`, `normal`, or `large`.
static func normalize_hint_text_size(value: String) -> String:
	var low := value.to_lower()
	return low if low in HINT_TEXT_ORDER else HINT_TEXT_DEFAULT


## Returns the pixel font size for the HUD hint line matching `hint_text_size`.
static func hint_font_px() -> int:
	return int(HINT_TEXT_PX.get(normalize_hint_text_size(hint_text_size), int(HINT_TEXT_PX[HINT_TEXT_DEFAULT])))


## Ensures Master, Music, Ambience and SFX buses exist on AudioServer and send to Master.
static func ensure_buses() -> void:
	# The engine writes a bus's send without locking, even when the value is unchanged. The audio thread reading it
	# then dereferences a null bus and crashes (#692), so the lock holds it off.
	AudioServer.lock()
	for i in range(1, AUDIO_BUSES.size()):
		var bus_name: String = AUDIO_BUSES[i]
		var idx := AudioServer.get_bus_index(bus_name)
		if idx == -1:
			AudioServer.add_bus()
			idx = AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, BUS_MASTER)
	AudioServer.unlock()


## Returns true if auto-pause is enabled for `trigger` (`storm_warning`, `arrival`, `goal`, `alert`).
static func auto_pause_enabled(trigger: String) -> bool:
	match trigger:
		AUTO_PAUSE_STORM:
			return auto_pause_storm_warning
		AUTO_PAUSE_ARRIVAL:
			return auto_pause_arrival
		AUTO_PAUSE_GOAL:
			return auto_pause_goal
		AUTO_PAUSE_ALERT:
			return auto_pause_alert
		_:
			return false


static func _apply_bus(bus_name: String, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	var clamped := clampf(linear, 0.0, 1.0)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(clamped, MIN_LINEAR_GAIN)))
	AudioServer.set_bus_mute(idx, clamped <= MUTE_THRESHOLD)


static func load_and_apply() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		graphics_preset = DEFAULT_PRESET
	else:
		master_volume = clampf(float(cfg.get_value("audio", "master_volume", master_volume)), 0.0, 1.0)
		music_volume = clampf(float(cfg.get_value("audio", "music_volume", music_volume)), 0.0, 1.0)
		ambience_volume = clampf(float(cfg.get_value("audio", "ambience_volume", ambience_volume)), 0.0, 1.0)
		sfx_volume = clampf(float(cfg.get_value("audio", "sfx_volume", sfx_volume)), 0.0, 1.0)
		fullscreen = bool(cfg.get_value("display", "fullscreen", fullscreen))
		vsync = bool(cfg.get_value("display", "vsync", vsync))
		var saved_res: Variant = cfg.get_value("display", "resolution", resolution)
		if saved_res is Vector2i:
			resolution = saved_res as Vector2i
		last_address = str(cfg.get_value("net", "last_address", last_address))
		always_names = bool(cfg.get_value("ui", "always_names", always_names))
		show_fps = bool(cfg.get_value("ui", "show_fps", show_fps))
		floating_numbers = bool(cfg.get_value("ui", "floating_numbers", floating_numbers))
		machine_lamps = bool(cfg.get_value("ui", "machine_lamps", machine_lamps))
		play_intro = bool(cfg.get_value("ui", "play_intro", play_intro))
		drill_deposit_name = bool(cfg.get_value("ui", "drill_deposit_name", drill_deposit_name))
		drill_deposit_icon = bool(cfg.get_value("ui", "drill_deposit_icon", drill_deposit_icon))
		chatter = bool(cfg.get_value("ui", "chatter", chatter))
		footprints = bool(cfg.get_value("ui", "footprints", footprints))
		set_pinned_recipes(_packed_to_strings(cfg.get_value("ui", "pinned_recipes", PackedStringArray())), false)
		ui_scale = float(cfg.get_value("ui", "ui_scale", ui_scale))
		hint_text_size = String(cfg.get_value("ui", "hint_text_size", hint_text_size))
		muted_alerts.clear()
		for id: String in cfg.get_value("alerts", "muted", PackedStringArray()):
			muted_alerts.append(id)
		alert_chime = bool(cfg.get_value("alerts", "chime", alert_chime))
		auto_pause_storm_warning = bool(cfg.get_value("auto_pause", "storm_warning", auto_pause_storm_warning))
		auto_pause_arrival = bool(cfg.get_value("auto_pause", "arrival", auto_pause_arrival))
		auto_pause_goal = bool(cfg.get_value("auto_pause", "goal", auto_pause_goal))
		auto_pause_alert = bool(cfg.get_value("auto_pause", "alert", auto_pause_alert))
		adjacent_handoff = bool(cfg.get_value("game", "adjacent_handoff", adjacent_handoff))
		seasons = bool(cfg.get_value("game", "seasons", seasons))
		confirm_remove = bool(cfg.get_value("game", "confirm_remove", confirm_remove))
		buildings_placed = int(cfg.get_value("game", "buildings_placed", buildings_placed))
		var layout: Variant = cfg.get_value("game", "copied_layout", copied_layout)
		if layout is Array:
			copied_layout = layout
		camera_zoom = float(cfg.get_value("camera", "zoom", camera_zoom))
		camera_edge_pan = bool(cfg.get_value("camera", "edge_pan", camera_edge_pan))
		camera_nudge = bool(cfg.get_value("camera", "nudge", camera_nudge))
		camera_screen_relative_move = bool(cfg.get_value("camera", "screen_relative_move", camera_screen_relative_move))
		graphics_preset = String(cfg.get_value("graphics", "preset", graphics_preset))
		# "High" was the default before Auto existed, so a file from then holding it is not a choice
		if graphics_preset == FALLBACK_PRESET and not cfg.has_section_key("graphics", "auto_gpu"):
			graphics_preset = PRESET_AUTO
		var same_gpu := str(cfg.get_value("graphics", "auto_gpu", "")) == RenderingServer.get_video_adapter_name()
		auto_cap = str(cfg.get_value("graphics", "auto_cap", "")) if same_gpu else ""
		shadow_atlas_size = maxi(256, int(cfg.get_value("graphics", "shadow_atlas_size", shadow_atlas_size)))
		shadow_filter_quality = int(cfg.get_value("graphics", "shadow_filter_quality", shadow_filter_quality))
		shadow_mode = int(cfg.get_value("graphics", "shadow_mode", shadow_mode))
		msaa_3d = int(cfg.get_value("graphics", "msaa_3d", msaa_3d))
		screen_space_aa = int(cfg.get_value("graphics", "screen_space_aa", screen_space_aa))
		use_taa = bool(cfg.get_value("graphics", "use_taa", use_taa))
		render_scale = clampf(float(cfg.get_value("graphics", "render_scale", render_scale)), RENDER_SCALE_MIN, RENDER_SCALE_MAX)
		scaling_3d_mode = int(cfg.get_value("graphics", "scaling_3d_mode", scaling_3d_mode))
		anisotropic_filtering = int(cfg.get_value("graphics", "anisotropic_filtering", anisotropic_filtering))
		ssao_enabled = bool(cfg.get_value("graphics", "ssao_enabled", ssao_enabled))
		ssao_quality = int(cfg.get_value("graphics", "ssao_quality", ssao_quality))
		ssil_enabled = bool(cfg.get_value("graphics", "ssil_enabled", ssil_enabled))
		sdfgi_enabled = bool(cfg.get_value("graphics", "sdfgi_enabled", sdfgi_enabled))
		ssr_enabled = bool(cfg.get_value("graphics", "ssr_enabled", ssr_enabled))
		volumetric_fog_mode = clampi(int(cfg.get_value("graphics", "volumetric_fog_mode", volumetric_fog_mode)), VOLUMETRIC_FOG_OFF, VOLUMETRIC_FOG_ON)
		limit_resolution = bool(cfg.get_value("graphics", "limit_resolution", limit_resolution))
		scatter_density = clampf(float(cfg.get_value("graphics", "scatter_density", scatter_density)), DENSITY_MIN, DENSITY_MAX)
		particle_density = clampf(float(cfg.get_value("graphics", "particle_density", particle_density)), DENSITY_MIN, DENSITY_MAX)
		fps_cap = maxi(0, int(cfg.get_value("graphics", "fps_cap", fps_cap)))
		_load_key_bindings(cfg)
	# a named preset means today's values for it, not the ones saved when it was picked
	apply_graphics_preset(graphics_preset, false, false)
	apply()


static func _load_key_bindings(cfg: ConfigFile) -> void:
	key_bindings.clear()
	for action: String in InputSetup.rebindable_actions():
		var saved: Variant = cfg.get_value("controls", action, PackedInt32Array())
		if saved is PackedInt32Array and not (saved as PackedInt32Array).is_empty():
			key_bindings[action] = saved
	InputSetup.apply_key_bindings()


static func apply() -> void:
	ensure_buses()
	_apply_bus(BUS_MASTER, master_volume)
	_apply_bus(BUS_MUSIC, music_volume)
	_apply_bus(BUS_AMBIENCE, ambience_volume)
	_apply_bus(BUS_SFX, sfx_volume)
	Engine.max_fps = maxi(0, fps_cap)
	apply_ui_scale()
	if DisplayServer.get_name() == "headless":
		_notify_listeners()
		return
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != mode:
		DisplayServer.window_set_mode(mode)
	if not fullscreen and DisplayServer.window_get_size() != resolution:
		DisplayServer.window_set_size(resolution)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	RenderingServer.directional_shadow_atlas_set_size(shadow_atlas_size, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(shadow_filter_quality as RenderingServer.ShadowQuality)
	var half_size: bool = ssao_quality != RenderingServer.ENV_SSAO_QUALITY_HIGH
	RenderingServer.environment_set_ssao_quality(ssao_quality as RenderingServer.EnvironmentSSAOQuality, half_size, 0.5, 2, 50.0, 300.0)
	_notify_listeners()


## A random id of this install, made on first use, kept in the settings file and never shown. An online host saves it
## with a player's colonist, so they get it back. It is not derived from anything about the computer or its user.
static func install_id() -> String:
	var cfg := ConfigFile.new()
	cfg.load(path)  # a missing file leaves it empty
	var id := str(cfg.get_value("game", "install_id", ""))
	if id.is_empty():
		id = Crypto.new().generate_random_bytes(INSTALL_ID_BYTES).hex_encode()
		cfg.set_value("game", "install_id", id)
		cfg.save(path)
	return id


static func save() -> void:
	var stored := ConfigFile.new()
	stored.load(path)
	var cfg := ConfigFile.new()
	if stored.has_section_key("game", "install_id"):  # only `install_id` makes one; a rewrite must not lose it
		cfg.set_value("game", "install_id", stored.get_value("game", "install_id"))
	cfg.set_value("net", "last_address", last_address)
	cfg.set_value("audio", "master_volume", clampf(master_volume, 0.0, 1.0))
	cfg.set_value("audio", "music_volume", clampf(music_volume, 0.0, 1.0))
	cfg.set_value("audio", "ambience_volume", clampf(ambience_volume, 0.0, 1.0))
	cfg.set_value("audio", "sfx_volume", clampf(sfx_volume, 0.0, 1.0))
	cfg.set_value("display", "fullscreen", fullscreen)
	cfg.set_value("display", "vsync", vsync)
	cfg.set_value("display", "resolution", resolution)
	cfg.set_value("ui", "always_names", always_names)
	cfg.set_value("ui", "show_fps", show_fps)
	cfg.set_value("ui", "floating_numbers", floating_numbers)
	cfg.set_value("ui", "machine_lamps", machine_lamps)
	cfg.set_value("ui", "play_intro", play_intro)
	cfg.set_value("ui", "drill_deposit_name", drill_deposit_name)
	cfg.set_value("ui", "drill_deposit_icon", drill_deposit_icon)
	cfg.set_value("ui", "chatter", chatter)
	cfg.set_value("ui", "footprints", footprints)
	cfg.set_value("ui", "pinned_recipes", PackedStringArray(pinned_recipes))
	cfg.set_value("ui", "ui_scale", clamp_ui_scale(ui_scale))
	cfg.set_value("ui", "hint_text_size", normalize_hint_text_size(hint_text_size))
	cfg.set_value("alerts", "muted", PackedStringArray(muted_alerts))
	cfg.set_value("alerts", "chime", alert_chime)
	cfg.set_value("auto_pause", "storm_warning", auto_pause_storm_warning)
	cfg.set_value("auto_pause", "arrival", auto_pause_arrival)
	cfg.set_value("auto_pause", "goal", auto_pause_goal)
	cfg.set_value("auto_pause", "alert", auto_pause_alert)
	cfg.set_value("game", "adjacent_handoff", adjacent_handoff)
	cfg.set_value("game", "seasons", seasons)
	cfg.set_value("game", "confirm_remove", confirm_remove)
	cfg.set_value("game", "buildings_placed", buildings_placed)
	cfg.set_value("game", "copied_layout", copied_layout)
	cfg.set_value("camera", "zoom", camera_zoom)
	cfg.set_value("camera", "edge_pan", camera_edge_pan)
	cfg.set_value("camera", "nudge", camera_nudge)
	cfg.set_value("camera", "screen_relative_move", camera_screen_relative_move)
	cfg.set_value("graphics", "preset", graphics_preset)
	cfg.set_value("graphics", "auto_gpu", RenderingServer.get_video_adapter_name())
	cfg.set_value("graphics", "auto_cap", auto_cap)
	cfg.set_value("graphics", "shadow_atlas_size", shadow_atlas_size)
	cfg.set_value("graphics", "shadow_filter_quality", shadow_filter_quality)
	cfg.set_value("graphics", "shadow_mode", shadow_mode)
	cfg.set_value("graphics", "msaa_3d", msaa_3d)
	cfg.set_value("graphics", "screen_space_aa", screen_space_aa)
	cfg.set_value("graphics", "use_taa", use_taa)
	cfg.set_value("graphics", "render_scale", render_scale)
	cfg.set_value("graphics", "limit_resolution", limit_resolution)
	cfg.set_value("graphics", "scaling_3d_mode", scaling_3d_mode)
	cfg.set_value("graphics", "anisotropic_filtering", anisotropic_filtering)
	cfg.set_value("graphics", "ssao_enabled", ssao_enabled)
	cfg.set_value("graphics", "ssao_quality", ssao_quality)
	cfg.set_value("graphics", "ssil_enabled", ssil_enabled)
	cfg.set_value("graphics", "sdfgi_enabled", sdfgi_enabled)
	cfg.set_value("graphics", "ssr_enabled", ssr_enabled)
	cfg.set_value("graphics", "volumetric_fog_mode", volumetric_fog_mode)
	cfg.set_value("graphics", "scatter_density", scatter_density)
	cfg.set_value("graphics", "particle_density", particle_density)
	cfg.set_value("graphics", "fps_cap", fps_cap)
	for action: String in key_bindings:
		cfg.set_value("controls", action, key_bindings[action])
	cfg.save(path)


## True when `id` is currently in the pinned recipe checklist.
static func is_recipe_pinned(id: String) -> bool:
	return id in pinned_recipes


## Toggles `id` in `pinned_recipes` (capped at MAX_PINNED_RECIPES).
## Returns true when toggled, false when the cap prevented adding a new pin.
static func toggle_pinned_recipe(id: String, should_save := true) -> bool:
	if id == "":
		return false
	if id in pinned_recipes:
		pinned_recipes.erase(id)
		if should_save:
			save()
		return true
	if pinned_recipes.size() >= MAX_PINNED_RECIPES:
		return false
	pinned_recipes.append(id)
	if should_save:
		save()
	return true


## Replaces `pinned_recipes` with a deduplicated slice of at most MAX_PINNED_RECIPES ids.
static func set_pinned_recipes(ids: Array[String], should_save := true) -> void:
	var next: Array[String] = []
	for id: String in ids:
		if id == "" or id in next:
			continue
		next.append(id)
		if next.size() >= MAX_PINNED_RECIPES:
			break
	pinned_recipes = next
	if should_save:
		save()


static func _packed_to_strings(raw: Variant) -> Array[String]:
	var out: Array[String] = []
	if raw is PackedStringArray:
		for s: String in raw:
			out.append(s)
	elif raw is Array:
		for v: Variant in raw:
			out.append(String(v))
	return out


## Restores player-facing settings to their default values, preserving internal progress counters.
static func reset_defaults() -> void:
	master_volume = 0.8
	music_volume = 0.7
	ambience_volume = 0.8
	sfx_volume = 0.8
	fullscreen = true
	vsync = true
	resolution = DEFAULT_RESOLUTION
	always_names = false
	show_fps = false
	floating_numbers = true
	machine_lamps = true
	play_intro = true
	drill_deposit_name = true
	drill_deposit_icon = true
	chatter = true
	footprints = true
	camera_nudge = true
	limit_resolution = true
	pinned_recipes.clear()
	ui_scale = UI_SCALE_DEFAULT
	hint_text_size = HINT_TEXT_DEFAULT
	muted_alerts.clear()
	alert_chime = false
	auto_pause_storm_warning = false
	auto_pause_arrival = false
	auto_pause_goal = false
	auto_pause_alert = false
	adjacent_handoff = true
	seasons = true
	confirm_remove = true
	auto_cap = ""
	apply_graphics_preset(DEFAULT_PRESET, false, false)
	InputSetup.reset_key_bindings()
	apply()
	save()
