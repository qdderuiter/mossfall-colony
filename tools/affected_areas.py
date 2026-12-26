"""Which test areas cover a set of changed files.

    python tools/affected_areas.py <file> [<file> ...]   or one path per line on stdin
    python tools/affected_areas.py --changed             everything this checkout changed since origin/main
    python tools/affected_areas.py --sweeps [...]        the same files: does a full run need the seed sweeps?
    python tools/affected_areas.py --art [...]           the same files: does a full run need the art tier for its tests?

Prints "area1,area2" for the runner's area= argument, "all" when the whole suite has to run, or "none" when no changed
file can reach the game. With --sweeps or --art it prints "yes" or "no".
"""

import fnmatch
import functools
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
EVERYTHING = "all"
NOTHING = "none"
# A picked selection runs as one CI job, which stops after 20 minutes including the Godot import. A selection longer
# than this runs as the full shards instead.
JOB_BUDGET_SECONDS = 900

# Every script under scripts/ is in AREAS_BY_PATH or in SHARED_SCRIPTS; the tool's test fails otherwise. A new feature gets
# its own folder, scripts/features/<name>/, and one line "scripts/features/<name>/*.gd" here.
# A pattern's * also matches files in subfolders. Name every area that reaches the files, also through a property such as
# hud.minimap, a building or item id or a command in tests/net_client.gd. A file without an entry runs everything.
# The audio and ui/menu entries name the areas that check them, not every area that happens to run a sound or a widget.
AREAS_BY_PATH = {
    "scripts/audio/*.gd": "audio building intro juice mining_feel pause",
    "scripts/features/goal_marker/*.gd": "goal_marker goals hud photo_mode tutorial",
    "scripts/features/survey_map/*.gd": "coop hud minimap net_session save survey_map",
    "scripts/features/building_panel/*.gd": "beacon_panel buddy building_panel building burner_panel drill drill_panel garden garden_panel habitat_panel hub_panel hud labels machine_queue requests rover storage storage_panel",
    "scripts/features/charter/*.gd": "charter",
    # Without net_session: it only clears the zone hint (close_build) and never places, and its 269 s would not fit one job.
    "scripts/features/build_ghost/*.gd": (
        "blueprint build_menu building building_paint cables charter coop creative drill_deposit_label drone_restock "
        "first_minutes four_players gamepad garden_panel geothermal hub_panel hud machine_queue pause paused_world photo_mode "
        "place_stroke remove_confirm requests roads rover storage tutorial"),
    "scripts/features/build_payment/*.gd": (
        "blueprint build_menu building building_panel cables colony coop creative depots drill drill_deposit_label drone_restock "
        "first_minutes gamepad goals hud machine_queue machine_sparkle place_stroke remove_confirm requests roads rover storage"),
    "scripts/features/build_picking/*.gd": (
        "blueprint build_menu building cables charter creative depots drill_deposit_label first_minutes gamepad gear key_rebinding "
        "machine_queue pause place_stroke requests roads rover section_stream shared_icons storage tutorial"),
    "scripts/features/build_removal/*.gd": (
        "beacon_panel build_menu building building_panel burner_panel creative daily_tasks depots drill_panel garden_panel geothermal goals "
        "habitat_panel hub_panel hud letters machine_queue machine_sparkle remove_confirm requests roads storage"),
    "scripts/features/build_undo/*.gd": (
        "blueprint build_menu building building_paint cables charter coop creative depots drill_deposit_label first_minutes gamepad "
        "geothermal goals machine_queue machine_sparkle place_stroke remove_confirm requests roads rover storage tutorial"),
    "scripts/features/building_paint/*.gd": (
        "alerts build_menu building building_paint coop first_minutes gamepad goal_marker hud pause paused_world requests tutorial"),
    "scripts/features/cable_laying/*.gd": (
        "blueprint build_menu building building_stream cables charter creative drill_deposit_label drone_restock first_minutes gamepad "
        "hud machine_queue pause photo_mode place_stroke power remove_confirm requests roads rover storage tutorial"),
    "scripts/features/ore_picker/*.gd": "gamepad hud requests scanner",
    "scripts/features/layout_copy/*.gd": "blueprint build_menu building cables depots mining_feel place_stroke roads",
    "scripts/features/tuning/*_panel.gd": "tuning",
    "scripts/buildings/battery.gd": (
        "alerts build_menu building building_stream cables first_minutes hud models mover_stream palms place_stroke "
        "power save scenery script_errors spire validation weather"),
    "scripts/buildings/beacon.gd": "beacon_panel building_paint hud labels power prediction save script_errors worldgen",
    "scripts/buildings/bonfire.gd": "power save script_errors settlers sit worldgen",
    "scripts/buildings/bulletin_board.gd": "daily_tasks requests",
    "scripts/buildings/burner_gen.gd": (
        "blueprint building building_stream burner_panel hud mover_stream palms place_stroke power requests save scenery "
        "script_errors storage validation"),
    "scripts/buildings/cable.gd": "blueprint building_paint building_stream cables power save script_errors",
    "scripts/buildings/depot.gd": "alerts depots models mover_stream power save script_errors",
    "scripts/buildings/drone.gd": (
        "building building_stream cables colony dead_ends depots drone_restock drone_rotors drones first_minutes "
        "goals machine_queue mirror mover_stream palms paused_world photo_mode place_stroke power save scenery "
        "script_errors sim spire validation"),
    "scripts/buildings/drone_hub.gd": (
        "building building_stream cables colony daily_tasks dead_ends depots drone_restock drone_rotors drones "
        "first_minutes goals hub_panel machine_queue mirror models mover_stream palms paused_world photo_mode place_stroke "
        "power requests save scenery script_errors settlers sim spire validation"),
    "scripts/buildings/fabricator.gd": "building building_stream gear mover_stream place_stroke rover scanner",
    "scripts/buildings/garden_plot.gd": "building_panel creative garden garden_panel hud models perks power save script_errors",
    "scripts/buildings/geothermal_tap.gd": "geothermal models power save script_errors",
    "scripts/buildings/grow_dome.gd": "building mover_stream rain_fog settlers spire",
    "scripts/buildings/mailbox.gd": "letters pause requests",
    "scripts/buildings/power_pole.gd": (
        "audio blueprint building_stream cables hud models place_stroke power prediction wind_turbine"),
    "scripts/buildings/refinery.gd": "barks build_menu building drone_restock lod_switch mover_stream output_icons",
    "scripts/buildings/road.gd": (
        "building depots gamepad mining_feel mover_stream power requests roads rover save script_errors world_events "
        "worldgen"),
    "scripts/buildings/rover.gd": "four_players power rover save script_errors",
    "scripts/buildings/rover_model.gd": (
        "building colony four_players models paused_world power rover scenery script_errors settlers"),
    "scripts/buildings/shore_pump.gd": (
        "build_menu building building_stream mover_stream power rain_fog save script_errors"),
    "scripts/buildings/sign_post.gd": "labels power requests save script_errors worldgen",
    "scripts/buildings/silo.gd": (
        "build_menu building building_stream drone_restock drones labels machine_queue models mover_stream palms "
        "pause place_stroke power requests save scenery script_errors settlers shared_icons storage validation"),
    "scripts/buildings/trade_pad.gd": "four_players trade trade_items",
    "scripts/buildings/truck.gd": "depots mover_stream script_errors",
    "scripts/buildings/vein_extractor.gd": "audio blueprint building drill power save script_errors",
    "scripts/buildings/wind_turbine.gd": (
        "building_paint building_stream first_minutes mover_stream paused_world power save script_errors sleep "
        "wind_turbine worldgen"),
    "scripts/cinematic/*.gd": "intro sky tutorial",
    "scripts/core/alerts.gd": (
        "alerts audio build_menu building building_stream colony coop depots drone_restock first_minutes hud menus "
        "mirror mover_stream paused_world place_stroke requests roads section_stream sim sleep world_events"),
    "scripts/core/auto_quality.gd": "graphics_presets",
    "scripts/core/blueprint.gd": "blueprint depots geothermal roads",
    "scripts/core/colony_identity.gd": (
        "colony_identity coop gamepad labels menus pause paused_world perks requests sleep tips tutorial"),
    "scripts/core/control_hints.gd": "key_rebinding menus tutorial",
    "scripts/core/crops.gd": "forage garden garden_panel models perks seasons",
    "scripts/core/daily_tasks.gd": "daily_tasks mirror net_session requests save section_stream",
    "scripts/core/festivals.gd": (
        "building_stream colony four_players garden mood mover_stream net_session paused_world requests settlers "
        "sleep"),
    "scripts/core/game_version.gd": "lan_beacon net_session pause save",
    "scripts/core/gear.gd": "blueprint buddy build_menu gear hud inventory place_stroke requests roads script_errors",
    "scripts/core/hardware_tier.gd": "graphics_presets",
    "scripts/core/letters.gd": (
        "fishing gamepad goals key_rebinding letters medals pause requests save section_stream trade trade_items"),
    "scripts/core/sky_events.gd": "meteor sky_drops spire weather world_events",
    "scripts/core/stats.gd": (
        "blueprint building cables colony crystals drill drone_restock first_minutes gear goals machine_queue "
        "machine_sparkle mirror mover_stream scanner script_errors section_stream sim sleep spire stats"),
    "scripts/core/stories.gd": "gear script_errors",
    "scripts/core/tips.gd": (
        "audio colony_identity coop creative gamepad hud labels menus mood pause paused_world requests settlers sleep "
        "tips tutorial"),
    "scripts/core/trade.gd": (
        "building colony drone_restock drone_rotors drones first_minutes four_players mover_stream paused_world "
        "place_stroke power save script_errors sim spire trade trade_items"),
    "scripts/core/tutorial.gd": "tutorial",
    "scripts/net/prediction.gd": (
        "building_stream four_players lan_beacon mover_stream net_session pause photo_mode prediction requests "
        "section_stream sky_drops world_events"),
    "scripts/npc/barks.gd": "barks building_stream colony four_players mirror mover_stream requests roads sit",
    "scripts/npc/buddy_bot.gd": "buddy mover_stream net_session section_stream storage",
    "scripts/npc/jobs.gd": (
        "building_stream colony four_players garden mover_stream net_session paused_world requests settlers sleep"),
    "scripts/player/beacon_travel.gd": "beacon_panel buddy hud labels prediction",
    "scripts/player/click_walk.gd": "building mining_feel",
    "scripts/player/colonist_sprite.gd": "menus",
    "scripts/player/fishing.gd": "fishing hud paused_world",
    "scripts/player/rover_drive.gd": "coop four_players net_session requests rover script_errors sleep world_events",
    "scripts/player/scanner.gd": "creative perks requests scanner section_stream",
    "scripts/player/screens/log_screen.gd": (
        "camera creative daily_tasks fishing gamepad goals hud key_rebinding letters medals requests settlers trade"),
    "scripts/player/screens/machine_screen.gd": "building building_panel hud machine_queue requests",
    "scripts/player/screens/mailbox_screen.gd": "letters requests",
    "scripts/player/screens/trade_screen.gd": "four_players trade trade_items",
    "scripts/ui/alert_strip.gd": (
        "alerts audio build_menu building building_stream colony coop drone_restock first_minutes hud minimap mirror "
        "mover_stream paused_world pinned_recipes place_stroke requests roads section_stream sim sleep world_events"),
    "scripts/ui/beacon_fade.gd": "hud",
    "scripts/ui/build_menu.gd": (
        "alerts build_menu building building_paint coop creative drill_deposit_label drone_restock first_minutes "
        "gamepad goal_marker hud pause paused_world requests shared_icons tutorial wishes"),
    "scripts/ui/catch_card.gd": (
        "blueprint build_menu building coop creative event_dialog fishing four_players gamepad hud intro labels pause "
        "prediction remove_confirm requests settlers sit sleep storage tutorial"),
    "scripts/ui/colony_log.gd": (
        "creative daily_tasks fishing gamepad goals key_rebinding letters medals settlers trade"),
    "scripts/ui/deposit_list.gd": "building_stream hud meteor net_session settlers sky_drops spire world_events",
    "scripts/ui/dev/*.gd": (
        "building_stream dev_chat four_players mover_stream net_session pause photo_mode prediction requests "
        "script_errors section_stream sky_drops world_events"),
    "scripts/ui/fishing_hud.gd": "fishing",
    "scripts/ui/help_panel.gd": "fishing hud labels settlers",
    "scripts/ui/keypad.gd": "labels",
    "scripts/ui/mailbox_dialog.gd": "letters requests",
    "scripts/ui/menu/*.gd": (
        "audio colony_identity coop dev_chat gamepad graphics_presets hud intro key_rebinding labels mining_feel mood "
        "pause paused_world perks remove_confirm requests settlers sleep tips tutorial"),
    "scripts/ui/minimap.gd": "build_menu forestry gear geothermal hud medals minimap net_session poi sky_drops storage world_events",
    "scripts/ui/pinned_recipes_panel.gd": "hud pinned_recipes",
    "scripts/ui/quick_hotbar.gd": (
        "blueprint build_menu building cables creative depots drill_deposit_label first_minutes gamepad gear hud "
        "pause place_stroke requests roads rover script_errors section_stream shared_icons tutorial"),
    "scripts/ui/recipe_book.gd": "dialog_style hud labels pinned_recipes recipe_book",
    "scripts/ui/remove_dialog.gd": "remove_confirm",
    "scripts/ui/reward_marker.gd": "daily_tasks letters requests",
    "scripts/ui/scanner_hud.gd": "perks scanner",
    "scripts/ui/settler_card.gd": (
        "alerts blueprint build_menu building coop creative event_dialog first_minutes fishing four_players gamepad "
        "hud intro labels mood pause paused_world prediction remove_confirm requests settlers sit sleep storage "
        "tutorial wishes"),
    "scripts/ui/sleep_fade.gd": "sleep",
    "scripts/ui/stats_panel.gd": (
        "blueprint build_menu building coop creative fishing four_players gamepad hud intro labels minimap pause "
        "prediction recipe_book remove_confirm requests section_stream settlers sit sleep stats storage tutorial"),
    "scripts/ui/tag_layout.gd": (
        "alerts barks blueprint build_menu building_paint cables coop drill_deposit_label first_minutes gamepad hud "
        "labels pause paused_world photo_mode place_stroke remove_confirm requests roads scenery tutorial"),
    "scripts/ui/tip_views.gd": (
        "audio colony_identity coop gamepad hud labels mood pause paused_world requests settlers sleep tips tutorial"),
    "scripts/ui/status_block.gd": (
        "alerts building building_stream cables daily_tasks hud minimap mover_stream palms place_stroke power "
        "rain_fog save scenery script_errors seasons settlers stats trade validation weather world_events"),
    "scripts/ui/trade_dialog.gd": "dialog_style four_players trade trade_items",
    "scripts/ui/tutorial_card.gd": "fishing tutorial",
    "scripts/ui/tutorial_panel.gd": "coop pause tips tutorial",
    "scripts/ui/vent_journal.gd": "geothermal",
    "scripts/ui/work_panel.gd": "menus requests settlers",
    "scripts/ui/world_map.gd": "dev_chat dialog_style gamepad hud labels minimap pause photo_mode storage worldgen",
    "scripts/world/build_ghost.gd": (
        "blueprint build_menu building cables drill_deposit_label first_minutes gamepad pause photo_mode place_stroke "
        "power remove_confirm requests roads shared_icons storage tutorial"),
    "scripts/world/cable_route.gd": "building_stream cables gamepad power",
    "scripts/world/cable_view.gd": (
        "blueprint building_paint building_stream cables hud power prediction save script_errors wind_turbine"),
    "scripts/world/colony_yard.gd": "depots intro menus mover_stream roads rover scenery script_errors tutorial",
    "scripts/world/drone_range_view.gd": "blueprint drone_restock drones hud lod_switch photo_mode",
    "scripts/world/fauna_view.gd": "fauna",
    "scripts/world/finds_view.gd": "finds",
    "scripts/world/footprint_view.gd": (
        "building building_stream colony first_minutes footprints forestry four_players gamepad gear labels "
        "mining_feel mover_stream pause paused_world prediction requests roads rover script_errors sky_drops tutorial"),
    "scripts/world/forage.gd": (
        "forage mining_feel mover_stream net_session requests roads save storage world_events world_reuse worldgen"),
    "scripts/world/forage_view.gd": "forage",
    "scripts/world/forestry_view.gd": "forestry net_session palms remove_confirm world_events",
    "scripts/world/ground_noise.gd": "scenery",
    "scripts/world/juice.gd": "juice mining_feel paused_world shared_icons",
    "scripts/world/lod_rule.gd": (
        "barks build_menu building building_stream drone_restock drones labels lod_switch machine_queue mover_stream "
        "output_icons palms place_stroke power rain_fog requests save scenery script_errors settlers shared_icons "
        "spire storage validation"),
    "scripts/world/machine_sparkle.gd": "machine_sparkle",
    "scripts/world/paste_ghost.gd": "blueprint",
    "scripts/world/pick_swing.gd": (
        "blueprint building building_stream coop fauna fishing forestry four_players gamepad gear mining_feel "
        "mover_stream pause paused_world pick_swing prediction requests roads rover script_errors sit tutorial"),
    "scripts/world/pickup.gd": (
        "buddy depots drones forestry juice mirror net_session paused_world requests save sky_drops weather "
        "world_events"),
    "scripts/world/place_pulse.gd": (
        "blueprint build_menu building cables colony creative depots drill drill_deposit_label drone_restock "
        "first_minutes gamepad machine_queue machine_sparkle paused_world place_stroke requests rover script_errors "
        "storage tutorial"),
    "scripts/world/poi.gd": (
        "mining_feel mover_stream palms poi requests roads save trade_items world_events world_reuse worldgen"),
    "scripts/world/poi_view.gd": "poi",
    "scripts/world/prop_view.gd": "building intro lod_switch menus mining_feel palms scenery tutorial world_reuse",
    "scripts/world/road_view.gd": "depots mover_stream roads rover script_errors",
    "scripts/world/rover_view.gd": "rover",
    "scripts/world/sky_drops.gd": (
        "building_stream four_players meteor mover_stream net_session pause photo_mode prediction requests save "
        "section_stream sky_drops spire world_events"),
    "scripts/world/sky_drops_view.gd": "meteor sky_drops spire",
    "scripts/world/trade_ship_view.gd": "four_players trade",
    "scripts/world/truck_view.gd": "depots mover_stream script_errors",
    "scripts/world/vein_sparkle.gd": "menus mining_feel",
    "scripts/world/vent_view.gd": "geothermal models",
    "scripts/world/vents.gd": "building geothermal power save scenery script_errors vent_sweep world_reuse",
    "scripts/world/weather_fx.gd": "meteor net_session rain_fog settlers sky_drops spire world_events",
    "scripts/world/world_light.gd": "building grades graphics_presets sky weather",
    # The capture tool. These tests load it, some through PerfReport.
    "tests/screenshot.gd": "models palms place_stroke scenery",
    # Test files that test_script_errors.gd runs in a runner of its own. Each also runs its own area.
    "tests/core/test_building.gd": "script_errors",
    "tests/core/test_save.gd": "script_errors",
    "tests/core/test_smoke.gd": "script_errors",
    "tests/features/test_depots.gd": "script_errors",
    "tests/features/test_four_players.gd": "script_errors",
    "tests/features/test_gear.gd": "script_errors",
    "tests/features/test_rover.gd": "script_errors",
    # Documents that a test reads.
    "README.md": "gamepad",
    "docs/art-direction/intro-cinematic.md": "audio",
    "docs/art-direction/settler-animations.md": "models",
    "docs/audio-credits.md": "audio",
    "tools/audio/make_sounds.py": "audio",
}
# Scripts that run everything: what reaches them is too long for one job, or most of the game is built on them.
# pause_menu, goal_tracker, stopgap_views, terrain_view and meadow_scatter were tried for an entry (#1025): their setup
# and per-frame code runs in every area that boots the game, far over one job. See docs/evidence/1025/.
SHARED_SCRIPTS = (
    "scripts/buildings/building.gd",
    "scripts/buildings/crash_pod.gd",
    "scripts/buildings/signal_spire.gd",
    "scripts/buildings/spire_model.gd",
    "scripts/buildings/crate.gd",
    "scripts/buildings/decor.gd",
    "scripts/buildings/drill.gd",
    "scripts/buildings/habitat.gd",
    "scripts/buildings/hot_spring.gd",
    "scripts/buildings/machine.gd",
    "scripts/buildings/smelter.gd",
    "scripts/buildings/solar.gd",
    "scripts/core/boot_clock.gd",
    "scripts/core/buildings.gd",
    "scripts/core/characters.gd",
    "scripts/core/declared_scripts.gd",
    "scripts/core/game_clock.gd",
    "scripts/core/game_rules.gd",
    "scripts/core/game_session.gd",
    "scripts/core/game_settings.gd",
    "scripts/core/goal_tracker.gd",
    "scripts/core/goals.gd",
    "scripts/core/input_setup.gd",
    "scripts/core/inventory.gd",
    "scripts/core/items.gd",
    "scripts/core/medals.gd",
    "scripts/core/milestones.gd",
    "scripts/core/model_loader.gd",
    "scripts/core/night_sleep.gd",
    "scripts/core/recipes.gd",
    "scripts/core/save_system.gd",
    "scripts/core/seasons.gd",
    "scripts/core/weather.gd",
    "scripts/core/window_icon.gd",
    "scripts/features/tuning/tuning.gd",
    "scripts/main.gd",
    "scripts/net/building_stream.gd",
    "scripts/net/lan_beacon.gd",
    "scripts/net/mover_stream.gd",
    "scripts/net/net_session.gd",
    "scripts/net/net_transport.gd",
    "scripts/net/presence.gd",
    "scripts/net/requests.gd",
    "scripts/net/section_stream.gd",
    "scripts/net/snapshot_shape.gd",
    "scripts/net/world_events.gd",
    "scripts/npc/colony.gd",
    "scripts/npc/mood.gd",
    "scripts/npc/settler.gd",
    "scripts/npc/settler_traits.gd",
    "scripts/npc/wishes.gd",
    "scripts/player/camera_rig.gd",
    "scripts/player/coop.gd",
    "scripts/player/player.gd",
    "scripts/player/player_input.gd",
    "scripts/ui/coop_overlay.gd",
    "scripts/ui/creative_panel.gd",
    "scripts/ui/dawn_card.gd",
    "scripts/ui/event_dialog.gd",
    "scripts/ui/fps_counter.gd",
    "scripts/ui/goal_overlay.gd",
    "scripts/ui/hud.gd",
    "scripts/ui/inventory_bar.gd",
    "scripts/ui/model_icons.gd",
    "scripts/ui/name_dialog.gd",
    "scripts/ui/pause_menu.gd",
    "scripts/ui/photo_mode.gd",
    "scripts/ui/settler_bubbles.gd",
    "scripts/ui/status_lamps.gd",
    "scripts/ui/ui_space.gd",
    "scripts/world/big_water.gd",
    "scripts/world/building_view.gd",
    "scripts/world/colony_banner.gd",
    "scripts/world/drone_view.gd",
    "scripts/world/fauna.gd",
    "scripts/world/finds.gd",
    "scripts/world/forestry.gd",
    "scripts/world/frame_budget.gd",
    "scripts/world/haul_routes.gd",
    "scripts/world/logistics.gd",
    "scripts/world/meadow_detail.gd",
    "scripts/world/meadow_scatter.gd",
    "scripts/world/milestone_decor.gd",
    "scripts/world/palm_framing.gd",
    "scripts/world/power_grid.gd",
    "scripts/world/shore_scatter.gd",
    "scripts/world/space.gd",
    "scripts/world/steam.gd",
    "scripts/world/stopgap_views.gd",
    "scripts/world/terrain_view.gd",
    "scripts/world/world.gd",
    "scripts/world/world_gen.gd",
    "scripts/world/world_reuse.gd",
)
# The scripts that add the seed sweeps (tests/sweeps/) to a full run: every script that Godot has loaded once the sweeps have run on
# their own. It is most of the game, because the generator names World and the autoloads name the rest. The sweep_scripts
# area prints the scripts that are missing here. An entry too many only costs time, so when in doubt, add the file.
SWEEP_SCRIPTS = (
    "scripts/audio/footsteps.gd",
    "scripts/audio/menu_music.gd",
    "scripts/audio/music.gd",
    "scripts/audio/scanner_ping.gd",
    "scripts/audio/sfx.gd",
    "scripts/buildings/beacon.gd",
    "scripts/buildings/building.gd",
    "scripts/buildings/burner_gen.gd",
    "scripts/buildings/cable.gd",
    "scripts/buildings/crate.gd",
    "scripts/buildings/decor.gd",
    "scripts/buildings/depot.gd",
    "scripts/buildings/drill.gd",
    "scripts/buildings/drone.gd",
    "scripts/buildings/drone_hub.gd",
    "scripts/buildings/garden_plot.gd",
    "scripts/buildings/geothermal_tap.gd",
    "scripts/buildings/habitat.gd",
    "scripts/buildings/hot_spring.gd",
    "scripts/buildings/machine.gd",
    "scripts/buildings/mailbox.gd",
    "scripts/buildings/road.gd",
    "scripts/buildings/rover.gd",
    "scripts/buildings/rover_model.gd",
    "scripts/buildings/shore_pump.gd",
    "scripts/buildings/sign_post.gd",
    "scripts/buildings/signal_spire.gd",
    "scripts/buildings/smelter.gd",
    "scripts/buildings/spire_model.gd",
    "scripts/buildings/trade_pad.gd",
    "scripts/buildings/truck.gd",
    "scripts/buildings/vein_extractor.gd",
    "scripts/core/alerts.gd",
    "scripts/core/blueprint.gd",
    "scripts/core/boot_clock.gd",
    "scripts/core/buildings.gd",
    "scripts/core/characters.gd",
    "scripts/core/colony_identity.gd",
    "scripts/core/control_hints.gd",
    "scripts/core/crops.gd",
    "scripts/core/daily_tasks.gd",
    "scripts/core/declared_scripts.gd",
    "scripts/core/festivals.gd",
    "scripts/core/game_clock.gd",
    "scripts/core/game_rules.gd",
    "scripts/core/game_session.gd",
    "scripts/core/game_settings.gd",
    "scripts/core/game_version.gd",
    "scripts/core/gear.gd",
    "scripts/core/goal_tracker.gd",
    "scripts/core/goals.gd",
    "scripts/core/hardware_tier.gd",
    "scripts/core/input_setup.gd",
    "scripts/core/inventory.gd",
    "scripts/core/items.gd",
    "scripts/core/letters.gd",
    "scripts/core/medals.gd",
    "scripts/core/milestones.gd",
    "scripts/core/model_loader.gd",
    "scripts/core/night_sleep.gd",
    "scripts/core/recipes.gd",
    "scripts/core/save_system.gd",
    "scripts/core/seasons.gd",
    "scripts/core/sky_events.gd",
    "scripts/core/stats.gd",
    "scripts/core/stories.gd",
    "scripts/core/tips.gd",
    "scripts/core/trade.gd",
    "scripts/core/tutorial.gd",
    "scripts/core/weather.gd",
    "scripts/core/window_icon.gd",
    "scripts/features/build_ghost/build_placing.gd",
    "scripts/features/build_payment/build_payment.gd",
    "scripts/features/build_picking/build_picking.gd",
    "scripts/features/build_removal/build_removal.gd",
    "scripts/features/build_undo/build_undo.gd",
    "scripts/features/building_paint/building_paint.gd",
    "scripts/features/cable_laying/cable_glow.gd",
    "scripts/features/cable_laying/cable_laying.gd",
    "scripts/features/goal_marker/goal_marker.gd",
    "scripts/features/building_panel/beacon_page.gd",
    "scripts/features/building_panel/beacon_screen.gd",
    "scripts/features/building_panel/buddy_page.gd",
    "scripts/features/building_panel/buddy_screen.gd",
    "scripts/features/building_panel/building_page.gd",
    "scripts/features/building_panel/building_panel.gd",
    "scripts/features/building_panel/building_screen.gd",
    "scripts/features/building_panel/burner_page.gd",
    "scripts/features/building_panel/burner_screen.gd",
    "scripts/features/building_panel/crop_card.gd",
    "scripts/features/building_panel/drill_page.gd",
    "scripts/features/building_panel/drill_screen.gd",
    "scripts/features/building_panel/flow_arrow.gd",
    "scripts/features/building_panel/garden_page.gd",
    "scripts/features/building_panel/garden_screen.gd",
    "scripts/features/building_panel/habitat_page.gd",
    "scripts/features/building_panel/habitat_screen.gd",
    "scripts/features/building_panel/hub_page.gd",
    "scripts/features/building_panel/hub_screen.gd",
    "scripts/features/building_panel/item_tile.gd",
    "scripts/features/building_panel/machine_page.gd",
    "scripts/features/building_panel/machine_tag.gd",
    "scripts/features/building_panel/panel_button.gd",
    "scripts/features/building_panel/panel_choice.gd",
    "scripts/features/building_panel/panel_glyph.gd",
    "scripts/features/building_panel/panel_switch.gd",
    "scripts/features/building_panel/pod_contents.gd",
    "scripts/features/building_panel/recipe_card.gd",
    "scripts/features/building_panel/recipe_chip.gd",
    "scripts/features/building_panel/recipe_page.gd",
    "scripts/features/building_panel/rover_page.gd",
    "scripts/features/building_panel/rover_screen.gd",
    "scripts/features/building_panel/storage_page.gd",
    "scripts/features/building_panel/storage_screen.gd",
    "scripts/features/building_panel/upgrade_block.gd",
    "scripts/features/charter/charter.gd",
    "scripts/features/charter/charter_dialog.gd",
    "scripts/features/layout_copy/layout_copy.gd",
    "scripts/features/ore_picker/ore_screen.gd",
    "scripts/features/survey_map/survey_map.gd",
    "scripts/features/tuning/tuning.gd",
    "scripts/features/tuning/tuning_panel.gd",
    "scripts/net/building_stream.gd",
    "scripts/net/lan_beacon.gd",
    "scripts/net/mover_stream.gd",
    "scripts/net/net_session.gd",
    "scripts/net/net_transport.gd",
    "scripts/net/prediction.gd",
    "scripts/net/presence.gd",
    "scripts/net/requests.gd",
    "scripts/net/section_stream.gd",
    "scripts/net/snapshot_shape.gd",
    "scripts/net/world_events.gd",
    "scripts/npc/barks.gd",
    "scripts/npc/buddy_bot.gd",
    "scripts/npc/colony.gd",
    "scripts/npc/jobs.gd",
    "scripts/npc/mood.gd",
    "scripts/npc/settler.gd",
    "scripts/npc/settler_traits.gd",
    "scripts/npc/wishes.gd",
    "scripts/player/beacon_travel.gd",
    "scripts/player/camera_rig.gd",
    "scripts/player/click_walk.gd",
    "scripts/player/coop.gd",
    "scripts/player/fishing.gd",
    "scripts/player/player.gd",
    "scripts/player/player_input.gd",
    "scripts/player/rover_drive.gd",
    "scripts/player/scanner.gd",
    "scripts/player/screens/log_screen.gd",
    "scripts/player/screens/machine_screen.gd",
    "scripts/player/screens/mailbox_screen.gd",
    "scripts/player/screens/trade_screen.gd",
    "scripts/ui/alert_strip.gd",
    "scripts/ui/build_menu.gd",
    "scripts/ui/colony_log.gd",
    "scripts/ui/coop_overlay.gd",
    "scripts/ui/dawn_card.gd",
    "scripts/ui/deposit_list.gd",
    "scripts/ui/dev/dev_chat.gd",
    "scripts/ui/dev/dev_chat_bridge.gd",
    "scripts/ui/dev/dev_chat_context.gd",
    "scripts/ui/event_dialog.gd",
    "scripts/ui/fps_counter.gd",
    "scripts/ui/goal_overlay.gd",
    "scripts/ui/help_panel.gd",
    "scripts/ui/inventory_bar.gd",
    "scripts/ui/menu/badge_icon.gd",
    "scripts/ui/menu/colony_art.gd",
    "scripts/ui/menu/colony_flag_view.gd",
    "scripts/ui/menu/controls_tab.gd",
    "scripts/ui/menu/game_logo.gd",
    "scripts/ui/menu/glass_panel.gd",
    "scripts/ui/menu/loading_planet.gd",
    "scripts/ui/menu/menu_theme.gd",
    "scripts/ui/menu/neon_button.gd",
    "scripts/ui/menu/save_slot_list.gd",
    "scripts/ui/menu/settings_panel.gd",
    "scripts/ui/menu/slot_card.gd",
    "scripts/ui/menu/transition.gd",
    "scripts/ui/minimap.gd",
    "scripts/ui/model_icons.gd",
    "scripts/ui/pause_menu.gd",
    "scripts/ui/photo_mode.gd",
    "scripts/ui/recipe_book.gd",
    "scripts/ui/reward_marker.gd",
    "scripts/ui/settler_card.gd",
    "scripts/ui/stats_panel.gd",
    "scripts/ui/status_block.gd",
    "scripts/ui/status_lamps.gd",
    "scripts/ui/tag_layout.gd",
    "scripts/ui/tip_views.gd",
    "scripts/ui/tutorial_card.gd",
    "scripts/ui/tutorial_panel.gd",
    "scripts/ui/ui_space.gd",
    "scripts/ui/vent_journal.gd",
    "scripts/ui/world_map.gd",
    "scripts/world/big_water.gd",
    "scripts/world/building_view.gd",
    "scripts/world/cable_route.gd",
    "scripts/world/colony_banner.gd",
    "scripts/world/colony_yard.gd",
    "scripts/world/drone_range_view.gd",
    "scripts/world/fauna.gd",
    "scripts/world/finds.gd",
    "scripts/world/forage.gd",
    "scripts/world/forestry.gd",
    "scripts/world/frame_budget.gd",
    "scripts/world/ground_noise.gd",
    "scripts/world/haul_routes.gd",
    "scripts/world/lod_rule.gd",
    "scripts/world/logistics.gd",
    "scripts/world/machine_sparkle.gd",
    "scripts/world/meadow_detail.gd",
    "scripts/world/meadow_scatter.gd",
    "scripts/world/palm_framing.gd",
    "scripts/world/pickup.gd",
    "scripts/world/place_pulse.gd",
    "scripts/world/poi.gd",
    "scripts/world/power_grid.gd",
    "scripts/world/sky_drops.gd",
    "scripts/world/space.gd",
    "scripts/world/steam.gd",
    "scripts/world/terrain_view.gd",
    "scripts/world/vents.gd",
    "scripts/world/world.gd",
    "scripts/world/world_gen.gd",
    "scripts/world/world_light.gd",
    "scripts/world/world_reuse.gd",
)
# Areas that read every script below a folder. They join the areas of a file that has an entry above.
AREAS_BY_FOLDER = {
    "scripts/": "game_version",  # the asset paths named in code
    "scripts/ui/": "menus",  # the spacing of panels
}
# Files that neither the game nor a test reads. Left out, so they run everything: the test workflow with its Godot setup
# and its two scripts (this one and area_keys.py), tools/blender/ (it makes the models) and Godot scripts under tools/.
# Markdown counts as outside too, unless it has an entry above.
OUTSIDE_THE_GAME = re.compile(
    r"\.claude/.+"
    r"|\.github/(?!actions/|workflows/godot-tests\.yml$).+"
    r"|docs/(?:audit|evidence)/.+"
    r"|tools/(?!(?:affected_areas|area_keys)\.py$)[^/]+\.(?:py|ps1)"
    r"|tools/audio/[^/]+\.py"
    r"|tools/mossfall-tools/.+"
    r"|[^/]+\.cmd"
    r"|.+\.md")
