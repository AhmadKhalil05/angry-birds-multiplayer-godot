# Stage-one single-player integration

> Historical milestone. For the desktop release use [the current setup](../README.md) with Godot 4.7.2. See [the 25 forts](LEVELS.md) and [LAN instructions](ONLINE_MULTIPLAYER.md).

## Scope

The merged UI and gameplay components run as one game. Block, Pig and five authored physics levels are included. The AI teammate now owns only the chatbot/hints. The former bullseye range remains a debug regression fixture; Play opens campaign selection.

## Changes

- `Game.tscn` now contains ground collision, a level mount, slingshot, bird physics, TurnManager, HUD, Pause and results.
- Each level specifies its bird budget. A valid release spends exactly one bird. A short click or a cancelled drag spends none. A second release cannot fire twice.
- A shot resolves after the bird and affected level bodies settle. Clearing the last target on the last bird wins before the exhausted-birds loss is shown.
- Score and bird counts come from GameState and TurnManager. Runtime dummy keys have been moved to `debug/UIDemo.tscn`.
- One controller owns the round's pause/result state. Pause cancels a held drag; settings remain usable without resuming physics. Old flight callbacks cannot change a restarted round.
- UI controllers share typography, button styling, animation and audio. The single-player HUD no longer displays an unused second-player score. Results distinguish victory and defeat; stars reflect birds used.
- Level selection shows authored layout previews, sequential unlocks and saved records. `CampaignProgress` owns persistent state separately from the per-round `GameState`, so restart and menu transitions cannot erase earned stars or best scores.
- Music survives scene changes. Master, Music and SFX buses apply saved settings at startup. Headless tests select streams but do not start hardware playback.
- The unused `scenes/game/Grid.gd` tower generator was removed. `scripts/Grid.gd` remains the grid helper and is used by the practice layout.
- The original assets and the tested lobby/network/turn-rule implementations are preserved. No online physics synchronization is added in this stage.

## Level contract

The reusable Block and Pig implementations are in `scenes/game/objects/`, with layouts and campaign order in `scenes/game/levels/`. Another level can be mounted by setting `GameState.current_level_path` before opening `Game.tscn`. See [physics levels](LEVELS.md).

| Contract | Behavior |
|---|---|
| Root | A `Node2D` scene, mounted under `World/Level` |
| Coordinates | Logical 1280×720; shared ground surface at y=624 |
| Target count | Implement `get_remaining_targets() -> int`, or put live targets in group `level_target` |
| Destruction | Emit `EventBus.structure_destroyed(kind, points, player_id)` exactly once after a real destruction |
| Cleared level | Emit `EventBus.level_cleared(player_id)` after all targets are gone, or let Game evaluate the target count |
| Settlement | Implement `is_settled() -> bool`, or put moving rigid bodies in group `level_body` |
| Collisions | Birds use layer 2 and collide with layers 1 and 3; ground uses layer 1. Targets use layer 3 (mask bit value 4) |
| Launch attribution | The single-player bird exposes `player_id=1`. A body's optional `receive_hit(speed, player_id)` can receive bird impact speed |

A dead target should be excluded from `get_remaining_targets()` immediately, even if its visual destruction animation has not finished. Block and Pig share contact-based health and one-shot destruction scoring. The new campaign suite exercises all five real layouts and a separate falling-debris case; the bullseye fixture still checks the UI independently.

## Verification

The required runtime is official Godot 4.3. Local 4.7.2 checks are supplementary. The branch workflow imports a fresh checkout before running:

- Lobby/navigation/real ENet transport and independent turn-rule/demo suites.
- Input, physics, HUD, pause/settings, last-bird victory, defeat and restart regression at both window sizes.
- All five authored levels: resting stability, contact damage, legal-shot victories, saved records, next-level unlocks and replay.
- Selection bounds, locked-card guards and save retention across separate engine processes at both window sizes.
- Fifteen software OpenGL captures, including fresh/completed selection, every level and victory/defeat. The capture runner fails if a real shot misses its intended result.

Tests and visual captures use isolated campaign save files. Review the branch's latest Godot 4.3 check and `stage-one-screens` artifact before merging.

## Manual review

Open the project with Godot 4.3 and use F5. Check the menu, a pulled bird's trajectory, an actual hit and score update, Escape during flight, settings from Pause, retry after victory/loss, and Quit to Menu. Confirm the fullscreen switch and audible music/effects on a desktop with audio output. These hardware checks are not replaced by the headless assertions.
