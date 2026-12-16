#!/usr/bin/env python3
"""Benchmark Qwen3 GGUF candidates on-device with NobodyWho + Godot."""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import subprocess
import sys

from godot_runtime import resolve_godot
from verify_gguf import inspect_gguf

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_MODELS = [
    ROOT / "models/Qwen_Qwen3-4B-Q4_K_M.gguf",
    ROOT / "models/Qwen_Qwen3-1.7B-Q4_K_M.gguf",
    ROOT / "models/Qwen_Qwen3-0.6B-Q4_K_M.gguf",
]


def run_benchmark(godot: str, model_path: Path) -> dict:
    info = inspect_gguf(model_path, compute_sha256=False)
    if not (info["has_chat_template"] and info["chat_template_has_roles"]):
        raise SystemExit(f"Model missing chat template: {model_path}")
    env = dict(os.environ, AB_AI_MODEL_PATH=str(model_path.resolve()))
    proc = subprocess.run(
        [godot, "--headless", "--path", str(ROOT), "--max-fps", "60", "res://debug/LocalLLMBenchmark.tscn"],
        env=env,
        capture_output=True,
        text=True,
        timeout=240,
    )
    output = proc.stdout + "\n" + proc.stderr
    for line in output.splitlines():
        if line.startswith("BENCHMARK_JSON:"):
            data = json.loads(line[len("BENCHMARK_JSON:") :])
            data["gguf_size_gb"] = info["size_gb"]
            data["gpu_backend"] = next((l for l in output.splitlines() if "ggml_vulkan:" in l or "ggml_metal" in l), "")
            return data
    raise RuntimeError(f"Benchmark failed for {model_path} (exit {proc.returncode}):\n{output[-2000:]}")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", help="Path to Godot 4.6+/4.7 executable")
    parser.add_argument("--models", nargs="+", type=Path, default=DEFAULT_MODELS)
    args = parser.parse_args()

    godot = resolve_godot(args.godot)
    reports = []
    for m in args.models:
        if not m.is_file():
            print(f"Skipping missing model: {m}")
            continue
        print(f"\n=== Benchmarking {m.name} ===", flush=True)
        rep = run_benchmark(godot, m)
        reports.append(rep)
        print(json.dumps(rep, indent=2))
    print("\n=== SUMMARY ===")
    for r in reports:
        chat_turn = next((t for t in r["turns"] if t["mode"] == "chat"), {})
        print(
            f"{r['model_file']} ({r['gguf_size_gb']} GB): load={r['load_ms']}ms, "
            f"best_shot_total={chat_turn.get('total_ms')}ms, TTFT={chat_turn.get('ttft_ms')}ms, "
            f"speed={chat_turn.get('gen_tok_per_s')} tok/s, tools={r['tools_invoked']}"
        )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
