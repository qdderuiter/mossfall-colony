# Boot steps of seed 42 (#1055)

Mean of 5 repeat boots in one process, headless, owner's PC, head f53af6c, compute wrapper's exclusive lane. Shares are of the summed boot time. To rerun: copy boot_bench.gd to tests/tmp_boot_bench.gd, make a scene with it, and pass the Godot path, the head and the base worktree to a round script.

| Step | Mean s | Range s | Share |
| --- | --- | --- | --- |
| scene and HUD | 0.0158 | 0.0146 to 0.0181 | 0.6% |
| map | 0.0025 | 0.0024 to 0.0028 | 0.1% |
| terrain | 0.0038 | 0.0035 to 0.0046 | 0.1% |
| world parts | 0.0000 | 0.0000 to 0.0001 | 0.0% |
| water collision | 0.0401 | 0.0379 to 0.0435 | 1.5% |
| sheet ranks | 0.0523 | 0.0492 to 0.0606 | 1.9% |
| deposit and tree tilesets | 0.0017 | 0.0016 to 0.0018 | 0.1% |
| deposit tiles | 0.0059 | 0.0057 to 0.0062 | 0.2% |
| plants, finds, sites, vents and animals | 0.0009 | 0.0009 to 0.0009 | 0.0% |
| first buildings or save, terrain into the tree | 0.0004 | 0.0004 to 0.0004 | 0.0% |
| light | 0.0001 | 0.0001 to 0.0001 | 0.0% |
| views | 0.7537 | 0.6936 to 0.9647 | 28.1% |
| road, truck, trade ship and cable views | 0.0012 | 0.0011 to 0.0014 | 0.0% |
| meadow | 1.5983 | 1.3892 to 1.9191 | 59.6% |
| shore | 0.1045 | 0.1038 to 0.1060 | 3.9% |
| footprint and forage views | 0.0044 | 0.0043 to 0.0046 | 0.2% |
| finds view | 0.0013 | 0.0012 to 0.0015 | 0.0% |
| site view | 0.0007 | 0.0007 to 0.0008 | 0.0% |
| vent view | 0.0093 | 0.0088 to 0.0105 | 0.3% |
| sky drop and forestry views | 0.0000 | 0.0000 to 0.0000 | 0.0% |
| fauna view | 0.0086 | 0.0085 to 0.0088 | 0.3% |
| milestone decor | 0.0000 | 0.0000 to 0.0000 | 0.0% |
| juice and vein sparkle | 0.0002 | 0.0002 to 0.0002 | 0.0% |
| players | 0.0150 | 0.0148 to 0.0153 | 0.6% |
| stats, goals and sleep | 0.0017 | 0.0016 to 0.0018 | 0.1% |
| camera, status lamps and settler bubbles | 0.0291 | 0.0284 to 0.0307 | 1.1% |
| weather effects | 0.0098 | 0.0088 to 0.0133 | 0.4% |
| beacon fade and ambience | 0.0016 | 0.0004 to 0.0061 | 0.1% |
| music | 0.0135 | 0.0115 to 0.0166 | 0.5% |
| pause menu | 0.0006 | 0.0005 to 0.0007 | 0.0% |
| coop | 0.0003 | 0.0003 to 0.0004 | 0.0% |
| sleep fade and dawn card | 0.0003 | 0.0002 to 0.0004 | 0.0% |
| creative panel | 0.0038 | 0.0035 to 0.0048 | 0.1% |
| photo mode | 0.0008 | 0.0008 to 0.0008 | 0.0% |
| intro | 0.0000 | 0.0000 to 0.0000 | 0.0% |
