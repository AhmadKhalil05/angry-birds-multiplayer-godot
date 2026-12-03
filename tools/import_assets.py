#!/usr/bin/env python3
"""Import reviewed asset archives without moving the team's existing UI files."""
from pathlib import Path
from zipfile import ZipFile
import argparse
import hashlib
import json
import struct

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--archives", type=Path, required=True)
    args = parser.parse_args()
    records = []

    def save(data, destination, source, license_name):
        path = ROOT / destination
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
        records.append({"path": "res://" + destination, "source": source,
                        "license": license_name, "sha256": hashlib.sha256(data).hexdigest()})

    categories = {
        "Aliens": "characters/aliens", "Backgrounds": "backgrounds",
        "Debris": "particles/debris", "Explosive elements": "tiles/explosives",
        "Glass elements": "tiles/glass", "Metal elements": "tiles/metal",
        "Stone elements": "tiles/stone", "Wood elements": "tiles/wood",
        "Other": "props",
    }
    with ZipFile(args.archives / "kenney_physics-assets.zip") as archive:
        for entry in archive.namelist():
            parts = Path(entry).parts
            if len(parts) == 3 and parts[0] == "PNG" and entry.endswith(".png"):
                save(archive.read(entry), f"assets/{categories[parts[1]]}/{parts[2]}",
                     "https://kenney.nl/assets/physics-assets", "CC0-1.0")
        save(archive.read("license.txt"), "assets/licenses/kenney_physics.txt",
             "https://kenney.nl/assets/physics-assets", "CC0-1.0")

    for filename, prefix, destination, extension, source in [
        ("kenney_interface-sounds.zip", "Audio/", "assets/audio/ui", ".ogg",
         "https://kenney.nl/assets/interface-sounds"),
        ("kenney_kenney-fonts.zip", "Fonts/", "assets/fonts", ".ttf",
         "https://kenney.nl/assets/kenney-fonts"),
    ]:
        with ZipFile(args.archives / filename) as archive:
            for entry in archive.namelist():
                if entry.startswith(prefix) and entry.endswith(extension):
                    save(archive.read(entry), f"{destination}/{Path(entry).name}", source, "CC0-1.0")
            save(archive.read("License.txt"), f"assets/licenses/{Path(filename).stem}.txt", source, "CC0-1.0")

    reference_url = "https://github.com/crystal-bit/angry-aliens/tree/e676d009ba96cffb0eb7e6676985284d08a082cf"
    with ZipFile(args.archives / "angry-aliens-develop.zip") as archive:
        base = "angry-aliens-develop/Assets/"
        # Kenney's reusable effects; no unknown-origin sound effects or fonts.
        for entry in archive.namelist():
            prefix = base + "graphics/kenney2/"
            if not entry.startswith(prefix) or not entry.endswith(".png"):
                continue
            relative = entry[len(prefix):]
            if relative.startswith("explosion/"):
                destination = "assets/particles/" + relative
            elif relative.startswith(("cloud", "smoke", "particle")):
                destination = "assets/particles/" + Path(relative).name
            else:
                continue
            save(archive.read(entry), destination, reference_url, "CC0-1.0 (Kenney)")
        for name in ["monkeys-spinning-monkeys.ogg", "wholesome.ogg"]:
            save(archive.read(base + "music/" + name), "assets/audio/music/" + name,
                 reference_url, "CC-BY-4.0 (Kevin MacLeod)")
        save(archive.read(base + "CREDITS.md"), "assets/licenses/angry_aliens_credits.md", reference_url, "Source credits")
        save(archive.read("angry-aliens-develop/LICENSE.md"), "assets/licenses/angry_aliens_mit.txt", reference_url, "MIT")

    catalog = {
        "description": "Stable paths for the first single-player milestone and the two-player lobby.",
        "birds": {}, "pigs": {}, "slingshot": {},
        "backgrounds": {"grass": "res://assets/backgrounds/colored_grass.png"},
        "audio": {"click": "res://assets/audio/ui/click_001.ogg",
                  "ready": "res://assets/audio/ui/confirmation_001.ogg",
                  "back": "res://assets/audio/ui/back_001.ogg",
                  "error": "res://assets/audio/ui/error_001.ogg"},
        "materials": {name: "res://assets/tiles/" + name for name in ["wood", "stone", "glass", "metal", "explosives"]},
        "notes": ["Bird and pig images are existing team-provided static previews, not animation sheets.",
                  "The original assets/ui paths are preserved. Kenney aliens are optional alternative targets.",
                  "Physics, collisions and three playable levels are separate gameplay tasks."],
    }
    original = "res://assets/ui/Golden Eggs/Minigames/SOUNDBOARD_1_"
    for color in ["red", "blue", "yellow", "black", "white"]:
        catalog["birds"][color] = original + "BIRD_" + color.upper() + ".png"
    for kind in ["small", "helmet", "king", "old"]:
        catalog["pigs"][kind] = original + "PIG_" + kind.upper() + ".png"
    catalog["slingshot"]["body"] = original + "SLINGSHOT.png"
    for group, folder in [("birds", "characters/birds"), ("pigs", "characters/pigs"), ("slingshot", "slingshot")]:
        for name, source_path in list(catalog[group].items()):
            image_path = ROOT / source_path.removeprefix("res://")
            width, height = struct.unpack(">II", image_path.read_bytes()[16:24])
            destination = f"assets/{folder}/{name}.tres"
            resource = (f'[gd_resource type="AtlasTexture" load_steps=2 format=3]\n\n'
                        f'[ext_resource type="Texture2D" path="{source_path}" id="1"]\n\n'
                        f'[resource]\natlas = ExtResource("1")\nregion = Rect2(0, 0, {width}, {height})\n')
            save(resource.encode(), destination, source_path,
                 "Existing team-provided preview; original rights unchanged")
            catalog[group][name] = "res://" + destination
    (ROOT / "assets/catalog.json").write_text(json.dumps(catalog, indent=2) + "\n")
    (ROOT / "assets/manifest.json").write_text(json.dumps({"imported_assets": records}, indent=2) + "\n")
    print(f"Imported {len(records)} reviewed files. Existing UI preserved.")


if __name__ == "__main__":
    main()
