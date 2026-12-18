#!/usr/bin/env python3
"""Round 16b part 1 offline planet texture generator.

Generates every planet map from code with numpy + Pillow only: no downloads,
no external images, fixed seed per world. Outputs 9 albedo maps, 5 rocky detail
maps, the Earth night map, Saturn and Uranus ring strips, the 4x3 portrait
atlas and assets/planets/manifest.json.

Run:
  python3 tools/render_planet_textures.py
  python3 tools/render_planet_textures.py --out-dir /tmp/planets --ui-dir /tmp/ui
"""
import argparse
import hashlib
import json
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFAULT_OUT = os.path.join(ROOT, "assets", "planets")
DEFAULT_UI = os.path.join(ROOT, "assets", "ui")
ATLAS_NAME = "planet_portraits.webp"
WORLD_ORDER = ["mercury", "venus", "earth", "moon", "mars", "jupiter", "saturn", "uranus", "neptune"]
DETAIL_WORLDS = ["mercury", "venus", "earth", "moon", "mars"]
SEEDS = {w: 1601 + i * 37 for i, w in enumerate(WORLD_ORDER)}
MAP_W, MAP_H = 1024, 512
DETAIL_W, DETAIL_H = 512, 256
RING_W, RING_H = 512, 32
CELL = 192
ATLAS_COLS, ATLAS_ROWS = 4, 3
TARGET_MAP_BYTES = int(2.4 * 1024 * 1024)
HARD_PLANET_BYTES = 3 * 1024 * 1024
ATLAS_LIMIT = 120 * 1024

# Theme-derived palette (matches assets/themes/*.tres colours).
RIM = {
    "mercury": (0.08, 0.08, 0.10),
    "venus": (0.95, 0.75, 0.40),
    "earth": (0.30, 0.60, 1.00),
    "moon": (0.07, 0.07, 0.09),
    "mars": (0.85, 0.62, 0.45),
    "jupiter": (0.90, 0.75, 0.55),
    "saturn": (0.92, 0.82, 0.56),
    "uranus": (0.55, 0.85, 0.95),
    "neptune": (0.35, 0.55, 1.00),
}
ATMO = {
    "mercury": 0.0, "venus": 0.85, "earth": 0.75, "moon": 0.0, "mars": 0.35,
    "jupiter": 0.60, "saturn": 0.55, "uranus": 0.55, "neptune": 0.60,
}


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def value_noise(w, h, fx, fy, seed):
    """Periodic bilinear value noise, rows top to bottom, columns wrap in x."""
    rng = np.random.default_rng(int(seed))
    grid = rng.random((fy, fx), dtype=np.float64)
    xs = (np.arange(w) + 0.5) / w * fx
    ys = (np.arange(h) + 0.5) / h * fy
    ix = np.floor(xs).astype(np.int64)
    iy = np.floor(ys).astype(np.int64)
    tx = xs - ix
    ty = ys - iy
    tx = (tx * tx * (3.0 - 2.0 * tx))[None, :]
    ty = (ty * ty * (3.0 - 2.0 * ty))[:, None]
    ix0 = ix % fx
    ix1 = (ix + 1) % fx
    iy0 = iy % fy
    iy1 = (iy + 1) % fy
    a = grid[iy0[:, None], ix0[None, :]]
    b = grid[iy0[:, None], ix1[None, :]]
    c = grid[iy1[:, None], ix0[None, :]]
    d = grid[iy1[:, None], ix1[None, :]]
    top = a + (b - a) * tx
    bot = c + (d - c) * tx
    return top + (bot - top) * ty


def fbm(w, h, fx, fy, octaves, seed, gain=0.5):
    total = np.zeros((h, w), dtype=np.float64)
    amp_sum = 0.0
    amp = 1.0
    for o in range(octaves):
        total += value_noise(w, h, max(1, int(round(fx * (2 ** o)))), max(1, int(round(fy * (2 ** o)))), seed + o * 7919) * amp
        amp_sum += amp
        amp *= gain
    return total / amp_sum


def grid_uv(w, h):
    u = (np.arange(w) + 0.5) / w
    v = (np.arange(h) + 0.5) / h
    U, V = np.meshgrid(u, v)
    lat = (0.5 - V) * np.pi
    lon = (U - 0.5) * 2.0 * np.pi
    return U, V, lat, lon


def mix(a, b, t):
    t = np.clip(t, 0.0, 1.0)[..., None] if np.ndim(t) == 2 else np.clip(t, 0.0, 1.0)
    return a * (1.0 - t) + b * t


def rgb(c):
    return np.array(c, dtype=np.float64)[None, None, :]


def ellipse_mask(U, V, cu, cv, ru, rv, soft=0.18):
    dx = (np.abs(U - cu))
    dx = np.minimum(dx, 1.0 - dx) / ru
    dy = (V - cv) / rv
    d = np.sqrt(dx * dx + dy * dy)
    return 1.0 - smoothstep(1.0 - soft, 1.0 + soft, d), d


