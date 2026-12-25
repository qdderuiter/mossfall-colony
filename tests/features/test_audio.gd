extends "res://tests/test_base.gd"
## Adaptive audio.

const INTRO_PICKS := {
	"flight": ["pauliuw", "space-ship-floating-sounds2", 19.5],
	"score": ["qubodup", "atmospheric-puzzles", 18.9],
	"impact": ["Joth", "chunky-explosion", 5.6],
	"hatch": ["sinny", "old-elevator-door", 2.8],
}
const INTRO_ROWS := {
	"Score": ["0.0", "score"],
	"Approach": ["0.0", "flight"],
	"Impact": ["13.5", "impact"],
	"Hatch": ["17.2", "hatch"],
}
const INTRO_LENGTH_SLACK := 0.1  # The lengths are given to a tenth of a second.
const INTRO_IMPACT_AT := 13.5
const INTRO_IMPACT_SLACK := 0.1
const INTRO_HATCH_AT := 17.2
const INTRO_END := 20.0
const INTRO_LOUD_WINDOW := 0.05  # seconds, the window the clips' loudness is measured over
## The owner's picks (#1017): file -> [recording, author, OpenGameArt page]
const PICKS := {
	"pickup.wav": ["Item Pickup", "Joth", "7-assorted-sound-effects-menu-level-up"],
	"build_place.wav": ["dropLeather", "Kenney", "50-rpg-sound-effects"],
	"build_close.wav": ["bookClose", "Kenney", "50-rpg-sound-effects"],
	"build_remove.wav": ["wood_breaking_02", "rubberduck", "100-cc0-metal-and-wood-sfx"],
	"build_open.wav": ["open_001", "Kenney", "interface-sounds"],
	"build_error.wav": ["error_006", "Kenney", "interface-sounds"],
	"ui_hover.wav": ["tick_004", "Kenney", "interface-sounds"],
	"build_focus.wav": ["rollover2", "Kenney", "51-ui-sound-effects-buttons-switches-and-clicks"],
	"build_pick.wav": ["switch1", "Kenney", "51-ui-sound-effects-buttons-switches-and-clicks"],
	"ui_click.wav": ["click2", "Kenney", "51-ui-sound-effects-buttons-switches-and-clicks"],
	"ui_back.wav": ["switch9", "Kenney", "51-ui-sound-effects-buttons-switches-and-clicks"],
	"goal_chime.wav": ["Chime_Confirm", "MouseBYTE", "chimey-ui-sounds"],
	"alert_chime.wav": ["alarm_0", "yd", "short-alarm"],
	"alert_strip.wav": ["retro_beep_03", "rubberduck", "50-cc0-sci-fi-sfx"],
	"scanner_pulse.wav": ["hovermobile_sfx_", "Umplix", "hovermobile-sfx"],
	"scanner_find.wav": ["synth_beep_02", "rubberduck", "50-cc0-retro-synth-sfx"],
	"step_dust_0.wav": ["footstep03", "Kenney", "50-rpg-sound-effects"],
	"step_dust_1.wav": ["footstep05", "Kenney", "50-rpg-sound-effects"],
	"step_dust_2.wav": ["footstep08", "Kenney", "50-rpg-sound-effects"],
	"step_grass_0.wav": ["rustle09", "qubodup", "20-rustles-dry-leaves"],
	"step_grass_1.wav": ["rustle10", "qubodup", "20-rustles-dry-leaves"],
	"step_grass_2.wav": ["rustle17", "qubodup", "20-rustles-dry-leaves"],
	"step_rock_0.wav": ["StoneL2", "Fantozzi", "fantozzis-footsteps-grasssand-stone"],
	"step_rock_1.wav": ["StoneL3", "Fantozzi", "fantozzis-footsteps-grasssand-stone"],
	"step_rock_2.wav": ["StoneR2", "Fantozzi", "fantozzis-footsteps-grasssand-stone"],
	"step_sand_0.wav": ["SandL2", "Fantozzi", "fantozzis-footsteps-grasssand-stone"],
	"step_sand_1.wav": ["SandR1", "Fantozzi", "fantozzis-footsteps-grasssand-stone"],
	"step_sand_2.wav": ["SandR3", "Fantozzi", "fantozzis-footsteps-grasssand-stone"],
	"rain.wav": ["`2`", "Ylmir", "rain-loopable"],
	"storm.wav": ["wind1", "Luke.RUSTLTD", "wind1"],
	"water.wav": ["sfx100v2_loop_water_02", "rubberduck", "100-cc0-sfx-2"],
	"birds.wav": ["Forest_Ambience", "TinyWorlds", "forest-ambience"],
	"crickets.wav": ["crickets_1", "Wolfgang_", "crickets-ambient-noise-loopable"],
	"insects.wav": ["09_Night_River_Crickets_Frogs", "yorgen", "cc0-nature-rain-water-ambiences-11-long-field-recordings-%C2%B7-52-min"],
	"bird_1.wav": ["Seagull Ambient 7", "Rango Mango", "solo-seagull-sound-effects"],
	"bird_2.wav": ["Seagull Ambient 6", "Rango Mango", "solo-seagull-sound-effects"],
	"music/day.ogg": ["Daydream", "Adiutorium", "daydream"],
}


func run() -> bool:
	_test_intro_cues()
	await _test_intro_recordings()
	await _test_adaptive_audio()
	await _test_music_tracks()
	await _test_ui_and_machine_sfx()
	await _test_nearby_machine_loops()
	await _test_water_wave_ambience()
	await _test_soft_footsteps()
	_test_recorded_sounds()
	_test_mining_sounds()
	await _test_picked_sounds()
	_test_bus_setup_while_mixing()
	return true


func _test_intro_cues() -> void:
	var sheet := FileAccess.get_file_as_string("res://docs/art-direction/intro-cinematic.md")
	var credits := FileAccess.get_file_as_string("res://docs/audio-credits.md")
	# Timeline owns retriggers. A looping clip would spill into the next shot or gameplay.
	for cue: String in ["flight", "score", "impact", "hatch"]:
		var filename := "intro_%s.ogg" % cue
		var stream := load("res://assets/audio/" + filename) as AudioStreamOggVorbis
		check(stream != null and stream.get_length() > 0.0 and not stream.loop
			and sheet.contains(filename) and credits.contains(filename),
			"audio: %s loads once and appears in the cue sheet and credits (#314)" % filename)


## The owner's picks for the intro (#1016): one check or more per acceptance bullet.
func _test_intro_recordings() -> void:
	var credits := FileAccess.get_file_as_string("res://docs/audio-credits.md").get_slice("## Intro cinematic", 1).get_slice("\n## ", 0)
	for cue: String in INTRO_PICKS:
		var pick: Array = INTRO_PICKS[cue]  # author, OpenGameArt page, seconds
		var filename := "intro_%s.ogg" % cue
		var credited := Array(credits.split("\n")).any(func(row: String) -> bool:
			return (row.contains(filename) and row.contains(pick[0]) and row.contains("opengameart.org/content/" + pick[1] + ">")
				and row.contains("CC0-1.0")))
		var seconds: float = (load("res://assets/audio/" + filename) as AudioStream).get_length()
		check(credited and absf(seconds - float(pick[2])) < INTRO_LENGTH_SLACK,
			"audio: %s is the %.1f s pick, credited with author, source and CC0-1.0 (#1016) %.2f" % [filename, pick[2], seconds])

	var intro: IntroCinematic = (load("res://scenes/intro/intro_cinematic.tscn") as PackedScene).instantiate()
	add_child(intro)
	var timeline := (intro.get_node("Timeline") as AnimationPlayer).get_animation(IntroCinematic.ANIMATION)
	var impact_at := _cue_time(timeline, "Sound/Impact") + _loudest_at((intro.get_node("Sound/Impact") as AudioStreamPlayer).stream)
	check(absf(impact_at - INTRO_IMPACT_AT) <= INTRO_IMPACT_SLACK,
		"audio: the loudest moment of the impact clip plays at %.3f s, within 0.1 s of 13.5 (#1016)" % impact_at)
	var hatch_at := _cue_time(timeline, "Sound/Hatch")
	var hatch_ends := hatch_at + (intro.get_node("Sound/Hatch") as AudioStreamPlayer).stream.get_length()
	check(is_equal_approx(hatch_at, INTRO_HATCH_AT) and hatch_ends <= INTRO_END,
		"audio: the hatch starts at 17.2 and ends at %.2f s, by 20.0 (#1016)" % hatch_ends)

	var spill: Array[String] = []
	for player: AudioStreamPlayer in intro.get_node("Sound").get_children():
		var stream := player.stream as AudioStreamOggVorbis
		var ends := _cue_time(timeline, "Sound/" + player.name) + stream.get_length()
		if stream.loop or ends > INTRO_END:
			spill.append("%s %.2f" % [player.name, ends])
	check(spill.is_empty() and is_equal_approx(timeline.length, INTRO_END),
		"audio: no intro clip loops or runs past the end of the intro (#1016) %s" % [spill])
	var players := intro.get_node("Sound").get_children()
	var clock := intro.get_node("Timeline") as AnimationPlayer
	var playing := func(player: AudioStreamPlayer) -> bool: return player.playing
	for skipped: bool in [true, false]:
		intro.play()
		clock.advance(INTRO_HATCH_AT)
		await get_tree().process_frame  # The Timeline's `play` calls are deferred.
		var started := players.any(playing)
		if skipped:
			intro.skip()
		else:
			clock.advance(INTRO_END)
		await get_tree().create_timer(IntroCinematic.SOUND_FADE_SECONDS * 2.0).timeout
		check(started and not players.any(playing), "audio: no intro clip plays on after the intro %s (#1016)"
			% ("is skipped" if skipped else "ends"))
	(intro.get_node("Shots/shot_05_aftermath/Set") as AftermathSet).hand_over()
	intro.free()

	var sheet := FileAccess.get_file_as_string("res://docs/art-direction/intro-cinematic.md")
	for player: String in INTRO_ROWS:
		var row: Array = INTRO_ROWS[player]  # start, clip
		check(sheet.contains("| %s | `%s` | [intro_%s.ogg](../../assets/audio/intro_%s.ogg) from 0.0 |" % [row[0], player, row[1], row[1]]),
			"audio: the cue sheet starts %s at %s from 0.0 (#1016)" % [player, row[0]])


