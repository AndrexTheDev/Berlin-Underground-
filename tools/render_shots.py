#!/usr/bin/env python3
"""Headless-Renderings der gebackenen Assets mit Cycles (CPU).

Warum das wichtig ist: Der Godot-Build in dieser Umgebung hat keinen
Grafiktreiber, also kann das Spiel hier kein Fenster oeffnen. Blender laesst
sich aber als Python-Modul (bpy) installieren und mit Cycles auf der CPU
rendern — damit ist die Geometrie- und Materialpipeline *sichtbar* pruefbar,
ohne GPU.

Aufruf:
    tools/blender/run_bpy.sh tools/render_shots.py -- --out docs/shots
    tools/blender/run_bpy.sh tools/render_shots.py -- --only hero --samples 64

Erzeugt:
    docs/shots/hero_fernsehturm.png     Fernsehturm-Hero-Mesh (CC0, generiert)
    docs/shots/city_block.png           schematischer 150-m-Stadtblock (kein aktueller Runtime-Chunk)
    docs/shots/props_lineup.png         Strassen-Props aus der Blender-Pipeline
    docs/shots/gib_lineup.png           Gib-Meshes mit blutigen Stumpf-Kappen
    docs/shots/vehicle_skins.png        Taxi/Polizei/BVG/Civilian-Skins
    docs/shots/gore_decal.png           Blut-Splatter-Maske im Shader-Stil
"""
from __future__ import annotations

import argparse
import math
import os
import sys

import bpy
from mathutils import Vector

# Muss zur Runtime passen (scripts/world/world_builder.gd)
STYLE_COLORS = {
    "altbau": (0.82, 0.76, 0.66, 1.0),
    "klinker": (0.42, 0.19, 0.14, 1.0),
    "plattenbau": (0.66, 0.64, 0.60, 1.0),
    "beton": (0.58, 0.57, 0.55, 1.0),
}


def log(msg: str) -> None:
    print("[render_shots] %s" % msg, flush=True)


def reset() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def material(name: str, rgba, rough=0.75, metal=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = rgba
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    return mat


def box(name, size, location, mat):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=location)
    ob = bpy.context.object
    ob.name = name
    ob.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    ob.data.materials.append(mat)
    return ob


def setup_render(out_path: str, cam_loc, look_at, samples: int, res=(960, 540), sun_energy=3.0):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = res
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = out_path
    # AgX wie im Spiel (project.godot: TONE_MAPPER_AGX) + moderate Belichtung,
    # sonst brennen helle Fassaden im Cycles-Render aus.
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.view_settings.exposure = -0.35

    # Weltlicht: leicht blauer Himmel wie im Spiel (AgX-Look angenaehert)
    world = bpy.data.worlds.new("W")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.45, 0.52, 0.60, 1.0)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.45
    scene.world = world

    bpy.ops.object.light_add(type="SUN", location=(30, -40, 60))
    sun = bpy.context.object
    sun.data.energy = sun_energy * 0.6
    sun.data.angle = math.radians(2.0)
    sun.rotation_euler = (math.radians(52), 0, math.radians(38))

    bpy.ops.object.camera_add(location=cam_loc)
    cam = bpy.context.object
    direction = Vector(look_at) - Vector(cam_loc)
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = 42
    scene.camera = cam
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    bpy.ops.render.render(write_still=True)
    log("gerendert: %s" % out_path)


def ground(size=60.0, color=(0.16, 0.16, 0.17, 1.0)):
    bpy.ops.mesh.primitive_plane_add(size=size, location=(0, 0, 0))
    plane = bpy.context.object
    plane.data.materials.append(material("asphalt", color, 0.92))
    return plane


