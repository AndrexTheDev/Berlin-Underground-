#!/usr/bin/env python3
"""Headless-Blender-Generatoren fuer Hand-Requisiten (`NpcPropHelper`),
Kleidungs-Accessoires (`WardrobeSystem`) und Anatomie-Gibs (`GoreAnatomy`).
"""
from __future__ import annotations

import math
import os
import bpy

from hl2_common import (
    add_part,
    bm_box,
    bm_cyl,
    bm_extrude_2d,
    bm_lathe,
    bm_sphere,
    bm_torus,
    ensure_cc0_license,
    export_glb,
    join_objects,
    make_mat,
    reset_scene,
    shift_z_base,
)


def _hp_mats() -> dict[str, bpy.types.Material]:
    return {
        "dark": make_mat("hp_dark", (0.10, 0.11, 0.13, 1.0), rough=0.45, metal=0.25),
        "metal": make_mat("hp_metal", (0.68, 0.72, 0.76, 1.0), rough=0.24, metal=0.88),
        "wood": make_mat("hp_wood", (0.56, 0.34, 0.16, 1.0), rough=0.72),
        "wood_lt": make_mat("hp_wood_lt", (0.76, 0.60, 0.38, 1.0), rough=0.68),
        "glass_grn": make_mat("hp_glass_grn", (0.16, 0.42, 0.14, 0.85), rough=0.08, alpha=0.85),
        "glass_clr": make_mat("hp_glass_clr", (0.74, 0.84, 0.90, 0.78), rough=0.08, alpha=0.78),
        "screen": make_mat("hp_screen", (0.36, 0.68, 0.96, 1.0), rough=0.12, emit=(0.36, 0.68, 0.96), emit_strength=1.8),
        "paper": make_mat("hp_paper", (0.90, 0.88, 0.82, 1.0), rough=0.85),
        "ember": make_mat("hp_ember", (1.0, 0.36, 0.06, 1.0), rough=0.4, emit=(1.0, 0.36, 0.06), emit_strength=2.6),
        "cloth": make_mat("hp_cloth", (0.24, 0.26, 0.30, 1.0), rough=0.86),
        "kraft": make_mat("hp_kraft", (0.72, 0.56, 0.34, 1.0), rough=0.88),
        "gold": make_mat("hp_gold", (0.86, 0.68, 0.18, 1.0), rough=0.26, metal=0.82),
        "meat": make_mat("gore_meat", (0.58, 0.06, 0.07, 1.0), rough=0.25),
        "bone": make_mat("gore_bone", (0.86, 0.82, 0.72, 1.0), rough=0.62),
    }


def _export_prop(out_dir: str, fname: str, name: str, parts: list[bpy.types.Object], shift_floor: bool = False) -> None:
    obj = join_objects(name, parts)
    if shift_floor:
        shift_z_base([obj], 0.0)
    export_glb(os.path.join(out_dir, fname), [obj])


