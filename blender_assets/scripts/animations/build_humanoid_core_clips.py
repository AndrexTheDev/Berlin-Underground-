#!/usr/bin/env python3
"""Erzeugt geteilte GTA-5-Charakteranimationen auf dem Scitizia-Shared-Rig.

Nutzt die exakte 19-Knochen-Hierarchie und Ruhepose von `Esqueleto` (aus
`assets/characters/scitizia/multidao_01.glb`), entfernt aber die schwere
Figuren-Geometrie zugunsten einer winzigen Dummy-Haut (1 Dreieck), damit genau
EINE kompakte `.glb` (`assets/models/animated/characters/humanoid_core_clips.glb`)
alle 18 Kern-Clips fuer Spieler (1x AnimationTree) und NPCs (geteilte
AnimationLibrary ohne RAM-Duplikation) liefert.
"""
from __future__ import annotations

import math
import os
import sys
import bpy
import mathutils

REF_GLB = os.path.join("assets", "characters", "scitizia", "multidao_01.glb")
OUT_STAGE = os.path.join("blender_assets", "exports", "animated", "humanoid_core_clips.glb")
OUT_GAME = os.path.join("assets", "models", "animated", "characters", "humanoid_core_clips.glb")
FPS = 24


def clear_scene_and_load_rig() -> bpy.types.Object:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=REF_GLB)
    arm = bpy.data.objects.get("Esqueleto")
    if arm is None or arm.type != "ARMATURE":
        raise RuntimeError("Referenz-Armature 'Esqueleto' nicht in multidao_01.glb gefunden")

    # Alle nicht benoetigten Meshes (Icosphere, volle Figuren-Geometrie) loeschen
    # und durch ein einziges 1-Dreieck-Proxy-Mesh ersetzen, damit glTF den Skin
    # sauber exportiert ohne 300 KB Geometrie pro Library mitzuschleppen.
    for obj in list(bpy.data.objects):
        if obj != arm:
            bpy.data.objects.remove(obj, do_unlink=True)

    mesh = bpy.data.meshes.new("SharedRigProxyMesh")
    mesh.from_pydata([(0.0, 0.0, 0.0), (0.01, 0.0, 0.0), (0.0, 0.01, 0.0)], [], [(0, 1, 2)])
    mesh.update()
    proxy = bpy.data.objects.new("SharedRigProxy", mesh)
    bpy.context.collection.objects.link(proxy)
    proxy.parent = arm
    vg = proxy.vertex_groups.new(name="Quadril")
    vg.add([0, 1, 2], 1.0, "REPLACE")
    mod = proxy.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm

    # Bestehende Referenz-Actions entfernen, damit die Library sauber bleibt
    if arm.animation_data:
        arm.animation_data_clear()
    for act in list(bpy.data.actions):
        bpy.data.actions.remove(act)

    arm.animation_data_create()
    bpy.context.scene.render.fps = FPS
    return arm


def char_euler_to_bone_quat(
    arm: bpy.types.Object,
    bone_name: str,
    rx_deg: float,
    ry_deg: float,
    rz_deg: float,
) -> mathutils.Quaternion:
    """Rechnet eine intuitive Charakterraum-Drehung (Blender World/Charakter:
    +X rechts->links Achse: +Pitch nach hinten / -Pitch Bein/Arm nach vorn,
    +Y Vorwaerts-Roll, +Z Hochachse Yaw) in den jeweiligen PoseBone-Raum um."""
    bone = arm.data.bones[bone_name]
    m_rest = bone.matrix_local.to_3x3()
    r_char = mathutils.Euler(
        (math.radians(rx_deg), math.radians(ry_deg), math.radians(rz_deg)),
        "XYZ",
    ).to_matrix()
    r_local = m_rest.inverted() @ r_char @ m_rest
    return r_local.to_quaternion().normalized()


def reset_pose(arm: bpy.types.Object) -> None:
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = mathutils.Quaternion((1.0, 0.0, 0.0, 0.0))
        pb.location = mathutils.Vector((0.0, 0.0, 0.0))
        pb.scale = mathutils.Vector((1.0, 1.0, 1.0))


def build_action(
    arm: bpy.types.Object,
    name: str,
    frame_end: int,
    keyframes: dict[int, dict],
    loop: bool = True,
) -> bpy.types.Action:
    act = bpy.data.actions.new(name=name)
    act.use_fake_user = True
    arm.animation_data.action = act
    bpy.context.scene.frame_start = 0
    bpy.context.scene.frame_end = frame_end

    sorted_frames = sorted(keyframes.keys())
    for f in sorted_frames:
        reset_pose(arm)
        spec = keyframes[f]
        loc = spec.get("loc", None)
        if loc is not None:
            # In Esqueleto (90 deg Y->Z Import): x=links/rechts, y=hoch/runter, z=vor/zurueck
            arm.pose.bones["Quadril"].location = mathutils.Vector(loc)
        arm.pose.bones["Quadril"].keyframe_insert(data_path="location", frame=f)

        bones_spec: dict[str, tuple[float, float, float]] = spec.get("bones", {})
        for bn in [b.name for b in arm.data.bones]:
            rx, ry, rz = bones_spec.get(bn, (0.0, 0.0, 0.0))
            pb = arm.pose.bones[bn]
            pb.rotation_mode = "QUATERNION"
            pb.rotation_quaternion = char_euler_to_bone_quat(arm, bn, rx, ry, rz)
            pb.keyframe_insert(data_path="rotation_quaternion", frame=f)

    # Weiche Bezier-Kurven fuer natuerliche Beschleunigung/Abbremsung;
    # bei Loops zyklisch extrapolieren oder Auto-Clamped ohne Kante am Rand.
    for fc in act.fcurves:
        for kp in fc.keyframe_points:
            kp.interpolation = "BEZIER"
            kp.handle_left_type = "AUTO_CLAMPED"
            kp.handle_right_type = "AUTO_CLAMPED"
        if loop and len(fc.keyframe_points) >= 2:
            # Sicherstellen, dass Start- und Endwert exakt identisch sind
            fc.keyframe_points[-1].co[1] = fc.keyframe_points[0].co[1]

    # NLA-Track ablegen nicht noetig bei ACTIONS-Export; Action auf Frame-Range klemmen
    act.use_frame_range = True
    act.frame_start = 0
    act.frame_end = frame_end
    return act


