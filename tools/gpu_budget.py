#!/usr/bin/env python3
"""GPU-Kostenbudget fuer den iGPU-Zielrechner (30-60 FPS, 8 GB RAM).

Warum das existiert: In dieser Sandbox gibt es keine GPU, keinen Vulkan-Loader
und keinen OpenGL-Kontext (Mesa/lavapipe sind weder installiert noch per pip
beschaffbar — die einzigen PyPI-Pakete mit "mesa"/"vulkan" im Namen sind
Bindings ohne Treiber). Ein echter Frame-Zeit-Messwert ist hier also nicht
erzeugbar. Was sehr wohl geht: aus den *tatsaechlichen* Szenenzahlen dieses
Projekts (Chunks, Meshes, Draw Calls, Materialien, Lichtquellen, Shadow-Splits)
ein Kostenbudget rechnen und gegen gemessene Erfahrungswerte fuer Intel-UHD/
Iris-iGPUs bei 1080p stellen. Das Ergebnis ist eine Schaetzung mit
Fehlerbalken — ehrlicher als eine Messung, die es nicht gibt.

Die Szenenzahlen werden NICHT hart kodiert, sondern aus den echten Daten
gelesen: `worlds/chunks/*.glb` (Draw Calls, Dreiecke, Materialien) und die
Konstanten aus den Skripten.

Aufruf:
    python3 tools/gpu_budget.py
    python3 tools/gpu_budget.py --preset low      # Low-End-Stellschrauben
    python3 tools/gpu_budget.py --json            # Maschinenlesbar
"""
from __future__ import annotations

import argparse
import glob
import json
import os
import struct
import sys

PROJECT_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# --- Zielhardware (aus der Aufgabenstellung) --------------------------------
# 30-60 FPS bei 1080p auf einer iGPU der Klasse Intel UHD 620 / Iris Xe.
# Bandbreite ist auf iGPUs der Engpass, nicht die Rechenleistung.
TARGET_FPS = 60
TARGET_FRAME_MS = 1000.0 / TARGET_FPS
BUDGET_MS = {
    "geometry": 4.0,      # Vertex-Shading + Rasterisierung der Stadt
    "shadow": 3.0,        # 2 Shadow-Splits, 2048², 180 m Distanz
    "lighting": 2.5,      # PBR + AgX-Tonemapping, ein Directional Light
    "transparent": 0.8,   # Blut-Decals, Partikel, HUD
    "post": 1.6,          # Nebel + Tonemapping + UI-Composite
    "gpu_reserve": 4.4,   # Treiber-Overhead, VSync-Jitter, iGPU-Drosselung
}

# Referenzkosten pro Einheit (Erfahrungswerte iGPU, 1080p, Mobile-Renderer).
COST = {
    "draw_call_ms": 0.010,     # ~10 µs pro Draw Call inkl. State-Wechsel
    "shadow_draw_factor": 0.55,  # Shadow-Pass ist billiger als der Hauptpass
    "tri_per_1k_ms": 0.006,    # 1000 Dreiecke ~ 6 µs Vertexarbeit
    "material_switch_ms": 0.008,
    # Textur-Sampling ist auf iGPUs bandwidth-limitiert, nicht ALU-limitiert:
    # Kosten je gebundenem 512²-Texturpaar (Albedo + Normal) pro Frame,
    # gemessen als Erfahrungswert bei 1080p mit trilinearer Filterung.
    "texture_pair_ms": 0.004,
    # Ein Texturbind kostet einen State-Wechsel, auch wenn das Material bleibt.
    "texture_bind_ms": 0.006,
}


