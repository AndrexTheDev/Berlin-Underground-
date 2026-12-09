#!/usr/bin/env python3
"""Wiederverwendbares bmesh-Basismodul fuer Headless Blender (bpy 4.5 LTS).

Erzeugt saubere Low-/Mid-Poly-Geometrie (1 Blender-Einheit = 1 Meter),
normierte Pivots (Z = 0 am Bodenkontakt fuer Boden-Assets), konsistente
metrische Box-UVs (1x1 m bzw. 2x2 m), kanonische Shared-Material-Slots sowie
Validierung und `.glb`-Export ohne Cycles/Subsurf-Overhead.
"""
from __future__ import annotations

import argparse
import json
import math
import os
import struct
import sys
from typing import Any, Iterable, Sequence

import bpy
import bmesh
from mathutils import Euler, Matrix, Vector

# Kanonischer Shared-Material-Pool: Slot-Namen im GLB muessen exakt den
# geplanten `.tres`-Materialien in `assets/materials/shared/` entsprechen.
SHARED_MATERIAL_SPECS: dict[str, dict[str, Any]] = {
    "mat_asphalt_road": {
        "rgba": (0.14, 0.14, 0.15, 1.0),
        "roughness": 0.78,
        "metallic": 0.0,
    },
    "mat_sidewalk_concrete": {
        "rgba": (0.56, 0.56, 0.54, 1.0),
        "roughness": 0.88,
        "metallic": 0.0,
    },
    "mat_road_marking": {
        "rgba": (0.86, 0.83, 0.74, 1.0),
        "roughness": 0.80,
        "metallic": 0.0,
    },
    "mat_building_plaster": {
        "rgba": (0.76, 0.70, 0.61, 1.0),
        "roughness": 0.86,
        "metallic": 0.0,
    },
    "mat_building_brick": {
        "rgba": (0.45, 0.22, 0.16, 1.0),
        "roughness": 0.84,
        "metallic": 0.0,
    },
    "mat_roof_tar": {
        "rgba": (0.24, 0.23, 0.23, 1.0),
        "roughness": 0.88,
        "metallic": 0.0,
    },
    "mat_vehicle_body": {
        "rgba": (0.75, 0.76, 0.78, 1.0),
        "roughness": 0.34,
        "metallic": 0.65,
    },
    "mat_vehicle_rubber_tire": {
        "rgba": (0.09, 0.09, 0.10, 1.0),
        "roughness": 0.86,
        "metallic": 0.0,
    },
    "mat_glass_windows": {
        "rgba": (0.28, 0.42, 0.50, 0.65),
        "roughness": 0.12,
        "metallic": 0.15,
    },
    "mat_metal_props": {
        "rgba": (0.34, 0.36, 0.39, 1.0),
        "roughness": 0.46,
        "metallic": 0.78,
    },
    "mat_wood_props": {
        "rgba": (0.44, 0.30, 0.17, 1.0),
        "roughness": 0.82,
        "metallic": 0.0,
    },
    "mat_foliage_bark": {
        "rgba": (0.29, 0.22, 0.15, 1.0),
        "roughness": 0.92,
        "metallic": 0.0,
    },
    "mat_foliage_leaves": {
        "rgba": (0.22, 0.40, 0.18, 1.0),
        "roughness": 0.86,
        "metallic": 0.0,
    },
    "mat_ground_park": {
        "rgba": (0.24, 0.38, 0.18, 1.0),
        "roughness": 0.94,
        "metallic": 0.0,
    },
    "mat_emissive_lamp": {
        "rgba": (0.98, 0.90, 0.66, 1.0),
        "roughness": 0.25,
        "metallic": 0.0,
        "emission": (0.98, 0.88, 0.58),
        "emission_strength": 2.2,
    },
}

DEFAULT_MAX_TRIS = 5000


def log(msg: str) -> None:
    print(f"[bmesh_helpers] {msg}", flush=True)