def define_all_clips(arm: bpy.types.Object) -> list[str]:
    created: list[str] = []

    def add(name: str, end_f: int, kfs: dict[int, dict], loop: bool = True) -> None:
        build_action(arm, name, end_f, kfs, loop=loop)
        created.append(name)

    # Konvention (aus multidao_01 gemessen, Charakter blickt nach -Y in Blender):
    #   rx < 0 : Bein/Arm schwingt NACH VORN (-Y); rx > 0 : Bein/Arm schwingt ZURUECK (+Y)
    #   Canela rx > 0 : Knie beugt natuerlich nach hinten
    #   Antebraco rx < 0 : Ellbogen beugt natuerlich nach vorn
    #   Quadril loc = (lateral_x, vertical_y, fwd_back_z)

    # 1. gta_idle (84 Frames = 3.5s) — natuerliche Gewichtsverlagerung + Atmung
    idle_base = {
        "Quadril": (0.0, 2.0, -4.0),
        "Coluna": (2.0, -1.5, 2.5),
        "Peito": (2.5, -1.0, 2.5),
        "Pescoco": (-2.0, 0.5, -1.0),
        "Cabeca": (-1.5, 0.5, -2.0),
        "Braco_E": (4.0, 3.0, 3.0),
        "Antebraco_E": (-16.0, 0.0, 0.0),
        "Braco_D": (-3.0, -3.0, -4.0),
        "Antebraco_D": (-18.0, 0.0, 0.0),
        "Coxa_E": (-6.0, -2.0, 4.0),
        "Canela_E": (8.0, 0.0, 0.0),
        "Pe_E": (-2.0, 0.0, 0.0),
        "Coxa_D": (4.0, 2.0, -2.0),
        "Canela_D": (4.0, 0.0, 0.0),
        "Pe_D": (-4.0, 0.0, 0.0),
    }
    idle_inhale = {
        **idle_base,
        "Coluna": (0.5, -1.0, 3.0),
        "Peito": (0.0, -0.5, 4.0),
        "Cabeca": (-0.5, 1.0, 3.5),
        "Braco_E": (3.0, 5.0, 4.0),
        "Antebraco_E": (-19.0, 0.0, 0.0),
        "Braco_D": (-2.0, -5.0, -3.0),
        "Antebraco_D": (-21.0, 0.0, 0.0),
    }
    idle_shift = {
        **idle_base,
        "Quadril": (0.0, -1.5, 3.0),
        "Coluna": (2.5, 1.5, -2.0),
        "Peito": (3.0, 1.0, -2.0),
        "Cabeca": (-2.0, -1.5, 1.5),
        "Braco_E": (2.0, 4.0, 2.0),
        "Antebraco_E": (-20.0, 0.0, 0.0),
        "Coxa_E": (-2.0, -1.0, 2.0),
        "Canela_E": (5.0, 0.0, 0.0),
        "Coxa_D": (-5.0, 2.0, -3.0),
        "Canela_D": (9.0, 0.0, 0.0),
    }
    add("gta_idle", 84, {
        0: {"loc": (-0.022, -0.008, 0.0), "bones": idle_base},
        21: {"loc": (-0.018, -0.004, 0.0), "bones": idle_inhale},
        42: {"loc": (0.016, -0.010, 0.0), "bones": idle_shift},
        63: {"loc": (0.005, -0.005, 0.0), "bones": idle_inhale},
        84: {"loc": (-0.022, -0.008, 0.0), "bones": idle_base},
    }, loop=True)

    # 2. gta_walk (24 Frames = 1.0s) — Contact, Down, Passing, High-Point beidseitig
    def walk_pose(side: int, phase: str) -> tuple[tuple[float, float, float], dict]:
        # side=+1 -> Links vorn, side=-1 -> Rechts vorn
        if phase == "contact":
            loc = (0.024 * side, -0.036, 0.0)
            b = {
                "Quadril": (2.0, -3.5 * side, 7.0 * side),
                "Coluna": (3.0, 2.0 * side, -5.0 * side),
                "Peito": (3.0, 2.5 * side, -7.0 * side),
                "Pescoco": (-2.0, -1.0 * side, 2.0 * side),
                "Cabeca": (-2.0, -1.0 * side, 2.0 * side),
                ("Coxa_E" if side > 0 else "Coxa_D"): (-26.0, 0.0, 0.0),
                ("Canela_E" if side > 0 else "Canela_D"): (6.0, 0.0, 0.0),
                ("Pe_E" if side > 0 else "Pe_D"): (-12.0, 0.0, 0.0),
                ("Coxa_D" if side > 0 else "Coxa_E"): (20.0, 0.0, 0.0),
                ("Canela_D" if side > 0 else "Canela_E"): (16.0, 0.0, 0.0),
                ("Pe_D" if side > 0 else "Pe_E"): (18.0, 0.0, 0.0),
                ("Braco_E" if side > 0 else "Braco_D"): (18.0, 3.0 * side, 0.0),
                ("Antebraco_E" if side > 0 else "Antebraco_D"): (-14.0, 0.0, 0.0),
                ("Braco_D" if side > 0 else "Braco_E"): (-16.0, -3.0 * side, 0.0),
                ("Antebraco_D" if side > 0 else "Antebraco_E"): (-26.0, 0.0, 0.0),
            }
        elif phase == "down":
            loc = (0.032 * side, -0.048, 0.0)
            b = {
                "Quadril": (3.0, -4.5 * side, 4.0 * side),
                "Coluna": (3.5, 2.5 * side, -3.0 * side),
                "Peito": (3.5, 3.0 * side, -4.0 * side),
                "Cabeca": (-3.0, -1.5 * side, 1.0 * side),
                ("Coxa_E" if side > 0 else "Coxa_D"): (-18.0, 0.0, 0.0),
                ("Canela_E" if side > 0 else "Canela_D"): (24.0, 0.0, 0.0),
                ("Pe_E" if side > 0 else "Pe_D"): (-6.0, 0.0, 0.0),
                ("Coxa_D" if side > 0 else "Coxa_E"): (14.0, 0.0, 0.0),
                ("Canela_D" if side > 0 else "Canela_E"): (34.0, 0.0, 0.0),
                ("Pe_D" if side > 0 else "Pe_E"): (14.0, 0.0, 0.0),
                ("Braco_E" if side > 0 else "Braco_D"): (14.0, 3.0 * side, 0.0),
                ("Antebraco_E" if side > 0 else "Antebraco_D"): (-18.0, 0.0, 0.0),
                ("Braco_D" if side > 0 else "Braco_E"): (-12.0, -3.0 * side, 0.0),
                ("Antebraco_D" if side > 0 else "Antebraco_E"): (-28.0, 0.0, 0.0),
            }
        elif phase == "passing":
            loc = (0.026 * side, -0.012, 0.0)
            b = {
                "Quadril": (1.5, -2.5 * side, 0.0),
                "Coluna": (2.5, 1.5 * side, 0.0),
                "Peito": (2.5, 1.5 * side, 0.0),
                "Cabeca": (-2.0, -0.5 * side, 0.0),
                ("Coxa_E" if side > 0 else "Coxa_D"): (-2.0, 0.0, 0.0),
                ("Canela_E" if side > 0 else "Canela_D"): (8.0, 0.0, 0.0),
                ("Pe_E" if side > 0 else "Pe_D"): (-4.0, 0.0, 0.0),
                ("Coxa_D" if side > 0 else "Coxa_E"): (-12.0, 0.0, 0.0),
                ("Canela_D" if side > 0 else "Canela_E"): (44.0, 0.0, 0.0),
                ("Pe_D" if side > 0 else "Pe_E"): (8.0, 0.0, 0.0),
                ("Braco_E" if side > 0 else "Braco_D"): (0.0, 3.0 * side, 0.0),
                ("Antebraco_E" if side > 0 else "Antebraco_D"): (-20.0, 0.0, 0.0),
                ("Braco_D" if side > 0 else "Braco_E"): (0.0, -3.0 * side, 0.0),
                ("Antebraco_D" if side > 0 else "Antebraco_E"): (-22.0, 0.0, 0.0),
            }
        else:  # high
            loc = (0.008 * side, 0.010, 0.0)
            b = {
                "Quadril": (2.0, 1.0 * side, -4.0 * side),
                "Coluna": (2.5, -0.5 * side, 3.0 * side),
                "Peito": (2.5, -0.5 * side, 4.0 * side),
                "Cabeca": (-2.0, 0.0, -1.0 * side),
                ("Coxa_E" if side > 0 else "Coxa_D"): (14.0, 0.0, 0.0),
                ("Canela_E" if side > 0 else "Canela_D"): (12.0, 0.0, 0.0),
                ("Pe_E" if side > 0 else "Pe_D"): (10.0, 0.0, 0.0),
                ("Coxa_D" if side > 0 else "Coxa_E"): (-24.0, 0.0, 0.0),
                ("Canela_D" if side > 0 else "Canela_E"): (24.0, 0.0, 0.0),
                ("Pe_D" if side > 0 else "Pe_E"): (-6.0, 0.0, 0.0),
                ("Braco_E" if side > 0 else "Braco_D"): (-12.0, 3.0 * side, 0.0),
                ("Antebraco_E" if side > 0 else "Antebraco_D"): (-24.0, 0.0, 0.0),
                ("Braco_D" if side > 0 else "Braco_E"): (14.0, -3.0 * side, 0.0),
                ("Antebraco_D" if side > 0 else "Antebraco_E"): (-16.0, 0.0, 0.0),
            }
        return loc, b

    walk_kfs = {}
    for f, side, ph in [
        (0, 1, "contact"), (3, 1, "down"), (6, 1, "passing"), (9, 1, "high"),
        (12, -1, "contact"), (15, -1, "down"), (18, -1, "passing"), (21, -1, "high"),
        (24, 1, "contact"),
    ]:
        l_vec, b_map = walk_pose(side, ph)
        walk_kfs[f] = {"loc": l_vec, "bones": b_map}
    add("gta_walk", 24, walk_kfs, loop=True)

    # 3. gta_run (18 Frames = 0.75s) — dynamischer Jog mit Vorlage & Ellbogen-Pump
    def run_pose(side: int, phase: str) -> tuple[tuple[float, float, float], dict]:
        if phase == "contact":
            return (0.018 * side, -0.068, 0.0), {
                "Quadril": (6.0, -4.0 * side, 9.0 * side),
                "Coluna": (7.0, 2.0 * side, -7.0 * side),
                "Peito": (6.0, 2.0 * side, -10.0 * side),
                "Cabeca": (-8.0, -1.0 * side, 3.0 * side),
                ("Coxa_E" if side > 0 else "Coxa_D"): (-42.0, 0.0, 0.0),
                ("Canela_E" if side > 0 else "Canela_D"): (24.0, 0.0, 0.0),
                ("Pe_E" if side > 0 else "Pe_D"): (-8.0, 0.0, 0.0),
                ("Coxa_D" if side > 0 else "Coxa_E"): (28.0, 0.0, 0.0),
                ("Canela_D" if side > 0 else "Canela_E"): (52.0, 0.0, 0.0),
                ("Pe_D" if side > 0 else "Pe_E"): (22.0, 0.0, 0.0),
                ("Braco_E" if side > 0 else "Braco_D"): (34.0, 5.0 * side, 0.0),
                ("Antebraco_E" if side > 0 else "Antebraco_D"): (-64.0, 0.0, 0.0),
                ("Braco_D" if side > 0 else "Braco_E"): (-32.0, -5.0 * side, 0.0),
                ("Antebraco_D" if side > 0 else "Antebraco_E"): (-78.0, 0.0, 0.0),
            }
        if phase == "pass":
            return (0.020 * side, -0.078, 0.0), {
                "Quadril": (7.0, -2.0 * side, 0.0),
                "Coluna": (8.0, 1.0 * side, 0.0),
                "Peito": (7.0, 1.0 * side, 0.0),
                "Cabeca": (-8.0, 0.0, 0.0),
                ("Coxa_E" if side > 0 else "Coxa_D"): (-10.0, 0.0, 0.0),
                ("Canela_E" if side > 0 else "Canela_D"): (36.0, 0.0, 0.0),
                ("Coxa_D" if side > 0 else "Coxa_E"): (-20.0, 0.0, 0.0),
                ("Canela_D" if side > 0 else "Canela_E"): (74.0, 0.0, 0.0),
                ("Braco_E" if side > 0 else "Braco_D"): (6.0, 5.0 * side, 0.0),
                ("Antebraco_E" if side > 0 else "Antebraco_D"): (-70.0, 0.0, 0.0),
                ("Braco_D" if side > 0 else "Braco_E"): (-6.0, -5.0 * side, 0.0),
                ("Antebraco_D" if side > 0 else "Antebraco_E"): (-72.0, 0.0, 0.0),
            }
        return (0.005 * side, 0.024, 0.0), {
            "Quadril": (6.0, 2.0 * side, -6.0 * side),
            "Coluna": (7.0, -1.0 * side, 5.0 * side),
            "Peito": (6.0, -1.0 * side, 7.0 * side),
            "Cabeca": (-7.0, 0.0, -2.0 * side),
            ("Coxa_E" if side > 0 else "Coxa_D"): (24.0, 0.0, 0.0),
            ("Canela_E" if side > 0 else "Canela_D"): (38.0, 0.0, 0.0),
            ("Coxa_D" if side > 0 else "Coxa_E"): (-46.0, 0.0, 0.0),
            ("Canela_D" if side > 0 else "Canela_E"): (48.0, 0.0, 0.0),
            ("Braco_E" if side > 0 else "Braco_D"): (-28.0, 5.0 * side, 0.0),
            ("Antebraco_E" if side > 0 else "Antebraco_D"): (-76.0, 0.0, 0.0),
            ("Braco_D" if side > 0 else "Braco_E"): (28.0, -5.0 * side, 0.0),
            ("Antebraco_D" if side > 0 else "Antebraco_E"): (-62.0, 0.0, 0.0),
        }

    run_kfs = {}
    for f, side, ph in [
        (0, 1, "contact"), (3, 1, "pass"), (6, 1, "flight"),
        (9, -1, "contact"), (12, -1, "pass"), (15, -1, "flight"),
        (18, 1, "contact"),
    ]:
        l_vec, b_map = run_pose(side, ph)
        run_kfs[f] = {"loc": l_vec, "bones": b_map}
    add("gta_run", 18, run_kfs, loop=True)

    # 4. gta_sprint (14 Frames = 0.583s) — starke Vorlage + kraftvoller Abdruck
    def sprint_pose(side: int, phase: str) -> tuple[tuple[float, float, float], dict]:
        if phase == "drive":
            return (0.015 * side, -0.090, 0.0), {
                "Quadril": (12.0, -5.0 * side, 12.0 * side),
                "Coluna": (11.0, 2.0 * side, -10.0 * side),
                "Peito": (9.0, 2.0 * side, -13.0 * side),
                "Cabeca": (-16.0, -1.0 * side, 4.0 * side),
                ("Coxa_E" if side > 0 else "Coxa_D"): (-58.0, 0.0, 0.0),
                ("Canela_E" if side > 0 else "Canela_D"): (42.0, 0.0, 0.0),
                ("Pe_E" if side > 0 else "Pe_D"): (-10.0, 0.0, 0.0),
                ("Coxa_D" if side > 0 else "Coxa_E"): (36.0, 0.0, 0.0),
                ("Canela_D" if side > 0 else "Canela_E"): (48.0, 0.0, 0.0),
                ("Pe_D" if side > 0 else "Pe_E"): (24.0, 0.0, 0.0),
                ("Braco_E" if side > 0 else "Braco_D"): (46.0, 6.0 * side, 0.0),
                ("Antebraco_E" if side > 0 else "Antebraco_D"): (-78.0, 0.0, 0.0),
                ("Braco_D" if side > 0 else "Braco_E"): (-48.0, -6.0 * side, 0.0),
                ("Antebraco_D" if side > 0 else "Antebraco_E"): (-92.0, 0.0, 0.0),
            }
        return (0.005 * side, 0.022, 0.0), {
            "Quadril": (11.0, 2.0 * side, -8.0 * side),
            "Coluna": (10.0, -1.0 * side, 7.0 * side),
            "Peito": (9.0, -1.0 * side, 10.0 * side),
            "Cabeca": (-15.0, 0.0, -3.0 * side),
            ("Coxa_E" if side > 0 else "Coxa_D"): (34.0, 0.0, 0.0),
            ("Canela_E" if side > 0 else "Canela_D"): (56.0, 0.0, 0.0),
            ("Coxa_D" if side > 0 else "Coxa_E"): (-54.0, 0.0, 0.0),
            ("Canela_D" if side > 0 else "Canela_E"): (62.0, 0.0, 0.0),
            ("Braco_E" if side > 0 else "Braco_D"): (-44.0, 6.0 * side, 0.0),
            ("Antebraco_E" if side > 0 else "Antebraco_D"): (-88.0, 0.0, 0.0),
            ("Braco_D" if side > 0 else "Braco_E"): (42.0, -6.0 * side, 0.0),
            ("Antebraco_D" if side > 0 else "Antebraco_E"): (-74.0, 0.0, 0.0),
        }

    sprint_kfs = {}
    for f, side, ph in [
        (0, 1, "drive"), (4, 1, "flight"),
        (7, -1, "drive"), (11, -1, "flight"),
        (14, 1, "drive"),
    ]:
        l_vec, b_map = sprint_pose(side, ph)
        sprint_kfs[f] = {"loc": l_vec, "bones": b_map}
    add("gta_sprint", 14, sprint_kfs, loop=True)

    # 5. gta_crouch_idle (60 Frames = 2.5s)
    crouch_a = {
        "Quadril": (12.0, 0.0, -8.0),
        "Coluna": (10.0, 0.0, 4.0),
        "Peito": (8.0, 0.0, 4.0),
        "Pescoco": (-10.0, 0.0, 0.0),
        "Cabeca": (-12.0, 0.0, 0.0),
        "Braco_E": (-16.0, 6.0, 10.0),
        "Antebraco_E": (-46.0, 0.0, 0.0),
        "Braco_D": (-18.0, -6.0, -10.0),
        "Antebraco_D": (-48.0, 0.0, 0.0),
        "Coxa_E": (-58.0, -4.0, 6.0),
        "Canela_E": (86.0, 0.0, 0.0),
        "Pe_E": (-28.0, 0.0, 0.0),
        "Coxa_D": (-46.0, 4.0, -6.0),
        "Canela_D": (78.0, 0.0, 0.0),
        "Pe_D": (-32.0, 0.0, 0.0),
    }
    crouch_b = {**crouch_a, "Peito": (5.0, 0.0, 5.0), "Cabeca": (-10.0, 0.0, 3.0)}
    add("gta_crouch_idle", 60, {
        0: {"loc": (-0.015, -0.34, 0.0), "bones": crouch_a},
        30: {"loc": (-0.015, -0.35, 0.0), "bones": crouch_b},
        60: {"loc": (-0.015, -0.34, 0.0), "bones": crouch_a},
    }, loop=True)

    # 6. gta_crouch_walk (24 Frames = 1.0s)
    cw_l = {
        **crouch_a,
        "Quadril": (13.0, -3.0, 6.0),
        "Peito": (9.0, 2.0, -6.0),
        "Coxa_E": (-70.0, -3.0, 4.0), "Canela_E": (82.0, 0.0, 0.0), "Pe_E": (-12.0, 0.0, 0.0),
        "Coxa_D": (-34.0, 3.0, -4.0), "Canela_D": (84.0, 0.0, 0.0), "Pe_D": (-22.0, 0.0, 0.0),
        "Braco_E": (10.0, 6.0, 0.0), "Antebraco_E": (-42.0, 0.0, 0.0),
        "Braco_D": (-28.0, -6.0, 0.0), "Antebraco_D": (-52.0, 0.0, 0.0),
    }
    cw_r = {
        **crouch_a,
        "Quadril": (13.0, 3.0, -6.0),
        "Peito": (9.0, -2.0, 6.0),
        "Coxa_E": (-34.0, -3.0, 4.0), "Canela_E": (84.0, 0.0, 0.0), "Pe_E": (-22.0, 0.0, 0.0),
        "Coxa_D": (-70.0, 3.0, -4.0), "Canela_D": (82.0, 0.0, 0.0), "Pe_D": (-12.0, 0.0, 0.0),
        "Braco_E": (-28.0, 6.0, 0.0), "Antebraco_E": (-52.0, 0.0, 0.0),
        "Braco_D": (10.0, -6.0, 0.0), "Antebraco_D": (-42.0, 0.0, 0.0),
    }
    add("gta_crouch_walk", 24, {
        0: {"loc": (0.02, -0.35, 0.0), "bones": cw_l},
        6: {"loc": (0.00, -0.33, 0.0), "bones": crouch_a},
        12: {"loc": (-0.02, -0.35, 0.0), "bones": cw_r},
        18: {"loc": (0.00, -0.33, 0.0), "bones": crouch_a},
        24: {"loc": (0.02, -0.35, 0.0), "bones": cw_l},
    }, loop=True)

    # 7. gta_jump_start (8 Frames = 0.33s) — Antizipation + Absprung
    add("gta_jump_start", 8, {
        0: {"loc": (0.0, -0.02, 0.0), "bones": idle_base},
        3: {"loc": (0.0, -0.19, 0.0), "bones": {
            "Quadril": (14.0, 0.0, 0.0), "Coluna": (10.0, 0.0, 0.0), "Cabeca": (-14.0, 0.0, 0.0),
            "Coxa_E": (-46.0, 0.0, 0.0), "Canela_E": (76.0, 0.0, 0.0), "Pe_E": (-26.0, 0.0, 0.0),
            "Coxa_D": (-42.0, 0.0, 0.0), "Canela_D": (72.0, 0.0, 0.0), "Pe_D": (-24.0, 0.0, 0.0),
            "Braco_E": (32.0, 8.0, 0.0), "Antebraco_E": (-28.0, 0.0, 0.0),
            "Braco_D": (32.0, -8.0, 0.0), "Antebraco_D": (-28.0, 0.0, 0.0),
        }},
        8: {"loc": (0.0, 0.05, 0.0), "bones": {
            "Quadril": (4.0, 0.0, 0.0), "Coluna": (2.0, 0.0, 0.0), "Cabeca": (-4.0, 0.0, 0.0),
            "Coxa_E": (-48.0, 0.0, 0.0), "Canela_E": (64.0, 0.0, 0.0), "Pe_E": (12.0, 0.0, 0.0),
            "Coxa_D": (12.0, 0.0, 0.0), "Canela_D": (16.0, 0.0, 0.0), "Pe_D": (24.0, 0.0, 0.0),
            "Braco_E": (-48.0, 12.0, 0.0), "Antebraco_E": (-44.0, 0.0, 0.0),
            "Braco_D": (-36.0, -12.0, 0.0), "Antebraco_D": (-36.0, 0.0, 0.0),
        }},
    }, loop=False)

    # 8. gta_jump_air (24 Frames = 1.0s)
    air_a = {
        "Quadril": (8.0, 0.0, 0.0), "Coluna": (6.0, 0.0, 0.0), "Cabeca": (-8.0, 0.0, 0.0),
        "Coxa_E": (-52.0, 0.0, 0.0), "Canela_E": (82.0, 0.0, 0.0), "Pe_E": (16.0, 0.0, 0.0),
        "Coxa_D": (-18.0, 0.0, 0.0), "Canela_D": (54.0, 0.0, 0.0), "Pe_D": (22.0, 0.0, 0.0),
        "Braco_E": (-38.0, 18.0, 0.0), "Antebraco_E": (-52.0, 0.0, 0.0),
        "Braco_D": (-28.0, -18.0, 0.0), "Antebraco_D": (-46.0, 0.0, 0.0),
    }
    air_b = {
        **air_a,
        "Braco_E": (-46.0, 22.0, 0.0), "Braco_D": (-22.0, -22.0, 0.0),
        "Coxa_E": (-44.0, 0.0, 0.0), "Coxa_D": (-26.0, 0.0, 0.0),
    }
    add("gta_jump_air", 24, {
        0: {"loc": (0.0, 0.0, 0.0), "bones": air_a},
        12: {"loc": (0.0, 0.01, 0.0), "bones": air_b},
        24: {"loc": (0.0, 0.0, 0.0), "bones": air_a},
    }, loop=True)

    # 9. gta_jump_land (10 Frames = 0.417s) — Einfedern + Erholung
    add("gta_jump_land", 10, {
        0: {"loc": (0.0, -0.04, 0.0), "bones": air_a},
        4: {"loc": (0.0, -0.25, 0.0), "bones": {
            "Quadril": (16.0, 0.0, 0.0), "Coluna": (14.0, 0.0, 0.0), "Cabeca": (-16.0, 0.0, 0.0),
            "Coxa_E": (-54.0, 0.0, 0.0), "Canela_E": (88.0, 0.0, 0.0), "Pe_E": (-30.0, 0.0, 0.0),
            "Coxa_D": (-50.0, 0.0, 0.0), "Canela_D": (84.0, 0.0, 0.0), "Pe_D": (-28.0, 0.0, 0.0),
            "Braco_E": (-12.0, 14.0, 0.0), "Antebraco_E": (-42.0, 0.0, 0.0),
            "Braco_D": (-12.0, -14.0, 0.0), "Antebraco_D": (-42.0, 0.0, 0.0),
        }},
        10: {"loc": (-0.022, -0.008, 0.0), "bones": idle_base},
    }, loop=False)

    # 10. gta_drive_steer (48 Frames = 2.0s) — Sitzend am Lenkrad
    drive_c = {
        "Quadril": (-6.0, 0.0, 0.0), "Coluna": (4.0, 0.0, 0.0), "Peito": (4.0, 0.0, 0.0),
        "Cabeca": (0.0, 0.0, 0.0),
        "Coxa_E": (-78.0, 0.0, 4.0), "Canela_E": (76.0, 0.0, 0.0), "Pe_E": (4.0, 0.0, 0.0),
        "Coxa_D": (-78.0, 0.0, -4.0), "Canela_D": (76.0, 0.0, 0.0), "Pe_D": (4.0, 0.0, 0.0),
        "Braco_E": (-42.0, 6.0, -8.0), "Antebraco_E": (-48.0, 0.0, 0.0),
        "Braco_D": (-42.0, -6.0, 8.0), "Antebraco_D": (-48.0, 0.0, 0.0),
    }
    drive_l = {**drive_c, "Peito": (4.0, -3.0, 4.0), "Braco_E": (-36.0, 6.0, -6.0), "Braco_D": (-48.0, -6.0, 10.0)}
    drive_r = {**drive_c, "Peito": (4.0, 3.0, -4.0), "Braco_E": (-48.0, 6.0, -10.0), "Braco_D": (-36.0, -6.0, 6.0)}
    add("gta_drive_steer", 48, {
        0: {"loc": (0.0, -0.38, 0.0), "bones": drive_c},
        12: {"loc": (0.0, -0.38, 0.0), "bones": drive_l},
        24: {"loc": (0.0, -0.38, 0.0), "bones": drive_c},
        36: {"loc": (0.0, -0.38, 0.0), "bones": drive_r},
        48: {"loc": (0.0, -0.38, 0.0), "bones": drive_c},
    }, loop=True)

    # 11. gta_enter_car (20 Frames = 0.833s) — Greifen, Kopf ducken, Einsteigen
    add("gta_enter_car", 20, {
        0: {"loc": (0.0, 0.0, 0.0), "bones": idle_base},
        5: {"loc": (0.04, -0.05, 0.0), "bones": {
            "Quadril": (6.0, 0.0, -18.0), "Coluna": (8.0, 0.0, -10.0), "Peito": (8.0, 0.0, -12.0),
            "Cabeca": (-4.0, 0.0, 18.0),
            "Braco_E": (-46.0, 10.0, -12.0), "Antebraco_E": (-32.0, 0.0, 0.0),
            "Braco_D": (6.0, -4.0, 0.0), "Antebraco_D": (-22.0, 0.0, 0.0),
            "Coxa_E": (-16.0, 0.0, 0.0), "Canela_E": (24.0, 0.0, 0.0),
            "Coxa_D": (10.0, 0.0, 0.0), "Canela_D": (14.0, 0.0, 0.0),
        }},
        12: {"loc": (0.12, -0.26, 0.0), "bones": {
            "Quadril": (14.0, 0.0, -34.0), "Coluna": (18.0, 0.0, -8.0), "Peito": (14.0, 0.0, -6.0),
            "Cabeca": (12.0, 0.0, 20.0),
            "Coxa_E": (-62.0, -6.0, 12.0), "Canela_E": (74.0, 0.0, 0.0),
            "Coxa_D": (-32.0, 4.0, -4.0), "Canela_D": (42.0, 0.0, 0.0),
            "Braco_E": (-28.0, 10.0, -8.0), "Antebraco_E": (-54.0, 0.0, 0.0),
            "Braco_D": (-22.0, -10.0, 6.0), "Antebraco_D": (-46.0, 0.0, 0.0),
        }},
        20: {"loc": (0.0, -0.38, 0.0), "bones": drive_c},
    }, loop=False)

    # 12. gta_exit_car (18 Frames = 0.75s) — Aussteigen + Aufrichten
    add("gta_exit_car", 18, {
        0: {"loc": (0.0, -0.38, 0.0), "bones": drive_c},
        6: {"loc": (-0.08, -0.24, 0.0), "bones": {
            "Quadril": (12.0, 0.0, 28.0), "Coluna": (14.0, 0.0, 8.0), "Cabeca": (8.0, 0.0, -14.0),
            "Coxa_E": (-46.0, -8.0, 10.0), "Canela_E": (62.0, 0.0, 0.0),
            "Coxa_D": (-68.0, 4.0, -6.0), "Canela_D": (76.0, 0.0, 0.0),
            "Braco_E": (-24.0, 8.0, 4.0), "Antebraco_E": (-42.0, 0.0, 0.0),
            "Braco_D": (-18.0, -6.0, 0.0), "Antebraco_D": (-38.0, 0.0, 0.0),
        }},
        12: {"loc": (-0.04, -0.09, 0.0), "bones": {
            "Quadril": (6.0, 0.0, 10.0), "Coluna": (6.0, 0.0, 4.0),
            "Coxa_E": (-18.0, 0.0, 4.0), "Canela_E": (26.0, 0.0, 0.0),
            "Coxa_D": (6.0, 0.0, -2.0), "Canela_D": (12.0, 0.0, 0.0),
            "Braco_E": (6.0, 4.0, 0.0), "Antebraco_E": (-20.0, 0.0, 0.0),
            "Braco_D": (-4.0, -4.0, 0.0), "Antebraco_D": (-20.0, 0.0, 0.0),
        }},
        18: {"loc": (-0.022, -0.008, 0.0), "bones": idle_base},
    }, loop=False)

    # 13. gta_aim_pistol (48 Frames = 2.0s)
    aim_p_a = {
        "Quadril": (2.0, 0.0, -12.0), "Coluna": (3.0, 0.0, 6.0), "Peito": (3.0, 0.0, 8.0),
        "Cabeca": (-3.0, 0.0, -4.0),
        "Braco_D": (-72.0, -4.0, 14.0), "Antebraco_D": (-18.0, 0.0, 0.0),
        "Braco_E": (-64.0, 10.0, -26.0), "Antebraco_E": (-38.0, 0.0, 0.0),
        "Coxa_E": (-12.0, -2.0, 6.0), "Canela_E": (16.0, 0.0, 0.0),
        "Coxa_D": (10.0, 2.0, -6.0), "Canela_D": (12.0, 0.0, 0.0),
    }
    aim_p_b = {**aim_p_a, "Peito": (1.5, 0.0, 8.5), "Braco_D": (-70.0, -4.0, 14.0)}
    add("gta_aim_pistol", 48, {
        0: {"loc": (0.0, -0.02, 0.0), "bones": aim_p_a},
        24: {"loc": (0.0, -0.015, 0.0), "bones": aim_p_b},
        48: {"loc": (0.0, -0.02, 0.0), "bones": aim_p_a},
    }, loop=True)

    # 14. gta_aim_rifle (48 Frames = 2.0s)
    aim_r_a = {
        "Quadril": (3.0, 0.0, -22.0), "Coluna": (4.0, 0.0, 10.0), "Peito": (5.0, 0.0, 14.0),
        "Cabeca": (-4.0, 2.0, -10.0),
        "Braco_D": (-52.0, -14.0, 10.0), "Antebraco_D": (-68.0, 0.0, 0.0),
        "Braco_E": (-62.0, 12.0, -22.0), "Antebraco_E": (-46.0, 0.0, 0.0),
        "Coxa_E": (-14.0, -2.0, 8.0), "Canela_E": (20.0, 0.0, 0.0),
        "Coxa_D": (12.0, 2.0, -8.0), "Canela_D": (14.0, 0.0, 0.0),
    }
    aim_r_b = {**aim_r_a, "Peito": (3.5, 0.0, 14.5)}
    add("gta_aim_rifle", 48, {
        0: {"loc": (0.0, -0.025, 0.0), "bones": aim_r_a},
        24: {"loc": (0.0, -0.020, 0.0), "bones": aim_r_b},
        48: {"loc": (0.0, -0.025, 0.0), "bones": aim_r_a},
    }, loop=True)

    # 15. gta_shoot_recoil (7 Frames = 0.292s)
    add("gta_shoot_recoil", 7, {
        0: {"loc": (0.0, -0.02, 0.0), "bones": aim_p_a},
        2: {"loc": (0.0, -0.03, 0.015), "bones": {
            **aim_p_a,
            "Peito": (-2.0, 0.0, 10.0), "Cabeca": (2.0, 0.0, -4.0),
            "Braco_D": (-86.0, -4.0, 14.0), "Antebraco_D": (-28.0, 0.0, 0.0),
            "Braco_E": (-76.0, 10.0, -26.0),
        }},
        7: {"loc": (0.0, -0.02, 0.0), "bones": aim_p_a},
    }, loop=False)

    # 16. gta_melee_jab (11 Frames = 0.458s)
    add("gta_melee_jab", 11, {
        0: {"loc": (0.0, -0.02, 0.0), "bones": idle_base},
        2: {"loc": (0.02, -0.04, 0.01), "bones": {
            "Quadril": (4.0, 0.0, -22.0), "Coluna": (4.0, 0.0, -10.0), "Peito": (4.0, 0.0, -14.0),
            "Braco_D": (12.0, -12.0, -10.0), "Antebraco_D": (-78.0, 0.0, 0.0),
            "Braco_E": (-38.0, 10.0, -12.0), "Antebraco_E": (-68.0, 0.0, 0.0),
            "Coxa_E": (-14.0, 0.0, 0.0), "Canela_E": (20.0, 0.0, 0.0),
            "Coxa_D": (14.0, 0.0, 0.0), "Canela_D": (18.0, 0.0, 0.0),
        }},
        5: {"loc": (-0.03, -0.05, -0.04), "bones": {
            "Quadril": (6.0, 0.0, 20.0), "Coluna": (6.0, 0.0, 14.0), "Peito": (8.0, 0.0, 20.0),
            "Cabeca": (-4.0, 0.0, -18.0),
            "Braco_D": (-82.0, -6.0, 16.0), "Antebraco_D": (-8.0, 0.0, 0.0),
            "Braco_E": (-26.0, 12.0, -8.0), "Antebraco_E": (-84.0, 0.0, 0.0),
            "Coxa_E": (-22.0, 0.0, 0.0), "Canela_E": (28.0, 0.0, 0.0),
            "Coxa_D": (18.0, 0.0, 0.0), "Canela_D": (14.0, 0.0, 0.0),
        }},
        11: {"loc": (-0.022, -0.008, 0.0), "bones": idle_base},
    }, loop=False)

    # 17. gta_melee_heavy (16 Frames = 0.667s)
    add("gta_melee_heavy", 16, {
        0: {"loc": (0.0, -0.02, 0.0), "bones": idle_base},
        5: {"loc": (0.04, -0.07, 0.02), "bones": {
            "Quadril": (6.0, 0.0, -34.0), "Coluna": (6.0, 0.0, -18.0), "Peito": (6.0, 0.0, -24.0),
            "Braco_D": (-32.0, -38.0, -28.0), "Antebraco_D": (-56.0, 0.0, 0.0),
            "Braco_E": (-22.0, 16.0, 8.0), "Antebraco_E": (-58.0, 0.0, 0.0),
            "Coxa_E": (-20.0, 0.0, 0.0), "Canela_E": (28.0, 0.0, 0.0),
            "Coxa_D": (18.0, 0.0, 0.0), "Canela_D": (22.0, 0.0, 0.0),
        }},
        9: {"loc": (-0.04, -0.08, -0.05), "bones": {
            "Quadril": (10.0, 0.0, 32.0), "Coluna": (10.0, 0.0, 22.0), "Peito": (10.0, 0.0, 28.0),
            "Cabeca": (-8.0, 0.0, -26.0),
            "Braco_D": (-68.0, 18.0, 34.0), "Antebraco_D": (-18.0, 0.0, 0.0),
            "Braco_E": (14.0, 14.0, -10.0), "Antebraco_E": (-62.0, 0.0, 0.0),
            "Coxa_E": (-28.0, 0.0, 0.0), "Canela_E": (36.0, 0.0, 0.0),
            "Coxa_D": (20.0, 0.0, 0.0), "Canela_D": (18.0, 0.0, 0.0),
        }},
        16: {"loc": (-0.022, -0.008, 0.0), "bones": idle_base},
    }, loop=False)

    # 18. gta_interact (18 Frames = 0.75s)
    add("gta_interact", 18, {
        0: {"loc": (-0.022, -0.008, 0.0), "bones": idle_base},
        8: {"loc": (0.01, -0.04, -0.03), "bones": {
            "Quadril": (5.0, 0.0, 6.0), "Coluna": (8.0, 0.0, 8.0), "Peito": (8.0, 0.0, 10.0),
            "Cabeca": (-4.0, 0.0, -4.0),
            "Braco_D": (-64.0, -6.0, 10.0), "Antebraco_D": (-22.0, 0.0, 0.0),
            "Braco_E": (4.0, 4.0, 0.0), "Antebraco_E": (-24.0, 0.0, 0.0),
            "Coxa_E": (-12.0, 0.0, 0.0), "Canela_E": (18.0, 0.0, 0.0),
            "Coxa_D": (6.0, 0.0, 0.0), "Canela_D": (10.0, 0.0, 0.0),
        }},
        18: {"loc": (-0.022, -0.008, 0.0), "bones": idle_base},
    }, loop=False)

    return created


