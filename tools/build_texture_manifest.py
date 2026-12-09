#!/usr/bin/env python3
"""Erzeugt `assets/textures/manifest.json` aus den vorhandenen CC0-Bildern.

Warum es dieses Skript gibt
---------------------------
`tools/blender_bake_textures.py` rendert die PBR-Kacheln prozedural in Blender
und schreibt dabei das Manifest. Blender/bpy ist aber nicht überall verfügbar
(hier: gar nicht), und ohne Manifest findet `tools/build_chunks.py` **keine**
Texturen. Die Chunks werden dann ohne `TEXCOORD_0`, ohne Albedo und ohne
Normalmap gebacken — der Bake meldet trotzdem Erfolg, und erst
`tests/test_world_textures.gd` schlägt fehl.

Die CC0-Quellkacheln (`*_color.jpg`, `*_normalgl.jpg`) liegen im Repo. Dieses
Skript ordnet sie den fünf Spielmaterialien zu und schreibt dasselbe Manifest,
das der Blender-Lauf erzeugen würde. Damit funktioniert die Kette
Texturen -> Chunks auch ohne Blender.

Aufruf
------
    python3 tools/build_texture_manifest.py            # schreiben
    python3 tools/build_texture_manifest.py --check    # nur prüfen
"""

import argparse
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEXTURE_DIR = os.path.join(ROOT, "assets", "textures")
MANIFEST = os.path.join(TEXTURE_DIR, "manifest.json")

# Quelle je Spielmaterial. Die Namen entsprechen den CC0-Kacheln aus
# `ASSETS_LICENSE_MANIFEST.md`; `build_chunks.STYLE_COLORS` und
# `blender_bake_textures.TILE_METERS` sind die Referenz fuer Meterangaben.
SOURCES = {
    "altbau": "ground037",
    "klinker": "bricks066",
    "plattenbau": "concrete012",
    "beton": "concrete012",
    "asphalt": "asphalt021",
}

# Kachelgroesse in Metern — muss zu `blender_bake_textures.TILE_METERS`
# passen, sonst ist die Ziegelreihe im Spiel zu gross oder zu klein.
TILE_METERS = {
    "altbau": 12.0,
    "klinker": 2.4,
    "plattenbau": 10.8,
    "beton": 3.6,
    "asphalt": 9.6,
}

# Rauheit je Material — Spiegel von `blender_bake_textures.ROUGHNESS`.
ROUGHNESS = {
    "altbau": 0.86,
    "klinker": 0.82,
    "plattenbau": 0.90,
    "beton": 0.88,
    "asphalt": 0.72,
}


def build() -> dict:
    materials = {}
    fehlend = []
    for name, quelle in SOURCES.items():
        albedo = "%s_color.jpg" % quelle
        normal = "%s_normalgl.jpg" % quelle
        if not os.path.exists(os.path.join(TEXTURE_DIR, albedo)):
            fehlend.append(albedo)
            continue
        if not os.path.exists(os.path.join(TEXTURE_DIR, normal)):
            normal = None
        materials[name] = {
            "albedo": albedo,
            "normal": normal,
            "tile_meters": TILE_METERS[name],
            "roughness": ROUGHNESS[name],
        }
    return {
        "note": "Erzeugt von tools/build_texture_manifest.py aus den CC0-Kacheln. "
                "Der Blender-Lauf (tools/blender_bake_textures.py) schreibt dasselbe "
                "Format mit prozedural gerenderten PNGs.",
        "license": "CC0-1.0",
        "materials": dict(sorted(materials.items())),
        "_fehlend": fehlend,
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true",
                    help="nur pruefen, nichts schreiben")
    args = ap.parse_args()

    data = build()
    fehlend = data.pop("_fehlend")
    if fehlend:
        print("fehlende Quellkacheln: %s" % ", ".join(fehlend), file=sys.stderr)
    if not data["materials"]:
        print("keine Materialien gefunden — nichts geschrieben", file=sys.stderr)
        return 1

    if args.check:
        if os.path.exists(MANIFEST):
            with open(MANIFEST, "r", encoding="utf-8") as f:
                alt = json.load(f)
            print("vorhanden: %d Materialien" % len(alt.get("materials", {})))
        else:
            print("manifest.json fehlt")
        print("wuerde schreiben: %d Materialien" % len(data["materials"]))
        return 0

    with open(MANIFEST, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2, sort_keys=False)
        f.write("\n")
    print("geschrieben: %s (%d Materialien)" % (MANIFEST, len(data["materials"])))
    for name, entry in data["materials"].items():
        print("  %-11s %-18s tile %.1f m  roughness %.2f"
              % (name, entry["albedo"], entry["tile_meters"], entry["roughness"]))
    return 0


if __name__ == "__main__":
    sys.exit(main())
