class_name WeatherFx
extends Node3D
## What the weather looks like around the camera: falling rain, wet ground, the morning fog veil and the
## storm wind in the foliage, the comet and star rain streaks (#254), plus the falling meteor, its impact and the
## craters it leaves. The rules live in
## `Weather` and `World`; this only reads them.

const VEIL_SHADER := preload("res://scripts/world/fog_veil.gdshader")

## One emitter, the most drops ever alive. Cost at 1600x900 on an RX 6650 XT: +0.04 ms GPU, under +0.01 ms CPU
## per frame (the ticket allows 0.8 ms).
const RAIN_DROPS := 400
const RAIN_BOX_THICKNESS_M := 0.1  # half height of the emission box: a thin sheet of sky
const RAIN_HEIGHT_M := 9.0  # drops start this far above the camera focus
const RAIN_SPEED_M := 16.0  # metres per second
const DROP_SIZE_M := Vector2(0.025, 0.5)  # a thin streak
const DROP_COLOR := Color(0.78, 0.88, 1.0, 0.5)
const RAIN_AABB := AABB(Vector3(-45.0, -15.0, -35.0), Vector3(90.0, 30.0, 70.0))  # covers the widest zoom

const FOG_CLEAR_M := 3.5  # metres round the screen centre that stay clear
const FOG_FULL_M := 12.0  # metres from the centre where the veil is thickest
const FOG_DAY := Color(0.86, 0.89, 0.92)
const FOG_DARK := Color(0.30, 0.36, 0.50)  # fog before sunrise, so it does not shine in the dark
const FOG_LAYER := 0  # above the 3D world, below every HUD layer

const WIND_CALM := 0.03  # metres of peak foliage travel (the `wind_strength` shader global)
const WIND_STORM := 0.08

# Comet: a slow bright head high over the view, crossing from left to right during its night.
const COMET_TRAVEL_M := 14.0  # sideways distance it covers
const COMET_OFFSET_M := Vector3(0.0, 4.0, -3.0)  # from the camera focus: upper part of the screen
const COMET_HEAD_R_M := 0.35
const COMET_TAIL_M := 5.0
const COMET_TAIL_DIR := Vector3(-1.0, 0.25, -0.35)  # trails behind and up-screen
const COMET_HEAD_COLOR := Color(0.9, 0.98, 1.0)
const COMET_TAIL_COLOR := Color(0.45, 0.8, 1.0, 0.45)
const COMET_HALO_M := 2.6
# Star rain: short bright streaks falling slantwise all over the view.
const STARS := 70
const STAR_SECONDS := 0.9
const STAR_SPEED_M := 11.0
const STAR_DIR := Vector3(0.7, -0.6, 0.4)
const STAR_LENGTH_M := 1.3
const STAR_RADIUS_M := 0.035
const STAR_HEIGHT_M := 6.0
const STAR_COLOR := Color(1.0, 0.97, 0.85, 0.9)

const METEOR_FROM_M := Vector3(-7.0, 11.0, -5.0)  # where the streak appears, relative to its target
const METEOR_HEAD_R_M := 0.3
const METEOR_TAIL_M := 3.5
const METEOR_HEAD_COLOR := Color(1.0, 0.92, 0.7)
const METEOR_TAIL_COLOR := Color(1.0, 0.5, 0.15, 0.6)
const FLASH_SECONDS := 0.7
const FLASH_RADIUS_M := 2.6  # the soft burst at its widest
const FLASH_LIGHT_RANGE_M := 14.0
const FLASH_LIGHT_ENERGY := 8.0
const DUST_PUFFS := 40
const DUST_SECONDS := 1.6
const DUST_SPEED_M := Vector2(2.5, 6.0)  # metres per second (min, max)
const DUST_PUFF_M := 1.1
const DUST_COLOR := Color(0.85, 0.72, 0.56, 0.95)
const GLOW_HEIGHT_M := 0.7  # the light and halo over a meteor deposit that is still there
const GLOW_SIZE_M := 2.4
const GLOW_ALPHA := 0.35
const GLOW_LIGHT_ENERGY := 2.0
const GLOW_LIGHT_RANGE_M := 3.5
const CRATER_SIZE_M := Vector3(3.4, 1.0, 3.4)  # decal box: wider than the deposit, shallow so walls stay clean
const CRATER_PX := 128  # crater texture side
const CRATER_FLOOR_R := 0.5  # radii as fractions of the decal half width: scorched floor, rim, ejecta to 1
const CRATER_RIM_R := 0.68
const CRATER_RAYS := 11
const CRATER_FLOOR_COLOR := Color(0.09, 0.07, 0.06, 0.9)
const CRATER_RIM_COLOR := Color(0.72, 0.55, 0.38, 0.95)
const CRATER_EJECTA_COLOR := Color(0.2, 0.14, 0.1, 0.75)

