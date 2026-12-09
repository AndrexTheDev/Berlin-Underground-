#!/usr/bin/env python3
"""Headless-Blender-Generatoren fuer Polizei-Hubschrauber, BVG-Doppeldecker
und detaillierte Fahrzeug-Cockpits (`assets/vehicles/{models,cockpit}/`).
"""
from __future__ import annotations

import math
import os
import bpy
import bmesh
from mathutils import Euler, Matrix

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


def build_police_helicopter(out_path: str) -> None:
    """Eurocopter EC-135 Bundespolizei-Hubschrauber (separater MainRotor & TailRotor)."""
    reset_scene()
    ensure_cc0_license(os.path.dirname(out_path))

    hull_blue = make_mat("heli_hull_blue", (0.07, 0.14, 0.28, 1.0), rough=0.32, metal=0.45)
    hull_silver = make_mat("heli_hull_silver", (0.76, 0.79, 0.84, 1.0), rough=0.28, metal=0.65)
    stripe_yel = make_mat("heli_stripe_yel", (0.95, 0.82, 0.10, 1.0), rough=0.35, metal=0.20)
    canopy_glass = make_mat("heli_glass", (0.08, 0.16, 0.24, 0.72), rough=0.08, metal=0.20, alpha=0.72)
    dark_metal = make_mat("heli_dark_metal", (0.12, 0.13, 0.15, 1.0), rough=0.42, metal=0.75)
    blade_mat = make_mat("heli_blade", (0.14, 0.15, 0.17, 1.0), rough=0.38, metal=0.40)
    blade_tip = make_mat("heli_blade_tip", (0.95, 0.78, 0.12, 1.0), rough=0.35)
    search_glow = make_mat("heli_search_glow", (1.0, 0.96, 0.85, 1.0), rough=0.1, emit=(1.0, 0.96, 0.85), emit_strength=3.2)
    beacon_red = make_mat("heli_beacon", (0.95, 0.15, 0.12, 1.0), rough=0.2, emit=(0.95, 0.15, 0.12), emit_strength=2.8)

    body_parts: list[bpy.types.Object] = []

    # Hinweis Blender->Godot export_yup: Blender (-Y)=Godot (-Z Front), Blender (+Z)=Godot (+Y Up).
    # Tropfenfoermiger Rumpf entlang Blender-Y (Bug bei -Y, Heck bei +Y)
    fuselage_bm = bm_sphere(1.0, segs=24, rings=14, scale=(0.95, 2.35, 0.92), center=(0.0, 0.10, 1.28))
    body_parts.append(add_part("FuselageShell", fuselage_bm, hull_blue, smooth=True))

    # Silberner Unterbau & Polizei-Warnstreifen an der Flanke
    belly_bm = bm_sphere(0.88, segs=20, rings=10, scale=(0.92, 2.10, 0.56), center=(0.0, 0.18, 0.88))
    body_parts.append(add_part("BellySilver", belly_bm, hull_silver, smooth=True))
    for sx in (-0.91, 0.91):
        body_parts.append(add_part("WarnStripe", bm_box((0.06, 2.6, 0.14), (sx, 0.15, 1.15)), stripe_yel, bevel=0.015))
        body_parts.append(add_part("SideDoorGlass", bm_box((0.06, 1.05, 0.54), (sx, 0.12, 1.48)), canopy_glass, bevel=0.02))

    # Getoente Panorama-Cockpitkanzel vorne (-Y)
    canopy_bm = bm_sphere(0.84, segs=20, rings=12, scale=(0.96, 1.45, 0.82), center=(0.0, -1.05, 1.38))
    body_parts.append(add_part("CanopyGlass", canopy_bm, canopy_glass, smooth=True))
    body_parts.append(add_part("CanopyRib", bm_box((0.08, 1.25, 0.08), (0.0, -1.25, 1.82), (24.0, 0.0, 0.0)), dark_metal, bevel=0.015))

    # Turbinengehaeuse auf dem Dach + doppelte Abgasduesen
    cowling_bm = bm_cyl(0.56, 0.44, 2.25, segs=16, center=(0.0, 0.55, 2.18), rot_deg=(90.0, 0.0, 0.0))
    body_parts.append(add_part("TurbineCowling", cowling_bm, hull_silver, smooth=True, bevel=0.03))
    for sx in (-0.28, 0.28):
        exh = bm_cyl(0.14, 0.11, 0.58, segs=14, center=(sx, 1.72, 2.14), rot_deg=(82.0, 0.0, 0.0))
        body_parts.append(add_part("Exhaust", exh, dark_metal, smooth=True))
    # Rotorkopf-Dom
    body_parts.append(add_part("MastFairing", bm_cyl(0.24, 0.18, 0.42, segs=16, center=(0.0, 0.05, 2.52)), dark_metal, smooth=True))

    # Konischer Heckausleger (+Y) + Hoehenleitwerk + ummantelter Fenestron-Heckrotor
    tail_boom = bm_cyl(0.42, 0.16, 3.75, segs=16, center=(0.0, 3.25, 1.62), rot_deg=(93.0, 0.0, 0.0))
    body_parts.append(add_part("TailBoom", tail_boom, hull_blue, smooth=True))
    # Hoehenleitwerk-Flossen mit Endscheiben
    body_parts.append(add_part("HStab", bm_box((1.95, 0.42, 0.06), (0.0, 3.95, 1.68)), hull_blue, bevel=0.015))
    for sx in (-0.98, 0.98):
        body_parts.append(add_part("Endplate", bm_box((0.06, 0.44, 0.36), (sx, 3.95, 1.72)), stripe_yel, bevel=0.01))
    # Fenestron-Seitenleitwerk (Ring + obere Flosse)
    fin_bm = bm_box((0.14, 0.92, 1.35), (0.0, 5.18, 2.10), (-16.0, 0.0, 0.0))
    body_parts.append(add_part("TailFin", fin_bm, hull_blue, bevel=0.03))
    shroud_bm = bm_torus(0.48, 0.11, major_segs=24, minor_segs=10, plane="YZ", center=(0.0, 5.10, 1.66))
    body_parts.append(add_part("FenestronShroud", shroud_bm, hull_silver, smooth=True))
    body_parts.append(add_part("TailBeacon", bm_cyl(0.06, 0.05, 0.12, segs=12, center=(0.0, 5.38, 2.78)), beacon_red, smooth=True))

    # Landekufen (2 Kufen + 4 Querstreben + Trittstufen)
    for sx in (-1.05, 1.05):
        skid = bm_cyl(0.055, 0.055, 3.65, segs=12, center=(sx, 0.05, 0.10), rot_deg=(90.0, 0.0, 0.0))
        body_parts.append(add_part("SkidTube", skid, dark_metal, smooth=True))
        tip = bm_cyl(0.055, 0.04, 0.45, segs=12, center=(sx, -1.90, 0.24), rot_deg=(55.0, 0.0, 0.0))
        body_parts.append(add_part("SkidTip", tip, dark_metal, smooth=True))
        step = bm_box((0.14, 1.35, 0.04), (sx * 0.94, -0.05, 0.44))
        body_parts.append(add_part("SkidStep", step, hull_silver, bevel=0.01))
        for sy in (-0.82, 0.85):
            strut = bm_cyl(0.045, 0.045, 0.82, segs=10, center=(sx * 0.78, sy, 0.48), rot_deg=(0.0, -32.0 if sx > 0 else 32.0, 0.0))
            body_parts.append(add_part("SkidStrut", strut, dark_metal, smooth=True))

    # Bug-Suchscheinwerfer-Kugel + Kabelschneider
    body_parts.append(add_part("SearchPod", bm_sphere(0.18, segs=16, rings=10, center=(0.0, -1.55, 0.72)), dark_metal, smooth=True))
    body_parts.append(add_part("SearchLens", bm_cyl(0.13, 0.12, 0.08, segs=14, center=(0.0, -1.68, 0.64), rot_deg=(62.0, 0.0, 0.0)), search_glow, smooth=True))
    body_parts.append(add_part("WireCutter", bm_box((0.04, 0.28, 0.34), (0.0, -1.45, 2.02), (-25.0, 0.0, 0.0)), dark_metal, bevel=0.008))

    body = join_objects("HelicopterBody", body_parts)

    # Separater drehbarer MainRotor (Pivot exakt auf Hub (0, 0.05, 2.74))
    mr_parts: list[bpy.types.Object] = []
    mr_parts.append(add_part("RotorHub", bm_cyl(0.24, 0.20, 0.22, segs=16, center=(0.0, 0.0, 0.0)), dark_metal, smooth=True))
    for bi in range(4):
        ang_deg = bi * 90.0
        ang = math.radians(ang_deg)
        bx = math.cos(ang) * 2.15
        by = math.sin(ang) * 2.15
        blade = add_part(f"Blade_{bi}", bm_box((3.85, 0.24, 0.035), (bx, by, 0.04), (6.0, 0.0, ang_deg)), blade_mat, bevel=0.008)
        tip = add_part(f"BladeTip_{bi}", bm_box((0.36, 0.24, 0.038), (math.cos(ang) * 4.02, math.sin(ang) * 4.02, 0.04), (6.0, 0.0, ang_deg)), blade_tip, bevel=0.006)
        mr_parts.extend([blade, tip])
    main_rotor = join_objects("MainRotor", mr_parts)
    main_rotor.location = (0.0, 0.05, 2.74)
    main_rotor.parent = body

    # Separater drehbarer Fenestron-TailRotor (Pivot im Ring (0.0, 5.10, 1.66))
    tr_parts: list[bpy.types.Object] = []
    tr_parts.append(add_part("TailHub", bm_cyl(0.11, 0.11, 0.14, segs=12, center=(0.0, 0.0, 0.0), rot_deg=(0.0, 90.0, 0.0)), dark_metal, smooth=True))
    for bi in range(6):
        ang_deg = bi * 60.0
        ang = math.radians(ang_deg)
        tb = add_part(f"TailBlade_{bi}", bm_box((0.03, 0.09, 0.36), (0.0, math.sin(ang) * 0.24, math.cos(ang) * 0.24), (-ang_deg, 0.0, 0.0)), blade_tip, bevel=0.004)
        tr_parts.append(tb)
    tail_rotor = join_objects("TailRotor", tr_parts)
    tail_rotor.location = (0.0, 5.10, 1.66)
    tail_rotor.parent = body

    bpy.context.view_layer.update()
    shift_z_base([body], 0.0)
    # Mit keep_hierarchy=True werden parent-child-Rotoren im GLB sauber behalten; vorher Transform-Bake?
    # Vorsicht: export_apply=False haelt MainRotor & TailRotor als echte Kind-Nodes!
    export_glb(out_path, [body, main_rotor, tail_rotor], keep_hierarchy=True)


