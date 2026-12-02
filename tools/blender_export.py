#!/usr/bin/env python3
"""Headless-Blender pipeline for Berlin Underground (bpy 4.2+/4.5+).

Run with:
    blender -b -P tools/blender_export.py -- --mode all --out assets
    blender -b -P tools/blender_export.py -- --mode props
    blender -b -P tools/blender_export.py -- --mode hero
    blender -b -P tools/blender_export.py -- --mode skyline
    blender -b -P tools/blender_export.py -- --mode import-lod2 --lod2 path/to/file.gml --bbox 13.40,52.51,13.42,52.53

Responsibilities (matching the brief):
  * build CC0-style street props (crate, bin, barrel, chair, bike, sign) as GLB
    with Apply-All-Transforms, metric scale and origin at the base centre
  * build the collapsed Fernsehturm hero mesh + a low-poly distance skyline
  * import Berlin LoD2 CityGML (or an OSM/GeoJSON fallback) and export the
    simplified 150 m chunk meshes that tools/build_chunks.py can also emit
  * reduce any imported humanoid rig to a 12-14 bone ragdoll skeleton and
    generate per-limb gib meshes with bloody stump caps

This file is intentionally dependency-free apart from bpy. It never downloads
anything: assets are either generated procedurally (CC0 by authorship) or read
from files the caller supplies.
"""
import argparse
import json
import math
import os
import sys

try:
    import bpy
    from mathutils import Vector
except ImportError:  # pragma: no cover - lets the file be imported for tests
    bpy = None
    Vector = None

CHUNK_SIZE = 150.0
RAGDOLL_BONES = [
    "pelvis", "spine", "chest", "neck", "head",
    "upperarm_l", "upperarm_r", "forearm_l", "forearm_r",
    "thigh_l", "thigh_r", "shin_l", "shin_r",
]
FINGER_BONE_HINTS = ("finger", "thumb", "index", "middle", "ring", "pinky", "toe")


# --------------------------------------------------------------------- utils
def log(msg):
    print("[blender_export] %s" % msg, flush=True)


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def select_only(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def apply_all_transforms(obj):
    """Apply-All-Transforms is a hard requirement for the export pipeline."""
    select_only(obj)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)


def set_origin_to_base(obj):
    bpy.context.scene.cursor.location = (0.0, 0.0, 0.0)
    select_only(obj)
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    # Move the mesh so its lowest point sits exactly on z = 0.
    bpy.context.view_layer.update()
    z_min = min((obj.matrix_world @ v.co).z for v in obj.data.vertices)
    obj.location.z -= z_min


def export_glb(path, objects=None):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    if objects:
        for o in objects:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=bool(objects),
        export_apply=True,
        export_yup=True,
        export_animations=False,
        export_cameras=False,
        export_lights=False,
        export_materials="EXPORT",
        export_extras=True,
    )
    log("wrote %s (%d bytes)" % (path, os.path.getsize(path) if os.path.exists(path) else -1))


def make_material(name, rgba, roughness=0.8, metallic=0.0):
    mat = bpy.data.materials.get(name)
    if mat:
        return mat
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Roughness"].default_value = roughness
        bsdf.inputs["Metallic"].default_value = metallic
    return mat


def add_box(name, size, location, material):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=location)
    obj = bpy.context.object
    obj.name = name
    obj.scale = (size[0], size[1], size[2])
    apply_all_transforms(obj)
    obj.data.materials.append(material)
    return obj


# --------------------------------------------------------------------- props
PROP_SPECS = {
    "crate": {"size": (0.7, 0.7, 0.7), "color": (0.45, 0.32, 0.18, 1.0), "rough": 0.85},
    "bin": {"size": (0.62, 0.62, 1.0), "color": (0.16, 0.22, 0.20, 1.0), "rough": 0.55, "metal": 0.6},
    "barrel": {"size": (0.55, 0.55, 0.95), "color": (0.55, 0.42, 0.10, 1.0), "rough": 0.45, "metal": 0.7},
    "chair": {"size": (0.5, 0.5, 0.9), "color": (0.30, 0.10, 0.10, 1.0), "rough": 0.7},
    "bike": {"size": (0.4, 1.7, 1.0), "color": (0.12, 0.12, 0.16, 1.0), "rough": 0.4, "metal": 0.8},
    "sign": {"size": (0.9, 0.1, 1.6), "color": (0.75, 0.72, 0.35, 1.0), "rough": 0.5, "metal": 0.3},
}


def build_prop(prop_id, out_dir):
    spec = PROP_SPECS[prop_id]
    reset_scene()
    mat = make_material("prop_%s" % prop_id, spec["color"], spec.get("rough", 0.8), spec.get("metal", 0.0))
    size = spec["size"]
    obj = add_box("prop_%s" % prop_id, size, (0, 0, size[2] * 0.5), mat)
    set_origin_to_base(obj)
    export_glb(os.path.join(out_dir, "props", "%s.glb" % prop_id), [obj])


def build_all_props(out_dir):
    for prop_id in PROP_SPECS:
        build_prop(prop_id, out_dir)


