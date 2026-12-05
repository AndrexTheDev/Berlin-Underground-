#!/usr/bin/env python3
"""Sichtvergleich LoD2-Datensatz <-> gebackene Welt (Draufsicht).

Roadmap 2.4 nennt als Abnahme „LoD2-Gebäude stehen an ihrem Platz". Das war
bisher nur als Zahl belegt (64 Grundrisse in der Spielwelt, 6,1 % bebaut).
Dieses Werkzeug macht daraus ein Bild: es rendert eine Draufsicht der
gebackenen Chunks und legt die LoD2-Grundrisse als Umrisse exakt deckungsgleich
darueber. Weichen Datensatz und Bake auseinander, sind die Umrisse sichtbar
neben den Mesh-Kanten.

Aufruf:
    tools/blender/run_bpy.sh tools/render_lod2_overview.py -- --out /tmp/lod2.png
    tools/blender/run_bpy.sh tools/render_lod2_overview.py -- --check

Ohne GPU: gerendert wird mit Cycles/CPU, orthogonal von oben.
"""
from __future__ import annotations

import argparse
import json
import math
import os
import sys

import bpy
from mathutils import Vector

# Spiegel von scripts/world/world_builder.gd — Massstab 1:1.
CHUNK_SIZE = 250.0
GRID_DIM = 174
WORLD_HALF = CHUNK_SIZE * GRID_DIM * 0.5
# Bake-Anker aus tools/build_chunks.py::_load_lod2()
ANCHOR = (392460.0, 5820560.0)

CHUNK_DIR = "worlds/chunks"
DATA = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                    "data", "lod2_buildings.geojson")


def log(msg: str) -> None:
    print("[lod2_overview] %s" % msg, flush=True)


def godot_to_blender(x: float, z: float) -> Vector:
    """Godot-XZ -> Blender-XY.

    Der glTF-Importor dreht die Wurzel um -90 Grad um X (Y-up -> Z-up).
    Aus Godot (x, y, z) wird dabei Blender (x, -z, y). Das Minus vor z ist
    wesentlich: ohne es steht das Bild seitenverkehrt und die Umrisse passen
    scheinbar trotzdem (weil beide dieselbe falsche Drehung machen) — nur
    gegen die Chunk-Kanten faellt es auf.
    """
    return Vector((x, -z, 0.0))


def chunk_to_world(cx: int, cy: int) -> Vector:
    """Chunk-Mitte in Weltkoordinaten (Godot XZ -> Blender XY).

    Spiegel von `build_chunks.chunk_to_world()`. Das `+ 0.5` ist wesentlich:
    die Strassen liegen auf den Chunk-KANTEN, die Chunk-Mitte also eine halbe
    Breite daneben. Ohne es liegt hier alles 75 m versetzt — genau der Fehler,
    den `_load_lod2()` bis zum 2026-12-01 hatte.
    """
    # Konvention wie `WorldBuilder.chunk_to_world()`: Chunk (cx, cy) liegt bei
    # cx*CHUNK_SIZE — kein Mittelpunkt-Versatz mehr (Massstab 1:1).
    return godot_to_blender(cx * CHUNK_SIZE, cy * CHUNK_SIZE)


def ring_to_world(ring: list) -> list[Vector]:
    """LoD2-Ring (EPSG:25833, Datei-Koordinaten) -> Blender-Weltkoordinaten.

    Dieselbe Rechnung wie `build_chunks.py::_load_lod2()`: Anker abziehen,
    dann Godot-XZ -> Blender-XY. Kein zweiter Rechenweg — sonst vergleicht man
    am Ende zwei verschiedene Bezugssysteme und wundert sich.
    """
    out = []
    for point in ring:
        wx = float(point[0]) - ANCHOR[0]
        wz = float(point[1]) - ANCHOR[1]
        out.append(godot_to_blender(wx, wz))
    return out


# Der Fluss kommt aus `build_chunks.py` — EINE Quelle. Hier stand ein
# handgespiegeltes Sinusband (`-390 + sin(x*0.0018)*34`), das mit dem echten
# Spree-Verlauf nichts zu tun hatte: die Uebersicht hat damit Wasserflaechen
# eingezeichnet, die es nicht gibt, und die echten weggelassen.
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build_chunks import is_river, river_center_z  # noqa: E402


PLAZA_RADIUS = 92.0


def is_plaza(x: float, z: float) -> bool:
    return math.hypot(x, z) < PLAZA_RADIUS


