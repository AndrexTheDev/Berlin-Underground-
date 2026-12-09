#!/usr/bin/env python3
"""Builds pivoted animated mechanism GLBs into assets/models/animated/{props,vehicles}/.

Generates:
  - assets/models/animated/props/interior_swing_door.glb (hinged glass/steel shop door, pivot at hinge x=0,y=0,z=0)
  - assets/models/animated/vehicles/bvg_barrier_arm.glb (pivoted red/white Berlin street barrier arm at x=0,y=0,z=0)

Run:
    BPY_BUILD_DIR=build/toolchain/bpy tools/blender/run_bpy.sh blender_assets/scripts/animations/build_prop_mechanisms.py
"""
import os
import bpy
import bmesh
from mathutils import Vector

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
PROPS_DIR = os.path.join(REPO, "assets", "models", "animated", "props")
VEH_DIR = os.path.join(REPO, "assets", "models", "animated", "vehicles")
os.makedirs(PROPS_DIR, exist_ok=True)
os.makedirs(VEH_DIR, exist_ok=True)


def make_mat(name: str, rgba: tuple[float, float, float, float],
             metallic: float = 0.2, roughness: float = 0.45, alpha: float = 1.0):
    m = bpy.data.materials.new(name=name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Metallic"].default_value = metallic
        bsdf.inputs["Roughness"].default_value = roughness
        if alpha < 0.99:
            bsdf.inputs["Alpha"].default_value = alpha
    if alpha < 0.99:
        m.blend_method = "BLEND"
    return m


def add_box_mesh(name: str, size: Vector, center: Vector, mat, parent=None):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co.x = v.co.x * size.x + center.x
        v.co.y = v.co.y * size.y + center.y
        v.co.z = v.co.z * size.z + center.z
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    obj.data.materials.append(mat)
    bpy.context.scene.collection.objects.link(obj)
    if parent is not None:
        obj.parent = parent
    return obj


def build_swing_door() -> str:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    frame_mat = make_mat("DoorFrameSteel", (0.14, 0.16, 0.19, 1.0), 0.78, 0.34)
    glass_mat = make_mat("DoorTemperedGlass", (0.48, 0.72, 0.84, 1.0), 0.08, 0.12, 0.36)
    handle_mat = make_mat("DoorChromeHandle", (0.78, 0.80, 0.84, 1.0), 0.92, 0.20)

    pivot = bpy.data.objects.new("DoorLeafPivot", None)
    bpy.context.scene.collection.objects.link(pivot)

    # Door spans X in [0.0, 0.92], Z (Godot Y up via export_yup=True -> Blender Z is Godot Y!)
    # In Blender with export_yup=True: Blender X -> Godot X, Blender Z -> Godot Y, Blender -Y -> Godot Z
    w = 0.92
    h = 2.24
    # Hinge stile (left edge at x=0), lock stile (right edge at x=w), top & bottom rails
    add_box_mesh("StileLeft", Vector((0.07, 0.055, h)), Vector((0.035, 0.0, h * 0.5)), frame_mat, pivot)
    add_box_mesh("StileRight", Vector((0.07, 0.055, h)), Vector((w - 0.035, 0.0, h * 0.5)), frame_mat, pivot)
    add_box_mesh("RailBottom", Vector((w - 0.14, 0.055, 0.18)), Vector((w * 0.5, 0.0, 0.09)), frame_mat, pivot)
    add_box_mesh("RailTop", Vector((w - 0.14, 0.055, 0.10)), Vector((w * 0.5, 0.0, h - 0.05)), frame_mat, pivot)
    add_box_mesh("RailMid", Vector((w - 0.14, 0.055, 0.06)), Vector((w * 0.5, 0.0, 0.95)), frame_mat, pivot)
    # Glass panes
    add_box_mesh("GlassUpper", Vector((w - 0.15, 0.018, 1.12)), Vector((w * 0.5, 0.0, 1.56)), glass_mat, pivot)
    add_box_mesh("GlassLower", Vector((w - 0.15, 0.018, 0.72)), Vector((w * 0.5, 0.0, 0.55)), glass_mat, pivot)
    # Push bar handle on both faces
    for sy in (-0.045, 0.045):
        add_box_mesh(f"Handle_{'F' if sy > 0 else 'B'}", Vector((0.03, 0.025, 0.52)),
                     Vector((w - 0.12, sy, 1.08)), handle_mat, pivot)

    out_path = os.path.join(PROPS_DIR, "interior_swing_door.glb")
    bpy.ops.export_scene.gltf(filepath=out_path, export_format="GLB", export_yup=True)
    print("Exported:", out_path, os.path.getsize(out_path))
    return out_path


def build_barrier_arm() -> str:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    red_mat = make_mat("BarrierRed", (0.86, 0.12, 0.12, 1.0), 0.15, 0.42)
    white_mat = make_mat("BarrierWhite", (0.94, 0.94, 0.92, 1.0), 0.10, 0.45)
    pivot = bpy.data.objects.new("BarrierArmPivot", None)
    bpy.context.scene.collection.objects.link(pivot)

    segs = 8
    seg_len = 3.2 / segs
    for i in range(segs):
        mat = red_mat if (i % 2 == 0) else white_mat
        add_box_mesh(f"Seg_{i}", Vector((seg_len, 0.06, 0.11)),
                     Vector(((i + 0.5) * seg_len, 0.0, 0.0)), mat, pivot)

    out_path = os.path.join(VEH_DIR, "bvg_barrier_arm.glb")
    bpy.ops.export_scene.gltf(filepath=out_path, export_format="GLB", export_yup=True)
    print("Exported:", out_path, os.path.getsize(out_path))
    return out_path


if __name__ == "__main__":
    build_swing_door()
    build_barrier_arm()
