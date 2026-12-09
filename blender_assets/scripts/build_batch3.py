#!/usr/bin/env python3
"""Batch-3-Asset-Generator fuer Berlin Underground:
  - WeaponBuilder Waffenaufsaetze, Nahkampfteile, Kombi-Tape, Werkbank & Drehscheibe (19 GLBs)
  - WorldLandmarks, Park, Brandenburg, Interieurs, POI, Playground, Loot, Fishing (15 GLBs)
  - Police, Transit-Fallbacks, Sandbox-Toolgun/Gadgets, Skateboard, Hand-Props & Wardrobe (21 GLBs)
"""
from __future__ import annotations

import math
import os
import sys

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

import bpy
import bmesh
from mathutils import Euler, Matrix, Vector

import bmesh_helpers as bh

GEN_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", "..", "assets", "models", "generated"))
EXP_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", "exports"))


def _paint(bm: bmesh.types.BMesh, rgba: tuple[float, float, float, float]) -> bmesh.types.BMesh:
    bm.verts.ensure_lookup_table()
    bm["_vcol"] = rgba  # type: ignore[index]
    return bm


def _painted_box(
    size: tuple[float, float, float],
    center: tuple[float, float, float] = (0.0, 0.0, 0.0),
    rot_deg: tuple[float, float, float] = (0.0, 0.0, 0.0),
    mat_idx: int = 0,
    bevel: float = 0.0,
    rgba: tuple[float, float, float, float] | None = None,
) -> tuple[bmesh.types.BMesh, tuple[float, float, float, float] | None]:
    return bh.bm_create_box(size, center=center, rot_deg=rot_deg, mat_idx=mat_idx, bevel=bevel), rgba


def _painted_cyl(
    r_bot: float,
    r_top: float,
    height: float,
    segs: int = 10,
    center: tuple[float, float, float] = (0.0, 0.0, 0.0),
    rot_deg: tuple[float, float, float] = (0.0, 0.0, 0.0),
    mat_idx: int = 0,
    rgba: tuple[float, float, float, float] | None = None,
) -> tuple[bmesh.types.BMesh, tuple[float, float, float, float] | None]:
    return bh.bm_create_cylinder(r_bot, r_top, height, segs=segs, center=center, rot_deg=rot_deg, mat_idx=mat_idx), rgba


def _painted_sphere(
    radius: float,
    subdivisions: int = 2,
    center: tuple[float, float, float] = (0.0, 0.0, 0.0),
    scale: tuple[float, float, float] = (1.0, 1.0, 1.0),
    mat_idx: int = 0,
    rgba: tuple[float, float, float, float] | None = None,
) -> tuple[bmesh.types.BMesh, tuple[float, float, float, float] | None]:
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdivisions, radius=radius)
    smat = Matrix.Diagonal((scale[0], scale[1], scale[2], 1.0))
    tmat = Matrix.Translation(center)
    bmesh.ops.transform(bm, matrix=tmat @ smat, verts=bm.verts[:])
    for face in bm.faces:
        face.material_index = mat_idx
    return bm, rgba


def _painted_torus(
    r_major: float,
    r_minor: float,
    major_segs: int = 16,
    minor_segs: int = 6,
    center: tuple[float, float, float] = (0.0, 0.0, 0.0),
    rot_deg: tuple[float, float, float] = (0.0, 0.0, 0.0),
    mat_idx: int = 0,
    rgba: tuple[float, float, float, float] | None = None,
) -> tuple[bmesh.types.BMesh, tuple[float, float, float, float] | None]:
    bm = bmesh.new()
    rings: list[list[bmesh.types.BMVert]] = []
    for i in range(major_segs):
        theta = (i / major_segs) * math.tau
        ct, st = math.cos(theta), math.sin(theta)
        ring: list[bmesh.types.BMVert] = []
        for j in range(minor_segs):
            phi = (j / minor_segs) * math.tau
            cp, sp = math.cos(phi), math.sin(phi)
            rr = r_major + r_minor * cp
            x = rr * ct
            y = rr * st
            z = r_minor * sp
            ring.append(bm.verts.new((x, y, z)))
        rings.append(ring)
    for i in range(major_segs):
        i2 = (i + 1) % major_segs
        for j in range(minor_segs):
            j2 = (j + 1) % minor_segs
            bm.faces.new([rings[i][j], rings[i2][j], rings[i2][j2], rings[i][j2]])
    rmat = Euler(tuple(math.radians(a) for a in rot_deg), "XYZ").to_matrix().to_4x4()
    tmat = Matrix.Translation(center)
    bmesh.ops.transform(bm, matrix=tmat @ rmat, verts=bm.verts[:])
    for face in bm.faces:
        face.material_index = mat_idx
    return bm, rgba


def _merge_painted(
    items: list[tuple[bmesh.types.BMesh, tuple[float, float, float, float] | None]],
) -> bmesh.types.BMesh:
    out = bmesh.new()
    col_layer = out.loops.layers.color.new("Col")
    for part, rgba in items:
        vert_map: dict[int, bmesh.types.BMVert] = {}
        part.verts.ensure_lookup_table()
        for v in part.verts:
            vert_map[v.index] = out.verts.new(v.co)
        for f in part.faces:
            try:
                nf = out.faces.new([vert_map[v.index] for v in f.verts])
                nf.material_index = f.material_index
                nf.smooth = f.smooth
                c = rgba if rgba is not None else (1.0, 1.0, 1.0, 1.0)
                for loop in nf.loops:
                    loop[col_layer] = c
            except ValueError:
                pass
        part.free()
    out.verts.index_update()
    out.faces.index_update()
    return out


def _make_obj(
    col: bpy.types.Collection,
    name: str,
    items: list[tuple[bmesh.types.BMesh, tuple[float, float, float, float] | None]],
    slots: list[str],
    ground_pivot: bool = False,
    center_xy: bool = False,
    bevel: float = 0.0,
    texel_meters: float = 1.0,
) -> bpy.types.Object:
    bm = _merge_painted(items)
    if bevel > 0.0:
        bh.bm_bevel_sharp_edges(bm, angle_deg=35.0, offset=bevel, segments=1)
    return bh.bm_to_object(
        name,
        bm,
        slots,
        collection=col,
        ground_pivot=ground_pivot,
        center_xy=center_xy,
        texel_meters=texel_meters,
    )


def _export_both(subpath: str, objects: list[bpy.types.Object], max_tris: int = 4000, allow_open: bool = False) -> None:
    for obj in objects:
        info = bh.validate_mesh_object(obj, max_tris=max_tris)
        if not allow_open and info["non_manifold_edges"] > 0:
            raise ValueError(f"{subpath} / {obj.name} hat {info['non_manifold_edges']} Non-Manifold-Edges")
        bh.log(f"  VALID {subpath} :: {info}")
    gen_path = os.path.join(GEN_ROOT, subpath)
    exp_path = os.path.join(EXP_ROOT, subpath)
    s1 = bh.export_glb(gen_path, objects)
    s2 = bh.export_glb(exp_path, objects)
    bh.log(f"  EXPORTED {subpath}: {s1} B (exports={s2} B)")