def load_lod2(bbox=None):
    """Liest die Grundrisse, die in der Spielwelt liegen."""
    if not os.path.exists(DATA):
        log("LoD2-Datei fehlt: %s" % DATA)
        return []
    with open(DATA, "r", encoding="utf-8") as f:
        doc = json.load(f)
    out = []
    for feature in doc.get("features", []):
        ring = ring_to_world(feature["geometry"]["coordinates"][0])
        if len(ring) < 4:
            continue
        # Derselbe Filter wie `build_chunks._load_lod2()` — sonst zeigt das
        # Bild Umrisse, die der Bake bewusst nicht baut (Fluss/Platz), und man
        # sucht beim Vergleich Fehler, die keine sind. Geprueft wird am
        # Bounding-Box-Zentrum, genau wie dort — in GODOT-Koordinaten. Der
        # Ring ist hier schon nach Blender gedreht (y = -z); `is_river()`
        # erwartet Godot-Z und wuerde sonst am Fluss spiegeln (gemessen:
        # 121 statt 119 Gebaeude).
        xs_all = [v.x for v in ring]
        ys_all = [v.y for v in ring]
        mid_x = (min(xs_all) + max(xs_all)) * 0.5
        mid_z = -(min(ys_all) + max(ys_all)) * 0.5
        if is_river(mid_x, mid_z) or is_plaza(mid_x, mid_z):
            continue
        xs = [v.x for v in ring]
        ys = [v.y for v in ring]
        cx, cy = (min(xs) + max(xs)) * 0.5, (min(ys) + max(ys)) * 0.5
        if bbox is not None:
            x0, y0, x1, y1 = bbox
            if not (x0 <= cx <= x1 and y0 <= cy <= y1):
                continue
        # Flaeche (Shoelace) — nur fuer die Statistik
        area = 0.0
        for i in range(len(ring) - 1):
            area += ring[i].x * ring[i + 1].y - ring[i + 1].x * ring[i].y
        out.append({"ring": ring, "center": Vector((cx, cy, 0.0)),
                    "area": abs(area) * 0.5,
                    "height": float(feature["properties"].get("height") or 0.0)})
    return out


def import_chunks(chunk_dir: str):
    """Laedt alle vorhandenen Chunks in die Szene."""
    loaded = 0
    for cy in range(GRID_DIM):
        for cx in range(GRID_DIM):
            path = os.path.join(chunk_dir, "chunk_%d_%d.glb" % (cx, cy))
            if not os.path.exists(path):
                continue
            before = set(bpy.data.objects)
            bpy.ops.import_scene.gltf(filepath=path)
            new = set(bpy.data.objects) - before
            offset = chunk_to_world(cx, cy)
            for ob in new:
                if ob.parent is None:
                    ob.location = ob.location + offset
            loaded += 1
    return loaded


## Hoehe der Umrisse. Ueber dem hoechsten Gebaeude (gemessen 63 m) — denn in
## der Draufsicht verdeckt ein Dach sonst genau den Umriss, den man mit ihm
## vergleichen will. Beim ersten Render lag die Kurve auf z = 0,15 und war
## praktisch unsichtbar.
OUTLINE_Z = 90.0


def add_outlines(buildings) -> None:
    """Legt die LoD2-Ringe als leuchtende Kurven ueber die Daecher.

    Bewusst als Kurve und NICHT als Flaeche: eine deckende Flaeche wuerde die
    gerenderten Daecher verdecken — man will sehen, ob Kante auf Kante liegt.
    """
    mat = bpy.data.materials.new("lod2_outline")
    mat.use_nodes = True
    nt = mat.node_tree
    emission = nt.nodes.new("ShaderNodeEmission")
    emission.inputs["Color"].default_value = (1.0, 0.15, 0.9, 1.0)
    emission.inputs["Strength"].default_value = 3.0
    nt.links.new(emission.outputs["Emission"],
                 nt.nodes["Material Output"].inputs["Surface"])

    for i, b in enumerate(buildings):
        curve = bpy.data.curves.new("lod2_%d" % i, type="CURVE")
        curve.dimensions = "3D"
        curve.bevel_depth = 0.9
        curve.bevel_resolution = 0
        spline = curve.splines.new("POLY")
        spline.points.add(len(b["ring"]) - 1)
        for p, vec in zip(spline.points, b["ring"]):
            p.co = (vec.x, vec.y, OUTLINE_Z, 1.0)
        curve.materials.append(mat)
        ob = bpy.data.objects.new("LoD2_%d" % i, curve)
        bpy.context.collection.objects.link(ob)


