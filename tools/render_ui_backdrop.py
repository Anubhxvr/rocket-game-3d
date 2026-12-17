#!/usr/bin/env python3
"""Round 11 offline UI backdrop generator (baked blurred Earth, no runtime blur).

No display, browser, GPU or image libraries (PIL/OpenCV) are available in this
VM. This script composes the Earth-from-orbit plate with numpy in linear float
space, blurs it offline with separable box passes, applies the warm #0A0908
vignette and writes raw PNGs to tools/_ui_bg_tmp/. A small Godot tool script
(tools/encode_ui_images.gd) then encodes lossy WebP at quality 0.85.

Run:
  python3 tools/render_ui_backdrop.py
  /tmp/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --path . --script tools/encode_ui_images.gd
"""
import math
import os
import struct
import sys
import zlib
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TMP_DIR = os.path.join(ROOT, "tools", "_ui_bg_tmp")
OUT_DIR = os.path.join(ROOT, "assets", "ui")

# First Light palette anchors.
VOID = np.array([0.039, 0.035, 0.031], dtype=np.float32)      # #0A0908
SOLAR = np.array([1.0, 0.706, 0.329], dtype=np.float32)       # #FFB454
SKY = np.array([0.561, 0.780, 0.910], dtype=np.float32)       # #8FC7E8
IVORY = np.array([0.957, 0.933, 0.894], dtype=np.float32)     # #F4EEE4


def write_png_rgb(path, img):
    a = np.clip(img, 0.0, 1.0)
    a = (a * 255.0 + 0.5).astype(np.uint8)
    h, w, _ = a.shape
    raw = b"".join(b"\x00" + a[y].tobytes() for y in range(h))

    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)

    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b"")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(png)
    return len(png)


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def box_blur_axis(a, r, axis):
    if r <= 0:
        return a
    a = np.moveaxis(a, axis, 0)
    pad = np.concatenate([np.repeat(a[:1], r, axis=0), a, np.repeat(a[-1:], r, axis=0)], axis=0)
    cs = np.cumsum(pad, axis=0, dtype=np.float32)
    cs = np.concatenate([np.zeros_like(cs[:1]), cs], axis=0)
    out = (cs[2 * r + 1:] - cs[:-(2 * r + 1)]) / float(2 * r + 1)
    return np.moveaxis(out, 0, axis)


def blur_offline(img, radius):
    out = img.astype(np.float32)
    for _ in range(3):
        out = box_blur_axis(out, radius, 1)
        out = box_blur_axis(out, radius, 0)
    return out


def make_stars(w, h, phone=False):
    rng = np.random.default_rng(1117 if not phone else 1118)
    stars = np.zeros((h, w), dtype=np.float32)
    count = 150 if w >= 1700 else 110
    for _ in range(count):
        sx = int(rng.uniform(0.02, 0.98) * w)
        sy = int(rng.uniform(0.02, 0.52 if not phone else 0.32) * h)
        br = float(rng.uniform(0.18, 0.85))
        stars[sy, sx] = max(stars[sy, sx], br)
    # Tiny 1px points are too harsh on a blurred plate: soften slightly.
    stars = box_blur_axis(box_blur_axis(stars, 1, 1), 1, 0)
    return stars


