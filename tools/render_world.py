#!/usr/bin/env python3
"""Laedt die *echten* gebackenen Chunk-GLBs (worlds/chunks/chunk_X_Y.glb) in
Blender und rendert daraus ein Weltbild — als Ersatz fuer einen Godot-Screenshot,
den diese Umgebung mangels GPU nicht erzeugen kann.

Das ist mehr als eine Attrappe: gerendert wird die Geometrie, die auch das Spiel
streamt (gleiche Dateien, gleiche Positionen aus WorldBuilder.chunk_to_world()).
Damit sind Chunk-Bake, Massstab, Parzellierung und Dachlandschaft visuell pruefbar.

Aufruf:
    tools/blender/run_bpy.sh tools/render_world.py -- --focus 4,4 --radius 2
    tools/blender/run_bpy.sh tools/render_world.py -- --focus 0,0 --shot corner
    tools/blender/run_bpy.sh tools/render_world.py -- --check      # nur Statistik
"""
from __future__ import annotations

import argparse
import glob
import math
import os
import sys

import bpy
from mathutils import Vector

# Spiegel von scripts/world/world_builder.gd
CHUNK_SIZE = 150.0
GRID_DIM = 10


def log(msg: str) -> None:
    print("[render_world] %s" % msg, flush=True)


def chunk_to_world(cx: int, cy: int) -> Vector:
    """Godot-Weltkoordinate -> Blender-Koordinate.

    Godot ist Y-up (Boden = XZ-Ebene), Blender ist Z-up (Boden = XY-Ebene).
    Deshalb (x, y, z)_godot -> (x, z, y)_blender.
    """
    half = GRID_DIM * 0.5
    gx = (cx + 0.5 - half) * CHUNK_SIZE
    gz = (cy + 0.5 - half) * CHUNK_SIZE
    return Vector((gx, gz, 0.0))


def reset() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def import_chunks(chunk_dir: str, focus, radius: int, limit: int = 64):
    cx0, cy0 = focus
    loaded, stats = [], {"objects": 0, "tris": 0, "materials": set(), "bytes": 0}
    for dy in range(-radius, radius + 1):
        for dx in range(-radius, radius + 1):
            cx, cy = cx0 + dx, cy0 + dy
            if not (0 <= cx < GRID_DIM and 0 <= cy < GRID_DIM):
                continue
            path = os.path.join(chunk_dir, "chunk_%d_%d.glb" % (cx, cy))
            if not os.path.exists(path):
                continue
            if len(loaded) >= limit:
                continue
            before = set(bpy.data.objects)
            bpy.ops.import_scene.gltf(filepath=path)
            new = set(bpy.data.objects) - before
            offset = chunk_to_world(cx, cy)
            for ob in new:
                if ob.parent is None:
                    # Der glTF-Importor setzt die Y-up->Z-up-Rotation auf die
                    # Wurzel. Wir verschieben die Wurzel nur in der Bodenebene;
                    # die Hoehe kommt aus den importierten Chunk-Daten selbst.
                    ob.location = ob.location + offset
            for ob in new:
                if ob.type == "MESH":
                    stats["objects"] += 1
                    me = ob.data
                    me.calc_loop_triangles()
                    stats["tris"] += len(me.loop_triangles)
                    for mat in me.materials:
                        if mat:
                            stats["materials"].add(mat.name)
            stats["bytes"] += os.path.getsize(path)
            loaded.append((cx, cy, path))
    return loaded, stats


def setup_world(bg=(0.42, 0.50, 0.58, 1.0), strength=0.55):
    world = bpy.data.worlds.new("W")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = bg
    world.node_tree.nodes["Background"].inputs[1].default_value = strength
    bpy.context.scene.world = world


def add_sun(energy=3.2, angle_deg=(58, 0, 40)):
    bpy.ops.object.light_add(type="SUN", location=(200, -300, 500))
    sun = bpy.context.object
    sun.data.energy = energy
    sun.data.angle = math.radians(1.6)
    sun.rotation_euler = tuple(math.radians(a) for a in angle_deg)


def render(path: str, cam_loc, look_at, samples=32, res=(1280, 720), lens=38):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 4
    scene.render.resolution_x, scene.render.resolution_y = res
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = path
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.view_settings.exposure = -0.30

    bpy.ops.object.camera_add(location=cam_loc)
    cam = bpy.context.object
    cam.rotation_euler = (Vector(look_at) - Vector(cam_loc)).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = lens
    scene.camera = cam
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.render.render(write_still=True)
    log("gerendert: %s" % path)


def main(argv=None) -> int:
    argv = argv if argv is not None else (sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    ap = argparse.ArgumentParser()
    ap.add_argument("--chunks", default="worlds/chunks")
    ap.add_argument("--focus", default="4,4", help="Chunk-Koordinate cx,cy")
    ap.add_argument("--radius", type=int, default=2)
    ap.add_argument("--out", default="docs/shots/world_aerial.png")
    ap.add_argument("--samples", type=int, default=32)
    ap.add_argument("--check", action="store_true", help="nur importieren und auszaehlen")
    ap.add_argument("--no-ground", action="store_true")
    args = ap.parse_args(argv)

    focus = tuple(int(v) for v in args.focus.split(","))
    reset()
    setup_world()
    loaded, stats = import_chunks(args.chunks, focus, args.radius)

    if not loaded:
        log("keine Chunks gefunden in %s" % args.chunks)
        return 1

    log("%d Chunks importiert, %d Meshes, %d Dreiecke, %d Materialien, %.1f KiB"
        % (len(loaded), stats["objects"], stats["tris"], len(stats["materials"]),
           stats["bytes"] / 1024.0))
    if stats["objects"] == 0:
        log("FEHLER: GLBs enthalten keine Meshes")
        return 1

    # Sanity-Check: Bounding-Box muss ungefaehr zur Chunk-Groesse passen
    bb_min = Vector((1e9, 1e9, 1e9))
    bb_max = Vector((-1e9, -1e9, -1e9))
    for ob in bpy.data.objects:
        if ob.type != "MESH":
            continue
        for corner in ob.bound_box:
            w = ob.matrix_world @ Vector(corner)
            bb_min = Vector((min(bb_min[i], w[i]) for i in range(3)))
            bb_max = Vector((max(bb_max[i], w[i]) for i in range(3)))
    size = bb_max - bb_min
    log("Bounding-Box: %.1f x %.1f x %.1f m, Zentrum (%.1f, %.1f, %.1f)"
        % (size.x, size.y, size.z, (bb_min.x + bb_max.x) * 0.5,
           (bb_min.y + bb_max.y) * 0.5, (bb_min.z + bb_max.z) * 0.5))

    if args.check:
        return 0

    if not args.no_ground:
        bpy.ops.mesh.primitive_plane_add(size=GRID_DIM * CHUNK_SIZE, location=(0, 0, bb_min.z - 0.15))
        bpy.context.object.name = "ground"
        mat = bpy.data.materials.new("asphalt")
        mat.use_nodes = True
        mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.13, 0.13, 0.14, 1.0)
        mat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.92
        bpy.context.object.data.materials.append(mat)

    add_sun()
    center = (bb_min + bb_max) * 0.5
    span = max(size.x, size.y)
    render(args.out,
           Vector((center.x + span * 0.62, center.y - span * 0.72, span * 0.46)),
           Vector((center.x, center.y, bb_max.z * 0.25)),
           samples=args.samples,
           lens=40)
    return 0


if __name__ == "__main__":
    sys.exit(main())
