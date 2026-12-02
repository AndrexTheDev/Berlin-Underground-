#!/usr/bin/env python3
"""Backt prozedurale PBR-Albedo-Texturen fuer Fassaden und Boden (CC0).

Warum prozedural: Die Auftragslage verlangt 100 % lizenzsichere Assets. Statt
ambientCG/Poly-Haven-Downloads (hier ohnehin blockiert) werden die Kacheln in
Blender aus Noise/Voronoi/Brick/Wave-Knoten gebaut und mit Cycles auf eine
Image-Textur gebacken. Ergebnis ist eigene Autorenschaft -> CC0.

Texturen (je 512x512, kachelbar):
  altbau      Putz mit Rissen und Putzabplatzern
  klinker     Ziegelverband mit Moertelfugen
  plattenbau  Waschbetonplatten mit Sprenkelung
  beton       roher Sichtbeton mit Schalungsfugen
  asphalt     Asphalt mit Splitt und Flickstellen
  fassade_n   Normalmap (aus der Hoehenkarte der Fassade abgeleitet)

Ausserdem entsteht assets/textures/manifest.json mit Filtermodus, Kachelgroesse
in Metern und Lizenz, damit Baker und Runtime dieselben Werte benutzen.

Aufruf:
    tools/blender/run_bpy.sh tools/blender_bake_textures.py -- --out assets/textures
    tools/blender/run_bpy.sh tools/blender_bake_textures.py -- --only altbau,klinker
"""
from __future__ import annotations

import argparse
import json
import math
import os
import sys

import bpy

TEX_SIZE = 512
# physische Kantenlaenge einer Texturkachel in Metern (fuer UV-Skalierung)
TILE_METERS = {
    "altbau": 12.0,
    "klinker": 2.4,
    "plattenbau": 10.8,
    "beton": 3.6,
    "asphalt": 9.6,
}
LICENSE = "CC0-1.0"


def log(msg: str) -> None:
    print("[bake_textures] %s" % msg, flush=True)


def reset() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.engine = "CYCLES"
    bpy.context.scene.cycles.device = "CPU"
    bpy.context.scene.cycles.samples = 24
    bpy.context.scene.render.bake.margin = 8


# ------------------------------------------------------------ Knoten-Bausteine
def _new_tree(name: str):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat, nt, bsdf


def _noise(nt, scale, detail=4.0, roughness=0.5, location=(-800, 0)):
    node = nt.nodes.new("ShaderNodeTexNoise")
    node.inputs["Scale"].default_value = scale
    node.inputs["Detail"].default_value = detail
    node.inputs["Roughness"].default_value = roughness
    node.location = location
    return node


def _ramp(nt, stops, location=(-500, 0)):
    """ColorRamp mit (position, rgba)-Stops."""
    node = nt.nodes.new("ShaderNodeValToRGB")
    elements = node.color_ramp.elements
    # vorhandene Stops auf die gewuenschte Anzahl bringen
    while len(elements) > 1:
        elements.remove(elements[-1])
    for i, (pos, rgba) in enumerate(stops):
        el = elements[0] if i == 0 else elements.new(pos)
        el.position = pos
        el.color = rgba
    node.location = location
    return node


def _mix(nt, blend="MIX", location=(-200, 0)):
    node = nt.nodes.new("ShaderNodeMixRGB")
    node.blend_type = blend
    node.location = location
    return node


def _bump(nt, strength, location=(0, -300)):
    node = nt.nodes.new("ShaderNodeBump")
    node.inputs["Strength"].default_value = strength
    node.location = location
    return node


