# Engine go/no-go: should we stay on Godot? (#283)

## Recommendation

**Stay with Godot.** Nothing measured here is a reason to port.

- **Looks:** at noon the colony is recognisably the reference. What is left is mostly colour grading, art and lighting that has not been built. Only the soft bounce light looks like it could be an engine limit, and even that is not proven.
- **Graphics speed:** the normal colony runs at 205 fps at 1080p and 119 fps at 1440p on High on your RX 6650 XT (the plan asks for 120 at 1440p, so a hair under), and above 240 fps on Medium. A 500-building base drops to about 54 fps on either preset, because of the CPU.
- **Simulation speed is the real problem.** A 500-building, 30-settler base costs about 15 ms of CPU per game tick. The plan allows 4 ms. This is our GDScript, not rendering. One cause is found and fixable (below); the rest is not profiled yet.

What would change this answer: if profiling the large base shows the time is GDScript execution itself and not our algorithms, the next step is moving hot loops to C++ (GDExtension), which stays on Godot.

Suggested next tickets, in order:

1. Make the goal and medal check cheap when a machine produces an item, then profile the 500-building base.
2. Re-grade dusk.
3. Warm up the noon grade so shaded machine sides stop reading navy.
4. Add warm light from machines and windows at night.
5. Art: boulders and broad-leaf ground clumps closer to the reference.

## Against the reference