var camera: CameraRig
var terrain: TerrainView
var world: World
var meteor: Node3D  # the falling streak, hidden between falls
var comet: Node3D  # hidden outside comet nights
var star_rain: GPUParticles3D
var _star_box: ParticleProcessMaterial
var crater_decals := {}  # cell -> Decal
var glows := {}  # cell -> Node3D: halo and light over a meteor deposit not yet mined out
var _crater_texture: ImageTexture
var rain: GPUParticles3D
var veil: ColorRect
var _rain_box: ParticleProcessMaterial
var _veil_material: ShaderMaterial
var _wind := WIND_CALM


func _ready() -> void:
	_build_rain()
	_build_veil()
	_build_meteor()
	_build_comet()
	_build_star_rain()
	world.meteor_landed.connect(_impact)
	world.sky_drops.landed.connect(_on_drop_landed)
	world.craters_changed.connect(_sync_craters)
	world.building_placed.connect(func(_b: Building) -> void: _sync_craters())
	world.building_removed.connect(func(_b: Building) -> void: _sync_craters())
	world.deposit_depleted.connect(func(_c: Vector2i) -> void: _sync_craters())
	_sync_craters()  # a loaded save restored its craters before this view existed
	# The global outlives a scene reload, so a run loaded after a storm starts calm again.
	RenderingServer.global_shader_parameter_set("wind_strength", WIND_CALM)


func _process(_delta: float) -> void:
	var rain_strength := Weather.intensity_now("rain")
	terrain.set_wetness(rain_strength)
	rain.emitting = rain_strength > 0.0
	rain.visible = rain.emitting
	rain.amount_ratio = clampf(rain_strength * GameSettings.particle_density, 0.0, 1.0)
	rain.speed_scale = 0.0 if GameClock.is_paused() else 1.0  # like anim_time: stops when paused
	if rain.emitting:
		_follow_camera()
	_update_veil(Weather.intensity_now("fog"))
	_update_meteor()
	_update_comet()
	_update_star_rain()
	var wind := lerpf(WIND_CALM, WIND_STORM, Weather.storm_now())
	if wind != _wind:  # written on change only, so a screenshot's wind_strength= preview survives calm weather
		_wind = wind
		RenderingServer.global_shader_parameter_set("wind_strength", wind)


## Centres the emitter over the visible ground. A drop high up shows further up the screen than the spot it
## falls on, so the box sits half the fall height "down-screen" of the focus.
func _follow_camera() -> void:
	var pitch := deg_to_rad(CameraRig.PITCH_DEG)
	var focus := Space.to_3d(camera.focus_px())
	var view := get_viewport().get_visible_rect().size
	var half_w := camera.size * view.x / maxf(view.y, 1.0) * 0.5
	var half_d := camera.size / sin(pitch) * 0.5
	rain.position = focus + Vector3(0.0, RAIN_HEIGHT_M, RAIN_HEIGHT_M * 0.5 / tan(pitch))
	_rain_box.emission_box_extents = Vector3(half_w, RAIN_BOX_THICKNESS_M, half_d)


func _update_veil(strength: float) -> void:
	veil.visible = strength > 0.0
	if not veil.visible:
		return
	var view := get_viewport().get_visible_rect().size
	_veil_material.set_shader_parameter("strength", strength)
	_veil_material.set_shader_parameter("aspect", view.x / maxf(view.y, 1.0))
	# The shader measures in screen heights and `camera.size` is the screen height in metres.
	_veil_material.set_shader_parameter("clear_radius", FOG_CLEAR_M / camera.size)
	_veil_material.set_shader_parameter("full_radius", FOG_FULL_M / camera.size)
	_veil_material.set_shader_parameter("fog_color", FOG_DARK.lerp(FOG_DAY, GameClock.daylight()))


