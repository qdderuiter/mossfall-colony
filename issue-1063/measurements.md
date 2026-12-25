# #1063 measurements

Base `12456bcb`, head `8a87e4a4`, Godot 4.8 stable, the owner's PC, every Godot job through `tools/local-compute.ps1` with its own `user://`.

## Exported release build

Two throwaway worktrees, base and head, whose only other change is that [`probe.gd`](probe.gd) is the main scene. `godot --headless --path . --export-release "Windows Desktop" export/probe.exe`, then `probe.exe --headless`. The `child` lines and the panel count of base and head are the same (`diff`). Output of the head:

```
template=true editor=false debug=false
World seed: 42
child 00 ModelIcons
child 01 PauseBackdrop
child 02 (unnamed Control)
child 03 (unnamed Control)
child 04 (unnamed Control)
child 05 (unnamed Control)
child 06 Hotbar  panel res://scripts/ui/quick_hotbar.gd
child 07 TopBar  panel res://scripts/ui/top_bar.gd
child 08 PauseBanner
child 09 (unnamed Label)
child 10 (unnamed Label)
child 11 (unnamed CenterContainer)
child 12 EventDialog  panel res://scripts/ui/event_dialog.gd
child 13 RecipeBook  panel res://scripts/ui/recipe_book.gd
child 14 LastEventChip
child 15 WeatherForecastChip
child 16 SpeedChip
child 17 AlertStrip  panel res://scripts/ui/alert_strip.gd
child 18 SettlerCard  panel res://scripts/ui/settler_card.gd
child 19 NameDialog  panel res://scripts/ui/name_dialog.gd
child 20 DepositList  panel res://scripts/ui/deposit_list.gd
child 21 PinnedPanel  panel res://scripts/ui/pinned_recipes_panel.gd
child 22 WorkPanel  panel res://scripts/ui/work_panel.gd
child 23 FishingHud  panel res://scripts/ui/fishing_hud.gd
child 24 Minimap  panel res://scripts/ui/minimap.gd
child 25 WorldMap  panel res://scripts/ui/world_map.gd
child 26 InventoryBar1  panel res://scripts/ui/inventory_bar.gd
child 27 RemoveDialog1  panel res://scripts/ui/remove_dialog.gd
child 28 BuildMenu1  panel res://scripts/ui/build_menu.gd
child 29 Sfx
child 30 GoalOverlay  panel res://scripts/ui/goal_overlay.gd
child 31 ColonyLog  panel res://scripts/ui/colony_log.gd
child 32 MailboxDialog  panel res://scripts/ui/mailbox_dialog.gd
child 33 TradeDialog  panel res://scripts/ui/trade_dialog.gd
child 34 StatsPanel  panel res://scripts/ui/stats_panel.gd
panels: 21
```

## Boot time

[`bench.gd`](bench.gd) boots the main scene twice in one process, `-Exclusive`, headless, runs in the order listed. "Scan" is the first call for the HUD's roots after `main.tscn` is loaded; it is part of the boot's time. The exported build loads `main_menu.tscn` first, as a player's game does. In the first editor series the scan was not timed separately; a second series of 3 head runs times it.