def add_craters(rgb_img, detail, seed, count, strength=1.0, ray_count=6):
    """Add deterministic circular craters (with bright rims and some ray systems)."""
    rng = np.random.default_rng(int(seed) + 909)
    h, w = detail.shape
    for i in range(count):
        cu = rng.random()
        cv = 0.08 + rng.random() * 0.84
        lat = (0.5 - cv) * np.pi
        base_r = 0.004 + (rng.random() ** 3.0) * 0.040
        if i < ray_count:
            base_r *= 1.8
        ru = base_r / max(0.18, np.cos(lat))
        rv = base_r
        x0 = int(max(0, np.floor((cu - ru) * w)))
        x1 = int(min(w, np.ceil((cu + ru) * w) + 1))
        y0 = int(max(0, np.floor((cv - rv) * h)))
        y1 = int(min(h, np.ceil((cv + rv) * h) + 1))
        if x1 <= x0 or y1 <= y0:
            continue
        xs = (np.arange(x0, x1) + 0.5) / w
        ys = (np.arange(y0, y1) + 0.5) / h
        X, Y = np.meshgrid(xs, ys)
        dx = np.abs(X - cu)
        dx = np.minimum(dx, 1.0 - dx) / ru
        dy = (Y - cv) / rv
        d = np.sqrt(dx * dx + dy * dy)
        inner = 1.0 - smoothstep(0.70, 0.95, d)
        rim = np.exp(-((d - 1.0) / 0.13) ** 2)
        halo = np.exp(-((d - 1.0) / 0.42) ** 2)
        sub = rgb_img[y0:y1, x0:x1, :]
        sub *= (1.0 - 0.22 * strength * inner)[..., None]
        sub += (0.16 * strength * rim + 0.04 * strength * halo)[..., None]
        detail[y0:y1, x0:x1] += (-0.30 * inner + 0.24 * rim) * strength
        if i < ray_count:
            ang = (rng.random() - 0.5) * 0.8
            ca, sa = np.cos(ang), np.sin(ang)
            for k in range(5):
                a = rng.random() * np.pi + k * 1.3
                rx = dx * ca - dy * sa
                ry = dx * sa + dy * ca
                line = np.exp(-((rx * np.sin(a) - ry * np.cos(a)) ** 2) * 900.0) * np.exp(-(d / 2.6) ** 2)
                rgb_img[y0:y1, x0:x1, :] += (0.10 * strength * line)[..., None]
                detail[y0:y1, x0:x1] += 0.08 * strength * line


def save_webp(path, arr, lossy=True, quality=85):
    """arr: float RGB/RGBA in 0..1 or uint8 HxWxC."""
    if arr.dtype != np.uint8:
        arr = np.clip(arr * 255.0 + 0.5, 0.0, 255.0).astype(np.uint8)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    im = Image.fromarray(arr)
    if im.mode == "RGBA":
        im.save(path, "WEBP", lossless=not lossy, quality=int(quality), method=6, exact=True)
    else:
        im.save(path, "WEBP", lossless=not lossy, quality=int(quality), method=6)


def image_info(path):
    with Image.open(path) as im:
        return im.width, im.height


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def make_mercury(w, h):
    U, V, lat, lon = grid_uv(w, h)
    s = SEEDS["mercury"]
    base = fbm(w, h, 5, 5, 5, s)
    fine = fbm(w, h, 22, 22, 4, s + 11)
    img = np.zeros((h, w, 3), dtype=np.float64)
    img[:] = rgb((0.54, 0.53, 0.50))
    img = mix(img, rgb((0.37, 0.36, 0.34)), smoothstep(0.42, 0.70, base) * 0.55)
    img = mix(img, rgb((0.68, 0.66, 0.62)), smoothstep(0.58, 0.82, fine) * 0.22)
    detail = (fine - 0.5) * 0.55 + (base - 0.5) * 0.35
    add_craters(img, detail, s, 280, 1.0, 5)
    img *= (0.92 + 0.16 * fbm(w, h, 8, 8, 3, s + 23))[..., None]
    detail = np.clip(0.5 + detail, 0.0, 1.0)
    return np.clip(img, 0, 1), np.repeat(detail[..., None], 3, axis=2)


def make_moon(w, h):
    U, V, lat, lon = grid_uv(w, h)
    s = SEEDS["moon"]
    base = fbm(w, h, 4, 4, 5, s)
    fine = fbm(w, h, 24, 24, 4, s + 13)
    maria = smoothstep(0.50, 0.66, base + 0.10 * np.sin(lon * 2.0 + 0.4) * np.cos(lat * 2.0))
    img = np.zeros((h, w, 3), dtype=np.float64)
    img[:] = rgb((0.62, 0.61, 0.58))
    img = mix(img, rgb((0.33, 0.34, 0.37)), maria * 0.72)
    img = mix(img, rgb((0.74, 0.73, 0.69)), smoothstep(0.55, 0.80, fine) * 0.20)
    detail = (fine - 0.5) * 0.5 + (base - 0.5) * 0.3 - maria * 0.12
    add_craters(img, detail, s, 300, 0.95, 6)
    img *= (0.93 + 0.14 * fbm(w, h, 9, 9, 3, s + 29))[..., None]
    detail = np.clip(0.5 + detail, 0.0, 1.0)
    return np.clip(img, 0, 1), np.repeat(detail[..., None], 3, axis=2)


