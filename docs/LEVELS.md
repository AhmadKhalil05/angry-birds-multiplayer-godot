# Physics levels

## Campaign

Choose **Play Solo** and start with Outpost. Clear a fort to unlock the next one. The arrows below the cards move between chapters, even before their levels unlock. The main menu landscape selector previews the scenery. Each level uses its own weather.

The first five forts teach aim and collapse. Starting with Sun steps, each level supplies an ordered flock with automatic powers. Keep an eye on the last Nova, which gets a larger blast in solo play. High crown ends the campaign. Each pig earns 1,000 points, each block earns 100 and each unspent bird earns 500 when you clear a fort.

| No. | Chapter | Fort | Landscape | Pigs | Birds |
|---:|---|---|---|---:|---:|
| 1 | First flight | Outpost | Meadow | 1 | 3 |
| 2 | First flight | Twin towers | Glow grove | 3 | 4 |
| 3 | First flight | Citadel | Dunes | 3 | 5 |
| 4 | First flight | The bridge | Rainfall | 4 | 5 |
| 5 | First flight | Stronghold | Ember hills | 5 | 5 |
| 6 | High passes | Sun steps | Mesa | 7 | 5 |
| 7 | High passes | Frost ravine | Frost | 8 | 6 |
| 8 | High passes | Sky keep | Aurora | 9 | 6 |
| 9 | High passes | Lagoon | Meadow | 8 | 4 |
| 10 | High passes | Bell tower | Glow grove | 7 | 4 |
| 11 | Shifting sands | Needles | Dunes | 8 | 6 |
| 12 | Shifting sands | Aqueduct | Rainfall | 7 | 5 |
| 13 | Shifting sands | Crucible | Ember hills | 8 | 5 |
| 14 | Shifting sands | Sand sail | Mesa | 9 | 5 |
| 15 | Shifting sands | Ice vault | Frost | 9 | 6 |
| 16 | Twilight | Moon gate | Aurora | 8 | 5 |
| 17 | Twilight | Orchard | Meadow | 10 | 5 |
| 18 | Twilight | Nightfall | Glow grove | 9 | 6 |
| 19 | Twilight | Spiral | Dunes | 9 | 6 |
| 20 | Twilight | Breakwater | Rainfall | 9 | 5 |
| 21 | The summit | Foundry | Ember hills | 11 | 6 |
| 22 | The summit | Dusk pass | Mesa | 9 | 5 |
| 23 | The summit | Whiteout | Frost | 11 | 6 |
| 24 | The summit | Starfall | Aurora | 10 | 6 |
| 25 | The summit | High crown | Aurora | 13 | 7 |

`CampaignProgress` saves each cleared scene's best score and best star count independently in `user://campaign.cfg`. A replay can improve either record without lowering the other. Defeat, restart and leaving the game do not erase records. A complete replacement is written to a temporary file before replacing the previous save. Unknown paths and malformed record fields are ignored on load. Settings remain in their own file.

Level cards render scaled previews from the authored scenes, without running their physics. This keeps selection images consistent when a layout is edited. Locked cards are disabled, and the selection controller also validates unlocks before opening Game.

All layouts are normal editable `.tscn` scenes. Block dimensions and material, pig armor and positions, and the level title/bird budget can be adjusted in the inspector. They use the existing project art and gameplay sounds. Each level is mounted inside Game, which supplies the floor at y=624.

## Duel arenas

The first five rounds use the campaign layouts with their own weather. The final three use solid rock shelves and independent foundations that remain after a tower collapses. The lobby also offers all eight as single rounds.

| Round | Terrain | Pigs | Breakable blocks | Cards per side |
|---|---|---:|---:|---:|
| 6 · Sun steps | Rising sandstone terraces in a dust storm | 7 | 24 | 5–6 |
| 7 · Frost ravine | Glacial cliffs, a glass bridge and a lower hideout | 8 | 22 | 6–7 |
| 8 · Sky keep | Three towers and a raised central keep under the aurora | 9 | 40 | 6–7 |

## Damage

`DestructibleBody.gd` reads actual Godot 2D contact impulses and the recent incoming speed. Wood has intermediate durability, glass is fragile, and stone is heavier and more resistant. Damage becomes active on the first launched bird; normal resting loads do not erode a tower. A brief initial settling period prevents spawn adjustments from counting as impacts.

The mover reports a strong contact to both participants, including a pig that was asleep before the collision. Per-body cooldowns prevent the same contact from being charged twice. All collision-driven scene removal is deferred. A body marks itself dead immediately and emits one destruction event, so fading debris cannot award points twice or keep a level alive.

Bird hits, falling blocks, pig falls and leaving the play area can defeat a pig. Cosmetic splinters have no collisions; the surviving full blocks carry the physical chain reaction. Cracked block visuals, impact sounds, splinters and score popups provide feedback without health-bar labels.

Game waits for the bird and moving level bodies before declaring exhausted-birds defeat. Clearing the last pig wins even on the last bird. The shared event names remain compatible with the existing UI and network integration.

## Validation

`python3 tools/test_levels.py --godot /path/to/Godot4.7.2` runs the campaign regression at two window sizes. It verifies material resistance, one destruction event per object, a stable armed tower, a pig at rest, an actual falling-stone hit, wins inside each level's bird budget, saved victory records, next-level unlocks, final completion and replay.

`python3 tools/test_campaign_progress.py --godot /path/to/Godot4.7.2` checks selection bounds, locked-card guards, worse replays, independent score/star improvements, defeat, malformed saved fields and persistence across separate engine processes. Tests and developer probes use temporary campaign files, leaving player records untouched.

`debug/LevelProbe.tscn` is a developer-only calibration runner. It records real shot outcomes and surviving body health/positions; it does not teleport birds or remove obstacles to win. `debug/VisualReview.tscn` renders 36 screenshots, including every level, locked/completed selection and victory/defeat. Calibration pulls live in `debug/CampaignShots.gd` and are never used by the playable game.
