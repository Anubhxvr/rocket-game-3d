#!/usr/bin/env python3
"""Round 11 offline part thumbnails: 31 transparent 256x256 PNGs (30 design
parts + the stainless livery alias) rendered with numpy from PartCatalog data.

No PIL/OpenCV/network; 4x supersampling with premultiplied alpha. Run:
  python3 tools/render_round11_thumbnails.py
"""
import math
import os
import re
import struct
import zlib
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CATALOG = os.path.join(ROOT, "scripts", "part_catalog.gd")
OUT_DIR = os.path.join(ROOT, "assets", "ui", "parts")
SIZE = 256
SS = 4
W = SIZE * SS
H = SIZE * SS

IVORY = np.array([0.957, 0.933, 0.894], dtype=np.float32)
SOLAR = np.array([1.0, 0.706, 0.329], dtype=np.float32)
STEEL_LIGHT = np.array([0.72, 0.75, 0.80], dtype=np.float32)
STEEL_MID = np.array([0.50, 0.53, 0.58], dtype=np.float32)
STEEL_DARK = np.array([0.20, 0.22, 0.26], dtype=np.float32)


def write_png_rgba(path, rgba):
    a = np.clip(rgba, 0.0, 1.0)
    a = (a * 255.0 + 0.5).astype(np.uint8)
    h, w, _ = a.shape
    raw = b"".join(b"\x00" + a[y].tobytes() for y in range(h))

    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)

    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 7)) + chunk(b"IEND", b"")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(png)
    return len(png)


# ---------------------------------------------------------------- catalog parse

def _parse_color(s):
    m = re.search(r"Color\(([^)]+)\)", s)
    if not m:
        return np.array([0.7, 0.72, 0.76], dtype=np.float32)
    parts = [float(p.strip()) for p in m.group(1).split(",")[:3]]
    return np.clip(np.array(parts, dtype=np.float32), 0.0, 1.0)


def parse_catalog():
    text = open(CATALOG, encoding="utf-8").read()
    cats = ["booster_engine", "booster_tank", "ship_engine", "ship_tank", "nose", "fins", "livery"]
    parts = []
    for cat in cats:
        marker = '"%s": [' % cat
        start = text.find(marker)
        if start < 0:
            continue
        end = text.find("\n\t],", start)
        block = text[start:end]
        # Each part is a top-level dict with one line of id/name/category/color etc.
        for m in re.finditer(r"\{\s*\"id\": \"([^\"]+)\",(.*?)\n\t\t\},", block, re.S):
            pid = m.group(1)
            body = m.group(2)
            name_m = re.search(r'"name": "([^"]+)"', body)
            color_m = re.search(r'"color": (Color\([^)]*\))', body)
            prim_m = re.search(r'"primary_color": (Color\([^)]*\))', body)
            sec_m = re.search(r'"secondary_color": (Color\([^)]*\))', body)
            length_m = re.search(r'"length_m": ([0-9.]+)', body)
            mass_m = re.search(r'"mass_kg": ([0-9.]+)', body)
            fuel_m = re.search(r'"propellant_kg": ([0-9.]+)', body)
            parts.append({
                "id": pid,
                "category": cat,
                "name": name_m.group(1) if name_m else pid.replace("_", " ").title(),
                "color": _parse_color(color_m.group(1)) if color_m else np.array([0.7, 0.72, 0.76], dtype=np.float32),
                "primary": _parse_color(prim_m.group(1)) if prim_m else None,
                "secondary": _parse_color(sec_m.group(1)) if sec_m else None,
                "length": float(length_m.group(1)) if length_m else 1.0,
                "mass": float(mass_m.group(1)) if mass_m else 1.0,
                "fuel": float(fuel_m.group(1)) if fuel_m else 0.0,
            })
    return parts


# ---------------------------------------------------------------- tiny raster

