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
RIVER_Z_CENTER = -390.0
RIVER_WIDTH = 62.0
PLAZA_RADIUS = 92.0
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


def can_build_at(x: float, z: float) -> bool:
    if is_street(x, z) or is_sidewalk(x, z):
        return False
    if is_river_only(x, z):
        return False
    if is_plaza(x, z):
        return False
    return True


def chunk_to_world(cx: int, cy: int):
    return ((cx - GRID_DIM * 0.5) * CHUNK_SIZE, (cy - GRID_DIM * 0.5) * CHUNK_SIZE)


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
    lot = inner / 2.0
    out = []
    for ix in range(2):
        for iz in range(2):
            lx = ox - inner * 0.5 + lot * (ix + 0.5)
            lz = oz - inner * 0.5 + lot * (iz + 0.5)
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
                if not can_build_at(bx, bz):
                    continue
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
    def __init__(self):
        self.bin = bytearray()
        self.buffer_views = []
        self.accessors = []
        self.meshes = []
        self.materials = []
        self.nodes = []
        self.material_index = {}

    def _add_view(self, data: bytes, target: int) -> int:
        while len(self.bin) % 4:
            self.bin.append(0)
        offset = len(self.bin)
        self.bin += data
        self.buffer_views.append(
            {"buffer": 0, "byteOffset": offset, "byteLength": len(data), "target": target}
        )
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

    def material(self, name: str, rgba) -> int:
        if name in self.material_index:
            return self.material_index[name]
        self.materials.append(
            {
                "name": name,
                "pbrMetallicRoughness": {
                    "baseColorFactor": list(rgba),
                    "metallicFactor": 0.05,
                    "roughnessFactor": 0.82,
                },
                "doubleSided": False,
            }
        )
        idx = len(self.materials) - 1
        self.material_index[name] = idx
        return idx

    def add_box(self, name: str, w: float, h: float, d: float, pos, material: int):
        positions, normals, indices = box_geometry(w, h, d)
        mesh_idx = self._mesh_from(name, positions, normals, indices, material)
        self.nodes.append(
            {
                "name": name,
                "mesh": mesh_idx,
                "translation": [pos[0], pos[1], pos[2]],
            }
        )

    def add_plane(self, name: str, size: float, material: int):
        positions, normals, indices = plane_geometry(size)
        mesh_idx = self._mesh_from(name, positions, normals, indices, material)
        self.nodes.append({"name": name, "mesh": mesh_idx})

    def _mesh_from(self, name, positions, normals, indices, material) -> int:
        pos_acc = self._accessor_vec3(positions)
        nrm_acc = self._accessor_vec3(normals, minmax=False)
        idx_acc = self._accessor_indices(indices)
        self.meshes.append(
            {
                "name": name,
                "primitives": [
                    {
                        "attributes": {"POSITION": pos_acc, "NORMAL": nrm_acc},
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
        cx = int(math.floor((wx + WORLD_HALF) / CHUNK_SIZE))
        cy = int(math.floor((wz + WORLD_HALF) / CHUNK_SIZE))
        props = feature.get("properties", {})
        height = float(props.get("height") or 12.0)
        by_chunk.setdefault((cx, cy), []).append({
            "cx": wx - (cx - GRID_DIM * 0.5) * CHUNK_SIZE,
            "cz": wz - (cy - GRID_DIM * 0.5) * CHUNK_SIZE,
            "w": max(max(xs) - min(xs), 1.0),
            "d": max(max(zs) - min(zs), 1.0),
            "height": height,
            "style": "beton",
        })
    _lod2_cache = by_chunk
    return _lod2_cache


def parcels_for_chunk(cx: int, cy: int):
    """Echte LoD2-Footprints, sonst prozedurale Parzellen."""
    real = _load_lod2().get((cx, cy))
    return real if real else get_parcels(cx, cy)


def build_chunk_glb(cx: int, cy: int) -> bytes:
    b = GlbBuilder()
    ground_mat = b.material("asphalt", GROUND_COLOR)
    b.add_plane("Ground", CHUNK_SIZE, ground_mat)
    for p in parcels_for_chunk(cx, cy):
        mat = b.material(p["style"], STYLE_COLORS[p["style"]])
        b.add_box(
            "B_%s_%.0f_%.0f" % (p["style"], p["cx"], p["cz"]),
            p["w"],
            p["height"],
            p["d"],
            (p["cx"], p["height"] * 0.5, p["cz"]),
            mat,
        )
    return b.build("Chunk_%d_%d" % (cx, cy))


def write_manifest(path: str, out_dir: str, metas) -> None:
    with open(path, "w", encoding="utf-8") as f:
        json.dump(
            {
                "generator": "tools/build_chunks.py",
                "chunk_size_m": CHUNK_SIZE,
                "grid_dim": GRID_DIM,
                "coord_convention": "chunk (cx,cy) -> world (x=cx*150-750, z=cy*150-750)",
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

    grid = min(args.chunks, GRID_DIM)
    total_buildings = 0
    total_bytes = 0
    metas = []
    if not args.verify:
        os.makedirs(args.out, exist_ok=True)
    for cy in range(grid):
        for cx in range(grid):
            parcels = get_parcels(cx, cy)
            total_buildings += len(parcels)
            if args.verify:
                continue
            data = build_chunk_glb(cx, cy)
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
    return 0


if __name__ == "__main__":
    sys.exit(main())
