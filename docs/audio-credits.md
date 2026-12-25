# Audio Credits & Licences

Everything here is **CC0 1.0 Universal (CC0-1.0)**. The music, the recorded sound effects and the intro clips are by independent authors who gave them to the public domain. All other audio is original procedural synthesis made for this project.

## Music (`assets/audio/music/`)

All on the `Music` bus. The files were set to the same loudness (-24 dB RMS) and saved again as Ogg Vorbis; nothing else was changed. To swap a track, replace its file under the same name and update its row.

| File | Plays | Track and composer | Licence | Source |
| --- | --- | --- | --- | --- |
| `assets/audio/music/menu.ogg` | Menus and loading screen | "Forget Me Not in F Major" by Kistol | CC0-1.0 | <https://opengameart.org/content/forget-me-not> |
| `assets/audio/music/day.ogg` | Dawn, day and dusk | "Daydream" by Adiutorium | CC0-1.0 | <https://opengameart.org/content/daydream> |
| `assets/audio/music/night.ogg` | Night (21:00 to 05:00) | "Contemplation" by Joth | CC0-1.0 | <https://opengameart.org/content/contemplation-0> |
| `assets/audio/music/storm.ogg` | Dust storms and meteor showers | "Complicated Feelings" (slow and reverb version) by Some Weirdo | CC0-1.0 | <https://opengameart.org/content/complicated-feelings> |

## Recorded sound effects (`assets/audio/`)

All on the `SFX` bus, except the scanner sounds and `alert_strip.wav`, which play on `Master`. Each recording was cut to one sound, made 22050 Hz mono and put through a soft limiter, so that its loudest 50 ms is as loud as the clip it replaced. `scanner_pulse.wav` is faded out at the length of the scan ring (1.2 s). The clips are made by [`tools/audio/make_picked_sounds.py`](../tools/audio/make_picked_sounds.py).

The pickaxe clips (`hit_*.wav`) are made by [`tools/audio/make_hit_sounds.py`](../tools/audio/make_hit_sounds.py), matched to the loudness of the former `hit_rock.wav`. The metal clips mix the recording at 0.75 of the level of that stone knock, `bfh1_rock_hit_01`.