class Layer:
    def __init__(self):
        yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
        self.X = (xx + 0.5) / W * 2.0 - 1.0
        self.Y = (yy + 0.5) / H * 2.0 - 1.0
        self.C = np.zeros((H, W, 3), dtype=np.float32)   # premultiplied
        self.A = np.zeros((H, W), dtype=np.float32)

    def paint(self, mask, color, shade=1.0):
        m = np.clip(mask, 0.0, 1.0).astype(np.float32)
        col = np.asarray(color, dtype=np.float32)
        if np.ndim(shade) > 0:
            col = col[None, None, :] * np.asarray(shade, dtype=np.float32)[..., None]
        else:
            col = col * float(shade)
        col = np.clip(col, 0.0, 1.2)
        self.C = self.C * (1.0 - m[..., None]) + col * m[..., None]
        self.A = self.A * (1.0 - m) + m

    def result(self):
        # Unpremultiply then box-downsample SSxSS for clean RGBA edges.
        a = self.A
        rgb = self.C / np.maximum(a[..., None], 1e-5)
        rgba = np.concatenate([rgb, a[..., None]], axis=-1)
        rgba = rgba.reshape(SIZE, SS, SIZE, SS, 4).mean(axis=(1, 3))
        rgba[..., 3] = np.clip(rgba[..., 3], 0.0, 1.0)
        rgba[rgba[..., 3] < 0.004] = 0.0
        return np.clip(rgba, 0.0, 1.0)


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def poly_mask(layer, pts):
    """Convex polygon coverage using half-planes (points may be clockwise)."""
    X, Y = layer.X, layer.Y
    p = np.asarray(pts, dtype=np.float32)
    area = 0.0
    for i in range(len(p)):
        x1, y1 = p[i]
        x2, y2 = p[(i + 1) % len(p)]
        area += x1 * y2 - x2 * y1
    sign = 1.0 if area > 0 else -1.0
    inside = np.ones_like(X, dtype=bool)
    for i in range(len(p)):
        x1, y1 = p[i]
        x2, y2 = p[(i + 1) % len(p)]
        ex, ey = x2 - x1, y2 - y1
        cross = (X - x1) * ey - (Y - y1) * ex
        inside &= (sign * cross) <= 0.0
    return inside.astype(np.float32)


def rounded_rect_mask(layer, cx, cy, halfw, halfh, radius):
    x, y = layer.X, layer.Y
    qx = np.abs(x - cx) - (halfw - radius)
    qy = np.abs(y - cy) - (halfh - radius)
    outside = np.sqrt(np.maximum(qx, 0.0) ** 2 + np.maximum(qy, 0.0) ** 2)
    sdf = outside + np.minimum(np.maximum(qx, qy), 0.0) - radius
    return (sdf <= 0.0).astype(np.float32)


def circ_mask(layer, cx, cy, r):
    return (((layer.X - cx) ** 2 + (layer.Y - cy) ** 2) <= r * r).astype(np.float32)


def cylinder_shade(layer, cx, halfw):
    hx = np.clip((layer.X - cx) / max(halfw, 1e-4), -1.2, 1.2)
    body = 0.42 + 0.56 * np.exp(-((hx + 0.30) / 0.68) ** 2)
    spec = 0.36 * np.exp(-((hx + 0.44) / 0.13) ** 2)
    rim = -0.22 * smoothstep(0.55, 1.05, hx)
    return np.clip(body + spec + rim, 0.08, 1.25)


def paint_cylinder(layer, color, cx, y0, y1, halfw, cap=None, bands=()):
    if cap is None:
        cap = min(halfw, (y1 - y0) * 0.25)
    m = rounded_rect_mask(layer, cx, (y0 + y1) * 0.5, halfw, (y1 - y0) * 0.5, cap)
    shade = cylinder_shade(layer, cx, halfw)
    layer.paint(m, color, shade)
    # Top/bottom soft cap darkening (coverage mask, not a full-mask shade).
    yy = layer.Y
    edge = np.exp(-((yy - y0) / 0.045) ** 2) * 0.20 + np.exp(-((yy - y1) / 0.045) ** 2) * 0.28
    layer.paint(m * np.clip(edge * 2.4, 0.0, 0.55), np.array([0.05, 0.05, 0.06], dtype=np.float32), 0.95)
    # Panel seams / bands.
    for by, thick, col, alpha in bands:
        bm = m * (np.abs(yy - by) <= thick).astype(np.float32)
        layer.paint(bm, np.asarray(col, dtype=np.float32), alpha)
    # Vertical highlight line.
    hl = m * np.exp(-((layer.X - (cx - halfw * 0.42)) / 0.030) ** 2)
    layer.paint(hl, IVORY, 0.16)
    # Edge outline for definition on dark glass.
    edge_m = m * (1.0 - rounded_rect_mask(layer, cx, (y0 + y1) * 0.5, halfw - 0.022, (y1 - y0) * 0.5 - 0.022, max(0.01, cap - 0.02)))
    layer.paint(edge_m, np.array([0.04, 0.045, 0.055], dtype=np.float32), 0.55)


