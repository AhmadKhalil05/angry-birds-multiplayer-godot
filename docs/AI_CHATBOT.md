# In-Game AI Companion (`AIManager` + `NobodyWho` + `AIChat`)

## Architecture Overview
The **AI Bird Companion** runs **100% locally on-device** using the **NobodyWho** GDExtension plugin (`llama.cpp` with **Vulkan** GPU offload on Windows/Linux and **Metal** on macOS). No backend proxy, internet access, or API keys are required.

- **Prompt & Guardrails** ([`scripts/ai/CoachPrompts.gd`](../scripts/ai/CoachPrompts.gd)): Defines 5 bird personas (`red`, `blue`, `yellow`, `black`, `white`), game rules/controls, `HIDDEN` online block masking, off-topic refusal rules, and defensive `<think>` tag stripping (`enable_thinking = false`).
- **Live Game Tools** ([`scripts/ai/GameTools.gd`](../scripts/ai/GameTools.gd)): Exposes `get_live_game_state`, `analyze_best_shot`, and `get_available_cards` to `NobodyWhoTool` alongside compact tactical snapshot readouts.
- **Model Loader** ([`scripts/ai/LocalModelLoader.gd`](../scripts/ai/LocalModelLoader.gd)): Resolves `AB_AI_MODEL_PATH` → `user://models/<file>` → platform sidecar copy (`<GameDir>/models/` on Windows, `FortressCup.app/Contents/Resources/models/` on macOS, or dev `models/`). Copies atomically to `.part` on first run and verifies GGUF v2/v3 magic bytes and non-empty `tokenizer.chat_template`. Multi-GB `.gguf` files are **never** placed inside `.pck`.
- **Streaming Manager** ([`autoloads/AIManager.gd`](../autoloads/AIManager.gd)): Streams tokens progressively via `EventBus.ai_response_updated` into [`AIChat.gd`](../scenes/ui/AIChat.gd) and `%ToastCard`, finalizes via `EventBus.ai_response_received`, supports mid-flight `stop_generation()`, board-state caching, per-player budgets, and context isolation.
- **Voice & Mute** ([`scripts/ai/VoiceBridge.gd`](../scripts/ai/VoiceBridge.gd)): 6 built-in sound sets (`Match Bird`, `Crisp & Bright`, `Deep Commander`, `Fast Tactician`, `Calm Mentor`, `Bird Chimes Only`) + OS TTS discovery (`DisplayServer.tts_get_voices()`). `%MuteBtn` stops generation and TTS immediately without pausing the game.

## Supported Models & Laptop Benchmark
Verified GGUFs from `NobodyWho/Qwen_Qwen3-*-GGUF` (Apache 2.0, embedded Qwen3 chat template & tool support):
- **Default**: `Qwen_Qwen3-1.7B-Q4_K_M.gguf` (1.28 GB) — chosen after benchmarking on **i7-1165G7 / Intel Iris Xe / 16 GB RAM**: ~9.9–16.3 tok/s (~3.9–7.4 s short shot reply).
- **Higher Quality**: `Qwen_Qwen3-4B-Q4_K_M.gguf` (2.50 GB) — NobodyWho's general-purpose recommendation with strong native tool calling (`5.2 tok/s`, ~15.7 s on Iris Xe).
- **Ultra-Light Fallback**: `Qwen_Qwen3-0.6B-Q4_K_M.gguf` (0.48 GB) — ~40–46 tok/s (~1.0 s), recommended only when minimum hardware latency/size outweighs persona/guardrail nuance.

## Verification
- GGUF check: `python3 tools/verify_gguf.py models/Qwen_Qwen3-1.7B-Q4_K_M.gguf --require-chat-template --require-arch qwen3`
- Unit acceptance (mocked streaming + loader + prompts + UI): `python3 tools/test_ai.py --godot /path/to/Godot4.7`
- Real on-device smoke test: `python3 tools/run_demo.py --smoke-test --godot /path/to/Godot4.7`
- Real hardware benchmark: `python3 tools/benchmark_local_llm.py --godot /path/to/Godot4.7`

## Board context

Godot selects the most vulnerable visible support and passes its position relative to the remaining fort, the live counts and the hand to Qwen. Direct context is the default for the bundled 1.7B model. Developers can enable native tool registration with `AB_AI_NATIVE_TOOLS=1`. The stream filter keeps tool markup and unfinished JSON out of both the drawer and speech queue.

## Voice timing and recovery

The chat drawer displays each partial update. It queues completed sentences for OS speech, plays a single chime per reply and speaks the unsent suffix on completion. Closing the drawer or muting cancels outstanding work and clears speech. A 90-second local timeout unlocks the input. The Text-to-speech feature requires a system voice. The microphone control is hidden in this build.

The movie writer captures Godot's music and effects buses. The recording tool renders the exact local chat answer on a separate speech track because OS speech bypasses the movie bus.

## Desktop speech check

Run `debug/DesktopSpeechCheck.tscn` with F6 on a computer with a system voice. It first asks the native player to speak “Ready.” directly. After that control succeeds, it plays two short sentences from a streamed reply, checks their start and end events in order and interrupts a third sentence. The check prints `SPEECH PASS` after the interruption. A `SPEECH SKIP` or `SPEECH NO_OUTPUT` means the native service could not play the control. On a Windows runner with zero output devices, `python tools/test_desktop_speech.py` verifies synthesis by checking the length and amplitude of a WAV and reports live playback as untested. The headless tests check the text chunks and cancellation separately.

## Legacy Note
The older `ai_proxy/` HTTP service is no longer used by the game runtime, exports (`export_presets.cfg`), or CI (`submission.yml`).