def reset_scene() -> bpy.types.Collection:
    """Leert Blender-Szene und setzt metrische Einheiten (1 Einheit = 1 m)."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0
    return scene.collection


def ensure_collection(name: str) -> bpy.types.Collection:
    """Gibt eine benannte Collection zurueck oder legt sie neu an."""
    col = bpy.data.collections.get(name)
    if col is not None:
        return col
    col = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(col)
    return col


def ensure_shared_material(slot_name: str) -> bpy.types.Material:
    """Legt ein leichtgewichtiges Platzhalter-Material mit kanonischem Slot-Namen an."""
    if slot_name not in SHARED_MATERIAL_SPECS:
        valid = ", ".join(sorted(SHARED_MATERIAL_SPECS))
        raise ValueError(
            f"Unbekannter Shared-Material-Slot '{slot_name}'. Erlaubt: {valid}"
        )
    existing = bpy.data.materials.get(slot_name)
    if existing is not None:
        return existing
    spec = SHARED_MATERIAL_SPECS[slot_name]
    mat = bpy.data.materials.new(name=slot_name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf is not None:
        rgba = spec["rgba"]
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Roughness"].default_value = float(spec["roughness"])
        bsdf.inputs["Metallic"].default_value = float(spec["metallic"])
        if rgba[3] < 0.999 and "Alpha" in bsdf.inputs:
            bsdf.inputs["Alpha"].default_value = float(rgba[3])
            if hasattr(mat, "blend_method"):
                mat.blend_method = "BLEND"
        if "emission" in spec and "Emission Color" in bsdf.inputs:
            em = spec["emission"]
            bsdf.inputs["Emission Color"].default_value = (em[0], em[1], em[2], 1.0)
            bsdf.inputs["Emission Strength"].default_value = float(
                spec.get("emission_strength", 1.5)
            )
    return mat


def _transform_bm(
    bm: bmesh.types.BMesh,
    center: tuple[float, float, float] = (0.0, 0.0, 0.0),
    rot_deg: tuple[float, float, float] = (0.0, 0.0, 0.0),
    scale: tuple[float, float, float] = (1.0, 1.0, 1.0),
) -> None:
    smat = Matrix.Diagonal((scale[0], scale[1], scale[2], 1.0))
    rmat = Euler(tuple(math.radians(a) for a in rot_deg), "XYZ").to_matrix().to_4x4()
    tmat = Matrix.Translation(center)
    bmesh.ops.transform(bm, matrix=tmat @ rmat @ smat, verts=bm.verts[:])


def _set_bm_material_index(bm: bmesh.types.BMesh, mat_idx: int) -> None:
    for face in bm.faces:
        face.material_index = mat_idx


def bm_create_box(
    size: tuple[float, float, float],
    center: tuple[float, float, float] = (0.0, 0.0, 0.0),
    rot_deg: tuple[float, float, float] = (0.0, 0.0, 0.0),
    mat_idx: int = 0,
    bevel: float = 0.0,
    bevel_segs: int = 1,
) -> bmesh.types.BMesh:
    """Erstellt einen Quader mit optionalem Kanten-Bevel."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    _transform_bm(bm, center=center, rot_deg=rot_deg, scale=size)
    if bevel > 0.0:
        bmesh.ops.bevel(
            bm,
            geom=bm.edges[:],
            offset=bevel,
            segments=max(1, bevel_segs),
            profile=0.5,
            affect="EDGES",
            clamp_overlap=True,
        )
    _set_bm_material_index(bm, mat_idx)
    return bm


def bm_create_cylinder(
    r_bottom: float,
    r_top: float,
    height: float,
    segs: int = 12,
    center: tuple[float, float, float] = (0.0, 0.0, 0.0),
    rot_deg: tuple[float, float, float] = (0.0, 0.0, 0.0),
    cap_ends: bool = True,
    mat_idx: int = 0,
) -> bmesh.types.BMesh:
    """Erstellt einen Zylinder/Kegelstumpf entlang der Z-Achse (vor Rotation)."""
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm,
        cap_ends=cap_ends,
        cap_tris=False,
        segments=max(3, segs),
        radius1=r_bottom,
        radius2=r_top,
        depth=height,
    )
    _transform_bm(bm, center=center, rot_deg=rot_deg)
    _set_bm_material_index(bm, mat_idx)
    return bm