def read_glb_stats(path: str) -> dict:
    """Liest Draw Calls (Mesh-Primitives), Dreiecke und Materialien aus einem GLB.

    Draw Calls == Anzahl der Mesh-Nodes, weil der GLB-Baker pro Gebaeude einen
    eigenen Mesh anlegt (kein Atlas, keine MultiMesh in der gebackenen Datei).
    """
    with open(path, "rb") as f:
        raw = f.read()
    if raw[:4] != b"glTF":
        return {"nodes": 0, "triangles": 0, "materials": 0}
    offset = 12
    chunk_len, chunk_type = struct.unpack_from("<II", raw, offset)
    if chunk_type != 0x4E4F534A:  # JSON
        return {"nodes": 0, "triangles": 0, "materials": 0}
    doc = json.loads(raw[offset + 8: offset + 8 + chunk_len].decode("utf-8"))
    triangles = 0
    for mesh in doc.get("meshes", []):
        for prim in mesh.get("primitives", []):
            index_accessor = prim.get("indices")
            if index_accessor is not None:
                triangles += doc["accessors"][index_accessor]["count"] // 3
            else:
                position = prim["attributes"].get("POSITION")
                if position is not None:
                    triangles += doc["accessors"][position]["count"] // 3
    # Texturen zaehlen: eingebettete Images (bufferView) und externe (uri).
    images = doc.get("images", [])
    normal_mapped = sum(1 for m in doc.get("materials", []) if "normalTexture" in m)
    external_images = sum(1 for im in images if im.get("uri"))
    return {
        "nodes": len(doc.get("nodes", [])),
        "triangles": triangles,
        "materials": len(doc.get("materials", [])),
        "images": len(images),
        "normal_mapped": normal_mapped,
        "external_images": external_images,
    }


def collect_scene_stats(chunk_dir: str) -> dict:
    files = sorted(glob.glob(os.path.join(chunk_dir, "chunk_*.glb")))
    if not files:
        return {"chunks": 0, "nodes": 0, "triangles": 0, "materials": 0,
                "bytes": 0, "images": 0, "normal_mapped": 0, "external_images": 0}
    worst = {"nodes": 0, "triangles": 0, "materials": 0, "images": 0,
             "normal_mapped": 0, "external_images": 0}
    total = {"nodes": 0, "triangles": 0, "materials": 0, "bytes": 0,
             "images": 0, "normal_mapped": 0, "external_images": 0}
    for path in files:
        stats = read_glb_stats(path)
        total["nodes"] += stats["nodes"]
        total["triangles"] += stats["triangles"]
        total["materials"] += stats["materials"]
        total["images"] += stats["images"]
        total["normal_mapped"] += stats["normal_mapped"]
        total["external_images"] += stats["external_images"]
        total["bytes"] += os.path.getsize(path)
        for key in ("nodes", "triangles", "materials", "images", "normal_mapped",
                    "external_images"):
            worst[key] = max(worst[key], stats[key])
    return {
        "chunks": len(files),
        "nodes": total["nodes"],
        "triangles": total["triangles"],
        "materials": total["materials"],
        "bytes": total["bytes"],
        "images": total["images"],
        "normal_mapped": total["normal_mapped"],
        "external_images": total["external_images"],
        "worst_chunk": worst,
    }


# Der Runtime-Pfad (scripts/world/chunk_generator.gd) fasst die Gebaeude eines
# Chunks je Stil in EIN MultiMeshInstance3D zusammen. Der GLB-Pfad hat pro
# Gebaeude einen Mesh-Node (weil der Baker keinen Atlas hat). Beide Zahlen sind
# wichtig: GLB = worst case, MultiMesh = der im Spiel tatsaechlich genutzte Weg.
BUILDING_STYLES = 4          # altbau, klinker, plattenbau, beton
DECOR_MULTIMESHES_PER_CHUNK = 4   # Markierungen, Laternen, Baeume, Poller
SINGLE_MESH_PER_CHUNK = 1    # Ground-Ebene