def paint_soft_shadow(layer, cx=0.0, cy=0.76, rx=0.56, ry=0.075, alpha=0.22):
    d = ((layer.X - cx) / rx) ** 2 + ((layer.Y - cy) / ry) ** 2
    layer.paint(np.exp(-d * 1.8) * alpha, np.array([0.02, 0.02, 0.03], dtype=np.float32), 0.8)


# ---------------------------------------------------------------- part painters

def draw_engine(layer, part):
    cat = part["category"]
    base = part["color"]
    name = part["name"]
    num_m = re.search(r"(\d+)", name)
    num = int(num_m.group(1)) if num_m else 3
    if num <= 1:
        bells = [(0.0, 0.70, 0.24)]
    elif num <= 9:
        bells = [(-0.30, 0.66, 0.15), (0.30, 0.66, 0.15), (0.0, 0.50, 0.16)] if cat == "booster_engine" else [(-0.28, 0.66, 0.16), (0.28, 0.66, 0.16), (0.0, 0.46, 0.18)]
    elif num <= 24:
        bells = [(-0.36, 0.64, 0.125), (0.0, 0.64, 0.125), (0.36, 0.64, 0.125), (-0.19, 0.46, 0.135), (0.19, 0.46, 0.135)]
    else:
        bells = [(-0.40, 0.66, 0.112), (-0.14, 0.66, 0.112), (0.14, 0.66, 0.112), (0.40, 0.66, 0.112),
                 (-0.27, 0.48, 0.118), (0.0, 0.48, 0.118), (0.27, 0.48, 0.118)]
    # Mount ring / thrust structure at top; bells hang directly from it.
    top_plate = rounded_rect_mask(layer, 0.0, -0.53, 0.48 if cat == "booster_engine" else 0.38, 0.075, 0.07)
    layer.paint(top_plate, np.clip(base * 0.62 + 0.16, 0.0, 0.72), cylinder_shade(layer, 0.0, 0.48))
    ring = rounded_rect_mask(layer, 0.0, -0.43, 0.44 if cat == "booster_engine" else 0.34, 0.050, 0.04)
    layer.paint(ring, STEEL_MID, 0.88)
    # Throat/manifold band linking every nozzle to the mounting ring.
    manifold = rounded_rect_mask(layer, 0.0, -0.34, 0.36 if cat == "booster_engine" else 0.28, 0.085, 0.04)
    layer.paint(manifold, np.clip(base * 0.75 + 0.14, 0.0, 0.72), cylinder_shade(layer, 0.0, 0.36))
    for bx, y_bot, bh in bells:
        top_half = bh * 0.42
        bot_half = bh
        y_top = -0.43
        t = np.clip((layer.Y - y_top) / max(y_bot - y_top, 1e-4), 0.0, 1.0)
        half_at_y = top_half + (bot_half - top_half) * (t ** 0.85)
        bell = ((np.abs(layer.X - bx) <= half_at_y) & (layer.Y >= y_top) & (layer.Y <= y_bot + 0.04)).astype(np.float32)
        # Rounded nozzle exit.
        exit_mask = ((((layer.X - bx) / max(bot_half, 1e-4)) ** 2 + ((layer.Y - (y_bot + 0.04)) / 0.055) ** 2) <= 1.0).astype(np.float32)
        bell = np.maximum(bell, exit_mask)
        base_col = np.clip(base * 0.72 + 0.16, 0.0, 0.7)
        shade = cylinder_shade(layer, bx, bot_half) * (0.72 + 0.42 * (1.0 - t))
        layer.paint(bell, base_col, shade)
        # Nozzle ribs.
        for u in (-0.45, 0.0, 0.45):
            rib = bell * np.exp(-((layer.X - (bx + u * half_at_y)) / 0.018) ** 2)
            layer.paint(rib, STEEL_DARK, 0.40)
        # Dark inside lip plus warm inner glow rim.
        lip = exit_mask * (0.55 + 0.45 * smoothstep(y_bot - 0.10, y_bot + 0.05, layer.Y))
        layer.paint(lip, np.array([0.05, 0.045, 0.045], dtype=np.float32), 0.82)
        glow = exit_mask * np.clip(1.0 - np.abs(layer.X - bx) / max(bot_half, 1e-4), 0.0, 1.0) ** 2
        glow *= smoothstep(y_bot - 0.08, y_bot + 0.02, layer.Y)
        layer.paint(glow * 0.55, SOLAR, 0.95)
        # Highlight on the upper bell throat.
        hl = bell * np.exp(-((layer.X - (bx - bot_half * 0.38)) / 0.035) ** 2) * (1.0 - t * 0.6)
        layer.paint(hl, IVORY, 0.20)
    # Small plumbing / actuator boxes.
    for sx in (-0.22, 0.22):
        box = rounded_rect_mask(layer, sx, -0.29, 0.07, 0.055, 0.02)
        layer.paint(box, STEEL_MID, 0.70)
        layer.paint(box * 0.45, STEEL_DARK, 0.55)