func _build_rain() -> void:
	var drop_material := StandardMaterial3D.new()
	drop_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	drop_material.albedo_color = DROP_COLOR
	var drop := QuadMesh.new()
	drop.size = DROP_SIZE_M
	drop.material = drop_material
	_rain_box = ParticleProcessMaterial.new()
	_rain_box.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_rain_box.direction = Vector3.DOWN
	_rain_box.spread = 0.0
	_rain_box.gravity = Vector3.ZERO
	_rain_box.initial_velocity_min = RAIN_SPEED_M
	_rain_box.initial_velocity_max = RAIN_SPEED_M
	rain = GPUParticles3D.new()
	rain.name = "Rain"
	rain.amount = RAIN_DROPS
	rain.lifetime = RAIN_HEIGHT_M / RAIN_SPEED_M  # a drop dies as it reaches the ground
	rain.preprocess = rain.lifetime  # already falling on the first frame
	rain.local_coords = false  # drops stay where they fall while the camera moves on
	rain.visibility_aabb = RAIN_AABB
	rain.process_material = _rain_box
	rain.draw_pass_1 = drop
	rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rain.emitting = false
	add_child(rain)


func _build_veil() -> void:
	var layer := CanvasLayer.new()
	layer.layer = FOG_LAYER
	add_child(layer)
	_veil_material = ShaderMaterial.new()
	_veil_material.shader = VEIL_SHADER
	veil = ColorRect.new()
	veil.name = "FogVeil"
	veil.material = _veil_material
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.visible = false
	layer.add_child(veil)


## Ground point (3D) in the middle of `cell`.
func _ground_at(cell: Vector2i) -> Vector3:
	var px := world.center_of(cell)
	return Space.to_3d(px, terrain.height_at_px(px))


func _update_meteor() -> void:
	var fall := world.falling_meteor()
	meteor.visible = not fall.is_empty()
	if meteor.visible:
		var target := _ground_at(fall.cell)
		meteor.position = (target + METEOR_FROM_M).lerp(target, fall.progress)


func _update_comet() -> void:
	var strength := Weather.intensity_now("comet")
	comet.visible = strength > 0.0
	if not comet.visible:
		return
	var hours := GameClock.absolute_hours()
	var begin := Weather.event_start(Weather.world_seed, "comet", hours)
	var progress := clampf((hours - begin) / float(Weather.EVENTS.comet.hours), 0.0, 1.0)
	comet.position = Space.to_3d(camera.focus_px()) + COMET_OFFSET_M + Vector3.RIGHT * (progress - 0.5) * COMET_TRAVEL_M
	comet.scale = Vector3.ONE * strength  # swells in and shrinks away with the event


func _update_star_rain() -> void:
	var strength := Weather.intensity_now("star_rain")
	star_rain.emitting = strength > 0.0
	star_rain.visible = star_rain.emitting
	if not star_rain.emitting:
		return
	star_rain.amount_ratio = clampf(strength * GameSettings.particle_density, 0.0, 1.0)
	star_rain.speed_scale = 0.0 if GameClock.is_paused() else 1.0
	var view := get_viewport().get_visible_rect().size
	var half_w := camera.size * view.x / maxf(view.y, 1.0) * 0.5
	var half_d := camera.size / sin(deg_to_rad(CameraRig.PITCH_DEG)) * 0.5
	star_rain.position = Space.to_3d(camera.focus_px()) + Vector3.UP * STAR_HEIGHT_M
	_star_box.emission_box_extents = Vector3(half_w, RAIN_BOX_THICKNESS_M, half_d)


func _build_comet() -> void:
	comet = Node3D.new()
	comet.name = "Comet"
	comet.visible = false
	add_child(comet)
	var head := SphereMesh.new()
	head.radius = COMET_HEAD_R_M
	head.height = COMET_HEAD_R_M * 2.0
	head.material = _glow_material(COMET_HEAD_COLOR)
	comet.add_child(_mesh_node(head))
	comet.add_child(_mesh_node(_halo(COMET_TAIL_COLOR, COMET_HALO_M)))
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = COMET_HEAD_R_M
	cone.height = COMET_TAIL_M
	cone.material = _glow_material(COMET_TAIL_COLOR)
	var tail := _mesh_node(cone)
	var back := COMET_TAIL_DIR.normalized()
	tail.quaternion = Quaternion(Vector3.UP, back)  # the cone's tip is its +Y end
	tail.position = back * COMET_TAIL_M * 0.5
	comet.add_child(tail)