def bm_create_extruded_profile(
    profile_2d: Sequence[tuple[float, float]],
    width: float,
    axis: str = "X",
    center: tuple[float, float, float] = (0.0, 0.0, 0.0),
    mat_idx: int = 0,
    bevel: float = 0.0,
    bevel_segs: int = 1,
) -> bmesh.types.BMesh:
    """Extrudiert ein geschlossenes 2D-Profil symmetrisch um `width` entlang `axis` ('X' oder 'Y')."""
    if len(profile_2d) < 3:
        raise ValueError("Profil braucht mindestens 3 Punkte")
    bm = bmesh.new()
    half_w = width * 0.5
    front_verts: list[bmesh.types.BMVert] = []
    for u, v in profile_2d:
        if axis.upper() == "X":
            co = (-half_w, u, v)
        elif axis.upper() == "Y":
            co = (u, -half_w, v)
        else:
            raise ValueError(f"Unbekannte Extrusions-Achse: {axis}")
        front_verts.append(bm.verts.new(co))
    face = bm.faces.new(front_verts)
    res = bmesh.ops.extrude_face_region(bm, geom=[face])
    extruded_verts = [e for e in res["geom"] if isinstance(e, bmesh.types.BMVert)]
    vec = Vector((width, 0.0, 0.0)) if axis.upper() == "X" else Vector((0.0, width, 0.0))
    bmesh.ops.translate(bm, verts=extruded_verts, vec=vec)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    if bevel > 0.0:
        bmesh.ops.bevel(
            bm,
            geom=bm.edges[:],
            offset=bevel,
            segments=max(1, bevel_segs),
            profile=0.5,
            affect="EDGES",
            clamp_overlap=True,
        )
    if center != (0.0, 0.0, 0.0):
        _transform_bm(bm, center=center)
    _set_bm_material_index(bm, mat_idx)
    return bm


def bm_merge(parts: Iterable[bmesh.types.BMesh]) -> bmesh.types.BMesh:
    """Fuehrt mehrere BMesh-Teile verlustfrei inkl. Material-Slot-Indizes zusammen."""
    out = bmesh.new()
    for part in parts:
        vert_map: dict[int, bmesh.types.BMVert] = {}
        part.verts.ensure_lookup_table()
        for v in part.verts:
            vert_map[v.index] = out.verts.new(v.co)
        for f in part.faces:
            try:
                nf = out.faces.new([vert_map[v.index] for v in f.verts])
                nf.material_index = f.material_index
                nf.smooth = f.smooth
            except ValueError:
                pass
        part.free()
    out.verts.index_update()
    out.faces.index_update()
    return out


def bm_bevel_sharp_edges(
    bm: bmesh.types.BMesh,
    angle_deg: float = 35.0,
    offset: float = 0.015,
    segments: int = 1,
) -> None:
    """Bevelt ausschliesslich Kanten oberhalb des Schwellwinkels."""
    if offset <= 0.0:
        return
    threshold = math.radians(angle_deg)
    sharp_edges = []
    for e in bm.edges:
        if len(e.link_faces) == 2:
            ang = e.calc_face_angle(0.0)
            if ang >= threshold:
                sharp_edges.append(e)
        elif len(e.link_faces) == 1:
            sharp_edges.append(e)
    if sharp_edges:
        bmesh.ops.bevel(
            bm,
            geom=sharp_edges,
            offset=offset,
            segments=max(1, segments),
            profile=0.5,
            affect="EDGES",
            clamp_overlap=True,
        )


