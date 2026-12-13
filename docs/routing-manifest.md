# Routing manifest

Coordinator-only reference: the Agent, Model and Effort for every open ticket. Each issue's own `## Routing` block and labels are authoritative; delegates working one ticket do not need this file. Keep it in sync during backlog re-prioritisation (see [COLLABORATION.md](../COLLABORATION.md#auto-drafting-tickets--backlog-re-prioritisation)).

Every open ticket in `qdderuiter/planet-colony-survivor` has an explicit **Agent**, **Model**, and **Effort** level below (and mirrored in its GitHub `## Routing` section and labels). Active `status:in-progress` claims (`#114`, `#116`, `#121`, `#211`, `#230`, `#232`) keep their current owner.

### Trackers (Shared — try Haiku first, consult Sonnet if needed)

| Issue | Priority | Agent | Provider / Model | Effort | Notes |
| --- | --- | --- | --- | --- | --- |
| #97 | Tracker | Shared | `claudeAgent` / `claude-haiku-5-5` | `medium` | Visual target · meadow colony at 1600×900 *(keep `< 100k`; consult `sonnet @ low` if uncertain)* |
| #183 | Tracker | Shared | `claudeAgent` / `claude-haiku-5-5` | `medium` | Gameplay depth tracker: power, settlers, homes, logistics *(keep `< 100k`; consult `sonnet @ low` if uncertain)* |

### P1 — Do first (feel & everyday quality of life)

| Issue | Pri · Seq | Agent | Provider / Model | Effort | Ticket |
| --- | --- | --- | --- | --- | --- |
| #280 | P1 · 01 | Gemini | `antigravity` / `gemini-4-carbon` | `high` | Light and colour: match the reference's deep greens and soft shade |
| #147 | P1 · 02 | Gemini | `antigravity` / `gemini-4-neon` | `high` | Meadow reads pale and sparse next to the reference |
| #111 | P1 · 03 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | Frame clearings with palms without hiding play |
| #116 | P1 · 04 | Codex | `codex` / `gpt-6.3-astra` | `high` | Renew the colonist model, rig and movement *(needs:mockup)* *(in-progress)* |
| #121 | P1 · 05 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Optimize dense vegetation and machine LODs *(in-progress)* |
| #114 | P1 · 06 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Detail the drone pad and airborne drones *(in-progress)* |
| #281 | P1 · 07 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Rocks: faceted grey, teal and brown boulders like the reference *(needs:mockup)* |
| #282 | P1 · 08 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Building detail pass: solar panels, silo, smelter and battery *(needs:mockup)* |
| #215 | P1 · 09 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | Hook up machine animations: spinning, glowing, steaming |
| #260 | P1 · 10 | Codex | `codex` / `gpt-6.1-terra` | `medium` | Colour grading: warm sunrise, cool dusk, soft lamplight |
| #213 | P1 · 11 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | Status lamps and progress rings above machines |
| #211 | P1 · 12 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | Mining and pickup juice: chunks, pops, floating numbers *(in-progress)* |
| #283 | P1 · 13 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Engine go/no-go: reference comparison and frame-rate report |

### P2 — Core depth, art sets & polish