def build_bvg_doubledecker(out_path: str) -> None:
    """Berliner BVG Doppeldecker MAN Lion's City DD (10.8 x 2.55 x 4.05 m)."""
    reset_scene()
    ensure_cc0_license(os.path.dirname(out_path))

    bvg_yellow = make_mat("bvg_yellow", (0.96, 0.78, 0.09, 1.0), rough=0.35, metal=0.15)
    dark_skirt = make_mat("bvg_skirt", (0.14, 0.15, 0.17, 1.0), rough=0.55, metal=0.25)
    roof_white = make_mat("bvg_roof", (0.86, 0.87, 0.88, 1.0), rough=0.50)
    glass_dark = make_mat("bvg_glass", (0.10, 0.16, 0.22, 0.72), rough=0.08, metal=0.20, alpha=0.72)
    rubber = make_mat("bvg_rubber", (0.08, 0.08, 0.09, 1.0), rough=0.86)
    rim_metal = make_mat("bvg_rim", (0.68, 0.70, 0.74, 1.0), rough=0.30, metal=0.82)
    led_amber = make_mat("bvg_led", (1.0, 0.74, 0.10, 1.0), rough=0.2, emit=(1.0, 0.74, 0.10), emit_strength=2.6)
    headlight = make_mat("bvg_headlight", (1.0, 0.96, 0.86, 1.0), rough=0.15, emit=(1.0, 0.96, 0.86), emit_strength=2.8)
    taillight = make_mat("bvg_taillight", (0.95, 0.12, 0.10, 1.0), rough=0.2, emit=(0.95, 0.12, 0.10), emit_strength=2.2)

    parts: list[bpy.types.Object] = []
    # L=10.6, W=2.54, H=4.02 (Blender Y: -5.3 Front .. +5.3 Heck)
    parts.append(add_part("LowerSkirt", bm_box((2.50, 10.55, 0.54), (0.0, 0.0, 0.54)), dark_skirt, bevel=0.04))
    parts.append(add_part("LowerBody", bm_box((2.54, 10.58, 0.78), (0.0, 0.0, 1.16)), bvg_yellow, bevel=0.06))
    parts.append(add_part("MiddleBand", bm_box((2.54, 10.58, 0.42), (0.0, 0.0, 2.26)), bvg_yellow, bevel=0.04))
    parts.append(add_part("UpperBand", bm_box((2.50, 10.48, 0.36), (0.0, 0.0, 3.74)), bvg_yellow, bevel=0.06))
    parts.append(add_part("RoofCap", bm_box((2.38, 10.22, 0.14), (0.0, 0.0, 3.96)), roof_white, bevel=0.04))

    # Abgeschraegte Frontmaske & Heckwand
    parts.append(add_part("FrontMask", bm_box((2.52, 0.34, 1.35), (0.0, -5.18, 1.05)), bvg_yellow, bevel=0.06))
    parts.append(add_part("FrontUpperMask", bm_box((2.48, 0.28, 0.56), (0.0, -5.14, 3.74), (-12.0, 0.0, 0.0)), bvg_yellow, bevel=0.05))
    parts.append(add_part("RearWall", bm_box((2.52, 0.34, 3.25), (0.0, 5.16, 2.24)), bvg_yellow, bevel=0.06))
    parts.append(add_part("FrontBumper", bm_box((2.54, 0.36, 0.38), (0.0, -5.22, 0.46)), dark_skirt, bevel=0.06))
    parts.append(add_part("RearBumper", bm_box((2.54, 0.32, 0.36), (0.0, 5.20, 0.45)), dark_skirt, bevel=0.05))

    # Fensterbaender (unten + oben + Panoramafront)
    for sx in (-1.24, 1.24):
        parts.append(add_part("GlassLow", bm_box((0.06, 9.50, 0.88), (sx, 0.0, 1.88)), glass_dark, bevel=0.01))
        parts.append(add_part("GlassHigh", bm_box((0.06, 9.75, 0.96), (sx, 0.05, 3.04)), glass_dark, bevel=0.01))
        # Fensterholme fuer realistische BVG-Taktung
        for py in (-4.0, -2.4, -0.8, 0.8, 2.4, 4.0):
            parts.append(add_part("PillarL", bm_box((0.09, 0.14, 2.58), (sx, py, 2.38)), dark_skirt, bevel=0.01))

    parts.append(add_part("FrontWindshieldLow", bm_box((2.32, 0.08, 1.18), (0.0, -5.20, 1.98), (-6.0, 0.0, 0.0)), glass_dark, bevel=0.01))
    parts.append(add_part("FrontWindshieldHigh", bm_box((2.28, 0.08, 0.96), (0.0, -5.12, 3.12), (-10.0, 0.0, 0.0)), glass_dark, bevel=0.01))
    parts.append(add_part("FrontLED", bm_box((1.72, 0.06, 0.24), (0.0, -5.26, 2.42)), led_amber, bevel=0.01))

    # Dachklimageraete & Luken
    for py in (-2.2, 2.1):
        parts.append(add_part("RoofAC", bm_box((1.48, 2.15, 0.26), (0.0, py, 4.10)), roof_white, bevel=0.04))

    # Aussenspiegel-Ausleger
    for sx in (-1.36, 1.36):
        parts.append(add_part("MirrorArm", bm_box((0.24, 0.22, 0.05), (sx * 0.96, -5.15, 2.10)), dark_skirt, bevel=0.01))
        parts.append(add_part("MirrorHead", bm_box((0.08, 0.16, 0.34), (sx, -5.26, 1.95)), dark_skirt, bevel=0.02))

    # 6 Raeder (Vorderachse + Doppelachse hinten)
    for wy in (-3.25, 2.25, 3.60):
        for sx in (-1.16, 1.16):
            tire = bm_cyl(0.46, 0.46, 0.32, segs=20, center=(sx, wy, 0.46), rot_deg=(0.0, 90.0, 0.0))
            parts.append(add_part("Tire", tire, rubber, smooth=True, bevel=0.04))
            rim = bm_cyl(0.27, 0.27, 0.34, segs=14, center=(sx, wy, 0.46), rot_deg=(0.0, 90.0, 0.0))
            parts.append(add_part("Rim", rim, rim_metal, smooth=True))

    # Scheinwerfer & Ruecklichter
    for sx in (-0.92, 0.92):
        parts.append(add_part("Headlight", bm_box((0.36, 0.06, 0.16), (sx, -5.30, 0.72)), headlight, bevel=0.01))
        parts.append(add_part("Taillight", bm_box((0.24, 0.06, 0.38), (sx, 5.32, 0.95)), taillight, bevel=0.01))

    bus = join_objects("BVGDoubleDecker", parts)
    shift_z_base([bus], 0.0)
    export_glb(out_path, [bus], keep_hierarchy=False)