def bm_cleanup_normals(bm: bmesh.types.BMesh, merge_dist: float = 1e-4) -> None:
    """Entfernt doppelte Vertices, degenerierte Faces, N-Gons und richtet Normalen nach aussen."""
    if merge_dist > 0.0 and len(bm.verts) > 0:
        bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=merge_dist)
    zero_faces = [f for f in bm.faces if f.calc_area() < 1e-10]
    if zero_faces:
        bmesh.ops.delete(bm, geom=zero_faces, context="FACES")
    ngons = [f for f in bm.faces if len(f.verts) > 4]
    if ngons:
        bmesh.ops.triangulate(bm, faces=ngons, quad_method="BEAUTY", ngon_method="BEAUTY")
    bm.normal_update()
    if len(bm.faces) > 0:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])


def bm_shift_to_ground_pivot(bm: bmesh.types.BMesh, center_xy: bool = True) -> None:
    """Verschiebt Vertices so, dass Z_min = 0 (und optional X/Y-Mitte = 0) liegt."""
    if not bm.verts:
        return
    xs = [v.co.x for v in bm.verts]
    ys = [v.co.y for v in bm.verts]
    zs = [v.co.z for v in bm.verts]
    dx = -0.5 * (min(xs) + max(xs)) if center_xy else 0.0
    dy = -0.5 * (min(ys) + max(ys)) if center_xy else 0.0
    dz = -min(zs)
    bmesh.ops.translate(bm, verts=bm.verts[:], vec=Vector((dx, dy, dz)))


def bm_project_box_uv(
    bm: bmesh.types.BMesh,
    texel_meters: float = 1.0,
    uv_name: str = "UVMap",
) -> None:
    """Deterministische metrische Tri-Planar-/Box-UV-Projektion im Headless-BMesh."""
    if texel_meters <= 0.0:
        raise ValueError("texel_meters muss > 0 sein")
    uv_layer = bm.loops.layers.uv.get(uv_name) or bm.loops.layers.uv.new(uv_name)
    scale = 1.0 / texel_meters
    bm.normal_update()
    for face in bm.faces:
        n = face.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in face.loops:
            co = loop.vert.co
            if az >= ax and az >= ay:
                u, v = co.x * scale, co.y * scale
            elif ax >= ay:
                u, v = co.y * scale, co.z * scale
            else:
                u, v = co.x * scale, co.z * scale
            loop[uv_layer].uv = (u, v)


def bm_to_object(
    name: str,
    bm: bmesh.types.BMesh,
    material_slots: Sequence[str],
    collection: bpy.types.Collection | None = None,
    smooth_angle_deg: float = 40.0,
    texel_meters: float = 1.0,
    ground_pivot: bool = True,
    center_xy: bool = True,
    cleanup: bool = True,
    free_bm: bool = True,
) -> bpy.types.Object:
    """Wandelt ein BMesh sauber in ein Blender-Mesh-Objekt mit kanonischen Slots um."""
    if cleanup:
        bm_cleanup_normals(bm)
    if ground_pivot:
        bm_shift_to_ground_pivot(bm, center_xy=center_xy)
    bm_project_box_uv(bm, texel_meters=texel_meters)

    # Kanten-Smoothness nach Winkel setzen
    smooth_rad = math.radians(smooth_angle_deg)
    for edge in bm.edges:
        if len(edge.link_faces) == 2:
            edge.smooth = edge.calc_face_angle(0.0) <= smooth_rad
        else:
            edge.smooth = False
    for face in bm.faces:
        face.smooth = True

    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    if free_bm:
        bm.free()

    for slot_name in material_slots:
        mesh.materials.append(ensure_shared_material(slot_name))

    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    target_col = collection if collection is not None else bpy.context.scene.collection
    target_col.objects.link(obj)
    return obj


def apply_transforms(obj: bpy.types.Object) -> None:
    """Wendet Location/Rotation/Scale auf das Mesh an, sodass Scale = (1,1,1) bleibt."""
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    obj.select_set(False)