| Issue | Pri · Seq | Agent | Provider / Model | Effort | Ticket |
| --- | --- | --- | --- | --- | --- |
| #159 | P2 · 28 | Claude | `antigravity` / `claude-sonnet-5-5` | `low` | Quick-build hotbar: remember the last buildings and rebuild with one key |
| #174 | P2 · 39 | Codex | `codex` / `gpt-6.1-terra` | `medium` | Model power poles, cable links and power-status indicators *(needs:mockup)* |
| #177 | P2 · 40 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Model home tiers, furniture and settler variety *(needs:mockup)* |
| #176 | P2 · 41 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Home upgrades: grow the habitat into a bigger, furnished home |
| #178 | P2 · 43 | Claude | `antigravity` / `claude-opus-5-5` | `medium` | Settler jobs and a simple work priority panel |
| #179 | P2 · 44 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Comfort, decor and mood thoughts |
| #186 | P2 · 50 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Deposit richness: purity tiers and drill upgrades |
| #187 | P2 · 51 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Player gear: better mining tool, backpack and boots |
| #188 | P2 · 52 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Garden plots: plant, tend and harvest crops |
| #189 | P2 · 53 | Gemini | `antigravity` / `gemini-4-neon` | `medium` | Minimap and world map with pins and fog of war |
| #190 | P2 · 54 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | New game options: map size, richness, event frequency and sandbox mode |
| #191 | P2 · 55 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | Controls: key rebinding, UI scale and gamepad support |
| #264 | P2 · 71 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Models set A2: buddy bot, bulletin board, fishing gear *(needs:mockup)* |
| #238 | P2 · 72 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Models set A1: wind turbine, hand scanner, waypoint beacon *(needs:mockup)* |
| #216 | P2 · 73 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | Adaptive ambience and music layers |
| #217 | P2 · 74 | Gemini | `antigravity` / `gemini-4-hydrogen` | `medium` | UI and machine sound set |
| #218 | P2 · 75 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Rain, fog and a water cycle |
| #219 | P2 · 76 | Gemini | `antigravity` / `gemini-4-hydrogen` | `low` | Weather forecast chip: the next three days |
| #220 | P2 · 77 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Bulletin board: three small tasks every day |
| #221 | P2 · 78 | Claude | `claudeAgent` / `claude-haiku-5-5` | `medium` | Forage wild plants, berries and herbs |
| #222 | P2 · 79 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Chop trees and plant saplings |
| #223 | P2 · 80 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | Scanner pulse: ping nearby deposits |
| #224 | P2 · 81 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Crafting queue at machines |
| #225 | P2 · 82 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | Recipe book: what makes this, what uses this, pin to HUD |
| #226 | P2 · 83 | Claude | `antigravity` / `claude-sonnet-5-5` | `low` | Inventory quality of life: sort, move stacks, quick-stack |
| #227 | P2 · 84 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | Camera: rotate in steps, smooth zoom and edge pan |
| #228 | P2 · 85 | Gemini | `antigravity` / `gemini-4-hydrogen` | `low` | Auto-pause on important moments and speed hotkeys |
| #229 | P2 · 86 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | Graphics presets and quality settings |
| #230 | P2 · 87 | Claude | `antigravity` / `claude-sonnet-5-5` | `low` | Waypoint beacons: fast travel between your outposts *(in-progress)* |
| #231 | P2 · 88 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | Colonist customization: suit, visor, name and a small hat set |
| #232 | P2 · 89 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Buddy bot: a small companion that follows and carries *(in-progress)* |
| #235 | P2 · 92 | Gemini | `antigravity` / `gemini-4-hydrogen` | `medium` | Settler speech bubbles: small chatter and reactions |
| #239 | P2 · 95 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Models set B1: festival bonfire, lanterns and banner *(needs:mockup)* |
| #290 | P2 · 96 | Codex | `codex` / `gpt-6.1-terra` | `medium` | Model power pole and cable link *(needs:mockup)* |
| #291 | P2 · 97 | Codex | `codex` / `gpt-6.1-terra` | `medium` | Model the unlinked-machine power marker *(needs:mockup)* |
| #292 | P2 · 98 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Model Cottage and Lodge home tiers *(needs:mockup)* |
| #293 | P2 · 99 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Model Lodge furniture and comfort decor props *(needs:mockup)* |
| #294 | P2 · 100 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Model settler variants and portraits *(needs:mockup)* |
| #295 | P2 · 101 | Gemini | `antigravity` / `gemini-4-neon` | `medium` | Fog of war: reveal mask and compact save |
| #296 | P2 · 102 | Gemini | `antigravity` / `gemini-4-neon` | `medium` | Corner minimap with the map texture |
| #297 | P2 · 103 | Gemini | `antigravity` / `gemini-4-neon` | `medium` | Full world map with zoom, legend and pins |
| #298 | P2 · 104 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | Game rules: presets, world options and Creative mode |
| #299 | P2 · 105 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | New game options screen |
| #300 | P2 · 106 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | Controls tab: key rebinding |
| #301 | P2 · 107 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | UI scale, hint text size and colour-blind friendly colours |
| #302 | P2 · 108 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | Gamepad support and controls docs |
| #303 | P2 · 109 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Model the buddy bot *(needs:mockup)* |
| #304 | P2 · 110 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Model the bulletin board *(needs:mockup)* |
| #305 | P2 · 111 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Model fishing rod, float and six fish *(needs:mockup)* |
| #306 | P2 · 112 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Model the wind turbine *(needs:mockup)* |
| #307 | P2 · 113 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Model the waypoint beacon *(needs:mockup)* |
| #308 | P2 · 114 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Model the hand scanner and pulse ring decal *(needs:mockup)* |

### P3 — Extended world, late-game systems & atmosphere