# What the game looks and sounds like. The generator reads none of it.
ASSET = re.compile(r"assets/.+\.(?:glb|ico|import|jpg|ogg|png|svg|wav)|tools/blender/.+|.+\.gdshader")
TEST_FILE = re.compile(r"tests/(?:core|features|art|sweeps)/test_(\w+)\.gd$")
EXTENDS = re.compile(r'^extends "res://(tests/[\w/]+\.gd)"', re.MULTILINE)
LOADS = re.compile(r'(?:\bload\(|\bpreload\(|^extends )\s*"res://(tests/[\w/]+\.gd)"', re.MULTILINE)


def runner_areas(root=ROOT):
    """The area names in the tests/<tier>/ folders, which tests/test_runner.gd runs."""
    files = (file.relative_to(root).as_posix() for file in root.glob("tests/*/test_*.gd"))
    return {match.group(1) for match in map(TEST_FILE.match, files) if match}


def tests_in_the_runner(root=ROOT):
    """The test files that tests/test_runner.gd loads by name, directly or through another file. Every area needs them."""
    loaded = ["tests/test_runner.gd"]
    for path in loaded:
        file = root / path
        text = file.read_text(encoding="utf-8") if file.is_file() else ""  # a deleted file is still named by its user
        loaded.extend(name for name in dict.fromkeys(LOADS.findall(text)) if name not in loaded)
    return {path for path in loaded if TEST_FILE.match(path)}