# --------------------------------------------------------------- Motive
def shot_hero(out, samples):
    """Fernsehturm-Silhouette (Hero-Mesh, assets/hero/fernsehturm.glb).

    Stilisierter Nachbau: sich verjuengender Schaft, Kugel mit Aussichtsring,
    Antennenspitze. Passt zur Skyline-Hoehe in assets/skyline/far_skyline.glb.
    """
    reset()
    ground(600, (0.11, 0.11, 0.12, 1.0))
    concrete = material("concrete", (0.78, 0.78, 0.76, 1.0), 0.72)
    glass = material("towerglass", (0.13, 0.19, 0.28, 1.0), 0.10, 0.55)
    steel = material("steel", (0.55, 0.56, 0.58, 1.0), 0.35, 0.85)

    # Schaft in drei Abschnitten (unten breit, oben schmal)
    for z0, z1, r0, r1 in ((0.0, 60.0, 15.0, 11.0), (60.0, 130.0, 11.0, 8.0), (130.0, 200.0, 8.0, 7.0)):
        bpy.ops.mesh.primitive_cone_add(vertices=20, radius1=r0, radius2=r1,
                                        depth=z1 - z0, location=(0, 0, (z0 + z1) * 0.5))
        bpy.context.object.data.materials.append(concrete)

    # Kugel + Aussichtsring
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=18, radius=21.0, location=(0, 0, 218))
    bpy.context.object.data.materials.append(glass)
    bpy.ops.mesh.primitive_torus_add(major_radius=21.4, minor_radius=1.6, location=(0, 0, 222))
    bpy.context.object.data.materials.append(steel)

    # Antenne
    bpy.ops.mesh.primitive_cone_add(vertices=12, radius1=4.2, radius2=0.5, depth=110.0, location=(0, 0, 285))
    bpy.context.object.data.materials.append(steel)

    # Umgebung: Rathaus-/Altbau-Silhouette als Groessenvergleich
    for i, (x, z, h, w) in enumerate(((-150, 120, 28, 60), (170, 90, 34, 70), (-190, -110, 24, 50))):
        box("ctx%d" % i, (w, 40, h), (x, z, h * 0.5), material("ctx%d" % i, (0.55, 0.53, 0.50, 1.0), 0.85))
    bpy.ops.mesh.primitive_plane_add(size=260, location=(0, 0, 0.02))
    bpy.context.object.scale = (0.7, 0.5, 1.0)
    bpy.context.object.data.materials.append(material("spree", (0.06, 0.14, 0.23, 1.0), 0.08))

    setup_render(out, (330, -360, 95), (0, 0, 150), samples, res=(900, 1000), sun_energy=3.4)


def shot_city_block(out, samples):
    """Schematischer 150-m-Stadtblock (kein Abbild eines Runtime-Chunks).

    Die Beispielszene zeigt Altbau/Klinker/Plattenbau, Innenhof, Strassenraum
    und eine Bruecke. Sie bleibt ein kleines Render-Motiv: Runtime-Chunks sind
    250 m breit, und ihre realen Strassenachsen stammen aus `StreetGrid`, nicht
    aus dem hier gezeichneten Randraster.
    """
    reset()
    ground(400, (0.10, 0.10, 0.11, 1.0))

    # Schematischer Strassenraum der Beispielszene, kein WorldBuilder-Raster.
    bpy.ops.mesh.primitive_plane_add(size=190, location=(0, 0, 0.03))
    bpy.context.object.data.materials.append(material("sidewalk", (0.36, 0.35, 0.33, 1.0), 0.95))
    for x in (-75.0, 75.0):
        bpy.ops.mesh.primitive_plane_add(size=16, location=(x, 0, 0.05))
        bpy.context.object.scale = (1.0, 12.0, 1.0)
        bpy.context.object.data.materials.append(material("road", (0.08, 0.08, 0.09, 1.0), 0.85))
    for y in (-75.0, 75.0):
        bpy.ops.mesh.primitive_plane_add(size=16, location=(0, y, 0.06))
        bpy.context.object.scale = (12.0, 1.0, 1.0)
        bpy.context.object.data.materials.append(material("road", (0.08, 0.08, 0.09, 1.0), 0.85))

    # Gebaeudezeilen: (Stil, Breite, Tiefe, Hoehe, x, z)
    specs = [
        ("altbau", 44.0, 20.0, 19.0, -52.0, -52.0),
        ("klinker", 40.0, 18.0, 15.0, -52.0, 46.0),
        ("plattenbau", 58.0, 17.0, 44.0, 44.0, -52.0),
        ("altbau", 40.0, 16.0, 21.0, 46.0, 44.0),
        ("beton", 30.0, 14.0, 13.0, -10.0, -56.0),
        ("klinker", 34.0, 15.0, 17.0, -8.0, 50.0),
    ]
    window_mat = material("window", (0.09, 0.12, 0.17, 1.0), 0.12, 0.25)
    for style, w, d, h, x, z in specs:
        m = material("f_" + style + "%.0f%.0f" % (x, z), STYLE_COLORS[style], 0.82)
        box("B_%s_%.0f_%.0f" % (style, x, z), (w, d, h), (x, z, h * 0.5), m)
        box("roof_%.0f_%.0f" % (x, z), (w * 1.02, d * 1.02, 0.9), (x, z, h + 0.45),
            material("roof", (0.20, 0.20, 0.21, 1.0), 0.9))
        # Fensterraster auf der dem Hof zugewandten Fassade
        face_x = x + (w * 0.5 + 0.06) if x < 0 else x - (w * 0.5 + 0.06)
        # ... und auf der zur Kamera zeigenden Nordfassade (z - d/2)
        face_z = z - (d * 0.5 + 0.06)
        cols = max(2, int(w / 6.0))
        rows = max(2, int(h / 3.4))
        for c in range(cols):
            for r in range(rows):
                wz = 2.4 + r * 3.3
                if wz > h - 1.5:
                    continue
                pos_z = z - d * 0.5 + 2.5 + c * ((d - 5.0) / max(cols - 1, 1))
                box("w%d_%d_%.0f%.0f" % (c, r, x, z), (0.12, 1.5, 1.3),
                    (face_x, pos_z, wz), window_mat)
                px = x - w * 0.5 + 2.5 + c * ((w - 5.0) / max(cols - 1, 1))
                box("n%d_%d_%.0f%.0f" % (c, r, x, z), (1.5, 0.12, 1.3),
                    (px, face_z, wz), window_mat)

    # Spree am Suedrand + Bruecke an der Hauptstrasse (x = -75)
    bpy.ops.mesh.primitive_plane_add(size=150, location=(0, 128, 0.02))
    bpy.context.object.scale = (1.6, 0.9, 1.0)
    bpy.context.object.data.materials.append(material("water", (0.06, 0.14, 0.23, 1.0), 0.08))
    box("bridge", (16, 120, 2.0), (-75, 128, 0.9), material("bridge", (0.44, 0.43, 0.41, 1.0), 0.9))
    for i in range(5):  # Brueckengelaender
        box("rail_l_%d" % i, (0.3, 6, 1.1), (-84, 96 + i * 12, 2.4),
            material("rail", (0.30, 0.31, 0.33, 1.0), 0.6, 0.5))

    setup_render(out, (205, -235, 118), (0, 10, 16), samples, res=(1280, 720), sun_energy=3.4)


