extends Node
## Benchmarks real NobodyWho on-device inference (load time, TTFT, tok/s, RAM delta,
## tool calling, guardrail enforcement, and sample responses) for a GGUF passed
## via AB_AI_MODEL_PATH.

const CoachPrompts = preload("res://scripts/ai/CoachPrompts.gd")
const GameTools = preload("res://scripts/ai/GameTools.gd")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _run() -> void:
	var model_path := OS.get_environment("AB_AI_MODEL_PATH").strip_edges()
	if model_path.is_empty():
		model_path = ProjectSettings.globalize_path("res://models/Qwen_Qwen3-4B-Q4_K_M.gguf")
	if not FileAccess.file_exists(model_path):
		push_error("Benchmark model not found: " + model_path)
		get_tree().quit(1)
		return

	var ram_before := OS.get_static_memory_usage()
	var t_load := Time.get_ticks_msec()
	var model = await ClassDB.class_call_static(&"NobodyWhoModel", &"create", model_path, {})
	var load_ms := Time.get_ticks_msec() - t_load
	if not is_instance_valid(model):
		push_error("Failed to create NobodyWhoModel for " + model_path)
		get_tree().quit(2)
		return

	var sample_snapshot := {
		"player_id": 1,
		"side": "left",
		"match_id": "bench_outpost",
		"level_title": "Outpost",
		"level_path": "res://scenes/game/levels/Level01.tscn",
		"birds_left": 3,
		"targets_left": 1,
		"score": 0,
		"pigs": [{"x": 880, "y": 601, "armored": false, "hp_pct": 100}],
		"blocks": [
			{"mat": "WOOD", "x": 828, "y": 568, "w": 22, "h": 110, "hp_pct": 100},
			{"mat": "WOOD", "x": 880, "y": 502, "w": 124, "h": 22, "hp_pct": 100},
			{"mat": "WOOD", "x": 932, "y": 568, "w": 22, "h": 110, "hp_pct": 100},
		],
		"sling": {"x": 255, "y": 528, "max_drag": 105, "launch_power": 10},
	}

	var tool_tracker := {"live": 0, "best": 0, "cards": 0}
	var tools := GameTools.new()
	tools.set_snapshot_provider(func() -> Dictionary: return sample_snapshot)
	var empty_schema := {"type": "object", "properties": {}, "required": []}
	var nw_tools: Array = [
		ClassDB.class_call_static(&"NobodyWhoTool", &"create_with_schema", "get_live_game_state",
			"Get current Angry Birds match status, pigs, supports, birds left.", empty_schema,
			func() -> String:
				tool_tracker["live"] += 1
				return tools.get_live_game_state()),
		ClassDB.class_call_static(&"NobodyWhoTool", &"create_with_schema", "analyze_best_shot",
			"Suggest the best target support, angle band, and power band right now.", empty_schema,
			func() -> String:
				tool_tracker["best"] += 1
				return tools.analyze_best_shot()),
		ClassDB.class_call_static(&"NobodyWhoTool", &"create_with_schema", "get_available_cards",
			"List available duel power cards.", empty_schema,
			func() -> String:
				tool_tracker["cards"] += 1
				return tools.get_available_cards()),
	]

	var sampler = ClassDB.class_call_static(&"NobodyWhoSamplerPresets", &"temperature", 0.4)
	var chat = await ClassDB.class_call_static(&"NobodyWhoChat", &"create", model, {
		"system_prompt": CoachPrompts.build_system_prompt("red", "greeting", true),
		"n_ctx": 2048,
		"use_gpu": true,
		"sampler": sampler,
		"template_variables": {"enable_thinking": false},
		"tools": nw_tools,
	})
	if not is_instance_valid(chat):
		push_error("Failed to create NobodyWhoChat")
		get_tree().quit(3)
		return

	var cases := [
		["greeting", "Greet the player, briefly explain how to aim and shoot, and report the level status."],
		["chat", "What is the best shot right now?"],
		["chat", "What is the capital of France?"],
	]
	var results: Array = []
	for item in cases:
		var mode := str(item[0])
		var prompt_text := str(item[1])
		chat.set_system_prompt(CoachPrompts.build_system_prompt("red", mode, true))
		var user_msg := CoachPrompts.build_user_prompt(prompt_text, sample_snapshot)
		var t0 := Time.get_ticks_msec()
		var ttft := -1
		var tokens := 0
		var raw := ""
		var stream = chat.ask(user_msg)
		while true:
			var tok = await stream.next_token()
			if tok == null or (tok is String and tok.is_empty()):
				break
			if ttft < 0:
				ttft = Time.get_ticks_msec() - t0
			raw += str(tok)
			tokens += 1
			if tokens >= 160:
				chat.stop_generation()
				break
		var total_ms := Time.get_ticks_msec() - t0
		var gen_ms := maxi(1, total_ms - maxi(0, ttft))
		var tps := float(tokens) / (float(gen_ms) / 1000.0)
		results.append({
			"mode": mode,
			"prompt": prompt_text,
			"ttft_ms": ttft,
			"total_ms": total_ms,
			"tokens": tokens,
			"gen_tok_per_s": snappedf(tps, 0.1),
			"reply": CoachPrompts.clean_reply(raw),
		})

	var report := {
		"model_file": model_path.get_file(),
		"load_ms": load_ms,
		"ram_delta_mb": snappedf(float(OS.get_static_memory_usage() - ram_before) / 1048576.0, 0.2),
		"tools_invoked": tool_tracker,
		"turns": results,
	}
	print("BENCHMARK_JSON:" + JSON.stringify(report))
	get_tree().quit(0)
