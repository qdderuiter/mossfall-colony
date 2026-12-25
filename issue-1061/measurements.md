# #1061: measurements

Before is `4343979f` (the PR base on `main`), after is `bcffdf6e` (the PR head). Every Godot run went through
`tools/local-compute.ps1` on the owner's PC with its own save folder. Every run is listed.

## Lines in `hud.gd` that wire one of the 8 panels

```sh
P='GoalOverlay|ColonyLog|MailboxDialog|TradeDialog|StatsPanel|InventoryBar|RemoveDialog|BuildMenu|goal_overlay|colony_log|mailbox_dialog|trade_dialog|stats_panel|bar|bars|menu|menus'
awk '/^func (set_goals|set_stats|add_player|remove_player)[(]/ {f=1; next} /^func / {f=0} f' scripts/ui/hud.gd | grep -cwE "$P"
```

Before 37, after 0. `remove_player` is in the pattern because the issue names it; neither revision has it.

## Wall seconds of the `hud` test area (with smoke)

`godot --headless --path . res://tests/test_runner.tscn --fixed-fps 60 -- area=hud boot_steps=1`, `-Exclusive`, alternating, in one
folder with `scripts` and `tests` swapped. Seconds from the creation to the last write of the job's log.

| Run | Before | After |
| --- | --- | --- |
| 1 | 44.5 | 45.7 |
| 2 | 42.6 | 44.6 |
| 3 | 44.7 | 48.5 |

All six printed `ALL PASSED`: 154 `ok` lines before, 157 after. The after runs also do the three new checks, one of which seats a friend.

## Boot steps

From the same six runs, in ms. Each run boots ten times; the first boot of a process is the cold one. The after runs have two
more stub panels in one of the ten boots.

| Step | Run | Before: first; median of the other nine | After: first; median of the other nine |
| --- | --- | --- | --- |
| scene and HUD | 1 | 30.6; 15.3 | 34.8; 16.0 |
| scene and HUD | 2 | 30.3; 15.2 | 31.0; 15.5 |
| scene and HUD | 3 | 30.5; 16.0 | 32.2; 15.4 |
| players | 1 | 16.0; 14.9 | 16.0; 15.1 |
| players | 2 | 15.9; 14.7 | 15.2; 15.1 |
| players | 3 | 17.3; 15.0 | 15.8; 14.9 |
| stats, goals and sleep | 1 | 1.9; 1.7 | 2.2; 1.9 |
| stats, goals and sleep | 2 | 1.8; 1.7 | 1.9; 1.9 |
| stats, goals and sleep | 3 | 2.7; 1.7 | 1.9; 1.9 |

The first "scene and HUD" step was 0.7 to 4.2 ms slower after in every pair. The later boots do not show it. The cause was not traced.
Frame time was not measured: no per-frame code changed.

## HUD children

A scratch scene (not committed) booted seed 42 on both revisions and printed every child of the HUD: index, script, anchors, offsets,
visibility, grow direction, mouse filter and global rect. It did so once after the boot and once with the remove dialog, mailbox, log, stats
panel and build bar open. 71 lines each. The only difference: `Sfx`, which draws nothing, now comes after the build bar instead of before it.

## Capture

`hud-build-menu.png`: `verify.ps1 -Cmd shot -ShotArgs "seed=42 demo=1 build_menu=1 focus=smelter paused=1"`, 1600x900. Largest difference of
any pixel 12 of 255, all inside the pause card, whose light sweep starts at a random moment.

## Suite

`verify.ps1 -Cmd suite` at `bcffdf6e`: **RESULT: FAIL** in 22.2 min, six shards, 4,315 `ok` lines, no `SCRIPT ERROR`.
`place_stroke`, `building_stream`, `minimap`, `lan_beacon` and `menus` failed beside the other shards. `minimap`, `lan_beacon` and `menus` passed in
the retry. `place_stroke` and `building_stream` failed there too, on checks against the clock. #1060 saw the same failures except
`lan_beacon`, and there they passed in the retry. Both areas were then compared with the base:

1. `area=place_stroke,building_stream`, `-Exclusive`, 3 alternating runs, two folders. `building_stream` passed all six. `place_stroke` passed on
   the base 3 of 3 and on the head 2 of 3 (drills 19.73 ms and silos 21.66 ms second worst, limit 16).
