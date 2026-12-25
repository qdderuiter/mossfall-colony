extends Building
## Makes power in daylight.

static var MAX_POWER: float:
	get:
		return Tuning.num("solar_power")


func power_output() -> float:
	return MAX_POWER * GameClock.daylight() * zone_mult * Weather.solar_mult_now()


func hums() -> bool:
	return power_output() > 0.0


func info_text() -> String:
	var bonus := bonus_text()
	return "Solar panel: %.1f power%s" % [power_output(), "  (%s)" % bonus if bonus != "" else ""]
