# Wind turbine evidence for #306

[PR #467](https://github.com/qdderuiter/planet-colony-survivor/pull/467) merged as `f2b104b31fef0a690d404174951b91c8e60c2fb6`. The [turbine GLB](../../../assets/models/buildings/wind_turbine.glb) has Git blob ID `cb7948c46c27d5c33d748768950820734d8f5157` at both the captured revision `2540e09bef0620b72a0873844830e762da616cdb` and the merge. These are the original captures and measurements. The solar GLB and the three test harnesses also match between revisions.

## Godot 4.8 Forward+ cost

|Asset|Meshes|Materials|Triangles|Surfaces|Draws|
|---|---:|---:|---:|---:|---:|
|Solar|15|5|912|17|17|
|Wind turbine|2|4|6524|7|7|

`tests/perf_report.tscn` with an isolated orthographic stage, 40 frames per model, RX 6650 XT, empty baseline 0 draws. The turbine uses 0.41× solar’s draws (limit 1.5×) with more geometry in its bevels and round sections.

## Reproduction

In a disposable checkout, apply the test-only staging changes with `git apply --unidiff-zero docs/evidence/306/capture.patch`. Run the performance scene with `seed=42` through the exclusive lane of `tools/local-compute.ps1`. The patch measures an empty scene, solar, then the turbine.

## Stand-in and staged asset

Seed 42, 1600×900, paused noon. [Temporary capture and perf patch](capture.patch) for reproduction via `tools/local-compute.ps1`. Run `tests/screenshot.tscn` with `demo=1 turbine=1 elapsed=126 frame306=1 zooms=1.25,2.0 clean=both`. Before uses the unchanged gameplay stand-in. After adds `preview306=1` to replace it visually at the same transform and pose the rotor at −0.25 rad. Both rendered in the asset checkout. The rotor is posed for the capture.

|View|Before|After|
|---|---|---|
|1.25× clean|![Before 1.25 clean](base_z1.25_clean.png)|![After 1.25 clean](head_z1.25_clean.png)|
|1.25× HUD|![Before 1.25 HUD](base_z1.25.png)|![After 1.25 HUD](head_z1.25.png)|
|2.0× clean|![Before 2.0 clean](base_z2.0_clean.png)|![After 2.0 clean](head_z2.0_clean.png)|
|2.0× HUD|![Before 2.0 HUD](base_z2.0.png)|![After 2.0 HUD](head_z2.0.png)|

## Model sheet

`tests/model_sheet.tscn names=wind_turbine headings=1 pitch=25`

![Eight headings](sheet.png)

<details><summary>Reference colony • seed 42, colony=1, After adds preview306=1</summary>

|View|Before|After|
|---|---|---|
|1.25× clean|![Before 1.25 clean](before_z1.25_clean.png)|![After 1.25 clean](garden_z1.25_clean.png)|
|1.25× HUD|![Before 1.25 HUD](before_z1.25.png)|![After 1.25 HUD](garden_z1.25.png)|
|2.0× clean|![Before 2.0 clean](before_z2.0_clean.png)|![After 2.0 clean](garden_z2.0_clean.png)|
|2.0× HUD|![Before 2.0 HUD](before_z2.0.png)|![After 2.0 HUD](garden_z2.0.png)|

</details>