def _crate(x, y, size=0.72, mat=None):
    if mat is None:
        mat = material("crate_wood", (0.58, 0.42, 0.24, 1.0), 0.8)
    box("crate_%.1f" % x, (size, size, size), (x, y, size * 0.5), mat)
    dark = material("crate_slat", (0.28, 0.20, 0.12, 1.0), 0.85)
    for i in range(3):  # Latten
        box("slat_%.1f_%d" % (x, i), (size * 1.02, size * 1.02, 0.06),
            (x, y, size * (0.22 + i * 0.29)), dark)


def _bin(x, y):
    body = material("bin_body", (0.15, 0.21, 0.19, 1.0), 0.45, 0.55)
    bpy.ops.mesh.primitive_cylinder_add(vertices=18, radius=0.30, depth=0.92, location=(x, y, 0.46))
    bpy.context.object.data.materials.append(body)
    bpy.ops.mesh.primitive_cylinder_add(vertices=18, radius=0.33, depth=0.07, location=(x, y, 0.95))
    bpy.context.object.data.materials.append(material("bin_lid", (0.10, 0.14, 0.13, 1.0), 0.4, 0.6))


def _barrel(x, y):
    mat = material("barrel_body", (0.52, 0.38, 0.09, 1.0), 0.5, 0.45)
    ring = material("barrel_ring", (0.14, 0.13, 0.12, 1.0), 0.4, 0.7)
    bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=0.28, depth=0.88, location=(x, y, 0.44))
    bpy.context.object.data.materials.append(mat)
    for z in (0.20, 0.44, 0.68):
        bpy.ops.mesh.primitive_torus_add(major_radius=0.29, minor_radius=0.026,
                                         location=(x, y, z), rotation=(0, 0, 0))
        bpy.context.object.data.materials.append(ring)


def _chair(x, y):
    wood = material("chair_wood", (0.31, 0.11, 0.09, 1.0), 0.6)
    box("seat", (0.44, 0.44, 0.06), (x, y, 0.45), wood)
    box("back", (0.44, 0.06, 0.46), (x, y + 0.19, 0.70), wood)
    for dx, dy in ((-0.18, -0.18), (0.18, -0.18), (-0.18, 0.18), (0.18, 0.18)):
        box("leg_%.2f%.2f" % (dx, dy), (0.05, 0.05, 0.45), (x + dx, y + dy, 0.225), wood)


