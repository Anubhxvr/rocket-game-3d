#!/usr/bin/env python3
"""Offline review renders for Round 11 UI feel pass.

No display, browser, GPU or Metal device is available in this VM. These PNGs
are software mock-ups built from the real baked backdrop plate, the real part
thumbnails and the Round 11 layout/motion/copy tokens. They are NOT Godot screen
captures; each is stamped "OFFLINE RENDER - NO GPU CAPTURE".

Run: python3 tools/render_round11_screenshots.py
"""
import math
import os
import struct
import sys
import zlib
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import render_round6_screenshots as r6  # noqa: E402
import render_round7_screenshots as r7  # noqa: E402
import render_ui_backdrop as bg  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "docs", "screenshots", "round11")
# The shared 5x7 bitmap font lacks "?"; add it so Help buttons read clearly.
r6._FONT["?"] = ["01110", "10001", "00001", "00010", "00100", "00000", "00100"]
PARTS_DIR = os.path.join(ROOT, "assets", "ui", "parts")

VOID = r7.VOID
PANEL = r7.PANEL
RAISED = r7.RAISED
HAIRLINE = r7.HAIRLINE
IVORY = r7.IVORY
SAND = r7.SAND
MUTED = r7.MUTED
SOLAR = r7.SOLAR
PHOSPHOR = r7.PHOSPHOR
SKY = r7.SKY
ALERT = r7.ALERT

_PLATE_CACHE = {}


def resize_bilinear(img, w, h):
    ih, iw = img.shape[:2]
    ys = np.linspace(0, ih - 1, h, dtype=np.float32)
    xs = np.linspace(0, iw - 1, w, dtype=np.float32)
    y0 = np.floor(ys).astype(np.int32)
    x0 = np.floor(xs).astype(np.int32)
    y1 = np.minimum(y0 + 1, ih - 1)
    x1 = np.minimum(x0 + 1, iw - 1)
    fy = (ys - y0)[:, None, None]
    fx = (xs - x0)[None, :, None]
    a = img[y0][:, x0] * (1 - fx) + img[y0][:, x1] * fx
    b = img[y1][:, x0] * (1 - fx) + img[y1][:, x1] * fx
    return (a * (1 - fy) + b * fy).astype(np.float32)


def plate_1280():
    if "p" not in _PLATE_CACHE:
        raw = bg.render_backdrop(1440, 810, False)
        _PLATE_CACHE["p"] = resize_bilinear(raw, 1280, 720)
    return _PLATE_CACHE["p"].copy()


def read_png_rgba(path):
    data = open(path, "rb").read()
    assert data[:8] == b"\x89PNG\r\n\x1a\n"
    pos = 8
    idat = b""
    w = h = 0
    color_type = 6
    while pos < len(data):
        ln = struct.unpack(">I", data[pos:pos + 4])[0]
        tag = data[pos + 4:pos + 8]
        chunk = data[pos + 8:pos + 8 + ln]
        pos += 12 + ln
        if tag == b"IHDR":
            w, h, depth, color_type, _, _, _ = struct.unpack(">IIBBBBB", chunk)
            assert depth == 8 and color_type in (2, 6), (depth, color_type)
        elif tag == b"IDAT":
            idat += chunk
        elif tag == b"IEND":
            break
    bpp = 4 if color_type == 6 else 3
    raw = zlib.decompress(idat)
    stride = w * bpp
    out = np.zeros((h, w, bpp), dtype=np.uint8)
    prev = np.zeros(stride, dtype=np.int32)
    p = 0
    for y in range(h):
        ft = raw[p]
        p += 1
        row = np.frombuffer(raw[p:p + stride], dtype=np.uint8).astype(np.int32).copy()
        p += stride
        if ft == 1:
            for i in range(bpp, stride):
                row[i] = (row[i] + row[i - bpp]) & 255
        elif ft == 2:
            row = (row + prev) & 255
        elif ft == 3:
            for i in range(stride):
                left = row[i - bpp] if i >= bpp else 0
                row[i] = (row[i] + ((left + prev[i]) >> 1)) & 255
        elif ft == 4:
            for i in range(stride):
                a = row[i - bpp] if i >= bpp else 0
                b = prev[i]
                c = prev[i - bpp] if i >= bpp else 0
                pa = abs(b - c)
                pb = abs(a - c)
                pc = abs(a + b - 2 * c)
                pr = a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)
                row[i] = (row[i] + pr) & 255
        out[y] = row.reshape(w, bpp).astype(np.uint8)
        prev = row
    if bpp == 3:
        out = np.concatenate([out, np.full((h, w, 1), 255, dtype=np.uint8)], axis=2)
    return out.astype(np.float32) / 255.0


