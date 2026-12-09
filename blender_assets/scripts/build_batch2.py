#!/usr/bin/env python3
"""Batch-2-Asset-Generator fuer Berlin Underground:
  - ChunkGenerator Laternen-/Baum-Fallbacks & Fern-LODs (4 GLBs)
  - UrbanDetailBuilder Berliner Strassenschild & Kiez-Sticker-Quad (2 GLBs)
  - PublicTransitSystem BVG-Wartehaeuschen-Stahlrahmen & Mast-Fallback (2 GLBs)
  - TrainSurfSystem Viadukt-Deck, Tram-Gleisbett, Bahnsteige, S-Bahn-Rampe & Zug-Fallback (6 GLBs)
  - TransitNetwork U-Bahn Treppenstufe, Gang, Schachtwand, Zugangskappe, Tunnel & Bahnsteig (6 GLBs)
  - VehicleInteriorBuilder Cockpit-Shell, Trim, Pedal, Tacho-Ring/Nadel, Konsole & Tankdeckel (7 GLBs)
"""
from __future__ import annotations

import os
import sys

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

import bpy
import bmesh
from mathutils import Matrix

import bmesh_helpers as bh

GEN_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", "..", "assets", "models", "generated"))
EXP_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", "exports"))


def _paint_part(bm: bmesh.types.BMesh, rgba: tuple[float, float, float, float]) -> bmesh.types.BMesh:
    layer = bm.loops.layers.color.get("Col") or bm.loops.layers.color.new("Col")
    for face in bm.faces:
        for loop in face.loops:
            loop[layer] = rgba
    return bm


def _export_both(subpath: str, objects: list[bpy.types.Object], max_tris: int = 3000) -> None:
    for obj in objects:
        info = bh.validate_mesh_object(obj, max_tris=max_tris)
        bh.log(f"  VALID {subpath} :: {info}")
    gen_path = os.path.join(GEN_ROOT, subpath)
    exp_path = os.path.join(EXP_ROOT, subpath)
    s1 = bh.export_glb(gen_path, objects)
    s2 = bh.export_glb(exp_path, objects)
    bh.log(f"  EXPORTED {subpath}: {s1} B (exports={s2} B)")


def _make_obj(
    col: bpy.types.Collection,
    name: str,
    parts: list[bmesh.types.BMesh],
    slots: list[str],
    ground_pivot: bool = True,
    center_xy: bool = True,
    bevel: float = 0.0,
    texel_meters: float = 1.0,
) -> bpy.types.Object:
    bm = bh.bm_merge(parts)
    if bevel > 0.0:
        bh.bm_bevel_sharp_edges(bm, angle_deg=34.0, offset=bevel, segments=1)
    return bh.bm_to_object(
        name,
        bm,
        slots,
        collection=col,
        ground_pivot=ground_pivot,
        center_xy=center_xy,
        texel_meters=texel_meters,
    )


