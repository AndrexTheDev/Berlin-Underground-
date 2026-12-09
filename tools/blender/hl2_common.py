#!/usr/bin/env python3
"""Gemeinsame Headless-Blender-Helfer (bpy 4.5 LTS) fuer Berlin Underground.

Alle hier erzeugten Modelle stehen unter CC0-1.0 (eigene Autorenschaft)
und werden mit sauberem Origin (Y=0 Boden bzw. expliziter Pivot), Bevel/Smooth-
Shading, expliziter UV-Projektion und `export_apply=True` als kompakte GLBs
exportiert.
"""
from __future__ import annotations

import math
import os
from typing import Iterable

import bpy
import bmesh
from mathutils import Euler, Matrix, Vector

CC0_NOTICE = (
    "CC0 1.0 Universal (Public Domain Dedication)\n"
    "Generated procedurally for Berlin Underground via tools/blender/build_hl2_assets.py\n"
    "with Headless Blender (bpy 4.5 LTS).\n"
)


def log(msg: str) -> None:
    print(f"[hl2_blender] {msg}", flush=True)


def reset_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def ensure_cc0_license(folder: str) -> None:
    os.makedirs(folder, exist_ok=True)
    lic = os.path.join(folder, "LICENSE-CC0.txt")
    if not os.path.exists(lic):
        with open(lic, "w", encoding="utf-8") as f:
            f.write(CC0_NOTICE)


def make_mat(
    name: str,
    rgba: tuple[float, float, float, float],
    rough: float = 0.55,
    metal: float = 0.0,
    emit: tuple[float, float, float] | None = None,
    emit_strength: float = 1.5,
    alpha: float = 1.0,
) -> bpy.types.Material:
    existing = bpy.data.materials.get(name)
    if existing is not None:
        return existing
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf is not None:
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = metal
        if alpha < 0.999 and "Alpha" in bsdf.inputs:
            bsdf.inputs["Alpha"].default_value = alpha
            mat.blend_method = "BLEND" if hasattr(mat, "blend_method") else "HASHED"
        if emit is not None and "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = (*emit, 1.0)
            bsdf.inputs["Emission Strength"].default_value = emit_strength
    return mat


def _ensure_uv_box(mesh: bpy.types.Mesh, scale: float = 1.0) -> None:
    if not mesh.uv_layers:
        mesh.uv_layers.new(name="UVMap")
    uv_layer = mesh.uv_layers.active.data
    verts = mesh.vertices
    for poly in mesh.polygons:
        n = poly.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for li in poly.loop_indices:
            co = verts[mesh.loops[li].vertex_index].co
            if az >= ax and az >= ay:
                uv_layer[li].uv = (co.x * scale, co.y * scale)
            elif ax >= ay:
                uv_layer[li].uv = (co.y * scale, co.z * scale)
            else:
                uv_layer[li].uv = (co.x * scale, co.z * scale)


def finish_bmesh(
    name: str,
    bm: bmesh.types.BMesh,
    mat: bpy.types.Material | list[bpy.types.Material],
    smooth: bool = True,
    bevel_width: float = 0.0,
    bevel_segs: int = 1,
    uv_scale: float = 1.0,
) -> bpy.types.Object:
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    if bevel_width > 0.0 and len(bm.edges) > 0:
        bmesh.ops.bevel(
            bm,
            geom=bm.edges[:],
            offset=bevel_width,
            segments=bevel_segs,
            profile=0.5,
            affect="EDGES",
            clamp_overlap=True,
        )
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    if isinstance(mat, list):
        for m in mat:
            mesh.materials.append(m)
    else:
        mesh.materials.append(mat)
    for poly in mesh.polygons:
        poly.use_smooth = smooth
    _ensure_uv_box(mesh, uv_scale)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def bm_box(
    size: tuple[float, float, float],
    center: tuple[float, float, float] = (0.0, 0.0, 0.0),
    rot_deg: tuple[float, float, float] = (0.0, 0.0, 0.0),
) -> bmesh.types.BMesh:
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    smat = Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    rmat = Euler(tuple(math.radians(a) for a in rot_deg), "XYZ").to_matrix().to_4x4()
    tmat = Matrix.Translation(center)
    bmesh.ops.transform(bm, matrix=tmat @ rmat @ smat, verts=bm.verts[:])
    return bm


def bm_cyl(
    r_bottom: float,
    r_top: float,
    height: float,
    segs: int = 16,
    center: tuple[float, float, float] = (0.0, 0.0, 0.0),
    rot_deg: tuple[float, float, float] = (0.0, 0.0, 0.0),
    cap_ends: bool = True,
) -> bmesh.types.BMesh:
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm,
        cap_ends=cap_ends,
        cap_tris=False,
        segments=segs,
        radius1=r_bottom,
        radius2=r_top,
        depth=height,
    )
    rmat = Euler(tuple(math.radians(a) for a in rot_deg), "XYZ").to_matrix().to_4x4()
    tmat = Matrix.Translation(center)
    bmesh.ops.transform(bm, matrix=tmat @ rmat, verts=bm.verts[:])
    return bm


def bm_sphere(
    radius: float,
    segs: int = 16,
    rings: int = 10,
    scale: tuple[float, float, float] = (1.0, 1.0, 1.0),
    center: tuple[float, float, float] = (0.0, 0.0, 0.0),
) -> bmesh.types.BMesh:
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=radius)
    smat = Matrix.Diagonal((scale[0], scale[1], scale[2], 1.0))
    tmat = Matrix.Translation(center)
    bmesh.ops.transform(bm, matrix=tmat @ smat, verts=bm.verts[:])
    return bm