## When the Timeline first calls `play` on a sound player.
func _cue_time(timeline: Animation, path: String) -> float:
	var track := timeline.find_track(NodePath(path), Animation.TYPE_METHOD)
	return timeline.track_get_key_time(track, 0) if track >= 0 else INF


## Seconds into the clip of the middle of its loudest window.
func _loudest_at(stream: AudioStream) -> float:
	var playback := stream.instantiate_playback()
	playback.start()
	var rate := AudioServer.get_mix_rate()
	var frames := playback.mix_audio(1.0, int(stream.get_length() * rate))
	var window := int(INTRO_LOUD_WINDOW * rate)
	var energy := 0.0
	var best := 0.0
	var best_end := 0
	for i in frames.size():
		energy += frames[i].length_squared()
		if i >= window:
			energy -= frames[i - window].length_squared()
		if energy > best:
			best = energy
			best_end = i
	return (best_end - window * 0.5) / rate


## Mining, pickups, footsteps and build place/remove play recordings whose credits name a source and licence (#751).
func _test_recorded_sounds() -> void:
	var clips: Array[String] = ["hit_rock", "pickup", "build_place", "build_remove"]
	for surface: String in Footsteps.SURFACE.values():
		for v in Footsteps.VARIANTS:
			clips.append("step_%s_%d" % [surface, v])
	var recorded := FileAccess.get_file_as_string("res://docs/audio-credits.md").get_slice("## Recorded sound effects", 1).get_slice("\n## ", 0)
	var uncredited := clips.filter(func(clip: String) -> bool:
		return not Array(recorded.split("\n")).any(func(row: String) -> bool:
			return row.contains(clip + ".wav") and row.contains("CC0-1.0") and row.contains("https://")))
	var missing := clips.filter(func(clip: String) -> bool: return not load("res://assets/audio/%s.wav" % clip) is AudioStreamWAV)
	check(missing.is_empty(), "audio: all recorded sounds load %s" % [missing])
	check(uncredited.is_empty(), "audio: all %d recorded sounds are credited with source and licence %s" % [clips.size(), uncredited])

	var hits := HitSound.new()
	var chime := PickupChime.new()
	add_child(hits)
	add_child(chime)
	var first := hits.play_hit("rock")
	var hit: AudioStreamPlayer = hits.get_child(0)
	var ping: AudioStreamPlayer = chime.get_child(0)
	check(hit.stream.resource_path.ends_with("hit_rock.wav") and ping.stream.resource_path.ends_with("pickup.wav")
		and hit.bus == GameSettings.BUS_SFX and ping.bus == GameSettings.BUS_SFX and first < hits.play_hit("rock"),
		"audio: mining and pickups play their recordings on the SFX bus, and hits in a row still climb in pitch")
	hits.queue_free()
	chime.queue_free()


## Each deposit plays its own clip, a tougher one lower and with a thud under it (#997).
func _test_mining_sounds() -> void:
	var clips := {
		"rock": "hit_rock", "salt": "hit_salt", "coal": "hit_coal", "sulfur": "hit_sulfur", "bauxite": "hit_bauxite",
		"iron": "hit_iron", "lithium": "hit_iron", "copper": "hit_copper", "titanium": "hit_titanium",
		"gold": "hit_gold", "uranium": "hit_uranium", "crystal": "hit_crystal", "plant": "hit_plant",
		"tree_jungle": "hit_tree", "tree_golden": "hit_tree", "tree_palm": "hit_tree_palm",
	}
	const SITE := "https://opengameart.org/content/"
	var sources := {
		"hit_rock": "breaking-rock", "hit_salt": "75-cc0-breaking-falling-hit-sfx", "hit_coal": "100-cc0-sfx-2",
		"hit_sulfur": "fantozzis-footsteps-grasssand-stone", "hit_bauxite": "moving-boulder", "hit_iron": "100-cc0-sfx",
		"hit_copper": "75-cc0-breaking-falling-hit-sfx", "hit_titanium": "33-metal-clang-sounds-cast-iron-pans",
		"hit_gold": "33-metal-clang-sounds-cast-iron-pans", "hit_uranium": "33-metal-clang-sounds-cast-iron-pans",
		"hit_crystal": "75-cc0-breaking-falling-hit-sfx", "hit_plant": "fantozzis-footsteps-grasssand-stone",
		"hit_tree": "35-wooden-crackshitsdestructions", "hit_tree_palm": "35-wooden-crackshitsdestructions",
		"hit_thud": "100-cc0-metal-and-wood-sfx",
	}
	GameClock.set_speed_index(1)
	var hits := HitSound.new()
	add_child(hits)
	hits.vary = false
	var players := hits.get_children()
	var voice := func() -> AudioStreamPlayer: return players[2 * ((hits._voice_index - 1) % HitSound.VOICE_POOL)]
	var thud := func() -> AudioStreamPlayer: return players[2 * ((hits._voice_index - 1) % HitSound.VOICE_POOL) + 1]
	var rows := Array(FileAccess.get_file_as_string("res://docs/audio-credits.md").split("\n"))
	var wrong: Array = Items.DEPOSITS.keys().filter(func(type: String) -> bool:
		hits.play_hit(type)
		return not (clips.has(type) and voice.call().stream.resource_path == "res://assets/audio/%s.wav" % clips[type]
			and voice.call().playing and voice.call().bus == GameSettings.BUS_SFX))
	var uncredited := sources.keys().filter(func(clip: String) -> bool:
		return not rows.any(func(row: String) -> bool:
			return row.contains(clip + ".wav") and row.contains("CC0-1.0") and row.contains("<%s%s>" % [SITE, sources[clip]])))
	check(wrong.is_empty() and uncredited.is_empty(),
		"audio: all %d deposits play their own clip on the SFX bus and all new clips are credited %s %s" % [Items.DEPOSITS.size(), wrong, uncredited])

	var first := func(type: String) -> float:
		hits._idle_time = HitSound.RESET_IDLE
		return log(hits.play_hit(type)) / log(2.0) * HitSound.SEMITONES_PER_OCTAVE
	var soft := ["plant", "tree_jungle", "tree_golden", "tree_palm"].all(func(type: String) -> bool:
		return is_zero_approx(first.call(type)) and thud.call().volume_db <= HitSound.SILENT_DB and not thud.call().playing)
	var heavy: float = first.call("uranium")
	check(soft and is_equal_approx(heavy, HitSound.TOUGH_SEMITONES) and thud.call().playing
		and thud.call().stream.resource_path.ends_with("hit_thud.wav") and thud.call().bus == GameSettings.BUS_SFX
		and is_equal_approx(thud.call().volume_db, voice.call().volume_db + HitSound.THUD_TOUGH_DB),
		"audio: plants and trees hit at 0 semitones without a thud, uranium at %.2f with its thud at 0 dB" % heavy)

	hits._idle_time = HitSound.RESET_IDLE
	var combo := []
	var thud_pitches := []
	for i in HitSound.MAX_SEMITONES + 3:
		combo.append(log(hits.play_hit("uranium")) / log(2.0) * HitSound.SEMITONES_PER_OCTAVE - HitSound.TOUGH_SEMITONES)
		thud_pitches.append(thud.call().pitch_scale)
	hits._process(HitSound.RESET_IDLE)
	var rested := log(hits.play_hit("uranium")) / log(2.0) * HitSound.SEMITONES_PER_OCTAVE - HitSound.TOUGH_SEMITONES
	var expected := [0, 1, 2, 3, 3, 3]
	check(range(expected.size()).all(func(i: int) -> bool: return is_equal_approx(combo[i] + 1.0, expected[i] + 1.0))
		and thud_pitches.all(func(p: float) -> bool: return p == HitSound.THUD_PITCH) and is_zero_approx(rested),
		"audio: hits in a row rise one semitone each up to +3, reset after a pause, and the thud stays at 1.0 %s" % [combo.map(roundi)])

	var long: Array = Items.DEPOSITS.keys().filter(func(type: String) -> bool:
		var lowest := HitSound.TOUGH_SEMITONES * HitSound.toughness(type) - HitSound.PITCH_VARIATION
		var played: float = HitSound.CLIPS[type].get_length() / pow(2.0, lowest / HitSound.SEMITONES_PER_OCTAVE)
		var limit: float = Items.DEPOSITS[type].hit_time
		return played > limit or (HitSound.toughness(type) > 0.0 and HitSound.THUD.get_length() > limit))
	const SWING := 0.5  # shorter than the uranium clip, as with a fast pick
	hits.play_hit("uranium", SWING)
	hits._process(SWING - HitSound.FADE_OUT / 2.0)
	var faded: bool = voice.call().playing and voice.call().volume_db < HitSound.VOLUME_DB
	hits._process(HitSound.FADE_OUT)
	check(long.is_empty() and faded and not voice.call().playing and not thud.call().playing,
		"audio: every hit clip ends within its deposit's hit_time, and a faster pick fades it out before the next strike %s" % [long])
	hits.queue_free()


