#!/usr/bin/env python3
"""Batch 1 (Hoechste Prioritaet): Kernfahrzeuge, Bruecken, Gebaeudemodule, Strassenprops.

Alle Modelle nutzen ausschliesslich `bmesh_helpers` (1 Blender-Einheit = 1 m,
Apply Scale, Z=0 Bodenpivot fuer Boden-Assets, kanonische Shared-Material-Slots,
metrische Box-UVs, Low-/Mid-Poly-Budget, zero Cycles/Subsurf).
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


def _set_bm_vertex_color(bm: bmesh.types.BMesh, rgba: tuple[float, float, float, float]) -> None:
    layer = bm.loops.layers.color.get("Col") or bm.loops.layers.color.new("Col")
    for face in bm.faces:
        for loop in face.loops:
            loop[layer] = rgba


def _export_both(subpath: str, objects: list[bpy.types.Object], max_tris: int = 3000) -> None:
    for obj in objects:
        info = bh.validate_mesh_object(obj, max_tris=max_tris)
        bh.log(f"  VALID {subpath} :: {info}")
    gen_path = os.path.join(GEN_ROOT, subpath)
    exp_path = os.path.join(EXP_ROOT, subpath)
    s1 = bh.export_glb(gen_path, objects)
    s2 = bh.export_glb(exp_path, objects)
    bh.log(f"  EXPORTED {subpath}: {s1} B (exports={s2} B)")


def build_vehicles_batch1() -> None:
    bh.log("=== Batch 1.1: Fahrzeuge (Sedan Core, Raeder, Ruecklichter, Taxischild) ===")
    col = bh.reset_scene()

    # 1) vehicle_sedan_core.glb:
    #    Godot chassis_size = (1.85 X, 0.72 Y, 4.35 Z).
    #    Blender Y-up export bildet Blender X->X, Blender Z->Godot Y, Blender Y->Godot -Z.
    w = 1.85
    l = 4.35
    hy = l * 0.5
    # Seitenprofil in (Y_length, Z_height) fuer schraege Motorhaube, Dach & Heck
    body_profile = [
        (-hy, 0.02),
        (-hy + 0.04, 0.44),
        (-hy + 0.20, 0.56),
        (-hy + 1.18, 0.68),
        (-hy + 1.85, 1.24),
        (hy - 0.85, 1.26),
        (hy - 0.30, 0.78),
        (hy - 0.04, 0.62),
        (hy, 0.04),
    ]
    body_bm = bh.bm_create_extruded_profile(body_profile, width=w, axis="X", mat_idx=0, bevel=0.025, bevel_segs=1)
    # Untere Stossstangen & Schweller als dunkler Metall/Gummi-Trim
    bumper_f = bh.bm_create_box((w * 0.99, 0.16, 0.20), center=(0.0, -hy + 0.08, 0.12), mat_idx=1, bevel=0.02)
    bumper_r = bh.bm_create_box((w * 0.99, 0.16, 0.20), center=(0.0, hy - 0.08, 0.12), mat_idx=1, bevel=0.02)
    grille = bh.bm_create_box((w * 0.54, 0.06, 0.22), center=(0.0, -hy + 0.03, 0.32), mat_idx=1)
    body_merged = bh.bm_merge([body_bm, bumper_f, bumper_r, grille])
    body_obj = bh.bm_to_object(
        "Body",
        body_merged,
        ["mat_vehicle_body", "mat_metal_props"],
        collection=col,
        texel_meters=1.0,
        ground_pivot=False,
    )

    # Glass: Windschutz-, Heck- und Seitenscheibenband leicht eingezogen
    gw = w * 0.90
    glass_profile = [
        (-hy + 1.24, 0.72),
        (-hy + 1.86, 1.20),
        (hy - 0.88, 1.21),
        (hy - 0.34, 0.80),
    ]
    glass_bm = bh.bm_create_extruded_profile(glass_profile, width=gw, axis="X", mat_idx=0, bevel=0.01)
    glass_obj = bh.bm_to_object(
        "Glass",
        glass_bm,
        ["mat_glass_windows"],
        collection=col,
        texel_meters=1.0,
        ground_pivot=False,
    )

    # 4 separierte Raeder (Radius 0.34 m, Breite 0.24 m), jeweils am Radmittelpunkt
    wheel_objs: list[bpy.types.Object] = []
    wheel_positions = {
        "Wheel_FL": (-w * 0.48, -1.32, 0.0),
        "Wheel_FR": (w * 0.48, -1.32, 0.0),
        "Wheel_RL": (-w * 0.48, 1.32, 0.0),
        "Wheel_RR": (w * 0.48, 1.32, 0.0),
    }
    for wname, pos in wheel_positions.items():
        tire = bh.bm_create_cylinder(0.34, 0.34, 0.24, segs=20, rot_deg=(0.0, 90.0, 0.0), mat_idx=0)
        rim = bh.bm_create_cylinder(0.21, 0.21, 0.255, segs=12, rot_deg=(0.0, 90.0, 0.0), mat_idx=1)
        hub = bh.bm_create_cylinder(0.08, 0.08, 0.27, segs=8, rot_deg=(0.0, 90.0, 0.0), mat_idx=1)
        wbm = bh.bm_merge([tire, rim, hub])
        wobj = bh.bm_to_object(
            wname,
            wbm,
            ["mat_vehicle_rubber_tire", "mat_metal_props"],
            collection=col,
            texel_meters=0.5,
            ground_pivot=False,
        )
        wobj.location = pos
        wheel_objs.append(wobj)

    _export_both("vehicles/vehicle_sedan_core.glb", [body_obj, glass_obj, *wheel_objs], max_tris=2500)

    # 2) taillight_bar.glb (0.26 x 0.05 x 0.11 m)
    col = bh.reset_scene()
    housing = bh.bm_create_box((0.26, 0.04, 0.11), center=(0.0, 0.0, 0.0), mat_idx=0, bevel=0.008)
    lens = bh.bm_create_box((0.23, 0.022, 0.085), center=(0.0, 0.018, 0.0), mat_idx=1, bevel=0.005)
    _set_bm_vertex_color(lens, (0.95, 0.12, 0.10, 1.0))
    _set_bm_vertex_color(housing, (0.14, 0.14, 0.16, 1.0))
    tl_obj = bh.bm_to_object(
        "Taillight",
        bh.bm_merge([housing, lens]),
        ["mat_metal_props", "mat_emissive_lamp"],
        collection=col,
        texel_meters=0.5,
        ground_pivot=False,
    )
    _export_both("vehicles/taillight_bar.glb", [tl_obj], max_tris=300)

    # 3) taxi_sign.glb (0.62 x 0.22 x 0.16 m)
    col = bh.reset_scene()
    base = bh.bm_create_box((0.62, 0.22, 0.04), center=(0.0, 0.0, 0.02), mat_idx=0, bevel=0.008)
    _set_bm_vertex_color(base, (0.12, 0.12, 0.14, 1.0))
    crown_prof = [(-0.10, 0.04), (0.10, 0.04), (0.075, 0.16), (-0.075, 0.16)]
    crown = bh.bm_create_extruded_profile(crown_prof, width=0.58, axis="X", mat_idx=1, bevel=0.012)
    _set_bm_vertex_color(crown, (0.98, 0.84, 0.22, 1.0))
    taxi_obj = bh.bm_to_object(
        "TaxiSign",
        bh.bm_merge([base, crown]),
        ["mat_metal_props", "mat_emissive_lamp"],
        collection=col,
        texel_meters=0.5,
        ground_pivot=True,
    )
    _export_both("vehicles/taxi_sign.glb", [taxi_obj], max_tris=400)


def build_bridges_batch1() -> None:
    bh.log("=== Batch 1.2: Spree-Brueckenmodule ===")
    # 1) bridge_deck_segment.glb: normiert 1x1x1 im Zentrum (mit Fahrbahn, Gehwegkante, Stahltraeger)
    col = bh.reset_scene()
    road_slab = bh.bm_create_box((0.82, 1.0, 0.36), center=(0.0, 0.0, 0.28), mat_idx=0)
    curb_l = bh.bm_create_box((0.088, 1.0, 0.44), center=(-0.456, 0.0, 0.28), mat_idx=1)
    curb_r = bh.bm_create_box((0.088, 1.0, 0.44), center=(0.456, 0.0, 0.28), mat_idx=1)
    girder = bh.bm_create_box((0.94, 1.0, 0.54), center=(0.0, 0.0, -0.23), mat_idx=2)
    deck_bm = bh.bm_merge([road_slab, curb_l, curb_r, girder])
    deck_obj = bh.bm_to_object(
        "BridgeDeckSegment",
        deck_bm,
        ["mat_asphalt_road", "mat_sidewalk_concrete", "mat_metal_props"],
        collection=col,
        texel_meters=1.0,
        ground_pivot=False,
    )
    _export_both("roads/bridge_deck_segment.glb", [deck_obj], max_tris=400)

    # 2) bridge_railing.glb: 0.28 m x 1.0 m x 0.90 m (Z=0..0.90)
    col = bh.reset_scene()
    plinth = bh.bm_create_box((0.26, 1.0, 0.16), center=(0.0, 0.0, 0.08), mat_idx=0, bevel=0.01)
    top_rail = bh.bm_create_box((0.12, 1.0, 0.07), center=(0.0, 0.0, 0.865), mat_idx=1, bevel=0.01)
    mid_rail = bh.bm_create_box((0.08, 1.0, 0.05), center=(0.0, 0.0, 0.50), mat_idx=1)
    posts = [
        bh.bm_create_box((0.10, 0.09, 0.72), center=(0.0, py, 0.50), mat_idx=1, bevel=0.008)
        for py in (-0.35, 0.35)
    ]
    rail_bm = bh.bm_merge([plinth, top_rail, mid_rail, *posts])
    rail_obj = bh.bm_to_object(
        "BridgeRailing",
        rail_bm,
        ["mat_sidewalk_concrete", "mat_metal_props"],
        collection=col,
        texel_meters=1.0,
        ground_pivot=True,
    )
    _export_both("roads/bridge_railing.glb", [rail_obj], max_tris=400)


def build_buildings_batch1() -> None:
    bh.log("=== Batch 1.3: Gebaeudemodule (normiert 1x1x1 + Fensterquad + Trim-Box) ===")
    # 1) facade_block_unit.glb: 1.0 x 1.0 x 1.0 exakt (-0.5..+0.5) mit profiliertem Sockel/Simsen/Eckpfeilern (>24 Vertices)
    col = bh.reset_scene()
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    # 3 horizontale Ring-Cuts (Sockel, Mittelgesims, Attika-Unterkante) + vertikale Pilaster
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=2, use_grid_fill=True)
    # Leichte architektonische Relief-Tiefe innerhalb der exakten 1x1x1-Grenzen (0.50 bleibt Max-Ausdehnung!)
    for v in bm.verts:
        ax, ay, az = abs(v.co.x), abs(v.co.y), abs(v.co.z)
        if abs(az) < 0.25 and (abs(ax) < 0.25 or abs(ay) < 0.25):
            # Wandmitten leicht nach innen (0.485 statt 0.50) -> Pilaster & Gesimse treten plastisch hervor
            if ax > 0.45:
                v.co.x = math.copysign(0.488, v.co.x)
            if ay > 0.45:
                v.co.y = math.copysign(0.488, v.co.y)
    for f in bm.faces:
        f.material_index = 1 if f.normal.z > 0.7 else 0
    fac_obj = bh.bm_to_object(
        "FacadeBlockUnit",
        bm,
        ["mat_building_plaster", "mat_roof_tar"],
        collection=col,
        texel_meters=1.0,
        ground_pivot=False,
    )
    _export_both("buildings/facade_block_unit.glb", [fac_obj], max_tris=600)

    # 2) window_quad_unit.glb: Exaktes 2-Dreieck-Quad in XY-Ebene (Godot Z=0), zeigend nach +Z
    #    In Blender entspricht Godot (X, Y, +Z) der Ebene (X, Z, Y=-0) mit Normale -Y.
    col = bh.reset_scene()
    qbm = bmesh.new()
    v0 = qbm.verts.new((-0.5, 0.0, -0.5))
    v1 = qbm.verts.new((0.5, 0.0, -0.5))
    v2 = qbm.verts.new((0.5, 0.0, 0.5))
    v3 = qbm.verts.new((-0.5, 0.0, 0.5))
    f = qbm.faces.new((v0, v1, v2, v3))
    f.material_index = 0
    uv_layer = qbm.loops.layers.uv.new("UVMap")
    for loop, uv in zip(f.loops, ((0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0))):
        loop[uv_layer].uv = uv
    qmesh = bpy.data.meshes.new("WindowQuadUnit")
    qbm.to_mesh(qmesh)
    qbm.free()
    qmesh.materials.append(bh.ensure_shared_material("mat_glass_windows"))
    qobj = bpy.data.objects.new("WindowQuadUnit", qmesh)
    col.objects.link(qobj)
    _export_both("buildings/window_quad_unit.glb", [qobj], max_tris=20)

    # 3) unit_box_beveled.glb: 1.0 x 1.0 x 1.0 leicht abgeschrägte Sockel-/Attika-Box
    col = bh.reset_scene()
    ubm = bh.bm_create_box((1.0, 1.0, 1.0), center=(0.0, 0.0, 0.0), mat_idx=0, bevel=0.025, bevel_segs=1)
    uobj = bh.bm_to_object(
        "UnitBoxBeveled",
        ubm,
        ["mat_sidewalk_concrete"],
        collection=col,
        texel_meters=1.0,
        ground_pivot=False,
    )
    _export_both("buildings/unit_box_beveled.glb", [uobj], max_tris=200)


def build_street_props_batch1() -> None:
    bh.log("=== Batch 1.4: Berliner Strassen-Basisprops ===")

    # 1) poller_berlin_fallback.glb (0.98 m hoch, > 40 Tris, Z=0 Bodenpivot)
    col = bh.reset_scene()
    p_base = bh.bm_create_cylinder(0.115, 0.095, 0.14, segs=12, center=(0.0, 0.0, 0.07), mat_idx=0)
    p_shaft = bh.bm_create_cylinder(0.082, 0.074, 0.68, segs=12, center=(0.0, 0.0, 0.48), mat_idx=0)
    p_ring = bh.bm_create_cylinder(0.086, 0.086, 0.06, segs=12, center=(0.0, 0.0, 0.78), mat_idx=1)
    p_cap = bh.bm_create_cylinder(0.088, 0.045, 0.10, segs=12, center=(0.0, 0.0, 0.93), mat_idx=0)
    for part in (p_base, p_shaft, p_cap):
        _set_bm_vertex_color(part, (0.20, 0.21, 0.23, 1.0))
    _set_bm_vertex_color(p_ring, (0.88, 0.18, 0.16, 1.0))
    pol_obj = bh.bm_to_object(
        "PollerBerlin",
        bh.bm_merge([p_base, p_shaft, p_ring, p_cap]),
        ["mat_metal_props", "mat_road_marking"],
        collection=col,
        texel_meters=0.5,
        ground_pivot=True,
    )
    _export_both("props/poller_berlin_fallback.glb", [pol_obj], max_tris=400)

    # 2) ampel_berlin_fallback.glb (3.95 m hoch, > 60 Tris, Z=0 Bodenpivot, 3 Linsen)
    col = bh.reset_scene()
    dark = (0.14, 0.15, 0.16, 1.0)
    foot = bh.bm_create_cylinder(0.14, 0.11, 0.16, segs=12, center=(0.0, 0.0, 0.08), mat_idx=0)
    mast = bh.bm_create_cylinder(0.075, 0.065, 3.40, segs=12, center=(0.0, 0.0, 1.86), mat_idx=0)
    head = bh.bm_create_box((0.32, 0.24, 0.80), center=(0.0, -0.04, 3.52), mat_idx=0, bevel=0.015)
    visor_top = bh.bm_create_box((0.35, 0.29, 0.05), center=(0.0, -0.08, 3.925), mat_idx=0, bevel=0.008)
    back_rib = bh.bm_create_box((0.10, 0.08, 0.72), center=(0.0, 0.10, 3.52), mat_idx=0)
    for part in (foot, mast, head, visor_top, back_rib):
        _set_bm_vertex_color(part, dark)
    parts = [foot, mast, head, visor_top, back_rib]
    for idx, (lz, lcol) in enumerate(((3.72, (0.95, 0.16, 0.14, 1.0)), (3.52, (0.95, 0.76, 0.12, 1.0)), (3.32, (0.16, 0.90, 0.34, 1.0)))):
        lens = bh.bm_create_cylinder(0.075, 0.075, 0.05, segs=10, center=(0.0, -0.17, lz), rot_deg=(90.0, 0.0, 0.0), mat_idx=1)
        _set_bm_vertex_color(lens, lcol)
        hood = bh.bm_create_box((0.20, 0.10, 0.03), center=(0.0, -0.20, lz + 0.075), mat_idx=0)
        _set_bm_vertex_color(hood, dark)
        parts.extend([lens, hood])
    amp_obj = bh.bm_to_object(
        "AmpelBerlin",
        bh.bm_merge(parts),
        ["mat_metal_props", "mat_emissive_lamp"],
        collection=col,
        texel_meters=1.0,
        ground_pivot=True,
    )
    _export_both("props/ampel_berlin_fallback.glb", [amp_obj], max_tris=800)

    # 3) bsr_bin_fallback.glb (1.05 m hoch, > 80 Tris, Z=0 Bodenpivot)
    col = bh.reset_scene()
    bsr_orange = (0.88, 0.36, 0.06, 1.0)
    post = bh.bm_create_cylinder(0.045, 0.045, 0.70, segs=8, center=(0.0, 0.24, 0.35), mat_idx=0)
    _set_bm_vertex_color(post, (0.20, 0.21, 0.23, 1.0))
    drum = bh.bm_create_cylinder(0.24, 0.26, 0.62, segs=14, center=(0.0, 0.0, 0.62), mat_idx=0)
    hood = bh.bm_create_cylinder(0.27, 0.16, 0.14, segs=14, center=(0.0, 0.0, 0.98), mat_idx=0)
    bracket = bh.bm_create_box((0.12, 0.20, 0.10), center=(0.0, 0.16, 0.66), mat_idx=0)
    for part in (drum, hood, bracket):
        _set_bm_vertex_color(part, bsr_orange)
    bsr_obj = bh.bm_to_object(
        "BsrBin",
        bh.bm_merge([post, drum, hood, bracket]),
        ["mat_metal_props"],
        collection=col,
        texel_meters=0.5,
        ground_pivot=True,
    )
    _export_both("props/bsr_bin_fallback.glb", [bsr_obj], max_tris=500)

    # 4) bike_rack_fallback.glb (0.95 m hoch, > 60 Tris, U-Buegel auf Betonsockel)
    col = bh.reset_scene()
    steel_col = (0.24, 0.26, 0.28, 1.0)
    parts_rack: list[bmesh.types.BMesh] = []
    for sx in (-0.28, 0.28):
        plinth = bh.bm_create_cylinder(0.075, 0.065, 0.08, segs=10, center=(sx, 0.0, 0.04), mat_idx=1)
        _set_bm_vertex_color(plinth, (0.55, 0.55, 0.53, 1.0))
        leg = bh.bm_create_cylinder(0.036, 0.036, 0.72, segs=10, center=(sx, 0.0, 0.44), mat_idx=0)
        _set_bm_vertex_color(leg, steel_col)
        parts_rack.extend([plinth, leg])
    segs = 8
    for i in range(segs):
        a0 = math.pi * i / segs
        a1 = math.pi * (i + 1) / segs
        p0 = Vector((-math.cos(a0) * 0.28, 0.0, 0.79 + math.sin(a0) * 0.16))
        p1 = Vector((-math.cos(a1) * 0.28, 0.0, 0.79 + math.sin(a1) * 0.16))
        mid = (p0 + p1) * 0.5
        d = p1 - p0
        seg_len = d.length + 0.025
        ang_y = math.degrees(math.atan2(d.x, d.z))
        arch_seg = bh.bm_create_cylinder(0.036, 0.036, seg_len, segs=8, center=(mid.x, 0.0, mid.z), rot_deg=(0.0, ang_y, 0.0), mat_idx=0)
        _set_bm_vertex_color(arch_seg, steel_col)
        parts_rack.append(arch_seg)
    rack_obj = bh.bm_to_object(
        "BikeRack",
        bh.bm_merge(parts_rack),
        ["mat_metal_props", "mat_sidewalk_concrete"],
        collection=col,
        texel_meters=0.5,
        ground_pivot=True,
    )
    _export_both("props/bike_rack_fallback.glb", [rack_obj], max_tris=500)

    # 5) graffiti_panel.glb (1.0 x 1.0 x 0.02 m flache Wandtafel fuer Graffiti-MultiMesh)
    col = bh.reset_scene()
    gp_bm = bh.bm_create_box((1.0, 0.02, 1.0), center=(0.0, 0.0, 0.0), mat_idx=0)
    gp_obj = bh.bm_to_object(
        "GraffitiPanel",
        gp_bm,
        ["mat_building_plaster"],
        collection=col,
        texel_meters=1.0,
        ground_pivot=False,
    )
    _export_both("props/graffiti_panel.glb", [gp_obj], max_tris=40)


def main() -> int:
    os.makedirs(GEN_ROOT, exist_ok=True)
    os.makedirs(EXP_ROOT, exist_ok=True)
    build_vehicles_batch1()
    build_bridges_batch1()
    build_buildings_batch1()
    build_street_props_batch1()
    bh.log("=== Batch 1 komplett und validiert ===")
    return 0


if __name__ == "__main__":
    sys.exit(main())