def make_venus(w, h):
    U, V, lat, lon = grid_uv(w, h)
    s = SEEDS["venus"]
    low = fbm(w, h, 3, 5, 5, s)
    streak = fbm(w, h, 4, 14, 4, s + 17)
    swirl = fbm(w, h, 7, 9, 4, s + 31)
    band = 0.5 + 0.5 * np.sin(lat * 7.0 + (low - 0.5) * 3.0)
    y = smoothstep(0.25, 0.78, 0.42 * band + 0.36 * streak + 0.22 * low)
    img = mix(rgb((0.78, 0.61, 0.36)), rgb((0.97, 0.90, 0.72)), y)
    img = mix(img, rgb((0.96, 0.80, 0.52)), smoothstep(0.55, 0.80, swirl) * 0.35)
    # Subtle dark chevron cloud features.
    chev = np.exp(-((np.abs(((U * 6.0 + V * 1.8 + low * 0.5) % 1.0) - 0.5)) / 0.045) ** 2)
    img *= (1.0 - 0.10 * chev)[..., None]
    img *= (0.94 + 0.10 * low)[..., None]
    detail = np.clip(0.5 + (swirl - 0.5) * 0.55 + (streak - 0.5) * 0.45, 0, 1)
    return np.clip(img, 0, 1), np.repeat(detail[..., None], 3, axis=2)


def earth_land_mask(w, h):
    U, V, lat, lon = grid_uv(w, h)
    s = SEEDS["earth"]
    cont = fbm(w, h, 3, 3, 6, s + 5)
    mid = fbm(w, h, 7, 7, 5, s + 19)
    warp = fbm(w, h, 2, 3, 3, s + 41)
    # Continental shapes: broad low-frequency highs plus a tropical belt bias.
    field = cont * 0.72 + mid * 0.28 + 0.06 * np.cos(lat * 2.2) - 0.05 * np.sin(lat * 4.0 + warp * 3.0)
    land = smoothstep(0.50, 0.535, field)
    elev = np.clip((field - 0.50) / 0.22, 0.0, 1.0)
    return land, elev, cont, mid, lat, lon, s


def make_earth(w, h):
    land, elev, cont, mid, lat, lon, s = earth_land_mask(w, h)
    detail_noise = fbm(w, h, 18, 18, 5, s + 23)
    fine = fbm(w, h, 40, 40, 3, s + 37)
    # Ocean: shallow near coasts, deep away from coasts.
    near_coast = np.clip(cont * 2.0 - 0.86, 0.0, 1.0)
    near_coast = np.minimum(1.0, near_coast * 3.0 + 0.10 * detail_noise)
    ocean = mix(rgb((0.025, 0.11, 0.26)), rgb((0.055, 0.30, 0.43)), near_coast)
    # Land: green lowlands, brown highlands, sand dry belts.
    dry = smoothstep(0.55, 0.80, mid) * np.exp(-((np.abs(lat) - 0.40) / 0.30) ** 2)
    green = mix(rgb((0.13, 0.32, 0.12)), rgb((0.36, 0.43, 0.19)), detail_noise)
    high = mix(green, rgb((0.43, 0.35, 0.24)), smoothstep(0.35, 0.85, elev))
    landcol = mix(high, rgb((0.74, 0.64, 0.44)), dry * 0.55)
    landcol = mix(landcol, rgb((0.62, 0.59, 0.55)), smoothstep(0.72, 0.95, elev) * 0.4)
    img = ocean * (1.0 - land[..., None]) + landcol * land[..., None]
    # Ice caps (north and south) with ragged edges.
    cap_n = smoothstep(0.895, 0.94, (0.5 - (lat / np.pi)) + (detail_noise - 0.5) * 0.05)
    cap_s = smoothstep(0.885, 0.93, (0.5 + (lat / np.pi)) + (detail_noise - 0.5) * 0.06)
    ice = np.clip(cap_n + cap_s, 0.0, 1.0)
    img = mix(img, rgb((0.90, 0.94, 0.97)), ice)
    # Light baked cloud wisps (L1 shells carry most cloud).
    clouds = fbm(w, h, 6, 12, 5, s + 53)
    cloud_mask = smoothstep(0.56, 0.76, clouds) * (0.18 + 0.15 * fbm(w, h, 3, 3, 2, s + 61))
    img = mix(img, rgb((0.94, 0.96, 0.99)), cloud_mask * (1.0 - ice * 0.5))
    img *= (0.95 + 0.09 * fine)[..., None]
    detail = np.clip(0.5 + (detail_noise - 0.5) * 0.7 + (fine - 0.5) * 0.35, 0.0, 1.0)
    # Night map: warm city lights on land only, clustered in mid-latitudes.
    clusters = fbm(w, h, 20, 20, 4, s + 77)
    hotspots = fbm(w, h, 6, 6, 3, s + 83)
    belt = np.exp(-((np.abs(lat) - 0.62) / 0.42) ** 2)
    lights = smoothstep(0.60, 0.78, clusters * 0.62 + hotspots * 0.38) * land * belt
    lights = lights * (0.35 + 0.65 * smoothstep(0.45, 0.85, fine))
    lights *= (1.0 - ice)
    night = np.zeros((h, w, 3), dtype=np.float64)
    night[..., 0] = lights * 1.0
    night[..., 1] = lights * 0.78
    night[..., 2] = lights * 0.42
    night += rgb((0.004, 0.006, 0.012)) * (1.0 - land[..., None])
    return np.clip(img, 0, 1), np.repeat(detail[..., None], 3, axis=2), np.clip(night, 0, 1)