def draw_tank(layer, part):
    cat = part["category"]
    color = part["color"]
    booster = cat == "booster_tank"
    # Longer tanks read taller; keep a clear silhouette inside the 256 box.
    if booster:
        y0, y1, halfw, cx = -0.76, 0.74, 0.27, 0.0
    else:
        length_scale = min(1.0, max(0.45, part["length"] / 50.0))
        y0 = -0.72 + (1.0 - length_scale) * 0.22
        y1 = 0.74
        halfw, cx = 0.245, 0.0
    bands = [
        (y0 + (y1 - y0) * 0.14, 0.022, np.array([0.10, 0.10, 0.12], dtype=np.float32), 0.50),
        (y0 + (y1 - y0) * 0.50, 0.030, np.array([0.12, 0.11, 0.10], dtype=np.float32), 0.56),
        (y0 + (y1 - y0) * 0.87, 0.024, np.array([0.10, 0.10, 0.12], dtype=np.float32), 0.48),
    ]
    paint_cylinder(layer, color, cx, y0, y1, halfw, bands=bands)
    # Accent stripe / weld plates.
    stripe_x = cx - halfw * 0.70
    stripe = rounded_rect_mask(layer, stripe_x, (y0 + y1) * 0.5 + (y1 - y0) * 0.11, 0.034, (y1 - y0) * 0.085, 0.01)
    layer.paint(stripe, SOLAR, 0.90)
    if booster:
        # Grid-fin mounting pads on the shoulder.
        for sx in (-halfw * 0.93, halfw * 0.93):
            pad = rounded_rect_mask(layer, sx, y0 + 0.20, 0.055, 0.11, 0.018)
            layer.paint(pad, STEEL_DARK, 0.85)
            layer.paint(pad * 0.40, SOLAR, 0.55)
    else:
        # Small tank ID tick marks on the right shoulder.
        for i in range(3):
            tick = rounded_rect_mask(layer, cx + halfw * 0.55, y0 + 0.20 + i * 0.075, 0.055, 0.014, 0.006)
            layer.paint(tick, STEEL_DARK, 0.55)


def draw_nose(layer, part):
    pid = part["id"]
    color = part["color"]
    base_y = 0.66
    if pid == "needle_nose":
        tip_y, base_w, power, cap_exp, base_x = -0.80, 0.25, 1.35, 1.0, 0.0
    elif pid == "cargo_blunt":
        tip_y, base_w, power, cap_exp, base_x = -0.56, 0.39, 2.6, 0.62, 0.0
    elif pid == "orbital_cap":
        tip_y, base_w, power, cap_exp, base_x = -0.46, 0.36, 1.9, 0.70, 0.0
    else:
        tip_y, base_w, power, cap_exp, base_x = -0.80, 0.30, 1.75, 0.74, 0.0
    t = np.clip((base_y - layer.Y) / max(base_y - tip_y, 1e-4), 0.0, 1.0)
    y_ok = (layer.Y <= base_y) & (layer.Y >= tip_y)
    half_at_y = base_w * np.power(np.clip(1.0 - np.power(t, power), 0.0, 1.0), cap_exp)
    mask = ((np.abs(layer.X - base_x) <= half_at_y) & y_ok).astype(np.float32)
    shade = cylinder_shade(layer, base_x, base_w) * (0.82 + 0.24 * (1.0 - t))
    layer.paint(mask, color, shade)
    # Heat shield / base ring at the bottom.
    band = mask * ((layer.Y > base_y - 0.16) & (layer.Y <= base_y)).astype(np.float32)
    layer.paint(band, np.array([0.12, 0.12, 0.14], dtype=np.float32), 0.78)
    rim = mask * (np.abs(layer.Y - (base_y - 0.16)) <= 0.018).astype(np.float32)
    layer.paint(rim, IVORY, 0.22)
    # Panel seams along the ogive.
    for frac in (0.34, 0.58):
        yy = base_y - (base_y - tip_y) * frac
        seam = mask * (np.abs(layer.Y - yy) <= 0.011).astype(np.float32)
        layer.paint(seam, STEEL_DARK, 0.42)
    # Highlight along the lit flank.
    hl = mask * np.exp(-(((layer.X - base_x) + half_at_y * 0.42) / 0.035) ** 2)
    layer.paint(hl, IVORY, 0.18)
    # Edge definition.
    edge = mask * (1.0 - (((np.abs(layer.X - base_x) <= np.maximum(half_at_y - 0.022, 0.0)) & y_ok).astype(np.float32)))
    layer.paint(edge, np.array([0.05, 0.055, 0.065], dtype=np.float32), 0.48)


