#!/usr/bin/env python3
"""Bakes Berlin-Mitte chunks into res://worlds/chunks/*.glb.

Why a Python baker instead of Blender?
-------------------------------------
Blender is the plan-A tool for this pipeline (see tools/blender_export.py and
docs/ASSET_PIPELINE.md). In the build sandbox Blender is not installed and the
network allowlist only exposes github.com / api.github.com / pypi.org /
registry.npmjs.org, so no Blender binary or add-on can be fetched.

Because the runtime already generates identical geometry procedurally
(scripts/world/chunk_generator.gd via WorldBuilder), the baked chunk files are
an *optional* optimisation: they let the loading path use
ResourceLoader.load_threaded_request() on a real PackedScene instead of building
nodes on the main thread. This script emits the same parcel layout as
WorldBuilder, so both paths stay in sync.

Usage:
    python3 tools/build_chunks.py --out worlds/chunks --chunks 10 --seed 0xBEEF12
    python3 tools/build_chunks.py --verify            # only cross-check layout
"""
from __future__ import annotations

import argparse
import json
import math
import os
import struct
import sys
import zlib

# --- WorldBuilder constants (must stay in sync with scripts/world/world_builder.gd)
CHUNK_SIZE = 250.0
GRID_DIM = 174   # 174 * 250 m = 43,5 km (Ost-West), wie WorldBuilder.GRID_DIM
STREET_WIDTH = 14.0
PARCEL_GAP = 1.6      # Mindestabstand zweier Gebaeude in einer Parzelle (m)
SIDEWALK_WIDTH = 4.0
# Innenblock-Nebenstrasse (Kopfsteinpflaster) zwischen den Baubloecken.
# Muss mit WorldBuilder.SIDE_STREET_WIDTH uebereinstimmen, sonst driften
# Laufzeit und GLB-Bake auseinander.
SIDE_STREET_WIDTH = 7.0
LOTS_PER_AXIS = 2
RIVER_WIDTH = 62.0
PLAZA_RADIUS = 92.0
# Muss zu Godots WorldBuilder passen (scripts/world/world_builder.gd).
WATER_Y = -1.2
BRIDGE_Y = 0.0
SIDEWALK_Y = 0.18
BRIDGE_HALF_WIDTH = STREET_WIDTH * 0.5 + SIDEWALK_WIDTH * 0.5 + 1.5
# Deck ragt ueber das Wasser hinaus bis aufs Ufer (Fuge vermeiden).
BRIDGE_DECK_OVERHANG = 6.0
WORLD_HALF = CHUNK_SIZE * GRID_DIM * 0.5
SKYLINE_SEED = 0xBEEF12


# --------------------------------------------------------------------------
# Echte Berliner Geografie — SPIEGEL von `StreetGrid`, `BerlinGeo` und den
# Vorhersagen in `world_builder.gd`. Beide Seiten muessen bitgleich rechnen,
# sonst driften Bake und Laufzeit (das war schon einmal so: 719 vs 744).
# --------------------------------------------------------------------------
BLOCK_SIZE = 110.0
MINOR_WIDTH = 11.0
SIDEWALK_W = 4.0

MAJOR_NS = [
    (-1860.0, -2400.0, 900.0, 17.0), (-1180.0, -3000.0, 1400.0, 15.0),
    (-760.0, -3600.0, 2200.0, 16.0), (-900.0, 1400.0, 9000.0, 18.0),
    (-260.0, -4200.0, 1600.0, 14.0), (-160.0, -4600.0, 2400.0, 15.0),
    (-2400.0, -3000.0, 2600.0, 15.0), (-3400.0, -5200.0, 2800.0, 16.0),
    (-5200.0, -6000.0, 4000.0, 16.0), (-7000.0, -7000.0, 5000.0, 15.0),
    (620.0, -2800.0, 3000.0, 16.0), (1180.0, -2200.0, 2400.0, 15.0),
    (1900.0, -2000.0, 4000.0, 16.0), (2700.0, 1800.0, 6000.0, 15.0),
    (3300.0, -1800.0, 3000.0, 14.0), (1100.0, 2600.0, 9000.0, 16.0),
    (1900.0, 2000.0, 8000.0, 15.0), (2600.0, 2200.0, 10000.0, 18.0),
    (3400.0, 2600.0, 11000.0, 16.0), (900.0, 3400.0, 7000.0, 14.0),
    (-9500.0, -8000.0, 6000.0, 15.0), (-11500.0, -9000.0, 8000.0, 15.0),
    (-1500.0, -9000.0, -3000.0, 16.0), (900.0, -9000.0, -2000.0, 15.0),
    (-1400.0, 4000.0, 11000.0, 16.0), (-3400.0, 3000.0, 9000.0, 15.0),
]
MAJOR_EW = [
    (-1620.0, -5000.0, 200.0, 20.0), (-2900.0, -2000.0, 1200.0, 15.0),
    (-3550.0, -1600.0, 1400.0, 15.0), (-4300.0, -1900.0, 1600.0, 16.0),
    (-1200.0, -4000.0, 2400.0, 14.0), (-600.0, -3000.0, 2200.0, 14.0),
    (-2400.0, 0.0, 4200.0, 24.0), (-1050.0, 300.0, 4200.0, 15.0),
    (-30.0, -2600.0, 2600.0, 15.0), (620.0, 300.0, 3200.0, 14.0),
    (1560.0, -1200.0, 3000.0, 15.0), (2360.0, -2200.0, 3600.0, 15.0),
    (3260.0, -3000.0, 3200.0, 16.0), (-5200.0, -2500.0, 2200.0, 16.0),
    (-7000.0, -3000.0, 2000.0, 15.0), (4200.0, -3200.0, 3000.0, 15.0),
    (5500.0, -3000.0, 2600.0, 16.0), (7000.0, -2600.0, 2400.0, 15.0),
    (-4400.0, -7000.0, -2500.0, 16.0), (-1900.0, -7000.0, -4000.0, 16.0),
    (-800.0, -6000.0, -4200.0, 15.0), (-3400.0, 3000.0, 12000.0, 18.0),
    (900.0, 3400.0, 11000.0, 15.0),
]

LAKES = [
    (-16600.0, 9500.0, 2400.0, 900.0, 20.0), (-14200.0, 7200.0, 1500.0, 700.0, -15.0),
    (-9800.0, 3000.0, 1600.0, 800.0, 35.0), (-12000.0, -1800.0, 900.0, 500.0, 0.0),
    (16200.0, 10200.0, 2600.0, 1200.0, 10.0), (14200.0, 8200.0, 700.0, 500.0, 0.0),
    (-1100.0, -12500.0, 700.0, 400.0, 25.0), (2300.0, 17600.0, 1100.0, 600.0, 0.0),
]
FORESTS = [
    (-15000.0, 11000.0, 3800.0), (-17500.0, 6000.0, 2600.0), (15500.0, 14000.0, 3000.0),
    (12500.0, 16000.0, 1800.0), (-4000.0, -14000.0, 2200.0), (2000.0, -15000.0, 2000.0),
    (-12000.0, 14500.0, 2400.0), (9000.0, 19000.0, 1600.0),
]
SPREE = [(11000, 8600), (8200, 7000), (6200, 5200), (4600, 3900), (3600, 3100),
         (2600, 2300), (1500, 1200), (700, 300), (200, -400), (-400, -1200),
         (-1300, -1800), (-2600, -2100), (-4200, -1900), (-6000, -1500),
         (-8200, -1100), (-10500, -800), (-13000, 600), (-15500, 2500)]
SPREE_WIDTH = 110.0
BORDER = [(-13922, -16751), (-4304, -17085), (3824, -14859), (9921, -13189),
          (13985, -8736), (19403, -3170), (20758, 2396), (18726, 7962),
          (18049, 13528), (16017, 17981), (11275, 20207), (5856, 21320),
          (2470, 16867), (-917, 14084), (-5658, 13528), (-11077, 14084),
          (-15818, 15754), (-19882, 13528), (-21915, 7962), (-22592, 2396),
          (-21237, -2057), (-17850, -5397), (-16496, -8736), (-15818, -13189)]
def _load_park_rects():
    """Die Parkflaechen aus `data/parks.json` — EINE Quelle fuer Laufzeit und
    Bake. Vorher standen sie hier und in `WorldBuilder.PARK_RECTS` als
    handgespiegelte Zahlen; jede Aenderung an einem Park musste zweimal
    nachgezogen werden.

    Rechteck = Bounding-Box des amtlichen Umrisses, wie in
    `WorldBuilder.park_rects()`.
    """
    here = os.path.dirname(os.path.abspath(__file__))
    path = os.path.join(os.path.dirname(here), "data", "parks.json")
    if not os.path.exists(path):
        print("WARNUNG: data/parks.json fehlt — keine Parkflaechen", file=sys.stderr)
        return []
    with open(path, "r", encoding="utf-8") as f:
        doc = json.load(f)
    out = []
    for park in doc.get("parks", []):
        outline = park.get("outline", [])
        if not outline:
            continue
        xs = [float(pt[0]) for pt in outline]
        zs = [float(pt[1]) for pt in outline]
        out.append(((min(xs) + max(xs)) * 0.5, (min(zs) + max(zs)) * 0.5,
                    max(xs) - min(xs), max(zs) - min(zs)))
    return out


PARK_RECTS = _load_park_rects()


def _inside_city(x: float, z: float) -> bool:
    inside = False
    n = len(BORDER)
    j = n - 1
    for i in range(n):
        ax, az = BORDER[i]
        bx, bz = BORDER[j]
        if ((az > z) != (bz > z)) and (x < (bx - ax) * (z - az) / (bz - az) + ax):
            inside = not inside
        j = i
    return inside


