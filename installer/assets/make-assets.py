#!/usr/bin/env python3
"""
Generate installer branding assets with zero image-library dependencies.

Writes:
  amber.ico       multi-size icon (16/32/48/64/128/256) in amber tones
  header.bmp      150x57  24-bit BMP  MUI header strip
  welcome.bmp     164x314 24-bit BMP  MUI welcome/finish sidebar

Everything is emitted as uncompressed BGRA/BGR so no PIL, no ImageMagick.
The artwork is a rounded amber disc with a coverflow-style reflected card,
matching the Amber palette used by the panels.
"""

import math
import struct
from pathlib import Path

HERE = Path(__file__).resolve().parent

# Amber palette, kept in sync with amber/amber-lib.js
BG_DARK = (0x14, 0x10, 0x0C)
AMBER = (0xFF, 0xB0, 0x3A)
AMBER_DEEP = (0xC8, 0x7A, 0x14)
AMBER_LIGHT = (0xFF, 0xD9, 0x8C)
CARD_DARK = (0x2A, 0x20, 0x16)


def lerp(a, b, t):
    return tuple(round(x + (y - x) * t) for x, y in zip(a, b))


def render_icon(size):
    """Return a size*size list of (r,g,b,a) — amber disc + album card glyph."""
    px = [(0, 0, 0, 0)] * (size * size)
    buf = list(px)
    c = (size - 1) / 2.0
    r_outer = size * 0.48
    r_inner = size * 0.30

    for y in range(size):
        for x in range(size):
            dx, dy = x - c, y - c
            dist = math.hypot(dx, dy)

            if dist > r_outer:
                continue

            # Radial amber gradient for the disc.
            t = min(1.0, dist / r_outer)
            col = lerp(AMBER_LIGHT, AMBER_DEEP, t ** 0.85)

            # Antialias the rim.
            alpha = 255
            edge = r_outer - dist
            if edge < 1.2:
                alpha = int(255 * max(0.0, edge / 1.2))

            # Inner "album card": a rotated square hole showing dark bg,
            # evoking the coverflow card at centre stage.
            card = size * 0.20
            rx = dx * 0.9239 + dy * 0.3827   # rotate ~22.5deg
            ry = -dx * 0.3827 + dy * 0.9239
            if abs(rx) < card and abs(ry) < card:
                inset = min(card - abs(rx), card - abs(ry))
                k = min(1.0, inset / max(1.0, size * 0.03))
                col = lerp(col, CARD_DARK, k)
                # Small amber dot = "now playing".
                if dist < size * 0.055:
                    col = AMBER

            buf[y * size + x] = (col[0], col[1], col[2], alpha)

    return buf


def ico_dir_entry(w, h, offset, length):
    bw = 0 if w >= 256 else w
    bh = 0 if h >= 256 else h
    return struct.pack("<BBBBHHII", bw, bh, 0, 0, 1, 32, length, offset)


def build_ico(path, sizes=(16, 32, 48, 64, 128, 256)):
    images = []
    for s in sizes:
        rgba = render_icon(s)
        # BITMAPINFOHEADER for an ICO: height doubled (colour + mask), 32bpp.
        header = struct.pack("<IiiHHIIiiII", 40, s, s * 2, 1, 32, 0, 0, 0, 0, 0, 0)
        rows = []
        for y in range(s - 1, -1, -1):           # bottom-up
            row = bytearray()
            for x in range(s):
                r, g, b, a = rgba[y * s + x]
                row += bytes((b, g, r, a))       # BGRA
            rows.append(bytes(row))
        colour = b"".join(rows)
        # 1-bpp AND mask, all zero, rows padded to 4 bytes.
        mask_row = ((s + 31) // 32) * 4
        mask = bytes(mask_row * s)
        images.append(header + colour + mask)

    n = len(images)
    offset = 6 + 16 * n
    out = bytearray(struct.pack("<HHH", 0, 1, n))
    for s, img in zip(sizes, images):
        out += ico_dir_entry(s, s, offset, len(img))
        offset += len(img)
    for img in images:
        out += img
    path.write_bytes(bytes(out))
    return len(out)


def build_bmp(path, w, h, shader):
    """24-bit uncompressed BMP. shader(x, y) -> (r, g, b)."""
    row_pad = (-(w * 3)) % 4
    pixel_bytes = (w * 3 + row_pad) * h
    file_size = 14 + 40 + pixel_bytes

    out = bytearray()
    out += b"BM" + struct.pack("<IHHI", file_size, 0, 0, 54)
    out += struct.pack("<IiiHHIIiiII", 40, w, h, 1, 24, 0, pixel_bytes,
                       2835, 2835, 0, 0)
    for y in range(h - 1, -1, -1):               # bottom-up
        row = bytearray()
        for x in range(w):
            r, g, b = shader(x, y)
            row += bytes((b, g, r))
        row += bytes(row_pad)
        out += row
    path.write_bytes(bytes(out))
    return len(out)


def header_shader(w, h):
    def sh(x, y):
        # Dark base with an amber sweep from the right, plus a subtle disc.
        t = x / (w - 1)
        base = lerp(BG_DARK, (0x24, 0x1A, 0x10), t)
        cx, cy, rr = w * 0.86, h * 0.5, h * 0.34
        d = math.hypot(x - cx, y - cy)
        if d < rr:
            k = 1.0 - (d / rr) ** 1.6
            base = lerp(base, AMBER, k * 0.92)
            if d < rr * 0.34:
                base = lerp(base, CARD_DARK, 0.75)
        # Thin amber underline along the bottom edge.
        if y <= 1:
            base = lerp(base, AMBER_DEEP, 0.8)
        return base
    return sh


def welcome_shader(w, h):
    def sh(x, y):
        # Vertical gradient, amber glow low-right, faint coverflow cards.
        v = y / (h - 1)
        base = lerp((0x0E, 0x0B, 0x08), (0x22, 0x18, 0x0E), v)
        gx, gy, gr = w * 0.62, h * 0.30, h * 0.40
        d = math.hypot((x - gx) * 1.25, y - gy)
        if d < gr:
            base = lerp(base, AMBER_DEEP, (1.0 - d / gr) ** 2 * 0.85)
        # Three stacked cards near the middle.
        for i, (ox, sz, al) in enumerate(((-26, 20, 0.35), (0, 30, 1.0), (26, 20, 0.35))):
            cx, cy = w * 0.5 + ox, h * 0.52
            if abs(x - cx) < sz and abs(y - cy) < sz:
                edge = min(sz - abs(x - cx), sz - abs(y - cy))
                k = min(1.0, edge / 2.0) * al
                fill = AMBER if i == 1 else AMBER_DEEP
                base = lerp(base, lerp(CARD_DARK, fill, 0.55), k)
        return base
    return sh


def main():
    ico = HERE / "amber.ico"
    hdr = HERE / "header.bmp"
    wel = HERE / "welcome.bmp"

    n_ico = build_ico(ico)
    n_hdr = build_bmp(hdr, 150, 57, header_shader(150, 57))
    n_wel = build_bmp(wel, 164, 314, welcome_shader(164, 314))

    print(f"amber.ico    {n_ico:>8,} bytes  (16/32/48/64/128/256, 32bpp)")
    print(f"header.bmp   {n_hdr:>8,} bytes  (150x57, 24bpp)")
    print(f"welcome.bmp  {n_wel:>8,} bytes  (164x314, 24bpp)")


if __name__ == "__main__":
    main()
