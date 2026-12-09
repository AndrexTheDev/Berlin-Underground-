#!/usr/bin/env python3
"""Generates crisp 2D Berlin signs & BVG DAISY display PNGs under assets/textures/shared/signs/.

Pure Python + zlib (no third-party packages required).
Run:
    python3 blender_assets/scripts/generate_shared_signs.py
"""
import math
import os
import struct
import zlib

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT_DIR = os.path.join(REPO, "assets", "textures", "shared", "signs")
os.makedirs(OUT_DIR, exist_ok=True)


def make_buf(w: int, h: int, fill: tuple[int, int, int, int]) -> bytearray:
    buf = bytearray(w * h * 4)
    r, g, b, a = fill
    pixel = bytes((r, g, b, a))
    return bytearray(pixel * (w * h))


def put_px(buf: bytearray, w: int, h: int, x: int, y: int, col: tuple[int, int, int, int]) -> None:
    if 0 <= x < w and 0 <= y < h:
        idx = (y * w + x) * 4
        buf[idx] = col[0]
        buf[idx + 1] = col[1]
        buf[idx + 2] = col[2]
        buf[idx + 3] = col[3]


def fill_rect(buf: bytearray, w: int, h: int, x0: int, y0: int, x1: int, y1: int,
              col: tuple[int, int, int, int]) -> None:
    px0, px1 = max(0, x0), min(w, x1)
    py0, py1 = max(0, y0), min(h, y1)
    row = bytes(col) * (px1 - px0)
    if not row:
        return
    for y in range(py0, py1):
        i = (y * w + px0) * 4
        buf[i:i + len(row)] = row


def write_png(path: str, w: int, h: int, buf: bytearray) -> None:
    stride = w * 4
    raw = b"".join(b"\x00" + bytes(buf[y * stride:(y + 1) * stride]) for y in range(h))

    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)
    print("Wrote:", path, os.path.getsize(path))


FONT_5X7 = {
    " ": ["00000", "00000", "00000", "00000", "00000", "00000", "00000"],
    "0": ["01110", "10001", "10011", "10101", "11001", "10001", "01110"],
    "1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
    "2": ["01110", "10001", "00001", "00110", "01000", "10000", "11111"],
    "4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
    "5": ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
    "8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
    ".": ["00000", "00000", "00000", "00000", "00000", "01100", "01100"],
    "A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
    "B": ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
    "D": ["11110", "10001", "10001", "10001", "10001", "10001", "11110"],
    "E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
    "G": ["01110", "10001", "10000", "10111", "10001", "10001", "01110"],
    "H": ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
    "I": ["01110", "00100", "00100", "00100", "00100", "00100", "01110"],
    "L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
    "M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
    "N": ["10001", "11001", "10101", "10011", "10001", "10001", "10001"],
    "O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
    "P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
    "R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
    "S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
    "T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
    "U": ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
    "X": ["10001", "10001", "01010", "00100", "01010", "10001", "10001"],
    "Z": ["11111", "00001", "00010", "00100", "01000", "10000", "11111"],
}


def draw_text(buf: bytearray, w: int, h: int, x0: int, y0: int, text: str, scale: int,
              col: tuple[int, int, int, int]) -> None:
    cx = x0
    for ch in text.upper():
        glyph = FONT_5X7.get(ch, FONT_5X7[" "])
        for gy, row in enumerate(glyph):
            for gx, bit in enumerate(row):
                if bit == "1":
                    fill_rect(buf, w, h, cx + gx * scale, y0 + gy * scale,
                              cx + (gx + 1) * scale, y0 + (gy + 1) * scale, col)
        cx += 6 * scale


def make_bvg_stop_sign() -> None:
    s = 256
    buf = make_buf(s, s, (0, 0, 0, 0))
    for y in range(s):
        for x in range(s):
            d = math.hypot(x - 127.5, y - 127.5)
            if d <= 104:
                put_px(buf, s, s, x, y, (244, 198, 24, 255))
            elif d <= 116:
                put_px(buf, s, s, x, y, (14, 108, 52, 255))
            elif d <= 122:
                put_px(buf, s, s, x, y, (10, 74, 36, 255))
    draw_text(buf, s, s, 84, 68, "H", 18, (14, 108, 52, 255))
    write_png(os.path.join(OUT_DIR, "bvg_stop_sign.png"), s, s, buf)