def paste_thumb(R, filename, x, y, size, pad_col=(0.11, 0.10, 0.09), border_col=HAIRLINE, tint=(1, 1, 1, 1), alpha=1.0):
    """Soft radial pad + the real part thumbnail, alpha-blended into R.img."""
    cx, cy = x + size * 0.5, y + size * 0.5
    yy, xx = np.mgrid[int(y):int(y + size), int(x):int(x + size)].astype(np.float32)
    d = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2) / (size * 0.62)
    g = np.clip(1.0 - d, 0.0, 1.0) ** 1.4
    reg = R.img[int(y):int(y + size), int(x):int(x + size)]
    for k in range(3):
        reg[..., k] = reg[..., k] * (1.0 - g * 0.9) + (pad_col[k] + 0.05) * g * 0.9
    r7.rect(R, x, y, size, size, pad_col, 0.0)
    path = os.path.join(PARTS_DIR, filename)
    if os.path.exists(path):
        key = filename
        if key not in _PLATE_CACHE:
            _PLATE_CACHE[key] = read_png_rgba(path)
        tex = resize_bilinear(_PLATE_CACHE[key], int(size - 8), int(size - 8))
        tx, ty = int(x + 4), int(y + 4)
        dst = R.img[ty:ty + tex.shape[0], tx:tx + tex.shape[1]]
        a = tex[..., 3:4] * tint[3] * alpha
        col = tex[..., :3] * np.asarray(tint[:3], dtype=np.float32)
        dst[...] = dst * (1 - a) + col * a


def paste_bg(R, dim=0.16):
    R.img[:] = plate_1280() * (1.0 - dim)


def draw_sat(R, x, y, s=1.0, rot=0.0, beacon=0.8):
    ca, sa = math.cos(rot), math.sin(rot)
    def P(dx, dy):
        return (x + (dx * ca - dy * sa) * s, y + (dx * sa + dy * ca) * s)
    for side in (-1, 1):
        pts = [P(side * 12 - 8, -4), P(side * 12 + 8, -4), P(side * 12 + 8, 4), P(side * 12 - 8, 4)]
        r6_quad(R, pts, (0.16, 0.29, 0.45), 0.95)
        for lx in (-3, 3):
            a, b = P(side * 12 + lx, -4), P(side * 12 + lx, 4)
            r7.line2d(R, a[0], a[1], b[0], b[1], (0.36, 0.58, 0.78), 1, 0.8)
    body = [P(-5, -7), P(5, -7), P(5, 7), P(-5, 7)]
    r6_quad(R, body, (0.10, 0.11, 0.13), 0.94)
    r7.line2d(R, *P(0, -7), *P(0, -13), (0.44, 0.56, 0.66), 1, 0.9)
    p = P(0, 8)
    r7.dot(R, p[0], p[1], max(1.5, 2.2 * s), (1.0, 0.72, 0.32), beacon)