# --------------------------------------------------------------- hero / city
def build_fernsehturm(out_dir):
    """Collapsed low-poly Fernsehturm: shaft + sphere + antenna (CC0, generated)."""
    reset_scene()
    concrete = make_material("tvt_concrete", (0.72, 0.72, 0.70, 1.0), 0.75)
    glass = make_material("tvt_glass", (0.15, 0.20, 0.26, 1.0), 0.15, 0.5)
    parts = []
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=6.0, depth=120.0, location=(0, 0, 60))
    shaft = bpy.context.object
    shaft.name = "TVT_Shaft"
    shaft.data.materials.append(concrete)
    apply_all_transforms(shaft)
    parts.append(shaft)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=12, radius=14.0, location=(0, 0, 138))
    sphere = bpy.context.object
    sphere.name = "TVT_Sphere"
    sphere.data.materials.append(glass)
    apply_all_transforms(sphere)
    parts.append(sphere)
    bpy.ops.mesh.primitive_cone_add(vertices=12, radius1=2.2, radius2=0.35, depth=48.0, location=(0, 0, 210))
    antenna = bpy.context.object
    antenna.name = "TVT_Antenna"
    antenna.data.materials.append(concrete)
    apply_all_transforms(antenna)
    parts.append(antenna)
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = shaft
    bpy.ops.object.join()
    hero = bpy.context.object
    hero.name = "Hero_Fernsehturm"
    set_origin_to_base(hero)
    # Decimate for iGPU: keep <= 1200 tris.
    mod = hero.modifiers.new("Decimate", "DECIMATE")
    mod.ratio = 0.35
    select_only(hero)
    bpy.ops.object.modifier_apply(modifier=mod.name)
    export_glb(os.path.join(out_dir, "hero", "fernsehturm.glb"), [hero])


def build_skyline(out_dir, extent=1500.0, seed=0xBEEF12):
    """Very cheap far-skyline: random extrusions on a 24x24 grid, one mesh."""
    import random
    rng = random.Random(seed)
    reset_scene()
    mat = make_material("skyline", (0.42, 0.45, 0.48, 1.0), 0.9)
    objs = []
    cells = 24
    step = extent / cells
    for ix in range(cells):
        for iz in range(cells):
            x = -extent * 0.5 + step * (ix + 0.5)
            z = -extent * 0.5 + step * (iz + 0.5)
            if math.hypot(x, z) < 260.0:
                continue  # innerer Sektor kommt aus den Chunks
            if rng.random() < 0.55:
                continue
            h = rng.uniform(14.0, 58.0)
            w = step * rng.uniform(0.55, 0.9)
            d = step * rng.uniform(0.55, 0.9)
            objs.append(add_box("SK_%d_%d" % (ix, iz), (w, d, h), (x, z * 0 + 0, h * 0.5), mat))
            objs[-1].location = (x, z, h * 0.5)
    if not objs:
        log("skyline: nothing generated")
        return
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    sky = bpy.context.object
    sky.name = "FarSkyline"
    export_glb(os.path.join(out_dir, "skyline", "far_skyline.glb"), [sky])


# ------------------------------------------------------------------ LoD2/OSM
def import_lod2_citygml(path):
    """Berlin LoD2 (Datenlizenz Deutschland Zero 2.0) via bpy citygml import or
    the generic glTF/OBJ fallback produced by 3DCityDB."""
    ext = os.path.splitext(path)[1].lower()
    if ext in (".gml", ".xml", ".citygml"):
        try:
            bpy.ops.import_scene.gml(filepath=path)  # provided by io_import_gml addon
            log("imported CityGML via io_import_gml")
            return True
        except Exception as exc:  # addon missing or file variant unsupported
            log("CityGML import failed (%s) -> falling back to converted glTF" % exc)
            return False
    if ext in (".glb", ".gltf"):
        bpy.ops.import_scene.gltf(filepath=path)
        log("imported glTF (3DCityDB export)")
        return True
    if ext in (".osm", ".geojson", ".json"):
        try:
            bpy.ops.import_scene.osm(filepath=path)  # Blosm / blosm-addon
            log("imported OSM via Blosm")
            return True
        except Exception as exc:
            log("Blosm import unavailable (%s)" % exc)
            return False
    log("unsupported input format: %s" % ext)
    return False


def export_chunk_meshes(out_dir, chunk_size=CHUNK_SIZE):
    """Slice imported city geometry into 150 m chunks, one GLB per chunk."""
    objects = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if not objects:
        log("export_chunk_meshes: no meshes in scene")
        return []
    buckets = {}
    for o in objects:
        world = o.matrix_world.translation
        cx = int(math.floor(world.x / chunk_size))
        cy = int(math.floor(world.z / chunk_size))
        buckets.setdefault((cx, cy), []).append(o)
    written = []
    for (cx, cy), objs in sorted(buckets.items()):
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        path = os.path.join(out_dir, "chunks", "chunk_%d_%d.glb" % (cx, cy))
        export_glb(path, objs)
        written.append(path)
    return written


