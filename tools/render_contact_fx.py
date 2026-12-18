#!/usr/bin/env python3
"""Round 17 offline contact particle texture generator.

Pure code, fixed seeds, numpy + Pillow only. No downloads. Outputs one
512x256 RGBA WebP atlas (4x2 cells of 128 px) and a hash manifest.
Run: python3 tools/render_contact_fx.py [--out-dir DIR]
"""
import argparse
import hashlib
import json
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFAULT_OUT = os.path.join(ROOT, "assets", "fx")
ATLAS_NAME = "contact_atlas.webp"
MANIFEST_NAME = "contact_manifest.json"
CELL = 128
COLS, ROWS = 4, 2
SEEDS = {
    "dust": 1701, "steam": 1702, "spark": 1703, "debris": 1704,
    "splash": 1705, "flash": 1706, "scorch": 1707, "ring": 1708,
}
CELL_NAMES = ["dust", "steam", "spark", "debris", "splash", "flash", "scorch", "ring"]
# Cell origin (column, row), top-left origin.
CELL_POS = {n: (i % COLS, i // COLS) for i, n in enumerate(CELL_NAMES)}


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def value_noise(seed, cells=16):
    rng = np.random.default_rng(int(seed))
    grid = rng.random((cells, cells), dtype=np.float64)
    ys = (np.arange(CELL) + 0.5) / CELL * cells
    xs = (np.arange(CELL) + 0.5) / CELL * cells
    y0 = np.floor(ys).astype(int) % cells
    x0 = np.floor(xs).astype(int) % cells
    y1 = (y0 + 1) % cells
    x1 = (x0 + 1) % cells
    ty = (ys - np.floor(ys))[:, None]
    tx = (xs - np.floor(xs))[None, :]
    ty = ty * ty * (3.0 - 2.0 * ty)
    tx = tx * tx * (3.0 - 2.0 * tx)
    a = grid[y0[:, None], x0[None, :]]
    b = grid[y0[:, None], x1[None, :]]
    c = grid[y1[:, None], x0[None, :]]
    d = grid[y1[:, None], x1[None, :]]
    top = a + (b - a) * tx
    bot = c + (d - c) * tx
    return top + (bot - top) * ty


def fbm(seed, cells=8, octaves=3):
    total = np.zeros((CELL, CELL), dtype=np.float64)
    amp_sum = 0.0
    amp = 1.0
    for o in range(octaves):
        total += value_noise(seed + o * 79, cells * (2 ** o)) * amp
        amp_sum += amp
        amp *= 0.5
    return total / amp_sum


def coords():
    yy, xx = np.mgrid[0:CELL, 0:CELL]
    u = (xx + 0.5) / CELL
    v = (yy + 0.5) / CELL
    dx = u - 0.5
    dy = v - 0.5
    r = np.sqrt(dx * dx + dy * dy)
    return u, v, dx, dy, r


def cell_image(name):
    u, v, dx, dy, r = coords()
    seed = SEEDS[name]
    rgba = np.zeros((CELL, CELL, 4), dtype=np.float64)
    if name == "dust":
        n = fbm(seed, 6, 4)
        edge = 1.0 - smoothstep(0.26, 0.50, r + (n - 0.5) * 0.12)
        body = smoothstep(0.28, 0.72, n + (0.5 - r) * 0.45)
        a = np.clip(edge * body * 0.82, 0.0, 1.0)
        light = 0.78 + 0.20 * (1.0 - v) + 0.08 * (n - 0.5)
        rgb = np.stack([light * 0.80, light * 0.74, light * 0.66], axis=-1)
        rgba[..., :3] = np.clip(rgb, 0.0, 1.0)
        rgba[..., 3] = a
    elif name == "steam":
        n = fbm(seed + 11, 8, 3)
        edge = 1.0 - smoothstep(0.18, 0.48, r + (n - 0.5) * 0.10)
        body = smoothstep(0.22, 0.75, n + (0.5 - r) * 0.55)
        a = np.clip(edge * body * 0.70, 0.0, 1.0)
        light = 0.86 + 0.14 * (1.0 - v)
        rgb = np.stack([light * 0.93, light * 0.96, light], axis=-1)
        rgba[..., :3] = np.clip(rgb, 0.0, 1.0)
        rgba[..., 3] = a
    elif name == "spark":
        ang = np.arctan2(dy, dx)
        streak = np.exp(-((dy * np.cos(ang) - dx * np.sin(ang)) / 0.045) ** 2)
        rr = np.sqrt(dx * dx + (dy / 2.2) ** 2)
        a = np.clip((1.0 - smoothstep(0.02, 0.44, rr)) * (0.55 + 0.45 * streak) * 1.20, 0.0, 1.0)
        core = np.clip(1.0 - r / 0.22, 0.0, 1.0)
        rgb = np.stack([np.ones_like(r), 0.72 + 0.25 * core, 0.32 + 0.55 * core], axis=-1)
        rgba[..., :3] = np.clip(rgb, 0.0, 1.0)
        rgba[..., 3] = a
    elif name == "debris":
        n = fbm(seed, 10, 3)
        rng = np.random.default_rng(seed)
        flecks = np.zeros((CELL, CELL), dtype=np.float64)
        for _ in range(14):
            cx = 0.5 + rng.uniform(-0.32, 0.32)
            cy = 0.5 + rng.uniform(-0.32, 0.32)
            rx = rng.uniform(0.025, 0.065)
            ry = rng.uniform(0.018, 0.050)
            rot = rng.uniform(0.0, np.pi)
            px = (u - cx) * np.cos(rot) + (v - cy) * np.sin(rot)
            py = -(u - cx) * np.sin(rot) + (v - cy) * np.cos(rot)
            d = np.sqrt((px / rx) ** 2 + (py / ry) ** 2)
            flecks = np.maximum(flecks, 1.0 - smoothstep(0.55, 1.0, d))
        a = np.clip(flecks * (0.65 + 0.35 * n), 0.0, 1.0)
        light = 0.34 + 0.30 * n + 0.16 * (1.0 - v)
        rgb = np.stack([light * 1.05, light * 0.82, light * 0.62], axis=-1)
        rgba[..., :3] = np.clip(rgb, 0.0, 1.0)
        rgba[..., 3] = a
    elif name == "splash":
        rng = np.random.default_rng(seed)
        drops = np.zeros((CELL, CELL), dtype=np.float64)
        for _ in range(22):
            cx = 0.5 + rng.uniform(-0.36, 0.36)
            cy = 0.5 + rng.uniform(-0.30, 0.30)
            rad = rng.uniform(0.018, 0.050)
            d = np.sqrt((u - cx) ** 2 + (v - cy) ** 2)
            drops = np.maximum(drops, 1.0 - smoothstep(rad * 0.45, rad, d))
        curtain = np.exp(-((u - 0.5) / 0.28) ** 2) * np.clip(0.30 - np.abs(v - 0.36) * 0.9, 0.0, 0.30)
        a = np.clip(drops * 0.92 + curtain, 0.0, 1.0)
        rgb = np.stack([0.72 + 0.25 * drops, 0.86 + 0.12 * drops, 1.0 * np.ones_like(u)], axis=-1)
        rgba[..., :3] = np.clip(rgb, 0.0, 1.0)
        rgba[..., 3] = a
    elif name == "flash":
        a = np.clip(np.exp(-(r / 0.18) ** 2) * 1.15 + (1.0 - smoothstep(0.15, 0.48, r)) * 0.35, 0.0, 1.0)
        rgb = np.stack([np.ones_like(r), 0.90 + 0.10 * np.clip(1.0 - r / 0.3, 0.0, 1.0), 0.72 + 0.28 * np.clip(1.0 - r / 0.3, 0.0, 1.0)], axis=-1)
        rgba[..., :3] = np.clip(rgb, 0.0, 1.0)
        rgba[..., 3] = a
    elif name == "scorch":
        n = fbm(seed, 5, 4)
        edge = 1.0 - smoothstep(0.22, 0.48, r + (n - 0.5) * 0.18)
        body = smoothstep(0.26, 0.70, n + (0.5 - r) * 0.55)
        a = np.clip(edge * body * 0.88, 0.0, 1.0)
        rim = np.clip((r - 0.18) / 0.22, 0.0, 1.0)
        rgb = np.stack([0.08 + 0.12 * rim, 0.07 + 0.08 * rim, 0.06 + 0.04 * rim], axis=-1)
        rgba[..., :3] = np.clip(rgb, 0.0, 1.0)
        rgba[..., 3] = a
    else:  # ring
        width = 0.035 + 0.012 * np.sin(np.arctan2(dy, dx) * 3.0 + seed)
        a = np.clip((1.0 - smoothstep(0.0, width, np.abs(r - 0.34))) * 0.70, 0.0, 1.0)
        rgb = np.stack([0.92 * np.ones_like(r), 0.86 * np.ones_like(r), 0.74 * np.ones_like(r)], axis=-1)
        rgba[..., :3] = np.clip(rgb, 0.0, 1.0)
        rgba[..., 3] = a
    return np.clip(rgba, 0.0, 1.0)


def build_atlas():
    atlas = np.zeros((CELL * ROWS, CELL * COLS, 4), dtype=np.float64)
    for i, name in enumerate(CELL_NAMES):
        img = cell_image(name)
        cx, cy = CELL_POS[name]
        atlas[cy * CELL:(cy + 1) * CELL, cx * CELL:(cx + 1) * CELL] = img
    return (atlas * 255.0 + 0.5).astype(np.uint8)


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out-dir", default=DEFAULT_OUT)
    args = ap.parse_args()
    out = os.path.abspath(args.out_dir)
    os.makedirs(out, exist_ok=True)
    atlas = build_atlas()
    atlas_path = os.path.join(out, ATLAS_NAME)
    Image.fromarray(atlas, mode="RGBA").save(atlas_path, "WEBP", quality=85, method=6)
    size = os.path.getsize(atlas_path)
    sha = sha256_file(atlas_path)
    manifest = {
        "round": 17,
        "generator": "tools/render_contact_fx.py",
        "seeds": SEEDS,
        "atlas": {"file": ATLAS_NAME, "width": CELL * COLS, "height": CELL * ROWS, "cell": CELL, "cols": COLS, "rows": ROWS, "cells": CELL_POS, "bytes": size, "sha256": sha},
        "limits": {"atlas_bytes": 120 * 1024},
    }
    manifest_path = os.path.join(out, MANIFEST_NAME)
    with open(manifest_path, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2, sort_keys=True)
        f.write("\n")
    print("CONTACT_ATLAS bytes=%d sha256=%s ok=%s" % (size, sha, size <= 120 * 1024))
    return 0 if size <= 120 * 1024 else 1


if __name__ == "__main__":
    sys.exit(main())
