# Gameplay review and polish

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

Godot 4.3 remains the target runtime. Acceptance covers mirrored pointer input, focus/overview geometry, physical damage in isolated forts, one-time bird rewards, equal remaining opportunities, strict snapshot validation, host/client deadline transport, rematch, abrupt peer loss, menus/Coach, campaign progression, saved records and help navigation. Rendered captures include real host/guest games and the How to play screen.

## Remaining release work

- Run a final smoke test on two physical computers, including the team's LAN/firewall setup.
- Deploy/configure the LLM proxy with a server-side provider key and exercise a real provider request. Unit/fallback checks do not establish provider availability. Voice is still a bonus feature.
- Produce and verify desktop exports. The current repository has a Windows preset without an export path, and this environment has no Godot 4.3 export templates installed.
- Public internet rooms require an agreed hosting/NAT traversal or relay approach; the current mode is LAN host-client.
- Tune level difficulty using a few human play sessions, including small-screen readability and slower players. Automated calibrated shots demonstrate solvability rather than difficulty satisfaction.