def make_mars(w, h):
    U, V, lat, lon = grid_uv(w, h)
    s = SEEDS["mars"]
    low = fbm(w, h, 3, 4, 6, s)
    mid = fbm(w, h, 10, 10, 5, s + 19)
    fine = fbm(w, h, 30, 30, 4, s + 37)
    base = mix(rgb((0.55, 0.22, 0.10)), rgb((0.78, 0.38, 0.19)), smoothstep(0.25, 0.78, low * 0.45 + mid * 0.35 + 0.25))
    basalt = smoothstep(0.52, 0.68, low * 0.55 + fbm(w, h, 5, 6, 4, s + 43) * 0.45)
    img = mix(base, rgb((0.25, 0.14, 0.11)), basalt * 0.68)
    # Dusty bright plains and canyon-like streaks.
    img = mix(img, rgb((0.82, 0.52, 0.31)), smoothstep(0.58, 0.82, mid) * 0.28)
    canyon = np.exp(-((V - 0.54 - 0.035 * np.sin(U * 22.0 + low * 4.0)) / 0.012) ** 2)
    canyon *= smoothstep(0.30, 0.55, fbm(w, h, 3, 2, 3, s + 59))
    img *= (1.0 - 0.25 * canyon)[..., None]
    # Polar caps: north water/CO2 ice, south residual cap.
    cap_n = smoothstep(0.905, 0.94, (0.5 - V) + (mid - 0.5) * 0.035)
    cap_s = smoothstep(0.925, 0.955, (V - 0.5) + (mid - 0.5) * 0.030)
    caps = np.clip(cap_n + cap_s, 0.0, 1.0)
    img = mix(img, rgb((0.94, 0.91, 0.86)), caps * 0.96)
    detail = (mid - 0.5) * 0.5 + (fine - 0.5) * 0.45
    add_craters(img, detail, s, 80, 0.55, 2)
    img *= (0.92 + 0.15 * fine)[..., None]
    detail = np.clip(0.5 + detail, 0.0, 1.0)
    return np.clip(img, 0, 1), np.repeat(detail[..., None], 3, axis=2)


def make_jupiter(w, h):
    U, V, lat, lon = grid_uv(w, h)
    s = SEEDS["jupiter"]
    turb = fbm(w, h, 5, 18, 5, s)
    turb2 = fbm(w, h, 9, 26, 4, s + 17)
    fine = fbm(w, h, 16, 48, 4, s + 29)
    v = V + (turb - 0.5) * 0.035 + (turb2 - 0.5) * 0.018
    # Zone/belt profile as a sum of latitude bands.
    bands = (
        0.50
        + 0.22 * np.sin(v * np.pi * 17.0 + 0.4)
        + 0.14 * np.sin(v * np.pi * 29.0 + 1.3)
        + 0.10 * np.cos(v * np.pi * 9.0 + 0.2)
        + 0.10 * (turb - 0.5)
    )
    t = np.clip(bands, 0.0, 1.0)
    cream = rgb((0.91, 0.86, 0.74))
    tan = rgb((0.76, 0.57, 0.38))
    rust = rgb((0.62, 0.34, 0.22))
    brown = rgb((0.42, 0.27, 0.20))
    img = mix(rust, tan, smoothstep(0.08, 0.45, t))
    img = mix(img, cream, smoothstep(0.48, 0.86, t))
    img = mix(img, brown, smoothstep(0.30, 0.06, t) * 0.65)
    # Equatorial belt and temperate belts.
    eq = np.exp(-((V - 0.52) / 0.055) ** 2)
    img = mix(img, rgb((0.55, 0.32, 0.22)), eq * 0.45 * (0.5 + 0.5 * turb2))
    # Turbulent swirl streaks along longitude.
    swirl = np.sin(lon * 5.0 + v * 80.0 + turb * 9.0) * 0.5 + 0.5
    img *= (0.93 + 0.10 * swirl * (0.4 + 0.6 * turb2))[..., None]
    # Great Red Spot on the albedo (south tropical belt, u ~ 0.42, v ~ 0.64).
    cu, cv, ru, rv = 0.42, 0.64, 0.105, 0.070
    spot, d = ellipse_mask(U, V, cu, cv, ru, rv, 0.22)
    dx = np.minimum(np.abs(U - cu), 1.0 - np.abs(U - cu)) / ru
    dy = (V - cv) / rv
    ang = np.arctan2(dy, dx)
    swirl_r = 0.5 + 0.5 * np.sin(ang * 2.0 + d * 9.0)
    gcol = mix(rgb((0.62, 0.22, 0.13)), rgb((0.84, 0.40, 0.22)), smoothstep(0.25, 0.85, swirl_r))
    core = 1.0 - smoothstep(0.15, 0.75, d)
    gcol = mix(gcol, rgb((0.72, 0.28, 0.16)), core * 0.55)
    img = mix(img, gcol, spot * 0.96)
    rim = np.exp(-((d - 1.0) / 0.10) ** 2) * (1.0 - smoothstep(0.05, 0.22, np.abs(d - 1.0)))
    img = mix(img, rgb((0.94, 0.84, 0.68)), np.clip(rim, 0, 1) * 0.45)
    # Small white ovals.
    for (ou, ov, ru2, rv2) in [(0.62, 0.72, 0.035, 0.026), (0.18, 0.31, 0.028, 0.020), (0.80, 0.27, 0.022, 0.018)]:
        m, _ = ellipse_mask(U, V, ou, ov, ru2, rv2, 0.35)
        img = mix(img, rgb((0.95, 0.92, 0.85)), m * 0.75)
    # Polar darkening.
    img *= (1.0 - 0.22 * smoothstep(0.78, 1.0, np.abs(lat) / (np.pi * 0.5)))[..., None]
    img *= (0.95 + 0.08 * fine)[..., None]
    return np.clip(img, 0, 1)