# ---------------------------------------------------------------------------
# 1. WeaponBuilder Attachments, Melee & Workbench (19 GLBs)
# ---------------------------------------------------------------------------
def build_weapons_and_workbench() -> None:
    bh.log("=== Batch 3.1: WeaponBuilder Aufsaetze, Nahkampf & Werkbank ===")
    dark = (0.14, 0.15, 0.17, 1.0)
    mid = (0.34, 0.36, 0.39, 1.0)
    poly = (0.11, 0.11, 0.13, 1.0)
    wood = (0.45, 0.30, 0.16, 1.0)
    steel = (0.58, 0.60, 0.64, 1.0)
    tape = (0.54, 0.52, 0.45, 1.0)
    glass = (0.20, 0.48, 0.64, 0.7)
    red_glow = (0.95, 0.22, 0.16, 1.0)

    # Note: In Blender X/Y/Z -> Godot (X, Z, -Y), so Godot -Z forward = Blender +Y!
    # Godot +Y up = Blender +Z!

    # 1) props/weapon_optic_reddot.glb
    col = bh.reset_scene()
    obj = _make_obj(col, "OpticReddot", [
        _painted_box((0.036, 0.056, 0.014), (0.0, 0.0, -0.008), mat_idx=0, bevel=0.002, rgba=dark),
        _painted_box((0.006, 0.048, 0.028), (-0.018, 0.0, 0.010), mat_idx=0, bevel=0.001, rgba=mid),
        _painted_box((0.006, 0.048, 0.028), (0.018, 0.0, 0.010), mat_idx=0, bevel=0.001, rgba=mid),
        _painted_box((0.040, 0.048, 0.006), (0.0, 0.0, 0.024), mat_idx=0, bevel=0.001, rgba=mid),
        _painted_box((0.030, 0.005, 0.022), (0.0, 0.016, 0.010), mat_idx=1, rgba=glass),
        _painted_box((0.006, 0.006, 0.006), (0.0, 0.002, 0.004), mat_idx=2, rgba=red_glow),
    ], ["mat_metal_props", "mat_glass_windows", "mat_emissive_lamp"])
    _export_both("props/weapon_optic_reddot.glb", [obj])

    # 2) props/weapon_optic_scope.glb (along Blender Y = Godot -Z)
    col = bh.reset_scene()
    obj = _make_obj(col, "OpticScope", [
        _painted_cyl(0.016, 0.016, 0.145, 10, (0.0, 0.0, 0.0), (90.0, 0.0, 0.0), mat_idx=0, rgba=mid),
        _painted_cyl(0.019, 0.022, 0.045, 10, (0.0, 0.065, 0.0), (90.0, 0.0, 0.0), mat_idx=0, rgba=dark),
        _painted_cyl(0.020, 0.018, 0.035, 10, (0.0, -0.065, 0.0), (90.0, 0.0, 0.0), mat_idx=0, rgba=dark),
        _painted_cyl(0.007, 0.007, 0.014, 8, (0.0, 0.0, 0.020), (0.0, 0.0, 0.0), mat_idx=0, rgba=dark),
        _painted_box((0.026, 0.032, 0.024), (0.0, 0.0, -0.020), mat_idx=0, bevel=0.002, rgba=dark),
        _painted_cyl(0.018, 0.018, 0.006, 10, (0.0, 0.088, 0.0), (90.0, 0.0, 0.0), mat_idx=1, rgba=glass),
    ], ["mat_metal_props", "mat_glass_windows"])
    _export_both("props/weapon_optic_scope.glb", [obj])

    # 3) props/weapon_muzzle_suppressor.glb
    col = bh.reset_scene()
    obj = _make_obj(col, "MuzzleSuppressor", [
        _painted_cyl(0.023, 0.023, 0.165, 12, (0.0, 0.0, 0.0), (90.0, 0.0, 0.0), mat_idx=0, rgba=dark),
        _painted_cyl(0.026, 0.026, 0.032, 12, (0.0, -0.062, 0.0), (90.0, 0.0, 0.0), mat_idx=0, rgba=mid),
        _painted_cyl(0.025, 0.021, 0.018, 12, (0.0, 0.084, 0.0), (90.0, 0.0, 0.0), mat_idx=0, rgba=mid),
    ], ["mat_metal_props"])
    _export_both("props/weapon_muzzle_suppressor.glb", [obj])

    # 4) props/weapon_muzzle_compensator.glb
    col = bh.reset_scene()
    obj = _make_obj(col, "MuzzleCompensator", [
        _painted_box((0.034, 0.056, 0.032), (0.0, 0.0, 0.0), mat_idx=0, bevel=0.003, rgba=mid),
        _painted_box((0.038, 0.008, 0.008), (0.0, -0.018, 0.014), mat_idx=0, rgba=dark),
        _painted_box((0.038, 0.008, 0.008), (0.0, 0.0, 0.014), mat_idx=0, rgba=dark),
        _painted_box((0.038, 0.008, 0.008), (0.0, 0.018, 0.014), mat_idx=0, rgba=dark),
    ], ["mat_metal_props"])
    _export_both("props/weapon_muzzle_compensator.glb", [obj])

    # 5) props/weapon_underbarrel_grip.glb (extends downward -Z in Blender = -Y in Godot)
    col = bh.reset_scene()
    obj = _make_obj(col, "UnderbarrelGrip", [
        _painted_box((0.032, 0.042, 0.016), (0.0, 0.0, -0.006), mat_idx=0, bevel=0.002, rgba=dark),
        _painted_cyl(0.016, 0.019, 0.095, 10, (0.0, 0.0, -0.058), mat_idx=0, rgba=poly),
        _painted_cyl(0.018, 0.018, 0.012, 10, (0.0, 0.0, -0.105), mat_idx=0, rgba=dark),
    ], ["mat_vehicle_rubber_tire"])
    _export_both("props/weapon_underbarrel_grip.glb", [obj])

    # 6) props/weapon_underbarrel_laser.glb
    col = bh.reset_scene()
    obj = _make_obj(col, "UnderbarrelLaser", [
        _painted_box((0.024, 0.056, 0.022), (0.0, 0.0, 0.0), mat_idx=0, bevel=0.002, rgba=dark),
        _painted_cyl(0.008, 0.008, 0.012, 8, (0.0, 0.030, 0.0), (90.0, 0.0, 0.0), mat_idx=0, rgba=mid),
        _painted_box((0.008, 0.004, 0.008), (0.0, 0.036, 0.0), mat_idx=1, rgba=red_glow),
    ], ["mat_metal_props", "mat_emissive_lamp"])
    _export_both("props/weapon_underbarrel_laser.glb", [obj])

    # 7) props/weapon_stock_heavy.glb (extends backward = -Y in Blender = +Z in Godot)
    col = bh.reset_scene()
    obj = _make_obj(col, "StockHeavy", [
        _painted_box((0.046, 0.185, 0.068), (0.0, -0.095, 0.0), mat_idx=0, bevel=0.006, rgba=wood),
        _painted_box((0.052, 0.022, 0.084), (0.0, -0.192, -0.005), mat_idx=1, bevel=0.004, rgba=poly),
    ], ["mat_wood_props", "mat_vehicle_rubber_tire"])
    _export_both("props/weapon_stock_heavy.glb", [obj])

    # 8) props/weapon_stock_folding.glb
    col = bh.reset_scene()
    obj = _make_obj(col, "StockFolding", [
        _painted_box((0.028, 0.018, 0.044), (0.0, -0.010, 0.0), mat_idx=0, bevel=0.002, rgba=dark),
        _painted_box((0.014, 0.145, 0.016), (0.0, -0.080, 0.016), mat_idx=0, bevel=0.002, rgba=mid),
        _painted_box((0.014, 0.145, 0.014), (0.0, -0.080, -0.014), mat_idx=0, bevel=0.002, rgba=mid),
        _painted_box((0.044, 0.018, 0.064), (0.0, -0.154, 0.0), mat_idx=1, bevel=0.003, rgba=poly),
    ], ["mat_metal_props", "mat_vehicle_rubber_tire"])
    _export_both("props/weapon_stock_folding.glb", [obj])

    # 9) props/melee_bat.glb (along Blender Z = Godot Y, center at 0)
    col = bh.reset_scene()
    obj = _make_obj(col, "MeleeBat", [
        _painted_cyl(0.018, 0.028, 0.64, 10, (0.0, 0.0, -0.05), mat_idx=0, rgba=wood),
        _painted_cyl(0.028, 0.034, 0.18, 10, (0.0, 0.0, 0.34), mat_idx=0, rgba=wood),
        _painted_cyl(0.024, 0.018, 0.03, 10, (0.0, 0.0, -0.40), mat_idx=1, rgba=tape),
        _painted_cyl(0.019, 0.019, 0.14, 10, (0.0, 0.0, -0.32), mat_idx=1, rgba=tape),
    ], ["mat_wood_props", "mat_vehicle_rubber_tire"])
    _export_both("props/melee_bat.glb", [obj])

    # 10) props/melee_pipe.glb
    col = bh.reset_scene()
    obj = _make_obj(col, "MeleePipe", [
        _painted_cyl(0.022, 0.022, 0.88, 10, (0.0, 0.0, 0.0), mat_idx=0, rgba=steel),
        _painted_cyl(0.032, 0.032, 0.05, 10, (0.0, 0.0, 0.44), mat_idx=0, rgba=mid),
        _painted_cyl(0.026, 0.026, 0.08, 10, (0.0, 0.0, -0.40), mat_idx=0, rgba=dark),
    ], ["mat_metal_props"])
    _export_both("props/melee_pipe.glb", [obj])

    # 11) props/melee_bottle.glb (extends along +Y in Blender = -Z in Godot)
    col = bh.reset_scene()
    obj = _make_obj(col, "MeleeBottle", [
        _painted_cyl(0.036, 0.036, 0.14, 10, (0.0, 0.02, 0.0), (90.0, 0.0, 0.0), mat_idx=0, rgba=(0.24, 0.56, 0.24, 0.72)),
        _painted_cyl(0.036, 0.016, 0.06, 10, (0.0, 0.12, 0.0), (90.0, 0.0, 0.0), mat_idx=0, rgba=(0.24, 0.56, 0.24, 0.72)),
        _painted_cyl(0.015, 0.016, 0.08, 10, (0.0, 0.19, 0.0), (90.0, 0.0, 0.0), mat_idx=0, rgba=(0.28, 0.62, 0.28, 0.75)),
    ], ["mat_glass_windows"])
    _export_both("props/melee_bottle.glb", [obj])

    # 12) props/melee_mallet.glb
    col = bh.reset_scene()
    obj = _make_obj(col, "MeleeMallet", [
        _painted_cyl(0.019, 0.021, 0.52, 10, (0.0, 0.0, 0.0), mat_idx=0, rgba=wood),
        _painted_box((0.092, 0.182, 0.090), (0.0, 0.0, 0.30), mat_idx=0, bevel=0.008, rgba=wood),
    ], ["mat_wood_props"])
    _export_both("props/melee_mallet.glb", [obj])

    # 13) props/melee_broom.glb
    col = bh.reset_scene()
    obj = _make_obj(col, "MeleeBroom", [
        _painted_cyl(0.015, 0.015, 1.18, 8, (0.0, 0.0, 0.0), mat_idx=0, rgba=wood),
        _painted_cyl(0.019, 0.019, 0.10, 8, (0.0, 0.0, -0.58), mat_idx=1, rgba=tape),
    ], ["mat_wood_props", "mat_vehicle_rubber_tire"])
    _export_both("props/melee_broom.glb", [obj])

    # 14) props/melee_nail_board.glb
    col = bh.reset_scene()
    items = [_painted_box((0.10, 0.17, 0.016), (0.0, 0.0, 0.0), mat_idx=0, bevel=0.003, rgba=wood)]
    for i in range(4):
        nx = -0.036 + 0.024 * i
        ny = -0.060 + 0.040 * i
        items.append(_painted_cyl(0.0035, 0.001, 0.036, 6, (nx, ny, 0.016), mat_idx=1, rgba=steel))
    obj = _make_obj(col, "MeleeNailBoard", items, ["mat_wood_props", "mat_metal_props"])
    _export_both("props/melee_nail_board.glb", [obj])

    # 15) props/melee_taser.glb
    col = bh.reset_scene()
    obj = _make_obj(col, "MeleeTaser", [
        _painted_box((0.048, 0.102, 0.032), (0.0, 0.0, 0.0), mat_idx=0, bevel=0.004, rgba=red_glow),
        _painted_cyl(0.004, 0.003, 0.032, 6, (-0.012, 0.062, 0.0), (90.0, 0.0, 0.0), mat_idx=0, rgba=steel),
        _painted_cyl(0.004, 0.003, 0.032, 6, (0.012, 0.062, 0.0), (90.0, 0.0, 0.0), mat_idx=0, rgba=steel),
        _painted_box((0.018, 0.010, 0.010), (0.0, 0.048, 0.016), mat_idx=1, rgba=(0.25, 0.78, 1.0, 1.0)),
    ], ["mat_metal_props", "mat_emissive_lamp"])
    _export_both("props/melee_taser.glb", [obj])

    # 16) props/melee_lasso_coil.glb
    col = bh.reset_scene()
    items = [
        _painted_torus(0.065, 0.011, 14, 6, (0.0, 0.0, -0.024 + i * 0.024), (25.0, i * 10.0, 0.0), mat_idx=0, rgba=tape)
        for i in range(3)
    ]
    obj = _make_obj(col, "MeleeLassoCoil", items, ["mat_wood_props"])
    _export_both("props/melee_lasso_coil.glb", [obj])

    # 17) props/melee_tape_ring.glb
    col = bh.reset_scene()
    obj = _make_obj(col, "MeleeTapeRing", [
        _painted_cyl(0.031, 0.031, 0.048, 12, (0.0, 0.0, 0.0), mat_idx=0, rgba=tape),
    ], ["mat_vehicle_rubber_tire"])
    _export_both("props/melee_tape_ring.glb", [obj])

    # 18) props/workbench_station_prop.glb (4 separate objects -> _mesh_count > 2 in test!)
    col = bh.reset_scene()
    top_obj = _make_obj(col, "WorkbenchTop", [
        _painted_box((1.60, 0.80, 0.08), (0.0, 0.0, 0.92), mat_idx=0, bevel=0.01, rgba=wood),
        _painted_box((0.08, 0.08, 0.88), (-0.70, -0.32, 0.44), mat_idx=0, bevel=0.008, rgba=wood),
        _painted_box((0.08, 0.08, 0.88), (0.70, -0.32, 0.44), mat_idx=0, bevel=0.008, rgba=wood),
        _painted_box((0.08, 0.08, 0.88), (-0.70, 0.32, 0.44), mat_idx=0, bevel=0.008, rgba=wood),
        _painted_box((0.08, 0.08, 0.88), (0.70, 0.32, 0.44), mat_idx=0, bevel=0.008, rgba=wood),
    ], ["mat_wood_props"])
    vise_obj = _make_obj(col, "WorkbenchVise", [
        _painted_box((0.28, 0.24, 0.10), (-0.45, 0.0, 1.01), mat_idx=0, bevel=0.008, rgba=steel),
        _painted_box((0.10, 0.08, 0.24), (-0.45, 0.0, 1.16), mat_idx=0, bevel=0.008, rgba=mid),
    ], ["mat_metal_props"])
    peg_obj = _make_obj(col, "WorkbenchPegboard", [
        _painted_box((1.40, 0.05, 0.60), (0.0, -0.38, 1.30), mat_idx=0, bevel=0.008, rgba=(0.24, 0.17, 0.11, 1.0)),
    ], ["mat_wood_props"])
    tools_obj = _make_obj(col, "WorkbenchTools", [
        _painted_box((0.03, 0.04, 0.18), (-0.30 + 0.20 * i, -0.34, 1.26), mat_idx=0, bevel=0.004, rgba=steel)
        for i in range(4)
    ], ["mat_metal_props"])
    _export_both("props/workbench_station_prop.glb", [top_obj, vise_obj, peg_obj, tools_obj])

    # 19) props/workbench_turntable.glb
    col = bh.reset_scene()
    obj = _make_obj(col, "WorkbenchTurntable", [
        _painted_cyl(0.27, 0.24, 0.018, 24, (0.0, 0.0, 0.0), mat_idx=0, rgba=dark),
    ], ["mat_metal_props"])
    _export_both("props/workbench_turntable.glb", [obj])


