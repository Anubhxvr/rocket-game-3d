#!/usr/bin/env python3
"""Offline baked art for Round 21 menu look R2 (no runtime dependencies).

Writes deterministic PNG files into assets/ui/:
  r21_starfield.png      1024x512  deep-space background with sparse stars
  r21_earth_limb.png      768x512  transparent lower-right Earth limb
  r21_builder_grid.png     32x32    white 4% grid lines on transparent
  r21_builder_halo.png    512x512  soft radial slate halo (baked, no shader)
  r21_rocket_hero.png     384x768  rim-lit 3/4 rocket fallback on transparent
"""
import math
import random
import struct
import zlib
from pathlib import Path


def write_png(path, width, height, rows):
    raw = bytearray()
    for row in rows:
        raw.append(0)
        raw.extend(row)
    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)
    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(bytes(raw), 9))
    png += chunk(b"IEND", b"")
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    Path(path).write_bytes(png)


def clamp(v):
    return 0 if v < 0 else (255 if v > 255 else int(v))


def blank(width, height, rgba=(0, 0, 0, 0)):
    row = bytes(rgba) * width
    return [bytearray(row) for _ in range(height)]


def put(buf, x, y, r, g, b, a):
    if 0 <= y < len(buf) and 0 <= x < len(buf[0]) // 4:
        i = x * 4
        row = buf[y]
        if a >= 255:
            row[i] = clamp(r); row[i + 1] = clamp(g); row[i + 2] = clamp(b); row[i + 3] = 255
        elif a > 0:
            oa = row[i + 3] / 255.0
            na = a / 255.0
            da = na + oa * (1 - na)
            if da > 0:
                row[i] = clamp((r * na + row[i] * oa * (1 - na)) / da)
                row[i + 1] = clamp((g * na + row[i + 1] * oa * (1 - na)) / da)
                row[i + 2] = clamp((b * na + row[i + 2] * oa * (1 - na)) / da)
                row[i + 3] = clamp(da * 255)


def blend_px(buf, x, y, r, g, b, a):
    if 0 <= y < len(buf) and 0 <= x < len(buf[0]) // 4:
        i = x * 4
        row = buf[y]
        oa = row[i + 3] / 255.0
        na = a / 255.0
        da = na + oa * (1 - na)
        if da > 0:
            row[i] = clamp((r * na + row[i] * oa * (1 - na)) / da)
            row[i + 1] = clamp((g * na + row[i + 1] * oa * (1 - na)) / da)
            row[i + 2] = clamp((b * na + row[i + 2] * oa * (1 - na)) / da)
            row[i + 3] = clamp(da * 255)


def gen_starfield(path, w=1024, h=512):
    buf = blank(w, h, (5, 7, 12, 255))
    for y in range(h):
        t = y / (h - 1)
        for x in range(w):
            u = x / (w - 1)
            # Deep blue-black base with a faint cold nebula sweep.
            band = math.exp(-((u * 0.85 + t * 0.35 - 0.55) ** 2) / 0.055)
            r = 5 + band * 7 + (1 - t) * 2
            g = 7 + band * 12 + (1 - t) * 3
            b = 12 + band * 24 + (1 - t) * 6
            i = x * 4
            buf[y][i] = clamp(r); buf[y][i + 1] = clamp(g); buf[y][i + 2] = clamp(b); buf[y][i + 3] = 255
    rng = random.Random(2100)
    for _ in range(620):
        x = rng.randrange(w); y = rng.randrange(h)
        mag = rng.random()
        radius = 0 if mag < 0.88 else (1 if mag < 0.98 else 2)
        base = 90 + int(mag * 150)
        for dy in range(-radius, radius + 1):
            for dx in range(-radius, radius + 1):
                d = math.hypot(dx, dy)
                if d <= radius + 0.4:
                    a = int(base * max(0.0, 1.0 - d / (radius + 0.7)))
                    blend_px(buf, (x + dx) % w, (y + dy) % h, 215, 228, 248, a)
    write_png(path, w, h, buf)


def gen_earth_limb(path, w=768, h=512):
    buf = blank(w, h)
    # Large sphere whose centre is below-right of the canvas; only its upper-left limb shows.
    cx, cy, rad = w * 0.86, h * 1.18, w * 0.85
    for y in range(h):
        for x in range(w):
            dx = x - cx; dy = y - cy
            d = math.hypot(dx, dy)
            if d > rad + 26:
                continue
            # Atmospheric halo outside the surface.
            if d >= rad:
                halo = max(0.0, 1.0 - (d - rad) / 26.0)
                a = int(92 * halo * halo)
                blend_px(buf, x, y, 90, 170, 225, a)
                continue
            depth = rad - d
            edge = min(1.0, depth / 42.0)
            # Night side fades to nearly black; rim catches cold cyan daylight.
            rim = max(0.0, 1.0 - depth / 90.0)
            swirl = 0.5 + 0.5 * math.sin(x * 0.021 + math.sin(y * 0.017) * 1.8)
            r = 8 + edge * 10 + rim * 20 + swirl * 5 * edge
            g = 18 + edge * 24 + rim * 58 + swirl * 10 * edge
            b = 30 + edge * 36 + rim * 96 + swirl * 14 * edge
            a = int(min(1.0, depth / 30.0) * (120 + rim * 100))
            blend_px(buf, x, y, r, g, b, a)
    write_png(path, w, h, buf)


