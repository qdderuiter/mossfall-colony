class_name LoadingPlanet
extends Control
## The toy on the loading screen (#725): a small planet with a moon. It turns slowly while a run is built and
## fast near the end; clicking or dragging it spins it up and throws off dust. `progress` comes from main.gd,
## which hands back a frame between its build steps so this can move and take input.

signal finished  # the run is built

const RADIUS := 56.0
const SLOW_SPIN := 0.7  # radians per second
const FAST_SPIN := 5.0
const FAST_FROM := 0.57  # progress at which about 2 s of a load remain (the ground cover step and after)
const CLICK_SPIN := 6.0  # extra radians per second a click adds
const MAX_BOOST := 18.0
const BOOST_FADE := 6.0  # extra radians per second lost each second
const DRAG_SPIN := 0.012  # radians the planet turns per pixel dragged
const BURST_DUST := 14  # motes a click throws off
const DRAG_DUST := 2  # motes a drag step throws off
const DUST_LIFE := 0.7  # seconds
const MAX_DUST := 60  # a fast mouse sends hundreds of drag steps a second: unlimited motes stalled the game
const DUST_SPEED := Vector2(60.0, 190.0)  # px per second, slowest and fastest
const DUST_SIZE := 3.5
const MOON_RADIUS := 10.0
const MOON_ORBIT := Vector2(96.0, 30.0)  # half width and half height of the tilted orbit
const SEA := Color(0.11, 0.38, 0.46)
const LAND := Color(0.45, 0.66, 0.3)
const DUST := Color(0.95, 0.72, 0.42)
const MOON := Color(0.72, 0.72, 0.76)
const SHADE := Color(0.0, 0.0, 0.05, 0.3)
## Land patches as (longitude rad, height -1..1, size as a share of the radius).
const PATCHES: Array[Vector3] = [Vector3(0.0, -0.45, 0.3), Vector3(0.9, 0.15, 0.36), Vector3(2.2, -0.1, 0.24),
	Vector3(3.1, 0.5, 0.28), Vector3(4.3, -0.3, 0.34), Vector3(5.4, 0.3, 0.22)]

var progress := 0.0  # share of the run built, 0..1
var angle := 0.0
var boost := 0.0  # extra spin from the player, fading
var dust: Array[Dictionary] = []  # {pos, velocity, life}
var _dragging := false


func _init() -> void:
	custom_minimum_size = Vector2(MOON_ORBIT.x, RADIUS) * 2.0 + Vector2.ONE * MOON_RADIUS * 2.0
	mouse_filter = Control.MOUSE_FILTER_STOP


## Radians per second right now.
func spin() -> float:
	return (FAST_SPIN if progress >= FAST_FROM else SLOW_SPIN) + boost


func finish() -> void:
	progress = 1.0
	finished.emit()


func burst(motes := BURST_DUST) -> void:
	boost = minf(boost + CLICK_SPIN * motes / BURST_DUST, MAX_BOOST)
	for i in mini(motes, MAX_DUST - dust.size()):
		var way := Vector2.from_angle(randf() * TAU)
		dust.append({"pos": size / 2.0 + way * RADIUS, "velocity": way * randf_range(DUST_SPEED.x, DUST_SPEED.y), "life": DUST_LIFE})


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.button_index == MOUSE_BUTTON_LEFT:
		_dragging = click.pressed
		if click.pressed:
			burst()
		accept_event()
	var motion := event as InputEventMouseMotion
	if motion != null and _dragging:
		angle += motion.relative.x * DRAG_SPIN
		burst(DRAG_DUST)
		accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept"):  # a gamepad or keyboard plays along too
		burst()


func _process(delta: float) -> void:
	angle = fmod(angle + spin() * delta, TAU)
	boost = maxf(boost - BOOST_FADE * delta, 0.0)
	for mote in dust:
		mote.pos += mote.velocity * delta
		mote.life -= delta
	dust = dust.filter(func(mote: Dictionary) -> bool: return mote.life > 0.0)
	queue_redraw()


func _draw() -> void:
	var centre := size / 2.0
	var orbit := Vector2(cos(angle), sin(angle))
	var moon := centre + orbit * MOON_ORBIT
	if orbit.y < 0.0:  # the far half of the orbit passes behind the planet
		draw_circle(moon, MOON_RADIUS, MOON)
	draw_circle(centre, RADIUS, SEA)
	for patch in PATCHES:
		var longitude := patch.x + angle
		var facing := cos(longitude)
		if facing <= 0.0:
			continue
		var reach := sqrt(1.0 - patch.y * patch.y) * RADIUS  # half width of the planet at this height
		var at := centre + Vector2(sin(longitude) * reach, patch.y * RADIUS)
		# squeezed sideways towards the rim, so the patch looks wrapped round a ball
		draw_set_transform(at, 0.0, Vector2(facing, 1.0))
		draw_circle(Vector2.ZERO, patch.z * RADIUS * (1.0 - absf(patch.y) * 0.4), LAND)
		draw_set_transform(Vector2.ZERO)
	draw_arc(centre, RADIUS * 0.82, -PI * 0.35, PI * 0.65, 32, SHADE, RADIUS * 0.36, true)  # night side
	if orbit.y >= 0.0:
		draw_circle(moon, MOON_RADIUS, MOON)
	for mote in dust:
		draw_circle(mote.pos, DUST_SIZE, Color(DUST, mote.life / DUST_LIFE))