def make_saturn(w, h):
    U, V, lat, lon = grid_uv(w, h)
    s = SEEDS["saturn"]
    turb = fbm(w, h, 4, 14, 5, s)
    fine = fbm(w, h, 10, 36, 4, s + 19)
    v = V + (turb - 0.5) * 0.022
    t = 0.5 + 0.18 * np.sin(v * np.pi * 15.0 + 0.2) + 0.10 * np.sin(v * np.pi * 27.0 + 1.1) + 0.08 * (turb - 0.5)
    t = np.clip(t, 0.0, 1.0)
    img = mix(rgb((0.74, 0.64, 0.46)), rgb((0.95, 0.90, 0.76)), smoothstep(0.15, 0.70, t))
    img = mix(img, rgb((0.67, 0.55, 0.37)), smoothstep(0.38, 0.10, t) * 0.55)
    eq = np.exp(-((V - 0.51) / 0.06) ** 2)
    img = mix(img, rgb((0.96, 0.90, 0.70)), eq * 0.35)
    # Very soft storm ovals.
    for (ou, ov, ru, rv) in [(0.66, 0.61, 0.055, 0.022), (0.22, 0.37, 0.045, 0.018), (0.45, 0.73, 0.040, 0.017)]:
        m, _ = ellipse_mask(U, V, ou, ov, ru, rv, 0.45)
        img = mix(img, rgb((0.99, 0.96, 0.86)), m * 0.35)
    img *= (1.0 - 0.16 * smoothstep(0.80, 1.0, np.abs(lat) / (np.pi * 0.5)))[..., None]
    img *= (0.96 + 0.07 * fine)[..., None]
    return np.clip(img, 0, 1)


def make_uranus(w, h):
    U, V, lat, lon = grid_uv(w, h)
    s = SEEDS["uranus"]
    low = fbm(w, h, 3, 3, 4, s)
    fine = fbm(w, h, 10, 20, 3, s + 13)
    band = 0.5 + 0.5 * np.sin(V * np.pi * 11.0 + (low - 0.5) * 1.5)
    img = mix(rgb((0.55, 0.86, 0.89)), rgb((0.66, 0.91, 0.92)), band * 0.55 + 0.30 * low)
    img = mix(img, rgb((0.76, 0.95, 0.95)), np.exp(-((V - 0.54) / 0.10) ** 2) * 0.25)
    # Faint bright polar hood and one small bright cloud.
    img = mix(img, rgb((0.82, 0.97, 0.97)), smoothstep(0.84, 1.0, V) * 0.25)
    cloud, _ = ellipse_mask(U, V, 0.62, 0.34, 0.040, 0.022, 0.40)
    img = mix(img, rgb((0.95, 0.99, 0.99)), cloud * 0.55)
    img *= (0.97 + 0.05 * fine)[..., None]
    return np.clip(img, 0, 1)


