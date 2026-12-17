# Gameplay review and polish

> Historical milestone. For the desktop release use [the current setup](../README.md) with Godot 4.7.2. See [the 25 forts](LEVELS.md) and [LAN instructions](ONLINE_MULTIPLAYER.md).

Focus: readable aiming, meaningful turns and predictable round completion.

| Finding | Implemented behavior |
|---|---|
| Forts and birds were too small in equal-width views | Active-arena focus uses more width; Duel view restores equal halves. Physics coordinates remain unchanged. |
| A duel ended after a single fort with no lasting standings | Fortress Cup progresses through eight authored forts, records round wins/total points/play time and requires both votes to advance. Single round remains available. |
| Players had to spend birds after clearing a fort | A settled clear banks 500 points per unused bird and retires that player's remaining budget. The opponent retains every attempt. |
| An idle player could hold a round indefinitely | A host-owned 60-second aiming deadline consumes one idle bird. Loading/flight stop the aiming clock. |
| Input and progress were difficult to read | Pull power/angle, flight trails, target counts/health, clear notifications and explicit included bonuses. |
| Online menu implied the shared game had paused | Match menu states that the turn timer continues. Single-player still pauses normally. |
| Rules were only explained outside the game | How to play is accessible from Main Menu and Pause. |
| Missing imports could leave a broken-looking lobby open | Two-window startup imports assets and checks critical scenes/fonts/portraits before launching peers. |

## Verification

The release builds use Godot 4.7.2. Acceptance covers mirrored pointer input, focus/overview geometry, physical damage in isolated forts, one-time bird rewards, equal remaining opportunities, strict snapshot validation, host/client deadline transport, rematch, abrupt peer loss, menus/Coach, campaign progression, saved records and help navigation. Rendered captures include real host/guest games and the How to play screen.

## Release review

The desktop workflow verifies the extension and Qwen weights, inspects each ZIP after extraction, and launches the game on its target OS. The live Linux check waits for both a greeting and a streamed answer in the actual chat drawer. A successful launch alone does not verify an OS speech voice, microphone or graphics driver.

The campaign has 25 playable forts in five chapters. The physics acceptance runner completes each fort with real pulls, checks its bird budget and verifies that stars, points and replay survive scene transitions. A late-level retry uses the normal Replay control and a different set of shots.

The network test starts two independent ENet processes. For a classroom LAN test use two copies from the same build, allow local network access and join the host's local IP. Check the actual speaker volume and available English voices on the presentation machine.