# ------------------------------------------------------------------ Materialien
def mat_altbau(nt, bsdf):
    """Putz: koernige Grundflaeche, vereinzelte Risse, abgeplatzte Stellen.

    Zwei Fallen, die hier bewusst vermieden werden:

    1. Ein einziger grosser Noise-Fleck (Scale < 5) auf einer 6-m-Kachel
       wiederholt sich an jeder Fassade im selben Rhythmus und liest sich als
       Tapete. Die Grundstruktur liegt deshalb bei Scale 40 (Flecken ~15 cm),
       also weit unterhalb der Kachelgroesse — und damit auch unterhalb der
       Wiederholungsfrequenz, die das Auge noch als Muster erkennt.
    2. Ein Noise-ADD (Knoten "ADD") clampt auf 1.0. Drei addierte Oktaven
       liefen deshalb in eine flache weisse Flaeche (gemessen: std=0.0000).
       Oktaven werden hier per MULTIPLY gemischt, nicht addiert.
    """
    # Nur hochfrequente Oktaven. Jede Struktur, die groesser als ~1/4 der
    # Kachel ist, erzeugt an der Kachelkante einen sichtbaren Sprung (die
    # Albedo ist nicht periodisch). Bei Scale 40 (Flecken ~15 cm) und Scale 90
    # (Korn ~6 cm) liegt die groesste Struktur weit unter der Kachelkante.
    n1 = _noise(nt, 40.0, 10.0, 0.62, (-1100, 160))
    n2 = _noise(nt, 90.0, 4.0, 0.55, (-1100, -20))
    octaves = _mix(nt, "MULTIPLY", (-860, 100))
    octaves.inputs["Fac"].default_value = 1.0
    nt.links.new(n1.outputs["Fac"], octaves.inputs[1])
    nt.links.new(n2.outputs["Fac"], octaves.inputs[2])

    ramp = _ramp(nt, [
        (0.05, (0.70, 0.65, 0.55, 1.0)),
        (0.20, (0.80, 0.76, 0.67, 1.0)),
        (0.40, (0.86, 0.83, 0.75, 1.0)),
        (0.65, (0.89, 0.86, 0.79, 1.0)),
    ], (-640, 100))
    nt.links.new(octaves.outputs["Color"], ramp.inputs["Fac"])

    # Risse: duenne Voronoi-Kanten, aber NICHT als flaechendeckendes Netz.
    # Ein vollstaendiges Netz ueber die Kachel liest sich wie Pflastersteine.
    # Eine grobe Rauschmaske laesst nur zusammenhaengende Zonen durch.
    vor = nt.nodes.new("ShaderNodeTexVoronoi")
    vor.feature = "DISTANCE_TO_EDGE"
    vor.inputs["Scale"].default_value = 0.9
    vor.location = (-1100, -260)
    crack = _ramp(nt, [
        (0.000, (0.52, 0.49, 0.44, 1.0)),
        (0.005, (0.78, 0.75, 0.70, 1.0)),
        (0.014, (1.0, 1.0, 1.0, 1.0)),
    ], (-860, -260))
    nt.links.new(vor.outputs["Distance"], crack.inputs["Fac"])

    # Die Maske darf NICHT groesser als die Kachel sein: bei Scale 1.3 war sie
    # praktisch eine einzige Flaeche pro Kachel und erzeugte damit genau den
    # Tonsprung an jeder Kachelkante. Bei Scale 5 (Zellen ~20 cm) liegt auch
    # die Maskenstruktur unter der Wiederholungsfrequenz.
    mask = _noise(nt, 5.0, 4.0, 0.55, (-1100, -440))
    mask_ramp = _ramp(nt, [
        (0.40, (0.30, 0.30, 0.30, 1.0)),
        (0.58, (1.0, 1.0, 1.0, 1.0)),
    ], (-860, -440))
    nt.links.new(mask.outputs["Fac"], mask_ramp.inputs["Fac"])

    crack_masked = _mix(nt, "MULTIPLY", (-620, -200))
    crack_masked.inputs["Fac"].default_value = 1.0
    nt.links.new(mask_ramp.outputs["Color"], crack_masked.inputs[1])
    nt.links.new(crack.outputs["Color"], crack_masked.inputs[2])

    mix = _mix(nt, "MULTIPLY", (-380, 40))
    mix.inputs["Fac"].default_value = 0.30
    nt.links.new(ramp.outputs["Color"], mix.inputs[1])
    nt.links.new(crack_masked.outputs["Color"], mix.inputs[2])
    nt.links.new(mix.outputs["Color"], bsdf.inputs["Base Color"])

    height = _noise(nt, 60.0, 8.0, 0.62, (-560, -320))
    bump = _bump(nt, 0.5, (-300, -320))
    nt.links.new(height.outputs["Fac"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    bsdf.inputs["Roughness"].default_value = 0.86


def mat_klinker(nt, bsdf):
    """Ziegelverband: Brick-Textur mit Moertel und variierender Ziegelfarbe."""
    brick = nt.nodes.new("ShaderNodeTexBrick")
    brick.offset = 0.5
    brick.offset_frequency = 2
    brick.squash = 1.0
    # Kachel 2,4 m -> bei Scale 1.0 ist eine Brick-Width-Einheit 2,4 m.
    # Ziegel: 0,24 m lang, 0,078 m hoch (柏林er Reichsformat ~ 240x115x71 mm,
    # hier liegend vermauert). Fuge 8 mm.
    brick.inputs["Scale"].default_value = 1.0
    brick.inputs["Mortar Size"].default_value = 0.008 / 2.4
    brick.inputs["Mortar Smooth"].default_value = 0.15
    brick.inputs["Bias"].default_value = 0.0
    brick.inputs["Brick Width"].default_value = 0.24 / 2.4
    brick.inputs["Row Height"].default_value = 0.086 / 2.4
    brick.inputs["Color1"].default_value = (0.33, 0.13, 0.09, 1.0)
    brick.inputs["Color2"].default_value = (0.46, 0.21, 0.15, 1.0)
    brick.inputs["Mortar"].default_value = (0.55, 0.53, 0.49, 1.0)
    brick.location = (-900, 120)

    # Ziegelmaserung
    grain = _noise(nt, 60.0, 3.0, 0.55, (-1100, -140))
    mix = _mix(nt, "OVERLAY", (-600, 60))
    mix.inputs["Fac"].default_value = 0.12
    nt.links.new(brick.outputs["Color"], mix.inputs[1])
    nt.links.new(grain.outputs["Color"], mix.inputs[2])
    nt.links.new(mix.outputs["Color"], bsdf.inputs["Base Color"])

    # Fugen als Hoehenkarte -> Normalmap: Moertel liegt tiefer.
    inv = _ramp(nt, [
        (0.0, (1.0, 1.0, 1.0, 1.0)),
        (0.35, (0.45, 0.45, 0.45, 1.0)),
        (0.6, (0.0, 0.0, 0.0, 1.0)),
    ], (-600, -300))
    nt.links.new(brick.outputs["Fac"], inv.inputs["Fac"])
    bump = _bump(nt, 0.55, (-320, -300))
    nt.links.new(inv.outputs["Color"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    bsdf.inputs["Roughness"].default_value = 0.82


def mat_plattenbau(nt, bsdf):
    """WBS70-Fassadenplatten: geschosshohe Betonplatten mit Fugen und Witterung.

    Massstab ist entscheidend: echte WBS70-Wohnscheiben haben Fassadenplatten
    von ~3,6 m Breite und ~2,8 m Hoehe (ein Geschoss). Bei der frueheren
    1,6 x 0,9 m-Kachel sah die Fassade aus wie ein Badezimmer — die Fugen
    lagen viel zu dicht und die Platten wirkten wie Fliesen. Bei 8 m Kachel
    ergeben 3,6/8 und 2,8/8 genau zwei Platten breit und ~2,9 hoch.
    """
    # TILE kommt aus TILE_METERS, damit Brick-Node und UV-Skalierung
    # garantiert denselben Massstab benutzen. 10.8 m = genau 3 Platten breit.
    TILE = TILE_METERS["plattenbau"]
    PLATE_W = 3.6
    PLATE_H = 2.8
    JOINT = 0.02

    brick = nt.nodes.new("ShaderNodeTexBrick")
    brick.offset = 0.0
    brick.inputs["Scale"].default_value = 1.0
    brick.inputs["Mortar Size"].default_value = JOINT / TILE
    brick.inputs["Brick Width"].default_value = PLATE_W / TILE
    brick.inputs["Row Height"].default_value = PLATE_H / TILE
    # Jede Platte bekommt einen eigenen Grundton (fertigungsbedingt) — sonst
    # wirkt die Wand wie eine einzige Flaeche.
    brick.inputs["Color1"].default_value = (0.58, 0.57, 0.54, 1.0)
    brick.inputs["Color2"].default_value = (0.68, 0.67, 0.63, 1.0)
    brick.inputs["Mortar"].default_value = (0.34, 0.34, 0.33, 1.0)
    brick.location = (-900, 120)

    # Grosse Witterungsflecken (Regenwasser laeuft in Bahnen nach unten) —
    # das bricht die Gleichfoermigkeit, die den "Fliesen"-Eindruck macht.
    streak = nt.nodes.new("ShaderNodeTexNoise")
    streak.inputs["Scale"].default_value = 4.5
    streak.inputs["Detail"].default_value = 5.0
    streak.inputs["Roughness"].default_value = 0.65
    streak.inputs["Distortion"].default_value = 1.2
    # Streckung in Y: Regenlaeufer sind lang und schmal
    mapping = nt.nodes.new("ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = (2.4, 0.35, 1.0)
    mapping.location = (-1250, -60)
    texco = nt.nodes.new("ShaderNodeTexCoord")
    texco.location = (-1450, -60)
    nt.links.new(texco.outputs["UV"], mapping.inputs["Vector"])
    nt.links.new(mapping.outputs["Vector"], streak.inputs["Vector"])
    streak.location = (-1080, -60)
    streak_ramp = _ramp(nt, [
        (0.36, (0.80, 0.79, 0.77, 1.0)),
        (0.62, (1.0, 1.0, 1.0, 1.0)),
    ], (-860, -60))
    nt.links.new(streak.outputs["Fac"], streak_ramp.inputs["Fac"])

    # Waschbeton-Sprenkelung (Kieskornung, ~8 mm Koerner)
    spots = nt.nodes.new("ShaderNodeTexVoronoi")
    spots.inputs["Scale"].default_value = 90.0
    spots.location = (-1100, -260)
    spot_ramp = _ramp(nt, [
        (0.0, (0.48, 0.47, 0.44, 1.0)),
        (0.50, (1.0, 1.0, 1.0, 1.0)),
    ], (-860, -260))
    nt.links.new(spots.outputs["Distance"], spot_ramp.inputs["Fac"])

    dirty = _mix(nt, "MULTIPLY", (-620, 60))
    dirty.inputs["Fac"].default_value = 0.55
    nt.links.new(brick.outputs["Color"], dirty.inputs[1])
    nt.links.new(streak_ramp.outputs["Color"], dirty.inputs[2])

    grain = _mix(nt, "MULTIPLY", (-380, 20))
    grain.inputs["Fac"].default_value = 0.55
    nt.links.new(dirty.outputs["Color"], grain.inputs[1])
    nt.links.new(spot_ramp.outputs["Color"], grain.inputs[2])
    nt.links.new(grain.outputs["Color"], bsdf.inputs["Base Color"])

    # Hoehe: Fugen treten zurueck (Mortar-Ausgang des Brick-Nodes),
    # darueber die feine Kieskoernung.
    joint_h = _mix(nt, "MULTIPLY", (-620, -420))
    joint_h.inputs["Fac"].default_value = 0.75
    nt.links.new(brick.outputs["Fac"], joint_h.inputs[1])
    nt.links.new(spots.outputs["Distance"], joint_h.inputs[2])
    bump = _bump(nt, 0.4, (-320, -420))
    nt.links.new(joint_h.outputs["Color"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    bsdf.inputs["Roughness"].default_value = 0.90


def mat_beton(nt, bsdf):
    """Sichtbeton: Schalungsfugen, Poren, leichte Verfaerbung."""
    wave = nt.nodes.new("ShaderNodeTexWave")
    wave.wave_type = "BANDS"
    wave.bands_direction = "X"
    wave.inputs["Scale"].default_value = 3.2
    wave.inputs["Distortion"].default_value = 0.6
    wave.location = (-1000, 160)
    seam = _ramp(nt, [
        (0.0, (0.42, 0.42, 0.41, 1.0)),
        (0.06, (0.72, 0.72, 0.70, 1.0)),
    ], (-760, 160))
    nt.links.new(wave.outputs["Fac"], seam.inputs["Fac"])

    pores = _noise(nt, 120.0, 2.0, 0.5, (-1000, -160))
    mix = _mix(nt, "MULTIPLY", (-500, 60))
    mix.inputs["Fac"].default_value = 0.45
    nt.links.new(seam.outputs["Color"], mix.inputs[1])
    nt.links.new(pores.outputs["Color"], mix.inputs[2])
    nt.links.new(mix.outputs["Color"], bsdf.inputs["Base Color"])

    bump = _bump(nt, 0.3, (-300, -320))
    nt.links.new(pores.outputs["Fac"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    bsdf.inputs["Roughness"].default_value = 0.88


def mat_asphalt(nt, bsdf):
    """Asphalt: Splittkoernung, Flickstellen, Flicknaehte."""
    grit = nt.nodes.new("ShaderNodeTexVoronoi")
    grit.inputs["Scale"].default_value = 180.0
    grit.location = (-1000, 160)
    grit_ramp = _ramp(nt, [
        (0.0, (0.08, 0.08, 0.09, 1.0)),
        (0.35, (0.20, 0.20, 0.21, 1.0)),
        (0.7, (0.26, 0.26, 0.27, 1.0)),
    ], (-760, 160))
    nt.links.new(grit.outputs["Distance"], grit_ramp.inputs["Fac"])

    patchnoise = _noise(nt, 12.0, 4.0, 0.55, (-1000, -160))
    patch = _ramp(nt, [
        (0.50, (1.0, 1.0, 1.0, 1.0)),
        (0.62, (0.78, 0.78, 0.78, 1.0)),
    ], (-760, -160))
    nt.links.new(patchnoise.outputs["Fac"], patch.inputs["Fac"])

    mix = _mix(nt, "MULTIPLY", (-500, 40))
    mix.inputs["Fac"].default_value = 0.85
    nt.links.new(grit_ramp.outputs["Color"], mix.inputs[1])
    nt.links.new(patch.outputs["Color"], mix.inputs[2])
    nt.links.new(mix.outputs["Color"], bsdf.inputs["Base Color"])

    bump = _bump(nt, 0.45, (-300, -320))
    nt.links.new(grit.outputs["Distance"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    # Asphalt ist nass-glänzend in Berlin: leichte Specular-Variation
    bsdf.inputs["Roughness"].default_value = 0.72


BUILDERS = {
    "altbau": mat_altbau,
    "klinker": mat_klinker,
    "plattenbau": mat_plattenbau,
    "beton": mat_beton,
    "asphalt": mat_asphalt,
}


# ---------------------------------------------------------------- Bake-Vorgang
def bake_to_image(name: str, builder, out_dir: str, size: int = TEX_SIZE) -> str:
    reset()
    mat, nt, bsdf = _new_tree("Bake_%s" % name)
    builder(nt, bsdf)

    image = bpy.data.images.new("bake_%s" % name, width=size, height=size, alpha=False)
    image.colorspace_settings.name = "sRGB"
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = image
    tex.location = (400, 200)
    nt.nodes.active = tex

    # Bake-Ziel ist ein flaches Quad mit UV 0..1, damit die Kachel voll
    # ausgenutzt wird.
    bpy.ops.mesh.primitive_plane_add(size=2.0, location=(0, 0, 0))
    plane = bpy.context.object
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.0)
    bpy.ops.object.mode_set(mode="OBJECT")
    plane.data.materials.append(mat)
    bpy.context.view_layer.objects.active = plane

    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 24
    scene.render.bake.margin = 8
    bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, use_clear=True, margin=8)

    os.makedirs(out_dir, exist_ok=True)
    path = os.path.join(out_dir, "%s_albedo.png" % name)
    image.filepath_raw = path
    image.file_format = "PNG"
    image.save()
    log("gebacken: %s (%dx%d)" % (path, size, size))
    return path


def derive_normal_from(name: str, out_dir: str, strength: float = 1.6) -> str | None:
    """Leitet eine Normalmap aus der Helligkeit der Albedo ab (Sobel).

    Ehrlich benannt: das ist eine Approximation. Ein echter Height-Bake waere
    besser, kostet aber einen zweiten Bake-Durchgang pro Textur. Fuer die
    kantigen Box-Gebaeude dieses Projekts reicht die Ableitung.
    """
    src_path = os.path.join(out_dir, "%s_albedo.png" % name)
    if not os.path.exists(src_path):
        return None
    img = bpy.data.images.load(src_path)
    w, h = img.size
    pixels = list(img.pixels)  # RGBA, linear
    out = [0.0] * len(pixels)

    def lum(idx: int) -> float:
        r, g, b = pixels[idx], pixels[idx + 1], pixels[idx + 2]
        return 0.2126 * r + 0.7152 * g + 0.0722 * b

    for y in range(h):
        for x in range(w):
            # WRAP statt clamp: die Textur wird gekachelt. Mit clamping wird
            # der Gradient am Rand null, die Normalmap ist dort flach und jede
            # Kachelkante erscheint als harte Naht — im Render als deutlich
            # sichtbares Raster.
            xm, xp = (x - 1) % w, (x + 1) % w
            ym, yp = (y - 1) % h, (y + 1) % h
            i = (y * w + x) * 4
            dx = lum((y * w + xp) * 4) - lum((y * w + xm) * 4)
            dy = lum((yp * w + x) * 4) - lum((ym * w + x) * 4)
            nx, ny, nz = -dx * strength, -dy * strength, 1.0
            length = math.sqrt(nx * nx + ny * ny + nz * nz) or 1.0
            out[i] = nx / length * 0.5 + 0.5
            out[i + 1] = ny / length * 0.5 + 0.5
            out[i + 2] = nz / length * 0.5 + 0.5
            out[i + 3] = 1.0

    normal = bpy.data.images.new("%s_normal" % name, width=w, height=h, alpha=False)
    normal.pixels = out
    path = os.path.join(out_dir, "%s_normal.png" % name)
    normal.filepath_raw = path
    normal.file_format = "PNG"
    normal.save()
    log("Normalmap abgeleitet: %s" % path)
    return path


def write_manifest(out_dir: str, files: dict) -> None:
    """Schreibt/ergaenzt das Manifest. Ein --only-Lauf darf die Eintraege
    anderer Materialien nicht loeschen (sonst fehlt z. B. Asphalt im Bake)."""
    path = os.path.join(out_dir, "manifest.json")
    payload = {
        "generator": "tools/blender_bake_textures.py",
        "texture_size_px": TEX_SIZE,
        "license": LICENSE,
        "note": "Prozedural in Blender gebacken (Cycles CPU), keine Fremdassets.",
        "materials": {},
    }
    if os.path.exists(path):
        try:
            with open(path, "r", encoding="utf-8") as f:
                old = json.load(f)
            # bestehende Eintraege uebernehmen, deren Dateien noch existieren
            for name, entry in old.get("materials", {}).items():
                albedo = entry.get("albedo")
                if albedo and os.path.exists(os.path.join(out_dir, albedo)):
                    payload["materials"][name] = entry
        except (OSError, ValueError):
            pass

    for name, entry in files.items():
        payload["materials"][name] = {
            "albedo": os.path.basename(entry["albedo"]) if entry.get("albedo") else None,
            "normal": os.path.basename(entry["normal"]) if entry.get("normal") else None,
            "tile_meters": TILE_METERS.get(name, 4.0),
            "roughness": entry.get("roughness", 0.85),
        }
    payload["materials"] = dict(sorted(payload["materials"].items()))
    with open(path, "w", encoding="utf-8") as f:
        json.dump(payload, f, indent=2)
    log("Manifest: %s (%d Materialien)" % (path, len(payload["materials"])))


ROUGHNESS = {
    "altbau": 0.86, "klinker": 0.82, "plattenbau": 0.90,
    "beton": 0.88, "asphalt": 0.72,
}


def main(argv=None) -> int:
    argv = argv if argv is not None else (sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default="assets/textures")
    ap.add_argument("--only", default="")
    ap.add_argument("--size", type=int, default=TEX_SIZE)
    ap.add_argument("--normal", action="store_true", default=True,
                    help="Normalmap aus der Albedo ableiten (Standard: an)")
    ap.add_argument("--no-normal", dest="normal", action="store_false")

    args = ap.parse_args(argv)

    names = [n.strip() for n in args.only.split(",") if n.strip()] or list(BUILDERS)
    files = {}
    for name in names:
        builder = BUILDERS.get(name)
        if builder is None:
            log("unbekanntes Material: %s (verfuegbar: %s)" % (name, ", ".join(BUILDERS)))
            continue
        albedo = bake_to_image(name, builder, args.out, args.size)
        normal = derive_normal_from(name, args.out) if args.normal else None
        files[name] = {"albedo": albedo, "normal": normal, "roughness": ROUGHNESS.get(name, 0.85)}
    write_manifest(args.out, files)
    log("fertig: %d Materialien" % len(files))
    return 0


if __name__ == "__main__":
    sys.exit(main())