def make_neptune(w, h):
    U, V, lat, lon = grid_uv(w, h)
    s = SEEDS["neptune"]
    low = fbm(w, h, 3, 4, 5, s)
    turb = fbm(w, h, 6, 18, 4, s + 17)
    fine = fbm(w, h, 12, 34, 4, s + 29)
    v = V + (turb - 0.5) * 0.03
    band = 0.5 + 0.24 * np.sin(v * np.pi * 12.0 + 0.6) + 0.12 * np.sin(v * np.pi * 21.0 + 1.4) + 0.10 * (turb - 0.5)
    band = np.clip(band, 0.0, 1.0)
    img = mix(rgb((0.16, 0.27, 0.66)), rgb((0.28, 0.44, 0.84)), smoothstep(0.10, 0.65, band))
    img = mix(img, rgb((0.42, 0.60, 0.92)), smoothstep(0.60, 0.92, band) * 0.55)
    img = mix(img, rgb((0.10, 0.19, 0.52)), smoothstep(0.35, 0.08, band) * 0.50)
    # Great Dark Spot on the albedo (u ~ 0.36, v ~ 0.62), oval with faint bright rim.
    cu, cv, ru, rv = 0.36, 0.62, 0.100, 0.060
    spot, d = ellipse_mask(U, V, cu, cv, ru, rv, 0.22)
    img = mix(img, rgb((0.055, 0.105, 0.34)), spot * 0.92)
    rim = np.exp(-((d - 1.0) / 0.11) ** 2)
    img = mix(img, rgb((0.62, 0.76, 0.96)), np.clip(rim, 0, 1) * 0.32)
    # Faint companion cirrus near the spot (L1 shell holds the main streaks).
    stre = np.exp(-((V - 0.55 - 0.012 * np.sin(U * 30.0)) / 0.010) ** 2) * np.exp(-((U - 0.30) / 0.07) ** 2)
    img = mix(img, rgb((0.86, 0.92, 1.0)), stre * 0.55)
    img *= (1.0 - 0.15 * smoothstep(0.84, 1.0, np.abs(lat) / (np.pi * 0.5)))[..., None]
    img *= (0.96 + 0.07 * fine)[..., None]
    return np.clip(img, 0, 1)


def make_saturn_ring(w, h):
    """Radial strip: u=0 inner edge, u=1 outer edge; RGB + alpha."""
    u = (np.arange(w) + 0.5) / w
    rng = np.random.default_rng(SEEDS["saturn"] + 501)
    # Deterministic 1D value noise for ringlets.
    def n1(freq, seed):
        r = np.random.default_rng(seed).random(freq + 1)
        xs = u * freq
        i = np.floor(xs).astype(int)
        f = xs - i
        f = f * f * (3.0 - 2.0 * f)
        return r[i] + (r[i + 1] - r[i]) * f
    ringlets = n1(90, 7001) * 0.55 + n1(23, 7002) * 0.30 + n1(7, 7003) * 0.15
    alpha = np.zeros(w)
    color = np.zeros((w, 3))
    # C ring (faint), B ring (bright), Cassini division, A ring, Encke gap.
    alpha += 0.28 * smoothstep(0.02, 0.08, u) * (1.0 - smoothstep(0.20, 0.25, u))
    alpha += 0.86 * smoothstep(0.24, 0.30, u) * (1.0 - smoothstep(0.56, 0.62, u))
    alpha += 0.58 * smoothstep(0.64, 0.68, u) * (1.0 - smoothstep(0.96, 0.995, u))
    alpha *= (0.72 + 0.38 * ringlets)
    gamma = np.exp(-((u - 0.78) / 0.006) ** 2)
    alpha *= (1.0 - 0.85 * gamma)
    alpha = np.clip(alpha, 0.0, 0.94)
    base = np.stack([0.86 + 0.08 * ringlets, 0.77 + 0.10 * ringlets, 0.60 + 0.12 * ringlets], axis=1)
    color = base
    # Cassini region is slightly grey.
    cass = smoothstep(0.60, 0.62, u) * (1.0 - smoothstep(0.64, 0.66, u))
    color = color * (1.0 - 0.25 * cass[:, None])
    out = np.zeros((h, w, 4))
    out[..., :3] = np.clip(color, 0, 1)[None, :, :]
    out[..., 3] = alpha[None, :]
    return out


def make_uranus_ring(w, h):
    u = (np.arange(w) + 0.5) / w
    def n1(freq, seed):
        r = np.random.default_rng(seed).random(freq + 1)
        xs = u * freq
        i = np.floor(xs).astype(int)
        f = xs - i
        f = f * f * (3.0 - 2.0 * f)
        return r[i] + (r[i + 1] - r[i]) * f
    noise = n1(60, 7101)
    # A thin ring near the outer part of the 1.6-2.0 R annulus.
    alpha = 0.55 * np.exp(-((u - 0.84) / 0.020) ** 2) * (0.65 + 0.35 * noise)
    alpha += 0.18 * np.exp(-((u - 0.80) / 0.008) ** 2)
    alpha = np.clip(alpha, 0.0, 0.70)
    col = np.stack([0.64 + 0.10 * noise, 0.76 + 0.10 * noise, 0.82 + 0.10 * noise], axis=1)
    out = np.zeros((h, w, 4))
    out[..., :3] = np.clip(col, 0, 1)[None, :, :]
    out[..., 3] = alpha[None, :]
    return out