2. Because of that one failure, `test=placement_lag` alone, `-Exclusive`, 10 runs each, one folder, order swapped every pair. All 20 passed.

Median / second worst of 20 placements in ms, limit 16 on the second:

```
before 1 exit=0 | ok   drills  10.42 / 12.24;ok   fabricators  9.85 / 10.42;ok   silos  10.37 / 12.63;ok   smelters  10.66 / 12.62;
after 1 exit=0 | ok   drills  11.00 / 13.93;ok   fabricators  9.77 / 10.90;ok   silos  11.16 / 12.34;ok   smelters  10.59 / 11.90;
after 2 exit=0 | ok   drills  10.53 / 13.75;ok   fabricators  9.68 / 10.68;ok   silos  11.07 / 11.82;ok   smelters  9.71 / 12.19;
before 2 exit=0 | ok   drills  9.89 / 12.55;ok   fabricators  9.85 / 11.63;ok   silos  11.52 / 12.28;ok   smelters  10.70 / 12.23;
before 3 exit=0 | ok   drills  10.98 / 15.12;ok   fabricators  9.89 / 10.73;ok   silos  11.28 / 12.50;ok   smelters  11.39 / 12.88;
after 3 exit=0 | ok   drills  9.75 / 13.86;ok   fabricators  9.57 / 10.81;ok   silos  11.46 / 12.54;ok   smelters  10.65 / 11.74;
after 4 exit=0 | ok   drills  10.12 / 13.58;ok   fabricators  9.41 / 10.19;ok   silos  11.63 / 13.09;ok   smelters  10.19 / 11.10;
before 4 exit=0 | ok   drills  9.69 / 12.00;ok   fabricators  9.18 / 12.09;ok   silos  11.30 / 11.97;ok   smelters  10.90 / 11.59;
before 5 exit=0 | ok   drills  10.14 / 12.60;ok   fabricators  9.73 / 10.84;ok   silos  11.26 / 12.67;ok   smelters  8.52 / 11.54;
after 5 exit=0 | ok   drills  10.10 / 13.82;ok   fabricators  9.72 / 10.35;ok   silos  11.42 / 12.01;ok   smelters  10.45 / 11.23;
after 6 exit=0 | ok   drills  10.65 / 13.62;ok   fabricators  9.85 / 10.60;ok   silos  11.60 / 12.76;ok   smelters  10.63 / 12.17;
before 6 exit=0 | ok   drills  10.43 / 14.36;ok   fabricators  10.07 / 10.47;ok   silos  11.48 / 12.73;ok   smelters  10.69 / 11.32;
before 7 exit=0 | ok   drills  10.35 / 14.08;ok   fabricators  9.68 / 10.78;ok   silos  10.70 / 12.47;ok   smelters  11.01 / 11.86;
after 7 exit=0 | ok   drills  9.94 / 12.36;ok   fabricators  9.89 / 11.07;ok   silos  11.47 / 12.74;ok   smelters  10.60 / 11.83;
after 8 exit=0 | ok   drills  10.35 / 12.32;ok   fabricators  9.74 / 10.86;ok   silos  11.05 / 12.29;ok   smelters  8.95 / 11.26;
before 8 exit=0 | ok   drills  9.89 / 14.17;ok   fabricators  9.94 / 12.46;ok   silos  11.62 / 12.38;ok   smelters  10.55 / 11.74;
before 9 exit=0 | ok   drills  10.30 / 13.51;ok   fabricators  9.55 / 12.14;ok   silos  11.62 / 11.86;ok   smelters  10.66 / 11.60;
after 9 exit=0 | ok   drills  10.35 / 13.34;ok   fabricators  9.77 / 11.22;ok   silos  11.34 / 12.10;ok   smelters  10.18 / 11.00;
after 10 exit=0 | ok   drills  10.10 / 13.45;ok   fabricators  9.73 / 12.25;ok   silos  11.59 / 12.50;ok   smelters  10.45 / 11.30;
before 10 exit=0 | ok   drills  10.17 / 13.88;ok   fabricators  10.07 / 12.65;ok   silos  11.48 / 12.33;ok   smelters  10.78 / 11.65;
```
