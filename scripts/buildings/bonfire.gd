class_name Bonfire
extends Building
## The festival bonfire: settlers gather round it (see Festivals); using it during a festival sends them back.
## Its model and flames come from tools/blender/bonfire_model.py.

const GLOW_BY_DAY := 0.8  # multiplier of the lanterns' emission and of the firelight on the ground
const GLOW_BY_NIGHT := 1.1  # below Decor.LAMP_LIT, which burns this small orange glass out to white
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


## The model's `lamp_fire` takes the lanterns' warm yellow: ember red turns the wooden posts scarlet.
func lamp_material() -> String:
	return Decor.LAMP_MATERIAL


func emission_scale(mat_name: String) -> float:
	if mat_name == Decor.LAMP_MATERIAL:
		return GLOW_BY_NIGHT if GameClock.daylight() < Habitat.LIT_BELOW else GLOW_BY_DAY
	return 1.0