def verify_actions(arm: bpy.types.Object, names: list[str]) -> None:
    for aname in names:
        act = bpy.data.actions.get(aname)
        if act is None or len(act.fcurves) == 0:
            raise RuntimeError(f"Action fehlt oder hat 0 FCurves: {aname}")
    # Plausibilitaetsprobe in gta_walk Frame 0: linkes Bein vorn (-Y), rechter Arm vorn (-Y)
    arm.animation_data.action = bpy.data.actions["gta_walk"]
    bpy.context.scene.frame_set(0)
    bpy.context.view_layer.update()
    coxa_e_tail = arm.pose.bones["Coxa_E"].tail
    coxa_d_tail = arm.pose.bones["Coxa_D"].tail
    braco_d_tail = arm.pose.bones["Braco_D"].tail
    braco_e_tail = arm.pose.bones["Braco_E"].tail
    if not (coxa_e_tail.y < coxa_d_tail.y and braco_d_tail.y < braco_e_tail.y):
        raise RuntimeError(
            f"Walk-Kontraphase verletzt: Coxa_E.y={coxa_e_tail.y:.3f} vs Coxa_D.y={coxa_d_tail.y:.3f}, "
            f"Braco_D.y={braco_d_tail.y:.3f} vs Braco_E.y={braco_e_tail.y:.3f}"
        )
    # Kniepruefung in gta_walk Frame 6 (Swing-Phase rechts): Canela_D muss nach hinten (+Y relative zum Oberschenkel)
    bpy.context.scene.frame_set(6)
    bpy.context.view_layer.update()
    canela_d_head = arm.pose.bones["Canela_D"].head
    canela_d_tail = arm.pose.bones["Canela_D"].tail
    if canela_d_tail.y <= canela_d_head.y:
        raise RuntimeError(
            f"Knie-Beugung invertiert: Canela_D head.y={canela_d_head.y:.3f} tail.y={canela_d_tail.y:.3f}"
        )
    # Crouch-Hoehe: Quadril muss abgesenkt bleiben (~0.55 m statt 0.90 m)
    arm.animation_data.action = bpy.data.actions["gta_crouch_idle"]
    bpy.context.scene.frame_set(0)
    bpy.context.view_layer.update()
    qz = arm.pose.bones["Quadril"].head.z
    if not (0.45 <= qz <= 0.65):
        raise RuntimeError(f"Crouch-Hueft-Hoehe unplausibel: {qz:.3f} m")
    print(
        f"[verify] OK: {len(names)} Actions | walk Coxa_E.y={coxa_e_tail.y:.3f} < Coxa_D.y={coxa_d_tail.y:.3f} | "
        f"crouch hip_z={qz:.3f} m"
    )


def export_glb(path: str) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        export_animations=True,
        export_animation_mode="ACTIONS",
        export_nla_strips=False,
        export_bake_animation=False,
        export_def_bones=True,
        export_apply=False,
        export_yup=True,
    )


def main() -> int:
    arm = clear_scene_and_load_rig()
    names = define_all_clips(arm)
    verify_actions(arm, names)
    export_glb(OUT_STAGE)
    export_glb(OUT_GAME)
    sz = os.path.getsize(OUT_GAME)
    print(f"[build_humanoid_core_clips] Exportiert: {OUT_GAME} ({sz / 1024.0:.1f} KB, {len(names)} Clips)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
