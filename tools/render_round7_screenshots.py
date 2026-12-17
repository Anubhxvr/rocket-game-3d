#!/usr/bin/env python3
"""Offline software renders for Round 7 UI/UX review (First Light).

No display, browser, GPU or Metal device is available in this VM. Each PNG is
drawn with numpy from the Round 7 brief layout tokens and is stamped
"OFFLINE RENDER - NO GPU CAPTURE". These are review mock-ups, not Godot screen
captures. Run: python3 tools/render_round7_screenshots.py
"""
import math
import os
import sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import render_round6_screenshots as r6  # noqa: E402

OUT_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "docs", "screenshots", "round7")

VOID = (0.039, 0.035, 0.031)
BASE = (0.071, 0.067, 0.063)
GLASS = (0.071, 0.067, 0.063)
PANEL = (0.110, 0.102, 0.094)
RAISED = (0.165, 0.149, 0.137)
HAIRLINE = (0.239, 0.220, 0.196)
IVORY = (0.957, 0.933, 0.894)
SAND = (0.769, 0.725, 0.659)
MUTED = (0.596, 0.557, 0.502)
SOLAR = (1.0, 0.706, 0.329)
EMBER = (1.0, 0.478, 0.271)
PHOSPHOR = (0.455, 0.878, 0.659)
CAUTION = (1.0, 0.784, 0.341)
ALERT = (1.0, 0.361, 0.361)
SKY = (0.561, 0.780, 0.910)
WHITE = (1.0, 1.0, 1.0)


def rect(R, x, y, w, h, c, a=1.0):
    x0, y0 = max(0, int(round(x))), max(0, int(round(y)))
    x1, y1 = min(R.w, int(round(x + w))), min(R.h, int(round(y + h)))
    if x1 <= x0 or y1 <= y0:
        return
    col = np.asarray(c, dtype=np.float32)
    if a >= 0.999:
        R.img[y0:y1, x0:x1] = col
    else:
        R.img[y0:y1, x0:x1] = R.img[y0:y1, x0:x1] * (1.0 - a) + col * a


def border(R, x, y, w, h, c, t=1, a=1.0):
    rect(R, x, y, w, t, c, a)
    rect(R, x, y + h - t, w, t, c, a)
    rect(R, x, y, t, h, c, a)
    rect(R, x + w - t, y, t, h, c, a)


def glass(R, x, y, w, h, a=0.84, bcol=HAIRLINE, top=True):
    rect(R, x + 2, y + 4, w, h, (0.0, 0.0, 0.0), 0.25)
    rect(R, x, y, w, h, GLASS, a)
    border(R, x, y, w, h, bcol, 1, 0.95)
    if top:
        rect(R, x + 1, y + 1, w - 2, 1, IVORY, 0.08)


def txt(R, s, x, y, scale=1, c=IVORY, align="left", bg=False, a=1.0):
    # Renderer.text handles uppercase 5x7 glyphs; newlines are drawn line by line.
    lines = str(s).split("\n")
    for i, line in enumerate(lines):
        R.text(line, int(round(x)), int(round(y + i * (9 * scale))), int(scale), tuple(c), bg=bg, align=align, alpha=a)


def tw(s, scale=1):
    return len(str(s)) * 6 * scale - scale


def wrap_txt(R, s, x, y, scale, c, max_chars, line_h=None):
    line_h = line_h or (9 * scale + 3)
    words = str(s).split(" ")
    line = ""
    out = []
    for w in words:
        if line and len(line) + 1 + len(w) > max_chars:
            out.append(line)
            line = w
        else:
            line = w if not line else line + " " + w
    if line:
        out.append(line)
    for i, ln in enumerate(out):
        txt(R, ln, x, y + i * line_h, scale, c)


def btn(R, x, y, w, h, label, primary=False, disabled=False, small=False, active=False, icon=None):
    if disabled:
        fill, bcol, tcol = PANEL, HAIRLINE, MUTED
    elif primary:
        fill, bcol, tcol = SOLAR, SOLAR, VOID
    elif active:
        fill, bcol, tcol = RAISED, SOLAR, IVORY
    else:
        fill, bcol, tcol = RAISED, HAIRLINE, IVORY
    rect(R, x + 1, y + 2, w, h, (0.0, 0.0, 0.0), 0.25)
    rect(R, x, y, w, h, fill, 0.94 if not primary else 0.97)
    border(R, x, y, w, h, bcol, 1, 1.0)
    if primary:
        rect(R, x + 1, y + 1, w - 2, 2, WHITE, 0.22)
    lines = str(label).split("\n")
    sc = 1 if (small or h < 50 or w < 100) else 2
    if lines and max(len(l) for l in lines) * 6 * sc > w - 10:
        sc = max(1, sc - 1)
    total_h = len(lines) * 9 * sc - 2 * sc
    ty = y + (h - total_h) / 2
    for i, ln in enumerate(lines):
        txt(R, ln, x + w / 2, ty + i * 9 * sc, sc, tcol, align="center")
    if icon:
        R.glow(x + w * 0.5, y + h * 0.5, w * 0.34, h * 0.30, (bcol if not primary else VOID), 0.10)


def dot(R, cx, cy, r, c, a=1.0):
    y0, y1 = max(0, int(cy - r)), min(R.h, int(cy + r) + 1)
    x0, x1 = max(0, int(cx - r)), min(R.w, int(cx + r) + 1)
    if x1 <= x0 or y1 <= y0:
        return
    yy, xx = np.mgrid[y0:y1, x0:x1].astype(np.float32)
    m = (xx - cx) ** 2 + (yy - cy) ** 2 <= r * r
    reg = R.img[y0:y1, x0:x1]
    col = np.asarray(c, dtype=np.float32)
    reg[m] = reg[m] * (1.0 - a) + col * a


def ring(R, cx, cy, r, c, t=2, a=1.0):
    y0, y1 = max(0, int(cy - r - t)), min(R.h, int(cy + r + t) + 1)
    x0, x1 = max(0, int(cx - r - t)), min(R.w, int(cx + r + t) + 1)
    if x1 <= x0 or y1 <= y0:
        return
    yy, xx = np.mgrid[y0:y1, x0:x1].astype(np.float32)
    d = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2)
    m = (d <= r) & (d >= r - t)
    reg = R.img[y0:y1, x0:x1]
    col = np.asarray(c, dtype=np.float32)
    reg[m] = reg[m] * (1.0 - a) + col * a