def render_backdrop(w, h, phone=False):
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    u = (xx + 0.5) / float(w)
    v = (yy + 0.5) / float(h)

    # Deep space base: warm #0A0908 with a faint cool cast away from Earth.
    space = np.empty((h, w, 3), dtype=np.float32)
    cool = smoothstep(0.0, 0.9, 1.0 - v)
    space[..., 0] = 0.018 + 0.012 * cool
    space[..., 1] = 0.021 + 0.018 * cool
    space[..., 2] = 0.025 + 0.032 * cool
    stars = make_stars(w, h, phone)
    space += stars[..., None] * np.array([0.78, 0.84, 0.95], dtype=np.float32) * 0.55

    # Earth geometry: horizon sits in the lower half, lit limb arcs across it.
    if phone:
        cx, cy, R = 0.58 * w, 1.56 * h, 1.00 * h
    else:
        cx, cy, R = 0.66 * w, 1.44 * h, 1.04 * h
    nx = (xx + 0.5 - cx) / R
    ny = (yy + 0.5 - cy) / R
    r2 = nx * nx + ny * ny
    r = np.sqrt(r2)
    inside = r2 <= 1.0
    nz = np.sqrt(np.clip(1.0 - r2, 0.0, 1.0))

    # Visible hemisphere, slightly rotated so continents and swirls read well.
    px = nx * 0.93 + nz * 0.37
    py = ny
    pz = -nx * 0.37 + nz * 0.93

    # Blue marble: deep ocean, shallow shelves near coasts, green/sand land.
    shelf = smoothstep(0.18, 0.50, np.sin(px * 4.2 + 0.3) * np.cos(py * 3.7 - 0.5) * 0.5 + 0.5)
    ocean = np.stack([
        0.010 + 0.022 * shelf,
        0.045 + 0.075 * shelf,
        0.115 + 0.130 * shelf,
    ], axis=-1).astype(np.float32)

    cont = (np.sin(px * 3.15 + 0.55) * np.cos(py * 2.65 - 0.85)
            + 0.55 * np.sin(px * 6.9 + py * 4.2 + 0.4)
            + 0.34 * np.sin(px * 12.7 - py * 10.3 + 1.3)
            + 0.20 * np.cos(px * 21.0 + py * 16.5 - 0.7))
    land_mask = smoothstep(0.28, 0.74, cont)
    lvar = 0.5 + 0.5 * np.sin(px * 7.3 - py * 5.6 + 0.7)
    green = np.array([0.055, 0.125, 0.075], dtype=np.float32)
    sand = np.array([0.205, 0.165, 0.095], dtype=np.float32)
    land = green[None, None, :] * (1.0 - lvar[..., None] * 0.55) + sand[None, None, :] * (lvar[..., None] * 0.55)
    surface = ocean * (1.0 - land_mask[..., None]) + land * land_mask[..., None]

    # Cloud swirls: layered sine bands sheared by a slow vortex term.
    swirl = np.sin(py * 5.0 + px * 1.8) * 0.85 + np.sin(px * 4.6 - py * 2.2) * 0.55
    c1 = (np.sin(px * 5.2 + py * 3.1 + swirl * 1.15)
          + 0.62 * np.sin(px * 10.8 - py * 8.9 + 1.1 + swirl * 0.7)
          + 0.36 * np.cos(px * 19.5 + py * 17.2 - 0.4)
          + 0.20 * np.sin(px * 31.0 - py * 27.0 + 2.0))
    cloud_mask = smoothstep(0.34, 1.12, c1)
    cloud_col = np.array([0.78, 0.84, 0.91], dtype=np.float32)[None, None, :]
    surface = surface * (1.0 - cloud_mask[..., None] * 0.72) + cloud_col * (cloud_mask[..., None] * 0.72)

    # Warm sunrise light from upper right: lit limb + soft terminator.
    sun = np.array([0.58, -0.68, 0.45], dtype=np.float32)
    sun /= np.linalg.norm(sun)
    ndl = nx * sun[0] + ny * sun[1] + nz * sun[2]
    day = smoothstep(-0.28, 0.58, ndl)
    twilight = np.exp(-np.square((ndl + 0.06) / 0.24))
    surface_lit = surface * (0.040 + day[..., None] * 1.12)
    # Warm band along the terminator.
    warm_tint = np.array([1.0, 0.56, 0.26], dtype=np.float32)[None, None, :]
    surface_lit = surface_lit * (1.0 - twilight[..., None] * 0.16) + surface_lit * warm_tint * twilight[..., None] * 0.55

    # Night side city lights: sparse warm specks on land.
    rng = np.random.default_rng(2027)
    city_seed = rng.random((h // 3 + 1, w // 3 + 1), dtype=np.float32)
    city_up = np.repeat(np.repeat(city_seed, 3, axis=0), 3, axis=1)[:h, :w]
    night = 1.0 - day
    cities = smoothstep(0.972, 0.996, city_up) * land_mask * night * inside
    surface_lit += cities[..., None] * np.array([1.0, 0.68, 0.34], dtype=np.float32) * 0.85

    # Atmospheric limb glow: blue rim on the day side, warm orange at sunrise.
    rim = np.exp(-np.square((1.0 - nz) / 0.085)) * inside
    rim_col = (np.array([0.20, 0.48, 0.92], dtype=np.float32)[None, None, :] * (0.25 + day[..., None] * 0.95)
               + warm_tint * (twilight[..., None] * 0.85))
    surf = surface_lit + rim_col * rim[..., None] * 1.35

    # Outside halo hugging the limb (warm on the lit side, cool on the night side).
    halo = np.exp(-np.maximum(r - 1.0, 0.0) / 0.050) * (1.0 - inside)
    halo_col = np.array([0.22, 0.48, 0.86], dtype=np.float32)[None, None, :] * 0.42
    halo_warm_base = np.exp(-np.maximum(r - 1.0, 0.0) / 0.085) * (1.0 - inside)
    halo_warm = halo_warm_base[..., None] * (0.45 + day[..., None] * 0.55)
    halo_col = halo_col + warm_tint * halo_warm * 0.62

    col = space.copy()
    col = col * (1.0 - inside[..., None]) + surf * inside[..., None]
    col += halo_col * halo[..., None]

    # Offline blur: one baked plate, no runtime screen blur anywhere.
    base_radius = 1 if w < 1000 else (6 if w < 2000 else 8)
    col = blur_offline(col, base_radius)

    # Darken toward the theme and add a soft #0A0908 vignette; keep the limb warm.
    # Compress the plate toward a calm backdrop so UI panels read cleanly.
    col = np.clip(col, 0.0, 1.4)
    col = col * 0.72 + np.array([0.018, 0.017, 0.016], dtype=np.float32)
    dv = np.sqrt(((u - 0.52) * 1.08) ** 2 + ((v - 0.50) * 1.00) ** 2)
    vig = smoothstep(0.30, 0.92, dv)
    col = col * (1.0 - vig[..., None] * 0.58) + VOID[None, None, :] * (vig[..., None] * 0.58)

    # Dawn warmth behind the menu column (left) and faint film grain.
    glow = np.exp(-np.square((u - 0.18) / 0.36) - np.square((v - 0.42) / 0.44))
    col += glow[..., None] * SOLAR[None, None, :] * 0.065
    rng2 = np.random.default_rng(77)
    grain = (rng2.random((h, w), dtype=np.float32) - 0.5) * 0.010
    col += grain[..., None]

    col = np.clip(col, 0.0, 1.0)
    return col


def main():
    os.makedirs(TMP_DIR, exist_ok=True)
    os.makedirs(OUT_DIR, exist_ok=True)
    jobs = [
        ("earth_backdrop_1920.png", 1920, 1080, False),
        ("earth_backdrop_phone.png", 1748, 804, True),
        ("earth_backdrop_high.png", 2560, 1440, False),
    ]
    for name, w, h, phone in jobs:
        img = render_backdrop(w, h, phone)
        path = os.path.join(TMP_DIR, name)
        size = write_png_rgb(path, img)
        print("RAW", name, f"{w}x{h}", size, path)


if __name__ == "__main__":
    main()