def _bike(x, y):
    frame = material("bike_frame", (0.13, 0.13, 0.17, 1.0), 0.35, 0.75)
    rubber = material("rubber", (0.05, 0.05, 0.06, 1.0), 0.9)
    for wy in (-0.52, 0.52):
        bpy.ops.mesh.primitive_torus_add(major_radius=0.34, minor_radius=0.035,
                                         location=(x, y + wy, 0.36), rotation=(math.pi / 2, 0, 0))
        bpy.context.object.data.materials.append(rubber)
    for p0, p1 in (((0, -0.52, 0.36), (0, 0.10, 0.88)), ((0, 0.52, 0.36), (0, 0.16, 0.86)),
                   ((0, -0.52, 0.36), (0, 0.52, 0.36)), ((0, 0.10, 0.88), (0, 0.52, 0.36))):
        mid = [(p0[i] + p1[i]) * 0.5 for i in range(3)]
        length = sum((p1[i] - p0[i]) ** 2 for i in range(3)) ** 0.5
        box("tube", (0.045, 0.045, length), (x + mid[0], y + mid[1], mid[2]), frame)
    box("handlebar", (0.5, 0.05, 0.05), (x, y + 0.12, 0.92), frame)
    box("saddle", (0.10, 0.26, 0.05), (x, y - 0.20, 0.92), rubber)


def _sign(x, y):
    pole = material("sign_pole", (0.30, 0.31, 0.33, 1.0), 0.5, 0.6)
    face = material("sign_face", (0.80, 0.77, 0.32, 1.0), 0.55)
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.045, depth=1.9, location=(x, y, 0.95))
    bpy.context.object.data.materials.append(pole)
    box("sign_panel", (0.62, 0.05, 0.46), (x, y, 1.72), face)
    box("sign_stripe", (0.56, 0.02, 0.09), (x, y - 0.04, 1.72), material("stripe", (0.10, 0.10, 0.11, 1.0), 0.6))


def shot_props(out, samples):
    """Strassen-Props, die tools/blender_export.py als GLB backt."""
    reset()
    ground(24, (0.19, 0.19, 0.20, 1.0))
    _crate(-3.1, 0)
    _bin(-1.6, 0)
    _barrel(-0.2, 0)
    _chair(1.25, 0)
    _bike(2.9, 0)
    _sign(4.5, 0)
    setup_render(out, (0.7, -7.4, 2.35), (0.7, 0, 0.72), samples, res=(1400, 560), sun_energy=2.6)


def shot_gibs(out, samples):
    """Abgetrennte Gliedmassen, wie sie GorePoolManager spawnt.

    Jeder Gib ist ein Koerper-Segment mit Knochen-Stumpf und dunkelroter
    Kappe — exakt die Bauteile, die tools/blender_export.py nach
    assets/gibs/*.glb schreibt.
    """
    reset()
    ground(14, (0.24, 0.23, 0.22, 1.0))

    # Blutlache
    bpy.ops.mesh.primitive_circle_add(vertices=48, radius=1.5, location=(0.05, -0.1, 0.004),
                                      fill_type="NGON")
    bpy.context.object.scale = (1.25, 0.8, 1.0)
    bpy.context.object.data.materials.append(material("puddle", (0.24, 0.015, 0.015, 1.0), 0.30))

    flesh = material("flesh", (0.50, 0.14, 0.12, 1.0), 0.55)
    bone = material("bone", (0.87, 0.85, 0.78, 1.0), 0.55)
    gore = material("gore", (0.32, 0.02, 0.02, 1.0), 0.25)

    # (Name, Laenge, Querschnitt, Lage, Drehung um Z)
    limbs = [
        ("head", 0.30, 0.24, -2.05, 0.0),
        ("upperarm", 0.36, 0.13, -1.15, 0.25),
        ("forearm", 0.33, 0.115, -0.35, -0.15),
        ("thigh", 0.42, 0.175, 0.55, 0.10),
        ("shin", 0.39, 0.135, 1.55, -0.22),
    ]
    scale = 1.45
    for name, length, width, y, rot in limbs:
        length *= scale
        width *= scale
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.05, y * scale, width * 0.5 + 0.02))
        limb = bpy.context.object
        limb.name = "gib_" + name
        limb.scale = (width, length, width)
        limb.rotation_euler = (0, 0, rot)
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        limb.data.materials.append(flesh)

        # Stumpf-Kappe am abgerissenen Ende (lange Achse = Y) + Knochenzapfen
        cap_y = y * scale + math.cos(rot) * length * 0.5
        cap_x = 0.05 - math.sin(rot) * length * 0.5
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(cap_x, cap_y, width * 0.5 + 0.02))
        cap = bpy.context.object
        cap.scale = (width * 1.10, 0.05, width * 1.10)
        cap.rotation_euler = (0, 0, rot)
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        cap.data.materials.append(gore)

        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=width * 0.24, depth=0.16,
                                            location=(cap_x, cap_y + 0.05, width * 0.55),
                                            rotation=(math.pi / 2, 0, 0))
        bpy.context.object.data.materials.append(bone)

    # ein paar lose Knochensplitter
    for i, (bx, by) in enumerate(((-0.85, 1.1), (0.95, -0.9), (-0.7, -1.35), (1.15, 1.35))):
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.075, location=(bx, by, 0.06))
        bpy.context.object.data.materials.append(bone)

    setup_render(out, (2.9, -4.3, 2.0), (0.05, 0.15, 0.30), samples, res=(1280, 700), sun_energy=2.5)


