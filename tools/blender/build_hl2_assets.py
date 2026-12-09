#!/usr/bin/env python3
"""Master-Runner fuer alle detaillierten Blender-3D-Assets & HL2-Detail-/Decal-Texturen.

Aufruf:
    BPY_BUILD_DIR=/home/user/Berlin-Underground-/build/toolchain/bpy \
      tools/blender/run_bpy.sh tools/blender/build_hl2_assets.py
"""
from __future__ import annotations

import math
import os
import random
import sys

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

from hl2_berlin_world import build_berlin_world_assets
from hl2_common import log
from hl2_hand_and_gore import build_hand_and_wardrobe_assets
from hl2_vehicles_cockpit import (
    build_bvg_doubledecker,
    build_cockpit_parts,
    build_police_helicopter,
)


def _write_png_from_rgba(path: str, w: int, h: int, pixels_rgba: list[tuple[int, int, int, int]]) -> None:
    """Schreibt kompaktes PNG direkt ueber Pillow oder zlib/struct."""
    try:
        from PIL import Image  # type: ignore

        img = Image.new("RGBA", (w, h))
        img.putdata(pixels_rgba)
        img.save(path, "PNG", optimize=True)
    except ImportError:
        import struct
        import zlib

        raw = bytearray()
        for y in range(h):
            raw.append(0)
            row = pixels_rgba[y * w : (y + 1) * w]
            for r, g, b, a in row:
                raw.extend((r, g, b, a))

        def chunk(tag: bytes, data: bytes) -> bytes:
            return struct.pack("!I", len(data)) + tag + data + struct.pack("!I", zlib.crc32(tag + data) & 0xFFFFFFFF)

        ihdr = struct.pack("!IIBBBBB", w, h, 8, 6, 0, 0, 0)
        idat = zlib.compress(bytes(raw), level=9)
        with open(path, "wb") as f:
            f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b""))


def _tile_noise(x: float, y: float, period: int, seed: int) -> float:
    """Periodisches 2D-Value-Noise fuer nahtlose Mikro-Detail-Karten."""
    def _h(ix: int, iy: int) -> float:
        n = ((ix % period) * 374761393 + (iy % period) * 668265263 + seed * 1442695041) & 0xFFFFFFFF
        n = (n ^ (n >> 13)) * 1274126177 & 0xFFFFFFFF
        return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0

    fx = x * period
    fy = y * period
    ix0 = int(math.floor(fx))
    iy0 = int(math.floor(fy))
    tx = fx - ix0
    ty = fy - iy0
    ux = tx * tx * (3.0 - 2.0 * tx)
    uy = ty * ty * (3.0 - 2.0 * ty)
    v00 = _h(ix0, iy0)
    v10 = _h(ix0 + 1, iy0)
    v01 = _h(ix0, iy0 + 1)
    v11 = _h(ix0 + 1, iy0 + 1)
    return (v00 * (1.0 - ux) + v10 * ux) * (1.0 - uy) + (v01 * (1.0 - ux) + v11 * ux) * uy


