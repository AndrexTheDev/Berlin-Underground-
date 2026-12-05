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
CHUNK_SIZE = 150.0
GRID_DIM = 10
STREET_WIDTH = 14.0
PARCEL_GAP = 1.6      # Mindestabstand zweier Gebaeude in einer Parzelle (m)
SIDEWALK_WIDTH = 4.0
# Innenblock-Nebenstrasse (Kopfsteinpflaster) zwischen den Baubloecken.
# Muss mit WorldBuilder.SIDE_STREET_WIDTH uebereinstimmen, sonst driften
# Laufzeit und GLB-Bake auseinander.
SIDE_STREET_WIDTH = 7.0
LOTS_PER_AXIS = 2
RIVER_Z_CENTER = -390.0
RIVER_WIDTH = 62.0
RIVER_MEANDER = 34.0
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


def is_street_x(x: float) -> bool:
    local = (x + WORLD_HALF) % CHUNK_SIZE
    return local < STREET_WIDTH * 0.5 or local > CHUNK_SIZE - STREET_WIDTH * 0.5


def is_street_z(z: float) -> bool:
    local = (z + WORLD_HALF) % CHUNK_SIZE
    return local < STREET_WIDTH * 0.5 or local > CHUNK_SIZE - STREET_WIDTH * 0.5


def river_center_z(x: float) -> float:
    return RIVER_Z_CENTER + math.sin(x * 0.0018) * 34.0


def is_river(x: float, z: float) -> bool:
    return abs(z - river_center_z(x)) < RIVER_WIDTH * 0.5


def is_street(x: float, z: float) -> bool:
    return is_street_x(x) or is_street_z(z)


def is_on_bridge(x: float, z: float) -> bool:
    return is_river(x, z) and (is_street_x(x) or is_street_z(z))


def street_distance_x(x: float) -> float:
    local = (x + WORLD_HALF) % CHUNK_SIZE
    return min(local, CHUNK_SIZE - local)


def street_distance_z(z: float) -> float:
    local = (z + WORLD_HALF) % CHUNK_SIZE
    return min(local, CHUNK_SIZE - local)


def is_bridge_deck(x: float, z: float) -> bool:
    """Deckflaeche der Bruecke: so breit wie Fahrbahn + Kappe + Ueberstand.

    Bewusst breiter als `is_street()`: sonst faellt man an der Fuge zwischen
    Deck und Buergersteig in den Fluss (das war der gemeldete 12-m-Sturz an
    der Kreuzung).
    """
    return (
        is_river(x, z)
        and min(street_distance_x(x), street_distance_z(z)) <= BRIDGE_HALF_WIDTH
    )


def is_river_only(x: float, z: float) -> bool:
    return is_river(x, z) and not is_on_bridge(x, z)


def is_sidewalk(x: float, z: float) -> bool:
    if is_street(x, z):
        return False
    lx = (x + WORLD_HALF) % CHUNK_SIZE
    lz = (z + WORLD_HALF) % CHUNK_SIZE
    return (
        lx < STREET_WIDTH * 0.5 + SIDEWALK_WIDTH
        or lx > CHUNK_SIZE - STREET_WIDTH * 0.5 - SIDEWALK_WIDTH
        or lz < STREET_WIDTH * 0.5 + SIDEWALK_WIDTH
        or lz > CHUNK_SIZE - STREET_WIDTH * 0.5 - SIDEWALK_WIDTH
    )


def is_plaza(x: float, z: float) -> bool:
    return math.hypot(x, z) < PLAZA_RADIUS


def is_park(cx: int, cy: int) -> bool:
    return (cx == 1 and cy == 7) or (cx == 7 and cy == 2)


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
    if is_street(x, z) or is_sidewalk(x, z):
        return False
    if is_river_only(x, z):
        return False
    if is_plaza(x, z):
        return False
    if is_nightlife_reserved(x, z):
        return False
    return True


def chunk_to_world(cx: int, cy: int):
    """Weltmitte eines Chunks.

    Konvention: die STRASSEN liegen auf den Chunk-RAENDERN (Achsen alle
    CHUNK_SIZE, ausgehend von -WORLD_HALF). Die Chunk-Mitte liegt damit eine
    halbe Chunkbreite daneben. Vorher fehlte das `+ CHUNK_SIZE * 0.5` — Bebauung
    und Strassennetz rechneten um eine halbe Chunkbreite auseinander, und 46 von
    74 Gebaeuden standen in der Fahrbahn (bis 6,8 m Ueberstand).
    """
    return (
        (cx - GRID_DIM * 0.5) * CHUNK_SIZE + CHUNK_SIZE * 0.5,
        (cy - GRID_DIM * 0.5) * CHUNK_SIZE + CHUNK_SIZE * 0.5,
    )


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
    if is_park(cx, cy):
        return []
    rng = Rng(chunk_seed(cx, cy))
    ox, oz = chunk_to_world(cx, cy)
    inner = CHUNK_SIZE - (STREET_WIDTH + SIDEWALK_WIDTH * 2.0)
    # Kantenlaenge des Baublocks (der Steg zaehlt nicht zum Bauland),
    # Rasterabstand = Block + Steg. Identisch zu WorldBuilder.get_parcels().
    lot = (inner - SIDE_STREET_WIDTH * (LOTS_PER_AXIS - 1)) / float(LOTS_PER_AXIS)
    step = lot + SIDE_STREET_WIDTH
    out = []
    for ix in range(LOTS_PER_AXIS):
        for iz in range(LOTS_PER_AXIS):
            lx = ox + (ix + 0.5 - LOTS_PER_AXIS * 0.5) * step
            lz = oz + (iz + 0.5 - LOTS_PER_AXIS * 0.5) * step
            if not can_build_at(lx, lz):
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
        cx = int(math.floor((wx + WORLD_HALF) / CHUNK_SIZE))
        cy = int(math.floor((wz + WORLD_HALF) / CHUNK_SIZE))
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
    _add_bridges(b, cx, cy)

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