Seed 42, reference colony layout, HUD hidden, captured at `94401407` (includes the palms from #766) at 1600x900, then downscaled. The reference exists for noon only, so dusk and night are judged on mood and readability.

### Noon

![Reference beside the game at noon, zoom 1.25](evidence/283/noon.jpg)

![Reference beside the game at noon, zoom 2.0](evidence/283/noon_zoom2.jpg)

### Dusk (20:00)

![Reference beside the game at dusk](evidence/283/dusk.jpg)

### Night (23:00)

![Reference beside the game at night](evidence/283/night.jpg)

### Short recording

Mining iron from real input, then a running base with two settlers (staged by the screenshot tool).

![Mining iron, then a running base with settlers](evidence/283/gameplay.webp)

## Remaining gaps

"Tuning" means values we already have (grade, light, density, scale). "Art" means new or changed models and textures. "Engine limit" means Godot cannot do it at our frame budget.

| Gap | Label | Reason |
| --- | --- | --- |
| Shaded sides of machines are near-black navy and ivory reads grey-blue; the reference is warm cream with gentle shade | Tuning | Overall brightness almost matches (mean luma 108 against 114 out of 255), so it is colour, not exposure alone: our frame has less red and green (90/123/74 against 99/129/77). The noon grade and ambient tint control this. |
| Soft bounce light and soft contact shading | Engine limit, partly (not proven) | The reference appears to be an offline render. Godot has no equivalent of Unreal's Lumen; SSAO and SSIL (already on in High) only approximate it. SDFGI, its real-time global illumination, is off in High and was not tested. |
| Deposits near the colony are dark rocks with bright stripes; the reference has faceted grey, brown and teal boulders | Art | Different model and material. |
| Reference ground has large dark broad-leaf clumps; ours is fine grass speckle and small clumps | Art and tuning | Plant models are smaller and finer (art); clump size and density are settings (tuning). |
| Ground is busier: pebble noise, and dirt pads with blotchy, blocky edges | Art | Terrain and soil textures. |
| Palms are more numerous than in the reference and throw long, hard shadows | Tuning | Placement count and sun angle/softness. |
| White four-point sparkles over a deposit read like UI, and drones hang in a straight row | Tuning | Effect size and drone parking layout. |
| Player faces the camera, upright and stiff; the reference figure stands at an angle | Art | Idle pose and the staged facing. |
| Dusk washes everything magenta and turns dirt crimson; it does not read as golden or dusty evening | Tuning | The dusk colour grade and twilight sky colours. |
| Night is a flat blue with no warm pools of light from machines or windows in this view | Art and tuning | These machines have small emissive details but cast no light. Lights and emissive strength are work we have not done; Godot supports both. Their frame cost still has to be measured. |
| Palms are greener than their surroundings at night and dull olive at dusk | Tuning | The leaf material responds differently to the grade. |

Not gaps: the mailbox, bulletin board and flag are game objects the reference predates, and the reference's medical station is not in the staged layout.

## Frame times

RX 6650 XT, which is in the same class as the plan's "high" reference machine (RTX 3060). Each figure is the median of 3 runs of 1800 frames with V-sync off. The frame averages of one row differ by under 1 ms between runs. The tails vary more: up to 5.6 ms at p95 and 21.6 ms at p99, both in the large base on Medium at 1440p.

Budgets from [plan-visual-target.md](plan-visual-target.md): **High** 7 ms GPU and 120 fps at 1440p. **Medium** 12 ms GPU and 60 fps at 1080p (on a slower GTX 1660 / RX 5600-class card). CPU 4 ms at 500 buildings and 30 settlers.

| Scene | Preset | Resolution | Frame avg | fps | Frame p95 | Frame p99 | GPU | Against budget |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: | --- |
| Colony | High | 1920x1080 | 4.9 ms | 205 | 5.0 | 5.1 | 4.6 ms | Inside |
| Colony | High | 2560x1440 | 8.4 ms | 119 | 8.6 | 8.7 | 8.1 ms | **Over by 1.1 ms GPU** |
| Colony | Medium | 1920x1080 | 3.2 ms | 317 | 3.6 | 4.2 | 2.3 ms | Inside |
| Colony | Medium | 2560x1440 | 4.1 ms | 242 | 4.3 | 4.3 | 3.8 ms | Inside |
| Large base | High | 1920x1080 | 18.5 ms | 54 | 30.8 | 38.7 | 10.9 ms | **Over** |
| Large base | High | 2560x1440 | 18.8 ms | 53 | 31.9 | 38.9 | 12.1 ms | **Over** |
| Large base | Medium | 1920x1080 | 18.0 ms | 56 | 30.5 | 38.8 | 8.3 ms | GPU inside, **below 60 fps** |
| Large base | Medium | 2560x1440 | 19.3 ms | 52 | 36.9 | 45.6 | 10.3 ms | GPU inside, **below 60 fps** |
| Colony, fullscreen as shipped | High | 5120x2160, 3D at 0.58 scale | 10.7 ms | 94 | 10.9 | 11.0 | 10.0 ms | No budget for this size |

The Medium rows are not a test of the mid reference machine. A GTX 1660 is slower than this card and was not measured.

### CPU: simulation alone

Headless (no rendering), one game tick per frame.

| Scene | Frame avg | Frame p95 | Budget |
| --- | ---: | ---: | --- |
| Colony, 11 buildings (median of 3) | 1.7 ms | 2.0 ms | none set |
| Large base, 500 buildings and 30 settlers (median of 3) | 15.0 ms | 25.9 ms | 4 ms, **about 3.7x over** |

### Speed gaps

| Gap | Label | Reason |
| --- | --- | --- |
| Large base CPU time, and so its 52 to 56 fps | Tuning (our code), partly unknown | Every item a machine produces re-checks all goals and medals, which walks every building: about 2.6 ms per item at 500 buildings (timed with a temporary print). At roughly 65 items a second that is an estimated 3 of the 15 ms. The rest has not been profiled, so GDScript speed itself is not ruled out. |
| Freezes of 0.3 to 1.4 s when many machines finish in the same frame | Tuning (our code) | It is the same check, once per item. When timed, its calls added up to 0.08 to 0.32 s per burst. That run had longer stalls of its own, so this is a comparison with the 0.3 to 1.4 s stalls of the untimed runs: the check is part of each stall, and the rest was not broken down. This appeared when all staged smelters started together. The tables here stagger them, as play mostly would. |
| Large base GPU time over the High budget | Tuning, not profiled | About 1,670 draw calls against 640 for the colony. Batching repeated buildings is the usual remedy in Godot. |
| Colony at 1440p High is 1.1 ms over the GPU budget | Tuning | Medium renders the same view in 3.8 ms with fewer effects and at 0.85 scale, so settings can recover it. Which one costs most was not measured. |

## How this was measured

- Godot 4.8 stable, Forward+, commit `94401407` plus the capture arguments added to `tests/perf_report.gd`.
- Ryzen 5 5600X, 16 GB, RX 6650 XT (driver 32.0.21043.5001). Display 5120x2160 at 120 Hz. Timed runs: windowed (except the fullscreen row), V-sync off, no fps cap, 3D at full scale on High and 0.85 on Medium.
- Every run went through `tools/local-compute.ps1 -Exclusive`, one after another. The wrapper runs Godot at below-normal priority on part of the CPU threads, and programs outside it were still open, so treat the figures as slightly pessimistic.
- Colony view: `colony=1` at noon, default zoom. Large base: the colony plus machines up to 500 buildings (about half running smelters, then solar panels and crates), 8 habitats and 30 settlers. It is staged by the tool, not played, and only part of it is on screen.
- Low preset (integrated graphics) was not measured: there is no such hardware here.

Reproduce one row:

```powershell
powershell -NoProfile -File tools/local-compute.ps1 -Label "#283 perf" -Exclusive -Exe godot -ArgList "--path . --disable-vsync res://tests/perf_report.tscn -- seed=42 colony=1 elapsed=144.9 frames=1800 res=2560x1440 preset=High base=500 settlers=30"
```

For the CPU table add `--headless` and `--fixed-fps 60`. Screenshots: `tests/screenshot.tscn -- seed=42 colony=1 zooms=1.25,2.0 clean=1`, then `elapsed=374.9` (dusk) and `elapsed=461` (night).