| File | Plays | Recording and author | Licence | Source |
| --- | --- | --- | --- | --- |
| `assets/audio/hit_rock.wav` | Pickaxe on rock | `rock_break_0` by themightyglider | CC0-1.0 | <https://opengameart.org/content/breaking-rock> |
| `assets/audio/hit_salt.wav` | Pickaxe on salt | `bfh1_rock_breaking_01` by rubberduck | CC0-1.0 | <https://opengameart.org/content/75-cc0-breaking-falling-hit-sfx> |
| `assets/audio/hit_coal.wav` | Pickaxe on coal | `sfx100v2_stones_03` by rubberduck | CC0-1.0 | <https://opengameart.org/content/100-cc0-sfx-2> |
| `assets/audio/hit_sulfur.wav` | Pickaxe on sulfur | `Fantozzi-StoneL1` by Fantozzi | CC0-1.0 | <https://opengameart.org/content/fantozzis-footsteps-grasssand-stone> |
| `assets/audio/hit_bauxite.wav` | Pickaxe on bauxite | `boulder_drop_0` by themightyglider | CC0-1.0 | <https://opengameart.org/content/moving-boulder> |
| `assets/audio/hit_iron.wav` | Pickaxe on iron and lithium | `metal_08` by rubberduck; stone knock `bfh1_rock_hit_01` by rubberduck (<https://opengameart.org/content/75-cc0-breaking-falling-hit-sfx>) | CC0-1.0 | <https://opengameart.org/content/100-cc0-sfx> |
| `assets/audio/hit_copper.wav` | Pickaxe on copper | `bfh1_metal_falling_02` by rubberduck; stone knock `bfh1_rock_hit_01` by rubberduck (<https://opengameart.org/content/75-cc0-breaking-falling-hit-sfx>) | CC0-1.0 | <https://opengameart.org/content/75-cc0-breaking-falling-hit-sfx> |
| `assets/audio/hit_titanium.wav` | Pickaxe on titanium | `cast iron clangs - Marker #29` by bart; stone knock `bfh1_rock_hit_01` by rubberduck (<https://opengameart.org/content/75-cc0-breaking-falling-hit-sfx>) | CC0-1.0 | <https://opengameart.org/content/33-metal-clang-sounds-cast-iron-pans> |
| `assets/audio/hit_gold.wav` | Pickaxe on gold | `cast iron clangs - Marker #17` by bart; stone knock `bfh1_rock_hit_01` by rubberduck (<https://opengameart.org/content/75-cc0-breaking-falling-hit-sfx>) | CC0-1.0 | <https://opengameart.org/content/33-metal-clang-sounds-cast-iron-pans> |
| `assets/audio/hit_uranium.wav` | Pickaxe on uranium | `cast iron clangs - Marker #20` by bart; stone knock `bfh1_rock_hit_01` by rubberduck (<https://opengameart.org/content/75-cc0-breaking-falling-hit-sfx>) | CC0-1.0 | <https://opengameart.org/content/33-metal-clang-sounds-cast-iron-pans> |
| `assets/audio/hit_crystal.wav` | Pickaxe on crystal | `bfh1_glass_breaking_03` by rubberduck | CC0-1.0 | <https://opengameart.org/content/75-cc0-breaking-falling-hit-sfx> |
| `assets/audio/hit_plant.wav` | Cutting a bio plant | `Fantozzi-SandL2` by Fantozzi | CC0-1.0 | <https://opengameart.org/content/fantozzis-footsteps-grasssand-stone> |
| `assets/audio/hit_tree.wav` | Chopping a jungle or golden tree | `impactwood15` by qubodup | CC0-1.0 | <https://opengameart.org/content/35-wooden-crackshitsdestructions> |
| `assets/audio/hit_tree_palm.wav` | Chopping a palm tree | `impactwood23` by qubodup | CC0-1.0 | <https://opengameart.org/content/35-wooden-crackshitsdestructions> |
| `assets/audio/hit_thud.wav` | Under the hit on a tough deposit | `wood_hit_09` by rubberduck | CC0-1.0 | <https://opengameart.org/content/100-cc0-metal-and-wood-sfx> |
| `assets/audio/pickup.wav` | Item picked up | `Item Pickup` by Joth | CC0-1.0 | <https://opengameart.org/content/7-assorted-sound-effects-menu-level-up> |
| `assets/audio/build_place.wav` | Building placed | `dropLeather` by Kenney | CC0-1.0 | <https://opengameart.org/content/50-rpg-sound-effects> |
| `assets/audio/build_close.wav` | Build menu closed | `bookClose` by Kenney | CC0-1.0 | <https://opengameart.org/content/50-rpg-sound-effects> |
| `assets/audio/build_remove.wav` | Building removed | `wood_breaking_02` by rubberduck | CC0-1.0 | <https://opengameart.org/content/100-cc0-metal-and-wood-sfx> |
| `assets/audio/build_open.wav` | Build menu opened | `open_001` by Kenney | CC0-1.0 | <https://opengameart.org/content/interface-sounds> |
| `assets/audio/build_error.wav` | Building refused | `error_006` by Kenney | CC0-1.0 | <https://opengameart.org/content/interface-sounds> |
| `assets/audio/ui_hover.wav` | Button hovered | `tick_004` by Kenney | CC0-1.0 | <https://opengameart.org/content/interface-sounds> |
| `assets/audio/build_focus.wav` | Build card focused | `rollover2` by Kenney | CC0-1.0 | <https://opengameart.org/content/51-ui-sound-effects-buttons-switches-and-clicks> |
| `assets/audio/build_pick.wav` | Building picked | `switch1` by Kenney | CC0-1.0 | <https://opengameart.org/content/51-ui-sound-effects-buttons-switches-and-clicks> |
| `assets/audio/ui_click.wav` | Button clicked | `click2` by Kenney | CC0-1.0 | <https://opengameart.org/content/51-ui-sound-effects-buttons-switches-and-clicks> |
| `assets/audio/ui_back.wav` | Back | `switch9` by Kenney | CC0-1.0 | <https://opengameart.org/content/51-ui-sound-effects-buttons-switches-and-clicks> |
| `assets/audio/goal_chime.wav` | Goal reached | `Chime_Confirm` by MouseBYTE | CC0-1.0 | <https://opengameart.org/content/chimey-ui-sounds> |
| `assets/audio/alert_chime.wav` | New alert | `alarm_0` by yd | CC0-1.0 | <https://opengameart.org/content/short-alarm> |
| `assets/audio/alert_strip.wav` | New alert, when no other sound player runs | `retro_beep_03` by rubberduck | CC0-1.0 | <https://opengameart.org/content/50-cc0-sci-fi-sfx> |
| `assets/audio/scanner_pulse.wav` | Scanner sweep | `hovermobile_sfx_` by Umplix | CC0-1.0 | <https://opengameart.org/content/hovermobile-sfx> |
| `assets/audio/scanner_find.wav` | Scanner find | `synth_beep_02` by rubberduck | CC0-1.0 | <https://opengameart.org/content/50-cc0-retro-synth-sfx> |
| `assets/audio/step_dust_0.wav`, `step_dust_1.wav`, `step_dust_2.wav` | Steps on the Red Plains | `footstep03`, `footstep05`, `footstep08` by Kenney | CC0-1.0 | <https://opengameart.org/content/50-rpg-sound-effects> |
| `assets/audio/step_grass_0.wav`, `step_grass_1.wav`, `step_grass_2.wav` | Steps in the jungle | `rustle09`, `rustle10`, `rustle17` by qubodup | CC0-1.0 | <https://opengameart.org/content/20-rustles-dry-leaves> |
| `assets/audio/step_rock_0.wav`, `step_rock_1.wav`, `step_rock_2.wav` | Steps in the highlands | `StoneL2`, `StoneL3`, `StoneR2` by Fantozzi | CC0-1.0 | <https://opengameart.org/content/fantozzis-footsteps-grasssand-stone> |
| `assets/audio/step_sand_0.wav`, `step_sand_1.wav`, `step_sand_2.wav` | Steps on the shore | `SandL2`, `SandR1`, `SandR3` by Fantozzi | CC0-1.0 | <https://opengameart.org/content/fantozzis-footsteps-grasssand-stone> |

## Recorded ambience (`assets/audio/`)

All on the `Ambience` bus, 22050 Hz mono. Loops are cut from at most the first 24 s, matched in RMS to the loop they replaced and crossfaded at the seam. `water.wav` repeats its 8.7 s recording three times. `insects.wav` is matched to the cricket loop, and the two seagull calls to the birdsong loop. Insects and seagulls are low-passed at 2.5 kHz and play at 0.4 of the cricket and birdsong gain, so they sound far off. Made by [`tools/audio/make_picked_sounds.py`](../tools/audio/make_picked_sounds.py).

| File | Plays | Recording and author | Licence | Source |
| --- | --- | --- | --- | --- |
| `assets/audio/rain.wav` | Rain | `2` by Ylmir | CC0-1.0 | <https://opengameart.org/content/rain-loopable> |
| `assets/audio/storm.wav` | Dust storm | `wind1` by Luke.RUSTLTD | CC0-1.0 | <https://opengameart.org/content/wind1> |
| `assets/audio/water.wav` | Near water | `sfx100v2_loop_water_02` by rubberduck | CC0-1.0 | <https://opengameart.org/content/100-cc0-sfx-2> |
| `assets/audio/birds.wav` | Birds by day | `Forest_Ambience` by TinyWorlds | CC0-1.0 | <https://opengameart.org/content/forest-ambience> |
| `assets/audio/crickets.wav` | Crickets at night | `crickets_1` by Wolfgang_ | CC0-1.0 | <https://opengameart.org/content/crickets-ambient-noise-loopable> |
| `assets/audio/insects.wav` | Jungle at night | `09_Night_River_Crickets_Frogs` by yorgen | CC0-1.0 | <https://opengameart.org/content/cc0-nature-rain-water-ambiences-11-long-field-recordings-%C2%B7-52-min> |
| `assets/audio/bird_1.wav`, `bird_2.wav` | Seagulls at the shore | `Seagull Ambient 7`, `Seagull Ambient 6` by Rango Mango | CC0-1.0 | <https://opengameart.org/content/solo-seagull-sound-effects> |

## Synthesised audio (`assets/audio/`)

Generated deterministically by [`tools/audio/make_sounds.py`](../tools/audio/make_sounds.py) (`22050 Hz`, 16-bit mono PCM WAV):

| File(s) | Bus | Licence | Source / Synthesis |
| --- | --- | --- | --- |
| `assets/audio/wind.wav` | `Ambience` | CC0-1.0 | Procedural low-passed Gaussian noise with dual slow gust LFOs (`tools/audio/make_sounds.py`, `wind()`) |
| `assets/audio/bird_0.wav` | unused | CC0-1.0 | Procedural bird call (`tools/audio/make_sounds.py`, `bird()`) |
| `assets/audio/loop_smelter.wav`, `loop_drill.wav`, `loop_extractor.wav`, `loop_solar.wav`, `loop_pole.wav` | `SFX` | CC0-1.0 | Procedural 4 s seamless positional machine hum/buzz loops (`tools/audio/make_sounds.py`, `loop_*()`) |

## Intro cinematic

The [cue sheet](art-direction/intro-cinematic.md) gives their playback times. Each recording was saved as stereo Ogg Vorbis
at its own sample rate and set to the loudness of the synthesised clip it replaced.

| File in `assets/audio/` | Bus | Recording and author | Licence | Source | Changes |
| --- | --- | --- | --- | --- | --- |
| `intro_flight.ogg` | SFX | `space_ship_floating_sound` by pauliuw | CC0-1.0 | <https://opengameart.org/content/space-ship-floating-sounds2> | Level only |
| `intro_score.ogg` | Music | `space` by qubodup | CC0-1.0 | <https://opengameart.org/content/atmospheric-puzzles> | Level only |
| `intro_impact.ogg` | SFX | `Chunky Explosion` by Joth | CC0-1.0 | <https://opengameart.org/content/chunky-explosion> | 22 ms lead-in cut, soft limiter |
| `intro_hatch.ogg` | SFX | `old_elevator_door` by sinny | CC0-1.0 | <https://opengameart.org/content/old-elevator-door> | Cut to 2.78 s with a 0.6 s fade |

## Runtime GDScript Synthesis

| Script | Bus | Licence | Description |
| --- | --- | --- | --- |
| `scripts/audio/sfx.gd` | `SFX` | CC0-1.0 (project code) | `SOUNDS` table, 0.95..1.05 pitch jitter, signal spy, and nearest-first 6-voice positional machine loop mixer |
