@tool
class_name AftermathSet
extends CinematicSet
## The crash site in the running game: the real pod and colonist, dressed with the last smoke of the crash. It keeps
## the run hidden and still until its shot, and gives it back to the player at the end.

const DOORWAY := Vector3(-0.1, 0.55, 0.45)  # Metres from the foot of the pod to where the colonist appears.
const LEAP := 0.55  # Metres the colonist rises above a straight line to the ground.
const SQUEEZED := 0.35  # Size of the colonist in the doorway, against full size.
const UNFOLDED_AT := 0.5  # Share of the climb after which the colonist has full size.

@export_range(0.0, 1.0) var hatch := 0.0  ## How far the hatch has swung open.
@export_range(0.0, 1.0) var climb := 0.0  ## How far the colonist is on the way to the ground. 0 is still inside.

var _run: Node3D  # The `Main` scene.
var _pod: Node3D
var _lid: Node3D
var _lid_open := 0.0  # Radians the hatch stands open in the game.
var _colonist: Node3D
var _covers: Array[CanvasLayer] = []  # The HUD and other layers to show again.

@onready var _bursts: Array[Node] = $Bursts.get_children()


## Takes over a finished run until `hand_over`.
func hold(run: Node3D) -> void:
	_run = run
	var views: StopgapViews = run.get("views")
	_pod = views.buildings.find_child("Building_crash_pod_*", false, false) as Node3D
	_lid = _pod.find_child("anim_hatch", true, false) as Node3D
	_lid_open = _lid.rotation.z
	_colonist = views.find_child("Colonist1", false, false) as Node3D
	for layer: CanvasLayer in run.find_children("*", "CanvasLayer", true, false):
		if layer.visible:
			layer.hide()
			_covers.append(layer)
	GameSession.typing = true  # Every key of the game ignores this, Esc included.
	(run.get_node("Ambience") as Ambience).snap_to_gains({})
	(run.get_node("Music") as Music).fade_in()
	# The run is first seen through this shot, which opens closer than the game camera. Its models get ready for
	# that picture now, behind the loading screen: the first frame of the shot used to stall on it.
	run.call(&"settle_views", 1.0 / (get_parent() as AftermathShot).view_share)
	roll(false)


## Shows the run and lets its time pass, or hides and freezes it.
func roll(on: bool) -> void:
	if _run == null:
		return
	_run.visible = on
	_run.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	GameClock.set_speed_index(1 if on else 0)


## Gives camera, HUD and keys back to the player.
func hand_over() -> void:
	if _run == null:
		return
	roll(true)
	for layer in _covers:
		layer.show()
	_covers.clear()
	GameSession.typing = false
	game_camera().make_current()


## Null while no run is held.
func game_camera() -> CameraRig:
	return _run.get("camera") if _run else null


func game_air() -> Environment:
	return (_run.get("light") as WorldLight).env


func show_at(clock: float, _intro_pod: IntroPod) -> void:
	for burst: Burst in _bursts:
		burst.show_at(clock)
	if _run == null:
		return
	global_position = _pod.global_position
	_lid.rotation.z = _lid_open if hatch >= 1.0 else _lid_open * hatch
	_pose_colonist()
	var sun := (_run.get("light") as WorldLight).sun
	for burst: Burst in _bursts:
		(burst.material_override as ShaderMaterial).set_shader_parameter("sunlight", sun.global_basis.z.normalized())


## Moves the body inside the model, because the game places the model itself every frame.
func _pose_colonist() -> void:
	var body := _colonist.get_node("footprint") as Node3D
	var from_door := _pod.global_position + DOORWAY - _colonist.global_position
	var leap := Vector3.UP * LEAP * 4.0 * climb * (1.0 - climb)  # A parabola that peaks at LEAP halfway.
	_colonist.visible = climb > 0.0
	body.position = _colonist.global_basis.inverse() * (from_door * (1.0 - climb) + leap)
	body.scale = Vector3.ONE * lerpf(SQUEEZED, 1.0, minf(climb / UNFOLDED_AT, 1.0))
