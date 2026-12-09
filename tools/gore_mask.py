#!/usr/bin/env python3
"""Backt die prozedurale Blut-Maske aus shaders/blood_splat.gdshader in eine
PNG-Textur — portiert die Shader-Mathematik exakt (gleiche Hashes, gleiches
FBM, gleiche smoothstep-Kanten), damit Doku und Shader nicht auseinanderlaufen.

Nutzen:
  * Doku-Bild fuer docs/shots (zeigt das echte Muster, keine Attrappe)
  * optional als vorberechnete Albedo fuer Low-End-Fallbacks (Mobile ohne
    FBM-Budget), wenn der Shader per `use_baked_mask` umgeschaltet wird.

Aufruf:
    build/bpy/venv/bin/python tools/gore_mask.py --out docs/shots/gore_mask.png

Braucht nur numpy (im bpy-venv enthalten) — kein Blender, keine GPU.
"""
from __future__ import annotations

import argparse
import math
import struct
import sys
import zlib

try:
    import numpy as np
except ImportError:  # pragma: no cover
    print("numpy fehlt: http.server / bpy-venv nutzen", file=sys.stderr)
    raise


def _fract(x):
    return x - np.floor(x)


def hash12(px, py, seed):
    """Port von hash12() aus shaders/blood_splat.gdshader."""
    p3x = _fract(px * 0.1031)
    p3y = _fract(py * 0.1031)
    p3z = _fract(px * 0.1031)
    dot = p3x * (p3y + 33.33) + p3y * (p3z + 33.33) + p3z * (p3x + 33.33)
    p3x = p3x + dot
    p3y = p3y + dot
    p3z = p3z + dot
    return _fract((p3x + p3y) * p3z)


def value_noise(px, py, seed):
    ix, iy = np.floor(px), np.floor(py)
    fx, fy = px - ix, py - iy
    fx = fx * fx * (3.0 - 2.0 * fx)
    fy = fy * fy * (3.0 - 2.0 * fy)
    a = hash12(ix, iy, seed)
    b = hash12(ix + 1.0, iy, seed)
    c = hash12(ix, iy + 1.0, seed)
    d = hash12(ix + 1.0, iy + 1.0, seed)
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


def fbm(px, py, seed):
    total = np.zeros_like(px)
    amp = 0.5
    for _ in range(4):
        total += value_noise(px, py, seed) * amp
        px = px * 2.07
        py = py * 2.07
        amp *= 0.5
    return total


def smoothstep(edge0, edge1, x):
    t = np.clip((x - edge0) / (edge1 - edge0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def port_shader(size=512, seed=0.0, splat_scale=1.0, dryness=0.0,
                tint=(0.42, 0.03, 0.03)):
    """Gibt RGBA (size, size, 4) float32 zurueck — identisch zum Fragment-Teil."""
    coords = (np.arange(size, dtype=np.float32) + 0.5) / size
    u, v = np.meshgrid(coords, coords)
    p = np.stack([u - 0.5, v - 0.5], axis=-1) * 2.0 / max(splat_scale, 0.01)
    px, py = p[..., 0], p[..., 1]
    r = np.sqrt(px * px + py * py)

    core = smoothstep(0.95, 0.25, r + fbm(px * 4.0 + seed, py * 4.0 + seed, seed) * 0.55 - 0.18)
    droplets = smoothstep(0.62, 0.30, r - fbm(px * 9.0 - seed, py * 9.0 - seed, seed) * 0.85)
    mask = np.clip(core * 0.9 + droplets * 0.55, 0.0, 1.0)

    fresh = np.array(tint, dtype=np.float32) * 0.85
    dried = np.array(tint, dtype=np.float32) * 0.34 + np.array([0.05, 0.02, 0.015], dtype=np.float32)
    col = fresh * (1 - dryness) + dried * dryness
    sheen = (1.0 - dryness) * smoothstep(0.5, 0.0, r) * 0.35
    rgb = col[None, None, :] + sheen[..., None]
    alpha = mask * (0.92 * (1 - dryness) + 0.78 * dryness)
    rgb = np.where(mask[..., None] < 0.04, 0.0, rgb)
    alpha = np.where(mask < 0.04, 0.0, alpha)

    out = np.empty((size, size, 4), dtype=np.float32)
    out[..., :3] = np.clip(rgb, 0.0, 1.0)
    out[..., 3] = np.clip(alpha, 0.0, 1.0)
    return out


def write_png(path: str, rgba: np.ndarray) -> None:
    """Minimaler PNG-Writer (RGBA8), damit keine externen Libs noetig sind."""
    h, w, _ = rgba.shape
    raw = bytearray()
    data = (np.clip(rgba, 0.0, 1.0) * 255.0).astype(np.uint8)
    for row in data:
        raw.append(0)  # Filter: None
        raw.extend(row.tobytes())

    def chunk(tag: bytes, payload: bytes) -> bytes:
        return (struct.pack(">I", len(payload)) + tag + payload
                + struct.pack(">I", zlib.crc32(tag + payload) & 0xFFFFFFFF))

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(bytes(raw), 9))
    png += chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def preview_on_asphalt(rgba: np.ndarray, base=(0.42, 0.41, 0.39)) -> np.ndarray:
    """Alpha-Composite auf Asphaltgrau, damit das Muster auf der Doku lesbar ist."""
    alpha = rgba[..., 3:4]
    out = rgba[..., :3] * alpha + np.array(base, dtype=np.float32) * (1 - alpha)
    out = np.concatenate([out, np.ones_like(alpha)], axis=-1)
    return out


def main(argv=None) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default="docs/shots/gore_mask.png")
    ap.add_argument("--size", type=int, default=512)
    ap.add_argument("--seed", type=float, default=7.0)
    ap.add_argument("--splat-scale", type=float, default=1.0)
    ap.add_argument("--dryness", type=float, default=0.0)
    args = ap.parse_args(argv)

    rgba = port_shader(args.size, args.seed, args.splat_scale, args.dryness)
    write_png(args.out, preview_on_asphalt(rgba))
    coverage = float((rgba[..., 3] > 0.04).mean()) * 100.0
    print("[gore_mask] %s  Abdeckung %.1f %% (deckend: %.1f %%)"
          % (args.out, coverage, float((rgba[..., 3] > 0.6).mean()) * 100.0))
    return 0


if __name__ == "__main__":
    sys.exit(main())