def _river_band_local(x0: float, x1: float, origin_z: float) -> tuple:
    """Flussband (z_min, z_max) Chunk-lokal fuer einen X-Bereich.

    Die Kruemmung ist innerhalb einer Kachel klein (max. 9 m auf 150 m), aber
    sie wird je Streifen mitgenommen statt durch einen geraden Balken
    angenaehert.
    """
    mid_x = (x0 + x1) * 0.5
    cz = river_center_z(mid_x)
    half = RIVER_WIDTH * 0.5
    return cz - half - origin_z, cz + half - origin_z


def _add_water(b: "GlbBuilder", cx: int, cy: int):
    """Wasserflaeche des Flusses in diesem Chunk (y = WATER_Y)."""
    ox, oz = chunk_to_world(cx, cy)
    half = CHUNK_SIZE * 0.5
    mat = b.material("water", (0.06, 0.14, 0.23, 1.0), roughness=0.08)
    strips = 6
    strip = CHUNK_SIZE / strips
    placed = 0
    for i in range(strips):
        x0 = -half + i * strip
        x1 = x0 + strip
        # Fluss an der MITTE des Streifens (die Kruemmung ist lokal klein).
        cz = river_center_z(ox + (x0 + x1) * 0.5)
        z0, z1 = cz - RIVER_WIDTH * 0.5 - oz, cz + RIVER_WIDTH * 0.5 - oz
        z0 = max(z0, -half)
        z1 = min(z1, half)
        if z1 - z0 < 0.1:
            continue
        _quad(b, "Water_%d" % i, x0, z0, x1, z1, WATER_Y, mat)
        placed += 1
    return placed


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


def _add_bridges(b: "GlbBuilder", cx: int, cy: int):
    """Brueckendecks dort, wo eine Hauptstrasse den Fluss quert.

    Dieselbe Regel wie Godots `WorldBuilder.is_on_bridge()`: Deck ueber die
    ganze Flussbreite, so breit wie Fahrbahn + Buergersteig + Kappe.
    """
    ox, oz = chunk_to_world(cx, cy)
    half = CHUNK_SIZE * 0.5
    x_lo, x_hi = ox - half, ox + half
    z_lo, z_hi = oz - half, oz + half
    mat = b.material("bridge_deck", (0.34, 0.33, 0.32, 1.0), roughness=0.9)
    placed = 0
    # Nord-Sued-Strassen: Deck ueber die Flussbreite in Z.
    for line_x in _street_lines(x_lo - BRIDGE_HALF_WIDTH, x_hi + BRIDGE_HALF_WIDTH):
        center_z = river_center_z(line_x)
        z0 = max(center_z - RIVER_WIDTH * 0.5, z_lo)
        z1 = min(center_z + RIVER_WIDTH * 0.5, z_hi)
        if z1 - z0 < 0.1:
            continue
        _quad(b, "Bridge_X_%.0f" % line_x, line_x - BRIDGE_HALF_WIDTH - ox, z0 - oz,
              line_x + BRIDGE_HALF_WIDTH - ox, z1 - oz, BRIDGE_Y, mat)
        placed += 1
    # Ost-West-Strassen: nur dort, wo die Strasse wirklich Wasser quert — der
    # Fluss schlaengelt sich um +-RIVER_MEANDER.
    for line_z in _street_lines(z_lo - BRIDGE_HALF_WIDTH, z_hi + BRIDGE_HALF_WIDTH):
        z0 = max(line_z - BRIDGE_HALF_WIDTH - oz, -half)
        z1 = min(line_z + BRIDGE_HALF_WIDTH - oz, half)
        run = None
        x = x_lo - RIVER_MEANDER
        x_end = x_hi + RIVER_MEANDER
        while x <= x_end:
            wet = abs(line_z - river_center_z(x)) < RIVER_WIDTH * 0.5
            if wet and run is None:
                run = x
            elif not wet and run is not None:
                _quad(b, "Bridge_Z_%.0f_%.0f" % (line_z, run), max(run, x_lo) - ox, z0,
                      min(x, x_hi) - ox, z1, BRIDGE_Y, mat)
                placed += 1
                run = None
            x += 2.0
        if run is not None:
            _quad(b, "Bridge_Z_%.0f_end" % line_z, max(run, x_lo) - ox, z0,
                  min(x_end, x_hi) - ox, z1, BRIDGE_Y, mat)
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
    for cy in range(grid):
        for cx in range(grid):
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
        % (grid * grid, total_buildings, total_bytes, (total_bytes / max(len(metas), 1)) / 1024.0)
    )
    if lod2_chunks:
        print("davon %d Chunks mit echten LoD2-Footprints, %d prozedural"
              % (lod2_chunks, grid * grid - lod2_chunks))
    return 0


if __name__ == "__main__":
    sys.exit(main())