def build_portrait(albedo, world, cell=CELL, ss=2):
    """Orthographic 192x192 sphere render from the albedo, supersampled 2x."""
    n = cell * ss
    yy, xx = np.mgrid[0:n, 0:n]
    x = ((xx + 0.5) / n) * 2.0 - 1.0
    y = 1.0 - ((yy + 0.5) / n) * 2.0
    rr = x * x + y * y
    inside = rr <= 1.0
    z = np.sqrt(np.clip(1.0 - rr, 0.0, 1.0))
    # Slight rotation per world so each portrait shows a different long side.
    rot = {"mercury": 0.0, "venus": 0.4, "earth": -0.35, "moon": 0.25, "mars": 0.15,
           "jupiter": -0.55, "saturn": 0.35, "uranus": -0.2, "neptune": 0.55}[world]
    lon = np.arctan2(x, z) + rot
    lat = np.arcsin(np.clip(y, -1.0, 1.0))
    u = (lon / (2.0 * np.pi) + 0.5) % 1.0
    v = 0.5 - lat / np.pi
    h, w = albedo.shape[:2]
    px = np.clip((u * w).astype(int), 0, w - 1)
    py = np.clip((v * h).astype(int), 0, h - 1)
    col = albedo[py, px, :]
    # Light from upper-left, soft terminator, small ambient fill.
    L = np.array([-0.52, 0.58, 0.63])
    L = L / np.linalg.norm(L)
    ndl = x * L[0] + y * L[1] + z * L[2]
    lit = np.clip(ndl, 0.0, 1.0)
    shade = 0.12 + 0.95 * lit ** 0.8
    out = col * shade[..., None]
    # Subtle atmosphere rim on the lit limb.
    rim = np.clip(1.0 - z, 0.0, 1.0) ** 2.6
    rc = np.array(RIM[world])[None, None, :]
    out = out + rc * (rim * (0.25 + 0.75 * np.clip(ndl + 0.25, 0, 1)) * ATMO[world] * 0.75)[..., None]
    # Alpha with 1-pixel soft edge at 2x supersample.
    r = np.sqrt(np.clip(rr, 0.0, 4.0))
    alpha = np.clip((1.0 - r) * (n * 0.5), 0.0, 1.0)
    rgba = np.concatenate([np.clip(out, 0, 1), alpha[..., None]], axis=2)
    # Box downsample ss x ss.
    rgba = rgba.reshape(cell, ss, cell, ss, 4).mean(axis=(1, 3))
    # Premultiplied edge pixels are already straight because outside alpha 0 / rgb can be black.
    rgba[..., :3] *= np.where(rgba[..., 3:4] > 0.001, 1.0, 0.0)
    return rgba


def make_albedo(world, w, h):
    if world == "mercury":
        return make_mercury(w, h)
    if world == "moon":
        return make_moon(w, h)
    if world == "venus":
        return make_venus(w, h)
    if world == "earth":
        return make_earth(w, h)
    if world == "mars":
        return make_mars(w, h)
    if world == "jupiter":
        return make_jupiter(w, h)
    if world == "saturn":
        return make_saturn(w, h)
    if world == "uranus":
        return make_uranus(w, h)
    return make_neptune(w, h)


def generate(out_dir, ui_dir, quality, detail_enabled=True):
    os.makedirs(out_dir, exist_ok=True)
    os.makedirs(ui_dir, exist_ok=True)
    albedos = {}
    manifest_files = []
    for world in WORLD_ORDER:
        res = make_albedo(world, MAP_W, MAP_H)
        if isinstance(res, tuple):
            albedo = res[0]
            detail = res[1] if len(res) > 1 else None
            night = res[2] if len(res) > 2 else None
        else:
            albedo, detail, night = res, None, None
        albedos[world] = albedo
        name = world + "_albedo.webp"
        path = os.path.join(out_dir, name)
        save_webp(path, albedo, True, quality)
        manifest_files.append(name)
        if detail_enabled and world in DETAIL_WORLDS and detail is not None:
            dname = world + "_detail.webp"
            dpath = os.path.join(out_dir, dname)
            dsmall = downsample_image(detail, DETAIL_W, DETAIL_H)
            save_webp(dpath, dsmall, True, max(70, quality - 5))
            manifest_files.append(dname)
        if world == "earth" and night is not None:
            nname = "earth_night.webp"
            npath = os.path.join(out_dir, nname)
            save_webp(npath, night, True, quality)
            manifest_files.append(nname)
    saturn_ring = make_saturn_ring(RING_W, RING_H)
    uranus_ring = make_uranus_ring(RING_W, RING_H)
    save_webp(os.path.join(out_dir, "saturn_ring.webp"), saturn_ring, True, quality)
    manifest_files.append("saturn_ring.webp")
    save_webp(os.path.join(out_dir, "uranus_ring.webp"), uranus_ring, True, quality)
    manifest_files.append("uranus_ring.webp")
    # Portrait atlas 4x3, 192 px cells, row-major, 9 filled and 3 empty.
    atlas = np.zeros((ATLAS_ROWS * CELL, ATLAS_COLS * CELL, 4), dtype=np.float64)
    for i, world in enumerate(WORLD_ORDER):
        cell_img = build_portrait(albedos[world], world)
        r = i // ATLAS_COLS
        c = i % ATLAS_COLS
        atlas[r * CELL:(r + 1) * CELL, c * CELL:(c + 1) * CELL, :] = cell_img
    atlas_path = os.path.join(ui_dir, ATLAS_NAME)
    aq = 85
    for q in [85, 82, 80, 76, 72, 68]:
        save_webp(atlas_path, atlas, True, q)
        if os.path.getsize(atlas_path) <= ATLAS_LIMIT:
            aq = q
            break
    else:
        aq = 68
    files = []
    for name in sorted(manifest_files):
        p = os.path.join(out_dir, name)
        iw, ih = image_info(p)
        files.append({"path": "assets/planets/" + name, "bytes": os.path.getsize(p), "sha256": sha256_file(p), "width": iw, "height": ih})
    atlas_rel = "assets/ui/" + ATLAS_NAME
    manifest = {
        "version": 1,
        "tool": "tools/render_planet_textures.py",
        "world_order": WORLD_ORDER,
        "quality": quality,
        "files": files,
        "portrait_atlas": {
            "path": atlas_rel,
            "bytes": os.path.getsize(atlas_path),
            "sha256": sha256_file(atlas_path),
            "width": ATLAS_COLS * CELL,
            "height": ATLAS_ROWS * CELL,
            "cell": CELL,
            "cols": ATLAS_COLS,
            "rows": ATLAS_ROWS,
            "quality": aq,
        },
    }
    mpath = os.path.join(out_dir, "manifest.json")
    with open(mpath, "w", encoding="utf-8", newline="\n") as f:
        json.dump(manifest, f, indent=1, sort_keys=True)
        f.write("\n")
    return manifest