## The owner's picks for every other sound (#1017): one check for each acceptance bullet. The footstep bullet is
## `_test_soft_footsteps`.
func _test_picked_sounds() -> void:
	var tag := "picks: "
	var prev_speed := GameClock.speed_index
	var prev_menu := GameSession.menu_open
	GameClock.set_speed_index(1)
	GameSession.menu_open = false

	var sfx := Sfx.new()
	var chime := PickupChime.new()
	var steps := Footsteps.new()
	var ping := ScannerPing.new()
	var strip := AlertStrip.new()
	var amb := Ambience.new()
	var day := Music.make_player("day.ogg")
	for node: Node in [sfx, chime, steps, ping, strip, amb, day]:
		add_child(node)
	amb.set_process(false)

	var rows := Array(FileAccess.get_file_as_string("res://docs/audio-credits.md").split("\n"))
	var wrong: Array[String] = []
	for file: String in PICKS:
		var pick: Array = PICKS[file]  # recording, author, OpenGameArt page
		if not rows.any(func(row: String) -> bool:
			return (row.contains(file.get_file()) and row.contains(pick[0]) and row.contains(pick[1])
				and row.contains("<https://opengameart.org/content/%s>" % pick[2]) and row.contains("CC0-1.0"))):
			wrong.append("credit " + file)
	var expect := func(player: AudioStreamPlayer, file: String, bus: StringName) -> void:
		if player.stream == null or player.stream.resource_path != "res://assets/audio/" + file or player.bus != bus:
			wrong.append("player " + file)
	for id: String in Sfx.UI_ACTIONS:
		var voice := sfx._ui_voices[sfx._ui_index]
		sfx.play_sound(id)
		expect.call(voice, id + ".wav", GameSettings.BUS_SFX)
	expect.call(chime._voices[0], "pickup.wav", GameSettings.BUS_SFX)
	for region: int in Footsteps.SURFACE:
		var stream := steps._stream_for(Footsteps.SURFACE[region])
		if not stream.resource_path.contains("step_%s_" % Footsteps.SURFACE[region]) or steps.bus != GameSettings.BUS_SFX:
			wrong.append("steps " + str(Footsteps.SURFACE[region]))
	expect.call(ping._pulse_player, "scanner_pulse.wav", &"Master")
	expect.call(ping._voices[0], "scanner_find.wav", &"Master")
	expect.call(strip._chime, "alert_strip.wav", &"Master")
	for layer: String in Ambience.LAYERS:
		expect.call(amb._players[layer], layer + ".wav", GameSettings.BUS_AMBIENCE)
	expect.call(amb._rain, "rain.wav", GameSettings.BUS_AMBIENCE)
	expect.call(day, "music/day.ogg", GameSettings.BUS_MUSIC)
	check(wrong.is_empty(), tag + "all %d picked recordings play on their bus and are credited with author, source and CC0-1.0 %s"
		% [PICKS.size(), wrong])

	var noon := Ambience.layer_gains(12.0, WorldGen.Region.JUNGLE)
	var night := Ambience.layer_gains(23.0, WorldGen.Region.JUNGLE)
	var heard := func(layer: String, gains: Dictionary) -> bool:
		amb.snap_to_gains(gains)
		var player: AudioStreamPlayer = amb._players[layer]
		return player.playing and player.volume_db > Ambience.SILENT_DB and is_equal_approx(player.volume_db, Ambience.gain_to_db(gains[layer]))
	check(heard.call("birds", noon) and heard.call("crickets", night),
		tag + "birds are heard by day (gain %.3f) and crickets at night (gain %.3f), as calculated" % [noon.birds, night.crickets])

	var off: Array[String] = []
	var peak := 0.0
	for region: int in Ambience.CRICKETS_BY_REGION:
		for half_hour in 48:
			for storm: float in [0.0, 1.0]:
				var g := Ambience.layer_gains(half_hour * 0.5, region, 1.0, storm, 0.8, false, 1.0)
				var want: float = Ambience.DISTANT_GAIN * g.crickets if region == WorldGen.Region.JUNGLE else 0.0
				peak = maxf(peak, Ambience.sum_gain(g))
				if not is_equal_approx(g.insects, want):
					off.append("%d@%.1f" % [region, half_hour * 0.5])
	check(Ambience.DISTANT_GAIN == 0.4 and off.is_empty() and noon.insects == 0.0 and heard.call("insects", night)
		and peak <= Ambience.MAX_SUM_GAIN + 0.0001,
		tag + "insects play only in the jungle at night, at 0.4 of the crickets (%.3f of %.3f), all layers at most %.3f %s"
		% [night.insects, night.crickets, peak, off])

	var shore := Ambience.layer_gains(12.0, WorldGen.Region.SHORE)
	amb.snap_to_gains(shore)
	amb._region = WorldGen.Region.SHORE
	const STEP := 0.25  # seconds per call
	var calls: Array[float] = []
	var bad_calls := 0
	for i in 4000:
		var before := amb._gull_wait
		amb.step_gulls(STEP)
		if amb._gull_wait > before:
			calls.append(i * STEP)
			if not (amb._gull.playing and amb._gull.bus == GameSettings.BUS_AMBIENCE
					and amb._gull.stream.resource_path.get_file() in ["bird_1.wav", "bird_2.wav"]
					and is_equal_approx(amb._gull.volume_db, Ambience.gain_to_db(Ambience.DISTANT_GAIN * shore.birds))):
				bad_calls += 1
	var gaps: Array[float] = []
	for i in range(1, calls.size()):
		gaps.append(calls[i] - calls[i - 1])
	var silent := func() -> bool:  # a minute and more without a call, with one due at once
		amb._gull_wait = 0.01
		for i in 400:
			amb.step_gulls(STEP)
		return amb._gull_wait == 0.01
	amb._region = WorldGen.Region.RED_PLAINS
	var inland: bool = silent.call()
	amb._region = WorldGen.Region.SHORE
	amb.snap_to_gains(Ambience.layer_gains(23.0, WorldGen.Region.SHORE))
	var at_night: bool = silent.call()
	amb.snap_to_gains(shore)
	amb._storm = 0.5
	var in_storm: bool = silent.call()
	amb._storm = 0.0
	GameClock.set_speed_index(0)
	var while_paused: bool = silent.call() and amb._gull.stream_paused
	GameClock.set_speed_index(1)
	check(gaps.size() > 10 and gaps.min() >= Ambience.GULL_MIN_SECONDS - STEP and gaps.max() <= Ambience.GULL_MAX_SECONDS + STEP
		and Ambience.GULL_MIN_SECONDS == 20.0 and Ambience.GULL_MAX_SECONDS == 45.0 and bad_calls == 0
		and inland and at_night and in_storm and while_paused,
		tag + "seagulls call at the shore by day %.2f to %.2f s apart at 0.4 of the birds, not inland, at night, in a storm or paused %s"
		% [gaps.min(), gaps.max(), [bad_calls, inland, at_night, in_storm, while_paused]])

	var clicks: Array[String] = []
	var looping: Array[AudioStreamPlayer] = [amb._rain]
	for layer: String in Ambience.LAYERS:
		looping.append(amb._players[layer])
	for player in looping:
		var path: String = player.stream.resource_path
		var bytes := FileAccess.get_file_as_bytes(path)
		var samples := bytes.slice(44)  # the header `soundfile` and `wave` write
		var count := samples.size() / 2
		var steepest := 0
		for i in range(1, count):
			steepest = maxi(steepest, absi(samples.decode_s16(i * 2) - samples.decode_s16(i * 2 - 2)))
		var seam := absi(samples.decode_s16(0) - samples.decode_s16(count * 2 - 2))
		var wav := player.stream as AudioStreamWAV
		if seam > steepest or wav.loop_mode != AudioStreamWAV.LOOP_FORWARD or wav.loop_end != count:
			clicks.append("%s seam %d/%d loop_end %d/%d" % [path.get_file(), seam, steepest, wav.loop_end, count])
	var music := day.stream.instantiate_playback()
	music.start()
	var frames := music.mix_audio(1.0, int(day.stream.get_length() * AudioServer.get_mix_rate()))
	var music_seam := (frames[0] - frames[frames.size() - 1]).length()
	var water: float = (amb._players["water"] as AudioStreamPlayer).stream.get_length()
	check(clicks.is_empty() and music_seam < 0.01 and water >= 20.0,
		tag + "all %d ambience loops repeat their whole length without a jump, day music seam %.4f, water.wav %.2f s %s"
		% [looping.size(), music_seam, water, clicks])

	var generated := ["res://scripts/audio/scanner_ping.gd", "res://scripts/ui/alert_strip.gd"].filter(
		func(path: String) -> bool: return FileAccess.get_file_as_string(path).contains("AudioStreamWAV"))
	check(generated.is_empty(), tag + "the scanner and the alert strip generate no tones in code %s" % [generated])

	var writer := FileAccess.get_file_as_string("res://tools/audio/make_sounds.py")
	var written: Array = RegEx.create_from_string("save\\(\"([^\"]+)\"").search_all(writer).map(
		func(hit: RegExMatch) -> String: return hit.get_string(1))
	var overwritten := written.filter(func(name: String) -> bool: return PICKS.has(name + ".wav") or "%" in name)
	check(written.size() == 7 and overwritten.is_empty(), tag + "make_sounds.py writes only %s, no picked file %s" % [written, overwritten])

	for node: Node in [sfx, chime, steps, ping, strip, amb, day]:
		node.queue_free()
	Sfx.current = null
	GameClock.set_speed_index(prev_speed)
	GameSession.menu_open = prev_menu
	await get_tree().process_frame


