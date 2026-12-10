# Two-player LAN multiplayer

Use Godot **4.3** on both computers. Import `project.godot`, press F5, then choose **Multiplayer lobby**.

## One computer, two windows

```bash
python3 tools/run_lobby.py --godot /path/to/Godot4.3
```

The launcher opens Host and Guest windows connected through localhost. Choose a level on Host, click **I’m ready** in both windows, then **Start match** on Host. The game waits for both worlds to load before accepting a shot.

## Two computers

1. Connect both computers to the same LAN and open the same build.
2. On Host, enter a name, choose a port, and select **Create room**.
3. Copy the address displayed by Host into Guest's address field and use the same port.
4. Guest joins. Host chooses a level; both players get ready; Host starts.
5. Allow the game through local firewall prompts if the operating system asks.

This delivery targets LAN ENet play. The default game port is 7777/UDP. Internet matchmaking, NAT traversal and a public dedicated host are separate deployment work.

## Playing

The highlighted player aims and releases; the other player watches the authoritative host world. Both get the chosen level's bird budget. Structures and pigs award their existing destruction points. The match ends when the pigs are cleared or both budgets are empty. Highest score wins; equal scores draw.

Menu and Coach overlays remain local. They do not pause the other player or grant a turn. A match can return to the lobby without dropping both connections. After results, both players must request a rematch; the starting player then alternates.

An interrupted connection freezes the current round and shows which peer disconnected. Return to the lobby to create or join a fresh match. Campaign stars, unlocks and records remain separate from online play.

## Acceptance checks

```bash
python3 tools/test_online_match.py --godot /path/to/Godot4.3
```

The suite checks the protocol at 1280×720 and 960×540, then runs real host/guest processes through the actual Lobby and Game scenes. Scenarios cover all five levels, a full draw, guest-attributed physical damage, matched scores, settled object poses and health, invalid/duplicate/stale requests, rematch voting, old-match packet rejection, menu/chat behavior, return during flight, abruptly killed host/guest processes, and reconnecting to play a fresh round.

```bash
python3 tools/test_online_match.py --godot /path/to/Godot4.3 --case draw_rematch
python3 tools/test_online_match.py --godot /path/to/Godot4.3 --case match --level 3
```

A rendering device can capture actual peer screens with `--capture`. Screens are saved under `.godot/previews-online/`; `--output-dir` retains per-peer logs. CI runs the official Godot 4.3 engine on a clean checkout and uploads `online-match-logs` and `online-match-screens`.

The automated two-process tests do not replace checking two physical computers and their LAN/firewall configuration.

See [the gameplay/transport contract](ONLINE_MATCH_CONTRACT.md) for ownership, loading and snapshot details.