def downsample_image(arr, w, h):
    """Box resize HxWxC uint/float to (h,w)."""
    if arr.dtype != np.uint8:
        a = np.clip(arr * 255.0 + 0.5, 0, 255).astype(np.uint8)
    else:
        a = arr
    ch = a.shape[2] if a.ndim == 3 else 1
    im = Image.fromarray(a)
    im = im.resize((w, h), Image.Resampling.BILINEAR)
    out = np.asarray(im).astype(np.float64) / 255.0
    return out


def planet_total(out_dir):
    total = 0
    for name in os.listdir(out_dir):
        if name.endswith(".webp") or name == "manifest.json":
            total += os.path.getsize(os.path.join(out_dir, name))
    return total


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out-dir", default=DEFAULT_OUT)
    ap.add_argument("--ui-dir", default=DEFAULT_UI)
    ap.add_argument("--quality", type=int, default=0, help="0 = auto (85, fall back to 80 near target)")
    ap.add_argument("--no-detail", action="store_true", help="skip rocky detail maps")
    args = ap.parse_args()
    out_dir = os.path.abspath(args.out_dir)
    ui_dir = os.path.abspath(args.ui_dir)
    os.makedirs(out_dir, exist_ok=True)
    os.makedirs(ui_dir, exist_ok=True)
    # Remove stale map files so a rerun into a shared cache dir is exact.
    for name in list(os.listdir(out_dir)):
        if name.endswith(".webp"):
            os.remove(os.path.join(out_dir, name))
    quality = int(args.quality) if int(args.quality) > 0 else 85
    manifest = generate(out_dir, ui_dir, quality, not args.no_detail)
    total = planet_total(out_dir)
    if int(args.quality) == 0 and total > TARGET_MAP_BYTES:
        quality = 80
        manifest = generate(out_dir, ui_dir, quality, not args.no_detail)
        total = planet_total(out_dir)
    print("PLANET_ASSET quality=%d planet_bytes=%d target=%d hard_cap=%d detail=%s" % (
        manifest["quality"], total, TARGET_MAP_BYTES, HARD_PLANET_BYTES, not args.no_detail))
    for row in manifest["files"]:
        print("PLANET_ASSET %s bytes=%d %dx%d sha256=%s" % (os.path.basename(row["path"]), row["bytes"], row["width"], row["height"], row["sha256"]))
    pa = manifest["portrait_atlas"]
    print("PLANET_ATLAS %s bytes=%d %dx%d q=%d limit=%d" % (ATLAS_NAME, pa["bytes"], pa["width"], pa["height"], pa["quality"], ATLAS_LIMIT))
    print("PLANET_MANIFEST %s" % (os.path.join(out_dir, "manifest.json")))
    ok = total <= HARD_PLANET_BYTES and pa["bytes"] <= ATLAS_LIMIT
    if not args.no_detail:
        expected = set(w + "_albedo.webp" for w in WORLD_ORDER)
        expected |= set(w + "_detail.webp" for w in DETAIL_WORLDS)
        expected |= {"earth_night.webp", "saturn_ring.webp", "uranus_ring.webp"}
        got = set(os.path.basename(r["path"]) for r in manifest["files"])
        if expected != got:
            print("PLANET_ASSET FAIL missing=%s extra=%s" % (sorted(expected - got), sorted(got - expected)))
            ok = False
    print("PLANET_RENDER %s quality=%d planet_bytes=%d" % ("PASS" if ok else "FAIL", manifest["quality"], total))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
