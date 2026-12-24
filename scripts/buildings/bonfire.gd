class_name Bonfire
extends Building
## The festival bonfire: settlers gather round it (see Festivals); using it during a festival sends them back.
## Its model and flames come from tools/blender/bonfire_model.py.

const EMBER_MATERIAL := "emit_ember"
const EMBER_BY_DAY := 1.0  # emission multiplier, also the strength of the firelight on the ground
const EMBER_BY_NIGHT := 1.6
const LANTERN_BY_DAY := 1.6  # emission multiplier: the lanterns stay lit in daylight, unlike a lamp post
const LANTERN_BY_NIGHT := 2.2  # below Decor.LAMP_LIT, which burns this small orange glass out to white
const LANTERN_POSTS: Array[Vector2] = [Vector2(-0.62, -0.62), Vector2(0.62, -0.62), Vector2(-0.62, 0.62), Vector2(0.62, 0.62)]  # m from the fire, POST_OFFSET in bonfire_model.py
const POST_HALF_WIDTH_M := 0.068  # the iron shoe at the foot of a post


func info_text() -> String:
	var f: Dictionary = Festivals.EVENTS.festival
	return "Bonfire: settlers gather here every %dth day at %02d:00" % [f.day_interval, f.start_hour]


func use_hint(player: Player) -> String:
	return InputSetup.with_keys("{use}: send everyone back to work" if world.colony.festivals.active else "{use}: sit", player)


func interact(player: Player) -> String:
	if not world.colony.festivals.active:
		return player.try_sit(self)
	world.colony.festivals.dismiss()
	return "Everyone heads back to their routine"


## The embers light the ground from the model's `lamp_fire`.
func lamp_material() -> String:
	return EMBER_MATERIAL


func emission_scale(mat_name: String) -> float:
	var dark := GameClock.daylight() < Habitat.LIT_BELOW
	match mat_name:
		Decor.LAMP_MATERIAL:
			return LANTERN_BY_NIGHT if dark else LANTERN_BY_DAY
		EMBER_MATERIAL:
			return EMBER_BY_NIGHT if dark else EMBER_BY_DAY
	return 1.0