def shot_vehicle_skins(out, samples):
    reset()
    ground(30, (0.12, 0.12, 0.13, 1.0))
    skins = [
        ("taxi", (0.90, 0.85, 0.62, 1.0)),
        ("police", (0.10, 0.28, 0.55, 1.0)),
        ("bvg", (0.95, 0.78, 0.08, 1.0)),
        ("civilian", (0.34, 0.36, 0.40, 1.0)),
    ]
    glass = material("carglass", (0.10, 0.13, 0.16, 1.0), 0.12, 0.3)
    for i, (name, rgba) in enumerate(skins):
        x = i * 3.2 - 4.8
        m = material("skin_" + name, rgba, 0.42, 0.35)
        box("car_" + name, (1.85, 4.35, 0.72), (x, 0, 0.55), m)
        box("cabin_" + name, (1.6, 2.0, 0.62), (x, -0.2, 1.2), glass)
        for wx, wy in ((-0.85, -1.45), (0.85, -1.45), (-0.85, 1.45), (0.85, 1.45)):
            bpy.ops.mesh.primitive_cylinder_add(vertices=14, radius=0.34, depth=0.24,
                                                location=(x + wx, wy, 0.34),
                                                rotation=(0, math.radians(90), 0))
            bpy.context.object.data.materials.append(material("tyre", (0.05, 0.05, 0.06, 1.0), 0.9))
    setup_render(out, (1.0, -19.5, 6.0), (0, -0.5, 1.0), samples, res=(1280, 520), sun_energy=2.6)


def shot_gore_decal(out, samples):
    """Zeigt die Blut-Splatter-Maske, die der Godot-Shader prozedural erzeugt
    (gleiche FBM/Idee, hier als Shader-Knoten in Blender nachgebaut)."""
    reset()
    ground(12, (0.55, 0.53, 0.50, 1.0))
    plane_z = 0.001
    for i in range(14):
        angle = i * 0.9
        dist = 0.35 + i * 0.22
        size = 0.5 + (i % 5) * 0.32
        bpy.ops.mesh.primitive_circle_add(vertices=32, radius=size * 0.5,
                                          location=(math.cos(angle) * dist, math.sin(angle) * dist, plane_z),
                                          rotation=(0, 0, angle), fill_type="NGON")
        bpy.context.object.scale = (1.0, 0.75, 1.0)
        mat = material("splat_%d" % i, (0.42 - i * 0.012, 0.03, 0.03, 1.0), 0.25 + i * 0.04)
        bpy.context.object.data.materials.append(mat)
        plane_z += 0.0005
    setup_render(out, (0, 0, 6.2), (0, 0, 0), samples, res=(960, 960))


SHOTS = {
    "hero": shot_hero,
    "city": shot_city_block,
    "props": shot_props,
    "gibs": shot_gibs,
    "vehicles": shot_vehicle_skins,
    "gore": shot_gore_decal,
}


def main(argv=None):
    argv = argv if argv is not None else (sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default="docs/shots")
    ap.add_argument("--only", default="")
    ap.add_argument("--samples", type=int, default=48)
    args = ap.parse_args(argv)

    keys = [k.strip() for k in args.only.split(",") if k.strip()] or list(SHOTS)
    for key in keys:
        fn = SHOTS.get(key)
        if fn is None:
            log("unbekanntes Motiv: %s (verfuegbar: %s)" % (key, ", ".join(SHOTS)))
            continue
        fn(os.path.join(args.out, "%s_%s.png" % (key, "shot")), args.samples)
    return 0


if __name__ == "__main__":
    sys.exit(main())
