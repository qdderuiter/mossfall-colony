class_name GeothermalTap
extends Building
## Stands on a vent (Vents) and makes the same power day and night in any weather: `power_make` on its
## Buildings row. While it produces, the fans turn, the status lamp glows and the chimney steams.

const FAN_PREFIX := "anim_fan"  # the two fans, anim_fan and anim_fan_2
const FAN_RAD_PER_SECOND := 5.0  # per game second
const STATUS_MAT := "emit_status"
const STEAM_RADIUS_M := 0.12  # the chimney mouth
const STEAM_PUFFS := 10


func power_output() -> float:
	return float(Buildings.def(id).power_make)


func info_text() -> String:
	return "Geothermal tap: %d power, day and night" % roundi(power_output())


func is_producing() -> bool:
	return power_output() > 0.0


func spin_speed(node_name: String) -> float:
	return FAN_RAD_PER_SECOND if node_name.begins_with(FAN_PREFIX) and is_producing() else 0.0


func emission_scale(mat_name: String) -> float:
	if mat_name == STATUS_MAT:
		return 1.0 if is_producing() else 0.0
	return super(mat_name)


func lamp_material() -> String:
	return STATUS_MAT


func make_steam() -> CPUParticles3D:
	return SteamPuffs.make(STEAM_RADIUS_M, STEAM_PUFFS)