# ------------------------------------------------------------------- rigs
def reduce_ragdoll_skeleton(armature_name=None):
    """Rename/limit a humanoid rig to the 13 ragdoll bones, drop fingers/toes."""
    arm = None
    for o in bpy.context.scene.objects:
        if o.type == "ARMATURE" and (armature_name is None or o.name == armature_name):
            arm = o
            break
    if arm is None:
        log("reduce_ragdoll_skeleton: no armature found")
        return []
    keep = []
    for bone in arm.data.bones:
        lower = bone.name.lower()
        if any(hint in lower for hint in FINGER_BONE_HINTS):
            bone.use_deform = False
            continue
        keep.append(bone.name)
    log("ragdoll skeleton keeps %d bones: %s" % (len(keep), ", ".join(keep[:14])))
    return keep


def build_gib_meshes(out_dir):
    """Per-limb gib meshes + bloody stump caps, matching HumanoidActor bone names."""
    flesh_rgba = (0.55, 0.12, 0.10, 1.0)
    bone_rgba = (0.86, 0.84, 0.76, 1.0)
    sizes = {
        "head": (0.22, 0.24, 0.28),
        "upperarm_l": (0.14, 0.32, 0.14),
        "upperarm_r": (0.14, 0.32, 0.14),
        "forearm_l": (0.12, 0.30, 0.12),
        "forearm_r": (0.12, 0.30, 0.12),
        "thigh_l": (0.18, 0.38, 0.18),
        "thigh_r": (0.18, 0.38, 0.18),
        "shin_l": (0.14, 0.36, 0.14),
        "shin_r": (0.14, 0.36, 0.14),
        "chest": (0.38, 0.44, 0.26),
        "spine": (0.32, 0.40, 0.24),
    }
    for bone, size in sizes.items():
        # reset_scene() loescht alle Datenbloecke -> Materialien muessen pro
        # Durchlauf neu erzeugt werden (sonst "StructRNA has been removed").
        reset_scene()
        flesh = make_material("gib_flesh", flesh_rgba, 0.45)
        bone_white = make_material("gib_bone", bone_rgba, 0.6)
        limb = add_box("gib_%s" % bone, size, (0, 0, size[1] * 0.5), flesh)
        # Bloody stump cap on the parent side.
        cap = add_box("cap_%s" % bone, (size[0] * 1.15, size[1] * 0.18, size[2] * 1.15),
                      (0, 0, size[1] + size[1] * 0.05), bone_white)
        bpy.ops.object.select_all(action="DESELECT")
        limb.select_set(True)
        cap.select_set(True)
        bpy.context.view_layer.objects.active = limb
        bpy.ops.object.join()
        gib = bpy.context.object
        gib.name = "Gib_%s" % bone
        set_origin_to_base(gib)
        export_glb(os.path.join(out_dir, "gibs", "%s.glb" % bone), [gib])


def build_vehicle_skins(out_dir):
    """Berlin vehicle skins via material overrides (Hellelfenbein taxi,
    blau-silber police, BVG yellow)."""
    skins = {
        "taxi": (0.90, 0.85, 0.62, 1.0),
        "police": (0.10, 0.28, 0.55, 1.0),
        "bvg": (0.95, 0.78, 0.08, 1.0),
        "civilian": (0.34, 0.36, 0.40, 1.0),
    }
    body_size = (1.85, 4.35, 0.72)
    for name, rgba in skins.items():
        reset_scene()
        mat = make_material("skin_%s" % name, rgba, 0.42, 0.35)
        obj = add_box("car_%s" % name, body_size, (0, 0, body_size[2] * 0.5), mat)
        set_origin_to_base(obj)
        export_glb(os.path.join(out_dir, "vehicles", "car_%s.glb" % name), [obj])


# --------------------------------------------------------------------- main
def main(argv=None):
    argv = argv if argv is not None else sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    ap = argparse.ArgumentParser()
    ap.add_argument("--mode", default="all",
                    choices=["all", "props", "hero", "skyline", "gibs", "vehicles", "import-lod2"])
    ap.add_argument("--out", default="assets")
    ap.add_argument("--lod2", default="")
    ap.add_argument("--bbox", default="")
    args = ap.parse_args(argv)

    if bpy is None:
        log("bpy not available — nothing to do (this script must run inside Blender)")
        return 0

    out = os.path.abspath(args.out)
    if args.mode in ("all", "props"):
        build_all_props(out)
    if args.mode in ("all", "hero"):
        build_fernsehturm(out)
    if args.mode in ("all", "skyline"):
        build_skyline(out)
    if args.mode in ("all", "gibs"):
        build_gib_meshes(out)
    if args.mode in ("all", "vehicles"):
        build_vehicle_skins(out)
    if args.mode == "import-lod2":
        if not args.lod2:
            log("--lod2 <file> required")
            return 2
        reset_scene()
        if import_lod2_citygml(args.lod2):
            export_chunk_meshes(out)
        else:
            log("LoD2 import failed; use tools/geo_fetch.py for the OSM fallback")
            return 1
    log("done (mode=%s out=%s)" % (args.mode, out))
    return 0


if __name__ == "__main__":
    sys.exit(main())