# ---------------------------------------------------------------------------
# 1. ChunkGenerator Laternen & Baeume (Fallbacks + Fern-LODs)
# ---------------------------------------------------------------------------
def build_chunk_props_batch2() -> None:
    bh.log("=== Batch 2.1: Laternen, Baeume, UrbanDetails ===")

    # 1) roads/lamp_single_fallback.glb (4.80 m hoch, Basis Z=0)
    col = bh.reset_scene()
    parts = [
        _paint_part(bh.bm_create_cylinder(0.14, 0.11, 0.55, segs=8, center=(0, 0, 0.275), mat_idx=0), (0.15, 0.16, 0.18, 1)),
        _paint_part(bh.bm_create_cylinder(0.085, 0.055, 4.00, segs=8, center=(0, 0, 2.55), mat_idx=0), (0.18, 0.19, 0.21, 1)),
        _paint_part(bh.bm_create_box((0.07, 0.72, 0.07), center=(0, -0.32, 4.62), rot_deg=(18.0, 0, 0), mat_idx=0), (0.18, 0.19, 0.21, 1)),
        _paint_part(bh.bm_create_box((0.24, 0.42, 0.11), center=(0, -0.66, 4.745), mat_idx=0), (0.20, 0.21, 0.24, 1)),
        _paint_part(bh.bm_create_box((0.18, 0.32, 0.03), center=(0, -0.66, 4.675), mat_idx=1), (1.0, 0.90, 0.65, 1)),
    ]
    obj = _make_obj(col, "LampSingleFallback", parts, ["mat_metal_props", "mat_emissive_lamp"], ground_pivot=True, center_xy=False, bevel=0.008)
    _export_both("roads/lamp_single_fallback.glb", [obj])

    # 2) roads/lamp_far_lod.glb (exakt 4.8 * 0.92 = 4.416 m hoch, <= 40 Tris)
    col = bh.reset_scene()
    parts = [
        _paint_part(bh.bm_create_cylinder(0.10, 0.06, 4.32, segs=6, center=(0, 0, 2.16), mat_idx=0), (0.14, 0.15, 0.16, 1)),
        _paint_part(bh.bm_create_box((0.22, 0.36, 0.096), center=(0, -0.14, 4.368), mat_idx=0), (0.20, 0.21, 0.22, 1)),
    ]
    obj = _make_obj(col, "LampFarLod", parts, ["mat_metal_props"], ground_pivot=True, center_xy=False)
    _export_both("roads/lamp_far_lod.glb", [obj], max_tris=80)

    # 3) props/tree_berlin_fallback.glb (4.00 m hoch, Basis Z=0)
    col = bh.reset_scene()
    parts = [
        _paint_part(bh.bm_create_cylinder(0.26, 0.15, 1.75, segs=7, center=(0, 0, 0.875), mat_idx=0), (0.42, 0.30, 0.20, 1)),
        _paint_part(bh.bm_create_cylinder(0.11, 0.07, 0.85, segs=5, center=(-0.26, 0, 1.85), rot_deg=(0, 24.0, 0), mat_idx=0), (0.40, 0.29, 0.19, 1)),
        _paint_part(bh.bm_create_cylinder(0.11, 0.07, 0.85, segs=5, center=(0.24, 0, 1.85), rot_deg=(0, -22.0, 0), mat_idx=0), (0.40, 0.29, 0.19, 1)),
        _paint_part(bh.bm_create_cylinder(1.55, 0.65, 0.85, segs=8, center=(0, 0, 2.25), mat_idx=1), (0.18, 0.36, 0.14, 1)),
        _paint_part(bh.bm_create_cylinder(1.25, 0.55, 0.78, segs=8, center=(-0.35, 0.22, 2.65), mat_idx=1), (0.22, 0.42, 0.17, 1)),
        _paint_part(bh.bm_create_cylinder(1.20, 0.50, 0.75, segs=8, center=(0.32, -0.25, 2.72), mat_idx=1), (0.24, 0.45, 0.19, 1)),
        _paint_part(bh.bm_create_cylinder(1.05, 0.25, 1.10, segs=8, center=(0, 0, 3.45), mat_idx=1), (0.26, 0.48, 0.20, 1)),
    ]
    obj = _make_obj(col, "TreeBerlinFallback", parts, ["mat_foliage_bark", "mat_foliage_leaves"], ground_pivot=True, center_xy=True, bevel=0.025)
    _export_both("props/tree_berlin_fallback.glb", [obj])

    # 4) props/tree_far_lod.glb (exakt 4.00 m hoch, < 60 Tris fuer >5x guenstiger als 380 Tris)
    col = bh.reset_scene()
    parts = [
        _paint_part(bh.bm_create_cylinder(0.25, 0.18, 1.55, segs=6, center=(0, 0, 0.775), mat_idx=0), (0.35, 0.24, 0.16, 1)),
        _paint_part(bh.bm_create_cylinder(2.05, 0.08, 2.55, segs=6, center=(0, 0, 2.725), mat_idx=1), (0.20, 0.38, 0.16, 1)),
    ]
    obj = _make_obj(col, "TreeFarLod", parts, ["mat_foliage_bark", "mat_foliage_leaves"], ground_pivot=True, center_xy=True)
    _export_both("props/tree_far_lod.glb", [obj], max_tris=64)

    # 5) props/berlin_street_sign.glb (0.68 x 0.16 x 0.04 m zentriert)
    col = bh.reset_scene()
    parts = [
        _paint_part(bh.bm_create_box((0.68, 0.032, 0.16), center=(0, 0, 0), mat_idx=0), (0.18, 0.20, 0.22, 1)),
        _paint_part(bh.bm_create_box((0.63, 0.040, 0.125), center=(0, 0, 0), mat_idx=1), (0.94, 0.96, 0.93, 1)),
    ]
    obj = _make_obj(col, "BerlinStreetSign", parts, ["mat_metal_props", "mat_road_marking"], ground_pivot=False, bevel=0.004)
    _export_both("props/berlin_street_sign.glb", [obj])

    # 6) props/kiez_sticker_quad.glb (0.46 x 0.58 m XY-Quad bei Z=0)
    col = bh.reset_scene()
    bm = bmesh.new()
    hx, hz = 0.23, 0.29
    v0 = bm.verts.new((-hx, 0.0, -hz))
    v1 = bm.verts.new((hx, 0.0, -hz))
    v2 = bm.verts.new((hx, 0.0, hz))
    v3 = bm.verts.new((-hx, 0.0, hz))
    f = bm.faces.new((v0, v1, v2, v3))
    f.material_index = 0
    _paint_part(bm, (1.0, 1.0, 1.0, 1.0))
    uv_layer = bm.loops.layers.uv.verify()
    for loop, uv in zip(f.loops, [(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)]):
        loop[uv_layer].uv = uv
    bmesh.ops.triangulate(bm, faces=[f])
    mesh = bpy.data.meshes.new("KiezStickerQuad")
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(bh.ensure_shared_material("mat_road_marking"))
    mesh.update()
    obj = bpy.data.objects.new("KiezStickerQuad", mesh)
    col.objects.link(obj)
    info = bh.validate_mesh_object(obj, max_tris=10)
    bh.log(f"  VALID props/kiez_sticker_quad.glb :: {info}")
    bh.export_glb(os.path.join(GEN_ROOT, "props/kiez_sticker_quad.glb"), [obj])
    bh.export_glb(os.path.join(EXP_ROOT, "props/kiez_sticker_quad.glb"), [obj])