def build_cockpit_parts(out_dir: str) -> None:
    """Sechs detaillierte Cockpit-GLBs unter `assets/vehicles/cockpit/`."""
    ensure_cc0_license(out_dir)

    # 1. 3-Speichen-Sport-/Limousinen-Lenkrad (Zentrum = Drehachse (0,0,0), Kranz in XY-Ebene in Blender -> XY in Godot)
    reset_scene()
    rim_dark = make_mat("cockpit_leather", (0.09, 0.09, 0.11, 1.0), rough=0.68)
    spoke_al = make_mat("cockpit_alu", (0.64, 0.67, 0.72, 1.0), rough=0.28, metal=0.82)
    stripe_r = make_mat("cockpit_accent", (0.88, 0.18, 0.14, 1.0), rough=0.35)
    parts = [
        add_part("Rim", bm_torus(0.175, 0.017, major_segs=32, minor_segs=12, plane="XZ"), rim_dark, smooth=True),
        add_part("Hub", bm_cyl(0.058, 0.052, 0.055, segs=18, rot_deg=(90.0, 0.0, 0.0)), rim_dark, smooth=True, bevel=0.008),
        add_part("SpokeL", bm_box((0.145, 0.022, 0.032), (-0.095, 0.0, -0.01)), spoke_al, bevel=0.005),
        add_part("SpokeR", bm_box((0.145, 0.022, 0.032), (0.095, 0.0, -0.01)), spoke_al, bevel=0.005),
        add_part("SpokeB", bm_box((0.036, 0.022, 0.145), (0.0, 0.0, -0.095)), spoke_al, bevel=0.005),
        add_part("TopBand", bm_cyl(0.020, 0.020, 0.028, segs=12, center=(0.0, 0.0, 0.175), rot_deg=(0.0, 90.0, 0.0)), stripe_r, smooth=True),
    ]
    sw = join_objects("SteeringWheel", parts)
    export_glb(os.path.join(out_dir, "steering_wheel.glb"), [sw])

    # 2. Motorrad-Lenker mit Griffen, Bremshebeln, Doppeluhr & Spiegeln
    reset_scene()
    chrome = make_mat("moto_chrome", (0.76, 0.78, 0.82, 1.0), rough=0.20, metal=0.88)
    rubber = make_mat("moto_rubber", (0.08, 0.08, 0.09, 1.0), rough=0.88)
    dark = make_mat("moto_dark", (0.14, 0.15, 0.17, 1.0), rough=0.55, metal=0.35)
    parts = [
        add_part("TripleClamp", bm_box((0.24, 0.08, 0.04), (0.0, 0.0, 0.0)), chrome, bevel=0.008),
        add_part("BarCenter", bm_cyl(0.014, 0.014, 0.34, segs=14, center=(0.0, 0.02, 0.04), rot_deg=(0.0, 90.0, 0.0)), chrome, smooth=True),
    ]
    for sx in (-1.0, 1.0):
        parts.append(add_part("BarWing", bm_cyl(0.014, 0.014, 0.22, segs=14, center=(sx * 0.26, 0.05, 0.045), rot_deg=(0.0, 82.0, -14.0 * sx)), chrome, smooth=True))
        parts.append(add_part("Grip", bm_cyl(0.022, 0.022, 0.14, segs=14, center=(sx * 0.31, 0.06, 0.04), rot_deg=(0.0, 82.0, -14.0 * sx)), rubber, smooth=True, bevel=0.004))
        parts.append(add_part("Lever", bm_box((0.11, 0.018, 0.012), (sx * 0.24, -0.02, 0.03), (0.0, 0.0, -12.0 * sx)), chrome, bevel=0.003))
        parts.append(add_part("MirrorArm", bm_cyl(0.007, 0.007, 0.15, segs=10, center=(sx * 0.21, 0.01, 0.12), rot_deg=(0.0, 18.0 * sx, 0.0)), chrome, smooth=True))
        parts.append(add_part("MirrorHead", bm_box((0.12, 0.022, 0.065), (sx * 0.24, 0.01, 0.20)), dark, bevel=0.008))
    mh = join_objects("MotoHandlebar", parts)
    export_glb(os.path.join(out_dir, "moto_handlebar.glb"), [mh])

    # 3. Schalensitz / Sportsitz (ohne Kopfstütze — `Headrest` bleibt beweglicher eigener Node im Builder)
    reset_scene()
    cloth = make_mat("seat_cloth", (0.16, 0.17, 0.19, 1.0), rough=0.84)
    bolster = make_mat("seat_bolster", (0.10, 0.11, 0.13, 1.0), rough=0.68)
    parts = [
        add_part("CushionBase", bm_box((0.44, 0.46, 0.10), (0.0, -0.04, 0.05)), cloth, bevel=0.025),
        add_part("BackrestCore", bm_box((0.40, 0.11, 0.52), (0.0, 0.19, 0.31), (-12.0, 0.0, 0.0)), cloth, bevel=0.025),
    ]
    for sx in (-0.21, 0.21):
        parts.append(add_part("ThighBolster", bm_box((0.08, 0.44, 0.13), (sx, -0.04, 0.08), (0.0, -12.0 if sx > 0 else 12.0, 0.0)), bolster, bevel=0.02))
        parts.append(add_part("SideBolster", bm_box((0.08, 0.15, 0.46), (sx * 0.94, 0.15, 0.30), (-12.0, 0.0, 15.0 if sx > 0 else -15.0)), bolster, bevel=0.02))
    seat = join_objects("CarSeat", parts)
    shift_z_base([seat], 0.0)
    export_glb(os.path.join(out_dir, "car_seat.glb"), [seat])

    # 4. Schaltknauf mit Faltenbalg
    reset_scene()
    boot = make_mat("shift_boot", (0.10, 0.10, 0.12, 1.0), rough=0.72)
    metal = make_mat("shift_metal", (0.70, 0.73, 0.76, 1.0), rough=0.25, metal=0.85)
    parts = [
        add_part("Bezel", bm_box((0.14, 0.16, 0.02), (0.0, 0.0, 0.01)), metal, bevel=0.005),
        add_part("Boot", bm_lathe([(0.058, 0.015), (0.048, 0.04), (0.036, 0.075), (0.026, 0.11), (0.018, 0.13)], segs=16), boot, smooth=True),
        add_part("Shaft", bm_cyl(0.010, 0.010, 0.07, segs=12, center=(0.0, 0.0, 0.15)), metal, smooth=True),
        add_part("Knob", bm_sphere(0.028, segs=16, rings=10, scale=(1.0, 1.0, 1.2), center=(0.0, 0.0, 0.195)), boot, smooth=True),
    ]
    shifter = join_objects("GearShifter", parts)
    shift_z_base([shifter], 0.0)
    export_glb(os.path.join(out_dir, "gear_shifter.glb"), [shifter])

    # 5. Innenspiegel
    reset_scene()
    boot = make_mat("shift_boot", (0.10, 0.10, 0.12, 1.0), rough=0.72)
    metal = make_mat("shift_metal", (0.70, 0.73, 0.76, 1.0), rough=0.25, metal=0.85)
    mirror_glass = make_mat("mirror_glass", (0.78, 0.82, 0.86, 1.0), rough=0.08, metal=0.92)
    parts = [
        add_part("Mount", bm_cyl(0.018, 0.014, 0.06, segs=12, center=(0.0, -0.02, 0.03), rot_deg=(30.0, 0.0, 0.0)), boot, smooth=True),
        add_part("Housing", bm_box((0.23, 0.028, 0.062), (0.0, 0.01, 0.0)), boot, bevel=0.008),
        add_part("Glass", bm_box((0.205, 0.008, 0.048), (0.0, 0.022, 0.0)), mirror_glass, bevel=0.002),
    ]
    rm = join_objects("RearMirror", parts)
    export_glb(os.path.join(out_dir, "rear_mirror.glb"), [rm])

    # 6. Tacho-Hutze mit zwei verchromten Ringen
    reset_scene()
    metal = make_mat("shift_metal", (0.70, 0.73, 0.76, 1.0), rough=0.25, metal=0.85)
    dash_m = make_mat("dash_plastic", (0.11, 0.12, 0.14, 1.0), rough=0.72)
    parts = [
        add_part("Hood", bm_box((0.32, 0.14, 0.16), (0.0, 0.0, 0.06)), dash_m, bevel=0.025),
    ]
    for sx in (-0.068, 0.068):
        parts.append(add_part("Ring", bm_torus(0.056, 0.008, major_segs=22, minor_segs=8, plane="XZ", center=(sx, 0.072, 0.055)), metal, smooth=True))
    dc = join_objects("DashCluster", parts)
    shift_z_base([dc], 0.0)
    export_glb(os.path.join(out_dir, "dash_cluster.glb"), [dc])