| Issue | Pri · Seq | Agent | Provider / Model | Effort | Ticket |
| --- | --- | --- | --- | --- | --- |
| #123 | P3 · 25 | Codex | `codex` / `gpt-6.3-astra` | `high` | Create the crash-landing intro cinematic |
| #161 | P3 · 30 | Gemini | `antigravity` / `gemini-4-hydrogen` | `low` | Build ghost shows cost and what is missing at the cursor |
| #162 | P3 · 36 | Codex | `codex` / `gpt-6.3-astra` | `high` | Model the mystical wildlife: glimmerstag and six more fantasy animals *(needs:mockup)* |
| #163 | P3 · 37 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Wildlife runtime: spawning, wandering AI and reactions *(blocked on #162)* |
| #181 | P3 · 46 | Claude | `antigravity` / `claude-opus-5-5` | `medium` | Named story characters: arrivals, dialogue and small quest chains |
| #182 | P3 · 47 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Friendship and romance (future, optional) |
| #203 | P3 · 55 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Model roads, rover, haul truck and depot *(needs:mockup)* |
| #192 | P3 · 56 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Cooking: a kitchen and meals that make settlers happy |
| #194 | P3 · 57 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | Sleep in a bed to skip the night (and a gentle day-end summary) |
| #195 | P3 · 58 | Gemini | `antigravity` / `gemini-4-neon` | `high` | Copy a layout: select, copy, paste and pipette |
| #196 | P3 · 59 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Roads: path tiles that make walking and hauling faster |
| #197 | P3 · 60 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Rover: a drivable vehicle for crossing the map |
| #198 | P3 · 61 | Claude | `antigravity` / `claude-opus-5-5` | `medium` | Depots and haul trucks along roads |
| #199 | P3 · 62 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Trade pad: orbital trade ships |
| #200 | P3 · 63 | Claude | `antigravity` / `claude-opus-5-5` | `high` | Local co-op, step one: second player joins and shared camera |
| #201 | P3 · 64 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Points of interest: crashed wrecks, ruins and a small cave |
| #202 | P3 · 65 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | Field journal: species, minerals and befriending wildlife |
| #204 | P3 · 66 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Model garden plots, crops, kitchen and player gear *(needs:mockup)* |
| #266 | P3 · 67 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Model trade pad and orbital trade ship *(needs:mockup)* |
| #267 | P3 · 68 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Model points of interest: wreck, survey station, ruin ring, grotto *(needs:mockup)* |
| #278 | P3 · 90 | Claude | `claudeAgent` / `claude-haiku-5-5` | `medium` | Show section progress while the headless tests run |
| #254 | P3 · 95 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | Rare sky events: comet, eclipse and star rain |
| #265 | P3 · 96 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Models set B2: observatory, geothermal tap, hot spring, signs *(needs:mockup)* |
| #240 | P3 · 97 | Gemini | `antigravity` / `gemini-4-carbon` | `low` | Photo mode |
| #241 | P3 · 98 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Seasons: a gentle year on the planet |
| #242 | P3 · 99 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Geothermal vents and hot springs |
| #243 | P3 · 100 | Claude | `claudeAgent` / `claude-haiku-5-5` | `medium` | Tuning crystals: boost a machine |
| #244 | P3 · 101 | Gemini | `antigravity` / `gemini-4-hydrogen` | `medium` | Building paint: choose a colour for any building |
| #245 | P3 · 102 | Gemini | `antigravity` / `gemini-4-hydrogen` | `low` | Colony name, flag and banner |
| #246 | P3 · 103 | Gemini | `antigravity` / `gemini-4-hydrogen` | `medium` | Medals: small collectable achievements |
| #247 | P3 · 104 | Gemini | `antigravity` / `gemini-4-hydrogen` | `low` | Letters from orbit: a mailbox with daily postcards |
| #248 | P3 · 105 | Claude | `claudeAgent` / `claude-haiku-5-5` | `medium` | Hidden finds: glyph stones, message bottles and buried crystals |
| #249 | P3 · 106 | Gemini | `antigravity` / `gemini-4-hydrogen` | `medium` | Observatory: stargazing and sky lore |
| #250 | P3 · 107 | Claude | `claudeAgent` / `claude-haiku-5-5` | `medium` | Wish board: settlers ask for small things |
| #251 | P3 · 108 | Gemini | `antigravity` / `gemini-4-hydrogen` | `low` | Signs and labels for storage and places |
| #252 | P3 · 109 | Gemini | `antigravity` / `gemini-4-hydrogen` | `medium` | Creative tools: spawn items, jump time, clear weather |
| #253 | P3 · 110 | Gemini | `antigravity` / `gemini-4-hydrogen` | `low` | Tips panel and loading hints |
| #255 | P3 · 112 | Gemini | `antigravity` / `gemini-4-hydrogen` | `medium` | Sit on benches and watch the world |
| #256 | P3 · 113 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | Footprints, dust trails and flattened grass |
| #257 | P3 · 114 | Codex | `codex` / `gpt-6.1-terra` | `medium` | Night sky: two moons, stars and a soft nebula |
| #258 | P3 · 115 | Codex | `codex` / `gpt-6.1-terra` | `medium` | Shoreline life: reeds, lily pads, ripples and small fish shadows *(needs:mockup)* |
| #259 | P3 · 116 | Codex | `codex` / `gpt-6.3-astra` | `high` | Settler animations: sleep, eat, garden, haul, sit, wave |
| #309 | P3 · 117 | Codex | `codex` / `gpt-6.3-astra` | `high` | Intro cinematic: three crash-pod model states |
| #310 | P3 · 118 | Codex | `codex` / `gpt-6.3-astra` | `high` | Intro cinematic: planet and space backdrop |
| #311 | P3 · 119 | Codex | `codex` / `gpt-6.3-astra` | `high` | Intro cinematic: scene, Timeline and space shots 1-4 |
| #312 | P3 · 120 | Codex | `codex` / `gpt-6.3-astra` | `high` | Intro cinematic: reentry, descent and impact shots 5-7 |
| #313 | P3 · 121 | Codex | `codex` / `gpt-6.3-astra` | `high` | Intro cinematic: aftermath shot 8 and climb-out |
| #314 | P3 · 122 | Codex | `codex` / `gpt-6.3-astra` | `high` | Intro cinematic: sound cues and cue sheet |
| #315 | P3 · 123 | Codex | `codex` / `gpt-6.3-astra` | `high` | Intro cinematic: full-sequence review, frame cost and hand-off |
| #316 | P3 · 124 | Codex | `codex` / `gpt-6.3-astra` | `high` | Model the Glimmerstag and fawn *(needs:mockup)* |
| #317 | P3 · 125 | Codex | `codex` / `gpt-6.3-astra` | `high` | Model the Petalhare *(needs:mockup)* |
| #318 | P3 · 126 | Codex | `codex` / `gpt-6.3-astra` | `high` | Model the Mossback *(needs:mockup)* |
| #319 | P3 · 127 | Codex | `codex` / `gpt-6.3-astra` | `high` | Model the Cinderfox *(needs:mockup)* |
| #320 | P3 · 128 | Codex | `codex` / `gpt-6.3-astra` | `high` | Model the Crystalback *(needs:mockup)* |
| #321 | P3 · 129 | Codex | `codex` / `gpt-6.3-astra` | `high` | Model the Mirrorwader *(needs:mockup)* |
| #322 | P3 · 130 | Codex | `codex` / `gpt-6.3-astra` | `high` | Model the Lanternmoth swarm *(needs:mockup)* |
| #323 | P3 · 131 | Codex | `codex` / `gpt-6.3-astra` | `high` | Wildlife set review: contact sheet, costs and hand-off *(needs:mockup)* |
| #324 | P3 · 132 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Model the road tile set *(needs:mockup)* |
| #325 | P3 · 133 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Model the rover and haul truck *(needs:mockup)* |
| #326 | P3 · 134 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Model the depot *(needs:mockup)* |
| #327 | P3 · 135 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Model the garden plot and three crops *(needs:mockup)* |
| #328 | P3 · 136 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Model the kitchen and campfire *(needs:mockup)* |
| #329 | P3 · 137 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Model player gear: backpack, tools and boots *(needs:mockup)* |
| #330 | P3 · 138 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Model the trade pad *(needs:mockup)* |
| #331 | P3 · 139 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Model the orbital trade ship *(needs:mockup)* |
| #332 | P3 · 140 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Model POIs: crashed wreck and survey station *(needs:mockup)* |
| #333 | P3 · 141 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Model POIs: ruin ring and grotto entrance *(needs:mockup)* |
| #334 | P3 · 142 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Model the observatory *(needs:mockup)* |
| #335 | P3 · 143 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Model the geothermal tap and hot spring *(needs:mockup)* |
| #336 | P3 · 144 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Model the sign post and wall label *(needs:mockup)* |
| #337 | P3 · 145 | Codex | `codex` / `gpt-6.1-terra` | `medium` | Shoreline scatter: reeds, lily pads and cattails *(needs:mockup)* |
| #338 | P3 · 146 | Codex | `codex` / `gpt-6.1-terra` | `medium` | Water ripples and fish shadows *(needs:mockup)* |
| #339 | P3 · 147 | Codex | `codex` / `gpt-6.3-astra` | `high` | Settler animations: idles, sit, wave and cheer |
| #340 | P3 · 148 | Codex | `codex` / `gpt-6.3-astra` | `high` | Settler animations: sleep, eat, garden and carry |
| #120 | P3 · 999 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Review the finished meadow against the reference *(final polish gate)* |