def setup_camera(bbox) -> None:
    """Orthografische Draufsicht auf den Bereich."""
    x0, y0, x1, y1 = bbox
    cx, cy = (x0 + x1) * 0.5, (y0 + y1) * 0.5
    span = max(x1 - x0, y1 - y0)
    cam_data = bpy.data.cameras.new("top")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = span * 1.08
    # Clipping: Standard-endet bei 100 m, die Kamera steht aber
    # `max(400, span)` hoch — ohne das war das Bild komplett schwarz.
    cam_data.clip_start = 1.0
    cam_data.clip_end = max(400.0, span) * 4.0
    cam = bpy.data.objects.new("top", cam_data)
    cam.location = Vector((cx, cy, max(400.0, span)))
    cam.rotation_euler = (0.0, 0.0, 0.0)
    bpy.context.collection.objects.link(cam)
    bpy.context.scene.camera = cam


def add_light() -> None:
    sun = bpy.data.lights.new("sun", type="SUN")
    sun.energy = 4.0
    sun.angle = math.radians(3.0)
    ob = bpy.data.objects.new("sun", sun)
    ob.rotation_euler = (math.radians(18), math.radians(12), math.radians(35))
    bpy.context.collection.objects.link(ob)


def bounds(buildings, chunk_dir: str) -> tuple:
    """Bildausschnitt: die LoD2-Gebiete, die tatsaechlich in der Welt liegen."""
    in_world = [b for b in buildings
                if -WORLD_HALF <= b["center"].x <= WORLD_HALF
                and -WORLD_HALF <= b["center"].y <= WORLD_HALF]
    if not in_world:
        return (-WORLD_HALF, -WORLD_HALF, WORLD_HALF, WORLD_HALF), 0
    xs = [v.x for b in in_world for v in b["ring"]]
    ys = [v.y for b in in_world for v in b["ring"]]
    # Etwas Rand, damit die Umrisse nicht am Bildrand kleben.
    pad = 60.0
    x0, x1 = min(xs) - pad, max(xs) + pad
    y0, y1 = min(ys) - pad, max(ys) + pad
    # Auf Chunk-Grenzen einrasten: so ist im Bild sichtbar, welche Chunks laden.
    x0 = math.floor(x0 / CHUNK_SIZE) * CHUNK_SIZE
    y0 = math.floor(y0 / CHUNK_SIZE) * CHUNK_SIZE
    x1 = math.ceil(x1 / CHUNK_SIZE) * CHUNK_SIZE
    y1 = math.ceil(y1 / CHUNK_SIZE) * CHUNK_SIZE
    # Nie ueber den Weltrand hinaus: dort gibt es keine Chunks. Vorher stand
    # der Ausschnitt bei x = -900..600, also 150 m vor der Weltkante — das
    # Bild zeigte eine leere Spalte und man hielt sie fuer fehlende Chunks.
    x0, x1 = max(x0, -WORLD_HALF), min(x1, WORLD_HALF)
    y0, y1 = max(y0, -WORLD_HALF), min(y1, WORLD_HALF)
    return (x0, y0, x1, y1), len(in_world)


def coverage(buildings) -> dict:
    """Wie viel Grundflaeche die LoD2-Haeuser in der Welt bedecken."""
    in_world = [b for b in buildings
                if -WORLD_HALF <= b["center"].x <= WORLD_HALF
                and -WORLD_HALF <= b["center"].y <= WORLD_HALF]
    area = sum(b["area"] for b in in_world)
    world_area = (2 * WORLD_HALF) ** 2
    return {"count": len(in_world), "area_m2": area,
            "share": area / world_area if world_area else 0.0}