def make_bvg_daisy_display() -> None:
    w, h = 512, 128
    buf = make_buf(w, h, (18, 22, 28, 255))
    fill_rect(buf, w, h, 0, 0, w, 6, (46, 52, 60, 255))
    fill_rect(buf, w, h, 0, h - 6, w, h, (46, 52, 60, 255))
    fill_rect(buf, w, h, 0, 0, 6, h, (46, 52, 60, 255))
    fill_rect(buf, w, h, w - 6, 0, w, h, (46, 52, 60, 255))
    fill_rect(buf, w, h, 12, 62, w - 12, 66, (38, 42, 48, 255))
    draw_text(buf, w, h, 20, 22, "U8  ALEXANDERPL   2 MIN", 3, (255, 212, 92, 255))
    draw_text(buf, w, h, 20, 78, "100 ZOO GARTEN    4 MIN", 3, (255, 178, 36, 255))
    for y in range(0, h, 3):
        fill_rect(buf, w, h, 6, y, w - 6, y + 1, (14, 16, 20, 255))
    write_png(os.path.join(OUT_DIR, "bvg_daisy_display.png"), w, h, buf)


def make_berlin_street_sign() -> None:
    w, h = 512, 128
    buf = make_buf(w, h, (242, 244, 238, 255))
    fill_rect(buf, w, h, 0, 0, w, 7, (28, 34, 38, 255))
    fill_rect(buf, w, h, 0, h - 7, w, h, (28, 34, 38, 255))
    fill_rect(buf, w, h, 0, 0, 7, h, (28, 34, 38, 255))
    fill_rect(buf, w, h, w - 7, 0, w, h, (28, 34, 38, 255))
    fill_rect(buf, w, h, 14, 14, 32, h - 14, (18, 128, 118, 255))
    draw_text(buf, w, h, 48, 38, "BERLINER STR.", 5, (22, 26, 30, 255))
    write_png(os.path.join(OUT_DIR, "berlin_street_sign.png"), w, h, buf)


def make_ampelmann_atlas() -> None:
    w, h = 256, 128
    buf = make_buf(w, h, (10, 12, 14, 255))

    def draw_fig(x_off: int, col: tuple[int, int, int, int], walk: bool) -> None:
        fill_rect(buf, w, h, x_off + 50, 16, x_off + 78, 24, col)
        fill_rect(buf, w, h, x_off + 42, 24, x_off + 86, 28, col)
        for y in range(28, 50):
            for x in range(52, 76):
                if (x - 64) ** 2 + (y - 38) ** 2 <= 100:
                    put_px(buf, w, h, x_off + x, y, col)
        fill_rect(buf, w, h, x_off + 53, 48, x_off + 75, 80, col)
        if not walk:
            fill_rect(buf, w, h, x_off + 24, 50, x_off + 104, 59, col)
            fill_rect(buf, w, h, x_off + 48, 78, x_off + 60, 110, col)
            fill_rect(buf, w, h, x_off + 68, 78, x_off + 80, 110, col)
        else:
            fill_rect(buf, w, h, x_off + 32, 52, x_off + 94, 62, col)
            for y in range(78, 112):
                dy = (y - 78) * 0.48
                fill_rect(buf, w, h, int(x_off + 56 - dy - 6), y, int(x_off + 56 - dy + 6), y + 1, col)
                fill_rect(buf, w, h, int(x_off + 72 + dy - 6), y, int(x_off + 72 + dy + 6), y + 1, col)

    draw_fig(0, (245, 42, 32, 255), False)
    draw_fig(128, (28, 240, 82, 255), True)
    write_png(os.path.join(OUT_DIR, "ampelmann_atlas.png"), w, h, buf)


if __name__ == "__main__":
    make_bvg_stop_sign()
    make_bvg_daisy_display()
    make_berlin_street_sign()
    make_ampelmann_atlas()