def create_lod_copy(
    obj: bpy.types.Object,
    ratio: float,
    suffix: str = "_LOD1",
    collection: bpy.types.Collection | None = None,
) -> bpy.types.Object:
    """Erstellt eine vereinfachte LOD-Kopie ueber den Decimate-Modifier (Phase 5)."""
    copy_obj = obj.copy()
    copy_obj.data = obj.data.copy()
    copy_obj.name = f"{obj.name}{suffix}"
    copy_obj.data.name = copy_obj.name
    target_col = collection if collection is not None else bpy.context.scene.collection
    target_col.objects.link(copy_obj)
    mod = copy_obj.modifiers.new(name="LODDecimate", type="DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.ratio = max(0.05, min(1.0, ratio))
    bpy.context.view_layer.objects.active = copy_obj
    copy_obj.select_set(True)
    bpy.ops.object.modifier_apply(modifier=mod.name)
    copy_obj.select_set(False)
    return copy_obj


def validate_mesh_object(
    obj: bpy.types.Object,
    max_tris: int = DEFAULT_MAX_TRIS,
    require_canonical_slots: bool = True,
) -> dict[str, Any]:
    """Prueft Polycount, UV-Layer, Skalierung, Non-Manifold-Kanten und Material-Slots."""
    if obj.type != "MESH" or obj.data is None:
        raise ValueError(f"Objekt '{obj.name}' ist kein gueltiges Mesh")
    mesh: bpy.types.Mesh = obj.data
    if len(mesh.vertices) == 0 or len(mesh.polygons) == 0:
        raise ValueError(f"Mesh '{obj.name}' ist leer")
    tris = sum(max(1, len(p.vertices) - 2) for p in mesh.polygons)
    if tris > max_tris:
        raise ValueError(
            f"Mesh '{obj.name}' hat {tris} Tris (> Budget {max_tris})"
        )
    if not mesh.uv_layers:
        raise ValueError(f"Mesh '{obj.name}' hat keinen UV-Layer")
    sx, sy, sz = obj.scale
    if not (math.isclose(sx, 1.0, abs_tol=1e-4) and math.isclose(sy, 1.0, abs_tol=1e-4) and math.isclose(sz, 1.0, abs_tol=1e-4)):
        raise ValueError(f"Mesh '{obj.name}' hat nicht angewendeten Scale {tuple(obj.scale)}")
    slots = [m.name if m else "" for m in mesh.materials]
    if not slots or any(not s for s in slots):
        raise ValueError(f"Mesh '{obj.name}' hat fehlende Material-Slots: {slots}")
    if require_canonical_slots:
        bad = [s for s in slots if s not in SHARED_MATERIAL_SPECS]
        if bad:
            raise ValueError(
                f"Mesh '{obj.name}' nutzt nicht-kanonische Material-Slots: {bad}"
            )

    bm = bmesh.new()
    bm.from_mesh(mesh)
    non_manifold = sum(1 for e in bm.edges if not e.is_manifold)
    zero_faces = sum(1 for f in bm.faces if f.calc_area() < 1e-10)
    zs = [v.co.z for v in bm.verts]
    bm.free()
    if zero_faces > 0:
        raise ValueError(f"Mesh '{obj.name}' enthaelt {zero_faces} degenerierte Faces")

    return {
        "name": obj.name,
        "verts": len(mesh.vertices),
        "faces": len(mesh.polygons),
        "tris": tris,
        "non_manifold_edges": non_manifold,
        "min_z": round(min(zs), 4),
        "max_z": round(max(zs), 4),
        "materials": slots,
    }


def export_glb(
    filepath: str,
    objects: Sequence[bpy.types.Object],
    apply_modifiers: bool = True,
    export_yup: bool = True,
) -> int:
    """Exportiert ausgewaehlte Objekte als Godot-kompatibles `.glb` und prueft die Ausgabe."""
    if not objects:
        raise ValueError("Keine Objekte zum Export uebergeben")
    os.makedirs(os.path.dirname(os.path.abspath(filepath)), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]

    bpy.ops.export_scene.gltf(
        filepath=filepath,
        export_format="GLB",
        use_selection=True,
        export_apply=apply_modifiers,
        export_yup=export_yup,
        export_normals=True,
        export_tangents=True,
        export_texcoords=True,
        export_materials="EXPORT",
        export_cameras=False,
        export_lights=False,
    )
    if not os.path.isfile(filepath):
        raise RuntimeError(f"GLB-Export fehlt: {filepath}")
    size = os.path.getsize(filepath)
    if size <= 0:
        raise RuntimeError(f"GLB-Export ist leer: {filepath}")
    return size


def inspect_glb_json(filepath: str) -> dict[str, Any]:
    """Liest den JSON-Chunk eines GLB ohne Blender-Neuimport fuer schnelle CLI-Checks."""
    with open(filepath, "rb") as f:
        header = f.read(20)
        if len(header) < 20:
            raise ValueError("Ungueltiges GLB (zu kurz)")
        magic, _version, _length, chunk_len, chunk_type = struct.unpack("<5I", header)
        if magic != 0x46546C67 or chunk_type != 0x4E4F534A:
            raise ValueError("Ungueltiger GLB-Header")
        return json.loads(f.read(chunk_len).decode("utf-8"))


def run_selftest() -> None:
    """Minimaler Headless-Selbsttest fuer Basismodul, Slots, UVs, Pivot und GLB-Export."""
    col = reset_scene()
    box_bm = bm_create_box((1.2, 0.8, 0.5), center=(0.0, 0.0, 0.25), mat_idx=0, bevel=0.03)
    cyl_bm = bm_create_cylinder(0.15, 0.12, 0.6, segs=10, center=(0.0, 0.0, 0.80), mat_idx=1)
    prof_bm = bm_create_extruded_profile(
        [(0.0, 0.0), (0.6, 0.0), (0.5, 0.3), (0.1, 0.3)],
        width=0.4,
        axis="X",
        center=(0.0, 0.0, 0.5),
        mat_idx=0,
    )
    merged = bm_merge([box_bm, cyl_bm, prof_bm])
    obj = bm_to_object(
        "SelftestAsset",
        merged,
        ["mat_metal_props", "mat_emissive_lamp"],
        collection=col,
        texel_meters=1.0,
        ground_pivot=True,
    )
    info = validate_mesh_object(obj, max_tris=1000)
    assert math.isclose(info["min_z"], 0.0, abs_tol=1e-4), f"Erwartet Z=0 Pivot: {info}"
    assert info["non_manifold_edges"] == 0, f"Non-Manifold gefunden: {info}"
    lod1 = create_lod_copy(obj, ratio=0.5, suffix="_LOD1", collection=col)
    lod_info = validate_mesh_object(lod1, max_tris=1000)
    tmp_glb = "/tmp/bmesh_helpers_selftest.glb"
    try:
        size = export_glb(tmp_glb, [obj, lod1])
        gltf = inspect_glb_json(tmp_glb)
        mat_names = [m["name"] for m in gltf.get("materials", [])]
        assert mat_names == ["mat_metal_props", "mat_emissive_lamp"], mat_names
        prim = gltf["meshes"][0]["primitives"][0]
        assert prim["attributes"].get("TEXCOORD_0") is not None
        assert prim["attributes"].get("TANGENT") is not None
        log(f"SELFTEST OK: lod0={info}, lod1={lod_info}, glb={size} B, materials={mat_names}")
    finally:
        if os.path.exists(tmp_glb):
            os.remove(tmp_glb)


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description="bmesh_helpers Basismodul")
    parser.add_argument("--selftest", action="store_true", help="Fuehrt Basismodul-Selbsttest aus")
    args = parser.parse_args(argv)
    if args.selftest:
        run_selftest()
    return 0


if __name__ == "__main__":
    raw_argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    sys.exit(main(raw_argv))