def draw_fins(layer, part):
    pid = part["id"]
    color = part["color"]
    dark = np.clip(color * 0.65 + 0.04, 0.0, 0.5)
    # Central body context strip.
    body_m = rounded_rect_mask(layer, 0.0, 0.05, 0.21, 0.62, 0.12)
    layer.paint(body_m, np.clip(color * 0.5 + 0.22, 0.0, 0.8), cylinder_shade(layer, 0.0, 0.21))
    if pid == "grid_fins":
        # Two grid-fin panels on the upper left/right, lattice openwork.
        for sgn in (-1.0, 1.0):
            cx = sgn * 0.46
            panel = rounded_rect_mask(layer, cx, -0.10, 0.24, 0.34, 0.03)
            frame = panel * (1.0 - rounded_rect_mask(layer, cx, -0.10, 0.185, 0.285, 0.015))
            layer.paint(frame, color, cylinder_shade(layer, cx, 0.24) * 1.15)
            for i in range(-2, 3):
                gx = cx + i * 0.085
                bar = panel * (np.abs(layer.X - gx) <= 0.020).astype(np.float32)
                layer.paint(bar * 0.90, np.clip(color + 0.18, 0.0, 0.9), 0.78)
                gy = -0.10 + i * 0.095
                barh = panel * (np.abs(layer.Y - gy) <= 0.020).astype(np.float32)
                layer.paint(barh * 0.90, np.clip(color + 0.18, 0.0, 0.9), 0.78)
            layer.paint(panel * 0.25, SOLAR, 0.35)
        # Mounting bracket and hinge line on the body.
        for sgn in (-1.0, 1.0):
            hinge = rounded_rect_mask(layer, sgn * 0.22, -0.10, 0.045, 0.11, 0.015)
            layer.paint(hinge, STEEL_MID, 0.8)
        return
    if pid == "delta_fins":
        outline = [(-0.20, -0.30), (-0.72, 0.52), (-0.46, 0.58), (-0.18, 0.34)]
        for sgn in (-1.0, 1.0):
            pts = [(sgn * x, y) for x, y in outline]
            m = poly_mask(layer, pts)
            layer.paint(m, color, 0.62 + 0.45 * np.exp(-((layer.Y - 0.1) / 0.5) ** 2))
            edge = m * (1.0 - poly_mask(layer, [(sgn * (x * 0.90), y * 0.88 + 0.025) for x, y in outline]))
            layer.paint(edge, IVORY, 0.16)
    elif pid == "heavy_fins":
        outline = [(-0.20, -0.42), (-0.78, 0.50), (-0.56, 0.64), (-0.18, 0.46)]
        for sgn in (-1.0, 1.0):
            m = poly_mask(layer, [(sgn * x, y) for x, y in outline])
            layer.paint(m, color, cylinder_shade(layer, sgn * 0.42, 0.42) * 0.95)
            rib = m * (np.abs((layer.Y - 0.05) - (layer.X * sgn) * 0.55) <= 0.026).astype(np.float32)
            layer.paint(rib, IVORY, 0.16)
            edge = m * (1.0 - poly_mask(layer, [(sgn * (x * 0.90), y * 0.89 + 0.02) for x, y in outline]))
            layer.paint(edge, SOLAR * 0.72, 0.45)
    elif pid == "stub_fins":
        outline = [(-0.19, 0.08), (-0.62, 0.34), (-0.52, 0.50), (-0.18, 0.38)]
        for sgn in (-1.0, 1.0):
            m = poly_mask(layer, [(sgn * x, y) for x, y in outline])
            layer.paint(m, color, 0.75 + 0.3 * np.exp(-((layer.Y - 0.3) / 0.25) ** 2))
            edge = m * (1.0 - poly_mask(layer, [(sgn * (x * 0.89), y * 0.87 + 0.03) for x, y in outline]))
            layer.paint(edge, IVORY, 0.15)
    else:
        # Default swept fin pair.
        outline = [(-0.20, -0.36), (-0.70, 0.42), (-0.50, 0.58), (-0.18, 0.42)]
        for sgn in (-1.0, 1.0):
            m = poly_mask(layer, [(sgn * x, y) for x, y in outline])
            layer.paint(m, color, 0.68 + 0.38 * np.exp(-((layer.Y - 0.12) / 0.42) ** 2))
            edge = m * (1.0 - poly_mask(layer, [(sgn * (x * 0.90), y * 0.89 + 0.02) for x, y in outline]))
            layer.paint(edge, IVORY, 0.15)
    # Root mounting flange on the body.
    for sgn in (-1.0, 1.0):
        flange = rounded_rect_mask(layer, sgn * 0.20, 0.05, 0.045, 0.22, 0.02)
        layer.paint(flange, STEEL_MID, 0.7)