def r6_quad(R, pts, c, a=1.0):
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    x0, x1 = max(0, int(min(xs))), min(R.w, int(max(xs)) + 1)
    y0, y1 = max(0, int(min(ys))), min(R.h, int(max(ys)) + 1)
    if x1 <= x0 or y1 <= y0:
        return
    yy, xx = np.mgrid[y0:y1, x0:x1].astype(np.float32)
    hit = np.ones(xx.shape, dtype=bool)
    n = len(pts)
    area = 0.0
    for i in range(n):
        ax, ay = pts[i]
        bx, by = pts[(i + 1) % n]
        area += ax * by - bx * ay
    sign = 1.0 if area > 0 else -1.0
    for i in range(n):
        ax, ay = pts[i]
        bx, by = pts[(i + 1) % n]
        cross = sign * ((bx - ax) * (yy - ay) - (by - ay) * (xx - ax))
        hit &= cross >= -0.01
    reg = R.img[y0:y1, x0:x1]
    col = np.asarray(c, dtype=np.float32)
    if a >= 0.999:
        reg[hit] = col
    else:
        reg[hit] = reg[hit] * (1 - a) + col * a


def draw_rocket_silhouette(R, cx, base_y, h=120, alpha=0.9, exhaust=0.7):
    r7.line2d(R, cx, base_y, cx, base_y - h * 0.55, (0.86, 0.84, 0.80), max(4, int(h * 0.09)), alpha)
    r7.line2d(R, cx, base_y - h * 0.52, cx, base_y - h * 0.86, (0.78, 0.76, 0.73), max(3, int(h * 0.065)), alpha)
    r7.dot(R, cx, base_y - h * 0.9, max(2, h * 0.035), (0.86, 0.84, 0.80), alpha)
    if exhaust > 0.05:
        R.glow(cx, base_y + 8, 10, 26, (1.0, 0.62, 0.28), 0.5 * exhaust * alpha)


def draw_help_card(R, x, y, w, h, title, lines, accent=HAIRLINE):
    r7.glass(R, x, y, w, h, a=0.88, bcol=accent)
    r7.txt(R, title, x + 14, y + 10, 1, IVORY)
    yy = y + 26
    for ln in lines:
        r7.txt(R, ln, x + 14, yy, 1, SAND)
        yy += 13


def draw_callout(R, x, y, num, col):
    r7.dot(R, x, y, 11, (0.07, 0.065, 0.06), 0.98)
    r7.ring(R, x, y, 11, col, 1, 0.9)
    r7.txt(R, str(num), x - 3, y - 4, 1, col)


# ------------------------------------------------------------------ scenes

def draw_title():
    R = r6.Renderer(1280, 720)
    paste_bg(R, dim=0.16)
    # Satellites + rocket behind the limb (slow sprites).
    draw_sat(R, 980, 132, 1.05, math.radians(3.0), 0.85)
    draw_sat(R, 720, 216, 0.85, math.radians(-4.0), 0.40)
    draw_sat(R, 1136, 330, 0.95, math.radians(4.6), 0.70)
    draw_rocket_silhouette(R, 1010, 604, 150, 0.55, 0.55)
    # Left gradient for copy over the baked plate.
    for x in range(620):
        a = 0.55 * (1.0 - x / 620.0) ** 1.5
        r7.rect(R, x, 0, 1, 720, (0.02, 0.018, 0.016), a)
    r7.txt(R, "FIRST LIGHT", 76, 84, 2, SOLAR)
    r7.txt(R, "AETHER", 72, 116, 5, IVORY)
    r7.txt(R, "SPACE PROGRAM", 76, 166, 3, IVORY)
    r7.txt(R, "A calm flight director for orbital flight.", 76, 206, 1, SAND)
    r7.btn(R, 76, 244, 250, 64, "CONTINUE", primary=True)
    r7.btn(R, 342, 244, 128, 64, "NEW")
    r7.btn(R, 76, 324, 244, 56, "MISSION CONTROL")
    r7.btn(R, 336, 324, 160, 56, "BUILDER")
    r7.btn(R, 512, 324, 88, 56, "?")
    r7.txt(R, "New pilot? Open Help.", 76, 398, 1, SKY)
    # Three mission cards with staggered entry in the real UI.
    cards = [
        ("EARTH ORBIT 01", "Target: 100 km orbit", "Orbit Runner", "ACTIVE", SOLAR),
        ("EARTH HOP", "Target: 80 km hop, both stages", "Coastal Standard", "OPEN", SKY),
        ("LUNAR TRANSFER", "Target: Moon flyby", "Locked in full game", "LOCKED", MUTED),
    ]
    cy = 376
    for name, tgt, veh, state, col in cards:
        x, y, w, h = 780, cy, 432, 88
        r7.glass(R, x, y, w, h, a=0.86, bcol=(col if state != "LOCKED" else HAIRLINE))
        r7.txt(R, name, x + 16, y + 12, 2, IVORY if state != "LOCKED" else MUTED)
        r7.txt(R, state, x + w - 16, y + 14, 1, col, align="right")
        r7.txt(R, tgt, x + 16, y + 42, 1, SAND if state != "LOCKED" else MUTED)
        r7.txt(R, veh, x + 16, y + 60, 1, MUTED)
        cy += 98
    r7.txt(R, "BAKED EARTH PLATE 1920x1080 - NO RUNTIME SCREEN BLUR - SPRITES DRIFT ON TIER RULES", 76, 676, 1, MUTED)
    return R


