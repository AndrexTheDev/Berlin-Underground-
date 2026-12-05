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
    loaded, stats = [], {"objects": 0, "tris": 0, "materials": set(), "bytes": 0,
                         "textured": 0, "normal_mapped": 0, "images": set(),
                         "missing_images": set()}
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
                            _collect_texture_stats(mat, stats)
            stats["bytes"] += os.path.getsize(path)
            loaded.append((cx, cy, path))
    return loaded, stats


def _collect_texture_stats(mat, stats) -> None:
    """Zaehlt Materialien mit echter Bildtextur/Normalmap.

    Der glTF-Import baut ein Principled-BSDF und schiebt bei Normalmaps einen
    eigenen NORMAL_MAP-Node dazwischen. Deshalb wird nicht der Node-Typ
    geprueft, sondern ob am BSDF-Eingang "Base Color" bzw. "Normal" ueberhaupt
    ein Bild haengt (rekursiv durch die Node-Kette).
    """
    if not mat.use_nodes or mat.node_tree is None:
        return
    nt = mat.node_tree
    principled = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
    if principled is None:
        return

    def _images_behind(socket_name):
        found = set()
        stack = []
        if socket_name in principled.inputs:
            stack = [(l.from_node, l.from_socket) for l in principled.inputs[socket_name].links]
        seen = set()
        while stack:
            node, sock = stack.pop()
            if node.name in seen:
                continue
            seen.add(node.name)
            if node.type == "TEX_IMAGE" and node.image is not None:
                found.add(node.image)
            for inp in node.inputs:
                for link in inp.links:
                    stack.append((link.from_node, link.from_socket))
        return found

    albedo_imgs = _images_behind("Base Color")
    normal_imgs = _images_behind("Normal")
    if albedo_imgs:
        stats["textured"] += 1
    if normal_imgs:
        stats["normal_mapped"] += 1
    for img in albedo_imgs | normal_imgs:
        stats["images"].add(img.name)
        # Der glTF-Importor packt externe PNGs ein; size == 0 heisst, dass die
        # Datei nicht gefunden wurde.
        if img.size[0] == 0:
            stats["missing_images"].add(img.name)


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
    ap.add_argument("--closeup", action="store_true",
                    help="Nahaufnahme (Kamerahoehe 12 m, Blick auf ein Gebaeude) "
                         "damit Texturdetails nicht im Mipmap-Mittel verschwinden")
    ap.add_argument("--closeup-target", default="", help="Meschname fuer die Nahaufnahme")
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
    log("Texturen: %d Meshes mit Albedo-, %d mit Normalmap, %d Bilder (%s)"
        % (stats["textured"], stats["normal_mapped"], len(stats["images"]),
           ", ".join(sorted(stats["images"])) or "-"))
    if stats["missing_images"]:
        log("FEHLER: Bilder ohne Daten (externer Pfad nicht gefunden): %s"
            % ", ".join(sorted(stats["missing_images"])))
        return 1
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

    if args.closeup:
        target = None
        if args.closeup_target:
            target = bpy.data.objects.get(args.closeup_target)
        if target is None:
            # groesstes Gebaeude im Blickfeld waehlen (Bodenplatte ausnehmen)
            best = 0.0
            for ob in bpy.data.objects:
                if ob.type != "MESH" or ob.name.lower().startswith(("ground", "plane")):
                    continue
                dim = ob.dimensions
                vol = dim.x * dim.y * dim.z
                if vol > best:
                    best, target = vol, ob
        if target is None:
            log("FEHLER: kein Zielgebaeude fuer --closeup gefunden")
            return 1
        tc = target.matrix_world.translation
        dim = target.dimensions
        log("Nahaufnahme: %s (%.1f x %.1f x %.1f m) bei (%.1f, %.1f, %.1f)"
            % (target.name, dim.x, dim.y, dim.z, tc.x, tc.y, tc.z))
        # Kamera ~1.4x Gebaeudebreite entfernt, leicht erhoeht, auf Fassade
        # gerichtet: so ist eine Texturkachel (2-8 m) viele Pixel breit.
        dist = max(dim.x, dim.y) * 1.5 + 6.0
        render(args.out,
               Vector((tc.x + dist * 0.45, tc.y - dist, max(9.0, dim.z * 0.55))),
               Vector((tc.x, tc.y, min(dim.z * 0.45, 14.0))),
               samples=args.samples,
               lens=52)
        return 0

    render(args.out,
           Vector((center.x + span * 0.62, center.y - span * 0.72, span * 0.46)),
           Vector((center.x, center.y, bb_max.z * 0.25)),
           samples=args.samples,
           lens=40)
    return 0


if __name__ == "__main__":
    sys.exit(main())
