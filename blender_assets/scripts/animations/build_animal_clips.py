#!/usr/bin/env python3
"""Builds animated quadruped/wildlife GLBs for Boar and Squirrel into assets/models/animated/characters/.

Run:
    BPY_BUILD_DIR=build/toolchain/bpy tools/blender/run_bpy.sh blender_assets/scripts/animations/build_animal_clips.py
"""
import math
import os
import bpy
from mathutils import Euler, Matrix, Vector

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
OUT_DIR = os.path.join(REPO, "assets", "models", "animated", "characters")
os.makedirs(OUT_DIR, exist_ok=True)


def set_char_euler(arm_obj, bone_name: str, rx: float, ry: float, rz: float,
                   loc: Vector | None = None) -> None:
    pb = arm_obj.pose.bones.get(bone_name)
    if pb is None:
        return
    rest = arm_obj.data.bones[bone_name].matrix_local.to_3x3()
    r_char = Euler((rx, ry, rz), "XYZ").to_matrix()
    r_local = rest.inverted() @ r_char @ rest
    pb.rotation_mode = "QUATERNION"
    pb.rotation_quaternion = r_local.to_quaternion()
    if loc is not None:
        pb.location = rest.inverted() @ loc


def key_pose_bones(arm_obj, names: list[str], frame: int) -> None:
    for b in names:
        pb = arm_obj.pose.bones.get(b)
        if pb is None:
            continue
        pb.keyframe_insert(data_path="rotation_quaternion", frame=frame)
        pb.keyframe_insert(data_path="location", frame=frame)


def finalize_action_nla(arm_obj, action_name: str, fps: int = 30) -> None:
    if arm_obj.animation_data is None or arm_obj.animation_data.action is None:
        return
    act = arm_obj.animation_data.action
    act.name = action_name
    for fcu in act.fcurves:
        for kp in fcu.keyframe_points:
            kp.interpolation = "BEZIER"
            kp.handle_left_type = "AUTO_CLAMPED"
            kp.handle_right_type = "AUTO_CLAMPED"
    track = arm_obj.animation_data.nla_tracks.new()
    track.name = action_name
    strip = track.strips.new(action_name, int(act.frame_range[0]), act)
    strip.name = action_name
    arm_obj.animation_data.action = None


def reset_pose(arm_obj) -> None:
    for pb in arm_obj.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
        pb.location = (0.0, 0.0, 0.0)