def build_hl2_textures(tex_dir: str) -> None:
    """Erzeugt nahtlose Source-Engine-Style Detail-Karten & Decal-Texturen (CC0-1.0)."""
    os.makedirs(tex_dir, exist_ok=True)
    rng = random.Random(20261209)

    # 1 & 2: Nahtlose 256x256 isotrope Mikro-Detail-Albedo + Normalmap fuer `$detail`-PBR-Layer
    sz = 256
    hfield = [[0.5 for _ in range(sz)] for _ in range(sz)]
    for y in range(sz):
        v = y / sz
        for x in range(sz):
            u = x / sz
            base = (
                (_tile_noise(u, v, 8, 11) - 0.5) * 0.24
                + (_tile_noise(u, v, 16, 23) - 0.5) * 0.20
                + (_tile_noise(u, v, 32, 47) - 0.5) * 0.16
                + (_tile_noise(u, v, 64, 89) - 0.5) * 0.12
                + (rng.random() - 0.5) * 0.16
            )
            hfield[y][x] = max(0.0, min(1.0, 0.5 + base))

    albedo_px: list[tuple[int, int, int, int]] = []
    normal_px: list[tuple[int, int, int, int]] = []
    for y in range(sz):
        ym = (y - 1) % sz
        yp = (y + 1) % sz
        for x in range(sz):
            xm = (x - 1) % sz
            xp = (x + 1) % sz
            v = hfield[y][x]
            c = int(max(150, min(255, 206 + (v - 0.5) * 92)))
            albedo_px.append((c, c, c, 255))
            dx = (hfield[y][xp] - hfield[y][xm]) * 2.4
            dy = (hfield[yp][x] - hfield[ym][x]) * 2.4
            nz = 1.0
            inv = 1.0 / math.sqrt(dx * dx + dy * dy + nz * nz)
            nr = int((-dx * inv * 0.5 + 0.5) * 255)
            ng = int((-dy * inv * 0.5 + 0.5) * 255)
            nb = int((nz * inv * 0.5 + 0.5) * 255)
            normal_px.append((nr, ng, nb, 255))

    _write_png_from_rgba(os.path.join(tex_dir, "detail_micro_albedo.png"), sz, sz, albedo_px)
    _write_png_from_rgba(os.path.join(tex_dir, "detail_micro_normal.png"), sz, sz, normal_px)
    log("wrote detail_micro_{albedo,normal}.png")

    # 3: Einschussloch-Decal (128x128 RGBA mit asymmetrischem Krater + Schmauch + strahlenfoermigen Rissen)
    ds = 128
    bullet_px: list[tuple[int, int, int, int]] = []
    for y in range(ds):
        for x in range(ds):
            u = (x / (ds - 1)) * 2.0 - 1.0
            v = (y / (ds - 1)) * 2.0 - 1.0
            r = math.hypot(u, v)
            ang = math.atan2(v, u)
            n = _tile_noise(x / ds, y / ds, 12, 77)
            cracks = max(0.0, math.sin(ang * 11.0 + n * 4.5)) ** 4
            scorch = max(0.0, 1.0 - r / 0.85)
            if r + (n - 0.5) * 0.08 < 0.21:
                bullet_px.append((10, 10, 12, 248))
            elif r + (n - 0.5) * 0.12 < 0.42:
                t = max(0.0, (r - 0.21) / 0.21)
                col = int(52 + n * 42)
                bullet_px.append((col, col - 2, col - 4, int(218 - t * 65)))
            elif r < 0.90:
                alp = int(max(0.0, min(220.0, scorch * 95.0 + cracks * scorch * 145.0)))
                col = int(28 + cracks * 40 + n * 16)
                bullet_px.append((col, col, col, alp))
            else:
                bullet_px.append((20, 20, 20, 0))
    _write_png_from_rgba(os.path.join(tex_dir, "decal_bullet_hole.png"), ds, ds, bullet_px)

    # 4: Organischer Blutspritzer (128x128 RGBA: unregelmaessige Lache + 18 Satellitentropfen)
    blood_rng = random.Random(99417)
    drops: list[tuple[float, float, float, float]] = [(0.02, -0.03, 0.34, 1.0)]
    for di in range(18):
        ang = blood_rng.uniform(0.0, math.tau)
        dist = blood_rng.uniform(0.18, 0.74) if di > 4 else blood_rng.uniform(0.08, 0.26)
        rad = blood_rng.uniform(0.035, 0.095) if di > 4 else blood_rng.uniform(0.14, 0.24)
        stretch = blood_rng.uniform(1.0, 1.75)
        drops.append((math.cos(ang) * dist, math.sin(ang) * dist, rad, stretch))

    blood_px: list[tuple[int, int, int, int]] = []
    for y in range(ds):
        for x in range(ds):
            u = (x / (ds - 1)) * 2.0 - 1.0
            v = (y / (ds - 1)) * 2.0 - 1.0
            n1 = _tile_noise(x / ds, y / ds, 6, 31) - 0.5
            n2 = _tile_noise(x / ds, y / ds, 14, 59) - 0.5
            density = 0.0
            for cx, cy, rad, stretch in drops:
                dx = u - cx
                dy = v - cy
                ang = math.atan2(cy, cx) if (cx != 0.0 or cy != 0.0) else 0.0
                ca, sa = math.cos(ang), math.sin(ang)
                lx = (dx * ca + dy * sa) / stretch
                ly = -dx * sa + dy * ca
                dist = math.hypot(lx, ly) + n1 * 0.09 + n2 * 0.04
                if dist < rad:
                    val = 1.0 - (dist / rad) ** 2
                    density = max(density, val)
            if density > 0.02:
                alp = int(min(238.0, density * 310.0))
                dark_core = min(1.0, density * 1.15)
                r_col = int(128 - dark_core * 58)
                g_col = int(14 - dark_core * 8)
                b_col = int(16 - dark_core * 9)
                blood_px.append((r_col, g_col, b_col, alp))
            else:
                blood_px.append((95, 8, 10, 0))
    _write_png_from_rgba(os.path.join(tex_dir, "decal_blood_splat.png"), ds, ds, blood_px)
    log("wrote decal_{bullet_hole,blood_splat}.png")


def main() -> int:
    build_police_helicopter(os.path.join(REPO_ROOT, "assets", "vehicles", "models", "police_helicopter.glb"))
    build_bvg_doubledecker(os.path.join(REPO_ROOT, "assets", "vehicles", "models", "bvg_doubledecker.glb"))
    build_cockpit_parts(os.path.join(REPO_ROOT, "assets", "vehicles", "cockpit"))
    build_berlin_world_assets(os.path.join(REPO_ROOT, "assets", "props", "berlin_details"))
    build_hand_and_wardrobe_assets(
        os.path.join(REPO_ROOT, "assets", "props", "hand"),
        os.path.join(REPO_ROOT, "assets", "gore"),
    )
    build_hl2_textures(os.path.join(REPO_ROOT, "assets", "textures"))
    log("ALL HL2 BLENDER ASSETS GENERATED SUCCESSFULLY")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
