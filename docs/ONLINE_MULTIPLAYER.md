# Two-player LAN multiplayer

Extract the desktop ZIP on each computer and open **FortressCup**. Choose **Multiplayer lobby**. Both players should run the same game version.

For a source checkout, follow [the setup instructions](../README.md#source) with Godot **4.7.2**. Import `project.godot` and press F5.

## One computer, two windows

Open the extracted game twice and use `127.0.0.1` as the host address. From source, you can launch a connected pair with this command.

```bash
python3 tools/run_lobby.py --godot /path/to/Godot4.7.2
```

The launcher first imports assets with the selected Godot 4.7.2 runtime, then opens Host and Guest windows connected through localhost. An import failure stops launch and leaves an actionable log rather than opening screens with missing textures/fonts. On Host, keep **Fortress Cup / 8 rounds** or choose **Single round** and a level. Click **I’m ready** in both windows, then **Start match** on Host. The game waits for both worlds to load before accepting a shot.

Each window opens at the same 1280×720 design size as solo play. Enlarge either window for a sharper view of both arenas. The HUD stays in design coordinates while each arena renders at the window’s pixel density.

## Two computers

1. Connect both computers to the same LAN and open the same build.
2. On Host, enter a name, choose a port, and select **Create room**.
3. Copy the address displayed by Host into Guest's address field and use the same port.
4. Guest joins. Host chooses Fortress Cup or Single round and a level. Once both players are ready, Host starts.
5. Allow the game through local firewall prompts if the operating system asks.

This delivery targets LAN ENet play. The default game port is 7777/UDP. Internet matchmaking, NAT traversal and a public dedicated host are separate deployment work.

## Playing

The active portrait follows the selected card through its flight. The other portrait shows the first unused card, retaining the last bird when the hand is empty. The two forts keep identical material placements and physics. In a duel, walls share an enamel finish, sound and fragments. The Coach sees positions and visible cracks without material names or precise wall health.

The screen shows two real forts: Red on the left and Blue on the right, consistently on both computers. Each player attacks an identical copy of the selected level in an isolated physics world. The Blue camera is mirrored, including pointer aiming; canonical shot vectors remain unchanged over the network. The host simulates both worlds and the guest renders both from authoritative snapshots.

Click an unused card or press **1–7** on your turn. The hint above the hand describes the power. Drag the selected bird and release. The dashed path previews Trio's split and Comet's boost. All six abilities activate automatically. Both players receive the same cards in the same order and can spend them in any order.

Pigs and structures award destruction points. The target bar tracks remaining pig health, and the counter shows surviving pigs. Clearing a fort banks 500 points per unused bird and retires those birds; the opponent keeps all remaining attempts. The round ends once each player has cleared their fort or used their budget. Highest score wins; equal scores draw. Results show the included bird bonus.

Each aiming turn has a 60-second host-owned monotonic deadline, independent of rendering/physics slowdown. Loading and flight do not spend aiming time. An expired turn spends the first unused card and drops a bird at the sling with its power disabled. Client clocks are cosmetic predictions corrected by authoritative snapshots.

The active arena receives more screen space. **Duel view** restores equal halves and **Focus** returns to the active-arena layout. These are local presentation controls; canonical positions and physics remain unchanged. Aiming shows actual pull power/angle, and flight trails are cosmetic.

Menu and Coach overlays remain local. They do not pause the other player or grant a turn. A match can return to the lobby without dropping both connections. After results, both players vote to advance the cup or rematch a single round; the starting player then alternates.

An interrupted connection freezes the current round and shows which peer disconnected. Return to the lobby to create or join a fresh match. Campaign stars, unlocks and records remain separate from online play.

## Acceptance checks

```bash
python3 tools/test_online_match.py --godot /path/to/Godot4.7.2
```

The suite checks the protocol at 960×540, 1280×720, 1920×1080 and 2560×1440, then runs real host/guest processes through the actual Lobby and Game scenes. Scenarios cover all eight arenas, a full draw, guest-attributed physical damage, matched scores, settled object poses and health, invalid/duplicate/stale requests, rematch voting, old-match packet rejection, menu/chat behavior, return during flight, abruptly killed host/guest processes, and reconnecting to play a fresh round.

```bash
python3 tools/test_online_match.py --godot /path/to/Godot4.7.2 --case draw_rematch
python3 tools/test_online_match.py --godot /path/to/Godot4.7.2 --case match --level 3
```

A rendering device can capture actual peer screens with `--capture`. Screens are saved under `.godot/previews-online/`; `--output-dir` retains per-peer logs. CI runs the official Godot 4.7.2 engine on a clean checkout and uploads `online-match-logs` and `online-match-screens`.

The automated two-process tests do not replace checking two physical computers and their LAN/firewall configuration.

See [the gameplay/transport contract](ONLINE_MATCH_CONTRACT.md) for ownership, loading and snapshot details.

## Architecture

The network model is a host-client listen server over ENet/UDP. The host is both a player and the authoritative server; there is no separate dedicated match server or matchmaking service. One persistent MatchSession endpoint validates requests and replicates both arena registries. Each fort has its own World2D and SubViewport, so contacts cannot cross between forts even though both use canonical level coordinates. Bodies carry arena-prefixed IDs. Only presentation is mirrored.

Each player's Coach runs locally. The host handles match state, and each computer generates its own hints.

## Fortress Cup

The default lobby format is **Fortress Cup / 8 rounds**. Both players visit Outpost, Twin towers, Citadel, The bridge, Stronghold, Sun steps, Frost ravine and Sky keep in order. Each round rebuilds two identical forts. A shared seed adds zero or one card to the level budget and shuffles the hand. The opening player alternates. Choose **Single round** to keep the selected-level/rematch flow.

Higher destruction points win each round; equal points draw and award neither player a win. After all eight rounds, most round wins take the cup. Cumulative destruction points (including bird bonuses) break equal round wins; equal wins and totals produce a cup draw. All eight rounds are played. There is no speed bonus: the existing 60-second aiming deadline still applies equally to both players.

The HUD shows round number and round wins. Results show cumulative points, an eight-round color-coded ledger and actual play time, with per-round points/time in ledger tooltips. Play time excludes loading and between-round voting. **Next round** requires both players' votes; after round eight it becomes **New cup**, which starts an empty ledger at Outpost. Return to lobby ends the current cup. Disconnect recovery closes it rather than awarding unplayed rounds.

Only the host records completed rounds and chooses the next fort. Each round has a unique match ID; duplicate completion callbacks cannot award an extra win. Reliable configs and snapshots carry validated history, with the current entry required to match the authoritative final scores. Previous-round packets cannot modify the next round or a new cup.