def seconds(areas, root):
    """How long the runner expects these areas and smoke to take."""
    text = (root / "tests/test_runner.gd").read_text(encoding="utf-8")
    block = re.search(r"const AREA_SECONDS := \{(.*?)\n\}", text, re.DOTALL).group(1)
    known = dict(re.findall(r'"(\w+)": (\d+)', block))
    default = int(re.search(r"DEFAULT_AREA_SECONDS := (\d+)", text).group(1))
    return sum(int(known.get(area, default)) for area in areas | {"smoke"})


class AreaFiles:
    """The test files of one tree, read once and only when a changed file needs them."""

    def __init__(self, root=ROOT):
        self.root = root
        self.areas = runner_areas(root)
        self.in_runner = tests_in_the_runner(root)

    @functools.cached_property
    def _parents(self):
        parents = {}
        for file in self.root.glob("tests/*/test_*.gd"):
            match = EXTENDS.search(file.read_text(encoding="utf-8"))
            if match:
                parents[file.relative_to(self.root).as_posix()] = match.group(1)
        return parents

    def with_heirs(self, path):
        """The test file and every test file that extends it, directly or through another."""
        family = [path]
        for parent in family:
            family.extend(child for child, of in self._parents.items() if of == parent)
        return family


def areas_of(path, tests):
    """The areas that cover one file, or None when only the whole suite does. tools/area_keys.py uses it too."""
    path = path.removesuffix(".uid")
    test = TEST_FILE.match(path)
    if test:
        if test.group(1) not in tests.areas or path in tests.in_runner:
            return None
        heirs = {TEST_FILE.match(member).group(1) for member in tests.with_heirs(path)}
        return heirs | set(AREAS_BY_PATH.get(path, "").split())
    found = [areas.split() for pattern, areas in AREAS_BY_PATH.items() if fnmatch.fnmatchcase(path, pattern)]
    if not found:
        return set() if OUTSIDE_THE_GAME.fullmatch(path) else None
    found += [areas.split() for folder, areas in AREAS_BY_FOLDER.items() if path.startswith(folder)]
    return {name for areas in found for name in areas}


