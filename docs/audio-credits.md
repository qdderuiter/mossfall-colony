# Audio Credits & Licences

Everything here is **CC0 1.0 Universal (CC0-1.0)**. The music is by independent composers who gave it to the public domain. All other audio is original procedural synthesis made for this project.

## Music (`assets/audio/music/`)

All on the `Music` bus. The files were set to the same loudness (-24 dB RMS) and saved again as Ogg Vorbis; nothing else was changed. To swap a track, replace its file under the same name and update its row.

| File | Plays | Track and composer | Licence | Source |
| --- | --- | --- | --- | --- |
| `assets/audio/music/menu.ogg` | Menus and loading screen | "Forget Me Not in F Major" by Kistol | CC0-1.0 | <https://opengameart.org/content/forget-me-not> |
| `assets/audio/music/day.ogg` | Dawn, day and dusk | "Bluebonnet in B Major" by Kistol | CC0-1.0 | <https://opengameart.org/content/bluebonnet> |
| `assets/audio/music/night.ogg` | Night (21:00 to 05:00) | "Contemplation" by Joth | CC0-1.0 | <https://opengameart.org/content/contemplation-0> |
| `assets/audio/music/storm.ogg` | Dust storms and meteor showers | "Complicated Feelings" (slow and reverb version) by Some Weirdo | CC0-1.0 | <https://opengameart.org/content/complicated-feelings> |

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
| `assets/audio/step_dust_0..2.wav`, `step_grass_0..2.wav`, `step_rock_0..2.wav`, `step_sand_0..2.wav` | `SFX` | CC0-1.0 | Procedural filtered-noise + low-thump surface footsteps (`tools/audio/make_sounds.py`, `step()`) |
| `assets/audio/ui_hover.wav`, `ui_click.wav`, `ui_back.wav` | `SFX` | CC0-1.0 | Procedural UI button/card hover, click, and back cues (`tools/audio/make_sounds.py`, `ui_hover()`, `ui_click()`, `ui_back()`) |
| `assets/audio/build_open.wav`, `build_close.wav`, `build_focus.wav`, `build_pick.wav`, `build_place.wav`, `build_remove.wav`, `build_error.wav` | `SFX` | CC0-1.0 | Procedural build dock, placement thunk, removal whoosh, and error thud cues (`tools/audio/make_sounds.py`, `build_*()`) |
| `assets/audio/goal_chime.wav`, `alert_chime.wav` | `SFX` | CC0-1.0 | Procedural rising major-triad goal chime and distinct two-tone alert chime (`tools/audio/make_sounds.py`, `goal_chime()`, `alert_chime()`) |
| `assets/audio/loop_smelter.wav`, `loop_drill.wav`, `loop_extractor.wav`, `loop_solar.wav`, `loop_pole.wav` | `SFX` | CC0-1.0 | Procedural 4 s seamless positional machine hum/buzz loops (`tools/audio/make_sounds.py`, `loop_*()`) |

## Intro cinematic

The [cue sheet](art-direction/intro-cinematic.md) gives playback times for these original
44.1 kHz stereo Ogg Vorbis clips. They were synthesised offline without recorded samples.

| File in `assets/audio/` | Bus | Licence | Synthesis |
| --- | --- | --- | --- |
| `intro_flight.ogg` | SFX | CC0-1.0 | Harmonic beacon pulses, pitch sweeps and filtered noise for the jets, hull and wind |
| `intro_score.ogg` | Music | CC0-1.0 | Layered detuned oscillators and plucked tones for the orbital sunrise |
| `intro_impact.ogg` | SFX | CC0-1.0 | Falling bass sweeps, short noise bursts and decaying metal resonances |
| `intro_hatch.ogg` | SFX | CC0-1.0 | Inharmonic latch strikes, a descending hinge tone and filtered noise |

## Runtime GDScript Synthesis

| Script | Bus | Licence | Description |
| --- | --- | --- | --- |
| `scripts/audio/sfx.gd` | `SFX` | CC0-1.0 (project code) | `SOUNDS` table, 0.95..1.05 pitch jitter, signal spy, and nearest-first 6-voice positional machine loop mixer |
| `scripts/audio/pickup_chime.gd` | `SFX` | CC0-1.0 (project code) | Rising two-harmonic D5 bell chime on item collection |
| `scripts/ui/alert_strip.gd` | `SFX` | CC0-1.0 (project code) | Optional soft alert notification tone |
