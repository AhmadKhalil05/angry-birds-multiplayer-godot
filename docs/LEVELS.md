# Physics levels

## Campaign

| Level | Layout | Pigs | Birds |
|---|---|---:|---:|
| 1 · Outpost | A wooden arch around a sheltered pig | 1 | 3 |
| 2 · Twin towers | Glass supports, a wooden tower, and a pig on its roof | 3 | 4 |
| 3 · Citadel | Stone protection, a wooden platform, an upper glass roof and an armored pig | 3 | 5 |

F5 → Play starts Outpost. A win exposes Next level. Replay rebuilds the same level with fresh health, score and birds. The final level displays Campaign cleared; there is no fourth destination. Pigs are worth 1000 points, blocks 100, and unused birds add 500 each.

All layouts are normal editable `.tscn` scenes. Block dimensions and material, pig armor and positions, and the level title/bird budget can be adjusted in the inspector. They use the existing project art and gameplay sounds. Each level is mounted inside Game, which supplies the floor at y=624.

## Damage

`DestructibleBody.gd` reads actual Godot 2D contact impulses and the recent incoming speed. Wood has intermediate durability, glass is fragile, and stone is heavier and more resistant. Damage becomes active on the first launched bird; normal resting loads do not erode a tower. A brief initial settling period prevents spawn adjustments from counting as impacts.

The mover reports a strong contact to both participants, including a pig that was asleep before the collision. Per-body cooldowns prevent the same contact from being charged twice. All collision-driven scene removal is deferred. A body marks itself dead immediately and emits one destruction event, so fading debris cannot award points twice or keep a level alive.

Bird hits, falling blocks, pig falls and leaving the play area can defeat a pig. Cosmetic splinters have no collisions; the surviving full blocks carry the physical chain reaction. Cracked block visuals, impact sounds, splinters and score popups provide feedback without health-bar labels.

Game waits for the bird and moving level bodies before declaring exhausted-birds defeat. Clearing the last pig wins even on the last bird. The shared event names remain compatible with the existing UI and future network integration.

## Validation

`python3 tools/test_levels.py --godot /path/to/Godot4.3` runs the campaign regression at two window sizes. It verifies material resistance, one destruction event per object, a stable armed tower, a pig at rest, an actual falling-stone hit, wins inside each level's bird budget, next-level state, final completion and replay.

`debug/LevelProbe.tscn` is a developer-only calibration runner. It records real shot outcomes and surviving body health/positions; it does not teleport birds or remove obstacles to win. `debug/VisualReview.tscn` renders eleven screenshots, including every level and both victory/defeat.

Only the chatbot/AI-hint delivery remains deferred. These are authored physics levels, with no AI service dependency. Multiplayer physics replication belongs to the next stage.