# ---------------------------------------------------------------------------
# 2. World Landmarks, Parks, Brandenburg, Interiors, POI, Playground, Loot (15 GLBs)
# ---------------------------------------------------------------------------
def build_world_props_and_structures() -> None:
    bh.log("=== Batch 3.2: Landmarks, Park, Brandenburg, Interiors, POI, Playground & Loot ===")
    wood = (0.54, 0.38, 0.20, 1.0)
    bark = (0.30, 0.21, 0.13, 1.0)
    leaf = (0.20, 0.40, 0.17, 1.0)
    steel = (0.60, 0.62, 0.66, 1.0)
    tire = (0.11, 0.11, 0.13, 1.0)
    white = (0.94, 0.94, 0.94, 1.0)

    # 20) props/landmark_ladder_unit.glb (matches treehouse ladder local geometry)
    col = bh.reset_scene()
    items = []
    # In Godot: x=+-0.32, y=1.72 (Blender z=1.72), z=+1.76 (Blender y=-1.76)
    for lx in (-0.32, 0.32):
        items.append(_painted_box((0.08, 0.08, 3.45), (lx, -1.76, 1.72), mat_idx=0, bevel=0.008, rgba=wood))
    for ri in range(8):
        ry = 0.38 + ri * 0.38
        items.append(_painted_box((0.62, 0.06, 0.06), (0.0, -(1.76 - ry * 0.07), ry), mat_idx=0, bevel=0.006, rgba=wood))
    obj = _make_obj(col, "LandmarkLadder", items, ["mat_wood_props"])
    _export_both("props/landmark_ladder_unit.glb", [obj])

    # 21) props/landmark_tree_trunk.glb (centered around 0, height 6.2 m)
    col = bh.reset_scene()
    obj = _make_obj(col, "LandmarkTreeTrunk", [
        _painted_cyl(0.62, 0.48, 6.2, 10, (0.0, 0.0, 0.0), mat_idx=0, rgba=bark),
        _painted_cyl(0.84, 0.56, 0.95, 8, (0.0, 0.0, -2.62), mat_idx=0, rgba=bark),
    ], ["mat_foliage_bark"])
    _export_both("props/landmark_tree_trunk.glb", [obj])

    # 22) props/landmark_tree_canopy.glb (organic multi-lobe canopy ~5.6 x 5.4 x 2.6 m)
    col = bh.reset_scene()
    obj = _make_obj(col, "LandmarkTreeCanopy", [
        _painted_sphere(1.0, 2, (0.0, 0.0, 0.0), (2.7, 2.5, 1.3), mat_idx=0, rgba=leaf),
        _painted_sphere(1.0, 1, (1.4, 1.0, 0.2), (1.5, 1.4, 1.0), mat_idx=0, rgba=(0.24, 0.44, 0.20, 1.0)),
        _painted_sphere(1.0, 1, (-1.4, -0.9, -0.1), (1.6, 1.5, 1.0), mat_idx=0, rgba=(0.17, 0.35, 0.14, 1.0)),
    ], ["mat_foliage_leaves"])
    _export_both("props/landmark_tree_canopy.glb", [obj])

    # 23) props/loot_crate_fallback.glb (normalized 1x1x1 centered slatted wood crate)
    col = bh.reset_scene()
    items = [
        _painted_box((0.92, 0.92, 0.92), (0.0, 0.0, 0.0), mat_idx=0, rgba=(0.50, 0.35, 0.18, 1.0)),
    ]
    for sz in (-0.46, 0.46):
        items.append(_painted_box((1.0, 1.0, 0.08), (0.0, 0.0, sz), mat_idx=0, bevel=0.008, rgba=wood))
    for sx in (-0.46, 0.46):
        for sy in (-0.46, 0.46):
            items.append(_painted_box((0.08, 0.08, 0.96), (sx, sy, 0.0), mat_idx=0, bevel=0.008, rgba=wood))
    obj = _make_obj(col, "LootCrateFallback", items, ["mat_wood_props"])
    _export_both("props/loot_crate_fallback.glb", [obj])

    # 24) props/tire_stack.glb (0.38 m radius x 0.56 m height, centered)
    col = bh.reset_scene()
    obj = _make_obj(col, "TireStack", [
        _painted_torus(0.28, 0.10, 16, 8, (0.0, 0.0, -0.18), (0.0, 0.0, 0.0), mat_idx=0, rgba=tire),
        _painted_torus(0.27, 0.10, 16, 8, (0.02, -0.01, 0.0), (2.0, -2.0, 0.0), mat_idx=0, rgba=tire),
        _painted_torus(0.26, 0.10, 16, 8, (-0.01, 0.02, 0.18), (-2.0, 3.0, 0.0), mat_idx=0, rgba=tire),
    ], ["mat_vehicle_rubber_tire"])
    _export_both("props/tire_stack.glb", [obj])

    # 25) props/fernsehturm_fallback.glb (centered at Z=0..210 m -> shifted ground pivot)
    col = bh.reset_scene()
    obj = _make_obj(col, "FernsehturmFallback", [
        _painted_cyl(14.0, 8.5, 14.0, 16, (0.0, 0.0, 7.0), mat_idx=0, rgba=(0.70, 0.72, 0.74, 1.0)),
        _painted_cyl(7.0, 4.8, 128.0, 16, (0.0, 0.0, 78.0), mat_idx=0, rgba=(0.76, 0.77, 0.79, 1.0)),
        _painted_sphere(13.5, 2, (0.0, 0.0, 146.0), (1.0, 1.0, 0.94), mat_idx=1, rgba=(0.86, 0.88, 0.90, 1.0)),
        _painted_cyl(2.2, 0.55, 58.0, 12, (0.0, 0.0, 181.0), mat_idx=2, rgba=(0.95, 0.25, 0.18, 1.0)),
    ], ["mat_sidewalk_concrete", "mat_metal_props", "mat_emissive_lamp"], ground_pivot=True, center_xy=True)
    _export_both("props/fernsehturm_fallback.glb", [obj])

    # 26) buildings/floor_quad_y_unit.glb (1x1 XZ plane facing Godot +Y / Blender +Z)
    col = bh.reset_scene()
    qbm = bmesh.new()
    v0 = qbm.verts.new((-0.5, -0.5, 0.0))
    v1 = qbm.verts.new((0.5, -0.5, 0.0))
    v2 = qbm.verts.new((0.5, 0.5, 0.0))
    v3 = qbm.verts.new((-0.5, 0.5, 0.0))
    f = qbm.faces.new((v0, v1, v2, v3))
    uv_layer = qbm.loops.layers.uv.new("UVMap")
    for loop, uv in zip(f.loops, ((0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0))):
        loop[uv_layer].uv = uv
    qmesh = bpy.data.meshes.new("FloorQuadYUnit")
    qbm.to_mesh(qmesh)
    qbm.free()
    qmesh.materials.append(bh.ensure_shared_material("mat_asphalt_road"))
    qobj = bpy.data.objects.new("FloorQuadYUnit", qmesh)
    col.objects.link(qobj)
    _export_both("buildings/floor_quad_y_unit.glb", [qobj], max_tris=20, allow_open=True)

    # 27) buildings/wall_box_uv01.glb (1x1x1 beveled architectural block with per-face 0..1 UVs)
    col = bh.reset_scene()
    wbm = bh.bm_create_box((1.0, 1.0, 1.0), center=(0.0, 0.0, 0.0), mat_idx=0, bevel=0.012, bevel_segs=1)
    bh.bm_cleanup_normals(wbm)
    uv_layer = wbm.loops.layers.uv.new("UVMap")
    wbm.normal_update()
    for face in wbm.faces:
        n = face.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in face.loops:
            co = loop.vert.co
            if az >= ax and az >= ay:
                loop[uv_layer].uv = (co.x + 0.5, co.y + 0.5)
            elif ax >= ay:
                loop[uv_layer].uv = (co.y + 0.5, co.z + 0.5)
            else:
                loop[uv_layer].uv = (co.x + 0.5, co.z + 0.5)
    wmesh = bpy.data.meshes.new("WallBoxUV01")
    wbm.to_mesh(wmesh)
    wbm.free()
    wmesh.materials.append(bh.ensure_shared_material("mat_building_plaster"))
    wobj = bpy.data.objects.new("WallBoxUV01", wmesh)
    col.objects.link(wobj)
    _export_both("buildings/wall_box_uv01.glb", [wobj], max_tris=300)

    # 28) props/poi_awning_canopy.glb (1x1x1 normalized corrugated canopy + front trim)
    col = bh.reset_scene()
    items = [
        _painted_box((1.0, 0.96, 0.55), (0.0, 0.0, 0.15), mat_idx=0, bevel=0.02, rgba=(0.75, 0.75, 0.78, 1.0)),
        _painted_box((1.0, 0.08, 0.45), (0.0, -0.46, -0.05), mat_idx=1, rgba=white),
    ]
    obj = _make_obj(col, "PoiAwningCanopy", items, ["mat_metal_props", "mat_emissive_lamp"])
    _export_both("props/poi_awning_canopy.glb", [obj])

    # 29) props/playground_swing_seat.glb (0.75 x 0.12 x 0.44)
    col = bh.reset_scene()
    obj = _make_obj(col, "PlaygroundSwingSeat", [
        _painted_box((0.75, 0.44, 0.10), (0.0, 0.0, 0.0), mat_idx=0, bevel=0.015, rgba=(0.14, 0.46, 0.86, 1.0)),
        _painted_cyl(0.024, 0.024, 0.14, 8, (-0.31, 0.0, 0.04), mat_idx=1, rgba=steel),
        _painted_cyl(0.024, 0.024, 0.14, 8, (0.31, 0.0, 0.04), mat_idx=1, rgba=steel),
    ], ["mat_vehicle_rubber_tire", "mat_metal_props"])
    _export_both("props/playground_swing_seat.glb", [obj])

    # 30) props/playground_chain_rod.glb (height 2.48 m along Z)
    col = bh.reset_scene()
    obj = _make_obj(col, "PlaygroundChainRod", [
        _painted_cyl(0.019, 0.019, 2.48, 8, (0.0, 0.0, 0.0), mat_idx=0, rgba=steel),
    ], ["mat_metal_props"])
    _export_both("props/playground_chain_rod.glb", [obj])

    # 31) props/kiosk_beacon.glb (r=0.08, h=0.36)
    col = bh.reset_scene()
    obj = _make_obj(col, "KioskBeacon", [
        _painted_cyl(0.085, 0.065, 0.34, 10, (0.0, 0.0, 0.0), mat_idx=0, rgba=white),
    ], ["mat_emissive_lamp"])
    _export_both("props/kiosk_beacon.glb", [obj])

    # 32) props/fishing_rod.glb (2.8 m tapered rod + reel spool along Z)
    col = bh.reset_scene()
    obj = _make_obj(col, "FishingRod", [
        _painted_cyl(0.024, 0.010, 2.80, 8, (0.0, 0.0, 0.0), mat_idx=0, rgba=wood),
        _painted_cyl(0.045, 0.045, 0.06, 8, (0.0, -0.04, -0.95), (0.0, 90.0, 0.0), mat_idx=1, rgba=steel),
    ], ["mat_wood_props", "mat_metal_props"])
    _export_both("props/fishing_rod.glb", [obj])

    # 33) props/club_guest_fallback.glb (ground at Z=0, height ~1.72 m, stylized humanoid silhouette)
    col = bh.reset_scene()
    skin = (0.86, 0.70, 0.58, 1.0)
    cloth = (0.28, 0.30, 0.34, 1.0)
    dark_pants = (0.16, 0.17, 0.20, 1.0)
    obj = _make_obj(col, "ClubGuestFallback", [
        _painted_cyl(0.09, 0.11, 0.78, 8, (-0.11, 0.0, 0.39), mat_idx=0, rgba=dark_pants),
        _painted_cyl(0.09, 0.11, 0.78, 8, (0.11, 0.0, 0.39), mat_idx=0, rgba=dark_pants),
        _painted_box((0.40, 0.22, 0.56), (0.0, 0.0, 1.04), mat_idx=0, bevel=0.05, rgba=cloth),
        _painted_cyl(0.06, 0.07, 0.52, 8, (-0.26, 0.0, 1.02), (0.0, -8.0, 0.0), mat_idx=0, rgba=cloth),
        _painted_cyl(0.06, 0.07, 0.52, 8, (0.26, 0.0, 1.02), (0.0, 8.0, 0.0), mat_idx=0, rgba=cloth),
        _painted_sphere(0.125, 2, (0.0, 0.0, 1.48), (1.0, 1.05, 1.12), mat_idx=0, rgba=skin),
    ], ["mat_building_plaster"], ground_pivot=True, center_xy=True)
    _export_both("props/club_guest_fallback.glb", [obj])

    # 34) props/unit_sphere_faceted.glb (normalized diameter 1.0 sphere for reusable rounded hulls/beacons/nodes)
    col = bh.reset_scene()
    obj = _make_obj(col, "UnitSphereFaceted", [
        _painted_sphere(0.5, 2, (0.0, 0.0, 0.0), (1.0, 1.0, 1.0), mat_idx=0, rgba=white),
    ], ["mat_metal_props"])
    _export_both("props/unit_sphere_faceted.glb", [obj])


