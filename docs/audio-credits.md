# Audio Credits & Licences

Everything here is **CC0 1.0 Universal (CC0-1.0)**. The music, the recorded sound effects and the intro clips are by independent authors who gave them to the public domain. All other audio is original procedural synthesis made for this project.

## Music (`assets/audio/music/`)

All on the `Music` bus. The files were set to the same loudness (-24 dB RMS) and saved again as Ogg Vorbis; nothing else was changed. To swap a track, replace its file under the same name and update its row.

| File | Plays | Track and composer | Licence | Source |
| --- | --- | --- | --- | --- |
| `assets/audio/music/menu.ogg` | Menus and loading screen | "Forget Me Not in F Major" by Kistol | CC0-1.0 | <https://opengameart.org/content/forget-me-not> |
| `assets/audio/music/day.ogg` | Dawn, day and dusk | "Bluebonnet in B Major" by Kistol | CC0-1.0 | <https://opengameart.org/content/bluebonnet> |
| `assets/audio/music/night.ogg` | Night (21:00 to 05:00) | "Contemplation" by Joth | CC0-1.0 | <https://opengameart.org/content/contemplation-0> |
| `assets/audio/music/storm.ogg` | Dust storms and meteor showers | "Complicated Feelings" (slow and reverb version) by Some Weirdo | CC0-1.0 | <https://opengameart.org/content/complicated-feelings> |

## Recorded sound effects (`assets/audio/`)

All on the `SFX` bus. Each recording was cut to one hit, made 22050 Hz mono and put through a soft limiter, so that its loudest 50 ms is as loud as the synthesised clip it replaced. `pickup.wav` was also slowed down to ring at D6.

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
| `assets/audio/pickup.wav` | Item picked up | `sfx100v2_glass_01` by rubberduck | CC0-1.0 | <https://opengameart.org/content/100-cc0-sfx-2> |
| `assets/audio/build_place.wav` | Building placed | `bookPlace2` by Kenney | CC0-1.0 | <https://opengameart.org/content/50-rpg-sound-effects> |
| `assets/audio/build_remove.wav` | Building removed | `bfh1_rock_falling_02` by rubberduck | CC0-1.0 | <https://opengameart.org/content/75-cc0-breaking-falling-hit-sfx> |
| `assets/audio/step_dust_0.wav`, `step_dust_1.wav`, `step_dust_2.wav` | Steps on the Red Plains | `footstep00`, `footstep01`, `footstep07` by Kenney | CC0-1.0 | <https://opengameart.org/content/50-rpg-sound-effects> |
| `assets/audio/step_grass_0.wav`, `step_grass_1.wav`, `step_grass_2.wav` | Steps in the jungle | `SandL1`, `SandR1`, `SandL2` (grass and sand) by Fantozzi | CC0-1.0 | <https://opengameart.org/content/fantozzis-footsteps-grasssand-stone> |
| `assets/audio/step_rock_0.wav`, `step_rock_1.wav`, `step_rock_2.wav` | Steps in the highlands | `StoneL1`, `StoneL2`, `StoneR3` by Fantozzi | CC0-1.0 | <https://opengameart.org/content/fantozzis-footsteps-grasssand-stone> |
| `assets/audio/step_sand_0.wav`, `step_sand_1.wav`, `step_sand_2.wav` | Steps on the shore | Three steps of `sand_footsteps` by Peludo | CC0-1.0 | <https://opengameart.org/content/water-splash-and-sand-footsteps> |

## Imported Audio Assets (`assets/audio/`)

Generated deterministically by [`tools/audio/make_sounds.py`](../tools/audio/make_sounds.py) (`22050 Hz`, 16-bit mono PCM WAV):

| File(s) | Bus | Licence | Source / Synthesis |
| --- | --- | --- | --- |
| `assets/audio/wind.wav` | `Ambience` | CC0-1.0 | Procedural low-passed Gaussian noise with dual slow gust LFOs (`tools/audio/make_sounds.py`, `wind()`) |
| `assets/audio/birds.wav` | `Ambience` | CC0-1.0 | Procedural canopy ambience loop with frequency-swept vibrato chirps (`tools/audio/make_sounds.py`, `birds_loop()`) |
| `assets/audio/crickets.wav` | `Ambience` | CC0-1.0 | Procedural night cricket chorus with dual pulsed high-frequency carriers (`tools/audio/make_sounds.py`, `crickets_loop()`) |
| `assets/audio/water.wav` | `Ambience` | CC0-1.0 | Procedural band-passed noise modulated by a 5 s shore-lapping envelope (`tools/audio/make_sounds.py`, `water()`) |
| `assets/audio/storm.wav` | `Ambience` | CC0-1.0 | Procedural storm gusts and distant low-frequency thunder rumble (`tools/audio/make_sounds.py`, `storm_loop()`) |
| `assets/audio/rain.wav` | `Ambience` | CC0-1.0 | Procedural rain droplets loop (`tools/audio/make_sounds.py`, `rain()`) |
| `assets/audio/insects.wav`, `assets/audio/bird_0.wav`..`bird_2.wav` | `Ambience` | CC0-1.0 | Procedural insect hum and individual bird calls (`tools/audio/make_sounds.py`, `insects()`, `bird()`) |
| `assets/audio/ui_hover.wav`, `ui_click.wav`, `ui_back.wav` | `SFX` | CC0-1.0 | Procedural UI button/card hover, click, and back cues (`tools/audio/make_sounds.py`, `ui_hover()`, `ui_click()`, `ui_back()`) |
| `assets/audio/build_open.wav`, `build_close.wav`, `build_focus.wav`, `build_pick.wav`, `build_error.wav` | `SFX` | CC0-1.0 | Procedural build dock and error thud cues (`tools/audio/make_sounds.py`, `build_*()`) |
| `assets/audio/goal_chime.wav`, `alert_chime.wav` | `SFX` | CC0-1.0 | Procedural rising major-triad goal chime and distinct two-tone alert chime (`tools/audio/make_sounds.py`, `goal_chime()`, `alert_chime()`) |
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
| `scripts/ui/alert_strip.gd` | `SFX` | CC0-1.0 (project code) | Optional soft alert notification tone |