def draw_livery(layer, part):
    primary = part["primary"] if part["primary"] is not None else part["color"]
    secondary = part["secondary"] if part["secondary"] is not None else np.array([0.15, 0.15, 0.18], dtype=np.float32)
    # Sleek ship silhouette with livery bands and paint swatches.
    nose_pts = [(-0.24, -0.34), (0.24, -0.34), (0.0, -0.86)]
    layer.paint(poly_mask(layer, nose_pts), primary, cylinder_shade(layer, 0.0, 0.24))
    paint_cylinder(layer, primary, 0.0, -0.34, 0.60, 0.24, cap=0.07, bands=[
        (-0.10, 0.040, secondary, 0.92),
        (0.08, 0.022, SOLAR, 0.75),
        (0.36, 0.032, secondary, 0.85),
    ])
    # Fins in secondary paint.
    for sgn in (-1.0, 1.0):
        fin = [(sgn * 0.22, 0.26), (sgn * 0.54, 0.56), (sgn * 0.42, 0.66), (sgn * 0.22, 0.54)]
        layer.paint(poly_mask(layer, fin), secondary, 0.85)
    # Nose tip and heat-shield collar in secondary paint.
    tip = poly_mask(layer, [(-0.10, -0.66), (0.10, -0.66), (0.0, -0.86)])
    layer.paint(tip, secondary, 0.95)
    # Soft radial paint swatches at lower right/left.
    sw1 = circ_mask(layer, -0.54, 0.64, 0.15)
    sw2 = circ_mask(layer, 0.54, 0.64, 0.15)
    layer.paint(sw1, primary, 0.95)
    layer.paint(sw2, secondary, 0.95)
    ring1 = circ_mask(layer, -0.54, 0.64, 0.15) * (1.0 - circ_mask(layer, -0.54, 0.64, 0.118))
    ring2 = circ_mask(layer, 0.54, 0.64, 0.15) * (1.0 - circ_mask(layer, 0.54, 0.64, 0.118))
    layer.paint(ring1, IVORY, 0.42)
    layer.paint(ring2, IVORY, 0.42)


PAINTERS = {
    "booster_engine": draw_engine,
    "ship_engine": draw_engine,
    "booster_tank": draw_tank,
    "ship_tank": draw_tank,
    "nose": draw_nose,
    "fins": draw_fins,
    "livery": draw_livery,
}


def main():
    parts = parse_catalog()
    os.makedirs(OUT_DIR, exist_ok=True)
    if len(parts) < 30:
        raise SystemExit("Catalog parse failed: found %d parts" % len(parts))
    total = 0
    for part in parts:
        layer = Layer()
        paint_soft_shadow(layer)
        PAINTERS[part["category"]](layer, part)
        rgba = layer.result()
        path = os.path.join(OUT_DIR, part["id"] + ".png")
        total += write_png_rgba(path, rgba)
        print("THUMB", part["id"], part["category"], "256x256", os.path.getsize(path))
    print("THUMBNAILS", len(parts), "files", total, "bytes", OUT_DIR)


if __name__ == "__main__":
    main()