# ---------------------------------------------------------------------------
# 3. Police, Transit, Sandbox, Skateboard, Hand Props & Wardrobe (21 GLBs)
# ---------------------------------------------------------------------------
def build_police_sandbox_and_character_props() -> None:
    bh.log("=== Batch 3.3: Police, Transit, Sandbox, Skateboard, Hand-Props & Wardrobe ===")
    blue = (0.10, 0.22, 0.48, 1.0)
    white = (0.94, 0.95, 0.96, 1.0)
    dark = (0.14, 0.15, 0.18, 1.0)
    steel = (0.78, 0.82, 0.86, 1.0)
    yellow = (0.95, 0.78, 0.08, 1.0)
    glass = (0.28, 0.50, 0.68, 0.65)
    skin = (0.84, 0.68, 0.55, 1.0)
    wood = (0.58, 0.40, 0.22, 1.0)

    # 35) vehicles/police_heli_fallback.glb (multi-object: HelicopterHull, MainRotor, TailRotor)
    col = bh.reset_scene()
    hull = _make_obj(col, "HelicopterHull", [
        _painted_box((1.85, 4.2, 1.45), (0.0, 0.0, 0.55), mat_idx=0, bevel=0.14, rgba=blue),
        _painted_box((1.90, 3.4, 0.28), (0.0, -0.1, 0.42), mat_idx=0, rgba=white),
        _painted_box((1.62, 1.45, 0.95), (0.0, 1.85, 0.62), mat_idx=1, bevel=0.12, rgba=glass),
        _painted_box((0.42, 3.8, 0.42), (0.0, -3.8, 0.85), mat_idx=0, bevel=0.05, rgba=blue),
        _painted_box((0.14, 0.75, 1.05), (0.0, -5.5, 1.32), mat_idx=0, bevel=0.03, rgba=white),
        _painted_box((0.12, 3.4, 0.12), (-0.88, 0.2, -0.45), mat_idx=2, bevel=0.02, rgba=dark),
        _painted_box((0.12, 3.4, 0.12), (0.88, 0.2, -0.45), mat_idx=2, bevel=0.02, rgba=dark),
        _painted_box((0.10, 0.10, 0.55), (-0.82, 0.95, -0.22), mat_idx=2, rgba=dark),
        _painted_box((0.10, 0.10, 0.55), (-0.82, -0.75, -0.22), mat_idx=2, rgba=dark),
        _painted_box((0.10, 0.10, 0.55), (0.82, 0.95, -0.22), mat_idx=2, rgba=dark),
        _painted_box((0.10, 0.10, 0.55), (0.82, -0.75, -0.22), mat_idx=2, rgba=dark),
    ], ["mat_vehicle_body", "mat_glass_windows", "mat_metal_props"])
    main_r = _make_obj(col, "MainRotor", [
        _painted_cyl(0.18, 0.14, 0.28, 8, (0.0, 0.0, 0.0), mat_idx=0, rgba=dark),
        _painted_box((7.6, 0.24, 0.05), (0.0, 0.0, 0.08), mat_idx=0, rgba=dark),
        _painted_box((0.24, 7.6, 0.05), (0.0, 0.0, 0.08), mat_idx=0, rgba=dark),
    ], ["mat_metal_props"])
    main_r.location = (0.0, 0.0, 1.55)
    tail_r = _make_obj(col, "TailRotor", [
        _painted_box((0.05, 0.14, 1.35), (0.0, 0.0, 0.0), mat_idx=0, rgba=white),
        _painted_box((0.05, 1.35, 0.14), (0.0, 0.0, 0.0), mat_idx=0, rgba=white),
    ], ["mat_metal_props"])
    tail_r.location = (0.26, -5.55, 1.35)
    _export_both("vehicles/police_heli_fallback.glb", [hull, main_r, tail_r])

    # 36) props/police_spike_strip_fb.glb (4.8 m wide, ground pivot Z=0)
    col = bh.reset_scene()
    items = [
        _painted_box((4.6, 0.26, 0.06), (0.0, 0.0, 0.03), mat_idx=0, bevel=0.008, rgba=dark),
        _painted_box((0.24, 0.34, 0.11), (-2.28, 0.0, 0.055), mat_idx=1, bevel=0.01, rgba=yellow),
        _painted_box((0.24, 0.34, 0.11), (2.28, 0.0, 0.055), mat_idx=1, bevel=0.01, rgba=yellow),
    ]
    for i in range(15):
        items.append(_painted_cyl(0.022, 0.005, 0.14, 6, (-2.05 + i * (4.1 / 14.0), 0.0, 0.11), mat_idx=0, rgba=steel))
    obj = _make_obj(col, "PoliceSpikeStripFB", items, ["mat_metal_props", "mat_emissive_lamp"], ground_pivot=True, center_xy=True)
    _export_both("props/police_spike_strip_fb.glb", [obj])

    # 37) props/police_roadblock_fb.glb (7.0 x 0.95 x 0.45 m, ground pivot Z=0)
    col = bh.reset_scene()
    obj = _make_obj(col, "PoliceRoadblockFB", [
        _painted_box((7.0, 0.45, 0.95), (0.0, 0.0, 0.475), mat_idx=0, bevel=0.03, rgba=blue),
        _painted_box((7.04, 0.48, 0.22), (0.0, 0.0, 0.62), mat_idx=1, rgba=(0.24, 0.56, 1.0, 1.0)),
    ], ["mat_metal_props", "mat_emissive_lamp"], ground_pivot=True, center_xy=True)
    _export_both("props/police_roadblock_fb.glb", [obj])

    # 38) vehicles/transit_steering_wheel_fb.glb (r=0.225 in XY/torus)
    col = bh.reset_scene()
    obj = _make_obj(col, "TransitSteeringWheelFB", [
        _painted_torus(0.205, 0.024, 18, 8, (0.0, 0.0, 0.0), (0.0, 0.0, 0.0), mat_idx=0, rgba=dark),
        _painted_cyl(0.055, 0.048, 0.04, 12, (0.0, 0.0, 0.0), mat_idx=1, rgba=dark),
        _painted_box((0.38, 0.035, 0.02), (0.0, 0.0, 0.0), mat_idx=1, rgba=steel),
        _painted_box((0.035, 0.19, 0.02), (0.0, -0.095, 0.0), mat_idx=1, rgba=steel),
    ], ["mat_vehicle_rubber_tire", "mat_metal_props"])
    _export_both("vehicles/transit_steering_wheel_fb.glb", [obj])

    # 39) props/sandbox_balloon.glb (balloon centered at 0 + string below)
    col = bh.reset_scene()
    obj = _make_obj(col, "SandboxBalloon", [
        _painted_sphere(0.30, 2, (0.0, 0.0, 0.0), (1.0, 1.0, 1.12), mat_idx=0, rgba=white),
        _painted_cyl(0.025, 0.012, 0.05, 8, (0.0, 0.0, -0.34), mat_idx=0, rgba=white),
        _painted_cyl(0.008, 0.008, 1.55, 6, (0.0, 0.0, -1.10), mat_idx=1, rgba=white),
    ], ["mat_vehicle_body", "mat_road_marking"])
    _export_both("props/sandbox_balloon.glb", [obj])

    # 40) props/sandbox_thruster_fb.glb
    col = bh.reset_scene()
    obj = _make_obj(col, "SandboxThrusterFB", [
        _painted_cyl(0.14, 0.08, 0.36, 12, (0.0, 0.0, 0.0), mat_idx=0, rgba=(0.88, 0.38, 0.14, 1.0)),
        _painted_cyl(0.125, 0.125, 0.06, 12, (0.0, 0.0, -0.15), mat_idx=1, rgba=(1.0, 0.56, 0.16, 1.0)),
    ], ["mat_metal_props", "mat_emissive_lamp"])
    _export_both("props/sandbox_thruster_fb.glb", [obj])

    # 41) props/sandbox_beartrap_fb.glb
    col = bh.reset_scene()
    obj = _make_obj(col, "SandboxBeartrapFB", [
        _painted_cyl(0.35, 0.32, 0.06, 12, (0.0, 0.0, 0.03), mat_idx=0, rgba=(0.30, 0.32, 0.36, 1.0)),
        _painted_torus(0.28, 0.03, 14, 6, (0.0, 0.0, 0.07), (0.0, 0.0, 0.0), mat_idx=0, rgba=steel),
    ], ["mat_metal_props"], ground_pivot=True, center_xy=True)
    _export_both("props/sandbox_beartrap_fb.glb", [obj])

    # 42) props/sandbox_cannonball_fb.glb (r=0.28)
    col = bh.reset_scene()
    obj = _make_obj(col, "SandboxCannonballFB", [
        _painted_sphere(0.28, 2, (0.0, 0.0, 0.0), (1.0, 1.0, 1.0), mat_idx=0, rgba=(0.16, 0.16, 0.18, 1.0)),
    ], ["mat_metal_props"])
    _export_both("props/sandbox_cannonball_fb.glb", [obj])

    # 43) props/toolgun_fallback.glb
    col = bh.reset_scene()
    glow = (0.24, 0.85, 1.0, 1.0)
    items = [
        _painted_box((0.08, 0.34, 0.11), (0.0, -0.05, 0.0), mat_idx=0, bevel=0.008, rgba=(0.24, 0.27, 0.32, 1.0)),
        _painted_sphere(0.042, 2, (0.0, -0.21, 0.02), (1.0, 1.0, 1.0), mat_idx=1, rgba=glow),
    ]
    for i in range(3):
        ang = i * math.tau / 3.0
        items.append(_painted_box((0.016, 0.12, 0.016), (math.cos(ang) * 0.045, -0.26, math.sin(ang) * 0.045 + 0.015), mat_idx=1, rgba=glow))
    obj = _make_obj(col, "ToolgunFallback", items, ["mat_metal_props", "mat_emissive_lamp"])
    _export_both("props/toolgun_fallback.glb", [obj])

    # 44) props/skateboard_fallback.glb (0.24 x 0.78 m deck + trucks + 4 wheels)
    col = bh.reset_scene()
    items = [
        _painted_box((0.24, 0.78, 0.032), (0.0, 0.0, 0.0), mat_idx=0, bevel=0.01, rgba=(0.82, 0.36, 0.10, 1.0)),
        _painted_box((0.20, 0.05, 0.03), (0.0, 0.26, -0.025), mat_idx=1, rgba=steel),
        _painted_box((0.20, 0.05, 0.03), (0.0, -0.26, -0.025), mat_idx=1, rgba=steel),
    ]
    for wx in (-0.10, 0.10):
        for wy in (-0.26, 0.26):
            items.append(_painted_cyl(0.035, 0.035, 0.046, 10, (wx, wy, -0.045), (0.0, 90.0, 0.0), mat_idx=2, rgba=dark))
    obj = _make_obj(col, "SkateboardFallback", items, ["mat_wood_props", "mat_metal_props", "mat_vehicle_rubber_tire"])
    _export_both("props/skateboard_fallback.glb", [obj])

    # 45) props/hand_middle_finger.glb (multi-object: HandRig + MiddleFinger for SwearSystem & NpcPropHelper)
    col = bh.reset_scene()
    hand_rig = _make_obj(col, "HandRig", [
        _painted_cyl(0.048, 0.042, 0.34, 8, (0.0, -0.06, -0.17), (-20.0, 0.0, 0.0), mat_idx=0, rgba=dark),
        _painted_box((0.084, 0.040, 0.086), (0.0, 0.0, 0.02), mat_idx=0, bevel=0.008, rgba=skin),
        _painted_box((0.016, 0.036, 0.034), (-0.026, 0.018, 0.072), mat_idx=0, bevel=0.004, rgba=skin),
        _painted_box((0.016, 0.036, 0.034), (0.026, 0.018, 0.072), mat_idx=0, bevel=0.004, rgba=skin),
        _painted_box((0.016, 0.036, 0.034), (0.046, 0.018, 0.072), mat_idx=0, bevel=0.004, rgba=skin),
    ], ["mat_building_plaster"])
    bird = _make_obj(col, "MiddleFinger", [
        _painted_cyl(0.013, 0.010, 0.11, 8, (0.0, 0.0, 0.0), mat_idx=0, rgba=skin),
    ], ["mat_building_plaster"])
    bird.location = (0.0, 0.0, 0.115)
    _export_both("props/hand_middle_finger.glb", [hand_rig, bird])

    # 46) props/hand_radio_fb.glb
    col = bh.reset_scene()
    obj = _make_obj(col, "HandRadio", [
        _painted_box((0.06, 0.035, 0.12), (0.0, -0.02, 0.05), mat_idx=0, bevel=0.005, rgba=dark),
        _painted_cyl(0.006, 0.004, 0.12, 6, (0.018, -0.02, 0.15), mat_idx=0, rgba=steel),
    ], ["mat_metal_props"])
    _export_both("props/hand_radio_fb.glb", [obj])

    # 47) props/hand_rolled_note.glb
    col = bh.reset_scene()
    obj = _make_obj(col, "HandRolledNote", [
        _painted_cyl(0.007, 0.007, 0.075, 8, (0.0, -0.03, 0.05), (90.0, 0.0, 0.0), mat_idx=0, rgba=(0.45, 0.72, 0.48, 1.0)),
    ], ["mat_road_marking"])
    _export_both("props/hand_rolled_note.glb", [obj])

    # 48) props/hand_pill_bag.glb
    col = bh.reset_scene()
    obj = _make_obj(col, "HandPillBag", [
        _painted_box((0.035, 0.010, 0.045), (0.0, -0.02, 0.05), mat_idx=0, bevel=0.002, rgba=(0.92, 0.32, 0.72, 1.0)),
    ], ["mat_emissive_lamp"])
    _export_both("props/hand_pill_bag.glb", [obj])

    # 49) props/player_hogtie_rope.glb
    col = bh.reset_scene()
    obj = _make_obj(col, "PlayerHogtieRope", [
        _painted_torus(0.195, 0.028, 16, 6, (0.0, 0.0, 0.18), (0.0, 0.0, 0.0), mat_idx=0, rgba=wood),
        _painted_torus(0.195, 0.028, 16, 6, (0.0, 0.0, 0.42), (0.0, 0.0, 0.0), mat_idx=0, rgba=wood),
    ], ["mat_wood_props"])
    _export_both("props/player_hogtie_rope.glb", [obj])

    # 50-53) Wardrobe Fallbacks (cap, beanie, mask, glasses, backpack, duffel, vest -> 4 tailored models)
    col = bh.reset_scene()
    obj = _make_obj(col, "WardrobeCapFB", [
        _painted_sphere(0.115, 2, (0.0, 0.0, 0.0), (0.95, 1.02, 0.65), mat_idx=0, rgba=white),
        _painted_box((0.18, 0.10, 0.02), (0.0, -0.10, -0.015), mat_idx=0, bevel=0.006, rgba=white),
    ], ["mat_building_plaster"])
    _export_both("props/wardrobe_cap_fb.glb", [obj])

    col = bh.reset_scene()
    obj = _make_obj(col, "WardrobeBackpackFB", [
        _painted_box((0.30, 0.18, 0.38), (0.0, 0.0, 0.0), mat_idx=0, bevel=0.03, rgba=white),
        _painted_box((0.24, 0.06, 0.22), (0.0, 0.11, -0.04), mat_idx=0, bevel=0.015, rgba=(0.82, 0.82, 0.84, 1.0)),
    ], ["mat_vehicle_rubber_tire"])
    _export_both("props/wardrobe_backpack_fb.glb", [obj])

    col = bh.reset_scene()
    obj = _make_obj(col, "WardrobeGlassesFB", [
        _painted_box((0.082, 0.02, 0.042), (-0.052, -0.02, 0.0), mat_idx=0, bevel=0.004, rgba=dark),
        _painted_box((0.082, 0.02, 0.042), (0.052, -0.02, 0.0), mat_idx=0, bevel=0.004, rgba=dark),
        _painted_box((0.18, 0.012, 0.012), (0.0, -0.02, 0.012), mat_idx=0, rgba=dark),
    ], ["mat_vehicle_rubber_tire"])
    _export_both("props/wardrobe_glasses_fb.glb", [obj])

    col = bh.reset_scene()
    obj = _make_obj(col, "WardrobeVestFB", [
        _painted_box((0.36, 0.22, 0.36), (0.0, 0.0, 0.0), mat_idx=0, bevel=0.03, rgba=white),
    ], ["mat_vehicle_rubber_tire"])
    _export_both("props/wardrobe_vest_fb.glb", [obj])

    # 54) props/unit_capsule_limb.glb (clean beveled 1x1x1 capsule/cylinder limb for actor/FP fallback)
    col = bh.reset_scene()
    obj = _make_obj(col, "UnitCapsuleLimb", [
        _painted_box((1.0, 1.0, 1.0), (0.0, 0.0, 0.0), mat_idx=0, bevel=0.14, rgba=white),
    ], ["mat_building_plaster"])
    _export_both("props/unit_capsule_limb.glb", [obj])

    # 55) props/smoke_puff_icosphere.glb (r=0.16 faceted puff sphere)
    col = bh.reset_scene()
    obj = _make_obj(col, "SmokePuffIcosphere", [
        _painted_sphere(0.16, 1, (0.0, 0.0, 0.0), (1.0, 0.9, 1.0), mat_idx=0, rgba=white),
    ], ["mat_building_plaster"])
    _export_both("props/smoke_puff_icosphere.glb", [obj])


def main() -> None:
    bh.log("Starte Batch-3 Blender Asset-Build...")
    build_weapons_and_workbench()
    build_world_props_and_structures()
    build_police_sandbox_and_character_props()
    bh.log("Batch-3 Blender Asset-Build komplett abgeschlossen.")


if __name__ == "__main__":
    main()