def _street_list():
    out = []
    for x, a, b, w in MAJOR_NS:
        out.append(("ns", x, a, b, w, True))
    for z, a, b, w in MAJOR_EW:
        out.append(("ew", z, a, b, w, True))
    # Nebenstrassen: 110-m-Raster, das die Hauptachsen respektiert.
    for i in range(int(-20000 // BLOCK_SIZE), int(20000 // BLOCK_SIZE) + 1):
        x = i * BLOCK_SIZE
        if not any(a == "ns" and abs(at - x) < MINOR_WIDTH for a, at, *_ in out):
            out.append(("ns", x, -20000.0, 20000.0, MINOR_WIDTH, False))
    for j in range(int(-20000 // BLOCK_SIZE), int(20000 // BLOCK_SIZE) + 1):
        z = j * BLOCK_SIZE
        if not any(a == "ew" and abs(at - z) < MINOR_WIDTH for a, at, *_ in out):
            out.append(("ew", z, -20000.0, 20000.0, MINOR_WIDTH, False))
    return out


STREETS = _street_list()


def street_at(x: float, z: float):
    for axis, at, a, b, w, major in STREETS:
        if axis == "ns":
            if abs(x - at) <= w * 0.5 and a <= z <= b:
                return (axis, at, a, b, w, major)
        else:
            if abs(z - at) <= w * 0.5 and a <= x <= b:
                return (axis, at, a, b, w, major)
    return None


def is_street_x(x: float) -> bool:
    return any(axis == "ns" and abs(x - at) <= w * 0.5
               for axis, at, a, b, w, major in STREETS)


def is_street_z(z: float) -> bool:
    return any(axis == "ew" and abs(z - at) <= w * 0.5
               for axis, at, a, b, w, major in STREETS)


def is_river(x: float, z: float) -> bool:
    return distance_to_spree(x, z) < SPREE_WIDTH * 0.5


def is_street(x: float, z: float) -> bool:
    return street_at(x, z) is not None


def is_major_street(x: float, z: float) -> bool:
    """Nur die Hauptachsen (major=True): die breiten Fahrbahnen, die quer durch
    das 110-m-Blockraster laufen. Spiegelt
    `StreetGrid.street_at(..., include_minor = false)`."""
    st = street_at(x, z)
    return st is not None and bool(st[5])


def is_major_street(x: float, z: float) -> bool:
    """Nur die breiten Fahrbahnen (Hauptachsen). Spiegelt
    `StreetGrid.street_at(..., include_minor = false)`."""
    st = street_at(x, z)
    return st is not None and bool(st[5])


def is_on_bridge(x: float, z: float) -> bool:
    return is_river(x, z) and (is_street_x(x) or is_street_z(z))


def street_distance_x(x: float) -> float:
    return min((abs(x - at) for axis, at, a, b, w, major in STREETS if axis == "ns"),
               default=1e9)


def street_distance_z(z: float) -> float:
    return min((abs(z - at) for axis, at, a, b, w, major in STREETS if axis == "ew"),
               default=1e9)


def is_bridge_deck(x: float, z: float) -> bool:
    return (is_river(x, z)
            and min(street_distance_x(x), street_distance_z(z)) <= BRIDGE_HALF_WIDTH)


def is_river_only(x: float, z: float) -> bool:
    return is_river(x, z) and not is_on_bridge(x, z)


def is_sidewalk(x: float, z: float) -> bool:
    if is_street(x, z):
        return False
    for axis, at, a, b, w, major in STREETS:
        half = w * 0.5 + SIDEWALK_W
        if axis == "ns":
            if abs(x - at) <= half and a - half <= z <= b + half:
                return True
        else:
            if abs(z - at) <= half and a - half <= x <= b + half:
                return True
    return False


def is_plaza(x: float, z: float) -> bool:
    # Der Alexanderplatz ist bei 1:1 ein Platz von 92 m Radius, kein
    # "Stadtzentrum". Frueher lag er auf dem Spawn, jetzt ist er der Spawn.
    return math.hypot(x, z) < PLAZA_RADIUS


def is_water(x: float, z: float) -> bool:
    if is_river(x, z):
        return True
    for cx, cz, rx, rz, rot in LAKES:
        r = math.radians(rot)
        dx, dz = x - cx, z - cz
        lx = dx * math.cos(r) + dz * math.sin(r)
        lz = -dx * math.sin(r) + dz * math.cos(r)
        if (lx * lx) / (rx * rx) + (lz * lz) / (rz * rz) <= 1.0:
            return True
    return False


def is_forest(x: float, z: float) -> bool:
    for cx, cz, r in FORESTS:
        d = math.hypot(x - cx, z - cz)
        if d == 0:
            return True
        winkel = math.atan2(z - cz, x - cx)
        rausch = 1.0 + 0.22 * math.sin(winkel * 3.0) + 0.12 * math.cos(winkel * 5.0 + 1.3)
        if d < r * rausch:
            return True
    return False


def distance_to_spree(x: float, z: float) -> float:
    best = 1e18
    px, pz = x, z
    for i in range(len(SPREE) - 1):
        ax, az = SPREE[i]
        bx, bz = SPREE[i + 1]
        abx, abz = bx - ax, bz - az
        l2 = abx * abx + abz * abz
        if l2 < 1e-6:
            best = min(best, math.hypot(px - ax, pz - az))
            continue
        t = max(0.0, min(1.0, ((px - ax) * abx + (pz - az) * abz) / l2))
        qx, qz = ax + abx * t, az + abz * t
        best = min(best, math.hypot(px - qx, pz - qz))
    return best


def is_park_at(x: float, z: float) -> bool:
    for cx, cz, sx, sz in PARK_RECTS:
        if abs(x - cx) <= sx * 0.5 and abs(z - cz) <= sz * 0.5:
            return True
    return False


def is_park(cx: int, cy: int) -> bool:
    mid = chunk_to_world(cx, cy)
    return is_park_at(mid[0], mid[1])


def is_valid_chunk(cx: int, cy: int) -> bool:
    """Spiegelt WorldBuilder.is_valid_chunk(): mindestens zwei Ecken und die
    Mitte muessen in Berlin liegen. Ohne diesen Filter wuerde der Bake auch
    Brandenburg bebauen — und der Gleichheitstest gegen die Laufzeit
    verglich zwei verschiedene Chunkmengen (30202 gegen 586)."""
    ox, oz = chunk_to_world(cx, cy)
    h = CHUNK_SIZE * 0.5
    treffer = 0
    for x, z in [(ox - h, oz - h), (ox + h, oz - h), (ox - h, oz + h), (ox + h, oz + h)]:
        if _inside_city(x, z):
            treffer += 1
    return treffer >= 2 and _inside_city(ox, oz)


def _block_is_buildable(cx: float, cz: float, size: float) -> bool:
    h = size * 0.5 - 2.0
    pts = [(cx, cz), (cx - h, cz - h), (cx + h, cz - h), (cx - h, cz + h), (cx + h, cz + h)]
    for x, z in pts:
        if not _inside_city(x, z):
            return False
        if is_river(x, z) or is_water(x, z):
            return False
        if is_forest(x, z) or is_park_at(x, z):
            return False
    return True


# --------------------------------------------------------------------------
# Nachtleben-Reservierungen
# --------------------------------------------------------------------------
# Die echten Berliner Clubs (siehe `tools/build_nightlife.py` und
# `data/nightlife.json`) stehen als begehbare Gebaeude in der Stadt. Der
# prozedurale Generator darf an ihren Standorten nichts bauen, sonst steht der
# Club in einem Wohnhaus. Dieselbe Information muss hier UND in
# `WorldBuilder.reserve_area()` stehen — sonst driften gebackene GLBs und die
# Laufzeit-Welt auseinander, und `test_total_building_count_matches_bake`
# faellt zu Recht um.
#
# Gelesen wird `data/nightlife.json` direkt: eine Quelle, zwei Sprachen. Die
# Datei ist eingecheckt, der Bake ist damit reproduzierbar.
def _nightlife_reservations():
    """Rechtecke (x0, z0, x1, z1), auf denen kein prozedurales Haus stehen darf.

    Gespiegelt aus `NightlifeBuilder._build_club()`:
      * Club-Mitte, 1 m Halbkante (der Club selbst belegt den Rest; ein Haus
        direkt auf dem Mittelpunkt waere im Innenraum)
      * Barzeilen der Partymeilen: Laenge `(bars-1)*9/2 + 6`, Tiefe 4 m,
        Rueckversatz `BAR_SETBACK` = 13 m, Rand 1 m.
    """
    here = os.path.dirname(os.path.abspath(__file__))
    path = os.path.join(os.path.dirname(here), "data", "nightlife.json")
    if not os.path.exists(path):
        return []
    with open(path, "r", encoding="utf-8") as f:
        data = json.load(f)
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    from build_nightlife import club_size

    rects = []
    for venue in data.get("venues", []):
        if venue.get("kind") != "area":
            continue
        count = min(BARS_PER_AREA, int(venue.get("bars", BARS_PER_AREA)))
        # Genau die Barpositionen aus `NightlifeBuilder._build_party_area()`:
        # die Bars stehen auf einer Linie entlang x, Rueckversatz BAR_SETBACK in
        # z. Gesperrt wird NUR der Mittelpunkt jeder Bar (1 m Halbkante) — ein
        # ganzes Band wuerde die halbe Meile unbebaubar machen.
        half = (count - 1) * BAR_SPACING * 0.5
        for i in range(count):
            bx = venue["world_x"] - half + i * BAR_SPACING
            bz = venue["world_z"] + BAR_SETBACK
            rects.append((bx - 1.0, bz - 1.0, bx + 1.0, bz + 1.0))
    for venue in data.get("venues", []):
        if venue.get("kind") != "club":
            continue
        if str(venue.get("id", "")) == "watergate":
            # Geschlossen, aber das Gebaeude steht — der Fallback braucht trotzdem
            # Platz, sonst waechst ein Wohnhaus ueber den leeren Bau.
            pass
        cx = venue["world_x"]
        cz = venue["world_z"]
        # Die ECHTE Clubflaeche, aus derselben Formel wie in GDScript. Ein
        # willkuerlich grosses Rechteck (vorher 12 x 12 m) verwarf zu viele
        # Lots: gemessen 21 Gebaeude Unterschied zwischen Bake und Laufzeit.
        # +3 m Rand wie `WorldBuilder.reserve_area(..., margin = 3.0)`: sonst
        # haengt die Entscheidung an einem Lot, das 20 cm neben der Fassade
        # liegt, und Bake und Laufzeit zaehlen unterschiedlich.
        w, d = club_size(venue)
        rects.append((cx - w * 0.5 - 3.0, cz - d * 0.5 - 3.0,
                      cx + w * 0.5 + 3.0, cz + d * 0.5 + 3.0))
    return rects


# Muss zu `NightlifeBuilder.BARS_PER_AREA`, `BAR_SPACING` und `BAR_SETBACK`
# passen. Der Test `test_nightlife.gd` prueft die Gleichheit, damit die Zahlen
# hier nicht still veralten.
BARS_PER_AREA = 8
BAR_SPACING = 9.0
BAR_SETBACK = 13.0

NIGHTLIFE_RECTS = _nightlife_reservations()


def is_nightlife_reserved(x: float, z: float) -> bool:
    for x0, z0, x1, z1 in NIGHTLIFE_RECTS:
        if x0 <= x <= x1 and z0 <= z <= z1:
            return True
    return False


def can_build_at(x: float, z: float) -> bool:
    if not _inside_city(x, z):
        return False
    if is_street(x, z) or is_sidewalk(x, z):
        return False
    if is_river_only(x, z):
        return False
    if is_plaza(x, z):
        return False
    if is_water(x, z) or is_forest(x, z):
        return False
    if is_park_at(x, z):
        return False
    if is_nightlife_reserved(x, z):
        return False
    return True


def footprint_is_free(x: float, z: float, width: float, depth: float) -> bool:
    """Spiegelt WorldBuilder.footprint_is_free(): passt der Grundriss, ohne
    eine Hauptfahrbahn zu ueberdecken? `can_build_at()` prueft nur den
    Mittelpunkt — ein 48-m-Haus kann damit quer ueber die Karl-Marx-Allee
    stehen (gemessen 248 Haeuser, 24,3 m Ueberstand)."""
    # Je Achse die eigene Kante (identisch zu WorldBuilder.footprint_is_free).
    hx = width * 0.5
    hz = depth * 0.5
    # Hauptfahrbahnen per exaktem Rechteck-Schnitt statt Abtastung.
    #
    # Fund (2026-12-01): acht Randpunkte reichten nicht. Die Gebaeude sind
    # 41-71 m tief, die Hauptachsen liegen bei krummen Koordinaten (Mollstr.
    # z = -30) und das Lot-Raster auf Vielfachen von 110. Eine 66 m tiefe
    # Fassade kann eine Fahrbahn vollstaendig ueberspannen, ohne einen
    # Randpunkt zu treffen (gemessen 11 Haeuser in 64 Kacheln).
    #
    # MUSS mit WorldBuilder._crosses_major_street() identisch bleiben, sonst
    # driften GLB und Runtime (Test `test_nightlife_bake_sync` prueft das).
    if _crosses_major_street(x, z, hx, hz):
        return False
    for px, pz in [(x - hx, z - hz), (x + hx, z - hz), (x - hx, z + hz),
                   (x + hx, z + hz), (x - hx, z), (x + hx, z),
                   (x, z - hz), (x, z + hz)]:
        if not _inside_city(px, pz):
            return False
        if is_river(px, pz) or is_water(px, pz):
            return False
        if is_forest(px, pz) or is_park_at(px, pz):
            return False
    return True


def _crosses_major_street(x: float, z: float, hx: float, hz: float) -> bool:
    """Spiegelt WorldBuilder._crosses_major_street().

    Strassen sind achsenparallel, die Grundrisse stehen mit yaw = 0 — der
    Schnitt zweier Rechtecke ist damit exakt und braucht keine Abtastung.
    `from`/`to` begrenzen die Strasse der Laenge nach.
    """
    for axis, at, start, end, width, major in STREETS:
        half = width * 0.5
        if axis == "ew":
            # Fahrbahn: x in [start, end], z in [at - half, at + half].
            if x + hx < start or x - hx > end:
                continue
            if abs(z - at) < half + hz:
                return True
        else:
            # Fahrbahn: z in [start, end], x in [at - half, at + half].
            if z + hz < start or z - hz > end:
                continue
            if abs(x - at) < half + hx:
                return True
    return False


def world_to_chunk(x: float, z: float):
    """Spiegelt WorldBuilder.world_to_chunk(): `int(round(v / CHUNK_SIZE))`.

    `round()` in GDScript ist ein echtes Runden auf die naechste ganze Zahl
    (0,5 -> 1), `int()` schneidet danach zur Null hin ab. Pythons `round()`
    rundet dagegen kaufmaennisch auf die GERADE Zahl — ein Haus auf der
    Chunkkante landete damit in einem anderen Chunk als in Godot (gemessen
    203 abweichende Chunks). `math.floor(v + 0.5)` bildet GDScript exakt nach.
    """
    return (int(math.floor(x / CHUNK_SIZE + 0.5)),
            int(math.floor(z / CHUNK_SIZE + 0.5)))


def chunk_to_world(cx: int, cy: int):
    """Weltmitte eines Chunks.

    Konvention: die STRASSEN liegen auf den Chunk-RAENDERN (Achsen alle
    CHUNK_SIZE, ausgehend von -WORLD_HALF). Die Chunk-Mitte liegt damit eine
    halbe Chunkbreite daneben. Vorher fehlte das `+ CHUNK_SIZE * 0.5` — Bebauung
    und Strassennetz rechneten um eine halbe Chunkbreite auseinander, und 46 von
    74 Gebaeuden standen in der Fahrbahn (bis 6,8 m Ueberstand).
    """
    # Bei 1:1 gilt dieselbe Konvention wie `WorldBuilder.chunk_to_world()`:
    # die Chunk-Mitte liegt bei cx * CHUNK_SIZE, der Alexanderplatz also in
    # Chunk (0,0). Vorher lag hier ein Versatz um GRID_DIM/2 — fuer das alte
    # 10x10-Raster richtig, fuer 174 Chunks waere der ganze Bake 21 km neben
    # der Stadt gelandet.
    return (cx * CHUNK_SIZE, cy * CHUNK_SIZE)


def to_chunk_local(wx: float, wz: float, cx: int, cy: int):
    """Weltkoordinate -> Chunk-lokal. Der EINZIGE Weg zurueck.

    Der Bake braucht beide Richtungen: `get_parcels()` rechnet Welt -> lokal,
    `_load_lod2()` muss dasselbe tun. Solange die Umrechnung an zwei Stellen
    stand, drifteten sie auseinander — die LoD2-Fassung liess das
    `+ CHUNK_SIZE * 0.5` weg und legte 252 von 348 Gebaeuden in die
    Nachbarzelle. Deshalb hier eine Funktion statt zweier Subtraktionen.
    """
    ox, oz = chunk_to_world(cx, cy)
    return wx - ox, wz - oz


# --- Bitgenauer Port von Godots RandomNumberGenerator (PCG32) ---------------
# Godot 4 nutzt RandomPCG (core/math/random_pcg.h) auf Basis von pcg32 der
# Referenzimplementierung. Ein einfacher xorshift32 "reicht nicht nah genug" —
# die Zufallsfolgen driften dann innerhalb weniger Ziehungen auseinander, und
# gebackene GLBs und Laufzeit-Welt zeigen unterschiedliche Gebaeude.
PCG_DEFAULT_INC_64 = 1442695040888963407
HASH_MURMUR3_SEED = 0x7F07C65


def _f32(value: float) -> float:
    """Rundet auf IEEE-754 float32 — Godot baut mit real_t = float (32 Bit).

    Ohne diesen Schritt rechnet Python in double weiter und die Layouts driften
    schon nach wenigen Ziehungen (30,4 m vs. 19,73 m Gebaeudebreite).
    """
    return struct.unpack("<f", struct.pack("<f", value))[0]
U64 = 0xFFFFFFFFFFFFFFFF
U32 = 0xFFFFFFFF


def _fmix32(h: int) -> int:
    h &= U32
    h ^= h >> 16
    h = (h * 0x85EBCA6B) & U32
    h ^= h >> 13
    h = (h * 0xC2B2AE35) & U32
    h ^= h >> 16
    return h & U32


def _murmur3_one_32(value: int, seed: int = HASH_MURMUR3_SEED) -> int:
    value &= U32
    value = (value * 0xCC9E2D51) & U32
    value = ((value << 15) | (value >> 17)) & U32
    value = (value * 0x1B873593) & U32
    seed = (seed ^ value) & U32
    seed = ((seed << 13) | (seed >> 19)) & U32
    seed = (seed * 5 + 0xE6546B64) & U32
    return seed


def godot_vector2i_hash(x: int, z: int) -> int:
    """Vector2i::hash() — exakt wie core/math/vector2i.h."""
    h = _murmur3_one_32(x & U32)
    h = _murmur3_one_32(z & U32, h)
    return _fmix32(h)


class Rng:
    """Bitgenauer Port von Godots RandomNumberGenerator (PCG32, 64-bit).

    Nachgebildet: pcg32_srandom_r, pcg32_random_r, pcg32_boundedrand_r,
    randf()/randd() inklusive der Exponenten-Trick-Berechnung (CLZ32-Variante)
    sowie RandomPCG::random(int,int) und RandomPCG::random(double,double).
    Damit erzeugen GDScript und diese Pipeline identische Layouts.
    """

    def __init__(self, seed: int, inc: int = PCG_DEFAULT_INC_64):
        self.state = 0
        self.inc = ((inc << 1) | 1) & U64
        self._next_u32()
        self.state = (self.state + (seed & U64)) & U64
        self._next_u32()

    def _next_u32(self) -> int:
        oldstate = self.state
        self.state = (oldstate * 6364136223846793005 + (self.inc | 1)) & U64
        xorshifted = (((oldstate >> 18) ^ oldstate) >> 27) & U32
        rot = (oldstate >> 59) & 31
        return ((xorshifted >> rot) | (xorshifted << ((-rot) & 31))) & U32

    # Godot: uint32_t randi() { return randbase.rand(); }
    def randi(self) -> int:
        return self._next_u32()

    def _bounded(self, bound: int) -> int:
        """pcg32_boundedrand_r — exakt wie thirdparty/misc/pcg.h."""
        bound &= U32
        if bound == 0:
            return 0
        threshold = ((0x100000000 - bound) & U32) % bound
        while True:
            r = self._next_u32()
            if r >= threshold:
                return r % bound

    @staticmethod
    def _clz32(value: int) -> int:
        return 32 - value.bit_length()

    @staticmethod
    def _ldexp(value: float, exponent: int) -> float:
        return math.ldexp(value, exponent)

    def randf(self) -> float:
        """RandomPCG::randf() — CLZ32-Variante, real_t = float32.

        C++: (float)(rand() | 0x80000001) — der Cast auf float32 rundet, weil
        der Wert mehr als 24 signifikante Bits hat; danach ldexp.
        """
        proto_exp_offset = self._next_u32()
        if proto_exp_offset == 0:
            return 0.0
        significand = _f32(float(self._next_u32() | 0x80000001))
        return _f32(self._ldexp(significand, -32 - self._clz32(proto_exp_offset)))

    def randd(self) -> float:
        """RandomPCG::randd() — 64 bit Signifikand."""
        proto_exp_offset = self._next_u32()
        if proto_exp_offset == 0:
            return 0.0
        significand = ((self._next_u32() << 32) | self._next_u32()) | 0x8000000000000001
        return self._ldexp(significand, -64 - self._clz32(proto_exp_offset))

    def randf_range(self, a: float, b: float) -> float:
        """RandomNumberGenerator::randf_range — real_t ist float32.

        Godot bindet randf_range an real_t (float), also greift
        RandomPCG::random(float,float) = randf() * (to-from) + from in float32.
        (random(double,double) mit randd() wird hier NICHT benutzt.)
        """
        fa, fb = _f32(a), _f32(b)
        return _f32(_f32(self.randf() * _f32(fb - fa)) + fa)

    def randi_range(self, a: int, b: int) -> int:
        """RandomPCG::random(int,int) - inklusiv, boundedrand."""
        if a == b:
            return a
        low, high = min(a, b), max(a, b)
        diff = (high - low) & U32
        if diff == U32:
            return low + self._next_u32()
        return low + self._bounded(diff + 1)


def chunk_seed(cx: int, cy: int) -> int:
    """Entspricht GDScript: hash(Vector2i(cx, cy)) ^ SKYLINE_SEED."""
    return godot_vector2i_hash(cx, cy) ^ SKYLINE_SEED


def pick_style(rng: Rng, x: float, z: float) -> str:
    edge = max(abs(x), abs(z)) / WORLD_HALF
    roll = rng.randf()
    if edge > 0.62 and roll < 0.4:
        return "plattenbau"
    if roll < 0.34:
        return "klinker"
    if roll < 0.85:
        return "altbau"
    return "beton"


def _clampf(value: float, low: float, high: float) -> float:
    return max(low, min(high, value))


def floors_for(style: str, rng: Rng) -> int:
    return {
        "altbau": lambda: rng.randi_range(4, 6),
        "klinker": lambda: rng.randi_range(3, 5),
        "plattenbau": lambda: rng.randi_range(8, 14),
    }.get(style, lambda: rng.randi_range(3, 7))()


def get_parcels(cx: int, cy: int):
    if not is_valid_chunk(cx, cy):
        return []
    if is_park(cx, cy):
        return []
    rng = Rng(chunk_seed(cx, cy))
    ox, oz = chunk_to_world(cx, cy)
    inner = CHUNK_SIZE - (STREET_WIDTH + SIDEWALK_WIDTH * 2.0)
    # Kantenlaenge des Baublocks (der Steg zaehlt nicht zum Bauland),
    # Rasterabstand = Block + Steg. Identisch zu WorldBuilder.get_parcels().
    # Bei 1:1 kommen die Blocks aus `StreetGrid.BLOCK_SIZE`, nicht mehr aus dem
    # 150-m-Chunk. Ein 250-m-Chunk enthaelt 2,27 Blocks je Achse.
    # Die Bloecke haengen am GLOBALEN Strassenraster, nicht am Chunk: Block k
    # liegt bei (k + 0.5) * BLOCK_SIZE. Vorher waren sie um den Chunkmittel-
    # punkt zentriert und fielen in jedem 8. Chunk genau auf eine Neben-
    # strasse — dann verwarf can_build_at() jedes Haus (45 leere Chunks).
    # Abzug fuer den 4-m-Buergersteig auf beiden Seiten jeder Strasse —
    # sonst reicht die Bebauung bis an die Fahrbahnkante (gemessen 3,8 m
    # Ueberstand, Graffiti-Anker 1,26 m in der Fassade). Identisch zu
    # WorldBuilder.get_parcels().
    lot = BLOCK_SIZE - MINOR_WIDTH - SIDEWALK_WIDTH * 2.0
    step = BLOCK_SIZE
    b_half = CHUNK_SIZE * 0.5
    kx0 = int(math.ceil((ox - b_half) / step - 0.5))
    kx1 = int(math.floor((ox + b_half) / step - 0.5))
    kz0 = int(math.ceil((oz - b_half) / step - 0.5))
    kz1 = int(math.floor((oz + b_half) / step - 0.5))
    out = []
    for ix in range(kx0, kx1 + 1):
        for iz in range(kz0, kz1 + 1):
            lx = (ix + 0.5) * step
            lz = (iz + 0.5) * step
            if not _block_is_buildable(lx, lz, lot):
                continue
            # Reservierte Bloecke (Clubs, Bars) werden VOR dem ersten
            # Zufallsaufruf uebersprungen — wie in WorldBuilder.get_parcels().
            # Fehlte hier, und die Zufallsfolge lief auseinander: 3 abweichende
            # Chunks mit 50192 gegen 50195 Haeusern.
            if is_nightlife_reserved(lx, lz):
                continue
            style = pick_style(rng, lx, lz)
            # Random calls must stay in the same order as WorldBuilder.get_parcels()
            # (Godot calls randi_range(2, 3) for every style) so both runtimes
            # produce the identical parcel layout.
            count = rng.randi_range(2, 3)
            if style == "plattenbau":
                count = 1
            for index in range(count):
                dx = dz = 0.0
                if count > 1:
                    dx = rng.randf_range(-lot * 0.28, lot * 0.28)
                    dz = rng.randf_range(-lot * 0.28, lot * 0.28)
                bx, bz = lx + dx, lz + dz
                depth = rng.randf_range(lot * 0.42, lot * 0.78)
                width = rng.randf_range(lot * 0.42, lot * 0.78)
                # Disjunkte Zeilenzellen: die Parzelle wird in `count` Streifen
                # entlang X geteilt, jedes Gebaeude bekommt genau einen (Berliner
                # Reihenhausblock). Breite <= Streifenbreite - Abstand und der
                # Versatz wird auf den freien Rest geklemmt -> Ueberlappung ist
                # konstruktiv ausgeschlossen. Vorher: Versatz bis 0.28*lot plus
                # halbe Breite bis 0.39*lot = 0.67*lot > 0.5*lot, daher schwarze
                # Dachflicken und Z-Fighting in Cycles und Godot.
                stripe = lot / float(count)
                width = min(width, stripe - PARCEL_GAP)
                depth = min(depth, lot - PARCEL_GAP)
                centre_x = lx - lot * 0.5 + (float(index) + 0.5) * stripe
                jitter_x = max(0.0, 0.5 * stripe - 0.5 * width - 0.2)
                jitter_z = max(0.0, 0.5 * lot - 0.5 * depth - 0.2)
                bx = centre_x + _clampf(dx, -jitter_x, jitter_x)
                bz = lz + _clampf(dz, -jitter_z, jitter_z)
                # Erst nach dem Klemmen pruefen (identisch zu WorldBuilder):
                # der rohe Versatz kann neben dem Club liegen, das geklemmte
                # Haus aber darin.
                if not can_build_at(bx, bz):
                    continue
                # Ein Block kann ueber die Chunkgrenze reichen; jedes Haus
                # gehoert dem Chunk seines Mittelpunkts (sonst bauen beide
                # Nachbarn dasselbe Haus — identisch zu WorldBuilder).
                if world_to_chunk(bx, bz) != (cx, cy):
                    continue
                if not footprint_is_free(bx, bz, width, depth):
                    continue
                floors = floors_for(style, rng)
                out.append(
                    {
                        "cx": bx - ox,
                        "cz": bz - oz,
                        "w": width,
                        "d": depth,
                        "floors": floors,
                        "style": style,
                        "height": floors * 3.2 + 1.1,
                    }
                )
    return out


# --------------------------------------------------------------------- GLB
def box_geometry(w: float, h: float, d: float):
    """Cube centred on origin, returns (positions, normals, indices)."""
    hw, hh, hd = w * 0.5, h * 0.5, d * 0.5
    faces = [
        ((0, 0, 1), [(-hw, -hh, hd), (hw, -hh, hd), (hw, hh, hd), (-hw, hh, hd)]),
        ((0, 0, -1), [(hw, -hh, -hd), (-hw, -hh, -hd), (-hw, hh, -hd), (hw, hh, -hd)]),
        ((1, 0, 0), [(hw, -hh, hd), (hw, -hh, -hd), (hw, hh, -hd), (hw, hh, hd)]),
        ((-1, 0, 0), [(-hw, -hh, -hd), (-hw, -hh, hd), (-hw, hh, hd), (-hw, hh, -hd)]),
        ((0, 1, 0), [(-hw, hh, hd), (hw, hh, hd), (hw, hh, -hd), (-hw, hh, -hd)]),
        ((0, -1, 0), [(-hw, -hh, -hd), (hw, -hh, -hd), (hw, -hh, hd), (-hw, -hh, hd)]),
    ]
    positions, normals, indices = [], [], []
    for normal, verts in faces:
        base = len(positions)
        for v in verts:
            positions.append(v)
            normals.append(normal)
        indices += [base, base + 1, base + 2, base, base + 2, base + 3]
    return positions, normals, indices


def box_geometry_uv(w: float, h: float, d: float, tile_m: float):
    """Box mit TEXCOORD_0. Die UVs werden auf die physische Kantenlaenge
    skaliert, damit eine Textur-Kachel exakt `tile_m` Meter abdeckt (kein
    Verzerren bei unterschiedlich grossen Gebaeuden)."""
    hw, hh, hd = w * 0.5, h * 0.5, d * 0.5
    # (Normale, Verts, ue_span, v_span) je Flaeche
    faces = [
        ((0, 0, 1), [(-hw, -hh, hd), (hw, -hh, hd), (hw, hh, hd), (-hw, hh, hd)], w, h),
        ((0, 0, -1), [(hw, -hh, -hd), (-hw, -hh, -hd), (-hw, hh, -hd), (hw, hh, -hd)], w, h),
        ((1, 0, 0), [(hw, -hh, hd), (hw, -hh, -hd), (hw, hh, -hd), (hw, hh, hd)], d, h),
        ((-1, 0, 0), [(-hw, -hh, -hd), (-hw, -hh, hd), (-hw, hh, hd), (-hw, hh, -hd)], d, h),
        ((0, 1, 0), [(-hw, hh, hd), (hw, hh, hd), (hw, hh, -hd), (-hw, hh, -hd)], w, d),
        ((0, -1, 0), [(-hw, -hh, -hd), (hw, -hh, -hd), (hw, -hh, hd), (-hw, -hh, hd)], w, d),
    ]
    positions, normals, uvs, tangents, indices = [], [], [], [], []
    for normal, verts, u_span, v_span in faces:
        base = len(positions)
        uv_quad = [(0.0, 0.0), (u_span / tile_m, 0.0), (u_span / tile_m, v_span / tile_m), (0.0, v_span / tile_m)]
        # Tangente = Richtung der +U-Kante. Ein echter TANGENT-Accessor spart
        # dem Loader das Raten (Godot faellt sonst auf eigene Heuristik zurueck,
        # was bei achsenparallelen Boxen sichtbar falsch aussehen kann).
        tan = (verts[1][0] - verts[0][0], 0.0, verts[1][2] - verts[0][2])
        tl = math.sqrt(tan[0] ** 2 + tan[2] ** 2) or 1.0
        tangent = (tan[0] / tl, 0.0, tan[2] / tl, 1.0)
        for vert, uv in zip(verts, uv_quad):
            positions.append(vert)
            normals.append(normal)
            uvs.append(uv)
            tangents.append(tangent)
        indices += [base, base + 1, base + 2, base, base + 2, base + 3]
    return positions, normals, uvs, tangents, indices


def plane_geometry_uv(size: float, tile_m: float):
    """Bodenplatte mit UVs, sodass eine Texturkachel `tile_m` Meter abdeckt."""
    h = size * 0.5
    span = size / tile_m
    positions = [(-h, 0, -h), (h, 0, -h), (h, 0, h), (-h, 0, h)]
    normals = [(0, 1, 0)] * 4
    uvs = [(0.0, 0.0), (span, 0.0), (span, span), (0.0, span)]
    tangents = [(1.0, 0.0, 0.0, 1.0)] * 4
    indices = [0, 2, 1, 0, 3, 2]
    return positions, normals, uvs, tangents, indices


def plane_geometry(size: float):
    h = size * 0.5
    positions = [(-h, 0, -h), (h, 0, -h), (h, 0, h), (-h, 0, h)]
    normals = [(0, 1, 0)] * 4
    indices = [0, 2, 1, 0, 3, 2]
    return positions, normals, indices


STYLE_COLORS = {
    "altbau": (0.82, 0.76, 0.66, 1.0),
    "klinker": (0.42, 0.19, 0.14, 1.0),
    "plattenbau": (0.66, 0.64, 0.60, 1.0),
    "beton": (0.58, 0.57, 0.55, 1.0),
}
GROUND_COLOR = (0.16, 0.16, 0.17, 1.0)


class GlbBuilder:
    def _add_texture(self, image_name: str, png_bytes: bytes, sampler: int = 0,
                     uri: str = None) -> int:
        """Registriert ein PNG als GLB-Image und gibt den texture-Index zurueck.

        Mit ``uri`` wird das Bild NICHT eingebettet, sondern als externe Datei
        neben dem GLB referenziert. Wichtig fuer die Chunk-Welt: sonst liegt
        dieselbe 512er-Kachel in jedem der 100 GLBs (-> ~80 MB statt ~1,3 MB)
        und Godot dekodiert sie 100-mal.
        """
        key = uri or image_name
        if key in self.texture_index:
            return self.texture_index[key]
        if uri:
            self.images.append({"uri": uri, "mimeType": "image/png", "name": image_name})
        else:
            view = self._add_view(png_bytes, 0)  # kein target = Image-Daten
            self.images.append({"bufferView": view, "mimeType": "image/png", "name": image_name})
        self.textures.append({"sampler": sampler, "source": len(self.images) - 1})
        idx = len(self.textures) - 1
        self.texture_index[key] = idx
        return idx

    def __init__(self):
        self.bin = bytearray()
        self.buffer_views = []
        self.accessors = []
        self.meshes = []
        self.materials = []
        self.nodes = []
        self.material_index = {}
        self.images = []
        self.textures = []
        self.texture_index = {}

    def _add_view(self, data: bytes, target: int) -> int:
        while len(self.bin) % 4:
            self.bin.append(0)
        offset = len(self.bin)
        self.bin += data
        view = {"buffer": 0, "byteOffset": offset, "byteLength": len(data)}
        if target:
            view["target"] = target
        self.buffer_views.append(view)
        return len(self.buffer_views) - 1

    def _accessor_vec3(self, values, minmax=True) -> int:
        packed = b"".join(struct.pack("<3f", *v) for v in values)
        view = self._add_view(packed, 34962)
        acc = {
            "bufferView": view,
            "componentType": 5126,
            "count": len(values),
            "type": "VEC3",
        }
        if minmax:
            acc["min"] = [min(v[i] for v in values) for i in range(3)]
            acc["max"] = [max(v[i] for v in values) for i in range(3)]
        self.accessors.append(acc)
        return len(self.accessors) - 1

    def _accessor_vec2(self, values) -> int:
        packed = b"".join(struct.pack("<ff", v[0], v[1]) for v in values)
        view = self._add_view(packed, 34962)
        self.accessors.append(
            {"bufferView": view, "componentType": 5126, "count": len(values), "type": "VEC2"}
        )
        return len(self.accessors) - 1

    def _accessor_indices(self, indices) -> int:
        packed = b"".join(struct.pack("<H", i) for i in indices)
        view = self._add_view(packed, 34963)
        self.accessors.append(
            {
                "bufferView": view,
                "componentType": 5123,
                "count": len(indices),
                "type": "SCALAR",
            }
        )
        return len(self.accessors) - 1

    def material(self, name: str, rgba, texture: int | None = None,
                 normal_texture: int | None = None, roughness: float = 0.82) -> int:
        if name in self.material_index:
            return self.material_index[name]
        pbr = {
            "baseColorFactor": list(rgba),
            "metallicFactor": 0.05,
            "roughnessFactor": roughness,
        }
        mat = {"name": name, "pbrMetallicRoughness": pbr, "doubleSided": False}
        if texture is not None:
            # TEXCOORD_0 wird von _mesh_from immer dann geschrieben, wenn UVs
            # existieren — hier explizit, damit der Loader nicht raten muss.
            pbr["baseColorTexture"] = {"index": texture, "texCoord": 0}
        if normal_texture is not None:
            mat["normalTexture"] = {"index": normal_texture, "texCoord": 0, "scale": 1.0}
        self.materials.append(mat)
        idx = len(self.materials) - 1
        self.material_index[name] = idx
        return idx

    def add_box(self, name: str, w: float, h: float, d: float, pos, material: int,
                tile_m: float | None = None):
        tangents = None
        if tile_m:
            positions, normals, uvs, tangents, indices = box_geometry_uv(w, h, d, tile_m)
        else:
            positions, normals, indices = box_geometry(w, h, d)
            uvs = None
        mesh_idx = self._mesh_from(name, positions, normals, indices, material, uvs,
                                   tangents)
        self.nodes.append(
            {
                "name": name,
                "mesh": mesh_idx,
                "translation": [pos[0], pos[1], pos[2]],
            }
        )

    def add_mesh_node(self, name: str, positions, normals, uvs, indices, material: int,
                      tangents=None):
        """Generischer Mesh-Node mit UVs (fuer die texturierte Bodenplatte)."""
        mesh_idx = self._mesh_from(name, positions, normals, indices, material, uvs,
                                   tangents)
        self.nodes.append({"name": name, "mesh": mesh_idx})

    def add_plane(self, name: str, size: float, material: int):
        positions, normals, indices = plane_geometry(size)
        mesh_idx = self._mesh_from(name, positions, normals, indices, material)
        self.nodes.append({"name": name, "mesh": mesh_idx})

    def _accessor_vec4(self, values) -> int:
        packed = b"".join(struct.pack("<4f", *v) for v in values)
        view = self._add_view(packed, 34962)
        mins = [min(v[i] for v in values) for i in range(4)]
        maxs = [max(v[i] for v in values) for i in range(4)]
        self.accessors.append(
            {
                "bufferView": view,
                "componentType": 5126,
                "count": len(values),
                "type": "VEC4",
                "min": mins,
                "max": maxs,
            }
        )
        return len(self.accessors) - 1

    def _mesh_from(self, name, positions, normals, indices, material, uvs=None,
                   tangents=None) -> int:
        pos_acc = self._accessor_vec3(positions)
        nrm_acc = self._accessor_vec3(normals, minmax=False)
        idx_acc = self._accessor_indices(indices)
        attributes = {"POSITION": pos_acc, "NORMAL": nrm_acc}
        if uvs is not None:
            attributes["TEXCOORD_0"] = self._accessor_vec2(uvs)
        if tangents is not None:
            attributes["TANGENT"] = self._accessor_vec4(tangents)
        self.meshes.append(
            {
                "name": name,
                "primitives": [
                    {
                        "attributes": attributes,
                        "indices": idx_acc,
                        "material": material,
                        "mode": 4,
                    }
                ],
            }
        )
        return len(self.meshes) - 1

    def build(self, scene_name: str) -> bytes:
        root_children = list(range(len(self.nodes)))
        self.nodes.append({"name": scene_name, "children": root_children})
        root_index = len(self.nodes) - 1
        gltf = {
            "asset": {"version": "2.0", "generator": "berlin_underground/tools/build_chunks.py"},
            "scene": 0,
            "scenes": [{"name": scene_name, "nodes": [root_index]}],
            "nodes": self.nodes,
            "meshes": self.meshes,
            "materials": self.materials,
            "accessors": self.accessors,
            "bufferViews": self.buffer_views,
            "buffers": [{"byteLength": len(self.bin)}],
        }
        if self.textures:
            gltf["samplers"] = [{
                "magFilter": 9729,   # LINEAR
                "minFilter": 9987,   # LINEAR_MIPMAP_LINEAR
                "wrapS": 10497,      # REPEAT
                "wrapT": 10497,
            }]
            gltf["images"] = self.images
            gltf["textures"] = self.textures
        json_chunk = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
        json_chunk += b" " * ((4 - len(json_chunk) % 4) % 4)
        bin_chunk = bytes(self.bin)
        bin_chunk += b"\x00" * ((4 - len(bin_chunk) % 4) % 4)
        total = 12 + 8 + len(json_chunk) + 8 + len(bin_chunk)
        out = bytearray()
        out += struct.pack("<III", 0x46546C67, 2, total)
        out += struct.pack("<II", len(json_chunk), 0x4E4F534A) + json_chunk
        out += struct.pack("<II", len(bin_chunk), 0x004E4942) + bin_chunk
        return bytes(out)


# --- Echte Berlin-LoD2-Gebaeude (optional) -----------------------------------
# Wenn data/lod2_buildings.geojson existiert (erzeugt von tools/lod2_convert.py
# aus den Open-Data-CityGML-Dateien, Lizenz DL-DE-Zero-2.0), werden die
# prozeduralen Parzellen pro Chunk durch die echten Footprints ersetzt. Der
# prozedurale Pfad bleibt vollstaendig erhalten und ist der Fallback.
LOD2_PATH = os.path.join("data", "lod2_buildings.geojson")
GROUND_Z = 34.0  # Berlin-Mitte, NHN; LoD2 liefert absolute Hoehen
# Begehbare Grenzen fuer LoD2-Hoehen. Ein Gebaeude unter 3 m ist kein Haus,
# sondern eine Kollisionsfalle; ueber ~90 m wird aus dem Grundriss ein Klotz,
# den der Bake nicht mehr als Bauwerk darstellen kann (keine Dachform).
MIN_BUILDING_HEIGHT = 3.0
MAX_BUILDING_HEIGHT = 90.0
_lod2_cache = None


def _load_lod2():
    """Liest die GeoJSON-Datei einmal und ordnet Gebaeude ihren Chunks zu."""
    global _lod2_cache
    if _lod2_cache is not None:
        return _lod2_cache
    if not os.path.exists(LOD2_PATH):
        _lod2_cache = {}
        return _lod2_cache
    with open(LOD2_PATH, "r", encoding="utf-8") as f:
        doc = json.load(f)
    by_chunk = {}
    skipped = [0]
    for feature in doc.get("features", []):
        ring = feature["geometry"]["coordinates"][0]
        if len(ring) < 4:
            continue
        xs = [p[0] for p in ring]
        zs = [p[1] for p in ring]
        cx_m, cz_m = (min(xs) + max(xs)) * 0.5, (min(zs) + max(zs)) * 0.5
        # Die LoD2-Datei ist in Berliner Landeskoordinaten (EPSG:25833); wir
        # verschieben sie auf den Weltmittelpunkt (Alexanderplatz-Umgebung).
        wx = cx_m - 392460.0
        wz = cz_m - 5820560.0
        # Das Weltlayout ist aelter als die LoD2-Daten und hat dort Vorrang,
        # wo es PHYSIK hat: Wasser (y = -1.2) und Alexanderplatz. Ein Gebaeude
        # im Fluss brach die Kollision (gemessen: 26,57 m Dach ueber dem Wasser
        # bei (-150, -353)).
        #
        # Strassen dagegen NICHT filtern: das synthetische Raster deckt sich
        # nicht mit dem echten — 589 von 2355 Gebaeuden "liegen auf der
        # Strasse", das ist ein Artefakt, kein Konflikt. Strassen sind flach,
        # dort stoert ein Gebaeude die Kollision nicht. Voller
        # `can_build_at()`-Filter wuerfe 603 Gebaeude weg (26 %).
        #
        # Bewusst `is_river()` und NICHT `is_river_only()`: letzteres erlaubt
        # den Fluss, sobald eine Bruecke darueber liegt — richtig fuer
        # Fussgaenger (Laufzeit), falsch fuer ein Haus. Messbar war genau das
        # die Luecke: 2 LoD2-Gebaeude standen mitten auf der Spree, weil unter
        # dem Brueckendeck die Wasserflaeche weiterlaeuft. Ein echtes Haus
        # steht nie auf einer Bruecke; der Filter kostet 2 von 121 Gebaeuden.
        if is_river(wx, wz) or is_plaza(wx, wz):
            skipped[0] += 1
            continue
        # `chunk_to_world(cx) = cx * CHUNK_SIZE` — KEIN WORLD_HALF-Versatz.
        # Der Versatz stammt aus dem alten 10x10-Sample, in dem das Gitter um
        # den Weltmittelpunkt lag. Mit dem 1:1-Raster ist er falsch: er schiebt
        # jedes Gebaeude um 21 750 m nach Osten (gemessen: wx = 0 -> Chunk 87
        # statt 0, wx = 360 -> 88 statt 1). Die Gebaeude standen dadurch in
        # einer Chunk-Kachel, die es im Sample gar nicht gibt, und fehlten in
        # der, in der der Grundriss liegt (gemessen: 217 von 217 LoD2-
        # Grundrissen ohne Gebaeude darauf).
        cx = int(round(wx / CHUNK_SIZE))
        cy = int(round(wz / CHUNK_SIZE))
        props = feature.get("properties", {})
        height = float(props.get("height") or 12.0)
        # Die Hoehe stand ungeprueft in der Datei. Gemessen ueber die 364
        # Gebaeude: min 1,9 m, median 19,3 m, max 63,0 m — und 5 Gebaeude
        # unter 3 m, also Kriechgaenge, durch die der Spieler nicht laufen
        # kann (die Kollision ist der Kasten). Auf der anderen Seite steht ein
        # 63-m-Klotz als voller Quader im Chunk: die echte Turmspitze fehlt,
        # man sieht eine Kiste. Beides wird hier auf begehbare Masse gekappt.
        height = min(max(height, MIN_BUILDING_HEIGHT), MAX_BUILDING_HEIGHT)
        # Chunk-LOKAL: Weltkoordinate minus `chunk_to_world()` — also inklusive
        # der halben Chunkbreite. Fehlte hier frueher das `+ CHUNK_SIZE * 0.5`,
        # das `chunk_to_world()` genau wegen dieser Verschiebung bekommen hat
        # (siehe dort): gemessen lagen **252 von 348** LoD2-Gebaeuden genau
        # 75 m neben ihrer Chunk-Platte, also in der Nachbarzelle. Am GLB ist
        # das unsichtbar, weil Boden, Wasser und Gebaeude denselben Versatz
        # tragen — man sieht nur Haeuser, die zur Haelfte ueber der Kante
        # stehen. `test_lod2_bake_consistency` prueft jetzt genau das.
        # Prozedurale Parzellen rechnen ueber `chunk_to_world()` und waren
        # deshalb nie betroffen.
        local_x, local_z = to_chunk_local(wx, wz, cx, cy)
        by_chunk.setdefault((cx, cy), []).append({
            "cx": local_x,
            "cz": local_z,
            "w": max(max(xs) - min(xs), 1.0),
            "d": max(max(zs) - min(zs), 1.0),
            "height": height,
            "style": "beton",
        })
    if skipped[0]:
        print("LoD2: %d Gebaeude verworfen (Fluss/Platz im Weltlayout)"
              % skipped[0])
    _lod2_cache = by_chunk
    return _lod2_cache


def parcels_for_chunk(cx: int, cy: int):
    """Echte LoD2-Footprints PLUS prozedurale Parzellen.

    Frueher ERSETZTEN die LoD2-Gebaeude die prozeduralen. Das ist nur richtig,
    wenn der LoD2-Satz vollstaendig ist. Gemessen an einem Auszug aus dem
    offiziellen Bestand: 158 Gebaeude/km2 gegen ~2000 in Berlin-Mitte — der
    Satz ist eine Auswahl. Ersetzen duennnte die Stadt aus (gemessen: Chunk
    (4,5) faellt von 8 auf 1 Gebaeude).

    Jetzt: LoD2 zuerst (echte Grundrisse und Hoehen), dann die prozeduralen
    Parzellen, deren Mitte nicht in einem LoD2-Grundriss liegt. So bleibt die
    Dichte und die echten Gebaeude stehen an ihrem Platz.
    """
    real = _load_lod2().get((cx, cy))
    if not real:
        return get_parcels(cx, cy)
    procedural = get_parcels(cx, cy)
    if not procedural:
        return real
    # BEIDE Listen tragen bereits `cx`/`cz` im selben Bezugssystem
    # (Chunk-lokal, Weltbezug). Kein Umrechnen noetig — nur ein Ueberlapptest.
    boxes = []
    for b in real:
        half_w = float(b["w"]) * 0.5
        half_d = float(b["d"]) * 0.5
        boxes.append((float(b["cx"]) - half_w, float(b["cz"]) - half_d,
                      float(b["cx"]) + half_w, float(b["cz"]) + half_d))
    merged = list(real)
    for parcel in procedural:
        px = float(parcel["cx"])
        pz = float(parcel["cz"])
        if any(bx0 <= px <= bx1 and bz0 <= pz <= bz1
               for bx0, bz0, bx1, bz1 in boxes):
            continue
        merged.append(parcel)
    return merged


# --- Gebackene PBR-Texturen (tools/blender_bake_textures.py) ----------------
TEXTURE_DIR = os.path.join("assets", "textures")
_texture_cache = None


def load_texture_set():
    """Liest manifest.json + die gebackenen PNGs (prozedural, CC0).

    Fehlt der Ordner, bleibt das alte Verhalten (Farbfaktor statt Textur) —
    der Bake funktioniert also auch ohne Blender.
    """
    global _texture_cache
    if _texture_cache is not None:
        return _texture_cache
    manifest_path = os.path.join(TEXTURE_DIR, "manifest.json")
    if not os.path.exists(manifest_path):
        _texture_cache = {}
        return _texture_cache
    with open(manifest_path, "r", encoding="utf-8") as f:
        manifest = json.load(f)
    out = {}
    for name, entry in manifest.get("materials", {}).items():
        albedo = entry.get("albedo")
        if not albedo:
            continue
        albedo_path = os.path.join(TEXTURE_DIR, albedo)
        if not os.path.exists(albedo_path):
            continue
        with open(albedo_path, "rb") as f:
            data = f.read()
        normal = entry.get("normal")
        normal_bytes = None
        if normal and os.path.exists(os.path.join(TEXTURE_DIR, normal)):
            with open(os.path.join(TEXTURE_DIR, normal), "rb") as f:
                normal_bytes = f.read()
        out[name] = {
            "png": data,
            "file": albedo,
            "normal_png": normal_bytes,
            "normal_file": normal if normal_bytes else None,
            "tile_m": float(entry.get("tile_meters", 4.0)),
            "roughness": float(entry.get("roughness", 0.82)),
        }
    _texture_cache = out
    return out


def build_chunk_glb(cx: int, cy: int, textured: bool = True,
                    tex_uris: dict | None = None) -> bytes:
    """Baut ein Chunk-GLB.

    ``tex_uris``: optional {material: {"albedo_uri": ..., "normal_uri": ...}}.
    Sind URIs gesetzt, werden die PNGs NICHT eingebettet, sondern extern
    referenziert (siehe ``GlbBuilder._add_texture``).
    """
    b = GlbBuilder()
    textures = load_texture_set() if textured else {}
    tex_uris = tex_uris or {}

    def _tex_index(name: str):
        # Reihenfolge beachten: Textur vor material() anlegen, sonst bleibt
        # baseColorTexture leer (Material-Index wird gecacht).
        tex = textures.get(name)
        if not tex:
            return None, None, None
        uris = tex_uris.get(name, {})
        albedo = b._add_texture(name, tex["png"], uri=uris.get("albedo"))
        normal = None
        if tex.get("normal_png"):
            normal = b._add_texture(name + "_normal", tex["normal_png"],
                                    uri=uris.get("normal"))
        return albedo, normal, tex

    ground_tex_index, ground_nrm_index, ground_tex = _tex_index("asphalt")
    ground_mat = b.material(
        "asphalt",
        GROUND_COLOR,
        texture=ground_tex_index,
        normal_texture=ground_nrm_index,
        roughness=ground_tex["roughness"] if ground_tex else 0.82,
    )
    if ground_tex:
        positions, normals, uvs, tangents, indices = plane_geometry_uv(
            CHUNK_SIZE, ground_tex["tile_m"])
        b.add_mesh_node("Ground", positions, normals, uvs, indices, ground_mat,
                        tangents)
    else:
        b.add_plane("Ground", CHUNK_SIZE, ground_mat)

    # Wasser im Fluss und Brueckendecks. Vorher war die Welt flach: der Boden
    # lag auch dort auf y = 0, wo `ground_height()` Wasser (-1,2 m) und Bruecke
    # (1,6 m) behauptete — gemessen ueber 34 969 Raycasts: 0 Loecher, aber auch
    # 0 Wasser und 0 Bruecken.
    _add_water(b, cx, cy)
    _add_bridges(b, cx, cy,
                 tex=(ground_tex_index, ground_nrm_index),
                 tile_m=ground_tex["tile_m"] if ground_tex else 4.0)

    style_mats = {}
    for p in parcels_for_chunk(cx, cy):
        style = p["style"]
        if style not in style_mats:
            tex_index, nrm_index, tex = _tex_index(style)
            style_mats[style] = (
                b.material(
                    style,
                    STYLE_COLORS[style],
                    texture=tex_index,
                    normal_texture=nrm_index,
                    roughness=tex["roughness"] if tex else 0.82,
                ),
                tex,
            )
        mat, tex = style_mats[style]
        b.add_box(
            "B_%s_%.0f_%.0f" % (style, p["cx"], p["cz"]),
            p["w"],
            p["height"],
            p["d"],
            (p["cx"], p["height"] * 0.5, p["cz"]),
            mat,
            tile_m=tex["tile_m"] if tex else None,
        )
    return b.build("Chunk_%d_%d" % (cx, cy))


def _quad(b: "GlbBuilder", name: str, x0: float, z0: float, x1: float, z1: float,
          y: float, material: int, tile_m: float = 4.0):
    """Achsenparallele Platte in Chunk-lokalen Koordinaten (Hoehe konstant)."""
    positions = [(x0, y, z1), (x1, y, z1), (x1, y, z0), (x0, y, z0)]
    normals = [(0.0, 1.0, 0.0)] * 4
    w = (x1 - x0) / tile_m
    d = (z1 - z0) / tile_m
    uvs = [(0.0, 0.0), (w, 0.0), (w, d), (0.0, d)]
    b.add_mesh_node(name, positions, normals, uvs, [0, 2, 1, 0, 3, 2], material)


def river_center_z(x: float) -> float:
    """Spiegelt `BerlinGeo.spree_z_at_x()`: Mitte des Flusses an dieser x-Position.

    Die Spree ist keine Funktion von x (sie maandert), deshalb wird das
    MITTLERE der Segmente genommen, die x kreuzen — genau wie in GDScript.
    """
    treffer = []
    n = len(SPREE)
    for i in range(n):
        ax, az = SPREE[i]
        bx, bz = SPREE[(i + 1) % n]
        if ax == bx:
            continue
        lo, hi = min(ax, bx), max(ax, bx)
        if not (lo <= x <= hi):
            continue
        t = (x - ax) / (bx - ax)
        treffer.append(az + (bz - az) * t)
    if treffer:
        return sum(treffer) / float(len(treffer))
    # Kein Segment kreuzt: den naechsten Spree-Punkt nehmen.
    best = min(SPREE, key=lambda p: abs(p[0] - x))
    return best[1]


def _add_water(b: "GlbBuilder", cx: int, cy: int):
    """Wasserflaeche in diesem Chunk (y = WATER_Y).

    Gemalt wird, wo `is_river()` wahr ist — also ueber den ECHTEN Abstand zur
    Spree-Polylinie, nicht ueber ein Band um eine Mittellinie. Das alte Band
    (`abs(z - river_center_z(x)) < RIVER_WIDTH/2`) traf den maandernden Fluss
    nur naeherungsweise und liess an den Ufern Wasserflaechen ueber Land
    stehen.
    """
    ox, oz = chunk_to_world(cx, cy)
    half = CHUNK_SIZE * 0.5
    mat = b.material("water", (0.06, 0.14, 0.23, 1.0), roughness=0.08)
    step = 10.0
    placed = 0
    # Zeilenweise in Z, spaltenweise in X: 25 x 25 Zellen je Chunk.
    j = 0
    z = -half
    while z < half:
        run = None
        i = 0
        x = -half
        while x <= half:
            wet = is_river(ox + x, oz + z)
            if wet and run is None:
                run = x
            elif not wet and run is not None:
                _quad(b, "Water_%d_%d" % (j, i), run, z, x, min(z + step, half),
                      WATER_Y, mat)
                placed += 1
                run = None
            x += step
            i += 1
        if run is not None:
            _quad(b, "Water_%d_%d" % (j, i), run, z, half, min(z + step, half),
                  WATER_Y, mat)
            placed += 1
        z += step
        j += 1
    return placed


def _majors() -> list:
    """Nur die Hauptachsen — gespiegelt aus `StreetGrid.majors()`.

    `STREETS` enthaelt auch das 110-m-Nebennetz; eine Bruecke ueber die Spree
    gibt es aber nur, wo eine ausgebaute Strasse sie quert.
    """
    return [s for s in STREETS if s[5]]


def _street_lines(lo: float, hi: float) -> list:
    """Hauptstrassen-Mittellinien im Bereich [lo, hi] (alle CHUNK_SIZE).

    Falle aus der ersten Fassung: `chunk_to_world()` liefert die Chunk-MITTE,
    die Strasse liegt aber auf der Chunk-KANTE. Ein `k * CHUNK_SIZE` ab der
    Mitte traf deshalb keine Strasse — das Deck landete 75 m daneben.
    """
    out = []
    k = math.floor((lo + WORLD_HALF) / CHUNK_SIZE)
    while True:
        line = k * CHUNK_SIZE - WORLD_HALF
        if line > hi:
            break
        if line >= lo:
            out.append(line)
        k += 1
    return out


def _add_bridges(b: "GlbBuilder", cx: int, cy: int,
                 tex: tuple | None = None, tile_m: float = 4.0):
    """Brueckendecks dort, wo eine Hauptstrasse den Fluss quert.

    Dieselbe Regel wie Godots `WorldBuilder.is_on_bridge()`: Deck ueber die
    ganze Flussbreite, so breit wie Fahrbahn + Buergersteig + Kappe.
    """
    ox, oz = chunk_to_world(cx, cy)
    half = CHUNK_SIZE * 0.5
    x_lo, x_hi = ox - half, ox + half
    z_lo, z_hi = oz - half, oz + half
    # Brueckendecks bekommen die Asphalttextur: sie sind Strasse, und ein
    # texturloses Mesh faellt in `test_world_textures` durch ("jedes Mesh hat
    # eine Albedo-Textur"). Wasser bleibt ABSICHTLICH texturlos — es soll glatt
    # und spiegelfrei sein, eine Steintextur darauf waere falsch.
    # Brueckendecks sind Strasse und bekommen deshalb die Asphaltkachel.
    # Vorher hatten sie nur einen Farbfaktor: in `test_world_textures` fielen
    # genau die Deck-Meshes durch ("jedes Mesh hat eine Albedo-Textur",
    # 44 von 49). Wasser bleibt ABSICHTLICH texturlos — es soll glatt sein.
    tex_idx, nrm_idx = tex if tex else (None, None)
    mat = b.material("bridge_deck", (0.34, 0.33, 0.32, 1.0),
                     texture=tex_idx, normal_texture=nrm_idx, roughness=0.9)
    placed = 0
    # Nord-Sued-Strassen: Deck ueber die Flussbreite in Z.
    # Bruecken: dort, wo eine ECHTE Hauptachse den Fluss quert — dieselbe
    # Regel wie `WorldBuilder.bridge_decks()`. Vorher lagen sie auf jedem
    # k*CHUNK_SIZE, also auf einem Raster, das mit dem Strassennetz nichts zu
    # tun hatte (gemessen: Deck 75 m neben der Fahrbahn).
    span = (x_hi - x_lo) + 400.0
    for st in _majors():
        axis, at, a, von, width, _major = st
        if axis == "ns":
            if not (x_lo - BRIDGE_HALF_WIDTH <= at <= x_hi + BRIDGE_HALF_WIDTH):
                continue
            z = max(a, z_lo - span)
            z_end = min(von, z_hi + span)
            run = None
            while z <= z_end:
                wet = is_river(at, z)
                if wet and run is None:
                    run = z
                elif not wet and run is not None:
                    _quad(b, "Bridge_X_%.0f_%.0f" % (at, run), at - BRIDGE_HALF_WIDTH - ox,
                          max(run, z_lo) - oz, at + BRIDGE_HALF_WIDTH - ox,
                          min(z, z_hi) - oz, BRIDGE_Y, mat)
                    placed += 1
                    run = None
                z += 2.0
            if run is not None:
                _quad(b, "Bridge_X_%.0f_end" % at, at - BRIDGE_HALF_WIDTH - ox,
                      max(run, z_lo) - oz, at + BRIDGE_HALF_WIDTH - ox,
                      min(z_end, z_hi) - oz, BRIDGE_Y, mat)
                placed += 1
        else:
            if not (z_lo - BRIDGE_HALF_WIDTH <= at <= z_hi + BRIDGE_HALF_WIDTH):
                continue
            x = max(a, x_lo - span)
            x_end = min(von, x_hi + span)
            run = None
            while x <= x_end:
                wet = is_river(x, at)
                if wet and run is None:
                    run = x
                elif not wet and run is not None:
                    _quad(b, "Bridge_Z_%.0f_%.0f" % (at, run), max(run, x_lo) - ox,
                          at - BRIDGE_HALF_WIDTH - oz, min(x, x_hi) - ox,
                          at + BRIDGE_HALF_WIDTH - oz, BRIDGE_Y, mat)
                    placed += 1
                    run = None
                x += 2.0
            if run is not None:
                _quad(b, "Bridge_Z_%.0f_end" % at, max(run, x_lo) - ox,
                      at - BRIDGE_HALF_WIDTH - oz, min(x_end, x_hi) - ox,
                      at + BRIDGE_HALF_WIDTH - oz, BRIDGE_Y, mat)
                placed += 1
    return placed


def write_texture_files(out_dir: str) -> dict:
    """Kopiert die gebackenen PNGs einmal neben die Chunks.

    Rueckgabe: {material: {"albedo": filename, "normal": filename}}. Die
    Dateien liegen damit genau dort, wohin die GLB-``uri`` zeigt; Godot
    laedt jede Kachel so genau einmal statt 100-mal.
    """
    textures = load_texture_set()
    uris = {}
    for name, tex in textures.items():
        for kind, key in (("albedo", "png"), ("normal", "normal_png")):
            data = tex.get(key)
            if not data:
                continue
            fn = tex["file"] if kind == "albedo" else tex["normal_file"]
            with open(os.path.join(out_dir, fn), "wb") as f:
                f.write(data)
            uris.setdefault(name, {})[kind] = fn
    return uris


def write_manifest(path: str, out_dir: str, metas) -> None:
    with open(path, "w", encoding="utf-8") as f:
        json.dump(
            {
                "generator": "tools/build_chunks.py",
                "chunk_size_m": CHUNK_SIZE,
                "grid_dim": GRID_DIM,
                "coord_convention": "chunk (cx,cy) -> world (x=cx*150-750, z=cy*150-750)",
                "textures_embedded": False,
            "texture_dir": ".",
            "chunks": metas,
            },
            f,
            indent=2,
        )


def main(argv=None) -> int:
    global LOD2_PATH, _lod2_cache
    ap = argparse.ArgumentParser(description="Bake Berlin chunks to GLB")
    ap.add_argument("--out", default="worlds/chunks")
    ap.add_argument("--chunks", type=int, default=GRID_DIM, help="grid dimension to bake (<= 10)")
    # Ein Sample deckt sonst nur 0..n-1 ab — also den Sued-Ost-Quadranten ab dem
    # Alexanderplatz. Der Fluss liegt aber bei z < 0 (Spree bei x = -120:
    # z = -827), und Tests, die den Fluss pruefen, fanden dort kein GLB
    # (gemessen: chunk_0_-3 existiert nicht -> Ray traf nichts -> -999).
    ap.add_argument("--range", dest="chunk_range", default="",
                    help="expliziter Bereich 'x0:x1,y0:y1' (inklusive) statt 0..n-1")
    ap.add_argument("--verify", action="store_true", help="only print layout statistics")
    ap.add_argument("--no-textures", action="store_true",
                    help="Farbfaktor statt gebackener PBR-Texturen")
    ap.add_argument("--embed-textures", action="store_true",
                    help="PNGs in jedes GLB einbetten (Standalone-Dateien, ~40x groesser)")
    ap.add_argument("--lod2", default=LOD2_PATH,
                    help="GeoJSON mit echten Berlin-LoD2-Footprints (optional)")
    args = ap.parse_args(argv)
    if args.lod2 and args.lod2 != LOD2_PATH:
        LOD2_PATH = args.lod2
        _lod2_cache = None
    if os.path.exists(LOD2_PATH):
        print("LoD2 aktiv: %s (%d Gebaeude in %d Chunks)"
              % (LOD2_PATH, sum(len(v) for v in _load_lod2().values()), len(_load_lod2())))
    else:
        print("LoD2 nicht vorhanden -> prozedurale Parzellen (Fallback)")

    # Eingabe pruefen: `min(-1, 10)` ist -1, und `range(-1)` ist leer — der Bake
    # meldete dann "chunks=0" und schrieb trotzdem ein leeres manifest.json.
    # Gemessen: `--chunks -1` endete mit Exit-Code 0 und einem Chunk.
    if args.chunks < 1:
        print("FEHLER: --chunks muss mindestens 1 sein (ist %d)" % args.chunks)
        return 2
    grid = min(args.chunks, GRID_DIM)
    if grid != args.chunks:
        print("Hinweis: --chunks %d ist groesser als das Raster, nehme %d"
              % (args.chunks, grid))
    total_buildings = 0
    total_bytes = 0
    metas = []
    if not args.verify:
        os.makedirs(args.out, exist_ok=True)
    tex_uris = None
    if not args.verify and not args.no_textures and not args.embed_textures:
        if not load_texture_set():
            # Still ohne Texturen zu backen war eine Falle: `tests/test_world_
            # textures` prueft TEXCOORD_0/Texturen an den GLBs und schlug dann
            # mit "hat TEXCOORD_0" fehl, obwohl der Bake "erfolgreich" war.
            print("WARNUNG: kein Textursatz in %s — die Chunks bekommen nur "
                  "Farbfaktoren (keine UVs, keine Normalen)." % TEXTURE_DIR)
            print("         Vorher backen: tools/blender_bake_textures.py "
                  "-- --out %s" % TEXTURE_DIR)
            print("         Danach build_chunks.py erneut laufen lassen.")
        else:
            tex_uris = write_texture_files(args.out)
            print("Texturen extern: %d Materialien -> %s"
                  % (len(tex_uris), args.out))
    lod2_chunks = 0
    if args.chunk_range:
        x0, x1 = (int(v) for v in args.chunk_range.split(",")[0].split(":"))
        y0, y1 = (int(v) for v in args.chunk_range.split(",")[1].split(":"))
        coords = [(cx, cy) for cy in range(y0, y1 + 1) for cx in range(x0, x1 + 1)]
    else:
        coords = [(cx, cy) for cy in range(grid) for cx in range(grid)]
    for cx, cy in coords:
        # Wichtig: parcels_for_chunk(), nicht get_parcels(). Vorher zaehlte
        # die Statistik die prozeduralen Parzellen, waehrend der Bake die
        # LoD2-Gebaeude schrieb — die gemeldete Gebaeudezahl war bei
        # aktivem LoD2 schlicht falsch.
        parcels = parcels_for_chunk(cx, cy)
        if _load_lod2().get((cx, cy)):
            lod2_chunks += 1
        total_buildings += len(parcels)
        if args.verify:
            continue
        data = build_chunk_glb(cx, cy, textured=not args.no_textures,
                               tex_uris=tex_uris)
        fn = os.path.join(args.out, "chunk_%d_%d.glb" % (cx, cy))
        with open(fn, "wb") as f:
            f.write(data)
        total_bytes += len(data)
        metas.append({"x": cx, "y": cy, "file": os.path.basename(fn), "bytes": len(data), "buildings": len(parcels)})
        print("baked %s: %d buildings, %d bytes" % (fn, len(parcels), len(data)))
    if not args.verify:
        write_manifest(os.path.join(args.out, "manifest.json"), args.out, metas)
    print(
        "chunks=%d buildings=%d bytes=%d avg_per_chunk=%.1fKB"
        % (len(coords), total_buildings, total_bytes,
           (total_bytes / max(len(metas), 1)) / 1024.0)
    )
    if lod2_chunks:
        print("davon %d Chunks mit echten LoD2-Footprints, %d prozedural"
              % (lod2_chunks, grid * grid - lod2_chunks))
    return 0


if __name__ == "__main__":
    sys.exit(main())