func _build_star_rain() -> void:
	var streak := CylinderMesh.new()
	streak.top_radius = STAR_RADIUS_M  # +Y is aligned to the velocity: a thick head and a thin tail
	streak.bottom_radius = 0.0
	streak.height = STAR_LENGTH_M
	streak.material = _glow_material(STAR_COLOR)
	_star_box = ParticleProcessMaterial.new()
	_star_box.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_star_box.direction = STAR_DIR.normalized()
	_star_box.spread = 0.0
	_star_box.gravity = Vector3.ZERO
	_star_box.initial_velocity_min = STAR_SPEED_M
	_star_box.initial_velocity_max = STAR_SPEED_M
	_star_box.particle_flag_align_y = true
	star_rain = GPUParticles3D.new()
	star_rain.name = "StarRain"
	star_rain.amount = STARS
	star_rain.lifetime = STAR_SECONDS
	star_rain.preprocess = STAR_SECONDS
	star_rain.local_coords = false
	star_rain.visibility_aabb = RAIN_AABB
	star_rain.process_material = _star_box
	star_rain.draw_pass_1 = streak
	star_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	star_rain.emitting = false
	add_child(star_rain)


func _build_meteor() -> void:
	meteor = meteor_streak()
	meteor.name = "Meteor"
	meteor.visible = false
	add_child(meteor)


## A head ball with a tapered tail pointing back the way it came.
static func meteor_streak() -> Node3D:
	var streak := Node3D.new()
	var head := SphereMesh.new()
	head.radius = METEOR_HEAD_R_M
	head.height = METEOR_HEAD_R_M * 2.0
	head.material = _glow_material(METEOR_HEAD_COLOR)
	streak.add_child(_mesh_node(head))
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = METEOR_HEAD_R_M
	cone.height = METEOR_TAIL_M
	cone.material = _glow_material(METEOR_TAIL_COLOR)
	var tail := _mesh_node(cone)
	var back := METEOR_FROM_M.normalized()
	tail.quaternion = Quaternion(Vector3.UP, back)  # the cone's tip is its +Y end
	tail.position = back * METEOR_TAIL_M * 0.5
	streak.add_child(tail)
	return streak


## A star shard hits like a small meteor; a crate on its parachute only stirs up dust.
func _on_drop_landed(kind: String, cell: Vector2i) -> void:
	if kind == SkyEvents.SHARD:
		_impact(cell)
	else:
		_puff_dust(_ground_at(cell))


## Flash and dust puff on the ground; both free themselves.
func _impact(cell: Vector2i) -> void:
	var at := _ground_at(cell)
	var burst := _halo(METEOR_HEAD_COLOR, 2.0)
	var glow: StandardMaterial3D = burst.material
	var flash := _mesh_node(burst)
	flash.name = "ImpactFlash"
	flash.position = at + Vector3.UP * GLOW_HEIGHT_M
	flash.scale = Vector3.ONE * METEOR_HEAD_R_M
	add_child(flash)
	var lamp := OmniLight3D.new()
	lamp.light_color = METEOR_TAIL_COLOR
	lamp.light_energy = FLASH_LIGHT_ENERGY
	lamp.omni_range = FLASH_LIGHT_RANGE_M
	lamp.position = Vector3.UP
	add_child(lamp)
	lamp.position += at
	var tween := flash.create_tween().set_parallel()
	tween.tween_property(flash, "scale", Vector3.ONE * FLASH_RADIUS_M, FLASH_SECONDS).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(glow, "albedo_color:a", 0.0, FLASH_SECONDS)
	tween.tween_property(lamp, "light_energy", 0.0, FLASH_SECONDS)
	tween.chain().tween_callback(flash.queue_free)
	tween.tween_callback(lamp.queue_free)
	_puff_dust(at)