def build_boar() -> str:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    src = os.path.join(REPO, "assets", "characters", "animals", "Boar.glb")
    bpy.ops.import_scene.gltf(filepath=src)
    mesh_obj = bpy.data.objects["Plano"]

    # Create clean 8-bone quadruped rig matching exact Boar mesh coords
    arm_data = bpy.data.armatures.new("BoarArmature")
    arm_obj = bpy.data.objects.new("BoarArmature", arm_data)
    bpy.context.scene.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")

    specs = [
        ("root", None, (0.0, 0.25, -0.30), (0.0, 0.25, 0.15)),
        ("spine", "root", (0.0, 0.25, -0.15), (0.0, -0.75, -0.10)),
        ("head", "spine", (0.0, -0.82, -0.05), (0.0, -1.78, -0.12)),
        ("tail", "root", (0.0, 1.32, 0.02), (0.0, 1.65, -0.18)),
        ("leg_fl", "spine", (-0.23, -0.58, -0.52), (-0.23, -0.60, -1.45)),
        ("leg_fr", "spine", (0.23, -0.58, -0.52), (0.23, -0.60, -1.45)),
        ("leg_bl", "root", (-0.22, 1.02, -0.52), (-0.22, 1.04, -1.46)),
        ("leg_br", "root", (0.22, 1.02, -0.52), (0.22, 1.04, -1.46)),
    ]
    eb = arm_data.edit_bones
    created = {}
    for name, parent, head, tail in specs:
        b = eb.new(name)
        b.head = Vector(head)
        b.tail = Vector(tail)
        if parent:
            b.parent = created[parent]
        created[name] = b
    bpy.ops.object.mode_set(mode="OBJECT")

    # Assign smooth anatomical weights to Boar vertices
    for bname, _, _, _ in specs:
        mesh_obj.vertex_groups.new(name=bname)
    for v in mesh_obj.data.vertices:
        p = mesh_obj.matrix_world @ v.co
        w: dict[str, float] = {}
        if p.z < -0.62:
            # Legs cleanly split by X/Y
            side = "l" if p.x < 0.0 else "r"
            fb = "f" if p.y < 0.15 else "b"
            bname = f"leg_{fb}{side}"
            leg_blend = min(1.0, (-0.62 - p.z) / 0.35)
            w[bname] = leg_blend
            w["spine" if fb == "f" else "root"] = 1.0 - leg_blend
        elif p.y < -0.92:
            t = min(1.0, (-0.92 - p.y) / 0.35)
            w["head"] = t
            w["spine"] = 1.0 - t
        elif p.y > 1.32 and p.z > -0.45:
            w["tail"] = 0.85
            w["root"] = 0.15
        elif p.y < 0.25:
            t = min(1.0, (0.25 - p.y) / 0.45)
            w["spine"] = t
            w["root"] = 1.0 - t
        else:
            w["root"] = 1.0
        tot = sum(w.values()) or 1.0
        for bn, val in w.items():
            mesh_obj.vertex_groups[bn].add([v.index], val / tot, "REPLACE")

    mesh_obj.parent = arm_obj
    mod = mesh_obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj

    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="POSE")
    all_bones = [s[0] for s in specs]

    # 1. Idle (sniffing / breathing loop)
    arm_obj.animation_data_create()
    act = bpy.data.actions.new("Idle")
    arm_obj.animation_data.action = act
    for f, k in [(0, 0.0), (18, 0.5), (36, 1.0)]:
        s = math.sin(k * math.tau)
        c = math.cos(k * math.tau)
        reset_pose(arm_obj)
        set_char_euler(arm_obj, "root", 0.0, 0.0, 0.0, Vector((0, 0, s * 0.025)))
        set_char_euler(arm_obj, "head", 0.14 + s * 0.10, c * 0.08, 0.0)
        set_char_euler(arm_obj, "tail", s * 0.08, c * 0.12, 0.0)
        key_pose_bones(arm_obj, all_bones, f)
    finalize_action_nla(arm_obj, "Idle")

    # 2. Walk (4-beat trot)
    act = bpy.data.actions.new("Walk")
    arm_obj.animation_data.action = act
    for step in range(9):
        f = step * 3
        ph = (step / 8.0) * math.tau
        s = math.sin(ph)
        s_opp = math.sin(ph + math.pi)
        reset_pose(arm_obj)
        set_char_euler(arm_obj, "root", math.sin(ph * 2) * 0.03, 0.0, s * 0.03,
                       Vector((0, 0, abs(math.sin(ph)) * 0.05)))
        set_char_euler(arm_obj, "spine", 0.0, 0.0, -s * 0.04)
        set_char_euler(arm_obj, "head", 0.08 + math.sin(ph * 2) * 0.06, 0.0, 0.0)
        set_char_euler(arm_obj, "leg_fl", s * 0.42, 0.0, 0.0)
        set_char_euler(arm_obj, "leg_br", s * 0.40, 0.0, 0.0)
        set_char_euler(arm_obj, "leg_fr", s_opp * 0.42, 0.0, 0.0)
        set_char_euler(arm_obj, "leg_bl", s_opp * 0.40, 0.0, 0.0)
        set_char_euler(arm_obj, "tail", 0.15, math.sin(ph * 2) * 0.18, 0.0)
        key_pose_bones(arm_obj, all_bones, f)
    finalize_action_nla(arm_obj, "Walk")

    # 3. Run / Gallop (bounding stride)
    act = bpy.data.actions.new("Run")
    arm_obj.animation_data.action = act
    for step in range(9):
        f = step * 2
        ph = (step / 8.0) * math.tau
        sf = math.sin(ph)
        sb = math.sin(ph + 0.65)
        reset_pose(arm_obj)
        set_char_euler(arm_obj, "root", sf * 0.10, 0.0, 0.0,
                       Vector((0, 0, max(0.0, math.sin(ph)) * 0.14)))
        set_char_euler(arm_obj, "spine", -sf * 0.14, 0.0, 0.0)
        set_char_euler(arm_obj, "head", -0.10 + sf * 0.08, 0.0, 0.0)
        set_char_euler(arm_obj, "leg_fl", sf * 0.68, 0.0, 0.0)
        set_char_euler(arm_obj, "leg_fr", math.sin(ph + 0.35) * 0.68, 0.0, 0.0)
        set_char_euler(arm_obj, "leg_bl", -sb * 0.65, 0.0, 0.0)
        set_char_euler(arm_obj, "leg_br", -math.sin(ph + 1.0) * 0.65, 0.0, 0.0)
        set_char_euler(arm_obj, "tail", 0.35, sf * 0.25, 0.0)
        key_pose_bones(arm_obj, all_bones, f)
    finalize_action_nla(arm_obj, "Run")

    bpy.ops.object.mode_set(mode="OBJECT")
    out_path = os.path.join(OUT_DIR, "boar_animated.glb")
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        export_animations=True,
        export_nla_strips=True,
        export_def_bones=False,
    )
    print("Exported:", out_path, os.path.getsize(out_path))
    return out_path