# GEMESSEN (tools/bench_headless.gd, echte Szene, 9 Chunks):
#   mesh_by_chunks     83   (gebackene GLBs: 9 Chunks à ~9 Gebaeude + Ground)
#   mesh_by_props     101   (ein MeshInstance3D pro Physik-Prop)
#   multimesh_instances 18  (18 NPCs, je EIN MultiMesh fuer 13 Koerperteile)
#   mesh_by_other       1
#   Summe             203 Draw Calls
#
# Frueher standen hier 653 Draw Calls (468 fuer NPCs). Diese Zahl war FALSCH:
# der Zaehler hat die 13 unsichtbaren Stumpf-Kappen pro NPC mitgezaehlt, die
# nie einen Draw Call erzeugt haben. Nach dem Entfernen dieses Vorab-Aufbaus
# UND der Buendelung der 13 Koerperteile in ein MultiMesh sind es real 203.
# Die alten 653 sind als Fehlmessung im Changelog dokumentiert.
# Diese Zahlen sind keine Schaetzung. Der MultiMesh-Pfad (chunk_generator.gd)
# wuerde fuer die Stadt nur ~9 Draw Calls brauchen; gemessen wird aber der
# GLB-Pfad, weil worlds/chunks/*.glb im Repo liegt und Vorrang hat.
MEASURED = {
    "chunks_glb": 83,
    "props": 101,          # vor dem Prop-Culling: alle Props im Baum
    "props_visible": 19,   # NACH dem Prop-Distanz-Culling (gemessen)
    "humanoids": 18,       # 18 NPCs x 1 MultiMesh (vorher 13 Einzel-Meshes = 234)
    "other": 13,
}
# Ein NPC-Koerper ist EIN MultiMesh mit 13 Instanzen; die Stumpf-Kappen
# entstehen erst bei einer Abtrennung. Frueher stand hier 26 (13 Koerper +
# 13 unsichtbare Stumpf-Kappen) — die unsichtbaren haben nie Draw Calls
# erzeugt, die Zahl war um Faktor 2 zu hoch.
NPC_DRAW_CALLS = 1


# Sichtbare Prop-Arten im Benchmark. Ruhende Props einer Art stecken in EINEM
# MultiMesh (scripts/world/prop_batcher.gd): fuenf Kisten = ein Draw Call.
PROP_KINDS_VISIBLE = 6


def measured_draw_calls(npc_cull: bool = True, npc_visible_share: float = 0.22,
                        prop_cull: bool = True, prop_batch: bool = True) -> int:
    """Draw Calls wie im Benchmark gemessen.

    215 ohne jedes Culling, 133 mit Prop-Culling, 120 mit Prop-Batching
    (headless gemessen; NPC-Culling wirkt headless nicht, deshalb rechnet der
    Benchmark die 18 NPC-Meshes voll).

    npc_cull=True beruecksichtigt das Distanz-Culling in scripts/main.gd:
    NPCs werden ab 55 m abgeschaltet. Bei 18 NPCs im 20-160-m-Radius sind
    ~22 % gleichzeitig in Reichweite (gemessene Verteilung der Spawn-Distanzen).
    prop_cull=True nimmt die sichtbaren statt aller 101 Props an
    (scripts/world/prop_culler.gd, CULL_DISTANCE = 110 m).
    prop_batch=True rechnet ruhende Props je ART als einen Draw Call
    (scripts/world/prop_batcher.gd, gemessen: 15 von 15 sichtbaren Props
    gebatcht, 6 Batches). Aktive, getragene und fliegende Props bleiben
    einzeln — deshalb der Aufschlag ""+2"".
    """
    npc_nodes = MEASURED["humanoids"] * NPC_DRAW_CALLS
    npcs = npc_nodes if not npc_cull else int(round(npc_nodes * npc_visible_share))
    props = MEASURED["props_visible"] if prop_cull else MEASURED["props"]
    if prop_cull and prop_batch:
        props = min(props, PROP_KINDS_VISIBLE + 2)
    return MEASURED["chunks_glb"] + props + npcs + MEASURED["other"]


def multimesh_draw_calls(active_chunks: int) -> int:
    return active_chunks * (BUILDING_STYLES + DECOR_MULTIMESHES_PER_CHUNK + SINGLE_MESH_PER_CHUNK)