func _puff_dust(at: Vector3) -> void:
	var puff := QuadMesh.new()
	puff.size = Vector2.ONE * DUST_PUFF_M
	var material := _glow_material(DUST_COLOR)
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.billboard_keep_scale = true
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = _soft_dot()
	puff.material = material
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	var dust := CPUParticles3D.new()
	dust.name = "ImpactDust"
	dust.mesh = puff
	dust.amount = maxi(1, roundi(DUST_PUFFS * clampf(GameSettings.particle_density, 0.0, 1.0)))
	dust.lifetime = DUST_SECONDS
	dust.one_shot = true
	dust.explosiveness = 1.0
	dust.direction = Vector3.UP
	dust.spread = 75.0
	dust.initial_velocity_min = DUST_SPEED_M.x
	dust.initial_velocity_max = DUST_SPEED_M.y
	dust.gravity = Vector3.DOWN * DUST_SPEED_M.y
	dust.damping_min = DUST_SPEED_M.x
	dust.damping_max = DUST_SPEED_M.x
	dust.color_ramp = fade
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dust.position = at
	dust.finished.connect(dust.queue_free)
	add_child(dust)
	dust.emitting = true


## One decal per crater; a crater under a building is hidden until the building goes.
func _sync_craters() -> void:
	for cell: Vector2i in crater_decals.keys():
		if not world.craters.has(cell):
			crater_decals[cell].queue_free()
			crater_decals.erase(cell)
	for cell: Vector2i in world.craters:
		if not crater_decals.has(cell):
			if _crater_texture == null:
				_crater_texture = _paint_crater()
			var decal := Decal.new()
			decal.size = CRATER_SIZE_M
			decal.texture_albedo = _crater_texture
			decal.position = _ground_at(cell)
			add_child(decal)
			crater_decals[cell] = decal
		crater_decals[cell].visible = world.building_at(cell) == null
	_sync_glows()


## A meteor deposit glows in its mineral's colour until it is mined out.
func _sync_glows() -> void:
	for cell: Vector2i in glows.keys():
		if not world.deposit_at(cell).get("meteor", false):
			glows[cell].queue_free()
			glows.erase(cell)
	for cell: Vector2i in world.craters:
		var deposit := world.deposit_at(cell)
		if glows.has(cell) or not deposit.get("meteor", false):
			continue
		var color := Items.item_color(Items.DEPOSITS[deposit.type].item)
		var glow := _mesh_node(_halo(Color(color, GLOW_ALPHA), GLOW_SIZE_M))
		glow.position = _ground_at(cell) + Vector3.UP * GLOW_HEIGHT_M
		var lamp := OmniLight3D.new()
		lamp.light_color = color
		lamp.light_energy = GLOW_LIGHT_ENERGY
		lamp.omni_range = GLOW_LIGHT_RANGE_M
		glow.add_child(lamp)
		add_child(glow)
		glows[cell] = glow


## A soft round additive sprite facing the camera, for fire and glow.
static func _halo(color: Color, size_m: float) -> QuadMesh:
	var material := _glow_material(color)
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	material.albedo_texture = _soft_dot()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size_m
	quad.material = material
	return quad


static func _paint_crater() -> ImageTexture:
	var img := Image.create_empty(CRATER_PX, CRATER_PX, true, Image.FORMAT_RGBA8)
	for y in CRATER_PX:
		for x in CRATER_PX:
			var p := (Vector2(x, y) + Vector2(0.5, 0.5)) / CRATER_PX * 2.0 - Vector2.ONE
			var r := p.length()
			var color := CRATER_FLOOR_COLOR
			if r > CRATER_FLOOR_R:
				color = CRATER_FLOOR_COLOR.lerp(CRATER_RIM_COLOR, smoothstep(CRATER_FLOOR_R, CRATER_RIM_R, r))
			if r > CRATER_RIM_R:
				# ejecta rays: the reach of the spray swings with the angle, from the rim out to the edge
				var reach := lerpf(CRATER_RIM_R, 1.0, 0.5 + 0.5 * sin(p.angle() * CRATER_RAYS))
				color = CRATER_EJECTA_COLOR
				color.a *= 1.0 - smoothstep(CRATER_RIM_R, maxf(reach, CRATER_RIM_R + 0.05), r)
			img.set_pixel(x, y, color)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## A round soft-edged white dot for dust puffs.
static func _soft_dot() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(0.5, 0.0)
	return texture


static func _glow_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = color
	return material


static func _mesh_node(mesh: Mesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node