# ---------------------------------------------------------------------------
# 2. PublicTransit & TrainSurf
# ---------------------------------------------------------------------------
def build_transit_surface_batch2() -> None:
    bh.log("=== Batch 2.2: PublicTransit & TrainSurf ===")

    # 7) props/bvg_shelter_frame.glb (Basis Z=0, 3 Stuetzen bei Godot z=-0.65 -> Blender y=+0.65)
    col = bh.reset_scene()
    parts: list[bmesh.types.BMesh] = []
    for sx in (-1.45, 0.0, 1.45):
        parts.append(_paint_part(bh.bm_create_box((0.14, 0.14, 0.04), center=(sx, 0.65, 0.02), mat_idx=0), (0.16, 0.18, 0.20, 1)))
        parts.append(_paint_part(bh.bm_create_box((0.085, 0.085, 2.44), center=(sx, 0.65, 1.24), mat_idx=0), (0.20, 0.22, 0.25, 1)))
    parts.append(_paint_part(bh.bm_create_box((3.00, 0.06, 0.08), center=(0, 0.65, 0.09), mat_idx=0), (0.18, 0.20, 0.23, 1)))
    parts.append(_paint_part(bh.bm_create_box((3.00, 0.06, 0.08), center=(0, 0.65, 2.38), mat_idx=0), (0.18, 0.20, 0.23, 1)))
    parts.append(_paint_part(bh.bm_create_box((0.075, 0.075, 2.44), center=(1.45, -0.58, 1.24), mat_idx=0), (0.20, 0.22, 0.25, 1)))
    parts.append(_paint_part(bh.bm_create_box((0.06, 1.22, 0.06), center=(1.45, 0.04, 2.38), mat_idx=0), (0.18, 0.20, 0.23, 1)))
    parts.append(_paint_part(bh.bm_create_box((3.20, 1.40, 0.07), center=(0, 0.05, 2.495), mat_idx=0), (0.17, 0.19, 0.22, 1)))
    parts.append(_paint_part(bh.bm_create_box((3.22, 0.05, 0.045), center=(0, -0.66, 2.49), mat_idx=1), (0.95, 0.78, 0.12, 1)))
    obj = _make_obj(col, "BvgShelterFrame", parts, ["mat_metal_props", "mat_vehicle_body"], ground_pivot=True, center_xy=False, bevel=0.008)
    _export_both("props/bvg_shelter_frame.glb", [obj])

    # 8) props/bvg_stop_pole_fallback.glb
    col = bh.reset_scene()
    parts = [
        _paint_part(bh.bm_create_cylinder(0.11, 0.09, 0.12, segs=8, center=(0, 0, 0.06), mat_idx=0), (0.18, 0.19, 0.21, 1)),
        _paint_part(bh.bm_create_cylinder(0.058, 0.052, 2.76, segs=8, center=(0, 0, 1.44), mat_idx=0), (0.24, 0.26, 0.28, 1)),
        _paint_part(bh.bm_create_box((0.72, 0.11, 0.72), center=(0, 0, 2.52), mat_idx=1), (0.95, 0.78, 0.10, 1)),
        _paint_part(bh.bm_create_box((0.34, 0.12, 0.48), center=(0, -0.09, 1.45), mat_idx=2), (0.90, 0.92, 0.88, 1)),
    ]
    obj = _make_obj(col, "BvgStopPoleFallback", parts, ["mat_metal_props", "mat_vehicle_body", "mat_road_marking"], ground_pivot=True, center_xy=False, bevel=0.008)
    _export_both("props/bvg_stop_pole_fallback.glb", [obj])

    # 9) roads/viaduct_deck_segment.glb (normiert 1x1x1 um (0,0,0))
    col = bh.reset_scene()
    parts = [
        _paint_part(bh.bm_create_box((0.76, 0.98, 0.52), center=(0, 0, -0.22), mat_idx=1), (0.24, 0.26, 0.28, 1)),
        _paint_part(bh.bm_create_box((1.00, 1.00, 0.46), center=(0, 0, 0.27), mat_idx=0), (0.42, 0.43, 0.45, 1)),
    ]
    obj = _make_obj(col, "ViaductDeckSegment", parts, ["mat_sidewalk_concrete", "mat_metal_props"], ground_pivot=False, bevel=0.015)
    _export_both("roads/viaduct_deck_segment.glb", [obj])

    # 10) roads/tram_track_bed.glb (normiert 1x1x1 um (0,0,0))
    col = bh.reset_scene()
    parts = [
        _paint_part(bh.bm_create_box((1.00, 1.00, 0.80), center=(0, 0, -0.10), mat_idx=0), (0.26, 0.27, 0.29, 1)),
        _paint_part(bh.bm_create_box((0.06, 1.00, 0.22), center=(-0.30, 0, 0.39), mat_idx=1), (0.50, 0.52, 0.56, 1)),
        _paint_part(bh.bm_create_box((0.06, 1.00, 0.22), center=(0.30, 0, 0.39), mat_idx=1), (0.50, 0.52, 0.56, 1)),
    ]
    obj = _make_obj(col, "TramTrackBed", parts, ["mat_asphalt_road", "mat_metal_props"], ground_pivot=False, bevel=0.008)
    _export_both("roads/tram_track_bed.glb", [obj])

    # 11) roads/tram_boarding_platform.glb (exakt 2.8 x 0.45 x 14.0 m)
    col = bh.reset_scene()
    parts = [
        _paint_part(bh.bm_create_box((2.80, 14.00, 0.43), center=(0, 0, -0.01), mat_idx=0), (0.32, 0.33, 0.36, 1)),
        _paint_part(bh.bm_create_box((0.16, 13.70, 0.025), center=(-1.22, 0, 0.2125), mat_idx=1), (0.94, 0.84, 0.20, 1)),
        _paint_part(bh.bm_create_box((0.16, 13.70, 0.025), center=(1.22, 0, 0.2125), mat_idx=1), (0.94, 0.84, 0.20, 1)),
    ]
    obj = _make_obj(col, "TramBoardingPlatform", parts, ["mat_sidewalk_concrete", "mat_road_marking"], ground_pivot=False, bevel=0.012)
    _export_both("roads/tram_boarding_platform.glb", [obj])

    # 12) roads/sbahn_viaduct_station.glb (exakt 4.2 x 0.50 x 22.0 m)
    col = bh.reset_scene()
    parts = [
        _paint_part(bh.bm_create_box((4.20, 22.00, 0.48), center=(0, 0, -0.01), mat_idx=0), (0.34, 0.36, 0.40, 1)),
        _paint_part(bh.bm_create_box((0.20, 21.60, 0.025), center=(-1.85, 0, 0.2375), mat_idx=1), (0.94, 0.84, 0.18, 1)),
        _paint_part(bh.bm_create_box((0.20, 21.60, 0.025), center=(1.85, 0, 0.2375), mat_idx=1), (0.94, 0.84, 0.18, 1)),
        _paint_part(bh.bm_create_box((4.16, 21.80, 0.10), center=(0, 0, -0.18), mat_idx=2), (0.22, 0.24, 0.27, 1)),
    ]
    obj = _make_obj(col, "SBahnViaductStation", parts, ["mat_sidewalk_concrete", "mat_road_marking", "mat_metal_props"], ground_pivot=False, bevel=0.015)
    _export_both("roads/sbahn_viaduct_station.glb", [obj])

    # 13) roads/sbahn_access_ramp.glb (exakt 2.8 x 0.40 x 15.0 m)
    col = bh.reset_scene()
    parts = [
        _paint_part(bh.bm_create_box((2.80, 15.00, 0.34), center=(0, 0, -0.03), mat_idx=0), (0.34, 0.36, 0.39, 1)),
        _paint_part(bh.bm_create_box((0.10, 14.90, 0.12), center=(-1.34, 0, 0.14), mat_idx=1), (0.24, 0.26, 0.29, 1)),
        _paint_part(bh.bm_create_box((0.10, 14.90, 0.12), center=(1.34, 0, 0.14), mat_idx=1), (0.24, 0.26, 0.29, 1)),
    ]
    obj = _make_obj(col, "SBahnAccessRamp", parts, ["mat_sidewalk_concrete", "mat_metal_props"], ground_pivot=False, bevel=0.012)
    _export_both("roads/sbahn_access_ramp.glb", [obj])

    # 14) vehicles/train_car_fallback.glb (1.25 x 1.60 x 2.60 m mit Basis Z=0)
    col = bh.reset_scene()
    parts = [
        _paint_part(bh.bm_create_box((1.25, 2.60, 0.28), center=(0, 0, 0.14), mat_idx=2), (0.16, 0.18, 0.20, 1)),
        _paint_part(bh.bm_create_box((1.22, 2.56, 1.18), center=(0, 0, 0.87), mat_idx=0), (0.94, 0.78, 0.18, 1)),
        _paint_part(bh.bm_create_box((1.24, 2.40, 0.44), center=(0, 0, 1.08), mat_idx=1), (0.10, 0.16, 0.22, 1)),
        _paint_part(bh.bm_create_box((1.10, 2.48, 0.14), center=(0, 0, 1.53), mat_idx=2), (0.42, 0.44, 0.47, 1)),
    ]
    obj = _make_obj(col, "TrainCarFallback", parts, ["mat_vehicle_body", "mat_glass_windows", "mat_metal_props"], ground_pivot=True, bevel=0.02)
    _export_both("vehicles/train_car_fallback.glb", [obj])