def build_squirrel() -> str:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    src = os.path.join(REPO, "assets", "characters", "animals", "Squirrel.glb")
    bpy.ops.import_scene.gltf(filepath=src)
    arm_obj = bpy.data.objects["squirrel_armature"]
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="POSE")

    bones = ["root", "spine", "spine.001", "spine.002", "spine.003",
             "head", "ear.L", "ear.R", "tail", "tail.001", "tail.002", "tail.003",
             "uuleg.L", "uleg.L", "uuleg.R", "uleg.R", "arm.L", "arm.001.L", "arm.R", "arm.001.R"]

    # 1. Idle (upright alert / tail twitch)
    arm_obj.animation_data_create()
    act = bpy.data.actions.new("Idle")
    arm_obj.animation_data.action = act
    for f, k in [(0, 0.0), (15, 0.5), (30, 1.0)]:
        s = math.sin(k * math.tau)
        c = math.cos(k * math.tau)
        reset_pose(arm_obj)
        set_char_euler(arm_obj, "root", 0.0, 0.0, 0.0, Vector((0, 0, s * 0.06)))
        set_char_euler(arm_obj, "spine.001", -0.15 + s * 0.05, 0.0, 0.0)
        set_char_euler(arm_obj, "head", 0.12 + c * 0.08, s * 0.22, 0.0)
        set_char_euler(arm_obj, "tail", 0.20 + s * 0.14, 0.0, c * 0.06)
        set_char_euler(arm_obj, "tail.001", 0.25 + s * 0.16, 0.0, 0.0)
        set_char_euler(arm_obj, "tail.002", 0.18 - s * 0.12, 0.0, 0.0)
        key_pose_bones(arm_obj, bones, f)
    finalize_action_nla(arm_obj, "Idle")

    # 2. Walk (quick scurry hop)
    act = bpy.data.actions.new("Walk")
    arm_obj.animation_data.action = act
    for step in range(9):
        f = step * 2
        ph = (step / 8.0) * math.tau
        s = math.sin(ph)
        reset_pose(arm_obj)
        set_char_euler(arm_obj, "root", s * 0.12, 0.0, 0.0, Vector((0, 0, max(0.0, s) * 0.22)))
        set_char_euler(arm_obj, "spine", -s * 0.15, 0.0, 0.0)
        set_char_euler(arm_obj, "spine.002", s * 0.14, 0.0, 0.0)
        set_char_euler(arm_obj, "head", 0.10 - s * 0.08, 0.0, 0.0)
        set_char_euler(arm_obj, "arm.L", s * 0.50, 0.0, 0.0)
        set_char_euler(arm_obj, "arm.R", math.sin(ph + 0.4) * 0.50, 0.0, 0.0)
        set_char_euler(arm_obj, "uuleg.L", -s * 0.45, 0.0, 0.0)
        set_char_euler(arm_obj, "uuleg.R", -math.sin(ph + 0.4) * 0.45, 0.0, 0.0)
        set_char_euler(arm_obj, "tail", 0.30 + s * 0.20, 0.0, 0.0)
        set_char_euler(arm_obj, "tail.001", 0.25 - s * 0.18, 0.0, 0.0)
        key_pose_bones(arm_obj, bones, f)
    finalize_action_nla(arm_obj, "Walk")

    # 3. Run (fast bounding)
    act = bpy.data.actions.new("Run")
    arm_obj.animation_data.action = act
    for step in range(7):
        f = step * 2
        ph = (step / 6.0) * math.tau
        s = math.sin(ph)
        reset_pose(arm_obj)
        set_char_euler(arm_obj, "root", s * 0.22, 0.0, 0.0, Vector((0, 0, max(0.0, s) * 0.38)))
        set_char_euler(arm_obj, "spine", -s * 0.24, 0.0, 0.0)
        set_char_euler(arm_obj, "spine.002", s * 0.22, 0.0, 0.0)
        set_char_euler(arm_obj, "arm.L", s * 0.72, 0.0, 0.0)
        set_char_euler(arm_obj, "arm.R", s * 0.72, 0.0, 0.0)
        set_char_euler(arm_obj, "uuleg.L", -s * 0.68, 0.0, 0.0)
        set_char_euler(arm_obj, "uuleg.R", -s * 0.68, 0.0, 0.0)
        set_char_euler(arm_obj, "tail", 0.10 + s * 0.26, 0.0, 0.0)
        key_pose_bones(arm_obj, bones, f)
    finalize_action_nla(arm_obj, "Run")

    bpy.ops.object.mode_set(mode="OBJECT")
    out_path = os.path.join(OUT_DIR, "squirrel_animated.glb")
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        export_animations=True,
        export_nla_strips=True,
        export_def_bones=False,
    )
    print("Exported:", out_path, os.path.getsize(out_path))
    return out_path


if __name__ == "__main__":
    build_boar()
    build_squirrel()
