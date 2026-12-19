#!/usr/bin/env python3
"""Offline baked art for Round 22 menu look R3 (pure Python, deterministic).

Writes two opaque PNG files into assets/ui/:
  r22_dawn_pad.png        1024x640  pre-dawn pad with rocket at 55% content height
  r22_orbital_sunrise.png 1536x864  orbital sunrise over the Earth limb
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
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(bytes(raw), 9))
    png += chunk(b"IEND", b"")
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    Path(path).write_bytes(png)


def clamp(v):
    return 0 if v < 0 else (255 if v > 255 else int(v))


def blank(width, height, rgb=(5, 7, 12)):
    row = bytes(rgb) * width
    return [bytearray(row) for _ in range(height)]


def put(buf, x, y, r, g, b, a=1.0):
    if not (0 <= y < len(buf)):
        return
    row = buf[y]
    w = len(row) // 3
    if not (0 <= x < w):
        return
    i = x * 3
    if a >= 0.999:
        row[i] = clamp(r)
        row[i + 1] = clamp(g)
        row[i + 2] = clamp(b)
    elif a > 0.0:
        row[i] = clamp(row[i] * (1.0 - a) + r * a)
        row[i + 1] = clamp(row[i + 1] * (1.0 - a) + g * a)
        row[i + 2] = clamp(row[i + 2] * (1.0 - a) + b * a)


def add(buf, x, y, r, g, b, a):
    if not (0 <= y < len(buf)):
        return
    row = buf[y]
    w = len(row) // 3
    if not (0 <= x < w):
        return
    i = x * 3
    row[i] = clamp(row[i] + r * a)
    row[i + 1] = clamp(row[i + 1] + g * a)
    row[i + 2] = clamp(row[i + 2] + b * a)


def lerp(a, b, t):
    return a + (b - a) * t


def line(buf, x0, y0, x1, y1, r, g, b, a=1.0, thick=1):
    dx = x1 - x0
    dy = y1 - y0
    steps = max(1, int(max(abs(dx), abs(dy))))
    for i in range(steps + 1):
        t = i / steps
        x = x0 + dx * t
        y = y0 + dy * t
        for oy in range(-(thick // 2), thick // 2 + 1):
            for ox in range(-(thick // 2), thick // 2 + 1):
                put(buf, int(round(x)) + ox, int(round(y)) + oy, r, g, b, a)


def rect(buf, x0, y0, x1, y1, r, g, b, a=1.0):
    for y in range(max(0, int(y0)), min(len(buf), int(y1))):
        for x in range(max(0, int(x0)), min(len(buf[0]) // 3, int(x1))):
            put(buf, x, y, r, g, b, a)


def add_glow(buf, cx, cy, radius, r, g, b, power=2.0):
    x0 = max(0, int(cx - radius))
    x1 = min(len(buf[0]) // 3 - 1, int(cx + radius))
    y0 = max(0, int(cy - radius))
    y1 = min(len(buf) - 1, int(cy + radius))
    inv = 1.0 / radius
    for y in range(y0, y1 + 1):
        dy = (y - cy) * inv
        for x in range(x0, x1 + 1):
            dx = (x - cx) * inv
            d = math.hypot(dx, dy)
            if d < 1.0:
                f = (1.0 - d) ** power
                add(buf, x, y, r, g, b, f)


def gen_dawn_pad(path, w=1024, h=640):
    buf = blank(w, h)
    horizon = 520
    sun_x, sun_y = 700.0, horizon - 18.0
    rng = random.Random(2201)
    stars = [(rng.randrange(w), rng.randrange(0, horizon - 50), rng.random()) for _ in range(240)]
    for y in range(h):
        t = y / (h - 1)
        for x in range(w):
            if y < horizon:
                sky_t = y / horizon
                r = lerp(4, 15, sky_t)
                g = lerp(7, 20, sky_t)
                b = lerp(13, 34, sky_t)
                # Cold high haze plus a low warm band around the coming sun.
                dx = (x - sun_x) / (w * 0.52)
                dy = (horizon - y) / 150.0
                warm = math.exp(-(dx * dx * 1.6 + dy * dy * 2.2))
                r += warm * 150
                g += warm * 80
                b += warm * 28
                haze = math.exp(-((horizon - y) / 55.0) ** 2)
                r += haze * 22
                g += haze * 22
                b += haze * 28
                put(buf, x, y, r, g, b)
            else:
                ground_t = (y - horizon) / (h - horizon)
                r = lerp(9, 4, ground_t)
                g = lerp(14, 6, ground_t)
                b = lerp(23, 11, ground_t)
                dx = (x - sun_x) / (w * 0.26)
                refl = math.exp(-dx * dx) * max(0.0, 1.0 - ground_t * 1.25)
                r += refl * 74
                g += refl * 38
                b += refl * 14
                put(buf, x, y, r, g, b)
    for (sx, sy, mag) in stars:
        a = 0.25 + mag * 0.60
        c = 170 + int(mag * 70)
        put(buf, sx, sy, c, c + 8, 235, a)
        if mag > 0.94:
            put(buf, sx + 1, sy, c, c + 8, 235, a * 0.6)
            put(buf, sx, sy + 1, c, c + 8, 235, a * 0.6)
    # Distant ridge line at the horizon.
    for x in range(w):
        ridge = horizon - 8 - 10 * math.sin(x * 0.006 + 0.4) - 5 * math.sin(x * 0.017)
        for y in range(int(ridge), horizon):
            put(buf, x, y, 8, 12, 20, 0.88)
    # Sun disc half risen behind the horizon.
    add_glow(buf, sun_x, sun_y, 180, 255, 150, 55, 2.2)
    for y in range(int(sun_y - 26), horizon):
        for x in range(int(sun_x - 26), int(sun_x + 27)):
            if math.hypot(x - sun_x, y - sun_y) <= 25:
                put(buf, x, y, 255, 215, 155, 0.95)
    # Launch tower left of the rocket.
    tower_x = 430
    for y in range(132, horizon):
        rect(buf, tower_x, y, tower_x + 5, y + 1, 36, 47, 64, 1.0)
        rect(buf, tower_x + 28, y, tower_x + 33, y + 1, 29, 39, 54, 1.0)
        if (y - 132) % 34 == 0:
            rect(buf, tower_x, y, tower_x + 33, y + 3, 42, 54, 72, 1.0)
    for k in range(12):
        yy = 132 + k * 32
        line(buf, tower_x + 5, yy + 2, tower_x + 28, yy + 32, 38, 50, 68, 0.8, 2)
    # Tower service arm toward the rocket.
    rect(buf, tower_x + 33, 236, 584, 243, 48, 59, 78, 1.0)
    rect(buf, tower_x + 33, 244, 560, 250, 30, 40, 56, 1.0)
    rect(buf, tower_x + 6, 104, tower_x + 9, 134, 58, 70, 88, 1.0)
    # Pad deck and legs.
    rect(buf, 338, 520, 806, 532, 30, 42, 62, 1.0)
    rect(buf, 338, 532, 806, 540, 16, 24, 37, 1.0)
    rect(buf, 366, 540, 778, 552, 11, 17, 27, 1.0)
    for lx in (380, 500, 620, 740):
        rect(buf, lx, 552, lx + 10, h, 8, 13, 21, 1.0)
    # Amber deck edge lights.
    for lx in range(352, 800, 32):
        rect(buf, lx, 522, lx + 6, 525, 255, 176, 58, 0.9)
        add_glow(buf, lx + 3, 523, 18, 255, 150, 45, 2.0)
    # Rocket: 352 px tall on a 640 canvas = 55% of content height.
    cx = 618.0
    top = 168
    bottom = 520
    nose_h = 82
    half = 25.0
    for y in range(top, bottom):
        if y < top + nose_h:
            tt = (y - top) / nose_h
            hw = max(1.0, half * (tt ** 0.74))
        elif y > bottom - 62:
            tt = (y - (bottom - 62)) / 62.0
            hw = half * (1.0 - 0.20 * tt)
        else:
            hw = half
        for x in range(int(cx - hw - 1), int(cx + hw + 2)):
            u = (x - cx) / max(1.0, hw)
            if abs(u) > 1.0:
                continue
            shade = 0.46 + 0.40 * (1.0 - u * u) - 0.22 * u
            r = 212 * shade
            g = 219 * shade
            b = 233 * shade
            rim = max(0.0, u - 0.62) / 0.38
            r += rim * 24
            g += rim * 76
            b += rim * 140
            warm = max(0.0, -u - 0.52) / 0.48
            r += warm * 68
            g += warm * 26
            b -= warm * 8
            rel = y - (top + nose_h)
            if rel in (0, 1, 2, 168, 169, 170):
                r *= 0.38
                g *= 0.42
                b *= 0.50
            if 94 <= rel <= 112:
                r = 226
                g = 122
                b = 38
            put(buf, x, y, r, g, b)
    # Amber fins and a dark engine section.
    for side in (-1, 1):
        for y in range(bottom - 98, bottom - 8):
            tt = (y - (bottom - 98)) / 90.0
            inner = cx + side * (half - 1.0)
            outer = cx + side * (half + 4.0 + 20.0 * tt)
            x0, x1 = sorted((int(inner), int(outer)))
            rect(buf, x0, y, x1 + 1, y + 1, 218, 116, 36, 0.96)
    for off in (-12.0, 12.0):
        for y in range(bottom, bottom + 26):
            tt = (y - bottom) / 26.0
            hw2 = 6.0 + 6.0 * tt
            for x in range(int(cx + off - hw2), int(cx + off + hw2) + 1):
                u = (x - (cx + off)) / max(1.0, hw2)
                sh = 0.56 - 0.24 * abs(u)
                put(buf, x, y, 92 * sh + 26, 100 * sh + 24, 112 * sh + 22)
    # Floodlight pools on the pad deck.
    add_glow(buf, 386, 512, 70, 255, 170, 72, 2.4)
    add_glow(buf, 760, 512, 70, 255, 170, 72, 2.4)
    add_glow(buf, cx, bottom + 22, 90, 255, 142, 42, 2.6)
    # Subtle vignette on the outer edges.
    for y in range(h):
        for x in range(w):
            ex = abs(x / (w - 1) - 0.5) * 2.0
            ey = abs(y / (h - 1) - 0.5) * 2.0
            v = max(0.0, ex * ex * 0.55 + ey * ey * 0.35 - 0.62)
            if v > 0.0:
                put(buf, x, y, 2, 4, 8, min(0.55, v * 0.9))
    write_png(path, w, h, buf)


def gen_orbital_sunrise(path, w=1536, h=864):
    buf = blank(w, h)
    rng = random.Random(2212)
    stars = [(rng.randrange(w), rng.randrange(0, int(h * 0.62)), rng.random()) for _ in range(420)]
    cx, cy, rad = 780.0, 2210.0, 1550.0
    sun_x, sun_y = 1110.0, 606.0
    for y in range(h):
        for x in range(w):
            # Deep space base, slightly warmer toward the sunrise side.
            r, g, b = 5.0, 8.0, 15.0
            dxs = (x - sun_x) / (w * 0.5)
            dys = (y - sun_y) / (h * 0.42)
            amb = math.exp(-(dxs * dxs * 1.5 + dys * dys * 1.9))
            r += amb * 16
            g += amb * 13
            b += amb * 14
            put(buf, x, y, r, g, b)
    for (sx, sy, mag) in stars:
        a = 0.22 + mag * 0.68
        c = 180 + int(mag * 60)
        put(buf, sx, sy, c, c + 6, 238, a)
        if mag > 0.95:
            put(buf, sx + 1, sy, c, c + 6, 238, a * 0.55)
            put(buf, sx, sy + 1, c, c + 6, 238, a * 0.55)
    # Earth limb and atmosphere.
    for y in range(h):
        for x in range(w):
            dx = x - cx
            dy = y - cy
            d = math.hypot(dx, dy)
            if d > rad + 150:
                continue
            warm_x = math.exp(-((x - sun_x) / 330.0) ** 2)
            if d >= rad:
                halo = max(0.0, 1.0 - (d - rad) / 150.0)
                a = halo * halo * (0.18 + warm_x * 0.34)
                rr = lerp(70, 255, warm_x)
                gg = lerp(150, 150, warm_x)
                bb = lerp(230, 62, warm_x)
                add(buf, x, y, rr, gg, bb, a)
                continue
            depth = rad - d
            edge = min(1.0, depth / 90.0)
            rim = math.exp(-depth / 46.0)
            swirl = 0.5 + 0.5 * math.sin(x * 0.010 + math.sin(y * 0.012) * 2.1)
            cloud = 0.5 + 0.5 * math.sin(x * 0.031 + y * 0.019 + swirl * 2.4)
            r = 5 + edge * 6 + swirl * 4 * edge
            g = 10 + edge * 12 + swirl * 8 * edge
            b = 19 + edge * 22 + swirl * 14 * edge
            if depth < 24:
                r += rim * (26 + warm_x * 220)
                g += rim * (62 + warm_x * 110)
                b += rim * (100 + warm_x * 20)
            elif cloud > 0.78:
                r += (cloud - 0.78) * 30
                g += (cloud - 0.78) * 36
                b += (cloud - 0.78) * 42
            put(buf, x, y, r, g, b, 0.94)
    # Sun disc at the limb and a soft wide glow.
    add_glow(buf, sun_x, sun_y, 330, 255, 156, 70, 2.0)
    add_glow(buf, sun_x, sun_y, 90, 255, 210, 130, 2.2)
    for y in range(int(sun_y - 34), int(sun_y + 35)):
        for x in range(int(sun_x - 34), int(sun_x + 35)):
            if math.hypot(x - sun_x, y - sun_y) <= 30:
                put(buf, x, y, 255, 234, 194, 0.96)
    # A thin station orbit arc high above the planet.
    pts = []
    for i in range(121):
        t = i / 120.0
        px = w * 0.08 + t * w * 0.84
        py = 300.0 - 110.0 * math.sin(t * math.pi) + 75.0 * t
        pts.append((px, py))
    for i in range(len(pts) - 1):
        line(buf, pts[i][0], pts[i][1], pts[i + 1][0], pts[i + 1][1], 120, 180, 220, 0.22, 1)
    # Foreground edge vignette.
    for y in range(h):
        for x in range(w):
            ex = abs(x / (w - 1) - 0.5) * 2.0
            ey = abs(y / (h - 1) - 0.5) * 2.0
            v = max(0.0, ex * ex * 0.50 + ey * ey * 0.35 - 0.66)
            if v > 0.0:
                put(buf, x, y, 2, 4, 8, min(0.50, v * 0.85))
    write_png(path, w, h, buf)


def main():
    out = Path(__file__).resolve().parent.parent / "assets" / "ui"
    gen_dawn_pad(out / "r22_dawn_pad.png")
    gen_orbital_sunrise(out / "r22_orbital_sunrise.png")
    print("wrote R22 baked art to", out)


if __name__ == "__main__":
    main()