## Every settings apply runs ensure_buses while the audio thread mixes; an unlocked write there crashed the
## engine (#692). The crash is a race, so the calls are repeated for long enough to hit it.
func _test_bus_setup_while_mixing() -> void:
	const HAMMER_MS := 3000  # unlocked, the crash came within a few seconds
	var until := Time.get_ticks_msec() + HAMMER_MS
	while Time.get_ticks_msec() < until:
		GameSettings.ensure_buses()
	var sfx := AudioServer.get_bus_index(GameSettings.BUS_SFX)
	check(AudioServer.get_bus_send(sfx) == GameSettings.BUS_MASTER,
		"audio: setting up the buses while the mixer runs does not crash it (#692)")


## Adaptive 6-layer ambience, 3 s <= -3 dB crossfades, music, 4 audio buses/sliders, CC0 credits, < 1 ms/frame (#216).
func _test_adaptive_audio() -> void:
	print("Adaptive ambience and music (#216)")
	var tag := "audio: "

	# 1. Six documented reference states return exact expected layer gains (and zoom shifts ground vs sky layers).
	var expected_states := {
		"dawn_plains": {"wind": 0.18, "birds": 0.16, "crickets": 0.07, "water": 0.0, "storm": 0.0, "insects": 0.0},
		"night_jungle": {"wind": 0.10, "birds": 0.0, "crickets": 0.28, "water": 0.0, "storm": 0.0, "insects": 0.112},
		"shore_day": {"wind": 0.16, "birds": 0.09, "crickets": 0.0, "water": 0.256, "storm": 0.0, "insects": 0.0},
		"storm": {"wind": 0.30, "birds": 0.018, "crickets": 0.0, "water": 0.0, "storm": 0.34, "insects": 0.0},
		"paused": {"wind": 0.09, "birds": 0.06, "crickets": 0.0, "water": 0.0, "storm": 0.0, "insects": 0.0},
		"highlands": {"wind": 0.36, "birds": 0.06, "crickets": 0.0, "water": 0.0, "storm": 0.0, "insects": 0.0},
	}
	for state_id: String in expected_states:
		var spec: Dictionary = Ambience.TEST_STATES[state_id]
		var got := Ambience.layer_gains(
			float(spec.hour), int(spec.region), float(spec.water_share),
			float(spec.storm), float(spec.zoom), bool(spec.paused), float(spec.wind_strength)
		)
		var exp: Dictionary = expected_states[state_id]
		var match_all := got.size() == 6
		for layer: String in Ambience.LAYERS:
			match_all = match_all and is_equal_approx(float(got[layer]), float(exp[layer]))
		check(match_all and Ambience.sum_db(got) <= Ambience.MAX_SUM_DB,
			tag + "state '%s' matches documented 6-layer gains %s (sum %.2f dB)" % [state_id, got, Ambience.sum_db(got)])
	var zoom_out := Ambience.layer_gains(12.0, WorldGen.Region.SHORE, 0.8, 0.0, 0.8, false, 0.5)
	var zoom_in := Ambience.layer_gains(12.0, WorldGen.Region.SHORE, 0.8, 0.0, 2.2, false, 0.5)
	check(float(zoom_in.water) > float(zoom_out.water) and float(zoom_out.wind) > float(zoom_in.wind),
		tag + "camera zoom boosts close water/detail when zoomed in and wind when zoomed out")

	# 2. Crossfade takes exactly 3.0 s and never exceeds -3 dB sum clipping at any step.
	var amb := Ambience.new()
	add_child(amb)
	amb.snap_to_gains(Ambience.layer_gains(6.0, WorldGen.Region.JUNGLE))
	var shore_gains := Ambience.layer_gains(12.0, WorldGen.Region.SHORE, 1.0, 0.0, 1.25, false, 0.8)
	var storm_gains := Ambience.layer_gains(12.0, WorldGen.Region.HIGHLANDS, 1.0, 1.0, 0.8, false, 1.0)
	amb.snap_to_gains(shore_gains)
	amb.set_target_gains(storm_gains, true)
	var max_seen_db := -100.0
	var dt := 1.0 / 60.0
	for step_i in 90:  # 1.50 s = halfway through 3.0 s crossfade
		amb.step_crossfade(dt)
		max_seen_db = maxf(max_seen_db, Ambience.sum_db(amb.current_gains))
	var mid_expected := lerpf(float(shore_gains.storm), float(storm_gains.storm), 0.5)
	check(is_equal_approx(amb.crossfade_progress(), 0.5) and absf(float(amb.current_gains.storm) - mid_expected) < 0.002,
		tag + "crossfade is halfway at 1.5 s (progress %.2f)" % amb.crossfade_progress())
	for step_i in 84:  # reaches 2.90 s (174 / 60): not yet complete
		amb.step_crossfade(dt)
		max_seen_db = maxf(max_seen_db, Ambience.sum_db(amb.current_gains))
	var incomplete_at_2_9 := amb.crossfade_progress() < 0.99
	for step_i in 6:  # reaches 3.00 s (180 / 60): complete
		amb.step_crossfade(dt)
		max_seen_db = maxf(max_seen_db, Ambience.sum_db(amb.current_gains))
	check(incomplete_at_2_9 and is_equal_approx(amb.crossfade_progress(), 1.0)
		and absf(float(amb.current_gains.storm) - float(storm_gains.storm)) < 0.001,
		tag + "crossfade completes in 3.0 s")
	check(max_seen_db <= Ambience.MAX_SUM_DB,
		tag + "6-layer gain sum never exceeds -3.0 dB during crossfade (peak %.2f dB)" % max_seen_db)
	amb.queue_free()
	await get_tree().process_frame

	# 3. Four buses (Master, Music, Ambience, SFX) and Settings sliders save and load.
	var prev_master := GameSettings.master_volume
	var prev_music := GameSettings.music_volume
	var prev_amb := GameSettings.ambience_volume
	var prev_sfx := GameSettings.sfx_volume
	GameSettings.apply()
	var buses_ok := true
	for bus_name: String in GameSettings.AUDIO_BUSES:
		var idx := AudioServer.get_bus_index(bus_name)
		buses_ok = buses_ok and idx >= 0
		if bus_name != GameSettings.BUS_MASTER and idx >= 0:
			buses_ok = buses_ok and AudioServer.get_bus_send(idx) == GameSettings.BUS_MASTER
	check(buses_ok, tag + "Master, Music, Ambience and SFX buses exist and route to Master")

	var menu: Control = load("res://scenes/menu/main_menu.tscn").instantiate()
	add_child(menu)
	await get_tree().process_frame
	menu._on_settings()
	await get_tree().process_frame
	var s_master := menu._panel.find_child("MASTERSlider", true, false) as HSlider
	var s_music := menu._panel.find_child("MUSICSlider", true, false) as HSlider
	var s_amb := menu._panel.find_child("AMBIENCESlider", true, false) as HSlider
	var s_sfx := menu._panel.find_child("SFXSlider", true, false) as HSlider
	check(s_master != null and s_music != null and s_amb != null and s_sfx != null,
		tag + "Settings panel exposes separate Master, Music, Ambience and SFX sliders")
	s_master.value = 65
	s_music.value = 45
	s_amb.value = 55
	s_sfx.value = 35
	GameSettings.master_volume = 0.1
	GameSettings.music_volume = 0.1
	GameSettings.ambience_volume = 0.1
	GameSettings.sfx_volume = 0.1
	GameSettings.load_and_apply()
	check(is_equal_approx(GameSettings.master_volume, 0.65)
		and is_equal_approx(GameSettings.music_volume, 0.45)
		and is_equal_approx(GameSettings.ambience_volume, 0.55)
		and is_equal_approx(GameSettings.sfx_volume, 0.35)
		and is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music")), linear_to_db(0.45)),
		tag + "all four bus sliders save to settings.cfg, reload, and apply to AudioServer")
	menu.queue_free()
	await get_tree().process_frame
	GameSettings.master_volume = prev_master
	GameSettings.music_volume = prev_music
	GameSettings.ambience_volume = prev_amb
	GameSettings.sfx_volume = prev_sfx
	GameSettings.apply()
	GameSettings.save()

	# 4. Any imported audio is CC0 and listed in docs/audio-credits.md.
	var credits_text := FileAccess.get_file_as_string("res://docs/audio-credits.md")
	var dir := DirAccess.open("res://assets/audio")
	var wav_count := 0
	var all_listed := credits_text.contains("CC0")
	if dir != null:
		dir.list_dir_begin()
		var fname := dir.get_next()
		while fname != "":
			if not dir.current_is_dir() and fname.ends_with(".wav"):
				wav_count += 1
				var stem := fname.trim_suffix(".wav")
				var covered := credits_text.contains(fname)
				if not covered and stem.begins_with("step_"):
					covered = credits_text.contains(stem.left(stem.length() - 2))
				if not covered and stem.begins_with("bird_"):
					covered = credits_text.contains("bird_0.wav")
				all_listed = all_listed and covered
			fname = dir.get_next()
		dir.list_dir_end()
	check(wav_count >= 21 and all_listed,
		tag + "all %d imported WAV files and procedural synths are documented as CC0 in docs/audio-credits.md" % wav_count)

	# 5. Pause ducking (#346) and CPU cost of audio under 1 ms per frame in a live run.
	var main := await _fresh_run()
	GameClock.set_speed_index(1)
	GameSession.menu_open = false
	var live_amb := main.get_node_or_null("Ambience") as Ambience
	var live_music := main.get_node_or_null("Music") as Music
	check(live_amb != null and live_music != null and live_amb._players.size() == 6 and live_music._players.size() == 3,
		tag + "live run attaches 6-layer Ambience and 3-track Music nodes")
	# Warm up unpaused targets, then pause via GameClock (speed 0, menu closed) and verify both Ambience and Music duck.
	# Empty targets take the next scan exactly; otherwise changes under TARGET_EPSILON keep a stale value.
	live_amb._target_gains.clear()
	live_amb._timer = 0.0
	live_amb._process(1.0 / 60.0)
	live_music._process(1.0 / 60.0)
	var unpaused_wind := float(live_amb._target_gains.wind)
	var track := live_music.active_track
	var unpaused_music := live_music.gains[track]
	GameClock.set_speed_index(0)
	for f in 185:
		live_amb._process(1.0 / 60.0)
		live_music._process(1.0 / 60.0)
	check(is_equal_approx(float(live_amb.current_gains.wind), unpaused_wind * Ambience.PAUSE_DUCK_GAIN)
		and is_equal_approx(live_music.gains[track], unpaused_music * Music.PAUSE_DUCK_GAIN),
		tag + "pausing game speed (#346) ducks ambience and music")
	GameClock.set_speed_index(1)
	var frames := 240
	var t0 := Time.get_ticks_usec()
	for f in frames:
		if f == 60:
			GameSession.menu_open = true  # exercise pause-menu ducking mid-benchmark
		elif f == 120:
			GameSession.menu_open = false
		live_amb._process(1.0 / 60.0)
		live_music._process(1.0 / 60.0)
	var audio_ms := float(Time.get_ticks_usec() - t0) / 1000.0 / float(frames)
	GameSession.menu_open = false
	print("    audio CPU cost: %.4f ms/frame (budget < 1.0000 ms)" % audio_ms)
	check(audio_ms < 1.0, tag + "audio runtime costs %.4f ms/frame (< 1.0 ms)" % audio_ms)
	main.queue_free()
	await get_tree().process_frame
	_clear_test_saves()


