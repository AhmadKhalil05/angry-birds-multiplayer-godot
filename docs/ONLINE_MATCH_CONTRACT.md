# Online match contract

The production transport is `autoloads/MatchSession.gd`. Its persistent `/root/MatchSession` RPC path stays available while peers replace the Lobby and Game scenes. `NetworkManager` continues to own ENet connection and lobby state; Game owns rules and physics.

## Configuration and loading

The host chooses one of the eight allowed duel scenes and creates a config with `match_id`, `level_path`, `player_ids`, `starting_player_id`, `birds_per_player`, `seed`, and `player_names`. The IDs must be the registered host and guest. The level must be in the RoundSeries list. The host adds zero or one bird to the level budget. Both peers independently derive the same ordered hand using a dedicated random generator and the round seed.

Both peers load Game and call `begin_online_match(config) -> Error`. The guest freezes its level bodies and reports ready. The host opens input only after both worlds are ready. A loading timeout closes the round with recoverable feedback.

## Gameplay API

| Method | Authority and purpose |
|---|---|
| `begin_online_match(config: Dictionary) -> Error` | Initialize a fresh host or presentation world |
| `accept_online_shot(sender_id: int, request: Dictionary) -> Error` | Host validates and executes a shot |
| `capture_online_snapshot() -> Dictionary` | Host captures the world; a client receives an empty result |
| `apply_online_snapshot(snapshot: Dictionary) -> Error` | Client validates and applies authoritative state |
| `refresh_online_controls()` | Reconcile local aiming with loading, turn, chat, menu and pending-request state |
| `stop_online_match()` | Freeze gameplay while networking and recovery UI keep running |

The guest can preview an available card while aiming. The host checks the caller, match, turn and slot and includes the equipped slot in its next snapshots. A preview changes no ammunition.

A shot contains `match_id`, `turn_id`, `pull: Vector2` and a zero-based `slot`. The host resolves the type from its deal and rejects spent or out-of-range slots. Legacy requests without a slot use the first available card. A bit per slot preserves both identities when the seventh card repeats a type. The sender comes from the RPC transport, never a claimed player field. Both host and guest use the same validation path. Wrong actors/tokens, duplicates, missing fields, nonfinite vectors, and pulls outside the 8–105 pixel range leave ammunition and gameplay state unchanged.

## Snapshot

The host sends the following state in each complete snapshot.

- `match_id`, strictly increasing `revision`, and the agreed `level_path`.
- `phase`: `AIMING`, `RESOLVING`, or `FINISHED`.
- `current_player_id` and `turn_id`.
- `players`: actual peer ID to `{name, score, birds_left, spent, fortress, pigs_left, cleared, bird_bonus}`. The number of unused slots must equal the remaining bird count.
- `effect` carries the current activation token, power, owner, position, chain points and two optional shard positions. A replay of the same activation updates positions without replaying the effect. Only the host creates physical shards.
- `bodies`: stable ID, kind, world position, rotation, linear/angular motion, health, alive state, and ownership.

A dead body's tombstone needs only ID, alive=false and zero health. The active bird uses `active_bird`; the turn token distinguishes consecutive birds. Client puppets show destruction effects without emitting authoritative scoring events.

The host sends complete motion snapshots at 20 Hz using unreliable ordered RPCs. Loading, semantic world changes, scores, turn transitions, destruction and final state use reliable delivery. Full packets include tombstones so a dropped motion packet cannot permanently lose an object removal. Clients ignore malformed, duplicate, old-revision and wrong-match packets. Motion is smoothed during flight, with exact poses at settled and finished states.

## Rules and lifecycle

Only the host runs TurnManager and physical damage. Each player gets the same bird budget. Turns advance after bird/world settlement. The highest destruction score wins once pigs are cleared or both players exhaust their birds; equal scores draw. A clear awards 500 points for each unspent card exactly once.

Destruction ownership follows the last bird that actually hit the structure. Changing the active turn or launching a miss does not transfer an existing collapse to the other player.

Both players must request a rematch. The next config uses a new match ID and alternates the starter; scores, health, ammunition, pending requests and readiness are rebuilt. Returning to the room is synchronized and preserves the connections. A disconnect freezes the round and presents recovery UI; a new connection starts a fresh session.

Online Pause and Coach overlays block local aiming while the shared simulation and transport continue. Closing either overlay rechecks the authoritative turn. Online rounds never write campaign progress.

## Duel arenas

Each peer creates Red and Blue arenas in the same fixed order as player_ids. Red stays left and Blue stays right on both screens. Each arena has an isolated World2D; the host simulates both and clients freeze all replicated bodies. Stable body IDs include the arena index. The active bird moves to its owner's arena on each turn. Right-side input is mapped through the mirrored viewport canvas transform, so RPC shot pulls remain canonical. Optional validated fortress/pigs_left player fields drive real damage feedback in the HUD. A match ends once both players have cleared their fort or exhausted their budget.

## Round pacing

The host advances TurnClock only after the loading barrier and only in AIMING. `time_left_ms` and `turn_expired` are validated optional snapshot fields. A timeout is executed through the authoritative launch path with a stationary bird; no client RPC can set deadlines or retire birds. A clear is committed only when the affected physics settle: the game records `cleared`, banks `bird_bonus` once and resolves the turn with the remaining budget retired. The roster and opponent budget remain intact. Both clear/bonus fields replicate with player stats. Focus layout, power readouts and trails never influence scoring or physics.

## Optional cup ledger

Cup configs carry `series: {id, player_ids, round_index, history}`. The fixed eight-level route determines `level_path`; round indices are 1..8. Config history contains exactly `round_index - 1` entries. Live snapshots retain that immutable prefix; terminal snapshots add exactly one entry `{match_id, scores, seconds}` matching the current match and both final player scores. Duplicate match IDs, mismatched participants, invalid scores/times, skipped forts and altered historical prefixes are rejected. Single-round configs omit `series` and reject injected cup snapshots. `seconds` is host-measured play time, not a scoring multiplier.

Rematch votes are scoped to the current match ID. In cup mode two votes advance the round/fort and alternate the starter; after round eight they reset the ledger under a new cup ID. Single-round behavior remains a rematch on the same fort.
