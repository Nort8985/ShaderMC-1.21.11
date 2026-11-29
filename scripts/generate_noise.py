#!/usr/bin/env python3
"""
Deterministically generates a 256x256 seamless tileable RGB8 noise texture
(`shaders/textures/noise.png`) for PrismaLux 1.21.11:
  - R channel: Seamless multi-octave Perlin-Worley FBM (volumetric clouds & mist)
  - G channel: Seamless cellular Worley caustics pattern (water caustics & foam)
  - B channel: High-frequency decorrelated blue-like dither/hash (soft shadows, SSAO, godrays)

Uses only the Python standard library (math, struct, zlib).
"""

import math
import os
import struct
import zlib

SIZE = 256


def hash2i(ix: int, iy: int, seed: int) -> float:
    n = (ix * 374761393 + iy * 668265263 + seed * 1442695041) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    n = (n ^ (n >> 16)) & 0xFFFFFFFF
    return n / 4294967295.0


def fade(t: float) -> float:
    return t * t * t * (t * (t * 6.0 - 15.0) + 10.0)


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def tileable_value_noise(u: float, v: float, period: int, seed: int) -> float:
    x = u * period
    y = v * period
    ix = int(math.floor(x))
    iy = int(math.floor(y))
    fx = fade(x - ix)
    fy = fade(y - iy)

    x0 = ix % period
    x1 = (ix + 1) % period
    y0 = iy % period
    y1 = (iy + 1) % period

    n00 = hash2i(x0, y0, seed)
    n10 = hash2i(x1, y0, seed)
    n01 = hash2i(x0, y1, seed)
    n11 = hash2i(x1, y1, seed)

    return lerp(lerp(n00, n10, fx), lerp(n01, n11, fx), fy)


def tileable_fbm(u: float, v: float, base_period: int, octaves: int, seed: int) -> float:
    total = 0.0
    amp = 0.5
    norm = 0.0
    period = base_period
    for i in range(octaves):
        total += amp * tileable_value_noise(u, v, period, seed + i * 31)
        norm += amp
        amp *= 0.5
        period *= 2
    return total / norm


def tileable_worley(u: float, v: float, cells: int, seed: int) -> float:
    x = u * cells
    y = v * cells
    ix = int(math.floor(x))
    iy = int(math.floor(y))
    min_d2 = 9.0

    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            cx = (ix + dx) % cells
            cy = (iy + dy) % cells
            px = ix + dx + hash2i(cx, cy, seed)
            py = iy + dy + hash2i(cx, cy, seed + 97)
            ddx = px - x
            ddy = py - y
            d2 = ddx * ddx + ddy * ddy
            if d2 < min_d2:
                min_d2 = d2

    return min(1.0, math.sqrt(min_d2))


def write_png_rgb(path: str, width: int, height: int, rgb_bytes: bytes) -> None:
    def chunk(tag: bytes, data: bytes) -> bytes:
        return (
            struct.pack(">I", len(data))
            + tag
            + data
            + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
        )

    raw_rows = bytearray()
    stride = width * 3
    for y in range(height):
        raw_rows.append(0)  # Filter type 0 (None)
        raw_rows.extend(rgb_bytes[y * stride : (y + 1) * stride])

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    compressed = zlib.compress(bytes(raw_rows), level=9)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", compressed) + chunk(b"IEND", b"")

    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(png)


def main() -> None:
    buf = bytearray(SIZE * SIZE * 3)
    idx = 0
    for y in range(SIZE):
        v = (y + 0.5) / SIZE
        for x in range(SIZE):
            u = (x + 0.5) / SIZE

            # R: Perlin-Worley style cloud FBM
            fbm = tileable_fbm(u, v, base_period=6, octaves=5, seed=101)
            w1 = 1.0 - tileable_worley(u, v, cells=8, seed=211)
            w2 = 1.0 - tileable_worley(u, v, cells=16, seed=307)
            worley_fbm = 0.65 * w1 + 0.35 * w2
            r_val = max(0.0, min(1.0, 0.62 * fbm + 0.38 * worley_fbm))

            # G: Crisp Worley caustics + secondary harmonic
            c1 = tileable_worley(u, v, cells=10, seed=409)
            c2 = tileable_worley(u, v, cells=20, seed=521)
            g_val = max(0.0, min(1.0, 0.60 * (c1 * c1) + 0.40 * (c2 * c2) * 1.25))

            # B: Decorrelated R2 quasirandom + hash blue-like spatial sequence
            r2 = (0.5 + x * 0.7548776662466927 + y * 0.5698402909980532) % 1.0
            fine_hash = hash2i(x, y, 733)
            b_val = (r2 * 0.75 + fine_hash * 0.25) % 1.0

            buf[idx] = int(round(r_val * 255.0))
            buf[idx + 1] = int(round(g_val * 255.0))
            buf[idx + 2] = int(round(b_val * 255.0))
            idx += 3

    out_path = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "shaders", "textures", "noise.png")
    write_png_rgb(out_path, SIZE, SIZE, bytes(buf))
    print(f"Generated {out_path} ({os.path.getsize(out_path)} bytes)")


if __name__ == "__main__":
    main()
