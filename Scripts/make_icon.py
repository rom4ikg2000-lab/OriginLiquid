#!/usr/bin/env python3
"""
make_icon.py — generates the app icons as PNG files, with no external
dependencies (no Pillow, no ImageMagick).

The icon is drawn analytically with a one-pixel antialiased edge: graphite
background, warm glow, a glossy droplet with a specular highlight and a
secondary rim light — the same visual language as the project banner.

Usage: make_icon.py <output_dir>
"""

import math
import os
import struct
import sys
import zlib


# --------------------------------------------------------------------------
# Minimal PNG writer (RGBA8, no filtering)
# --------------------------------------------------------------------------

def _chunk(tag: bytes, data: bytes) -> bytes:
    return (struct.pack(">I", len(data)) + tag + data
            + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF))


def write_png(path: str, width: int, height: int, pixels: bytearray) -> None:
    raw = bytearray()
    stride = width * 4
    for y in range(height):
        raw.append(0)  # filter type 0
        raw += pixels[y * stride:(y + 1) * stride]

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(_chunk(b"IHDR", ihdr))
        f.write(_chunk(b"IDAT", zlib.compress(bytes(raw), 9)))
        f.write(_chunk(b"IEND", b""))


# --------------------------------------------------------------------------
# Colour helpers (straight sRGB, values 0..1)
# --------------------------------------------------------------------------

def lerp(a, b, t):
    return a + (b - a) * t


def mix(c1, c2, t):
    return (lerp(c1[0], c2[0], t), lerp(c1[1], c2[1], t), lerp(c1[2], c2[2], t))


def smoothstep(edge0, edge1, x):
    if edge0 == edge1:
        return 0.0 if x < edge0 else 1.0
    t = (x - edge0) / (edge1 - edge0)
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


# --------------------------------------------------------------------------
# Drawing
# --------------------------------------------------------------------------

BG_TOP = (0.075, 0.075, 0.082)
BG_BOTTOM = (0.027, 0.027, 0.031)
GLOW = (1.0, 0.58, 0.28)
DROP_HI = (1.0, 0.80, 0.62)
DROP_MID = (0.94, 0.48, 0.19)
DROP_LO = (0.47, 0.15, 0.06)
RIM = (0.78, 0.90, 1.0)


def render(size: int) -> bytearray:
    px = bytearray(size * size * 4)
    cx = size * 0.5
    # Droplet geometry, in pixels.
    dcx = size * 0.5
    dcy = size * 0.505
    dr = size * 0.268
    # Specular highlight ellipse.
    hcx = dcx - dr * 0.36
    hcy = dcy - dr * 0.46
    hrx = dr * 0.34
    hry = dr * 0.22
    # Contact shadow.
    scx = dcx + dr * 0.04
    scy = dcy + dr * 0.92
    srx = dr * 0.92
    sry = dr * 0.24
    # Warm glow behind the drop.
    gcx = size * 0.60
    gcy = size * 0.44
    gr = size * 0.62

    for y in range(size):
        for x in range(size):
            fx = x + 0.5
            fy = y + 0.5

            # Background gradient + glow.
            col = mix(BG_TOP, BG_BOTTOM, smoothstep(0.0, 1.0, fy / size))
            gd = math.hypot(fx - gcx, fy - gcy) / gr
            glow = max(0.0, 1.0 - gd) ** 2.2 * 0.30
            col = mix(col, GLOW, glow)

            # Contact shadow (darkens the background only).
            sd = math.hypot((fx - scx) / srx, (fy - scy) / sry)
            shadow = max(0.0, 1.0 - sd) ** 2.0 * 0.55
            col = mix(col, (0.0, 0.0, 0.0), shadow)

            # Droplet body with antialiased edge.
            d = math.hypot(fx - dcx, fy - dcy)
            cover = smoothstep(dr + 1.2, dr - 1.2, d)
            if cover > 0.0:
                t = min(1.0, d / dr)
                # Radial shading: bright at the top-left, deep orange at the rim.
                shade = 1.0 - t
                body = mix(DROP_LO, DROP_MID, smoothstep(0.0, 0.85, shade))
                body = mix(body, DROP_HI, smoothstep(0.55, 1.0, shade) * 0.85)
                # Light coming through the bottom edge.
                bottom = smoothstep(0.55, 1.0, t) * smoothstep(0.2, 1.0, (fy - dcy) / dr)
                body = mix(body, (1.0, 0.72, 0.45), bottom * 0.35)
                # Thin bright rim.
                rim = smoothstep(0.90, 0.99, t) * (1.0 - smoothstep(0.99, 1.0, t))
                body = mix(body, RIM, rim * 0.55)
                col = mix(col, body, cover)

            # Specular highlight (soft ellipse, upper left).
            hd = math.hypot((fx - hcx) / hrx, (fy - hcy) / hry)
            spec = max(0.0, 1.0 - hd) ** 1.7
            if spec > 0.0:
                col = mix(col, (1.0, 1.0, 1.0), spec * 0.92 * cover)

            # Secondary rim light along the lower right.
            ang = math.atan2(fy - dcy, fx - dcx)
            arc = smoothstep(0.15, 0.75, math.sin(ang)) * smoothstep(dr * 0.80, dr * 0.98, d)
            arc *= (1.0 - smoothstep(dr * 0.98, dr * 1.02, d))
            if arc > 0.0:
                col = mix(col, RIM, arc * 0.55)

            i = (y * size + x) * 4
            px[i + 0] = int(max(0.0, min(1.0, col[0])) * 255.0 + 0.5)
            px[i + 1] = int(max(0.0, min(1.0, col[1])) * 255.0 + 0.5)
            px[i + 2] = int(max(0.0, min(1.0, col[2])) * 255.0 + 0.5)
            px[i + 3] = 255

    return px


def main() -> int:
    if len(sys.argv) < 2:
        print("usage: make_icon.py <output_dir>", file=sys.stderr)
        return 2
    out = os.path.abspath(sys.argv[1])
    os.makedirs(out, exist_ok=True)

    # iPhone @2x / @3x for the 60pt slot, plus a 1024 master.
    targets = [
        ("AppIcon60x60@2x.png", 120),
        ("AppIcon60x60@3x.png", 180),
        ("AppIcon1024.png", 1024),
    ]
    for name, size in targets:
        path = os.path.join(out, name)
        write_png(path, size, size, render(size))
        print("wrote %s (%dx%d, %d bytes)" % (name, size, size, os.path.getsize(path)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