def gen_grid(path, size=32):
    buf = blank(size, size)
    alpha = round(255 * 0.04)  # 4% white lines.
    for i in range(size):
        blend_px(buf, i, 0, 255, 255, 255, alpha)
        if i != 0:
            blend_px(buf, 0, i, 255, 255, 255, alpha)
    write_png(path, size, size, buf)


def gen_halo(path, size=512):
    buf = blank(size, size)
    c = (size - 1) * 0.5
    for y in range(size):
        for x in range(size):
            d = math.hypot(x - c, y - c) / c
            if d >= 1.0:
                continue
            fall = (1.0 - d) ** 2.4
            a = int(118 * fall)
            blend_px(buf, x, y, 48, 86, 122, a)
    write_png(path, size, size, buf)


def gen_rocket(path, w=384, h=768):
    buf = blank(w, h)
    cx = w * 0.5
    # Rocket centered, slight 3/4 shading: warm light from upper-left, cyan rim right.
    top, bottom = 48, h - 34
    body_w = 96
    nose_h = 150
    # Nose cone.
    for y in range(top, top + nose_h):
        t = (y - top) / nose_h
        half = max(2, body_w * 0.5 * (t ** 0.72))
        for x in range(int(cx - half), int(cx + half) + 1):
            u = (x - cx) / max(1, half)
            shade = 0.42 + 0.40 * (1 - u * u) - 0.22 * u
            r = 208 * shade + 38 * shade
            g = 214 * shade + 26 * shade
            b = 222 * shade + 20 * shade
            rim = max(0.0, u - 0.68) / 0.32
            r += rim * 20; g += rim * 80; b += rim * 140
            blend_px(buf, x, y, r, g, b, 255)
    # Booster + ship cylinder with panel bands.
    for y in range(top + nose_h, bottom):
        half = body_w * 0.5
        if y > bottom - 70:
            t = (y - (bottom - 70)) / 70.0
            half = body_w * 0.5 * (1.0 - 0.22 * t)
        for x in range(int(cx - half), int(cx + half) + 1):
            u = (x - cx) / max(1, half)
            shade = 0.40 + 0.42 * (1 - u * u) - 0.20 * u
            # Cool off-white hull, not plain grey.
            r = 220 * shade; g = 224 * shade; b = 230 * shade
            rim = max(0.0, u - 0.64) / 0.36
            r += rim * 12; g += rim * 68; b += rim * 132
            # Warm left edge.
            left = max(0.0, -u - 0.55) / 0.45
            r += left * 70; g += left * 28; b -= left * 18
            # Stage band and stripes.
            rel = y - (top + nose_h)
            if rel in (0, 1, 2, 150, 151, 152, 360, 361):
                r *= 0.35; g *= 0.4; b *= 0.48
            if 110 <= rel <= 132 or 310 <= rel <= 326:
                r = 210 * 0.8; g = 108 * 0.8; b = 34 * 0.8
            blend_px(buf, x, y, r, g, b, 255)
    # Two amber fins near base.
    for side in (-1, 1):
        for y in range(bottom - 120, bottom - 10):
            t = (y - (bottom - 120)) / 110.0
            inner = cx + side * body_w * 0.48
            outer = cx + side * (body_w * 0.48 + 12 + 34 * t)
            x0, x1 = sorted((int(inner), int(outer)))
            for x in range(x0, x1 + 1):
                blend_px(buf, x, y, 198, 104, 32, 240)
    # Engine bells.
    for off in (-18, 18):
        for y in range(bottom, bottom + 30):
            t = (y - bottom) / 30.0
            half = 10 + 8 * t
            for x in range(int(cx + off - half), int(cx + off + half) + 1):
                u = (x - (cx + off)) / max(1, half)
                shade = 0.55 - 0.25 * abs(u)
                blend_px(buf, x, y, 80 * shade + 40, 90 * shade + 30, 100 * shade + 25, 255)
    write_png(path, w, h, buf)


def main():
    out = Path(__file__).resolve().parent.parent / "assets" / "ui"
    gen_starfield(out / "r21_starfield.png")
    gen_earth_limb(out / "r21_earth_limb.png")
    gen_grid(out / "r21_builder_grid.png")
    gen_halo(out / "r21_builder_halo.png")
    gen_rocket(out / "r21_rocket_hero.png")
    print("wrote R21 baked art to", out)


if __name__ == "__main__":
    main()
