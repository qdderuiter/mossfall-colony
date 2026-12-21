class_name LodRule
extends RefCounted
## Screen-size LOD rule (#351): which `<id>_lod.glb` far mesh a plant, rock or machine uses, from its projected
## height on screen. The camera is orthographic, so distance means nothing; only zoom, pitch and the model's
## size do. The thresholds and the formula come from PR #350 (reference height 900 px, 1 m = 64 / 1.47 px at zoom 1).

const FAR_SUFFIX := "_lod"
const MODEL_EXT := ".glb"
const ENTER_PX := "enter_px"  # at or below this projected height the far mesh is used
const RESTORE_PX := "restore_px"  # at or above this the near mesh is back; in between the tier is kept (hysteresis)
const MODELS := "models"
const GROUPS := {
	"trees": {MODELS: ["tree_jungle", "tree_golden", "tree_palm", "palm_tall", "palm_leaning"], ENTER_PX: 320.0, RESTORE_PX: 350.0},
	"small_plants": {MODELS: ["palm_pup", "plant_0", "plant_1", "plant_2"], ENTER_PX: 90.0, RESTORE_PX: 105.0},
	"rock": {MODELS: ["rock"], ENTER_PX: 66.0, RESTORE_PX: 80.0},
	"machines": {MODELS: ["refinery", "grow_dome", "silo"], ENTER_PX: 225.0, RESTORE_PX: 250.0},
}
const PITCH := CameraRig.PITCH_DEG * PI / 180.0  # radians; camera tilt below the horizon: tall things foreshorten by cos, depth by sin
const MIN_VIEW_CHANGE := 0.001  # relative zoom change (or yaw change in radians) that is worth re-checking every instance


## Group name of a model path such as "res://assets/models/trees/tree_jungle.glb" ("" for models without far meshes).
static func group_of(path: String) -> String:
	var id := path.get_file().get_basename()
	for group: String in GROUPS:
		if id in (GROUPS[group][MODELS] as Array):
			return group
	return ""


## Path of the far mesh of a near model, or "" when it has no tier group or no far mesh exists.
static func far_path(near_path: String) -> String:
	if group_of(near_path) == "":
		return ""
	var far := near_path.get_basename() + FAR_SUFFIX + MODEL_EXT
	return far if ResourceLoader.exists(far) else ""


## Pixels per metre of ground on screen: the viewport height over the orthographic view height (equals zoom * 64 / 1.47 at 900 px).
static func px_per_metre(camera: Camera3D) -> float:
	return camera.get_viewport().get_visible_rect().size.y / maxf(camera.size, 0.001)


## Horizontal unit vector the camera looks along (its depth axis on the ground).
static func view_forward(camera: Camera3D) -> Vector3:
	var fwd := -camera.global_transform.basis.z
	fwd.y = 0.0
	return fwd.normalized() if fwd.length() > 0.001 else Vector3.FORWARD


## Projected on-screen height (px) of a model whose unscaled bounding box is `size` (m), placed with `basis`
## (rotation and scale). Height foreshortens by cos(pitch); the footprint extent along the view axis adds sin(pitch).
static func screen_px(size: Vector3, basis: Basis, px_per_m: float, forward: Vector3) -> float:
	var height := size.y * basis.y.length()
	var depth := absf(basis.x.dot(forward)) * size.x + absf(basis.z.dot(forward)) * size.z
	return (height * cos(PITCH) + depth * sin(PITCH)) * px_per_m


## The tier after seeing `px`: far at or below the group's enter height, near at or above its restore height,
## unchanged in between.
static func next_far(group: String, px: float, is_far: bool) -> bool:
	var rule: Dictionary = GROUPS[group]
	if is_far:
		return px < float(rule[RESTORE_PX])
	return px <= float(rule[ENTER_PX])


## Bounding-box size of a model's meshes in its own space, for `screen_px`.
static func model_size(root: Node3D) -> Vector3:
	var box := AABB()
	var first := true
	for mi in ModelLoader.mesh_instances(root):
		var xf := Transform3D.IDENTITY
		var n: Node = mi
		while n != root and n is Node3D:
			xf = (n as Node3D).transform * xf
			n = n.get_parent()
		var part := xf * mi.mesh.get_aabb()
		box = part if first else box.merge(part)
		first = false
	return box.size
