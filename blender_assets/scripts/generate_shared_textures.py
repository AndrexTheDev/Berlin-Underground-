#!/usr/bin/env python3
"""Erzeugt kompakte, nahtlos kachelbare CC0-Shared-Texturen (256-512 px).

Kein Cycles-Baking, keine Fremdtexturen mit unklarer Lizenz: erzeugt
deterministische Albedo- und OpenGL-Normalmaps (`_color.png`, `_normalgl.png`)
ueber periodisches (toroidales) Rauschen direkt als kompakte RGB-PNGs.
"""
from __future__ import annotations

import os
import struct
import zlib
import numpy as np

OUT_ROOT = os.path.join("assets", "textures", "shared")


def write_png_rgb(path: str, rgb_u8: np.ndarray) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    h, w, c = rgb_u8.shape
    assert c == 3
    raw = b"".join(b"\x00" + rgb_u8[y].tobytes() for y in range(h))

    def chunk(tag: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)
    idat = zlib.compress(raw, level=9)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def periodic_fbm(size: int, octaves: list[tuple[int, float]], seed: int, aniso: tuple[float, float] = (1.0, 1.0)) -> np.ndarray:
    """Erzeugt nahtlos periodisches 2D-Rauschen via Fourier-Spektrum [0..1]."""
    rng = np.random.default_rng(seed)
    fy = np.fft.fftfreq(size, d=1.0 / size)[:, None] * aniso[1]
    fx = np.fft.fftfreq(size, d=1.0 / size)[None, :] * aniso[0]
    freq = np.sqrt(fx * fx + fy * fy)
    acc = np.zeros((size, size), dtype=np.float64)
    for cutoff, weight in octaves:
        phase = rng.uniform(0.0, 2.0 * np.pi, size=(size, size))
        amp = np.exp(-0.5 * (freq / max(1.0, float(cutoff))) ** 2) * (1.0 / (1.0 + 0.12 * freq))
        amp[0, 0] = 0.0
        spec = amp * np.exp(1j * phase)
        layer = np.fft.ifft2(spec).real
        layer = (layer - layer.min()) / max(1e-8, layer.max() - layer.min())
        acc += layer * weight
    acc = (acc - acc.min()) / max(1e-8, acc.max() - acc.min())
    return acc


def height_to_normalgl(height: np.ndarray, strength: float = 2.4) -> np.ndarray:
    """Berechnet OpenGL-kompatible Tangent-Space-Normalmap (+Y hoch) periodisch."""
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 0.5 * strength
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 0.5 * strength
    nx = -dx
    ny = dy
    nz = np.ones_like(height)
    norm = np.sqrt(nx * nx + ny * ny + nz * nz)
    rgb = np.stack([(nx / norm) * 0.5 + 0.5, (ny / norm) * 0.5 + 0.5, (nz / norm) * 0.5 + 0.5], axis=-1)
    return np.clip(rgb * 255.0, 0, 255).astype(np.uint8)


def to_rgb_u8(base: tuple[float, float, float], detail: np.ndarray, contrast: float = 0.20) -> np.ndarray:
    h, w = detail.shape
    out = np.empty((h, w, 3), dtype=np.float64)
    delta = (detail - 0.5) * contrast
    for ch in range(3):
        out[..., ch] = np.clip(base[ch] + delta, 0.02, 0.98)
    return np.clip(out * 255.0, 0, 255).astype(np.uint8)


def save_pair(subdir: str, stem: str, color_u8: np.ndarray, height: np.ndarray, strength: float) -> None:
    folder = os.path.join(OUT_ROOT, subdir)
    write_png_rgb(os.path.join(folder, f"{stem}_color.png"), color_u8)
    write_png_rgb(os.path.join(folder, f"{stem}_normalgl.png"), height_to_normalgl(height, strength=strength))