## #752: recorded tracks for the menus, dawn and day, night, and storms, with crossfades.
func _test_music_tracks() -> void:
	var tag := "music: "
	var none: Array[String] = []
	var storm: Array[String] = ["dust_storm"]
	var meteors: Array[String] = ["meteor_shower"]
	check(Music.track_for(6.0, none) == Music.Track.DAY and Music.track_for(12.0, none) == Music.Track.DAY
		and Music.track_for(23.0, none) == Music.Track.NIGHT and Music.track_for(3.0, none) == Music.Track.NIGHT
		and Music.track_for(12.0, storm) == Music.Track.STORM and Music.track_for(23.0, meteors) == Music.Track.STORM,
		tag + "dawn and day, night, and storms or meteor showers each have their track")

	var music := Music.new()
	add_child(music)
	music.set_process(false)
	for i in 3:
		music.advance(Music.CROSSFADE_SECONDS, 12.0, none)
	var day_only := music.gains == ([Music.LEVEL, 0.0, 0.0] as Array[float])
	music.advance(Music.CROSSFADE_SECONDS / 2.0, 23.0, none)
	var half := Music.LEVEL / 2.0
	var both := is_equal_approx(music.gains[Music.Track.DAY], half) and is_equal_approx(music.gains[Music.Track.NIGHT], half)
	music.advance(Music.CROSSFADE_SECONDS / 2.0, 23.0, none)
	var night_only := music.gains == ([0.0, Music.LEVEL, 0.0] as Array[float]) and music._players[Music.Track.DAY].stream_paused
	check(day_only and both and night_only, tag + "the day track crossfades into the night track (%s, %s, %s)" % [day_only, both, night_only])
	music.queue_free()

	MenuMusic.start(get_tree())
	var playing := MenuMusic.current
	MenuMusic.start(get_tree())  # the next menu screen
	await get_tree().process_frame
	var kept := MenuMusic.current == playing and playing.player.playing
	var bytes := 0
	var streams: Array[AudioStreamPlayer] = [playing.player]
	streams.append_array([Music.make_player("day.ogg"), Music.make_player("night.ogg"), Music.make_player("storm.ogg")])
	var paths := {}
	var ready := true
	for player in streams:
		ready = ready and player.stream.loop and player.bus == GameSettings.BUS_MUSIC
		paths[player.stream.resource_path] = true
		bytes += FileAccess.get_file_as_bytes(player.stream.resource_path).size()
	check(kept and ready and paths.size() == 4, tag + "the menus have a fourth track that plays on between screens, and all loop on the Music bus")
	var credits := FileAccess.get_file_as_string("res://docs/audio-credits.md")
	check(bytes > 0 and bytes < 15_000_000 and paths.keys().all(func(p: String) -> bool: return credits.contains(p.trim_prefix("res://"))),
		tag + "every track is in the credits and together they stay under 15 MB (%.1f MB)" % (bytes / 1e6))
	for player in streams.slice(1):
		player.free()

	var main := await _fresh_run()
	check(MenuMusic.current == null and main.get_node("Music").gains.max() == Music.LEVEL, tag + "a run ends the menu track and starts its own")
	main.queue_free()
	await get_tree().process_frame