def verify_placement(buildings, bbox) -> int:
    """Misst den Abstand jedes LoD2-Grundrisses zum naechsten gebackenen Haus.

    Das ist die Zahl hinter dem Bild: „steht an seinem Platz" heisst, dass der
    Mittelpunkt des echten Grundrisses auf einem gebackenen Gebaeude liegt.
    Ohne Bake (oder mit falschem Bezugssystem) ist der Abstand halbe
    Chunkbreiten gross — genau die 75 m des Versatzfehlers.
    """
    bpy.ops.wm.read_factory_settings(use_empty=True)
    loaded = import_chunks(CHUNK_DIR)
    if loaded == 0:
        log("keine Chunks — Vergleich nicht moeglich")
        return 1
    centers = []
    for ob in bpy.data.objects:
        if ob.type != "MESH" or not ob.name.startswith("B_"):
            continue
        centers.append(ob.matrix_world.translation.copy())
    if not centers:
        log("keine Gebaeude-Nodes gefunden")
        return 1
    dists = []
    for b in buildings:
        c = b["center"]
        # Nur die Grundrisse, die ueberhaupt in der Welt liegen. Die anderen
        # 227 gehoeren zum grossen LoD2-Ausschnitt (4,9 x 3,2 km) und haben
        # hier kein Gegenstueck — sie wuerden den Median auf 465 m heben und
        # den eigentlichen Befund verdecken.
        if abs(c.x) > WORLD_HALF or abs(c.y) > WORLD_HALF:
            continue
        best = min((c.xy - Vector((p.x, p.y))).length for p in centers)
        dists.append(best)
    if not dists:
        log("kein Grundriss in der Welt — Vergleich nicht moeglich")
        return 1
    dists.sort()
    n = len(dists)
    log("Vergleich %d Grundrisse gegen %d gebackene Gebaeude" % (n, len(centers)))
    log("Abstand Grundriss-Mitte -> naechstes Haus: Median %.1f m, "
        "90%% %.1f m, max %.1f m" % (dists[n // 2], dists[int(n * 0.9)], dists[-1]))
    nah = sum(1 for d in dists if d <= 8.0)
    log("innerhalb 8 m: %d von %d (%.0f %%)" % (nah, n, 100.0 * nah / n))
    return 0


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--chunks", default=CHUNK_DIR)
    ap.add_argument("--out", default="/tmp/lod2_overview.png")
    ap.add_argument("--check", action="store_true", help="nur Statistik")
    ap.add_argument("--verify", action="store_true",
                    help="Abstand Grundriss <-> gebackenes Gebaeude messen")
    ap.add_argument("--samples", type=int, default=32)
    args = ap.parse_args(argv)

    buildings = load_lod2()
    if not buildings:
        log("keine LoD2-Grundrisse — Abbruch")
        return 1
    bbox, in_world = bounds(buildings, args.chunks)
    stats = coverage(buildings)
    log("%d Grundrisse, %d in der Spielwelt, %.0f m2 (%.1f %% der %.2f km2)"
        % (len(buildings), stats["count"], stats["area_m2"],
           stats["share"] * 100, (2 * WORLD_HALF) ** 2 / 1e6))
    log("Bildausschnitt: x %.0f..%.0f  y %.0f..%.0f"
        % (bbox[0], bbox[2], bbox[1], bbox[3]))

    if args.check:
        return 0

    if args.verify:
        return verify_placement(buildings, bbox)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    loaded = import_chunks(args.chunks)
    log("Chunks geladen: %d" % loaded)
    if loaded:
        # Eine stille Fehlausrichtung (falsche Achse, falscher Versatz) faellt
        # sonst nur als schwarzes Bild auf. Also die echte Ausdehnung messen.
        lo = Vector((1e9, 1e9, 1e9))
        hi = Vector((-1e9, -1e9, -1e9))
        for ob in bpy.data.objects:
            if ob.type != "MESH":
                continue
            for corner in ob.bound_box:
                w = ob.matrix_world @ Vector(corner)
                for i in range(3):
                    lo[i] = min(lo[i], w[i])
                    hi[i] = max(hi[i], w[i])
        log("Szene-Ausdehnung x %.0f..%.0f  y %.0f..%.0f  z %.0f..%.0f"
            % (lo.x, hi.x, lo.y, hi.y, lo.z, hi.z))
    if loaded == 0:
        log("keine Chunks — erst tools/build_chunks.py laufen lassen")
        return 1
    add_outlines(buildings)
    setup_camera(bbox)
    add_light()

    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = args.samples
    scene.render.resolution_x = 1600
    scene.render.resolution_y = 1600
    scene.render.film_transparent = False
    scene.world = bpy.data.worlds.new("w")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = \
        (0.02, 0.02, 0.03, 1)
    scene.render.filepath = args.out
    bpy.ops.render.render(write_still=True)
    log("geschrieben: %s (%d B)" % (args.out, os.path.getsize(args.out)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