def main() -> None:
    # 1. roads/road_marking_atlas (256x256)
    s = 256
    h_mark = periodic_fbm(s, [(16, 0.6), (48, 0.4)], seed=101)
    c_mark = to_rgb_u8((0.88, 0.86, 0.80), h_mark, contrast=0.14)
    save_pair("roads", "road_marking_atlas", c_mark, h_mark, strength=1.5)

    # 2. buildings/roof_tar (512x512)
    s = 512
    grit = periodic_fbm(s, [(24, 0.45), (96, 0.55)], seed=202)
    y = np.linspace(0.0, 1.0, s, endpoint=False)[:, None]
    seams = np.exp(-((np.abs((y * 4.0) % 1.0 - 0.5)) * 80.0) ** 2) * 0.35
    h_roof = np.clip(grit * 0.8 + seams, 0.0, 1.0)
    c_roof = to_rgb_u8((0.23, 0.22, 0.22), h_roof, contrast=0.16)
    save_pair("buildings", "roof_tar", c_roof, h_roof, strength=2.6)

    # 3. buildings/window_glass_atlas (256x256)
    s = 256
    gx = np.linspace(0.0, 1.0, s, endpoint=False)[None, :]
    gy = np.linspace(0.0, 1.0, s, endpoint=False)[:, None]
    border = np.minimum(np.minimum(gx, 1.0 - gx), np.minimum(gy, 1.0 - gy))
    frame = np.clip((0.06 - border) / 0.06, 0.0, 1.0)
    glass_grad = 0.5 + 0.22 * np.sin(gy * np.pi * 2.0) + 0.10 * periodic_fbm(s, [(12, 1.0)], seed=303)
    h_win = np.clip(glass_grad * (1.0 - frame) + frame * 0.9, 0.0, 1.0)
    c_win = to_rgb_u8((0.24, 0.36, 0.44), h_win, contrast=0.22)
    c_win[frame > 0.3] = np.array([44, 46, 50], dtype=np.uint8)
    save_pair("buildings", "window_glass_atlas", c_win, h_win, strength=1.8)

    # 4. vehicles/vehicle_paint (256x256) - neutral zum Faerben per albedo_color
    s = 256
    flake = periodic_fbm(s, [(40, 0.7), (96, 0.3)], seed=404)
    c_car = to_rgb_u8((0.92, 0.92, 0.93), flake, contrast=0.05)
    save_pair("vehicles", "vehicle_paint", c_car, flake, strength=0.6)

    # 5. vehicles/tire_tread (256x256)
    s = 256
    vx = np.linspace(0.0, 1.0, s, endpoint=False)[None, :]
    vy = np.linspace(0.0, 1.0, s, endpoint=False)[:, None]
    chevron = np.sin((vy * 14.0 + np.abs(vx - 0.5) * 6.0) * 2.0 * np.pi)
    groove = np.clip(chevron * 0.5 + 0.5, 0.0, 1.0)
    rib = np.where((np.abs(vx - 0.5) < 0.06) | (np.abs(vx - 0.22) < 0.035) | (np.abs(vx - 0.78) < 0.035), 0.15, groove)
    h_tire = np.clip(rib * 0.85 + periodic_fbm(s, [(48, 0.3)], seed=505) * 0.15, 0.0, 1.0)
    c_tire = to_rgb_u8((0.11, 0.11, 0.12), h_tire, contrast=0.10)
    save_pair("vehicles", "tire_tread", c_tire, h_tire, strength=3.4)

    # 6. props/wood_grain (256x256) - warm neutral zum Faerben
    s = 256
    warp = periodic_fbm(s, [(8, 0.7), (24, 0.3)], seed=606, aniso=(2.5, 0.4))
    vy = np.linspace(0.0, 1.0, s, endpoint=False)[:, None]
    vx = np.linspace(0.0, 1.0, s, endpoint=False)[None, :]
    rings = 0.5 + 0.5 * np.sin((vx * 18.0 + warp * 4.5) * 2.0 * np.pi)
    plank_seam = np.exp(-(((vx * 4.0) % 1.0 - 0.5) * 90.0) ** 2)
    h_wood = np.clip(rings * 0.75 + warp * 0.25 - plank_seam * 0.45, 0.0, 1.0)
    c_wood = to_rgb_u8((0.68, 0.50, 0.33), h_wood, contrast=0.22)
    save_pair("props", "wood_grain", c_wood, h_wood, strength=2.2)

    # 7. props/tree_bark (256x256)
    s = 256
    h_bark = periodic_fbm(s, [(10, 0.55), (28, 0.35), (64, 0.10)], seed=707, aniso=(3.2, 0.35))
    c_bark = to_rgb_u8((0.33, 0.25, 0.18), h_bark, contrast=0.26)
    save_pair("props", "tree_bark", c_bark, h_bark, strength=3.6)

    # 8. props/foliage_leaves (256x256)
    s = 256
    h_leaf = periodic_fbm(s, [(16, 0.45), (42, 0.35), (84, 0.20)], seed=808)
    c_leaf = to_rgb_u8((0.30, 0.50, 0.24), h_leaf, contrast=0.28)
    save_pair("props", "foliage_leaves", c_leaf, h_leaf, strength=2.4)

    total = 0
    for root, _dirs, files in os.walk(OUT_ROOT):
        for fn in sorted(files):
            if fn.endswith(".png"):
                p = os.path.join(root, fn)
                sz = os.path.getsize(p)
                total += sz
                print(f"{p}: {sz // 1024} KB")
    print(f"TOTAL shared textures: {total / 1024.0:.1f} KB")


if __name__ == "__main__":
    main()
