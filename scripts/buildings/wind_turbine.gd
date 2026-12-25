class_name WindTurbine
extends Building
## Makes power from the wind. Output follows Weather.wind: BASE_POWER on an ordinary hour, more on the
## highlands and in a dust storm, half on a calm hour. Its rotor (the anim_rotor node) turns with the output.

static var BASE_POWER: float:  # power on an ordinary hour
	get:
		return Tuning.num("wind_power")
const HIGHLANDS_MULT := 1.5  # the highlands are windier than the plains
const STORM_MULT := 2.0  # a full dust storm; it ramps in and out with the event
const CALM_MULT := 0.5  # an hour whose wind is under CALM_BELOW
const CALM_BELOW := 0.3  # wind strength (0..1) under which the hour counts as calm
const ROTOR_RAD_PER_SECOND := 2.0  # rotor speed at BASE_POWER; it scales with output
const ROTOR_NODE := "anim_rotor"


## Output for one hour's conditions. Pure, so the multipliers can be checked one by one.
static func output_for(highlands: bool, wind_strength: float, storm: float) -> float:
	var out := BASE_POWER
	if highlands:
		out *= HIGHLANDS_MULT
	out *= lerpf(1.0, STORM_MULT, storm)
	if wind_strength < CALM_BELOW:
		out *= CALM_MULT
	return out


func power_output() -> float:
	var highlands := world.gen.region_at(cell) == WorldGen.Region.HIGHLANDS
	return output_for(highlands, Weather.wind_now(), Weather.storm_now())


func spin_speed(node_name: String) -> float:
	if node_name != ROTOR_NODE:
		return 0.0
	return ROTOR_RAD_PER_SECOND * power_output() / BASE_POWER


func info_text() -> String:
	return "Wind turbine: %.1f power" % power_output()