# ---------------------------------------------------------------------------
# 3. TransitNetwork (U-Bahn Treppen, Gaenge, Waende, Roehren, Bahnsteige)
# ---------------------------------------------------------------------------
def build_transit_network_batch2() -> None:
    bh.log("=== Batch 2.3: TransitNetwork U-Bahn ===")

    # 15) roads/ubahn_stair_step.glb (normiert 1x1x1)
    col = bh.reset_scene()
    parts = [
        _paint_part(bh.bm_create_box((1.00, 1.00, 0.88), center=(0, 0, -0.06), mat_idx=0), (0.34, 0.34, 0.36, 1)),
        _paint_part(bh.bm_create_box((0.28, 0.98, 0.12), center=(-0.36, 0, 0.44), mat_idx=1), (0.92, 0.80, 0.18, 1)),
    ]
    obj = _make_obj(col, "UbahnStairStep", parts, ["mat_sidewalk_concrete", "mat_road_marking"], ground_pivot=False, bevel=0.012)
    _export_both("roads/ubahn_stair_step.glb", [obj])

    # 16) roads/ubahn_corridor_floor.glb (normiert 1x1x1)
    col = bh.reset_scene()
    parts = [
        _paint_part(bh.bm_create_box((1.00, 0.96, 0.92), center=(0, 0, -0.04), mat_idx=0), (0.22, 0.22, 0.24, 1)),
        _paint_part(bh.bm_create_box((0.98, 1.00, 0.08), center=(0, 0, 0.46), mat_idx=1), (0.26, 0.26, 0.28, 1)),
    ]
    obj = _make_obj(col, "UbahnCorridorFloor", parts, ["mat_sidewalk_concrete", "mat_asphalt_road"], ground_pivot=False, bevel=0.01)
    _export_both("roads/ubahn_corridor_floor.glb", [obj])

    # 17) roads/ubahn_shaft_wall.glb (normiert 1x1x1)
    col = bh.reset_scene()
    parts = [
        _paint_part(bh.bm_create_box((1.00, 0.94, 0.94), center=(0, 0, -0.03), mat_idx=0), (0.28, 0.28, 0.30, 1)),
        _paint_part(bh.bm_create_box((1.00, 1.00, 0.06), center=(0, 0, 0.47), mat_idx=1), (0.20, 0.22, 0.24, 1)),
    ]
    obj = _make_obj(col, "UbahnShaftWall", parts, ["mat_sidewalk_concrete", "mat_metal_props"], ground_pivot=False, bevel=0.01)
    _export_both("roads/ubahn_shaft_wall.glb", [obj])

    # 18) roads/ubahn_access_cap.glb (normiert 1x1x1)
    col = bh.reset_scene()
    parts = [
        _paint_part(bh.bm_create_box((1.00, 1.00, 0.70), center=(0, 0, -0.15), mat_idx=1), (0.22, 0.23, 0.25, 1)),
        _paint_part(bh.bm_create_box((0.90, 0.90, 0.30), center=(0, 0, 0.35), mat_idx=0), (0.95, 0.78, 0.10, 1)),
    ]
    obj = _make_obj(col, "UbahnAccessCap", parts, ["mat_vehicle_body", "mat_metal_props"], ground_pivot=False, bevel=0.015)
    _export_both("roads/ubahn_access_cap.glb", [obj])

    # 19) roads/ubahn_tunnel_tube.glb (Hoehe 1.0 entlang Z->Godot Y, Radius 1.0)
    col = bh.reset_scene()
    parts = [
        _paint_part(bh.bm_create_cylinder(0.98, 0.98, 1.00, segs=12, center=(0, 0, 0), mat_idx=0), (0.85, 0.85, 0.85, 1)),
        _paint_part(bh.bm_create_cylinder(1.00, 1.00, 0.09, segs=12, center=(0, 0, -0.32), mat_idx=0), (0.72, 0.72, 0.74, 1)),
        _paint_part(bh.bm_create_cylinder(1.00, 1.00, 0.09, segs=12, center=(0, 0, 0.32), mat_idx=0), (0.72, 0.72, 0.74, 1)),
    ]
    obj = _make_obj(col, "UbahnTunnelTube", parts, ["mat_sidewalk_concrete"], ground_pivot=False, bevel=0.008)
    _export_both("roads/ubahn_tunnel_tube.glb", [obj])

    # 20) roads/ubahn_platform_deck.glb (normiert 1x1x1)
    col = bh.reset_scene()
    parts = [
        _paint_part(bh.bm_create_box((1.00, 1.00, 0.90), center=(0, 0, -0.05), mat_idx=0), (0.62, 0.62, 0.60, 1)),
        _paint_part(bh.bm_create_box((0.98, 0.09, 0.10), center=(0, -0.43, 0.45), mat_idx=1), (0.92, 0.84, 0.25, 1)),
        _paint_part(bh.bm_create_box((0.98, 0.09, 0.10), center=(0, 0.43, 0.45), mat_idx=1), (0.92, 0.84, 0.25, 1)),
    ]
    obj = _make_obj(col, "UbahnPlatformDeck", parts, ["mat_sidewalk_concrete", "mat_road_marking"], ground_pivot=False, bevel=0.012)
    _export_both("roads/ubahn_platform_deck.glb", [obj])