def bm_lathe(
    profile_rz: list[tuple[float, float]],
    segs: int = 20,
    close_bottom: bool = True,
    close_top: bool = True,
    axis: str = "Z",
) -> bmesh.types.BMesh:
    """Drehkoerper aus (radius, height)-Profil. Standard: Blender-Z = oben."""
    bm = bmesh.new()
    rings: list[list[bmesh.types.BMVert]] = []
    for r, z in profile_rz:
        ring: list[bmesh.types.BMVert] = []
        rr = max(r, 0.0005)
        for i in range(segs):
            a = 2.0 * math.pi * i / segs
            x = math.cos(a) * rr
            y = math.sin(a) * rr
            if axis == "Z":
                ring.append(bm.verts.new((x, y, z)))
            elif axis == "Y":
                ring.append(bm.verts.new((x, z, y)))
            else:
                ring.append(bm.verts.new((z, x, y)))
        rings.append(ring)
    for ri in range(len(rings) - 1):
        r0 = rings[ri]
        r1 = rings[ri + 1]
        for i in range(segs):
            ni = (i + 1) % segs
            bm.faces.new((r0[i], r0[ni], r1[ni], r1[i]))
    if close_bottom and len(rings) > 0:
        bm.faces.new(list(reversed(rings[0])))
    if close_top and len(rings) > 0:
        bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def bm_torus(
    major_r: float,
    minor_r: float,
    major_segs: int = 28,
    minor_segs: int = 10,
    plane: str = "XY",
    center: tuple[float, float, float] = (0.0, 0.0, 0.0),
) -> bmesh.types.BMesh:
    bm = bmesh.new()
    rings: list[list[bmesh.types.BMVert]] = []
    for i in range(major_segs):
        phi = 2.0 * math.pi * i / major_segs
        cp, sp = math.cos(phi), math.sin(phi)
        ring: list[bmesh.types.BMVert] = []
        for j in range(minor_segs):
            th = 2.0 * math.pi * j / minor_segs
            ct, st = math.cos(th), math.sin(th)
            rad = major_r + minor_r * ct
            z_loc = minor_r * st
            if plane == "XY":
                co = (cp * rad, sp * rad, z_loc)
            elif plane == "XZ":
                co = (cp * rad, z_loc, sp * rad)
            else:
                co = (z_loc, cp * rad, sp * rad)
            ring.append(bm.verts.new((co[0] + center[0], co[1] + center[1], co[2] + center[2])))
        rings.append(ring)
    for i in range(major_segs):
        ni = (i + 1) % major_segs
        for j in range(minor_segs):
            nj = (j + 1) % minor_segs
            bm.faces.new((rings[i][j], rings[ni][j], rings[ni][nj], rings[i][nj]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def bm_extrude_2d(
    pts_xz: list[tuple[float, float]],
    thickness: float,
    center_y: float = 0.0,
) -> bmesh.types.BMesh:
    """2D-Umriss in (X, Z) entlang Blender-Y extrudiert."""
    bm = bmesh.new()
    hy = thickness * 0.5
    front = [bm.verts.new((px, center_y - hy, pz)) for px, pz in pts_xz]
    back = [bm.verts.new((px, center_y + hy, pz)) for px, pz in pts_xz]
    bm.faces.new(front)
    bm.faces.new(list(reversed(back)))
    n = len(pts_xz)
    for i in range(n):
        ni = (i + 1) % n
        bm.faces.new((front[i], back[i], back[ni], front[ni]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def add_part(
    name: str,
    bm: bmesh.types.BMesh,
    mat: bpy.types.Material,
    smooth: bool = True,
    bevel: float = 0.0,
    bevel_segs: int = 1,
    uv_scale: float = 1.0,
) -> bpy.types.Object:
    return finish_bmesh(name, bm, mat, smooth=smooth, bevel_width=bevel, bevel_segs=bevel_segs, uv_scale=uv_scale)


def join_objects(name: str, objs: Iterable[bpy.types.Object]) -> bpy.types.Object:
    items = [o for o in objs if o is not None]
    assert items, f"join_objects({name}): no objects"
    bpy.ops.object.select_all(action="DESELECT")
    for o in items:
        o.select_set(True)
    bpy.context.view_layer.objects.active = items[0]
    if len(items) > 1:
        bpy.ops.object.join()
    out = bpy.context.view_layer.objects.active
    out.name = name
    return out


def shift_z_base(objs: Iterable[bpy.types.Object], z_target: float = 0.0) -> None:
    items = list(objs)
    if not items:
        return
    zmin = min(
        (o.matrix_world @ v.co).z
        for o in items
        if o.type == "MESH" and len(o.data.vertices) > 0
        for v in o.data.vertices
    )
    dz = z_target - zmin
    for o in items:
        if o.parent is None:
            o.location.z += dz


def export_glb(path: str, objs: Iterable[bpy.types.Object], keep_hierarchy: bool = False) -> int:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    items = list(objs)
    bpy.ops.object.select_all(action="DESELECT")
    for o in items:
        o.select_set(True)
    if items:
        bpy.context.view_layer.objects.active = items[0]
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=True,
        export_apply=not keep_hierarchy,
        export_yup=True,
        export_animations=False,
        export_cameras=False,
        export_lights=False,
        export_materials="EXPORT",
        export_normals=True,
        export_texcoords=True,
    )
    sz = os.path.getsize(path) if os.path.exists(path) else -1
    log(f"wrote {os.path.relpath(path)} ({sz} B)")
    return sz