func _test_ui_and_machine_sfx() -> void:
	print("UI and machine sound set (#217)")
	var tag := "[#217] "

	# 1. Every UI action in the list of 12 plays its sound id (verified via signal spy).
	check(Sfx.UI_ACTIONS.size() == 12, tag + "UI_ACTIONS lists exactly 12 UI sound ids")
	var sfx := Sfx.new()
	add_child(sfx)
	var seen_ids: Array[String] = []
	var seen_pitches: Array[float] = []
	sfx.played.connect(func(id: String, pitch: float, _vol: float) -> void:
		seen_ids.append(id)
		seen_pitches.append(pitch))
	var all_played := true
	for id: String in Sfx.UI_ACTIONS:
		if not sfx.play_sound(id):
			all_played = false
	check(all_played and seen_ids == Sfx.UI_ACTIONS,
		tag + "every one of the 12 UI actions plays its sound id and emits played signal")

	# 1b. Verify ui_click, ui_back, and alert_chime fire from real UI hooks (not just play_sound).
	seen_ids.clear()
	var pm := PauseMenu.new()
	add_child(pm)
	pm.open()
	var save_btn := pm._box.get_children().filter(func(c: Node) -> bool: return c is NeonButton and (c as NeonButton).text == "SAVE GAME")
	if not save_btn.is_empty():
		(save_btn[0] as NeonButton).pressed.emit()
	var back_btn := pm._box.get_children().filter(func(c: Node) -> bool: return c is NeonButton and (c as NeonButton).text == "BACK")
	if not back_btn.is_empty():
		(back_btn[0] as NeonButton).pressed.emit()
	pm.close()
	pm.queue_free()
	var strip := AlertStrip.new()
	add_child(strip)
	var prev_chime := GameSettings.alert_chime
	GameSettings.alert_chime = true
	var main := await _fresh_run()
	Sfx.current = sfx
	strip.world = main.world
	var spot := _spot_near(main.world, "crate", main.world.gen.spawn_cell + Vector2i(3, 3))
	var crate: Building = main.world.place_building("crate", spot)
	if crate != null and crate.storage != null:
		crate.storage.add("regolith", 999)
	strip.refresh()
	GameSettings.alert_chime = prev_chime
	strip.queue_free()
	main.queue_free()
	check("ui_click" in seen_ids and "ui_back" in seen_ids and "alert_chime" in seen_ids,
		tag + "ui_click, ui_back and alert_chime fire from real UI actions (%s)" % [seen_ids])

	# 2. Pitch jitter stays within 0.95..1.05 for all SOUNDS rows and random samples.
	var jitter_ok := true
	for id: String in Sfx.SOUNDS:
		for r in [0.0, 0.25, 0.5, 0.75, 1.0]:
			var p := Sfx.sample_pitch(id, r)
			if p < Sfx.PITCH_MIN or p > Sfx.PITCH_MAX:
				jitter_ok = false
	for p: float in seen_pitches:
		if p < Sfx.PITCH_MIN or p > Sfx.PITCH_MAX:
			jitter_ok = false
	check(jitter_ok, tag + "pitch jitter stays within %.2f..%.2f across all sounds" % [Sfx.PITCH_MIN, Sfx.PITCH_MAX])

	# 3. Positional machine loops (smelter, drill, vein_extractor, solar, power_pole):
	#    full to 1 cell from the edge, silent from 3, max 6 concurrent nearest-first.
	var types_ok := (
		Sfx.loop_id_for("smelter") == "loop_smelter"
		and Sfx.loop_id_for("drill") == "loop_drill"
		and Sfx.loop_id_for("vein_extractor") == "loop_extractor"
		and Sfx.loop_id_for("solar") == "loop_solar"
		and Sfx.loop_id_for("power_pole") == "loop_pole"
		and Sfx.loop_id_for("crate") == ""
	)
	check(types_ok, tag + "all 5 machine types map to loop ids and non-machines return empty")

	var atten_ok := (
		is_equal_approx(Sfx.linear_attenuation(0.0), 1.0)
		and is_equal_approx(Sfx.linear_attenuation(1.0), 1.0)
		and is_equal_approx(Sfx.linear_attenuation(2.0), 0.5)
		and is_equal_approx(Sfx.linear_attenuation(3.0), 0.0)
		and is_equal_approx(Sfx.linear_attenuation(8.0), 0.0)
	)
	check(atten_ok, tag + "machine loop gain is full to 1 cell and fades linearly to silence at 3")

	# The listener stands at x = 0, so a 1x1 machine at cell x is x cells away from its near edge.
	var candidates: Array[Dictionary] = []
	for row: Array in [["power_pole", 2.75], ["solar", 0.0], ["smelter", 2.0], ["drill", 1.0], ["vein_extractor", 0.0],
			["smelter", 2.5], ["drill", 1.0], ["solar", 3.0], ["crate", 0.0]]:  # solar at 3 is too far, a crate hums nothing
		var x: float = row[1]
		candidates.append({"id": row[0], "cell": Vector2i(ceili(x), 0), "size": Vector2i.ONE, "key": candidates.size() + 1})
	var selected := Sfx.select_machine_loops(candidates, Vector2(ceilf(2.75) - 2.75, 0.5))
	var dists_sorted := true
	for i in range(1, selected.size()):
		if float(selected[i].dist_cells) < float(selected[i - 1].dist_cells):
			dists_sorted = false
	check(selected.size() == Sfx.MAX_MACHINE_LOOPS and dists_sorted and not selected.any(func(s: Dictionary) -> bool: return s.id == "crate"),
		tag + "at most 6 machine loops play at once, nearest first")
	# The loop clips are imported compressed, so the sample count comes from the .wav file itself (#1069).
	var cut_short: Array[String] = []
	for id: String in Sfx.SOUNDS:
		if not bool(Sfx.SOUNDS[id].loop):
			continue
		var count := FileAccess.get_file_as_bytes(Sfx.SOUNDS[id].path).slice(44).size() / 2
		var wav := sfx._stream_for(id) as AudioStreamWAV
		if wav.loop_end != count:
			cut_short.append("%s %d/%d" % [id, wav.loop_end, count])
	check(cut_short.is_empty(), "[#1069] every machine loop ends at the last sample of its clip %s" % [cut_short])
	sfx.queue_free()

	# 4. SFX bus slider changes volume in saved config.
	var prev_sfx := GameSettings.sfx_volume
	var menu: Control = load("res://scenes/menu/main_menu.tscn").instantiate()
	add_child(menu)
	await get_tree().process_frame
	menu._on_settings()
	await get_tree().process_frame
	var s_sfx := menu._panel.find_child("SFXSlider", true, false) as HSlider
	check(s_sfx != null, tag + "settings screen includes SFXSlider")
	if s_sfx != null:
		s_sfx.value = 35
		GameSettings.sfx_volume = 0.9
		GameSettings.load_and_apply()
		check(is_equal_approx(GameSettings.sfx_volume, 0.35),
			tag + "SFX slider persists updated volume to saved config")
	menu.queue_free()
	GameSettings.sfx_volume = prev_sfx
	GameSettings.apply()
	GameSettings.save()

	# 5. CC0 sources listed in docs/audio-credits.md for every sound asset and sfx.gd.
	var credits_text := FileAccess.get_file_as_string("res://docs/audio-credits.md")
	var all_credited := credits_text.contains("sfx.gd") and credits_text.contains("CC0-1.0")
	for id: String in Sfx.SOUNDS:
		var fname := String(Sfx.SOUNDS[id].path).get_file()
		if not credits_text.contains(fname):
			all_credited = false
	check(all_credited, tag + "docs/audio-credits.md lists CC0 entries for all Sfx WAVs and sfx.gd")
	await get_tree().process_frame
