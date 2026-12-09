#!/usr/bin/env python3
"""Headless-Blender-Generatoren fuer alle detaillierten Berliner Stadtmöbel,
Wahrzeichen, Spielplätze, Nachtleben-Objekte, Spike-Strip & Toolgun
(`assets/props/berlin_details/`).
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


def _export_single(out_dir: str, fname: str, name: str, parts: list[bpy.types.Object], shift_floor: bool = True) -> None:
    obj = join_objects(name, parts)
    if shift_floor:
        shift_z_base([obj], 0.0)
    export_glb(os.path.join(out_dir, fname), [obj])


def build_berlin_world_assets(out_dir: str) -> None:
    ensure_cc0_license(out_dir)

    # 1. Polizei-Nagelband (`spike_strip.glb`, 4.2 m Breite entlang X)
    reset_scene()
    rubber = make_mat("sp_rubber", (0.10, 0.10, 0.12, 1.0), rough=0.84)
    yellow = make_mat("sp_yellow", (0.96, 0.78, 0.10, 1.0), rough=0.38)
    steel = make_mat("sp_steel", (0.76, 0.80, 0.85, 1.0), rough=0.22, metal=0.90)
    parts = [
        add_part("RailA", bm_box((4.15, 0.08, 0.04), (0.0, -0.10, 0.025)), rubber, bevel=0.008),
        add_part("RailB", bm_box((4.15, 0.08, 0.04), (0.0, 0.10, 0.025)), rubber, bevel=0.008),
    ]
    for sx in (-2.05, 2.05):
        parts.append(add_part("EndCap", bm_box((0.14, 0.34, 0.065), (sx, 0.0, 0.032)), yellow, bevel=0.012))
        parts.append(add_part("Handle", bm_torus(0.06, 0.012, 14, 8, "XY", (sx * 1.05, 0.0, 0.04)), yellow, smooth=True))
    for i in range(18):
        px = -1.90 + i * (3.80 / 17.0)
        parts.append(add_part("Link", bm_box((0.04, 0.28, 0.03), (px, 0.0, 0.022), (0.0, 0.0, 28.0 if i % 2 == 0 else -28.0)), rubber))
        parts.append(add_part("SpikeA", bm_cyl(0.014, 0.002, 0.11, 8, (px, -0.06, 0.078), (10.0, 0.0, 0.0)), steel, smooth=True))
        parts.append(add_part("SpikeB", bm_cyl(0.014, 0.002, 0.11, 8, (px + 0.04, 0.06, 0.078), (-10.0, 0.0, 0.0)), steel, smooth=True))
    _export_single(out_dir, "spike_strip.glb", "PoliceSpikeStrip", parts)

    # 2. HL2 / GMod Toolgun (`toolgun.glb`, zeigt nach Blender -Y = Godot -Z)
    reset_scene()
    gun_body = make_mat("tg_body", (0.20, 0.23, 0.28, 1.0), rough=0.35, metal=0.72)
    copper = make_mat("tg_copper", (0.76, 0.42, 0.20, 1.0), rough=0.28, metal=0.88)
    grip_m = make_mat("tg_grip", (0.09, 0.09, 0.10, 1.0), rough=0.78)
    cyan = make_mat("tg_cyan", (0.22, 0.86, 1.0, 1.0), rough=0.15, emit=(0.18, 0.82, 1.0), emit_strength=3.2)
    parts = [
        add_part("Grip", bm_box((0.038, 0.055, 0.13), (0.0, 0.07, -0.06), (-18.0, 0.0, 0.0)), grip_m, bevel=0.008),
        add_part("Guard", bm_torus(0.022, 0.005, 14, 6, "YZ", (0.0, 0.01, -0.03)), gun_body, smooth=True),
        add_part("Frame", bm_box((0.056, 0.18, 0.075), (0.0, -0.01, 0.025)), gun_body, bevel=0.010),
        add_part("Cylinder", bm_cyl(0.036, 0.036, 0.075, 16, (0.0, -0.02, 0.035), (90.0, 0.0, 0.0)), copper, smooth=True, bevel=0.004),
        add_part("CoreGlass", bm_sphere(0.038, 16, 10, (1.0, 1.25, 1.0), (0.0, -0.14, 0.030)), cyan, smooth=True),
        add_part("CoilRing1", bm_torus(0.044, 0.007, 18, 8, "XZ", (0.0, -0.11, 0.030)), copper, smooth=True),
        add_part("CoilRing2", bm_torus(0.044, 0.007, 18, 8, "XZ", (0.0, -0.17, 0.030)), copper, smooth=True),
        add_part("TopRail", bm_box((0.032, 0.15, 0.024), (0.0, -0.04, 0.072)), gun_body, bevel=0.005),
    ]
    for idx in range(3):
        ang = idx * 2.0 * math.pi / 3.0
        px = math.cos(ang) * 0.042
        pz = 0.030 + math.sin(ang) * 0.042
        parts.append(add_part(f"Prong_{idx}", bm_box((0.012, 0.11, 0.012), (px, -0.22, pz)), gun_body, bevel=0.003))
        parts.append(add_part(f"ProngTip_{idx}", bm_sphere(0.009, 10, 8, center=(px, -0.275, pz)), cyan, smooth=True))
    _export_single(out_dir, "toolgun.glb", "Toolgun", parts, shift_floor=False)

    # 3. Berliner Litfasssaeule (`litfass_pillar.glb`, ~3.3 m hoch)
    reset_scene()
    stone = make_mat("lf_stone", (0.38, 0.37, 0.34, 1.0), rough=0.88)
    poster = make_mat("lf_poster", (0.86, 0.80, 0.66, 1.0), rough=0.68)
    accent = make_mat("lf_accent", (0.82, 0.24, 0.16, 1.0), rough=0.55)
    patina = make_mat("lf_patina", (0.20, 0.42, 0.34, 1.0), rough=0.45, metal=0.45)
    profile = [
        (0.68, 0.0), (0.68, 0.22), (0.60, 0.28), (0.58, 0.34),
        (0.56, 2.68), (0.66, 2.74), (0.68, 2.86), (0.62, 2.94),
        (0.45, 3.16), (0.14, 3.30), (0.02, 3.42),
    ]
    parts = [
        add_part("Drum", bm_lathe(profile[:4], segs=24), stone, smooth=True),
        add_part("PosterBody", bm_lathe(profile[3:6], segs=24), poster, smooth=True),
        add_part("PosterBand", bm_cyl(0.568, 0.568, 0.58, 24, (0.0, 0.0, 1.65)), accent, smooth=True),
        add_part("Cupola", bm_lathe(profile[5:], segs=24), patina, smooth=True),
    ]
    _export_single(out_dir, "litfass_pillar.glb", "LitfassPillar", parts)

    # 4. Berliner Strom-/Verteilerkasten (`utility_cabinet.glb`)
    reset_scene()
    cab_grey = make_mat("uc_grey", (0.46, 0.48, 0.46, 1.0), rough=0.70, metal=0.25)
    cab_dark = make_mat("uc_dark", (0.24, 0.25, 0.24, 1.0), rough=0.82)
    cab_warn = make_mat("uc_warn", (0.94, 0.78, 0.10, 1.0), rough=0.40)
    parts = [
        add_part("Plinth", bm_box((1.18, 0.52, 0.22), (0.0, 0.0, 0.11)), cab_dark, bevel=0.015),
        add_part("Cabinet", bm_box((1.12, 0.46, 1.18), (0.0, 0.0, 0.80)), cab_grey, bevel=0.02),
        add_part("RainRoof", bm_box((1.18, 0.52, 0.08), (0.0, 0.0, 1.42), (6.0, 0.0, 0.0)), cab_grey, bevel=0.015),
        add_part("DoorSeam", bm_box((0.02, 0.48, 1.04), (0.0, 0.0, 0.80)), cab_dark),
        add_part("WarnTag", bm_box((0.12, 0.02, 0.12), (-0.28, -0.235, 1.06)), cab_warn),
    ]
    for iz in (0.45, 0.53, 0.61):
        parts.append(add_part("Vent", bm_box((0.30, 0.02, 0.025), (0.28, -0.232, iz)), cab_dark))
    _export_single(out_dir, "utility_cabinet.glb", "UtilityCabinet", parts)

    # 5. BVG Haltestellenmast mit rundem H-Schild & Fahrplankasten (`bvg_stop_pole.glb`)
    reset_scene()
    bvg_yel = make_mat("bvg_p_yel", (0.96, 0.80, 0.10, 1.0), rough=0.35)
    bvg_grn = make_mat("bvg_p_grn", (0.12, 0.48, 0.24, 1.0), rough=0.45)
    pole_m = make_mat("bvg_p_pole", (0.24, 0.26, 0.28, 1.0), rough=0.48, metal=0.68)
    parts = [
        add_part("Base", bm_cyl(0.14, 0.11, 0.16, 12, (0.0, 0.0, 0.08)), pole_m, smooth=True),
        add_part("Mast", bm_cyl(0.048, 0.048, 2.85, 14, (0.0, 0.0, 1.48)), pole_m, smooth=True),
        add_part("SignRing", bm_cyl(0.32, 0.32, 0.05, 24, (0.0, 0.0, 2.88), (90.0, 0.0, 0.0)), bvg_grn, smooth=True, bevel=0.008),
        add_part("SignFace", bm_cyl(0.26, 0.26, 0.056, 24, (0.0, 0.0, 2.88), (90.0, 0.0, 0.0)), bvg_yel, smooth=True),
        add_part("HLeft", bm_box((0.05, 0.065, 0.24), (-0.075, 0.0, 2.88)), bvg_grn),
        add_part("HRight", bm_box((0.05, 0.065, 0.24), (0.075, 0.0, 2.88)), bvg_grn),
        add_part("HMid", bm_box((0.18, 0.065, 0.05), (0.0, 0.0, 2.88)), bvg_grn),
        add_part("Timetable", bm_box((0.38, 0.10, 0.62), (0.0, -0.09, 1.45)), bvg_yel, bevel=0.015),
        add_part("InfoGlass", bm_box((0.32, 0.02, 0.52), (0.0, -0.145, 1.45)), pole_m),
    ]
    _export_single(out_dir, "bvg_stop_pole.glb", "BvgStopPole", parts)

    # 6. Berliner Stadtpöller (`bollard_berlin.glb`, 0.96 m)
    reset_scene()
    iron = make_mat("bol_iron", (0.16, 0.17, 0.19, 1.0), rough=0.45, metal=0.72)
    refl = make_mat("bol_refl", (0.92, 0.92, 0.94, 1.0), rough=0.25)
    refl_r = make_mat("bol_red", (0.86, 0.14, 0.12, 1.0), rough=0.25)
    parts = [
        add_part("Foot", bm_lathe([(0.12, 0.0), (0.12, 0.10), (0.085, 0.16), (0.078, 0.86), (0.095, 0.90), (0.072, 0.95), (0.01, 0.97)], 12), iron, smooth=True),
        add_part("RingW", bm_cyl(0.082, 0.082, 0.08, 12, (0.0, 0.0, 0.74)), refl, smooth=True),
        add_part("RingR", bm_cyl(0.082, 0.082, 0.06, 12, (0.0, 0.0, 0.66)), refl_r, smooth=True),
    ]
    _export_single(out_dir, "bollard_berlin.glb", "BollardBerlin", parts)

    # 7. Spielplatz-Geraete (`swing_frame.glb`, `slide_chute.glb`, `carousel_wheel.glb`, `seesaw_beam.glb`)
    _build_playground_assets(out_dir)

    # 8. Club / Nachtleben (`dj_booth.glb`, `pa_speaker.glb`, `beer_tap.glb`)
    _build_nightlife_assets(out_dir)

    # 9. Skate-Quarterpipe, Berliner Mauer, Fernsehturm & Baumhaus
    _build_landmark_assets(out_dir)


def _pg_mats() -> tuple:
    return (
        make_mat("pg_steel", (0.72, 0.22, 0.18, 1.0), rough=0.38, metal=0.55),
        make_mat("pg_galv", (0.70, 0.73, 0.76, 1.0), rough=0.26, metal=0.85),
        make_mat("pg_wood", (0.58, 0.40, 0.22, 1.0), rough=0.78),
        make_mat("pg_blue", (0.16, 0.44, 0.82, 1.0), rough=0.45),
    )


def _build_playground_assets(out_dir: str) -> None:
    # Schaukel-A-Rahmen mit Traverse & 2 Sitzen
    reset_scene()
    steel, galv, _wood, blue = _pg_mats()
    parts = [add_part("TopBar", bm_cyl(0.055, 0.055, 3.7, 14, (0.0, 0.0, 2.80), (0.0, 90.0, 0.0)), steel, smooth=True)]
    for sx in (-1.75, 1.75):
        for sy, tilt in ((-0.75, -16.0), (0.75, 16.0)):
            parts.append(add_part("Leg", bm_cyl(0.048, 0.048, 2.95, 12, (sx, sy, 1.40), (tilt, 0.0, 0.0)), steel, smooth=True))
    for sx in (-0.70, 0.70):
        for dx in (-0.20, 0.20):
            parts.append(add_part("Chain", bm_cyl(0.012, 0.012, 2.15, 8, (sx + dx, 0.0, 1.68)), galv, smooth=True))
        parts.append(add_part("Seat", bm_box((0.48, 0.22, 0.04), (sx, 0.0, 0.58)), blue, bevel=0.01))
    _export_single(out_dir, "swing_frame.glb", "SwingFrame", parts)

    # Rutsche (`slide_chute.glb`)
    reset_scene()
    steel, galv, wood, _blue = _pg_mats()
    parts = [
        add_part("Deck", bm_box((0.88, 0.84, 0.10), (0.0, -1.25, 1.55)), wood, bevel=0.02),
        add_part("Chute", bm_box((0.68, 2.75, 0.05), (0.0, 0.35, 0.84), (-32.0, 0.0, 0.0)), galv, bevel=0.01),
        add_part("ExitLip", bm_box((0.68, 0.48, 0.05), (0.0, 1.66, 0.15)), galv, bevel=0.01),
    ]
    for sx in (-0.36, 0.36):
        parts.append(add_part("Rail", bm_box((0.05, 2.75, 0.16), (sx, 0.35, 0.92), (-32.0, 0.0, 0.0)), steel, bevel=0.01))
        parts.append(add_part("Post", bm_cyl(0.04, 0.04, 2.10, 10, (sx, -1.55, 1.05)), steel, smooth=True))
    for step_i in range(5):
        z = 0.28 + step_i * 0.28
        parts.append(add_part("Step", bm_box((0.68, 0.12, 0.04), (0.0, -1.62 + step_i * 0.06, z)), wood, bevel=0.008))
    _export_single(out_dir, "slide_chute.glb", "SlideChute", parts)

    # Karussell (`carousel_wheel.glb`)
    reset_scene()
    steel, galv, wood, _blue = _pg_mats()
    parts = [
        add_part("Hub", bm_cyl(0.18, 0.16, 0.35, 16, (0.0, 0.0, 0.17)), galv, smooth=True),
        add_part("Deck", bm_cyl(1.38, 1.38, 0.08, 24, (0.0, 0.0, 0.22)), wood, smooth=True, bevel=0.015),
        add_part("RingRail", bm_torus(0.95, 0.022, 24, 8, "XY", (0.0, 0.0, 0.82)), steel, smooth=True),
    ]
    for bi in range(4):
        ang = bi * math.pi * 0.5
        px, py = math.cos(ang) * 0.95, math.sin(ang) * 0.95
        parts.append(add_part("Stanchion", bm_cyl(0.022, 0.022, 0.62, 10, (px, py, 0.52)), steel, smooth=True))
    _export_single(out_dir, "carousel_wheel.glb", "CarouselWheel", parts)

    # Wippen-Balken mit Griffen (`seesaw_beam.glb`, Zentrum = Gelenkachse)
    reset_scene()
    steel, galv, wood, blue = _pg_mats()
    parts = [
        add_part("Beam", bm_box((3.8, 0.26, 0.12), (0.0, 0.0, 0.0)), wood, bevel=0.02),
    ]
    for sx in (-1.62, 1.62):
        parts.append(add_part("SeatPad", bm_box((0.36, 0.28, 0.05), (sx, 0.0, 0.075)), blue, bevel=0.01))
        parts.append(add_part("HandlePost", bm_cyl(0.018, 0.018, 0.22, 10, (sx * 0.80, 0.0, 0.16)), galv, smooth=True))
        parts.append(add_part("HandleBar", bm_cyl(0.016, 0.016, 0.30, 10, (sx * 0.80, 0.0, 0.26), (90.0, 0.0, 0.0)), steel, smooth=True))
    _export_single(out_dir, "seesaw_beam.glb", "SeesawBeam", parts, shift_floor=False)


def _nl_mats() -> tuple:
    return (
        make_mat("nl_cab", (0.10, 0.11, 0.13, 1.0), rough=0.68),
        make_mat("nl_metal", (0.58, 0.62, 0.68, 1.0), rough=0.30, metal=0.82),
        make_mat("nl_brass", (0.82, 0.66, 0.24, 1.0), rough=0.24, metal=0.88),
        make_mat("nl_led", (0.24, 0.84, 1.0, 1.0), rough=0.2, emit=(0.24, 0.84, 1.0), emit_strength=2.2),
    )


def _build_nightlife_assets(out_dir: str) -> None:
    # DJ-Pult mit 2 Plattenspielern + Mixer
    reset_scene()
    cab, metal, _brass, led = _nl_mats()
    parts = [
        add_part("Table", bm_box((2.15, 0.78, 0.96), (0.0, 0.0, 0.48)), cab, bevel=0.025),
        add_part("FrontNeon", bm_box((1.90, 0.04, 0.08), (0.0, -0.40, 0.74)), led, bevel=0.01),
        add_part("Mixer", bm_box((0.46, 0.40, 0.07), (0.0, 0.0, 0.99)), metal, bevel=0.01),
        add_part("MixerLED", bm_box((0.28, 0.18, 0.01), (0.0, -0.04, 1.028)), led),
    ]
    for sx in (-0.64, 0.64):
        parts.append(add_part("Deck", bm_box((0.46, 0.38, 0.06), (sx, 0.0, 0.99)), cab, bevel=0.01))
        parts.append(add_part("Platter", bm_cyl(0.15, 0.15, 0.02, 22, (sx, 0.0, 1.03)), metal, smooth=True))
    _export_single(out_dir, "dj_booth.glb", "DjBooth", parts)

    # PA-Lautsprecher (`pa_speaker.glb`)
    reset_scene()
    cab, metal, _brass, _led = _nl_mats()
    parts = [
        add_part("Box", bm_box((0.58, 0.52, 0.92), (0.0, 0.0, 0.46)), cab, bevel=0.025),
        add_part("WooferRim", bm_torus(0.19, 0.018, 22, 8, "XZ", (0.0, -0.26, 0.32)), metal, smooth=True),
        add_part("WooferCone", bm_cyl(0.18, 0.06, 0.06, 20, (0.0, -0.24, 0.32), (90.0, 0.0, 0.0)), cab, smooth=True),
        add_part("Horn", bm_box((0.28, 0.06, 0.14), (0.0, -0.25, 0.72)), metal, bevel=0.01),
    ]
    _export_single(out_dir, "pa_speaker.glb", "PaSpeaker", parts)

    # Zapfanlage (`beer_tap.glb`)
    reset_scene()
    cab, metal, brass, _led = _nl_mats()
    parts = [
        add_part("Tray", bm_box((0.42, 0.24, 0.03), (0.0, 0.0, 0.015)), metal, bevel=0.006),
        add_part("ColL", bm_cyl(0.032, 0.028, 0.36, 14, (-0.11, 0.05, 0.19)), brass, smooth=True),
        add_part("ColR", bm_cyl(0.032, 0.028, 0.36, 14, (0.11, 0.05, 0.19)), brass, smooth=True),
        add_part("Bridge", bm_box((0.30, 0.07, 0.07), (0.0, 0.05, 0.36)), brass, bevel=0.015),
    ]
    for sx in (-0.08, 0.08):
        parts.append(add_part("Spout", bm_cyl(0.014, 0.012, 0.09, 10, (sx, -0.02, 0.34), (45.0, 0.0, 0.0)), brass, smooth=True))
        parts.append(add_part("TapHandle", bm_cyl(0.015, 0.022, 0.14, 10, (sx, 0.0, 0.45), (-12.0, 0.0, 0.0)), cab, smooth=True))
    _export_single(out_dir, "beer_tap.glb", "BeerTap", parts)


def _lm_mats() -> tuple:
    return (
        make_mat("lm_conc", (0.58, 0.56, 0.52, 1.0), rough=0.88),
        make_mat("lm_wood", (0.56, 0.42, 0.24, 1.0), rough=0.80),
        make_mat("lm_steel", (0.72, 0.74, 0.78, 1.0), rough=0.25, metal=0.88),
        make_mat("lm_red", (0.86, 0.18, 0.14, 1.0), rough=0.45),
        make_mat("lm_white", (0.90, 0.90, 0.88, 1.0), rough=0.45),
    )


def _build_landmark_assets(out_dir: str) -> None:
    # 1. Skate-Quarterpipe (`skate_ramp.glb`)
    reset_scene()
    _conc, wood, steel, _red, _white = _lm_mats()
    pts = [(-1.4, 0.0), (1.4, 0.0), (1.4, 1.45), (0.78, 1.45)]
    for k in range(1, 9):
        t = k / 8.0
        px = 0.78 - math.sin(t * math.pi * 0.5) * 2.18
        pz = 1.45 - (1.0 - math.cos(t * math.pi * 0.5)) * 1.40
        pts.append((px, pz))
    parts = [
        add_part("RampBody", bm_extrude_2d(pts, 2.45), wood, smooth=False, bevel=0.015),
        add_part("Coping", bm_cyl(0.045, 0.045, 2.48, 14, (0.78, 0.0, 1.45), (90.0, 0.0, 0.0)), steel, smooth=True),
    ]
    _export_single(out_dir, "skate_ramp.glb", "SkateRamp", parts)

    # 2. West-Berliner Mauer-L-Segment (`berlin_wall.glb`, 1.2 m x 3.6 m hoch)
    reset_scene()
    conc, _wood, _steel, _red, _white = _lm_mats()
    wall_pts = [(-0.75, 0.0), (0.30, 0.0), (0.30, 0.24), (0.14, 0.34), (0.14, 3.25), (-0.14, 3.25), (-0.14, 0.34), (-0.75, 0.16)]
    parts = [
        add_part("Panel", bm_extrude_2d(wall_pts, 1.20), conc, smooth=False, bevel=0.02),
        add_part("TopRoll", bm_cyl(0.22, 0.22, 1.20, 16, (0.0, 0.0, 3.40), (90.0, 0.0, 0.0)), conc, smooth=True),
    ]
    _export_single(out_dir, "berlin_wall.glb", "BerlinWallSegment", parts)

    # 3. Hochaufgeloester Berliner Fernsehturm (`fernsehturm_hi.glb`, 220 m Massstab)
    reset_scene()
    conc, _wood, _steel, red, white = _lm_mats()
    tv_glass = make_mat("tv_glass", (0.16, 0.22, 0.30, 1.0), rough=0.14, metal=0.68)
    tv_steel = make_mat("tv_steel", (0.76, 0.78, 0.82, 1.0), rough=0.20, metal=0.88)
    parts = [
        add_part("BasePavilion", bm_cyl(18.0, 14.0, 14.0, 12, (0.0, 0.0, 7.0)), conc, smooth=False, bevel=0.35),
        add_part("Shaft", bm_cyl(8.2, 4.4, 146.0, 24, (0.0, 0.0, 86.0)), conc, smooth=True),
        add_part("LowerCollar", bm_cyl(6.0, 11.5, 9.0, 24, (0.0, 0.0, 144.0)), tv_steel, smooth=True),
        add_part("Sphere", bm_sphere(16.0, segs=32, rings=16, center=(0.0, 0.0, 160.0)), tv_steel, smooth=False),
        add_part("ObsDeck", bm_cyl(15.2, 15.6, 5.5, 32, (0.0, 0.0, 156.5)), tv_glass, smooth=True),
    ]
    for si in range(6):
        z0 = 178.0 + si * 7.2
        mat = red if si % 2 == 0 else white
        parts.append(add_part(f"Mast_{si}", bm_cyl(2.2 - si * 0.28, 1.9 - si * 0.28, 7.2, 16, (0.0, 0.0, z0)), mat, smooth=True))
    _export_single(out_dir, "fernsehturm_hi.glb", "FernsehturmHi", parts)

    # 4. Baumhaus-Huette (`treehouse_cabin.glb`)
    reset_scene()
    _conc, wood, _steel, red, _white = _lm_mats()
    parts = [
        add_part("Deck", bm_box((3.2, 3.0, 0.16), (0.0, 0.0, 0.08)), wood, bevel=0.02),
        add_part("WallBack", bm_box((2.4, 0.12, 1.75), (0.0, 1.15, 0.98)), wood, bevel=0.015),
        add_part("WallLeft", bm_box((0.12, 2.3, 1.75), (-1.14, 0.0, 0.98)), wood, bevel=0.015),
        add_part("WallRight", bm_box((0.12, 2.3, 1.75), (1.14, 0.0, 0.98)), wood, bevel=0.015),
        add_part("RoofL", bm_box((1.55, 2.8, 0.10), (-0.65, 0.0, 2.15), (0.0, -28.0, 0.0)), red, bevel=0.015),
        add_part("RoofR", bm_box((1.55, 2.8, 0.10), (0.65, 0.0, 2.15), (0.0, 28.0, 0.0)), red, bevel=0.015),
    ]
    _export_single(out_dir, "treehouse_cabin.glb", "TreehouseCabin", parts)