def line2d(R, x0, y0, x1, y1, c, t=1, a=1.0):
    n = int(max(abs(x1 - x0), abs(y1 - y0))) + 1
    if n <= 1:
        return
    xs = np.linspace(x0, x1, n)
    ys = np.linspace(y0, y1, n)
    col = np.asarray(c, dtype=np.float32)
    for dx in range(-t // 2, t // 2 + 1):
        for dy in range(-t // 2, t // 2 + 1):
            ix = np.clip(xs.astype(int) + dx, 0, R.w - 1)
            iy = np.clip(ys.astype(int) + dy, 0, R.h - 1)
            R.img[iy, ix] = R.img[iy, ix] * (1.0 - a) + col * a


def rocket2d(R, cx, base_y, height, lit=True, scale=1.0, tint=1.0):
    w = height * 0.085
    bh = height * 0.60
    sh = height * 0.40
    hull = np.array(IVORY) * 0.78 * tint
    dark = np.array((0.16, 0.17, 0.19))
    rect(R, cx - w / 2, base_y - bh, w, bh, hull, 0.96)
    rect(R, cx - w / 2, base_y - bh * 0.13, w, bh * 0.13, dark, 0.95)
    rect(R, cx - w * 0.63, base_y - bh - sh * 0.06, w * 1.26, sh * 0.08, dark, 0.9)
    rect(R, cx - w / 2, base_y - bh - sh, w, sh * 0.84, hull, 0.96)
    # Ogive nose
    steps = 10
    for i in range(steps):
        t0, t1 = i / steps, (i + 1) / steps
        ww = w * (1.0 - t1) ** 1.4
        yy = base_y - bh - sh - t1 * height * 0.0
        rect(R, cx - ww / 2, base_y - bh - sh - (i + 1) * height * 0.022, ww, height * 0.023, hull, 0.96)
    # Fins / flaps
    for side in (-1, 1):
        rect(R, cx + side * (w * 0.5) - (0 if side > 0 else w * 0.22), base_y - bh - sh * 0.78, w * 0.22, sh * 0.16, dark, 0.9)
        rect(R, cx + side * (w * 0.5) - (0 if side > 0 else w * 0.26), base_y - bh + bh * 0.78, w * 0.26, bh * 0.16, dark, 0.9)
    # Grid fins on booster top
    for side in (-1, 1):
        rect(R, cx + side * w * 0.55, base_y - bh - sh * 0.2, w * 0.22, 5 * scale, (0.22, 0.24, 0.26), 0.95)
    # Engines + plume
    rect(R, cx - w * 0.34, base_y, w * 0.68, 4 * scale, dark, 0.95)
    if lit:
        for k in range(5):
            t = k / 5.0
            R.glow(cx, base_y + height * (0.06 + 0.22 * t), w * (0.55 + 0.5 * t), height * (0.10 + 0.12 * t),
                   (1.0, 0.72 - 0.3 * t, 0.36 + 0.2 * t) if t < 0.5 else (0.45, 0.48, 1.0), 0.20 - 0.025 * k)
        R.glow(cx, base_y + 5 * scale, w * 0.5, 8 * scale, (1.0, 0.93, 0.74), 0.5)


def flight_bg(R, horizon=0.66, earth=True, sun=True):
    r6.gradient(R, (0.012, 0.022, 0.045), (0.10, 0.19, 0.31), horizon=int(R.h * horizon))
    r6.starfield(R, seed=5, count=180 if R.h < 500 else 340, bright=0.55, max_y=int(R.h * horizon * 0.8))
    if earth:
        r6.earth_limb(R, R.w * 0.50, R.h * 1.52, R.h * 1.18, alt_km=100, stars=False, sea=(0.025, 0.085, 0.18))
    if sun:
        R.glow(int(R.w * 0.86), int(R.h * 0.16), int(R.h * 0.34), int(R.h * 0.20), (1.0, 0.55, 0.26), 0.16)
    # Cloud wisps
    rng = np.random.default_rng(17)
    for _ in range(10):
        gx = rng.uniform(0.05, 0.95) * R.w
        gy = rng.uniform(0.42, horizon) * R.h
        R.glow(gx, gy, rng.uniform(40, 130) * R.w / 1280, rng.uniform(5, 16) * R.h / 720,
               (0.86, 0.92, 1.0), 0.07, add=True)
    # Distant second stage + plume near centre
    py = R.h * 0.50
    rocket2d(R, R.w * 0.455, py + R.h * 0.11, R.h * 0.23, lit=True, scale=R.h / 720.0)


def navball(R, cx, cy, r, heading=42.0, pitch=-14.0):
    y0, y1 = max(0, int(cy - r - 3)), min(R.h, int(cy + r + 4))
    x0, x1 = max(0, int(cx - r - 3)), min(R.w, int(cx + r + 4))
    yy, xx = np.mgrid[y0:y1, x0:x1].astype(np.float32)
    dx, dy = (xx - cx) / r, (yy - cy) / r
    d2 = dx * dx + dy * dy
    inside = d2 <= 1.0
    nz = np.sqrt(np.clip(1.0 - d2, 0.0, 1.0))
    ang = math.radians(heading)
    # Horizon plane tilted by roll; shift by pitch
    up = -dy * math.cos(ang) - dx * math.sin(ang)
    right = dx * math.cos(ang) - dy * math.sin(ang)
    horizon = up + pitch / 90.0 * 0.9
    sky_col = np.array((0.16, 0.44, 0.72), dtype=np.float32)
    ground_col = np.array((0.42, 0.27, 0.14), dtype=np.float32)
    shade = 0.72 + 0.38 * nz
    col = np.where(horizon[..., None] > 0.0, sky_col, ground_col) * shade[..., None]
    # Pitch ladder
    for p in (-30, -15, 0, 15, 30):
        py = horizon - p / 90.0 * 0.9
        line = np.abs(up - (py - (-pitch / 90.0 * 0.9))) < 0.008
        wline = np.abs(right) < (0.36 if p else 0.58)
        m = inside & line & wline
        col[m] = col[m] * 0.4 + np.array((1.0, 0.94, 0.82), dtype=np.float32) * 0.6
    col[inside & (np.abs(horizon) < 0.012) & (np.abs(right) < 0.85)] = np.array((1.0, 0.88, 0.68), dtype=np.float32)
    reg = R.img[y0:y1, x0:x1]
    reg[inside] = col[inside]
    # Rim
    rim = (d2 <= 1.0) & (d2 >= 0.90)
    reg[rim] = np.array(HAIRLINE, dtype=np.float32) * 0.9
    reg[(d2 > 1.0) & (d2 <= 1.07)] = reg[(d2 > 1.0) & (d2 <= 1.07)] * 0.5
    # Aircraft symbol
    line2d(R, cx - r * 0.42, cy, cx + r * 0.42, cy, SOLAR, max(1, int(r * 0.045)))
    line2d(R, cx - r * 0.42, cy, cx - r * 0.28, cy + r * 0.12, SOLAR, 1)
    line2d(R, cx + r * 0.42, cy, cx + r * 0.28, cy + r * 0.12, SOLAR, 1)
    dot(R, cx, cy, max(2, r * 0.035), SOLAR)
    # Heading marks
    for k in range(12):
        a = 2 * math.pi * k / 12
        line2d(R, cx + math.cos(a) * r * 0.86, cy + math.sin(a) * r * 0.86,
               cx + math.cos(a) * r * 0.97, cy + math.sin(a) * r * 0.97, SAND, 1, 0.7)


def phone_hud(R, hint=None, drawer=False, banner=None, hint_sub=None, show_banner=False, lights=False):
    w, h = R.w, R.h
    s = min(w / 874.0, h / 402.0)
    # HUD top bar
    glass(R, 62 * s, 8 * s, 750 * s, 40 * s)
    txt(R, "EARTH ORBIT 01", 74 * s, 20 * s, 1, SAND)
    txt(R, "T+ 00:02:14", 437 * s, 20 * s, 1, IVORY, align="center")
    txt(R, "SIMPLE HUD  |  3.2 KM/S", 802 * s, 20 * s, 1, MUTED, align="right")
    # Simple cluster (objective hidden on compact phone; panel height ~100*s)
    glass(R, 62 * s, 60 * s, 300 * s, 100 * s)
    txt(R, "ALTITUDE", 74 * s, 69 * s, 1, MUTED)
    txt(R, "84.2 KM", 72 * s, 82 * s, 3, IVORY)
    txt(R, "SPEED  2,410 M/S", 74 * s, 123 * s, 1, SAND)
    txt(R, "APO 100 KM  -  PERI 68 KM", 74 * s, 141 * s, 1, MUTED)
    # Alert slot
    alert_col = CAUTION
    glass(R, 502 * s, 56 * s, 310 * s, 44 * s, bcol=alert_col)
    txt(R, "CAUTION", 520 * s, 61 * s, 1, alert_col)
    txt(R, "APOGEE TARGET 100 KM", 520 * s, 75 * s, 1, IVORY)
    # Draw triangle icon
    for i in range(8):
        line2d(R, 512 * s - (8 - i), (70 + i * 0.7) * s, 512 * s + (8 - i), (70 + i * 0.7) * s, alert_col, 1)
    # Chips (visual rect; 88 px hit target is invisible)
    chips = [(740, 112, 72, 72, "STAGE\nBOOSTER", PHOSPHOR), (756, 220, 56, 56, "MAP", SKY), (756, 284, 56, 56, "WARP\n1X", SKY)]
    for rx, ry, rw, rh, label, col in chips:
        x, y, cw, ch = rx * s, ry * s, rw * s, rh * s
        glass(R, x, y, cw, ch, bcol=col)
        lines = label.split("\n")
        for i, ln in enumerate(lines):
            txt(R, ln, x + cw / 2, y + ch / 2 - (len(lines) * 8 * s) / 2 + i * 11 * s, 1, col, align="center")
    # Navball 120 pt at 437,318
    navball(R, 437 * s, 318 * s, 60 * s, heading=38, pitch=-11)
    # Touch main controls
    left = 62 * s
    bottom = h - 21 * s
    gap = 8.0
    main = 88.0
    y_left = bottom - 12 * s - main
    btn(R, left, y_left, main, main, "THR\n+", small=True)
    btn(R, left + main + gap, y_left, main, main, "THR\n-", small=True)
    btn(R, left + 2 * (main + gap), y_left, main, main, "STAGE", small=True, active=True)
    pad_size = 150 * s
    px = 500 * s
    py = bottom - 12 * s - pad_size
    rect(R, px + 2, py + 4, pad_size, pad_size, (0, 0, 0), 0.3)
    rect(R, px, py, pad_size, pad_size, GLASS, 0.82)
    border(R, px, py, pad_size, pad_size, HAIRLINE, 1)
    ring(R, px + pad_size / 2, py + pad_size / 2, pad_size * 0.36, SKY, 2, 0.8)
    line2d(R, px + pad_size * 0.5, py + pad_size * 0.22, px + pad_size * 0.5, py + pad_size * 0.78, SKY, 1, 0.5)
    line2d(R, px + pad_size * 0.22, py + pad_size * 0.5, px + pad_size * 0.78, py + pad_size * 0.5, SKY, 1, 0.5)
    dot(R, px + pad_size / 2, py + pad_size / 2, 5 * s, SKY, 0.8)
    txt(R, "STEER", px + pad_size / 2, py + pad_size - 14 * s, 1, MUTED, align="center")
    auto_y = py - gap - 88.0
    btn(R, px, auto_y, 88, 88, "AUTO", small=True, active=True)
    btn(R, px + 88 + gap, auto_y, 88, 88, "CAM", small=True)
    pause_y = 176 * s
    btn(R, left, pause_y, 88, 88, "PAUSE", small=True)
    btn(R, left + 88 + gap, pause_y, 88, 88, "MORE", small=True)
    # Hint panel x=254 y=176 w=240 h=44 (phone)
    if hint:
        hx, hy, hw, hh = 254 * s, 176 * s, 240 * s, 44 * s
        rect(R, hx + 2, hy + 3, hw, hh, (0, 0, 0), 0.25)
        rect(R, hx, hy, hw, hh, GLASS, 0.92)
        border(R, hx, hy, hw, hh, SOLAR, 1, 0.9)
        lines = hint.split("\n")
        for i, ln in enumerate(lines):
            txt(R, ln, hx + hw / 2, hy + (hh - len(lines) * 11 * s) / 2 + i * 11 * s, 1, IVORY, align="center")
    if show_banner and banner:
        bx, by, bw, bh = 254 * s, 56 * s, 240 * s, 44 * s
        glass(R, bx, by, bw, bh, bcol=PHOSPHOR)
        txt(R, banner, bx + bw / 2, by + bh / 2 - 4, 1, PHOSPHOR, align="center")
    if drawer:
        # Dim outside; drawer sits at x=254 y=54, 3x2 items, does NOT cover MORE.
        rect(R, 0, 0, w, h, (0.0, 0.0, 0.0), 0.35)
        dx, dy = 254 * s, 54 * s
        iw, ih, g = max(88.0, 96 * s), max(88.0, 88 * s), 8.0
        dw, dh = iw * 3 + g * 2, ih * 2 + g
        glass(R, dx, dy, dw, dh, a=0.94)
        items = ["MAP", "WARP", "RCS/\nSAS", "LIGHTS", "HELP", "MENU"]
        for i, lab in enumerate(items):
            ix = dx + (i % 3) * (iw + g)
            iy = dy + (i // 3) * (ih + g)
            btn(R, ix, iy, iw, ih, lab, small=True, active=(lab == "LIGHTS" and lights))
        # Show MORE button outline still visible (not covered by drawer)
        border(R, left + 88 + gap, pause_y, 88, 88, SOLAR, 1, 0.9)
        txt(R, "MORE", left + 88 + gap + 44, pause_y + 40, 1, SOLAR, align="center")
        txt(R, "TAP OUTSIDE TO CLOSE", 20, h - 16, 1, MUTED)
    return s


def desktop_hud(R, pro=True, mobile=False):
    w, h = R.w, R.h
    # Top bar h=40
    glass(R, 16, 8, w - 32, 40)
    txt(R, "EARTH ORBIT 01", 28, 20, 1, SAND)
    txt(R, "T+ 00:02:14", w / 2, 20, 1, IVORY, align="center")
    txt(R, "PRO HUD  |  MOBILE / HIGH" if pro else "SIMPLE HUD", w - 28, 20, 1, MUTED, align="right")
    if not pro:
        glass(R, 16, 96, 360, 150)
        txt(R, "ALTITUDE", 28, 106, 1, MUTED)
        txt(R, "84.2 KM", 26, 122, 4, IVORY)
        txt(R, "SPEED 2,410 M/S   THR 78%", 28, 176, 1, SAND)
        txt(R, "APO 100 KM  -  PERI 68 KM", 28, 194, 1, MUTED)
        txt(R, "OBJECTIVE", 28, 216, 1, MUTED)
        txt(R, "Reach 100 km orbit and recover both stages", 28, 228, 1, IVORY)
    else:
        # Alert x=16 y=88 w=360 h=48
        glass(R, 16, 88, 360, 48, bcol=CAUTION)
        txt(R, "CAUTION", 34, 96, 1, CAUTION)
        txt(R, "APOGEE TARGET 100 KM", 34, 112, 1, IVORY)
        for i in range(10):
            line2d(R, 25 - (10 - i), (108 + i), 25 + (10 - i), (108 + i), CAUTION, 1)
        # Stage stack x=w-296 y=88 w=280
        sx = w - 296
        glass(R, sx, 88, 280, 200)
        txt(R, "STAGE STACK", sx + 12, 98, 1, MUTED)
        txt(R, "BOOSTER", sx + 12, 118, 1, PHOSPHOR)
        txt(R, "RECOVERED", sx + 268, 118, 1, PHOSPHOR, align="right")
        line2d(R, sx + 12, 134, sx + 268, 134, HAIRLINE, 1)
        txt(R, "SHIP", sx + 12, 144, 1, IVORY)
        txt(R, "ORBIT", sx + 268, 144, 1, SKY, align="right")
        line2d(R, sx + 12, 160, sx + 268, 160, HAIRLINE, 1)
        txt(R, "STAGE 2 / 2", sx + 12, 172, 1, SAND)
        txt(R, "FUEL 1,150 T", sx + 12, 190, 1, MUTED)
        txt(R, "BOOSTER ATTACH", sx + 12, 212, 1, SAND)
        txt(R, "SHIP ATTACH", sx + 12, 230, 1, SAND)
        btn(R, sx + 12, 248, 256, 30, "STAGE", small=True)
        # Telemetry side card x=w-296 y=300 w=280 (content min width <= 280)
        glass(R, sx, 300, 280, 280)
        txt(R, "FLIGHT", sx + 10, 310, 1, MUTED)
        txt(R, "VEHICLE", sx + 146, 310, 1, MUTED)
        line2d(R, sx + 10, 324, sx + 270, 324, HAIRLINE, 1)
        rows_f = [("ALT", "84.2 km"), ("V/S", "+1,210 m/s"), ("H/S", "2,410 m/s"), ("Q", "0.2 kPa"), ("CLR", "84.2 km")]
        rows_v = [("SPD", "2,710 m/s"), ("FUEL", "1,150 t"), ("THR", "78%"), ("AUTO", "CHASE"), ("T+", "00:02:14")]
        for i in range(5):
            yy = 336 + i * 20
            txt(R, rows_f[i][0], sx + 10, yy, 1, SAND)
            txt(R, rows_f[i][1], sx + 134, yy, 1, IVORY, align="right")
            txt(R, rows_v[i][0], sx + 146, yy, 1, SAND)
            txt(R, rows_v[i][1], sx + 270, yy, 1, IVORY, align="right")
        line2d(R, sx + 10, 442, sx + 270, 442, HAIRLINE, 1)
        txt(R, "ORBIT", sx + 10, 452, 1, MUTED)
        orb = [("AP", "100.2 km"), ("PE", "68.4 km"), ("PERIOD", "88m 12s"), ("INC", "28.5 deg"), ("PHASE", "AUTO - TERM")]
        for i, (k, v) in enumerate(orb):
            yy = 466 + i * 20
            txt(R, k, sx + 10, yy, 1, SAND)
            txt(R, v, sx + 270, yy, 1, IVORY, align="right")
        # Navball 180 centred bottom row: y = h-124-180-12
        nb = h - 124.0 - 180.0 - 12.0
        glass(R, (w - 180) / 2, nb, 180, 180)
        navball(R, w / 2, nb + 90, 78, heading=38, pitch=-11)
        # Bottom controls row y = h - 124
        cy = h - 124.0
        labels = ["WARP 1X", "AUTO STOP", "CAMERA", "LIGHTS", "PAUSE"]
        total = 5 * 132 + 4 * 10
        cx = (w - total) / 2
        for i, lab in enumerate(labels):
            btn(R, cx + i * 142, cy + 18, 132, 76, lab, small=True, primary=(i == 0))
            if i == 0:
                pass
        # Map rect x=16 y=h-290 w=280 h=150
        glass(R, 16, h - 290, 280, 150)
        txt(R, "ORBIT MAP", 28, h - 280, 1, MUTED)
        ring(R, 156, h - 214, 58, HAIRLINE, 1, 0.5)
        # Orbit ellipse + vessel
        yy, xx = np.mgrid[int(h - 290):int(h - 140), 16:296].astype(np.float32)
        ex, ey = 166.0, h - 214.0
        d = ((xx - ex) / 78.0) ** 2 + ((yy - ey) / 42.0) ** 2
        m = (d <= 1.0) & (d >= 0.90)
        sub = R.img[int(h - 290):int(h - 140), 16:296]
        sub[m] = np.array(SKY, dtype=np.float32)
        dot(R, 166 + 78 * math.cos(0.6), h - 214 + 42 * math.sin(0.6), 4, PHOSPHOR)
        dot(R, 166, h - 214, 11, (0.06, 0.12, 0.2))
        txt(R, "MAP", 28, h - 156, 1, SKY)
        txt(R, "WARP", 240, h - 156, 1, SKY, align="right")


def draw_title():
    R = r6.Renderer(1280, 720)
    r6.gradient(R, (0.012, 0.018, 0.032), (0.03, 0.055, 0.09))
    r6.starfield(R, seed=7, count=520, bright=0.95)
    # Sun glow behind Earth limb, upper right.
    R.glow(1040, 190, 260, 180, (1.0, 0.66, 0.36), 0.26)
    R.glow(1040, 190, 64, 56, (1.0, 0.94, 0.82), 0.55)
    r6.earth_limb(R, 760, 1180, 780, alt_km=100, stars=False, sea=(0.02, 0.08, 0.18))
    # Firefly / ignition points over the limb.
    rng = np.random.default_rng(33)
    for _ in range(22):
        R.glow(rng.uniform(360, 1200), rng.uniform(400, 690), 2.2, 2.2, (1.0, 0.72, 0.4), 0.35)
    # Left gradient for copy.
    for x in range(560):
        a = 0.62 * (1.0 - x / 560.0) ** 1.5
        rect(R, x, 0, 1, 720, (0.02, 0.018, 0.016), a)
    # Title copy
    txt(R, "FIRST LIGHT", 76, 106, 2, SOLAR)
    txt(R, "AETHER", 72, 140, 5, IVORY)
    txt(R, "SPACE PROGRAM", 76, 192, 3, IVORY)
    txt(R, "A calm flight director for orbit and return.", 76, 234, 1, SAND)
    txt(R, "THE NEXT WINDOW IS OPEN.", 76, 252, 1, MUTED)
    btn(R, 76, 300, 250, 64, "CONTINUE", primary=True)
    btn(R, 342, 300, 130, 64, "NEW")
    txt(R, "ENTER TO CONTINUE", 76, 382, 1, MUTED)
    # Camera crane / ignite caption for review
    txt(R, "TITLE SCENE: 18,420 TRIS - 48 PARTICLES - 1 SHADOWED LIGHT - NO SSAO ON MOBILE/METAL", 76, 516, 1, MUTED)
    txt(R, "CRANE 2.5% / 24 S - IGNITE PUSH +28% / 1.2 S - FADE IN 900 MS", 76, 534, 1, MUTED)
    # Mission cards right
    cards = [
        ("EARTH ORBIT 01", "Target: 100 km orbit", "Vehicle: Orbit Runner", "Best: 100.2 x 99.8 km", "ACTIVE", SOLAR),
        ("EARTH HOP", "Target: 80 km hop, both stages", "Vehicle: Default Stack", "Best: 61,214 kg / 1.69 m", "OPEN", SKY),
        ("LUNAR TRANSFER", "Target: Moon flyby", "Vehicle: Titan Ultra", "Locked: needs 12,000 XP", "LOCKED", MUTED),
    ]
    cy = 376
    for name, tgt, veh, best, state, col in cards:
        x, y, w, h = 780, cy, 432, 88
        glass(R, x, y, w, h, bcol=(col if state != "LOCKED" else HAIRLINE))
        txt(R, name, x + 16, y + 12, 2, IVORY if state != "LOCKED" else MUTED)
        txt(R, state, x + w - 16, y + 14, 1, col, align="right")
        txt(R, tgt, x + 16, y + 42, 1, SAND if state != "LOCKED" else MUTED)
        txt(R, veh + "   " + best, x + 16, y + 60, 1, MUTED)
        cy += 98
    txt(R, "MISSION CARDS USE THE SAME TARGET / VEHICLE / BEST DATA AS FLIGHT.", 780, 676, 1, MUTED)
    return R


def draw_mission_control():
    R = r6.Renderer(1280, 720)
    rect(R, 0, 0, 1280, 720, BASE)
    r6.gradient(R, (0.039, 0.035, 0.031), (0.06, 0.055, 0.05))
    # Left list
    txt(R, "MISSION CONTROL", 48, 36, 3, IVORY)
    txt(R, "SELECT A MISSION. FLY OR OPEN THE HANGAR.", 48, 72, 1, MUTED)
    missions = [
        ("EARTH ORBIT 01", "100 km orbit - both stages recovered", "ACTIVE", SOLAR),
        ("EARTH HOP", "80 km hop - land both stages", "BEST 61,214 KG", PHOSPHOR),
        ("ORBITAL TEST", "120 km orbit - recovery check", "OPEN", SKY),
        ("LUNAR TRANSFER", "Moon flyby - deep space", "LOCKED", MUTED),
    ]
    y = 108
    for i, (name, desc, state, col) in enumerate(missions):
        x, w, h = 48, 470, 92
        active = i == 0
        glass(R, x, y, w, h, a=0.92, bcol=(SOLAR if active else HAIRLINE))
        if active:
            rect(R, x, y, 4, h, SOLAR)
        txt(R, name, x + 18, y + 14, 2, IVORY if state != "LOCKED" else MUTED)
        txt(R, state, x + w - 16, y + 16, 1, col, align="right")
        txt(R, desc, x + 18, y + 44, 1, SAND if state != "LOCKED" else MUTED)
        txt(R, "TARGET / VEHICLE / BEST / LOCKED STATE", x + 18, y + 64, 1, MUTED)
        y += 104
    # Active mission panel right
    x, y, w, h = 570, 108, 640, 500
    glass(R, x, y, w, h, a=0.94)
    txt(R, "ACTIVE MISSION", x + 24, y + 22, 1, MUTED)
    txt(R, "EARTH ORBIT 01", x + 24, y + 42, 3, IVORY)
    txt(R, "Earth / Low Earth Orbit", x + 24, y + 82, 1, SAND)
    rows = [
        ("TARGET", "Reach 100 km orbit and recover both stages", IVORY),
        ("VEHICLE", "Orbit Runner - 2 stages", IVORY),
        ("BEST", "Orbit stable - 100.2 x 99.8 km", PHOSPHOR),
        ("LOCKED", "Unlocked", PHOSPHOR),
        ("OBJECTIVE", "Hold orbit for the target time, then recover booster and ship.", SAND),
    ]
    ry = y + 122
    for k, v, col in rows:
        txt(R, k, x + 24, ry, 1, MUTED)
        wrap_txt(R, v, x + 130, ry, 1, col, 74, 15)
        line2d(R, x + 24, ry + 38, x + w - 24, ry + 38, HAIRLINE, 1, 0.8)
        ry += 54
    btn(R, x + 24, y + h - 96, 300, 68, "FLY", primary=True)
    btn(R, x + 340, y + h - 96, 180, 68, "BUILDER")
    txt(R, "ESC BACK TO TITLE", x + w - 24, y + h - 30, 1, MUTED, align="right")
    return R


def draw_hud_simple_phone():
    R = r6.Renderer(844, 390)
    flight_bg(R, horizon=0.64)
    phone_hud(R)
    txt(R, "SIMPLE HUD - PHONE 844x390 (874x402 REFERENCE SCALED 0.966)", 20, 370, 1, MUTED)
    return R


def draw_hud_pro(vw, vh):
    R = r6.Renderer(vw, vh)
    flight_bg(R, horizon=0.64)
    desktop_hud(R, pro=True)
    txt(R, "PRO HUD - DESKTOP %dx%d - SIMPLE PANEL HIDDEN - NO OVERLAP" % (vw, vh), 16, 66, 1, MUTED)
    return R


def draw_more_drawer():
    R = r6.Renderer(844, 390)
    flight_bg(R, horizon=0.64)
    phone_hud(R, drawer=True)
    txt(R, "M1: MORE DRAWER OPENS CLEAR OF MORE - OUTSIDE TAP CLOSES", 20, 354, 1, PHOSPHOR)
    return R


def draw_help_paused():
    R = r6.Renderer(844, 390)
    flight_bg(R, horizon=0.64)
    phone_hud(R)
    # Pause overlay
    rect(R, 0, 0, 844, 390, (0.02, 0.018, 0.016), 0.78)
    txt(R, "PAUSED", 422, 26, 3, IVORY, align="center")
    txt(R, "FLIGHT IS FROZEN. RESUME WHEN READY.", 422, 58, 1, MUTED, align="center")
    # Help / Controls panel
    x, y, w, h = 140, 78, 564, 282
    glass(R, x, y, w, h, a=0.95, bcol=SKY)
    txt(R, "CONTROLS / HELP", x + 24, y + 18, 2, IVORY)
    txt(R, "PAUSED BY HELP", x + w - 24, y + 22, 1, SKY, align="right")
    rows = [
        ("STEER", "W A S D or drag the right pad"),
        ("THROTTLE", "Up / Down or hold THR +/- in manual"),
        ("STAGE", "SPACEBAR or STAGE - separate at target"),
        ("WARP", "Use WARP to coast to the next event"),
        ("PAUSE", "ESC - close Help to resume"),
    ]
    ry = y + 58
    for k, v in rows:
        txt(R, k, x + 24, ry, 1, SAND)
        txt(R, v, x + 150, ry, 1, IVORY)
        ry += 28
    line2d(R, x + 24, y + h - 62, x + w - 24, y + h - 62, HAIRLINE, 1)
    txt(R, "M3: HELP MUST PAUSE FLIGHT. CLOSING HELP RESUMES.", x + 24, y + h - 42, 1, PHOSPHOR)
    btn(R, x + w - 200, y + h - 42, 176, 30, "CLOSE HELP", small=True)
    return R


def draw_touch_lights():
    R = r6.Renderer(844, 390)
    flight_bg(R, horizon=0.64)
    phone_hud(R, banner="LIGHTS ON", show_banner=True, lights=True)
    # Light cones on the vehicle / pad and HUD banner glow.
    R.glow(400, 210, 90, 46, (1.0, 0.82, 0.5), 0.28)
    R.glow(422, 330, 60, 20, (1.0, 0.82, 0.5), 0.22)
    txt(R, "M4: TOUCH MORE > LIGHTS TOGGLES LIGHTS - BANNER CONFIRMS", 20, 354, 1, PHOSPHOR)
    return R


def draw_pause_to_settings():
    R = r6.Renderer(1280, 720)
    flight_bg(R, horizon=0.64)
    desktop_hud(R, pro=True)
    rect(R, 0, 0, 1280, 720, (0.02, 0.018, 0.016), 0.80)
    # Pause overlay visible behind settings
    txt(R, "PAUSED", 48, 40, 3, IVORY)
    txt(R, "FLIGHT FROZEN", 48, 82, 1, MUTED)
    x, y, w, h = 280, 58, 720, 604
    glass(R, x, y, w, h, a=0.96, bcol=HAIRLINE)
    txt(R, "SETTINGS", x + 24, y + 18, 2, IVORY)
    txt(R, "FROM PAUSE", x + w - 24, y + 22, 1, MUTED, align="right")
    tabs = ["AUDIO", "VIDEO", "CONTROLS", "ACCESSIBILITY"]
    for i, tab in enumerate(tabs):
        tx, ty, twd, th = x + 24 + i * 166, y + 52, 154, 32
        btn(R, tx, ty, twd, th, tab, small=True, active=(i == 0), primary=False)
        if i == 0:
            rect(R, tx, ty + th - 2, twd, 2, SOLAR)
    # Audio rows
    row = [("MASTER", "80%"), ("MUSIC", "60%"), ("EFFECTS", "75%"), ("MUTE", "OFF")]
    ry = y + 104
    for k, v in row:
        txt(R, k, x + 28, ry, 1, SAND)
        line2d(R, x + 156, ry + 5, x + 470, ry + 5, HAIRLINE, 2)
        dot(R, x + 156 + int(v.rstrip("%")) / 100.0 * 314 if "%" in v else x + 440, ry + 5, 5, SOLAR)
        txt(R, v, x + 500, ry, 1, IVORY, align="right")
        line2d(R, x + 24, ry + 24, x + w - 24, ry + 24, HAIRLINE, 1, 0.6)
        ry += 44
    # Haptics row
    glass(R, x + 24, ry + 4, w - 48, 58, a=0.8)
    txt(R, "HAPTICS", x + 40, ry + 18, 1, IVORY)
    txt(R, "ON", x + 150, ry + 18, 1, PHOSPHOR)
    btn(R, x + w - 196, ry + 14, 150, 40, "TEST", small=True)
    ry += 78
    txt(R, "SIX BUSES: MASTER / MUSIC / SFX / ENGINE / UI / VOICE", x + 24, ry, 1, MUTED)
    txt(R, "MASTER LIMITER -0.3 DB - NO AMBIENCE BUS", x + 24, ry + 18, 1, MUTED)
    txt(R, "M6: ESC FROM PAUSE > SETTINGS RETURNS TO PAUSE", x + 24, y + h - 46, 1, PHOSPHOR)
    btn(R, x + w - 202, y + h - 58, 176, 40, "ESC  BACK TO PAUSE", small=True)
    return R


def draw_builder_esc():
    R = r6.Renderer(1280, 720)
    rect(R, 0, 0, 1280, 720, VOID)
    r6.gradient(R, (0.039, 0.035, 0.031), (0.08, 0.07, 0.06))
    txt(R, "HANGAR / BUILDER", 40, 30, 3, IVORY)
    txt(R, "STACK - PARTS - LIVERY / NOSE / FINS - 0 KR", 40, 64, 1, MUTED)
    # 3D preview viewport panel left/center
    px, py, pw, ph = 40, 96, 760, 540
    rect(R, px, py, pw, ph, (0.03, 0.035, 0.05), 0.96)
    border(R, px, py, pw, ph, HAIRLINE, 1)
    r6.gradient(R, (0.025, 0.03, 0.045), (0.08, 0.09, 0.11))
    # Hangar floor grid
    for i in range(9):
        yy = py + ph - 40 - i * 12
        line2d(R, px + 40, yy, px + pw - 40, yy, HAIRLINE, 1, 0.25)
    # 3D stack from VehicleVisuals hook (same visuals as flight)
    rect(R, px + 270, py + 70, 220, 430, (0.04, 0.045, 0.055), 0.6)
    # Light pool
    R.glow(px + pw * 0.46, py + ph * 0.52, 140, 180, (0.55, 0.70, 1.0), 0.12)
    rocket2d(R, px + pw * 0.46, py + ph - 62, 420, lit=False, scale=1.7, tint=1.05)
    # Hangar labels inside preview
    txt(R, "3D PREVIEW - SAME VEHICLEVISUALS AS FLIGHT", px + 20, py + 18, 1, SKY)
    txt(R, "ORBIT RUNNER - BOOSTER 70 M + SHIP 50 M - BALANCED", px + 20, py + ph - 26, 1, MUTED)
    txt(R, "HANGAR 3D PREVIEW", px + pw - 20, py + 18, 1, MUTED, align="right")
    # Parts / livery panel right
    x, y, w, h = 824, 96, 408, 540
    glass(R, x, y, w, h, a=0.92)
    txt(R, "STACK", x + 18, y + 18, 2, IVORY)
    txt(R, "2 STAGES  /  31 PARTS AVAILABLE", x + 18, y + 44, 1, MUTED)
    rows = [("BOOSTER", "Long Tank + Raptor Cluster (33)"), ("SHIP", "Starship + 3 SL + 3 RVac"),
            ("LIVERY", "Stainless"), ("NOSE", "Ogive 18 m"), ("FINS", "2 fwd + 2 aft")]
    ry = y + 72
    for k, v in rows:
        txt(R, k, x + 18, ry, 1, SAND)
        txt(R, v, x + 124, ry, 1, IVORY)
        line2d(R, x + 18, ry + 20, x + w - 18, ry + 20, HAIRLINE, 1, 0.7)
        ry += 36
    # Part chips preview
    txt(R, "PARTS", x + 18, ry + 8, 1, MUTED)
    chips = ["TANK S", "TANK M", "TANK L", "RAPTOR 33", "SHIP", "OGIVE", "FINS", "LIVERY"]
    for i, c in enumerate(chips):
        btn(R, x + 18 + (i % 4) * 94, ry + 26 + (i // 4) * 42, 86, 36, c, small=True, active=(i == 3))
    btn(R, x + 18, y + h - 74, w - 36, 54, "SAVE STACK", primary=True)
    # Esc annotation
    glass(R, 40, 650, 1192, 46, a=0.9, bcol=SOLAR)
    txt(R, "M7: ESC IN BUILDER CLOSES THE HANGAR AND RETURNS TO THE OPENER SCREEN (TITLE OR MISSION CONTROL). FINAL FIX WITH R9 NOTE.", 60, 668, 1, SOLAR)
    return R


def draw_replay_hints():
    R = r6.Renderer(844, 390)
    flight_bg(R, horizon=0.64)
    phone_hud(R, hint="DRAG THE RIGHT\nPAD TO STEER")
    txt(R, "M9: REPLAY HINTS REFRESHES FRESH STEER TEXT - 8 HINTS - SKIP AVAILABLE", 20, 354, 1, PHOSPHOR)
    return R


def draw_results():
    R = r6.Renderer(1280, 720)
    r6.gradient(R, (0.039, 0.035, 0.031), (0.065, 0.055, 0.045))
    rect(R, 0, 0, 1280, 720, BASE, 0.25)
    # soft Earth horizon at bottom
    r6.earth_limb(R, 1120, 980, 560, alt_km=100, stars=False, sea=(0.02, 0.06, 0.13))
    txt(R, "FLIGHT RESULTS", 64, 42, 1, MUTED)
    txt(R, "MISSION SUCCESS", 64, 64, 4, IVORY)
    txt(R, "EARTH ORBIT 01 - ORBIT STABLE", 64, 112, 1, SAND)
    # Outcome card
    glass(R, 64, 146, 760, 162, a=0.94, bcol=PHOSPHOR)
    txt(R, "OUTCOME", 92, 164, 1, MUTED)
    txt(R, "BOOSTER RECOVERED. STARSHIP IN ORBIT.", 92, 186, 2, IVORY)
    txt(R, "BOTH VEHICLES ARE ACCOUNTED FOR. RESULTS ARE FROZEN.", 92, 220, 1, SAND)
    # Both-vehicle rows
    rows = [("BOOSTER", "SAFE TOUCHDOWN", "Err 1.69 m  /  Fuel 61,214 kg"), ("STARSHIP", "STABLE ORBIT", "100.2 x 99.8 km  /  Hold 2.5 s")]
    ry = 258
    for name, state, detail in rows:
        glass(R, 92, ry, 704, 46, a=0.85)
        dot(R, 114, ry + 23, 5, PHOSPHOR)
        txt(R, name, 132, ry + 16, 1, SAND)
        txt(R, state, 340, ry + 16, 1, PHOSPHOR)
        txt(R, detail, 772, ry + 16, 1, MUTED, align="right")
        ry += 54
    # Stats row
    stats = [("TIME", "00:03:01"), ("APOGEE", "100.2 km"), ("PERIAPSIS", "99.8 km"), ("XP", "+120")]
    sx = 64
    for k, v in stats:
        glass(R, sx, 440, 182, 88, a=0.9)
        txt(R, k, sx + 16, 456, 1, MUTED)
        txt(R, v, sx + 16, 476, 2, IVORY)
        sx += 194
    btn(R, 64, 568, 210, 64, "REPLAY", small=False)
    btn(R, 290, 568, 280, 64, "NEXT MISSION", primary=True)
    txt(R, "ESC  MISSION CONTROL", 64, 652, 1, MUTED)
    # Sequence caption right
    txt(R, "SEQUENCE 3.2 S - 2.5 S HOLD - OUTCOME CARD - STATS - REPLAY / NEXT", 64, 686, 1, MUTED)
    txt(R, "BOTH-VEHICLE RULE KEPT - NO MATH CHANGES - NO EXCLAMATION MARKS", 64, 700, 1, MUTED)
    # Right side sequence timeline
    tx, ty = 880, 172
    glass(R, tx, ty, 336, 380, a=0.9)
    txt(R, "RESULT SEQUENCE", tx + 18, ty + 18, 1, MUTED)
    steps = [("0.0 S", "HOLD OUTCOME CARD", GLASS), ("0.9 S", "FADE IN STATS", SOLAR), ("1.8 S", "SHOW REPLAY / NEXT", SOLAR), ("3.2 S", "SEQUENCE COMPLETE", PHOSPHOR)]
    yy = ty + 54
    for t, label, col in steps:
        txt(R, t, tx + 18, yy, 1, col)
        txt(R, label, tx + 98, yy, 1, IVORY)
        rect(R, tx + 18, yy + 16, 300, 3, HAIRLINE, 0.6)
        yy += 58
    txt(R, "REDUCE MOTION SKIPS", tx + 18, ty + 300, 1, MUTED)
    txt(R, "THE SEQUENCE.", tx + 18, ty + 318, 1, MUTED)
    txt(R, "HOLD 2.5 S BEFORE FREEZE", tx + 18, ty + 344, 1, PHOSPHOR)
    return R


def draw_settings():
    R = r6.Renderer(844, 390)
    r6.gradient(R, (0.039, 0.035, 0.031), (0.06, 0.055, 0.05))
    txt(R, "SETTINGS", 44, 26, 3, IVORY)
    txt(R, "FIRST LIGHT", 44, 58, 1, SOLAR)
    # Tabs across top
    tabs = ["AUDIO", "VIDEO", "CONTROLS", "ACCESSIBILITY"]
    for i, tab in enumerate(tabs):
        tx = 44 + i * 188
        btn(R, tx, 84, 176, 36, tab, small=True, active=(i == 0))
        if i == 0:
            rect(R, tx, 118, 176, 2, SOLAR)
    # Audio tab content compact
    x, y, w, h = 44, 136, 756, 198
    glass(R, x, y, w, h, a=0.94)
    txt(R, "AUDIO", x + 20, y + 16, 2, IVORY)
    txt(R, "MASTER / MUSIC / EFFECTS / MUTE + HAPTICS / TEST", x + w - 20, y + 20, 1, MUTED, align="right")
    rows = [("MASTER", 0.80), ("MUSIC", 0.60), ("EFFECTS", 0.75)]
    ry = y + 54
    for k, v in rows:
        txt(R, k, x + 24, ry, 1, SAND)
        line2d(R, x + 150, ry + 5, x + 470, ry + 5, HAIRLINE, 2)
        dot(R, x + 150 + v * 320, ry + 5, 5, SOLAR)
        txt(R, "%d%%" % int(v * 100), x + 510, ry, 1, IVORY, align="right")
        ry += 30
    txt(R, "MUTE", x + 24, ry, 1, SAND)
    btn(R, x + 150, ry - 6, 90, 28, "OFF", small=True)
    line2d(R, x + 270, ry + 4, x + 270, y + h - 20, HAIRLINE, 1, 0.6)
    txt(R, "HAPTICS", x + 294, ry, 1, SAND)
    txt(R, "ON", x + 420, ry, 1, PHOSPHOR)
    btn(R, x + 520, ry - 6, 120, 28, "TEST", small=True)
    txt(R, "SIX BUSES KEPT - MASTER LIMITER -0.3 DB - NO AMBIENCE BUS", x + 24, y + h - 22, 1, MUTED)
    # Bottom hints
    txt(R, "VIDEO: QUALITY LOW / BALANCED / HIGH - HUD SIMPLE / PRO", 44, 348, 1, MUTED)
    txt(R, "CONTROLS: KEYBOARD / TOUCH REFERENCE", 44, 364, 1, MUTED)
    txt(R, "ACCESSIBILITY: REDUCE MOTION / CAMERA SHAKE / REPLAY HINTS", 420, 348, 1, MUTED)
    txt(R, "HAPTICS ON - TEST REPORTS RESULT", 420, 364, 1, MUTED)
    return R


def draw_map_controls():
    R = r6.Renderer(1280, 720)
    rect(R, 0, 0, 1280, 720, VOID)
    # Star field/earth limb map background
    r6.starfield(R, seed=23, count=360, bright=0.7)
    r6.earth_limb(R, 760, 790, 500, alt_km=100, stars=False, sea=(0.015, 0.06, 0.15))
    # Map orbit: sky ellipse, vessel phosphor, predict solar, target sky dashed
    yy, xx = np.mgrid[0:720, 0:1280].astype(np.float32)
    d = ((xx - 760.0) / 420.0) ** 2 + ((yy - 330.0) / 180.0) ** 2
    img = R.img
    m = (d <= 1.0) & (d >= 0.992)
    img[m] = np.array(SKY, dtype=np.float32)
    d2 = ((xx - 760.0) / 500.0) ** 2 + ((yy - 330.0) / 250.0) ** 2
    m2 = (d2 <= 1.0) & (d2 >= 0.995)
    img[m2] = np.array(HAIRLINE, dtype=np.float32) * 0.9
    # Predicted arc (solar) partial ellipse
    ang = np.linspace(0.2, 2.5, 220)
    for a in ang:
        px, py = 760 + 420 * math.cos(a), 330 + 180 * math.sin(a)
        dot(R, px, py, 1.4, SOLAR)
    # Target arc dashed (sky)
    for a in np.linspace(2.0, 4.0, 120):
        if int(a * 20) % 3 == 0:
            px, py = 760 + 500 * math.cos(a), 330 + 250 * math.sin(a)
            dot(R, px, py, 1.2, SKY, 0.8)
    # Planet body
    dot(R, 760, 330, 46, (0.08, 0.18, 0.34))
    ring(R, 760, 330, 46, SKY, 1, 0.6)
    # Vessel marker
    dot(R, 760 + 420 * math.cos(0.45), 330 + 180 * math.sin(0.45), 5, PHOSPHOR)
    ring(R, 760 + 420 * math.cos(0.45), 330 + 180 * math.sin(0.45), 11, PHOSPHOR, 1, 0.8)
    txt(R, "ORBIT MAP", 40, 32, 3, IVORY)
    txt(R, "EARTH ORBIT 01 - 100 KM TARGET - R5 CONTROLS RESTYLED TO FIRST LIGHT", 40, 66, 1, MUTED)
    txt(R, "ORBIT", 1180, 190, 1, SKY, align="right")
    txt(R, "VESSEL", 1180, 208, 1, PHOSPHOR, align="right")
    txt(R, "PREDICT", 1180, 226, 1, SOLAR, align="right")
    # Map control panel right (22 buttons from R5, labels kept)
    x, y, w, h = 900, 96, 340, 548
    glass(R, x, y, w, h, a=0.92)
    txt(R, "MAP CONTROLS", x + 18, y + 16, 1, MUTED)
    # R5 warp ladder and physics display (labels unchanged)
    txt(R, "WARP", x + 18, y + 42, 1, SAND)
    txt(R, "1X  10X  100X  1KX  10KX  100KX  1MX", x + 18, y + 58, 1, SOLAR)
    txt(R, "PHYSICS  1X / 2X / 4X", x + 18, y + 78, 1, MUTED)
    txt(R, "AUTO-STOP: EVENT -10 S - NODE - DUR/2", x + 18, y + 94, 1, MUTED)
    btns = ["WARP-", "WARP+", "STOP", "WARP NODE", "TIER", "ZOOM IN", "ZOOM OUT", "APSIS", "TARGET",
            "PLAN", "CIRC", "DEORBIT", "EXECUTE", "BACK", "CENTRE",
            "-100", "-10", "-1", "+1", "+10", "+100", "CANCEL"]
    bw, bh, g = 148, 32, 4
    by = y + 122
    for i, lab in enumerate(btns):
        col = i % 2
        row = i // 2
        bx = x + 18 + col * (bw + g)
        byy = by + row * (bh + g)
        primary = lab == "EXECUTE"
        active = lab in ("WARP+", "PLAN")
        btn(R, bx, byy, bw, bh, lab, small=True, primary=primary, active=active)
    txt(R, "R5 WARP LADDER / PHYSICS / AUTO-STOP / LABELS UNCHANGED - SKIN ONLY", 40, 686, 1, PHOSPHOR)
    return R


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    scenes = [
        ("title_first_light_1280x720.png", draw_title),
        ("mission_control_1280x720.png", draw_mission_control),
        ("hud_simple_phone_844x390.png", draw_hud_simple_phone),
        ("hud_pro_desktop_1280x720.png", lambda: draw_hud_pro(1280, 720)),
        ("hud_pro_desktop_1565x720.png", lambda: draw_hud_pro(1565, 720)),
        ("more_drawer_phone_844x390.png", draw_more_drawer),
        ("help_paused_phone_844x390.png", draw_help_paused),
        ("touch_lights_phone_844x390.png", draw_touch_lights),
        ("pause_to_settings_1280x720.png", draw_pause_to_settings),
        ("builder_esc_1280x720.png", draw_builder_esc),
        ("replay_hints_phone_844x390.png", draw_replay_hints),
        ("results_1280x720.png", draw_results),
        ("settings_844x390.png", draw_settings),
        ("map_controls_1280x720.png", draw_map_controls),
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
