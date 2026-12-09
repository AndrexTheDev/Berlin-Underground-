#!/usr/bin/env python3
"""Konfiguriert Godot `.import`-Dateien fuer Shared-Texturen (VRAM Compressed + Mipmaps)
sowie generierte `.glb`-Modelle (External Material Mapping auf `assets/materials/shared/*.tres`).
"""
from __future__ import annotations

import glob
import json
import os
import re
import struct
import sys

SHARED_SLOTS = {
    "mat_asphalt_road",
    "mat_sidewalk_concrete",
    "mat_road_marking",
    "mat_building_plaster",
    "mat_building_brick",
    "mat_roof_tar",
    "mat_vehicle_body",
    "mat_vehicle_rubber_tire",
    "mat_glass_windows",
    "mat_metal_props",
    "mat_wood_props",
    "mat_foliage_bark",
    "mat_foliage_leaves",
    "mat_ground_park",
    "mat_emissive_lamp",
}


def read_glb_materials(glb_path: str) -> list[str]:
    with open(glb_path, "rb") as f:
        head = f.read(20)
        if len(head) < 20:
            return []
        magic, _ver, _length, chunk_len, chunk_type = struct.unpack("<5I", head)
        if magic != 0x46546C67 or chunk_type != 0x4E4F534A:
            return []
        gltf = json.loads(f.read(chunk_len).decode("utf-8"))
        return [m.get("name", "") for m in gltf.get("materials", [])]


def configure_shared_textures() -> int:
    changed = 0
    for imp in sorted(glob.glob("assets/textures/shared/**/*.png.import", recursive=True)):
        with open(imp, encoding="utf-8") as f:
            txt = f.read()
        orig = txt
        txt = txt.replace("compress/mode=0", "compress/mode=2")
        txt = txt.replace("mipmaps/generate=false", "mipmaps/generate=true")
        if "_normal" in imp:
            txt = txt.replace("compress/normal_map=0", "compress/normal_map=1")
        if txt != orig:
            with open(imp, "w", encoding="utf-8") as f:
                f.write(txt)
            changed += 1
    return changed


def configure_generated_glbs() -> int:
    changed = 0
    for glb in sorted(glob.glob("assets/models/generated/**/*.glb", recursive=True)):
        imp = f"{glb}.import"
        if not os.path.isfile(imp):
            continue
        mats = [m for m in read_glb_materials(glb) if m in SHARED_SLOTS]
        if not mats:
            continue
        sub_dict = {
            "materials": {
                m: {
                    "use_external/enabled": True,
                    "use_external/path": f"res://assets/materials/shared/{m}.tres",
                }
                for m in mats
            }
        }
        sub_line = "_subresources=" + json.dumps(sub_dict, separators=(", ", ": "))
        with open(imp, encoding="utf-8") as f:
            raw = f.read()
        new_txt = re.sub(
            r"_subresources=\{(?:[^{}]|\{(?:[^{}]|\{[^{}]*\})*\})*\}",
            sub_line,
            raw,
            count=1,
            flags=re.DOTALL,
        )
        if "_subresources=" not in new_txt:
            new_txt = raw.rstrip() + "\n" + sub_line + "\n"
        if new_txt != raw:
            with open(imp, "w", encoding="utf-8") as f:
                f.write(new_txt)
            changed += 1
    return changed


def main() -> int:
    t_cnt = configure_shared_textures()
    g_cnt = configure_generated_glbs()
    print(f"[configure_godot_imports] textures={t_cnt}, glbs={g_cnt}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