def _paths(files):
    return [file.strip() for file in files if file.strip()]


def pick(files, root=ROOT):
    """The runner's area= value for these changed files, "all" or "none"."""
    tests = AreaFiles(root)
    paths = _paths(files)
    if not paths:
        return EVERYTHING  # no list of files is no proof that nothing changed
    picked = set()
    for path in paths:
        areas = areas_of(path, tests)
        if areas is None:
            return EVERYTHING
        picked |= areas
    if not picked:
        return NOTHING
    if seconds(picked, root) > JOB_BUDGET_SECONDS:
        return EVERYTHING
    return ",".join(sorted(picked))


def _cannot_reach_sweeps(path, root):
    path = path.removesuffix(".uid")
    if path.startswith("scripts/"):
        return path not in SWEEP_SCRIPTS
    if TEST_FILE.match(path):
        return not path.startswith("tests/sweeps/") and path not in tests_in_the_runner(root)
    return path in AREAS_BY_PATH or any(kind.fullmatch(path) for kind in (OUTSIDE_THE_GAME, ASSET))


def runs_sweeps(files, root=ROOT):
    """Whether a full run for these changed files includes the sweeps tier. A file of an unknown kind needs it."""
    paths = _paths(files)
    return not paths or not all(_cannot_reach_sweeps(path, root) for path in paths)


def runs_art(files, root=ROOT):
    """Whether a full run for these changed files includes the art tier because of a test file that every area needs.
    Changed assets need that tier too; the workflow checks those itself."""
    art_tests = tests_in_the_runner(root) | {"tests/test_power_cable.py"}
    return not art_tests.isdisjoint(path.removesuffix(".uid") for path in _paths(files))


def changed_files(root=ROOT):
    """Committed, staged, unstaged and new files of this checkout since it left origin/main."""
    def git(*args):
        return subprocess.run(["git", "-C", str(root), *args], check=True, capture_output=True, text=True).stdout

    base = git("merge-base", "origin/main", "HEAD").strip()
    return (git("diff", "--name-only", "--no-renames", base) + git("ls-files", "--others", "--exclude-standard")).splitlines()


def main(argv):
    question = {"--sweeps": runs_sweeps, "--art": runs_art}.get(argv[0]) if argv else None
    if question:
        argv = argv[1:]
    if argv == ["--changed"]:
        files = changed_files()
    else:
        files = argv or sys.stdin.read().splitlines()
    if question:
        print("yes" if question(files) else "no")
    else:
        print(pick(files))


if __name__ == "__main__":
    main(sys.argv[1:])