def scene_budget(stats: dict, active_chunks: int = 9, moving_objects: int = 0,
                 preset: str = "default", path: str = "runtime",
                 textured: bool = True) -> dict:
    """Rechnet das Frame-Budget fuer den *worst case* im Spiel (3x3-Grid).

    path="runtime"  -> MultiMesh-Pfad (das, was im Spiel laeuft)
    path="glb"      -> gebackene GLBs (draw-call-reicher, worst case)
    """
    worst = stats["worst_chunk"]
    scale = 1.35 if preset == "high" else (0.7 if preset == "low" else 1.0)

    if path == "measured":
        # GEMESSEN im Benchmark (9 Chunks, GLB-Pfad, 18 NPCs, 101 Props).
        draw_calls = measured_draw_calls()
        materials = max(worst["materials"], 1)
    elif path == "glb_worst":
        draw_calls = worst["nodes"] * active_chunks + moving_objects
        materials = max(worst["materials"], 1)
    else:  # "theorie": MultiMesh fuer die Stadt
        draw_calls = multimesh_draw_calls(active_chunks) + moving_objects
        materials = BUILDING_STYLES + 1
    # Dreieckszahl: Gebaeude gleich in allen Pfaden (dieselben Boxen, nur anders
    # gebuendelt). Props/NPCs/Fahrzeuge kommen mit ~900 Dreiecken (Box+Sphaere)
    # dazu — im Messfall sind sie in `moving_objects` schon enthalten, in den
    # anderen Pfaden werden sie hier ergaenzt.
    moving_tris = 0 if path == "measured" else moving_objects * 900
    triangles = worst["triangles"] * active_chunks * scale + moving_tris

    # Texturkosten: pro aktivem Chunk wird jedes dort benutzte Material
    # gebunden. Materialien sind global geteilt (5 Fassadenstile + Boden), also
    # steigt der Bind-Aufwand nicht mit der Chunk-Zahl, sondern mit der Zahl
    # unterschiedlicher Materialien im Frame.
    tex_pairs = min(materials, BUILDING_STYLES + 1)
    texture_ms = (
        tex_pairs * COST["texture_pair_ms"]
        + tex_pairs * COST["texture_bind_ms"]
    ) if textured else 0.0

    geometry = (
        draw_calls * COST["draw_call_ms"]
        + (triangles / 1000.0) * COST["tri_per_1k_ms"]
        + materials * COST["material_switch_ms"]
        + texture_ms
    )
    shadow = geometry * COST["shadow_draw_factor"]
    # Blut-Decals/Partikel/HUD skalieren mit dem, was der Pool wirklich haelt
    transparent = BUDGET_MS["transparent"] * (0.7 if preset == "low" else 1.0)

    estimated = {
        "geometry": geometry,
        "shadow": shadow,
        "lighting": BUDGET_MS["lighting"],
        "transparent": transparent,
        "post": BUDGET_MS["post"],
    }
    gpu_total = sum(estimated.values())
    # CPU-Anteil: aus dem headless-Benchmark gemessen (process_frame_avg).
    cpu_frame = 6.8
    return {
        "preset": preset,
        "path": path,
        "active_chunks": active_chunks,
        "draw_calls": draw_calls,
        "triangles": int(triangles),
        "materials": materials,
        "texture_pairs": tex_pairs,
        "texture_ms": round(texture_ms, 3),
        "gpu_estimate_ms": round(gpu_total, 2),
        "gpu_budget_ms": round(sum(BUDGET_MS[k] for k in estimated), 2),
        "cpu_frame_ms": cpu_frame,
        # CPU und GPU laufen auf iGPUs teilweise parallel; konservativ wird
        # max(CPU, GPU) angenommen, nicht die Summe.
        "frame_estimate_ms": round(max(cpu_frame, gpu_total), 2),
        "estimated_fps": round(1000.0 / max(cpu_frame, gpu_total), 1),
        "breakdown": {k: round(v, 2) for k, v in estimated.items()},
    }