def build_hand_and_wardrobe_assets(hand_dir: str, gore_dir: str) -> None:
    ensure_cc0_license(hand_dir)
    ensure_cc0_license(gore_dir)

    # 1. Smartphone
    reset_scene()
    m = _hp_mats()
    parts = [
        add_part("PhoneBody", bm_box((0.074, 0.010, 0.148), (0.0, 0.0, 0.074)), m["dark"], bevel=0.004),
        add_part("PhoneScreen", bm_box((0.064, 0.004, 0.132), (0.0, -0.005, 0.074)), m["screen"], bevel=0.001),
        add_part("CameraBump", bm_box((0.022, 0.005, 0.024), (-0.018, 0.006, 0.126)), m["metal"], bevel=0.002),
    ]
    _export_prop(hand_dir, "smartphone.glb", "Smartphone", parts)

    # 2. Zigarette & 3. Joint
    reset_scene()
    m = _hp_mats()
    parts = [
        add_part("Filter", bm_cyl(0.0045, 0.0045, 0.022, 10, (0.0, 0.011, 0.05), (90.0, 0.0, 0.0)), m["kraft"], smooth=True),
        add_part("Paper", bm_cyl(0.0045, 0.0045, 0.058, 10, (0.0, -0.029, 0.05), (90.0, 0.0, 0.0)), m["paper"], smooth=True),
        add_part("Ember", bm_cyl(0.0046, 0.0040, 0.008, 10, (0.0, -0.062, 0.05), (90.0, 0.0, 0.0)), m["ember"], smooth=True),
    ]
    _export_prop(hand_dir, "cigarette.glb", "Cigarette", parts)

    reset_scene()
    m = _hp_mats()
    parts = [
        add_part("Tip", bm_cyl(0.004, 0.005, 0.022, 10, (0.0, 0.011, 0.05), (90.0, 0.0, 0.0)), m["kraft"], smooth=True),
        add_part("Cone", bm_cyl(0.005, 0.009, 0.076, 12, (0.0, -0.038, 0.05), (90.0, 0.0, 0.0)), m["paper"], smooth=True),
        add_part("Ember", bm_sphere(0.0092, 10, 8, center=(0.0, -0.078, 0.05)), m["ember"], smooth=True),
    ]
    _export_prop(hand_dir, "joint_cone.glb", "JointCone", parts)

    # 4. Bierflasche & 5. Wodka-Flasche & 6. Molotow
    prof = [(0.032, 0.0), (0.033, 0.11), (0.026, 0.14), (0.014, 0.19), (0.014, 0.235), (0.015, 0.242)]
    reset_scene()
    m = _hp_mats()
    parts = [
        add_part("Glass", bm_lathe(prof, 18), m["glass_grn"], smooth=True),
        add_part("Label", bm_cyl(0.0338, 0.0338, 0.070, 18, (0.0, 0.0, 0.065)), m["paper"], smooth=True),
        add_part("Cap", bm_cyl(0.016, 0.015, 0.012, 14, (0.0, 0.0, 0.246)), m["gold"], smooth=True),
    ]
    _export_prop(hand_dir, "beer_bottle.glb", "BeerBottle", parts, True)

    reset_scene()
    m = _hp_mats()
    vprof = [(0.038, 0.0), (0.040, 0.16), (0.036, 0.19), (0.015, 0.22), (0.015, 0.275)]
    parts = [
        add_part("Glass", bm_lathe(vprof, 18), m["glass_clr"], smooth=True),
        add_part("Label", bm_cyl(0.0408, 0.0408, 0.088, 18, (0.0, 0.0, 0.085)), m["paper"], smooth=True),
        add_part("Seal", bm_cyl(0.016, 0.016, 0.028, 14, (0.0, 0.0, 0.268)), m["dark"], smooth=True),
    ]
    _export_prop(hand_dir, "vodka_bottle.glb", "VodkaBottle", parts, True)

    reset_scene()
    m = _hp_mats()
    parts = [
        add_part("Glass", bm_lathe(prof, 16), m["glass_grn"], smooth=True),
        add_part("Rag", bm_cyl(0.016, 0.022, 0.11, 10, (0.0, -0.02, 0.27), (26.0, 0.0, 0.0)), m["paper"], smooth=True),
        add_part("FlameTip", bm_sphere(0.020, 10, 8, center=(0.0, -0.05, 0.32)), m["ember"], smooth=True),
    ]
    _export_prop(hand_dir, "molotov.glb", "Molotov", parts, True)

    # 7. Coffee To-Go
    reset_scene()
    m = _hp_mats()
    cprof = [(0.030, 0.0), (0.042, 0.115), (0.045, 0.125), (0.045, 0.138), (0.038, 0.144)]
    parts = [
        add_part("Cup", bm_lathe(cprof[:3], 18), m["paper"], smooth=True),
        add_part("Sleeve", bm_cyl(0.036, 0.040, 0.055, 18, (0.0, 0.0, 0.060)), m["kraft"], smooth=True),
        add_part("Lid", bm_lathe(cprof[2:], 18), m["dark"], smooth=True),
    ]
    _export_prop(hand_dir, "coffee_cup.glb", "CoffeeCup", parts, True)

    # 8. Akustik-Gitarre
    reset_scene()
    m = _hp_mats()
    parts = [
        add_part("LowerBout", bm_cyl(0.18, 0.18, 0.095, 22, (0.0, 0.0, -0.08), (90.0, 0.0, 0.0)), m["wood"], smooth=True, bevel=0.012),
        add_part("UpperBout", bm_cyl(0.14, 0.14, 0.095, 20, (0.0, 0.0, 0.10), (90.0, 0.0, 0.0)), m["wood"], smooth=True, bevel=0.012),
        add_part("Soundhole", bm_cyl(0.052, 0.052, 0.102, 18, (0.0, 0.0, 0.06), (90.0, 0.0, 0.0)), m["dark"], smooth=True),
        add_part("Bridge", bm_box((0.12, 0.016, 0.032), (0.0, -0.052, -0.10)), m["dark"], bevel=0.003),
        add_part("Neck", bm_box((0.046, 0.022, 0.44), (0.0, -0.018, 0.42)), m["wood_lt"], bevel=0.004),
        add_part("Headstock", bm_box((0.072, 0.022, 0.13), (0.0, -0.022, 0.69)), m["wood"], bevel=0.005),
    ]
    _export_prop(hand_dir, "acoustic_guitar.glb", "AcousticGuitar", parts)

    # 9. Baseballschlaeger & 10. Polizei-Tonfa
    reset_scene()
    m = _hp_mats()
    bat_prof = [(0.020, 0.0), (0.013, 0.03), (0.014, 0.25), (0.029, 0.58), (0.033, 0.76), (0.022, 0.80)]
    parts = [add_part("Bat", bm_lathe(bat_prof, 16), m["wood_lt"], smooth=True)]
    _export_prop(hand_dir, "baseball_bat.glb", "BaseballBat", parts, True)

    reset_scene()
    m = _hp_mats()
    parts = [
        add_part("Shaft", bm_cyl(0.018, 0.018, 0.56, 14, (0.0, 0.0, 0.28)), m["dark"], smooth=True, bevel=0.004),
        add_part("SideGrip", bm_cyl(0.014, 0.014, 0.14, 12, (0.0, -0.07, 0.16), (90.0, 0.0, 0.0)), m["dark"], smooth=True),
        add_part("Pommel", bm_sphere(0.024, 12, 8, center=(0.0, 0.0, 0.02)), m["dark"], smooth=True),
    ]
    _export_prop(hand_dir, "police_baton.glb", "PoliceBaton", parts, True)

    # 11. Regenschirm (`umbrella_open.glb`)
    reset_scene()
    m = _hp_mats()
    u_prof = [(0.54, 0.76), (0.48, 0.86), (0.32, 0.94), (0.05, 0.98)]
    parts = [
        add_part("Shaft", bm_cyl(0.009, 0.009, 0.96, 10, (0.0, 0.0, 0.48)), m["metal"], smooth=True),
        add_part("Handle", bm_torus(0.042, 0.012, 14, 8, "XZ", (0.042, 0.0, 0.02)), m["wood"], smooth=True),
        add_part("Canopy", bm_lathe(u_prof, 10, close_bottom=False), m["cloth"], smooth=False),
    ]
    _export_prop(hand_dir, "umbrella_open.glb", "UmbrellaOpen", parts, True)

    # 12. Besen, 13. Klemmbrett, 14. Schraubenschluessel, 15. Kamera, 16. Einkaufstueten
    reset_scene()
    m = _hp_mats()
    parts = [
        add_part("Pole", bm_cyl(0.014, 0.014, 1.28, 10, (0.0, 0.0, 0.74)), m["wood_lt"], smooth=True),
        add_part("HeadWood", bm_box((0.32, 0.06, 0.05), (0.0, 0.0, 0.11)), m["wood"], bevel=0.008),
        add_part("Bristles", bm_box((0.34, 0.07, 0.10), (0.0, 0.0, 0.045)), m["kraft"], bevel=0.005),
    ]
    _export_prop(hand_dir, "broom.glb", "Broom", parts, True)

    reset_scene()
    m = _hp_mats()
    parts = [
        add_part("Board", bm_box((0.23, 0.012, 0.31), (0.0, 0.0, 0.15)), m["wood"], bevel=0.003),
        add_part("Sheet", bm_box((0.20, 0.006, 0.27), (0.0, -0.008, 0.14)), m["paper"]),
        add_part("Clip", bm_box((0.09, 0.016, 0.032), (0.0, -0.012, 0.285)), m["metal"], bevel=0.003),
    ]
    _export_prop(hand_dir, "clipboard.glb", "Clipboard", parts)

    reset_scene()
    m = _hp_mats()
    parts = [
        add_part("Shank", bm_box((0.028, 0.010, 0.24), (0.0, 0.0, 0.12)), m["metal"], bevel=0.003),
        add_part("JawTop", bm_cyl(0.030, 0.030, 0.014, 12, (0.0, 0.0, 0.24), (90.0, 0.0, 0.0)), m["metal"], smooth=True),
        add_part("JawBot", bm_cyl(0.024, 0.024, 0.012, 12, (0.0, 0.0, 0.01), (90.0, 0.0, 0.0)), m["metal"], smooth=True),
    ]
    _export_prop(hand_dir, "wrench.glb", "Wrench", parts, True)

    reset_scene()
    m = _hp_mats()
    parts = [
        add_part("Body", bm_box((0.145, 0.056, 0.092), (0.0, 0.0, 0.046)), m["dark"], bevel=0.008),
        add_part("Prism", bm_box((0.056, 0.046, 0.032), (0.0, 0.0, 0.10)), m["dark"], bevel=0.006),
        add_part("Lens", bm_cyl(0.032, 0.028, 0.068, 18, (0.0, -0.048, 0.046), (90.0, 0.0, 0.0)), m["metal"], smooth=True),
        add_part("LensGlass", bm_cyl(0.024, 0.024, 0.006, 16, (0.0, -0.083, 0.046), (90.0, 0.0, 0.0)), m["glass_clr"], smooth=True),
    ]
    _export_prop(hand_dir, "slr_camera.glb", "SlrCamera", parts, True)

    reset_scene()
    m = _hp_mats()
    parts = [
        add_part("Bag", bm_box((0.20, 0.11, 0.28), (0.0, 0.0, 0.14)), m["kraft"], bevel=0.012),
        add_part("Loop1", bm_torus(0.045, 0.007, 14, 6, "XZ", (0.0, -0.04, 0.28)), m["paper"], smooth=True),
        add_part("Loop2", bm_torus(0.045, 0.007, 14, 6, "XZ", (0.0, 0.04, 0.28)), m["paper"], smooth=True),
    ]
    _export_prop(hand_dir, "shopping_bag.glb", "ShoppingBag", parts, True)

    # --- Wardrobe Accessoires (Passform fuer Scitizia `Cabeca` / `Peito`) ---
    reset_scene()
    m = _hp_mats()
    cap_dome = [(0.115, 0.0), (0.112, 0.045), (0.082, 0.088), (0.02, 0.105)]
    parts = [
        add_part("Crown", bm_lathe(cap_dome, 20), m["cloth"], smooth=True),
        add_part("Visor", bm_box((0.18, 0.13, 0.014), (0.0, -0.11, 0.008), (12.0, 0.0, 0.0)), m["cloth"], bevel=0.006),
        add_part("Button", bm_sphere(0.012, 10, 6, center=(0.0, 0.0, 0.108)), m["cloth"], smooth=True),
    ]
    _export_prop(hand_dir, "cap.glb", "BaseballCap", parts)

    reset_scene()
    m = _hp_mats()
    beanie_p = [(0.118, 0.0), (0.122, 0.036), (0.112, 0.042), (0.106, 0.095), (0.068, 0.145), (0.015, 0.165)]
    parts = [add_part("Beanie", bm_lathe(beanie_p, 20), m["cloth"], smooth=True)]
    _export_prop(hand_dir, "beanie.glb", "KnitBeanie", parts)

    reset_scene()
    m = _hp_mats()
    parts = [add_part("Bridge", bm_box((0.045, 0.012, 0.012), (0.0, 0.0, 0.012)), m["dark"], bevel=0.003)]
    for sx in (-0.048, 0.048):
        parts.append(add_part("Lens", bm_box((0.062, 0.008, 0.040), (sx, -0.004, 0.002)), m["dark"], bevel=0.004))
        parts.append(add_part("Temple", bm_box((0.008, 0.135, 0.010), (sx * 1.62, 0.064, 0.008)), m["dark"], bevel=0.002))
    _export_prop(hand_dir, "sunglasses.glb", "Sunglasses", parts)

    reset_scene()
    m = _hp_mats()
    mask_p = [(0.116, -0.10), (0.120, -0.02), (0.118, 0.06), (0.095, 0.13), (0.02, 0.16)]
    parts = [
        add_part("Hood", bm_lathe(mask_p, 20), m["cloth"], smooth=True),
        add_part("EyeStripe", bm_box((0.14, 0.03, 0.034), (0.0, -0.108, 0.032)), m["dark"], bevel=0.006),
    ]
    _export_prop(hand_dir, "ski_mask.glb", "SkiMask", parts)

    reset_scene()
    m = _hp_mats()
    parts = [
        add_part("FrontPlate", bm_box((0.30, 0.045, 0.34), (0.0, -0.125, 0.0)), m["cloth"], bevel=0.015),
        add_part("BackPlate", bm_box((0.30, 0.045, 0.34), (0.0, 0.125, 0.0)), m["cloth"], bevel=0.015),
    ]
    for sx in (-0.11, 0.11):
        parts.append(add_part("Shoulder", bm_box((0.065, 0.25, 0.032), (sx, 0.0, 0.18)), m["dark"], bevel=0.006))
        parts.append(add_part("Pouch", bm_box((0.075, 0.038, 0.11), (sx * 0.72, -0.155, -0.07)), m["dark"], bevel=0.008))
    _export_prop(hand_dir, "tactical_vest.glb", "TacticalVest", parts)

    # --- Gore Anatomie (`assets/gore/`) ---
    reset_scene()
    m = _hp_mats()
    parts = [
        add_part("HeartLobe", bm_sphere(0.085, 16, 12, (0.85, 0.78, 1.25), (0.0, 0.0, 0.0)), m["meat"], smooth=True),
        add_part("Aorta", bm_cyl(0.022, 0.018, 0.09, 10, (0.01, 0.0, 0.09), (0.0, 18.0, 0.0)), m["meat"], smooth=True),
    ]
    _export_prop(gore_dir, "organ_heart.glb", "OrganHeart", parts)

    reset_scene()
    m = _hp_mats()
    parts = [add_part("Sternum", bm_box((0.05, 0.03, 0.22), (0.0, -0.08, 0.0)), m["bone"], bevel=0.008)]
    for rz in (-0.07, 0.0, 0.07):
        parts.append(add_part("RibRing", bm_torus(0.11, 0.014, 16, 8, "XY", (0.0, 0.0, rz)), m["bone"], smooth=True))
    _export_prop(gore_dir, "organ_ribs.glb", "OrganRibs", parts)

    reset_scene()
    m = _hp_mats()
    parts = [
        add_part("MeatRing", bm_cyl(0.082, 0.074, 0.035, 14, (0.0, 0.0, 0.0)), m["meat"], smooth=True, bevel=0.006),
        add_part("BoneTip", bm_cyl(0.024, 0.020, 0.065, 10, (0.0, 0.0, 0.025)), m["bone"], smooth=True),
    ]
    _export_prop(gore_dir, "limb_stump_cap.glb", "LimbStumpCap", parts)