## Machines are heard only from next to them (#1013): one check per acceptance bullet.
func _test_nearby_machine_loops() -> void:
	print("Nearby machine loops (#1013)")
	var tag := "[#1013] "
	var main := await _fresh_run()
	var world: World = main.world
	var sfx: Sfx = main.hud.sfx
	var player: Node2D = sfx.listener
	var prev_elapsed := GameClock.elapsed
	var noon := (0.5 - GameClock.START_TIME) * GameClock.DAY_LENGTH
	var midnight := (1.0 - GameClock.START_TIME) * GameClock.DAY_LENGTH
	var place := func(id: String, near: Vector2i) -> Building:
		return world.place_building(id, _spot_near(world, id, near))
	# Stands the player `cells` left of the building's left edge and lets the fades finish.
	var listen := func(b: Building, cells: float) -> void:
		player.global_position = Vector2(b.cell.x - cells, b.cell.y + b.size.y * 0.5) * World.TILE
		sfx.update_machine_loops()
		sfx.step_fades(1.0)
	var heard := func(b: Building) -> bool:
		var i := sfx.voice_index(b.get_instance_id())
		return i >= 0 and sfx._loop_voices[i].playing
	var gain_of := func(b: Building) -> float:
		var voice := sfx._loop_voices[sfx.voice_index(b.get_instance_id())]
		return db_to_linear(voice.volume_db - float(Sfx.SOUNDS[Sfx.loop_id_for(b.id)].volume_db))
	# The old shared grid at ratio 1 is "linked and powered"; the new grid with no cable is "unpowered".
	var power := func(on: bool) -> void:
		world.power.legacy_shared_grid = on
		world.power.rebuild(world.buildings.values())
		world.power.ratio = 1.0

	var spawn := world.gen.spawn_cell
	var smelter: Machine = place.call("smelter", spawn + Vector2i(6, 6))
	smelter.inputs = smelter.batch_inputs().duplicate()
	power.call(true)

	listen.call(smelter, 1.0)
	var at_one: float = gain_of.call(smelter)
	listen.call(smelter, 2.0)
	var at_two: float = gain_of.call(smelter)
	listen.call(smelter, 3.0)
	print("       measured smelter gain: %.2f at 1 cell, %.2f at 2 cells, playing at 3 cells: %s" % [at_one, at_two, heard.call(smelter)])
	check(is_equal_approx(at_one, 1.0) and at_two < at_one and at_two > 0.0 and not heard.call(smelter),
		tag + "a running smelter is at full gain 1 cell from its edge, lower at 2 and not playing from 3")

	var camera: CameraRig = main.camera
	var side := func() -> float:  # x of the voice as the listener hears it: above 0 is to the right
		var voice := sfx._loop_voices[sfx.voice_index(smelter.get_instance_id())]
		return (sfx._ear.global_transform.affine_inverse() * voice.global_position).x
	var on_screen := func() -> float:  # pixels right of the player on screen
		var voice := sfx._loop_voices[sfx.voice_index(smelter.get_instance_id())]
		return camera.unproject_position(voice.global_position).x - camera.unproject_position(Space.to_3d(player.global_position)).x
	camera.target_yaw_deg = 0.0
	camera.snap_to_target()
	listen.call(smelter, 1.0)
	var before := [on_screen.call(), side.call()]
	camera.rotate_step(2)
	camera.snap_to_target()
	listen.call(smelter, 1.0)
	var after := [on_screen.call(), side.call()]
	check(sfx._ear.is_current() and before[0] > 0.0 and before[1] > 0.0 and after[0] < 0.0 and after[1] < 0.0,
		tag + "a machine right of the player on screen is on the listener's right, and on its left after a 180 degree turn")

	var states: Array[bool] = []
	var listen_again := func() -> void:
		listen.call(smelter, 1.0)
		states.append(heard.call(smelter))
	smelter._queue_stopped = true  # idle
	listen_again.call()
	smelter._queue_stopped = false
	listen_again.call()
	power.call(false)  # unpowered
	listen_again.call()
	power.call(true)
	listen_again.call()
	smelter.inputs = {}  # out of input
	listen_again.call()
	smelter.inputs = smelter.batch_inputs().duplicate()
	listen_again.call()
	for item: String in Recipes.RECIPES[smelter.recipe].out:
		smelter.storage.add(item, Machine.OUTPUT_MAX)  # full
	listen_again.call()
	for item: String in Recipes.RECIPES[smelter.recipe].out:
		smelter.storage.remove(item, Machine.OUTPUT_MAX)
	listen_again.call()
	check(states == [false, true, false, true, false, true, false, true],
		tag + "an idle, unpowered, unfed or full smelter is silent and is heard again when it runs (%s)" % [states])

	var drill: Drill = place.call("drill", spawn)
	power.call(true)
	listen.call(drill, 1.0)
	var drill_works: bool = heard.call(drill)
	drill.storage.add(drill.item_id(), Drill.CAPACITY)
	listen.call(drill, 1.0)
	var drill_full: bool = heard.call(drill)
	drill.storage.remove(drill.item_id(), Drill.CAPACITY)
	power.call(false)
	listen.call(drill, 1.0)
	var drill_unpowered: bool = heard.call(drill)
	power.call(true)
	var panel: Building = place.call("solar", spawn + Vector2i(-8, 8))
	GameClock.elapsed = noon
	listen.call(panel, 1.0)
	var solar_day: bool = heard.call(panel)
	GameClock.elapsed = midnight
	listen.call(panel, 1.0)
	var solar_night: bool = heard.call(panel)
	GameClock.elapsed = prev_elapsed
	var pole: Building = place.call("power_pole", spawn + Vector2i(14, -12))  # the first pole ends the old shared grid
	listen.call(pole, 1.0)
	var pole_alone: bool = heard.call(pole)
	place.call("solar", pole.cell + Vector2i(2, 0))
	listen.call(pole, 1.0)
	var pole_wired: bool = heard.call(pole)
	check(drill_works and not drill_full and not drill_unpowered and solar_day and not solar_night and pole_wired and not pole_alone,
		tag + "a full or unpowered drill, a solar panel at night and an unconnected pole are silent, and each is heard working (%s)"
		% [[drill_works, drill_full, drill_unpowered, solar_day, solar_night, pole_alone, pole_wired]])

	# Seven solar panels in two rows, all within 3 cells of the two spots the player listens from.
	GameClock.elapsed = noon
	var at := _open_block(world, Vector2i(4, 2), 1)
	var panels: Array[Building] = []
	for i in 7:
		panels.append(world.place_building("solar", at + Vector2i(i % 4, i / 4)))
	player.global_position = Vector2(at.x, at.y - 0.5) * World.TILE
	sfx.update_machine_loops()
	sfx.step_fades(1.0)
	var playing := func() -> int: return sfx._loop_voices.filter(func(v: AudioStreamPlayer3D) -> bool: return v.playing).size()
	var first: Array = sfx.active_loops.map(func(l: Dictionary) -> int: return l.key)
	var voices := {}
	for key: int in first:
		voices[key] = sfx.voice_index(key)
	var most: int = playing.call()
	var nearest_first := true
	for i in range(1, sfx.active_loops.size()):
		nearest_first = nearest_first and sfx.active_loops[i - 1].dist_cells <= sfx.active_loops[i].dist_cells
	player.global_position = Vector2(at.x + 2.0, at.y - 0.5) * World.TILE
	sfx.update_machine_loops()
	var second: Array = sfx.active_loops.map(func(l: Dictionary) -> int: return l.key)
	var kept := second.filter(func(key: int) -> bool: return key in first)
	var stayed := kept.all(func(key: int) -> bool:
		var i := sfx.voice_index(key)
		return i == voices[key] and sfx._loop_voices[i].playing and is_equal_approx(sfx._loop_states[i].fade, 1.0))
	most = maxi(most, playing.call())
	sfx.step_fades(1.0)
	sfx.update_machine_loops()
	most = maxi(most, playing.call())
	check(most == Sfx.MAX_MACHINE_LOOPS and nearest_first and second != first and kept.size() >= 2 and stayed,
		tag + "at most 6 loops play, nearest first, and a loop still selected keeps its voice when the order changes")

	var prev_volume := GameSettings.sfx_volume
	var bus := AudioServer.get_bus_index(GameSettings.BUS_SFX)
	GameSettings.sfx_volume = 0.5
	GameSettings.apply()
	var half := AudioServer.get_bus_volume_db(bus)
	GameSettings.sfx_volume = 0.25
	GameSettings.apply()
	check(sfx._loop_voices.all(func(v: AudioStreamPlayer3D) -> bool: return v.bus == GameSettings.BUS_SFX)
		and AudioServer.get_bus_volume_db(bus) < half,
		tag + "every machine loop voice is on the SFX bus and follows its volume slider")
	GameSettings.sfx_volume = prev_volume
	GameSettings.apply()
	GameClock.elapsed = prev_elapsed
	main.queue_free()
	await get_tree().process_frame