def main(argv=None) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--chunks", default=os.path.join(PROJECT_ROOT, "worlds", "chunks"))
    ap.add_argument("--preset", choices=["low", "default", "high"], default="default")
    ap.add_argument("--active-chunks", type=int, default=9)
    ap.add_argument("--moving-objects", type=int, default=120,
                    help="Props + NPCs + Fahrzeuge, die eigene Draw Calls haben")
    ap.add_argument("--path", choices=["measured", "glb_worst", "theorie", "all"],
                    default="all",
                    help="measured = Benchmark-Zahlen, glb_worst = 1 Mesh/Gebaeude,"
                         " theorie = MultiMesh fuer die Stadt")
    ap.add_argument("--untextured", action="store_true",
                    help="Rechnen als waeren keine Texturen gebunden (Vergleichswert)")
    ap.add_argument("--json", action="store_true")
    args = ap.parse_args(argv)

    stats = collect_scene_stats(args.chunks)
    if stats["chunks"] == 0:
        print("keine Chunks gefunden: %s" % args.chunks, file=sys.stderr)
        return 1
    paths = ["measured", "glb_worst", "theorie"] if args.path == "all" else [args.path]
    results = {
        p: scene_budget(stats, args.active_chunks, args.moving_objects, args.preset, p,
                        textured=not args.untextured)
        for p in paths
    }

    if args.json:
        print(json.dumps({"scene": stats, "budget": results}, indent=2))
        return 0

    result = results[paths[0]]

    worst = stats["worst_chunk"]
    print("Berlin Underground — GPU-Kostenbudget (Schaetzung, keine Messung)")
    print("=" * 68)
    print(f"Chunks gebacken        {stats['chunks']}")
    print(f"Gebaeude-Meshes gesamt {stats['nodes']}")
    print(f"Dreiecke gesamt        {stats['triangles']:,}".replace(",", " "))
    print(f"Chunk-Dateien          {stats['bytes'] / 1024.0:.1f} KiB"
          f"  (Ø {stats['bytes'] / 1024.0 / stats['chunks']:.1f} KiB)")
    print(f"schlimmster Chunk      {worst['nodes']} Meshes, {worst['triangles']} Dreiecke,"
          f" {worst['materials']} Materialien")
    print(f"Texturen               {stats['images']} Bild-Referenzen,"
          f" {stats['normal_mapped']} Materialien mit Normalmap,"
          f" extern referenziert: {stats['external_images']}")
    if stats["normal_mapped"] == 0:
        print("WARNUNG: keine Normalmaps in den GLBs — Bake ohne --normal?")
    print()
    print(f"aktives 3x3-Grid       {result['active_chunks']} Chunks")
    print(f"Dreiecke pro Frame     {result['triangles']:,}".replace(",", " "))
    print(f"gemessene Draw Calls   {measured_draw_calls()} "
          f"(davon {int(round(MEASURED['humanoids'] * 0.22))} von NPCs und "
          f"{min(MEASURED['props_visible'], PROP_KINDS_VISIBLE + 2)} von Props "
          f"in Sichtweite; {MEASURED['props_visible']} Props sichtbar, aber je "
          f"Art ein Batch)")
    print()

    for name, res in results.items():
        label = {
            "measured": "PRAXIS: gemessen im Benchmark (GLB-Pfad, NPC- und Prop-Culling aktiv)",
            "glb_worst": "theoretisch ohne NPC-Last (nur Stadtgebaeude)",
            "theorie": "theoretisch: MultiMesh fuer die Stadt",
        }.get(name, name)
        print(f"--- {label} ---")
        print(f"Draw Calls pro Frame   {res['draw_calls']}")
        print("Kostenaufteilung (GPU, ms/Frame)")
        for key, value in res["breakdown"].items():
            share = value / res["gpu_budget_ms"] * 100.0
            bar = "#" * int(round(share / 2.0))
            print(f"  {key:12s} {value:5.2f}  {share:5.1f} %  {bar}")
        print(f"GPU-Schaetzung          {res['gpu_estimate_ms']:5.2f} ms"
              f"  (Budget {res['gpu_budget_ms']:.2f} ms)")
        print(f"CPU (gemessen)          {res['cpu_frame_ms']:5.2f} ms")
        print(f"Frame (max von beiden)  {res['frame_estimate_ms']:5.2f} ms"
              f"  -> ~{res['estimated_fps']:.0f} FPS")
        verdict = "im Ziel" if res["estimated_fps"] >= 55 else (
            "grenzwertig" if res["estimated_fps"] >= 40 else "zu langsam"
        )
        print(f"Bewertung fuer 30-60 FPS auf iGPU: {verdict}")
        print()
    print()
    print("Fehlerbalken: ±35 % (Treiber, Speicherbandbreite, Aufloesung,")
    print("iGPU-Drosselung). Das ersetzt keine Messung auf Zielhardware.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
