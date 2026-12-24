class_name SteamPuffs
## Soft rising puffs for vents and hot springs. All sizes in metres. Not named Steam: that is the GodotSteam plug-in's class (#603).

const LIFETIME_S := 3.0
const RISE_MIN_MPS := 0.25
const RISE_MAX_MPS := 0.55
const PUFF_RADIUS_M := 0.16
const GROW_TO := 2.4  # a puff ends this many times its first size
const COLOR := Color(0.95, 0.97, 1.0, 0.38)


## An emitter whose puffs start on a flat disc of `radius_m` around it.
static func make(radius_m: float, amount: int) -> CPUParticles3D:
	var puff := SphereMesh.new()
	puff.radius = PUFF_RADIUS_M
	puff.height = PUFF_RADIUS_M * 2.0
	puff.radial_segments = 8
	puff.rings = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	puff.material = mat
	var steam := CPUParticles3D.new()
	steam.mesh = puff
	steam.amount = amount
	steam.lifetime = LIFETIME_S
	steam.preprocess = LIFETIME_S  # already steaming when first seen
	steam.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	steam.emission_sphere_radius = radius_m
	steam.direction = Vector3.UP
	steam.spread = 12.0
	steam.gravity = Vector3.ZERO
	steam.initial_velocity_min = RISE_MIN_MPS
	steam.initial_velocity_max = RISE_MAX_MPS
	var grow := Curve.new()
	grow.max_value = GROW_TO
	grow.add_point(Vector2(0.0, 1.0))
	grow.add_point(Vector2(1.0, GROW_TO))
	steam.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, COLOR)
	fade.set_color(1, Color(COLOR, 0.0))
	steam.color_ramp = fade
	steam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return steam