def draw_main_menu():
    R = r6.Renderer(1280, 720)
    paste_bg(R, dim=0.28)
    draw_sat(R, 1120, 120, 1.0, math.radians(2.6), 0.75)
    draw_sat(R, 760, 180, 0.8, math.radians(-3.4), 0.35)
    draw_rocket_silhouette(R, 1120, 590, 120, 0.45, 0.4)
    r7.txt(R, "MISSION CONTROL", 48, 34, 3, IVORY)
    r7.txt(R, "SOLAR SYSTEM", 48, 76, 1, SKY)
    # Left planet grid.
    px, py = 48, 100
    planets = [("EARTH", SOLAR), ("MOON", SAND), ("MARS", SAND), ("VENUS", SAND), ("MERCURY", SAND),
               ("JUPITER", SAND), ("SATURN", SAND), ("URANUS", MUTED), ("NEPTUNE", MUTED), ("PLUTO", MUTED)]
    for i, (nm, col) in enumerate(planets):
        bx = px + (i % 5) * 112
        by = py + (i // 5) * 66
        r7.btn(R, bx, by, 104, 58, nm, small=True, active=(i == 0))
    draw_help_card(R, 48, 244, 552, 150, "EARTH - LOW EARTH ORBIT", [
        "GRAVITY 9.81 m/s2   ATMOSPHERE 100 km   DAY 24 H",
        "ACTIVE: Earth Orbit / 01   ORBIT RUNNER   TWR 1.61",
        "TARGET 100 km - dv 9,793 m/s - 2 STAGES",
        "STAMPED 0/3 - XP 0 - CADET",
    ], accent=SOLAR)
    r7.btn(R, 48, 420, 180, 60, "CONTINUE", primary=True)
    r7.btn(R, 240, 420, 170, 60, "BUILDER")
    r7.btn(R, 422, 420, 178, 60, "INTERPLANETARY")
    r7.btn(R, 48, 496, 240, 56, "HELP  ?")
    # Mission list right.
    x, y, w, h = 636, 96, 596, 520
    r7.glass(R, x, y, w, h, a=0.86)
    r7.txt(R, "MISSIONS AT EARTH", x + 20, y + 18, 2, IVORY)
    r7.txt(R, "EARTH ORBIT 01", x + w - 20, y + 22, 1, SOLAR, align="right")
    missions = [
        ("EARTH ORBIT 01", "100 km orbit - both stages recovered", "READY", SOLAR),
        ("EARTH HOP", "80 km hop - land both stages", "OPEN", SKY),
        ("LUNAR TRANSFER", "Moon flyby - deep space", "LOCKED", MUTED),
        ("DEEP SPACE I01", "Tanker campaign - 100 t payload", "OPEN", SKY),
    ]
    my = y + 56
    for i, (nm, desc, state, col) in enumerate(missions):
        r7.glass(R, x + 16, my, w - 32, 78, a=0.9, bcol=(SOLAR if i == 0 else HAIRLINE))
        if i == 0:
            r7.rect(R, x + 16, my, 4, 78, SOLAR)
        r7.txt(R, nm, x + 34, my + 14, 2, IVORY)
        r7.txt(R, state, x + w - 34, my + 16, 1, col, align="right")
        r7.txt(R, desc, x + 34, my + 44, 1, SAND)
        my += 92
    r7.btn(R, x + 16, y + h - 84, 250, 64, "FLY EARTH ORBIT 01", primary=True)
    r7.txt(R, "SELECT A MISSION CARD - HELP '?' IN HEADER", x + w - 20, y + h - 50, 1, MUTED, align="right")
    r7.txt(R, "ONE DATA-DRIVEN SHEET - SHORT LABELS AND TINY STATUS LINES ONLY", 48, 684, 1, MUTED)
    return R


def draw_builder():
    R = r6.Renderer(1280, 720)
    paste_bg(R, dim=0.64)
    r7.txt(R, "HANGAR", 20, 18, 2, SOLAR)
    r7.txt(R, "NAME", 170, 26, 1, SKY)
    r7.glass(R, 212, 14, 300, 36, a=0.88)
    r7.txt(R, "ORBIT RUNNER", 226, 26, 1, IVORY)
    r7.txt(R, "ORBIT RUNNER WEATHERED", 540, 26, 1, SAND)
    r7.btn(R, 1050, 14, 88, 44, "?", small=True)
    r7.btn(R, 1150, 14, 108, 44, "BACK", small=True)
    # Palette panel.
    r7.glass(R, 12, 74, 270, 634, a=0.88)
    r7.txt(R, "PARTS - BOOSTER ENGINE", 24, 86, 1, SKY)
    parts = [("kestrel_light.png", "KESTREL LIGHT", "8.0 MN - 289 s"), ("merlin_heavy.png", "MERLIN HEAVY", "22.8 MN - 282 s"),
             ("raptor_cluster.png", "RAPTOR CLUSTER", "24.0 MN - 327 s")]
    py = 112
    for i, (fn, nm, st) in enumerate(parts):
        r7.glass(R, 22, py, 250, 62, a=0.9, bcol=(SOLAR if i == 0 else HAIRLINE))
        paste_thumb(R, fn, 26, py + 4, 54)
        r7.txt(R, nm, 86, py + 12, 1, IVORY)
        r7.txt(R, st, 86, py + 28, 1, MUTED)
        r7.txt(R, "LOCKED" if i == 2 else "READY", 86, py + 44, 1, MUTED if i == 2 else PHOSPHOR)
        py += 68
    r7.txt(R, "ALL 30 PRE-RENDERED THUMBNAILS", 24, 690, 1, MUTED)
    # Stack panel with graph paper + preview rocket + ghost.
    r7.glass(R, 294, 74, 530, 634, a=0.88)
    r7.txt(R, "ROCKET STACK", 308, 86, 1, SKY)
    r7.txt(R, "STAGE 1 - BOOSTER", 308, 108, 1, MUTED)
    slots = [("BOOSTER ENGINE  S1", SOLAR), ("BOOSTER TANK  S1", HAIRLINE), ("SHIP ENGINE  S2", HAIRLINE),
             ("SHIP TANK  S2", HAIRLINE), ("NOSE  S2", HAIRLINE), ("FINS  S1", HAIRLINE)]
    for i, (lab, bc) in enumerate(slots):
        bx = 308 + (i % 2) * 248
        by = 126 + (i // 2) * 44
        r7.btn(R, bx, by, 240, 38, lab, small=True, active=(i == 0))
    # Diagram area.
    r7.glass(R, 308, 264, 502, 310, a=0.82, bcol=(SOLAR if False else HAIRLINE))
    # Blueprint grid.
    for gx in range(308, 810, 20):
        r7.line2d(R, gx, 264, gx, 574, HAIRLINE, 1, 0.14)
    for gy in range(264, 574, 20):
        r7.line2d(R, 308, gy, 810, gy, HAIRLINE, 1, 0.14)
    # Real stack silhouette.
    cx = 560
    r7.rocket2d(R, cx, 544, 240, lit=True, scale=1.0)
    # Ghost preview near the booster engine node: alpha solar hologram + rim + badge.
    gh_x, gh_y, gh_w, gh_h = 492, 438, 86, 70
    r7.dot(R, gh_x + gh_w * 0.5, gh_y + gh_h * 0.5, 48, (0.04, 0.037, 0.033), 0.55)
    for k in range(3):
        r7.rect(R, gh_x + 4 + k, gh_y + 4 + k, gh_w - 8 - 2 * k, gh_h - 8 - 2 * k, (1.0, 0.706, 0.329), 0.11 + 0.04 * k)
    r7.border(R, gh_x, gh_y, gh_w, gh_h, SOLAR, 2, 0.78)
    r7.txt(R, "GHOST  SOLAR 0.45", gh_x - 30, gh_y - 16, 1, SOLAR)
    r7.dot(R, gh_x + gh_w * 0.5, gh_y + gh_h + 22, 4, SOLAR, 0.9)
    r7.line2d(R, gh_x + gh_w * 0.5, gh_y + gh_h, gh_x + gh_w * 0.5, gh_y + gh_h + 20, SOLAR, 1, 0.55)
    draw_callout(R, gh_x - 14, gh_y - 2, "1", SOLAR)
    draw_callout(R, 640, 502, "2", PHOSPHOR)
    r7.txt(R, "VALID RIM = SOLAR / PHOSPHOR", 502, 556, 1, PHOSPHOR)
    r7.txt(R, "STAGE BADGE 1  -  CONNECTOR TO PARENT ATTACH NODE", 502, 572, 1, MUTED)
    # Stats panel.
    r7.glass(R, 834, 74, 434, 634, a=0.88)
    r7.txt(R, "FLIGHT NUMBERS", 848, 86, 1, SKY)
    r7.txt(R, "EARTH - ORBIT RUNNER - TWR 1.61", 848, 106, 1, MUTED)
    stats = [("WET MASS", "2,919.8 t", 0.72, SKY), ("STAGE 1 dV", "3,777 m/s", 0.64, SOLAR),
             ("STAGE 2 dV 100 t", "5,451 m/s", 0.84, PHOSPHOR), ("MAX TWR", "1.61", 0.58, SOLAR),
             ("LIFTOFF THRUST", "1.72 MN", 0.42, SKY), ("STAGES", "2 / 4", 0.50, PHOSPHOR)]
    sy = 140
    for nm, val, ratio, col in stats:
        r7.txt(R, nm, 848, sy, 1, MUTED)
        r7.txt(R, val, 1248, sy, 1, IVORY, align="right")
        r7.rect(R, 848, sy + 16, 400, 6, HAIRLINE, 0.6)
        r7.rect(R, 848, sy + 16, 400 * ratio, 6, col, 0.95)
        sy += 46
    draw_help_card(R, 848, 424, 404, 170, "PRESET - ORBIT RUNNER", [
        "9 PRESETS - 30 PARTS - 7 SLOTS",
        "PLACE INSERTS AT THE SNAPPED NODE",
        "STAGES UPDATE AUTOMATICALLY",
        "TRIAL: 15 OF 30 PARTS UNLOCKED",
    ])
    r7.btn(R, 848, 610, 184, 60, "SAVE", small=True)
    r7.btn(R, 1044, 610, 208, 60, "USE ROCKET", primary=True)
    # Part info card 260x208 bottom over palette.
    cx0, cy0, cw, ch = 16, 488, 260, 208
    r7.glass(R, cx0, cy0, cw, ch, a=0.97, bcol=SOLAR)
    paste_thumb(R, "kestrel_light.png", cx0 + 10, cy0 + 10, 96)
    r7.txt(R, "KESTREL LIGHT", cx0 + 114, cy0 + 14, 2, IVORY)
    r7.txt(R, "BOOSTER ENGINE - STAGE 1", cx0 + 114, cy0 + 40, 1, SAND)
    card_stats = [("MASS", "8 t", 0.24, SKY), ("THRUST", "8.0 MN", 0.35, SOLAR), ("ISP", "289 s", 0.88, PHOSPHOR)]
    csy = cy0 + 60
    rows = [("MASS", "8 t", 0.24, SKY), ("THRUST", "8.0 MN", 0.35, SOLAR), ("ISP", "289 s", 0.88, PHOSPHOR)]
    for nm, val, ratio, col in rows:
        r7.txt(R, nm, cx0 + 114, csy, 1, MUTED)
        r7.rect(R, cx0 + 150, csy + 3, 36, 6, HAIRLINE, 0.6)
        r7.rect(R, cx0 + 150, csy + 3, max(4, 36 * ratio), 6, col)
        r7.txt(R, val, cx0 + 250, csy, 1, IVORY, align="right")
        csy += 16
    r7.btn(R, cx0 + 10, cy0 + 110, 144, 88, "PLACE", primary=True, small=True)
    r7.btn(R, cx0 + 162, cy0 + 110, 88, 88, "?", small=True)
    r7.txt(R, "INFO CARD 260x208 - NO DESCRIPTION PARAGRAPH", 16, 702, 1, MUTED)
    return R


def draw_help():
    R = r6.Renderer(1280, 720)
    paste_bg(R, dim=0.28)
    draw_sat(R, 200, 120, 0.95, math.radians(-2.8), 0.6)
    draw_rocket_silhouette(R, 1110, 610, 130, 0.4, 0.45)
    # Dim scrim.
    r7.rect(R, 0, 0, 1280, 720, (0.02, 0.018, 0.016), 0.45)
    # Help sheet 700x600 centered (desktop panel), plus a wider review crop feel.
    x, y, w, h = 300, 54, 700, 612
    r7.glass(R, x, y, w, h, a=0.95)
    r7.txt(R, "HELP", x + 20, y + 16, 2, IVORY)
    r7.btn(R, x + w - 116, y + 12, 100, 44, "CLOSE", small=True)
    # Search box.
    r7.glass(R, x + 20, y + 52, w - 40, 44, a=0.9, bcol=SOLAR)
    r7.txt(R, "SEARCH HELP", x + 34, y + 68, 1, MUTED)
    # Topic chips under Quick Start.
    chips = ["PICK ROCKET", "CHECK PAD", "IGNITE + STAGE", "REACH ORBIT", "THROTTLE", "STAGING", "MAP", "WARP", "LANDING"]
    chx = x + 20
    for i, chip in enumerate(chips):
        cw = max(88, len(chip) * 6 + 16)
        r7.btn(R, chx, y + 106, cw, 36, chip, small=True, active=(i == 3 and False))
        chx += cw + 6
    r7.txt(R, "TOPIC CHIPS - QUICK START SHORTCUTS", x + 20, y + 150, 1, MUTED)
    # Category column.
    r7.glass(R, x + 20, y + 172, 132, 358, a=0.9)
    r7.txt(R, "CATEGORIES", x + 30, y + 184, 1, SKY)
    cats = ["Quick Start", "Controls", "Flight", "Building", "Reference"]
    for i, c in enumerate(cats):
        r7.btn(R, x + 28, y + 206 + i * 50, 116, 44, c, small=True, active=(i == 3))
    # Article list.
    r7.glass(R, x + 162, y + 172, 152, 358, a=0.9)
    arts = ["Presets", "Part preview", "Ghost placement", "Stages"]
    for i, a in enumerate(arts):
        r7.btn(R, x + 168, y + 180 + i * 50, 140, 44, a, small=True, active=(i == 2))
    # Reader.
    rx, ry, rw = x + 322, y + 172, w - 342
    r7.txt(R, "BUILDING", rx, ry, 1, SKY)
    r7.txt(R, "GHOST PLACEMENT", rx, ry + 18, 2, IVORY)
    # Diagram: real icon-style callout box.
    r7.glass(R, rx, ry + 48, rw, 96, a=0.9)
    r7.ring(R, rx + rw * 0.5, ry + 108, 42, SOLAR, 2, 0.55)
    r7.rect(R, rx + rw * 0.5 - 16, ry + 82, 32, 48, SOLAR, 0.24)
    r7.border(R, rx + rw * 0.5 - 16, ry + 82, 32, 48, SOLAR, 2, 0.85)
    r7.line2d(R, rx + 40, ry + 78, rx + rw * 0.5 - 20, ry + 96, SOLAR, 1, 0.5)
    r7.line2d(R, rx + rw - 40, ry + 78, rx + rw * 0.5 + 20, ry + 96, PHOSPHOR, 1, 0.5)
    r7.line2d(R, rx + rw - 44, ry + 126, rx + rw * 0.5 + 20, ry + 118, SKY, 1, 0.5)
    draw_callout(R, rx + 34, ry + 70, "1", SOLAR)
    draw_callout(R, rx + rw - 34, ry + 70, "2", PHOSPHOR)
    draw_callout(R, rx + rw - 36, ry + 132, "3", SKY)
    r7.txt(R, "DIAGRAM - REAL ICON + CALLOUT NUMBERS", rx + 12, ry + 128, 1, MUTED)
    # Two step cards with entry stagger.
    draw_help_card(R, rx, ry + 154, rw, 58, "01  THE SOLAR GHOST PREVIEWS THE SELECTED PART ON THE SHIP.", [
        "ALPHA SOLAR 0.45 - EMISSION / RIM 0.6 - SHADOWS OFF",
    ])
    draw_help_card(R, rx, ry + 218, rw, 58, "02  A PHOSPHOR RIM MEANS VALID; ALERT MEANS INVALID.", [
        "PLACE IS DISABLED ON INVALID - CONNECTOR + STAGE BADGE SHOWN",
    ])
    r7.txt(R, "DATA-DRIVEN - 5 CATEGORIES - MAX 2 SENTENCES PER CARD - SEARCH SHOWS NO MATCH + CATEGORY LIST", x + 20, y + h - 22, 1, MUTED)
    # Small search "No match" inset for review clarity (optional, bottom right outside sheet).
    r7.txt(R, "REACHABLE: TITLE ? - PAUSE HELP - HUD ? - BUILDER ? - PAUSES SIM", 20, 696, 1, MUTED)
    return R


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    scenes = [
        ("title_1280x720.png", draw_title),
        ("main_menu_1280x720.png", draw_main_menu),
        ("builder_card_ghost_1280x720.png", draw_builder),
        ("help_1280x720.png", draw_help),
    ]
    total = 0
    for name, fn in scenes:
        R = fn()
        img = R.finish(stamp=True)
        path = os.path.join(OUT_DIR, name)
        size = r6.write_png(path, img)
        total += size
        print(f"{path}  {size} bytes")
    print(f"WROTE {len(scenes)} screenshots, {total} bytes total -> {OUT_DIR}")


if __name__ == "__main__":
    main()
