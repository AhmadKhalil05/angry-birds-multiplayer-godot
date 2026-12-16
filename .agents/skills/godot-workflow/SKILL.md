---
name: godot-workflow
description: >-
  Use when running, testing, debugging, or verifying the Godot 4.7 (4.6+) project,
  launching demos, verifying/benchmarking local Qwen3 GGUF models with NobodyWho,
  running single-player, campaign, AI, or online match suites,
  or checking packaging, CI, and engine compatibility requirements.
---

# Godot 4.7 / NobodyWho Workflow & Verification

All Python helper scripts live in `tools/` and import `tools/godot_runtime.py`, which requires Godot **4.6+** (`4.7.2` recommended for NobodyWho v13.0.0).

## Selecting the Godot 4.7 Runtime

Pass `--godot /path/to/Godot4.7` or set `GODOT_BIN` if `godot4.7` / `godot` is not on `PATH` (macOS `.app` bundles are also resolved). Non-AI suites (`test_turn_manager.py` skipped/standalone, `test_stage_one.py`, `test_levels.py`, `test_campaign_progress.py`, `test_lobby.py`, `test_online_match.py`) set `AB_AI_DISABLED=1` automatically.

## Running Automated Tests

Run from `angry-birds-multiplayer-godot/`:

- **TurnManager v1 (124 checks, no sockets)**:
  ```bash
  python tools/test_turn_manager.py
  ```
- **Lobby & Navigation offline checks (38 checks, no sockets)**:
  ```bash
  python tools/test_lobby.py --offline
  ```
- **Full two-process ENet lobby test (opens local UDP ports)**:
  ```bash
  python tools/test_lobby.py
  ```
- **Stage-one single-player acceptance (`1280x720` and `960x540`)**:
  ```bash
  python tools/test_stage_one.py
  ```
- **Campaign selection & persistence across restarts (`1280x720` and `960x540`)**:
  ```bash
  python tools/test_campaign_progress.py
  ```
- **Campaign & tower destruction tests (5 levels at `1280x720` and `960x540`)**:
  ```bash
  python tools/test_levels.py
  ```
- **Local AI Companion headless acceptance (`64` checks at `1280x720` and `960x540`, mocked streaming + GGUF loader)**:
  ```bash
  python tools/test_ai.py
  ```
  *(Note: `test_stage_one.py` and `VisualReview.tscn` reference `Settings/VBox` and `Settings/VBox/BackBtn` directly, while `AIManagerTests.gd` checks `Settings/Panel` symmetric padding and 6+ AI voice sound sets.)*
- **Verify GGUF chat template & benchmark / package offline builds**:
  ```bash
  python tools/verify_gguf.py models/Qwen_Qwen3-1.7B-Q4_K_M.gguf --require-chat-template --require-arch qwen3
  python tools/benchmark_local_llm.py
  python tools/package_release.py --platform windows
  ```
- **Online two-process match, replication, cup & recovery tests**:
  ```bash
  python tools/test_online_match.py --output-dir .godot/test-results
  python tools/test_online_match.py --case draw_rematch
  python tools/test_online_match.py --case match --level 3 --capture
  ```

## Interactive Demos & Visual Review

- **Two-window localhost lobby** (`127.0.0.1`, default port `7777`; `--prepare-only` imports assets first):
  ```bash
  python tools/run_lobby.py
  python tools/run_lobby.py --port 7788
  ```
- **Interactive TurnManager room**:
  ```bash
  python tools/run_turn_demo.py
  ```
- **Interactive Coach & two-window demos** (`tools/run_demo.py`, offline NobodyWho):
  ```bash
  python tools/run_demo.py --lobby
  python tools/run_demo.py --model models/Qwen_Qwen3-0.6B-Q4_K_M.gguf --lobby
  python tools/run_demo.py --smoke-test
  ```
- **Visual screenshot capture**: `res://debug/VisualReview.tscn` renders 16 screenshots to `.godot/previews/*.png`; `tools/test_online_match.py --capture` saves match screenshots to `.godot/previews-online/*.png`.

## CI & Clean Import Checks

[`.github/actions/godot-43/action.yml`](../../../.github/actions/godot-43/action.yml) installs pinned Godot 4.7.2, fetches NobodyWho v13.0.0 binaries, checks `config/features=PackedStringArray("4.7",`, and runs clean tests. [`.github/workflows/godot-4.3.yml`](../../../.github/workflows/godot-4.3.yml) runs `compatibility`, `screens`, and `online-screens`. [`.github/workflows/submission.yml`](../../../.github/workflows/submission.yml) downloads `Qwen3-1.7B-Q4_K_M`, verifies its GGUF chat template, builds `Windows Desktop` via `tools/package_release.py`, boots `FortressCup.pck`, and runs `tools/run_demo.py --smoke-test`.

## Asset Utilities

- `tools/build_game_sfx.py` regenerates the 8 procedural placeholder WAVs in `assets/audio/gameplay/`.
- `tools/import_assets.py --archives <dir>` rebuilds Kenney/credit asset imports; keep `assets/characters/{birds,pigs}/*.tres` and `assets/slingshot/*.tres` intact.