```
== editor binary, B = base, H = head
RUN editor B
BENCH boot 1: scene 1053.3 ms, until the first frame 7117.4 ms, total 8170.6 ms
BENCH boot 2: scene 1.7 ms, until the first frame 5364.3 ms, total 5365.9 ms
RUN editor H
BENCH boot 1: scene 1053.5 ms, until the first frame 6178.7 ms, total 7232.2 ms
BENCH boot 2: scene 0.9 ms, until the first frame 5641.4 ms, total 5642.3 ms
RUN editor H
BENCH boot 1: scene 1053.6 ms, until the first frame 6429.4 ms, total 7483.0 ms
BENCH boot 2: scene 1.1 ms, until the first frame 5578.9 ms, total 5579.9 ms
RUN editor B
BENCH boot 1: scene 1217.0 ms, until the first frame 5856.2 ms, total 7073.2 ms
BENCH boot 2: scene 1.5 ms, until the first frame 5570.4 ms, total 5571.9 ms
RUN editor B
BENCH boot 1: scene 1056.5 ms, until the first frame 5884.4 ms, total 6941.0 ms
BENCH boot 2: scene 1.2 ms, until the first frame 5510.8 ms, total 5512.0 ms
RUN editor H
BENCH boot 1: scene 1035.2 ms, until the first frame 6212.1 ms, total 7247.2 ms
BENCH boot 2: scene 1.0 ms, until the first frame 5346.4 ms, total 5347.4 ms
== second series: exported build, then the editor binary
RUN exported B
BENCH boot 1: scene 432.5 ms, until the first frame 5261.0 ms, total 5693.5 ms
BENCH boot 2: scene 1.0 ms, until the first frame 5150.9 ms, total 5151.9 ms
RUN exported H
BENCH scan 1: 106.58 ms, 21 panels
BENCH boot 1: scene 430.2 ms, until the first frame 5243.6 ms, total 5673.8 ms
BENCH scan 2: 0.00 ms, 21 panels
BENCH boot 2: scene 0.5 ms, until the first frame 5202.9 ms, total 5203.4 ms
RUN exported H
BENCH scan 1: 103.96 ms, 21 panels
BENCH boot 1: scene 423.8 ms, until the first frame 4869.7 ms, total 5293.6 ms
BENCH scan 2: 0.00 ms, 21 panels
BENCH boot 2: scene 0.5 ms, until the first frame 4154.0 ms, total 4154.5 ms
RUN exported B
BENCH boot 1: scene 441.1 ms, until the first frame 4870.7 ms, total 5311.9 ms
BENCH boot 2: scene 0.8 ms, until the first frame 4391.4 ms, total 4392.2 ms
RUN exported B
BENCH boot 1: scene 446.1 ms, until the first frame 4889.0 ms, total 5335.1 ms
BENCH boot 2: scene 0.8 ms, until the first frame 4165.9 ms, total 4166.7 ms
RUN exported H
BENCH scan 1: 103.93 ms, 21 panels
BENCH boot 1: scene 428.8 ms, until the first frame 5121.1 ms, total 5549.9 ms
BENCH scan 2: 0.00 ms, 21 panels
BENCH boot 2: scene 0.6 ms, until the first frame 4145.6 ms, total 4146.2 ms
RUN editor H
BENCH scan 1: 229.94 ms, 21 panels
BENCH boot 1: scene 1070.0 ms, until the first frame 6030.7 ms, total 7100.7 ms
BENCH scan 2: 0.00 ms, 21 panels
BENCH boot 2: scene 0.9 ms, until the first frame 5578.3 ms, total 5579.2 ms
RUN editor H
BENCH scan 1: 232.75 ms, 21 panels
BENCH boot 1: scene 1048.0 ms, until the first frame 6158.3 ms, total 7206.3 ms
BENCH scan 2: 0.00 ms, 21 panels
BENCH boot 2: scene 0.9 ms, until the first frame 5492.3 ms, total 5493.2 ms
RUN editor H
BENCH scan 1: 230.87 ms, 21 panels
BENCH boot 1: scene 1035.4 ms, until the first frame 6407.6 ms, total 7443.1 ms
BENCH scan 2: 0.01 ms, 21 panels
BENCH boot 2: scene 1.0 ms, until the first frame 5718.3 ms, total 5719.3 ms
```

In the first series the exported runs did not start (a release build takes no scene path), so they are in the second.

## Test areas

`test_runner.tscn --fixed-fps 60 -- area=hud,menus,pause,gamepad`, base and head at the same time so both see the same load. Seconds from start to exit of the job.

| Round | Base | Head |
| --- | --- | --- |
| 1 | 163 | 168 |
| 2 | 250 | 249 |

All four `ALL PASSED`; 327 `ok` lines on the base, 331 on the head.

## Captures

`verify.ps1 -Cmd shot -ShotArgs "seed=42 paused=1 pins=iron_plate,glass,circuit"`. The pixels differ only inside the pause card, by at most 12 of 255; its text and place are the same.