# ---------------------------------------------------------------------------
# 4. VehicleInteriorBuilder (Cockpit)
# ---------------------------------------------------------------------------
def build_cockpit_batch2() -> None:
    bh.log("=== Batch 2.4: VehicleInteriorBuilder Cockpit ===")

    # 21) vehicles/cockpit_dashboard_shell.glb (normiert 1x1x1)
    col = bh.reset_scene()
    parts = [
        _paint_part(bh.bm_create_box((1.00, 0.94, 0.90), center=(0, 0, -0.05), mat_idx=0), (0.14, 0.15, 0.17, 1)),
        _paint_part(bh.bm_create_box((0.96, 1.00, 0.10), center=(0, 0, 0.45), mat_idx=1), (0.28, 0.30, 0.33, 1)),
    ]
    obj = _make_obj(col, "CockpitDashboardShell", parts, ["mat_vehicle_rubber_tire", "mat_metal_props"], ground_pivot=False, bevel=0.03)
    _export_both("vehicles/cockpit_dashboard_shell.glb", [obj])

    # 22) vehicles/cockpit_pillar_trim.glb (normiert 1x1x1)
    col = bh.reset_scene()
    parts = [
        _paint_part(bh.bm_create_box((1.00, 1.00, 1.00), center=(0, 0, 0), mat_idx=0), (0.15, 0.16, 0.18, 1)),
    ]
    obj = _make_obj(col, "CockpitPillarTrim", parts, ["mat_vehicle_rubber_tire"], ground_pivot=False, bevel=0.04)
    _export_both("vehicles/cockpit_pillar_trim.glb", [obj])

    # 23) vehicles/cockpit_pedal_pad.glb (normiert 1x1x1)
    col = bh.reset_scene()
    parts = [
        _paint_part(bh.bm_create_box((0.96, 0.70, 0.98), center=(0, 0.08, 0), mat_idx=0), (0.65, 0.68, 0.72, 1)),
        _paint_part(bh.bm_create_box((0.78, 0.30, 0.14), center=(0, -0.35, -0.30), mat_idx=1), (0.08, 0.08, 0.09, 1)),
        _paint_part(bh.bm_create_box((0.78, 0.30, 0.14), center=(0, -0.35, 0.0), mat_idx=1), (0.08, 0.08, 0.09, 1)),
        _paint_part(bh.bm_create_box((0.78, 0.30, 0.14), center=(0, -0.35, 0.30), mat_idx=1), (0.08, 0.08, 0.09, 1)),
    ]
    obj = _make_obj(col, "CockpitPedalPad", parts, ["mat_metal_props", "mat_vehicle_rubber_tire"], ground_pivot=False, bevel=0.025)
    _export_both("vehicles/cockpit_pedal_pad.glb", [obj])

    # 24) vehicles/cockpit_gauge_bezel.glb (0.12 m Durchmesser)
    col = bh.reset_scene()
    parts = [
        _paint_part(bh.bm_create_cylinder(0.062, 0.058, 0.014, segs=18, rot_deg=(90.0, 0, 0), mat_idx=0), (0.07, 0.08, 0.09, 1)),
        _paint_part(bh.bm_create_cylinder(0.054, 0.052, 0.016, segs=18, center=(0, -0.002, 0), rot_deg=(90.0, 0, 0), mat_idx=1), (0.68, 0.70, 0.74, 1)),
    ]
    obj = _make_obj(col, "CockpitGaugeBezel", parts, ["mat_vehicle_rubber_tire", "mat_metal_props"], ground_pivot=False, bevel=0.002)
    _export_both("vehicles/cockpit_gauge_bezel.glb", [obj])

    # 25) vehicles/cockpit_gauge_needle.glb (Pivot bei (0,0,0), zeigt +Y in Godot)
    col = bh.reset_scene()
    parts = [
        _paint_part(bh.bm_create_cylinder(0.006, 0.006, 0.005, segs=8, rot_deg=(90.0, 0, 0), mat_idx=0), (0.98, 0.28, 0.16, 1)),
        _paint_part(bh.bm_create_box((0.005, 0.004, 0.040), center=(0, 0, 0.020), mat_idx=0), (0.98, 0.28, 0.16, 1)),
    ]
    obj = _make_obj(col, "CockpitGaugeNeedle", parts, ["mat_emissive_lamp"], ground_pivot=False, center_xy=False, bevel=0.0005)
    _export_both("vehicles/cockpit_gauge_needle.glb", [obj])

    # 26) vehicles/cockpit_specialty_console.glb (normiert 1x1x1)
    col = bh.reset_scene()
    parts = [
        _paint_part(bh.bm_create_box((1.00, 0.90, 1.00), center=(0, 0.05, 0), mat_idx=0), (0.10, 0.11, 0.13, 1)),
        _paint_part(bh.bm_create_box((0.86, 0.20, 0.82), center=(0, -0.40, 0), mat_idx=1), (0.28, 0.30, 0.34, 1)),
    ]
    obj = _make_obj(col, "CockpitSpecialtyConsole", parts, ["mat_vehicle_rubber_tire", "mat_metal_props"], ground_pivot=False, bevel=0.03)
    _export_both("vehicles/cockpit_specialty_console.glb", [obj])

    # 27) vehicles/cockpit_moto_tank.glb
    col = bh.reset_scene()
    parts = [
        _paint_part(bh.bm_create_cylinder(0.052, 0.048, 0.018, segs=14, center=(0, 0, 0.009), mat_idx=0), (0.76, 0.78, 0.82, 1)),
        _paint_part(bh.bm_create_box((0.042, 0.016, 0.010), center=(0, 0, 0.020), mat_idx=1), (0.12, 0.12, 0.14, 1)),
    ]
    obj = _make_obj(col, "CockpitMotoTank", parts, ["mat_metal_props", "mat_vehicle_rubber_tire"], ground_pivot=True, bevel=0.002)
    _export_both("vehicles/cockpit_moto_tank.glb", [obj])


def build_all() -> None:
    build_chunk_props_batch2()
    build_transit_surface_batch2()
    build_transit_network_batch2()
    build_cockpit_batch2()


if __name__ == "__main__":
    build_all()