## Longer seamless water wave loop and slow soft -> louder -> soft ambience swell (#418).
func _test_water_wave_ambience() -> void:
	print("Smooth water wave ambience (#418)")
	var tag := "water_ambience: "

	# 1. assets/audio/water.wav is at least 20 s long with low loop-seam amplitude jump.
	var wav_stream := load("res://assets/audio/water.wav") as AudioStreamWAV
	var f := FileAccess.open("res://assets/audio/water.wav", FileAccess.READ)
	var wav_bytes := f.get_buffer(f.get_length()) if f != null else PackedByteArray()
	if f != null:
		f.close()
	var sample_rate := 0
	var pcm_offset := -1
	var pcm_bytes := 0
	var pos := 12
	while pos + 8 <= wav_bytes.size():
		var chunk_id := wav_bytes.slice(pos, pos + 4).get_string_from_ascii()
		var chunk_size := wav_bytes.decode_u32(pos + 4)
		if chunk_id == "fmt " and pos + 24 <= wav_bytes.size():
			sample_rate = int(wav_bytes.decode_u32(pos + 12))
		elif chunk_id == "data":
			pcm_offset = pos + 8
			pcm_bytes = mini(int(chunk_size), wav_bytes.size() - pcm_offset)
			break
		pos += 8 + int(chunk_size)
	var sample_count := pcm_bytes / 2
	var wav_duration := float(sample_count) / float(sample_rate) if sample_rate > 0 else 0.0
	var seam_jump := 1.0
	if pcm_offset >= 0 and sample_count >= 2:
		var first_s := float(wav_bytes.decode_s16(pcm_offset)) / 32768.0
		var last_s := float(wav_bytes.decode_s16(pcm_offset + (sample_count - 1) * 2)) / 32768.0
		seam_jump = absf(last_s - first_s)
	var stream_len := wav_stream.get_length() if wav_stream != null else 0.0
	print("    water.wav: %.2f s (stream %.2f s), seam jump %.5f" % [wav_duration, stream_len, seam_jump])
	check(wav_stream != null and wav_duration >= 20.0 and stream_len >= 20.0 and seam_jump < 0.05,
		tag + "water.wav is %.2f s (>= 20 s) with low loop-seam jump %.5f (< 0.05)" % [wav_duration, seam_jump])

	# 2. Slow soft -> louder -> soft swell modulation (period >= 10 s, bounded gain range) without popping on pause/unpause.
	var prev_speed := GameClock.speed_index
	var prev_menu := GameSession.menu_open
	GameClock.set_speed_index(1)
	GameSession.menu_open = false
	var min_swell := INF
	var max_swell := -INF
	var saw_rise := false
	var saw_fall := false
	var prev_swell := Ambience.water_swell_factor(0.0)
	var in_bounds := true
	for i in 241:  # 60 s at 0.25 s step
		var s := Ambience.water_swell_factor(float(i) * 0.25)
		min_swell = minf(min_swell, s)
		max_swell = maxf(max_swell, s)
		in_bounds = in_bounds and s >= Ambience.WATER_SWELL_MIN - 0.0001 and s <= Ambience.WATER_SWELL_MAX + 0.0001
		if i > 0:
			if s > prev_swell + 0.001:
				saw_rise = true
			elif s < prev_swell - 0.001:
				saw_fall = true
		prev_swell = s
	print("    water swell: period %.1f s, range %.3f..%.3f" % [Ambience.WATER_SWELL_PERIOD, min_swell, max_swell])
	check(Ambience.WATER_SWELL_PERIOD >= 10.0 and in_bounds and saw_rise and saw_fall
		and (max_swell - min_swell) >= 0.25,
		tag + "swell period %.1f s (>= 10 s) modulates soft -> louder -> soft within %.2f..%.2f" % [
			Ambience.WATER_SWELL_PERIOD, min_swell, max_swell])

	var amb := Ambience.new()
	add_child(amb)
	var shore_gains := Ambience.layer_gains(12.0, WorldGen.Region.SHORE, 1.0, 0.0, 1.25, false, 0.5)
	amb.snap_to_gains(shore_gains)
	var water_player: AudioStreamPlayer = amb._players["water"]
	var other_initial_db := {}
	for layer: String in Ambience.LAYERS:
		if layer != "water":
			var p: AudioStreamPlayer = amb._players[layer]
			other_initial_db[layer] = p.volume_db
	var min_water_db := INF
	var max_water_db := -INF
	var swell_matches := true
	var others_constant := true
	for f_i in 1200:  # 20 s at 60 fps covers a full primary swell cycle
		amb.step_crossfade(1.0 / 60.0)
		var expected_water_db := Ambience.gain_to_db(float(shore_gains["water"]) * amb.water_swell_now())
		swell_matches = swell_matches and absf(water_player.volume_db - expected_water_db) < 0.001
		min_water_db = minf(min_water_db, water_player.volume_db)
		max_water_db = maxf(max_water_db, water_player.volume_db)
		for layer: String in other_initial_db:
			var p: AudioStreamPlayer = amb._players[layer]
			others_constant = others_constant and absf(p.volume_db - float(other_initial_db[layer])) < 0.001
	check(swell_matches and (max_water_db - min_water_db) >= 3.0 and others_constant,
		tag + "water_player.volume_db follows swell (%.2f..%.2f dB) while other layers stay constant" % [
			min_water_db, max_water_db])
	var swell_before_pause := amb.water_swell_now()
	var db_before_pause := water_player.volume_db
	GameClock.set_speed_index(0)
	amb.step_crossfade(1.0 / 60.0)
	var pause_db_jump := absf(water_player.volume_db - db_before_pause)
	for f_i in 180:
		amb.step_crossfade(1.0 / 60.0)
	var swell_during_pause := amb.water_swell_now()
	GameClock.set_speed_index(1)
	var db_before_unpause := water_player.volume_db
	amb.step_crossfade(1.0 / 60.0)
	var unpause_db_jump := absf(water_player.volume_db - db_before_unpause)
	check(is_equal_approx(swell_during_pause, swell_before_pause)
		and pause_db_jump < 0.5 and unpause_db_jump < 0.5,
		tag + "pause/unpause holds swell phase (%.4f -> %.4f) with no pop (%.3f / %.3f dB)" % [
			swell_before_pause, swell_during_pause, pause_db_jump, unpause_db_jump])
	amb.queue_free()
	await get_tree().process_frame
	GameClock.set_speed_index(prev_speed)
	GameSession.menu_open = prev_menu


## Natural soft footsteps (#417): soft attack/decay, no DC offset, bounded peaks, cooldown and variation.
func _test_soft_footsteps() -> void:
	print("Natural soft footsteps (#417)")
	var tag := "footsteps: "
	var all_wav_ok := true
	for surface: String in ["grass", "sand", "dust", "rock"]:
		for v in range(Footsteps.VARIANTS):
			var path := "res://assets/audio/step_%s_%d.wav" % [surface, v]
			var wav := load(path) as AudioStreamWAV
			var raw := FileAccess.get_file_as_bytes(path)
			var pcm_off := -1
			var pcm_len := 0
			var pos := 12
			while pos + 8 <= raw.size():
				var cid := raw.slice(pos, pos + 4).get_string_from_ascii()
				var csz := int(raw.decode_u32(pos + 4))
				if cid == "data":
					pcm_off = pos + 8
					pcm_len = mini(csz, raw.size() - pcm_off)
					break
				pos += 8 + csz
			var n := pcm_len / 2
			if wav == null or pcm_off < 0 or n <= 0:
				all_wav_ok = false
				continue
			var sum := 0.0
			var sum_sq := 0.0
			var peak := 0.0
			var samples := PackedFloat32Array()
			samples.resize(n)
			for i in n:
				var s := float(raw.decode_s16(pcm_off + i * 2)) / 32767.0
				samples[i] = s
				sum += s
				sum_sq += s * s
				peak = maxf(peak, absf(s))
			var dc := absf(sum / float(n))
			var rms := sqrt(sum_sq / float(n))
			var crest := peak / maxf(rms, 0.00001)
			var start_abs := absf(samples[0])
			var end_abs := absf(samples[n - 1])
			# DFT tonal-resonance check across 60..3600 Hz (catches pure sine ringing like the old 90 Hz thump).
			var sr := 22050.0
			var dft_n := mini(n, 2048)
			var freqs: Array[float] = [60.0, 75.0, 90.0, 105.0, 120.0, 140.0, 180.0, 260.0, 400.0, 600.0, 900.0, 1300.0, 1900.0, 2700.0, 3600.0]
			var max_mag := 0.0
			var sum_mag := 0.0
			for f_hz: float in freqs:
				var re := 0.0
				var im := 0.0
				var w := TAU * f_hz / sr
				for i in dft_n:
					var ang := w * float(i)
					re += samples[i] * cos(ang)
					im += samples[i] * sin(ang)
				var mag := sqrt(re * re + im * im)
				max_mag = maxf(max_mag, mag)
				sum_mag += mag
			var tonal_ratio := max_mag / maxf(sum_mag / float(freqs.size()), 0.00001)
			if dc > 0.01 or peak < 0.2 or peak > 0.85 or start_abs > 0.05 or end_abs > 0.05 \
					or crest >= 10.0 or tonal_ratio >= 4.5:
				all_wav_ok = false
	check(all_wav_ok, tag + "all 12 step_{grass,sand,dust,rock}_{0,1,2}.wav clips have soft onset/tail, no DC offset, crest < 10.0, tonal ratio < 4.5, and safe peak bounds")

	var prev_speed := GameClock.speed_index
	var prev_menu := GameSession.menu_open
	GameClock.set_speed_index(1)
	GameSession.menu_open = false
	var fs := Footsteps.new()
	add_child(fs)
	var fired_1 := fs.walk(Footsteps.STRIDE, WorldGen.Region.JUNGLE, 1000)
	var pitch_1 := fs.pitch_scale
	var vol_1 := fs.volume_db
	var double_hit := fs.walk(Footsteps.STRIDE, WorldGen.Region.JUNGLE, 1050)
	var fired_2 := fs.walk(Footsteps.STRIDE, WorldGen.Region.JUNGLE, 1000 + int(Footsteps.MIN_STEP_INTERVAL * 1000.0) + 20)
	var pitch_ok := pitch_1 >= Footsteps.PITCH_MIN and pitch_1 <= Footsteps.PITCH_MAX
	var vol_ok := vol_1 >= Footsteps.STEP_DB + Footsteps.VOL_JITTER_MIN and vol_1 <= Footsteps.STEP_DB + Footsteps.VOL_JITTER_MAX
	check(fired_1 and not double_hit and fired_2 and pitch_ok and vol_ok,
		tag + "footsteps respect stride cooldown and keep pitch/volume variation in bounds")
	var last_stream := fs.stream
	var repeated := false
	for i in 10:
		var t_ms := 2000 + i * 300
		if fs.walk(Footsteps.STRIDE, WorldGen.Region.HIGHLANDS, t_ms):
			if fs.stream == last_stream:
				repeated = true
			last_stream = fs.stream
	check(not repeated, tag + "consecutive steps never repeat the exact same variant clip")
	fs.queue_free()
	GameClock.set_speed_index(prev_speed)
	GameSession.menu_open = prev_menu
	await get_tree().process_frame
