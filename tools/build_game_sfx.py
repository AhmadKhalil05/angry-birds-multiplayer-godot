#!/usr/bin/env python3
"""Build short, original placeholder game effects; no third-party samples."""
from pathlib import Path
import hashlib
import json
import math
import random
import struct
import wave

ROOT = Path(__file__).resolve().parents[1]
RATE = 22050


def build():
    folder = ROOT / "assets/audio/gameplay"
    folder.mkdir(parents=True, exist_ok=True)
    rng = random.Random(781)
    durations = {"launch": 0.25, "stretch": 0.42, "wood_hit": 0.16,
                 "stone_hit": 0.20, "glass_break": 0.30, "pig_pop": 0.19,
                 "victory": 0.75, "defeat": 0.65}
    for name, duration in durations.items():
        samples = []
        for index in range(int(RATE * duration)):
            t = index / RATE
            p = t / duration
            noise = rng.uniform(-1, 1)
            if name == "launch":
                value = math.sin(2 * math.pi * (1100 * t - 1500 * t * t)) * (1-p)**2 + noise * 0.2 * (1-p)
            elif name == "stretch":
                value = math.sin(2 * math.pi * (160 * t + 190 * t*t)) * math.sin(math.pi*p) * 0.55
            elif name == "wood_hit":
                value = (math.sin(2 * math.pi * 155*t) * 0.6 + noise * 0.4) * math.exp(-34*t)
            elif name == "stone_hit":
                value = (math.sin(2 * math.pi * 74*t) * 0.7 + noise * 0.3) * math.exp(-26*t)
            elif name == "glass_break":
                value = (noise * 0.55 + math.sin(2*math.pi*2230*t)*0.2 + math.sin(2*math.pi*3187*t)*0.25) * math.exp(-18*t)
            elif name == "pig_pop":
                value = math.sin(2 * math.pi * (600*t - 1100*t*t)) * (1-p)**3
            else:
                notes = [523.25, 659.25, 783.99] if name == "victory" else [392, 329.63, 261.63]
                slot = min(2, int(p * 3))
                phase = (p*3) % 1
                value = math.sin(2*math.pi*notes[slot]*t) * math.sin(math.pi*phase) * 0.65
            samples.append(int(max(-1, min(1, value * 0.6)) * 32767))
        with wave.open(str(folder / f"{name}.wav"), "wb") as output:
            output.setnchannels(1)
            output.setsampwidth(2)
            output.setframerate(RATE)
            output.writeframes(struct.pack(f"<{len(samples)}h", *samples))
    catalog_path = ROOT / "assets/catalog.json"
    catalog = json.loads(catalog_path.read_text())
    catalog["gameplay_audio"] = {name: f"res://assets/audio/gameplay/{name}.wav" for name in durations}
    catalog["terrain"] = {name: f"res://assets/props/{name}.png" for name in ["grass", "dirt", "sand", "snow"]}
    catalog_path.write_text(json.dumps(catalog, indent=2) + "\n")
    manifest_path = ROOT / "assets/manifest.json"
    records = json.loads(manifest_path.read_text())["imported_assets"]
    records = [item for item in records if not item["path"].startswith("res://assets/audio/gameplay/")]
    for path in sorted(folder.glob("*.wav")):
        records.append({"path": "res://" + str(path.relative_to(ROOT)),
                        "source": "tools/build_game_sfx.py (original procedural audio)",
                        "license": "Original project asset; no third-party samples",
                        "sha256": hashlib.sha256(path.read_bytes()).hexdigest()})
    manifest_path.write_text(json.dumps({"imported_assets": records}, indent=2) + "\n")
    print(f"Built {len(durations)} original gameplay placeholder effects.")


if __name__ == "__main__":
    build()
